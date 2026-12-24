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
-- (Placeholder cho Tuan bo sung - KB03, KB04, KB05)
-- ============================================================================


-- ============================================================================
-- [SLICE 3 - HIEU] CHI MUC HOI_VIEN, LICH_SU_CONG_TAC, LICH_SU_LUONG
-- (Placeholder cho Hieu bo sung - KB06, KB07)
-- ============================================================================


-- ============================================================================
-- [SLICE 4 - TAI] PARTITION HOA_DON & CHI MUC HOA_DON, CT_HOA_DON
-- (Placeholder cho Tai bo sung - KB08, KB10)
-- ============================================================================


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


-- BEGIN HIEU-03 / 05
GO
USE [FitLifeHub_Physical_New];
GO

-- HIEU-03 | Ghép phần này vào 05 của nhóm. Chạy trên CSDL vật lý đã chọn.
-- Giữ các UQ do 02 định nghĩa. Rà soát trùng khóa và chi phí ghi trước khi hợp nhất.
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET QUOTED_IDENTIFIER ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID('dbo.LICH_SU_CONG_TAC')
               AND name=N'UX_H3_CongTac_NV_TuLuc')
    CREATE UNIQUE NONCLUSTERED INDEX UX_H3_CongTac_NV_TuLuc
    ON dbo.LICH_SU_CONG_TAC (MaNV,TuLuc) INCLUDE (DenLuc,MaCN,ChucVu);

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID('dbo.LICH_SU_LUONG')
               AND name=N'UX_H3_Luong_NV_TuLuc')
    CREATE UNIQUE NONCLUSTERED INDEX UX_H3_Luong_NV_TuLuc
    ON dbo.LICH_SU_LUONG (MaNV,TuLuc) INCLUDE (DenLuc,LuongCoBan,DonGiaHoaHongPT);
GO
-- Tùy chọn, KHÔNG thực thi. Chỉ thử riêng sau khi Tài và Tuấn rà soát index hiện có,
-- partition của HOA_DON và kết quả đo. Xóa /* và */ nếu quyết định chạy đoạn này.
/*
CREATE INDEX IX_H3_HD_HetHan ON dbo.HOA_DON (NgayLap,MaHV) WHERE TrangThai=N'Đã thanh toán';
CREATE INDEX IX_H3_HD_HaiBien ON dbo.HOA_DON (MaHV,NgayLap)
    INCLUDE (SoTienThucTra) WHERE TrangThai=N'Đã thanh toán';
CREATE INDEX IX_H3_Lich_HLV_KetThuc ON dbo.LICH_HEN_PT (MaHLV,KetThuc)
    INCLUDE (MaCN,BatDau,TrangThai,MaCongTacSnapshot);
CREATE INDEX IX_H3_Lich_HoanThanh ON dbo.LICH_HEN_PT (BatDau,MaCN,MaHLV)
    INCLUDE (DonGiaHoaHongSnapshot,DiemDanhGia) WHERE TrangThai=N'Đã hoàn thành';
*/

-- END HIEU-03 / 05
