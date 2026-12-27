import { RefreshCw } from 'lucide-react';
import { useCallback, useEffect, useRef, useState } from 'react';
import { useDemoControl } from '../context/DemoControlContext';

/**
 * Khung không gian làm việc gọn kiểu Umami dành cho 6 màn hình
 * mà Tùng, Hiếu, Tài sẽ nối Stored Procedure trong nhánh riêng của từng bạn.
 * Giữ giao diện sạch đúng sản phẩm thật — tuyệt đối không dán nhãn báo cáo/bài tập.
 */
export default function TeammateWorkspaceShell({
  title,
  subtitle,
  pingEndpoint,
  metrics = [],
  previewColumns = [],
  previewEmptyHint,
  actionLabel = 'Làm mới dữ liệu',
  moduleNote,
}) {
  const { dbMode, roleKey, apiRequest } = useDemoControl();
  const [loading, setLoading] = useState(false);
  const [resData, setResData] = useState(null);
  const lastKeyRef = useRef('');

  const loadData = useCallback(async () => {
    setLoading(true);
    const res = await apiRequest(pingEndpoint);
    setResData(res);
    setLoading(false);
  }, [apiRequest, pingEndpoint]);

  useEffect(() => {
    const key = `${pingEndpoint}|${dbMode}|${roleKey}`;
    if (lastKeyRef.current === key) return;
    lastKeyRef.current = key;
    loadData();
  }, [pingEndpoint, dbMode, roleKey, loadData]);

  const tables = resData?.data?.tables || [];

  return (
    <div className="t-panel-reveal space-y-5">
      {/* Umami PageHeader (directly on #F8F9FA with clean bottom divider) */}
      <div className="flex flex-wrap items-end justify-between gap-3 border-b border-[var(--line-hairline)] pb-5">
        <div>
          <h1 data-testid="screen-heading" className="text-[26px] font-bold tracking-tight text-[var(--ink-primary)]">
            {title}
          </h1>
          <p className="mt-1 text-[13px] text-[var(--ink-secondary)]">{subtitle}</p>
        </div>
        <button
          type="button"
          onClick={loadData}
          disabled={loading}
          className="t-btn inline-flex items-center gap-1.5 rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-3.5 py-2 text-xs font-semibold text-[var(--ink-primary)] shadow-[var(--shadow-ground)] hover:bg-[var(--surface-sunken)] disabled:opacity-50 cursor-pointer"
        >
          <RefreshCw className={`h-3.5 w-3.5 ${loading ? 'animate-spin' : ''}`} />
          <span>{actionLabel}</span>
        </button>
      </div>

      {/* Separate Umami Floating MetricCards */}
      <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
        {metrics.map((m, idx) => {
          const matchedTable = m.tableName ? tables.find((t) => t.tableName === m.tableName) : null;
          const displayValue = matchedTable
            ? Number(matchedTable.rowCount || 0).toLocaleString('vi-VN')
            : m.fallbackValue;
          return (
            <div
              key={idx}
              className="rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-5 py-4 shadow-[var(--shadow-ground)]"
            >
              <div className="text-xs font-semibold text-[var(--ink-secondary)]">{m.label}</div>
              <div className="mt-1.5 text-[28px] leading-tight font-bold tabular-nums tracking-tight text-[var(--ink-primary)]">
                {displayValue}
              </div>
              {m.sub && (
                <span className="mt-2 inline-flex items-center rounded-md bg-[var(--surface-sunken)] px-2 py-0.5 text-[11px] font-medium text-[var(--ink-secondary)]">
                  {m.sub}
                </span>
              )}
            </div>
          );
        })}
      </div>

      {/* Floating White Umami Panel */}
      <div className="overflow-hidden rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] shadow-[var(--shadow-ground)]">
        <div className="flex flex-wrap items-center justify-between gap-2 border-b border-[var(--line-hairline)] px-6 py-4">
          <div className="text-sm font-bold text-[var(--ink-primary)]">Dữ liệu vận hành</div>
          {resData?.executionTimeMs !== undefined && (
            <span className="rounded-md bg-[var(--surface-sunken)] px-2 py-0.5 font-mono text-xs tabular-nums text-[var(--ink-secondary)]">
              {resData.executionTimeMs.toFixed(2)} ms
            </span>
          )}
        </div>

        <div className="overflow-x-auto">
          <table className="w-full text-left text-[13px]">
            <thead>
              <tr className="border-b border-[var(--line-hairline)] text-xs font-semibold text-[var(--ink-muted)]">
                {previewColumns.map((col) => (
                  <th key={col} className="px-6 py-3 font-semibold">
                    {col}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              <tr>
                <td colSpan={previewColumns.length} className="px-6 py-12 text-center">
                  <div className="mx-auto max-w-md space-y-1.5">
                    <p className="text-[13px] font-semibold text-[var(--ink-primary)]">{previewEmptyHint}</p>
                    <p className="text-xs text-[var(--ink-muted)]">{moduleNote}</p>
                  </div>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
}
