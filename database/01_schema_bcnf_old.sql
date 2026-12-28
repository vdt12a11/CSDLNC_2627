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
-- [SLICE 3 - HIEU: HỘI VIÊN, CHI NHÁNH, NHÂN SỰ] (HIEU-01)
-- BCNF theo GĐ1: chưa lưu ChiTieu12ThangHienTai, chưa có TAI_KHOAN.
-- ----------------------------------------------------------------------------
CREATE TABLE dbo.HANG_HOI_VIEN (
    MaHang        VARCHAR(20)    NOT NULL,
    TenHang       NVARCHAR(20)   NOT NULL,
    NguongChiTieu DECIMAL(18,2)  NOT NULL,
    CONSTRAINT PK_HANG_HOI_VIEN PRIMARY KEY CLUSTERED (MaHang),
    CONSTRAINT UQ_HANG_HOI_VIEN_Ten UNIQUE (TenHang),
    CONSTRAINT UQ_HANG_HOI_VIEN_Nguong UNIQUE (NguongChiTieu),
    CONSTRAINT CK_HANG_HOI_VIEN_HV04 CHECK (
           (MaHang = 'SILVER'   AND TenHang = N'Silver'   AND NguongChiTieu = 0)
        OR (MaHang = 'GOLD'     AND TenHang = N'Gold'     AND NguongChiTieu = 10000000)
        OR (MaHang = 'PLATINUM' AND TenHang = N'Platinum' AND NguongChiTieu = 30000000)
    )
);

INSERT dbo.HANG_HOI_VIEN (MaHang, TenHang, NguongChiTieu)
VALUES ('SILVER', N'Silver', 0), ('GOLD', N'Gold', 10000000), ('PLATINUM', N'Platinum', 30000000);
GO

CREATE TABLE dbo.HOI_VIEN (
    MaHV          VARCHAR(20)   NOT NULL,
    HoTen         NVARCHAR(100) NOT NULL,
    SDT           VARCHAR(15)   NOT NULL,
    Email         NVARCHAR(254) NULL,
    CCCD          VARCHAR(20)   NOT NULL,
    GioiTinh      NVARCHAR(10)  NULL,
    NgaySinh      DATE          NULL,
    NgayDangKy    DATE          NOT NULL CONSTRAINT DF_HOI_VIEN_NgayDK DEFAULT (CONVERT(DATE, SYSDATETIME())),
    TrangThai     NVARCHAR(20)  NOT NULL CONSTRAINT DF_HOI_VIEN_TrangThai DEFAULT (N'Hoạt động'),
    DiemLoyalty   INT           NOT NULL CONSTRAINT DF_HOI_VIEN_Diem DEFAULT (0),
    MaHang        VARCHAR(20)   NOT NULL CONSTRAINT DF_HOI_VIEN_MaHang DEFAULT ('SILVER'),
    CONSTRAINT PK_HOI_VIEN PRIMARY KEY CLUSTERED (MaHV),
    CONSTRAINT UQ_HOI_VIEN_CCCD UNIQUE (CCCD),
    CONSTRAINT UQ_HOI_VIEN_SDT UNIQUE (SDT),
    CONSTRAINT CK_HOI_VIEN_HoSo CHECK (LEN(HoTen) > 0 AND LEN(CCCD) > 0 AND LEN(SDT) > 0),
    CONSTRAINT CK_HOI_VIEN_Ngay CHECK (NgaySinh IS NULL OR NgaySinh <= NgayDangKy),
    CONSTRAINT CK_HOI_VIEN_TrangThai CHECK (TrangThai IN (N'Hoạt động', N'Tạm khóa', N'Ngừng hoạt động')),
    CONSTRAINT CK_HOI_VIEN_Diem CHECK (DiemLoyalty >= 0)
);
GO

CREATE TABLE dbo.CHI_NHANH (
    MaCN         VARCHAR(20)   NOT NULL,
    TenCN        NVARCHAR(150) NOT NULL,
    DiaChi       NVARCHAR(255) NOT NULL,
    SDT          VARCHAR(15)   NOT NULL,
    GioMoCua     TIME(0)       NOT NULL,
    GioDongCua   TIME(0)       NOT NULL,
    SucChuaToiDa INT           NOT NULL,
    TrangThai    NVARCHAR(30)  NOT NULL CONSTRAINT DF_CHI_NHANH_TrangThai DEFAULT (N'Hoạt động'),
    CONSTRAINT PK_CHI_NHANH PRIMARY KEY CLUSTERED (MaCN),
    CONSTRAINT CK_CHI_NHANH_LienHe CHECK (LEN(TenCN) > 0 AND LEN(DiaChi) > 0 AND LEN(SDT) > 0),
    CONSTRAINT CK_CHI_NHANH_Gio CHECK (GioMoCua < GioDongCua),
    CONSTRAINT CK_CHI_NHANH_SucChua CHECK (SucChuaToiDa > 0),
    CONSTRAINT CK_CHI_NHANH_TrangThai CHECK (TrangThai IN (N'Hoạt động', N'Tạm ngưng', N'Ngừng hoạt động'))
);
GO

-- NSBR02, NSBR09. NULL ở DenLuc nghĩa là chưa xác định ngày ngừng cung cấp.
CREATE TABLE dbo.DICH_VU_CHI_NHANH (
    MaCungCap VARCHAR(20)  NOT NULL,
    MaCN      VARCHAR(20)  NOT NULL,
    MaLoaiDV  VARCHAR(20)  NOT NULL,
    TuLuc     DATETIME2(0) NOT NULL,
    DenLuc    DATETIME2(0) NULL,
    CONSTRAINT PK_DICH_VU_CHI_NHANH PRIMARY KEY CLUSTERED (MaCungCap),
    CONSTRAINT UQ_DVCN_CN_Loai_Tu UNIQUE (MaCN, MaLoaiDV, TuLuc),
    CONSTRAINT CK_DVCN_Khoang CHECK (DenLuc IS NULL OR TuLuc < DenLuc)
);
GO

-- Chức vụ tại một thời điểm luôn lấy từ LICH_SU_CONG_TAC, kể cả khi đã điều chuyển.
CREATE TABLE dbo.NHAN_VIEN (
    MaNV             VARCHAR(20)   NOT NULL,
    HoTen            NVARCHAR(100) NOT NULL,
    SDT              VARCHAR(15)   NOT NULL,
    ChucVu           NVARCHAR(40)  NOT NULL,
    ThoiDiemVaoLam   DATETIME2(0)  NOT NULL,
    ThoiDiemNghiViec DATETIME2(0)  NULL,
    CONSTRAINT PK_NHAN_VIEN PRIMARY KEY CLUSTERED (MaNV),
    CONSTRAINT CK_NHAN_VIEN_HoSo CHECK (LEN(HoTen) > 0 AND LEN(SDT) > 0),
    CONSTRAINT CK_NHAN_VIEN_ChucVu CHECK (ChucVu IN (N'HLV', N'Lễ tân', N'Quản lý chi nhánh', N'Nhân viên bán hàng')),
    CONSTRAINT CK_NHAN_VIEN_ThoiDiem CHECK (ThoiDiemNghiViec IS NULL OR ThoiDiemNghiViec > ThoiDiemVaoLam)
);
GO

CREATE TABLE dbo.LICH_SU_CONG_TAC (
    MaCongTac VARCHAR(20)   NOT NULL,
    MaNV      VARCHAR(20)   NOT NULL,
    MaCN      VARCHAR(20)   NOT NULL,
    ChucVu    NVARCHAR(40)  NOT NULL,
    TuLuc     DATETIME2(0)  NOT NULL,
    DenLuc    DATETIME2(0)  NULL,
    LyDo      NVARCHAR(255) NULL,
    CONSTRAINT PK_LICH_SU_CONG_TAC PRIMARY KEY CLUSTERED (MaCongTac),
    CONSTRAINT UQ_LSCT_NV_Tu UNIQUE (MaNV, TuLuc),
    CONSTRAINT CK_LSCT_Khoang CHECK (DenLuc IS NULL OR TuLuc < DenLuc),
    CONSTRAINT CK_LSCT_ChucVu CHECK (ChucVu IN (N'HLV', N'Lễ tân', N'Quản lý chi nhánh', N'Nhân viên bán hàng'))
);
GO

CREATE TABLE dbo.LICH_SU_LUONG (
    MaLuong         VARCHAR(20)   NOT NULL,
    MaNV            VARCHAR(20)   NOT NULL,
    TuLuc           DATETIME2(0)  NOT NULL,
    DenLuc          DATETIME2(0)  NULL,
    LuongCoBan      DECIMAL(18,2) NOT NULL,
    DonGiaHoaHongPT DECIMAL(18,2) NOT NULL CONSTRAINT DF_LSL_HoaHong DEFAULT (0),
    CONSTRAINT PK_LICH_SU_LUONG PRIMARY KEY CLUSTERED (MaLuong),
    CONSTRAINT UQ_LSL_NV_Tu UNIQUE (MaNV, TuLuc),
    CONSTRAINT CK_LSL_Khoang CHECK (DenLuc IS NULL OR TuLuc < DenLuc),
    CONSTRAINT CK_LSL_SoTien CHECK (LuongCoBan >= 0 AND DonGiaHoaHongPT >= 0)
);
GO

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
-- [SLICE 4 - HOA_DON, CT_HOA_DON]
-- ----------------------------------------------------------------------------
-- Hoa don luu tong tien truoc giam gia; tong chi tiet phai duoc dong bo
-- voi TongTien trong cung giao dich nghiep vu.
CREATE TABLE dbo.HOA_DON (
    MaHD                VARCHAR(20)     NOT NULL,
    MaHV                VARCHAR(20)     NOT NULL,
    MaNVLap             VARCHAR(20)     NOT NULL,
    MaCN                VARCHAR(20)     NOT NULL,
    MaCongTacLap        VARCHAR(20)     NOT NULL,
    NgayLap             DATETIME2(0)    NOT NULL CONSTRAINT DF_HOA_DON_NgayLap DEFAULT (SYSDATETIME()),
    TongTien            DECIMAL(18, 2)  NOT NULL CONSTRAINT DF_HOA_DON_TongTien DEFAULT (0),
    GiamGia             DECIMAL(18, 2)  NOT NULL CONSTRAINT DF_HOA_DON_GiamGia DEFAULT (0),
    HinhThucThanhToan   NVARCHAR(20)    NOT NULL,
    TrangThai           NVARCHAR(20)    NOT NULL CONSTRAINT DF_HOA_DON_TrangThai DEFAULT (N'Chờ thanh toán'),
    CONSTRAINT PK_HOA_DON PRIMARY KEY CLUSTERED (MaHD),
    CONSTRAINT CK_HOA_DON_TongTien CHECK (TongTien >= 0),
    CONSTRAINT CK_HOA_DON_GiamGia CHECK (GiamGia >= 0 AND GiamGia <= TongTien),
    CONSTRAINT CK_HOA_DON_HinhThucThanhToan CHECK (HinhThucThanhToan IN (N'Tiền mặt', N'VNPay', N'Thẻ')),
    CONSTRAINT CK_HOA_DON_TrangThai CHECK (TrangThai IN (N'Chờ thanh toán', N'Đã thanh toán', N'Đã hủy', N'Đã hoàn tiền'))
);
GO

-- ThanhTien duoc tinh tu SoLuong va DonGiaBan khi truy van, tranh luu trung du lieu.
CREATE TABLE dbo.CT_HOA_DON (
    MaHD        VARCHAR(20)     NOT NULL,
    MaCTHD      INT             NOT NULL,
    MaGoi       VARCHAR(20)     NULL,
    MaSP        VARCHAR(20)     NULL,
    SoLuong     INT             NOT NULL,
    DonGiaBan   DECIMAL(18, 2)  NOT NULL,
    CONSTRAINT PK_CT_HOA_DON PRIMARY KEY CLUSTERED (MaHD, MaCTHD),
    CONSTRAINT CK_CT_HOA_DON_DoiTuong CHECK ((MaGoi IS NOT NULL AND MaSP IS NULL) OR (MaGoi IS NULL AND MaSP IS NOT NULL)),
    CONSTRAINT CK_CT_HOA_DON_SoLuong CHECK (SoLuong > 0),
    CONSTRAINT CK_CT_HOA_DON_DonGiaBan CHECK (DonGiaBan >= 0)
);
GO

-- ----------------------------------------------------------------------------
-- [SLICE 2 - TUAN: DICH VU, SAN PHAM, TON KHO & DAT LICH PT] (TUAN-01)
-- Luoc do BCNF Giai doan 1 (khong luu ThanhTien, khong luu MaHV/Snapshot/DanhGia
-- trong LICH_HEN_PT)
-- ----------------------------------------------------------------------------

-- 1. LOAI_DICH_VU (BCNF)
CREATE TABLE dbo.LOAI_DICH_VU (
    MaLoaiDV    VARCHAR(20)     NOT NULL,
    TenLoaiDV   NVARCHAR(100)   NOT NULL,
    CONSTRAINT PK_LOAI_DICH_VU PRIMARY KEY CLUSTERED (MaLoaiDV),
    CONSTRAINT UQ_LOAI_DICH_VU_Ten UNIQUE (TenLoaiDV)
);
GO

-- 2. GOI_DICH_VU (BCNF) - DV-01, DV-02, DV-05
CREATE TABLE dbo.GOI_DICH_VU (
    MaGoi       VARCHAR(20)     NOT NULL,
    TenGoi      NVARCHAR(150)   NOT NULL,
    MaLoaiDV    VARCHAR(20)     NOT NULL,
    ThoiHan     INT             NULL,       -- So ngay hieu luc
    SoBuoiPT    INT             NULL,       -- > 0 doi voi goi PT 1-1
    Gia         DECIMAL(18, 2)  NOT NULL,
    CONSTRAINT PK_GOI_DICH_VU PRIMARY KEY CLUSTERED (MaGoi),
    CONSTRAINT CK_GOI_DICH_VU_ThoiHan  CHECK (ThoiHan IS NULL OR ThoiHan > 0),
    CONSTRAINT CK_GOI_DICH_VU_SoBuoiPT CHECK (SoBuoiPT IS NULL OR SoBuoiPT >= 0),
    CONSTRAINT CK_GOI_DICH_VU_Gia      CHECK (Gia >= 0)
);
GO

-- 3. LOAI_SAN_PHAM (BCNF)
CREATE TABLE dbo.LOAI_SAN_PHAM (
    MaLoaiSP    VARCHAR(20)     NOT NULL,
    TenLoaiSP   NVARCHAR(100)   NOT NULL,
    CONSTRAINT PK_LOAI_SAN_PHAM PRIMARY KEY CLUSTERED (MaLoaiSP),
    CONSTRAINT UQ_LOAI_SAN_PHAM_Ten UNIQUE (TenLoaiSP)
);
GO

-- 4. SAN_PHAM_BAN_LE (BCNF) - DV-01, DV-05
CREATE TABLE dbo.SAN_PHAM_BAN_LE (
    MaSP                VARCHAR(20)     NOT NULL,
    TenSP               NVARCHAR(150)   NOT NULL,
    MaLoaiSP            VARCHAR(20)     NOT NULL,
    DonViTinh           NVARCHAR(30)    NULL,
    NguongTonToiThieu   INT             NOT NULL CONSTRAINT DF_SP_NguongTon DEFAULT (10),
    GiaBan              DECIMAL(18, 2)  NOT NULL,
    CONSTRAINT PK_SAN_PHAM_BAN_LE PRIMARY KEY CLUSTERED (MaSP),
    CONSTRAINT CK_SAN_PHAM_NguongTon CHECK (NguongTonToiThieu >= 0),
    CONSTRAINT CK_SAN_PHAM_GiaBan    CHECK (GiaBan >= 0)
);
GO

-- 5. TON_KHO (BCNF) - DV-03, DV-04
CREATE TABLE dbo.TON_KHO (
    MaCN        VARCHAR(20)     NOT NULL,
    MaSP        VARCHAR(20)     NOT NULL,
    SoLuong     INT             NOT NULL CONSTRAINT DF_TON_KHO_SoLuong DEFAULT (0),
    TrangThai   NVARCHAR(30)    NOT NULL CONSTRAINT DF_TON_KHO_TrangThai DEFAULT (N'Đang bán'),
    CONSTRAINT PK_TON_KHO PRIMARY KEY CLUSTERED (MaCN, MaSP),
    CONSTRAINT CK_TON_KHO_SoLuong   CHECK (SoLuong >= 0),
    CONSTRAINT CK_TON_KHO_TrangThai CHECK (TrangThai IN (N'Đang bán', N'Ngừng bán', N'Hết hàng'))
);
GO

-- 6. DON_NHAP_HANG (BCNF Giai doan 1 v1.2 - KHONG luu ThanhTien) - DV-06, DV-07
CREATE TABLE dbo.DON_NHAP_HANG (
    MaDonNhap   VARCHAR(20)     NOT NULL,
    MaCN        VARCHAR(20)     NOT NULL,
    MaSP        VARCHAR(20)     NOT NULL,
    SoLuong     INT             NOT NULL,
    DonGia      DECIMAL(18, 2)  NOT NULL,
    NgayNhap    DATETIME2(0)    NOT NULL CONSTRAINT DF_DON_NHAP_HANG_NgayNhap DEFAULT (SYSDATETIME()),
    MaNVNhap    VARCHAR(20)     NOT NULL,
    CONSTRAINT PK_DON_NHAP_HANG PRIMARY KEY CLUSTERED (MaDonNhap),
    CONSTRAINT CK_DON_NHAP_HANG_SoLuong CHECK (SoLuong > 0),
    CONSTRAINT CK_DON_NHAP_HANG_DonGia  CHECK (DonGia >= 0)
);
GO

-- 7. LICH_SU_TON_KHO (BCNF Giai doan 1 v1.2 - The kho Cardex 10 cot)
CREATE TABLE dbo.LICH_SU_TON_KHO (
    MaLSTK              BIGINT IDENTITY(1, 1) NOT NULL,
    MaCN                VARCHAR(20)           NOT NULL,
    MaSP                VARCHAR(20)           NOT NULL,
    ThoiDiem            DATETIME2(0)          NOT NULL CONSTRAINT DF_LSTK_ThoiDiem DEFAULT (SYSDATETIME()),
    LoaiBienDong        NVARCHAR(20)          NOT NULL,
    SoLuongThayDoi      INT                   NOT NULL,
    SoLuongSauBienDong  INT                   NOT NULL,
    MaChungTu           VARCHAR(30)           NULL,
    MaNVThucHien        VARCHAR(20)           NULL,
    LyDo                NVARCHAR(255)         NULL,
    CONSTRAINT PK_LICH_SU_TON_KHO PRIMARY KEY CLUSTERED (MaLSTK),
    CONSTRAINT CK_LSTK_LoaiBienDong       CHECK (LoaiBienDong IN (N'Nhập kho', N'Xuất bán', N'Hoàn trả', N'Điều chỉnh')),
    CONSTRAINT CK_LSTK_SoLuongThayDoi     CHECK (SoLuongThayDoi <> 0),
    CONSTRAINT CK_LSTK_SoLuongSauBienDong CHECK (SoLuongSauBienDong >= 0)
);
GO

-- 8. LICH_HEN_PT (BCNF Giai doan 1 v1.2 - KHONG luu MaHV, KHONG Snapshot VD5; co DiemDanhGia/NhanXetHV RB26a)
-- RB11, RB17, RB26a
CREATE TABLE dbo.LICH_HEN_PT (
    MaLich      BIGINT IDENTITY(1, 1) NOT NULL,
    MaHLV       VARCHAR(20)           NOT NULL,
    MaCN        VARCHAR(20)           NOT NULL,
    MaDK        VARCHAR(20)           NOT NULL,
    BatDau      DATETIME2(0)          NOT NULL,
    KetThuc     DATETIME2(0)          NOT NULL,
    TrangThai   NVARCHAR(20)          NOT NULL CONSTRAINT DF_LICH_HEN_PT_TrangThai DEFAULT (N'Đã đặt'),
    DiemDanhGia TINYINT               NULL,
    NhanXetHV   NVARCHAR(255)         NULL,
    CONSTRAINT PK_LICH_HEN_PT PRIMARY KEY CLUSTERED (MaLich),
    CONSTRAINT CK_LICH_HEN_PT_ThoiGian  CHECK (BatDau < KetThuc),
    CONSTRAINT CK_LICH_HEN_PT_TrangThai CHECK (TrangThai IN (N'Đã đặt', N'Đã hoàn thành', N'Hủy')),
    CONSTRAINT CK_LICH_HEN_PT_DanhGia_HopLe CHECK (
        (DiemDanhGia IS NULL OR DiemDanhGia BETWEEN 1 AND 5)
        AND (TrangThai = N'Đã hoàn thành' OR (DiemDanhGia IS NULL AND NhanXetHV IS NULL))
    )
);
GO

-- ============================================================================
-- PHAN B: KHOA NGOAI (FOREIGN KEYS) - CHAY SAU KHI TAT CA BANG DA DUOC TAO
-- ============================================================================

-- ----------------------------------------------------------------------------
-- [SLICE 3 - HIEU: FOREIGN KEYS] NSBR12. Không xóa dây chuyền dữ liệu lịch sử.
ALTER TABLE dbo.HOI_VIEN ADD CONSTRAINT FK_HOI_VIEN_HANG
    FOREIGN KEY (MaHang) REFERENCES dbo.HANG_HOI_VIEN (MaHang) ON DELETE NO ACTION;
ALTER TABLE dbo.DICH_VU_CHI_NHANH ADD CONSTRAINT FK_DVCN_CN
    FOREIGN KEY (MaCN) REFERENCES dbo.CHI_NHANH (MaCN) ON DELETE NO ACTION;
ALTER TABLE dbo.DICH_VU_CHI_NHANH ADD CONSTRAINT FK_DVCN_LOAI
    FOREIGN KEY (MaLoaiDV) REFERENCES dbo.LOAI_DICH_VU (MaLoaiDV) ON DELETE NO ACTION;
ALTER TABLE dbo.LICH_SU_CONG_TAC ADD CONSTRAINT FK_LSCT_NV
    FOREIGN KEY (MaNV) REFERENCES dbo.NHAN_VIEN (MaNV) ON DELETE NO ACTION;
ALTER TABLE dbo.LICH_SU_CONG_TAC ADD CONSTRAINT FK_LSCT_CN
    FOREIGN KEY (MaCN) REFERENCES dbo.CHI_NHANH (MaCN) ON DELETE NO ACTION;
ALTER TABLE dbo.LICH_SU_LUONG ADD CONSTRAINT FK_LSL_NV
    FOREIGN KEY (MaNV) REFERENCES dbo.NHAN_VIEN (MaNV) ON DELETE NO ACTION;
GO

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

-- ----------------------------------------------------------------------------
-- [SLICE 4 - HOA_DON: FOREIGN KEYS]
-- ----------------------------------------------------------------------------
-- Khóa đích của hóa đơn xác định đúng nhân viên và chi nhánh của lần công tác.
ALTER TABLE dbo.LICH_SU_CONG_TAC
    ADD CONSTRAINT UQ_LSCT_CongTac_NV_CN UNIQUE (MaCongTac, MaNV, MaCN);

ALTER TABLE dbo.HOA_DON
    ADD CONSTRAINT FK_HOA_DON_CONG_TAC_LAP
    FOREIGN KEY (MaCongTacLap, MaNVLap, MaCN)
    REFERENCES dbo.LICH_SU_CONG_TAC (MaCongTac, MaNV, MaCN);

ALTER TABLE dbo.CT_HOA_DON
    ADD CONSTRAINT FK_CT_HOA_DON_HOA_DON
    FOREIGN KEY (MaHD) REFERENCES dbo.HOA_DON (MaHD);

ALTER TABLE dbo.CT_HOA_DON
    ADD CONSTRAINT FK_CT_HOA_DON_GOI_DICH_VU
    FOREIGN KEY (MaGoi) REFERENCES dbo.GOI_DICH_VU (MaGoi);

ALTER TABLE dbo.CT_HOA_DON
    ADD CONSTRAINT FK_CT_HOA_DON_SAN_PHAM
    FOREIGN KEY (MaSP) REFERENCES dbo.SAN_PHAM_BAN_LE (MaSP);

IF OBJECT_ID(N'dbo.HOI_VIEN', N'U') IS NOT NULL
BEGIN
    ALTER TABLE dbo.HOA_DON
        ADD CONSTRAINT FK_HOA_DON_HOI_VIEN
        FOREIGN KEY (MaHV) REFERENCES dbo.HOI_VIEN (MaHV);
END;

IF OBJECT_ID(N'dbo.NHAN_VIEN', N'U') IS NOT NULL
BEGIN
    ALTER TABLE dbo.HOA_DON
        ADD CONSTRAINT FK_HOA_DON_NHAN_VIEN
        FOREIGN KEY (MaNVLap) REFERENCES dbo.NHAN_VIEN (MaNV);
END;

IF OBJECT_ID(N'dbo.CHI_NHANH', N'U') IS NOT NULL
BEGIN
    ALTER TABLE dbo.HOA_DON
        ADD CONSTRAINT FK_HOA_DON_CHI_NHANH
        FOREIGN KEY (MaCN) REFERENCES dbo.CHI_NHANH (MaCN);
END;

GO

-- ----------------------------------------------------------------------------
-- [SLICE 2 - TUAN: FOREIGN KEYS]
-- ----------------------------------------------------------------------------
ALTER TABLE dbo.GOI_DICH_VU
    ADD CONSTRAINT FK_GOI_DICH_VU_LOAI_DICH_VU
    FOREIGN KEY (MaLoaiDV) REFERENCES dbo.LOAI_DICH_VU (MaLoaiDV);

ALTER TABLE dbo.SAN_PHAM_BAN_LE
    ADD CONSTRAINT FK_SAN_PHAM_LOAI_SAN_PHAM
    FOREIGN KEY (MaLoaiSP) REFERENCES dbo.LOAI_SAN_PHAM (MaLoaiSP);

ALTER TABLE dbo.TON_KHO
    ADD CONSTRAINT FK_TON_KHO_SAN_PHAM
    FOREIGN KEY (MaSP) REFERENCES dbo.SAN_PHAM_BAN_LE (MaSP);

-- DV-07: Don nhap hang & The kho phai thuoc cap (MaCN, MaSP) dang quan ly tai TON_KHO
ALTER TABLE dbo.DON_NHAP_HANG
    ADD CONSTRAINT FK_DON_NHAP_HANG_TON_KHO
    FOREIGN KEY (MaCN, MaSP) REFERENCES dbo.TON_KHO (MaCN, MaSP);

ALTER TABLE dbo.LICH_SU_TON_KHO
    ADD CONSTRAINT FK_LICH_SU_TON_KHO_TON_KHO
    FOREIGN KEY (MaCN, MaSP) REFERENCES dbo.TON_KHO (MaCN, MaSP);

-- Cross-slice FKs (se chay thanh cong khi Slice 1 & Slice 3 da duoc bo sung o Phan A):
IF OBJECT_ID(N'dbo.CHI_NHANH', N'U') IS NOT NULL
BEGIN
    ALTER TABLE dbo.TON_KHO
        ADD CONSTRAINT FK_TON_KHO_CHI_NHANH
        FOREIGN KEY (MaCN) REFERENCES dbo.CHI_NHANH (MaCN);

    ALTER TABLE dbo.LICH_HEN_PT
        ADD CONSTRAINT FK_LICH_HEN_PT_CHI_NHANH
        FOREIGN KEY (MaCN) REFERENCES dbo.CHI_NHANH (MaCN);
END;

IF OBJECT_ID(N'dbo.NHAN_VIEN', N'U') IS NOT NULL
BEGIN
    ALTER TABLE dbo.DON_NHAP_HANG
        ADD CONSTRAINT FK_DON_NHAP_HANG_NHAN_VIEN
        FOREIGN KEY (MaNVNhap) REFERENCES dbo.NHAN_VIEN (MaNV);

    ALTER TABLE dbo.LICH_SU_TON_KHO
        ADD CONSTRAINT FK_LICH_SU_TON_KHO_NHAN_VIEN
        FOREIGN KEY (MaNVThucHien) REFERENCES dbo.NHAN_VIEN (MaNV);

    ALTER TABLE dbo.LICH_HEN_PT
        ADD CONSTRAINT FK_LICH_HEN_PT_NHAN_VIEN
        FOREIGN KEY (MaHLV) REFERENCES dbo.NHAN_VIEN (MaNV);
END;

IF OBJECT_ID(N'dbo.DANG_KY_GOI', N'U') IS NOT NULL
BEGIN
    ALTER TABLE dbo.LICH_HEN_PT
        ADD CONSTRAINT FK_LICH_HEN_PT_DANG_KY_GOI
        FOREIGN KEY (MaDK) REFERENCES dbo.DANG_KY_GOI (MaDK);
END;
GO
