const API_BASE = (import.meta.env.VITE_API_BASE_URL || '/api').replace(/\/+$/, '');

/**
 * Gọi REST API chuẩn FitLife Hub:
 * - Tự gắn query ?mode=old|new và header x-db-mode, x-demo-role
 * - Luôn trả về object chuẩn { httpStatus, success, data, message, dbMode, executionTimeMs }
 */
export async function fetchFitLifeApi(
  path,
  { method = 'GET', body = null, dbMode = 'new', roleKey = 'Role_GiamDoc', headers = {} } = {}
) {
  const cleanPath = path.startsWith('/') ? path : `/${path}`;
  const separator = cleanPath.includes('?') ? '&' : '?';
  const url = `${API_BASE}${cleanPath}${separator}mode=${encodeURIComponent(dbMode)}`;

  const reqHeaders = {
    'x-db-mode': dbMode,
    'x-demo-role': roleKey,
    ...headers,
  };
  if (body !== null && body !== undefined) {
    reqHeaders['Content-Type'] = 'application/json';
  }

  try {
    const response = await fetch(url, {
      method,
      headers: reqHeaders,
      body: body !== null && body !== undefined ? JSON.stringify(body) : undefined,
    });

    const payload = await response.json().catch(() => ({
      success: false,
      data: null,
      message: `Phản hồi không phải JSON (HTTP ${response.status})`,
      dbMode,
      executionTimeMs: 0,
    }));

    return {
      httpStatus: response.status,
      success: Boolean(payload.success),
      data: payload.data ?? null,
      message: payload.message || (response.ok ? 'Thành công' : `Lỗi HTTP ${response.status}`),
      dbMode: payload.dbMode || dbMode,
      executionTimeMs: typeof payload.executionTimeMs === 'number' ? payload.executionTimeMs : 0,
      endpoint: `${method} ${cleanPath}`,
    };
  } catch (networkErr) {
    return {
      httpStatus: 0,
      success: false,
      data: null,
      message: `Không kết nối được Backend API (${networkErr.message}). Hãy kiểm tra server cổng 5000.`,
      dbMode,
      executionTimeMs: 0,
      endpoint: `${method} ${cleanPath}`,
    };
  }
}
