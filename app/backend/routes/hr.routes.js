import { Router } from 'express';
import { requireRoles } from '../middleware/role.middleware.js';
import { handleSlicePing } from '../utils/stubHelper.js';

/**
 * [P3 - HIẾU-05] Nhánh: feat/hieu-hr-member
 * Phụ trách: Nguyễn Đình Hiếu (24120310)
 * Kịch bản: KB07 (Điều chuyển PT [TuLuc, DenLuc) & Bảng tính Hoa hồng theo Chi nhánh Snapshot)
 *
 * TODO [HIẾU-05]: Cài đặt đầy đủ các endpoint sau ngay trong file này (không cần sửa server.js):
 *   - POST /api/staff/transfer
 *   - GET  /api/reports/pt-commission?month=...&year=...
 */
const router = Router();

// Lễ tân & Hội viên bị chặn 403 ngay tầng Middleware
router.get(
  '/staff/ping',
  requireRoles('Role_HLV', 'Role_QuanLyCN', 'Role_GiamDoc'),
  (req, res, next) =>
    handleSlicePing(req, res, next, {
      sliceName: 'Màn 6 — Điều chuyển PT & Bảng tính Hoa hồng',
      owner: 'Nguyễn Đình Hiếu (feat/hieu-hr-member)',
      scenarios: ['KB07', 'VĐ5 (Snapshot bất biến & Nửa mở [TuLuc, DenLuc))'],
      tables: ['NHAN_VIEN', 'LICH_SU_CONG_TAC', 'LICH_SU_LUONG', 'LICH_HEN_PT'],
      plannedEndpoints: ['POST /api/staff/transfer', 'GET /api/reports/pt-commission'],
    })
);

// Riêng thao tác điều chuyển chỉ Quản lý CN / Giám đốc mới được phép
router.post(
  '/staff/transfer-check',
  requireRoles('Role_QuanLyCN', 'Role_GiamDoc'),
  (req, res, next) =>
    handleSlicePing(req, res, next, {
      sliceName: 'Màn 6 — Kiểm tra quyền Điều chuyển Nhân sự',
      owner: 'Nguyễn Đình Hiếu (feat/hieu-hr-member)',
      scenarios: ['KB07', 'RBAC Điều chuyển NS'],
      tables: ['LICH_SU_CONG_TAC', 'LICH_SU_LUONG'],
      plannedEndpoints: ['POST /api/staff/transfer'],
    })
);

export default router;
