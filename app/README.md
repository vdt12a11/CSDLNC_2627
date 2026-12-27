# FitLife Hub — Ứng Dụng Web 3 Cổng Độc Lập (`/user`, `/staff`, `/admin`)

Chung **1 mã nguồn** (`Node.js Express + mssql` & `React + Vite + Tailwind + transitions.dev`) nhưng tách thành **3 cổng ứng dụng thực tế theo URL**, mô phỏng ngôn ngữ thiết kế tối giản chuẩn **Umami (Zen Design System)** (`app/DESIGN.md`):

* **`/`** — Trang chọn Cổng FitLife Hub (mở trực tiếp hoặc mở song song nhiều tab).
* **`/user`** — **FitLife Member** (`Role_HoiVien` · `hv000001`): Giao diện khách hàng (Topbar ngang gọn, không có Sidebar quản trị) gồm *Thẻ Check-in* và *Đặt lịch PT 1-1*.
* **`/staff`** — **Quầy Lễ tân & Studio HLV** (`Role_LeTan` · `nv0229` ⇄ `Role_HLV` · `nv0001`): Sidebar sáng tối giản kèm chọn chi nhánh và công tắc chuyển ca trực ở đáy rail.
* **`/admin`** — **Quản trị & Ban Giám đốc** (`Role_GiamDoc` · `gd0001` ⇄ `Role_QuanLyCN` · `nv0218`): Điều hành kho & sổ thẻ kho Cardex, điều chuyển nhân sự, doanh thu 12 chi nhánh.
* **Viên thuốc Telemetry góc dưới phải (`Physical DB · 1.4 ms`):** Bấm mở ngăn đối chiếu **`BCNF Gốc (Mức 1) ⇄ Vật lý Mới (Mức 3)`** và xem lịch sử `executionTimeMs` mà không làm rối giao diện người dùng.

---

## 1. Hướng dẫn chạy local cho cả 4/4 thành viên (3 phút)

### Bước 1 — Tạo SQL Login dev local (chạy 1 lần trong SSMS bằng Windows Auth)
```sql
IF SUSER_ID(N'fitlife_app') IS NULL
    CREATE LOGIN [fitlife_app] WITH PASSWORD = N'FitLife@2026!', CHECK_EXPIRATION = OFF, CHECK_POLICY = OFF;
ALTER LOGIN [fitlife_app] ENABLE;
GO
USE FitLifeHub_BCNF_Old;
IF DATABASE_PRINCIPAL_ID(N'fitlife_app') IS NULL CREATE USER [fitlife_app] FOR LOGIN [fitlife_app];
ALTER ROLE [db_owner] ADD MEMBER [fitlife_app];
GO
USE FitLifeHub_Physical_New;
IF DATABASE_PRINCIPAL_ID(N'fitlife_app') IS NULL CREATE USER [fitlife_app] FOR LOGIN [fitlife_app];
ALTER ROLE [db_owner] ADD MEMBER [fitlife_app];
GO
```

### Bước 2 — Chạy Backend (`http://localhost:5000`)
```powershell
cd app/backend
copy .env.example .env
npm install
npm run dev
```

### Bước 3 — Chạy Frontend (`http://localhost:5173`)
```powershell
cd app/frontend
npm install
npm run dev
```

---

## 2. Phân vùng File Cho 4 Thành Viên (Chống Merge Conflict 100%)

| Thành viên | Nhánh Git | Backend Routes (`app/backend/`) | Frontend Pages (`app/frontend/src/pages/`) |
| :--- | :--- | :--- | :--- |
| **Nguyễn Sơn Tùng** | `feat/tung-checkin` | `routes/checkin.routes.js` | `CheckinScanPage.jsx`, `CheckinHistoryPage.jsx` |
| **Văn Đức Tuấn** | `feat/tuan-p3-pt-kho` | `routes/booking.routes.js`, `routes/inventory.routes.js` | `BookingPTPage.jsx`, `InventoryPage.jsx` |
| **Nguyễn Đình Hiếu** | `feat/hieu-hr-member` | `middleware/role.middleware.js`, `routes/members.routes.js`, `routes/hr.routes.js` | `MembersSearchPage.jsx`, `HRTransferCommissionPage.jsx` |
| **Lê Duy Tài** | `feat/tai-invoice-report` | `routes/invoice.routes.js`, `routes/revenue.routes.js` | `POSCheckoutPage.jsx`, `DashboardRevenuePage.jsx` |
