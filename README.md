# FitLife Hub — Đồ Án Cơ Sở Dữ Liệu Nâng Cao (CSC12002 - Nhóm 04)

Repository lưu trữ mã nguồn **CSDL Mức Vật lý (MS SQL Server)**, **Bộ sinh dữ liệu lớn (>= 70.000 dòng/bảng)**, **Kịch bản đo kiểm hiệu năng (Benchmark)** và **Ứng dụng Web mô phỏng** cho hệ thống quản lý chuỗi 12 phòng tập **FitLife Hub**.

* **Quản lý tiến độ (Trello):** https://trello.com/b/NJepBbsZ/csdlncgiaidoan2
* **Báo cáo nhóm:** Soạn thảo trực tuyến trên Google Docs (không đẩy file `.docx`/`.pdf` lên repo này).

---

## Thành viên & Phân công 2 Cặp Song Hành (25% / người)

| Thành viên | MSSV | Cặp phối hợp | Mảng phụ trách chính |
| :--- | :---: | :---: | :--- |
| **Nguyễn Sơn Tùng** | `23120399` | Cặp 1 (`Tùng ↔ Tuấn`) | Check-in QR `< 50ms` (VĐ1), Partition `CHECK_IN`, Báo cáo Tỷ lệ Lấp đầy (KB01, KB02, KB09) |
| **Văn Đức Tuấn** | `23120397` | Cặp 1 (`Tuấn ↔ Tùng`) | Đặt lịch PT chống trùng giờ (VĐ2), Gói dịch vụ, Sản phẩm & Tồn kho (KB03, KB04, KB05) |
| **Nguyễn Đình Hiếu** | `24120310` | Cặp 2 (`Hiếu ↔ Tài`) | Hội viên, Chi nhánh, Nhân sự, Điều chuyển & Hoa hồng PT (VĐ5), Bảo mật & Đĩa (KB06, KB07) |
| **Lê Duy Tài** | `24120432` | Cặp 2 (`Tài ↔ Hiếu`) | Hóa đơn, Xét hạng Loyalty tức thì (VĐ4), Partition `HOA_DON` & Báo cáo Doanh thu (VĐ3, KB08, KB10) |

---

[Bước 1 · Lược đồ và phân quyền](benchmarks/HIEU_01.md) · [Bước 2 · Nạp dữ liệu v4](data-generator/HIEU_02.md) · [Bàn giao mã và lịch sử HLV](data-generator/handoff/README.md) · [Kết quả SSMS · 30/30 ca đạt và 52/52 kiểm tra không có lỗi](benchmarks/screenshots/README.md)

## Cấu trúc Thư mục

```text
FitLifeHub_Source/
├── database/              # Script SQL Server chạy tuần tự từ 01 -> 06
├── data-generator/        # Script Python phát sinh dữ liệu lớn (>= 70.000 - 600.000 dòng/bảng)
├── benchmarks/            # Kịch bản đo STATISTICS IO/TIME, test đồng thời & ảnh Execution Plan
└── app/
    ├── backend/           # API Server kết nối MS SQL Server gọi Stored Procedures
    └── frontend/          # Giao diện Web mô phỏng theo 4 lát cắt nghiệp vụ
```

---

## Quy ước Làm việc trên Git (Tránh xung đột code)

1. **Không push trực tiếp lên nhánh `main`** khi đang code dở.
2. Mỗi thành viên tạo nhánh riêng theo tên mảng của mình:
   * Tùng: `git checkout -b feat/tung-checkin`
   * Tuấn: `git checkout -b feat/tuan-pt-kho`
   * Hiếu: `git checkout -b feat/hieu-hr-member`
   * Tài: `git checkout -b feat/tai-invoice-report`
3. Trước khi code mới, luôn kéo bản mới nhất từ `main`: `git pull origin main`.
4. Làm xong tính năng hoặc file SQL nào thì tạo **Pull Request** để bạn cùng cặp review rồi merge vào `main`.
