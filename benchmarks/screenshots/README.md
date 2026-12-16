# FitLife Hub · Kết quả kiểm thử bước 1 và 2

**Nguyễn Đình Hiếu · 24120310 · Nhóm 04**

SQL Server Management Studio · 16/12/2026

| Hạng mục | Kết quả trên cặp CSDL thử |
|---|---|
| Bước 1 · Ràng buộc, trigger và phân quyền | **30/30 ca PASS** |
| Bước 2 · Nâng cấp dữ liệu v4 | **52/52 kiểm tra có `SoLoi = 0`** |
| Hội viên | 80.000 hồ sơ ở mỗi CSDL, không trùng SĐT, CCCD hay email |
| Nhân sự và tài khoản | 400 nhân viên, 5 tài khoản hoạt động thuộc 5 vai trò |
| Vấn đề 5 · Hoa hồng PT | 40 HLV đổi chi nhánh ngày 15/06 và tăng đơn giá ngày 20/06/2026 |

Sáu ảnh dưới đây ghi lại kết quả trên `FitLifeHub_Hieu01_BCNF` và `FitLifeHub_Hieu01_Physical`. Nhấn vào từng ảnh để xem kích thước gốc.

## Bước 1 · Kiểm tra ràng buộc và phân quyền

Bộ [30 ca kiểm thử](../HIEU_01_tests.sql) đối chiếu mã lỗi thực tế với mã dự kiến. Ví dụ, ở ca 02, trigger trả mã `51301` khi cùng một nhân viên có hai khoảng công tác chồng lấn ở hai chi nhánh. Ca 01 cho phép hai khoảng nối tiếp nhau. Các ca 23–28 kiểm tra quyền truy cập của từng vai trò và tài khoản bị khóa.

[![Kết quả SSMS cho thấy 30 ca đều PASS, gồm cả các ca kiểm tra phân quyền](HIEU_01_Trigger_Test.png)](HIEU_01_Trigger_Test.png)

[Hướng dẫn chạy bộ kiểm thử và ma trận quyền](../HIEU_01.md)

## Bước 2 · Nâng cấp dữ liệu v4

Hai CSDL đã có 80.000 hội viên trước lần chạy này. Do đó, cột `SoDongThem` của `HOI_VIEN` bằng 0. Cột `SoDongSua` ghi số dòng được cập nhật trong từng bảng.

| CSDL | Dòng thêm | Dòng sửa |
|---|---:|---:|
| BCNF | 0 | 698 |
| Vật lý | 4 | 703 |

Mỗi CSDL cập nhật 12 chi nhánh, 4 nhân viên, 600 khoảng công tác và 82 khoảng lương. Bản vật lý còn tạo 4 tài khoản HLV và kích hoạt 5 tài khoản demo.

[![Số dòng thêm và sửa ở 17 bảng thuộc hai CSDL](HIEU_02_v4_Nap.png)](HIEU_02_v4_Nap.png)

### Đối chiếu 52 kiểm tra toàn vẹn

Cả 52 dòng đều có `SoLoi = 0`. Dòng 5 kiểm tra cơ cấu nhân viên. Dòng 10 đếm HLV chuyển chi nhánh giữa tháng. Dòng 51 kiểm tra sức chứa và giờ mở cửa. Dòng 52 kiểm tra cả hai mốc điều chuyển và tăng đơn giá trên cùng nhóm 40 HLV.

| Dòng 1–30 | Dòng 31–52 |
|:---:|:---:|
| [![Kết quả kiểm tra từ dòng 1 đến 30](HIEU_02_v4_KiemTra_01_30.png)](HIEU_02_v4_KiemTra_01_30.png) | [![Kết quả kiểm tra từ dòng 31 đến 52](HIEU_02_v4_KiemTra_31_52.png)](HIEU_02_v4_KiemTra_31_52.png) |

### Nhân sự, tài khoản và điều chuyển

Trong 400 nhân viên có **220 HLV, 96 lễ tân, 72 nhân viên bán hàng và 12 quản lý chi nhánh**. Năm tài khoản hoạt động tương ứng với năm vai trò hội viên, lễ tân, HLV, quản lý chi nhánh và giám đốc.

[![SSMS hiển thị cơ cấu nhân viên, năm tài khoản và 40 HLV đổi chi nhánh rồi tăng đơn giá](HIEU_02_v4_NhanSu_TaiKhoan.png)](HIEU_02_v4_NhanSu_TaiKhoan.png)

### Vấn đề 5 · Xác định đúng chi nhánh và đơn giá của từng buổi PT

Cả 40 HLV chuyển chi nhánh lúc 00:00 ngày 15/06/2026. Đơn giá mới có hiệu lực từ 00:00 ngày 20/06/2026, mức tăng tối thiểu là 10.000 đồng mỗi buổi. Hai mốc cách nhau 5 ngày nên cần tra riêng lịch sử công tác và lịch sử lương tại thời điểm bắt đầu buổi tập.

[![Ba thời điểm tra cứu của HLV NV0001 trong tháng 6/2026](HIEU_02_v4_HoaHong.png)](HIEU_02_v4_HoaHong.png)

Ví dụ, ngày 16/06, HLV `NV0001` đã thuộc CN02 và vẫn hưởng 90.000 đồng mỗi buổi. Đến ngày 21/06, đơn giá tại CN02 là 100.000 đồng. Nếu cả ba buổi trong ảnh đều hoàn thành, CN01 ghi nhận 90.000 đồng hoa hồng và CN02 ghi nhận 190.000 đồng.

[Hướng dẫn nạp v4](../../data-generator/HIEU_02.md) · [Bộ mã bàn giao](../../data-generator/handoff/README.md) · [Danh sách 40 HLV](../../data-generator/handoff/pt_transfer_demo.csv)

## Chạy lại từ mã nguồn trên Git

1. Khởi tạo hai CSDL mới và chạy 30 ca theo [hướng dẫn bước 1](../HIEU_01.md).
2. Trong thư mục `data-generator`, chạy `py seed_member_hr.py --target project`. Mở `output/project/HIEU_02_Nap.sql` trong SSMS và chạy toàn bộ.
3. Kiểm tra 52 giá trị `SoLoi` trong Results. Chạy riêng `output/project/validate_integrity.sql` khi cần xem lại.

Các script 01 và 02 đặt tên CSDL là `FitLifeHub_BCNF_Old` và `FitLifeHub_Physical_New`. Bản chụp phía trên dùng cặp CSDL thử của Hiếu. Giữ tùy chọn mặc định `demo` khi làm việc trên cặp CSDL trong ảnh.

## Lưu trữ lần nạp đầu tiên

Bốn ảnh dưới đây ghi lại bộ dữ liệu trước khi nâng cấp lên v4.

[Số dòng nạp ban đầu](HIEU_02_Data_Count.webp) · [Kiểm tra 1–35](HIEU_02_Integrity_01.png) · [Kiểm tra 12–46](HIEU_02_Integrity_02.png) · [Ví dụ NV0001](HIEU_02_Transfer.png)
