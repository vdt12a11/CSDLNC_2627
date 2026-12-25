-- Chay tren FitLifeHub_Physical_New sau khi chay schema, trigger va seed/backfill.
USE FitLifeHub_Physical_New;
GO
SET NOCOUNT ON;

IF OBJECT_ID('tempdb..#IntegrityErrors') IS NOT NULL DROP TABLE #IntegrityErrors;
CREATE TABLE #IntegrityErrors (
    PhamVi NVARCHAR(50) NOT NULL DEFAULT N'Hóa đơn',
    KiemTra NVARCHAR(120) NOT NULL,
    SoLoi BIGINT NOT NULL
);
DECLARE @AsOf DATETIME2(0) = SYSDATETIME();

INSERT #IntegrityErrors (KiemTra, SoLoi)
SELECT N'Hoa don va tong cac dong chi tiet khong khop', COUNT_BIG(*)
FROM dbo.HOA_DON hd
OUTER APPLY (SELECT SUM(ct.ThanhTien) AS Tong FROM dbo.CT_HOA_DON ct WHERE ct.MaHD = hd.MaHD) ct
WHERE COALESCE(ct.Tong, 0) <> hd.TongTien;

INSERT #IntegrityErrors (KiemTra, SoLoi)
SELECT N'Hoa don da xu ly khong co chi tiet', COUNT_BIG(*)
FROM dbo.HOA_DON hd
WHERE hd.TrangThai <> N'Chờ thanh toán'
  AND NOT EXISTS (SELECT 1 FROM dbo.CT_HOA_DON ct WHERE ct.MaHD = hd.MaHD);

INSERT #IntegrityErrors (KiemTra, SoLoi)
SELECT N'Hoa don lap truoc ngay dang ky hoi vien', COUNT_BIG(*)
FROM dbo.HOA_DON hd
JOIN dbo.HOI_VIEN hv ON hv.MaHV = hd.MaHV
WHERE hd.NgayLap < CONVERT(DATETIME2(0), hv.NgayDangKy);

INSERT #IntegrityErrors (KiemTra, SoLoi)
SELECT N'Dong chi tiet khong chon dung mot MaGoi/MaSP', COUNT_BIG(*)
FROM dbo.CT_HOA_DON
WHERE NOT ((MaGoi IS NOT NULL AND MaSP IS NULL) OR (MaGoi IS NULL AND MaSP IS NOT NULL));

-- Đối chiếu hai chiều ở cấp dòng. Một gói có số lượng n cần đúng n đăng ký.
INSERT #IntegrityErrors
SELECT N'Đăng ký gói', N'RB06: sai số lượng, hội viên, gói hoặc loại dịch vụ', COUNT_BIG(*)
FROM (
    SELECT ct.MaHD, ct.MaCTHD
    FROM dbo.CT_HOA_DON ct
    JOIN dbo.HOA_DON hd ON hd.MaHD = ct.MaHD
    LEFT JOIN dbo.GOI_DICH_VU g ON g.MaGoi = ct.MaGoi
    LEFT JOIN dbo.DANG_KY_GOI dk ON dk.MaHD = ct.MaHD AND dk.MaCTHD = ct.MaCTHD
    GROUP BY ct.MaHD, ct.MaCTHD, ct.MaGoi, ct.SoLuong
    HAVING COUNT_BIG(dk.MaDK) <> CASE WHEN ct.MaGoi IS NULL THEN 0 ELSE ct.SoLuong END
        OR MAX(CASE WHEN dk.MaHV <> hd.MaHV OR dk.MaGoi <> ct.MaGoi
                      OR dk.MaLoaiDV <> g.MaLoaiDV THEN 1 ELSE 0 END) = 1
) mismatches;

INSERT #IntegrityErrors
SELECT N'Kho', N'Số lượng xuất bán trừ hoàn trả không khớp trạng thái hóa đơn', COUNT_BIG(*)
FROM (
    SELECT hd.MaHD, hd.MaCN, ct.MaSP,
           SUM(CASE WHEN hd.TrangThai = N'Đã thanh toán' THEN ct.SoLuong ELSE 0 END) AS SoLuong
    FROM dbo.HOA_DON hd JOIN dbo.CT_HOA_DON ct ON ct.MaHD = hd.MaHD
    WHERE hd.TrangThai IN (N'Đã thanh toán', N'Đã hoàn tiền') AND ct.MaSP IS NOT NULL
    GROUP BY hd.MaHD, hd.MaCN, ct.MaSP
) sold
LEFT JOIN (
    SELECT MaChungTu, MaCN, MaSP, SUM(-SoLuongThayDoi) AS SoLuong
    FROM dbo.LICH_SU_TON_KHO
    WHERE LoaiBienDong IN (N'Xuất bán', N'Hoàn trả')
    GROUP BY MaChungTu, MaCN, MaSP
) stock ON stock.MaChungTu = sold.MaHD AND stock.MaCN = sold.MaCN AND stock.MaSP = sold.MaSP
WHERE ISNULL(stock.SoLuong, 0) <> sold.SoLuong;

INSERT #IntegrityErrors (KiemTra, SoLoi)
SELECT N'Tong hop chi tieu thang sai so voi hoa don da thanh toan', COUNT_BIG(*)
FROM (
    SELECT MaHV, CONVERT(CHAR(6), NgayLap, 112) AS NamThang,
           SUM(SoTienThucTra) AS Tien, COUNT_BIG(*) AS SoHoaDon
    FROM dbo.HOA_DON WHERE TrangThai = N'Đã thanh toán'
    GROUP BY MaHV, CONVERT(CHAR(6), NgayLap, 112)
) x
FULL JOIN dbo.CHI_TIEU_THANG_HOI_VIEN s
  ON s.MaHV = x.MaHV AND s.NamThang = x.NamThang
WHERE ISNULL(x.Tien, 0) <> ISNULL(s.TongChiTieuThang, 0)
   OR ISNULL(x.SoHoaDon, 0) <> ISNULL(s.SoHoaDonHopLe, 0);

INSERT #IntegrityErrors (KiemTra, SoLoi)
SELECT N'Tong hop doanh thu ngay sai so voi hoa don da thanh toan', COUNT_BIG(*)
FROM (
    SELECT CONVERT(date, NgayLap) AS Ngay, MaCN, COUNT_BIG(*) AS SoHD,
           SUM(TongTien) AS TongTien, SUM(GiamGia) AS GiamGia
    FROM dbo.HOA_DON WHERE TrangThai = N'Đã thanh toán'
    GROUP BY CONVERT(date, NgayLap), MaCN
) x
FULL JOIN dbo.THONG_KE_DOANH_THU_NGAY s ON s.Ngay = x.Ngay AND s.MaCN = x.MaCN
WHERE ISNULL(x.SoHD, 0) <> ISNULL(s.SoHoaDonThanhToan, 0)
   OR ISNULL(x.TongTien, 0) <> ISNULL(s.TongTienHang, 0)
   OR ISNULL(x.GiamGia, 0) <> ISNULL(s.TongGiamGia, 0);

INSERT #IntegrityErrors (KiemTra, SoLoi)
SELECT N'Diem Loyalty hoi vien sai so voi hoa don da thanh toan', COUNT_BIG(*)
FROM dbo.HOI_VIEN hv
OUTER APPLY (
    SELECT SUM(CONVERT(BIGINT, FLOOR(hd.SoTienThucTra / 100000.0))) AS Diem
    FROM dbo.HOA_DON hd WHERE hd.MaHV = hv.MaHV AND hd.TrangThai = N'Đã thanh toán'
) p
WHERE hv.DiemLoyalty <> COALESCE(p.Diem, 0);

INSERT #IntegrityErrors (KiemTra, SoLoi)
SELECT N'Hang hoi vien khong dung nguong chi tieu 12 thang', COUNT_BIG(*)
FROM dbo.HOI_VIEN hv
OUTER APPLY (
    SELECT COALESCE(SUM(hd.SoTienThucTra), 0) AS Tien12Thang
    FROM dbo.HOA_DON hd
    WHERE hd.MaHV = hv.MaHV AND hd.TrangThai = N'Đã thanh toán'
      AND hd.NgayLap >= DATEADD(MONTH, -12, @AsOf)
      AND hd.NgayLap <= @AsOf
) spend
OUTER APPLY (
    SELECT TOP (1) h.MaHang FROM dbo.HANG_HOI_VIEN h
    WHERE h.NguongChiTieu <= spend.Tien12Thang ORDER BY h.NguongChiTieu DESC
) expected
WHERE hv.ChiTieu12ThangHienTai <> spend.Tien12Thang OR hv.MaHang <> expected.MaHang;

INSERT #IntegrityErrors (KiemTra, SoLoi)
SELECT N'Lich su diem thieu su kien tuong ung hoa don', COUNT_BIG(*)
FROM dbo.HOA_DON hd
WHERE (hd.TrangThai IN (N'Đã thanh toán', N'Đã hoàn tiền') AND NOT EXISTS (
           SELECT 1 FROM dbo.LICH_SU_DIEM_HANG h WHERE h.MaHD = hd.MaHD AND h.LoaiSuKien = 'PAYMENT'))
   OR (hd.TrangThai = N'Đã hoàn tiền' AND NOT EXISTS (
           SELECT 1 FROM dbo.LICH_SU_DIEM_HANG h WHERE h.MaHD = hd.MaHD AND h.LoaiSuKien = 'REFUND'));

INSERT #IntegrityErrors (KiemTra, SoLoi)
SELECT N'Nhan vien lap hoa don sai chi nhanh/thoi diem', COUNT_BIG(*)
FROM dbo.HOA_DON hd
WHERE NOT EXISTS (
    SELECT 1 FROM dbo.LICH_SU_CONG_TAC ls
    WHERE ls.MaCongTac = hd.MaCongTacLap AND ls.MaNV = hd.MaNVLap AND ls.MaCN = hd.MaCN
      AND ls.TuLuc <= hd.NgayLap AND (ls.DenLuc IS NULL OR hd.NgayLap < ls.DenLuc)
);

INSERT #IntegrityErrors
SELECT N'Nhân sự', N'Hai khoang cong tac cua mot nhan vien chong lan', COUNT_BIG(*)
FROM dbo.LICH_SU_CONG_TAC a JOIN dbo.LICH_SU_CONG_TAC b
  ON a.MaNV = b.MaNV AND a.MaCongTac < b.MaCongTac
 AND (b.DenLuc IS NULL OR a.TuLuc < b.DenLuc)
 AND (a.DenLuc IS NULL OR b.TuLuc < a.DenLuc);

INSERT #IntegrityErrors
SELECT N'Kho', N'Ton kho am', COUNT_BIG(*) FROM dbo.TON_KHO WHERE SoLuong < 0;

INSERT #IntegrityErrors
SELECT N'Lịch PT', N'RB20: lich PT trung gio cua cung HLV', COUNT_BIG(*)
FROM dbo.LICH_HEN_PT a JOIN dbo.LICH_HEN_PT b
  ON a.MaHLV = b.MaHLV AND a.MaLich < b.MaLich
 AND a.BatDau < b.KetThuc AND b.BatDau < a.KetThuc
 AND a.TrangThai IN (N'Đã đặt', N'Đã hoàn thành')
 AND b.TrangThai IN (N'Đã đặt', N'Đã hoàn thành');

SELECT PhamVi, KiemTra, SoLoi FROM #IntegrityErrors WHERE SoLoi > 0 ORDER BY PhamVi, KiemTra;
SELECT PhamVi, SUM(SoLoi) AS SoLoi FROM #IntegrityErrors GROUP BY PhamVi ORDER BY PhamVi;
SELECT COALESCE(SUM(SoLoi), 0) AS Errors FROM #IntegrityErrors;

-- Bang dem dong cua tat ca bang nguoi dung (dung chup anh nghiem thu 20+ bang).
IF OBJECT_ID('tempdb..#TableCounts') IS NOT NULL DROP TABLE #TableCounts;
CREATE TABLE #TableCounts (TenBang SYSNAME NOT NULL, SoDong BIGINT NOT NULL);
DECLARE @Schema SYSNAME, @Table SYSNAME, @FullName SYSNAME, @Sql NVARCHAR(MAX);
DECLARE table_cursor CURSOR LOCAL FAST_FORWARD FOR
    SELECT s.name, t.name FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id
    WHERE t.is_ms_shipped = 0 ORDER BY s.name, t.name;
OPEN table_cursor;
FETCH NEXT FROM table_cursor INTO @Schema, @Table;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @Sql = N'INSERT #TableCounts SELECT @FullName, COUNT_BIG(*) FROM '
             + QUOTENAME(@Schema) + N'.' + QUOTENAME(@Table) + N';';
    SET @FullName = @Schema + N'.' + @Table;
    EXEC sys.sp_executesql @Sql, N'@FullName SYSNAME', @FullName = @FullName;
    FETCH NEXT FROM table_cursor INTO @Schema, @Table;
END;
CLOSE table_cursor;
DEALLOCATE table_cursor;
SELECT TenBang, SoDong FROM #TableCounts ORDER BY TenBang;
GO
