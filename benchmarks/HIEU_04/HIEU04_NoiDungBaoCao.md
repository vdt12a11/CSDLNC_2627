# HIEU-04 — Benchmark KB06, KB07 và ước lượng không gian đĩa
**Nguyễn Đình Hiếu (24120310)** | Review chéo: Lê Duy Tài (24120432)

## 1. Phương pháp thực nghiệm
- Hai CSDL: FitLifeHub_BCNF_Old (20 bảng, M1) và FitLifeHub_Physical_New (26 bảng). M2: Physical trước script 05. M3: Physical sau script 05 của nhánh đã tích hợp tại thời điểm đo (index và phân vùng CHECK_IN).
- Cùng tập dữ liệu: 80.000 hội viên, 180.000 hóa đơn, 120.000 đăng ký gói, 570.000 CHECK_IN, 102.303 lịch PT, 400 nhân viên; tháng 06/2026 có 4.215 buổi PT hoàn thành.
- Cùng tham số: mốc 01/11/2026, hội viên HV000020 cho Q2b, chi nhánh CN01 cho truy vấn nhân sự, toàn hệ thống khi báo cáo hoa hồng tháng 06/2026.
- Mỗi truy vấn chạy 1 lần làm nóng và 5 lần đo STATISTICS IO/TIME. Trung vị 5 lần, không cộng parse/compile time vào thời gian thực thi SELECT. Chụp Actual Execution Plan riêng. 0 ms là giới hạn độ phân giải đo, không phải thời gian thực bằng 0.
- Chế độ CHECK đối chiếu 8 truy vấn OLD/NEW: 8/8 PASS, không thiếu snapshot. Thao tác ghi chạy trong transaction và rollback. Không thay đổi tập dữ liệu giữa các mức do thao tác ghi.
- Tần suất nghiệp vụ theo phân công: KB06 cao (800–2.000/ngày); KB07 thấp nhưng phức tạp (13–30/tháng). Tần suất này là yêu cầu thiết kế, không phải số lượt truy cập đo trong lab.

## 2. Kết quả 3 mức

### Logical reads (số trang logic)
| Mã | Tác vụ | M1 | M2 | M3 | Giảm M1→M3 |
| --- | --- | --- | --- | --- | --- |
| KB06_Q1a | Tra cứu SĐT | 6 | 6 | 6 | 0,0% |
| KB06_Q1b | Tra cứu CCCD | 6 | 6 | 6 | 0,0% |
| KB06_Q2a | Thống kê gói sắp hết hạn 30 ngày | 7.782 | 3.326 | 2.736 | 64,8% |
| KB06_Q2b | Gói sắp hết hạn theo hội viên | 3.722 | 441 | 6 | 99,8% |
| KB06_Q3 | Không check-in 30 ngày | 5.632 | 6.053 | 3.101 | 44,9% |
| KB07_Q1 | Nhân sự tại chi nhánh | 83 | 83 | 69 | 16,9% |
| KB07_Q2 | Lương / đơn giá hiệu lực | 197 | 197 | 183 | 7,1% |
| KB07_Q3 | Hoa hồng và hiệu suất PT tháng | 1.696 | 2.099 | 33 | 98,1% |

### CPU time và elapsed time (ms, trung vị)
| Mã | CPU M1 | CPU M2 | CPU M3 | Elapsed M1 | Elapsed M2 | Elapsed M3 |
| --- | --- | --- | --- | --- | --- | --- |
| KB06_Q1a | 0 | 0 | 0 | 0 | 0 | 0 |
| KB06_Q1b | 0 | 0 | 0 | 0 | 0 | 0 |
| KB06_Q2a | 370 | 110 | 109 | 181 | 123 | 126 |
| KB06_Q2b | 63 | 31 | 0 | 87 | 23 | 0 |
| KB06_Q3 | 284 | 187 | 141 | 100 | 89 | 142 |
| KB07_Q1 | 0 | 0 | 0 | 1 | 1 | 1 |
| KB07_Q2 | 15 | 0 | 0 | 2 | 1 | 1 |
| KB07_Q3 | 63 | 31 | 16 | 73 | 53 | 19 |

### Chi phí ghi (logical reads, trung vị)
| Mã | Tác vụ | M1 | M2 | M3 |
| --- | --- | --- | --- | --- |
| KB06_W1 | Đăng ký hội viên | 11 | 11 | 13 |
| KB07_W1 | Điều chuyển nhân sự | 18 | 5.213 | 3.121 |
| KB07_W2 | Cập nhật lương / đơn giá | 22 | 2.176 | 85 |

- M1 ghi DML đơn giản, M2/M3 kèm trigger, ràng buộc lịch sử và procedure kiểm tra bao phủ, nên không kết luận NEW chậm hơn chỉ bằng đối chiếu chi phí ghi với OLD. So sánh M2/M3 mới có cùng logic nghiệp vụ.
- Các log W1/W2 có STATISTICS TIME của nhiều câu lệnh lồng nhau trong trigger/procedure; không cộng tất cả thời gian lồng nhau để tránh đếm trùng. File log gốc lưu bằng chứng IO/TIME. Bảng ghi ở trên tổng hợp logical reads theo từng lần đo.

### Nhận xét KB06
- Q1a/Q1b giữ 6 logical reads ở cả ba mức nhờ UNIQUE SĐT/CCCD đã có từ schema. Không tạo thêm index trùng.
- Q2a: 7.782 → 3.326 → 2.736 reads; NEW bỏ nối HOA_DON và CT_HOA_DON khi tìm gói của hội viên. Thời gian 181 → 123 → 126 ms. Lọc ngày hết hạn toàn hệ thống vẫn phải đọc tập rộng vì MaHV là cột đầu của index active.
- Q2b: 3.722 → 441 → 6 reads, giảm 99,8%; M2 23 ms, M3 đồng hồ báo 0 ms. Index IX_DANG_KY_GOI_HV_Active được thiết kế cho lọc theo MaHV và hạn gói.
- Q3: 5.632 → 6.053 → 3.101 reads, M3 giảm 44,9% so với OLD, nhưng elapsed M3 142 ms > M1 100 ms và M2 89 ms. Không tuyên bố tăng tốc elapsed ở Q3. Index/partition giúp giảm đọc nhưng hình thức phép kết, chi phí CPU và môi trường đo cũng ảnh hưởng thời gian.
- W1: M3 tốn 13 reads thay vì 11 ở M1/M2 do thêm chi phí duy trì index.

### Nhận xét KB07
- Q1/Q2: cấu trúc khoảng lịch sử cơ bản giữ nguyên. Index IX_LSCT_CN_TuLuc hỗ trợ truy cập theo chi nhánh và thời điểm; UNIQUE(MaNV, TuLuc) có sẵn trong schema. Không tạo lại hai unique index trùng khóa.
- Q3: OLD phải range join lịch sử công tác và lương; NEW dùng chi nhánh và đơn giá snapshot tại lúc bắt đầu tập. Tháng 06/2026 có 4.215 buổi hoàn thành, mỗi buổi OLD khớp đúng một record công tác và một record lương. M3 với IX_LICH_HEN_PT_Completed_Commission chỉ 33 reads, giảm 98,1% so với OLD; elapsed 73 → 19 ms. Báo cáo group theo MaHLV, MaCN nên không dồn hoa hồng vào chi nhánh hiện tại.
- W1 giảm 5.213 → 3.121 reads từ M2 sang M3; W2 2.176 → 85. NEW bảo vệ snapshot và các khoảng lịch sử, có chi phí kiểm tra thêm. Q2 lấy mức lương hiệu lực, không giả định quy tắc phân bổ lương theo ngày hoặc chấm công.
- Hạn chế: đây là một máy, bộ dữ liệu mô phỏng và 5 lần warm-cache, không suy diễn cam kết SLA production.

## 3. Đồ thị con đường truy xuất (Chap07)
Chèn các PNG sau vào báo cáo (tệp Draw.io có 3 trang chỉnh sửa):
1. HIEU04_DT_KB06.png — OLD/NEW: truy xuất hồ sơ, gói tập, check-in.
2. HIEU04_DT_KB07_HoaHong.png — OLD range join và NEW snapshot.
3. HIEU04_DT_KB07_NhanSu.png — đường logic tra lịch sử và thao tác ghi ở cả OLD/NEW.

Ký hiệu: nút elip biểu diễn quan hệ; khóa // thuộc tính; cung có hướng với bản số (min, trung bình, max), một dấu mũi tên cho tối đa 1 bộ và hai dấu cho nhiều bộ. Bản số lấy từ HIEU04_Profile; phạm vi toàn bộ dữ liệu trừ những cung lọc 30 ngày, mốc CN01 hoặc tháng 06/2026 được ghi rõ. Đây là đường logic theo bài giảng, không mô tả thứ tự vật lý mà optimizer luôn chọn.

Các số bản ghi quan trọng: OLD HOI_VIEN→HOA_DON (0,2.25,12), HOA_DON→CT_HOA_DON (1,1.6667,2), CT_HOA_DON→DANG_KY_GOI (0,0.4,1); NEW HOI_VIEN→DANG_KY_GOI (0,1.5,12). Cả hai HOI_VIEN→CHECK_IN (0,7.125,76); trong 30 ngày trước mốc, trên 75.356 hội viên hoạt động đã đăng ký: (0,0.6052,19). NHAN_VIEN→LICH_SU_CONG_TAC (1,3,5), NHAN_VIEN→LICH_SU_LUONG (3,3,3).

## 4. Ước lượng không gian đĩa 1 năm — Bước 2.4 Chap09
Bản Chap09 được cung cấp biểu diễn Bước 2.4 ở trang 68–69 (có ví dụ cộng tỷ lệ chi phí vào kích thước record). Sử dụng bộ dữ liệu mô phỏng làm quy mô tại cuối kỳ một năm, gồm cả dữ liệu nghiệp vụ và danh mục/lịch sử hiện có; không nhân thêm 12 vì KL đã là số dòng tại quy mô này. Không phải dự báo tăng trưởng thêm năm thứ hai.

- Block SQL Server: 8 KiB.
- R (byte/record): kích thước record IN_ROW trung bình có trọng số theo record_count ở mức lá heap/clustered, lấy từ sys.dm_db_index_physical_stats. Không lấy kích thước của index phụ vào R. R đã làm tròn 2 chữ số từ kết quả SSMS nên phép tính là ước lượng.
- KL: số dòng heap hoặc clustered index của mỗi bảng, từ sys.dm_db_partition_stats, không cộng lặp dòng của nonclustered index.
- Data = R × KL. Chi phí chỉ mục mô hình chọn 25% (phân công cho phép 20–30%). Tổng dự toán = R × KL × 1,25. 1 MiB = 1.048.576 byte; 1 GiB = 1.024 MiB.
- Đối chiếu thực tế: tổng used_page_count của data (index_id 0/1) và index phụ (index_id > 1), mỗi trang 8 KiB; đây là trang đang sử dụng, không phải kích thước file cấp phát hay dung lượng log.

| Bảng | KL (dòng) | R (byte) | Data (MiB) | Index 25% (MiB) | Tổng (MiB) |
| --- | --- | --- | --- | --- | --- |
| CHECK_IN | 570.000 | 53,00 | 28,8105 | 7,2026 | 36,0131 |
| CHI_NHANH | 12 | 161,83 | 0,0019 | 0,0005 | 0,0023 |
| CHI_TIEU_THANG_HOI_VIEN | 167.318 | 38,00 | 6,0635 | 1,5159 | 7,5794 |
| CT_HOA_DON | 300.000 | 62,60 | 17,9100 | 4,4775 | 22,3875 |
| CUA_KIEM_SOAT | 48 | 69,17 | 0,0032 | 0,0008 | 0,0040 |
| DANG_KY_GOI | 120.000 | 89,88 | 10,2859 | 2,5715 | 12,8574 |
| DICH_VU_CHI_NHANH | 80 | 41,00 | 0,0031 | 0,0008 | 0,0039 |
| DON_NHAP_HANG | 3.300 | 110,64 | 0,3482 | 0,0870 | 0,4352 |
| GOI_DICH_VU | 30 | 102,67 | 0,0029 | 0,0007 | 0,0037 |
| HANG_HOI_VIEN | 3 | 40,00 | 0,0001 | 0,0000 | 0,0001 |
| HOA_DON | 180.000 | 127,56 | 21,8971 | 5,4743 | 27,3714 |
| HOI_VIEN | 80.000 | 177,59 | 13,5490 | 3,3873 | 16,9363 |
| LICH_HEN_PT | 102.303 | 161,43 | 15,7497 | 3,9374 | 19,6871 |
| LICH_SU_CONG_TAC | 1.200 | 95,68 | 0,1095 | 0,0274 | 0,1369 |
| LICH_SU_DIEM_HANG | 178.800 | 65,99 | 11,2524 | 2,8131 | 14,0655 |
| LICH_SU_LUONG | 1.200 | 56,00 | 0,0641 | 0,0160 | 0,0801 |
| LICH_SU_TON_KHO | 179.686 | 165,43 | 28,3484 | 7,0871 | 35,4355 |
| LOAI_DICH_VU | 6 | 26,00 | 0,0001 | 0,0000 | 0,0002 |
| LOAI_SAN_PHAM | 8 | 54,00 | 0,0004 | 0,0001 | 0,0005 |
| LUOT_CHECK_IN_DANG_MO | 240 | 47,00 | 0,0108 | 0,0027 | 0,0134 |
| NHAN_VIEN | 400 | 84,27 | 0,0321 | 0,0080 | 0,0402 |
| SAN_PHAM_BAN_LE | 150 | 117,49 | 0,0168 | 0,0042 | 0,0210 |
| TAI_KHOAN | 80.329 | 101,94 | 7,8094 | 1,9523 | 9,7617 |
| THONG_KE_DOANH_THU_NGAY | 2.880 | 49,00 | 0,1346 | 0,0336 | 0,1682 |
| THONG_KE_LAP_DAY_KHUNG_GIO | 78.256 | 31,00 | 2,3136 | 0,5784 | 2,8919 |
| TON_KHO | 1.800 | 50,00 | 0,0858 | 0,0215 | 0,1073 |
| **Tổng 26 bảng** | 2.048.049 | — | 164,8033 | 41,2008 | 206,0041 |

**Kết luận:** dữ liệu logic khoảng 164,80 MiB. Dự toán cộng 25% chi phí index là 206,00 MiB (khoảng 0,201 GiB); phạm vi 20–30% = 197,76–214,24 MiB. Tổng thực dùng của bảng và index phụ là 327,43 MiB (khoảng 0,320 GiB), gồm 177,65 MiB data và 149,78 MiB index phụ.

Index phụ thực tế bằng 84,3% dung lượng data đang dùng; CHECK_IN có nhiều index và phân vùng. Tỷ lệ 25% là giả định bài tập, không phải chi phí index đo được. Cần dựa trên mức thực dùng cộng dự phòng tăng trưởng, free space, log và backup nếu cấp phát dung lượng thực tế. File HIEU04_UocLuongDungLuong.xlsx có đầy đủ 26 dòng, công thức và cột đối chiếu thực tế.

## 5. Minh chứng
- SQL: benchmarks/benchmark_hieu_kb06_07.sql.
- Log: 6 file STATISTICS IO/TIME M1/M2/M3 READ và WRITE.
- Ảnh: HIEU04_00_Check.png; theo báo cáo thực hiện, 12 ảnh HIEU04_[KB06_Q2b/KB06_Q3/KB07_Q1/KB07_Q3]_M[1/2/3].png. Đối chiếu ảnh thực tế tại thư mục screenshots trước khi nộp.
- Đồ thị: HIEU04_DoThiTruyXuat_KB06_KB07.drawio và 3 PNG.
- Dung lượng: HIEU04_UocLuongDungLuong.xlsx.
