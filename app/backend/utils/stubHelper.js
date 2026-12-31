import { runTimedQuery, sendSuccess } from './queryTimer.js';

/**
 * Truy vấn nhẹ siêu dữ liệu (số dòng, số phân vùng, số non-clustered index)
 * cho các bảng của từng phân hệ trên đúng DB Pool đang chọn (old/new).
 * Giúp mỗi màn hình stub trong [P3 - CHUNG-03] test thông suốt cả 2 DB Pool ngay lập tức.
 */
export async function handleSlicePing(req, res, next, { sliceName, owner, scenarios, tables, plannedEndpoints }) {
  try {
    const result = await runTimedQuery(req.dbMode, async (pool, sql) => {
      const request = pool.request();
      const paramNames = tables.map((tbl, idx) => {
        const key = `t${idx}`;
        request.input(key, sql.NVarChar(128), tbl);
        return `@${key}`;
      });

      const query = `
        SELECT
          t.name AS tableName,
          ISNULL(SUM(CASE WHEN ps.index_id IN (0, 1) THEN ps.row_count ELSE 0 END), 0) AS [rowCount],
          COUNT(DISTINCT CASE WHEN ps.index_id IN (0, 1) THEN ps.partition_number END) AS partitionCount,
          (
            SELECT COUNT(*)
            FROM sys.indexes AS ix
            WHERE ix.object_id = t.object_id
              AND ix.type = 2
              AND ix.is_disabled = 0
          ) AS activeNonClusteredIndexes
        FROM sys.tables AS t
        LEFT JOIN sys.dm_db_partition_stats AS ps ON ps.object_id = t.object_id
        WHERE t.name IN (${paramNames.join(', ')})
        GROUP BY t.object_id, t.name
        ORDER BY [rowCount] DESC, t.name ASC;
      `;

      const dbRes = await request.query(query);
      const dbMetaRes = await pool.request().query('SELECT DB_NAME() AS databaseName, SYSDATETIME() AS serverTime;');

      return {
        sliceName,
        owner,
        scenarios,
        databaseName: dbMetaRes.recordset[0]?.databaseName || null,
        serverTime: dbMetaRes.recordset[0]?.serverTime || null,
        requestedByRole: {
          roleKey: req.demoRole.roleKey,
          label: req.demoRole.label,
          tenDangNhap: req.demoRole.tenDangNhap,
        },
        tables: dbRes.recordset,
        plannedEndpoints,
      };
    });

    return sendSuccess(res, {
      data: result.data,
      message: `API khung [${sliceName}] hoạt động bình thường trên ${result.data.databaseName}.`,
      dbMode: result.dbMode,
      executionTimeMs: result.executionTimeMs,
    });
  } catch (err) {
    return next(err);
  }
}
