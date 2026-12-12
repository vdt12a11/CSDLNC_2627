# Database Scripts (MS SQL Server)

Chạy tuần tự các file từ `01` đến `06` trên SQL Server Management Studio (SSMS):

1. `01_schema_bcnf_old.sql` — Tạo DB **Mức 1 (BCNF Giai đoạn 1)** làm mốc đối chiếu hiệu năng.
2. `02_schema_physical_new.sql` — Tạo DB **Mức 2 (Vật lý mới)** gồm Filegroups, các bảng đã phi chuẩn hóa có kiểm soát & bảng rút trích.
3. `03_triggers_constraints.sql` — Cài đặt toàn bộ Trigger ràng buộc toàn vẹn (RBTV) & đồng bộ thuộc tính dẫn xuất.
4. `04_stored_procedures.sql` — Cài đặt Stored Procedures giải quyết 5 vấn đề thực tế & 10 kịch bản (Backend sẽ gọi trực tiếp file này).
5. `05_partitions_indexes.sql` — Tạo **Mức 3**: Partition Function/Scheme (`CHECK_IN`, `HOA_DON`) và toàn bộ Covering/Filtered Indexes.
6. `06_views_security.sql` — Tạo Views / Indexed Views và phân quyền `DATABASE ROLE` / `GRANT` / `REVOKE`.
