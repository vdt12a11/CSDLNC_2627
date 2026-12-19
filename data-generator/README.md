# Data Generator (>= 70.000 dòng/bảng)

Thư mục chứa script Python sinh dữ liệu giả xác định (đảm bảo 100% khóa ngoại & quy tắc nghiệp vụ) nạp cho cả DB Mức 1 (BCNF) và DB Mức 2/3 (Vật lý):

* `HOI_VIEN`: `75.000 – 80.000 dòng` (Hiếu)
* `DANG_KY_GOI`: `~100.000 – 120.000 dòng` (Tùng)
* `CHECK_IN`: `550.000 – 600.000 dòng` trải đều 6–12 tháng, đỉnh 17h–20h (Tùng)
* `LICH_HEN_PT`: `>= 100.000 dòng` không trùng giờ HLV (Tuấn)
* `LICH_SU_TON_KHO`: `>= 80.000 dòng` (Tuấn)
* `HOA_DON`: `>= 180.000 dòng` trải đều nhiều quý & `CT_HOA_DON`: `>= 300.000 dòng` (Tài)
* `validate_integrity.sql`: Kiểm chứng toàn bộ RBTV trả về `0` lỗi sau khi nạp dữ liệu.

## Nạp hóa đơn và kiểm tra dữ liệu

Thực hiện trên DB thử nghiệm mới, sau khi chạy các file 01, 02, 03 và 06 trong `database/`. Chạy lệnh từ thư mục gốc của repo.

1. Chạy `python3 data-generator/seed_member_hr.py --target project` và nạp dữ liệu hội viên, nhân sự cho cả hai DB.
2. Chạy `python3 data-generator/seed_pt_inventory.py --mode catalog` và nạp hai file SQL danh mục, kho cho hai DB trước khi sinh hóa đơn.
3. Cài `pyodbc`. Đặt `FITLIFE_ODBC_CONNECTION` trỏ đến `FitLifeHub_Physical_New` và `FITLIFE_ODBC_CONNECTION_BCNF` trỏ đến `FitLifeHub_BCNF_Old`. Khi bảng hóa đơn và chi tiết còn trống, chạy lệnh dưới đây. Bỏ `--also-bcnf` khi chỉ thử riêng bản vật lý.

```bash
python3 data-generator/seed_invoice_backfill.py --also-bcnf
```

4. Kiểm tra [hai file bàn giao](handoff/README.md#dữ-liệu-bàn-giao-sau-khi-nạp-hóa-đơn). Với cấu hình mặc định, 240 ngày mẫu thuộc 8 quý có 180.000 hóa đơn, 120.000 dòng gói và 180.000 dòng sản phẩm. Script tính lại điểm, hạng, chi tiêu tháng, chi tiêu 12 tháng và doanh thu ngày cho bản vật lý.
5. Chạy `python3 data-generator/seed_checkin_package.py` rồi nạp `output/load_checkin_package.sql` theo đường dẫn CSV mà SQL Server truy cập được. Sau đó chạy `python3 data-generator/seed_pt_inventory.py --mode pt` và nạp hai file SQL lịch PT. Mỗi lần chạy bộ sinh PT sẽ ghi lại các file SQL của bước 2.
6. Chạy `test_invoice_constraints.sql` và `test_invoice_lifecycle.sql` trên bản vật lý. Hai bài test tự hoàn tác dữ liệu thử. Chạy `validate_integrity.sql` sau khi nạp đủ các phân hệ và xem tổng `Errors` cùng kết quả theo từng nhóm.

**Đối chiếu kho.** Script hóa đơn chỉ đọc danh mục và tồn kho. Bộ sinh kho hiện tạo chứng từ `HD_POS_…` độc lập. Để khớp sổ kho, phần kho cần dùng `retail_sales.csv` cho giao dịch xuất bán thay cho chứng từ giả lập. Chỉ tính dòng đã thanh toán và tránh trừ kho hai lần. Khi mã chứng từ hoặc số lượng lệch, mục `Kho` vẫn báo lỗi.

## HIEU-02 · Hội viên và nhân sự

Chạy `python seed_member_hr.py` trong thư mục này để sinh dữ liệu cho hai CSDL thử. Xem [hướng dẫn nạp, kiểm tra và quy ước mã](HIEU_02.md) và [bộ ID bàn giao](handoff/README.md) trước khi nạp dữ liệu cho các phân hệ khác.
