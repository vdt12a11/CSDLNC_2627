import { sendError } from '../utils/queryTimer.js';

function mapSqlErrorStatus(err) {
  if (err.status && Number.isInteger(err.status)) return err.status;
  const sqlNumber = err.number || err.originalError?.info?.number;

  // Lỗi nghiệp vụ RAISERROR (50000) từ Trigger hoặc THROW 51xxx/52xxx từ Stored Procedure
  if (sqlNumber === 50000 || (sqlNumber >= 51000 && sqlNumber < 60000)) return 409;
  // Vi phạm khóa duy nhất / khóa chính
  if (sqlNumber === 2627 || sqlNumber === 2601) return 409;
  // Vi phạm khóa ngoại / CHECK constraint
  if (sqlNumber === 547) return 400;
  // Chặn quyền ở mức SQL Server GRANT/DENY
  if (sqlNumber === 229 || sqlNumber === 230) return 403;

  return 500;
}

export function notFoundMiddleware(req, res) {
  return sendError(res, {
    status: 404,
    dbMode: req.dbMode || 'new',
    executionTimeMs: 0,
    message: `Không tìm thấy API endpoint: ${req.method} ${req.originalUrl}`,
  });
}

export function errorMiddleware(err, req, res, _next) {
  const status = mapSqlErrorStatus(err);
  const sqlNumber = err.number || err.originalError?.info?.number || null;
  const message = err.originalError?.info?.message || err.message || 'Lỗi xử lý máy chủ';

  if (status >= 500) {
    console.error('[FitLifeHub API Error]', err);
  }

  return sendError(res, {
    status,
    dbMode: err.dbMode || req.dbMode || 'new',
    executionTimeMs: err.executionTimeMs ?? 0,
    message,
    data: sqlNumber ? { sqlErrorNumber: sqlNumber } : null,
  });
}
