# HIEU-02 · Nạp bảng cha của FitLife Hub

Nguyễn Đình Hiếu (24120310) phụ trách. Lê Duy Tài (24120432) review. Nhánh `feat/hieu-hr-member`.

[Bộ mã cho Tùng, Tuấn và Tài](handoff/README.md) · [Mã Python](seed_member_hr.py) · [Ảnh SSMS bước 1 và kết quả nâng cấp v4](../benchmarks/screenshots/README.md)

## Đã có hai CSDL thử của Hiếu

1. Mở cửa sổ SSMS mới trên máy có `FitLifeHub_Hieu01_BCNF` và `FitLifeHub_Hieu01_Physical`. Dùng tài khoản có quyền đọc và ghi cả hai CSDL. Giữ nguyên bước 1.
2. Với bản ZIP v4, mở `output/demo/HIEU_02_Nap.sql` trong thư mục `data-generator` và nhấn **F5** chạy toàn bộ. Tệp đã chứa dữ liệu. Bản SQL tải riêng có cùng nội dung. Chỉ chạy một trong hai bản.
3. Trong **Results**, kiểm tra 52 dòng `SoLoi = 0`, 220 HLV, 5 tài khoản đang hoạt động và `SoHLVDieuChuyen = 40`. Xem ví dụ NV0001 ở bảng cuối. Trong **Messages**, tìm `HIEU-02: PASS v4`. Chạy riêng `output/demo/validate_integrity.sql` nếu muốn chụp lại kết quả.
4. Sau khi kiểm tra đạt, bàn giao [thư mục handoff](handoff/README.md) trước khi các bạn sinh dữ liệu giao dịch. Trong lần nâng cấp cặp thử ngày 16/12/2026, cả 52 dòng đều có `SoLoi = 0`. Xem [kết quả SSMS](../benchmarks/screenshots/README.md).

Nếu cần tạo **cặp thử hoàn toàn mới** từ ZIP, chạy `output/demo/HIEU_01_SSMS_v2.sql` một lần trước bước 2. Tệp khởi tạo sẽ dừng nếu trùng tên CSDL.

### Số dòng dự kiến khi chạy v4

| Trạng thái ban đầu | BCNF thêm | Vật lý thêm | BCNF sửa | Vật lý sửa |
|---|---:|---:|---:|---:|
| Hai CSDL vừa khởi tạo, đã có ba hạng | 82.898 | 163.227 | 0 | 0 |
| Đã nạp bộ demo cũ với 80.325 tài khoản | 0 | 4 | 698 | 703 |
| Chạy lại cùng bộ v4 trước khi sinh giao dịch | 0 | 0 | 0 | 0 |

Bản demo nâng cấp các dòng trùng khớp với mẫu cũ. Mỗi CSDL cập nhật sức chứa của 12 chi nhánh, chức vụ của 4 nhân viên, 600 khoảng công tác và 82 khoảng lương. Bản vật lý còn mở 5 tài khoản và thêm 4 tài khoản HLV đang khóa. Giữ nguyên mã hội viên, nhân viên, chi nhánh, mã công tác và mã lương.

Bộ nạp dùng một giao dịch cho cả hai CSDL trên cùng SQL Server. Dòng xung đột hoặc kiểm tra lỗi sẽ làm giao dịch hoàn tác. Nếu gặp `51606` hoặc `51607`, đối chiếu bảng trong Messages và các dòng lỗi trong Results. Lỗi `51608` báo cặp demo đã có lịch PT, hóa đơn, đăng ký gói hoặc check-in. Dừng nâng cấp và dùng cặp thử riêng để bảo toàn giao dịch đang có.

## Sinh lại từ Git hoặc nạp cho nhóm

Mở terminal trong `data-generator`. Dùng Python 3.9 trở lên với thư viện chuẩn. Trên Windows có thể dùng `python` thay `py`.

| Mục đích | Lệnh |
|---|---|
| Chạy 15 kiểm thử Python | `py -m unittest -v test_hieu` |
| Sinh SQL cho hai CSDL thử của Hiếu | `py seed_member_hr.py` |
| Sinh SQL cho CSDL Mức 1 và Mức 2 của nhóm | `py seed_member_hr.py --target project` |
| Sinh và nạp trực tiếp qua sqlcmd với Windows Authentication | `py seed_member_hr.py --target project --server ".\SQLEXPRESS"` |

Với CSDL nhóm, khởi tạo `FitLifeHub_BCNF_Old` và `FitLifeHub_Physical_New` theo [hướng dẫn bước 1](../benchmarks/HIEU_01.md). Chạy 01, 02, 03 và 06 rồi mở `output/project/HIEU_02_Nap.sql` trong SSMS và nhấn F5. Nếu đã dùng `--server` với tên instance thực tế thì bỏ qua thao tác F5. Chế độ `project` chỉ thêm dòng còn thiếu và đối chiếu dữ liệu. Cơ chế nâng cấp bản cũ dành riêng cho `demo`.

Mỗi lần sinh sẽ tạo 9 CSV, SQL nạp, SQL kiểm tra, `summary.json` và tệp tài khoản cục bộ trong `output/<target>`. Trạng thái PASS trong JSON phản ánh kiểm tra bằng Python. Để xác nhận kết quả SQL Server, xem Messages và Results trong SSMS. SQL dùng `OPENJSON` và `DECOMPRESS`, cần mức tương thích từ 130.

Dùng seed `24120310` cho cả nhóm với mốc 16/12/2026. Lệnh mặc định cập nhật 8 CSV trong `handoff`. Nếu đổi seed hoặc dùng thư mục xuất khác, bộ mã riêng nằm trong `<output>/<target>/handoff`.

## Dữ liệu sau khi nạp

| Bảng | Số dòng | Quy ước |
|---|---:|---|
| HANG_HOI_VIEN | 3 | Silver 0, Gold 10.000.000, Platinum 30.000.000 đồng |
| LOAI_DICH_VU | 6 | Danh mục dùng chung với Tuấn, DV04 là PT 1-1 |
| CHI_NHANH | 12 | TP.HCM, Hà Nội, Đà Nẵng và Cần Thơ. Mở 05:00–22:00, sức chứa 150–300 người |
| DICH_VU_CHI_NHANH | 80 | 72 khoảng còn mở và 8 khoảng Sauna đã kết thúc |
| HOI_VIEN | 80.000 | Mỗi cột CCCD, SĐT, email có đủ 80.000 giá trị riêng biệt |
| NHAN_VIEN | 400 | 220 HLV gồm NV0001–NV0216 và NV0397–NV0400, 12 quản lý, 96 lễ tân, 72 bán hàng |
| LICH_SU_CONG_TAC | 1.200 | 800 lượt điều chuyển. Đúng 40 HLV chuyển giữa tháng vào 15/06/2026 |
| LICH_SU_LUONG | 1.200 | Cả 40 HLV tăng đơn giá 10.000 đồng mỗi buổi vào 20/06/2026 |
| TAI_KHOAN | 80.329 | Chỉ có ở bản vật lý. 5 tài khoản hoạt động, 80.324 tài khoản khóa |

Mọi hội viên bắt đầu ở hạng Silver với 0 điểm và 0 đồng chi tiêu trước khi Tài sinh hóa đơn. Có 76.000 hồ sơ hoạt động, 2.400 tạm khóa và 1.600 ngừng hoạt động. Dữ liệu đều là giả lập.

## Tài khoản mẫu cho Web App

| Tên đăng nhập | Vai trò | Hồ sơ |
|---|---|---|
| hv000001 | Hội viên | HV000001 |
| nv0229 | Lễ tân | NV0229 |
| nv0001 | HLV | NV0001 |
| nv0218 | Quản lý chi nhánh | NV0218 |
| gd0001 | Giám đốc | NV0217 |

Mật khẩu ngẫu nhiên của từng bản nằm trong `output/<target>/tai_khoan_demo.local.json`. Giữ tệp này cùng bộ SQL đã nạp. Cùng thư mục thì chạy lại Python sẽ dùng lại thông tin demo. Nếu sinh từ Git trên máy khác, mật khẩu mới sẽ khác. Git bỏ qua thư mục output. Khi bàn giao ID chỉ gửi thư mục handoff.

Tên đăng nhập và vai trò thuộc ứng dụng. Bảng lưu chuỗi `pbkdf2_sha256$600000$salt$hash`. Hàm `verify_demo` trong [demo_accounts.py](demo_accounts.py) giúp backend kiểm tra sau khi xác nhận tài khoản đang hoạt động. Giám đốc là vai trò cấp công ty gắn với hồ sơ NV0217. Bộ sinh không tạo SQL Server login hoặc cấp quyền DB. Khi kết nối các view cá nhân ở bước Web, cần ánh xạ người dùng theo [quy ước bước 1](../benchmarks/HIEU_01.md).
