# FitLife Hub · Kết quả kiểm thử bước 1 và 2

**Nguyễn Đình Hiếu · 24120310 · Nhóm 04**

> Ảnh bước 2 ghi lại bộ dữ liệu cũ. [Bản v4](../../data-generator/HIEU_02.md) có 220 HLV, 40 ca điều chuyển giữa tháng, 5 tài khoản hoạt động và 52 kiểm tra. Cần chạy lại trên SSMS để xác nhận các thay đổi này.

Kiểm thử trên SQL Server Management Studio ngày 16/12/2026 với hai CSDL `FitLifeHub_Hieu01_BCNF` và `FitLifeHub_Hieu01_Physical`.

| Hạng mục | Kết quả |
|---|---|
| Ràng buộc, trigger và phân quyền | 30/30 ca đạt |
| Hội viên và nhân viên | 80.000 hội viên và 400 nhân viên ở mỗi CSDL |
| Đối chiếu dữ liệu | 46/46 kiểm tra có `SoLoi = 0` |

## Bước 1 · Kiểm tra ràng buộc và phân quyền

Bộ [30 ca kiểm thử](../HIEU_01_tests.sql) đối chiếu mã lỗi thực tế với mã dự kiến. Ví dụ, ở ca 02, trigger trả mã `51301` khi cùng một nhân viên có hai khoảng công tác chồng lấn ở hai chi nhánh. Ca 01 cho phép hai khoảng nối tiếp nhau. Các ca 23–28 kiểm tra quyền truy cập của từng vai trò và tài khoản bị khóa.

[![Kết quả SSMS cho thấy 30 ca đều PASS, gồm cả các ca kiểm tra phân quyền](HIEU_01_Trigger_Test.png)](HIEU_01_Trigger_Test.png)

[Hướng dẫn chạy bộ kiểm thử và ma trận quyền](../HIEU_01.md)

## Bước 2 · Nạp dữ liệu ở phiên bản trước

Cột `SoDongThem` ghi số dòng mới trong lần nạp. Ba hạng hội viên đã có từ lúc tạo bảng nên dòng `HANG_HOI_VIEN` có giá trị 0 ở cả hai CSDL. Bản vật lý có thêm 80.325 tài khoản mẫu đang khóa.

| Dữ liệu | BCNF | Vật lý |
|---|---:|---:|
| Chi nhánh | 12 | 12 |
| Khoảng cung cấp dịch vụ | 80 | 80 |
| Loại dịch vụ | 6 | 6 |
| Hội viên | 80.000 | 80.000 |
| Nhân viên | 400 | 400 |
| Lịch sử công tác | 1.200 | 1.200 |
| Lịch sử lương | 1.200 | 1.200 |
| Tài khoản | Không có bảng này | 80.325 |
| **Tổng dòng mới** | **82.898** | **163.223** |

[![Số dòng thêm vào từng bảng ở bản BCNF và bản vật lý](HIEU_02_Data_Count.webp)](HIEU_02_Data_Count.webp)

### Đối chiếu tính toàn vẹn

Hai ảnh cùng ghi lại một bảng kết quả gồm 46 dòng. Các dòng 12–35 xuất hiện trong cả hai ảnh do cuộn bảng. Tất cả 46 kiểm tra đều có số lỗi bằng 0, bao gồm kiểm tra khóa ngoại, 800 lượt điều chuyển và đối chiếu hai chiều giữa các bảng chung.

| Dòng 1–35 | Dòng 12–46 |
|:---:|:---:|
| [![Các kiểm tra 1 đến 35 đều có số lỗi bằng 0](HIEU_02_Integrity_01.png)](HIEU_02_Integrity_01.png) | [![Các kiểm tra 12 đến 46 đều có số lỗi bằng 0](HIEU_02_Integrity_02.png)](HIEU_02_Integrity_02.png) |

### Tra cứu chi nhánh và đơn giá của HLV theo thời điểm

HLV `NV0001` chuyển từ CN01 sang CN02 ngày 15/06/2026. Đơn giá tăng từ 90.000 đồng lên 100.000 đồng mỗi buổi vào ngày 20/06/2026. Vì vậy, ngày 16/06 HLV đã thuộc CN02 và vẫn hưởng mức 90.000 đồng. Ba thời điểm dưới đây dùng để kiểm tra cách tra cứu lịch sử trước khi tính hoa hồng.

| Thời điểm tra cứu | Chi nhánh | Mã công tác | Đơn giá mỗi buổi |
|---|---|---|---:|
| 14/06/2026 lúc 09:00 | CN01 | CT00002 | 90.000 đồng |
| 16/06/2026 lúc 09:00 | CN02 | CT00003 | 90.000 đồng |
| 21/06/2026 lúc 09:00 | CN02 | CT00003 | 100.000 đồng |

[![Kết quả tra cứu ba thời điểm chuyển chi nhánh và thay đổi đơn giá của NV0001](HIEU_02_Transfer.png)](HIEU_02_Transfer.png)

[Hướng dẫn sinh dữ liệu, nạp SQL và kiểm tra lại](../../data-generator/HIEU_02.md)

## Chạy lại từ mã nguồn trên Git

1. Khởi tạo hai CSDL mới và chạy 30 ca theo [hướng dẫn bước 1](../HIEU_01.md).
2. Trong thư mục `data-generator`, chạy `py seed_member_hr.py --target project`. Mở `output/project/HIEU_02_Nap.sql` trong SSMS và chạy toàn bộ.
3. Kiểm tra 52 giá trị `SoLoi` trong Results. Chạy riêng `output/project/validate_integrity.sql` khi cần xem lại.

Các script 01 và 02 đặt tên CSDL là `FitLifeHub_BCNF_Old` và `FitLifeHub_Physical_New`. Bản chụp phía trên dùng cặp CSDL thử của Hiếu. Giữ tùy chọn mặc định `demo` khi làm việc trên cặp CSDL trong ảnh.
