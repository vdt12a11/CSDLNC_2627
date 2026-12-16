# HIEU-02 · Nạp hội viên và nhân sự FitLife Hub

[Xem ảnh nạp dữ liệu, 46 kiểm tra toàn vẹn và ví dụ điều chuyển HLV](../benchmarks/screenshots/README.md)

## Dùng với cặp CSDL thử đã PASS 30/30

1. Trong SSMS, mở kết nối mới đến máy chủ đã chạy HIEU-01 bằng tài khoản có quyền đọc và ghi cả hai CSDL. Kiểm tra `FitLifeHub_Hieu01_BCNF` và `FitLifeHub_Hieu01_Physical` cùng tồn tại.
2. Mở `output/demo/HIEU_02_Nap.sql` và nhấn **F5** chạy toàn bộ. File đã chứa dữ liệu. Không cần chạy lại 01, 02 hay nhập từng CSV. Phần dài bắt đầu bằng 0x là dữ liệu nén từ Python.
3. Trong **Results**, xem số dòng thêm và cột `SoLoi`. Khi nạp lần đầu sau HIEU-01, 3 hạng đã có ở cả hai CSDL. Dự kiến thêm 82.898 dòng ở BCNF và 163.223 dòng ở Physical. Chạy lại cùng bộ mẫu sẽ thêm 0 dòng. Trong **Messages**, tìm `HIEU-02: PASS`.
4. Muốn chụp lại kết quả kiểm tra, chạy `output/demo/validate_integrity.sql`. File này chỉ đọc dữ liệu nghiệp vụ. Đợt kiểm tra ban đầu có 46 dòng, tất cả phải có `SoLoi = 0`.

Nếu chỉ lấy source từ Git, chạy Python bên dưới để tạo thư mục output trước. Bản ZIP giao kèm đã có dữ liệu mẫu demo.

## Tự sinh bằng Python

Dùng Python 3.9 trở lên. Mở Terminal trong `CSDLNC_2627/data-generator`. Bộ sinh chỉ cần thư viện chuẩn. Trên Windows có thể dùng `python` thay cho `py`.

```powershell
py generate_hieu.py
py -m unittest -v test_hieu
```

Lệnh đầu tạo 9 CSV, file SQL nạp dữ liệu, file SQL kiểm tra và `summary.json` trong `output/demo`. Trạng thái PASS trong JSON chỉ xác nhận kiểm tra phía Python. CSV dùng UTF-8 BOM. Khi xem trong Excel, chọn kiểu Text cho các cột mã, SĐT và CCCD.

| Mục đích | Lệnh trong thư mục data-generator | CSDL đích |
|---|---|---|
| Sinh file cho cặp thử của Hiếu | `py generate_hieu.py` | FitLifeHub_Hieu01_BCNF và FitLifeHub_Hieu01_Physical |
| Sinh file cho cặp dùng chung sau khi chạy 01, 02, 03, 06 | `py generate_hieu.py --target project` | FitLifeHub_BCNF_Old và FitLifeHub_Physical_New |
| Sinh và nạp trực tiếp vào cặp thử | `py generate_hieu.py --server ".\SQLEXPRESS"` | Thay tên instance mẫu bằng đúng tên máy chủ SSMS |

Chỉ lệnh có `--server` gọi SQL Server trực tiếp. Cách này dùng `sqlcmd` có trong PATH và Windows Authentication. Cách F5 chạy được khi máy không có sqlcmd. Chọn một cách nạp. File SQL cần SQL Server 2016 SP1 trở lên, mức tương thích của CSDL vật lý từ 130. Tham khảo [OPENJSON](https://learn.microsoft.com/en-us/sql/t-sql/functions/openjson-transact-sql) và [DECOMPRESS](https://learn.microsoft.com/en-us/sql/t-sql/functions/decompress-transact-sql).

## Quy ước ghép dữ liệu

| Bảng | Dòng mỗi CSDL | Mã và cách dùng |
|---|---:|---|
| HANG_HOI_VIEN | 3 | SILVER, GOLD, PLATINUM. Giữ ba ngưỡng của HIEU-01. |
| LOAI_DICH_VU | 6 | DV01 Gym, DV02 Yoga, DV03 GroupX, DV04 PT 1-1, DV05 Spa, DV06 Sauna. Đây là danh mục dùng chung với Tuấn. |
| CHI_NHANH | 12 | CN01–CN12, mở cửa từ 05 giờ đến 22 giờ. |
| DICH_VU_CHI_NHANH | 80 | 72 khoảng còn mở và 8 khoảng Sauna đã kết thúc. |
| NHAN_VIEN | 400 | NV0001–NV0216 là HLV, NV0217–NV0228 là quản lý, NV0229–NV0324 là lễ tân, NV0325–NV0400 bán hàng. |
| LICH_SU_CONG_TAC | 1.200 | 316 người từng điều chuyển, tổng cộng 800 lần. Dùng đúng MaCongTac và MaCN tại thời điểm lập hóa đơn hoặc dạy PT. |
| LICH_SU_LUONG | 1.200 | 800 lần đổi lương. Lấy đơn giá có hiệu lực ở thời điểm bắt đầu buổi tập. |
| HOI_VIEN | 80.000 | HV000001–HV080000. Trong đó 76.000 hồ sơ hoạt động, 2.400 tạm khóa, 1.600 ngừng hoạt động. |
| TAI_KHOAN | 80.325 ở Physical | 80.000 hội viên, 216 HLV, 96 lễ tân, 12 quản lý, 1 tài khoản giám đốc mô phỏng gắn NV0217. |

- Seed mặc định là `24120310`, mốc dữ liệu 16/12/2026. Giữ seed mặc định khi cả nhóm dùng chung. `--seed` thay đổi thông tin mẫu và ngày đăng ký, chỉ phù hợp cho một cặp CSDL riêng.
- 65.000 mã hội viên đầu đăng ký trước năm 2025. Khi tạo lượt tập, Tùng cần đối chiếu ngày đăng ký, gói hợp lệ và trạng thái. Hồ sơ hoạt động chưa chứng minh hội viên có gói còn hạn.
- SĐT và CCCD là chuỗi giả lập. Không dùng để liên hệ hoặc định danh. Mọi tài khoản được khóa, cột MatKhauHash chứa dấu hiệu vô hiệu `!SEED_DISABLED!`. Không tạo mật khẩu, login, database user hay tự cấp role. Chức vụ bán hàng không có role riêng trong 06.
- Chưa có hóa đơn nên mọi hội viên bắt đầu ở Silver, 0 điểm và 0 chi tiêu. Giá trị ChiTieu12ThangHienTai trên bản vật lý dùng mặc định 0. Tài cập nhật lại khi nạp hóa đơn. File HOI_VIEN.csv dùng các cột chung của cả hai bản.
- Nạp bộ mẫu này **trước** các giao dịch của Tùng, Tuấn và Tài. Không chèn lại cùng mã loại dịch vụ. Phần kiểm tra ban đầu so với bộ mẫu cố định, có thể báo lệch sau khi nhóm đã cập nhật giao dịch, điểm, trạng thái hoặc tài khoản.

## Ví dụ kiểm tra hoa hồng

Ba dòng cuối Results minh họa kết quả tra lịch sử của NV0001. Đây là ba thời điểm kiểm tra, không tạo lịch hẹn giả trong bảng của Tuấn.

| Ngày tập lúc 9 giờ | Chi nhánh | Mã công tác | Đơn giá mỗi buổi |
|---|---|---|---:|
| 14/06/2026 | CN01 | CT00002 | 90.000 đồng |
| 16/06/2026 | CN02 | CT00003 | 90.000 đồng |
| 21/06/2026 | CN02 | CT00003 | 100.000 đồng |

## Nếu gặp lỗi

- 51601–51604 thường do chọn sai cặp CSDL, chưa có bảng/trigger hoặc mức tương thích quá thấp.
- 51605 báo số dòng giải nén không đúng. Mở lại toàn bộ file do Python sinh.
- 51606, 51607 hoặc 2627 có thể xuất hiện khi dữ liệu đã khác bộ mẫu. Xem bảng và mã trong Messages, đối chiếu danh mục dịch vụ và dữ liệu cũ trước khi hợp nhất. Script chỉ thêm dòng còn thiếu và hoàn tác cả hai CSDL khi phát hiện xung đột. Không xóa bảng hay tắt trigger để nạp.
- Chạy `py generate_hieu.py --help` để xem tùy chọn. Git bỏ qua thư mục output để không đưa dữ liệu lớn vào PR.
