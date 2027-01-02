-- HIEU-03. Tùy chọn khi máy chưa có bản tích hợp. Chỉ dùng cho 2 ca thử nhỏ.
-- Tạo trước CSDL trống FitLifeHub_Hieu03_Lab trong SSMS, sau đó CHỌN nó và chạy toàn file.
-- Lấy các bảng, khóa và trigger liên quan từ bản tích hợp bb10f565. Không tạo lịch Agent.
-- Dùng từng batch sp_executesql để tạo trigger ngay trong transaction có kiểm tra CSDL đích.
SET XACT_ABORT ON;
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
IF DB_NAME()<>N'FitLifeHub_Hieu03_Lab' OR @@TRANCOUNT<>0
    THROW 51900,N'Chọn đúng CSDL trống FitLifeHub_Hieu03_Lab và mở cửa sổ mới.',1;
IF EXISTS(SELECT 1 FROM sys.objects WHERE is_ms_shipped=0 AND type IN ('U','P','V','TR'))
    THROW 51901,N'CSDL đã có đối tượng. Nếu đã tạo lab, chuyển sang 00_KiemTra.sql.',1;
BEGIN TRY
    BEGIN TRANSACTION;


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
    ChiTieu12ThangHienTai DECIMAL(18,2) NOT NULL CONSTRAINT DF_HOI_VIEN_ChiTieu DEFAULT (0)
        CONSTRAINT CK_HOI_VIEN_ChiTieu CHECK (ChiTieu12ThangHienTai >= 0),
    MaHang        VARCHAR(20)   NOT NULL CONSTRAINT DF_HOI_VIEN_MaHang DEFAULT ('SILVER'),
    CONSTRAINT PK_HOI_VIEN PRIMARY KEY CLUSTERED (MaHV),
    CONSTRAINT UQ_HOI_VIEN_CCCD UNIQUE (CCCD),
    CONSTRAINT UQ_HOI_VIEN_SDT UNIQUE (SDT),
    CONSTRAINT CK_HOI_VIEN_HoSo CHECK (LEN(HoTen) > 0 AND LEN(CCCD) > 0 AND LEN(SDT) > 0),
    CONSTRAINT CK_HOI_VIEN_Ngay CHECK (NgaySinh IS NULL OR NgaySinh <= NgayDangKy),
    CONSTRAINT CK_HOI_VIEN_TrangThai CHECK (TrangThai IN (N'Hoạt động', N'Tạm khóa', N'Ngừng hoạt động')),
    CONSTRAINT CK_HOI_VIEN_Diem CHECK (DiemLoyalty >= 0)
);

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

CREATE TABLE dbo.LICH_SU_CONG_TAC (
    MaCongTac VARCHAR(20)   NOT NULL,
    MaNV      VARCHAR(20)   NOT NULL,
    MaCN      VARCHAR(20)   NOT NULL,
    ChucVu    NVARCHAR(40)  NOT NULL,
    TuLuc     DATETIME2(0)  NOT NULL,
    DenLuc    DATETIME2(0)  NULL,
    LyDo      NVARCHAR(255) NULL,
    CONSTRAINT PK_LICH_SU_CONG_TAC PRIMARY KEY CLUSTERED (MaCongTac),
    -- Khóa đích cho (MaCongTacSnapshot, MaCN) của LICH_HEN_PT.
    CONSTRAINT UQ_LSCT_CongTac_CN UNIQUE (MaCongTac, MaCN),
    CONSTRAINT UQ_LSCT_NV_Tu UNIQUE (MaNV, TuLuc),
    CONSTRAINT CK_LSCT_Khoang CHECK (DenLuc IS NULL OR TuLuc < DenLuc),
    CONSTRAINT CK_LSCT_ChucVu CHECK (ChucVu IN (N'HLV', N'Lễ tân', N'Quản lý chi nhánh', N'Nhân viên bán hàng'))
);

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

CREATE TABLE dbo.HOA_DON (
    MaHD                VARCHAR(20)     NOT NULL,
    MaHV                VARCHAR(20)     NOT NULL,
    MaNVLap             VARCHAR(20)     NOT NULL,
    MaCN                VARCHAR(20)     NOT NULL,
    MaCongTacLap        VARCHAR(20)     NOT NULL,
    NgayLap             DATETIME2(0)    NOT NULL CONSTRAINT DF_HOA_DON_NgayLap DEFAULT (SYSDATETIME()),
    TongTien            DECIMAL(18, 2)  NOT NULL CONSTRAINT DF_HOA_DON_TongTien DEFAULT (0),
    GiamGia             DECIMAL(18, 2)  NOT NULL CONSTRAINT DF_HOA_DON_GiamGia DEFAULT (0),
    SoTienThucTra       AS (TongTien - GiamGia) PERSISTED,
    HinhThucThanhToan   NVARCHAR(20)    NOT NULL,
    TrangThai           NVARCHAR(20)    NOT NULL CONSTRAINT DF_HOA_DON_TrangThai DEFAULT (N'Chờ thanh toán'),
    CONSTRAINT PK_HOA_DON PRIMARY KEY NONCLUSTERED (MaHD),
    CONSTRAINT CK_HOA_DON_TongTien CHECK (TongTien >= 0),
    CONSTRAINT CK_HOA_DON_GiamGia CHECK (GiamGia >= 0 AND GiamGia <= TongTien),
    CONSTRAINT CK_HOA_DON_HinhThucThanhToan CHECK (HinhThucThanhToan IN (N'Tiền mặt', N'VNPay', N'Thẻ')),
    CONSTRAINT CK_HOA_DON_TrangThai CHECK (TrangThai IN (N'Chờ thanh toán', N'Đã thanh toán', N'Đã hủy', N'Đã hoàn tiền'))
);

CREATE TABLE dbo.CT_HOA_DON (
    MaHD        VARCHAR(20)     NOT NULL,
    MaCTHD      INT             NOT NULL,
    MaGoi       VARCHAR(20)     NULL,
    MaSP        VARCHAR(20)     NULL,
    SoLuong     INT             NOT NULL,
    DonGiaBan   DECIMAL(18, 2)  NOT NULL,
    ThanhTien   AS (CAST(SoLuong AS DECIMAL(18, 2)) * DonGiaBan) PERSISTED,
    CONSTRAINT PK_CT_HOA_DON PRIMARY KEY CLUSTERED (MaHD, MaCTHD),
    CONSTRAINT CK_CT_HOA_DON_DoiTuong CHECK ((MaGoi IS NOT NULL AND MaSP IS NULL) OR (MaGoi IS NULL AND MaSP IS NOT NULL)),
    CONSTRAINT CK_CT_HOA_DON_SoLuong CHECK (SoLuong > 0),
    CONSTRAINT CK_CT_HOA_DON_DonGiaBan CHECK (DonGiaBan >= 0)
);

CREATE TABLE dbo.LICH_SU_DIEM_HANG (
    MaSuKien       BIGINT IDENTITY(1,1) NOT NULL,
    MaHV           VARCHAR(20)          NOT NULL,
    MaHD           VARCHAR(20)          NOT NULL,
    LoaiSuKien     VARCHAR(20)          NOT NULL,
    DiemThayDoi    INT                  NOT NULL,
    TienThayDoi    DECIMAL(18,2)        NOT NULL,
    ThoiDiem       DATETIME2(0)         NOT NULL CONSTRAINT DF_LSDH_ThoiDiem DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_LICH_SU_DIEM_HANG PRIMARY KEY CLUSTERED (MaSuKien),
    CONSTRAINT UQ_LSDH_HoaDon_Loai UNIQUE (MaHD, LoaiSuKien),
    CONSTRAINT CK_LSDH_Loai CHECK (LoaiSuKien IN ('PAYMENT', 'REFUND')),
    CONSTRAINT CK_LSDH_Tien CHECK (TienThayDoi >= 0)
);

CREATE TABLE dbo.CHI_TIEU_THANG_HOI_VIEN (
    MaHV            VARCHAR(20)     NOT NULL,
    NamThang        CHAR(6)         NOT NULL, -- YYYYMM
    TongChiTieuThang DECIMAL(18, 2) NOT NULL CONSTRAINT DF_CTHV_TongChiTieu DEFAULT (0),
    SoHoaDonHopLe   INT             NOT NULL CONSTRAINT DF_CTHV_SoHoaDon DEFAULT (0),
    CONSTRAINT PK_CHI_TIEU_THANG_HOI_VIEN PRIMARY KEY CLUSTERED (MaHV, NamThang),
    CONSTRAINT CK_CTHV_NamThang CHECK (NamThang NOT LIKE '%[^0-9]%' AND RIGHT(NamThang, 2) BETWEEN '01' AND '12'),
    CONSTRAINT CK_CTHV_TongChiTieu CHECK (TongChiTieuThang >= 0),
    CONSTRAINT CK_CTHV_SoHoaDon CHECK (SoHoaDonHopLe >= 0)
);

CREATE TABLE dbo.THONG_KE_DOANH_THU_NGAY (
    Ngay                    DATE            NOT NULL,
    MaCN                    VARCHAR(20)     NOT NULL,
    SoHoaDonThanhToan       INT             NOT NULL CONSTRAINT DF_TKDT_SoHoaDon DEFAULT (0),
    TongTienHang            DECIMAL(18, 2)  NOT NULL CONSTRAINT DF_TKDT_TongTienHang DEFAULT (0),
    TongGiamGia             DECIMAL(18, 2)  NOT NULL CONSTRAINT DF_TKDT_TongGiamGia DEFAULT (0),
    DoanhThuThucTra         AS (TongTienHang - TongGiamGia) PERSISTED,
    CONSTRAINT PK_THONG_KE_DOANH_THU_NGAY PRIMARY KEY CLUSTERED (Ngay, MaCN),
    CONSTRAINT CK_TKDT_SoHoaDon CHECK (SoHoaDonThanhToan >= 0),
    CONSTRAINT CK_TKDT_TongTienHang CHECK (TongTienHang >= 0),
    CONSTRAINT CK_TKDT_TongGiamGia CHECK (TongGiamGia >= 0 AND TongGiamGia <= TongTienHang)
);

CREATE TABLE dbo.LOAI_DICH_VU (
    MaLoaiDV    VARCHAR(20)     NOT NULL,
    TenLoaiDV   NVARCHAR(100)   NOT NULL,
    CONSTRAINT PK_LOAI_DICH_VU PRIMARY KEY CLUSTERED (MaLoaiDV),
    CONSTRAINT UQ_LOAI_DICH_VU_Ten UNIQUE (TenLoaiDV)
);

CREATE TABLE dbo.GOI_DICH_VU (
    MaGoi       VARCHAR(20)     NOT NULL,
    TenGoi      NVARCHAR(150)   NOT NULL,
    MaLoaiDV    VARCHAR(20)     NOT NULL,
    ThoiHan     INT             NULL,       -- So ngay hieu luc
    SoBuoiPT    INT             NULL,       -- > 0 voi goi PT 1-1
    Gia         DECIMAL(18, 2)  NOT NULL,
    TrangThai   NVARCHAR(20)    NOT NULL CONSTRAINT DF_GOI_DICH_VU_TrangThai DEFAULT (N'Đang bán'),
    CONSTRAINT PK_GOI_DICH_VU PRIMARY KEY CLUSTERED (MaGoi),
    CONSTRAINT UQ_GOI_DICH_VU_Goi_Loai UNIQUE (MaGoi, MaLoaiDV),
    CONSTRAINT CK_GOI_DICH_VU_ThoiHan   CHECK (ThoiHan IS NULL OR ThoiHan > 0),
    CONSTRAINT CK_GOI_DICH_VU_SoBuoiPT  CHECK (SoBuoiPT IS NULL OR SoBuoiPT >= 0),
    CONSTRAINT CK_GOI_DICH_VU_Gia       CHECK (Gia >= 0),
    CONSTRAINT CK_GOI_DICH_VU_TrangThai CHECK (TrangThai IN (N'Đang bán', N'Ngừng bán'))
);

CREATE TABLE dbo.LOAI_SAN_PHAM (
    MaLoaiSP    VARCHAR(20)     NOT NULL,
    TenLoaiSP   NVARCHAR(100)   NOT NULL,
    CONSTRAINT PK_LOAI_SAN_PHAM PRIMARY KEY CLUSTERED (MaLoaiSP),
    CONSTRAINT UQ_LOAI_SAN_PHAM_Ten UNIQUE (TenLoaiSP)
);

CREATE TABLE dbo.SAN_PHAM_BAN_LE (
    MaSP                VARCHAR(20)     NOT NULL,
    TenSP               NVARCHAR(150)   NOT NULL,
    MaLoaiSP            VARCHAR(20)     NOT NULL,
    DonViTinh           NVARCHAR(30)    NULL,
    NguongTonToiThieu   INT             NOT NULL CONSTRAINT DF_SP_NguongTon DEFAULT (10),
    GiaBan              DECIMAL(18, 2)  NOT NULL,
    TrangThai           NVARCHAR(20)    NOT NULL CONSTRAINT DF_SP_TrangThai DEFAULT (N'Đang bán'),
    CONSTRAINT PK_SAN_PHAM_BAN_LE PRIMARY KEY CLUSTERED (MaSP),
    CONSTRAINT CK_SAN_PHAM_NguongTon CHECK (NguongTonToiThieu >= 0),
    CONSTRAINT CK_SAN_PHAM_GiaBan    CHECK (GiaBan >= 0),
    CONSTRAINT CK_SAN_PHAM_TrangThai CHECK (TrangThai IN (N'Đang bán', N'Ngừng bán'))
);

CREATE TABLE dbo.LICH_HEN_PT (
    MaLich                  BIGINT IDENTITY(1, 1) NOT NULL,
    MaHV                    VARCHAR(20)           NOT NULL,   -- Phi chuan hoa 1-n (Composite FK voi MaDK)
    MaHLV                   VARCHAR(20)           NOT NULL,
    MaCN                    VARCHAR(20)           NOT NULL,
    MaDK                    VARCHAR(20)           NOT NULL,
    BatDau                  DATETIME2(0)          NOT NULL,
    KetThuc                 DATETIME2(0)          NOT NULL,
    TrangThai               NVARCHAR(20)          NOT NULL CONSTRAINT DF_LICH_HEN_PT_TrangThai DEFAULT (N'Đã đặt'),
    -- Gop 1-1 Danh gia HLV (Chap09 Buoc 5.1)
    DiemDanhGia             TINYINT               NULL,
    NhanXetHV               NVARCHAR(255)         NULL,
    -- Historical Snapshot tinh hoa hong PT (Chap09 Buoc 5.2 - Giai quyet VD5)
    MaCongTacSnapshot       VARCHAR(20)           NULL,
    DonGiaHoaHongSnapshot   DECIMAL(18, 2)        NULL,
    NgayTao                 DATETIME2(0)          NOT NULL CONSTRAINT DF_LICH_HEN_PT_NgayTao DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_LICH_HEN_PT PRIMARY KEY CLUSTERED (MaLich),
    CONSTRAINT CK_LICH_HEN_PT_ThoiGian  CHECK (BatDau < KetThuc),
    CONSTRAINT CK_LICH_HEN_PT_TrangThai CHECK (TrangThai IN (N'Đã đặt', N'Đã hoàn thành', N'Hủy')),
    CONSTRAINT CK_LICH_HEN_PT_DanhGia_HopLe CHECK (
        (DiemDanhGia IS NULL OR DiemDanhGia BETWEEN 1 AND 5)
        AND (TrangThai = N'Đã hoàn thành' OR (DiemDanhGia IS NULL AND NhanXetHV IS NULL))
    ),
    CONSTRAINT CK_LICH_HEN_PT_DonGiaSnapshot CHECK (
        DonGiaHoaHongSnapshot IS NULL OR DonGiaHoaHongSnapshot >= 0
    ),
    CONSTRAINT CK_LICH_HEN_PT_Snapshot_HopLe CHECK (
        TrangThai <> N'Đã hoàn thành'
        OR (MaCongTacSnapshot IS NOT NULL AND DonGiaHoaHongSnapshot IS NOT NULL)
    )
);

INSERT dbo.HANG_HOI_VIEN (MaHang, TenHang, NguongChiTieu)
VALUES ('SILVER', N'Silver', 0), ('GOLD', N'Gold', 10000000), ('PLATINUM', N'Platinum', 30000000);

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

ALTER TABLE dbo.DANG_KY_GOI ADD CONSTRAINT FK_DANG_KY_GOI_HOI_VIEN
        FOREIGN KEY (MaHV) REFERENCES dbo.HOI_VIEN (MaHV);

ALTER TABLE dbo.DANG_KY_GOI ADD CONSTRAINT FK_DANG_KY_GOI_GOI_LOAI
        FOREIGN KEY (MaGoi, MaLoaiDV) REFERENCES dbo.GOI_DICH_VU (MaGoi, MaLoaiDV)
        ON UPDATE NO ACTION;

ALTER TABLE dbo.DANG_KY_GOI ADD CONSTRAINT FK_DANG_KY_GOI_CT_HOA_DON
        FOREIGN KEY (MaHD, MaCTHD) REFERENCES dbo.CT_HOA_DON (MaHD, MaCTHD);

ALTER TABLE dbo.LICH_SU_CONG_TAC ADD CONSTRAINT UQ_LSCT_CongTac_NV_CN UNIQUE (MaCongTac, MaNV, MaCN);

ALTER TABLE dbo.HOA_DON ADD CONSTRAINT FK_HOA_DON_CONG_TAC_LAP
    FOREIGN KEY (MaCongTacLap, MaNVLap, MaCN)
    REFERENCES dbo.LICH_SU_CONG_TAC (MaCongTac, MaNV, MaCN);

ALTER TABLE dbo.CT_HOA_DON ADD CONSTRAINT FK_CT_HOA_DON_HOA_DON
    FOREIGN KEY (MaHD) REFERENCES dbo.HOA_DON (MaHD);

ALTER TABLE dbo.CT_HOA_DON ADD CONSTRAINT FK_CT_HOA_DON_GOI_DICH_VU
    FOREIGN KEY (MaGoi) REFERENCES dbo.GOI_DICH_VU (MaGoi);

ALTER TABLE dbo.CT_HOA_DON ADD CONSTRAINT FK_CT_HOA_DON_SAN_PHAM
    FOREIGN KEY (MaSP) REFERENCES dbo.SAN_PHAM_BAN_LE (MaSP);

ALTER TABLE dbo.HOA_DON ADD CONSTRAINT FK_HOA_DON_HOI_VIEN
        FOREIGN KEY (MaHV) REFERENCES dbo.HOI_VIEN (MaHV);

ALTER TABLE dbo.HOA_DON ADD CONSTRAINT FK_HOA_DON_NHAN_VIEN
        FOREIGN KEY (MaNVLap) REFERENCES dbo.NHAN_VIEN (MaNV);

ALTER TABLE dbo.HOA_DON ADD CONSTRAINT FK_HOA_DON_CHI_NHANH
        FOREIGN KEY (MaCN) REFERENCES dbo.CHI_NHANH (MaCN);

ALTER TABLE dbo.THONG_KE_DOANH_THU_NGAY ADD CONSTRAINT FK_TKDT_NGAY_CHI_NHANH
        FOREIGN KEY (MaCN) REFERENCES dbo.CHI_NHANH (MaCN);

ALTER TABLE dbo.CHI_TIEU_THANG_HOI_VIEN ADD CONSTRAINT FK_CTHV_HOI_VIEN
        FOREIGN KEY (MaHV) REFERENCES dbo.HOI_VIEN (MaHV);

ALTER TABLE dbo.LICH_SU_DIEM_HANG ADD CONSTRAINT FK_LSDH_HOA_DON FOREIGN KEY (MaHD) REFERENCES dbo.HOA_DON (MaHD);

ALTER TABLE dbo.LICH_SU_DIEM_HANG ADD CONSTRAINT FK_LSDH_HOI_VIEN FOREIGN KEY (MaHV) REFERENCES dbo.HOI_VIEN (MaHV);

ALTER TABLE dbo.GOI_DICH_VU ADD CONSTRAINT FK_GOI_DICH_VU_LOAI_DICH_VU
    FOREIGN KEY (MaLoaiDV) REFERENCES dbo.LOAI_DICH_VU (MaLoaiDV);

ALTER TABLE dbo.SAN_PHAM_BAN_LE ADD CONSTRAINT FK_SAN_PHAM_LOAI_SAN_PHAM
    FOREIGN KEY (MaLoaiSP) REFERENCES dbo.LOAI_SAN_PHAM (MaLoaiSP);

ALTER TABLE dbo.LICH_HEN_PT ADD CONSTRAINT FK_LICH_HEN_PT_CHI_NHANH
        FOREIGN KEY (MaCN) REFERENCES dbo.CHI_NHANH (MaCN);

ALTER TABLE dbo.LICH_HEN_PT ADD CONSTRAINT FK_LICH_HEN_PT_NHAN_VIEN
        FOREIGN KEY (MaHLV) REFERENCES dbo.NHAN_VIEN (MaNV);

ALTER TABLE dbo.LICH_HEN_PT ADD CONSTRAINT FK_LICH_HEN_PT_DANG_KY_GOI_HV
        FOREIGN KEY (MaDK, MaHV) REFERENCES dbo.DANG_KY_GOI (MaDK, MaHV);

ALTER TABLE dbo.LICH_HEN_PT ADD CONSTRAINT FK_LICH_HEN_PT_LSCT_SNAPSHOT
        FOREIGN KEY (MaCongTacSnapshot, MaCN) REFERENCES dbo.LICH_SU_CONG_TAC (MaCongTac, MaCN);

EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.TRG_DANG_KY_GOI_ImmutableFK
ON dbo.DANG_KY_GOI
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF UPDATE(MaHV) OR UPDATE(MaGoi) OR UPDATE(MaLoaiDV) OR UPDATE(MaHD) OR UPDATE(MaCTHD)
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN deleted d ON d.MaDK = i.MaDK
            WHERE i.MaHV <> d.MaHV
               OR i.MaGoi <> d.MaGoi
               OR i.MaLoaiDV <> d.MaLoaiDV
               OR i.MaHD <> d.MaHD
               OR i.MaCTHD <> d.MaCTHD
        )
        BEGIN
            RAISERROR (N''[RB06] Khong duoc sua MaHV, MaGoi, MaLoaiDV, MaHD hoac MaCTHD cua DANG_KY_GOI da tao.'', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;
END;
';

EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.TRG_GOI_DICH_VU_Validate
ON dbo.GOI_DICH_VU
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- DV-02: Kiem tra cau hinh goi theo LOAI_DICH_VU
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN dbo.LOAI_DICH_VU ldv ON ldv.MaLoaiDV = i.MaLoaiDV
        WHERE (
            (ldv.TenLoaiDV LIKE N''%PT%'' AND (i.SoBuoiPT IS NULL OR i.SoBuoiPT <= 0))
            OR
            (ldv.TenLoaiDV NOT LIKE N''%PT%'' AND (i.ThoiHan IS NULL OR i.ThoiHan <= 0 OR ISNULL(i.SoBuoiPT, 0) > 0))
        )
    )
    BEGIN
        RAISERROR (N''[DV-02] Goi PT 1-1 bat buoc co SoBuoiPT > 0; goi the thang/nam bat buoc co ThoiHan > 0 va khong co buoi PT.'', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- RB24: Cam sua SoBuoiPT hoac MaLoaiDV cua goi da ban (da co DANG_KY_GOI)
    IF UPDATE(SoBuoiPT) OR UPDATE(MaLoaiDV)
    BEGIN
        IF OBJECT_ID(N''dbo.DANG_KY_GOI'', N''U'') IS NOT NULL
        BEGIN
            IF EXISTS (
                SELECT 1
                FROM inserted i
                JOIN deleted d ON d.MaGoi = i.MaGoi
                WHERE (ISNULL(i.SoBuoiPT, -1) <> ISNULL(d.SoBuoiPT, -1) OR i.MaLoaiDV <> d.MaLoaiDV)
                  AND EXISTS (SELECT 1 FROM dbo.DANG_KY_GOI dk WHERE dk.MaGoi = i.MaGoi)
            )
            BEGIN
                RAISERROR (N''[RB24] Khong duoc sua SoBuoiPT hoac MaLoaiDV cua goi dich vu da phat sinh dang ky. Hay tao goi moi.'', 16, 1);
                ROLLBACK TRANSACTION;
                RETURN;
            END;
        END;
    END;
END;
';

EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.TRG_LICH_HEN_PT_AfterInsert
ON dbo.LICH_HEN_PT
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF CAST(SESSION_CONTEXT(N''IsBulkSeeding'') AS INT) = 1 RETURN;

    -- RB19: Lich hen PT moi tao bat buoc o trang thai ''Đã đặt''
    IF EXISTS (SELECT 1 FROM inserted WHERE TrangThai <> N''Đã đặt'')
    BEGIN
        RAISERROR (N''[RB19] Lich hen PT moi tao bat buoc phai co trang thai "Đã đặt".'', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- NSBR08: BatDau va KetThuc trong cung 1 ngay va nam trong gio mo cua chi nhanh
    IF OBJECT_ID(N''dbo.CHI_NHANH'', N''U'') IS NOT NULL
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN dbo.CHI_NHANH cn ON cn.MaCN = i.MaCN
            WHERE CAST(i.BatDau AS DATE) <> CAST(i.KetThuc AS DATE)
               OR CAST(i.BatDau AS TIME) < cn.GioMoCua
               OR CAST(i.KetThuc AS TIME) > cn.GioDongCua
               OR cn.TrangThai <> N''Hoạt động''
        )
        BEGIN
            RAISERROR (N''[NSBR08] Lich hen PT phai nam trong cung ngay va trong gio hoat dong cua chi nhanh dang mo cua.'', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- RB23: DANG_KY_GOI phai dang ''Hoạt động'', la goi PT 1-1, va buoi tap nam trong thoi han goi
    IF OBJECT_ID(N''dbo.DANG_KY_GOI'', N''U'') IS NOT NULL
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN dbo.DANG_KY_GOI dk ON dk.MaDK = i.MaDK
            JOIN dbo.GOI_DICH_VU g  ON g.MaGoi = dk.MaGoi
            WHERE dk.TrangThai <> N''Hoạt động''
               OR ISNULL(g.SoBuoiPT, 0) <= 0
               OR CAST(i.BatDau AS DATE) < dk.NgayBatDau
               OR CAST(i.KetThuc AS DATE) > dk.NgayKetThuc
        )
        BEGIN
            RAISERROR (N''[RB23] Dang ky goi PT khong hop le, khong phai goi PT 1-1, da huy hoac thoi gian tap nam ngoai han goi.'', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- RB10 & NSBR07: HLV phai co khoang cong tac chuc vu ''HLV'' tai dung MaCN bao phu [BatDau, KetThuc]
    IF OBJECT_ID(N''dbo.LICH_SU_CONG_TAC'', N''U'') IS NOT NULL
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            WHERE NOT EXISTS (
                SELECT 1
                FROM dbo.LICH_SU_CONG_TAC ct
                WHERE ct.MaNV = i.MaHLV
                  AND ct.MaCN = i.MaCN
                  AND ct.ChucVu = N''HLV''
                  AND ct.TuLuc <= i.BatDau
                  AND (ct.DenLuc IS NULL OR i.KetThuc <= ct.DenLuc)
            )
        )
        BEGIN
            RAISERROR (N''[RB10/NSBR07] Nhan vien phu trach khong co khoang cong tac chuc vu HLV tai chi nhanh nay trong suot buoi tap.'', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- NSBR07 (ve 2): Chi nhanh phai cung cap dich vu PT trong toan bo buoi tap
    IF OBJECT_ID(N''dbo.DICH_VU_CHI_NHANH'', N''U'') IS NOT NULL
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            WHERE NOT EXISTS (
                SELECT 1
                FROM dbo.DICH_VU_CHI_NHANH dvcn
                JOIN dbo.LOAI_DICH_VU ldv ON ldv.MaLoaiDV = dvcn.MaLoaiDV
                WHERE dvcn.MaCN = i.MaCN
                  AND ldv.TenLoaiDV LIKE N''%PT%''
                  AND dvcn.TuLuc <= i.BatDau
                  AND (dvcn.DenLuc IS NULL OR i.KetThuc <= dvcn.DenLuc)
            )
        )
        BEGIN
            RAISERROR (N''[NSBR07] Chi nhanh khong cung cap dich vu PT trong khung gio nay.'', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- RB20: Khong duoc co 2 lich chua huy cua cung HLV giao nhau (a.BatDau < b.KetThuc AND b.BatDau < a.KetThuc)
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN dbo.LICH_HEN_PT lh
          ON lh.MaHLV = i.MaHLV
         AND lh.MaLich <> i.MaLich
         AND lh.TrangThai IN (N''Đã đặt'', N''Đã hoàn thành'')
         AND i.BatDau < lh.KetThuc
         AND lh.BatDau < i.KetThuc
    )
    BEGIN
        RAISERROR (N''[RB20] HLV da co lich hen trung khung gio nay (chong Overbooking).'', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- RB24: Giu 1 buoi PT (tru SoBuoiPTConLai) - CHECK (SoBuoiPTConLai >= 0) chan am
    IF OBJECT_ID(N''dbo.DANG_KY_GOI'', N''U'') IS NOT NULL
    BEGIN
        ;WITH SoBuoiDat AS (
            SELECT MaDK, COUNT(*) AS SoBuoi
            FROM inserted
            GROUP BY MaDK
        )
        UPDATE dk
        SET dk.SoBuoiPTConLai = dk.SoBuoiPTConLai - s.SoBuoi
        FROM dbo.DANG_KY_GOI dk
        JOIN SoBuoiDat s ON s.MaDK = dk.MaDK;

        IF EXISTS (
            SELECT 1
            FROM dbo.DANG_KY_GOI dk
            JOIN inserted i ON i.MaDK = dk.MaDK
            WHERE dk.SoBuoiPTConLai < 0
        )
        BEGIN
            RAISERROR (N''[RB14/RB24] Dang ky goi PT khong du so buoi con lai de dat lich.'', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;
END;
';

EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.TRG_LICH_HEN_PT_AfterUpdate
ON dbo.LICH_HEN_PT
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF CAST(SESSION_CONTEXT(N''IsBulkSeeding'') AS INT) = 1 RETURN;

    -- RB25 & RB26: Kiem tra chuyen trang thai hop le
    IF UPDATE(TrangThai)
    BEGIN
        -- Cam chuyen trang thai tu ''Đã hoàn thành'' hoac ''Hủy'' sang trang thai khac
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN deleted d ON d.MaLich = i.MaLich
            WHERE d.TrangThai <> i.TrangThai
              AND d.TrangThai IN (N''Đã hoàn thành'', N''Hủy'')
        )
        BEGIN
            RAISERROR (N''[RB25/RB26] Lich hen da hoan thanh hoac da huy khong duoc phep chuyen sang trang thai khac.'', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;

        -- RB25: Huy lich phai truoc gio BatDau
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN deleted d ON d.MaLich = i.MaLich
            WHERE d.TrangThai = N''Đã đặt''
              AND i.TrangThai = N''Hủy''
              AND SYSDATETIME() >= d.BatDau
        )
        BEGIN
            RAISERROR (N''[RB25] Chi duoc huy lich hen PT truoc gio bat dau buoi tap.'', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;

        -- RB26: Hoan thanh lich chi duoc thuc hien khi buoi tap da ket thuc
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN deleted d ON d.MaLich = i.MaLich
            WHERE d.TrangThai = N''Đã đặt''
              AND i.TrangThai = N''Đã hoàn thành''
              AND SYSDATETIME() < i.KetThuc
        )
        BEGIN
            RAISERROR (N''[RB26] Chi duoc xac nhan "Đã hoàn thành" sau khi buoi tap da ket thuc.'', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- Bat bien du lieu lich su & Snapshot cho buoi tap da hoan thanh (NSBR12)
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN deleted d ON d.MaLich = i.MaLich
        WHERE d.TrangThai = N''Đã hoàn thành''
          AND (
              i.MaHV <> d.MaHV
              OR i.MaHLV <> d.MaHLV
              OR i.MaCN <> d.MaCN
              OR i.MaDK <> d.MaDK
              OR i.BatDau <> d.BatDau
              OR i.KetThuc <> d.KetThuc
              OR ISNULL(i.MaCongTacSnapshot, '''') <> ISNULL(d.MaCongTacSnapshot, '''')
              OR ISNULL(i.DonGiaHoaHongSnapshot, -1) <> ISNULL(d.DonGiaHoaHongSnapshot, -1)
          )
    )
    BEGIN
        RAISERROR (N''[NSBR12] Buoi tap PT da hoan thanh duoc khoa bat bien (chi duoc cap nhat DiemDanhGia / NhanXetHV).'', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- RB20: Neu doi HLV hoac doi khung gio tren lich chua huy -> kiem tra lai trung gio
    IF UPDATE(MaHLV) OR UPDATE(BatDau) OR UPDATE(KetThuc)
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN dbo.LICH_HEN_PT lh
              ON lh.MaHLV = i.MaHLV
             AND lh.MaLich <> i.MaLich
             AND lh.TrangThai IN (N''Đã đặt'', N''Đã hoàn thành'')
             AND i.TrangThai IN (N''Đã đặt'', N''Đã hoàn thành'')
             AND i.BatDau < lh.KetThuc
             AND lh.BatDau < i.KetThuc
        )
        BEGIN
            RAISERROR (N''[RB20] Cap nhat khung gio bi trung voi lich hen khac cua cung HLV.'', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- RB24: Hoan +1 buoi PT khi lich chuyen tu ''Đã đặt'' -> ''Hủy''
    IF UPDATE(TrangThai) AND OBJECT_ID(N''dbo.DANG_KY_GOI'', N''U'') IS NOT NULL
    BEGIN
        ;WITH SoBuoiHoan AS (
            SELECT i.MaDK, COUNT(*) AS SoBuoi
            FROM inserted i
            JOIN deleted d ON d.MaLich = i.MaLich
            WHERE d.TrangThai = N''Đã đặt'' AND i.TrangThai = N''Hủy''
            GROUP BY i.MaDK
        )
        UPDATE dk
        SET dk.SoBuoiPTConLai = dk.SoBuoiPTConLai + h.SoBuoi
        FROM dbo.DANG_KY_GOI dk
        JOIN SoBuoiHoan h ON h.MaDK = dk.MaDK;
    END;
END;
';

EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.TRG_LICH_HEN_PT_BlockDelete
ON dbo.LICH_HEN_PT
AFTER DELETE
AS
BEGIN
    SET NOCOUNT ON;
    RAISERROR (N''[NSBR12] Khong duoc xoa cung lich hen PT. Hay chuyen trang thai sang "Hủy" (neu truoc gio tap).'', 16, 1);
    ROLLBACK TRANSACTION;
END;
';

EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.TRG_LSCT_HieuLuc
ON dbo.LICH_SU_CONG_TAC
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.LICH_SU_CONG_TAC AS c WITH (UPDLOCK, HOLDLOCK)
          ON c.MaNV = i.MaNV AND c.MaCongTac <> i.MaCongTac
         AND (c.DenLuc IS NULL OR i.TuLuc < c.DenLuc)
         AND (i.DenLuc IS NULL OR c.TuLuc < i.DenLuc)
    )
        THROW 51301, N''[NSBR03] Một nhân viên có hai khoảng công tác chồng lấn.'', 1;

    -- Khác nhân viên vẫn phải kiểm tra trên cùng chi nhánh.
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.LICH_SU_CONG_TAC AS c WITH (UPDLOCK, HOLDLOCK)
          ON c.MaCN = i.MaCN AND c.MaCongTac <> i.MaCongTac
         AND c.ChucVu = N''Quản lý chi nhánh''
         AND (c.DenLuc IS NULL OR i.TuLuc < c.DenLuc)
         AND (i.DenLuc IS NULL OR c.TuLuc < i.DenLuc)
        WHERE i.ChucVu = N''Quản lý chi nhánh''
    )
        THROW 51302, N''[NSBR05] Chi nhánh đã có quản lý trong khoảng này.'', 1;

    -- Không được làm hở lịch sử khi sửa mốc, xóa dòng giữa hoặc đổi MaNV.
    IF EXISTS (
        SELECT 1 FROM (
            SELECT c.DenLuc, LEAD(c.TuLuc) OVER (PARTITION BY c.MaNV ORDER BY c.TuLuc) AS MocKe
            FROM dbo.LICH_SU_CONG_TAC AS c WITH (UPDLOCK, HOLDLOCK)
            JOIN (SELECT MaNV FROM inserted UNION SELECT MaNV FROM deleted) AS k ON k.MaNV = c.MaNV
        ) AS x
        WHERE x.MocKe IS NOT NULL AND (x.DenLuc IS NULL OR x.DenLuc <> x.MocKe)
    )
        THROW 51303, N''[NSBR03/04] Hai khoảng công tác liên tiếp phải nối nhau.'', 1;

    -- Chỉ xét những lịch từng dùng khoảng cũ. Lịch hủy không giữ PT.
    IF EXISTS (
        SELECT 1
        FROM deleted AS d
        JOIN dbo.LICH_HEN_PT AS h WITH (UPDLOCK, HOLDLOCK)
          ON h.MaHLV = d.MaNV AND h.MaCN = d.MaCN
         AND d.TuLuc <= h.BatDau AND (d.DenLuc IS NULL OR h.KetThuc <= d.DenLuc)
        WHERE d.ChucVu = N''HLV'' AND h.TrangThai <> N''Hủy''
          AND NOT EXISTS (
              SELECT 1 FROM dbo.LICH_SU_CONG_TAC AS c WITH (HOLDLOCK)
              WHERE c.MaNV = h.MaHLV AND c.MaCN = h.MaCN AND c.ChucVu = N''HLV''
                AND c.TuLuc <= h.BatDau AND (c.DenLuc IS NULL OR h.KetThuc <= c.DenLuc)
                AND (h.TrangThai <> N''Đã hoàn thành'' OR c.MaCongTac = h.MaCongTacSnapshot)
          )
    )
        THROW 51304, N''[NSBR04/07/12] Điều chuyển làm mất căn cứ công tác của lịch PT.'', 1;

    -- Đồng bộ hồ sơ khi thay đổi có hiệu lực ngay. Phân quyền luôn xét lịch sử.
    DECLARE @Luc DATETIME2(0) = SYSDATETIME();
    UPDATE n SET ChucVu = c.ChucVu
    FROM dbo.NHAN_VIEN AS n
    JOIN (SELECT MaNV FROM inserted UNION SELECT MaNV FROM deleted) AS k ON k.MaNV = n.MaNV
    JOIN dbo.LICH_SU_CONG_TAC AS c ON c.MaNV = n.MaNV
    WHERE c.TuLuc <= @Luc AND (c.DenLuc IS NULL OR @Luc < c.DenLuc)
      AND c.ChucVu <> n.ChucVu;
END;
';

EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.TRG_LSL_HieuLuc
ON dbo.LICH_SU_LUONG
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.LICH_SU_LUONG AS l WITH (UPDLOCK, HOLDLOCK)
          ON l.MaNV = i.MaNV AND l.MaLuong <> i.MaLuong
         AND (l.DenLuc IS NULL OR i.TuLuc < l.DenLuc)
         AND (i.DenLuc IS NULL OR l.TuLuc < i.DenLuc)
    )
        THROW 51305, N''[NSBR06] Một nhân viên có hai khoảng lương chồng lấn.'', 1;

    IF EXISTS (
        SELECT 1 FROM (
            SELECT l.DenLuc, LEAD(l.TuLuc) OVER (PARTITION BY l.MaNV ORDER BY l.TuLuc) AS MocKe
            FROM dbo.LICH_SU_LUONG AS l WITH (UPDLOCK, HOLDLOCK)
            JOIN (SELECT MaNV FROM inserted UNION SELECT MaNV FROM deleted) AS k ON k.MaNV = l.MaNV
        ) AS x
        WHERE x.MocKe IS NOT NULL AND (x.DenLuc IS NULL OR x.DenLuc <> x.MocKe)
    )
        THROW 51306, N''[NSBR06] Hai mức lương liên tiếp phải nối nhau.'', 1;

    -- Đơn giá tính theo lúc bắt đầu tập, kể cả khi đổi lương giữa buổi.
    IF EXISTS (
        SELECT 1
        FROM deleted AS d
        JOIN dbo.LICH_HEN_PT AS h WITH (UPDLOCK, HOLDLOCK)
          ON h.MaHLV = d.MaNV AND h.TrangThai = N''Đã hoàn thành''
         AND d.TuLuc <= h.BatDau AND (d.DenLuc IS NULL OR h.BatDau < d.DenLuc)
        WHERE NOT EXISTS (
            SELECT 1 FROM dbo.LICH_SU_LUONG AS l WITH (HOLDLOCK)
            WHERE l.MaNV = h.MaHLV AND l.DonGiaHoaHongPT = h.DonGiaHoaHongSnapshot
              AND l.TuLuc <= h.BatDau AND (l.DenLuc IS NULL OR h.BatDau < l.DenLuc)
        )
    )
        THROW 51307, N''[NSBR12] Không được thay đổi đơn giá của buổi PT đã hoàn thành.'', 1;
END;
';

EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.TRG_DVCN_HieuLuc
ON dbo.DICH_VU_CHI_NHANH
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.DICH_VU_CHI_NHANH AS v WITH (UPDLOCK, HOLDLOCK)
          ON v.MaCN = i.MaCN AND v.MaLoaiDV = i.MaLoaiDV AND v.MaCungCap <> i.MaCungCap
         AND (v.DenLuc IS NULL OR i.TuLuc < v.DenLuc)
         AND (i.DenLuc IS NULL OR v.TuLuc < i.DenLuc)
    )
        THROW 51308, N''[NSBR09] Các khoảng cung cấp cùng dịch vụ tại chi nhánh bị chồng lấn.'', 1;

    -- Cho phép dừng rồi mở lại nếu không làm mất dịch vụ của buổi PT đã ghi nhận.
    IF EXISTS (
        SELECT 1
        FROM deleted AS d
        JOIN dbo.LOAI_DICH_VU AS t ON t.MaLoaiDV = d.MaLoaiDV
        JOIN dbo.LICH_HEN_PT AS h WITH (UPDLOCK, HOLDLOCK)
          ON h.MaCN = d.MaCN AND h.TrangThai <> N''Hủy''
         AND d.TuLuc <= h.BatDau AND (d.DenLuc IS NULL OR h.KetThuc <= d.DenLuc)
        WHERE t.TenLoaiDV LIKE N''%PT%''
          AND NOT EXISTS (
              SELECT 1 FROM dbo.DICH_VU_CHI_NHANH AS v WITH (HOLDLOCK)
              WHERE v.MaCN = h.MaCN AND v.MaLoaiDV = d.MaLoaiDV
                AND v.TuLuc <= h.BatDau AND (v.DenLuc IS NULL OR h.KetThuc <= v.DenLuc)
          )
    )
        THROW 51309, N''[NSBR07/09/12] Vẫn có lịch PT cần dịch vụ trong thời gian này.'', 1;
END;
';

EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.TRG_NS_LichPT_DoiLichVaChot
ON dbo.LICH_HEN_PT
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT (UPDATE(MaHLV) OR UPDATE(MaCN) OR UPDATE(BatDau) OR UPDATE(KetThuc)
        OR UPDATE(TrangThai) OR UPDATE(MaCongTacSnapshot) OR UPDATE(DonGiaHoaHongSnapshot))
        RETURN;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.CHI_NHANH AS cn WITH (HOLDLOCK) ON cn.MaCN = i.MaCN
        WHERE i.TrangThai <> N''Hủy'' AND (
               (i.TrangThai = N''Đã đặt'' AND (cn.TrangThai <> N''Hoạt động''
                OR CONVERT(DATE, i.BatDau) <> CONVERT(DATE, i.KetThuc)
                OR CONVERT(TIME(0), i.BatDau) < cn.GioMoCua OR CONVERT(TIME(0), i.KetThuc) > cn.GioDongCua))
            OR NOT EXISTS (
                SELECT 1 FROM dbo.LICH_SU_CONG_TAC AS c WITH (HOLDLOCK)
                WHERE c.MaNV = i.MaHLV AND c.MaCN = i.MaCN AND c.ChucVu = N''HLV''
                  AND c.TuLuc <= i.BatDau AND (c.DenLuc IS NULL OR i.KetThuc <= c.DenLuc)
                  AND (i.TrangThai <> N''Đã hoàn thành'' OR c.MaCongTac = i.MaCongTacSnapshot)
            )
            OR NOT EXISTS (
                SELECT 1 FROM dbo.DICH_VU_CHI_NHANH AS v WITH (HOLDLOCK)
                JOIN dbo.LOAI_DICH_VU AS t ON t.MaLoaiDV = v.MaLoaiDV
                WHERE v.MaCN = i.MaCN AND t.TenLoaiDV LIKE N''%PT%''
                  AND v.TuLuc <= i.BatDau AND (v.DenLuc IS NULL OR i.KetThuc <= v.DenLuc)
            )
        )
    )
        THROW 51310, N''[NSBR07/08] Lịch PT không khớp công tác, dịch vụ hoặc giờ mở cửa.'', 1;

    IF EXISTS (
        SELECT 1 FROM inserted AS i
        WHERE i.TrangThai = N''Đã hoàn thành'' AND NOT EXISTS (
            SELECT 1 FROM dbo.LICH_SU_LUONG AS l WITH (HOLDLOCK)
            WHERE l.MaNV = i.MaHLV AND l.DonGiaHoaHongPT = i.DonGiaHoaHongSnapshot
              AND l.TuLuc <= i.BatDau AND (l.DenLuc IS NULL OR i.BatDau < l.DenLuc)
        )
    )
        THROW 51311, N''[NSBR06/12] Đơn giá chốt không khớp mức có hiệu lực lúc bắt đầu tập.'', 1;
END;
';

EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_NS_KiemTraBaoPhu @MaNV VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @Vao DATETIME2(0), @Nghi DATETIME2(0);
    SELECT @Vao = ThoiDiemVaoLam, @Nghi = ThoiDiemNghiViec
    FROM dbo.NHAN_VIEN WITH (UPDLOCK, HOLDLOCK) WHERE MaNV = @MaNV;

    IF @Vao IS NULL
        THROW 51312, N''[NSBR03] Không tìm thấy nhân viên cần kiểm tra.'', 1;

    -- Một khoảng chưa kết thúc làm biên cuối là NULL. Chỉ đưa giá trị
    -- khác NULL vào MAX để không phát sinh cảnh báo khi kiểm tra ca đang mở.
    IF EXISTS (
        SELECT 1 FROM (
            SELECT MIN(TuLuc) AS Dau,
                   CASE WHEN MAX(CASE WHEN DenLuc IS NULL THEN 1 ELSE 0 END) = 0
                        THEN MAX(ISNULL(DenLuc, TuLuc)) END AS Cuoi
            FROM dbo.LICH_SU_CONG_TAC WITH (UPDLOCK, HOLDLOCK) WHERE MaNV = @MaNV
            UNION ALL
            SELECT MIN(TuLuc),
                   CASE WHEN MAX(CASE WHEN DenLuc IS NULL THEN 1 ELSE 0 END) = 0
                        THEN MAX(ISNULL(DenLuc, TuLuc)) END
            FROM dbo.LICH_SU_LUONG WITH (UPDLOCK, HOLDLOCK) WHERE MaNV = @MaNV
        ) AS x
        WHERE x.Dau IS NULL OR x.Dau <> @Vao OR x.Cuoi <> @Nghi
           OR (x.Cuoi IS NULL AND @Nghi IS NOT NULL) OR (x.Cuoi IS NOT NULL AND @Nghi IS NULL)
    )
        THROW 51313, N''[NSBR03/06] Lịch sử công tác và lương phải phủ đủ thời gian làm việc.'', 1;
END;
';

EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.TRG_CT_HOA_DON_UpdateInvoiceTotal
ON dbo.CT_HOA_DON
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF CAST(SESSION_CONTEXT(N''IsBulkSeeding'') AS INT) = 1 RETURN;

    DECLARE @HoaDonAnhHuong TABLE (MaHD VARCHAR(20) NOT NULL PRIMARY KEY);
    INSERT INTO @HoaDonAnhHuong (MaHD)
    SELECT MaHD FROM inserted
    UNION
    SELECT MaHD FROM deleted;

    IF EXISTS (
        SELECT 1
        FROM @HoaDonAnhHuong a
        JOIN dbo.HOA_DON hd ON hd.MaHD = a.MaHD
        WHERE hd.TrangThai <> N''Chờ thanh toán''
    )
        THROW 51401, N''[HDBR] Không được sửa chi tiết hóa đơn đã xử lý.'', 1;

    IF EXISTS (
        SELECT 1
        FROM deleted d
        WHERE NOT EXISTS (SELECT 1 FROM dbo.CT_HOA_DON ct WHERE ct.MaHD = d.MaHD)
    )
        THROW 51402, N''[HDBR] Không được xóa chi tiết cuối cùng của hóa đơn.'', 1;

    UPDATE hd
    SET hd.TongTien = COALESCE(t.TongTien, 0)
    FROM dbo.HOA_DON hd
    JOIN @HoaDonAnhHuong a ON a.MaHD = hd.MaHD
    OUTER APPLY (
        SELECT SUM(ct.ThanhTien) AS TongTien
        FROM dbo.CT_HOA_DON ct
        WHERE ct.MaHD = hd.MaHD
    ) t
    WHERE hd.TongTien <> COALESCE(t.TongTien, 0);
END;
';

EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.TRG_HOA_DON_UpdateLoyaltyAndRevenue
ON dbo.HOA_DON
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF CAST(SESSION_CONTEXT(N''IsBulkSeeding'') AS INT) = 1 RETURN;

    IF UPDATE(MaHD) AND EXISTS (SELECT 1 FROM deleted)
        THROW 51411, N''[HDBR] Không được đổi mã hóa đơn.'', 1;

    -- HDBR01 yêu cầu nhân viên làm việc ở đúng chi nhánh lúc lập hóa đơn.
    -- Khoảng công tác có tính TuLuc và loại trừ DenLuc.
    IF OBJECT_ID(N''dbo.LICH_SU_CONG_TAC'', N''U'') IS NOT NULL
       AND EXISTS (
           SELECT 1
           FROM inserted i
           WHERE NOT EXISTS (
               SELECT 1
               FROM dbo.LICH_SU_CONG_TAC ls
               WHERE ls.MaCongTac = i.MaCongTacLap
                 AND ls.MaNV = i.MaNVLap
                 AND ls.MaCN = i.MaCN
                 AND ls.TuLuc <= i.NgayLap
                 AND (ls.DenLuc IS NULL OR i.NgayLap < ls.DenLuc)
           )
       )
        THROW 51403, N''[HDBR01] Nhân viên không công tác tại chi nhánh khi lập hóa đơn.'', 1;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN dbo.HOI_VIEN hv ON hv.MaHV = i.MaHV
        WHERE i.NgayLap < CONVERT(DATETIME2(0), hv.NgayDangKy)
    )
        THROW 51404, N''[HDBR] Ngày lập hóa đơn trước ngày đăng ký hội viên.'', 1;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        LEFT JOIN deleted d ON d.MaHD = i.MaHD
        WHERE d.MaHD IS NULL AND i.TrangThai <> N''Chờ thanh toán''
    )
        THROW 51405, N''[HDBR] Hóa đơn mới phải ở trạng thái Chờ thanh toán.'', 1;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN deleted d ON d.MaHD = i.MaHD
        WHERE (d.TrangThai = N''Chờ thanh toán'' AND i.TrangThai NOT IN (N''Chờ thanh toán'', N''Đã thanh toán'', N''Đã hủy''))
           OR (d.TrangThai = N''Đã thanh toán'' AND i.TrangThai NOT IN (N''Đã thanh toán'', N''Đã hoàn tiền''))
           OR (d.TrangThai IN (N''Đã hủy'', N''Đã hoàn tiền'') AND i.TrangThai <> d.TrangThai)
    )
        THROW 51406, N''[HDBR] Chuyển trạng thái hóa đơn không hợp lệ.'', 1;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN deleted d ON d.MaHD = i.MaHD
        WHERE d.TrangThai <> N''Chờ thanh toán''
          AND (i.MaHV <> d.MaHV OR i.MaNVLap <> d.MaNVLap OR i.MaCN <> d.MaCN
               OR i.MaCongTacLap <> d.MaCongTacLap OR i.NgayLap <> d.NgayLap OR i.TongTien <> d.TongTien
               OR i.GiamGia <> d.GiamGia OR i.HinhThucThanhToan <> d.HinhThucThanhToan)
    )
        THROW 51407, N''[HDBR] Không được sửa thông tin hóa đơn đã xử lý.'', 1;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        OUTER APPLY (
            SELECT COUNT_BIG(*) AS SoDong, SUM(ct.ThanhTien) AS TongChiTiet
            FROM dbo.CT_HOA_DON ct WHERE ct.MaHD = i.MaHD
        ) t
        WHERE i.TongTien <> COALESCE(t.TongChiTiet, 0)
           OR (t.SoDong = 0 AND i.TrangThai <> N''Chờ thanh toán'')
    )
        THROW 51408, N''[HDBR] Thiếu chi tiết hoặc tổng tiền không khớp chi tiết.'', 1;

    DECLARE @ChiTieuDelta TABLE (
        MaHV VARCHAR(20) NOT NULL,
        NamThang CHAR(6) NOT NULL,
        SoTien DECIMAL(19, 2) NOT NULL,
        SoHoaDon INT NOT NULL,
        PRIMARY KEY (MaHV, NamThang)
    );
    INSERT INTO @ChiTieuDelta (MaHV, NamThang, SoTien, SoHoaDon)
    SELECT d.MaHV, CONVERT(CHAR(6), d.NgayLap, 112), SUM(d.SoTien), SUM(d.SoHoaDon)
    FROM (
        SELECT MaHV, NgayLap, -SoTienThucTra AS SoTien, -1 AS SoHoaDon
        FROM deleted WHERE TrangThai = N''Đã thanh toán''
        UNION ALL
        SELECT MaHV, NgayLap, SoTienThucTra, 1
        FROM inserted WHERE TrangThai = N''Đã thanh toán''
    ) d
    GROUP BY d.MaHV, CONVERT(CHAR(6), d.NgayLap, 112)
    HAVING SUM(d.SoTien) <> 0 OR SUM(d.SoHoaDon) <> 0;

    DECLARE @DoanhThuDelta TABLE (
        Ngay DATE NOT NULL,
        MaCN VARCHAR(20) NOT NULL,
        SoHoaDon INT NOT NULL,
        TongTienHang DECIMAL(19, 2) NOT NULL,
        TongGiamGia DECIMAL(19, 2) NOT NULL,
        PRIMARY KEY (Ngay, MaCN)
    );
    INSERT INTO @DoanhThuDelta (Ngay, MaCN, SoHoaDon, TongTienHang, TongGiamGia)
    SELECT d.Ngay, d.MaCN, SUM(d.SoHoaDon), SUM(d.TongTienHang), SUM(d.TongGiamGia)
    FROM (
        SELECT CAST(NgayLap AS DATE) AS Ngay, MaCN, -1 AS SoHoaDon,
               -TongTien AS TongTienHang, -GiamGia AS TongGiamGia
        FROM deleted WHERE TrangThai = N''Đã thanh toán''
        UNION ALL
        SELECT CAST(NgayLap AS DATE), MaCN, 1, TongTien, GiamGia
        FROM inserted WHERE TrangThai = N''Đã thanh toán''
    ) d
    GROUP BY d.Ngay, d.MaCN
    HAVING SUM(d.SoHoaDon) <> 0 OR SUM(d.TongTienHang) <> 0 OR SUM(d.TongGiamGia) <> 0;

    IF EXISTS (
        SELECT 1 FROM @ChiTieuDelta d
        WHERE (d.SoTien < 0 OR d.SoHoaDon < 0) AND NOT EXISTS (
            SELECT 1 FROM dbo.CHI_TIEU_THANG_HOI_VIEN s WITH (UPDLOCK, HOLDLOCK)
            WHERE s.MaHV = d.MaHV AND s.NamThang = d.NamThang
        )
    )
        THROW 51409, N''[HDBR] Thiếu dòng chi tiêu tháng để trừ giao dịch cũ.'', 1;

    UPDATE s WITH (UPDLOCK, SERIALIZABLE)
    SET s.TongChiTieuThang = s.TongChiTieuThang + d.SoTien,
        s.SoHoaDonHopLe = s.SoHoaDonHopLe + d.SoHoaDon
    FROM dbo.CHI_TIEU_THANG_HOI_VIEN s
    JOIN @ChiTieuDelta d ON d.MaHV = s.MaHV AND d.NamThang = s.NamThang;

    INSERT INTO dbo.CHI_TIEU_THANG_HOI_VIEN
        (MaHV, NamThang, TongChiTieuThang, SoHoaDonHopLe)
    SELECT d.MaHV, d.NamThang, d.SoTien, d.SoHoaDon
    FROM @ChiTieuDelta d
    WHERE d.SoHoaDon > 0 AND NOT EXISTS (
        SELECT 1 FROM dbo.CHI_TIEU_THANG_HOI_VIEN s WITH (UPDLOCK, HOLDLOCK)
        WHERE s.MaHV = d.MaHV AND s.NamThang = d.NamThang
    );

    IF EXISTS (
        SELECT 1 FROM @DoanhThuDelta d
        WHERE d.SoHoaDon < 0 AND NOT EXISTS (
            SELECT 1 FROM dbo.THONG_KE_DOANH_THU_NGAY s WITH (UPDLOCK, HOLDLOCK)
            WHERE s.Ngay = d.Ngay AND s.MaCN = d.MaCN
        )
    )
        THROW 51410, N''[HDBR] Thiếu dòng doanh thu ngày để trừ giao dịch cũ.'', 1;

    UPDATE s WITH (UPDLOCK, SERIALIZABLE)
    SET s.SoHoaDonThanhToan = s.SoHoaDonThanhToan + d.SoHoaDon,
        s.TongTienHang = s.TongTienHang + d.TongTienHang,
        s.TongGiamGia = s.TongGiamGia + d.TongGiamGia
    FROM dbo.THONG_KE_DOANH_THU_NGAY s
    JOIN @DoanhThuDelta d ON d.Ngay = s.Ngay AND d.MaCN = s.MaCN;

    INSERT INTO dbo.THONG_KE_DOANH_THU_NGAY (Ngay, MaCN, SoHoaDonThanhToan, TongTienHang, TongGiamGia)
    SELECT d.Ngay, d.MaCN, d.SoHoaDon, d.TongTienHang, d.TongGiamGia
    FROM @DoanhThuDelta d
    WHERE d.SoHoaDon > 0 AND NOT EXISTS (
        SELECT 1 FROM dbo.THONG_KE_DOANH_THU_NGAY s WITH (UPDLOCK, HOLDLOCK)
        WHERE s.Ngay = d.Ngay AND s.MaCN = d.MaCN
    );

    IF OBJECT_ID(N''dbo.HOI_VIEN'', N''U'') IS NOT NULL
    BEGIN
        DECLARE @DiemDelta TABLE (MaHV VARCHAR(20) NOT NULL PRIMARY KEY, Diem BIGINT NOT NULL);
        INSERT INTO @DiemDelta (MaHV, Diem)
        SELECT d.MaHV, SUM(d.Diem)
        FROM (
            SELECT MaHV, -CONVERT(BIGINT, FLOOR(SoTienThucTra / 100000.0)) AS Diem
            FROM deleted WHERE TrangThai = N''Đã thanh toán''
            UNION ALL
            SELECT MaHV, CONVERT(BIGINT, FLOOR(SoTienThucTra / 100000.0))
            FROM inserted WHERE TrangThai = N''Đã thanh toán''
        ) d
        GROUP BY d.MaHV
        HAVING SUM(d.Diem) <> 0;

        UPDATE hv
        SET hv.DiemLoyalty = hv.DiemLoyalty + d.Diem
        FROM dbo.HOI_VIEN hv
        JOIN @DiemDelta d ON d.MaHV = hv.MaHV;

        IF OBJECT_ID(N''dbo.LICH_SU_DIEM_HANG'', N''U'') IS NOT NULL
        BEGIN
            INSERT dbo.LICH_SU_DIEM_HANG (MaHV, MaHD, LoaiSuKien, DiemThayDoi, TienThayDoi)
            SELECT i.MaHV, i.MaHD, ''PAYMENT'',
                   CONVERT(INT, FLOOR(i.SoTienThucTra / 100000.0)), i.SoTienThucTra
            FROM inserted i
            LEFT JOIN deleted d ON d.MaHD = i.MaHD
            WHERE i.TrangThai = N''Đã thanh toán''
              AND (d.MaHD IS NULL OR d.TrangThai <> N''Đã thanh toán'')
              AND NOT EXISTS (
                  SELECT 1 FROM dbo.LICH_SU_DIEM_HANG h WITH (UPDLOCK, HOLDLOCK)
                  WHERE h.MaHD = i.MaHD AND h.LoaiSuKien = ''PAYMENT''
              );

            INSERT dbo.LICH_SU_DIEM_HANG (MaHV, MaHD, LoaiSuKien, DiemThayDoi, TienThayDoi)
            SELECT i.MaHV, i.MaHD, ''REFUND'',
                   -CONVERT(INT, FLOOR(d.SoTienThucTra / 100000.0)), d.SoTienThucTra
            FROM inserted i
            JOIN deleted d ON d.MaHD = i.MaHD
            WHERE d.TrangThai = N''Đã thanh toán''
              AND i.TrangThai = N''Đã hoàn tiền''
              AND NOT EXISTS (
                  SELECT 1 FROM dbo.LICH_SU_DIEM_HANG h WITH (UPDLOCK, HOLDLOCK)
                  WHERE h.MaHD = i.MaHD AND h.LoaiSuKien = ''REFUND''
              );
        END;

        IF OBJECT_ID(N''dbo.HANG_HOI_VIEN'', N''U'') IS NOT NULL
        BEGIN
            DECLARE @LucTinh DATETIME2(0) = SYSDATETIME();
            DECLARE @Moc12Thang DATETIME2(0) = DATEADD(MONTH, -12, @LucTinh);

            DECLARE @ThangDau DATE = DATEADD(DAY, 1, EOMONTH(@Moc12Thang));
            DECLARE @ThangNay DATE = DATEFROMPARTS(YEAR(@LucTinh), MONTH(@LucTinh), 1);

            -- Cộng các tháng trọn vẹn từ bảng tháng và hai phần tháng ở biên từ hóa đơn.
            ;WITH HoiVienAnhHuong AS (
                SELECT DISTINCT MaHV FROM @ChiTieuDelta
            ), ChiTieu12Thang AS (
                SELECT a.MaHV, COALESCE(SUM(x.SoTien), 0) AS TongChiTieu
                FROM HoiVienAnhHuong a
                OUTER APPLY (
                    SELECT ct.TongChiTieuThang AS SoTien
                    FROM dbo.CHI_TIEU_THANG_HOI_VIEN ct
                    WHERE ct.MaHV = a.MaHV
                      AND ct.NamThang >= CONVERT(CHAR(6), @ThangDau, 112)
                      AND ct.NamThang < CONVERT(CHAR(6), @ThangNay, 112)
                    UNION ALL
                    SELECT hd.SoTienThucTra
                    FROM dbo.HOA_DON hd
                    WHERE hd.MaHV = a.MaHV AND hd.TrangThai = N''Đã thanh toán''
                      AND ((hd.NgayLap >= @Moc12Thang AND hd.NgayLap < @ThangDau)
                        OR (hd.NgayLap >= @ThangNay AND hd.NgayLap <= @LucTinh))
                ) x
                GROUP BY a.MaHV
            )
            UPDATE hv
            SET hv.ChiTieu12ThangHienTai = c.TongChiTieu,
                hv.MaHang = hang.MaHang
            FROM dbo.HOI_VIEN hv
            JOIN ChiTieu12Thang c ON c.MaHV = hv.MaHV
            CROSS APPLY (
                SELECT TOP (1) h.MaHang
                FROM dbo.HANG_HOI_VIEN h
                WHERE h.NguongChiTieu <= c.TongChiTieu
                ORDER BY h.NguongChiTieu DESC
            ) hang
            WHERE hv.ChiTieu12ThangHienTai <> c.TongChiTieu
               OR hv.MaHang <> hang.MaHang;
        END;
    END;
END;
';

    COMMIT TRANSACTION;
    SELECT DB_NAME() AS CSDL, N'Đã tạo lab. Tiếp theo chạy 00_KiemTra.sql, 04 rồi 05.' AS KetQua;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
