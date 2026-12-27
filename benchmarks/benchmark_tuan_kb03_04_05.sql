-- ============================================================================
-- File: benchmarks/benchmark_tuan_kb03_04_05.sql
-- Phu trach: Van Duc Tuan (23120397) | Review cheo: Nguyen Son Tung (23120399)
-- Hang muc Trello: [P2 - TUAN-04] Phan tich Chap09, Do thi truy xuat & Do 3 muc
--                  cho KB03, KB04, KB05 + Do chi phi ghi (INSERT/UPDATE)
--
-- Quy mo du lieu thuc nghiem (khop 100% giua FitLifeHub_BCNF_Old va Physical_New):
--   - CHECK_IN          : 570.000 dong    - CT_HOA_DON      : 300.000 dong
--   - HOA_DON           : 180.000 dong    - LICH_SU_TON_KHO : 179.686 dong
--   - DANG_KY_GOI       : 120.000 dong    - LICH_HEN_PT     : 102.303 dong
--   - HOI_VIEN          :  80.000 dong    - DON_NHAP_HANG   :   3.300 dong
--   - TON_KHO           :   1.800 dong    - LICH_SU_CONG_TAC:   1.200 dong
--   - LICH_SU_LUONG     :   1.200 dong    - NHAN_VIEN       :     400 dong
--   - SAN_PHAM_BAN_LE   :     150 dong    - DICH_VU_CN      :      80 dong
--   - GOI_DICH_VU       :      30 dong    - CHI_NHANH       :      12 dong
--
-- Ba muc so sanh (theo chuan Phan E - BaoCao_TongHop_E05):
--   * MUC 1 (Baseline 3NF/BCNF): FitLifeHub_BCNF_Old (chi co PK/UQ mac dinh Giai doan 1).
--   * MUC 2 (Physical Schema & Denormalization, chua co Non-Clustered Index Slice 2):
--       FitLifeHub_Physical_New voi Phi chuan hoa co kiem soat (MaHV, MaGoi, ThanhTien
--       PERSISTED, Gop 1-1 DiemDanhGia, Snapshot Hoa hong, The kho Cardex) + Trigger,
--       tam DISABLE cac Non-Clustered Index ung vien de tach rieng hieu qua cua Muc 2.
--   * MUC 3 (Full Physical Optimization - Muc 2 + Covering / Filtered Indexes):
--       REBUILD & ENABLE day du Bo 5 Chi muc Slice 2 (va Filtered Index CT_HOA_DON cho KB05-Q2).
--   * PHAN 4 (Write Overhead Trade-off):
--       Do chi phi INSERT / UPDATE (Logical Reads & CPU/Elapsed ms) qua 3 Muc trong
--       giao dich ROLLBACK (khong lam ban du lieu, khong nhay IDENTITY).
--
-- Huong dan chup anh Actual Execution Plan tren SSMS:
--   1. Mo file nay tren SSMS, bam Ctrl + M (Include Actual Execution Plan).
--   2. Chay toan bo file 1 lan (F5) de lam am Buffer Cache va xem log STATISTICS IO/TIME.
--   3. De chup tung cap anh Truoc/Sau, boi den tung khoi danh dau [CHUP ANH SSMS: ...]
--      o PHAN 1 (Muc 1) va PHAN 3 (Muc 3) roi bam F5 -> chup tab Execution Plan luu vao
--      benchmarks/screenshots/ theo dung ten file goi y.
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

-- Kiem tra nhanh so dong cac bang lien quan den KB03, KB04, KB05 tren ca 2 DB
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
    N'CT_HOA_DON', N'HOA_DON', N'LICH_SU_TON_KHO', N'DANG_KY_GOI',
    N'LICH_HEN_PT', N'DON_NHAP_HANG', N'TON_KHO', N'LICH_SU_CONG_TAC',
    N'LICH_SU_LUONG', N'NHAN_VIEN', N'SAN_PHAM_BAN_LE', N'DICH_VU_CHI_NHANH',
    N'GOI_DICH_VU', N'CHI_NHANH', N'LOAI_SAN_PHAM', N'LOAI_DICH_VU'
)
GROUP BY t.name
ORDER BY SoDong_Physical_New DESC;
GO

-- Lam am Buffer Pool (doc qua cac bang vao RAM de physical reads = 0 khi do 3 muc)
DECLARE @Warmup BIGINT;
SELECT @Warmup = COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.LICH_HEN_PT;
SELECT @Warmup = COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.DANG_KY_GOI;
SELECT @Warmup = COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.HOA_DON;
SELECT @Warmup = COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.CT_HOA_DON;
SELECT @Warmup = COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.LICH_SU_TON_KHO;
SELECT @Warmup = COUNT_BIG(*) FROM FitLifeHub_BCNF_Old.dbo.TON_KHO;

SELECT @Warmup = COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.LICH_HEN_PT;
SELECT @Warmup = COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.DANG_KY_GOI;
SELECT @Warmup = COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.HOA_DON;
SELECT @Warmup = COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.CT_HOA_DON;
SELECT @Warmup = COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.LICH_SU_TON_KHO;
SELECT @Warmup = COUNT_BIG(*) FROM FitLifeHub_Physical_New.dbo.TON_KHO;
PRINT N'Da hoan tat Warm-up Buffer Cache cho ca 2 CSDL.';
GO


-- ============================================================================
-- PHAN 1: DO HIEU NANG MUC 1 — MO HINH BCNF GOC (FitLifeHub_BCNF_Old)
-- Dac diem: Chi co PK/UQ mac dinh Giai doan 1, chua phi chuan hoa, chua co NC Index.
-- ============================================================================
PRINT N'';
PRINT N'============================================================================';
PRINT N'PHAN 1: MUC 1 — MO HINH BCNF GOC (FitLifeHub_BCNF_Old)';
PRINT N'============================================================================';
GO

USE FitLifeHub_BCNF_Old;
GO

-- ----------------------------------------------------------------------------
-- [CHUP ANH SSMS: KB03_Q1_M1_Before.png]
-- KB03-Q1 (OLD): Xem khung gio ban/trong cua HLV NV0144 trong 7 ngay (01/11 -> 08/11/2026)
-- Han che BCNF: LICH_HEN_PT va DANG_KY_GOI khong co MaHV -> bat buoc JOIN 3 bang
--               LICH_HEN_PT (102.3k) -> DANG_KY_GOI (120k) -> HOA_DON (180k) & Table Scan!
-- ----------------------------------------------------------------------------
PRINT N'--- [MUC 1] KB03-Q1 (OLD): Xem lich ban/trong cua HLV trong tuan ---';
DECLARE @MaHLV_M1   VARCHAR(20)  = 'NV0144';
DECLARE @TuNgay_M1  DATETIME2(0) = '2026-11-01T00:00:00';
DECLARE @DenNgay_M1 DATETIME2(0) = '2026-11-08T00:00:00';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT
    lh.MaLich,
    lh.MaHLV,
    hd.MaHV,
    lh.MaCN,
    lh.BatDau,
    lh.KetThuc,
    lh.TrangThai
FROM dbo.LICH_HEN_PT lh
INNER JOIN dbo.DANG_KY_GOI dk ON dk.MaDK = lh.MaDK
INNER JOIN dbo.HOA_DON hd     ON hd.MaHD = dk.MaHD
WHERE lh.MaHLV = @MaHLV_M1
  AND lh.TrangThai IN (N'Đã đặt', N'Đã hoàn thành')
  AND lh.BatDau >= @TuNgay_M1
  AND lh.BatDau <  @DenNgay_M1
ORDER BY lh.BatDau ASC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

-- ----------------------------------------------------------------------------
-- [CHUP ANH SSMS: KB03_Q2_M1_Before.png]
-- KB03-Q2 (OLD): Hoi vien HV009136 xem 20 buoi tap PT gan nhat + thong tin HLV
-- Han che BCNF: Phai di vong HOA_DON (180k) -> DANG_KY_GOI (120k) -> LICH_HEN_PT (102.3k)
--               -> NHAN_VIEN (400), va luoc do GD1 chua co cot DiemDanhGia!
-- ----------------------------------------------------------------------------
PRINT N'--- [MUC 1] KB03-Q2 (OLD): Hoi vien xem 20 lich tap PT gan nhat ---';
DECLARE @MaHV_PT_M1 VARCHAR(20) = 'HV009136';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT TOP (20)
    lh.MaLich,
    hd.MaHV,
    lh.MaHLV,
    nv.HoTen AS TenHLV,
    lh.MaCN,
    lh.MaDK,
    lh.BatDau,
    lh.KetThuc,
    lh.TrangThai,
    lh.DiemDanhGia
FROM dbo.HOA_DON hd
INNER JOIN dbo.DANG_KY_GOI dk ON dk.MaHD = hd.MaHD
INNER JOIN dbo.LICH_HEN_PT lh ON lh.MaDK = dk.MaDK
INNER JOIN dbo.NHAN_VIEN nv   ON nv.MaNV = lh.MaHLV
WHERE hd.MaHV = @MaHV_PT_M1
ORDER BY lh.BatDau DESC, lh.MaLich DESC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

-- ----------------------------------------------------------------------------
-- KB03-Q3 (OLD): Kiem tra danh sach goi PT dang hoat dong con buoi cua Hoi vien HV001003
-- Han che BCNF: DANG_KY_GOI khong luu MaHV va MaGoi -> phai JOIN 4 bang
--               HOA_DON -> CT_HOA_DON -> DANG_KY_GOI -> GOI_DICH_VU!
-- ----------------------------------------------------------------------------
PRINT N'--- [MUC 1] KB03-Q3 (OLD): Tim goi PT con han & con buoi cua Hoi vien ---';
DECLARE @MaHV_DK_M1     VARCHAR(20) = 'HV001003';
DECLARE @NgayHienTai_M1 DATE        = '2026-12-27';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT
    dk.MaDK,
    hd.MaHV,
    ct.MaGoi,
    g.TenGoi,
    dk.NgayBatDau,
    dk.NgayKetThuc,
    dk.SoBuoiPTConLai
FROM dbo.DANG_KY_GOI dk
INNER JOIN dbo.CT_HOA_DON ct ON ct.MaHD = dk.MaHD AND ct.MaCTHD = dk.MaCTHD
INNER JOIN dbo.HOA_DON hd    ON hd.MaHD = dk.MaHD
INNER JOIN dbo.GOI_DICH_VU g ON g.MaGoi = ct.MaGoi
WHERE hd.MaHV = @MaHV_DK_M1
  AND dk.TrangThai = N'Hoạt động'
  AND dk.NgayKetThuc >= @NgayHienTai_M1
  AND dk.SoBuoiPTConLai > 0
  AND g.SoBuoiPT > 0
ORDER BY dk.NgayKetThuc DESC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

-- ----------------------------------------------------------------------------
-- [CHUP ANH SSMS: KB04_M1_Before.png]
-- KB04-Q1 & Q2 (OLD): Tra cuu goi dich vu dang cung cap & kiem tra ton kho tai CN01
-- Ghi chu ly thuyet: Minh chung Quy tac 1, 2, 8 Wish-list tren bang danh muc nho & PK TON_KHO.
-- ----------------------------------------------------------------------------
PRINT N'--- [MUC 1] KB04-Q1 (OLD): Danh muc goi dich vu dang cung cap tai CN01 ---';
DECLARE @MaCN_KB04_M1     VARCHAR(20)  = 'CN01';
DECLARE @ThoiDiem_KB04_M1 DATETIME2(0) = '2026-12-27T10:00:00';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT
    dvcn.MaCN,
    ldv.MaLoaiDV,
    ldv.TenLoaiDV,
    g.MaGoi,
    g.TenGoi,
    g.ThoiHan,
    g.SoBuoiPT,
    g.Gia
FROM dbo.DICH_VU_CHI_NHANH dvcn
INNER JOIN dbo.LOAI_DICH_VU ldv ON ldv.MaLoaiDV = dvcn.MaLoaiDV
INNER JOIN dbo.GOI_DICH_VU g    ON g.MaLoaiDV   = ldv.MaLoaiDV
WHERE dvcn.MaCN = @MaCN_KB04_M1
  AND dvcn.TuLuc <= @ThoiDiem_KB04_M1
  AND (dvcn.DenLuc IS NULL OR dvcn.DenLuc > @ThoiDiem_KB04_M1)
ORDER BY ldv.MaLoaiDV ASC, g.Gia ASC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

PRINT N'--- [MUC 1] KB04-Q2 (OLD): Kiem tra ton kho & canh bao sap het hang tai CN01 ---';
DECLARE @MaCN_Kho_M1 VARCHAR(20) = 'CN01';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT
    tk.MaCN,
    tk.MaSP,
    sp.TenSP,
    lsp.TenLoaiSP,
    sp.DonViTinh,
    sp.GiaBan,
    tk.SoLuong,
    sp.NguongTonToiThieu,
    tk.TrangThai,
    CASE WHEN tk.SoLuong <= sp.NguongTonToiThieu THEN 1 ELSE 0 END AS CanhBaoTonThap
FROM dbo.TON_KHO tk
INNER JOIN dbo.SAN_PHAM_BAN_LE sp ON sp.MaSP     = tk.MaSP
INNER JOIN dbo.LOAI_SAN_PHAM lsp  ON lsp.MaLoaiSP = sp.MaLoaiSP
WHERE tk.MaCN = @MaCN_Kho_M1
ORDER BY CanhBaoTonThap DESC, tk.SoLuong ASC, tk.MaSP ASC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

-- ----------------------------------------------------------------------------
-- [CHUP ANH SSMS: KB05_Q1_M1_Before.png]
-- KB05-Q1 (OLD): Tra cuu 50 dong The kho Cardex gan nhat cua CN10 - SP127
-- Han che BCNF Muc 1: Du 10 cot Cardex theo Bcgd 1 (new) v1.2, nhung chi co
--                     PK_LICH_SU_TON_KHO (MaLSTK) -> Quet 179.686 dong + Sort!
-- ----------------------------------------------------------------------------
PRINT N'--- [MUC 1] KB05-Q1 (OLD): Tra cuu The kho Cardex 50 bien dong gan nhat (CN10, SP127) ---';
DECLARE @MaCN_Cardex_M1 VARCHAR(20) = 'CN10';
DECLARE @MaSP_Cardex_M1 VARCHAR(20) = 'SP127';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT TOP (50)
    lstk.MaLSTK,
    lstk.MaCN,
    lstk.MaSP,
    lstk.ThoiDiem,
    lstk.LoaiBienDong,
    lstk.SoLuongThayDoi,
    lstk.SoLuongSauBienDong,
    lstk.MaChungTu,
    lstk.MaNVThucHien
FROM dbo.LICH_SU_TON_KHO lstk
WHERE lstk.MaCN = @MaCN_Cardex_M1
  AND lstk.MaSP = @MaSP_Cardex_M1
ORDER BY lstk.ThoiDiem DESC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

-- ----------------------------------------------------------------------------
-- [CHUP ANH SSMS: KB05_Q2_M1_Before.png]
-- KB05-Q2a & Q2b (OLD): Top 10 san pham ban le & Top 10 goi tap ban chay tai CN01 (6 thang)
-- Han che BCNF: CT_HOA_DON chua co ThanhTien PERSISTED (phai nhan SoLuong * DonGiaBan
--               tren 300.000 dong) va chua co Filtered Covering Index tren CT_HOA_DON.
-- ----------------------------------------------------------------------------
PRINT N'--- [MUC 1] KB05-Q2a (OLD): Top 10 san pham ban le ban chay tai CN01 (6 thang) ---';
DECLARE @MaCN_Top_M1 VARCHAR(20)  = 'CN01';
DECLARE @Tu_Top_M1   DATETIME2(0) = '2026-07-01T00:00:00';
DECLARE @Den_Top_M1  DATETIME2(0) = '2027-01-01T00:00:00';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT TOP (10)
    sp.MaSP,
    sp.TenSP,
    SUM(ct.SoLuong) AS TongSoLuongBan,
    SUM(CAST(ct.SoLuong AS DECIMAL(18, 2)) * ct.DonGiaBan) AS TongDoanhThu
FROM dbo.HOA_DON hd
INNER JOIN dbo.CT_HOA_DON ct      ON ct.MaHD = hd.MaHD
INNER JOIN dbo.SAN_PHAM_BAN_LE sp ON sp.MaSP = ct.MaSP
WHERE hd.MaCN = @MaCN_Top_M1
  AND hd.TrangThai = N'Đã thanh toán'
  AND hd.NgayLap >= @Tu_Top_M1
  AND hd.NgayLap <  @Den_Top_M1
  AND ct.MaSP IS NOT NULL
GROUP BY sp.MaSP, sp.TenSP
ORDER BY TongSoLuongBan DESC, TongDoanhThu DESC, sp.MaSP ASC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

PRINT N'--- [MUC 1] KB05-Q2b (OLD): Top 10 goi dich vu ban chay tai CN01 (6 thang) ---';
DECLARE @MaCN_TopGoi_M1 VARCHAR(20)  = 'CN01';
DECLARE @Tu_TopGoi_M1   DATETIME2(0) = '2026-07-01T00:00:00';
DECLARE @Den_TopGoi_M1  DATETIME2(0) = '2027-01-01T00:00:00';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT TOP (10)
    g.MaGoi,
    g.TenGoi,
    SUM(ct.SoLuong) AS TongSoGoiBan,
    SUM(CAST(ct.SoLuong AS DECIMAL(18, 2)) * ct.DonGiaBan) AS TongDoanhThu
FROM dbo.HOA_DON hd
INNER JOIN dbo.CT_HOA_DON ct ON ct.MaHD  = hd.MaHD
INNER JOIN dbo.GOI_DICH_VU g ON g.MaGoi  = ct.MaGoi
WHERE hd.MaCN = @MaCN_TopGoi_M1
  AND hd.TrangThai = N'Đã thanh toán'
  AND hd.NgayLap >= @Tu_TopGoi_M1
  AND hd.NgayLap <  @Den_TopGoi_M1
  AND ct.MaGoi IS NOT NULL
GROUP BY g.MaGoi, g.TenGoi
ORDER BY TongSoGoiBan DESC, TongDoanhThu DESC, g.MaGoi ASC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO


-- ============================================================================
-- PHAN 2: DO HIEU NANG MUC 2 — MO HINH VAT LY MOI (CHUA BAT NON-CLUSTERED INDEX)
-- Muc dich: Tach bach hieu qua cua Phi chuan hoa co kiem soat (MaHV, MaGoi,
--           DiemDanhGia, ThanhTien PERSISTED, The kho Cardex) truoc khi co Index phu.
-- ============================================================================
PRINT N'';
PRINT N'============================================================================';
PRINT N'PHAN 2: MUC 2 — MO HINH VAT LY MOI (TAM DISABLE NON-CLUSTERED INDEX UNG VIEN)';
PRINT N'============================================================================';
GO

USE FitLifeHub_Physical_New;
GO

-- Tam DISABLE Bo 5 Chi muc Slice 2 (+ IX_DANG_KY_GOI_HV_Active & IX_CT_HOA_DON_* neu co)
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.LICH_HEN_PT') AND name = N'IX_LICH_HEN_PT_HLV_Active' AND is_disabled = 0)
    ALTER INDEX IX_LICH_HEN_PT_HLV_Active ON dbo.LICH_HEN_PT DISABLE;
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.LICH_HEN_PT') AND name = N'IX_LICH_HEN_PT_HV_BatDau' AND is_disabled = 0)
    ALTER INDEX IX_LICH_HEN_PT_HV_BatDau ON dbo.LICH_HEN_PT DISABLE;
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.LICH_HEN_PT') AND name = N'IX_LICH_HEN_PT_DK_Booked' AND is_disabled = 0)
    ALTER INDEX IX_LICH_HEN_PT_DK_Booked ON dbo.LICH_HEN_PT DISABLE;
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.LICH_HEN_PT') AND name = N'IX_LICH_HEN_PT_Completed_Commission' AND is_disabled = 0)
    ALTER INDEX IX_LICH_HEN_PT_Completed_Commission ON dbo.LICH_HEN_PT DISABLE;
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.LICH_SU_TON_KHO') AND name = N'IX_LSTK_CN_SP_ThoiDiem' AND is_disabled = 0)
    ALTER INDEX IX_LSTK_CN_SP_ThoiDiem ON dbo.LICH_SU_TON_KHO DISABLE;
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.DANG_KY_GOI') AND name = N'IX_DANG_KY_GOI_HV_Active' AND is_disabled = 0)
    ALTER INDEX IX_DANG_KY_GOI_HV_Active ON dbo.DANG_KY_GOI DISABLE;
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.CT_HOA_DON') AND name = N'IX_CT_HOA_DON_SP' AND is_disabled = 0)
    ALTER INDEX IX_CT_HOA_DON_SP ON dbo.CT_HOA_DON DISABLE;
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.CT_HOA_DON') AND name = N'IX_CT_HOA_DON_Goi' AND is_disabled = 0)
    ALTER INDEX IX_CT_HOA_DON_Goi ON dbo.CT_HOA_DON DISABLE;
GO

-- Lam am lai trang du lieu Heap/Clustered sau khi DISABLE index de physical reads = 0
DECLARE @WarmM2 BIGINT;
SELECT @WarmM2 = COUNT_BIG(*) FROM dbo.LICH_HEN_PT;
SELECT @WarmM2 = COUNT_BIG(*) FROM dbo.DANG_KY_GOI;
SELECT @WarmM2 = COUNT_BIG(*) FROM dbo.LICH_SU_TON_KHO;
SELECT @WarmM2 = COUNT_BIG(*) FROM dbo.TON_KHO;
SELECT @WarmM2 = COUNT_BIG(*) FROM dbo.SAN_PHAM_BAN_LE;
GO

PRINT N'--- [MUC 2] KB03-Q1 (NEW - Chua NC Index): 0 JOIN nho phi chuan hoa MaHV ---';
DECLARE @MaHLV_M2   VARCHAR(20)  = 'NV0144';
DECLARE @TuNgay_M2  DATETIME2(0) = '2026-11-01T00:00:00';
DECLARE @DenNgay_M2 DATETIME2(0) = '2026-11-08T00:00:00';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT
    lh.MaLich,
    lh.MaHLV,
    lh.MaHV,
    lh.MaCN,
    lh.BatDau,
    lh.KetThuc,
    lh.TrangThai
FROM dbo.LICH_HEN_PT lh
WHERE lh.MaHLV = @MaHLV_M2
  AND lh.TrangThai IN (N'Đã đặt', N'Đã hoàn thành')
  AND lh.BatDau >= @TuNgay_M2
  AND lh.BatDau <  @DenNgay_M2
ORDER BY lh.BatDau ASC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

PRINT N'--- [MUC 2] KB03-Q2 (NEW - Chua NC Index): Bo quet HOA_DON (180k) & DANG_KY_GOI (120k) ---';
DECLARE @MaHV_PT_M2 VARCHAR(20) = 'HV009136';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT TOP (20)
    lh.MaLich,
    lh.MaHV,
    lh.MaHLV,
    nv.HoTen AS TenHLV,
    lh.MaCN,
    lh.MaDK,
    lh.BatDau,
    lh.KetThuc,
    lh.TrangThai,
    lh.DiemDanhGia
FROM dbo.LICH_HEN_PT lh
INNER JOIN dbo.NHAN_VIEN nv ON nv.MaNV = lh.MaHLV
WHERE lh.MaHV = @MaHV_PT_M2
ORDER BY lh.BatDau DESC, lh.MaLich DESC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

PRINT N'--- [MUC 2] KB03-Q3 (NEW - Chua NC Index): Bo quet HOA_DON & CT_HOA_DON nho MaHV, MaGoi ---';
DECLARE @MaHV_DK_M2     VARCHAR(20) = 'HV001003';
DECLARE @NgayHienTai_M2 DATE        = '2026-12-27';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT
    dk.MaDK,
    dk.MaHV,
    dk.MaGoi,
    g.TenGoi,
    dk.NgayBatDau,
    dk.NgayKetThuc,
    dk.SoBuoiPTConLai
FROM dbo.DANG_KY_GOI dk
INNER JOIN dbo.GOI_DICH_VU g ON g.MaGoi = dk.MaGoi
WHERE dk.MaHV = @MaHV_DK_M2
  AND dk.TrangThai = N'Hoạt động'
  AND dk.NgayKetThuc >= @NgayHienTai_M2
  AND dk.SoBuoiPTConLai > 0
  AND g.SoBuoiPT > 0
ORDER BY dk.NgayKetThuc DESC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

PRINT N'--- [MUC 2] KB04-Q1 (NEW): Danh muc goi dich vu dang ban tai CN01 ---';
DECLARE @MaCN_KB04_M2     VARCHAR(20)  = 'CN01';
DECLARE @ThoiDiem_KB04_M2 DATETIME2(0) = '2026-12-27T10:00:00';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT
    dvcn.MaCN,
    ldv.MaLoaiDV,
    ldv.TenLoaiDV,
    g.MaGoi,
    g.TenGoi,
    g.ThoiHan,
    g.SoBuoiPT,
    g.Gia
FROM dbo.DICH_VU_CHI_NHANH dvcn
INNER JOIN dbo.LOAI_DICH_VU ldv ON ldv.MaLoaiDV = dvcn.MaLoaiDV
INNER JOIN dbo.GOI_DICH_VU g    ON g.MaLoaiDV   = ldv.MaLoaiDV
WHERE dvcn.MaCN = @MaCN_KB04_M2
  AND dvcn.TuLuc <= @ThoiDiem_KB04_M2
  AND (dvcn.DenLuc IS NULL OR dvcn.DenLuc > @ThoiDiem_KB04_M2)
  AND g.TrangThai = N'Đang bán'
ORDER BY ldv.MaLoaiDV ASC, g.Gia ASC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

PRINT N'--- [MUC 2] KB04-Q2 (NEW): Kiem tra ton kho & canh bao sap het hang tai CN01 ---';
DECLARE @MaCN_Kho_M2 VARCHAR(20) = 'CN01';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT
    tk.MaCN,
    tk.MaSP,
    sp.TenSP,
    lsp.TenLoaiSP,
    sp.DonViTinh,
    sp.GiaBan,
    tk.SoLuong,
    sp.NguongTonToiThieu,
    tk.TrangThai,
    CASE WHEN tk.SoLuong <= sp.NguongTonToiThieu THEN 1 ELSE 0 END AS CanhBaoTonThap
FROM dbo.TON_KHO tk
INNER JOIN dbo.SAN_PHAM_BAN_LE sp ON sp.MaSP     = tk.MaSP
INNER JOIN dbo.LOAI_SAN_PHAM lsp  ON lsp.MaLoaiSP = sp.MaLoaiSP
WHERE tk.MaCN = @MaCN_Kho_M2
  AND sp.TrangThai = N'Đang bán'
ORDER BY CanhBaoTonThap DESC, tk.SoLuong ASC, tk.MaSP ASC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

-- [CHUP ANH SSMS: KB05_Q1_M2_BeforeIndex.png] (Neu muon so sanh truc tiep Cardex Scan+Sort vs Seek)
PRINT N'--- [MUC 2] KB05-Q1 (NEW - Chua IX_LSTK_CN_SP_ThoiDiem): Quet 179.686 dong + Sort ---';
DECLARE @MaCN_Cardex_M2 VARCHAR(20) = 'CN10';
DECLARE @MaSP_Cardex_M2 VARCHAR(20) = 'SP127';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT TOP (50)
    lstk.MaLSTK,
    lstk.MaCN,
    lstk.MaSP,
    lstk.ThoiDiem,
    lstk.LoaiBienDong,
    lstk.SoLuongThayDoi,
    lstk.SoLuongSauBienDong,
    lstk.MaChungTu,
    lstk.MaNVThucHien
FROM dbo.LICH_SU_TON_KHO lstk
WHERE lstk.MaCN = @MaCN_Cardex_M2
  AND lstk.MaSP = @MaSP_Cardex_M2
ORDER BY lstk.ThoiDiem DESC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

PRINT N'--- [MUC 2] KB05-Q2a (NEW - Chua IX_CT_HOA_DON_SP): Dung ThanhTien PERSISTED ---';
DECLARE @MaCN_Top_M2 VARCHAR(20)  = 'CN01';
DECLARE @Tu_Top_M2   DATETIME2(0) = '2026-07-01T00:00:00';
DECLARE @Den_Top_M2  DATETIME2(0) = '2027-01-01T00:00:00';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT TOP (10)
    sp.MaSP,
    sp.TenSP,
    SUM(ct.SoLuong)   AS TongSoLuongBan,
    SUM(ct.ThanhTien) AS TongDoanhThu
FROM dbo.HOA_DON hd
INNER JOIN dbo.CT_HOA_DON ct      ON ct.MaHD = hd.MaHD
INNER JOIN dbo.SAN_PHAM_BAN_LE sp ON sp.MaSP = ct.MaSP
WHERE hd.MaCN = @MaCN_Top_M2
  AND hd.TrangThai = N'Đã thanh toán'
  AND hd.NgayLap >= @Tu_Top_M2
  AND hd.NgayLap <  @Den_Top_M2
  AND ct.MaSP IS NOT NULL
GROUP BY sp.MaSP, sp.TenSP
ORDER BY TongSoLuongBan DESC, TongDoanhThu DESC, sp.MaSP ASC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

PRINT N'--- [MUC 2] KB05-Q2b (NEW - Chua IX_CT_HOA_DON_Goi): Dung ThanhTien PERSISTED ---';
DECLARE @MaCN_TopGoi_M2 VARCHAR(20)  = 'CN01';
DECLARE @Tu_TopGoi_M2   DATETIME2(0) = '2026-07-01T00:00:00';
DECLARE @Den_TopGoi_M2  DATETIME2(0) = '2027-01-01T00:00:00';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT TOP (10)
    g.MaGoi,
    g.TenGoi,
    SUM(ct.SoLuong)   AS TongSoGoiBan,
    SUM(ct.ThanhTien) AS TongDoanhThu
FROM dbo.HOA_DON hd
INNER JOIN dbo.CT_HOA_DON ct ON ct.MaHD = hd.MaHD
INNER JOIN dbo.GOI_DICH_VU g ON g.MaGoi = ct.MaGoi
WHERE hd.MaCN = @MaCN_TopGoi_M2
  AND hd.TrangThai = N'Đã thanh toán'
  AND hd.NgayLap >= @Tu_TopGoi_M2
  AND hd.NgayLap <  @Den_TopGoi_M2
  AND ct.MaGoi IS NOT NULL
GROUP BY g.MaGoi, g.TenGoi
ORDER BY TongSoGoiBan DESC, TongDoanhThu DESC, g.MaGoi ASC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO


-- ============================================================================
-- PHAN 3: DO HIEU NANG MUC 3 — MO HINH VAT LY MOI + COVERING / FILTERED INDEXES
-- (REBUILD & ENABLE toan bo chi muc da chot trong Bang Chi muc Tong hop)
-- ============================================================================
PRINT N'';
PRINT N'============================================================================';
PRINT N'PHAN 3: MUC 3 — MO HINH VAT LY MOI + COVERING & FILTERED INDEXES';
PRINT N'============================================================================';
GO

USE FitLifeHub_Physical_New;
GO

-- REBUILD bat lai day du Bo 5 Chi muc Slice 2 + IX_DANG_KY_GOI_HV_Active
ALTER INDEX IX_LICH_HEN_PT_HLV_Active           ON dbo.LICH_HEN_PT     REBUILD;
ALTER INDEX IX_LICH_HEN_PT_HV_BatDau            ON dbo.LICH_HEN_PT     REBUILD;
ALTER INDEX IX_LICH_HEN_PT_DK_Booked            ON dbo.LICH_HEN_PT     REBUILD;
ALTER INDEX IX_LICH_HEN_PT_Completed_Commission ON dbo.LICH_HEN_PT     REBUILD;
ALTER INDEX IX_LSTK_CN_SP_ThoiDiem              ON dbo.LICH_SU_TON_KHO REBUILD;
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.DANG_KY_GOI') AND name = N'IX_DANG_KY_GOI_HV_Active')
    ALTER INDEX IX_DANG_KY_GOI_HV_Active        ON dbo.DANG_KY_GOI     REBUILD;

-- Dam bao 2 Filtered Covering Index tren CT_HOA_DON (Slice 4 - PR #12) san sang cho KB05-Q2
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.CT_HOA_DON') AND name = N'IX_CT_HOA_DON_SP' AND is_disabled = 1)
    ALTER INDEX IX_CT_HOA_DON_SP ON dbo.CT_HOA_DON REBUILD;
ELSE IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.CT_HOA_DON') AND name = N'IX_CT_HOA_DON_SP')
    CREATE NONCLUSTERED INDEX IX_CT_HOA_DON_SP
        ON dbo.CT_HOA_DON (MaSP)
        INCLUDE (SoLuong, ThanhTien)
        WHERE MaSP IS NOT NULL;

IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.CT_HOA_DON') AND name = N'IX_CT_HOA_DON_Goi' AND is_disabled = 1)
    ALTER INDEX IX_CT_HOA_DON_Goi ON dbo.CT_HOA_DON REBUILD;
ELSE IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.CT_HOA_DON') AND name = N'IX_CT_HOA_DON_Goi')
    CREATE NONCLUSTERED INDEX IX_CT_HOA_DON_Goi
        ON dbo.CT_HOA_DON (MaGoi)
        INCLUDE (SoLuong, ThanhTien)
        WHERE MaGoi IS NOT NULL;
GO

-- ----------------------------------------------------------------------------
-- [CHUP ANH SSMS: KB03_Q1_M3_After.png]
-- KB03-Q1 (NEW - MUC 3): Covering Filtered Index Seek tren IX_LICH_HEN_PT_HLV_Active
--                        0 JOIN, 0 Key Lookup, 0 Sort!
-- ----------------------------------------------------------------------------
PRINT N'--- [MUC 3] KB03-Q1 (NEW + IX_LICH_HEN_PT_HLV_Active): Covering Filtered Index Seek ---';
DECLARE @MaHLV_M3   VARCHAR(20)  = 'NV0144';
DECLARE @TuNgay_M3  DATETIME2(0) = '2026-11-01T00:00:00';
DECLARE @DenNgay_M3 DATETIME2(0) = '2026-11-08T00:00:00';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT
    lh.MaLich,
    lh.MaHLV,
    lh.MaHV,
    lh.MaCN,
    lh.BatDau,
    lh.KetThuc,
    lh.TrangThai
FROM dbo.LICH_HEN_PT lh
WHERE lh.MaHLV = @MaHLV_M3
  AND lh.TrangThai IN (N'Đã đặt', N'Đã hoàn thành')
  AND lh.BatDau >= @TuNgay_M3
  AND lh.BatDau <  @DenNgay_M3
ORDER BY lh.BatDau ASC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

-- ----------------------------------------------------------------------------
-- [CHUP ANH SSMS: KB03_Q2_M3_After.png]
-- KB03-Q2 (NEW - MUC 3): Covering Index Seek tren IX_LICH_HEN_PT_HV_BatDau + Nested Loops
--                        0 Key Lookup tren LICH_HEN_PT, 0 Sort!
-- ----------------------------------------------------------------------------
PRINT N'--- [MUC 3] KB03-Q2 (NEW + IX_LICH_HEN_PT_HV_BatDau): Covering Index Seek ---';
DECLARE @MaHV_PT_M3 VARCHAR(20) = 'HV009136';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT TOP (20)
    lh.MaLich,
    lh.MaHV,
    lh.MaHLV,
    nv.HoTen AS TenHLV,
    lh.MaCN,
    lh.MaDK,
    lh.BatDau,
    lh.KetThuc,
    lh.TrangThai,
    lh.DiemDanhGia
FROM dbo.LICH_HEN_PT lh
INNER JOIN dbo.NHAN_VIEN nv ON nv.MaNV = lh.MaHLV
WHERE lh.MaHV = @MaHV_PT_M3
ORDER BY lh.BatDau DESC, lh.MaLich DESC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

-- ----------------------------------------------------------------------------
-- KB03-Q3 (NEW - MUC 3): Covering Filtered Index Seek tren IX_DANG_KY_GOI_HV_Active
-- ----------------------------------------------------------------------------
PRINT N'--- [MUC 3] KB03-Q3 (NEW + IX_DANG_KY_GOI_HV_Active): Covering Filtered Index Seek ---';
DECLARE @MaHV_DK_M3     VARCHAR(20) = 'HV001003';
DECLARE @NgayHienTai_M3 DATE        = '2026-12-27';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT
    dk.MaDK,
    dk.MaHV,
    dk.MaGoi,
    g.TenGoi,
    dk.NgayBatDau,
    dk.NgayKetThuc,
    dk.SoBuoiPTConLai
FROM dbo.DANG_KY_GOI dk
INNER JOIN dbo.GOI_DICH_VU g ON g.MaGoi = dk.MaGoi
WHERE dk.MaHV = @MaHV_DK_M3
  AND dk.TrangThai = N'Hoạt động'
  AND dk.NgayKetThuc >= @NgayHienTai_M3
  AND dk.SoBuoiPTConLai > 0
  AND g.SoBuoiPT > 0
ORDER BY dk.NgayKetThuc DESC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

-- ----------------------------------------------------------------------------
-- [CHUP ANH SSMS: KB04_M3_After.png]
-- KB04-Q1 & Q2 (NEW - MUC 3): Giu nguyen Clustered PK Seek theo Quy tac 1, 2, 8 Wish-list
-- ----------------------------------------------------------------------------
PRINT N'--- [MUC 3] KB04-Q1 (NEW - QT 1, 2 Wish-list): Danh muc goi dich vu tai CN01 ---';
DECLARE @MaCN_KB04_M3     VARCHAR(20)  = 'CN01';
DECLARE @ThoiDiem_KB04_M3 DATETIME2(0) = '2026-12-27T10:00:00';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT
    dvcn.MaCN,
    ldv.MaLoaiDV,
    ldv.TenLoaiDV,
    g.MaGoi,
    g.TenGoi,
    g.ThoiHan,
    g.SoBuoiPT,
    g.Gia
FROM dbo.DICH_VU_CHI_NHANH dvcn
INNER JOIN dbo.LOAI_DICH_VU ldv ON ldv.MaLoaiDV = dvcn.MaLoaiDV
INNER JOIN dbo.GOI_DICH_VU g    ON g.MaLoaiDV   = ldv.MaLoaiDV
WHERE dvcn.MaCN = @MaCN_KB04_M3
  AND dvcn.TuLuc <= @ThoiDiem_KB04_M3
  AND (dvcn.DenLuc IS NULL OR dvcn.DenLuc > @ThoiDiem_KB04_M3)
  AND g.TrangThai = N'Đang bán'
ORDER BY ldv.MaLoaiDV ASC, g.Gia ASC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

PRINT N'--- [MUC 3] KB04-Q2 (NEW - QT 1, 2, 8 Wish-list): Kiem tra ton kho tai CN01 ---';
DECLARE @MaCN_Kho_M3 VARCHAR(20) = 'CN01';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT
    tk.MaCN,
    tk.MaSP,
    sp.TenSP,
    lsp.TenLoaiSP,
    sp.DonViTinh,
    sp.GiaBan,
    tk.SoLuong,
    sp.NguongTonToiThieu,
    tk.TrangThai,
    CASE WHEN tk.SoLuong <= sp.NguongTonToiThieu THEN 1 ELSE 0 END AS CanhBaoTonThap
FROM dbo.TON_KHO tk
INNER JOIN dbo.SAN_PHAM_BAN_LE sp ON sp.MaSP     = tk.MaSP
INNER JOIN dbo.LOAI_SAN_PHAM lsp  ON lsp.MaLoaiSP = sp.MaLoaiSP
WHERE tk.MaCN = @MaCN_Kho_M3
  AND sp.TrangThai = N'Đang bán'
ORDER BY CanhBaoTonThap DESC, tk.SoLuong ASC, tk.MaSP ASC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

-- ----------------------------------------------------------------------------
-- [CHUP ANH SSMS: KB05_Q1_M3_After.png]
-- KB05-Q1 (NEW - MUC 3): Covering Index Seek tren IX_LSTK_CN_SP_ThoiDiem
--                        0 Key Lookup, 0 Sort tren 179.686 dong!
-- ----------------------------------------------------------------------------
PRINT N'--- [MUC 3] KB05-Q1 (NEW + IX_LSTK_CN_SP_ThoiDiem): Covering Index Seek 0 Sort ---';
DECLARE @MaCN_Cardex_M3 VARCHAR(20) = 'CN10';
DECLARE @MaSP_Cardex_M3 VARCHAR(20) = 'SP127';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT TOP (50)
    lstk.MaLSTK,
    lstk.MaCN,
    lstk.MaSP,
    lstk.ThoiDiem,
    lstk.LoaiBienDong,
    lstk.SoLuongThayDoi,
    lstk.SoLuongSauBienDong,
    lstk.MaChungTu,
    lstk.MaNVThucHien
FROM dbo.LICH_SU_TON_KHO lstk
WHERE lstk.MaCN = @MaCN_Cardex_M3
  AND lstk.MaSP = @MaSP_Cardex_M3
ORDER BY lstk.ThoiDiem DESC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

-- ----------------------------------------------------------------------------
-- [CHUP ANH SSMS: KB05_Q2_M3_After.png]
-- KB05-Q2a & Q2b (NEW - MUC 3): Top 10 san pham & goi tap ban chay tai CN01
--                               ket hop ThanhTien PERSISTED + IX_CT_HOA_DON_SP/Goi
-- ----------------------------------------------------------------------------
PRINT N'--- [MUC 3] KB05-Q2a (NEW + IX_CT_HOA_DON_SP): Top 10 san pham ban chay tai CN01 ---';
DECLARE @MaCN_Top_M3 VARCHAR(20)  = 'CN01';
DECLARE @Tu_Top_M3   DATETIME2(0) = '2026-07-01T00:00:00';
DECLARE @Den_Top_M3  DATETIME2(0) = '2027-01-01T00:00:00';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT TOP (10)
    sp.MaSP,
    sp.TenSP,
    SUM(ct.SoLuong)   AS TongSoLuongBan,
    SUM(ct.ThanhTien) AS TongDoanhThu
FROM dbo.HOA_DON hd
INNER JOIN dbo.CT_HOA_DON ct      ON ct.MaHD = hd.MaHD
INNER JOIN dbo.SAN_PHAM_BAN_LE sp ON sp.MaSP = ct.MaSP
WHERE hd.MaCN = @MaCN_Top_M3
  AND hd.TrangThai = N'Đã thanh toán'
  AND hd.NgayLap >= @Tu_Top_M3
  AND hd.NgayLap <  @Den_Top_M3
  AND ct.MaSP IS NOT NULL
GROUP BY sp.MaSP, sp.TenSP
ORDER BY TongSoLuongBan DESC, TongDoanhThu DESC, sp.MaSP ASC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

PRINT N'--- [MUC 3] KB05-Q2b (NEW + IX_CT_HOA_DON_Goi): Top 10 goi dich vu ban chay tai CN01 ---';
DECLARE @MaCN_TopGoi_M3 VARCHAR(20)  = 'CN01';
DECLARE @Tu_TopGoi_M3   DATETIME2(0) = '2026-07-01T00:00:00';
DECLARE @Den_TopGoi_M3  DATETIME2(0) = '2027-01-01T00:00:00';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT TOP (10)
    g.MaGoi,
    g.TenGoi,
    SUM(ct.SoLuong)   AS TongSoGoiBan,
    SUM(ct.ThanhTien) AS TongDoanhThu
FROM dbo.HOA_DON hd
INNER JOIN dbo.CT_HOA_DON ct ON ct.MaHD = hd.MaHD
INNER JOIN dbo.GOI_DICH_VU g ON g.MaGoi = ct.MaGoi
WHERE hd.MaCN = @MaCN_TopGoi_M3
  AND hd.TrangThai = N'Đã thanh toán'
  AND hd.NgayLap >= @Tu_TopGoi_M3
  AND hd.NgayLap <  @Den_TopGoi_M3
  AND ct.MaGoi IS NOT NULL
GROUP BY g.MaGoi, g.TenGoi
ORDER BY TongSoGoiBan DESC, TongDoanhThu DESC, g.MaGoi ASC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO


-- ============================================================================
-- PHAN 4: DO CHI PHI GHI (WRITE OVERHEAD: INSERT / UPDATE CO TRIGGER & INDEX)
--         (Giong muc E.6 bai E05 nhung dinh luong day du Logical Reads & ms!)
-- Luu y an toan: Moi phep do ghi deu boc trong BEGIN TRAN ... ROLLBACK TRAN va
--                khoi phuc lai IDENT_CURRENT chinh xac, dam bao 0 dong du lieu rac!
-- ============================================================================
PRINT N'';
PRINT N'============================================================================';
PRINT N'PHAN 4: DO CHI PHI GHI (INSERT / UPDATE) & DANH DOI DOC - GHI (3 MUC)';
PRINT N'============================================================================';
GO

-- ----------------------------------------------------------------------------
-- 4.1. WRITE TEST MUC 1 (FitLifeHub_BCNF_Old — Khong Trigger, chi co Clustered PK)
-- ----------------------------------------------------------------------------
USE FitLifeHub_BCNF_Old;
GO

DECLARE @MaxLich_Old BIGINT = ISNULL((SELECT MAX(MaLich) FROM dbo.LICH_HEN_PT), 0);
DECLARE @MaxLSTK_Old BIGINT = ISNULL((SELECT MAX(MaLSTK) FROM dbo.LICH_SU_TON_KHO), 0);

PRINT N'--- [WRITE - MUC 1 (BCNF_Old)] W1: INSERT Lich PT + UPDATE Huy lich (khong Trigger/NC Index) ---';
BEGIN TRAN;
SET STATISTICS IO ON;
SET STATISTICS TIME ON;

INSERT INTO dbo.LICH_HEN_PT (MaHLV, MaCN, MaDK, BatDau, KetThuc, TrangThai)
VALUES ('NV0001', 'CN02', 'DK0119787', '2027-03-15T09:00:00', '2027-03-15T10:00:00', N'Đã đặt');

UPDATE dbo.LICH_HEN_PT
SET TrangThai = N'Hủy'
WHERE MaLich = SCOPE_IDENTITY();

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
ROLLBACK TRAN;

PRINT N'--- [WRITE - MUC 1 (BCNF_Old)] W2: INSERT Don nhap + UPDATE Ton kho + INSERT The kho ---';
BEGIN TRAN;
SET STATISTICS IO ON;
SET STATISTICS TIME ON;

INSERT INTO dbo.DON_NHAP_HANG (MaDonNhap, MaCN, MaSP, SoLuong, DonGia, NgayNhap, MaNVNhap)
VALUES ('DNH_BENCH_01', 'CN10', 'SP127', 20, 150000, SYSDATETIME(), 'NV0001');

UPDATE dbo.TON_KHO
SET SoLuong = SoLuong + 20
WHERE MaCN = 'CN10' AND MaSP = 'SP127';

INSERT INTO dbo.LICH_SU_TON_KHO (
    MaCN, MaSP, ThoiDiem, LoaiBienDong,
    SoLuongThayDoi, SoLuongSauBienDong,
    MaChungTu, MaNVThucHien, LyDo
)
SELECT 'CN10', 'SP127', SYSDATETIME(), N'Nhập kho', 20, SoLuong, 'DNH_BENCH_01', 'NV0001', N'Kiểm thử Mức 1'
FROM dbo.TON_KHO WHERE MaCN = 'CN10' AND MaSP = 'SP127';

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
ROLLBACK TRAN;

DBCC CHECKIDENT ('dbo.LICH_HEN_PT', RESEED, @MaxLich_Old) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('dbo.LICH_SU_TON_KHO', RESEED, @MaxLSTK_Old) WITH NO_INFOMSGS;
GO

-- ----------------------------------------------------------------------------
-- 4.2. WRITE TEST MUC 2 (FitLifeHub_Physical_New — Co SP & Trigger, TAT 5 NC Index Slice 2)
-- ----------------------------------------------------------------------------
USE FitLifeHub_Physical_New;
GO

ALTER INDEX IX_LICH_HEN_PT_HLV_Active           ON dbo.LICH_HEN_PT     DISABLE;
ALTER INDEX IX_LICH_HEN_PT_HV_BatDau            ON dbo.LICH_HEN_PT     DISABLE;
ALTER INDEX IX_LICH_HEN_PT_DK_Booked            ON dbo.LICH_HEN_PT     DISABLE;
ALTER INDEX IX_LICH_HEN_PT_Completed_Commission ON dbo.LICH_HEN_PT     DISABLE;
ALTER INDEX IX_LSTK_CN_SP_ThoiDiem              ON dbo.LICH_SU_TON_KHO DISABLE;
GO

DECLARE @MaxLich_New BIGINT = ISNULL((SELECT MAX(MaLich) FROM dbo.LICH_HEN_PT), 0);
DECLARE @MaxLSTK_New BIGINT = ISNULL((SELECT MAX(MaLSTK) FROM dbo.LICH_SU_TON_KHO), 0);
DECLARE @MaLichTest_M2 BIGINT;
DECLARE @MaLichPast_M2 BIGINT;

-- Chon 1 buoi 'Đã đặt' trong qua khu (BatDau < SYSDATETIME()) de do usp_HoanThanhBuoiTapPT
SELECT TOP (1) @MaLichPast_M2 = MaLich
FROM dbo.LICH_HEN_PT
WHERE TrangThai = N'Đã đặt' AND KetThuc < SYSDATETIME()
ORDER BY MaLich DESC;

-- Warm-up compile plan cho SP o trang thai Muc 2 (khong cong thoi gian compile vao ket qua do, theo chuan E05 E.4.2)
BEGIN TRAN;
EXEC dbo.usp_DatLichPT @MaHV = 'HV001003', @MaHLV = 'NV0001', @MaCN = 'CN02', @MaDK = 'DK0119787',
                       @BatDau = '2027-03-15T09:00:00', @KetThuc = '2027-03-15T10:00:00', @MaLichMoi = @MaLichTest_M2 OUTPUT;
EXEC dbo.usp_HuyLichPT @MaLich = @MaLichTest_M2;
IF @MaLichPast_M2 IS NOT NULL
    EXEC dbo.usp_HoanThanhBuoiTapPT @MaLich = @MaLichPast_M2, @DiemDanhGia = 5, @NhanXetHV = N'Warmup';
EXEC dbo.usp_NhapKhoVaGhiTheKho @MaDonNhap = 'DNH_BENCH_01', @MaCN = 'CN10', @MaSP = 'SP127', @SoLuong = 20, @DonGia = 150000, @MaNVNhap = 'NV0001';
EXEC dbo.usp_DieuChinhTonKho @MaCN = 'CN10', @MaSP = 'SP127', @SoLuongThayDoi = -2, @MaNVThucHien = 'NV0001', @LyDo = N'Warmup', @MaChungTu = 'KK_BENCH_01';
ROLLBACK TRAN;
DBCC CHECKIDENT ('dbo.LICH_HEN_PT', RESEED, @MaxLich_New) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('dbo.LICH_SU_TON_KHO', RESEED, @MaxLSTK_New) WITH NO_INFOMSGS;

PRINT N'--- [WRITE - MUC 2 (Co Trigger/SP, TAT 4 NC Index LICH_HEN_PT)] W1a: usp_DatLichPT + usp_HuyLichPT ---';
BEGIN TRAN;
SET STATISTICS IO ON;
SET STATISTICS TIME ON;

EXEC dbo.usp_DatLichPT
    @MaHV       = 'HV001003',
    @MaHLV      = 'NV0001',
    @MaCN       = 'CN02',
    @MaDK       = 'DK0119787',
    @BatDau     = '2027-03-15T09:00:00',
    @KetThuc    = '2027-03-15T10:00:00',
    @MaLichMoi  = @MaLichTest_M2 OUTPUT;

EXEC dbo.usp_HuyLichPT @MaLich = @MaLichTest_M2;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
ROLLBACK TRAN;

IF @MaLichPast_M2 IS NOT NULL
BEGIN
    PRINT N'--- [WRITE - MUC 2 (Co Trigger/SP, TAT 4 NC Index)] W1b: usp_HoanThanhBuoiTapPT (Chot Snapshot + Danh gia 5 sao) ---';
    BEGIN TRAN;
    SET STATISTICS IO ON;
    SET STATISTICS TIME ON;

    EXEC dbo.usp_HoanThanhBuoiTapPT
        @MaLich      = @MaLichPast_M2,
        @DiemDanhGia = 5,
        @NhanXetHV   = N'HLV hướng dẫn kỹ thuật rất chi tiết';

    SET STATISTICS IO OFF;
    SET STATISTICS TIME OFF;
    ROLLBACK TRAN;
END;

PRINT N'--- [WRITE - MUC 2 (Co Trigger Kho, TAT IX_LSTK_CN_SP_ThoiDiem)] W2: usp_NhapKhoVaGhiTheKho + usp_DieuChinhTonKho ---';
BEGIN TRAN;
SET STATISTICS IO ON;
SET STATISTICS TIME ON;

EXEC dbo.usp_NhapKhoVaGhiTheKho
    @MaDonNhap = 'DNH_BENCH_01',
    @MaCN      = 'CN10',
    @MaSP      = 'SP127',
    @SoLuong   = 20,
    @DonGia    = 150000,
    @MaNVNhap  = 'NV0001',
    @GhiChu    = N'Kiểm thử chi phí ghi Mức 2';

EXEC dbo.usp_DieuChinhTonKho
    @MaCN           = 'CN10',
    @MaSP           = 'SP127',
    @SoLuongThayDoi = -2,
    @MaNVThucHien   = 'NV0001',
    @LyDo           = N'Kiểm kê hao hụt mẫu thử Mức 2',
    @MaChungTu      = 'KK_BENCH_01';

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
ROLLBACK TRAN;

DBCC CHECKIDENT ('dbo.LICH_HEN_PT', RESEED, @MaxLich_New) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('dbo.LICH_SU_TON_KHO', RESEED, @MaxLSTK_New) WITH NO_INFOMSGS;
GO

-- ----------------------------------------------------------------------------
-- 4.3. WRITE TEST MUC 3 (FitLifeHub_Physical_New — Co SP & Trigger + BAT DU 5 NC Index Slice 2)
-- ----------------------------------------------------------------------------
USE FitLifeHub_Physical_New;
GO

ALTER INDEX IX_LICH_HEN_PT_HLV_Active           ON dbo.LICH_HEN_PT     REBUILD;
ALTER INDEX IX_LICH_HEN_PT_HV_BatDau            ON dbo.LICH_HEN_PT     REBUILD;
ALTER INDEX IX_LICH_HEN_PT_DK_Booked            ON dbo.LICH_HEN_PT     REBUILD;
ALTER INDEX IX_LICH_HEN_PT_Completed_Commission ON dbo.LICH_HEN_PT     REBUILD;
ALTER INDEX IX_LSTK_CN_SP_ThoiDiem              ON dbo.LICH_SU_TON_KHO REBUILD;
GO

DECLARE @MaxLich_M3 BIGINT = ISNULL((SELECT MAX(MaLich) FROM dbo.LICH_HEN_PT), 0);
DECLARE @MaxLSTK_M3 BIGINT = ISNULL((SELECT MAX(MaLSTK) FROM dbo.LICH_SU_TON_KHO), 0);
DECLARE @MaLichTest_M3 BIGINT;
DECLARE @MaLichPast_M3 BIGINT;

SELECT TOP (1) @MaLichPast_M3 = MaLich
FROM dbo.LICH_HEN_PT
WHERE TrangThai = N'Đã đặt' AND KetThuc < SYSDATETIME()
ORDER BY MaLich DESC;

-- Warm-up compile plan cho SP o trang thai Muc 3 (khong cong thoi gian compile vao ket qua do, theo chuan E05 E.4.2)
BEGIN TRAN;
EXEC dbo.usp_DatLichPT @MaHV = 'HV001003', @MaHLV = 'NV0001', @MaCN = 'CN02', @MaDK = 'DK0119787',
                       @BatDau = '2027-03-15T09:00:00', @KetThuc = '2027-03-15T10:00:00', @MaLichMoi = @MaLichTest_M3 OUTPUT;
EXEC dbo.usp_HuyLichPT @MaLich = @MaLichTest_M3;
IF @MaLichPast_M3 IS NOT NULL
    EXEC dbo.usp_HoanThanhBuoiTapPT @MaLich = @MaLichPast_M3, @DiemDanhGia = 5, @NhanXetHV = N'Warmup';
EXEC dbo.usp_NhapKhoVaGhiTheKho @MaDonNhap = 'DNH_BENCH_01', @MaCN = 'CN10', @MaSP = 'SP127', @SoLuong = 20, @DonGia = 150000, @MaNVNhap = 'NV0001';
EXEC dbo.usp_DieuChinhTonKho @MaCN = 'CN10', @MaSP = 'SP127', @SoLuongThayDoi = -2, @MaNVThucHien = 'NV0001', @LyDo = N'Warmup', @MaChungTu = 'KK_BENCH_01';
ROLLBACK TRAN;
DBCC CHECKIDENT ('dbo.LICH_HEN_PT', RESEED, @MaxLich_M3) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('dbo.LICH_SU_TON_KHO', RESEED, @MaxLSTK_M3) WITH NO_INFOMSGS;

PRINT N'--- [WRITE - MUC 3 (Co Trigger/SP + BAT DU 4 NC Index LICH_HEN_PT)] W1a: usp_DatLichPT + usp_HuyLichPT ---';
BEGIN TRAN;
SET STATISTICS IO ON;
SET STATISTICS TIME ON;

EXEC dbo.usp_DatLichPT
    @MaHV       = 'HV001003',
    @MaHLV      = 'NV0001',
    @MaCN       = 'CN02',
    @MaDK       = 'DK0119787',
    @BatDau     = '2027-03-15T09:00:00',
    @KetThuc    = '2027-03-15T10:00:00',
    @MaLichMoi  = @MaLichTest_M3 OUTPUT;

EXEC dbo.usp_HuyLichPT @MaLich = @MaLichTest_M3;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
ROLLBACK TRAN;

IF @MaLichPast_M3 IS NOT NULL
BEGIN
    PRINT N'--- [WRITE - MUC 3 (Co Trigger/SP + BAT DU 4 NC Index)] W1b: usp_HoanThanhBuoiTapPT (Chot Snapshot + Danh gia 5 sao) ---';
    BEGIN TRAN;
    SET STATISTICS IO ON;
    SET STATISTICS TIME ON;

    EXEC dbo.usp_HoanThanhBuoiTapPT
        @MaLich      = @MaLichPast_M3,
        @DiemDanhGia = 5,
        @NhanXetHV   = N'HLV hướng dẫn kỹ thuật rất chi tiết';

    SET STATISTICS IO OFF;
    SET STATISTICS TIME OFF;
    ROLLBACK TRAN;
END;

PRINT N'--- [WRITE - MUC 3 (Co Trigger Kho + BAT IX_LSTK_CN_SP_ThoiDiem)] W2: usp_NhapKhoVaGhiTheKho + usp_DieuChinhTonKho ---';
BEGIN TRAN;
SET STATISTICS IO ON;
SET STATISTICS TIME ON;

EXEC dbo.usp_NhapKhoVaGhiTheKho
    @MaDonNhap = 'DNH_BENCH_01',
    @MaCN      = 'CN10',
    @MaSP      = 'SP127',
    @SoLuong   = 20,
    @DonGia    = 150000,
    @MaNVNhap  = 'NV0001',
    @GhiChu    = N'Kiểm thử chi phí ghi Mức 3';

EXEC dbo.usp_DieuChinhTonKho
    @MaCN           = 'CN10',
    @MaSP           = 'SP127',
    @SoLuongThayDoi = -2,
    @MaNVThucHien   = 'NV0001',
    @LyDo           = N'Kiểm kê hao hụt mẫu thử Mức 3',
    @MaChungTu      = 'KK_BENCH_01';

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
ROLLBACK TRAN;

DBCC CHECKIDENT ('dbo.LICH_HEN_PT', RESEED, @MaxLich_M3) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('dbo.LICH_SU_TON_KHO', RESEED, @MaxLSTK_M3) WITH NO_INFOMSGS;
GO

-- ============================================================================
-- BUOC CUOI: XAC NHAN TAT CA CHI MUC SLICE 2 DANG BAT (is_disabled = 0)
-- ============================================================================
USE FitLifeHub_Physical_New;
GO

SELECT
    OBJECT_NAME(i.object_id) AS TenBang,
    i.name                   AS TenIndex,
    i.type_desc              AS LoaiIndex,
    i.has_filter             AS CoFiltered,
    i.is_disabled            AS BiTat,
    i.filter_definition      AS DieuKienFilter
FROM sys.indexes i
WHERE i.object_id IN (
    OBJECT_ID(N'dbo.LICH_HEN_PT'),
    OBJECT_ID(N'dbo.LICH_SU_TON_KHO'),
    OBJECT_ID(N'dbo.DANG_KY_GOI'),
    OBJECT_ID(N'dbo.CT_HOA_DON')
)
  AND i.name LIKE N'IX_%'
ORDER BY TenBang, TenIndex;
GO
