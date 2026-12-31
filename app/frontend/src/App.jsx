import { BrowserRouter, Navigate, Route, Routes } from 'react-router-dom';
import {
  AdminPortalLayout,
  StaffPortalLayout,
  UserPortalLayout,
} from './components/PortalLayouts';
import PortalTelemetryDock from './components/PortalTelemetryDock';
import ToastStack from './components/ToastStack';
import { DemoControlProvider } from './context/DemoControlContext';
import BookingPTPage from './pages/BookingPTPage';
import CheckinHistoryPage from './pages/CheckinHistoryPage';
import CheckinScanPage from './pages/CheckinScanPage';
import DashboardRevenuePage from './pages/DashboardRevenuePage';
import HRTransferCommissionPage from './pages/HRTransferCommissionPage';
import InventoryPage from './pages/InventoryPage';
import MembersSearchPage from './pages/MembersSearchPage';
import POSCheckoutPage from './pages/POSCheckoutPage';
import PortalLauncherPage from './pages/PortalLauncherPage';

export default function App() {
  return (
    <DemoControlProvider>
      <BrowserRouter>
        <Routes>
          {/* Trang chọn 3 cổng ứng dụng độc lập */}
          <Route path="/" element={<PortalLauncherPage />} />

          {/* CỔNG 1: /user — FitLife Member App (Role_HoiVien) */}
          <Route path="/user" element={<UserPortalLayout />}>
            <Route index element={<Navigate to="/user/pt" replace />} />
            <Route path="checkin" element={<CheckinScanPage />} />
            <Route path="pt" element={<BookingPTPage />} />
            <Route path="*" element={<Navigate to="/user/pt" replace />} />
          </Route>

          {/* CỔNG 2: /staff — Quầy Lễ tân & Studio HLV (Role_LeTan / Role_HLV) */}
          <Route path="/staff" element={<StaffPortalLayout />}>
            <Route index element={<Navigate to="/staff/pt" replace />} />
            <Route path="checkin" element={<CheckinScanPage />} />
            <Route path="occupancy" element={<CheckinHistoryPage />} />
            <Route path="pt" element={<BookingPTPage />} />
            <Route path="inventory" element={<InventoryPage />} />
            <Route path="members" element={<MembersSearchPage />} />
            <Route path="pos" element={<POSCheckoutPage />} />
            <Route path="commission" element={<HRTransferCommissionPage />} />
            <Route path="*" element={<Navigate to="/staff/pt" replace />} />
          </Route>

          {/* CỔNG 3: /admin — Quản trị & Ban Giám đốc (Role_GiamDoc / Role_QuanLyCN) */}
          <Route path="/admin" element={<AdminPortalLayout />}>
            <Route index element={<Navigate to="/admin/inventory" replace />} />
            <Route path="revenue" element={<DashboardRevenuePage />} />
            <Route path="inventory" element={<InventoryPage />} />
            <Route path="hr" element={<HRTransferCommissionPage />} />
            <Route path="pt" element={<BookingPTPage />} />
            <Route path="occupancy" element={<CheckinHistoryPage />} />
            <Route path="members" element={<MembersSearchPage />} />
            <Route path="pos" element={<POSCheckoutPage />} />
            <Route path="checkin" element={<CheckinScanPage />} />
            <Route path="*" element={<Navigate to="/admin/inventory" replace />} />
          </Route>

          <Route path="*" element={<Navigate to="/" replace />} />
        </Routes>

        {/* Thanh thông báo Toast & Viên thuốc Telemetry thu gọn góc dưới phải */}
        <ToastStack />
        <PortalTelemetryDock />
      </BrowserRouter>
    </DemoControlProvider>
  );
}
