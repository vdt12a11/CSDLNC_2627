import { Router } from 'express';
import { requireRoles } from '../middleware/role.middleware.js';
import { handleSlicePing } from '../utils/stubHelper.js';

/**
 * [P3 - TÀI-05] Nhánh: feat/tai-invoice-report
 * Phụ trách: Lê Duy Tài (24120432)
 * Kịch bản: KB10 (Dashboard Doanh thu 12 CN, Top gói 6 tháng & Phân bổ hạng <30ms)
 *
 * TODO [TÀI-05]: Cài đặt đầy đủ các endpoint sau ngay trong file này (không cần sửa server.js):
 *   - GET /api/reports/revenue
 *   - GET /api/reports/top-packages
 *   - GET /api/reports/tier-distribution
 */
const router = Router();

// Cấp Ban Giám đốc: Role_LeTan / Role_HoiVien / Role_HLV / Role_QuanLyCN đều bị chặn 403
router.get(
  '/revenue/ping',
  requireRoles('Role_GiamDoc'),
  (req, res, next) =>
    handleSlicePing(req, res, next, {
      sliceName: 'Màn 8 — Dashboard Doanh thu 12 CN, Top gói & Hạng',
      owner: 'Lê Duy Tài (feat/tai-invoice-report)',
      scenarios: ['KB10', 'VĐ3 (Partition HOA_DON + Extract Table / Indexed View <30ms)'],
      tables: ['HOA_DON', 'CT_HOA_DON', 'THONG_KE_DOANH_THU_NGAY', 'HOI_VIEN'],
      plannedEndpoints: [
        'GET /api/reports/revenue',
        'GET /api/reports/top-packages',
        'GET /api/reports/tier-distribution',
      ],
    })
);

export default router;
