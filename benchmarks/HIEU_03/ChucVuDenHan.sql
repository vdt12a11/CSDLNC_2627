-- Bước T-SQL tùy chọn cho lịch đồng bộ riêng nếu cho phép đổi chức vụ trong tương lai.
-- Chọn CSDL vật lý đích. Đặt bước chạy vào thời điểm có hiệu lực.
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @Luc datetime2(0)=SYSDATETIME();
UPDATE n SET ChucVu=c.ChucVu
FROM dbo.NHAN_VIEN n
JOIN dbo.LICH_SU_CONG_TAC c WITH (HOLDLOCK) ON c.MaNV=n.MaNV
WHERE c.TuLuc<=@Luc AND (c.DenLuc IS NULL OR @Luc<c.DenLuc) AND n.ChucVu<>c.ChucVu;
SELECT @@ROWCOUNT AS SoHoSoDongBo,@Luc AS LucDongBo;
