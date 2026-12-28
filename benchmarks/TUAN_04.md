# `[P2 - TUẤN-04]` · Benchmark 3 Mức & Đánh Đổi Đọc/Ghi (`KB03, KB04, KB05`)

- **Phụ trách:** Văn Đức Tuấn (`23120397`) | **Review chéo:** Nguyễn Sơn Tùng (`23120399`)
- **File thực thi:** [`benchmark_tuan_kb03_04_05.sql`](benchmark_tuan_kb03_04_05.sql) (chạy song song trên `FitLifeHub_BCNF_Old` và `FitLifeHub_Physical_New`, có Warm-up Buffer Cache đạt `Physical Reads = 0` và bọc toàn bộ phép đo ghi trong `BEGIN TRAN ... ROLLBACK TRAN` + `RESEED`).

---

## 1. Kết Quả Hiệu Năng Đọc 3 Mức (`Logical Reads` & `CPU / Elapsed ms`)

Quy mô dữ liệu đồng nhất trên cả 2 CSDL: `CT_HOA_DON` (`300.000`), `HOA_DON` (`180.000`), `LICH_SU_TON_KHO` (`179.686`), `DANG_KY_GOI` (`120.000`), `LICH_HEN_PT` (`102.303`), `HOI_VIEN` (`80.000`), `DON_NHAP_HANG` (`3.300`), `TON_KHO` (`1.800`), `NHAN_VIEN` (`400`), `SAN_PHAM_BAN_LE` (`150`), `DICH_VU_CHI_NHANH` (`80`), `GOI_DICH_VU` (`30`).

| Truy vấn | Nghiệp vụ kiểm chứng | Mức 1 (`BCNF_Old`) Reads (`CPU/El ms`) | Mức 2 (`Physical_New` tắt NC Index) Reads (`CPU/El ms`) | Mức 3 (`Physical_New` bật đủ Index) Reads (`CPU/El ms`) | Mức giảm Reads (`M1 → M3` / `M2 → M3`) |
| :--- | :--- | ---: | ---: | ---: | ---: |
| **`KB03-Q1`** | Xem lịch bận/trống của HLV `NV0144` trong 7 ngày | `1.876` (`15 / 28 ms`) | `2.099` (`15 / 19 ms`) | **`3`** (**`0 / 0 ms`**) | **`-99,84%`** / **`-99,86%`** |
| **`KB03-Q2`** | Hội viên `HV009136` xem 20 lịch PT gần nhất + Đánh giá | `628.607` (`1893 / 682 ms`) | `2.137` (`15 / 19 ms`) | **`41`** (**`0 / 1 ms`**) | **`-99,993%`** / **`-98,08%`** |
| **`KB03-Q3`** | Tìm gói PT còn hạn & còn buổi của Hội viên `HV001003` | `5.787` (`438 / 194 ms`) | `443` (`16 / 27 ms`) | **`5`** (**`0 / 1 ms`**) | **`-99,91%`** / **`-98,87%`** |
| **`KB04-Q1`** | Danh mục gói dịch vụ đang mở bán tại `CN01` | `188` (`0 / 4 ms`) | `188` (`0 / 2 ms`) | **`188`** (**`16 / 3 ms`**) | Giữ PK/UQ *(QT 1, 2)* |
| **`KB04-Q2`** | Kiểm tra tồn kho & cảnh báo tồn thấp 150 SP tại `CN01` | `306` (`0 / 6 ms`) | `307` (`0 / 6 ms`) | **`307`** (**`16 / 11 ms`**) | Giữ PK *(QT 1, 2, 8)* |
| **`KB05-Q1`** | Thẻ kho Cardex 50 biến động gần nhất (`CN10, SP127`) | `3.763` (`63 / 71 ms`) | `3.766` (`47 / 40 ms`) | **`3`** (**`15 / 1 ms`**) | **`-99,92%`** / **`-99,92%`** |
| **`KB05-Q2a`** | Top 10 sản phẩm bán lẻ bán chạy tại `CN01` (6 tháng) | `4.502` (`266 / 322 ms`) | `5.561` (`373 / 141 ms`) | **`4.181`** (`203 / 234 ms`) | `CT_HOA_DON`: **`-54,57%`** (`2.547 → 1.157`) |
| **`KB05-Q2b`** | Top 10 gói dịch vụ bán chạy tại `CN01` (6 tháng) | `4.794` (`327 / 122 ms`) | `5.611` (`344 / 161 ms`) | **`3.817`** (`156 / 149 ms`) | `CT_HOA_DON`: **`-68,87%`** (`2.547 → 793`) |
| **TỔNG** | **Toàn bộ 8 truy vấn (`KB03, KB04, KB05`)** | **`649.823`** (`3002 / 1429 ms`) | **`20.112`** (`810 / 415 ms`) | **`8.545`** (`406 / 400 ms`) | **Tổng: `-98,69%` (OLTP: `-99,91%`)** |

---

## 2. Kết Quả Đo Chi Phí Ghi (`INSERT / UPDATE`) & Đánh Đổi Đọc/Ghi

| Kịch bản Ghi (`ROLLBACK` sạch 100%) | Mức 1 (`BCNF_Old` — không Trigger) | Mức 2 (`Physical_New` — tắt 5 NC Index) | Mức 3 (`Physical_New` — bật đủ 5 NC Index) | Nhận xét Đánh đổi |
| :--- | ---: | ---: | ---: | :--- |
| **`W1a`: `usp_DatLichPT` + `usp_HuyLichPT`** | `13` reads (`0 / 0 ms`) *(không chặn trùng, không trừ buổi)* | **`6.395` reads** (`579 / 575 ms`) | **`136` reads** (**`30 / 15 ms`**) | **Nhanh hơn ~38 lần so với Mức 2** vì `IX_LICH_HEN_PT_HLV_Active` giúp SP & Trigger `RB20` Seek 3 trang thay vì quét 102.303 dòng 3 lần trong vùng khóa! |
| **`W1b`: `usp_HoanThanhBuoiTapPT` (Snapshot + 5 sao)** | *(Không có Snapshot ở GĐ1)* | **`52` reads** (`0 / 7 ms`) | **`60` reads** (**`0 / 5 ms`**) | Chi phí duy trì B-Tree khi chuyển trạng thái sang `'Đã hoàn thành'` chỉ **`+8` trang logic** (`5 ms`). |
| **`W2`: `usp_NhapKhoVaGhiTheKho` + `usp_DieuChinhTonKho`** | `22` reads (`0 / 1 ms`) *(ghi thô)* | **`46` reads** (`30 / 8 ms`) | **`52` reads** (**`0 / 5 ms`**) | Duy trì `IX_LSTK_CN_SP_ThoiDiem` chỉ tốn **`+3` trang/dòng thẻ kho**, đổi lại đọc Cardex giảm từ `3.763` xuống **`3` trang**. |

---

## 3. Hướng Dẫn Chạy Lại & Chụp Ảnh `Actual Execution Plan` Trên SSMS

1. Mở [`benchmark_tuan_kb03_04_05.sql`](benchmark_tuan_kb03_04_05.sql) bằng **SSMS**, nhấn **`Ctrl + M`** (*Include Actual Execution Plan*).
2. Nhấn **`F5`** chạy toàn bộ file 1 lần để kiểm chứng toàn bộ log `STATISTICS IO / TIME` (cuối file tự động `REBUILD` bật lại 100% chỉ mục với `BiTat = 0`).
3. Để chụp ảnh từng cặp Trước / Sau lưu vào [`screenshots/`](screenshots/), bôi đen từng khối có nhãn `[CHUP ANH SSMS: ...]` ở **Phần 1 (Mức 1)** và **Phần 3 (Mức 3)** rồi nhấn `F5`:
   - `KB03_Q1_M1_Before.png` & `KB03_Q1_M3_After.png`
   - `KB03_Q2_M1_Before.png` & `KB03_Q2_M3_After.png`
   - `KB04_M1_Before.png` & `KB04_M3_After.png`
   - `KB05_Q1_M1_Before.png` *(hoặc `KB05_Q1_M2_BeforeIndex.png`)* & `KB05_Q1_M3_After.png`
   - `KB05_Q2_M1_Before.png` & `KB05_Q2_M3_After.png`
