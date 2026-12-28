# `[P2 - TUNG-04]` · Phân Tích Chap09 & Benchmark 3 Mức (`KB01, KB02, KB09`)

- **Phụ trách:** Nguyễn Sơn Tùng (`23120399`) | **Review chéo:** Văn Đức Tuấn (`23120397`)
- **File thực thi:** [`benchmark_tung_kb01_02_09.sql`](benchmark_tung_kb01_02_09.sql) (chạy trên `FitLifeHub_BCNF_Old` và `FitLifeHub_Physical_New`, có Warm-up Buffer Cache đạt `Physical Reads = 0` và bọc giao dịch ghi trong `BEGIN TRAN ... ROLLBACK TRAN` + `RESEED`).

---

## 1. Kết Quả Hiệu Năng Đọc 3 Mức (`Logical Reads` & `CPU / Elapsed ms`)

Quy mô dữ liệu thực nghiệm đồng nhất trên `FitLifeHub_BCNF_Old` và `FitLifeHub_Physical_New`: `CHECK_IN` (`570.000`), `DANG_KY_GOI` (`110.000`), `HOI_VIEN` (`80.000`), `THONG_KE_LAP_DAY_KHUNG_GIO` (`55.805`), `LUOT_CHECK_IN_DANG_MO` (`240`), `DICH_VU_CHI_NHANH` (`80`), `CUA_KIEM_SOAT` (`48`), `CHI_NHANH` (`12`).

| Truy vấn | Nghiệp vụ kiểm chứng | Mức 1 (`BCNF_Old`) Reads (`CPU/El ms`) | Mức 2 (`Physical_New` tắt NC Index) Reads (`CPU/El ms`) | Mức 3 (`Physical_New` bật đủ Index + Partition) Reads (`CPU/El ms`) | Mức giảm Reads (`M1 → M3`) |
| :--- | :--- | ---: | ---: | ---: | ---: |
| **`KB01-Q1`** | Xác thực quyền Check-in QR (`HV000001`, `CN01`) | `4.286` (`47 / 31 ms`) | `21` (`0 / 0 ms`) | **`13`** (**`0 / 0 ms`**) | **`-99,70%`** |
| **`KB02-Q1`** | Lịch sử 20 lượt vào/ra gần nhất của 1 hội viên *(đủ `c.TenCua`)* | `3.525` (`31 / 36 ms`) | `3.960` (`47 / 46 ms`) | **`72`** (**`0 / 0 ms`** *warm*) | **`-97,96%`** *(CHECK_IN: `3.465 → 12`)* |
| **`KB02-Q2`** | Danh sách đang Check-in + Partition Elimination Q1/2026 | `7.485` (`63 / 67 ms`) | `286` (`0 / 2 ms`) | **`286`** (**`0 / 2 ms`**) | **`-96,18%`** *(Q1/2026: `3.465 → 206`)* |
| **`KB09-Q1`** | Báo cáo Tỷ lệ lấp đầy 7 ngày (`CN01`) | `3.469` (`62 / 59 ms`) | `20` (`0 / 7 ms`) | **`20`** (**`16 / 1 ms`**) | **`-99,42%`** |
| **TỔNG** | **Toàn bộ 4 truy vấn đọc (`KB01, KB02, KB09`)** | **`18.765`** (`203 / 192 ms`) | **`4.287`** (`47 / 55 ms`) | **`391`** (**`16 / 3 ms`** *warm*) | **`-97,92%`** *(Time: `192 → 3 ms`)* |

> **Lưu ý kỹ thuật từ kết quả đo:**
> - **`KB01-Q1` ở Mức 2 (`21` reads):** Do mẫu `HV000001` nằm ngay các trang đầu của `PK_DANG_KY_GOI` nên `SELECT TOP 1` dừng sớm ngay trang đầu. Nếu gặp hội viên ở giữa/cuối bảng, Mức 2 phải quét tới `~444` trang trong khi Mức 3 (`IX_DANG_KY_GOI_HV_Active`) vẫn giữ ổn định `~13` trang.
> - **`KB02-Q1` ở Mức 3 (`72` reads):** Đã đồng nhất cột `c.TenCua` (JOIN `CUA_KIEM_SOAT`) với Mức 1. `IX_CHECK_IN_HV_ThoiGianVao` là **Aligned Partitioned Index** (phân vùng theo `ThoiGianVao`), nên khi xem lịch sử toàn thời gian (không lọc `ThoiGianVao`), SQL Server `Index Seek` qua 7 phân vùng (`0 Key Lookup`) rồi `Sort` nhẹ `15` dòng để gộp kết quả theo `ThoiGianVao DESC`.

---

## 2. Kết Quả Đo Chi Phí Ghi (`INSERT / UPDATE` Check-in & Check-out)

| Kịch bản Ghi (`ROLLBACK` + `RESEED` sạch 100%) | Mức 1 (`BCNF_Old` — ghi thô không Trigger) | Mức 3 (`Physical_New` — SP + Trigger + 3 Index `CHECK_IN`) | Nhận xét Đánh đổi |
| :--- | ---: | ---: | :--- |
| **`W1`: `usp_CheckIn_QuetThe` + `usp_CheckOut`** | `8` reads (`0 / 0 ms`) *(không kiểm tra RB21/RB22, không đồng bộ `LUOT_CHECK_IN_DANG_MO`)* | **`39` reads** *(avg 5 lần warm: **`1.67 ms`**; lần đầu sau REBUILD: `46 + 7 ms`)* | Chi phí duy trì 3 Index trên `CHECK_IN` + Trigger đồng bộ bảng nóng chỉ tốn `+31` trang logic, giữ nguyên dưới ngưỡng `< 50ms` (`1.67 ms` khi warm), đổi lại đọc `KB01/KB02` giảm **`98,8%–99,7%`**. |

---

## 3. Phân Bố `sys.partitions` & Hướng Dẫn Chụp Ảnh `Actual Execution Plan` Trên SSMS

### 3.1. Phân bố 570.000 dòng `CHECK_IN` qua 7 Filegroups (`pf_CheckIn_Quarterly`, `RANGE RIGHT`)

| Partition | Filegroup | Khoảng thời gian | Số dòng |
| :-: | :--- | :--- | --: |
| `1` | `FG_CI_ARCHIVE` | `< 2025-10-01` *(trống dự phòng `SWITCH`/`MERGE`)* | `0` |
| `2` | `FG_CI_2025Q4` | `2025-10-01 .. 2025-12-31` | `8.480` |
| `3` | `FG_CI_2026Q1` | `2026-01-01 .. 2026-03-31` *(Partition Elimination: `206` reads)* | `28.046` |
| `4` | `FG_CI_2026Q2` | `2026-04-01 .. 2026-06-30` | `31.794` |
| `5` | `FG_CI_2026Q3` | `2026-07-01 .. 2026-09-30` | `50.796` |
| `6` | `FG_CI_2026Q4` | `2026-10-01 .. 2026-12-31` | `450.884` |
| `7` | `FG_CI_FUTURE` | `>= 2027-01-01` | `0` |

### 3.2. Hướng dẫn chụp 8 ảnh `Actual Execution Plan` (`benchmarks/screenshots/`)

Mở [`benchmark_tung_kb01_02_09.sql`](benchmark_tung_kb01_02_09.sql) bằng **SSMS**, nhấn **`Ctrl + M`** (*Include Actual Execution Plan*), bôi đen từng khối có nhãn `[CHUP ANH SSMS: ...]` ở **Phần 1 (Mức 1)** và **Phần 3 (Mức 3)** rồi nhấn **`F5`** và lưu vào `benchmarks/screenshots/`:

1. `KB01_M1_Before.png` & `KB01_M3_After.png`
2. `KB02_Q1_M1_Before.png` & `KB02_Q1_M3_After.png`
3. `KB02_Q2_M1_Before.png` & `KB02_Q2_M3_After.png`
4. `KB09_M1_Before.png` & `KB09_M3_After.png`
