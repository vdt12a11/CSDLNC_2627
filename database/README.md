# Database Scripts (MS SQL Server)

Chạy tuần tự các file từ `01` đến `06` trên SQL Server Management Studio (SSMS):

1. `01_schema_bcnf_old.sql` — Tạo DB **Mức 1 (BCNF Giai đoạn 1)** làm mốc đối chiếu hiệu năng.
2. `02_schema_physical_new.sql` — Tạo DB **Mức 2 (Vật lý mới)** gồm Filegroups, các bảng đã phi chuẩn hóa có kiểm soát & bảng rút trích.
3. `03_triggers_constraints.sql` — Cài đặt toàn bộ Trigger ràng buộc toàn vẹn (RBTV) & đồng bộ thuộc tính dẫn xuất.
4. `04_stored_procedures.sql` — Cài đặt Stored Procedures giải quyết 5 vấn đề thực tế & 10 kịch bản (Backend sẽ gọi trực tiếp file này).
5. `05_partitions_indexes.sql` — Tạo **Mức 3**: Partition Function/Scheme (`CHECK_IN`, `HOA_DON`) và toàn bộ Covering/Filtered Indexes.
6. `06_views_security.sql` — Tạo Views / Indexed Views và phân quyền `DATABASE ROLE` / `GRANT` / `REVOKE`.

### Lịch SQL Server Agent

Sau khi cài 04, chạy riêng `07_job_dong_bo_chuc_vu.sql` trên máy có SQL Server Agent để đồng bộ chức vụ đến hạn mỗi phút. Chạy riêng `08_job_xet_hang.sql` để tạo và kiểm tra lịch xét hạng lúc 00:05 mỗi ngày. Job đối soát toàn bộ hội viên ngay lần đầu. Khi nghiệm thu, xác nhận cả job và lịch đều bật trên đúng CSDL. Xem [cách cài lịch và kiểm thử](../benchmarks/HIEU_03/README.md).

### Hóa đơn, điểm và doanh thu

Hai schema cùng có `HOA_DON` và `CT_HOA_DON`. Chỉ bản vật lý lưu thêm
`CHI_TIEU_THANG_HOI_VIEN`, `THONG_KE_DOANH_THU_NGAY` và `LICH_SU_DIEM_HANG`.
Trigger trong file 03 kiểm tra công tác lúc lập hóa đơn, cập nhật tổng tiền,
điểm, chi tiêu và hạng khi thanh toán hoặc hoàn tiền.

Khi xét hạng, lấy hóa đơn đã thanh toán có `NgayLap` từ `DATEADD(MONTH, -12, @LucTinh)`
đến `@LucTinh`, gồm cả hai đầu. Lấy `@LucTinh` một lần bằng `SYSDATETIME()` với kiểu
`DATETIME2(0)`. Thủ tục hạ hạng cuối ngày cần dùng cùng quy tắc này.

Để so sánh với bảng doanh thu ngày, đọc hai tổng riêng từ indexed view trong file 06.

```sql
SELECT Ngay, MaCN, SoHoaDon,
       CAST(TongTienHang AS DECIMAL(19,2)) - CAST(TongGiamGia AS DECIMAL(19,2)) AS DoanhThuThucTra
FROM dbo.v_DoanhThuChiNhanhNgay WITH (NOEXPAND);
```
