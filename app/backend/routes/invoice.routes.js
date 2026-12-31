import { Router } from 'express';
import { requireRoles } from '../middleware/role.middleware.js';
import { handleSlicePing } from '../utils/stubHelper.js';

/**
 * [P3 - TÀI-05] Nhánh: feat/tai-invoice-report
 * Phụ trách: Lê Duy Tài (24120432)
 * Kịch bản: KB08 (Thu ngân Thanh toán nâng hạng O(1) <15ms & Hoàn tiền chống trừ lặp HV05)
 *
 * TODO [TÀI-05]: Cài đặt đầy đủ các endpoint sau ngay trong file này (không cần sửa server.js):
 *   - POST /api/invoices
 *   - POST /api/invoices/:id/refund
 */
const router = Router();

router.get(
  '/ping',
  requireRoles('Role_LeTan', 'Role_QuanLyCN', 'Role_GiamDoc'),
  (req, res, next) =>
    handleSlicePing(req, res, next, {
      sliceName: 'Màn 7 — Quầy Thu ngân Thanh toán O(1) & Hoàn tiền',
      owner: 'Lê Duy Tài (feat/tai-invoice-report)',
      scenarios: ['KB08', 'VĐ4 (Nâng hạng tức thì O(1) <15ms)', 'HV05'],
      tables: ['HOA_DON', 'CT_HOA_DON', 'CHI_TIEU_THANG_HOI_VIEN', 'LICH_SU_DIEM_HANG'],
      plannedEndpoints: ['POST /api/invoices', 'POST /api/invoices/:id/refund'],
    })
);

export default router;
