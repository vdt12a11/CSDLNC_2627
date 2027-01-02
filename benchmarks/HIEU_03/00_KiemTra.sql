-- Chọn CSDL vật lý THỬ NGHIỆM trong SSMS trước khi chạy. Chỉ đọc metadata.
SET NOCOUNT ON;
SELECT DB_NAME() AS CSDL, SERVERPROPERTY('Edition') AS PhienBan, SYSDATETIME() AS GioMayChu,
       SESSION_CONTEXT(N'IsBulkSeeding') AS DangNapDuLieu;

DECLARE @Can TABLE (Ten sysname, Loai varchar(2));
INSERT @Can VALUES
('NHAN_VIEN','U'),('CHI_NHANH','U'),('LICH_SU_CONG_TAC','U'),('LICH_SU_LUONG','U'),
('DICH_VU_CHI_NHANH','U'),('GOI_DICH_VU','U'),('LOAI_DICH_VU','U'),('DANG_KY_GOI','U'),
('LICH_HEN_PT','U'),('HOI_VIEN','U'),('HANG_HOI_VIEN','U'),('HOA_DON','U'),('CT_HOA_DON','U'),
('CHI_TIEU_THANG_HOI_VIEN','U'),('LICH_SU_DIEM_HANG','U'),('THONG_KE_DOANH_THU_NGAY','U'),
('usp_NS_KiemTraBaoPhu','P'),('TRG_LSCT_HieuLuc','TR'),('TRG_LSL_HieuLuc','TR'),
('TRG_NS_LichPT_DoiLichVaChot','TR'),('TRG_LICH_HEN_PT_AfterInsert','TR'),
('TRG_LICH_HEN_PT_AfterUpdate','TR'),('TRG_HOA_DON_UpdateLoyaltyAndRevenue','TR'),
('TRG_CT_HOA_DON_UpdateInvoiceTotal','TR');
SELECT c.Ten, c.Loai, CASE WHEN o.object_id IS NULL THEN N'Thiếu' ELSE N'Trigger bị tắt' END AS VanDe
FROM @Can c
LEFT JOIN sys.objects o ON o.schema_id=SCHEMA_ID('dbo')
    AND o.name COLLATE DATABASE_DEFAULT = c.Ten COLLATE DATABASE_DEFAULT
    AND o.type COLLATE DATABASE_DEFAULT = c.Loai COLLATE DATABASE_DEFAULT
LEFT JOIN sys.triggers t ON t.object_id=o.object_id
WHERE o.object_id IS NULL OR t.is_disabled=1;
IF @@ROWCOUNT>0 OR COALESCE(TRY_CONVERT(int,SESSION_CONTEXT(N'IsBulkSeeding')),0)=1
    THROW 51500, N'Kiểm tra bản tích hợp 02, 03 và dùng kết nối SSMS mới, không ở chế độ nạp hàng loạt.',1;

-- Đọc hai cột cuối để phân biệt khóa và cột INCLUDE.
SELECT OBJECT_NAME(i.object_id) AS Bang,i.name AS ChiMuc,i.is_unique,i.is_unique_constraint,
       c.name AS Cot,k.key_ordinal,k.is_included_column
FROM sys.indexes i JOIN sys.index_columns k ON k.object_id=i.object_id AND k.index_id=i.index_id
JOIN sys.columns c ON c.object_id=k.object_id AND c.column_id=k.column_id
WHERE i.object_id IN (OBJECT_ID('dbo.HOI_VIEN'),OBJECT_ID('dbo.LICH_SU_CONG_TAC'),OBJECT_ID('dbo.LICH_SU_LUONG'),
                      OBJECT_ID('dbo.HOA_DON'),OBJECT_ID('dbo.LICH_HEN_PT'))
ORDER BY Bang,ChiMuc,k.index_column_id;
PRINT N'Đủ đối tượng để bắt đầu. Kiểm tra đúng tên CSDL trước khi chạy 04 và 05.';
