-- ============================================================================
-- 01_schema_bcnf_old.sql
-- Muc dich: Khoi tao CSDL Muc 1 (Luoc do BCNF Giai doan 1 - chi co PK mac dinh)
-- Dung de do doi chieu cong bang voi Mo hinh Vat ly Moi (Muc 2 & Muc 3).
--
-- Quy uoc chia 4 Lat cat (tranh xung dot Git khi 4 thanh vien cung code):
--   - PHAN A: CREATE TABLE (PK, UNIQUE, CHECK, DEFAULT) theo 4 Lat cat
--   - PHAN B: ALTER TABLE ADD CONSTRAINT FOREIGN KEY lien bang theo 4 Lat cat
-- ============================================================================

IF DB_ID(N'FitLifeHub_BCNF_Old') IS NULL
BEGIN
    CREATE DATABASE FitLifeHub_BCNF_Old;
END;
GO

USE FitLifeHub_BCNF_Old;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- ============================================================================
-- PHAN A: DINH NGHIA BANG (CREATE TABLE)
-- ============================================================================

-- ----------------------------------------------------------------------------
-- [SLICE 3 - HIEU: HOI VIEN, CHI NHANH, NHAN SU] (Placeholder cho HIEU-01)
-- Cac bang: HANG_HOI_VIEN, HOI_VIEN, CHI_NHANH, DICH_VU_CHI_NHANH,
--           NHAN_VIEN, LICH_SU_CONG_TAC, LICH_SU_LUONG
-- ----------------------------------------------------------------------------


-- ----------------------------------------------------------------------------
-- [SLICE 1 - TUNG: CUA KIEM SOAT, DANG KY GOI, CHECK_IN] (TUNG-01)
-- Luoc do BCNF Giai doan 1 (khong luu du MaHV/MaGoi/MaLoaiDV trong DANG_KY_GOI,
-- khong luu du MaCN trong CHECK_IN, khong co bang rut trich).
-- ----------------------------------------------------------------------------

-- 1. CUA_KIEM_SOAT (BCNF) - NSBR01, NSBR10
CREATE TABLE dbo.CUA_KIEM_SOAT (
    MaCua       VARCHAR(20)     NOT NULL,
    MaCN        VARCHAR(20)     NOT NULL,
    TenCua      NVARCHAR(100)   NOT NULL,
    TrangThai   NVARCHAR(30)    NOT NULL CONSTRAINT DF_CUA_KIEM_SOAT_TrangThai DEFAULT (N'Hoạt động'),
    CONSTRAINT PK_CUA_KIEM_SOAT PRIMARY KEY CLUSTERED (MaCua),
    CONSTRAINT CK_CUA_KIEM_SOAT_TenCua    CHECK (LEN(LTRIM(RTRIM(TenCua))) > 0),
    CONSTRAINT CK_CUA_KIEM_SOAT_TrangThai CHECK (TrangThai IN (N'Hoạt động', N'Tạm ngưng', N'Ngừng sử dụng'))
);
GO

-- 2. DANG_KY_GOI (BCNF Giai doan 1) - RB06, RB14, RB15, RB19a
CREATE TABLE dbo.DANG_KY_GOI (
    MaDK            VARCHAR(20)     NOT NULL,
    MaHD            VARCHAR(20)     NOT NULL,
    MaCTHD          INT             NOT NULL,
    NgayBatDau      DATE            NOT NULL,
    NgayKetThuc     DATE            NOT NULL,
    TrangThai       NVARCHAR(20)    NOT NULL CONSTRAINT DF_DANG_KY_GOI_TrangThai DEFAULT (N'Hoạt động'),
    SoBuoiPTConLai  INT             NULL,
    CONSTRAINT PK_DANG_KY_GOI PRIMARY KEY CLUSTERED (MaDK),
    CONSTRAINT CK_DANG_KY_GOI_Ngay           CHECK (NgayKetThuc >= NgayBatDau),
    CONSTRAINT CK_DANG_KY_GOI_TrangThai      CHECK (TrangThai IN (N'Hoạt động', N'Đã hủy')),
    CONSTRAINT CK_DANG_KY_GOI_SoBuoiPTConLai CHECK (SoBuoiPTConLai IS NULL OR SoBuoiPTConLai >= 0)
);
GO

-- 3. CHECK_IN (BCNF Giai doan 1 - KHONG luu MaCN) - RB07, RB16
CREATE TABLE dbo.CHECK_IN (
    MaCheckIn   BIGINT IDENTITY(1, 1) NOT NULL,
    MaHV        VARCHAR(20)           NOT NULL,
    MaCua       VARCHAR(20)           NOT NULL,
    ThoiGianVao DATETIME2(0)          NOT NULL CONSTRAINT DF_CHECK_IN_ThoiGianVao DEFAULT (SYSDATETIME()),
    ThoiGianRa  DATETIME2(0)          NULL,
    CONSTRAINT PK_CHECK_IN PRIMARY KEY CLUSTERED (MaCheckIn),
    CONSTRAINT CK_CHECK_IN_ThoiGian CHECK (ThoiGianRa IS NULL OR ThoiGianRa >= ThoiGianVao)
);
GO


-- ----------------------------------------------------------------------------
-- [SLICE 4 - TAI: HOA DON, CT_HOA_DON] (Placeholder cho TAI-01)
-- Cac bang: HOA_DON, CT_HOA_DON
-- ----------------------------------------------------------------------------


-- ----------------------------------------------------------------------------
-- [SLICE 2 - TUAN: DICH VU, SAN PHAM, TON KHO & DAT LICH PT] (Placeholder cho TUAN-01)
-- Cac bang: LOAI_DICH_VU, GOI_DICH_VU, LOAI_SAN_PHAM, SAN_PHAM_BAN_LE,
--           TON_KHO, DON_NHAP_HANG, LICH_SU_TON_KHO, LICH_HEN_PT
-- ----------------------------------------------------------------------------


-- ============================================================================
-- PHAN B: KHOA NGOAI (FOREIGN KEYS) - CHAY SAU KHI TAT CA BANG DA DUOC TAO
-- ============================================================================

-- ----------------------------------------------------------------------------
-- [SLICE 1 - TUNG: FOREIGN KEYS]
-- ----------------------------------------------------------------------------
ALTER TABLE dbo.CHECK_IN
    ADD CONSTRAINT FK_CHECK_IN_CUA_KIEM_SOAT
    FOREIGN KEY (MaCua) REFERENCES dbo.CUA_KIEM_SOAT (MaCua);

-- Cross-slice FKs (tu dong gan khi Slice 3 & Slice 4 da tao bang)
IF OBJECT_ID(N'dbo.CHI_NHANH', N'U') IS NOT NULL
BEGIN
    ALTER TABLE dbo.CUA_KIEM_SOAT
        ADD CONSTRAINT FK_CUA_KIEM_SOAT_CHI_NHANH
        FOREIGN KEY (MaCN) REFERENCES dbo.CHI_NHANH (MaCN);
END;

IF OBJECT_ID(N'dbo.CT_HOA_DON', N'U') IS NOT NULL
BEGIN
    ALTER TABLE dbo.DANG_KY_GOI
        ADD CONSTRAINT FK_DANG_KY_GOI_CT_HOA_DON
        FOREIGN KEY (MaHD, MaCTHD) REFERENCES dbo.CT_HOA_DON (MaHD, MaCTHD);
END;

IF OBJECT_ID(N'dbo.HOI_VIEN', N'U') IS NOT NULL
BEGIN
    ALTER TABLE dbo.CHECK_IN
        ADD CONSTRAINT FK_CHECK_IN_HOI_VIEN
        FOREIGN KEY (MaHV) REFERENCES dbo.HOI_VIEN (MaHV);
END;
GO
