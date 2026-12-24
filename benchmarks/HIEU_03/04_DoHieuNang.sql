-- Chạy riêng trên CSDL vật lý có đủ dữ liệu PT. Không có lịch thì hãy nạp dữ liệu trước.
-- Trong SSMS bật Ctrl+M rồi F5. Chạy 1 lần làm ấm và ít nhất 5 lượt để so sánh.
-- Hai truy vấn trả cùng các cột và cùng bộ lọc. Đo trên cùng dữ liệu đứng yên.
SET NOCOUNT ON;
DECLARE @Thang int=6,@Nam int=2026,@MaCN varchar(20)=NULL;
DECLARE @Dau datetime2(0)=DATEFROMPARTS(@Nam,@Thang,1);
DECLARE @Sau datetime2(0)=DATEADD(MONTH,1,@Dau);
IF NOT EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT
               WHERE BatDau>=@Dau AND BatDau<@Sau AND TrangThai=N'Đã hoàn thành'
                 AND (@MaCN IS NULL OR MaCN=@MaCN))
    THROW 51801,N'Không có lịch hoàn thành trong kỳ. Kiểm tra dữ liệu PT và tham số.',1;

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

-- A. Range-Join trên cùng bảng vật lý. Tự xác định chi nhánh và giá từ hai lịch sử.
SELECT h.MaHLV,c.MaCN,COUNT_BIG(*) AS SoBuoi,
       SUM(l.DonGiaHoaHongPT) AS HoaHong,
       COUNT_BIG(h.DiemDanhGia) AS SoDanhGia,
       AVG(CONVERT(decimal(9,2),h.DiemDanhGia)) AS DiemTB
FROM dbo.LICH_HEN_PT h
JOIN dbo.LICH_SU_CONG_TAC c ON c.MaNV=h.MaHLV AND c.ChucVu=N'HLV'
  AND c.TuLuc<=h.BatDau AND (c.DenLuc IS NULL OR h.KetThuc<=c.DenLuc)
JOIN dbo.LICH_SU_LUONG l ON l.MaNV=h.MaHLV
  AND l.TuLuc<=h.BatDau AND (l.DenLuc IS NULL OR h.BatDau<l.DenLuc)
WHERE h.TrangThai=N'Đã hoàn thành' AND h.BatDau>=@Dau AND h.BatDau<@Sau
  AND (@MaCN IS NULL OR c.MaCN=@MaCN)
GROUP BY h.MaHLV,c.MaCN
ORDER BY h.MaHLV,c.MaCN
OPTION (RECOMPILE);

-- B. Snapshot. So sánh phần SELECT báo cáo trong procedure với SELECT ở trên.
EXEC dbo.usp_TinhHoaHongVaHieuSuatPT @Thang=@Thang,@Nam=@Nam,@MaCN=@MaCN;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
