-- P2-TÀI-04 | KB08 và KB10 | SQL Server, một phiên SSMS.
-- Dùng bản sao dữ liệu đồng nhất. M1 = 01. M2 = 02,03,04. M3 = thêm 05,06.
-- Chạy toàn file ở M2, lưu Messages. Cài 05,06 rồi chạy lại để đo M3.
-- Bật Ctrl+M để xem Actual Execution Plan. Chạy một lượt làm nóng trước khi đo.
-- Không tắt chỉ mục, không xóa cache. Các giao dịch thử được rollback.
-- Mốc chung @LucTinh, @Nam và @MaHV có thể đặt cố định cho hai lượt đo.
-- Mẫu local: HV002006. Nếu dùng bộ dữ liệu khác, chọn một hội viên đang hoạt động
-- có chi tiêu gần ngưỡng hạng. Giữ cùng mã cho cả hai lượt.
-- Để tránh khóa dữ liệu thật, chỉ chạy trên DB thử. ROLLBACK không hoàn lại IDENTITY.
-- Mỗi lần chạy trả về cả M1 và M2 hoặc M3. Ảnh kế hoạch được lấy riêng
-- với STATISTICS XML, không tính chi phí thu thập kế hoạch vào kết quả đo.
-- M1 thực hiện nghiệp vụ bằng SQL trực tiếp. M2/M3 gọi SP và trigger thật.
-- Không so sánh chi phí ghi như thể hai bên có cùng mức kiểm soát ràng buộc.
USE FitLifeHub_Physical_New;
GO
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET QUOTED_IDENTIFIER ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
SET XACT_ABORT ON;
IF @@TRANCOUNT <> 0 OR TRY_CAST(SESSION_CONTEXT(N'IsBulkSeeding') AS int) = 1
    THROW 52500, N'Dùng phiên riêng ngoài giao dịch và chế độ nạp dữ liệu.', 1;

DROP TABLE IF EXISTS #OldDay,#NewDay,#ViewDay,#OldTop,#NewTop,#OldTier,#NewTier;
DECLARE @Muc char(2) = CASE WHEN EXISTS (
    SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.HOA_DON')
    AND name=N'IX_HOA_DON_MaHV_TrangThai_NgayLap' AND is_disabled=0) THEN 'M3' ELSE 'M2' END;
IF @Muc='M3' AND (OBJECT_ID(N'dbo.v_DoanhThuChiNhanhNgay',N'V') IS NULL OR
    (SELECT COUNT(*) FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.CT_HOA_DON')
        AND name IN (N'IX_CT_HOA_DON_Goi',N'IX_CT_HOA_DON_SP') AND is_disabled=0)<>2 OR
    NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.HOA_DON')
        AND name=N'CX_HOA_DON_NgayLap_MaHD' AND is_unique=1 AND is_disabled=0))
    THROW 52501, N'Cần triển khai đầy đủ 05 và 06 trước khi đo M3.', 1;
IF @Muc='M2' AND EXISTS (SELECT 1 FROM sys.indexes WHERE object_id IN
    (OBJECT_ID(N'dbo.HOA_DON'),OBJECT_ID(N'dbo.CT_HOA_DON')) AND index_id>0 AND is_primary_key=0 AND is_unique_constraint=0)
    THROW 52502, N'M2 cần bản vật lý trước khi thêm chỉ mục hóa đơn.', 1;

DECLARE @LucTinh datetime2(0)=SYSDATETIME(), @MaHV varchar(20)='HV002006';
DECLARE @Moc datetime2(0)=DATEADD(month,-12,@LucTinh), @SauThangDau date, @ThangNay date;
SET @SauThangDau=DATEADD(day,1,EOMONTH(@Moc));
SET @ThangNay=DATEFROMPARTS(YEAR(@LucTinh),MONTH(@LucTinh),1);
DECLARE @Nam int=YEAR(@LucTinh), @TuNgay date, @DenTruoc date;
SET @TuNgay=DATEFROMPARTS(@Nam,1,1);
SET @DenTruoc=DATEADD(year,1,@TuNgay);
DECLARE @Tu6Thang datetime2(0)=DATEADD(month,-6,@LucTinh);
DECLARE @MaCN varchar(20), @MaNV varchar(20), @MaCT varchar(20), @MaSP varchar(20), @MaGoi varchar(20);
DECLARE @GiaSP decimal(18,2), @GiaGoi decimal(18,2), @SoNgay int, @Buoi int, @Loai varchar(20);
DECLARE @MaHD varchar(20)='HD_BENCH_KB08', @MaDK varchar(20)='DK_BENCH_KB08';
SELECT TOP (1) @MaCN=c.MaCN,@MaNV=c.MaNV,@MaCT=c.MaCongTac,@MaSP=k.MaSP,@GiaSP=p.GiaBan
FROM dbo.LICH_SU_CONG_TAC c JOIN dbo.TON_KHO k ON c.MaCN=k.MaCN
JOIN dbo.SAN_PHAM_BAN_LE p ON p.MaSP=k.MaSP
WHERE c.TuLuc<=@LucTinh AND (c.DenLuc IS NULL OR c.DenLuc>@LucTinh)
  AND k.SoLuong>1 AND k.TrangThai=N'Đang bán' AND p.TrangThai=N'Đang bán'
ORDER BY c.MaCN,c.MaNV,k.MaSP;
SELECT TOP (1) @MaGoi=MaGoi,@GiaGoi=Gia,@SoNgay=ThoiHan,@Buoi=SoBuoiPT,@Loai=MaLoaiDV
FROM dbo.GOI_DICH_VU WHERE TrangThai=N'Đang bán' AND Gia>0 ORDER BY MaGoi;
IF @MaSP IS NULL OR @MaGoi IS NULL OR NOT EXISTS (
    SELECT 1 FROM dbo.HOI_VIEN WHERE MaHV=@MaHV AND TrangThai=N'Hoạt động')
    THROW 52503, N'Kiểm tra mẫu hội viên, nhân viên, gói và tồn kho.', 1;
IF EXISTS (SELECT 1 FROM dbo.HOA_DON WHERE MaHD=@MaHD) OR
   EXISTS (SELECT 1 FROM FitLifeHub_BCNF_Old.dbo.HOA_DON WHERE MaHD=@MaHD)
    THROW 52504, N'Mã thử đã tồn tại.', 1;
SELECT @Muc AS Muc,@LucTinh AS LucTinh,@MaHV AS MaHV,@MaCN AS MaCN,@MaSP AS MaSP,@MaGoi AS MaGoi;
SELECT t.name AS Bang,SUM(p.rows) AS SoDong
FROM sys.tables t JOIN sys.partitions p ON p.object_id=t.object_id AND p.index_id IN (0,1)
WHERE t.name IN ('HOA_DON','CT_HOA_DON','CHI_NHANH','HOI_VIEN','DANG_KY_GOI','THONG_KE_DOANH_THU_NGAY','CHI_TIEU_THANG_HOI_VIEN')
GROUP BY t.name;
IF (SELECT COUNT_BIG(*) FROM dbo.HOA_DON)<>(SELECT COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.HOA_DON)
 OR (SELECT COUNT_BIG(*) FROM dbo.CT_HOA_DON)<>(SELECT COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.CT_HOA_DON)
 OR (SELECT COUNT_BIG(*) FROM dbo.HOI_VIEN)<>(SELECT COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.HOI_VIEN)
    THROW 52505, N'Khối lượng dữ liệu OLD và NEW không khớp.', 1;

-- KB08-Q1. Tách riêng phép đọc xét hạng để thấy chi phí truy xuất.
DECLARE @Old decimal(18,2), @New decimal(18,2);
PRINT 'M1 KB08-Q1';
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
SELECT @Old=COALESCE(SUM(TongTien-GiamGia),0)
FROM FitLifeHub_BCNF_Old.dbo.HOA_DON
WHERE MaHV=@MaHV AND TrangThai=N'Đã thanh toán' AND NgayLap BETWEEN @Moc AND @LucTinh
OPTION (RECOMPILE);
SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
PRINT @Muc+' KB08-Q1';
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
SELECT @New=COALESCE(SUM(x.Tien),0)
FROM (
    SELECT TongChiTieuThang AS Tien FROM dbo.CHI_TIEU_THANG_HOI_VIEN
    WHERE MaHV=@MaHV AND NamThang>=CONVERT(char(6),@SauThangDau,112)
      AND NamThang<CONVERT(char(6),@ThangNay,112)
    UNION ALL
    SELECT SoTienThucTra FROM dbo.HOA_DON
    WHERE MaHV=@MaHV AND TrangThai=N'Đã thanh toán'
      AND ((NgayLap>=@Moc AND NgayLap<@SauThangDau) OR (NgayLap>=@ThangNay AND NgayLap<=@LucTinh))
) x OPTION (RECOMPILE);
SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
IF @Old<>@New THROW 52506,N'Lệch chi tiêu 12 tháng.',1;
SELECT @Old AS ChiTieu12Thang,MaHang FROM dbo.HOI_VIEN WHERE MaHV=@MaHV;

-- KB10-Q1. Cùng kết quả theo ngày và chi nhánh. OLD kiểm tra công tác
-- đúng thời điểm lập, NEW đọc dữ liệu đã được trigger kiểm tra khi ghi.
CREATE TABLE #OldDay (Ngay date,MaCN varchar(20),SoHD bigint,Tien decimal(19,2),Giam decimal(19,2),PRIMARY KEY(Ngay,MaCN));
SELECT TOP (0) * INTO #NewDay FROM #OldDay;
SELECT TOP (0) * INTO #ViewDay FROM #OldDay;
PRINT 'M1 KB10-Q1';
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
INSERT #OldDay
SELECT CONVERT(date,h.NgayLap),c.MaCN,COUNT_BIG(*),SUM(h.TongTien),SUM(h.GiamGia)
FROM FitLifeHub_BCNF_Old.dbo.HOA_DON h
JOIN FitLifeHub_BCNF_Old.dbo.LICH_SU_CONG_TAC c
  ON c.MaCongTac=h.MaCongTacLap AND c.MaNV=h.MaNVLap AND c.MaCN=h.MaCN
 AND c.TuLuc<=h.NgayLap AND (c.DenLuc IS NULL OR h.NgayLap<c.DenLuc)
WHERE h.TrangThai=N'Đã thanh toán' AND h.NgayLap>=@TuNgay AND h.NgayLap<@DenTruoc
GROUP BY CONVERT(date,h.NgayLap),c.MaCN OPTION (RECOMPILE);
SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
PRINT @Muc+' KB10-Q1';
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
INSERT #NewDay
SELECT Ngay,MaCN,SoHoaDonThanhToan,TongTienHang,TongGiamGia
FROM dbo.THONG_KE_DOANH_THU_NGAY WHERE Ngay>=@TuNgay AND Ngay<@DenTruoc OPTION (RECOMPILE);
SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
IF EXISTS (SELECT * FROM #OldDay EXCEPT SELECT * FROM #NewDay)
 OR EXISTS (SELECT * FROM #NewDay EXCEPT SELECT * FROM #OldDay)
    THROW 52507,N'Lệch doanh thu theo ngày và chi nhánh.',1;
IF @Muc='M3'
BEGIN
    PRINT 'M3 KB10-VIEW';
    SET STATISTICS IO ON;
    SET STATISTICS TIME ON;
    INSERT #ViewDay
    SELECT Ngay,MaCN,SoHoaDon,TongTienHang,TongGiamGia
    FROM dbo.v_DoanhThuChiNhanhNgay WITH (NOEXPAND)
    WHERE Ngay>=@TuNgay AND Ngay<@DenTruoc OPTION (RECOMPILE);
    SET STATISTICS TIME OFF;
    SET STATISTICS IO OFF;
    IF EXISTS (SELECT * FROM #ViewDay EXCEPT SELECT * FROM #NewDay)
     OR EXISTS (SELECT * FROM #NewDay EXCEPT SELECT * FROM #ViewDay)
        THROW 52508,N'Lệch doanh thu giữa bảng tổng hợp và Indexed View.',1;
END;
PRINT 'CHECK KB10-Q1';
SELECT COUNT(*) AS SoDong,COUNT(DISTINCT MaCN) AS ChiNhanh,SUM(SoHD) AS SoHD,SUM(Tien-Giam) AS DoanhThu FROM #NewDay;
-- So sánh chi nhánh và toàn hệ thống tại từng kỳ, dùng cùng dữ liệu đã đối chiếu.
SELECT k.Ky,k.BatDau,COALESCE(d.MaCN,'ALL') AS MaCN,SUM(d.SoHD) AS SoHD,SUM(d.Tien-d.Giam) AS DoanhThu
FROM #NewDay d CROSS APPLY (VALUES
    ('D',d.Ngay),('M',DATEFROMPARTS(YEAR(d.Ngay),MONTH(d.Ngay),1)),
    ('Q',DATEFROMPARTS(YEAR(d.Ngay),1+3*(DATEPART(quarter,d.Ngay)-1),1)),('Y',@TuNgay)
) k(Ky,BatDau)
GROUP BY GROUPING SETS ((k.Ky,k.BatDau,d.MaCN),(k.Ky,k.BatDau))
ORDER BY k.Ky,k.BatDau,d.MaCN;

-- KB10-Q2. Doanh thu gói trước giảm giá, đúng quy tắc của usp_TopGoiDoanhThu6Thang.
CREATE TABLE #OldTop (MaGoi varchar(20),TenGoi nvarchar(150),SoDong bigint,SoLuong int,DoanhThu decimal(38,4));
SELECT TOP (0) * INTO #NewTop FROM #OldTop;
PRINT 'M1 KB10-Q2';
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
INSERT #OldTop
SELECT TOP (10) g.MaGoi,g.TenGoi,COUNT_BIG(*),SUM(c.SoLuong),SUM(CAST(c.SoLuong AS decimal(18,2))*c.DonGiaBan)
FROM FitLifeHub_BCNF_Old.dbo.HOA_DON h
JOIN FitLifeHub_BCNF_Old.dbo.CT_HOA_DON c ON h.MaHD=c.MaHD
JOIN FitLifeHub_BCNF_Old.dbo.GOI_DICH_VU g ON g.MaGoi=c.MaGoi
WHERE c.MaGoi IS NOT NULL AND h.TrangThai=N'Đã thanh toán' AND h.NgayLap BETWEEN @Tu6Thang AND @LucTinh
GROUP BY g.MaGoi,g.TenGoi ORDER BY 5 DESC,g.MaGoi OPTION (RECOMPILE);
SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
PRINT @Muc+' KB10-Q2';
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
INSERT #NewTop
SELECT TOP (10) g.MaGoi,g.TenGoi,COUNT_BIG(*),SUM(c.SoLuong),SUM(c.ThanhTien)
FROM dbo.HOA_DON h JOIN dbo.CT_HOA_DON c ON h.MaHD=c.MaHD
JOIN dbo.GOI_DICH_VU g ON g.MaGoi=c.MaGoi
WHERE c.MaGoi IS NOT NULL AND h.TrangThai=N'Đã thanh toán' AND h.NgayLap BETWEEN @Tu6Thang AND @LucTinh
GROUP BY g.MaGoi,g.TenGoi ORDER BY 5 DESC,g.MaGoi OPTION (RECOMPILE);
SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
IF EXISTS (SELECT * FROM #OldTop EXCEPT SELECT * FROM #NewTop)
 OR EXISTS (SELECT * FROM #NewTop EXCEPT SELECT * FROM #OldTop)
    THROW 52509,N'Lệch top gói.',1;
SELECT * FROM #NewTop ORDER BY DoanhThu DESC,MaGoi;

-- KB10-Q3. Cả hai schema đều có MaHang. Đo cùng cách thống kê, kể cả hạng trống.
CREATE TABLE #OldTier (MaHang varchar(20),TenHang nvarchar(20),SoHV bigint,TyLe decimal(6,2));
SELECT TOP (0) * INTO #NewTier FROM #OldTier;
PRINT 'M1 KB10-Q3';
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
INSERT #OldTier
SELECT h.MaHang,h.TenHang,COUNT_BIG(v.MaHV),
    CAST(100.0*COUNT_BIG(v.MaHV)/NULLIF(SUM(COUNT_BIG(v.MaHV)) OVER(),0) AS decimal(6,2))
FROM FitLifeHub_BCNF_Old.dbo.HANG_HOI_VIEN h
LEFT JOIN FitLifeHub_BCNF_Old.dbo.HOI_VIEN v ON h.MaHang=v.MaHang
GROUP BY h.MaHang,h.TenHang,h.NguongChiTieu ORDER BY h.NguongChiTieu;
SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
PRINT @Muc+' KB10-Q3';
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
INSERT #NewTier EXEC dbo.usp_PhanBoHangHoiVien;
SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
IF EXISTS (SELECT * FROM #OldTier EXCEPT SELECT * FROM #NewTier)
 OR EXISTS (SELECT * FROM #NewTier EXCEPT SELECT * FROM #OldTier)
    THROW 52510,N'Lệch phân bố hạng.',1;
SELECT * FROM #NewTier ORDER BY SoHV DESC;

-- KB08-W. Cùng một hóa đơn hỗn hợp. OLD tính lại hạng bằng quét 12 tháng.
-- OLD không có bảng sự kiện HV05, dùng điều kiện trạng thái để chặn lặp.
DECLARE @BatDau datetime2(7), @ThoiGianUs bigint;
DECLARE @Tong decimal(18,2)=@GiaGoi+@GiaSP, @Diem int=FLOOR((@GiaGoi+@GiaSP)/100000);
DECLARE @Ton int=(SELECT SoLuong FROM dbo.TON_KHO WHERE MaCN=@MaCN AND MaSP=@MaSP);
DECLARE @DiemCu int=(SELECT DiemLoyalty FROM dbo.HOI_VIEN WHERE MaHV=@MaHV);
DECLARE @HangCu varchar(20)=(SELECT MaHang FROM dbo.HOI_VIEN WHERE MaHV=@MaHV);
DECLARE @HangMoi varchar(20)=(SELECT TOP(1) MaHang FROM dbo.HANG_HOI_VIEN
    WHERE NguongChiTieu<=@Old+@Tong ORDER BY NguongChiTieu DESC);
DECLARE @Dong dbo.TVP_DongHoaDon;
INSERT @Dong VALUES (1,@MaGoi,NULL,1,@GiaGoi),(2,NULL,@MaSP,1,@GiaSP);
IF NOT EXISTS (SELECT 1 FROM FitLifeHub_BCNF_Old.dbo.TON_KHO WHERE MaCN=@MaCN AND MaSP=@MaSP AND SoLuong=@Ton)
 OR NOT EXISTS (SELECT 1 FROM FitLifeHub_BCNF_Old.dbo.HOI_VIEN WHERE MaHV=@MaHV AND DiemLoyalty=@DiemCu AND MaHang=@HangCu)
    THROW 52511,N'Tồn kho hoặc hồ sơ mẫu khác nhau.',1;
BEGIN TRY
    BEGIN TRAN;
    PRINT 'M1 KB08-PAY';
    SET STATISTICS IO ON;
    SET STATISTICS TIME ON;
    SET @BatDau=SYSDATETIME();
    INSERT FitLifeHub_BCNF_Old.dbo.HOA_DON (MaHD,MaHV,MaCN,MaNVLap,MaCongTacLap,NgayLap,HinhThucThanhToan)
    VALUES (@MaHD,@MaHV,@MaCN,@MaNV,@MaCT,@LucTinh,N'Tiền mặt');
    INSERT FitLifeHub_BCNF_Old.dbo.CT_HOA_DON (MaHD,MaCTHD,MaGoi,MaSP,SoLuong,DonGiaBan)
    SELECT @MaHD,MaCTHD,MaGoi,MaSP,SoLuong,DonGiaBan FROM @Dong;
    INSERT FitLifeHub_BCNF_Old.dbo.DANG_KY_GOI (MaDK,MaHD,MaCTHD,NgayBatDau,NgayKetThuc,SoBuoiPTConLai)
    VALUES (@MaDK,@MaHD,1,@LucTinh,DATEADD(day,COALESCE(@SoNgay,0),@LucTinh),@Buoi);
    UPDATE FitLifeHub_BCNF_Old.dbo.TON_KHO SET SoLuong=SoLuong-1
    WHERE MaCN=@MaCN AND MaSP=@MaSP AND SoLuong>0 AND TrangThai=N'Đang bán';
    IF @@ROWCOUNT<>1 THROW 52512,N'Không đủ tồn.',1;
    INSERT FitLifeHub_BCNF_Old.dbo.LICH_SU_TON_KHO
        (MaCN,MaSP,LoaiBienDong,SoLuongThayDoi,SoLuongSauBienDong,MaChungTu,MaNVThucHien)
    VALUES (@MaCN,@MaSP,N'Xuất bán',-1,@Ton-1,@MaHD,@MaNV);
    UPDATE FitLifeHub_BCNF_Old.dbo.HOA_DON SET TongTien=@Tong,TrangThai=N'Đã thanh toán'
    WHERE MaHD=@MaHD AND TrangThai=N'Chờ thanh toán';
    IF @@ROWCOUNT<>1 THROW 52513,N'Thanh toán lặp.',1;
    UPDATE v SET DiemLoyalty=DiemLoyalty+@Diem,MaHang=t.MaHang
    FROM FitLifeHub_BCNF_Old.dbo.HOI_VIEN v
    CROSS APPLY (SELECT SUM(TongTien-GiamGia) AS Tien FROM FitLifeHub_BCNF_Old.dbo.HOA_DON
        WHERE MaHV=@MaHV AND TrangThai=N'Đã thanh toán' AND NgayLap BETWEEN @Moc AND @LucTinh) s
    CROSS APPLY (SELECT TOP(1) MaHang FROM FitLifeHub_BCNF_Old.dbo.HANG_HOI_VIEN
        WHERE NguongChiTieu<=s.Tien ORDER BY NguongChiTieu DESC)t WHERE v.MaHV=@MaHV;
    SET @ThoiGianUs=DATEDIFF_BIG(microsecond,@BatDau,SYSDATETIME());
    SET STATISTICS TIME OFF;
    SET STATISTICS IO OFF;
    SELECT 'M1 KB08-PAY' AS GiaoDich,@ThoiGianUs AS ThoiGianUs;
    IF NOT EXISTS (SELECT 1 FROM FitLifeHub_BCNF_Old.dbo.HOI_VIEN
        WHERE MaHV=@MaHV AND MaHang=@HangMoi AND DiemLoyalty=@DiemCu+@Diem)
        THROW 52514,N'M1 sai điểm hoặc hạng sau thanh toán.',1;
    PRINT 'M1 KB08-REFUND';
    SET STATISTICS IO ON;
    SET STATISTICS TIME ON;
    SET @BatDau=SYSDATETIME();
    UPDATE FitLifeHub_BCNF_Old.dbo.HOA_DON SET TrangThai=N'Đã hoàn tiền'
    WHERE MaHD=@MaHD AND TrangThai=N'Đã thanh toán';
    IF @@ROWCOUNT<>1 THROW 52515,N'Không thể hoàn tiền.',1;
    UPDATE FitLifeHub_BCNF_Old.dbo.DANG_KY_GOI SET TrangThai=N'Đã hủy' WHERE MaHD=@MaHD;
    UPDATE FitLifeHub_BCNF_Old.dbo.TON_KHO SET SoLuong=SoLuong+1 WHERE MaCN=@MaCN AND MaSP=@MaSP;
    INSERT FitLifeHub_BCNF_Old.dbo.LICH_SU_TON_KHO
        (MaCN,MaSP,LoaiBienDong,SoLuongThayDoi,SoLuongSauBienDong,MaChungTu)
    VALUES (@MaCN,@MaSP,N'Hoàn trả',1,@Ton,@MaHD);
    UPDATE v SET DiemLoyalty=DiemLoyalty-@Diem,MaHang=t.MaHang
    FROM FitLifeHub_BCNF_Old.dbo.HOI_VIEN v
    CROSS APPLY (SELECT COALESCE(SUM(TongTien-GiamGia),0) AS Tien FROM FitLifeHub_BCNF_Old.dbo.HOA_DON
        WHERE MaHV=@MaHV AND TrangThai=N'Đã thanh toán' AND NgayLap BETWEEN @Moc AND @LucTinh) s
    CROSS APPLY (SELECT TOP(1) MaHang FROM FitLifeHub_BCNF_Old.dbo.HANG_HOI_VIEN
        WHERE NguongChiTieu<=s.Tien ORDER BY NguongChiTieu DESC)t WHERE v.MaHV=@MaHV;
    SET @ThoiGianUs=DATEDIFF_BIG(microsecond,@BatDau,SYSDATETIME());
    SET STATISTICS TIME OFF;
    SET STATISTICS IO OFF;
    SELECT 'M1 KB08-REFUND' AS GiaoDich,@ThoiGianUs AS ThoiGianUs;
    IF NOT EXISTS (SELECT 1 FROM FitLifeHub_BCNF_Old.dbo.HOI_VIEN WHERE MaHV=@MaHV AND MaHang=@HangCu AND DiemLoyalty=@DiemCu)
        THROW 52516,N'M1 sai điểm hoặc hạng sau hoàn tiền.',1;
    UPDATE FitLifeHub_BCNF_Old.dbo.HOA_DON SET TrangThai=N'Đã hoàn tiền'
    WHERE MaHD=@MaHD AND TrangThai=N'Đã thanh toán';
    IF @@ROWCOUNT<>0 THROW 52521,N'M1 không chặn hoàn tiền lặp.',1;
    ROLLBACK;

    BEGIN TRAN;
    PRINT 'M1 KB08-CANCEL';
    SET STATISTICS IO ON;
    SET STATISTICS TIME ON;
    SET @BatDau=SYSDATETIME();
    INSERT FitLifeHub_BCNF_Old.dbo.HOA_DON (MaHD,MaHV,MaCN,MaNVLap,MaCongTacLap,NgayLap,HinhThucThanhToan)
    VALUES (@MaHD,@MaHV,@MaCN,@MaNV,@MaCT,@LucTinh,N'Tiền mặt');
    INSERT FitLifeHub_BCNF_Old.dbo.CT_HOA_DON (MaHD,MaCTHD,MaGoi,MaSP,SoLuong,DonGiaBan)
    SELECT @MaHD,MaCTHD,MaGoi,MaSP,SoLuong,DonGiaBan FROM @Dong;
    UPDATE FitLifeHub_BCNF_Old.dbo.HOA_DON SET TongTien=@Tong,TrangThai=N'Đã hủy'
    WHERE MaHD=@MaHD AND TrangThai=N'Chờ thanh toán';
    IF @@ROWCOUNT<>1 THROW 52522,N'M1 hủy sai trạng thái.',1;
    SET @ThoiGianUs=DATEDIFF_BIG(microsecond,@BatDau,SYSDATETIME());
    SET STATISTICS TIME OFF;
    SET STATISTICS IO OFF;
    SELECT 'M1 KB08-CANCEL' AS GiaoDich,@ThoiGianUs AS ThoiGianUs;
    ROLLBACK;

    BEGIN TRAN;
    PRINT @Muc+' KB08-PAY';
    SET STATISTICS IO ON;
    SET STATISTICS TIME ON;
    SET @BatDau=SYSDATETIME();
    EXEC dbo.usp_LapVaThanhToanHoaDon @MaHD,@MaHV,@MaNV,@MaCN,@MaCT,N'Tiền mặt',0,@Dong;
    SET @ThoiGianUs=DATEDIFF_BIG(microsecond,@BatDau,SYSDATETIME());
    SET STATISTICS TIME OFF;
    SET STATISTICS IO OFF;
    SELECT @Muc+' KB08-PAY' AS GiaoDich,@ThoiGianUs AS ThoiGianUs;
    IF NOT EXISTS (SELECT 1 FROM dbo.HOI_VIEN WHERE MaHV=@MaHV AND MaHang=@HangMoi
        AND DiemLoyalty=@DiemCu+@Diem AND ChiTieu12ThangHienTai=@Old+@Tong)
     OR NOT EXISTS (SELECT 1 FROM dbo.DANG_KY_GOI WHERE MaHD=@MaHD AND TrangThai=N'Hoạt động')
     OR NOT EXISTS (SELECT 1 FROM dbo.TON_KHO WHERE MaCN=@MaCN AND MaSP=@MaSP AND SoLuong=@Ton-1)
        THROW 52517,N'NEW sai trạng thái sau thanh toán.',1;
    PRINT @Muc+' KB08-REFUND';
    SET STATISTICS IO ON;
    SET STATISTICS TIME ON;
    SET @BatDau=SYSDATETIME();
    EXEC dbo.usp_HoanTienHoaDon @MaHD;
    SET @ThoiGianUs=DATEDIFF_BIG(microsecond,@BatDau,SYSDATETIME());
    SET STATISTICS TIME OFF;
    SET STATISTICS IO OFF;
    SELECT @Muc+' KB08-REFUND' AS GiaoDich,@ThoiGianUs AS ThoiGianUs;
    IF NOT EXISTS (SELECT 1 FROM dbo.HOI_VIEN WHERE MaHV=@MaHV AND MaHang=@HangCu
        AND DiemLoyalty=@DiemCu AND ChiTieu12ThangHienTai=@Old)
     OR NOT EXISTS (SELECT 1 FROM dbo.DANG_KY_GOI WHERE MaHD=@MaHD AND TrangThai=N'Đã hủy')
     OR NOT EXISTS (SELECT 1 FROM dbo.TON_KHO WHERE MaCN=@MaCN AND MaSP=@MaSP AND SoLuong=@Ton)
     OR (SELECT COUNT(*) FROM dbo.LICH_SU_DIEM_HANG WHERE MaHD=@MaHD)<>2
     OR (SELECT COUNT(*) FROM dbo.LICH_SU_TON_KHO WHERE MaChungTu=@MaHD AND LoaiBienDong=N'Hoàn trả')<>1
        THROW 52518,N'NEW sai trạng thái sau hoàn tiền.',1;
    -- HV05. Procedure tự rollback giao dịch ngoài khi chặn hoàn lặp.
    BEGIN TRY
        EXEC dbo.usp_HoanTienHoaDon @MaHD;
        THROW 52519,N'Hoàn lặp không bị chặn.',1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER()<>52010 THROW;
        IF XACT_STATE()<>0 ROLLBACK;
    END CATCH;
    -- Hủy khi chưa thanh toán. Không phát sinh điểm, doanh thu hoặc xuất kho.
    BEGIN TRAN;
    PRINT @Muc+' KB08-CANCEL';
    SET STATISTICS IO ON;
    SET STATISTICS TIME ON;
    SET @BatDau=SYSDATETIME();
    INSERT dbo.HOA_DON (MaHD,MaHV,MaCN,MaNVLap,MaCongTacLap,HinhThucThanhToan)
    VALUES (@MaHD,@MaHV,@MaCN,@MaNV,@MaCT,N'Tiền mặt');
    INSERT dbo.CT_HOA_DON (MaHD,MaCTHD,MaGoi,MaSP,SoLuong,DonGiaBan)
    SELECT @MaHD,MaCTHD,MaGoi,MaSP,SoLuong,DonGiaBan FROM @Dong;
    UPDATE dbo.HOA_DON SET TrangThai=N'Đã hủy' WHERE MaHD=@MaHD AND TrangThai=N'Chờ thanh toán';
    IF @@ROWCOUNT<>1 THROW 52520,N'Hủy sai trạng thái.',1;
    SET @ThoiGianUs=DATEDIFF_BIG(microsecond,@BatDau,SYSDATETIME());
    SET STATISTICS TIME OFF;
    SET STATISTICS IO OFF;
    SELECT @Muc+' KB08-CANCEL' AS GiaoDich,@ThoiGianUs AS ThoiGianUs;
    IF EXISTS (SELECT 1 FROM dbo.LICH_SU_DIEM_HANG WHERE MaHD=@MaHD)
       OR EXISTS (SELECT 1 FROM dbo.LICH_SU_TON_KHO WHERE MaChungTu=@MaHD)
        THROW 52520,N'Hủy sai trạng thái hoặc phát sinh giao dịch.',1;
    ROLLBACK;
    SELECT @Muc AS Muc,N'PASS' AS KetQua,@HangCu AS HangTruoc,@HangMoi AS HangSauThanhToan,@Tong AS SoTien;
END TRY
BEGIN CATCH
    SET STATISTICS TIME OFF;
    SET STATISTICS IO OFF;
    IF XACT_STATE()<>0 ROLLBACK;
    THROW;
END CATCH;
DROP TABLE #OldDay,#NewDay,#ViewDay,#OldTop,#NewTop,#OldTier,#NewTier;
GO
