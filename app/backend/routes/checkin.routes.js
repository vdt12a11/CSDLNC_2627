import { Router } from 'express';
import { requireRoles } from '../middleware/role.middleware.js';
import { handleSlicePing } from '../utils/stubHelper.js';

/**
 * [P3 - TÙNG-05] Nhánh: feat/tung-checkin
 * Phụ trách: Nguyễn Sơn Tùng (23120399)
 * Kịch bản: KB01 (Quét QR Check-in/Check-out <50ms), KB02 (Lịch sử Partition), KB09 (Lấp đầy)
 *
 * TODO [TÙNG-05]: Cài đặt đầy đủ các endpoint sau ngay trong file này (không cần sửa server.js):
 *   - POST /api/checkin/scan
 *   - POST /api/checkin/checkout
 *   - GET  /api/checkin/history
 *   - GET  /api/reports/occupancy
 */
const router = Router();

router.get(
  '/checkin/ping',
  requireRoles('Role_HoiVien', 'Role_LeTan', 'Role_QuanLyCN', 'Role_GiamDoc'),
  (req, res, next) =>
    handleSlicePing(req, res, next, {
      sliceName: 'Màn 1 — Quét QR Check-in / Check-out',
      owner: 'Nguyễn Sơn Tùng (feat/tung-checkin)',
      scenarios: ['KB01', 'VĐ1 (<50ms)', 'RB21'],
      tables: ['CHECK_IN', 'DANG_KY_GOI', 'CUA_KIEM_SOAT', 'LUOT_CHECK_IN_DANG_MO'],
      plannedEndpoints: ['POST /api/checkin/scan', 'POST /api/checkin/checkout'],
    })
);

router.get(
  '/reports/occupancy/ping',
  requireRoles('Role_LeTan', 'Role_QuanLyCN', 'Role_GiamDoc'),
  (req, res, next) =>
    handleSlicePing(req, res, next, {
      sliceName: 'Màn 2 — Lịch sử Check-in & Biểu đồ Lấp đầy',
      owner: 'Nguyễn Sơn Tùng (feat/tung-checkin)',
      scenarios: ['KB02', 'KB09', 'VĐ3 (Partition + Extract Table)'],
      tables: ['CHECK_IN', 'THONG_KE_LAP_DAY_KHUNG_GIO', 'CUA_KIEM_SOAT'],
      plannedEndpoints: ['GET /api/checkin/history', 'GET /api/reports/occupancy'],
    })
);

export default router;
