-- Kiểm tra tháng thật trước khi đo. Chạy riêng, không dùng kết quả IO của file này.
SET NOCOUNT ON;
DECLARE @Thang int=6,@Nam int=2026;
DECLARE @Dau datetime2(0)=DATEFROMPARTS(@Nam,@Thang,1);
DECLARE @Sau datetime2(0)=DATEADD(MONTH,1,@Dau);
DECLARE @Goc TABLE (MaHLV varchar(20), MaCN varchar(20), SoBuoi bigint, HoaHong decimal(38,2),
                    SoDanhGia bigint,DiemTB decimal(38,6));
DECLARE @Snap TABLE (MaHLV varchar(20), MaCN varchar(20), SoBuoi bigint, HoaHong decimal(38,2),
                     SoDanhGia bigint,DiemTB decimal(38,6));
DECLARE @Sai TABLE (MaLich bigint,SoKhop bigint,Sai int);
INSERT @Sai
SELECT h.MaLich,COUNT_BIG(*),
       MAX(CASE WHEN c.MaCN=h.MaCN AND c.MaCongTac=h.MaCongTacSnapshot
            AND l.DonGiaHoaHongPT=h.DonGiaHoaHongSnapshot THEN 0 ELSE 1 END)
FROM dbo.LICH_HEN_PT h
LEFT JOIN dbo.LICH_SU_CONG_TAC c ON c.MaNV=h.MaHLV AND c.ChucVu=N'HLV'
  AND c.TuLuc<=h.BatDau AND (c.DenLuc IS NULL OR h.KetThuc<=c.DenLuc)
LEFT JOIN dbo.LICH_SU_LUONG l ON l.MaNV=h.MaHLV
  AND l.TuLuc<=h.BatDau AND (l.DenLuc IS NULL OR h.BatDau<l.DenLuc)
WHERE h.TrangThai=N'Đã hoàn thành' AND h.BatDau>=@Dau AND h.BatDau<@Sau
GROUP BY h.MaLich
HAVING COUNT_BIG(*)<>1 OR MAX(CASE WHEN c.MaCN=h.MaCN AND c.MaCongTac=h.MaCongTacSnapshot
            AND l.DonGiaHoaHongPT=h.DonGiaHoaHongSnapshot THEN 0 ELSE 1 END)<>0;
IF EXISTS (SELECT 1 FROM @Sai)
BEGIN
    SELECT TOP (100) * FROM @Sai ORDER BY MaLich;
    THROW 51802,N'Kiểm tra các lịch thiếu, trùng hoặc sai căn cứ lịch sử.',1;
END;
INSERT @Goc
SELECT h.MaHLV,c.MaCN,COUNT_BIG(*),SUM(l.DonGiaHoaHongPT),
       COUNT_BIG(h.DiemDanhGia),AVG(CONVERT(decimal(9,2),h.DiemDanhGia))
FROM dbo.LICH_HEN_PT h
JOIN dbo.LICH_SU_CONG_TAC c ON c.MaNV=h.MaHLV AND c.ChucVu=N'HLV'
  AND c.TuLuc<=h.BatDau AND (c.DenLuc IS NULL OR h.KetThuc<=c.DenLuc)
JOIN dbo.LICH_SU_LUONG l ON l.MaNV=h.MaHLV
  AND l.TuLuc<=h.BatDau AND (l.DenLuc IS NULL OR h.BatDau<l.DenLuc)
WHERE h.TrangThai=N'Đã hoàn thành' AND h.BatDau>=@Dau AND h.BatDau<@Sau
GROUP BY h.MaHLV,c.MaCN;
INSERT @Snap EXEC dbo.usp_TinhHoaHongVaHieuSuatPT @Thang,@Nam,NULL;
IF NOT EXISTS (SELECT 1 FROM @Goc) THROW 51803,N'Chưa có dữ liệu để đối chiếu.',1;
IF EXISTS (SELECT * FROM @Goc EXCEPT SELECT * FROM @Snap)
   OR EXISTS (SELECT * FROM @Snap EXCEPT SELECT * FROM @Goc)
   OR (SELECT COUNT(*) FROM @Goc)<>(SELECT COUNT(*) FROM @Snap)
BEGIN
    SELECT * FROM @Goc EXCEPT SELECT * FROM @Snap;
    SELECT * FROM @Snap EXCEPT SELECT * FROM @Goc;
    THROW 51804,N'Kết quả hai cách tính khác nhau.',1;
END;
SELECT @Thang AS Thang,@Nam AS Nam,COUNT(*) AS SoNhom,SUM(SoBuoi) AS SoBuoi,
       SUM(HoaHong) AS TongHoaHong,0 AS SoLichSai,0 AS SoNhomSai FROM @Snap;
