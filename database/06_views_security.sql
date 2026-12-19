-- Indexed view phuc vu doi chieu doanh thu theo ngay va chi nhanh.
USE FitLifeHub_Physical_New;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO

IF OBJECT_ID(N'dbo.v_DoanhThuChiNhanhNgay', N'V') IS NOT NULL
   AND EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.v_DoanhThuChiNhanhNgay')
               AND name = N'CUX_v_DoanhThuChiNhanhNgay_Ngay_MaCN')
    DROP INDEX CUX_v_DoanhThuChiNhanhNgay_Ngay_MaCN ON dbo.v_DoanhThuChiNhanhNgay;
GO

CREATE OR ALTER VIEW dbo.v_DoanhThuChiNhanhNgay
WITH SCHEMABINDING
AS
    SELECT
        CONVERT(date, hd.NgayLap) AS Ngay,
        hd.MaCN,
        COUNT_BIG(*) AS SoHoaDon,
        SUM(hd.TongTien) AS TongTienHang,
        SUM(hd.GiamGia) AS TongGiamGia,
        SUM(hd.TongTien) - SUM(hd.GiamGia) AS DoanhThuThucTra
    FROM dbo.HOA_DON AS hd
    WHERE hd.TrangThai = N'Đã thanh toán'
    GROUP BY CONVERT(date, hd.NgayLap), hd.MaCN;
GO

CREATE UNIQUE CLUSTERED INDEX CUX_v_DoanhThuChiNhanhNgay_Ngay_MaCN
    ON dbo.v_DoanhThuChiNhanhNgay (Ngay, MaCN);
GO

-- So sanh bang tong hop tuong thich voi indexed view:
-- SELECT Ngay, MaCN, SoHoaDonThanhToan AS SoHoaDon, TongTienHang, TongGiamGia
-- FROM dbo.THONG_KE_DOANH_THU_NGAY WHERE Ngay BETWEEN '2025-01-01' AND '2026-12-31';
-- SELECT Ngay, MaCN, SoHoaDon, TongTienHang, TongGiamGia
-- FROM dbo.v_DoanhThuChiNhanhNgay WITH (NOEXPAND)
-- WHERE Ngay BETWEEN '2025-01-01' AND '2026-12-31';
