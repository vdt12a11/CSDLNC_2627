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
    <div className="t-panel-reveal space-y-6">
      {/* Page Header */}
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 data-testid="screen-heading" className="text-xl font-semibold text-[var(--ink-primary)]">
            {title}
          </h1>
          <p className="mt-0.5 text-[13px] text-[var(--ink-secondary)]">{subtitle}</p>
        </div>
        <button
          type="button"
          onClick={loadData}
          disabled={loading}
          className="t-btn inline-flex items-center gap-1.5 rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--bg-canvas)] px-3 py-1.5 text-xs font-medium text-[var(--ink-primary)] hover:bg-[var(--bg-subtle)] disabled:opacity-50 cursor-pointer"
        >
          <RefreshCw className={`h-3.5 w-3.5 ${loading ? 'animate-spin' : ''}`} />
          <span>{actionLabel}</span>
        </button>
      </div>

      {/* Umami KPI Strip */}
      <div className="grid grid-cols-2 gap-px overflow-hidden rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--line-hairline)] lg:grid-cols-4">
        {metrics.map((m, idx) => {
          const matchedTable = m.tableName ? tables.find((t) => t.tableName === m.tableName) : null;
          const displayValue = matchedTable
            ? Number(matchedTable.rowCount || 0).toLocaleString('vi-VN')
            : m.fallbackValue;
          return (
            <div key={idx} className="bg-[var(--bg-canvas)] px-5 py-4">
              <div className="text-xs font-medium text-[var(--ink-muted)]">{m.label}</div>
              <div className="mt-1.5 text-2xl font-semibold tabular-nums text-[var(--ink-primary)]">
                {displayValue}
              </div>
              {m.sub && <div className="mt-1 text-[11px] text-[var(--ink-muted)]">{m.sub}</div>}
            </div>
          );
        })}
      </div>

      {/* Main Workspace Surface */}
      <div className="rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--bg-canvas)]">
        <div className="flex flex-wrap items-center justify-between gap-2 border-b border-[var(--line-hairline)] px-5 py-3">
          <div className="text-[13px] font-semibold text-[var(--ink-primary)]">Dữ liệu vận hành</div>
          {resData?.executionTimeMs !== undefined && (
            <span className="font-mono text-xs tabular-nums text-[var(--ink-muted)]">
              Phản hồi: {resData.executionTimeMs.toFixed(2)} ms
            </span>
          )}
        </div>

        <div className="overflow-x-auto">
          <table className="w-full text-left text-[13px]">
            <thead>
              <tr className="border-b border-[var(--line-hairline)] bg-[var(--bg-rail)] text-xs font-medium text-[var(--ink-muted)]">
                {previewColumns.map((col) => (
                  <th key={col} className="px-5 py-2.5 font-medium">
                    {col}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              <tr>
                <td colSpan={previewColumns.length} className="px-5 py-10 text-center">
                  <div className="mx-auto max-w-md space-y-1.5">
                    <p className="text-[13px] font-medium text-[var(--ink-primary)]">{previewEmptyHint}</p>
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
