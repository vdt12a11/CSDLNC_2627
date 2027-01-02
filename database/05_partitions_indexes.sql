-- ============================================================================
-- 05_partitions_indexes.sql ([P2 - CHUNG-02] - 4 Lat cat)
-- Muc dich: Cai dat Muc 3 - Horizontal Partitioning (CHECK_IN, HOA_DON)
-- va Bang Chi muc Tong hop toan CSDL (Covering / Filtered / Non-Clustered)
-- theo 10 quy tac Wish-list (Slide Chap09 trang 64-65 / Trello: 62-63 & seminar#1.pdf).
--
-- Quy uoc chia 4 Lat cat (tranh xung dot Git khi 4 thanh vien cung code):
--   - [SLICE 1 - TUNG]: CHECK_IN (Partitioned), DANG_KY_GOI (KB01, KB02, KB09)
--   - [SLICE 2 - TUAN]: LICH_HEN_PT, LICH_SU_TON_KHO, TON_KHO (KB03, KB04, KB05)
--   - [SLICE 3 - HIEU]: HOI_VIEN, LICH_SU_CONG_TAC (KB06, KB07)
--   - [SLICE 4 - TAI] : HOA_DON (Partitioned), CT_HOA_DON (KB08, KB10)
-- ============================================================================

USE FitLifeHub_Physical_New;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- ============================================================================
-- [SLICE 1 - TUNG] PARTITION CHECK_IN & CHI MUC CHECK_IN / DANG_KY_GOI
-- Pham vi: KB01 (QR < 50ms), KB02 (Lich su vao/ra), KB09 (Bao cao lap day)
-- ============================================================================

-- 1. Filegroups & .ndf cho Partitioning bang CHECK_IN (tu dong dung InstanceDefaultDataPath)
DECLARE @DataPath NVARCHAR(512) = CAST(SERVERPROPERTY('InstanceDefaultDataPath') AS NVARCHAR(512));
IF RIGHT(@DataPath, 1) <> N'\' SET @DataPath += N'\';

DECLARE @FileGroups TABLE (FGName SYSNAME);
-- P1 (FG_CI_ARCHIVE): < 2025-10-01 (phan vung trong ben trai cho SWITCH/MERGE);
-- P2..P6: 2025Q4..2026Q4 (du lieu thuc te 2025-12-17 -> 2026-12-16); P7: >= 2027-01-01
INSERT INTO @FileGroups (FGName) VALUES
    (N'FG_CI_ARCHIVE'), (N'FG_CI_2025Q4'), (N'FG_CI_2026Q1'), (N'FG_CI_2026Q2'),
    (N'FG_CI_2026Q3'), (N'FG_CI_2026Q4'), (N'FG_CI_FUTURE');

DECLARE @fg SYSNAME, @sql NVARCHAR(MAX), @ndf NVARCHAR(1000);
DECLARE fg_cur CURSOR LOCAL FAST_FORWARD FOR SELECT FGName FROM @FileGroups;
OPEN fg_cur;
FETCH NEXT FROM fg_cur INTO @fg;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF NOT EXISTS (SELECT 1 FROM sys.filegroups WHERE name = @fg)
    BEGIN
        SET @sql = N'ALTER DATABASE [FitLifeHub_Physical_New] ADD FILEGROUP [' + @fg + N'];';
        EXEC sp_executesql @sql;
    END;

    IF NOT EXISTS (SELECT 1 FROM sys.database_files WHERE name = @fg + N'_File')
    BEGIN
        SET @ndf = @DataPath + N'FitLifeHub_' + @fg + N'.ndf';
        SET @sql = N'ALTER DATABASE [FitLifeHub_Physical_New] ADD FILE '
                 + N'(NAME = N''' + @fg + N'_File'', FILENAME = N''' + @ndf + N''', '
                 + N'SIZE = 8MB, FILEGROWTH = 16MB) TO FILEGROUP [' + @fg + N'];';
        EXEC sp_executesql @sql;
    END;

    FETCH NEXT FROM fg_cur INTO @fg;
END;
CLOSE fg_cur;
DEALLOCATE fg_cur;
GO

-- 2. Partition Function & Partition Scheme cho CHECK_IN (RANGE RIGHT theo Quy)
IF NOT EXISTS (SELECT 1 FROM sys.partition_functions WHERE name = N'pf_CheckIn_Quarterly')
BEGIN
    CREATE PARTITION FUNCTION pf_CheckIn_Quarterly (DATETIME2(0))
    AS RANGE RIGHT FOR VALUES (
        '2025-10-01T00:00:00',
        '2026-01-01T00:00:00',
        '2026-04-01T00:00:00',
        '2026-07-01T00:00:00',
        '2026-10-01T00:00:00',
        '2027-01-01T00:00:00'
    );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.partition_schemes WHERE name = N'ps_CheckIn_Quarterly')
BEGIN
    CREATE PARTITION SCHEME ps_CheckIn_Quarterly
    AS PARTITION pf_CheckIn_Quarterly
    TO (
        FG_CI_ARCHIVE, FG_CI_2025Q4, FG_CI_2026Q1, FG_CI_2026Q2,
        FG_CI_2026Q3, FG_CI_2026Q4, FG_CI_FUTURE
    );
END;
GO

-- 3. Chi muc CHECK_IN (Aligned voi Partition Scheme; PK_CHECK_IN van la Non-Clustered tren PRIMARY)
IF OBJECT_ID(N'dbo.CHECK_IN', N'U') IS NOT NULL
BEGIN
    -- #1: Unique Clustered Index phan vung theo (ThoiGianVao, MaCheckIn)
    -- Dung UNIQUE de loai bo 4-byte hidden uniquifier tren 570k dong & tang la NC indexes
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.CHECK_IN') AND name = N'CIX_CHECK_IN_ThoiGianVao')
    BEGIN
        CREATE UNIQUE CLUSTERED INDEX CIX_CHECK_IN_ThoiGianVao
        ON dbo.CHECK_IN (ThoiGianVao, MaCheckIn)
        ON ps_CheckIn_Quarterly (ThoiGianVao);
    END;

    -- #2: Lich su vao/ra cua 1 hoi vien (KB02) - Covering Index, khong INCLUDE MaCheckIn
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.CHECK_IN') AND name = N'IX_CHECK_IN_HV_ThoiGianVao')
    BEGIN
        CREATE NONCLUSTERED INDEX IX_CHECK_IN_HV_ThoiGianVao
        ON dbo.CHECK_IN (MaHV, ThoiGianVao DESC)
        INCLUDE (MaCN, MaCua, ThoiGianRa)
        ON ps_CheckIn_Quarterly (ThoiGianVao);
    END;

    -- #3: Bao cao / Backfill lap day theo chi nhanh & khung gio (KB09) - Covering Index
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.CHECK_IN') AND name = N'IX_CHECK_IN_CN_ThoiGianVao')
    BEGIN
        CREATE NONCLUSTERED INDEX IX_CHECK_IN_CN_ThoiGianVao
        ON dbo.CHECK_IN (MaCN, ThoiGianVao)
        INCLUDE (MaHV, ThoiGianRa)
        ON ps_CheckIn_Quarterly (ThoiGianVao);
    END;
END;
GO

-- 4. Chi muc DANG_KY_GOI (Khong INCLUDE MaDK vi la Clustered PK)
IF OBJECT_ID(N'dbo.DANG_KY_GOI', N'U') IS NOT NULL
BEGIN
    -- #4: Gop trung Leftmost Prefix (MaHV, ...) phuc vu KB01 (QR < 50ms) & KB03 (goi PT con han)
    -- Luu y: SP/Trigger phai loc hang TrangThai = N'Hoạt động' de Optimizer dung Filtered Index
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.DANG_KY_GOI') AND name = N'IX_DANG_KY_GOI_HV_Active')
    BEGIN
        CREATE NONCLUSTERED INDEX IX_DANG_KY_GOI_HV_Active
        ON dbo.DANG_KY_GOI (MaHV, NgayKetThuc DESC)
        INCLUDE (MaGoi, MaLoaiDV, NgayBatDau, SoBuoiPTConLai)
        WHERE TrangThai = N'Hoạt động';
    END;

    -- #5: Doi chieu hoa don ban goi (KB08, RB06/RB27)
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.DANG_KY_GOI') AND name = N'IX_DANG_KY_GOI_HD_CTHD')
    BEGIN
        CREATE NONCLUSTERED INDEX IX_DANG_KY_GOI_HD_CTHD
        ON dbo.DANG_KY_GOI (MaHD, MaCTHD)
        INCLUDE (MaHV, MaGoi, TrangThai);
    END;
END;
GO


-- ============================================================================
-- [SLICE 2 - TUAN] CHI MUC LICH_HEN_PT, LICH_SU_TON_KHO, TON_KHO
-- Pham vi: KB03 (Vong doi Lich PT & VD2 Chong Overbooking), KB04 (Danh muc & Ton kho),
--          KB05 (Nhap/Dieu chinh kho & Tra cuu The kho Cardex), ho tro VD5.
--
-- Sang loc theo 10 Quy tac Wish-list (Slide Chap09 trang 62-65):
--   - Loai bo index phu tren 4 bang danh muc nho < 200 dong (LOAI_DICH_VU: 6,
--     LOAI_SAN_PHAM: 8, GOI_DICH_VU: 30, SAN_PHAM_BAN_LE: 150) -> QT 1.
--   - Loai bo index phu tren TON_KHO (1.800 dong ~14 trang 8KB, da Seek theo
--     PK_TON_KHO (MaCN, MaSP) va SoLuong bi UPDATE lien tuc) & DON_NHAP_HANG
--     (3.300 dong, tan suat doc thap 12-30 lan/ngay) -> QT 1, 4, 8.
--   - Loai bo IX_LICH_HEN_PT_DK_Booked sau PR #17 (Check-in tach bach khoi
--     SoBuoiPTConLai / LICH_HEN_PT theo dung RB22) -> khong con truy van dung.
--   - Khong dua Clustered PK (MaLich / MaLSTK) vao INCLUDE vi SQL Server tu luu o tang la.
-- ============================================================================

-- 1. Chi muc LICH_HEN_PT (~102.300 dong; PK_LICH_HEN_PT Clustered tren MaLich)
IF OBJECT_ID(N'dbo.LICH_HEN_PT', N'U') IS NOT NULL
BEGIN
    -- Don sach chi muc cu neu da tung tao truoc PR #17
    IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.LICH_HEN_PT') AND name = N'IX_LICH_HEN_PT_DK_Booked')
        DROP INDEX IX_LICH_HEN_PT_DK_Booked ON dbo.LICH_HEN_PT;

    -- #6 (QT 3, 4, 7): VD2 Chong Overbooking & KB03 Xem khung gio trong cua HLV
    -- Filtered Index loai bo cac dong N'Hủy', Index Seek 0 Key Lookup
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.LICH_HEN_PT') AND name = N'IX_LICH_HEN_PT_HLV_Active')
    BEGIN
        CREATE NONCLUSTERED INDEX IX_LICH_HEN_PT_HLV_Active
        ON dbo.LICH_HEN_PT (MaHLV, BatDau, KetThuc)
        INCLUDE (MaHV, MaCN, TrangThai)
        WHERE TrangThai IN (N'Đã đặt', N'Đã hoàn thành');
    END;

    -- #7 (QT 3, 4, 5b): KB03 Hoi vien xem lich tap PT & danh gia (0 Sort, 0 Key Lookup)
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.LICH_HEN_PT') AND name = N'IX_LICH_HEN_PT_HV_BatDau')
    BEGIN
        CREATE NONCLUSTERED INDEX IX_LICH_HEN_PT_HV_BatDau
        ON dbo.LICH_HEN_PT (MaHV, BatDau DESC)
        INCLUDE (MaHLV, MaCN, MaDK, KetThuc, TrangThai, DiemDanhGia);
    END;

    -- #8 (QT 3, 6, 7): Ho tro VD5 / KB07 (usp_TinhHoaHongVaHieuSuatPT tinh hoa hong
    -- Snapshot & diem danh gia trung binh HLV theo thang va chi nhanh)
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.LICH_HEN_PT') AND name = N'IX_LICH_HEN_PT_Completed_Commission')
    BEGIN
        CREATE NONCLUSTERED INDEX IX_LICH_HEN_PT_Completed_Commission
        ON dbo.LICH_HEN_PT (BatDau, MaCN, MaHLV)
        INCLUDE (DonGiaHoaHongSnapshot, DiemDanhGia, MaCongTacSnapshot)
        WHERE TrangThai = N'Đã hoàn thành';
    END;
END;
GO

-- 2. Chi muc LICH_SU_TON_KHO (~180.000 dong; PK_LICH_SU_TON_KHO Clustered tren MaLSTK)
IF OBJECT_ID(N'dbo.LICH_SU_TON_KHO', N'U') IS NOT NULL
BEGIN
    -- #9 (QT 3, 4, 5b, 7): KB05 Tra cuu the kho (Cardex) theo chi nhanh + san pham
    -- sap moi nhat -> Covering Index Seek, 0 Sort, 0 Key Lookup
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.LICH_SU_TON_KHO') AND name = N'IX_LSTK_CN_SP_ThoiDiem')
    BEGIN
        CREATE NONCLUSTERED INDEX IX_LSTK_CN_SP_ThoiDiem
        ON dbo.LICH_SU_TON_KHO (MaCN, MaSP, ThoiDiem DESC)
        INCLUDE (LoaiBienDong, SoLuongThayDoi, SoLuongSauBienDong, MaChungTu, MaNVThucHien);
    END;
END;
GO


-- ============================================================================
-- [SLICE 3 - HIEU] CHI MUC HOI_VIEN, LICH_SU_CONG_TAC, LICH_SU_LUONG
-- ============================================================================

-- KB07: tra nhân sự theo chi nhánh và thời điểm công tác.
-- UQ_LSCT_NV_Tu và UQ_LSL_NV_Tu trong 02 đã hỗ trợ tra lịch sử theo nhân viên.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.LICH_SU_CONG_TAC')
               AND name = N'IX_LSCT_CN_TuLuc')
    CREATE NONCLUSTERED INDEX IX_LSCT_CN_TuLuc
        ON dbo.LICH_SU_CONG_TAC (MaCN, TuLuc DESC)
        INCLUDE (MaNV, ChucVu, DenLuc);
GO

-- KB10: đếm theo hạng trên index hẹp. KB06 tra SĐT/CCCD qua UNIQUE trong 02.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.HOI_VIEN')
               AND name = N'IX_HOI_VIEN_MaHang')
    CREATE NONCLUSTERED INDEX IX_HOI_VIEN_MaHang ON dbo.HOI_VIEN (MaHang);
GO


-- ============================================================================
-- [SLICE 4 - TAI] PARTITION HOA_DON & CHI MUC HOA_DON, CT_HOA_DON
-- ============================================================================

-- Giữ khóa chính NONCLUSTERED trên PRIMARY để FK từ CT_HOA_DON
-- tiếp tục tham chiếu MaHD mà không cần sửa lược đồ chi tiết.
IF NOT EXISTS (
    SELECT 1 FROM sys.partition_functions WHERE name = N'pf_HoaDon_Quarter'
)
    EXEC(N'CREATE PARTITION FUNCTION pf_HoaDon_Quarter (DATETIME2(0))
        AS RANGE RIGHT FOR VALUES
        (''20250101'', ''20250401'', ''20250701'', ''20251001'',
         ''20260101'', ''20260401'', ''20260701'', ''20261001'', ''20270101'')');
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.partition_schemes WHERE name = N'ps_HoaDon_Quarter'
)
BEGIN
    IF CONVERT(INT, SERVERPROPERTY('EngineEdition')) = 5
        EXEC(N'CREATE PARTITION SCHEME ps_HoaDon_Quarter
            AS PARTITION pf_HoaDon_Quarter ALL TO ([PRIMARY])');
    ELSE
    BEGIN
        DECLARE @DataPath NVARCHAR(4000) =
            CONVERT(NVARCHAR(4000), SERVERPROPERTY('InstanceDefaultDataPath'));
        IF NULLIF(@DataPath, N'') IS NULL
            THROW 52120, N'Không xác định được thư mục dữ liệu SQL Server.', 1;
        IF RIGHT(@DataPath, 1) NOT IN (N'/', N'\')
            SET @DataPath += CASE WHEN CHARINDEX(N'\', @DataPath) > 0 THEN N'\' ELSE N'/' END;

        DECLARE @Quarter INT = 0;
        DECLARE @Filegroup SYSNAME;
        DECLARE @FilePath NVARCHAR(4000);
        DECLARE @Command NVARCHAR(MAX);
        DECLARE @Destinations NVARCHAR(MAX) = N'[PRIMARY]';
        WHILE @Quarter < 8
        BEGIN
            SET @Filegroup = CONCAT(N'FG_HoaDon_', 2025 + @Quarter / 4, N'Q', 1 + @Quarter % 4);
            IF NOT EXISTS (SELECT 1 FROM sys.filegroups WHERE name = @Filegroup)
            BEGIN
                SET @Command = N'ALTER DATABASE ' + QUOTENAME(DB_NAME())
                    + N' ADD FILEGROUP ' + QUOTENAME(@Filegroup);
                EXEC sys.sp_executesql @Command;
            END;

            IF NOT EXISTS (
                SELECT 1 FROM sys.database_files f
                JOIN sys.filegroups g ON g.data_space_id = f.data_space_id
                WHERE g.name = @Filegroup AND f.type = 0 AND f.state = 0
            )
            BEGIN
                SET @FilePath = @DataPath + DB_NAME() + N'_' + @Filegroup + N'.ndf';
                SET @Command = N'ALTER DATABASE ' + QUOTENAME(DB_NAME())
                    + N' ADD FILE (NAME = ' + QUOTENAME(@Filegroup)
                    + N', FILENAME = N''' + REPLACE(@FilePath, N'''', N'''''')
                    + N''', SIZE = 8MB, FILEGROWTH = 8MB) TO FILEGROUP ' + QUOTENAME(@Filegroup);
                EXEC sys.sp_executesql @Command;
            END;
            SET @Destinations += N', ' + QUOTENAME(@Filegroup);
            SET @Quarter += 1;
        END;

        SET @Command = N'CREATE PARTITION SCHEME ps_HoaDon_Quarter
            AS PARTITION pf_HoaDon_Quarter TO (' + @Destinations + N', [PRIMARY])';
        EXEC sys.sp_executesql @Command;
    END;
END;
GO

IF NOT EXISTS (
    SELECT 1
    FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.HOA_DON')
      AND name = N'CX_HOA_DON_NgayLap_MaHD'
)
    CREATE UNIQUE CLUSTERED INDEX CX_HOA_DON_NgayLap_MaHD
        ON dbo.HOA_DON (NgayLap, MaHD)
        ON ps_HoaDon_Quarter(NgayLap);
ELSE IF EXISTS (
    SELECT 1
    FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.HOA_DON')
      AND name = N'CX_HOA_DON_NgayLap_MaHD'
      AND is_unique = 0
)
    CREATE UNIQUE CLUSTERED INDEX CX_HOA_DON_NgayLap_MaHD
        ON dbo.HOA_DON (NgayLap, MaHD)
        WITH (DROP_EXISTING = ON)
        ON ps_HoaDon_Quarter(NgayLap);
GO

-- KB08: lọc bằng MaHV và TrangThai trước khi đọc khoảng ngày ở biên 12 tháng.
-- KB10: báo cáo doanh thu ngày đọc PK (Ngay, MaCN) của bảng tổng hợp.
-- Không thêm chỉ mục (MaCN, NgayLap) trên HOA_DON cho luồng báo cáo này.
IF NOT EXISTS (
    SELECT 1
    FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.HOA_DON')
      AND name = N'IX_HOA_DON_MaHV_TrangThai_NgayLap'
)
    CREATE NONCLUSTERED INDEX IX_HOA_DON_MaHV_TrangThai_NgayLap
        ON dbo.HOA_DON (MaHV, TrangThai, NgayLap)
        INCLUDE (SoTienThucTra)
        ON ps_HoaDon_Quarter(NgayLap);
GO


-- Covering index cho top gói (KB10) và top sản phẩm theo chi nhánh.
-- Trên 300.000 chi tiết thử nghiệm, logical reads của CT_HOA_DON giảm
-- từ 2.287 xuống 716 (top gói) và 1.076 (top sản phẩm); kết quả top 10 giữ nguyên.
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.CT_HOA_DON') AND name = N'IX_CT_HOA_DON_Goi'
)
    CREATE NONCLUSTERED INDEX IX_CT_HOA_DON_Goi
        ON dbo.CT_HOA_DON (MaGoi)
        INCLUDE (SoLuong, ThanhTien)
        WHERE MaGoi IS NOT NULL;
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.CT_HOA_DON') AND name = N'IX_CT_HOA_DON_SP'
)
    CREATE NONCLUSTERED INDEX IX_CT_HOA_DON_SP
        ON dbo.CT_HOA_DON (MaSP)
        INCLUDE (SoLuong, ThanhTien)
        WHERE MaSP IS NOT NULL;
GO


-- Kiểm chứng phân vùng hóa đơn, biên ngày, filegroup và số dòng trong SSMS.
SELECT p.partition_number AS PhanVung,
       CONVERT(DATE, lower_bound.value) AS TuNgay,
       CONVERT(DATE, upper_bound.value) AS DenTruocNgay,
       fg.name AS Filegroup,
       p.rows AS SoHoaDon
FROM sys.partitions p
JOIN sys.indexes i ON i.object_id = p.object_id AND i.index_id = p.index_id
JOIN sys.partition_schemes ps ON ps.data_space_id = i.data_space_id
JOIN sys.destination_data_spaces ds ON ds.partition_scheme_id = ps.data_space_id
    AND ds.destination_id = p.partition_number
JOIN sys.filegroups fg ON fg.data_space_id = ds.data_space_id
LEFT JOIN sys.partition_range_values lower_bound ON lower_bound.function_id = ps.function_id
    AND lower_bound.boundary_id = p.partition_number - 1
LEFT JOIN sys.partition_range_values upper_bound ON upper_bound.function_id = ps.function_id
    AND upper_bound.boundary_id = p.partition_number
WHERE p.object_id = OBJECT_ID(N'dbo.HOA_DON')
    AND i.name = N'CX_HOA_DON_NgayLap_MaHD'
ORDER BY p.partition_number;
GO


-- ============================================================================
-- KIEM CHUNG PARTITION & CHI MUC [SLICE 1 - TUNG]
-- ============================================================================
SELECT
    OBJECT_NAME(p.object_id) AS TenBang,
    p.partition_number       AS PartitionNo,
    p.rows                   AS SoDong
FROM sys.partitions p
JOIN sys.indexes i ON i.object_id = p.object_id AND i.index_id = p.index_id
WHERE p.object_id = OBJECT_ID(N'dbo.CHECK_IN')
  AND i.type IN (0, 1)
ORDER BY PartitionNo;
GO

SELECT
    OBJECT_NAME(i.object_id) AS TenBang,
    i.name                   AS TenIndex,
    i.type_desc              AS Loai,
    i.has_filter             AS CoFilter
FROM sys.indexes i
WHERE i.object_id IN (OBJECT_ID(N'dbo.CHECK_IN'), OBJECT_ID(N'dbo.DANG_KY_GOI'))
  AND (i.name LIKE N'IX_%' OR i.name LIKE N'CIX_%')
ORDER BY TenBang, TenIndex;
GO
