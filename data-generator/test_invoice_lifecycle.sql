-- Kiem thu HV05: thanh toan/hoan tien chi ghi nhan mot lan; chay trong transaction rollback.
USE FitLifeHub_Physical_New;
GO
SET NOCOUNT ON;
SET ARITHABORT ON;
IF @@TRANCOUNT <> 0 OR TRY_CAST(SESSION_CONTEXT(N'IsBulkSeeding') AS INT) = 1
    THROW 51019, N'Mở phiên mới ngoài giao dịch nạp dữ liệu.', 1;

DECLARE @MaHD VARCHAR(20) = 'HD_TEST_HV05_01';
DECLARE @MaHV VARCHAR(20), @MaNV VARCHAR(20), @MaCN VARCHAR(20), @MaCongTac VARCHAR(20);
DECLARE @MaGoi VARCHAR(20), @Gia DECIMAL(18,2), @NgayLap DATETIME2(0) = SYSDATETIME();

IF EXISTS (SELECT 1 FROM dbo.HOA_DON WHERE MaHD = @MaHD)
    THROW 51020, N'Mã HD_TEST_HV05_01 đã được dùng. Chọn mã thử khác.', 1;

SELECT TOP (1) @MaHV = hv.MaHV
FROM dbo.HOI_VIEN hv
WHERE hv.NgayDangKy <= CONVERT(date, @NgayLap) AND hv.TrangThai = N'Hoạt động'
ORDER BY hv.ChiTieu12ThangHienTai, hv.MaHV;
SELECT TOP (1) @MaNV = ls.MaNV, @MaCN = ls.MaCN, @MaCongTac = ls.MaCongTac
FROM dbo.LICH_SU_CONG_TAC ls
WHERE ls.TuLuc <= @NgayLap AND (ls.DenLuc IS NULL OR @NgayLap < ls.DenLuc)
ORDER BY ls.MaNV;
SELECT TOP (1) @MaGoi = MaGoi, @Gia = Gia
FROM dbo.GOI_DICH_VU WHERE TrangThai = N'Đang bán' ORDER BY MaGoi;

IF @MaHV IS NULL OR @MaNV IS NULL OR @MaGoi IS NULL
    THROW 51021, N'Can co hoi vien, nhan vien dang cong tac va goi dang ban de test.', 1;

-- Mỗi trường hợp lỗi có giao dịch riêng. Chỉ chấp nhận đúng mã lỗi mong đợi.
DECLARE @Ca INT = 1, @Loi INT;
WHILE @Ca <= 6
BEGIN
    SET @Loi = CHOOSE(@Ca, 51405, 51406, 51408, 51408, 51402, 51401);
    BEGIN TRY
        BEGIN TRANSACTION;
        INSERT dbo.HOA_DON (MaHD, MaHV, MaNVLap, MaCN, MaCongTacLap, NgayLap, HinhThucThanhToan, TrangThai)
        VALUES (@MaHD, @MaHV, @MaNV, @MaCN, @MaCongTac, @NgayLap, N'Tiền mặt',
                CASE WHEN @Ca = 1 THEN N'Đã thanh toán' ELSE N'Chờ thanh toán' END);

        IF @Ca = 2 UPDATE dbo.HOA_DON SET TrangThai = N'Đã hoàn tiền' WHERE MaHD = @MaHD;
        IF @Ca = 3 UPDATE dbo.HOA_DON SET TrangThai = N'Đã thanh toán' WHERE MaHD = @MaHD;

        INSERT dbo.CT_HOA_DON (MaHD, MaCTHD, MaGoi, SoLuong, DonGiaBan)
        VALUES (@MaHD, 1, @MaGoi, 1, @Gia);
        IF @Ca = 4 UPDATE dbo.HOA_DON SET TongTien = @Gia + 1 WHERE MaHD = @MaHD;
        IF @Ca = 6 UPDATE dbo.HOA_DON SET TrangThai = N'Đã thanh toán' WHERE MaHD = @MaHD;
        IF @Ca IN (5,6) DELETE dbo.CT_HOA_DON WHERE MaHD = @MaHD;
        THROW 51024, N'FAIL: thao tác sai không bị chặn.', 1;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        IF ERROR_NUMBER() <> @Loi THROW;
    END CATCH;
    SET @Ca += 1;
END;

-- Dùng số tiền có phần lẻ để kiểm tra cả độ chính xác của số tiền sau giảm giá.
DECLARE @Thang CHAR(6) = CONVERT(CHAR(6), @NgayLap, 112), @Ngay DATE = CONVERT(DATE, @NgayLap);
DECLARE @Diem INT, @ChiTieu DECIMAL(18,2), @TienThang DECIMAL(18,2) = 0, @SoThang INT = 0,
        @DoanhThu DECIMAL(18,2) = 0, @SoNgay INT = 0, @Lan INT = 1, @HeSo INT;
SET @Gia = 10000000.23;
BEGIN TRY
    BEGIN TRANSACTION;
    SELECT @Diem = DiemLoyalty, @ChiTieu = ChiTieu12ThangHienTai
    FROM dbo.HOI_VIEN WHERE MaHV = @MaHV;
    SELECT @TienThang = TongChiTieuThang, @SoThang = SoHoaDonHopLe
    FROM dbo.CHI_TIEU_THANG_HOI_VIEN WHERE MaHV = @MaHV AND NamThang = @Thang;
    SELECT @DoanhThu = DoanhThuThucTra, @SoNgay = SoHoaDonThanhToan
    FROM dbo.THONG_KE_DOANH_THU_NGAY WHERE Ngay = @Ngay AND MaCN = @MaCN;

    INSERT dbo.HOA_DON (MaHD, MaHV, MaNVLap, MaCN, MaCongTacLap, NgayLap, HinhThucThanhToan)
    VALUES (@MaHD, @MaHV, @MaNV, @MaCN, @MaCongTac, @NgayLap, N'Tiền mặt');
    INSERT dbo.CT_HOA_DON (MaHD, MaCTHD, MaGoi, SoLuong, DonGiaBan)
    VALUES (@MaHD, 1, @MaGoi, 1, @Gia + 50000);
    UPDATE dbo.HOA_DON SET GiamGia = 50000 WHERE MaHD = @MaHD;

    WHILE @Lan <= 4
    BEGIN
        SET @HeSo = CASE WHEN @Lan <= 2 THEN 1 ELSE 0 END;
        UPDATE dbo.HOA_DON
        SET TrangThai = CASE WHEN @HeSo = 1 THEN N'Đã thanh toán' ELSE N'Đã hoàn tiền' END
        WHERE MaHD = @MaHD;

        IF (SELECT COUNT(*) FROM dbo.LICH_SU_DIEM_HANG WHERE MaHD = @MaHD AND LoaiSuKien = 'PAYMENT') <> 1
           OR (SELECT COUNT(*) FROM dbo.LICH_SU_DIEM_HANG WHERE MaHD = @MaHD AND LoaiSuKien = 'REFUND') <> 1 - @HeSo
            THROW 51022, N'FAIL: số sự kiện thanh toán/hoàn tiền sai.', 1;

        IF NOT EXISTS (
            SELECT 1 FROM dbo.HOI_VIEN hv
            JOIN dbo.CHI_TIEU_THANG_HOI_VIEN ct ON ct.MaHV = hv.MaHV AND ct.NamThang = @Thang
            JOIN dbo.THONG_KE_DOANH_THU_NGAY dt ON dt.MaCN = @MaCN AND dt.Ngay = @Ngay
            WHERE hv.MaHV = @MaHV AND hv.DiemLoyalty = @Diem + 100 * @HeSo
              AND hv.ChiTieu12ThangHienTai = @ChiTieu + @Gia * @HeSo
              AND hv.MaHang = (SELECT TOP (1) MaHang FROM dbo.HANG_HOI_VIEN
                               WHERE NguongChiTieu <= @ChiTieu + @Gia * @HeSo ORDER BY NguongChiTieu DESC)
              AND ct.TongChiTieuThang = @TienThang + @Gia * @HeSo AND ct.SoHoaDonHopLe = @SoThang + @HeSo
              AND dt.DoanhThuThucTra = @DoanhThu + @Gia * @HeSo AND dt.SoHoaDonThanhToan = @SoNgay + @HeSo
        )
            THROW 51023, N'FAIL: sai điểm, hạng, chi tiêu hoặc doanh thu.', 1;
        SET @Lan += 1;
    END;
    ROLLBACK TRANSACTION;
    SELECT N'PASS' AS HV05, @Ca - 1 AS SoCaBiChan, @Lan - 1 AS SoLanKiemTraGiaoDich;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
