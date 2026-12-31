import { Router } from 'express';
import { requireRoles } from '../middleware/role.middleware.js';
import { handleSlicePing } from '../utils/stubHelper.js';

/**
 * [P3 - HIẾU-05] Nhánh: feat/hieu-hr-member
 * Phụ trách: Nguyễn Đình Hiếu (24120310)
 * Kịch bản: KB06 (Tìm nhanh Hội viên SĐT/CCCD trên 80.000 dòng & Lọc sắp hết hạn gói)
 *
 * TODO [HIẾU-05]: Cài đặt đầy đủ các endpoint sau ngay trong file này (không cần sửa server.js):
 *   - GET /api/members/search?q=...&expiringDays=7
 */
const router = Router();

router.get(
  '/ping',
  requireRoles('Role_LeTan', 'Role_QuanLyCN', 'Role_GiamDoc'),
  (req, res, next) =>
    handleSlicePing(req, res, next, {
      sliceName: 'Màn 5 — Tra cứu nhanh Hội viên & Lọc sắp hết hạn',
      owner: 'Nguyễn Đình Hiếu (feat/hieu-hr-member)',
      scenarios: ['KB06', 'Covering Index Seek trên 80.000 dòng'],
      tables: ['HOI_VIEN', 'HANG_HOI_VIEN', 'DANG_KY_GOI'],
      plannedEndpoints: ['GET /api/members/search?q=...&expiringDays=7'],
    })
);

export default router;
