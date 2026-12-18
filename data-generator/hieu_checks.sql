-- Phần kiểm tra cho seed_member_hr.py. Dùng output/<target>/validate_integrity.sql để chạy riêng.
-- Các cột chung vừa được so sánh hai chiều. Kiểm tra nghiệp vụ trên bản vật lý.
INSERT @audit SELECT N'Khóa ngoại chi nhánh và loại dịch vụ', COUNT_BIG(*)
FROM dbo.DICH_VU_CHI_NHANH AS d
LEFT JOIN dbo.CHI_NHANH AS c ON c.MaCN = d.MaCN
LEFT JOIN dbo.LOAI_DICH_VU AS l ON l.MaLoaiDV = d.MaLoaiDV
WHERE c.MaCN IS NULL OR l.MaLoaiDV IS NULL;

INSERT @audit SELECT N'Khóa ngoại nhân viên và chi nhánh công tác', COUNT_BIG(*)
FROM dbo.LICH_SU_CONG_TAC AS c
LEFT JOIN dbo.NHAN_VIEN AS n ON n.MaNV = c.MaNV
LEFT JOIN dbo.CHI_NHANH AS b ON b.MaCN = c.MaCN
WHERE n.MaNV IS NULL OR b.MaCN IS NULL;

INSERT @audit SELECT N'Nhân viên, lương và hoa hồng hợp lệ', COUNT_BIG(*)
FROM dbo.LICH_SU_LUONG AS l
LEFT JOIN dbo.NHAN_VIEN AS n ON n.MaNV = l.MaNV
WHERE n.MaNV IS NULL OR l.LuongCoBan < 0 OR l.DonGiaHoaHongPT < 0;

-- So sánh cả hai đầu thời gian làm việc và tất cả ranh giới ở giữa.
;WITH Khoang AS (
    SELECT MaNV, TuLuc, DenLuc, 1 AS Loai FROM dbo.LICH_SU_CONG_TAC
    UNION ALL
    SELECT MaNV, TuLuc, DenLuc, 2 FROM dbo.LICH_SU_LUONG
), KeTiep AS (
    SELECT MaNV, TuLuc, DenLuc, Loai,
        ROW_NUMBER() OVER (PARTITION BY MaNV, Loai ORDER BY TuLuc) AS STT,
        LEAD(TuLuc) OVER (PARTITION BY MaNV, Loai ORDER BY TuLuc) AS Tiep
    FROM Khoang
)
INSERT @audit SELECT N'Công tác và lương phủ đủ thời gian, không trống hoặc trùng', COUNT_BIG(*)
FROM KeTiep AS k JOIN dbo.NHAN_VIEN AS n ON n.MaNV = k.MaNV
WHERE (k.DenLuc IS NOT NULL AND k.TuLuc >= k.DenLuc)
   OR (k.STT = 1 AND k.TuLuc <> n.ThoiDiemVaoLam)
   OR (k.Tiep IS NOT NULL AND (k.DenLuc IS NULL OR k.Tiep <> k.DenLuc))
   OR (k.Tiep IS NULL AND (k.DenLuc <> n.ThoiDiemNghiViec
       OR (k.DenLuc IS NULL AND n.ThoiDiemNghiViec IS NOT NULL)
       OR (k.DenLuc IS NOT NULL AND n.ThoiDiemNghiViec IS NULL)));

INSERT @audit SELECT N'Nhân viên có đủ lịch sử và đúng chức vụ cuối', COUNT_BIG(*)
FROM dbo.NHAN_VIEN AS n
WHERE NOT EXISTS (SELECT 1 FROM dbo.LICH_SU_CONG_TAC AS c
    WHERE c.MaNV = n.MaNV AND c.ChucVu = n.ChucVu AND c.DenLuc IS NULL)
   OR NOT EXISTS (SELECT 1 FROM dbo.LICH_SU_LUONG AS l WHERE l.MaNV = n.MaNV AND l.DenLuc IS NULL);

INSERT @audit SELECT N'Không trùng quản lý trong cùng chi nhánh', COUNT_BIG(*)
FROM dbo.LICH_SU_CONG_TAC AS a JOIN dbo.LICH_SU_CONG_TAC AS b
  ON a.MaCN = b.MaCN AND a.MaCongTac < b.MaCongTac
 AND (a.DenLuc IS NULL OR b.TuLuc < a.DenLuc)
 AND (b.DenLuc IS NULL OR a.TuLuc < b.DenLuc)
WHERE a.ChucVu = N'Quản lý chi nhánh' AND b.ChucVu = N'Quản lý chi nhánh';

INSERT @audit SELECT N'Mỗi chi nhánh có quản lý và dịch vụ PT hiện hành', COUNT_BIG(*)
FROM dbo.CHI_NHANH AS c
WHERE NOT EXISTS (SELECT 1 FROM dbo.LICH_SU_CONG_TAC AS l WHERE l.MaCN = c.MaCN
    AND l.ChucVu = N'Quản lý chi nhánh' AND l.DenLuc IS NULL)
   OR NOT EXISTS (SELECT 1 FROM dbo.DICH_VU_CHI_NHANH AS d JOIN dbo.LOAI_DICH_VU AS t
    ON t.MaLoaiDV = d.MaLoaiDV WHERE d.MaCN = c.MaCN AND t.TenLoaiDV = N'PT 1-1' AND d.DenLuc IS NULL);

INSERT @audit SELECT N'Không trùng thời gian cung cấp dịch vụ', COUNT_BIG(*)
FROM dbo.DICH_VU_CHI_NHANH AS a JOIN dbo.DICH_VU_CHI_NHANH AS b
  ON a.MaCN = b.MaCN AND a.MaLoaiDV = b.MaLoaiDV AND a.MaCungCap < b.MaCungCap
 AND (a.DenLuc IS NULL OR b.TuLuc < a.DenLuc)
 AND (b.DenLuc IS NULL OR a.TuLuc < b.DenLuc);

INSERT @audit SELECT N'Đã tạo đúng 800 lượt điều chuyển', ABS(COUNT_BIG(*) - 800)
FROM dbo.LICH_SU_CONG_TAC AS a JOIN dbo.LICH_SU_CONG_TAC AS b
  ON a.MaNV = b.MaNV AND a.DenLuc = b.TuLuc AND a.MaCN <> b.MaCN;

INSERT @audit SELECT N'Hội viên không trùng SĐT hoặc CCCD',
    (COUNT_BIG(*) - COUNT_BIG(DISTINCT SDT)) + (COUNT_BIG(*) - COUNT_BIG(DISTINCT CCCD))
FROM dbo.HOI_VIEN;

-- Trạng thái ban đầu, trước khi nhóm nạp hóa đơn và tính Loyalty.
INSERT @audit SELECT N'Hạng, điểm, chi tiêu và ngày đăng ký ban đầu', COUNT_BIG(*)
FROM dbo.HOI_VIEN AS h
LEFT JOIN dbo.HANG_HOI_VIEN AS g ON h.MaHang = g.MaHang
WHERE g.MaHang IS NULL OR g.TenHang <> N'Silver' OR h.DiemLoyalty <> 0
   OR h.ChiTieu12ThangHienTai <> 0 OR h.NgaySinh >= h.NgayDangKy;

INSERT @audit SELECT N'Chủ tài khoản, vai trò và trạng thái', COUNT_BIG(*)
FROM dbo.TAI_KHOAN AS t
LEFT JOIN dbo.HOI_VIEN AS h ON h.MaHV = t.MaHV
LEFT JOIN dbo.NHAN_VIEN AS n ON n.MaNV = t.MaNV
WHERE (t.TrangThai = N'Đã khóa' AND t.MatKhauHash <> '!SEED_DISABLED!')
   OR (t.TrangThai = N'Hoạt động' AND (t.MatKhauHash NOT LIKE 'pbkdf2[_]sha256$600000$%'
       OR LEN(t.MatKhauHash) <> 98 OR (t.MaHV IS NOT NULL AND h.TrangThai <> N'Hoạt động')))
   OR (t.VaiTro = N'Hội viên' AND (h.MaHV IS NULL OR t.MaNV IS NOT NULL))
   OR (t.VaiTro <> N'Hội viên' AND (n.MaNV IS NULL OR t.MaHV IS NOT NULL
       OR (t.VaiTro <> N'Giám đốc' AND t.VaiTro <> n.ChucVu)));

INSERT @audit SELECT N'Mỗi hội viên có đúng một tài khoản mẫu', COUNT_BIG(*)
FROM (SELECT h.MaHV FROM dbo.HOI_VIEN AS h
    LEFT JOIN dbo.TAI_KHOAN AS t ON t.MaHV = h.MaHV
    GROUP BY h.MaHV HAVING COUNT_BIG(*) <> 1 OR MAX(CASE WHEN t.MaHV IS NULL THEN 1 ELSE 0 END) = 1
) AS sai;

INSERT @audit SELECT N'Sức chứa 150–300 và giờ mở cửa hợp lệ', COUNT_BIG(*)
FROM dbo.CHI_NHANH WHERE SucChuaToiDa NOT BETWEEN 150 AND 300 OR GioMoCua >= GioDongCua;

INSERT @audit SELECT N'Email hội viên đầy đủ và duy nhất', COUNT_BIG(*) -
    COUNT_BIG(DISTINCT NULLIF(LOWER(LTRIM(RTRIM(Email))), N''))
FROM dbo.HOI_VIEN;

INSERT @audit SELECT N'Cơ cấu 220 HLV, 96 lễ tân, 72 bán hàng, 12 quản lý',
    ABS(SUM(CASE WHEN ChucVu = N'HLV' THEN 1 ELSE 0 END) - 220) +
    ABS(SUM(CASE WHEN ChucVu = N'Lễ tân' THEN 1 ELSE 0 END) - 96) +
    ABS(SUM(CASE WHEN ChucVu = N'Nhân viên bán hàng' THEN 1 ELSE 0 END) - 72) +
    ABS(SUM(CASE WHEN ChucVu = N'Quản lý chi nhánh' THEN 1 ELSE 0 END) - 12)
FROM dbo.NHAN_VIEN;

INSERT @audit SELECT N'Đúng 40 lượt HLV chuyển chi nhánh giữa tháng, mỗi người một lượt',
    ABS(COUNT_BIG(*) - 40) + ABS(COUNT_BIG(DISTINCT a.MaNV) - 40)
FROM dbo.LICH_SU_CONG_TAC AS a JOIN dbo.LICH_SU_CONG_TAC AS b
    ON a.MaNV = b.MaNV AND a.DenLuc = b.TuLuc AND a.MaCN <> b.MaCN
WHERE a.ChucVu = N'HLV' AND b.ChucVu = N'HLV' AND DAY(b.TuLuc) <> 1;

INSERT @audit SELECT N'VĐ5 · 40 HLV chuyển ngày 15/06 và tăng đơn giá ngày 20/06/2026',
    ABS(COUNT_BIG(DISTINCT a.MaNV) - 40)
FROM dbo.LICH_SU_CONG_TAC AS a JOIN dbo.LICH_SU_CONG_TAC AS b
    ON a.MaNV = b.MaNV AND a.DenLuc = b.TuLuc AND a.MaCN <> b.MaCN
JOIN dbo.LICH_SU_LUONG AS p ON p.MaNV = a.MaNV AND p.TuLuc < b.TuLuc
JOIN dbo.LICH_SU_LUONG AS l ON l.MaNV = p.MaNV AND l.TuLuc = p.DenLuc
WHERE a.ChucVu = N'HLV' AND b.ChucVu = N'HLV' AND b.TuLuc = '2026-06-15T00:00:00'
  AND l.TuLuc = '2026-06-20T00:00:00' AND (b.DenLuc IS NULL OR l.TuLuc < b.DenLuc)
  AND p.DonGiaHoaHongPT > 0 AND l.DonGiaHoaHongPT > p.DonGiaHoaHongPT;

INSERT @audit SELECT N'5 tài khoản hoạt động, đủ 5 vai trò và đúng hồ sơ',
    ABS(COUNT_BIG(*) - 5) + ABS(COUNT_BIG(DISTINCT VaiTro) - 5) +
    ABS(COUNT_BIG(CASE
        WHEN TenDangNhap = N'hv000001' AND VaiTro = N'Hội viên' AND MaHV = 'HV000001' THEN 1
        WHEN TenDangNhap = N'nv0229' AND VaiTro = N'Lễ tân' AND MaNV = 'NV0229' THEN 1
        WHEN TenDangNhap = N'nv0001' AND VaiTro = N'HLV' AND MaNV = 'NV0001' THEN 1
        WHEN TenDangNhap = N'nv0218' AND VaiTro = N'Quản lý chi nhánh' AND MaNV = 'NV0218' THEN 1
        WHEN TenDangNhap = N'gd0001' AND VaiTro = N'Giám đốc' AND MaNV = 'NV0217' THEN 1
    END) - 5)
FROM dbo.TAI_KHOAN WHERE TrangThai = N'Hoạt động';
