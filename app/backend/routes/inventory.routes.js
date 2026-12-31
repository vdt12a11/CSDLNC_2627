import { Router } from 'express';
import { requireRoles } from '../middleware/role.middleware.js';
import { handleSlicePing } from '../utils/stubHelper.js';

/**
 * [P3 - TUẤN-05] Nhánh: feat/tuan-pt-kho
 * Phụ trách: Văn Đức Tuấn (23120397)
 * Kịch bản: KB04 (Tra cứu Tồn kho & Cảnh báo dưới ngưỡng), KB05 (Nhập kho & Thẻ kho tự sinh)
 *
 * TODO [TUẤN-05]: Cài đặt đầy đủ các endpoint sau ngay trong file này (không cần sửa server.js):
 *   - GET  /api/inventory
 *   - POST /api/inventory/import
 *   - POST /api/inventory/adjust
 */
const router = Router();

router.get(
  '/ping',
  requireRoles('Role_LeTan', 'Role_QuanLyCN', 'Role_GiamDoc'),
  (req, res, next) =>
    handleSlicePing(req, res, next, {
      sliceName: 'Màn 4 — Tra cứu Tồn kho & Nhập kho nhanh',
      owner: 'Văn Đức Tuấn (feat/tuan-pt-kho)',
      scenarios: ['KB04', 'KB05', 'Thẻ kho Cardex', 'Trigger chặn kho âm'],
      tables: ['TON_KHO', 'SAN_PHAM_BAN_LE', 'DON_NHAP_HANG', 'LICH_SU_TON_KHO'],
      plannedEndpoints: ['GET /api/inventory', 'POST /api/inventory/import'],
    })
);

// Endpoint test quyền ghi nhập kho (Lễ tân chỉ xem tồn kho, không được nhập kho)
router.post(
  '/import-check',
  requireRoles('Role_QuanLyCN', 'Role_GiamDoc'),
  (req, res, next) =>
    handleSlicePing(req, res, next, {
      sliceName: 'Màn 4 — Kiểm tra quyền Nhập kho (Quản lý CN / Giám đốc)',
      owner: 'Văn Đức Tuấn (feat/tuan-pt-kho)',
      scenarios: ['KB05', 'RBAC Nhập kho'],
      tables: ['DON_NHAP_HANG', 'LICH_SU_TON_KHO'],
      plannedEndpoints: ['POST /api/inventory/import'],
    })
);

export default router;
