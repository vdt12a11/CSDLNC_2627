-- ============================================================================
-- 06_views_security.sql | HIEU-01 | Chap09, bước 4. Chạy bằng tài khoản triển khai.
-- Mỗi người dùng DB được thêm vào đúng một role và có TenDangNhap = USER_NAME().
-- VaiTro trong TAI_KHOAN không tự cấp quyền SQL. Các view và bảng đều do dbo sở hữu.
-- ============================================================================
USE FitLifeHub_Physical_New;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF DATABASE_PRINCIPAL_ID(N'Role_HoiVien') IS NULL CREATE ROLE Role_HoiVien AUTHORIZATION dbo;
IF DATABASE_PRINCIPAL_ID(N'Role_LeTan') IS NULL CREATE ROLE Role_LeTan AUTHORIZATION dbo;
IF DATABASE_PRINCIPAL_ID(N'Role_HLV') IS NULL CREATE ROLE Role_HLV AUTHORIZATION dbo;
IF DATABASE_PRINCIPAL_ID(N'Role_QuanLyCN') IS NULL CREATE ROLE Role_QuanLyCN AUTHORIZATION dbo;
IF DATABASE_PRINCIPAL_ID(N'Role_GiamDoc') IS NULL CREATE ROLE Role_GiamDoc AUTHORIZATION dbo;
GO

-- View nội bộ. Tài khoản bị khóa hoặc nhân viên hết thời gian công tác không có
-- dữ liệu cá nhân. Giám đốc là vai trò truy cập cấp công ty, không phải chức vụ ở CN.
CREATE OR ALTER VIEW dbo.v_NS_NguoiDungHienTai
AS
SELECT tk.VaiTro, tk.MaHV, tk.MaNV, c.MaCN
FROM dbo.TAI_KHOAN AS tk
LEFT JOIN dbo.NHAN_VIEN AS nv ON nv.MaNV = tk.MaNV
LEFT JOIN dbo.LICH_SU_CONG_TAC AS c ON c.MaNV = nv.MaNV
    AND c.TuLuc <= SYSDATETIME() AND (c.DenLuc IS NULL OR SYSDATETIME() < c.DenLuc)
WHERE tk.TenDangNhap = USER_NAME() AND tk.TrangThai = N'Hoạt động'
  AND (tk.VaiTro = N'Hội viên' OR (
       nv.ThoiDiemVaoLam <= SYSDATETIME()
       AND (nv.ThoiDiemNghiViec IS NULL OR SYSDATETIME() < nv.ThoiDiemNghiViec)
       AND (tk.VaiTro = N'Giám đốc' OR tk.VaiTro = c.ChucVu)
  ));
GO

-- Danh mục dùng chung, kể cả chi nhánh chưa công bố dịch vụ.
CREATE OR ALTER VIEW dbo.v_ChiNhanh_DichVu
AS
SELECT cn.MaCN, cn.TenCN, cn.DiaChi, cn.SDT, cn.GioMoCua, cn.GioDongCua,
       dv.MaLoaiDV, ld.TenLoaiDV
FROM dbo.CHI_NHANH AS cn
LEFT JOIN dbo.DICH_VU_CHI_NHANH AS dv ON dv.MaCN = cn.MaCN
    AND dv.TuLuc <= SYSDATETIME() AND (dv.DenLuc IS NULL OR SYSDATETIME() < dv.DenLuc)
LEFT JOIN dbo.LOAI_DICH_VU AS ld ON ld.MaLoaiDV = dv.MaLoaiDV
WHERE cn.TrangThai = N'Hoạt động';
GO

CREATE OR ALTER VIEW dbo.v_HoiVien_CaNhan
AS
SELECT hv.MaHV, hv.HoTen, hv.SDT, hv.Email, hv.GioiTinh, hv.NgaySinh, hv.NgayDangKy,
       hv.TrangThai, hv.DiemLoyalty, hv.ChiTieu12ThangHienTai, h.TenHang
FROM dbo.HOI_VIEN AS hv
JOIN dbo.HANG_HOI_VIEN AS h ON h.MaHang = hv.MaHang
JOIN dbo.v_NS_NguoiDungHienTai AS me ON me.MaHV = hv.MaHV
WHERE me.VaiTro = N'Hội viên';
GO

-- Lễ tân tra cứu toàn chuỗi theo mã/SĐT. Không trả về CCCD trong kết quả tra cứu.
CREATE OR ALTER VIEW dbo.v_LeTan_HoiVien
AS
SELECT MaHV, HoTen, SDT, Email, GioiTinh, NgaySinh, NgayDangKy, TrangThai,
       DiemLoyalty, MaHang
FROM dbo.HOI_VIEN
WHERE EXISTS (SELECT 1 FROM dbo.v_NS_NguoiDungHienTai WHERE VaiTro = N'Lễ tân')
WITH CHECK OPTION;
GO

-- Giữ giao diện INSERT của ứng dụng. SELECT trên view đăng ký luôn trả 0 dòng,
-- kể cả khi lễ tân có quyền đọc view. Hồ sơ tra cứu dùng v_LeTan_HoiVien (không CCCD).
CREATE OR ALTER VIEW dbo.v_LeTan_DangKy
AS
SELECT MaHV, HoTen, SDT, Email, CCCD, GioiTinh, NgaySinh
FROM dbo.HOI_VIEN
WHERE 1 = 0;
GO

-- Kiểm tra đúng người đang đăng nhập trước khi chèn. Không nhận điểm, hạng,
-- ngày đăng ký hay trạng thái từ giao diện. Hỗ trợ nhiều hội viên cùng một lệnh.
CREATE OR ALTER TRIGGER dbo.TRG_LeTan_DangKy
ON dbo.v_LeTan_DangKy
INSTEAD OF INSERT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.v_NS_NguoiDungHienTai WHERE VaiTro = N'Lễ tân')
        THROW 51314, N'Tài khoản lễ tân không hoạt động hoặc không còn công tác.', 1;

    INSERT dbo.HOI_VIEN (MaHV, HoTen, SDT, Email, CCCD, GioiTinh, NgaySinh)
    SELECT MaHV, HoTen, SDT, Email, CCCD, GioiTinh, NgaySinh
    FROM inserted;
END;
GO

CREATE OR ALTER VIEW dbo.v_HLV_LichDay
AS
SELECT h.MaLich, h.MaCN, h.MaHV, hv.HoTen, h.BatDau, h.KetThuc, h.TrangThai
FROM dbo.LICH_HEN_PT AS h
JOIN dbo.v_NS_NguoiDungHienTai AS me ON me.MaNV = h.MaHLV
JOIN dbo.HOI_VIEN AS hv ON hv.MaHV = h.MaHV
WHERE me.VaiTro = N'HLV';
GO

CREATE OR ALTER VIEW dbo.v_QuanLyCN_NhanSu
AS
SELECT c.MaCN, c.MaNV, nv.HoTen, nv.SDT, c.ChucVu, c.TuLuc
FROM dbo.LICH_SU_CONG_TAC AS c
JOIN dbo.NHAN_VIEN AS nv ON nv.MaNV = c.MaNV
JOIN dbo.v_NS_NguoiDungHienTai AS me ON me.MaCN = c.MaCN
WHERE me.VaiTro = N'Quản lý chi nhánh'
  AND c.TuLuc <= SYSDATETIME() AND (c.DenLuc IS NULL OR SYSDATETIME() < c.DenLuc)
  AND nv.ThoiDiemVaoLam <= SYSDATETIME()
  AND (nv.ThoiDiemNghiViec IS NULL OR SYSDATETIME() < nv.ThoiDiemNghiViec);
GO

-- Báo cáo cấp công ty. Ghép hai lịch sử theo cùng thời điểm để không nhân dòng.
CREATE OR ALTER VIEW dbo.v_GiamDoc_NhanSuLuong
AS
SELECT c.MaCN, n.MaNV, n.HoTen, c.ChucVu, l.LuongCoBan, l.DonGiaHoaHongPT
FROM dbo.NHAN_VIEN AS n
JOIN dbo.LICH_SU_CONG_TAC AS c ON c.MaNV = n.MaNV
LEFT JOIN dbo.LICH_SU_LUONG AS l ON l.MaNV = n.MaNV
    AND l.TuLuc <= SYSDATETIME() AND (l.DenLuc IS NULL OR SYSDATETIME() < l.DenLuc)
WHERE c.TuLuc <= SYSDATETIME() AND (c.DenLuc IS NULL OR SYSDATETIME() < c.DenLuc)
  AND n.ThoiDiemVaoLam <= SYSDATETIME()
  AND (n.ThoiDiemNghiViec IS NULL OR SYSDATETIME() < n.ThoiDiemNghiViec)
  AND EXISTS (SELECT 1 FROM dbo.v_NS_NguoiDungHienTai WHERE VaiTro = N'Giám đốc');
GO

-- Thu hồi các quyền trực tiếp của 5 role trên bảng của Hiếu. Không thay đổi public
-- hay quyền do nhóm khác cấp trên SP. Tuyệt đối không cấp SELECT vào MatKhauHash.
REVOKE SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.HOI_VIEN
    FROM Role_HoiVien, Role_LeTan, Role_HLV, Role_QuanLyCN, Role_GiamDoc;
REVOKE SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.NHAN_VIEN
    FROM Role_HoiVien, Role_LeTan, Role_HLV, Role_QuanLyCN, Role_GiamDoc;
REVOKE SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.LICH_SU_CONG_TAC
    FROM Role_HoiVien, Role_LeTan, Role_HLV, Role_QuanLyCN, Role_GiamDoc;
REVOKE SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.LICH_SU_LUONG
    FROM Role_HoiVien, Role_LeTan, Role_HLV, Role_QuanLyCN, Role_GiamDoc;
REVOKE SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.CHI_NHANH
    FROM Role_HoiVien, Role_LeTan, Role_HLV, Role_QuanLyCN, Role_GiamDoc;
REVOKE SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.DICH_VU_CHI_NHANH
    FROM Role_HoiVien, Role_LeTan, Role_HLV, Role_QuanLyCN, Role_GiamDoc;
REVOKE INSERT, UPDATE, DELETE ON OBJECT::dbo.HANG_HOI_VIEN
    FROM Role_HoiVien, Role_LeTan, Role_HLV, Role_QuanLyCN, Role_GiamDoc;
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.TAI_KHOAN
    TO Role_HoiVien, Role_LeTan, Role_HLV, Role_QuanLyCN, Role_GiamDoc;

GRANT SELECT ON OBJECT::dbo.v_ChiNhanh_DichVu
    TO Role_HoiVien, Role_LeTan, Role_HLV, Role_QuanLyCN, Role_GiamDoc;
GRANT SELECT ON OBJECT::dbo.HANG_HOI_VIEN
    TO Role_HoiVien, Role_LeTan, Role_HLV, Role_QuanLyCN, Role_GiamDoc;

GRANT SELECT ON OBJECT::dbo.v_HoiVien_CaNhan TO Role_HoiVien;
GRANT SELECT ON OBJECT::dbo.v_LeTan_HoiVien TO Role_LeTan;
GRANT UPDATE (HoTen, SDT, Email, GioiTinh, NgaySinh) ON OBJECT::dbo.v_LeTan_HoiVien TO Role_LeTan;
GRANT SELECT, INSERT ON OBJECT::dbo.v_LeTan_DangKy TO Role_LeTan;
GRANT SELECT ON OBJECT::dbo.v_HLV_LichDay TO Role_HLV;
GRANT SELECT ON OBJECT::dbo.v_QuanLyCN_NhanSu TO Role_QuanLyCN;
GRANT SELECT ON OBJECT::dbo.v_GiamDoc_NhanSuLuong TO Role_GiamDoc;
GO

-- Cấp quyền sau khi tạo role. Bản HIEU-01 có thể chạy 06 trước khi cài 04.
IF OBJECT_ID(N'dbo.usp_DieuChuyenNhanSu', N'P') IS NOT NULL
    GRANT EXECUTE ON OBJECT::dbo.usp_DieuChuyenNhanSu TO Role_QuanLyCN, Role_GiamDoc;
IF OBJECT_ID(N'dbo.usp_TinhHoaHongVaHieuSuatPT', N'P') IS NOT NULL
    GRANT EXECUTE ON OBJECT::dbo.usp_TinhHoaHongVaHieuSuatPT TO Role_QuanLyCN, Role_GiamDoc;
IF OBJECT_ID(N'dbo.usp_XetLaiHangHoiVienHangNgay', N'P') IS NOT NULL
    GRANT EXECUTE ON OBJECT::dbo.usp_XetLaiHangHoiVienHangNgay TO Role_GiamDoc;
IF OBJECT_ID(N'dbo.usp_DongBoChucVuDenHan', N'P') IS NOT NULL
    GRANT EXECUTE ON OBJECT::dbo.usp_DongBoChucVuDenHan TO Role_GiamDoc;
GO

-- Báo cáo doanh thu theo ngày/chi nhánh. Giữ tổng tiền và giảm giá riêng trong
-- indexed view; phép trừ được tính ở truy vấn bên ngoài để SQL Server tạo index ổn định.
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.v_DoanhThuChiNhanhNgay') AND name = N'IX_v_DoanhThuChiNhanhNgay')
    DROP INDEX IX_v_DoanhThuChiNhanhNgay ON dbo.v_DoanhThuChiNhanhNgay;
GO
CREATE OR ALTER VIEW dbo.v_DoanhThuChiNhanhNgay
WITH SCHEMABINDING
AS
    SELECT CONVERT(date, hd.NgayLap) AS Ngay,
           hd.MaCN,
           COUNT_BIG(*) AS SoHoaDon,
           SUM(hd.TongTien) AS TongTienHang,
           SUM(hd.GiamGia) AS TongGiamGia
    FROM dbo.HOA_DON AS hd
    WHERE hd.TrangThai = N'Đã thanh toán'
    GROUP BY CONVERT(date, hd.NgayLap), hd.MaCN;
GO
CREATE UNIQUE CLUSTERED INDEX IX_v_DoanhThuChiNhanhNgay
    ON dbo.v_DoanhThuChiNhanhNgay (Ngay, MaCN);
GO
-- SELECT Ngay, MaCN,
--        CAST(TongTienHang AS DECIMAL(19,2)) - CAST(TongGiamGia AS DECIMAL(19,2)) AS DoanhThuThucTra
-- FROM dbo.v_DoanhThuChiNhanhNgay WITH (NOEXPAND);
