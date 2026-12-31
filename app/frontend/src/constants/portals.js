/**
 * Cấu hình 3 Cổng Ứng dụng độc lập (/user, /staff, /admin)
 * Ánh xạ trực tiếp sang 5 SQL Roles trong database/06_views_security.sql.
 * Toàn bộ tên mục menu là tiếng Việt nghiệp vụ thực tế — không gắn mã bài tập.
 */
export const ROLE_PROFILES = {
  Role_HoiVien: {
    roleKey: 'Role_HoiVien',
    label: 'Hội viên',
    account: 'hv000001',
    entityId: 'HV000001',
    sqlViewRef: 'dbo.v_HoiVien_CaNhan',
    allowedScreens: ['checkin-scan', 'booking-pt'],
  },
  Role_LeTan: {
    roleKey: 'Role_LeTan',
    label: 'Lễ tân',
    account: 'nv0229',
    entityId: 'NV0229',
    sqlViewRef: 'dbo.v_LeTan_HoiVien',
    allowedScreens: ['checkin-scan', 'checkin-history', 'booking-pt', 'inventory', 'members', 'pos-checkout'],
  },
  Role_HLV: {
    roleKey: 'Role_HLV',
    label: 'Huấn luyện viên',
    account: 'nv0001',
    entityId: 'NV0001',
    sqlViewRef: 'dbo.v_HLV_LichDay',
    allowedScreens: ['booking-pt', 'hr-commission'],
  },
  Role_QuanLyCN: {
    roleKey: 'Role_QuanLyCN',
    label: 'Quản lý chi nhánh',
    account: 'nv0218',
    entityId: 'NV0218',
    sqlViewRef: 'dbo.v_QuanLyCN_NhanSu',
    allowedScreens: [
      'checkin-scan',
      'checkin-history',
      'booking-pt',
      'inventory',
      'members',
      'hr-commission',
      'pos-checkout',
    ],
  },
  Role_GiamDoc: {
    roleKey: 'Role_GiamDoc',
    label: 'Ban Giám đốc',
    account: 'gd0001',
    entityId: 'NV0217',
    sqlViewRef: 'dbo.v_GiamDoc_NhanSuLuong',
    allowedScreens: [
      'checkin-scan',
      'checkin-history',
      'booking-pt',
      'inventory',
      'members',
      'hr-commission',
      'pos-checkout',
      'dashboard-revenue',
    ],
  },
};

export const USER_PORTAL_NAV = [
  { id: 'checkin-scan', path: '/user/checkin', label: 'Thẻ Check-in' },
  { id: 'booking-pt', path: '/user/pt', label: 'Đặt lịch PT 1-1' },
];

export const STAFF_RECEPTION_NAV = [
  {
    section: 'Quầy tiếp đón',
    items: [
      { id: 'checkin-scan', path: '/staff/checkin', label: 'Cổng Check-in QR' },
      { id: 'members', path: '/staff/members', label: 'Hồ sơ hội viên' },
      { id: 'pos-checkout', path: '/staff/pos', label: 'Quầy thu ngân' },
    ],
  },
  {
    section: 'Vận hành chi nhánh',
    items: [
      { id: 'booking-pt', path: '/staff/pt', label: 'Điều phối lịch PT' },
      { id: 'inventory', path: '/staff/inventory', label: 'Tra cứu tồn kho' },
      { id: 'checkin-history', path: '/staff/occupancy', label: 'Mật độ phòng tập' },
    ],
  },
];

export const STAFF_TRAINER_NAV = [
  {
    section: 'Studio HLV',
    items: [
      { id: 'booking-pt', path: '/staff/pt', label: 'Lịch dạy PT của tôi' },
      { id: 'hr-commission', path: '/staff/commission', label: 'Hoa hồng & Hiệu suất' },
    ],
  },
];

export const ADMIN_PORTAL_NAV = [
  {
    section: 'Quản trị hệ thống',
    items: [
      { id: 'dashboard-revenue', path: '/admin/revenue', label: 'Doanh thu 12 chi nhánh', requiredRoles: ['Role_GiamDoc'], pingEndpoint: '/reports/revenue/ping' },
      { id: 'inventory', path: '/admin/inventory', label: 'Quản trị kho & Thẻ kho', requiredRoles: ['Role_QuanLyCN', 'Role_GiamDoc'], pingEndpoint: '/inventory/ping' },
      { id: 'hr-commission', path: '/admin/hr', label: 'Nhân sự & Hoa hồng PT', requiredRoles: ['Role_QuanLyCN', 'Role_GiamDoc'], pingEndpoint: '/staff/ping' },
      { id: 'booking-pt', path: '/admin/pt', label: 'Giám sát lịch PT', requiredRoles: ['Role_QuanLyCN', 'Role_GiamDoc'], pingEndpoint: '/pt/ping' },
    ],
  },
  {
    section: 'Giám sát vận hành',
    items: [
      { id: 'checkin-history', path: '/admin/occupancy', label: 'Mật độ 12 chi nhánh', requiredRoles: ['Role_QuanLyCN', 'Role_GiamDoc'], pingEndpoint: '/reports/occupancy/ping' },
      { id: 'members', path: '/admin/members', label: 'Danh bạ hội viên', requiredRoles: ['Role_QuanLyCN', 'Role_GiamDoc'], pingEndpoint: '/members/ping' },
      { id: 'pos-checkout', path: '/admin/pos', label: 'Hóa đơn & Hoàn tiền', requiredRoles: ['Role_QuanLyCN', 'Role_GiamDoc'], pingEndpoint: '/invoices/ping' },
      { id: 'checkin-scan', path: '/admin/checkin', label: 'Cổng Check-in QR', requiredRoles: ['Role_QuanLyCN', 'Role_GiamDoc'], pingEndpoint: '/checkin/ping' },
    ],
  },
];
