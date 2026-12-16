# HIEU-01 · Hội viên, chi nhánh, nhân sự và phân quyền

Nguyễn Đình Hiếu (24120310) phụ trách phần này. Lê Duy Tài (24120432) là người review dự kiến. Nhánh `feat/hieu-hr-member` kế thừa bản `f6c7c57` của Tuấn trong ZIP để dùng chung `LOAI_DICH_VU` và `LICH_HEN_PT`. Dùng `git diff origin/main...HEAD` để xem riêng thay đổi của Hiếu.

[Xem kết quả 30/30 ca đạt và ảnh chụp SSMS](screenshots/README.md)

## Chạy trên SSMS

1. Dùng SQL Server 2016 SP1 trở lên và tài khoản có quyền tạo CSDL, tạo user thử nghiệm và phân quyền trong hai CSDL. Chọn máy thử chưa có hai CSDL bên dưới. Các file 01 và 02 là script khởi tạo một lần.
2. Chạy lần lượt các file trong `database` theo bảng dưới đây. Mỗi lần chạy chọn toàn bộ file. File 04 và 05 vẫn là khung của nhóm.
3. Mở cửa sổ mới, chạy toàn bộ `benchmarks/HIEU_01_tests.sql`. Mỗi ca chạy trong một giao dịch và được hoàn tác, kể cả khi bắt lỗi. Cột IDENTITY của lịch PT có thể nhảy số.
4. Xem cột `KetQua`, đối chiếu `CanNhan` và `ThucTe`. Kỳ vọng 30 dòng PASS. Ca 02 phải nhận mã 51301, ca 03 nhận 51302 và ca 01 nhận 0. Nếu có FAIL, xem `ChiTiet` hoặc các dòng FAIL trong Messages. Lưu ảnh Results khi review.

| Thứ tự | Tệp | Nội dung |
|---|---|---|
| 1 | `01_schema_bcnf_old.sql` | `FitLifeHub_BCNF_Old` có 7 bảng của Hiếu theo GĐ1, 8 bảng của Tuấn và 3 bảng của Tùng. |
| 2 | `02_schema_physical_new.sql` | `FitLifeHub_Physical_New` có 8 bảng của Hiếu, 8 bảng của Tuấn và 5 bảng của Tùng. Thêm tài khoản, chi tiêu 12 tháng và khóa đích cho hoa hồng PT. |
| 3 | `03_triggers_constraints.sql` | Cài trigger trên bản vật lý. Mã 51301–51313 thuộc phần nhân sự. |
| 4 | `06_views_security.sql` | Tạo 5 role, các view và trigger đăng ký hội viên (51314). Có thể chạy lại 03 và 06 sau khi chỉnh sửa. |

Nếu có bảng `DANG_KY_GOI` của Tùng, các ca 18–22 và 25 tự tạo gói PT và đăng ký của hai hội viên trong giao dịch thử. Các khóa ngoại và trigger vẫn hoạt động. Khi nhóm thêm `CT_HOA_DON` và khóa ngoại tới chi tiết hóa đơn, cần bổ sung hóa đơn mẫu tương ứng cho các ca này.

Ảnh 30/30 ghi lại lần chạy trên cặp CSDL thử trước khi tích hợp phần của Tùng. Chạy lại bộ kiểm thử trên cặp CSDL nhóm mới tạo để xác nhận kết quả tích hợp.

## Quy ước tích hợp

- Mã định danh dùng `VARCHAR(20)` để tương thích với phần của Tuấn. Ba mã hạng là `SILVER`, `GOLD`, `PLATINUM`. Phần hóa đơn của Tài cập nhật điểm, hạng và `ChiTieu12ThangHienTai` sau thanh toán, hủy hoặc hoàn tiền.
- Các khoảng là `[TuLuc, DenLuc)`. Hai khoảng nối tiếp tại T được phép. Thời điểm T thuộc khoảng mới. `NULL` biểu thị chưa có mốc kết thúc. Dịch vụ có thể mở lại sau một khoảng ngừng.
- Trigger kiểm tra chồng lấn, khoảng hở giữa các dòng và lịch PT liên quan sau mỗi câu lệnh. Khi điều chuyển, đóng khoảng cũ và mở khoảng mới trong cùng một giao dịch. Trong thủ tục nghiệp vụ ở 04, gọi `EXEC dbo.usp_NS_KiemTraBaoPhu @MaNV` sau khi ghi đủ công tác và lương, trước `COMMIT` cho từng nhân viên bị tác động. Bước này kiểm tra cả mốc vào làm và nghỉ việc. Không cấp quyền sửa trực tiếp các bảng lịch sử cho role ứng dụng.
- Với quyết định có hiệu lực trong tương lai, lấy chức vụ hiện hành theo lịch sử như các view trong 06. Cần đồng bộ cột `NHAN_VIEN.ChucVu` khi đến ngày hiệu lực nếu ứng dụng đọc cột này trực tiếp.
- Khi đặt lịch, phần của Tuấn kiểm tra thời gian và HLV. Phần của Hiếu kiểm tra lại khi đổi lịch, bảo vệ các buổi đã đặt khi điều chuyển hoặc dừng dịch vụ và đối chiếu hoa hồng lúc hoàn thành.

## Ma trận quyền

Mỗi database user có tên trùng `TAI_KHOAN.TenDangNhap` và thuộc một role phù hợp. Không dùng chung một database user cho nhiều cá nhân khi gọi các view này. Tất cả role được xem danh mục chi nhánh đang hoạt động và các hạng. Không role nào được đọc trực tiếp bảng tài khoản.

| Role | Quyền riêng |
|---|---|
| Role_HoiVien | Xem hồ sơ, điểm, hạng và chi tiêu của chính mình. |
| Role_LeTan | Đăng ký, tra cứu hội viên toàn chuỗi, sửa họ tên, SĐT, email, giới tính và ngày sinh. Không sửa hạng hay điểm. View đăng ký chỉ tiếp nhận dữ liệu và trả về 0 dòng khi đọc, tránh lộ CCCD. |
| Role_HLV | Xem lịch dạy của mình. |
| Role_QuanLyCN | Xem nhân sự hiện tại tại chi nhánh đang quản lý. |
| Role_GiamDoc | Xem nhân sự và lương hiện hành toàn hệ thống. Giám đốc là vai trò ứng dụng gắn với MaNV. |

## Nội dung gửi Tài review

**Tiêu đề PR** — [HIEU-01] Thêm bảng hội viên, nhân sự, kiểm tra lịch sử và phân quyền SQL Server

- [ ] Xác nhận mã hạng, kiểu khóa, giá trị mặc định và giao diện cập nhật điểm của phân hệ hóa đơn.
- [ ] Chạy bộ test trên SQL Server, kiểm tra riêng các ca chồng lấn, cập nhật nhiều dòng và hoa hồng. Đính kèm ảnh Results.
- [ ] Kiểm tra các quyền với 5 user thử và thống nhất cách ánh xạ tài khoản của backend.
- [ ] Đối chiếu phần Tuấn trước khi merge. Nếu main chưa có commit của Tuấn, diff so với main sẽ bao gồm cả phần đó.

Tham khảo Microsoft Learn về [khóa khi kiểm tra khoảng](https://learn.microsoft.com/en-us/sql/t-sql/queries/hints-transact-sql-table), [GRANT theo đối tượng và cột](https://learn.microsoft.com/en-us/sql/t-sql/statements/grant-object-permissions-transact-sql) và [REVOKE](https://learn.microsoft.com/en-us/sql/t-sql/statements/revoke-object-permissions-transact-sql).
