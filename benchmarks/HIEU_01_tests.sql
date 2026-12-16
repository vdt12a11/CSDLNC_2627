-- HIEU-01 | Kiểm thử độc lập trên CSDL thử nghiệm vừa tạo từ 01, 02, 03, 06.
-- Chạy toàn file trong SSMS bằng dbo. Mỗi ca một transaction, luôn ROLLBACK.
-- Khóa IDENTITY của lịch PT có thể nhảy số. Không chạy trên dữ liệu sản xuất.
USE FitLifeHub_Physical_New;
GO
SET NOCOUNT ON;
IF @@TRANCOUNT <> 0
    THROW 51400, N'Mở cửa sổ SSMS không có giao dịch đang chạy.', 1;
IF ISNULL(TRY_CONVERT(INT, SESSION_CONTEXT(N'IsBulkSeeding')), 0) <> 0
    THROW 51402, N'Tắt chế độ nạp dữ liệu trước khi kiểm thử.', 1;

DECLARE @KQ TABLE (
    STT INT PRIMARY KEY, Ten NVARCHAR(140), CanNhan INT,
    ThucTe INT NULL, Dat BIT NULL, ChiTiet NVARCHAR(2048) NULL
);
-- 0 = phải thành công, 547 = CHECK/FK, 2627 = UNIQUE, 513xx = kiểm tra nghiệp vụ.
INSERT @KQ (STT, Ten, CanNhan) VALUES
 (1, N'Nối tiếp khoảng công tác, lương, dịch vụ và bàn giao quản lý', 0),
 (2, N'Cùng nhân viên, công tác chồng lấn ở hai chi nhánh', 51301),
 (3, N'Hai nhân viên quản lý cùng chi nhánh', 51302),
 (4, N'Hai khoảng lương giao nhau', 51305),
 (5, N'Cung cấp trùng dịch vụ ở một chi nhánh', 51308),
 (6, N'Xung đột giữa hai dòng của cùng lệnh INSERT', 51301),
 (7, N'UPDATE kéo dài khoảng cũ lấn sang khoảng mới', 51301),
 (8, N'Hai khoảng mở cùng nhân viên', 51301),
 (9, N'Đổi chức vụ thành quản lý khi đã có người phụ trách', 51302),
 (10, N'Bỏ trống một giây giữa hai khoảng công tác', 51303),
 (11, N'Bỏ trống một giây giữa hai khoảng lương', 51306),
 (12, N'Không xóa nhân viên đang có lịch sử', 547),
 (13, N'TuLuc = DenLuc không hợp lệ', 547),
 (14, N'Trùng CCCD', 2627),
 (15, N'Trùng SĐT hội viên', 2627),
 (16, N'Tài khoản gắn đồng thời hội viên và nhân viên', 547),
 (17, N'Kiểm tra cuối giao dịch phát hiện thiếu khoảng lương cuối', 51313),
 (18, N'Điều chuyển cắt ngang lịch PT đã đặt', 51304),
 (19, N'Ngừng dịch vụ PT giữa buổi', 51309),
 (20, N'Chốt hoa hồng sai đơn giá đầu buổi', 51311),
 (21, N'Sửa hồi tố đơn giá đã dùng để chốt', 51307),
 (22, N'Đổi lịch sang nơi HLV không công tác', 51310),
 (23, N'Hội viên chỉ đọc hồ sơ của mình, không đọc hash', 0),
 (24, N'Lễ tân đăng ký và sửa liên hệ, không sửa điểm', 0),
 (25, N'HLV chỉ thấy lịch của mình, không xem lương', 0),
 (26, N'Quản lý chỉ xem nhân sự chi nhánh mình', 0),
 (27, N'Giám đốc xem báo cáo lương toàn hệ thống', 0),
 (28, N'Không cho tài khoản đã khóa xem hồ sơ', 0),
 (29, N'Kiểm tra mức hạng, giá trị mặc định và 5 role', 0),
 (30, N'Dịch vụ được mở lại sau khi ngừng và dùng tại chi nhánh khác', 0);

DECLARE @nguoiChay SYSNAME = USER_NAME();
DECLARE @i INT = 1, @n INT = (SELECT COUNT(*) FROM @KQ);
DECLARE @err INT, @msg NVARCHAR(2048), @sanSang BIT, @pt VARCHAR(20);
WHILE @i <= @n
BEGIN
    SELECT @err = 0, @msg = NULL, @sanSang = 0, @pt = NULL;
    BEGIN TRY
        BEGIN TRANSACTION;
        INSERT dbo.CHI_NHANH (MaCN, TenCN, DiaChi, SDT, GioMoCua, GioDongCua, SucChuaToiDa)
        VALUES ('HT_A', N'Thử A', N'Địa chỉ A', '0901111111', '05:00', '22:00', 100),
               ('HT_B', N'Thử B', N'Địa chỉ B', '0902222222', '05:00', '22:00', 150);
        INSERT dbo.NHAN_VIEN (MaNV, HoTen, SDT, ChucVu, ThoiDiemVaoLam)
        VALUES ('HT_1', N'HLV A', '0901111112', N'HLV', '20200101'),
               ('HT_2', N'Quản lý A', '0901111113', N'Quản lý chi nhánh', '20200101'),
               ('HT_3', N'Lễ tân B', '0901111114', N'Lễ tân', '20200101'),
               ('HT_4', N'HLV B', '0901111115', N'HLV', '20200101');
        INSERT dbo.LICH_SU_CONG_TAC (MaCongTac, MaNV, MaCN, ChucVu, TuLuc, DenLuc)
        VALUES ('HT_C1', 'HT_1', 'HT_A', N'HLV', '20200101', NULL),
               ('HT_C2', 'HT_2', 'HT_A', N'Quản lý chi nhánh', '20200101', NULL),
               ('HT_C3', 'HT_3', 'HT_B', N'Lễ tân', '20200101', NULL);
        INSERT dbo.LICH_SU_LUONG (MaLuong, MaNV, TuLuc, DenLuc, LuongCoBan, DonGiaHoaHongPT)
        VALUES ('HT_L1','HT_1','20200101',NULL,12000000,90000);
        SELECT @pt = MaLoaiDV FROM dbo.LOAI_DICH_VU WHERE TenLoaiDV = N'PT 1-1';
        IF @pt IS NULL
        BEGIN
            SET @pt = 'HT_PT';
            INSERT dbo.LOAI_DICH_VU (MaLoaiDV, TenLoaiDV) VALUES (@pt, N'PT 1-1');
        END;
        INSERT dbo.DICH_VU_CHI_NHANH (MaCungCap, MaCN, MaLoaiDV, TuLuc, DenLuc)
        VALUES ('HT_D1', 'HT_A', @pt, '20200101', NULL);
        INSERT dbo.HOI_VIEN (MaHV, HoTen, SDT, CCCD)
        VALUES ('HT_H1', N'Hội viên A', '0912223331', '001111111111'),
               ('HT_H2', N'Hội viên B', '0912223332', '002222222222');

        IF @i BETWEEN 18 AND 22 OR @i = 25
        BEGIN
            -- Bản tích hợp với Tùng có FK (MaDK, MaHV). Dùng gói thật trong
            -- giao dịch của từng ca. Bản thử chưa có DANG_KY_GOI vẫn chạy được.
            IF OBJECT_ID(N'dbo.DANG_KY_GOI', N'U') IS NOT NULL
            BEGIN
                INSERT dbo.GOI_DICH_VU (MaGoi, TenGoi, MaLoaiDV, ThoiHan, SoBuoiPT, Gia)
                VALUES ('HT_GOI', N'Gói thử PT 1-1', @pt, 31, 3, 300000);
                EXEC sys.sp_executesql N'
                    INSERT dbo.DANG_KY_GOI
                        (MaDK, MaHV, MaGoi, MaLoaiDV, MaHD, MaCTHD, NgayBatDau, NgayKetThuc, SoBuoiPTConLai)
                    VALUES
                        (''HT_DK'',  ''HT_H1'', ''HT_GOI'', @loai, ''HT_HD1'', 1, ''20210501'', ''20210531'', 3),
                        (''HT_DK2'', ''HT_H2'', ''HT_GOI'', @loai, ''HT_HD2'', 1, ''20210501'', ''20210531'', 3);',
                    N'@loai VARCHAR(20)', @loai = @pt;
            END;
            INSERT dbo.LICH_HEN_PT (MaHV, MaHLV, MaCN, MaDK, BatDau, KetThuc)
            VALUES ('HT_H1','HT_1','HT_A','HT_DK','2021-05-01T08:00:00','2021-05-01T09:00:00');
            IF @i = 25
            BEGIN
                INSERT dbo.LICH_SU_CONG_TAC (MaCongTac,MaNV,MaCN,ChucVu,TuLuc)
                VALUES ('HT_C4','HT_4','HT_A',N'HLV','20200101');
                INSERT dbo.LICH_HEN_PT (MaHV, MaHLV, MaCN, MaDK, BatDau, KetThuc)
                VALUES ('HT_H2','HT_4','HT_A','HT_DK2','2021-05-01T08:00:00','2021-05-01T09:00:00');
            END;
            IF @i = 21
                UPDATE dbo.LICH_HEN_PT SET TrangThai = N'Đã hoàn thành',
                    MaCongTacSnapshot = 'HT_C1', DonGiaHoaHongSnapshot = 90000
                WHERE MaDK = 'HT_DK';
        END;
        IF @i BETWEEN 23 AND 28
        BEGIN
            CREATE USER [HT_Viewer] WITHOUT LOGIN;
            INSERT dbo.TAI_KHOAN (MaTK,TenDangNhap,MatKhauHash,VaiTro,MaHV,MaNV,TrangThai)
            SELECT 'HT_TK', N'HT_Viewer', 'test-only-no-login',
                CASE @i WHEN 24 THEN N'Lễ tân' WHEN 25 THEN N'HLV'
                     WHEN 26 THEN N'Quản lý chi nhánh' WHEN 27 THEN N'Giám đốc' ELSE N'Hội viên' END,
                CASE WHEN @i IN (23,28) THEN 'HT_H1' END,
                CASE @i WHEN 24 THEN 'HT_3' WHEN 25 THEN 'HT_1' WHEN 26 THEN 'HT_2' WHEN 27 THEN 'HT_2' END,
                CASE WHEN @i = 28 THEN N'Đã khóa' ELSE N'Hoạt động' END;
        END;

        SET @sanSang = 1;
        IF @i = 1
        BEGIN
            UPDATE dbo.LICH_SU_CONG_TAC SET DenLuc = '20210101' WHERE MaCongTac IN ('HT_C1','HT_C2');
            INSERT dbo.LICH_SU_CONG_TAC (MaCongTac,MaNV,MaCN,ChucVu,TuLuc)
            VALUES ('HT_C4','HT_1','HT_B',N'HLV','20210101'),
                   ('HT_C5','HT_4','HT_A',N'Quản lý chi nhánh','20210101');
            UPDATE dbo.LICH_SU_LUONG SET DenLuc = '20210101' WHERE MaLuong = 'HT_L1';
            INSERT dbo.LICH_SU_LUONG (MaLuong,MaNV,TuLuc,LuongCoBan) VALUES ('HT_L2','HT_1','20210101',15000000);
            UPDATE dbo.DICH_VU_CHI_NHANH SET DenLuc = '20210101' WHERE MaCungCap = 'HT_D1';
            INSERT dbo.DICH_VU_CHI_NHANH (MaCungCap,MaCN,MaLoaiDV,TuLuc) VALUES ('HT_D2','HT_A',@pt,'20210101');
            EXEC dbo.usp_NS_KiemTraBaoPhu @MaNV = 'HT_1';
        END;
        IF @i = 2
            INSERT dbo.LICH_SU_CONG_TAC (MaCongTac,MaNV,MaCN,ChucVu,TuLuc,DenLuc)
            VALUES ('HT_C4','HT_1','HT_B',N'HLV','20210101','20220101');
        IF @i = 3
            INSERT dbo.LICH_SU_CONG_TAC (MaCongTac,MaNV,MaCN,ChucVu,TuLuc)
            VALUES ('HT_C4','HT_4','HT_A',N'Quản lý chi nhánh','20210101');
        IF @i = 4
            INSERT dbo.LICH_SU_LUONG (MaLuong,MaNV,TuLuc,LuongCoBan) VALUES ('HT_L2','HT_1','20210101',15000000);
        IF @i = 5
            INSERT dbo.DICH_VU_CHI_NHANH (MaCungCap,MaCN,MaLoaiDV,TuLuc) VALUES ('HT_D2','HT_A',@pt,'20210101');
        IF @i = 6
            INSERT dbo.LICH_SU_CONG_TAC (MaCongTac,MaNV,MaCN,ChucVu,TuLuc,DenLuc)
            VALUES ('HT_C4','HT_4','HT_A',N'HLV','20200101','20220101'),
                   ('HT_C5','HT_4','HT_B',N'HLV','20210101','20230101');
        IF @i = 7
        BEGIN
            UPDATE dbo.LICH_SU_CONG_TAC SET DenLuc = '20210101' WHERE MaCongTac = 'HT_C1';
            INSERT dbo.LICH_SU_CONG_TAC (MaCongTac,MaNV,MaCN,ChucVu,TuLuc)
            VALUES ('HT_C4','HT_1','HT_B',N'HLV','20210101');
            UPDATE dbo.LICH_SU_CONG_TAC SET DenLuc = '20220101' WHERE MaCongTac = 'HT_C1';
        END;
        IF @i = 8
            INSERT dbo.LICH_SU_CONG_TAC (MaCongTac,MaNV,MaCN,ChucVu,TuLuc)
            VALUES ('HT_C4','HT_1','HT_A',N'HLV','20210101');
        IF @i = 9
            UPDATE dbo.LICH_SU_CONG_TAC SET ChucVu = N'Quản lý chi nhánh' WHERE MaCongTac = 'HT_C1';
        IF @i = 10
        BEGIN
            UPDATE dbo.LICH_SU_CONG_TAC SET DenLuc = '20210101' WHERE MaCongTac = 'HT_C1';
            INSERT dbo.LICH_SU_CONG_TAC (MaCongTac,MaNV,MaCN,ChucVu,TuLuc)
            VALUES ('HT_C4','HT_1','HT_A',N'HLV','2021-01-01T00:00:01');
        END;
        IF @i = 11
        BEGIN
            UPDATE dbo.LICH_SU_LUONG SET DenLuc = '20210101' WHERE MaLuong = 'HT_L1';
            INSERT dbo.LICH_SU_LUONG (MaLuong,MaNV,TuLuc,LuongCoBan)
            VALUES ('HT_L2','HT_1','2021-01-01T00:00:01',15000000);
        END;
        IF @i = 12 DELETE dbo.NHAN_VIEN WHERE MaNV = 'HT_1';
        IF @i = 13 UPDATE dbo.LICH_SU_LUONG SET DenLuc = TuLuc WHERE MaLuong = 'HT_L1';
        IF @i = 14 UPDATE dbo.HOI_VIEN SET CCCD = '001111111111' WHERE MaHV = 'HT_H2';
        IF @i = 15 UPDATE dbo.HOI_VIEN SET SDT = '0912223331' WHERE MaHV = 'HT_H2';
        IF @i = 16
            INSERT dbo.TAI_KHOAN (MaTK,TenDangNhap,MatKhauHash,VaiTro,MaHV,MaNV)
            VALUES ('HT_TK',N'HT_Viewer','test-only-no-login',N'Hội viên','HT_H1','HT_1');
        IF @i = 17
        BEGIN
            UPDATE dbo.LICH_SU_LUONG SET DenLuc = '20210101' WHERE MaLuong = 'HT_L1';
            EXEC dbo.usp_NS_KiemTraBaoPhu @MaNV = 'HT_1';
        END;
        IF @i = 18 UPDATE dbo.LICH_SU_CONG_TAC SET DenLuc = '2021-05-01T08:30:00' WHERE MaCongTac = 'HT_C1';
        IF @i = 19 UPDATE dbo.DICH_VU_CHI_NHANH SET DenLuc = '2021-05-01T08:30:00' WHERE MaCungCap = 'HT_D1';
        IF @i = 20 UPDATE dbo.LICH_HEN_PT SET TrangThai = N'Đã hoàn thành',
            MaCongTacSnapshot = 'HT_C1', DonGiaHoaHongSnapshot = 100000 WHERE MaDK = 'HT_DK';
        IF @i = 21 UPDATE dbo.LICH_SU_LUONG SET DonGiaHoaHongPT = 100000 WHERE MaLuong = 'HT_L1';
        IF @i = 22 UPDATE dbo.LICH_HEN_PT SET MaCN = 'HT_B' WHERE MaDK = 'HT_DK';

        -- AS USER gắn với từng lệnh EXECUTE. Khi lệnh kết thúc hoặc lỗi, ngữ cảnh
        -- tự trở về người chạy trước khi ROLLBACK xóa user tạm của ca đó.
        IF @i IN (23,28) ALTER ROLE Role_HoiVien ADD MEMBER [HT_Viewer];
        IF @i = 23
            EXECUTE (N'
                IF (SELECT COUNT(*) FROM dbo.v_HoiVien_CaNhan) <> 1
                   OR NOT EXISTS (SELECT 1 FROM dbo.v_HoiVien_CaNhan WHERE MaHV = ''HT_H1'')
                   OR HAS_PERMS_BY_NAME(N''dbo.TAI_KHOAN'', N''OBJECT'', N''SELECT'') = 1
                   OR HAS_PERMS_BY_NAME(N''dbo.HOI_VIEN'', N''OBJECT'', N''SELECT'') = 1
                    THROW 51423, N''Sai phạm vi hồ sơ cá nhân.'', 1;') AS USER = 'HT_Viewer';
        IF @i = 24
        BEGIN
            ALTER ROLE Role_LeTan ADD MEMBER [HT_Viewer];
            EXECUTE (N'
                INSERT dbo.v_LeTan_DangKy (MaHV,HoTen,SDT,CCCD)
                VALUES (''HT_H3'',N''Hội viên C'',''0912223333'',''003333333333'');
                UPDATE dbo.v_LeTan_HoiVien SET Email = N''ht@example.invalid'' WHERE MaHV = ''HT_H3'';
                IF EXISTS (SELECT 1 FROM dbo.v_LeTan_DangKy)
                   OR NOT EXISTS (SELECT 1 FROM dbo.v_LeTan_HoiVien WHERE MaHV = ''HT_H3''
                        AND Email = N''ht@example.invalid'' AND DiemLoyalty = 0 AND MaHang = ''SILVER'')
                   OR HAS_PERMS_BY_NAME(N''dbo.v_LeTan_HoiVien'',N''OBJECT'',N''UPDATE'',N''DiemLoyalty'',N''COLUMN'') = 1
                    THROW 51424, N''Sai phân quyền lễ tân.'', 1;') AS USER = 'HT_Viewer';
            -- Đối chiếu CCCD bằng người chạy sau khi ra khỏi quyền lễ tân.
            IF NOT EXISTS (SELECT 1 FROM dbo.HOI_VIEN WHERE MaHV = 'HT_H3'
                           AND CCCD = '003333333333' AND ChiTieu12ThangHienTai = 0)
                THROW 51434, N'Chưa lưu đúng CCCD hoặc chi tiêu khởi tạo.', 1;
        END;
        IF @i = 25
        BEGIN
            ALTER ROLE Role_HLV ADD MEMBER [HT_Viewer];
            EXECUTE (N'
                IF NOT EXISTS (SELECT 1 FROM dbo.v_HLV_LichDay WHERE MaHV = ''HT_H1'')
                   OR EXISTS (SELECT 1 FROM dbo.v_HLV_LichDay WHERE MaHV = ''HT_H2'')
                   OR HAS_PERMS_BY_NAME(N''dbo.LICH_SU_LUONG'',N''OBJECT'',N''SELECT'') = 1
                    THROW 51425, N''Sai quyền HLV.'', 1;') AS USER = 'HT_Viewer';
        END;
        IF @i = 26
        BEGIN
            ALTER ROLE Role_QuanLyCN ADD MEMBER [HT_Viewer];
            EXECUTE (N'
                IF NOT EXISTS (SELECT 1 FROM dbo.v_QuanLyCN_NhanSu WHERE MaNV = ''HT_1'')
                   OR EXISTS (SELECT 1 FROM dbo.v_QuanLyCN_NhanSu WHERE MaCN <> ''HT_A'')
                    THROW 51426, N''Sai phạm vi chi nhánh.'', 1;') AS USER = 'HT_Viewer';
        END;
        IF @i = 27
        BEGIN
            ALTER ROLE Role_GiamDoc ADD MEMBER [HT_Viewer];
            EXECUTE (N'
                IF NOT EXISTS (SELECT 1 FROM dbo.v_GiamDoc_NhanSuLuong WHERE MaNV = ''HT_1'' AND LuongCoBan = 12000000)
                   OR NOT EXISTS (SELECT 1 FROM dbo.v_GiamDoc_NhanSuLuong WHERE MaNV = ''HT_3'')
                    THROW 51427, N''Thiếu dữ liệu báo cáo cấp công ty.'', 1;') AS USER = 'HT_Viewer';
        END;
        IF @i = 28
            EXECUTE (N'
                IF EXISTS (SELECT 1 FROM dbo.v_HoiVien_CaNhan)
                    THROW 51428, N''Tài khoản bị khóa còn đọc được hồ sơ.'', 1;') AS USER = 'HT_Viewer';
        IF @i = 29
        BEGIN
            IF (SELECT COUNT(*) FROM dbo.HANG_HOI_VIEN WHERE
                   (TenHang = N'Silver' AND NguongChiTieu = 0)
                OR (TenHang = N'Gold' AND NguongChiTieu = 10000000)
                OR (TenHang = N'Platinum' AND NguongChiTieu = 30000000)) <> 3
               OR NOT EXISTS (SELECT 1 FROM dbo.HOI_VIEN WHERE MaHV = 'HT_H1'
                    AND MaHang = 'SILVER' AND DiemLoyalty = 0 AND ChiTieu12ThangHienTai = 0 AND TrangThai = N'Hoạt động')
               OR (SELECT COUNT(*) FROM sys.database_principals WHERE type = 'R' AND name IN
                    (N'Role_HoiVien',N'Role_LeTan',N'Role_HLV',N'Role_QuanLyCN',N'Role_GiamDoc')) <> 5
                THROW 51429, N'Sai hạng, mặc định hội viên hoặc số role.', 1;
        END;
        IF @i = 30
        BEGIN
            UPDATE dbo.DICH_VU_CHI_NHANH SET DenLuc = '20210101' WHERE MaCungCap = 'HT_D1';
            INSERT dbo.DICH_VU_CHI_NHANH (MaCungCap,MaCN,MaLoaiDV,TuLuc)
            VALUES ('HT_D2','HT_A',@pt,'20220101'), ('HT_D3','HT_B',@pt,'20200101');
        END;
        IF USER_NAME() <> @nguoiChay
            THROW 51435, N'Ngữ cảnh người dùng chưa được khôi phục.', 1;
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        SELECT @err = ERROR_NUMBER(),
               @msg = CONCAT(COALESCE(ERROR_PROCEDURE(), N'Batch'), N' (dòng ', ERROR_LINE(), N') ', ERROR_MESSAGE());
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    END CATCH;
    UPDATE @KQ SET ThucTe = @err, ChiTiet = @msg,
        Dat = CASE WHEN @sanSang = 1 AND @err = CanNhan THEN 1 ELSE 0 END
    WHERE STT = @i;
    IF EXISTS (SELECT 1 FROM @KQ WHERE STT = @i AND Dat = 0)
    BEGIN
        DECLARE @loi NVARCHAR(2048);
        SELECT @loi = CONCAT(N'FAIL #', STT, N' | ', Ten, N' | Cần ', CanNhan, N', nhận ', ThucTe,
                             N' | ', COALESCE(ChiTiet, N'Không phát sinh lỗi dự kiến.'))
        FROM @KQ WHERE STT = @i;
        PRINT @loi;
    END;
    SET @i += 1;
END;
SELECT STT, Ten, CanNhan, ThucTe, CASE Dat WHEN 1 THEN 'PASS' ELSE 'FAIL' END AS KetQua, ChiTiet
FROM @KQ ORDER BY STT;
IF EXISTS (SELECT 1 FROM @KQ WHERE Dat IS NULL OR Dat = 0)
BEGIN
    DECLARE @tongKet NVARCHAR(2048);
    SELECT TOP (1) @tongKet = CONCAT(N'Ca lỗi đầu tiên #', STT, N' — ', Ten,
        N'. Cần ', CanNhan, N', nhận ', ThucTe, N'. Xem các dòng FAIL trong Messages hoặc Results.')
    FROM @KQ WHERE Dat IS NULL OR Dat = 0 ORDER BY STT;
    THROW 51499, @tongKet, 1;
END;
PRINT N'HIEU-01: PASS 30/30. Dữ liệu thử đã được hoàn tác.';
GO
