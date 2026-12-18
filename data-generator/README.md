# Data Generator (>= 70.000 dòng/bảng)

Thư mục chứa script Python sinh dữ liệu giả xác định (đảm bảo 100% khóa ngoại & quy tắc nghiệp vụ) nạp cho cả DB Mức 1 (BCNF) và DB Mức 2/3 (Vật lý):

* `HOI_VIEN`: `75.000 – 80.000 dòng` (Hiếu)
* `DANG_KY_GOI`: `~100.000 – 120.000 dòng` (Tùng)
* `CHECK_IN`: `550.000 – 600.000 dòng` trải đều 6–12 tháng, đỉnh 17h–20h (Tùng)
* `LICH_HEN_PT`: `>= 100.000 dòng` không trùng giờ HLV (Tuấn)
* `LICH_SU_TON_KHO`: `>= 80.000 dòng` (Tuấn)
* `HOA_DON`: `>= 180.000 dòng` trải đều nhiều quý & `CT_HOA_DON`: `>= 300.000 dòng` (Tài)
* `validate_integrity.sql`: Kiểm chứng toàn bộ RBTV trả về `0` lỗi sau khi nạp dữ liệu.

## HIEU-02 · Hội viên và nhân sự

Chạy `python seed_member_hr.py` trong thư mục này để sinh dữ liệu cho hai CSDL thử. Xem [hướng dẫn nạp, kiểm tra và quy ước mã](HIEU_02.md) và [bộ ID bàn giao](handoff/README.md) trước khi nạp dữ liệu cho các phân hệ khác.
