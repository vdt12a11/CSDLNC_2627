import { Router } from 'express';
import { requireRoles } from '../middleware/role.middleware.js';
import { handleSlicePing } from '../utils/stubHelper.js';

/**
 * [P3 - TUẤN-05] Nhánh: feat/tuan-pt-kho
 * Phụ trách: Văn Đức Tuấn (23120397)
 * Kịch bản: KB03 (Đặt/Hủy/Hoàn thành lịch PT 1-1 + Đánh giá 1-5 sao + Demo 2 request đồng thời)
 *
 * TODO [TUẤN-05]: Cài đặt đầy đủ các endpoint sau ngay trong file này (không cần sửa server.js):
 *   - GET  /api/pt/schedule
 *   - POST /api/pt/book
 *   - POST /api/pt/cancel
 *   - POST /api/pt/complete
 */
const router = Router();

router.get(
  '/ping',
  requireRoles('Role_HoiVien', 'Role_LeTan', 'Role_HLV', 'Role_QuanLyCN', 'Role_GiamDoc'),
  (req, res, next) =>
    handleSlicePing(req, res, next, {
      sliceName: 'Màn 3 — Đặt / Hủy / Hoàn thành lịch PT 1-1',
      owner: 'Văn Đức Tuấn (feat/tuan-pt-kho)',
      scenarios: ['KB03', 'VĐ2 (Chống Overbooking)', 'RB20', 'RB24', 'RB26a'],
      tables: ['LICH_HEN_PT', 'DANG_KY_GOI', 'GOI_DICH_VU'],
      plannedEndpoints: ['GET /api/pt/schedule', 'POST /api/pt/book', 'POST /api/pt/cancel', 'POST /api/pt/complete'],
    })
);

export default router;
