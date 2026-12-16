-- Phần kiểm tra cho generate_hieu.py. Dùng output/<target>/validate_integrity.sql để chạy riêng.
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

INSERT @audit SELECT N'Chủ tài khoản, vai trò và trạng thái khóa', COUNT_BIG(*)
FROM dbo.TAI_KHOAN AS t
LEFT JOIN dbo.HOI_VIEN AS h ON h.MaHV = t.MaHV
LEFT JOIN dbo.NHAN_VIEN AS n ON n.MaNV = t.MaNV
WHERE t.TrangThai <> N'Đã khóa' OR t.MatKhauHash <> '!SEED_DISABLED!'
   OR (t.VaiTro = N'Hội viên' AND (h.MaHV IS NULL OR t.MaNV IS NOT NULL))
   OR (t.VaiTro <> N'Hội viên' AND (n.MaNV IS NULL OR t.MaHV IS NOT NULL
       OR (t.VaiTro <> N'Giám đốc' AND t.VaiTro <> n.ChucVu)));

INSERT @audit SELECT N'Mỗi hội viên có đúng một tài khoản mẫu', COUNT_BIG(*)
FROM (SELECT h.MaHV FROM dbo.HOI_VIEN AS h
    LEFT JOIN dbo.TAI_KHOAN AS t ON t.MaHV = h.MaHV
    GROUP BY h.MaHV HAVING COUNT_BIG(*) <> 1 OR MAX(CASE WHEN t.MaHV IS NULL THEN 1 ELSE 0 END) = 1
) AS sai;
