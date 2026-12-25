# HIEU-03 · Điều chuyển, hoa hồng PT và xét hạng

Lead Nguyễn Đình Hiếu (24120310). Phối hợp và review Lê Duy Tài (24120432).

## Phạm vi

- Slice 3 trong `database/04_stored_procedures.sql` chứa bốn thủ tục điều chuyển, tính hoa hồng PT, đồng bộ chức vụ và xét hạng. Bản cài mới dùng 26 bảng của `02`.
- Job xét hạng đối soát toàn bộ hội viên ở mỗi lần chạy, kể cả lần đầu và sau khi gián đoạn. Cửa sổ từ `DATEADD(MONTH,-12,@LucTinh)` đến `@LucTinh` bao gồm cả hai đầu. Job cộng tổng tháng trọn vẹn và hóa đơn đã thanh toán trong hai tháng biên. Hội viên không còn chi tiêu trong kỳ về SILVER với số dư 0. Job chỉ cập nhật chi tiêu và hạng khi có chênh lệch.
- Slice 3 trong `database/05_partitions_indexes.sql` dùng `IX_LSCT_CN_TuLuc` cho KB07. Hai khóa `UQ_LSCT_NV_Tu` và `UQ_LSL_NV_Tu` đã hỗ trợ tra lịch sử theo nhân viên. KB06 tra SĐT và CCCD qua UNIQUE. KB10 đếm theo hạng bằng `IX_HOI_VIEN_MaHang` vì `usp_PhanBoHangHoiVien` chỉ nhóm theo hạng. Chỉ mục hẹp này giảm chi phí ghi khi chi tiêu và điểm thay đổi.
- `database/06_views_security.sql` cấp quyền điều chuyển và xem hoa hồng cho quản lý chi nhánh và giám đốc. Quản lý chỉ xem hoa hồng tại chi nhánh mình quản lý và điều chuyển nhân viên thuộc chi nhánh đó. Giám đốc có thêm quyền chạy hai thủ tục định kỳ.

## Lịch SQL Server Agent

1. Sau khi cài `04`, chạy `database/07_job_dong_bo_chuc_vu.sql` bằng tài khoản có quyền tạo job. Script tạo `FitLifeHub_Physical_New_DongBoChucVu` chạy mỗi phút theo giờ máy chủ. Chạy lại script để xác minh cấu hình. Nếu dùng CSDL thử khác, đặt `@CSDL` theo tên đích trước khi chạy.
2. Mỗi lượt gọi `dbo.usp_DongBoChucVuDenHan` và cập nhật chức vụ theo khoảng `[TuLuc, DenLuc)` đang có hiệu lực. Khi Agent khởi động lại, lượt tiếp theo tự cập nhật các hồ sơ đã đến hạn. Có thể chạy `ChucVuDenHan.sql` thủ công trên CSDL đã chọn để kiểm tra.
3. Cấu hình job `FitLifeHub_XetHang_0005` với bước T-SQL `EXEC dbo.usp_XetLaiHangHoiVienHangNgay;` trên CSDL vật lý đích. Đặt lịch Daily lúc 00:05, kiểm tra tên CSDL, giờ chạy và trạng thái Enabled trong SQL Server Agent. Lần đầu có thể chạy ngay bằng Start Job at Step.

## Chạy kiểm thử

1. Chọn CSDL vật lý thử đã có đủ 02 và 03 của nhóm, chạy `00_KiemTra.sql` rồi cài 04, 05 và 06. Trên bản đã cài PR cũ, kiểm tra bảng mốc và hai index trùng khóa còn tồn tại trước khi đánh giá số bảng và index. Bản mới không dùng các đối tượng đó.
2. Nếu chưa có bản tích hợp, tạo CSDL trống `FitLifeHub_Hieu03_Lab` và chạy `lab/TaoLabTrong.sql`. Trên Lab chỉ chạy các đoạn Slice 3 trong 04 và 05, bỏ lệnh USE của file chung. Thư mục `lab/` dành riêng cho dữ liệu mẫu và benchmark.
3. Chạy `01_DieuChuyen_22Buoi.sql` và `02_CuaSo12Thang.sql` trên CSDL thử chưa có mã H3. Cả hai tự rollback. Ca 01 kiểm tra chức vụ trước và sau mốc hiệu lực, rồi chạy lại để xác nhận không sửa thêm. Ca 02 kiểm tra hạ hạng lần đầu, hóa đơn hoàn tiền và tính lặp lại.
4. Trên Lab, chạy `lab/Nap22Buoi.sql` một lần sau khi kiểm thử để giữ dữ liệu mẫu. Kiểm thử lớn dùng `lab/Nap100K.sql`, tạo thêm 100.000 buổi thuộc 200 HLV và 5.000 hội viên. Tổng số lịch kỳ vọng 100.023 trên Lab sạch có mẫu.
5. Chạy `03_DoiChieuCaThang.sql` và `04_DoHieuNang.sql`. Bật Actual Execution Plan khi cần chụp minh chứng. Tắt lúc nạp dữ liệu và khi đo thời gian lặp lại. Đo ít nhất 5 lần và so sánh trung vị trên cùng tập dữ liệu đứng yên.

## Kết quả ca nghiệp vụ đã xác nhận

| Chi nhánh | Buổi | Range-Join (đ) | Snapshot (đ) |
|---|---:|---:|---:|
| A | 10 | 900.000 | 900.000 |
| B | 12 | 1.160.000 | 1.160.000 |
| Tổng | 22 | 2.060.000 | 2.060.000 |

NSBR04 từ chối điều chuyển vắt qua lịch còn đặt với mã 51504. Chức vụ giữ nguyên trước hạn, cập nhật khi đến hạn và giữ nguyên khi chạy lại.

| Hội viên | Trước lần đầu | Sau lần đầu và lần chạy lại | Điểm Loyalty |
|---|---|---|---:|
| H3_HV4, hóa đơn vừa hết hạn | GOLD, 11 triệu | SILVER, 9 triệu | 110 |
| H3_HV5, hóa đơn hết hạn 7 ngày | GOLD, 11 triệu | SILVER, 0 đồng | 110 |

Một lần đo trên mẫu nhỏ ghi nhận 52 và 3 Logical Reads; elapsed SELECT 716 và 98 ms. Kết quả không đại diện cho mọi kích thước dữ liệu.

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

