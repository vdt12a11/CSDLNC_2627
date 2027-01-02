/*
HIEU-04 | Nguyễn Đình Hiếu (24120310) | KB06 / KB07
SSMS: chạy cả file; chỉnh 4 biến cấu hình bên dưới.
CHECK: kiểm tra 2 DB, số dòng và đối chiếu 8 truy vấn đọc.
M1: BCNF OLD (PK/UQ có sẵn); M2: Physical NEW trước file 05;
M3: cùng Physical NEW sau file 05 (index + phân vùng CHECK_IN).
Không chạy file 05 hoặc tạo index TRƯỚC khi hoàn tất M2.
READ: @Chay='ALL_READ' hoặc mã KB06_Q1a,...; @Lap=5, @Warmup=1.
WRITE: @Chay='ALL_WRITE' hoặc mã W; rollback từng lần, không chạy trên DB thật.
Ảnh Actual Execution Plan: Ctrl+M, chọn 1 mã, @Lap=1, @Warmup=0.
Đo thời gian: tắt Ctrl+M, lấy trung vị 5 lần warm-cache; không DBCC DROPCLEANBUFFERS.
M1 ghi DML trực tiếp; M2/M3 ghi kèm kiểm tra nghiệp vụ 03/04: chi phí không đồng nhất.
Q3 hoa hồng NEW dùng SQL cùng nội dung SP báo cáo; Q2 lương là mức có hiệu lực
tại mốc, không suy diễn quy tắc chấm công hay phân bổ lương theo ngày.
Các kiểm tra và chọn mẫu không nằm trong phần STATISTICS IO/TIME.
Nếu hủy câu ghi bằng nút Cancel, kiểm tra @@TRANCOUNT trong chính tab đó
và ROLLBACK nếu còn giao dịch benchmark. Không chạy khi phiên đang có transaction.
*/
USE [master];
SET NOCOUNT ON;
SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;

-- ================= CẤU HÌNH =================
DECLARE @Muc int=3;
DECLARE @Chay varchar(20)='KB06_Q2b';
DECLARE @Lap int=1;
DECLARE @Warmup bit=0;               -- chạy làm nóng 1 lần (chỉ khi đo)
DECLARE @Moc date='2026-11-01';       -- mốc sắp hết hạn/ngừng check-in/lương
DECLARE @Thang date='2026-06-01';     -- tháng hoa hồng, luôn lấy mùng 1
DECLARE @CN varchar(20)=NULL;         -- NULL: tự chọn CN có HLV tại @Moc
DECLARE @CNHoaHong varchar(20)=NULL;  -- NULL: toàn hệ thống, vẫn group theo CN
-- ============================================

IF @@TRANCOUNT<>0 OR (@@OPTIONS & 2)=2
    THROW 51610,N'Mở tab mới, không dùng implicit transactions hoặc giao dịch đang mở.',1;
IF COALESCE(TRY_CONVERT(int,SESSION_CONTEXT(N'IsBulkSeeding')),0)<>0
    THROW 51611,N'Không đo trong session nạp dữ liệu.',1;
IF @Muc NOT IN(1,2,3) OR @Lap NOT BETWEEN 1 AND 20 OR DAY(@Thang)<>1
    THROW 51612,N'Cấu hình Mức/lần/tháng không hợp lệ.',1;
IF DB_ID(N'FitLifeHub_BCNF_Old') IS NULL OR DB_ID(N'FitLifeHub_Physical_New') IS NULL
    THROW 51613,N'Cần đúng 2 DB FitLifeHub_BCNF_Old và FitLifeHub_Physical_New.',1;
IF COL_LENGTH(N'FitLifeHub_BCNF_Old.dbo.LICH_HEN_PT',N'DiemDanhGia') IS NULL
    OR COL_LENGTH(N'FitLifeHub_Physical_New.dbo.LICH_HEN_PT',N'DonGiaHoaHongSnapshot') IS NULL
    THROW 51614,N'Schema thiếu điểm đánh giá OLD hoặc snapshot NEW.',1;

DECLARE @IndexCan TABLE(Ten sysname PRIMARY KEY);
INSERT @IndexCan VALUES
 (N'CIX_CHECK_IN_ThoiGianVao'),(N'IX_CHECK_IN_HV_ThoiGianVao'),
 (N'IX_DANG_KY_GOI_HV_Active'),(N'IX_DANG_KY_GOI_HD_CTHD'),
 (N'IX_LICH_HEN_PT_Completed_Commission'),(N'IX_LSCT_CN_TuLuc'),
 (N'IX_HOI_VIEN_MaHang');
DECLARE @DaCai int=(SELECT COUNT(DISTINCT i.name)
 FROM FitLifeHub_Physical_New.sys.indexes i
 JOIN @IndexCan k ON i.name COLLATE DATABASE_DEFAULT=k.Ten
 WHERE i.is_disabled=0 AND i.is_hypothetical=0);
IF @Chay<>'CHECK' AND @Muc=2 AND @DaCai<>0
    THROW 51615,N'M2 cần NEW trước 05. Không tự xóa index; dùng DB baseline hoặc snapshot.',1;
IF @Chay<>'CHECK' AND @Muc=3 AND @DaCai<>(SELECT COUNT(*) FROM @IndexCan)
    THROW 51616,N'M3 chưa đủ index của nhóm. Kiểm tra file 05 trước khi đo.',1;
IF @Chay<>'CHECK' AND @Muc=1 AND EXISTS (
 SELECT 1 FROM FitLifeHub_BCNF_Old.sys.indexes i
 JOIN @IndexCan k ON i.name COLLATE DATABASE_DEFAULT=k.Ten
 WHERE i.is_disabled=0 AND i.is_hypothetical=0)
    THROW 51617,N'OLD có index benchmark NEW; cần giữ đúng baseline.',1;

DECLARE @SDT varchar(15), @CCCD varchar(20), @HVHetHan varchar(20),
        @NVDC varchar(20),@CNDich varchar(20),@CVDC nvarchar(40),@NVLuong varchar(20),
        @LucGhi datetime2(0)=SYSDATETIME();
SELECT TOP(1) @SDT=SDT,@CCCD=CCCD FROM FitLifeHub_Physical_New.dbo.HOI_VIEN
WHERE TrangThai=N'Hoạt động' AND SDT IS NOT NULL AND CCCD IS NOT NULL ORDER BY MaHV;
SELECT TOP(1) @HVHetHan=d.MaHV FROM FitLifeHub_Physical_New.dbo.DANG_KY_GOI d
JOIN FitLifeHub_Physical_New.dbo.HOI_VIEN hv ON hv.MaHV=d.MaHV
WHERE d.TrangThai=N'Hoạt động' AND hv.TrangThai=N'Hoạt động'
  AND d.NgayBatDau<=@Moc AND d.NgayKetThuc>=@Moc AND d.NgayKetThuc<DATEADD(DAY,30,@Moc)
ORDER BY d.MaHV,d.MaDK;
IF @CN IS NULL
    SELECT TOP(1) @CN=MaCN FROM FitLifeHub_Physical_New.dbo.LICH_SU_CONG_TAC
    WHERE ChucVu=N'HLV' AND TuLuc<=@Moc AND (DenLuc IS NULL OR @Moc<DenLuc)
    ORDER BY MaCN,MaNV;
SELECT TOP(1) @NVDC=n.MaNV,@CVDC=c.ChucVu,@CNDich=b.MaCN
FROM FitLifeHub_Physical_New.dbo.NHAN_VIEN n
JOIN FitLifeHub_Physical_New.dbo.LICH_SU_CONG_TAC c ON c.MaNV=n.MaNV
JOIN FitLifeHub_Physical_New.dbo.CHI_NHANH b ON b.MaCN<>c.MaCN AND b.TrangThai=N'Hoạt động'
WHERE n.ThoiDiemNghiViec IS NULL AND n.ThoiDiemVaoLam<=@LucGhi
  AND c.DenLuc IS NULL AND c.TuLuc<@LucGhi AND c.ChucVu=n.ChucVu
  AND c.ChucVu IN(N'Lễ tân',N'Nhân viên bán hàng')
  AND NOT EXISTS(SELECT 1 FROM FitLifeHub_Physical_New.dbo.LICH_HEN_PT h
                 WHERE h.MaHLV=n.MaNV AND h.KetThuc>@LucGhi AND h.TrangThai<>N'Hủy')
  AND NOT EXISTS(SELECT 1 FROM FitLifeHub_Physical_New.dbo.HOA_DON h
                 WHERE h.MaNVLap=n.MaNV AND h.NgayLap>=@LucGhi)
ORDER BY n.MaNV,b.MaCN;
SELECT TOP(1) @NVLuong=n.MaNV
FROM FitLifeHub_Physical_New.dbo.NHAN_VIEN n
JOIN FitLifeHub_Physical_New.dbo.LICH_SU_LUONG l ON l.MaNV=n.MaNV
WHERE n.ThoiDiemNghiViec IS NULL AND n.ThoiDiemVaoLam<=@LucGhi
  AND n.ChucVu=N'HLV' AND l.DenLuc IS NULL AND l.TuLuc<@LucGhi
  AND NOT EXISTS(SELECT 1 FROM FitLifeHub_Physical_New.dbo.LICH_HEN_PT h
                 WHERE h.MaHLV=n.MaNV AND h.BatDau>=@LucGhi AND h.TrangThai=N'Đã hoàn thành')
ORDER BY n.MaNV;
IF @SDT IS NULL OR @HVHetHan IS NULL OR @CN IS NULL
    THROW 51618,N'Không có mẫu hội viên/gói/HLV ở mốc đã chọn. Kiểm tra dữ liệu hoặc chỉnh @Moc.',1;
IF NOT EXISTS (SELECT 1 FROM FitLifeHub_Physical_New.dbo.LICH_HEN_PT
 WHERE TrangThai=N'Đã hoàn thành' AND BatDau>=@Thang AND BatDau<DATEADD(MONTH,1,@Thang)
 AND (@CNHoaHong IS NULL OR MaCN=@CNHoaHong))
    THROW 51619,N'Tháng/CN báo cáo không có PT hoàn thành. Đổi @Thang/@CNHoaHong.',1;
SELECT @Muc AS Muc,@Chay AS CheDo,@Moc AS Moc,@Thang AS ThangHoaHong,@CN AS ChiNhanh,
       @CNHoaHong AS CNHoaHong,@HVHetHan AS HVMau,@NVDC AS NVDieuChuyen,
       @CNDich AS CNDich,@NVLuong AS NVDoiLuong,@DaCai AS SoIndexDaCai,@LucGhi AS MocGhi;

DECLARE @Jobs TABLE (STT int PRIMARY KEY, Ma varchar(20), Ten nvarchar(200),
                     Loai char(1), OldSQL nvarchar(max),NewSQL nvarchar(max));
INSERT @Jobs(STT,Ma,Ten,Loai,OldSQL,NewSQL) VALUES
(1,N'KB06_Q1a',N'Tra cứu hồ sơ theo SDT',N'R',
N'SELECT MaHV,HoTen,SDT,CCCD,Email,NgayDangKy,TrangThai
FROM dbo.HOI_VIEN WHERE SDT=@SDT
ORDER BY MaHV',
N'SELECT MaHV,HoTen,SDT,CCCD,Email,NgayDangKy,TrangThai
FROM dbo.HOI_VIEN WHERE SDT=@SDT
ORDER BY MaHV'),
(2,N'KB06_Q1b',N'Tra cứu hồ sơ theo CCCD',N'R',
N'SELECT MaHV,HoTen,SDT,CCCD,Email,NgayDangKy,TrangThai
FROM dbo.HOI_VIEN WHERE CCCD=@CCCD
ORDER BY MaHV',
N'SELECT MaHV,HoTen,SDT,CCCD,Email,NgayDangKy,TrangThai
FROM dbo.HOI_VIEN WHERE CCCD=@CCCD
ORDER BY MaHV'),
(3,N'KB06_Q2a',N'Thống kê gói sắp hết hạn 30 ngày',N'R',
N'SELECT ct.MaGoi AS MaGoi,COUNT_BIG(*) AS SoGoi,
       COUNT_BIG(DISTINCT hv.MaHV) AS SoHoiVien
FROM dbo.DANG_KY_GOI d
JOIN dbo.HOA_DON hd ON hd.MaHD=d.MaHD
JOIN dbo.CT_HOA_DON ct ON ct.MaHD=d.MaHD AND ct.MaCTHD=d.MaCTHD
JOIN dbo.HOI_VIEN hv ON hv.MaHV=hd.MaHV
WHERE d.TrangThai=N''Hoạt động'' AND hv.TrangThai=N''Hoạt động''
  AND d.NgayBatDau<=@Moc AND d.NgayKetThuc>=@Moc AND d.NgayKetThuc<DATEADD(DAY,30,@Moc)
GROUP BY ct.MaGoi ORDER BY ct.MaGoi',
N'SELECT d.MaGoi AS MaGoi,COUNT_BIG(*) AS SoGoi,
       COUNT_BIG(DISTINCT hv.MaHV) AS SoHoiVien
FROM dbo.DANG_KY_GOI d
JOIN dbo.HOI_VIEN hv ON hv.MaHV=d.MaHV
WHERE d.TrangThai=N''Hoạt động'' AND hv.TrangThai=N''Hoạt động''
  AND d.NgayBatDau<=@Moc AND d.NgayKetThuc>=@Moc AND d.NgayKetThuc<DATEADD(DAY,30,@Moc)
GROUP BY d.MaGoi ORDER BY d.MaGoi'),
(4,N'KB06_Q2b',N'Gói sắp hết hạn của một hội viên',N'R',
N'SELECT d.MaDK,hv.MaHV,ct.MaGoi AS MaGoi,d.NgayBatDau,d.NgayKetThuc
FROM dbo.DANG_KY_GOI d
JOIN dbo.HOA_DON hd ON hd.MaHD=d.MaHD
JOIN dbo.CT_HOA_DON ct ON ct.MaHD=d.MaHD AND ct.MaCTHD=d.MaCTHD
JOIN dbo.HOI_VIEN hv ON hv.MaHV=hd.MaHV
WHERE d.TrangThai=N''Hoạt động'' AND hv.TrangThai=N''Hoạt động''
  AND d.NgayBatDau<=@Moc AND d.NgayKetThuc>=@Moc AND d.NgayKetThuc<DATEADD(DAY,30,@Moc) AND hv.MaHV=@HVHetHan
ORDER BY d.NgayKetThuc,d.MaDK',
N'SELECT d.MaDK,hv.MaHV,d.MaGoi AS MaGoi,d.NgayBatDau,d.NgayKetThuc
FROM dbo.DANG_KY_GOI d
JOIN dbo.HOI_VIEN hv ON hv.MaHV=d.MaHV
WHERE d.TrangThai=N''Hoạt động'' AND hv.TrangThai=N''Hoạt động''
  AND d.NgayBatDau<=@Moc AND d.NgayKetThuc>=@Moc AND d.NgayKetThuc<DATEADD(DAY,30,@Moc) AND hv.MaHV=@HVHetHan
ORDER BY d.NgayKetThuc,d.MaDK'),
(5,N'KB06_Q3',N'Hội viên không check-in 30 ngày (gồm chưa từng check-in)',N'R',
N'SELECT COUNT_BIG(*) AS SoHoiVien
FROM dbo.HOI_VIEN hv
WHERE hv.TrangThai=N''Hoạt động'' AND hv.NgayDangKy<=@Moc
  AND NOT EXISTS (
    SELECT 1 FROM dbo.CHECK_IN c
    WHERE c.MaHV=hv.MaHV AND c.ThoiGianVao>=DATEADD(DAY,-30,@Moc)
      AND c.ThoiGianVao<@Moc
  )',
N'SELECT COUNT_BIG(*) AS SoHoiVien
FROM dbo.HOI_VIEN hv
WHERE hv.TrangThai=N''Hoạt động'' AND hv.NgayDangKy<=@Moc
  AND NOT EXISTS (
    SELECT 1 FROM dbo.CHECK_IN c
    WHERE c.MaHV=hv.MaHV AND c.ThoiGianVao>=DATEADD(DAY,-30,@Moc)
      AND c.ThoiGianVao<@Moc
  )'),
(6,N'KB07_Q1',N'Nhân sự tại chi nhánh ở mốc báo cáo',N'R',
N'SELECT n.MaNV,n.HoTen,c.MaCN,c.ChucVu,c.TuLuc,c.DenLuc
FROM dbo.LICH_SU_CONG_TAC c
JOIN dbo.NHAN_VIEN n ON n.MaNV=c.MaNV
WHERE c.MaCN=@CN AND c.TuLuc<=@Moc
  AND (c.DenLuc IS NULL OR @Moc<c.DenLuc)
ORDER BY n.MaNV,c.TuLuc',
N'SELECT n.MaNV,n.HoTen,c.MaCN,c.ChucVu,c.TuLuc,c.DenLuc
FROM dbo.LICH_SU_CONG_TAC c
JOIN dbo.NHAN_VIEN n ON n.MaNV=c.MaNV
WHERE c.MaCN=@CN AND c.TuLuc<=@Moc
  AND (c.DenLuc IS NULL OR @Moc<c.DenLuc)
ORDER BY n.MaNV,c.TuLuc'),
(7,N'KB07_Q2',N'Lương cơ bản và đơn giá hiện hành của HLV tại chi nhánh',N'R',
N'SELECT n.MaNV,n.HoTen,c.MaCN,l.LuongCoBan,l.DonGiaHoaHongPT
FROM dbo.LICH_SU_CONG_TAC c
JOIN dbo.NHAN_VIEN n ON n.MaNV=c.MaNV
JOIN dbo.LICH_SU_LUONG l ON l.MaNV=c.MaNV
  AND l.TuLuc<=@Moc AND (l.DenLuc IS NULL OR @Moc<l.DenLuc)
WHERE c.MaCN=@CN AND c.ChucVu=N''HLV'' AND c.TuLuc<=@Moc
  AND (c.DenLuc IS NULL OR @Moc<c.DenLuc)
ORDER BY n.MaNV',
N'SELECT n.MaNV,n.HoTen,c.MaCN,l.LuongCoBan,l.DonGiaHoaHongPT
FROM dbo.LICH_SU_CONG_TAC c
JOIN dbo.NHAN_VIEN n ON n.MaNV=c.MaNV
JOIN dbo.LICH_SU_LUONG l ON l.MaNV=c.MaNV
  AND l.TuLuc<=@Moc AND (l.DenLuc IS NULL OR @Moc<l.DenLuc)
WHERE c.MaCN=@CN AND c.ChucVu=N''HLV'' AND c.TuLuc<=@Moc
  AND (c.DenLuc IS NULL OR @Moc<c.DenLuc)
ORDER BY n.MaNV'),
(8,N'KB07_Q3',N'Hoa hồng và hiệu suất PT tháng theo chi nhánh',N'R',
N'SELECT h.MaHLV,h.MaCN,COUNT_BIG(*) AS SoBuoi,
       SUM(l.DonGiaHoaHongPT) AS HoaHong,COUNT_BIG(h.DiemDanhGia) AS SoDanhGia,
       AVG(CONVERT(decimal(9,2),h.DiemDanhGia)) AS DiemTB
FROM dbo.LICH_HEN_PT h
JOIN dbo.LICH_SU_CONG_TAC c ON c.MaNV=h.MaHLV AND c.MaCN=h.MaCN
  AND c.ChucVu=N''HLV'' AND c.TuLuc<=h.BatDau
  AND (c.DenLuc IS NULL OR h.KetThuc<=c.DenLuc)
JOIN dbo.LICH_SU_LUONG l ON l.MaNV=h.MaHLV AND l.TuLuc<=h.BatDau
  AND (l.DenLuc IS NULL OR h.BatDau<l.DenLuc)
WHERE h.TrangThai=N''Đã hoàn thành'' AND h.BatDau>=@Thang
  AND h.BatDau<DATEADD(MONTH,1,@Thang)
  AND (@CNHoaHong IS NULL OR h.MaCN=@CNHoaHong)
GROUP BY h.MaHLV,h.MaCN
ORDER BY h.MaHLV,h.MaCN',
N'SELECT h.MaHLV,h.MaCN,COUNT_BIG(*) AS SoBuoi,
       SUM(h.DonGiaHoaHongSnapshot) AS HoaHong,COUNT_BIG(h.DiemDanhGia) AS SoDanhGia,
       AVG(CONVERT(decimal(9,2),h.DiemDanhGia)) AS DiemTB
FROM dbo.LICH_HEN_PT h
WHERE h.TrangThai=N''Đã hoàn thành'' AND h.BatDau>=@Thang
  AND h.BatDau<DATEADD(MONTH,1,@Thang)
  AND (@CNHoaHong IS NULL OR h.MaCN=@CNHoaHong)
GROUP BY h.MaHLV,h.MaCN
ORDER BY h.MaHLV,h.MaCN'),
(9,N'KB06_W1',N'Đăng ký hội viên mới (rollback)',N'W',
N'IF EXISTS (SELECT 1 FROM dbo.HOI_VIEN WHERE MaHV=''H04_BENCH_HV''
    OR SDT=''0999999999'' OR CCCD=''999999999999'')
    THROW 51601,N''Mã, SĐT hoặc CCCD mẫu đã tồn tại. Đổi mẫu trong SQL.'',1;
BEGIN TRY
    BEGIN TRANSACTION;
    IF @Do=1 BEGIN SET STATISTICS IO ON; SET STATISTICS TIME ON; END;
INSERT dbo.HOI_VIEN(MaHV,HoTen,SDT,CCCD,NgayDangKy)
VALUES (''H04_BENCH_HV'',N''Hội viên benchmark'',''0999999999'',''999999999999'',CONVERT(date,@LucGhi));
    SET STATISTICS IO OFF; SET STATISTICS TIME OFF;
IF NOT EXISTS(SELECT 1 FROM dbo.HOI_VIEN WHERE MaHV=''H04_BENCH_HV''
  AND MaHang=''SILVER'' AND DiemLoyalty=0)
    THROW 51602,N''Không đăng ký được hội viên mẫu.'',1;
SELECT MaHV,MaHang,DiemLoyalty FROM dbo.HOI_VIEN WHERE MaHV=''H04_BENCH_HV'';
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    SET STATISTICS IO OFF; SET STATISTICS TIME OFF;
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;',
N'IF EXISTS (SELECT 1 FROM dbo.HOI_VIEN WHERE MaHV=''H04_BENCH_HV''
    OR SDT=''0999999999'' OR CCCD=''999999999999'')
    THROW 51601,N''Mã, SĐT hoặc CCCD mẫu đã tồn tại. Đổi mẫu trong SQL.'',1;
BEGIN TRY
    BEGIN TRANSACTION;
    IF @Do=1 BEGIN SET STATISTICS IO ON; SET STATISTICS TIME ON; END;
INSERT dbo.HOI_VIEN(MaHV,HoTen,SDT,CCCD,NgayDangKy)
VALUES (''H04_BENCH_HV'',N''Hội viên benchmark'',''0999999999'',''999999999999'',CONVERT(date,@LucGhi));
    SET STATISTICS IO OFF; SET STATISTICS TIME OFF;
IF NOT EXISTS(SELECT 1 FROM dbo.HOI_VIEN WHERE MaHV=''H04_BENCH_HV''
  AND MaHang=''SILVER'' AND DiemLoyalty=0)
    THROW 51602,N''Không đăng ký được hội viên mẫu.'',1;
SELECT MaHV,MaHang,DiemLoyalty FROM dbo.HOI_VIEN WHERE MaHV=''H04_BENCH_HV'';
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    SET STATISTICS IO OFF; SET STATISTICS TIME OFF;
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;'),
(10,N'KB07_W1',N'Điều chuyển cùng chức vụ (rollback)',N'W',
N'IF @NVDC IS NULL OR @CNDich IS NULL OR @CVDC IS NULL
    THROW 51603,N''Không tìm thấy nhân viên/mốc điều chuyển an toàn.'',1;
DECLARE @CTMoi varchar(20)=''B4''+LEFT(REPLACE(CONVERT(varchar(36),NEWID()),''-'',''''),18);
BEGIN TRY
    BEGIN TRANSACTION;
    IF @Do=1 BEGIN SET STATISTICS IO ON; SET STATISTICS TIME ON; END;
UPDATE dbo.LICH_SU_CONG_TAC SET DenLuc=@LucGhi
WHERE MaNV=@NVDC AND DenLuc IS NULL AND TuLuc<@LucGhi;
IF @@ROWCOUNT<>1 THROW 51605,N''Cần đúng một khoảng công tác mở.'',1;
INSERT dbo.LICH_SU_CONG_TAC(MaCongTac,MaNV,MaCN,ChucVu,TuLuc,DenLuc,LyDo)
VALUES(@CTMoi,@NVDC,@CNDich,@CVDC,@LucGhi,NULL,N''Benchmark KB07'');
    SET STATISTICS IO OFF; SET STATISTICS TIME OFF;
IF (SELECT COUNT_BIG(*) FROM dbo.LICH_SU_CONG_TAC WHERE MaNV=@NVDC AND DenLuc IS NULL
    AND MaCN=@CNDich AND TuLuc=@LucGhi AND ChucVu=@CVDC)<>1
    OR (SELECT COUNT_BIG(*) FROM dbo.LICH_SU_CONG_TAC WHERE MaNV=@NVDC AND DenLuc=@LucGhi)<>1
    THROW 51604,N''Điều chuyển không thành công.'',1;
SELECT MaNV,MaCN,ChucVu,TuLuc,DenLuc FROM dbo.LICH_SU_CONG_TAC
WHERE MaNV=@NVDC AND (TuLuc=@LucGhi OR DenLuc=@LucGhi) ORDER BY TuLuc;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    SET STATISTICS IO OFF; SET STATISTICS TIME OFF;
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;',
N'IF @NVDC IS NULL OR @CNDich IS NULL OR @CVDC IS NULL
    THROW 51603,N''Không tìm thấy nhân viên/mốc điều chuyển an toàn.'',1;
DECLARE @CTMoi varchar(20)=''B4''+LEFT(REPLACE(CONVERT(varchar(36),NEWID()),''-'',''''),18);
BEGIN TRY
    BEGIN TRANSACTION;
    IF @Do=1 BEGIN SET STATISTICS IO ON; SET STATISTICS TIME ON; END;
EXEC dbo.usp_DieuChuyenNhanSu @MaNV=@NVDC,@MaCNMoi=@CNDich,
     @ChucVuMoi=@CVDC,@ThoiDiemHieuLuc=@LucGhi,@LyDo=N''Benchmark KB07'';
    SET STATISTICS IO OFF; SET STATISTICS TIME OFF;
IF (SELECT COUNT_BIG(*) FROM dbo.LICH_SU_CONG_TAC WHERE MaNV=@NVDC AND DenLuc IS NULL
    AND MaCN=@CNDich AND TuLuc=@LucGhi AND ChucVu=@CVDC)<>1
    OR (SELECT COUNT_BIG(*) FROM dbo.LICH_SU_CONG_TAC WHERE MaNV=@NVDC AND DenLuc=@LucGhi)<>1
    THROW 51604,N''Điều chuyển không thành công.'',1;
SELECT MaNV,MaCN,ChucVu,TuLuc,DenLuc FROM dbo.LICH_SU_CONG_TAC
WHERE MaNV=@NVDC AND (TuLuc=@LucGhi OR DenLuc=@LucGhi) ORDER BY TuLuc;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    SET STATISTICS IO OFF; SET STATISTICS TIME OFF;
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;'),
(11,N'KB07_W2',N'Cập nhật lương/đơn giá (rollback)',N'W',
N'IF @NVLuong IS NULL THROW 51606,N''Không tìm được HLV an toàn để đổi lương.'',1;
DECLARE @LuongMoi decimal(18,2),@GiaMoi decimal(18,2),
        @MaLuongMoi varchar(20)=''L4''+LEFT(REPLACE(CONVERT(varchar(36),NEWID()),''-'',''''),18);
BEGIN TRY
    BEGIN TRANSACTION;
    IF @Do=1 BEGIN SET STATISTICS IO ON; SET STATISTICS TIME ON; END;
SELECT @LuongMoi=LuongCoBan+100000,@GiaMoi=DonGiaHoaHongPT+10000
FROM dbo.LICH_SU_LUONG WITH(UPDLOCK,HOLDLOCK) WHERE MaNV=@NVLuong AND DenLuc IS NULL;
IF @@ROWCOUNT<>1 THROW 51607,N''Cần đúng một khoảng lương mở.'',1;
UPDATE dbo.LICH_SU_LUONG SET DenLuc=@LucGhi
WHERE MaNV=@NVLuong AND DenLuc IS NULL AND TuLuc<@LucGhi;
IF @@ROWCOUNT<>1 THROW 51607,N''Mốc đổi lương không hợp lệ.'',1;
INSERT dbo.LICH_SU_LUONG(MaLuong,MaNV,TuLuc,DenLuc,LuongCoBan,DonGiaHoaHongPT)
VALUES(@MaLuongMoi,@NVLuong,@LucGhi,NULL,@LuongMoi,@GiaMoi);
    SET STATISTICS IO OFF; SET STATISTICS TIME OFF;
IF (SELECT COUNT_BIG(*) FROM dbo.LICH_SU_LUONG WHERE MaNV=@NVLuong AND TuLuc=@LucGhi
    AND DenLuc IS NULL AND LuongCoBan=@LuongMoi AND DonGiaHoaHongPT=@GiaMoi)<>1
    OR (SELECT COUNT_BIG(*) FROM dbo.LICH_SU_LUONG WHERE MaNV=@NVLuong AND DenLuc=@LucGhi)<>1
    THROW 51608,N''Đổi lương không thành công.'',1;
SELECT MaNV,TuLuc,DenLuc,LuongCoBan,DonGiaHoaHongPT FROM dbo.LICH_SU_LUONG
WHERE MaNV=@NVLuong AND (TuLuc=@LucGhi OR DenLuc=@LucGhi) ORDER BY TuLuc;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    SET STATISTICS IO OFF; SET STATISTICS TIME OFF;
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;',
N'IF @NVLuong IS NULL THROW 51606,N''Không tìm được HLV an toàn để đổi lương.'',1;
DECLARE @LuongMoi decimal(18,2),@GiaMoi decimal(18,2),
        @MaLuongMoi varchar(20)=''L4''+LEFT(REPLACE(CONVERT(varchar(36),NEWID()),''-'',''''),18);
BEGIN TRY
    BEGIN TRANSACTION;
    IF @Do=1 BEGIN SET STATISTICS IO ON; SET STATISTICS TIME ON; END;
SELECT @LuongMoi=LuongCoBan+100000,@GiaMoi=DonGiaHoaHongPT+10000
FROM dbo.LICH_SU_LUONG WITH(UPDLOCK,HOLDLOCK) WHERE MaNV=@NVLuong AND DenLuc IS NULL;
IF @@ROWCOUNT<>1 THROW 51607,N''Cần đúng một khoảng lương mở.'',1;
UPDATE dbo.LICH_SU_LUONG SET DenLuc=@LucGhi
WHERE MaNV=@NVLuong AND DenLuc IS NULL AND TuLuc<@LucGhi;
IF @@ROWCOUNT<>1 THROW 51607,N''Mốc đổi lương không hợp lệ.'',1;
INSERT dbo.LICH_SU_LUONG(MaLuong,MaNV,TuLuc,DenLuc,LuongCoBan,DonGiaHoaHongPT)
VALUES(@MaLuongMoi,@NVLuong,@LucGhi,NULL,@LuongMoi,@GiaMoi);

EXEC dbo.usp_NS_KiemTraBaoPhu @MaNV=@NVLuong;
    SET STATISTICS IO OFF; SET STATISTICS TIME OFF;
IF (SELECT COUNT_BIG(*) FROM dbo.LICH_SU_LUONG WHERE MaNV=@NVLuong AND TuLuc=@LucGhi
    AND DenLuc IS NULL AND LuongCoBan=@LuongMoi AND DonGiaHoaHongPT=@GiaMoi)<>1
    OR (SELECT COUNT_BIG(*) FROM dbo.LICH_SU_LUONG WHERE MaNV=@NVLuong AND DenLuc=@LucGhi)<>1
    THROW 51608,N''Đổi lương không thành công.'',1;
SELECT MaNV,TuLuc,DenLuc,LuongCoBan,DonGiaHoaHongPT FROM dbo.LICH_SU_LUONG
WHERE MaNV=@NVLuong AND (TuLuc=@LucGhi OR DenLuc=@LucGhi) ORDER BY TuLuc;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    SET STATISTICS IO OFF; SET STATISTICS TIME OFF;
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;');

DECLARE @DinhNghia nvarchar(1000)=N'@Moc date,@Thang date,@CN varchar(20),@CNHoaHong varchar(20),
  @SDT varchar(15),@CCCD varchar(20),@HVHetHan varchar(20),@LucGhi datetime2(0),
  @NVDC varchar(20),@CNDich varchar(20),@CVDC nvarchar(40),@NVLuong varchar(20),
  @Do bit,@Json nvarchar(max) OUTPUT';
DECLARE @OldDb nvarchar(100)=N'USE [FitLifeHub_BCNF_Old]; ',
        @NewDb nvarchar(100)=N'USE [FitLifeHub_Physical_New]; ';
DECLARE @i int=0,@Ma varchar(20),@Ten nvarchar(200),@Loai char(1),
        @O nvarchar(max),@N nvarchar(max),@Cmd nvarchar(max),@Json nvarchar(max),
        @JO nvarchar(max),@JN nvarchar(max),@Lan int,@Do bit;

IF @Chay='CHECK'
BEGIN
    DECLARE @Dem TABLE (Bang sysname, BCNF bigint, Physical bigint);
    INSERT @Dem VALUES
    (N'HOI_VIEN',(SELECT COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.HOI_VIEN),(SELECT COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.HOI_VIEN)),
    (N'NHAN_VIEN',(SELECT COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.NHAN_VIEN),(SELECT COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.NHAN_VIEN)),
    (N'LICH_SU_CONG_TAC',(SELECT COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.LICH_SU_CONG_TAC),(SELECT COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.LICH_SU_CONG_TAC)),
    (N'LICH_SU_LUONG',(SELECT COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.LICH_SU_LUONG),(SELECT COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.LICH_SU_LUONG)),
    (N'HOA_DON',(SELECT COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.HOA_DON),(SELECT COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.HOA_DON)),
    (N'CT_HOA_DON',(SELECT COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.CT_HOA_DON),(SELECT COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.CT_HOA_DON)),
    (N'DANG_KY_GOI',(SELECT COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.DANG_KY_GOI),(SELECT COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.DANG_KY_GOI)),
    (N'CHECK_IN',(SELECT COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.CHECK_IN),(SELECT COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.CHECK_IN)),
    (N'LICH_HEN_PT',(SELECT COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.LICH_HEN_PT),(SELECT COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.LICH_HEN_PT)),
    (N'CHI_NHANH',(SELECT COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.CHI_NHANH),(SELECT COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.CHI_NHANH)),
    (N'CUA_KIEM_SOAT',(SELECT COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.CUA_KIEM_SOAT),(SELECT COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.CUA_KIEM_SOAT)),
    (N'GOI_DICH_VU',(SELECT COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.GOI_DICH_VU),(SELECT COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.GOI_DICH_VU)),
    (N'SAN_PHAM_BAN_LE',(SELECT COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.SAN_PHAM_BAN_LE),(SELECT COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.SAN_PHAM_BAN_LE)),
    (N'TON_KHO',(SELECT COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.TON_KHO),(SELECT COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.TON_KHO));

    SELECT Bang,BCNF,Physical,CASE WHEN BCNF=Physical AND BCNF>0 THEN 'PASS' ELSE 'FAIL' END AS KetQua
    FROM @Dem ORDER BY Bang;
    SELECT (SELECT COUNT(*) FROM FitLifeHub_BCNF_Old.sys.tables WHERE is_ms_shipped=0) AS SoBangOLD,
           (SELECT COUNT(*) FROM FitLifeHub_Physical_New.sys.tables WHERE is_ms_shipped=0) AS SoBangNEW,
           (SELECT COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.LICH_HEN_PT
            WHERE TrangThai=N'Đã hoàn thành'
              AND (DonGiaHoaHongSnapshot IS NULL OR MaCongTacSnapshot IS NULL)) AS ThieuSnapshot;
    DECLARE @KQ TABLE(Ma varchar(20),Ten nvarchar(200),DongOLD bigint,DongNEW bigint,KetQua varchar(4));
    WHILE EXISTS(SELECT 1 FROM @Jobs WHERE STT>@i AND Loai='R')
    BEGIN
        SELECT TOP(1) @i=STT,@Ma=Ma,@Ten=Ten,@O=OldSQL,@N=NewSQL
        FROM @Jobs WHERE STT>@i AND Loai='R' ORDER BY STT;
        SET @Cmd=@OldDb+N'SELECT @Json=('+@O+N' FOR JSON PATH,INCLUDE_NULL_VALUES);';
        SET @JO=NULL; SET @JN=NULL;
        EXEC sys.sp_executesql @Cmd,@DinhNghia,
            @Moc,@Thang,@CN,@CNHoaHong,@SDT,@CCCD,@HVHetHan,@LucGhi,@NVDC,@CNDich,@CVDC,@NVLuong,0,@JO OUTPUT;
        SET @Cmd=@NewDb+N'SELECT @Json=('+@N+N' FOR JSON PATH,INCLUDE_NULL_VALUES);';
        EXEC sys.sp_executesql @Cmd,@DinhNghia,
            @Moc,@Thang,@CN,@CNHoaHong,@SDT,@CCCD,@HVHetHan,@LucGhi,@NVDC,@CNDich,@CVDC,@NVLuong,0,@JN OUTPUT;
        SET @JO=COALESCE(@JO,N'[]'); SET @JN=COALESCE(@JN,N'[]');
        INSERT @KQ SELECT @Ma,@Ten,(SELECT COUNT_BIG(*) FROM OPENJSON(@JO)),
            (SELECT COUNT_BIG(*) FROM OPENJSON(@JN)),
            CASE WHEN DATALENGTH(@JO)=DATALENGTH(@JN)
                      AND HASHBYTES('SHA2_256',@JO)=HASHBYTES('SHA2_256',@JN)
                      AND @JO<>N'[]' THEN 'PASS' ELSE 'FAIL' END;
        IF EXISTS(SELECT 1 FROM @KQ WHERE Ma=@Ma AND KetQua='FAIL')
            SELECT @Ma AS Ma,@JO AS OLD_JSON,@JN AS NEW_JSON;
    END;
    SELECT * FROM @KQ ORDER BY Ma;
    SELECT CASE WHEN EXISTS(SELECT 1 FROM @KQ WHERE KetQua='FAIL')
                  OR EXISTS(SELECT 1 FROM @Dem WHERE BCNF<>Physical OR BCNF=0)
                  OR EXISTS(SELECT 1 FROM FitLifeHub_Physical_New.dbo.LICH_HEN_PT
                            WHERE TrangThai=N'Đã hoàn thành'
                              AND (DonGiaHoaHongSnapshot IS NULL OR MaCongTacSnapshot IS NULL))
                THEN 'FAIL' ELSE 'PASS' END AS KetQuaCheck,
           @DaCai AS SoIndexDaCai, @NVDC AS NVDieuChuyen,@NVLuong AS NVDoiLuong;
    RETURN;
END;
IF @Chay NOT IN('ALL_READ','ALL_WRITE') AND NOT EXISTS(SELECT 1 FROM @Jobs WHERE Ma=@Chay)
    THROW 51620,N'Mã benchmark không hợp lệ.',1;
DECLARE @XactAbortCu bit=CASE WHEN (@@OPTIONS & 16384)=16384 THEN 1 ELSE 0 END;
SET XACT_ABORT ON;
BEGIN TRY
    WHILE EXISTS(SELECT 1 FROM @Jobs WHERE STT>@i
       AND (Ma=@Chay OR (@Chay='ALL_READ' AND Loai='R') OR (@Chay='ALL_WRITE' AND Loai='W')))
    BEGIN
        SELECT TOP(1) @i=STT,@Ma=Ma,@Ten=Ten,@Loai=Loai,@O=OldSQL,@N=NewSQL
        FROM @Jobs WHERE STT>@i
          AND (Ma=@Chay OR (@Chay='ALL_READ' AND Loai='R') OR (@Chay='ALL_WRITE' AND Loai='W'))
        ORDER BY STT;
        SET @Cmd=CASE WHEN @Muc=1 THEN @OldDb ELSE @NewDb END;
        IF @Loai='R'
            SET @Cmd=@Cmd+N'IF @Do=1 BEGIN SET STATISTICS IO ON; SET STATISTICS TIME ON; END; '
                +CASE WHEN @Muc=1 THEN @O ELSE @N END
                +N' OPTION(RECOMPILE); SET STATISTICS IO OFF; SET STATISTICS TIME OFF;';
        ELSE SET @Cmd=@Cmd+CASE WHEN @Muc=1 THEN @O ELSE @N END;
        SET @Lan=CASE WHEN @Warmup=1 THEN 0 ELSE 1 END;
        WHILE @Lan<=@Lap
        BEGIN
            SET @Do=CASE WHEN @Lan=0 THEN 0 ELSE 1 END;
            RAISERROR(N'Muc %d | %s | Lan %d (0=warmup)',0,1,@Muc,@Ma,@Lan) WITH NOWAIT;
            EXEC sys.sp_executesql @Cmd,@DinhNghia,
                @Moc,@Thang,@CN,@CNHoaHong,@SDT,@CCCD,@HVHetHan,@LucGhi,@NVDC,@CNDich,@CVDC,@NVLuong,@Do,@Json OUTPUT;
            IF @@TRANCOUNT<>0 THROW 51621,N'Giao dịch benchmark chưa đóng.',1;
            SET @Lan=@Lan+1;
        END;
    END;
    SET STATISTICS IO OFF; SET STATISTICS TIME OFF;
    IF @XactAbortCu=0 SET XACT_ABORT OFF;
    SELECT 'PASS' AS KetQua,@Muc AS Muc,@Chay AS CheDo,@@TRANCOUNT AS SoGiaoDichConMo;
END TRY
BEGIN CATCH
    SET STATISTICS IO OFF; SET STATISTICS TIME OFF;
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    IF @XactAbortCu=0 SET XACT_ABORT OFF;
    THROW;
END CATCH;
