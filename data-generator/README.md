# Data Generator (>= 70.000 dòng/bảng)

Thư mục chứa script Python sinh dữ liệu giả xác định (đảm bảo 100% khóa ngoại & quy tắc nghiệp vụ) nạp cho cả DB Mức 1 (BCNF) và DB Mức 2/3 (Vật lý):

* `HOI_VIEN`: `75.000 – 80.000 dòng` (Hiếu)
* `DANG_KY_GOI`: `~100.000 – 120.000 dòng` (Tùng)
* `CHECK_IN`: `550.000 – 600.000 dòng` trải đều 6–12 tháng, đỉnh 17h–20h (Tùng)
* `LICH_HEN_PT`: `>= 100.000 dòng` không trùng giờ HLV (Tuấn)
* `LICH_SU_TON_KHO`: `>= 80.000 dòng` (Tuấn)
* `HOA_DON`: `>= 180.000 dòng` trải đều nhiều quý & `CT_HOA_DON`: `>= 300.000 dòng` (Tài)
* `validate_integrity.sql`: Kiểm chứng toàn bộ RBTV trả về `0` lỗi sau khi nạp dữ liệu.

### Seed hóa đơn và bàn giao gói dịch vụ

`seed_invoice_backfill.py` chỉ tạo `HOA_DON` và `CT_HOA_DON`, sau đó backfill các bảng tổng hợp thuộc phần hóa đơn. Script không tạo đăng ký gói hay thay đổi tồn kho/sổ kho. Các dòng bán gói được xuất để Tùng nạp ở `handoff/package_sales.csv` với đúng thứ tự cột `MaHD, MaCTHD, MaHV, MaGoi, MaLoaiDV, NgayLap, SoLuong, TrangThaiHD`; các dòng sản phẩm được xuất ở `handoff/retail_sales.csv` để Tuấn ghi nhận hàng bán vào thẻ kho sau khi đã nạp tồn kho.

Để seed đồng thời DB vật lý và DB BCNF đối chiếu, đặt `FITLIFE_ODBC_CONNECTION` trỏ đến `FitLifeHub_Physical_New`, đặt `FITLIFE_ODBC_CONNECTION_BCNF` trỏ đến `FitLifeHub_BCNF_Old`, rồi chạy:

```bash
python3 data-generator/seed_invoice_backfill.py --also-bcnf
```

Không dùng `--also-bcnf` nếu chỉ muốn nạp DB vật lý. Cả hai database cần có sẵn schema, dữ liệu hội viên/nhân sự/chi nhánh và bảng hóa đơn đang rỗng.

`test_invoice_lifecycle.sql` kiểm tra thanh toán, hoàn tiền và thao tác lặp trong transaction rồi rollback dữ liệu thử.

## HIEU-02 · Hội viên và nhân sự

Chạy `python seed_member_hr.py` trong thư mục này để sinh dữ liệu cho hai CSDL thử. Xem [hướng dẫn nạp, kiểm tra và quy ước mã](HIEU_02.md) và [bộ ID bàn giao](handoff/README.md) trước khi nạp dữ liệu cho các phân hệ khác.
