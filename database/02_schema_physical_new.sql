-- ============================================================================
-- 02_schema_physical_new.sql
-- Muc dich: Khoi tao CSDL Muc 2 (Mo hinh Vat ly Moi: Phi chuan hoa co kiem soat,
-- Computed Column PERSISTED, Gop 1-1 Diem danh gia HLV, Snapshot Hoa hong PT,
-- Composite FK chong di thuong, Bo sung The kho / Tai khoan / Bang rut trich).
--
-- Quy uoc chia 4 Lat cat:
--   - PHAN A: CREATE TABLE theo 4 Lat cat
--   - PHAN B: ALTER TABLE ADD CONSTRAINT FOREIGN KEY (gom Composite FK Tang 1)
-- ============================================================================

IF DB_ID(N'FitLifeHub_Physical_New') IS NULL
BEGIN
    CREATE DATABASE FitLifeHub_Physical_New;
END;
GO

USE FitLifeHub_Physical_New;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- ============================================================================
-- PHAN A: DINH NGHIA BANG VAT LY (CREATE TABLE)
-- ============================================================================

-- ----------------------------------------------------------------------------
-- [SLICE 3 - HIEU: HOI VIEN, CHI NHANH, NHAN SU, TAI KHOAN] (Placeholder cho HIEU-01)
-- ----------------------------------------------------------------------------


-- ----------------------------------------------------------------------------
-- [SLICE 1 - TUNG: CUA KIEM SOAT, DANG KY GOI, CHECK_IN, BANG RUT TRICH LAP DAY]
-- (TUNG-01)
-- Quyet dinh Vat ly ap dung (Chap09):
--   1. CUA_KIEM_SOAT: Them UNIQUE(MaCua, MaCN) de CHECK_IN gan Composite FK (RB08).
--   2. DANG_KY_GOI (2NF co kiem soat - Chap09 B5.3):
--      - Luu trung MaHV, MaGoi, MaLoaiDV giup quet QR Check-in < 50ms (VD1).
--      - Them UNIQUE(MaDK, MaHV) de LICH_HEN_PT (Slice 2) gan Composite FK (RB09).
--   3. CHECK_IN (2NF co kiem soat - Chap09 B5.3):
--      - Luu trung MaCN + Composite FK (MaCua, MaCN) chong lech cua - chi nhanh.
--      - Dat PK_CHECK_IN dang NONCLUSTERED de 05_partitions_indexes.sql tao
--        Clustered Index phan vung theo (ThoiGianVao, MaCheckIn).
--   4. LUOT_CHECK_IN_DANG_MO (Bang rut trich - Chap09 B5.6):
--      - Khoa cung RB21 toan cuc < 1ms du CHECK_IN bi Partition theo ThoiGianVao.
--   5. THONG_KE_LAP_DAY_KHUNG_GIO (Bang tong hop - Chap09 B5.6):
--      - Phuc vu bao cao Ty le lap day < 20ms (VD3, KB09).
-- ----------------------------------------------------------------------------

-- 1. CUA_KIEM_SOAT (Giu nguyen BCNF + Composite UNIQUE phuc vu Tang 1 phong thu)
CREATE TABLE dbo.CUA_KIEM_SOAT (
    MaCua       VARCHAR(20)     NOT NULL,
    MaCN        VARCHAR(20)     NOT NULL,
    TenCua      NVARCHAR(100)   NOT NULL,
    TrangThai   NVARCHAR(30)    NOT NULL CONSTRAINT DF_CUA_KIEM_SOAT_TrangThai DEFAULT (N'Hoạt động'),
    CONSTRAINT PK_CUA_KIEM_SOAT        PRIMARY KEY CLUSTERED (MaCua),
    CONSTRAINT UQ_CUA_KIEM_SOAT_Cua_CN UNIQUE (MaCua, MaCN),
    CONSTRAINT CK_CUA_KIEM_SOAT_TenCua    CHECK (LEN(LTRIM(RTRIM(TenCua))) > 0),
    CONSTRAINT CK_CUA_KIEM_SOAT_TrangThai CHECK (TrangThai IN (N'Hoạt động', N'Tạm ngưng', N'Ngừng sử dụng'))
);
GO

-- 2. DANG_KY_GOI (2NF co kiem soat: luu trung MaHV, MaGoi, MaLoaiDV + UQ cho Slice 2)
-- RB06, RB14, RB15, RB19a
CREATE TABLE dbo.DANG_KY_GOI (
    MaDK            VARCHAR(20)     NOT NULL,
    MaHV            VARCHAR(20)     NOT NULL,   -- Phi chuan hoa 1-n (VD1)
    MaGoi           VARCHAR(20)     NOT NULL,   -- Phi chuan hoa 1-n (Composite FK voi MaLoaiDV)
    MaLoaiDV        VARCHAR(20)     NOT NULL,   -- Phi chuan hoa 1-n (VD1)
    MaHD            VARCHAR(20)     NOT NULL,
    MaCTHD          INT             NOT NULL,
    NgayBatDau      DATE            NOT NULL,
    NgayKetThuc     DATE            NOT NULL,
    TrangThai       NVARCHAR(20)    NOT NULL CONSTRAINT DF_DANG_KY_GOI_TrangThai DEFAULT (N'Hoạt động'),
    SoBuoiPTConLai  INT             NULL,
    CONSTRAINT PK_DANG_KY_GOI        PRIMARY KEY CLUSTERED (MaDK),
    CONSTRAINT UQ_DANG_KY_GOI_DK_HV  UNIQUE (MaDK, MaHV),
    CONSTRAINT CK_DANG_KY_GOI_Ngay           CHECK (NgayKetThuc >= NgayBatDau),
    CONSTRAINT CK_DANG_KY_GOI_TrangThai      CHECK (TrangThai IN (N'Hoạt động', N'Đã hủy')),
    CONSTRAINT CK_DANG_KY_GOI_SoBuoiPTConLai CHECK (SoBuoiPTConLai IS NULL OR SoBuoiPTConLai >= 0)
);
GO

-- 3. CHECK_IN (2NF co kiem soat: luu trung MaCN + PK Non-Clustered san sang Partition)
-- RB07, RB08, RB16
CREATE TABLE dbo.CHECK_IN (
    MaCheckIn   BIGINT IDENTITY(1, 1) NOT NULL,
    MaHV        VARCHAR(20)           NOT NULL,
    MaCN        VARCHAR(20)           NOT NULL,   -- Phi chuan hoa 1-n (Composite FK voi MaCua)
    MaCua       VARCHAR(20)           NOT NULL,
    ThoiGianVao DATETIME2(0)          NOT NULL CONSTRAINT DF_CHECK_IN_ThoiGianVao DEFAULT (SYSDATETIME()),
    ThoiGianRa  DATETIME2(0)          NULL,
    CONSTRAINT PK_CHECK_IN          PRIMARY KEY NONCLUSTERED (MaCheckIn),
    CONSTRAINT CK_CHECK_IN_ThoiGian CHECK (ThoiGianRa IS NULL OR ThoiGianRa >= ThoiGianVao)
);
GO

-- 4. LUOT_CHECK_IN_DANG_MO (Bang rut trich - Khoa cung RB21 toan cuc)
CREATE TABLE dbo.LUOT_CHECK_IN_DANG_MO (
    MaHV        VARCHAR(20)     NOT NULL,
    MaCheckIn   BIGINT          NOT NULL,
    MaCN        VARCHAR(20)     NOT NULL,
    MaCua       VARCHAR(20)     NOT NULL,
    ThoiGianVao DATETIME2(0)    NOT NULL,
    CONSTRAINT PK_LUOT_CHECK_IN_DANG_MO         PRIMARY KEY CLUSTERED (MaHV),
    CONSTRAINT UQ_LUOT_CHECK_IN_DANG_MO_CheckIn UNIQUE (MaCheckIn)
);
GO

-- 5. THONG_KE_LAP_DAY_KHUNG_GIO (Bang tong hop - Bao cao KB09 < 20ms)
CREATE TABLE dbo.THONG_KE_LAP_DAY_KHUNG_GIO (
    Ngay                DATE            NOT NULL,
    KhungGio            TINYINT         NOT NULL,   -- 0..23
    MaCN                VARCHAR(20)     NOT NULL,
    TongLuotVao         INT             NOT NULL CONSTRAINT DF_TK_LapDay_TongLuotVao DEFAULT (0),
    SoNguoiDongThoiMax  INT             NOT NULL CONSTRAINT DF_TK_LapDay_Max         DEFAULT (0),
    SucChuaSnapshot     INT             NOT NULL,
    CONSTRAINT PK_THONG_KE_LAP_DAY_KHUNG_GIO PRIMARY KEY CLUSTERED (Ngay, KhungGio, MaCN),
    CONSTRAINT CK_TK_LapDay_KhungGio         CHECK (KhungGio BETWEEN 0 AND 23),
    CONSTRAINT CK_TK_LapDay_TongLuotVao      CHECK (TongLuotVao >= 0),
    CONSTRAINT CK_TK_LapDay_Max              CHECK (SoNguoiDongThoiMax >= 0),
    CONSTRAINT CK_TK_LapDay_SucChuaSnapshot  CHECK (SucChuaSnapshot > 0)
);
GO


-- ----------------------------------------------------------------------------
-- [SLICE 4 - TAI: HOA DON, CT_HOA_DON, CHI TIEU THANG, LICH SU DIEM HANG, DOANH THU NGAY]
-- (Placeholder cho TAI-01)
-- ----------------------------------------------------------------------------


-- ----------------------------------------------------------------------------
-- [SLICE 2 - TUAN: DICH VU, SAN PHAM, TON KHO, THE KHO & DAT LICH PT]
-- (Placeholder cho TUAN-01)
-- ----------------------------------------------------------------------------


-- ============================================================================
-- PHAN B: KHOA NGOAI & COMPOSITE FOREIGN KEYS (TANG 1 PHONG THU DI THUONG)
-- ============================================================================

-- ----------------------------------------------------------------------------
-- [SLICE 1 - TUNG: FOREIGN KEYS]
-- ----------------------------------------------------------------------------

-- Tang 1 chong lech cua - chi nhanh (RB08):
-- Composite FK (MaCua, MaCN) -> CUA_KIEM_SOAT(MaCua, MaCN)
ALTER TABLE dbo.CHECK_IN
    ADD CONSTRAINT FK_CHECK_IN_CUA_CN
    FOREIGN KEY (MaCua, MaCN) REFERENCES dbo.CUA_KIEM_SOAT (MaCua, MaCN);

ALTER TABLE dbo.LUOT_CHECK_IN_DANG_MO
    ADD CONSTRAINT FK_LUOT_MO_CHECK_IN
    FOREIGN KEY (MaCheckIn) REFERENCES dbo.CHECK_IN (MaCheckIn);

ALTER TABLE dbo.LUOT_CHECK_IN_DANG_MO
    ADD CONSTRAINT FK_LUOT_MO_CUA_CN
    FOREIGN KEY (MaCua, MaCN) REFERENCES dbo.CUA_KIEM_SOAT (MaCua, MaCN);

-- Cross-slice FKs & Composite FKs (tu dong gan khi Slice 2, 3, 4 da tao bang)
IF OBJECT_ID(N'dbo.CHI_NHANH', N'U') IS NOT NULL
BEGIN
    ALTER TABLE dbo.CUA_KIEM_SOAT
        ADD CONSTRAINT FK_CUA_KIEM_SOAT_CHI_NHANH
        FOREIGN KEY (MaCN) REFERENCES dbo.CHI_NHANH (MaCN);

    ALTER TABLE dbo.THONG_KE_LAP_DAY_KHUNG_GIO
        ADD CONSTRAINT FK_TK_LAP_DAY_CHI_NHANH
        FOREIGN KEY (MaCN) REFERENCES dbo.CHI_NHANH (MaCN);
END;

IF OBJECT_ID(N'dbo.HOI_VIEN', N'U') IS NOT NULL
BEGIN
    ALTER TABLE dbo.DANG_KY_GOI
        ADD CONSTRAINT FK_DANG_KY_GOI_HOI_VIEN
        FOREIGN KEY (MaHV) REFERENCES dbo.HOI_VIEN (MaHV);

    ALTER TABLE dbo.CHECK_IN
        ADD CONSTRAINT FK_CHECK_IN_HOI_VIEN
        FOREIGN KEY (MaHV) REFERENCES dbo.HOI_VIEN (MaHV);

    ALTER TABLE dbo.LUOT_CHECK_IN_DANG_MO
        ADD CONSTRAINT FK_LUOT_MO_HOI_VIEN
        FOREIGN KEY (MaHV) REFERENCES dbo.HOI_VIEN (MaHV);
END;

-- Tang 1 chong lech loai dich vu khi ban goi (NO ACTION: goi da ban khong doi MaLoaiDV)
IF OBJECT_ID(N'dbo.GOI_DICH_VU', N'U') IS NOT NULL
BEGIN
    ALTER TABLE dbo.DANG_KY_GOI
        ADD CONSTRAINT FK_DANG_KY_GOI_GOI_LOAI
        FOREIGN KEY (MaGoi, MaLoaiDV) REFERENCES dbo.GOI_DICH_VU (MaGoi, MaLoaiDV)
        ON UPDATE NO ACTION;
END;

IF OBJECT_ID(N'dbo.CT_HOA_DON', N'U') IS NOT NULL
BEGIN
    ALTER TABLE dbo.DANG_KY_GOI
        ADD CONSTRAINT FK_DANG_KY_GOI_CT_HOA_DON
        FOREIGN KEY (MaHD, MaCTHD) REFERENCES dbo.CT_HOA_DON (MaHD, MaCTHD);
END;
GO
