import { Router } from 'express';
import { getPoolStatus } from '../config/db.js';
import { DEMO_ROLES } from '../middleware/role.middleware.js';
import { runTimedQuery, sendSuccess } from '../utils/queryTimer.js';

const router = Router();

async function fetchDbHealth(pool) {
  const result = await pool.request().query(`
    SELECT
      DB_NAME() AS databaseName,
      CAST(SERVERPROPERTY('MachineName') AS NVARCHAR(128)) AS machineName,
      @@SERVERNAME AS serverName,
      (SELECT COUNT(*) FROM sys.tables WHERE is_ms_shipped = 0) AS userTableCount,
      (SELECT COUNT(*) FROM sys.procedures WHERE is_ms_shipped = 0) AS storedProcCount,
      (SELECT COUNT(*) FROM sys.indexes i JOIN sys.tables t ON t.object_id = i.object_id WHERE t.is_ms_shipped = 0 AND i.type = 2 AND i.is_disabled = 0) AS nonClusteredIndexCount,
      (SELECT ISNULL(SUM(row_count), 0) FROM sys.dm_db_partition_stats WHERE object_id = OBJECT_ID('dbo.HOI_VIEN') AND index_id IN (0, 1)) AS memberRows,
      (SELECT ISNULL(SUM(row_count), 0) FROM sys.dm_db_partition_stats WHERE object_id = OBJECT_ID('dbo.CHECK_IN') AND index_id IN (0, 1)) AS checkinRows,
      (SELECT ISNULL(SUM(row_count), 0) FROM sys.dm_db_partition_stats WHERE object_id = OBJECT_ID('dbo.HOA_DON') AND index_id IN (0, 1)) AS invoiceRows,
      SYSDATETIME() AS serverTime;
  `);
  return result.recordset[0];
}

// GET /api/health?mode=old|new
router.get('/health', async (req, res, next) => {
  try {
    const timed = await runTimedQuery(req.dbMode, (pool) => fetchDbHealth(pool));
    return sendSuccess(res, {
      data: {
        status: 'UP',
        ...timed.data,
        pools: getPoolStatus(),
        activeRole: {
          roleKey: req.demoRole.roleKey,
          label: req.demoRole.label,
          tenDangNhap: req.demoRole.tenDangNhap,
        },
      },
      message: `Kết nối ${timed.data.databaseName} (${timed.dbMode === 'old' ? 'DB BCNF Gốc' : 'DB Vật lý Mới'}) thành công.`,
      dbMode: timed.dbMode,
      executionTimeMs: timed.executionTimeMs,
    });
  } catch (err) {
    return next(err);
  }
});

// GET /api/health/both
router.get('/health/both', async (req, res, next) => {
  try {
    const [oldHealth, newHealth] = await Promise.all([
      runTimedQuery('old', (pool) => fetchDbHealth(pool)),
      runTimedQuery('new', (pool) => fetchDbHealth(pool)),
    ]);

    const currentTimed = req.dbMode === 'old' ? oldHealth : newHealth;
    return sendSuccess(res, {
      data: {
        old: { ...oldHealth.data, executionTimeMs: oldHealth.executionTimeMs },
        new: { ...newHealth.data, executionTimeMs: newHealth.executionTimeMs },
        pools: getPoolStatus(),
      },
      message: 'Cả 2 Connection Pool (DB BCNF Gốc & DB Vật lý Mới) đều đang kết nối ổn định.',
      dbMode: req.dbMode,
      executionTimeMs: currentTimed.executionTimeMs,
    });
  } catch (err) {
    return next(err);
  }
});

// GET /api/meta/roles
router.get('/meta/roles', (req, res) => {
  return sendSuccess(res, {
    data: {
      roles: Object.values(DEMO_ROLES),
      currentRole: req.demoRole,
    },
    message: 'Đã tải danh sách 5 vai trò phân quyền.',
    dbMode: req.dbMode,
    executionTimeMs: 0,
  });
});

// GET /api/meta/branches — Danh sách 12 chi nhánh dùng chung toàn ứng dụng
router.get('/meta/branches', async (req, res, next) => {
  try {
    const timed = await runTimedQuery(req.dbMode, async (pool) => {
      const result = await pool.request().query(`
        SELECT MaCN, TenCN, DiaChi, SDT, TrangThai
        FROM dbo.CHI_NHANH
        ORDER BY MaCN;
      `);
      return result.recordset;
    });

    return sendSuccess(res, {
      data: timed.data,
      message: `Đã tải ${timed.data.length} chi nhánh.`,
      dbMode: timed.dbMode,
      executionTimeMs: timed.executionTimeMs,
    });
  } catch (err) {
    return next(err);
  }
});

// GET /api/meta/overview — Số liệu thật nhẹ cho trang chọn cổng (/)
router.get('/meta/overview', async (req, res, next) => {
  try {
    const timed = await runTimedQuery(req.dbMode, async (pool) => {
      const result = await pool.request().query(`
        SELECT
          DB_NAME() AS databaseName,
          (SELECT COUNT(*) FROM dbo.CHI_NHANH WHERE TrangThai = N'Hoạt động') AS activeBranches,
          (SELECT ISNULL(SUM(row_count), 0) FROM sys.dm_db_partition_stats WHERE object_id = OBJECT_ID('dbo.HOI_VIEN') AND index_id IN (0, 1)) AS totalMembers,
          (SELECT ISNULL(SUM(row_count), 0) FROM sys.dm_db_partition_stats WHERE object_id = OBJECT_ID('dbo.LICH_HEN_PT') AND index_id IN (0, 1)) AS totalPtSessions,
          (SELECT COUNT(*) FROM dbo.TON_KHO tk JOIN dbo.SAN_PHAM_BAN_LE sp ON sp.MaSP = tk.MaSP WHERE tk.MaCN = 'CN01' AND tk.SoLuong <= sp.NguongTonToiThieu) AS lowStockCn01,
          (SELECT COUNT(*) FROM dbo.TON_KHO WHERE MaCN = 'CN01') AS totalSkuCn01;
      `);
      return result.recordset[0];
    });

    return sendSuccess(res, {
      data: timed.data,
      message: 'Đã tải tổng quan chuỗi câu lạc bộ.',
      dbMode: timed.dbMode,
      executionTimeMs: timed.executionTimeMs,
    });
  } catch (err) {
    return next(err);
  }
});

export default router;
