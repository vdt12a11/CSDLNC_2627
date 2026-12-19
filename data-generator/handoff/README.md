# FitLife Hub · Mã dùng chung cho các bảng con

Nguyễn Đình Hiếu · 24120310 · Bộ dữ liệu v4 · Seed `24120310` · Ngày tham chiếu 16/12/2026

Chỉ dùng sau khi Hiếu nạp xong các bảng cha và SSMS báo `HIEU-02: PASS v4`. Cả nhóm dùng cùng phiên bản CSV. Tất cả mã là chuỗi, tệp dùng UTF-8 BOM. Khi đọc bằng Python, dùng `encoding="utf-8-sig"` và `csv.DictReader`. Thời gian theo giờ địa phương, ô `DenLuc` để trống là khoảng còn mở.

| Tệp | Số dòng dữ liệu | Dùng cho |
|---|---:|---|
| [member_ids.csv](member_ids.csv) | 80.000 | Tùng và Tài lấy MaHV, ngày đăng ký và trạng thái |
| [branch_ids.csv](branch_ids.csv) | 12 | Cả nhóm lấy MaCN, giờ mở cửa, giờ đóng cửa và sức chứa |
| [branch_services.csv](branch_services.csv) | 80 | Tuấn chọn dịch vụ đang có ở chi nhánh. DV04 là PT 1-1 |
| [employee_ids.csv](employee_ids.csv) | 400 | Tài lấy MaNV, chức vụ và chi nhánh hiện tại |
| [employee_work_history.csv](employee_work_history.csv) | 1.200 | Tài tra MaCongTac và MaCN theo thời điểm lập hóa đơn |
| [pt_work_history.csv](pt_work_history.csv) | 660 | Tuấn tra MaNV của HLV, MaCN và MaCongTac cho lịch PT |
| [pt_salary_history.csv](pt_salary_history.csv) | 660 | Tuấn và Tài tra đơn giá hoa hồng tại thời điểm bắt đầu tập |
| [pt_transfer_demo.csv](pt_transfer_demo.csv) | 40 | Kiểm tra VĐ5 theo mã HLV, mã công tác, chi nhánh và hai đơn giá |
| [package_sales.csv](package_sales.csv) | Sinh khi chạy seed hóa đơn | Tùng dùng để nạp `DANG_KY_GOI` đúng theo dòng bán gói trong `CT_HOA_DON` |
| [retail_sales.csv](retail_sales.csv) | Sinh khi chạy seed hóa đơn | Tuấn dùng để ghi sổ kho cho sản phẩm trong hóa đơn đã thanh toán |

## Quy tắc ghép

- Tùng chỉ tạo đăng ký từ `NgayDangKy` trở đi. Kiểm tra hạn gói và trạng thái khi sinh lượt vào phòng.
- Tuấn gán `LICH_HEN_PT.MaHLV` bằng `MaNV` trong lịch sử HLV. Chọn một khoảng thỏa `TuLuc <= BatDau` và `DenLuc` trống hoặc `KetThuc <= DenLuc`. Áp dụng cùng điều kiện cho dịch vụ DV04 ở chi nhánh và kiểm tra giờ mở cửa. Đối chiếu gói của hội viên với bảng đăng ký do Tùng sinh.
- Khi chốt buổi hoàn thành, lấy `MaCongTacSnapshot` và `MaCN` trên cùng một dòng lịch sử. Lấy `DonGiaHoaHongSnapshot` từ khoảng lương có `TuLuc <= BatDau` và (`DenLuc` trống hoặc `BatDau < DenLuc`). Hai lịch sử có thể thay đổi vào hai ngày khác nhau.
- Tài tra công tác theo giờ lập hóa đơn với cùng quy tắc nửa mở. Cột `MaCNHienTai` chỉ mô tả thời điểm cuối của bộ mẫu.
- `package_sales.csv` có đúng các cột `MaHD, MaCTHD, MaHV, MaGoi, MaLoaiDV, NgayLap, SoLuong, TrangThaiHD`; không tự nạp đăng ký gói từ script hóa đơn để tránh chồng dữ liệu Tùng.
- `retail_sales.csv` có `MaHD, MaCTHD, MaCN, MaSP, SoLuong, NgayLap, MaNVLap, TrangThaiHD`; ghi nhận sổ kho chỉ cho `TrangThaiHD = Đã thanh toán`, sau khi bảng tồn kho của Tuấn đã được nạp.

## Ví dụ cho HLV NV0001

| Bắt đầu buổi tập | MaCN | MaCongTac | Đồng mỗi buổi |
|---|---|---|---:|
| 14/06/2026 09:00 | CN01 | CT00002 | 90.000 |
| 16/06/2026 09:00 | CN02 | CT00003 | 90.000 |
| 21/06/2026 09:00 | CN02 | CT00003 | 100.000 |

Nếu chốt đủ ba buổi thì CN01 ghi nhận 90.000 đồng và CN02 ghi nhận 190.000 đồng. Cả 40 HLV đều chuyển lúc 00:00 ngày 15/06 và tăng đơn giá 10.000 đồng lúc 00:00 ngày 20/06/2026.
