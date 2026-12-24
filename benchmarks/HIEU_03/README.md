# HIEU-03 · Điều chuyển, hoa hồng PT và xét hạng

Lead Nguyễn Đình Hiếu (24120310). Phối hợp và review Lê Duy Tài (24120432).

## Phạm vi

- File database/04 chứa ba thủ tục HIEU-03 và bảng lưu mốc xét hạng.
- File database/05 chứa hai covering unique index lịch sử công tác và lương. Giữ các khóa UNIQUE đã có ở 02, rà soát chi phí index trùng khóa cùng nhóm.
- Job xét hạng dùng cận 12 tháng theo cùng quy ước ngày giờ của trigger hóa đơn, cộng tổng tháng trọn vẹn và hóa đơn tại hai tháng biên. Lần đầu cần khởi tạo mốc thành công tương ứng thời điểm đã đối chiếu số dư của hội viên. Job chạy lúc 00:05 mỗi ngày qua SQL Server Agent.

## Chạy kiểm thử

1. Chọn CSDL vật lý thử đã có đủ 02 và 03 của nhóm, chạy 00_KiemTra.sql, cài thủ tục và index từ 04/05.
2. Nếu chưa có bản tích hợp, tạo CSDL trống FitLifeHub_Hieu03_Lab và chạy lab/TaoLabTrong.sql. Khi thử trên Lab, chạy riêng đoạn cài đặt thủ tục/index nhưng bỏ lệnh USE FitLifeHub_Physical_New của file chung.
3. Chạy 01_DieuChuyen_22Buoi.sql và 02_CuaSo12Thang.sql. Các bài tự rollback. Mã H3 phải chưa tồn tại trước bài 01.
4. Trên Lab, chạy lab/Nap22Buoi.sql một lần sau khi kiểm thử để giữ dữ liệu mẫu. Kiểm thử lớn dùng lab/Nap100K.sql, tạo thêm 100.000 buổi thuộc 200 HLV và 5.000 hội viên. Tổng số lịch kỳ vọng 100.023 trên Lab sạch có mẫu.
5. Chạy 03_DoiChieuCaThang.sql và 04_DoHieuNang.sql. Bật Actual Execution Plan khi cần chụp minh chứng. Tắt lúc nạp dữ liệu và khi đo thời gian lặp lại. Đo ít nhất 5 lần và so sánh trung vị trên cùng tập dữ liệu đứng yên.
6. Tạo Job FitLifeHub_XetHang_0005, chọn CSDL vật lý thử, Command là EXEC dbo.usp_XetLaiHangHoiVienHangNgay. Lịch Recurring, Daily, Occurs once at 00:05:00. Start Job at Step để kiểm tra, View History để lưu minh chứng. Chọn CSDL tích hợp đúng và khởi tạo mốc chạy trước khi triển khai thật.

## Kết quả ca nghiệp vụ đã xác nhận

| Chi nhánh | Buổi | Range-Join (đ) | Snapshot (đ) |
|---|---:|---:|---:|
| A | 10 | 900.000 | 900.000 |
| B | 12 | 1.160.000 | 1.160.000 |
| Tổng | 22 | 2.060.000 | 2.060.000 |

NSBR04 từ chối điều chuyển vắt qua lịch còn đặt với mã 51504. Ca VĐ4: GOLD 11 triệu hạ SILVER 9 triệu, chạy lại giữ nguyên; điểm Loyalty 110 không đổi.

Một lần đo trên mẫu nhỏ ghi nhận 52 và 3 Logical Reads; elapsed SELECT 716 và 98 ms. Kết quả không đại diện cho mọi kích thước dữ liệu. Tập 100.000 buổi cần đánh giá và bổ sung số liệu thực tế sau khi nạp xong.

## Kết quả benchmark ngày 24/12/2026

- Tổng số lịch hẹn: 100.023.
- Số bản ghi nạp thêm: 100.000.
- Thời gian nạp dữ liệu: 87.087 giây.
- Kiểm tra tính toàn vẹn dữ liệu: PASS.
- Số buổi PT hoàn thành trong tháng 6/2026: 24.022.
- Tổng hoa hồng tháng 6/2026: 2.250.060.000 VNĐ.

| Chỉ số | Range-Join | Snapshot | Mức giảm |
|---|---:|---:|---:|
| CPU Time (ms) | 282 | 94 | 66.67% |
| Elapsed Time (ms) | 1034 | 289 | 72.05% |
| Logical Reads | 1716 | 1705 | 0.64% |
| Số bảng nghiệp vụ truy cập | 3 | 1 | 66.67% |

Snapshot nhanh hơn khoảng 3.58 lần trong lần đo này.
Thời gian thực thi toàn bộ stored procedure: 307 ms.
Kết quả đo trên môi trường Lab, không phải tải thực tế production.

