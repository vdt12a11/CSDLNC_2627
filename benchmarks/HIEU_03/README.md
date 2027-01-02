# HIEU-03 · Điều chuyển, hoa hồng PT và xét hạng

Lead Nguyễn Đình Hiếu (24120310). Phối hợp và review Lê Duy Tài (24120432).

## Phạm vi

- Slice 3 trong `database/04_stored_procedures.sql` chứa bốn thủ tục điều chuyển, tính hoa hồng PT, đồng bộ chức vụ và xét hạng. Bản cài mới dùng 26 bảng của `02`.
- Job xét hạng đối soát toàn bộ hội viên ở mỗi lần chạy, kể cả lần đầu và sau khi gián đoạn. Cửa sổ từ `DATEADD(MONTH,-12,@LucTinh)` đến `@LucTinh` bao gồm cả hai đầu. Job cộng tổng tháng trọn vẹn và hóa đơn đã thanh toán trong hai tháng biên. Hội viên không còn chi tiêu trong kỳ về SILVER với số dư 0. Job chỉ cập nhật chi tiêu và hạng khi có chênh lệch.
- Slice 3 trong `database/05_partitions_indexes.sql` dùng `IX_LSCT_CN_TuLuc` cho KB07. Hai khóa `UQ_LSCT_NV_Tu` và `UQ_LSL_NV_Tu` đã hỗ trợ tra lịch sử theo nhân viên. KB06 tra SĐT và CCCD qua UNIQUE. KB10 đếm theo hạng bằng `IX_HOI_VIEN_MaHang` vì `usp_PhanBoHangHoiVien` chỉ nhóm theo hạng. Chỉ mục hẹp này giảm chi phí ghi khi chi tiêu và điểm thay đổi.
- `database/06_views_security.sql` cấp quyền điều chuyển và xem hoa hồng cho quản lý chi nhánh và giám đốc. Quản lý chỉ xem hoa hồng tại chi nhánh mình quản lý và điều chuyển nhân viên thuộc chi nhánh đó. Giám đốc có thêm quyền chạy hai thủ tục định kỳ.

Khi chạy độc lập, job ghi tối đa 500 hồ sơ mỗi đợt. Khóa ứng dụng chỉ tuần tự hóa các lượt xét hạng. Job so sánh hạng, chi tiêu và điểm với giá trị ban đầu trước khi ghi để tránh đè lên kết quả POS. Nếu bị gián đoạn, lượt tiếp theo đối soát lại toàn bộ. Nếu bên gọi đã mở giao dịch, các đợt ghi cùng thuộc giao dịch đó.

## Lịch SQL Server Agent

1. Sau khi cài `04`, chạy `database/07_job_dong_bo_chuc_vu.sql` bằng tài khoản có quyền tạo job. Script tạo `FitLifeHub_Physical_New_DongBoChucVu` chạy mỗi phút theo giờ máy chủ. Chạy lại script để xác minh cấu hình. Nếu dùng CSDL thử khác, đặt `@CSDL` theo tên đích trước khi chạy.
2. Mỗi lượt gọi `dbo.usp_DongBoChucVuDenHan` và cập nhật chức vụ theo khoảng `[TuLuc, DenLuc)` đang có hiệu lực. Khi Agent khởi động lại, lượt tiếp theo tự cập nhật các hồ sơ đã đến hạn. Có thể chạy `ChucVuDenHan.sql` thủ công trên CSDL đã chọn để kiểm tra.
3. Chạy `database/08_job_xet_hang.sql` để cài lịch xét hạng 00:05 mỗi ngày. Mặc định job là `FitLifeHub_Physical_New_XetHang_0005`. Script dùng lại job cũ `FitLifeHub_XetHang_0005` nếu bước chạy khớp CSDL và lệnh. Khi chạy lại, script kiểm tra đích, lệnh và lịch. Kết quả cần có `JobBat = 1`, `LichBat = 1` và `GioChayMoiNgay = 00:05:00`. Kiểm tra trạng thái dịch vụ SQL Server Agent, lần chạy tiếp theo và View History sau khi chọn Start Job at Step.

## Chạy kiểm thử

1. Chọn CSDL vật lý thử đã có đủ 02 và 03 của nhóm, chạy `00_KiemTra.sql` rồi cài 04, 05 và 06. Trên bản đã cài PR cũ, kiểm tra bảng mốc và hai index trùng khóa còn tồn tại trước khi đánh giá số bảng và index. Bản mới không dùng các đối tượng đó.
2. Nếu chưa có bản tích hợp, tạo CSDL trống `FitLifeHub_Hieu03_Lab` và chạy `lab/TaoLabTrong.sql`. Trên Lab chỉ chạy các đoạn Slice 3 trong 04 và 05, bỏ lệnh USE của file chung. Thư mục `lab/` dành riêng cho dữ liệu mẫu và benchmark.
3. Chạy `01_DieuChuyen_22Buoi.sql` và `02_CuaSo12Thang.sql` trên CSDL thử chưa có mã H3. Cả hai tự rollback. Ca 01 kiểm tra chức vụ trước và sau mốc hiệu lực, rồi chạy lại để xác nhận không sửa thêm. Ca 02 kiểm tra hạ hạng lần đầu, hóa đơn hoàn tiền và tính lặp lại.
4. Trên Lab, chạy `lab/Nap22Buoi.sql` một lần sau khi kiểm thử để giữ dữ liệu mẫu. Kiểm thử lớn dùng `lab/Nap100K.sql`, tạo thêm 100.000 buổi thuộc 200 HLV và 5.000 hội viên. Tổng số lịch kỳ vọng 100.023 trên Lab sạch có mẫu.
5. Chạy `03_DoiChieuCaThang.sql` và `04_DoHieuNang.sql`. Bật Actual Execution Plan khi cần chụp minh chứng. Tắt lúc nạp dữ liệu và khi đo thời gian lặp lại. Đo ít nhất 5 lần và so sánh trung vị trên cùng tập dữ liệu đứng yên.

## Kiểm thử đồng thời job xét hạng và POS ngày 31/12/2026

**Môi trường.** SQL Server 2025 Developer, READ COMMITTED, `READ_COMMITTED_SNAPSHOT` tắt. Bản thử dùng Slice 3 của PR #13 cùng mã POS, trigger và index trên `origin/main` tại `0587f9a`. Dữ liệu tổng hợp gồm 80.000 hội viên, 180.000 hóa đơn đã thanh toán và 180.000 dòng chi tiêu tháng. Trước mỗi lần đo, 20.000 hồ sơ được đặt về GOLD và 11 triệu đồng để mô phỏng khoản 2 triệu đồng đã hết hạn 7 ngày.

**Cách chạy**

1. Dùng bản cài thử riêng có đủ 02–06, bao gồm cả hai thủ tục POS của Slice 4. Đặt tên CSDL thử là `FitLifeHub_PR13_POS`. Khi cài trên cùng máy với CSDL khác, dùng tên tệp phân vùng CHECK_IN riêng cho bản thử. Kiểm tra tên CSDL trong câu lệnh USE trước khi chạy.
2. Nạp một lần [05_XetHang_POS_DuLieu.sql](05_XetHang_POS_DuLieu.sql) vào CSDL thử trống. Dữ liệu lịch sử dùng chế độ nạp hàng loạt như `seed_invoice_backfill.py`. Hai kết nối đo mở mới với trigger hoạt động. Mỗi lượt thêm một hóa đơn thử và hoàn tiền trên chính hóa đơn đó.
3. Dùng Python 3.10 trở lên, pyodbc và ODBC Driver 18. Tài khoản Windows cần quyền đọc `sys.dm_exec_requests`, `sys.dm_exec_session_wait_stats` và chạy các thủ tục trên bản thử. Từ thư mục gốc chạy các lệnh dưới đây. Tham số `--server` và `--database` chọn instance và CSDL thử nếu khác mặc định.

```powershell
python benchmarks/HIEU_03/05_XetHang_POS.py --runs 3
python benchmarks/HIEU_03/05_XetHang_POS.py --runs 3 --delay-ms 2000
python benchmarks/HIEU_03/05_XetHang_POS.py --runs 3 --solo
```

Phiên A chạy `usp_XetLaiHangHoiVienHangNgay`. Phiên B xác nhận A đang chạy qua `sys.dm_exec_requests` rồi gọi `usp_LapVaThanhToanHoaDon` hoặc `usp_HoanTienHoaDon`. Tham số `--delay-ms` dời thời điểm bắt đầu POS, còn `--solo` chạy POS sau khi job kết thúc. Job chạy với giao dịch tự động của SQL Server, không có WAITFOR. Thời gian POS tính từ khi gọi thủ tục đến khi nhận kết quả. Chờ khóa là chênh lệch tổng `wait_time_ms` của các loại `LCK_M_*` trên phiên B trước và sau lệnh POS. Cột này đo tất cả chờ khóa của phiên B trong lệnh.

**Kết quả trước khi sửa.** Trên `268f471`, ba lượt đối chứng `--solo` đều đạt với 0 ms chờ khóa. Khi chạy đồng thời, thanh toán mất 1.966,0 ms, trong đó chờ khóa 1.931 ms. Lượt hoàn tiền tiếp theo hoàn tất nhưng job bị chọn làm nạn nhân deadlock 1205. Chạy lại job sửa 19.999 hồ sơ còn lại. Bản thử trung gian dùng READ COMMITTED và một lệnh ghi cho cả tập vẫn khiến POS chờ 868 ms khi thanh toán và 691 ms khi hoàn tiền lúc bắt đầu sau 2 giây.

**Kết quả sau khi sửa.** Phiên A có SPID 53, phiên B có SPID 54. Đơn vị thời gian là ms.

| Trễ POS | Lượt | Thao tác | Thời gian job | Hồ sơ job sửa | Thời gian POS | Chờ khóa POS | Kết quả |
|---:|---:|---|---:|---:|---:|---:|---|
| 0 | 1 | Thanh toán | 5777,3 | 19.999 | 112,2 | 0 | PASS |
| 0 | 1 | Hoàn tiền | 6129,5 | 19.999 | 25,8 | 0 | PASS |
| 0 | 2 | Thanh toán | 5520,2 | 19.999 | 123,4 | 0 | PASS |
| 0 | 2 | Hoàn tiền | 5622,7 | 19.999 | 21,0 | 0 | PASS |
| 0 | 3 | Thanh toán | 5531,2 | 19.999 | 73,4 | 0 | PASS |
| 0 | 3 | Hoàn tiền | 5659,3 | 19.999 | 27,7 | 0 | PASS |
| 2.000 | 1 | Thanh toán | 5527,0 | 20.000 | 176,2 | 19 | PASS |
| 2.000 | 1 | Hoàn tiền | 5416,4 | 19.999 | 35,7 | 0 | PASS |
| 2.000 | 2 | Thanh toán | 5415,4 | 20.000 | 90,4 | 15 | PASS |
| 2.000 | 2 | Hoàn tiền | 5480,4 | 19.999 | 51,2 | 22 | PASS |
| 2.000 | 3 | Thanh toán | 5613,6 | 20.000 | 78,0 | 0 | PASS |
| 2.000 | 3 | Hoàn tiền | 5675,9 | 19.999 | 18,4 | 0 | PASS |

Cả 12 lượt đều đạt. Thời gian chờ khóa lớn nhất là 22 ms. Mỗi lượt job xét đủ 80.000 hội viên. Khi POS cập nhật trước, job giữ lại kết quả của trigger cho HV1 và sửa 19.999 hồ sơ còn lại. Khi job sửa HV1 trước, POS tính lại từ hóa đơn. Với gần 20.000 hồ sơ cần ghi, thời gian job dao động từ 5,4 đến 6,1 giây.

Sau thanh toán 2 triệu đồng, HV1 có GOLD, 11 triệu đồng trong kỳ, 130 điểm và một sự kiện PAYMENT. Sau hoàn tiền, HV1 có SILVER, 9 triệu đồng, 110 điểm và thêm đúng một sự kiện REFUND. Cả 79.999 hồ sơ khác đều về SILVER với 9 triệu đồng. Chạy lại job cập nhật 0 hồ sơ. `validate_integrity.sql` trả về **0 lỗi** trên 180.021 hóa đơn sau toàn bộ lượt đo và đối chứng.

**Nghiệm thu lịch.** Trên bản cài thử, chạy lại `08_job_xet_hang.sql` vẫn chỉ có một lịch. `msdb` xác nhận job và lịch đều bật, chạy một lần mỗi ngày lúc 00:05. Agent báo lần chạy tiếp theo lúc 00:05 ngày 01/01/2027. Lần chạy thủ công qua `sp_start_job` lúc 21:38:26 ngày 31/12/2026 thành công với `run_status = 1`. Lịch 00:05 được xác minh qua cấu hình và thời điểm chạy tiếp theo. Bản thử được dọn sau khi đo.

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
