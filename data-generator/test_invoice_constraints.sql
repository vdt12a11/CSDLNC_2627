-- Ca nghiem thu HDBR02: mot dong chi tiet khong the co ca MaGoi va MaSP.
-- Chay sau schema, seed du lieu nen va database/03_triggers_constraints.sql.
USE FitLifeHub_Physical_New;
GO
SET NOCOUNT ON;
SET ARITHABORT ON;
IF @@TRANCOUNT <> 0 THROW 51009, N'Mở phiên mới trước khi kiểm tra.', 1;

DECLARE @MaHV VARCHAR(20), @MaNV VARCHAR(20), @MaCN VARCHAR(20), @MaCongTac VARCHAR(20), @NgayLap DATETIME2(0);
DECLARE @MaGoi VARCHAR(20), @MaSP VARCHAR(20), @MaHD VARCHAR(20) = 'HD_TEST_HDBR02';

SET @NgayLap = SYSDATETIME();
SELECT TOP (1) @MaHV = MaHV FROM dbo.HOI_VIEN
WHERE NgayDangKy <= CONVERT(date, @NgayLap) ORDER BY MaHV;
SELECT TOP (1) @MaNV = MaNV, @MaCN = MaCN, @MaCongTac = MaCongTac
FROM dbo.LICH_SU_CONG_TAC
WHERE TuLuc <= @NgayLap AND (DenLuc IS NULL OR @NgayLap < DenLuc)
ORDER BY MaNV;
SELECT TOP (1) @MaGoi = MaGoi FROM dbo.GOI_DICH_VU ORDER BY MaGoi;
SELECT TOP (1) @MaSP = MaSP FROM dbo.SAN_PHAM_BAN_LE ORDER BY MaSP;

IF @MaHV IS NULL OR @MaNV IS NULL OR @MaGoi IS NULL OR @MaSP IS NULL
    THROW 51010, N'Can co hoi vien, nhan vien, goi dich vu va san pham truoc khi chay ca test.', 1;
IF EXISTS (SELECT 1 FROM dbo.HOA_DON WHERE MaHD = @MaHD)
    THROW 51011, N'Mã HD_TEST_HDBR02 đã được dùng. Chọn mã thử khác.', 1;

BEGIN TRANSACTION;
BEGIN TRY
    INSERT dbo.HOA_DON
        (MaHD, MaHV, MaNVLap, MaCN, MaCongTacLap, NgayLap, TongTien, GiamGia, HinhThucThanhToan, TrangThai)
    VALUES
        (@MaHD, @MaHV, @MaNV, @MaCN, @MaCongTac, @NgayLap, 0, 0, N'Tiền mặt', N'Chờ thanh toán');

    BEGIN TRY
        INSERT dbo.CT_HOA_DON (MaHD, MaCTHD, MaGoi, MaSP, SoLuong, DonGiaBan)
        VALUES (@MaHD, 1, @MaGoi, @MaSP, 1, 1);
        THROW 51012, N'FAIL: constraint da khong chan dong co ca MaGoi va MaSP.', 1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 547 OR CHARINDEX(N'CK_CT_HOA_DON_DoiTuong', ERROR_MESSAGE()) = 0
            THROW;
    END CATCH;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;

ROLLBACK TRANSACTION;
SELECT N'PASS' AS HDBR02, N'CK_CT_HOA_DON_DoiTuong' AS RangBuoc;
GO
