-- ============================================================================
-- File: benchmarks/benchmark_tung_kb01_02_09.sql
-- Phu trach: Nguyen Son Tung (23120399) | Review cheo: Van Duc Tuan (23120397)
-- Hang muc Trello: [P2 - TUNG-04] Phan tich Chap09, Do thi truy xuat & Do 3 muc
--                  cho KB01, KB02, KB09 + Do chi phi ghi (Check-in / Check-out)
--
-- Quy mo du lieu thuc nghiem (khop giua FitLifeHub_BCNF_Old va Physical_New):
--   - CHECK_IN                  : 570.000 dong    - CT_HOA_DON      : 300.000 dong
--   - HOA_DON                   : 180.000 dong    - DANG_KY_GOI     : 110k-120k dong
--   - HOI_VIEN                  :  80.000 dong    - THONG_KE_LAP_DAY:  55.805 dong
--   - LUOT_CHECK_IN_DANG_MO     :     240 dong    - DICH_VU_CN      :      80 dong
--   - CUA_KIEM_SOAT             :      48 dong    - GOI_DICH_VU     :      30 dong
--   - CHI_NHANH                 :      12 dong
--
-- Ba muc so sanh:
--   * MUC 1 (Baseline 3NF/BCNF): FitLifeHub_BCNF_Old (chi co PK/UQ mac dinh Giai doan 1).
--   * MUC 2 (Physical Schema & Denormalization, chua co Non-Clustered Index Slice 1):
--       FitLifeHub_Physical_New voi Phi chuan hoa (MaHV, MaGoi, MaLoaiDV tren DANG_KY_GOI;
--       MaCN tren CHECK_IN) + Bang rut trich (LUOT_CHECK_IN_DANG_MO, THONG_KE_LAP_DAY_KHUNG_GIO),
--       tam DISABLE cac Non-Clustered Index Slice 1 de tach rieng hieu qua cua Muc 2.
--   * MUC 3 (Full Physical Optimization - Muc 2 + Covering/Filtered Index + Partition CHECK_IN):
--       REBUILD & ENABLE day du Chi muc Slice 1 + Partition Elimination tren CHECK_IN.
--   * PHAN 4 (Write Overhead Trade-off):
--       Do chi phi INSERT CHECK_IN + UPDATE Check-out qua 3 Muc trong giao dich ROLLBACK.
--
-- Huong dan chup anh Actual Execution Plan tren SSMS:
--   1. Mo file nay tren SSMS, bam Ctrl + M (Include Actual Execution Plan).
--   2. Chay toan bo file 1 lan (F5) de lam am Buffer Cache va xem log STATISTICS IO/TIME.
--   3. Boi den tung khoi co nhan [CHUP ANH SSMS: ...] o PHAN 1 (Muc 1) va PHAN 3 (Muc 3)
--      roi bam F5 -> chup tab Execution Plan luu vao benchmarks/screenshots/.
-- ============================================================================

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
GO

PRINT N'============================================================================';
PRINT N'BUOC 0: KIEM TRA QUY MO DU LIEU & LAM AM BUFFER CACHE (WARM-UP)';
PRINT N'============================================================================';
GO

USE FitLifeHub_Physical_New;
GO

SELECT
    t.name AS TenBang,
    SUM(p_new.rows) AS SoDong_Physical_New,
    ISNULL((
        SELECT SUM(p_old.rows)
        FROM FitLifeHub_BCNF_Old.sys.tables t_old
        JOIN FitLifeHub_BCNF_Old.sys.partitions p_old
          ON p_old.object_id = t_old.object_id AND p_old.index_id IN (0, 1)
        WHERE t_old.name = t.name
    ), 0) AS SoDong_BCNF_Old
FROM FitLifeHub_Physical_New.sys.tables t
JOIN FitLifeHub_Physical_New.sys.partitions p_new
  ON p_new.object_id = t.object_id AND p_new.index_id IN (0, 1)
WHERE t.name IN (
    N'CHECK_IN', N'DANG_KY_GOI', N'THONG_KE_LAP_DAY_KHUNG_GIO',
    N'LUOT_CHECK_IN_DANG_MO', N'CUA_KIEM_SOAT', N'HOI_VIEN',
    N'CHI_NHANH', N'DICH_VU_CHI_NHANH', N'GOI_DICH_VU',
    N'CT_HOA_DON', N'HOA_DON'
)
GROUP BY t.name
ORDER BY SoDong_Physical_New DESC;
GO

-- Lam am Buffer Pool tren ca 2 DB de loai bo nhieu Physical Reads
DECLARE @Warmup BIGINT;
SELECT @Warmup = COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.CHECK_IN;
SELECT @Warmup = COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.DANG_KY_GOI;
SELECT @Warmup = COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.CHECK_IN;
SELECT @Warmup = COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.DANG_KY_GOI;
SELECT @Warmup = COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.THONG_KE_LAP_DAY_KHUNG_GIO;
GO

-- Chon 1 mau chung duy nhat (@MaHV, @MaCN, @MaCua) hop le cho ca 4 phan (quet theo PK_HOI_VIEN de dung tuc thi)
DROP TABLE IF EXISTS ##BenchSample;
SELECT TOP 1
    hv.MaHV,
    x.MaCN,
    x.MaCua
INTO ##BenchSample
FROM FitLifeHub_Physical_New.dbo.HOI_VIEN hv
CROSS APPLY (
    SELECT TOP 1 c.MaCN, c.MaCua
    FROM FitLifeHub_Physical_New.dbo.DANG_KY_GOI dk
    JOIN FitLifeHub_Physical_New.dbo.DICH_VU_CHI_NHANH dvcn ON dvcn.MaLoaiDV = dk.MaLoaiDV
    JOIN FitLifeHub_Physical_New.dbo.CUA_KIEM_SOAT c      ON c.MaCN = dvcn.MaCN
    WHERE dk.MaHV = hv.MaHV
      AND dk.TrangThai = N'Hoạt động'
      AND '2026-12-16' BETWEEN dk.NgayBatDau AND dk.NgayKetThuc
      AND (dk.SoBuoiPTConLai IS NULL OR dk.SoBuoiPTConLai > 0)
      AND dvcn.TuLuc <= '2026-12-16T18:00:00'
      AND (dvcn.DenLuc IS NULL OR '2026-12-16T18:00:00' < dvcn.DenLuc)
      AND c.TrangThai = N'Hoạt động'
    ORDER BY c.MaCN, c.MaCua
) x
WHERE hv.TrangThai = N'Hoạt động'
  AND NOT EXISTS (SELECT 1 FROM FitLifeHub_Physical_New.dbo.LUOT_CHECK_IN_DANG_MO lm WHERE lm.MaHV = hv.MaHV)
ORDER BY hv.MaHV;
GO


-- ============================================================================
-- PHAN 1: MUC 1 - BASELINE BCNF GOC (FitLifeHub_BCNF_Old)
-- ============================================================================
PRINT N'';
PRINT N'============================================================================';
PRINT N'PHAN 1: MUC 1 - DO HIEU NANG TREN BCNF GOC (FitLifeHub_BCNF_Old)';
PRINT N'============================================================================';
GO

USE FitLifeHub_BCNF_Old;
GO

DECLARE @MaHV VARCHAR(20) = 'HV000001';
DECLARE @MaCN VARCHAR(20) = 'CN01';
DECLARE @MaCua VARCHAR(20) = 'CUA001';
DECLARE @NgayVao DATE = '2026-12-16';
DECLARE @Now DATETIME2(0) = '2026-12-16T18:00:00';

IF OBJECT_ID('tempdb..##BenchSample') IS NOT NULL
    SELECT @MaHV = MaHV, @MaCN = MaCN, @MaCua = MaCua FROM ##BenchSample;

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

-- ----------------------------------------------------------------------------
-- [CHUP ANH SSMS: KB01_M1_Before.png]
-- KB01-Q1 (MUC 1 - OLD): Xac thuc quyen QR Check-in (JOIN 6 bang + quet CHECK_IN)
-- ----------------------------------------------------------------------------
PRINT N'--- [MUC 1] KB01-Q1: Xac thuc quyen Check-in QR ---';
SELECT TOP 1
    dk.MaDK,
    hv.MaHV,
    hv.TrangThai AS TrangThaiHV
FROM dbo.HOI_VIEN hv
JOIN dbo.HOA_DON hd          ON hd.MaHV = hv.MaHV
JOIN dbo.CT_HOA_DON cthd     ON cthd.MaHD = hd.MaHD
JOIN dbo.DANG_KY_GOI dk      ON dk.MaHD = cthd.MaHD AND dk.MaCTHD = cthd.MaCTHD
JOIN dbo.GOI_DICH_VU g       ON g.MaGoi = cthd.MaGoi
JOIN dbo.DICH_VU_CHI_NHANH dvcn ON dvcn.MaCN = @MaCN AND dvcn.MaLoaiDV = g.MaLoaiDV
WHERE hv.MaHV = @MaHV
  AND hv.TrangThai = N'Hoạt động'
  AND dk.TrangThai = N'Hoạt động'
  AND @NgayVao BETWEEN dk.NgayBatDau AND dk.NgayKetThuc
  AND dvcn.TuLuc <= @Now AND (dvcn.DenLuc IS NULL OR @Now < dvcn.DenLuc)
  AND NOT EXISTS (
      SELECT 1 FROM dbo.CHECK_IN ci
      WHERE ci.MaHV = @MaHV AND ci.ThoiGianRa IS NULL
  );

-- ----------------------------------------------------------------------------
-- [CHUP ANH SSMS: KB02_Q1_M1_Before.png]
-- KB02-Q1 (MUC 1 - OLD): Lich su 20 luot vao/ra gan nhat cua 1 hoi vien
-- ----------------------------------------------------------------------------
PRINT N'--- [MUC 1] KB02-Q1: Lich su 20 luot vao/ra gan nhat cua 1 HV ---';
SELECT TOP 20
    ci.MaCheckIn,
    ci.MaHV,
    cn.MaCN,
    cn.TenCN,
    ci.MaCua,
    c.TenCua,
    ci.ThoiGianVao,
    ci.ThoiGianRa
FROM dbo.CHECK_IN ci
JOIN dbo.CUA_KIEM_SOAT c ON c.MaCua = ci.MaCua
JOIN dbo.CHI_NHANH cn    ON cn.MaCN = c.MaCN
WHERE ci.MaHV = @MaHV
ORDER BY ci.ThoiGianVao DESC;

-- ----------------------------------------------------------------------------
-- [CHUP ANH SSMS: KB02_Q2_M1_Before.png]
-- KB02-Q2 (MUC 1 - OLD): Danh sach HV dang check-in tai CN + dem luot Q1/2026
-- ----------------------------------------------------------------------------
PRINT N'--- [MUC 1] KB02-Q2: Danh sach dang mo & dem luot Q1/2026 ---';
SELECT
    ci.MaCheckIn,
    ci.MaHV,
    hv.HoTen,
    ci.MaCua,
    ci.ThoiGianVao
FROM dbo.CHECK_IN ci
JOIN dbo.HOI_VIEN hv     ON hv.MaHV = ci.MaHV
JOIN dbo.CUA_KIEM_SOAT c ON c.MaCua = ci.MaCua
WHERE c.MaCN = @MaCN
  AND ci.ThoiGianRa IS NULL
ORDER BY ci.ThoiGianVao DESC;

SELECT COUNT(*) AS LuotQ1_2026
FROM dbo.CHECK_IN ci
WHERE ci.ThoiGianVao >= '2026-01-01T00:00:00'
  AND ci.ThoiGianVao <  '2026-04-01T00:00:00';

-- ----------------------------------------------------------------------------
-- [CHUP ANH SSMS: KB09_M1_Before.png]
-- KB09-Q1 (MUC 1 - OLD): Bao cao Ty le lap day 7 ngay (quet 570k CHECK_IN + GROUP BY)
-- ----------------------------------------------------------------------------
PRINT N'--- [MUC 1] KB09-Q1: Bao cao Ty le lap day 7 ngay tu CHECK_IN goc ---';
SELECT
    CAST(ci.ThoiGianVao AS DATE)       AS Ngay,
    DATEPART(HOUR, ci.ThoiGianVao)     AS KhungGio,
    cn.MaCN,
    cn.TenCN,
    COUNT(*)                           AS TongLuotVao,
    cn.SucChuaToiDa
FROM dbo.CHECK_IN ci
JOIN dbo.CUA_KIEM_SOAT c ON c.MaCua = ci.MaCua
JOIN dbo.CHI_NHANH cn    ON cn.MaCN = c.MaCN
WHERE ci.ThoiGianVao >= '2026-12-10T00:00:00'
  AND ci.ThoiGianVao <  '2026-12-17T00:00:00'
  AND cn.MaCN = @MaCN
GROUP BY CAST(ci.ThoiGianVao AS DATE), DATEPART(HOUR, ci.ThoiGianVao), cn.MaCN, cn.TenCN, cn.SucChuaToiDa
ORDER BY Ngay DESC, KhungGio ASC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO


-- ============================================================================
-- PHAN 2: MUC 2 - PHYSICAL SCHEMA & PHI CHUAN HOA (TAT NC INDEX SLICE 1)
-- ============================================================================
PRINT N'';
PRINT N'============================================================================';
PRINT N'PHAN 2: MUC 2 - DO HIEU NANG PHI CHUAN HOA + BANG RUT TRICH (TAT NC INDEX)';
PRINT N'============================================================================';
GO

USE FitLifeHub_Physical_New;
GO

-- Tam tat cac Non-Clustered Index cua Slice 1 de do rieng gia tri cua Muc 2
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.CHECK_IN') AND name = N'IX_CHECK_IN_HV_ThoiGianVao')
    ALTER INDEX IX_CHECK_IN_HV_ThoiGianVao ON dbo.CHECK_IN DISABLE;
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.CHECK_IN') AND name = N'IX_CHECK_IN_CN_ThoiGianVao')
    ALTER INDEX IX_CHECK_IN_CN_ThoiGianVao ON dbo.CHECK_IN DISABLE;
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.DANG_KY_GOI') AND name = N'IX_DANG_KY_GOI_HV_Active')
    ALTER INDEX IX_DANG_KY_GOI_HV_Active ON dbo.DANG_KY_GOI DISABLE;
GO

DECLARE @MaHV VARCHAR(20) = 'HV000001';
DECLARE @MaCN VARCHAR(20) = 'CN01';
DECLARE @NgayVao DATE = '2026-12-16';
DECLARE @Now DATETIME2(0) = '2026-12-16T18:00:00';

IF OBJECT_ID('tempdb..##BenchSample') IS NOT NULL
    SELECT @MaHV = MaHV, @MaCN = MaCN FROM ##BenchSample;

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

PRINT N'--- [MUC 2] KB01-Q1 (NEW - Khong NC Index): Xac thuc QR ---';
SELECT TOP 1 dk.MaDK, hv.MaHV, hv.TrangThai
FROM dbo.HOI_VIEN hv
JOIN dbo.DANG_KY_GOI dk ON dk.MaHV = hv.MaHV
JOIN dbo.DICH_VU_CHI_NHANH dvcn ON dvcn.MaCN = @MaCN AND dvcn.MaLoaiDV = dk.MaLoaiDV
WHERE hv.MaHV = @MaHV
  AND hv.TrangThai = N'Hoạt động'
  AND dk.TrangThai = N'Hoạt động'
  AND dk.NgayBatDau <= @NgayVao AND dk.NgayKetThuc >= @NgayVao
  AND dvcn.TuLuc <= @Now AND (dvcn.DenLuc IS NULL OR @Now < dvcn.DenLuc)
  AND NOT EXISTS (SELECT 1 FROM dbo.LUOT_CHECK_IN_DANG_MO lm WHERE lm.MaHV = @MaHV);

PRINT N'--- [MUC 2] KB02-Q1 (NEW - Khong NC Index): Lich su 20 luot cua 1 HV ---';
SELECT TOP 20 ci.MaCheckIn, ci.MaHV, ci.MaCN, cn.TenCN, ci.MaCua, c.TenCua, ci.ThoiGianVao, ci.ThoiGianRa
FROM dbo.CHECK_IN ci
JOIN dbo.CUA_KIEM_SOAT c ON c.MaCua = ci.MaCua
JOIN dbo.CHI_NHANH cn ON cn.MaCN = ci.MaCN
WHERE ci.MaHV = @MaHV
ORDER BY ci.ThoiGianVao DESC;

PRINT N'--- [MUC 2] KB02-Q2 (NEW - Khong NC Index): Danh sach dang mo & Q1/2026 ---';
SELECT lm.MaCheckIn, lm.MaHV, hv.HoTen, lm.MaCua, lm.ThoiGianVao
FROM dbo.LUOT_CHECK_IN_DANG_MO lm
JOIN dbo.HOI_VIEN hv ON hv.MaHV = lm.MaHV
WHERE lm.MaCN = @MaCN
ORDER BY lm.ThoiGianVao DESC;

SELECT COUNT(*) AS LuotQ1_2026
FROM dbo.CHECK_IN ci
WHERE ci.ThoiGianVao >= '2026-01-01T00:00:00'
  AND ci.ThoiGianVao <  '2026-04-01T00:00:00';

PRINT N'--- [MUC 2] KB09-Q1 (NEW - Bang rut trich): Ty le lap day 7 ngay ---';
EXEC dbo.usp_BaoCaoTiLeLapDay @MaCN = @MaCN, @TuNgay = '2026-12-10', @DenNgay = '2026-12-16';

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO


-- ============================================================================
-- PHAN 3: MUC 3 - TOI UU TOAN DIEN (COVERING/FILTERED INDEX + PARTITION)
-- ============================================================================
PRINT N'';
PRINT N'============================================================================';
PRINT N'PHAN 3: MUC 3 - BAT DAY DU INDEX + PARTITION ELIMINATION (FitLifeHub_Physical_New)';
PRINT N'============================================================================';
GO

-- Bat lai toan bo Index (dung SORT_IN_TEMPDB = ON, MAXDOP = 1 de tranh thieu RAM grant)
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.CHECK_IN') AND name = N'IX_CHECK_IN_HV_ThoiGianVao')
    ALTER INDEX IX_CHECK_IN_HV_ThoiGianVao ON dbo.CHECK_IN REBUILD WITH (MAXDOP = 1, SORT_IN_TEMPDB = ON);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.CHECK_IN') AND name = N'IX_CHECK_IN_CN_ThoiGianVao')
    ALTER INDEX IX_CHECK_IN_CN_ThoiGianVao ON dbo.CHECK_IN REBUILD WITH (MAXDOP = 1, SORT_IN_TEMPDB = ON);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.DANG_KY_GOI') AND name = N'IX_DANG_KY_GOI_HV_Active')
    ALTER INDEX IX_DANG_KY_GOI_HV_Active ON dbo.DANG_KY_GOI REBUILD WITH (MAXDOP = 1, SORT_IN_TEMPDB = ON);
GO

DECLARE @MaHV VARCHAR(20) = 'HV000001';
DECLARE @MaCN VARCHAR(20) = 'CN01';
DECLARE @NgayVao DATE = '2026-12-16';
DECLARE @Now DATETIME2(0) = '2026-12-16T18:00:00';

IF OBJECT_ID('tempdb..##BenchSample') IS NOT NULL
    SELECT @MaHV = MaHV, @MaCN = MaCN FROM ##BenchSample;

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

-- ----------------------------------------------------------------------------
-- [CHUP ANH SSMS: KB01_M3_After.png]
-- KB01-Q1 (MUC 3 - NEW): Index Seek 0 JOIN qua HOA_DON / CT_HOA_DON
-- ----------------------------------------------------------------------------
PRINT N'--- [MUC 3] KB01-Q1: Xac thuc QR voi IX_DANG_KY_GOI_HV_Active ---';
SELECT TOP 1 dk.MaDK, hv.MaHV, hv.TrangThai
FROM dbo.HOI_VIEN hv
JOIN dbo.DANG_KY_GOI dk ON dk.MaHV = hv.MaHV
JOIN dbo.DICH_VU_CHI_NHANH dvcn ON dvcn.MaCN = @MaCN AND dvcn.MaLoaiDV = dk.MaLoaiDV
WHERE hv.MaHV = @MaHV
  AND hv.TrangThai = N'Hoạt động'
  AND dk.TrangThai = N'Hoạt động'
  AND dk.NgayBatDau <= @NgayVao AND dk.NgayKetThuc >= @NgayVao
  AND dvcn.TuLuc <= @Now AND (dvcn.DenLuc IS NULL OR @Now < dvcn.DenLuc)
  AND NOT EXISTS (SELECT 1 FROM dbo.LUOT_CHECK_IN_DANG_MO lm WHERE lm.MaHV = @MaHV);

-- ----------------------------------------------------------------------------
-- [CHUP ANH SSMS: KB02_Q1_M3_After.png]
-- KB02-Q1 (MUC 3 - NEW): Index Seek IX_CHECK_IN_HV_ThoiGianVao (0 Key Lookup; Sort nhe 15 dong do gop ket qua tu 7 phan vung)
-- ----------------------------------------------------------------------------
PRINT N'--- [MUC 3] KB02-Q1: Lich su 20 luot cua 1 HV ---';
SELECT TOP 20 ci.MaCheckIn, ci.MaHV, ci.MaCN, cn.TenCN, ci.MaCua, c.TenCua, ci.ThoiGianVao, ci.ThoiGianRa
FROM dbo.CHECK_IN ci
JOIN dbo.CUA_KIEM_SOAT c ON c.MaCua = ci.MaCua
JOIN dbo.CHI_NHANH cn ON cn.MaCN = ci.MaCN
WHERE ci.MaHV = @MaHV
ORDER BY ci.ThoiGianVao DESC;

-- ----------------------------------------------------------------------------
-- [CHUP ANH SSMS: KB02_Q2_M3_After.png]
-- KB02-Q2 (MUC 3 - NEW): Danh sach dang mo + Partition Elimination Q1/2026
-- ----------------------------------------------------------------------------
PRINT N'--- [MUC 3] KB02-Q2: Danh sach dang mo & Partition Elimination Q1/2026 ---';
SELECT lm.MaCheckIn, lm.MaHV, hv.HoTen, lm.MaCua, lm.ThoiGianVao
FROM dbo.LUOT_CHECK_IN_DANG_MO lm
JOIN dbo.HOI_VIEN hv ON hv.MaHV = lm.MaHV
WHERE lm.MaCN = @MaCN
ORDER BY lm.ThoiGianVao DESC;

SELECT COUNT(*) AS LuotQ1_2026
FROM dbo.CHECK_IN ci
WHERE ci.ThoiGianVao >= '2026-01-01T00:00:00'
  AND ci.ThoiGianVao <  '2026-04-01T00:00:00';

-- ----------------------------------------------------------------------------
-- [CHUP ANH SSMS: KB09_M3_After.png]
-- KB09-Q1 (MUC 3 - NEW): Bao cao Ty le lap day 7 ngay (< 30ms)
-- ----------------------------------------------------------------------------
PRINT N'--- [MUC 3] KB09-Q1: Bao cao Ty le lap day 7 ngay tu bang rut trich ---';
EXEC dbo.usp_BaoCaoTiLeLapDay @MaCN = @MaCN, @TuNgay = '2026-12-10', @DenNgay = '2026-12-16';

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;

-- Kiem chung phan bo 7 Filegroups trong sys.partitions
SELECT
    p.partition_number AS PartitionNo,
    fg.name            AS FilegroupName,
    p.rows             AS SoDong
FROM sys.partitions p
JOIN sys.indexes i ON i.object_id = p.object_id AND i.index_id = p.index_id
JOIN sys.destination_data_spaces dds ON dds.partition_scheme_id = i.data_space_id AND dds.destination_id = p.partition_number
JOIN sys.filegroups fg ON fg.data_space_id = dds.data_space_id
WHERE p.object_id = OBJECT_ID(N'dbo.CHECK_IN') AND i.type IN (0, 1)
ORDER BY p.partition_number;
GO


-- ============================================================================
-- PHAN 4: DO CHI PHI GHI (WRITE OVERHEAD: CHECK-IN + CHECK-OUT TRONG ROLLBACK)
-- ============================================================================
PRINT N'';
PRINT N'============================================================================';
PRINT N'PHAN 4: DO CHI PHI GHI (INSERT CHECK_IN + UPDATE CHECK-OUT) QUA 3 MUC';
PRINT N'============================================================================';
GO

-- 4.1. Muc 1 (FitLifeHub_BCNF_Old)
USE FitLifeHub_BCNF_Old;
GO
DECLARE @MaHV VARCHAR(20) = 'HV000001';
DECLARE @MaCua VARCHAR(20) = 'CUA001';
IF OBJECT_ID('tempdb..##BenchSample') IS NOT NULL
    SELECT @MaHV = MaHV, @MaCua = MaCua FROM ##BenchSample;
DECLARE @MaxIdOld BIGINT = ISNULL((SELECT MAX(MaCheckIn) FROM dbo.CHECK_IN), 0);
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
BEGIN TRAN;
    INSERT INTO dbo.CHECK_IN (MaHV, MaCua, ThoiGianVao, ThoiGianRa)
    VALUES (@MaHV, @MaCua, '2026-12-16T18:00:00', NULL);
    UPDATE dbo.CHECK_IN SET ThoiGianRa = '2026-12-16T19:00:00' WHERE MaCheckIn = SCOPE_IDENTITY();
ROLLBACK TRAN;
SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
DBCC CHECKIDENT ('dbo.CHECK_IN', RESEED, @MaxIdOld);
GO

-- 4.2. Muc 3 (FitLifeHub_Physical_New - Goi truc tiep usp_CheckIn_QuetThe & usp_CheckOut)
USE FitLifeHub_Physical_New;
GO
DECLARE @MaHV VARCHAR(20) = 'HV000001';
DECLARE @MaCN VARCHAR(20) = 'CN01';
DECLARE @MaCua VARCHAR(20) = 'CUA001';
IF OBJECT_ID('tempdb..##BenchSample') IS NOT NULL
    SELECT @MaHV = MaHV, @MaCN = MaCN, @MaCua = MaCua FROM ##BenchSample;
DECLARE @MaxIdNew BIGINT = ISNULL((SELECT MAX(MaCheckIn) FROM dbo.CHECK_IN), 0);
DECLARE @IdMoi BIGINT;
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
BEGIN TRAN;
    EXEC dbo.usp_CheckIn_QuetThe
        @MaHV = @MaHV,
        @MaCN = @MaCN,
        @MaCua = @MaCua,
        @ThoiGianVao = '2026-12-16T18:00:00',
        @MaCheckInMoi = @IdMoi OUTPUT;
    EXEC dbo.usp_CheckOut
        @MaHV = @MaHV,
        @ThoiGianRa = '2026-12-16T19:00:00';
ROLLBACK TRAN;
SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
DBCC CHECKIDENT ('dbo.CHECK_IN', RESEED, @MaxIdNew);
GO

-- Kiem tra 100% Index Slice 1 dang hoat dong (BiTat = 0)
SELECT
    OBJECT_NAME(object_id) AS TenBang,
    name AS TenIndex,
    is_disabled AS BiTat
FROM sys.indexes
WHERE object_id IN (OBJECT_ID(N'dbo.CHECK_IN'), OBJECT_ID(N'dbo.DANG_KY_GOI'))
  AND name IS NOT NULL
ORDER BY TenBang, TenIndex;
GO

DROP TABLE IF EXISTS ##BenchSample;
GO
