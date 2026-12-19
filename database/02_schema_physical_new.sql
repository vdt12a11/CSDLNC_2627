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
-- [SLICE 3 - HIEU: HỘI VIÊN, CHI NHÁNH, NHÂN SỰ] (HIEU-01)
-- Vật lý: thêm tài khoản và tổng chi tiêu 12 tháng do phân hệ hóa đơn cập nhật.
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
    CONSTRAINT UQ_LSCT_CongTac_NV_CN_TAI UNIQUE (MaCongTac, MaNV, MaCN),
    -- Khóa đích cho (MaCongTacSnapshot, MaCN) của LICH_HEN_PT.
    CONSTRAINT UQ_LSCT_CongTac_CN UNIQUE (MaCongTac, MaCN),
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

-- TenDangNhap trùng tên database user khi dùng các view cá nhân ở 06.
-- Ứng dụng chỉ gửi chuỗi hash đã mã hóa kèm tham số và salt, không gửi mật khẩu thô.
CREATE TABLE dbo.TAI_KHOAN (
    MaTK        VARCHAR(20)    NOT NULL,
    TenDangNhap NVARCHAR(128)  NOT NULL,
    MatKhauHash VARCHAR(255)   NOT NULL,
    VaiTro      NVARCHAR(40)   NOT NULL,
    MaHV        VARCHAR(20)    NULL,
    MaNV        VARCHAR(20)    NULL,
    TrangThai   NVARCHAR(20)   NOT NULL CONSTRAINT DF_TAI_KHOAN_TrangThai DEFAULT (N'Hoạt động'),
    CONSTRAINT PK_TAI_KHOAN PRIMARY KEY CLUSTERED (MaTK),
    CONSTRAINT UQ_TAI_KHOAN_TenDangNhap UNIQUE (TenDangNhap),
    CONSTRAINT CK_TAI_KHOAN_ThongTin CHECK (LEN(TenDangNhap) > 0 AND LEN(MatKhauHash) > 0),
    CONSTRAINT CK_TAI_KHOAN_TrangThai CHECK (TrangThai IN (N'Hoạt động', N'Đã khóa')),
    CONSTRAINT CK_TAI_KHOAN_ChuSoHuu CHECK (
           (VaiTro = N'Hội viên' AND MaHV IS NOT NULL AND MaNV IS NULL)
        OR (VaiTro IN (N'Lễ tân', N'HLV', N'Quản lý chi nhánh', N'Giám đốc')
            AND MaNV IS NOT NULL AND MaHV IS NULL)
    )
);
GO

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
-- [SLICE 4 - TAI: HOA DON, CT_HOA_DON]
-- ----------------------------------------------------------------------------
-- HOA_DON giu TongTien de phuc vu giao dich va bao cao; SoTienThucTra la cot
-- tinh persisted. PK nonclustered de 05_partitions_indexes.sql co the tao
-- clustered index theo (NgayLap, MaHD) tren partition scheme.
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
GO

-- ThanhTien persisted de tranh tinh lai SoLuong * DonGiaBan cho moi truy van.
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
GO

-- Luu vet moi lan cong diem/hoan diem de mot hoa don khong bi ghi nhan lap.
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
GO

-- Moi hoi vien co toi da mot dong tong chi tieu cho moi thang lich.
-- De xet hang theo cua so 12 thang truot, trigger dung bang nay cho cac thang
-- tron ven va doi chieu HOA_DON trong thang bi cat tai moc 12 thang.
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
GO

-- Bang tong hop theo ngay lap va chi nhanh; chi gom hoa don da thanh toan.
-- Khi hoan tien, trigger tru lai so hoa don va cac gia tri tien tu dong.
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
GO


-- ----------------------------------------------------------------------------
-- [SLICE 2 - TUAN: DICH VU, SAN PHAM, TON KHO, THE KHO & DAT LICH PT] (TUAN-01)
-- Quyet dinh Vat ly ap dung (Chap09):
--   1. GOI_DICH_VU: Them UNIQUE(MaGoi, MaLoaiDV) de DANG_KY_GOI gan Composite FK.
--   2. DON_NHAP_HANG: Luu ThanhTien bang Computed Column PERSISTED (Chap09 B1.2)
--      + bo sung NgayNhap, MaNVNhap, GhiChu phuc vu doi soat kho.
--   3. LICH_SU_TON_KHO: Nang cap thanh The kho (Cardex) day du: ThoiDiem,
--      LoaiBienDong, SoLuongThayDoi, SoLuongSauBienDong, MaChungTu, MaNVThucHien, LyDo.
--   4. LICH_HEN_PT (2NF co kiem soat):
--      - Luu trung MaHV (Chap09 B5.3) + Composite FK (MaDK, MaHV) chong Insert Anomaly (RB09).
--      - Gop 1-1 DiemDanhGia & NhanXetHV (Chap09 B5.1) + CHECK rang buoc trang thai.
--      - Snapshot MaCongTacSnapshot & DonGiaHoaHongSnapshot (Chap09 B5.2 - VD5)
--        + Composite FK (MaCongTacSnapshot, MaCN) chong lech chi nhanh hoa hong.
-- ----------------------------------------------------------------------------

-- 1. LOAI_DICH_VU (Giu nguyen BCNF)
CREATE TABLE dbo.LOAI_DICH_VU (
    MaLoaiDV    VARCHAR(20)     NOT NULL,
    TenLoaiDV   NVARCHAR(100)   NOT NULL,
    CONSTRAINT PK_LOAI_DICH_VU PRIMARY KEY CLUSTERED (MaLoaiDV),
    CONSTRAINT UQ_LOAI_DICH_VU_Ten UNIQUE (TenLoaiDV)
);
GO

-- 2. GOI_DICH_VU (Giu nguyen BCNF + Composite UNIQUE phuc vu Tang 1 phong thu)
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
GO

-- 3. LOAI_SAN_PHAM (Giu nguyen BCNF)
CREATE TABLE dbo.LOAI_SAN_PHAM (
    MaLoaiSP    VARCHAR(20)     NOT NULL,
    TenLoaiSP   NVARCHAR(100)   NOT NULL,
    CONSTRAINT PK_LOAI_SAN_PHAM PRIMARY KEY CLUSTERED (MaLoaiSP),
    CONSTRAINT UQ_LOAI_SAN_PHAM_Ten UNIQUE (TenLoaiSP)
);
GO

-- 4. SAN_PHAM_BAN_LE (Giu nguyen BCNF)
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
GO

-- 5. TON_KHO (Giu nguyen BCNF - DV-03, DV-04)
CREATE TABLE dbo.TON_KHO (
    MaCN        VARCHAR(20)     NOT NULL,
    MaSP        VARCHAR(20)     NOT NULL,
    SoLuong     INT             NOT NULL CONSTRAINT DF_TON_KHO_SoLuong DEFAULT (0),
    TrangThai   NVARCHAR(30)    NOT NULL CONSTRAINT DF_TON_KHO_TrangThai DEFAULT (N'Đang bán'),
    NgayCapNhat DATETIME2(0)    NOT NULL CONSTRAINT DF_TON_KHO_NgayCapNhat DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_TON_KHO PRIMARY KEY CLUSTERED (MaCN, MaSP),
    CONSTRAINT CK_TON_KHO_SoLuong   CHECK (SoLuong >= 0),
    CONSTRAINT CK_TON_KHO_TrangThai CHECK (TrangThai IN (N'Đang bán', N'Ngừng bán', N'Hết hàng'))
);
GO

-- 6. DON_NHAP_HANG (2NF co kiem soat - Derived PERSISTED Column chong 100% di thuong)
CREATE TABLE dbo.DON_NHAP_HANG (
    MaDonNhap   VARCHAR(20)     NOT NULL,
    MaCN        VARCHAR(20)     NOT NULL,
    MaSP        VARCHAR(20)     NOT NULL,
    SoLuong     INT             NOT NULL,
    DonGia      DECIMAL(18, 2)  NOT NULL,
    ThanhTien   AS (CAST(SoLuong AS DECIMAL(18, 2)) * DonGia) PERSISTED,
    NgayNhap    DATETIME2(0)    NOT NULL CONSTRAINT DF_DON_NHAP_HANG_NgayNhap DEFAULT (SYSDATETIME()),
    MaNVNhap    VARCHAR(20)     NOT NULL,
    GhiChu      NVARCHAR(255)   NULL,
    CONSTRAINT PK_DON_NHAP_HANG PRIMARY KEY CLUSTERED (MaDonNhap),
    CONSTRAINT CK_DON_NHAP_HANG_SoLuong CHECK (SoLuong > 0),
    CONSTRAINT CK_DON_NHAP_HANG_DonGia  CHECK (DonGia >= 0)
);
GO

-- 7. LICH_SU_TON_KHO (Giu nguyen BCNF - The kho Cardex day du >= 80.000 dong)
CREATE TABLE dbo.LICH_SU_TON_KHO (
    MaLSTK              BIGINT IDENTITY(1, 1) NOT NULL,
    MaCN                VARCHAR(20)           NOT NULL,
    MaSP                VARCHAR(20)           NOT NULL,
    ThoiDiem            DATETIME2(0)          NOT NULL CONSTRAINT DF_LSTK_ThoiDiem DEFAULT (SYSDATETIME()),
    LoaiBienDong        NVARCHAR(20)          NOT NULL,
    SoLuongThayDoi      INT                   NOT NULL,   -- Duong khi nhap/hoan, am khi xuat
    SoLuongSauBienDong  INT                   NOT NULL,   -- Ton kho tuc thoi sau bien dong
    MaChungTu           VARCHAR(30)           NULL,       -- MaDonNhap hoac MaHD
    MaNVThucHien        VARCHAR(20)           NULL,
    LyDo                NVARCHAR(255)         NULL,
    CONSTRAINT PK_LICH_SU_TON_KHO PRIMARY KEY CLUSTERED (MaLSTK),
    CONSTRAINT CK_LSTK_LoaiBienDong       CHECK (LoaiBienDong IN (N'Nhập kho', N'Xuất bán', N'Hoàn trả', N'Điều chỉnh')),
    CONSTRAINT CK_LSTK_SoLuongThayDoi     CHECK (SoLuongThayDoi <> 0),
    CONSTRAINT CK_LSTK_SoLuongSauBienDong CHECK (SoLuongSauBienDong >= 0)
);
GO

-- 8. LICH_HEN_PT (2NF co kiem soat: Gop 1-1 Danh gia + MaHV + Snapshot VD5)
-- RB09, RB11, RB17, RB19, RB20, RB23, RB24, RB25, RB26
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
GO

-- ============================================================================
-- PHAN B: KHOA NGOAI & COMPOSITE FOREIGN KEYS (TANG 1 PHONG THU DI THUONG)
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
ALTER TABLE dbo.TAI_KHOAN ADD CONSTRAINT FK_TAI_KHOAN_HV
    FOREIGN KEY (MaHV) REFERENCES dbo.HOI_VIEN (MaHV) ON DELETE NO ACTION;
ALTER TABLE dbo.TAI_KHOAN ADD CONSTRAINT FK_TAI_KHOAN_NV
    FOREIGN KEY (MaNV) REFERENCES dbo.NHAN_VIEN (MaNV) ON DELETE NO ACTION;
GO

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

-- ----------------------------------------------------------------------------
-- [SLICE 4 - TAI: FOREIGN KEYS]
-- ----------------------------------------------------------------------------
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

IF OBJECT_ID(N'dbo.LICH_SU_CONG_TAC', N'U') IS NOT NULL
BEGIN
ALTER TABLE dbo.HOA_DON
    ADD CONSTRAINT FK_HOA_DON_CONG_TAC_LAP
    FOREIGN KEY (MaCongTacLap, MaNVLap, MaCN)
    REFERENCES dbo.LICH_SU_CONG_TAC (MaCongTac, MaNV, MaCN);
END;

IF OBJECT_ID(N'dbo.CHI_NHANH', N'U') IS NOT NULL
BEGIN
    ALTER TABLE dbo.THONG_KE_DOANH_THU_NGAY
        ADD CONSTRAINT FK_TKDT_NGAY_CHI_NHANH
        FOREIGN KEY (MaCN) REFERENCES dbo.CHI_NHANH (MaCN);
END;
GO

IF OBJECT_ID(N'dbo.HOI_VIEN', N'U') IS NOT NULL
BEGIN
    ALTER TABLE dbo.CHI_TIEU_THANG_HOI_VIEN
        ADD CONSTRAINT FK_CTHV_HOI_VIEN
        FOREIGN KEY (MaHV) REFERENCES dbo.HOI_VIEN (MaHV);
END;
GO

IF OBJECT_ID(N'dbo.HOA_DON', N'U') IS NOT NULL
BEGIN
    ALTER TABLE dbo.LICH_SU_DIEM_HANG
        ADD CONSTRAINT FK_LSDH_HOA_DON FOREIGN KEY (MaHD) REFERENCES dbo.HOA_DON (MaHD);
END;

IF OBJECT_ID(N'dbo.HOI_VIEN', N'U') IS NOT NULL
BEGIN
    ALTER TABLE dbo.LICH_SU_DIEM_HANG
        ADD CONSTRAINT FK_LSDH_HOI_VIEN FOREIGN KEY (MaHV) REFERENCES dbo.HOI_VIEN (MaHV);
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

-- DV-07: Don nhap hang & The kho phai thuoc cap (MaCN, MaSP) dang co o TON_KHO
ALTER TABLE dbo.DON_NHAP_HANG
    ADD CONSTRAINT FK_DON_NHAP_HANG_TON_KHO
    FOREIGN KEY (MaCN, MaSP) REFERENCES dbo.TON_KHO (MaCN, MaSP);

ALTER TABLE dbo.LICH_SU_TON_KHO
    ADD CONSTRAINT FK_LICH_SU_TON_KHO_TON_KHO
    FOREIGN KEY (MaCN, MaSP) REFERENCES dbo.TON_KHO (MaCN, MaSP);

-- Cross-slice FKs & Composite FKs (tu dong gan khi Slice 1 & Slice 3 da tao bang)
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

-- Tang 1 chong Insert/Update Anomaly cho RB09:
-- Composite FK (MaDK, MaHV) -> DANG_KY_GOI(MaDK, MaHV) dam bao HV dat lich dung la chu goi!
IF OBJECT_ID(N'dbo.DANG_KY_GOI', N'U') IS NOT NULL
BEGIN
    ALTER TABLE dbo.LICH_HEN_PT
        ADD CONSTRAINT FK_LICH_HEN_PT_DANG_KY_GOI_HV
        FOREIGN KEY (MaDK, MaHV) REFERENCES dbo.DANG_KY_GOI (MaDK, MaHV);
END;

-- Tang 1 chong lech chi nhanh hoa hong (VD5):
-- Composite FK (MaCongTacSnapshot, MaCN) -> LICH_SU_CONG_TAC(MaCongTac, MaCN)
IF OBJECT_ID(N'dbo.LICH_SU_CONG_TAC', N'U') IS NOT NULL
BEGIN
    ALTER TABLE dbo.LICH_HEN_PT
        ADD CONSTRAINT FK_LICH_HEN_PT_LSCT_SNAPSHOT
        FOREIGN KEY (MaCongTacSnapshot, MaCN) REFERENCES dbo.LICH_SU_CONG_TAC (MaCongTac, MaCN);
END;
GO
