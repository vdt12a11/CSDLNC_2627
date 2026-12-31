import { performance } from 'node:perf_hooks';
import { getPool, getSqlDriver } from '../config/db.js';

export function resolveDbMode(req) {
  const raw = req?.query?.mode ?? req?.headers?.['x-db-mode'] ?? 'new';
  const normalized = String(raw).trim().toLowerCase();
  return normalized === 'old' ? 'old' : 'new';
}

/**
 * Đo thời gian thực thi THUẦN SQL (không tính thời gian khởi tạo pool)
 * với độ chính xác 0.01ms bằng performance.now().
 */
export async function runTimedQuery(dbMode, queryFn) {
  const normalized = dbMode === 'old' ? 'old' : 'new';
  const pool = getPool(normalized);
  const sql = getSqlDriver();

  const start = performance.now();
  try {
    const data = await queryFn(pool, sql, normalized);
    const executionTimeMs = Number((performance.now() - start).toFixed(2));
    return { data, dbMode: normalized, executionTimeMs };
  } catch (err) {
    err.executionTimeMs = Number((performance.now() - start).toFixed(2));
    err.dbMode = normalized;
    throw err;
  }
}

export function sendSuccess(res, { data = null, message = 'Thành công', dbMode = 'new', executionTimeMs = 0, status = 200 }) {
  return res.status(status).json({
    success: true,
    data,
    message,
    dbMode,
    executionTimeMs,
  });
}

export function sendError(res, { message = 'Đã xảy ra lỗi', dbMode = 'new', executionTimeMs = 0, status = 500, data = null }) {
  return res.status(status).json({
    success: false,
    data,
    message,
    dbMode,
    executionTimeMs,
  });
}
