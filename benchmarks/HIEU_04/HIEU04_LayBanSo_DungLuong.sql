/*
HIEU-04 | Lấy số liệu ĐTCĐTX (Chap07) và ước lượng đĩa (Chap09).
Chạy sau Mức 3, trong SSMS. Chỉ đọc dữ liệu, không ghi vào các bảng nghiệp vụ.
Ctrl+T (Results to Text), F5, copy toàn bộ Results vào HIEU04_Profile.txt.
DISK: bảng | số dòng | R bytes thực đo xấp xỉ | KB data dùng | KB index phụ dùng.
G: cung | tập nguồn | min | avg | max.
Các cung thường dùng toàn bộ dữ liệu; cung PT dùng buổi hoàn thành tháng 06/2026.
Cung hiệu lực công tác/lương sử dụng mốc 2026-11-01 và CN01.
*/
USE [FitLifeHub_Physical_New];
GO
SET NOCOUNT ON;
SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
IF DB_ID(N'FitLifeHub_BCNF_Old') IS NULL
  THROW 51630,N'Thiếu database BCNF OLD.',1;

DECLARE @Moc date='2026-11-01', @Thang date='2026-06-01', @CN varchar(20)='CN01';
DECLARE @Disk TABLE
(
    Bang sysname PRIMARY KEY,
    SoDong bigint,
    R_Bytes decimal(19,2),
    DataKB bigint,
    IndexKB bigint
);

-- Tổng hợp kích thước trung bình record tại mức lá của heap/clustered index.
-- Chỉ IN_ROW_DATA, không cộng size index phụ vào R rồi lại tính thêm 25%.
-- Dùng tổng row_count của heap/clustered (không cộng lặp các nonclustered).
;WITH P AS (
 SELECT object_id,
     SUM(CASE WHEN index_id IN (0,1) THEN row_count ELSE 0 END) AS SoDong,
     SUM(CASE WHEN index_id IN (0,1) THEN used_page_count ELSE 0 END)*CONVERT(bigint,8) AS DataKB,
     SUM(CASE WHEN index_id>1 THEN used_page_count ELSE 0 END)*CONVERT(bigint,8) AS IndexKB
 FROM sys.dm_db_partition_stats GROUP BY object_id
), A AS (
 SELECT o.object_id,
        SUM(CONVERT(float,s.avg_record_size_in_bytes)*CONVERT(float,s.record_count))
        / NULLIF(SUM(CONVERT(float,s.record_count)),0) AS R
 FROM sys.tables o
 JOIN sys.indexes i ON i.object_id=o.object_id AND i.index_id IN (0,1)
 CROSS APPLY sys.dm_db_index_physical_stats(DB_ID(),o.object_id,i.index_id,NULL,'DETAILED') s
 WHERE o.is_ms_shipped=0 AND i.type IN (0,1) AND s.index_level=0
   AND s.alloc_unit_type_desc=N'IN_ROW_DATA' AND s.record_count>0
 GROUP BY o.object_id
)
INSERT @Disk(Bang,SoDong,R_Bytes,DataKB,IndexKB)
SELECT t.name,COALESCE(p.SoDong,0),CONVERT(decimal(19,2),a.R),COALESCE(p.DataKB,0),COALESCE(p.IndexKB,0)
FROM sys.tables t LEFT JOIN P p ON p.object_id=t.object_id
LEFT JOIN A a ON a.object_id=t.object_id
WHERE t.is_ms_shipped=0;

DECLARE @G TABLE(
    Cung varchar(100) PRIMARY KEY,
    SoNutNguon bigint,
    MinBo bigint,
    TBBo decimal(19,4),
    MaxBo bigint
);


;WITH F AS (
SELECT COALESCE(g.n,0) AS SoBo FROM FitLifeHub_BCNF_Old.dbo.HOI_VIEN v
LEFT JOIN (SELECT MaHV,COUNT_BIG(*) n FROM FitLifeHub_BCNF_Old.dbo.HOA_DON GROUP BY MaHV) g ON g.MaHV=v.MaHV
)
INSERT @G
SELECT 'M1_HV_HD',COUNT_BIG(*),MIN(SoBo),
       CONVERT(decimal(19,4),AVG(CONVERT(decimal(28,6),SoBo))),MAX(SoBo)
FROM F;


;WITH F AS (
SELECT COALESCE(g.n,0) AS SoBo FROM FitLifeHub_BCNF_Old.dbo.HOA_DON h
LEFT JOIN (SELECT MaHD,COUNT_BIG(*) n FROM FitLifeHub_BCNF_Old.dbo.CT_HOA_DON GROUP BY MaHD) g ON g.MaHD=h.MaHD
)
INSERT @G
SELECT 'M1_HD_CT',COUNT_BIG(*),MIN(SoBo),
       CONVERT(decimal(19,4),AVG(CONVERT(decimal(28,6),SoBo))),MAX(SoBo)
FROM F;


;WITH F AS (
SELECT COALESCE(g.n,0) AS SoBo FROM FitLifeHub_BCNF_Old.dbo.CT_HOA_DON c
LEFT JOIN (SELECT MaHD,MaCTHD,COUNT_BIG(*) n FROM FitLifeHub_BCNF_Old.dbo.DANG_KY_GOI GROUP BY MaHD,MaCTHD) g
ON g.MaHD=c.MaHD AND g.MaCTHD=c.MaCTHD
)
INSERT @G
SELECT 'M1_CT_DK',COUNT_BIG(*),MIN(SoBo),
       CONVERT(decimal(19,4),AVG(CONVERT(decimal(28,6),SoBo))),MAX(SoBo)
FROM F;


;WITH F AS (
SELECT COALESCE(g.n,0) AS SoBo FROM FitLifeHub_BCNF_Old.dbo.HOI_VIEN v
LEFT JOIN (SELECT MaHV,COUNT_BIG(*) n FROM FitLifeHub_BCNF_Old.dbo.CHECK_IN GROUP BY MaHV) g ON g.MaHV=v.MaHV
)
INSERT @G
SELECT 'M1_HV_CI',COUNT_BIG(*),MIN(SoBo),
       CONVERT(decimal(19,4),AVG(CONVERT(decimal(28,6),SoBo))),MAX(SoBo)
FROM F;


;WITH F AS (
SELECT COALESCE(g.n,0) AS SoBo FROM FitLifeHub_BCNF_Old.dbo.HOI_VIEN v
LEFT JOIN (SELECT MaHV,COUNT_BIG(*) n FROM FitLifeHub_BCNF_Old.dbo.CHECK_IN
 WHERE ThoiGianVao>=DATEADD(DAY,-30,@Moc) AND ThoiGianVao<@Moc GROUP BY MaHV) g ON g.MaHV=v.MaHV
WHERE v.TrangThai=N'Hoạt động' AND v.NgayDangKy<=@Moc
)
INSERT @G
SELECT 'M1_HV_CI_30D',COUNT_BIG(*),MIN(SoBo),
       CONVERT(decimal(19,4),AVG(CONVERT(decimal(28,6),SoBo))),MAX(SoBo)
FROM F;


;WITH F AS (
SELECT COALESCE(g.n,0) AS SoBo FROM FitLifeHub_BCNF_Old.dbo.NHAN_VIEN n
LEFT JOIN (SELECT MaNV,COUNT_BIG(*) n FROM FitLifeHub_BCNF_Old.dbo.LICH_SU_CONG_TAC GROUP BY MaNV) g ON g.MaNV=n.MaNV
)
INSERT @G
SELECT 'M1_NV_CT',COUNT_BIG(*),MIN(SoBo),
       CONVERT(decimal(19,4),AVG(CONVERT(decimal(28,6),SoBo))),MAX(SoBo)
FROM F;


;WITH F AS (
SELECT COALESCE(g.n,0) AS SoBo FROM FitLifeHub_BCNF_Old.dbo.NHAN_VIEN n
LEFT JOIN (SELECT MaNV,COUNT_BIG(*) n FROM FitLifeHub_BCNF_Old.dbo.LICH_SU_LUONG GROUP BY MaNV) g ON g.MaNV=n.MaNV
)
INSERT @G
SELECT 'M1_NV_LUONG',COUNT_BIG(*),MIN(SoBo),
       CONVERT(decimal(19,4),AVG(CONVERT(decimal(28,6),SoBo))),MAX(SoBo)
FROM F;


;WITH F AS (
SELECT CASE WHEN n.MaNV IS NULL THEN CONVERT(bigint,0) ELSE CONVERT(bigint,1) END AS SoBo
FROM FitLifeHub_BCNF_Old.dbo.LICH_SU_CONG_TAC c LEFT JOIN FitLifeHub_BCNF_Old.dbo.NHAN_VIEN n ON n.MaNV=c.MaNV
WHERE c.MaCN=@CN AND c.TuLuc<=@Moc AND (c.DenLuc IS NULL OR @Moc<c.DenLuc)
)
INSERT @G
SELECT 'M1_CT_NV_CN',COUNT_BIG(*),MIN(SoBo),
       CONVERT(decimal(19,4),AVG(CONVERT(decimal(28,6),SoBo))),MAX(SoBo)
FROM F;


;WITH F AS (
SELECT COUNT_BIG(l.MaLuong) AS SoBo
FROM FitLifeHub_BCNF_Old.dbo.LICH_SU_CONG_TAC c
LEFT JOIN FitLifeHub_BCNF_Old.dbo.LICH_SU_LUONG l ON l.MaNV=c.MaNV
  AND l.TuLuc<=@Moc AND (l.DenLuc IS NULL OR @Moc<l.DenLuc)
WHERE c.MaCN=@CN AND c.TuLuc<=@Moc AND (c.DenLuc IS NULL OR @Moc<c.DenLuc) AND c.ChucVu=N'HLV'
GROUP BY c.MaCongTac
)
INSERT @G
SELECT 'M1_CT_LUONG_CN',COUNT_BIG(*),MIN(SoBo),
       CONVERT(decimal(19,4),AVG(CONVERT(decimal(28,6),SoBo))),MAX(SoBo)
FROM F;


;WITH F AS (
SELECT COALESCE(g.n,0) AS SoBo FROM dbo.HOI_VIEN v
LEFT JOIN (SELECT MaHV,COUNT_BIG(*) n FROM dbo.CHECK_IN GROUP BY MaHV) g ON g.MaHV=v.MaHV
)
INSERT @G
SELECT 'M3_HV_CI',COUNT_BIG(*),MIN(SoBo),
       CONVERT(decimal(19,4),AVG(CONVERT(decimal(28,6),SoBo))),MAX(SoBo)
FROM F;


;WITH F AS (
SELECT COALESCE(g.n,0) AS SoBo FROM dbo.HOI_VIEN v
LEFT JOIN (SELECT MaHV,COUNT_BIG(*) n FROM dbo.CHECK_IN
 WHERE ThoiGianVao>=DATEADD(DAY,-30,@Moc) AND ThoiGianVao<@Moc GROUP BY MaHV) g ON g.MaHV=v.MaHV
WHERE v.TrangThai=N'Hoạt động' AND v.NgayDangKy<=@Moc
)
INSERT @G
SELECT 'M3_HV_CI_30D',COUNT_BIG(*),MIN(SoBo),
       CONVERT(decimal(19,4),AVG(CONVERT(decimal(28,6),SoBo))),MAX(SoBo)
FROM F;


;WITH F AS (
SELECT COALESCE(g.n,0) AS SoBo FROM dbo.NHAN_VIEN n
LEFT JOIN (SELECT MaNV,COUNT_BIG(*) n FROM dbo.LICH_SU_CONG_TAC GROUP BY MaNV) g ON g.MaNV=n.MaNV
)
INSERT @G
SELECT 'M3_NV_CT',COUNT_BIG(*),MIN(SoBo),
       CONVERT(decimal(19,4),AVG(CONVERT(decimal(28,6),SoBo))),MAX(SoBo)
FROM F;


;WITH F AS (
SELECT COALESCE(g.n,0) AS SoBo FROM dbo.NHAN_VIEN n
LEFT JOIN (SELECT MaNV,COUNT_BIG(*) n FROM dbo.LICH_SU_LUONG GROUP BY MaNV) g ON g.MaNV=n.MaNV
)
INSERT @G
SELECT 'M3_NV_LUONG',COUNT_BIG(*),MIN(SoBo),
       CONVERT(decimal(19,4),AVG(CONVERT(decimal(28,6),SoBo))),MAX(SoBo)
FROM F;


;WITH F AS (
SELECT CASE WHEN n.MaNV IS NULL THEN CONVERT(bigint,0) ELSE CONVERT(bigint,1) END AS SoBo
FROM dbo.LICH_SU_CONG_TAC c LEFT JOIN dbo.NHAN_VIEN n ON n.MaNV=c.MaNV
WHERE c.MaCN=@CN AND c.TuLuc<=@Moc AND (c.DenLuc IS NULL OR @Moc<c.DenLuc)
)
INSERT @G
SELECT 'M3_CT_NV_CN',COUNT_BIG(*),MIN(SoBo),
       CONVERT(decimal(19,4),AVG(CONVERT(decimal(28,6),SoBo))),MAX(SoBo)
FROM F;


;WITH F AS (
SELECT COUNT_BIG(l.MaLuong) AS SoBo
FROM dbo.LICH_SU_CONG_TAC c
LEFT JOIN dbo.LICH_SU_LUONG l ON l.MaNV=c.MaNV
  AND l.TuLuc<=@Moc AND (l.DenLuc IS NULL OR @Moc<l.DenLuc)
WHERE c.MaCN=@CN AND c.TuLuc<=@Moc AND (c.DenLuc IS NULL OR @Moc<c.DenLuc) AND c.ChucVu=N'HLV'
GROUP BY c.MaCongTac
)
INSERT @G
SELECT 'M3_CT_LUONG_CN',COUNT_BIG(*),MIN(SoBo),
       CONVERT(decimal(19,4),AVG(CONVERT(decimal(28,6),SoBo))),MAX(SoBo)
FROM F;


;WITH F AS (
SELECT COALESCE(g.n,0) AS SoBo FROM dbo.HOI_VIEN v
LEFT JOIN (SELECT MaHV,COUNT_BIG(*) n FROM dbo.DANG_KY_GOI GROUP BY MaHV) g ON g.MaHV=v.MaHV
)
INSERT @G
SELECT 'M3_HV_DK',COUNT_BIG(*),MIN(SoBo),
       CONVERT(decimal(19,4),AVG(CONVERT(decimal(28,6),SoBo))),MAX(SoBo)
FROM F;


;WITH F AS (
SELECT COUNT_BIG(c.MaCongTac) AS SoBo
FROM FitLifeHub_BCNF_Old.dbo.LICH_HEN_PT h
LEFT JOIN FitLifeHub_BCNF_Old.dbo.LICH_SU_CONG_TAC c ON c.MaNV=h.MaHLV AND c.MaCN=h.MaCN
  AND c.ChucVu=N'HLV' AND c.TuLuc<=h.BatDau AND (c.DenLuc IS NULL OR h.KetThuc<=c.DenLuc)
WHERE h.TrangThai=N'Đã hoàn thành' AND h.BatDau>=@Thang AND h.BatDau<DATEADD(MONTH,1,@Thang)
GROUP BY h.MaLich
)
INSERT @G
SELECT 'M1_PT_CT_MONTH',COUNT_BIG(*),MIN(SoBo),
       CONVERT(decimal(19,4),AVG(CONVERT(decimal(28,6),SoBo))),MAX(SoBo)
FROM F;


;WITH F AS (
SELECT COUNT_BIG(l.MaLuong) AS SoBo
FROM FitLifeHub_BCNF_Old.dbo.LICH_HEN_PT h
LEFT JOIN FitLifeHub_BCNF_Old.dbo.LICH_SU_LUONG l ON l.MaNV=h.MaHLV AND l.TuLuc<=h.BatDau
  AND (l.DenLuc IS NULL OR h.BatDau<l.DenLuc)
WHERE h.TrangThai=N'Đã hoàn thành' AND h.BatDau>=@Thang AND h.BatDau<DATEADD(MONTH,1,@Thang)
GROUP BY h.MaLich
)
INSERT @G
SELECT 'M1_PT_LUONG_MONTH',COUNT_BIG(*),MIN(SoBo),
       CONVERT(decimal(19,4),AVG(CONVERT(decimal(28,6),SoBo))),MAX(SoBo)
FROM F;

-- Một cột phân cách bằng |, thuận tiện copy từ SSMS mà không phải lưu nhiều bảng.
DECLARE @Out TABLE (Nhom int, ThuTu varchar(100), Dong nvarchar(300));
INSERT @Out SELECT 0,'00',N'DISK|Bang|SoDong|R_Bytes|DataKB_Used|IndexKB_Used';
INSERT @Out
SELECT 1,CONVERT(varchar(100),Bang),
    CONCAT(N'DISK|',Bang,N'|',SoDong,N'|',COALESCE(CONVERT(varchar(40),R_Bytes),'NULL'),
       N'|',DataKB,N'|',IndexKB)
FROM @Disk;
INSERT @Out SELECT 2,'00',N'GRAPH|Cung|SoNutNguon|Min|TrungBinh|Max';
INSERT @Out
SELECT 3,Cung,
    CONCAT(N'GRAPH|',Cung,N'|',SoNutNguon,N'|',COALESCE(CONVERT(varchar(30),MinBo),'NULL'),
       N'|',COALESCE(CONVERT(varchar(30),TBBo),'NULL'),N'|',COALESCE(CONVERT(varchar(30),MaxBo),'NULL'))
FROM @G;
INSERT @Out SELECT 4,'00',CONCAT(N'META|SoBang|',(SELECT COUNT(*) FROM @Disk));
INSERT @Out SELECT 4,'01',CONCAT(N'META|SoBuoiHoanThanhThang6|',COUNT_BIG(*))
FROM dbo.LICH_HEN_PT WHERE TrangThai=N'Đã hoàn thành' AND BatDau>=@Thang AND BatDau<DATEADD(MONTH,1,@Thang);
INSERT @Out SELECT 4,'02',N'META|Moc|2026-11-01|Thang|2026-06-01|CN|CN01';
SELECT Dong AS HIEU04_Profile FROM @Out ORDER BY Nhom,ThuTu;
