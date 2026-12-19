-- Kiem thu HV05: thanh toan/hoan tien chi ghi nhan mot lan; chay trong transaction rollback.
USE FitLifeHub_Physical_New;
GO
SET NOCOUNT ON;

DECLARE @MaHD VARCHAR(20) = 'TAI_HV05_TEST_001';
DECLARE @RejectedHD VARCHAR(20) = 'TAI_HV05_TEST_002';
DECLARE @MaHV VARCHAR(20), @MaNV VARCHAR(20), @MaCN VARCHAR(20), @MaCongTac VARCHAR(20);
DECLARE @MaGoi VARCHAR(20), @Gia DECIMAL(18,2), @NgayLap DATETIME2(0) = SYSDATETIME();

IF EXISTS (SELECT 1 FROM dbo.HOA_DON WHERE MaHD = @MaHD)
    THROW 51020, N'Doi MaHD test trong script vi TAI_HV05_TEST_001 da ton tai.', 1;

SELECT TOP (1) @MaHV = hv.MaHV
FROM dbo.HOI_VIEN hv
WHERE hv.NgayDangKy <= CONVERT(date, @NgayLap)
ORDER BY hv.MaHV;
SELECT TOP (1) @MaNV = ls.MaNV, @MaCN = ls.MaCN, @MaCongTac = ls.MaCongTac
FROM dbo.LICH_SU_CONG_TAC ls
WHERE ls.TuLuc <= @NgayLap AND (ls.DenLuc IS NULL OR @NgayLap < ls.DenLuc)
ORDER BY ls.MaNV;
SELECT TOP (1) @MaGoi = MaGoi, @Gia = Gia
FROM dbo.GOI_DICH_VU WHERE TrangThai = N'Đang bán' ORDER BY MaGoi;

IF @MaHV IS NULL OR @MaNV IS NULL OR @MaGoi IS NULL
    THROW 51021, N'Can co hoi vien, nhan vien dang cong tac va goi dang ban de test.', 1;

BEGIN TRY
    INSERT dbo.HOA_DON
        (MaHD, MaHV, MaNVLap, MaCN, MaCongTacLap, NgayLap, TongTien, GiamGia,
         HinhThucThanhToan, TrangThai)
    VALUES
        (@RejectedHD, @MaHV, @MaNV, @MaCN, @MaCongTac, @NgayLap, 0, 0,
         N'Tiền mặt', N'Đã thanh toán');
    THROW 51024, N'FAIL: hoa don moi da duoc phep chen thang o trang thai da thanh toan.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() = 51024 THROW;
    PRINT N'PASS: trigger tu choi hoa don moi khong bat dau o Cho thanh toan.';
END CATCH;

BEGIN TRANSACTION;
BEGIN TRY
    INSERT dbo.HOA_DON
        (MaHD, MaHV, MaNVLap, MaCN, MaCongTacLap, NgayLap, TongTien, GiamGia,
         HinhThucThanhToan, TrangThai)
    VALUES
        (@MaHD, @MaHV, @MaNV, @MaCN, @MaCongTac, @NgayLap, 0, 0,
         N'Tiền mặt', N'Chờ thanh toán');
    INSERT dbo.CT_HOA_DON (MaHD, MaCTHD, MaGoi, MaSP, SoLuong, DonGiaBan)
    VALUES (@MaHD, 1, @MaGoi, NULL, 1, @Gia);

    UPDATE dbo.HOA_DON SET TrangThai = N'Đã thanh toán' WHERE MaHD = @MaHD;
    UPDATE dbo.HOA_DON SET TrangThai = N'Đã thanh toán' WHERE MaHD = @MaHD;
    IF (SELECT COUNT_BIG(*) FROM dbo.LICH_SU_DIEM_HANG WHERE MaHD = @MaHD AND LoaiSuKien = 'PAYMENT') <> 1
        THROW 51022, N'FAIL: thanh toan lap lai da tao su kien loyalty trung.', 1;

    UPDATE dbo.HOA_DON SET TrangThai = N'Đã hoàn tiền' WHERE MaHD = @MaHD;
    UPDATE dbo.HOA_DON SET TrangThai = N'Đã hoàn tiền' WHERE MaHD = @MaHD;
    IF (SELECT COUNT_BIG(*) FROM dbo.LICH_SU_DIEM_HANG WHERE MaHD = @MaHD AND LoaiSuKien = 'REFUND') <> 1
        THROW 51023, N'FAIL: hoan tien lap lai da tao su kien loyalty trung.', 1;

    PRINT N'PASS: hoa don thanh toan va hoan tien lap lai chi ghi nhan loyalty mot lan.';
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
ROLLBACK TRANSACTION;
GO
