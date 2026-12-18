# Data Generator (>= 70.000 dòng/bảng)

Thư mục chứa script Python sinh dữ liệu giả xác định (đảm bảo 100% khóa ngoại & quy tắc nghiệp vụ) nạp cho cả DB Mức 1 (BCNF) và DB Mức 2/3 (Vật lý):

* `HOI_VIEN`: `75.000 – 80.000 dòng` (Hiếu)
* `DANG_KY_GOI`: `~100.000 – 120.000 dòng` (Tùng)
* `CHECK_IN`: `550.000 – 600.000 dòng` trải đều 6–12 tháng, đỉnh 17h–20h (Tùng)
* `LICH_HEN_PT`: `>= 100.000 dòng` không trùng giờ HLV (Tuấn)
* `LICH_SU_TON_KHO`: `>= 80.000 dòng` (Tuấn)
* `HOA_DON`: `>= 180.000 dòng` trải đều nhiều quý & `CT_HOA_DON`: `>= 300.000 dòng` (Tài)
* `validate_integrity.sql`: Kiểm chứng toàn bộ RBTV trả về `0` lỗi sau khi nạp dữ liệu.

## Sinh và nạp dữ liệu hóa đơn (Tài)

`seed_invoices.py` mặc định tạo đúng **180.000 hóa đơn** và **300.000 chi tiết**;
phần lớn hóa đơn có trạng thái đã thanh toán để có dữ liệu doanh thu, phần còn lại
được chia cho chờ thanh toán, hủy và hoàn tiền. Ngày hóa đơn trải từ 2025-01-01
đến 2026-12-18. Dữ liệu được tạo xác định theo seed, có phân bố chi nhánh theo
lịch sử công tác hiệu lực tại ngày lập hóa đơn.

Script nạp theo lô trong một transaction, tạm tắt trigger tính tổng trong lúc bơm,
sau đó điền lại `CHI_TIEU_THANG_HOI_VIEN` và `THONG_KE_DOANH_THU` bằng truy vấn
tổng hợp SQL theo các hóa đơn đã thanh toán. Script **không xóa dữ liệu** và dừng
nếu các bảng hóa đơn hoặc bảng tổng hợp đã có dữ liệu; hãy dùng database thử nghiệm
mới hoặc database đã được làm sạch.

Điều kiện trước khi chạy:

1. Đã chạy `database/01_schema_bcnf_old.sql`, `database/02_schema_physical_new.sql`
   và `database/03_triggers_constraints.sql` trên SQL Server.
2. Database `FitLifeHub_Physical_New` đã có hội viên, nhân viên cùng lịch sử công tác,
   chi nhánh, gói dịch vụ và sản phẩm. Tải dữ liệu nền của các phần khác trước.
3. Máy có Python, Microsoft ODBC Driver for SQL Server và gói `pyodbc`.

Đặt biến môi trường `FITLIFE_ODBC_CONNECTION` thành connection string ODBC trỏ tới
`FitLifeHub_Physical_New`, rồi chạy:

```bash
python -m pip install pyodbc
python data-generator/seed_invoices.py
```

Có thể truyền tham số để đổi số dòng, seed, khoảng ngày hoặc kích thước lô:

```bash
python data-generator/seed_invoices.py \
  --invoices 180000 --details 300000 --seed 20261218 \
  --start-date 2025-01-01 --end-date 2026-12-18 --batch-size 2000
```

Việc chạy script trên SQL Server và kiểm tra kết quả được thực hiện riêng trong
bước kiểm chứng.
