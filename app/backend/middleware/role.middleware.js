import { sendError } from '../utils/queryTimer.js';

/**
 * Ma trận 5 Vai trò khớp trực tiếp với:
 *   - database/06_views_security.sql (5 SQL Database Roles)
 *   - data-generator/demo_accounts.py (5 tài khoản mẫu đang Hoạt động)
 * Module tách riêng để Hiếu (feat/hieu-hr-member) dễ mở rộng thêm ở [P3 - HIẾU-05]
 * mà không phát sinh xung đột Git.
 */
export const DEMO_ROLES = {
  Role_GiamDoc: {
    roleKey: 'Role_GiamDoc',
    label: 'Giám đốc',
    vaiTroDb: 'Giám đốc',
    tenDangNhap: 'gd0001',
    maHV: null,
    maNV: 'NV0217',
    scopeSummary: 'Toàn chuỗi 12 chi nhánh — Truy cập đầy đủ 8/8 màn hình & báo cáo cấp Ban giám đốc',
    sqlViewRef: 'dbo.v_GiamDoc_NhanSuLuong, dbo.v_DoanhThuChiNhanhNgay',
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
  Role_QuanLyCN: {
    roleKey: 'Role_QuanLyCN',
    label: 'Quản lý CN',
    vaiTroDb: 'Quản lý chi nhánh',
    tenDangNhap: 'nv0218',
    maHV: null,
    maNV: 'NV0218',
    scopeSummary: 'Điều hành chi nhánh (7/8 màn hình: vận hành, nhập kho, điều chuyển nhân sự; chặn Dashboard Doanh thu toàn chuỗi Ban GĐ)',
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
  Role_LeTan: {
    roleKey: 'Role_LeTan',
    label: 'Lễ tân',
    vaiTroDb: 'Lễ tân',
    tenDangNhap: 'nv0229',
    maHV: null,
    maNV: 'NV0229',
    scopeSummary: 'Quầy tiếp đón & Thu ngân (Check-in, Đặt PT, Xem kho, Tìm hội viên, Thu ngân; bị chặn Điều chuyển NS & Dashboard Doanh thu)',
    sqlViewRef: 'dbo.v_LeTan_HoiVien, dbo.v_LeTan_DangKy',
    allowedScreens: [
      'checkin-scan',
      'checkin-history',
      'booking-pt',
      'inventory',
      'members',
      'pos-checkout',
    ],
  },
  Role_HLV: {
    roleKey: 'Role_HLV',
    label: 'HLV (PT)',
    vaiTroDb: 'HLV',
    tenDangNhap: 'nv0001',
    maHV: null,
    maNV: 'NV0001',
    scopeSummary: 'Huấn luyện viên cá nhân (Lịch dạy PT & Xem hoa hồng cá nhân; bị chặn Quầy Check-in, Kho, Hội viên, Thu ngân, Dashboard GĐ)',
    sqlViewRef: 'dbo.v_HLV_LichDay',
    allowedScreens: ['booking-pt', 'hr-commission'],
  },
  Role_HoiVien: {
    roleKey: 'Role_HoiVien',
    label: 'Hội viên',
    vaiTroDb: 'Hội viên',
    tenDangNhap: 'hv000001',
    maHV: 'HV000001',
    maNV: null,
    scopeSummary: 'Khách hàng tập luyện (Quét QR Check-in & Đặt/Đánh giá lịch PT cá nhân; bị chặn toàn bộ màn hình quản trị/vận hành nội bộ)',
    sqlViewRef: 'dbo.v_HoiVien_CaNhan',
    allowedScreens: ['checkin-scan', 'booking-pt'],
  },
};

export const DEFAULT_ROLE_KEY = 'Role_GiamDoc';

export function attachDemoRole(req, res, next) {
  const rawRole = req.headers['x-demo-role'] || req.query.role || DEFAULT_ROLE_KEY;
  const roleKey = String(rawRole).trim();
  const roleInfo = DEMO_ROLES[roleKey];

  if (!roleInfo) {
    return sendError(res, {
      status: 400,
      dbMode: req.dbMode || 'new',
      executionTimeMs: 0,
      message: `Vai trò không hợp lệ: "${roleKey}". Chỉ chấp nhận: ${Object.keys(DEMO_ROLES).join(', ')}.`,
      data: { allowedRoleKeys: Object.keys(DEMO_ROLES) },
    });
  }

  req.demoRole = roleInfo;
  res.setHeader('X-Demo-Role', roleInfo.roleKey);
  return next();
}

export function requireRoles(...allowedRoleKeys) {
  return (req, res, next) => {
    const current = req.demoRole || DEMO_ROLES[DEFAULT_ROLE_KEY];
    if (!allowedRoleKeys.includes(current.roleKey)) {
      return sendError(res, {
        status: 403,
        dbMode: req.dbMode || 'new',
        executionTimeMs: 0,
        message: `Chặn phân quyền (403 Forbidden): Vai trò "${current.label}" (${current.roleKey} / ${current.tenDangNhap}) không có quyền truy cập chức năng này.`,
        data: {
          currentRole: current.roleKey,
          currentAccount: current.tenDangNhap,
          requiredRoles: allowedRoleKeys,
          securitySource: 'database/06_views_security.sql',
        },
      });
    }
    return next();
  };
}
