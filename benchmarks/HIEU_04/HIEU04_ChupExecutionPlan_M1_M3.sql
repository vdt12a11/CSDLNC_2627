/*
HIEU-04: CHỤP 8 ACTUAL EXECUTION PLAN (M1 và M3)
Trong SSMS: Ctrl+M, sau đó F5 chạy TOÀN BỘ file một lần.
Có 8 truy vấn SELECT, không có SELECT kiểm tra đầu vào.
Mỗi SELECT có tên ảnh trong comment đầu tiên.
M1: 4 đồ thị đầu. M3: 4 đồ thị sau.
Không sửa dữ liệu, không cài/gỡ index, không đo lại IO/TIME.
Mẫu/dates đồng nhất với benchmark đã chạy: HV000020, CN01,
2026-11-01, tháng 06/2026, hoa hồng toàn hệ thống.
Nếu cần chụp từng ảnh: chọn từ USE tới OPTION(RECOMPILE) của truy vấn đó,
nhấn F5. Không chọn nhiều khối trùng tên biến nếu thiếu GO.
*/
SET NOCOUNT ON;
SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

-- 01. HIEU04_KB06_Q2b_M1.png
USE [FitLifeHub_BCNF_Old];
DECLARE @Moc date='2026-11-01',
        @Thang date='2026-06-01',
        @HVHetHan varchar(20)='HV000020',
        @CN varchar(20)='CN01',
        @CNHoaHong varchar(20)=NULL;
PRINT N'01 | HIEU04_KB06_Q2b_M1.png';
SELECT /* 01 | HIEU04_KB06_Q2b_M1.png */ d.MaDK,hv.MaHV,ct.MaGoi AS MaGoi,d.NgayBatDau,d.NgayKetThuc
FROM dbo.DANG_KY_GOI d
JOIN dbo.HOA_DON hd ON hd.MaHD=d.MaHD
JOIN dbo.CT_HOA_DON ct ON ct.MaHD=d.MaHD AND ct.MaCTHD=d.MaCTHD
JOIN dbo.HOI_VIEN hv ON hv.MaHV=hd.MaHV
WHERE d.TrangThai=N'Hoạt động' AND hv.TrangThai=N'Hoạt động'
  AND d.NgayBatDau<=@Moc AND d.NgayKetThuc>=@Moc AND d.NgayKetThuc<DATEADD(DAY,30,@Moc) AND hv.MaHV=@HVHetHan
ORDER BY d.NgayKetThuc,d.MaDK
OPTION(RECOMPILE);
GO

-- 02. HIEU04_KB06_Q3_M1.png
USE [FitLifeHub_BCNF_Old];
DECLARE @Moc date='2026-11-01',
        @Thang date='2026-06-01',
        @HVHetHan varchar(20)='HV000020',
        @CN varchar(20)='CN01',
        @CNHoaHong varchar(20)=NULL;
PRINT N'02 | HIEU04_KB06_Q3_M1.png';
SELECT /* 02 | HIEU04_KB06_Q3_M1.png */ COUNT_BIG(*) AS SoHoiVien
FROM dbo.HOI_VIEN hv
WHERE hv.TrangThai=N'Hoạt động' AND hv.NgayDangKy<=@Moc
  AND NOT EXISTS (
    SELECT 1 FROM dbo.CHECK_IN c
    WHERE c.MaHV=hv.MaHV AND c.ThoiGianVao>=DATEADD(DAY,-30,@Moc)
      AND c.ThoiGianVao<@Moc
  )
OPTION(RECOMPILE);
GO

-- 03. HIEU04_KB07_Q1_M1.png
USE [FitLifeHub_BCNF_Old];
DECLARE @Moc date='2026-11-01',
        @Thang date='2026-06-01',
        @HVHetHan varchar(20)='HV000020',
        @CN varchar(20)='CN01',
        @CNHoaHong varchar(20)=NULL;
PRINT N'03 | HIEU04_KB07_Q1_M1.png';
SELECT /* 03 | HIEU04_KB07_Q1_M1.png */ n.MaNV,n.HoTen,c.MaCN,c.ChucVu,c.TuLuc,c.DenLuc
FROM dbo.LICH_SU_CONG_TAC c
JOIN dbo.NHAN_VIEN n ON n.MaNV=c.MaNV
WHERE c.MaCN=@CN AND c.TuLuc<=@Moc
  AND (c.DenLuc IS NULL OR @Moc<c.DenLuc)
ORDER BY n.MaNV,c.TuLuc
OPTION(RECOMPILE);
GO

-- 04. HIEU04_KB07_Q3_M1.png
USE [FitLifeHub_BCNF_Old];
DECLARE @Moc date='2026-11-01',
        @Thang date='2026-06-01',
        @HVHetHan varchar(20)='HV000020',
        @CN varchar(20)='CN01',
        @CNHoaHong varchar(20)=NULL;
PRINT N'04 | HIEU04_KB07_Q3_M1.png';
SELECT /* 04 | HIEU04_KB07_Q3_M1.png */ h.MaHLV,h.MaCN,COUNT_BIG(*) AS SoBuoi,
       SUM(l.DonGiaHoaHongPT) AS HoaHong,COUNT_BIG(h.DiemDanhGia) AS SoDanhGia,
       AVG(CONVERT(decimal(9,2),h.DiemDanhGia)) AS DiemTB
FROM dbo.LICH_HEN_PT h
JOIN dbo.LICH_SU_CONG_TAC c ON c.MaNV=h.MaHLV AND c.MaCN=h.MaCN
  AND c.ChucVu=N'HLV' AND c.TuLuc<=h.BatDau
  AND (c.DenLuc IS NULL OR h.KetThuc<=c.DenLuc)
JOIN dbo.LICH_SU_LUONG l ON l.MaNV=h.MaHLV AND l.TuLuc<=h.BatDau
  AND (l.DenLuc IS NULL OR h.BatDau<l.DenLuc)
WHERE h.TrangThai=N'Đã hoàn thành' AND h.BatDau>=@Thang
  AND h.BatDau<DATEADD(MONTH,1,@Thang)
  AND (@CNHoaHong IS NULL OR h.MaCN=@CNHoaHong)
GROUP BY h.MaHLV,h.MaCN
ORDER BY h.MaHLV,h.MaCN
OPTION(RECOMPILE);
GO

-- 05. HIEU04_KB06_Q2b_M3.png
USE [FitLifeHub_Physical_New];
DECLARE @Moc date='2026-11-01',
        @Thang date='2026-06-01',
        @HVHetHan varchar(20)='HV000020',
        @CN varchar(20)='CN01',
        @CNHoaHong varchar(20)=NULL;
PRINT N'05 | HIEU04_KB06_Q2b_M3.png';
SELECT /* 05 | HIEU04_KB06_Q2b_M3.png */ d.MaDK,hv.MaHV,d.MaGoi AS MaGoi,d.NgayBatDau,d.NgayKetThuc
FROM dbo.DANG_KY_GOI d
JOIN dbo.HOI_VIEN hv ON hv.MaHV=d.MaHV
WHERE d.TrangThai=N'Hoạt động' AND hv.TrangThai=N'Hoạt động'
  AND d.NgayBatDau<=@Moc AND d.NgayKetThuc>=@Moc AND d.NgayKetThuc<DATEADD(DAY,30,@Moc) AND hv.MaHV=@HVHetHan
ORDER BY d.NgayKetThuc,d.MaDK
OPTION(RECOMPILE);
GO

-- 06. HIEU04_KB06_Q3_M3.png
USE [FitLifeHub_Physical_New];
DECLARE @Moc date='2026-11-01',
        @Thang date='2026-06-01',
        @HVHetHan varchar(20)='HV000020',
        @CN varchar(20)='CN01',
        @CNHoaHong varchar(20)=NULL;
PRINT N'06 | HIEU04_KB06_Q3_M3.png';
SELECT /* 06 | HIEU04_KB06_Q3_M3.png */ COUNT_BIG(*) AS SoHoiVien
FROM dbo.HOI_VIEN hv
WHERE hv.TrangThai=N'Hoạt động' AND hv.NgayDangKy<=@Moc
  AND NOT EXISTS (
    SELECT 1 FROM dbo.CHECK_IN c
    WHERE c.MaHV=hv.MaHV AND c.ThoiGianVao>=DATEADD(DAY,-30,@Moc)
      AND c.ThoiGianVao<@Moc
  )
OPTION(RECOMPILE);
GO

-- 07. HIEU04_KB07_Q1_M3.png
USE [FitLifeHub_Physical_New];
DECLARE @Moc date='2026-11-01',
        @Thang date='2026-06-01',
        @HVHetHan varchar(20)='HV000020',
        @CN varchar(20)='CN01',
        @CNHoaHong varchar(20)=NULL;
PRINT N'07 | HIEU04_KB07_Q1_M3.png';
SELECT /* 07 | HIEU04_KB07_Q1_M3.png */ n.MaNV,n.HoTen,c.MaCN,c.ChucVu,c.TuLuc,c.DenLuc
FROM dbo.LICH_SU_CONG_TAC c
JOIN dbo.NHAN_VIEN n ON n.MaNV=c.MaNV
WHERE c.MaCN=@CN AND c.TuLuc<=@Moc
  AND (c.DenLuc IS NULL OR @Moc<c.DenLuc)
ORDER BY n.MaNV,c.TuLuc
OPTION(RECOMPILE);
GO

-- 08. HIEU04_KB07_Q3_M3.png
USE [FitLifeHub_Physical_New];
DECLARE @Moc date='2026-11-01',
        @Thang date='2026-06-01',
        @HVHetHan varchar(20)='HV000020',
        @CN varchar(20)='CN01',
        @CNHoaHong varchar(20)=NULL;
PRINT N'08 | HIEU04_KB07_Q3_M3.png';
SELECT /* 08 | HIEU04_KB07_Q3_M3.png */ h.MaHLV,h.MaCN,COUNT_BIG(*) AS SoBuoi,
       SUM(h.DonGiaHoaHongSnapshot) AS HoaHong,COUNT_BIG(h.DiemDanhGia) AS SoDanhGia,
       AVG(CONVERT(decimal(9,2),h.DiemDanhGia)) AS DiemTB
FROM dbo.LICH_HEN_PT h
WHERE h.TrangThai=N'Đã hoàn thành' AND h.BatDau>=@Thang
  AND h.BatDau<DATEADD(MONTH,1,@Thang)
  AND (@CNHoaHong IS NULL OR h.MaCN=@CNHoaHong)
GROUP BY h.MaHLV,h.MaCN
ORDER BY h.MaHLV,h.MaCN
OPTION(RECOMPILE);
GO
