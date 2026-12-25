-- Chạy trên database thử có schema, trigger và procedure đã triển khai.
USE FitLifeHub_Physical_New;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;

IF @@TRANCOUNT <> 0 OR TRY_CAST(SESSION_CONTEXT(N'IsBulkSeeding') AS INT) = 1
    THROW 52100, N'Mở phiên mới ngoài giao dịch nạp dữ liệu.', 1;

DECLARE @Tag VARCHAR(14) = 'RF' + LEFT(REPLACE(CONVERT(VARCHAR(36), NEWID()), '-', ''), 12);
DECLARE @Ngay DATE = CAST(SYSDATETIME() AS DATE);
DECLARE @TuLuc DATETIME2(0) = DATEADD(DAY, -2, CAST(@Ngay AS DATETIME2(0)));
DECLARE @BatDau DATETIME2(0) = DATEADD(HOUR, 10, DATEADD(DAY, 1, CAST(@Ngay AS DATETIME2(0))));
DECLARE @KetThuc DATETIME2(0) = DATEADD(HOUR, 1, @BatDau);
DECLARE @Dong dbo.TVP_DongHoaDon;

-- Mỗi ca tự tạo dữ liệu, ca thành công rollback và ca lỗi được procedure rollback.
-- Ca 1 bán lẻ; ca 2 gói chưa dùng; ca 3 còn lịch PT; ca 4 đã hoàn thành buổi PT.
DECLARE @Ca INT = 1;
WHILE @Ca <= 4
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        INSERT dbo.HOI_VIEN (MaHV, HoTen, CCCD, SDT, NgayDangKy)
        VALUES (@Tag, N'Hội viên kiểm thử', @Tag, @Tag, @TuLuc);
        INSERT dbo.CHI_NHANH (MaCN, TenCN, DiaChi, SDT, GioMoCua, GioDongCua, SucChuaToiDa)
        VALUES (@Tag, N'Chi nhánh kiểm thử', N'Địa chỉ thử', @Tag, '06:00', '22:00', 100);
        INSERT dbo.NHAN_VIEN (MaNV, HoTen, SDT, ChucVu, ThoiDiemVaoLam)
        VALUES (@Tag, N'HLV kiểm thử', @Tag, N'HLV', @TuLuc);
        INSERT dbo.LICH_SU_CONG_TAC (MaCongTac, MaNV, MaCN, ChucVu, TuLuc)
        VALUES (@Tag, @Tag, @Tag, N'HLV', @TuLuc);
        INSERT dbo.LOAI_SAN_PHAM (MaLoaiSP, TenLoaiSP)
        VALUES (@Tag, @Tag);
        INSERT dbo.SAN_PHAM_BAN_LE (MaSP, TenSP, MaLoaiSP, GiaBan)
        VALUES (@Tag, @Tag, @Tag, 100000);
        INSERT dbo.TON_KHO (MaCN, MaSP, SoLuong)
        VALUES (@Tag, @Tag, 3);
        INSERT dbo.LOAI_DICH_VU (MaLoaiDV, TenLoaiDV)
        VALUES (@Tag, N'PT 1-1 ' + @Tag);
        INSERT dbo.DICH_VU_CHI_NHANH (MaCungCap, MaCN, MaLoaiDV, TuLuc)
        VALUES (@Tag, @Tag, @Tag, @TuLuc);
        INSERT dbo.GOI_DICH_VU (MaGoi, TenGoi, MaLoaiDV, ThoiHan, SoBuoiPT, Gia)
        VALUES (@Tag, @Tag, @Tag, 30, 5, 100000);

        IF @Ca = 4
        BEGIN
            -- Giờ lập cố định để buổi PT nằm trong thời hạn gói và đã kết thúc.
            DECLARE @NgayDaTap DATE = DATEADD(DAY, -1, @Ngay);
            DECLARE @GioLap DATETIME2(0) = DATEADD(HOUR, 8, CAST(@NgayDaTap AS DATETIME2(0)));
            DECLARE @GioTap DATETIME2(0) = DATEADD(HOUR, 2, @GioLap);
            DECLARE @GioKetThuc DATETIME2(0) = DATEADD(HOUR, 1, @GioTap);
            DECLARE @MaLichDaTap BIGINT;

            INSERT dbo.LICH_SU_LUONG (MaLuong, MaNV, TuLuc, LuongCoBan, DonGiaHoaHongPT)
            VALUES (@Tag, @Tag, @TuLuc, 5000000, 100000);
            INSERT dbo.HOA_DON (MaHD, MaHV, MaNVLap, MaCN, MaCongTacLap, NgayLap, HinhThucThanhToan)
            VALUES (@Tag, @Tag, @Tag, @Tag, @Tag, @GioLap, N'Tiền mặt');
            INSERT dbo.CT_HOA_DON (MaHD, MaCTHD, MaGoi, SoLuong, DonGiaBan)
            VALUES (@Tag, 1, @Tag, 1, 100000);
            INSERT dbo.DANG_KY_GOI (MaDK, MaHV, MaGoi, MaLoaiDV, MaHD, MaCTHD,
                                    NgayBatDau, NgayKetThuc, SoBuoiPTConLai)
            VALUES (@Tag, @Tag, @Tag, @Tag, @Tag, 1, @NgayDaTap, DATEADD(DAY, 30, @NgayDaTap), 5);
            UPDATE dbo.HOA_DON SET TrangThai = N'Đã thanh toán' WHERE MaHD = @Tag;

            EXEC dbo.usp_DatLichPT @Tag, @Tag, @Tag, @Tag, @GioTap, @GioKetThuc,
                                   @MaLichMoi = @MaLichDaTap OUTPUT;
            EXEC dbo.usp_HoanThanhBuoiTapPT @MaLichDaTap;
            IF NOT EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT WHERE MaLich = @MaLichDaTap
                           AND TrangThai = N'Đã hoàn thành')
                THROW 52108, N'Ca thử phải ghi nhận một buổi PT đã hoàn thành.', 1;

            EXEC dbo.usp_HoanTienHoaDon @Tag;
            THROW 52109, N'Hóa đơn có buổi PT đã hoàn thành phải bị chặn hoàn tiền.', 1;
        END;

        DELETE FROM @Dong;
        IF @Ca IN (1, 3)
            INSERT @Dong VALUES (1, NULL, @Tag, 1, 100000), (2, NULL, @Tag, 2, 100000);
        IF @Ca IN (2, 3)
            INSERT @Dong VALUES (3, @Tag, NULL, 2, 100000);

        EXEC dbo.usp_LapVaThanhToanHoaDon @Tag, @Tag, @Tag, @Tag, @Tag, N'Tiền mặt', 0, @Dong;
        IF @Ca IN (1, 3) AND NOT EXISTS (
            SELECT 1 FROM dbo.TON_KHO WHERE MaCN = @Tag AND MaSP = @Tag
              AND SoLuong = 0 AND TrangThai = N'Hết hàng'
        )
            THROW 52101, N'Bán lẻ phải trừ cả hai dòng và chuyển trạng thái hết hàng.', 1;
        IF @Ca IN (2, 3) AND (
            SELECT COUNT(*) FROM dbo.DANG_KY_GOI
            WHERE MaHD = @Tag AND MaCTHD = 3 AND TrangThai = N'Hoạt động'
        ) <> 2
            THROW 52102, N'Thanh toán phải kích hoạt hai đăng ký đúng dòng gói.', 1;

        IF @Ca = 3
        BEGIN
            DECLARE @MaDK VARCHAR(20);
            SELECT TOP (1) @MaDK = MaDK FROM dbo.DANG_KY_GOI WHERE MaHD = @Tag ORDER BY MaDK;
            EXEC dbo.usp_DatLichPT @Tag, @Tag, @Tag, @MaDK, @BatDau, @KetThuc;
            EXEC dbo.usp_HoanTienHoaDon @Tag;
            THROW 52103, N'Hóa đơn có lịch PT đã đặt phải bị chặn hoàn tiền.', 1;
        END;

        EXEC dbo.usp_HoanTienHoaDon @Tag;

        IF NOT EXISTS (SELECT 1 FROM dbo.HOA_DON WHERE MaHD = @Tag AND TrangThai = N'Đã hoàn tiền')
           OR (SELECT COUNT(*) FROM dbo.LICH_SU_DIEM_HANG WHERE MaHD = @Tag AND LoaiSuKien = 'REFUND') <> 1
           OR NOT EXISTS (SELECT 1 FROM dbo.HOI_VIEN WHERE MaHV = @Tag AND DiemLoyalty = 0
                          AND ChiTieu12ThangHienTai = 0 AND MaHang = 'SILVER')
            THROW 52104, N'Hoàn tiền phải đảo điểm và chi tiêu đúng một lần.', 1;

        IF @Ca = 1 AND (
            NOT EXISTS (SELECT 1 FROM dbo.TON_KHO WHERE MaCN = @Tag AND MaSP = @Tag
                        AND SoLuong = 3 AND TrangThai = N'Đang bán')
            OR (SELECT COUNT(*) FROM dbo.LICH_SU_TON_KHO
                WHERE MaChungTu = @Tag AND LoaiBienDong = N'Hoàn trả') <> 1
            OR NOT EXISTS (SELECT 1 FROM dbo.LICH_SU_TON_KHO
                           WHERE MaChungTu = @Tag AND LoaiBienDong = N'Hoàn trả'
                             AND MaCN = @Tag AND MaSP = @Tag AND SoLuongThayDoi = 3 AND SoLuongSauBienDong = 3)
        )
            THROW 52105, N'Hoàn bán lẻ phải phục hồi đúng tồn kho và ghi đúng một dòng thẻ kho.', 1;

        IF @Ca = 2 AND (
            (SELECT COUNT(*) FROM dbo.DANG_KY_GOI WHERE MaHD = @Tag AND MaCTHD = 3 AND TrangThai = N'Đã hủy') <> 2
            OR EXISTS (SELECT 1 FROM dbo.LICH_SU_TON_KHO WHERE MaChungTu = @Tag)
        )
            THROW 52106, N'Hoàn gói phải hủy cả hai đăng ký và không phát sinh thẻ kho.', 1;

        -- Hoàn lần nữa phải báo đúng lỗi và rollback dữ liệu kiểm thử.
        EXEC dbo.usp_HoanTienHoaDon @Tag;
        THROW 52107, N'Hoàn tiền lần hai phải bị chặn.', 1;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        IF ERROR_NUMBER() <> CASE WHEN @Ca IN (3, 4) THEN 52014 ELSE 52010 END THROW;
    END CATCH;

    SELECT @Ca AS CaKiemThu, N'PASS' AS KetQua;
    SET @Ca += 1;
END;
GO
