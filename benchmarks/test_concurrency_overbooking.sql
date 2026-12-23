-- ============================================================================
-- benchmarks/test_concurrency_overbooking.sql
-- [P2 - TUAN-03] Kich ban Test Dong thoi (2 cua so SSMS) - Van de 2 (Overbooking PT)
--
-- CACH CHAY CUC NHANH (DA DIEN SAN MA THAT, CHI COPY - DAN - BAM F5):
--   1. Mo 2 tab New Query trong SSMS dat canh nhau (Tab 1 trai, Tab 2 phai).
--   2. LAN 1 (Test BAN CU - bi loi dat trung):
--        Copy [PHAN A - TAB 1] dan sang trai, [PHAN A - TAB 2] dan sang phai.
--        Bam F5 Tab 1 truoc -> 1-2 giay sau bam F5 Tab 2 -> Ca 2 deu chen duoc (2 dong trung!).
--   3. LAN 2 (Test BAN MOI - chan 100% Overbooking):
--        Copy [PHAN B - TAB 1] dan sang trai, [PHAN B - TAB 2] dan sang phai.
--        Bam F5 Tab 1 truoc -> 1-2 giay sau bam F5 Tab 2 -> Tab 1 xong, Tab 2 bao do Msg 51215!
--   4. (Tuy chon) LAN 3 (Test 2 HLV khac nhau khong chan cheo): Chay [PHAN C].
--   5. Chay [PHAN D] de don dep du lieu test.
-- ============================================================================

SET NOCOUNT ON;
GO

-- (Tuy chon) Chay nhanh cau nay neu muon tu lay bo ma khac tu DB:
-- Mac dinh ben duoi da dien san bo ma hop le:
--   HLV1 = NV0001 (CN02), HLV2 = NV0002 (CN03)
--   Khach 1 = HV000001 / DK0000001, Khach 2 = HV000002 / DK0000002
--   Khung gio = 2026-12-26 10:00:00 -> 11:00:00
USE FitLifeHub_Physical_New;
GO
SELECT TOP 2 MaDK, MaHV, SoBuoiPTConLai, NgayBatDau, NgayKetThuc
FROM dbo.DANG_KY_GOI
WHERE MaDK IN ('DK0000001', 'DK0000002');
GO


/* ============================================================================
-- PHAN A: BAN CU - CHUA CO KHOA (FitLifeHub_BCNF_Old) -> BI LOI OVERBOOKING!
-- Copy [TAB 1] vao cua so trai, [TAB 2] vao cua so phai. Bam F5 Tab 1 -> F5 Tab 2.
-- ============================================================================

---------------- [PHAN A - TAB 1 (BAM F5 TRUOC)] ----------------
USE FitLifeHub_BCNF_Old;
SET TRANSACTION ISOLATION LEVEL READ COMMITTED;

BEGIN TRAN;
    IF NOT EXISTS (
        SELECT 1 FROM dbo.LICH_HEN_PT
        WHERE MaHLV = 'NV0001'
          AND TrangThai IN (N'Đã đặt', N'Đã hoàn thành')
          AND BatDau < '2026-12-26T11:00:00'
          AND KetThuc > '2026-12-26T10:00:00'
    )
    BEGIN
        PRINT N'[Tab 1] Thay lich TRONG! Dang cho 5 giay truoc khi INSERT...';
        WAITFOR DELAY '00:00:05';

        INSERT INTO dbo.LICH_HEN_PT (MaHLV, MaCN, MaDK, BatDau, KetThuc, TrangThai)
        VALUES ('NV0001', 'CN02', 'DK0000001', '2026-12-26T10:00:00', '2026-12-26T11:00:00', N'Đã đặt');

        PRINT N'[Tab 1] INSERT thanh cong! MaLich = ' + CAST(SCOPE_IDENTITY() AS NVARCHAR(20));
    END
    ELSE
        PRINT N'[Tab 1] Bi chan trung lich.';
COMMIT TRAN;


---------------- [PHAN A - TAB 2 (BAM F5 SAU TAB 1 KHOANG 1-2 GIAY)] ----------------
USE FitLifeHub_BCNF_Old;
SET TRANSACTION ISOLATION LEVEL READ COMMITTED;

BEGIN TRAN;
    IF NOT EXISTS (
        SELECT 1 FROM dbo.LICH_HEN_PT
        WHERE MaHLV = 'NV0001'
          AND TrangThai IN (N'Đã đặt', N'Đã hoàn thành')
          AND BatDau < '2026-12-26T11:00:00'
          AND KetThuc > '2026-12-26T10:00:00'
    )
    BEGIN
        INSERT INTO dbo.LICH_HEN_PT (MaHLV, MaCN, MaDK, BatDau, KetThuc, TrangThai)
        VALUES ('NV0001', 'CN02', 'DK0000002', '2026-12-26T10:00:00', '2026-12-26T11:00:00', N'Đã đặt');

        PRINT N'[Tab 2] INSERT thanh cong! MaLich = ' + CAST(SCOPE_IDENTITY() AS NVARCHAR(20));
    END
    ELSE
        PRINT N'[Tab 2] Bi chan trung lich.';
COMMIT TRAN;


---------------- [KIEM TRA KET QUA PHAN A -> SE THAY 2 DONG BI TRUNG GIO!] ----------------
SELECT MaLich, MaHLV, MaCN, MaDK, BatDau, KetThuc, TrangThai
FROM FitLifeHub_BCNF_Old.dbo.LICH_HEN_PT
WHERE MaHLV = 'NV0001'
  AND BatDau = '2026-12-26T10:00:00';
*/


/* ============================================================================
-- PHAN B: BAN MOI - CO KHOA usp_DatLichPT (FitLifeHub_Physical_New) -> CHAN 100%!
-- Copy [TAB 1] vao cua so trai, [TAB 2] vao cua so phai. Bam F5 Tab 1 -> F5 Tab 2.
-- ============================================================================

---------------- [PHAN B - TAB 1 (BAM F5 TRUOC)] ----------------
USE FitLifeHub_Physical_New;
DECLARE @MaLich1 BIGINT;
EXEC dbo.usp_DatLichPT
    @MaHV         = 'HV000001',
    @MaHLV        = 'NV0001',
    @MaCN         = 'CN02',
    @MaDK         = 'DK0000001',
    @BatDau       = '2026-12-26T10:00:00',
    @KetThuc      = '2026-12-26T11:00:00',
    @DelaySeconds = 5,
    @MaLichMoi    = @MaLich1 OUTPUT;
PRINT N'[Tab 1] Dat lich THANH CONG! MaLich = ' + CAST(@MaLich1 AS NVARCHAR(20));


---------------- [PHAN B - TAB 2 (BAM F5 SAU TAB 1 KHOANG 1-2 GIAY)] ----------------
USE FitLifeHub_Physical_New;
DECLARE @MaLich2 BIGINT;
EXEC dbo.usp_DatLichPT
    @MaHV         = 'HV000002',
    @MaHLV        = 'NV0001',
    @MaCN         = 'CN02',
    @MaDK         = 'DK0000002',
    @BatDau       = '2026-12-26T10:00:00',
    @KetThuc      = '2026-12-26T11:00:00',
    @DelaySeconds = 0,
    @MaLichMoi    = @MaLich2 OUTPUT;


---------------- [KIEM TRA KET QUA PHAN B -> CHI CO DUNG 1 DONG, 0 OVERBOOKING!] ----------------
SELECT MaLich, MaHV, MaHLV, MaCN, MaDK, BatDau, KetThuc, TrangThai
FROM FitLifeHub_Physical_New.dbo.LICH_HEN_PT
WHERE MaHLV = 'NV0001'
  AND BatDau = '2026-12-26T10:00:00';

SELECT MaDK, MaHV, SoBuoiPTConLai
FROM FitLifeHub_Physical_New.dbo.DANG_KY_GOI
WHERE MaDK IN ('DK0000001', 'DK0000002');
*/


/* ============================================================================
-- PHAN C (TUY CHON): 2 HLV KHAC NHAU (NV0001 vs NV0002) -> KHONG BI CHAN CHEO!
-- Tab 1 dat NV0001 (cho 5 giay), Tab 2 dat NV0002 -> Tab 2 chay xong ngay < 50ms!
-- ============================================================================

---------------- [PHAN C - TAB 1 (HLV NV0001, cho 5 giay)] ----------------
USE FitLifeHub_Physical_New;
EXEC dbo.usp_DatLichPT
    @MaHV = 'HV000001', @MaHLV = 'NV0001', @MaCN = 'CN02', @MaDK = 'DK0000001',
    @BatDau = '2026-12-27T10:00:00', @KetThuc = '2026-12-27T11:00:00', @DelaySeconds = 5;

---------------- [PHAN C - TAB 2 (HLV NV0002 KHAC, chay ngay khong phai cho)] ----------------
USE FitLifeHub_Physical_New;
SET STATISTICS TIME ON;
EXEC dbo.usp_DatLichPT
    @MaHV = 'HV000002', @MaHLV = 'NV0002', @MaCN = 'CN03', @MaDK = 'DK0000002',
    @BatDau = '2026-12-27T10:00:00', @KetThuc = '2026-12-27T11:00:00', @DelaySeconds = 0;
SET STATISTICS TIME OFF;
*/


/* ============================================================================
-- PHAN D: DON DEP DU LIEU DEMO SAU KHI CHUP ANH XONG (CHAY 1 LAN LA SACH)
-- ============================================================================
-- 1. Xoa dong demo tren FitLifeHub_BCNF_Old
DELETE FROM FitLifeHub_BCNF_Old.dbo.LICH_HEN_PT
WHERE MaHLV IN ('NV0001', 'NV0002')
  AND BatDau IN ('2026-12-26T10:00:00', '2026-12-27T10:00:00');

-- 2. Huy (hoan buoi) va xoa dong demo tren FitLifeHub_Physical_New
USE FitLifeHub_Physical_New;
DECLARE @ml BIGINT;
DECLARE cur CURSOR LOCAL FOR
    SELECT MaLich FROM dbo.LICH_HEN_PT
    WHERE MaHLV IN ('NV0001', 'NV0002')
      AND BatDau IN ('2026-12-26T10:00:00', '2026-12-27T10:00:00');
OPEN cur; FETCH NEXT FROM cur INTO @ml;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT WHERE MaLich = @ml AND TrangThai = N'Đã đặt')
        EXEC dbo.usp_HuyLichPT @MaLich = @ml;
    FETCH NEXT FROM cur INTO @ml;
END;
CLOSE cur; DEALLOCATE cur;

DISABLE TRIGGER dbo.TRG_LICH_HEN_PT_BlockDelete ON dbo.LICH_HEN_PT;
DELETE FROM dbo.LICH_HEN_PT
WHERE MaHLV IN ('NV0001', 'NV0002')
  AND BatDau IN ('2026-12-26T10:00:00', '2026-12-27T10:00:00');
ENABLE TRIGGER dbo.TRG_LICH_HEN_PT_BlockDelete ON dbo.LICH_HEN_PT;
*/
