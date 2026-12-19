# Database Scripts (MS SQL Server)

Chạy tuần tự các file từ `01` đến `06` trên SQL Server Management Studio (SSMS):

1. `01_schema_bcnf_old.sql` — Tạo DB **Mức 1 (BCNF Giai đoạn 1)** làm mốc đối chiếu hiệu năng.
2. `02_schema_physical_new.sql` — Tạo DB **Mức 2 (Vật lý mới)** gồm Filegroups, các bảng đã phi chuẩn hóa có kiểm soát & bảng rút trích.
3. `03_triggers_constraints.sql` — Cài đặt toàn bộ Trigger ràng buộc toàn vẹn (RBTV) & đồng bộ thuộc tính dẫn xuất.
4. `04_stored_procedures.sql` — Cài đặt Stored Procedures giải quyết 5 vấn đề thực tế & 10 kịch bản (Backend sẽ gọi trực tiếp file này).
5. `05_partitions_indexes.sql` — Tạo **Mức 3**: Partition Function/Scheme (`CHECK_IN`, `HOA_DON`) và toàn bộ Covering/Filtered Indexes.
6. `06_views_security.sql` — Tạo indexed view `v_DoanhThuChiNhanhNgay` (yêu cầu chạy trên `FitLifeHub_Physical_New`).

Phần hóa đơn Tài được định nghĩa ở cả schema BCNF và schema vật lý. Bản vật lý
dùng `CHI_TIEU_THANG_HOI_VIEN.NamThang` dạng `CHAR(6)` (`YYYYMM`) và bảng
`THONG_KE_DOANH_THU_NGAY`; trigger trong file 03 giữ các bảng này đồng bộ, kiểm
tra lịch sử công tác của nhân viên, cập nhật điểm/hạng và ghi `LICH_SU_DIEM_HANG`.

`06_views_security.sql` cần chạy sau file 02 và 03. View đọc hóa đơn đã thanh
toán để hỗ trợ so sánh với bảng tổng hợp theo ngày/chi nhánh.
