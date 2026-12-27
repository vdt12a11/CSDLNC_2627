import { Activity, ChevronUp, Database, RefreshCw, Shield, X } from 'lucide-react';
import { useEffect, useRef, useState } from 'react';
import { useDemoControl } from '../context/DemoControlContext';

/**
 * Viên thuốc Telemetry CSDL thu gọn ở góc dưới phải.
 * Phẳng, không lồng card trong card, tự đóng khi bấm ra ngoài và không cắt nửa dòng nhật ký cuối.
 */
export default function PortalTelemetryDock() {
  const { dbMode, setDbMode, currentRole, healthState, checkHealth, lastMetric, metricHistory } = useDemoControl();
  const [expanded, setExpanded] = useState(false);
  const dockRef = useRef(null);

  useEffect(() => {
    if (!expanded) return undefined;
    function onOutside(e) {
      if (dockRef.current && !dockRef.current.contains(e.target)) {
        setExpanded(false);
      }
    }
    document.addEventListener('mousedown', onOutside);
    return () => document.removeEventListener('mousedown', onOutside);
  }, [expanded]);

  const isOld = dbMode === 'old';
  const displayMs = lastMetric ? `${lastMetric.executionTimeMs.toFixed(2)} ms` : '-- ms';

  return (
    <div ref={dockRef} className="fixed right-4 bottom-4 z-40 flex flex-col items-end">
      {expanded && (
        <div
          data-testid="telemetry-drawer"
          className="t-popover-open mb-2 w-[384px] max-w-[calc(100vw-2rem)] overflow-hidden rounded-[var(--radius-lg)] border border-[var(--line-strong)] bg-[var(--bg-canvas)] shadow-[var(--shadow-popover)]"
        >
          {/* Header */}
          <div className="flex items-center justify-between border-b border-[var(--line-hairline)] px-4 py-2.5">
            <div className="flex items-center gap-2">
              <Database className="h-3.5 w-3.5 text-[var(--ink-secondary)]" />
              <span className="text-xs font-semibold text-[var(--ink-primary)]">
                Đối chiếu Thiết kế Vật lý CSDL
              </span>
            </div>
            <button
              type="button"
              data-testid="telemetry-close-btn"
              onClick={() => setExpanded(false)}
              className="rounded p-1 text-[var(--ink-muted)] hover:bg-[var(--bg-subtle)] hover:text-[var(--ink-primary)] cursor-pointer"
              aria-label="Thu gọn bảng đo"
            >
              <X className="h-3.5 w-3.5" />
            </button>
          </div>

          {/* Công tắc nguồn DB */}
          <div className="border-b border-[var(--line-hairline)] px-4 py-3">
            <div className="mb-1.5 flex items-center justify-between text-[11px] text-[var(--ink-muted)]">
              <span>Nguồn dữ liệu SQL Server</span>
              <button
                type="button"
                data-testid="ping-health-btn"
                onClick={() => checkHealth(dbMode)}
                disabled={healthState.loading}
                className="inline-flex items-center gap-1 font-medium text-[var(--ink-secondary)] hover:text-[var(--ink-primary)] cursor-pointer"
              >
                <RefreshCw className={`h-3 w-3 ${healthState.loading ? 'animate-spin' : ''}`} />
                <span>Ping DB</span>
              </button>
            </div>
            <div className="grid grid-cols-2 gap-1 rounded-[var(--radius-md)] bg-[var(--bg-subtle)] p-1">
              <button
                type="button"
                data-testid="toggle-db-old"
                onClick={() => setDbMode('old')}
                className={`t-btn rounded-[var(--radius-sm)] px-2.5 py-1.5 text-xs font-medium cursor-pointer ${
                  isOld
                    ? 'bg-[var(--bg-canvas)] text-[var(--signal-warn-ink)] shadow-[var(--shadow-ground)]'
                    : 'text-[var(--ink-secondary)] hover:text-[var(--ink-primary)]'
                }`}
              >
                BCNF Gốc (Mức 1)
              </button>
              <button
                type="button"
                data-testid="toggle-db-new"
                onClick={() => setDbMode('new')}
                className={`t-btn rounded-[var(--radius-sm)] px-2.5 py-1.5 text-xs font-medium cursor-pointer ${
                  !isOld
                    ? 'bg-[var(--bg-canvas)] text-[var(--signal-ok-ink)] shadow-[var(--shadow-ground)]'
                    : 'text-[var(--ink-secondary)] hover:text-[var(--ink-primary)]'
                }`}
              >
                Vật lý Mới (Mức 3)
              </button>
            </div>
          </div>

          {/* Dải trạng thái phẳng (không lồng card) */}
          <div className="grid grid-cols-2 gap-3 border-b border-[var(--line-hairline)] bg-[var(--bg-rail)] px-4 py-2.5 text-[11px]">
            <div>
              <div className="text-[var(--ink-muted)]">CSDL đang nối</div>
              <div
                data-testid="telemetry-db-name"
                className="mt-0.5 truncate font-mono font-semibold text-[var(--ink-primary)]"
              >
                {healthState.databaseName}
              </div>
            </div>
            <div>
              <div className="flex items-center gap-1 text-[var(--ink-muted)]">
                <Shield className="h-3 w-3" />
                <span>SQL Role của cổng</span>
              </div>
              <div
                data-testid="telemetry-role-name"
                className="mt-0.5 truncate font-mono font-semibold text-[var(--ink-primary)]"
              >
                {currentRole.roleKey} ({currentRole.account})
              </div>
            </div>
          </div>

          {/* Nhật ký SQL phẳng (divider thay vì sub-cards, không cắt nửa dòng) */}
          <div className="px-4 py-2.5">
            <div className="mb-1 flex items-center justify-between text-[11px] text-[var(--ink-muted)]">
              <span className="inline-flex items-center gap-1">
                <Activity className="h-3 w-3" />
                <span>Nhật ký thực thi SQL gần nhất</span>
              </span>
              <span className="font-mono tabular-nums">{metricHistory.length} lượt</span>
            </div>
            <div className="max-h-44 divide-y divide-[var(--line-hairline)] overflow-y-auto">
              {metricHistory.length === 0 ? (
                <div className="py-3 text-center text-xs text-[var(--ink-muted)]">Chưa có truy vấn</div>
              ) : (
                metricHistory.slice(0, 6).map((item) => (
                  <div
                    key={item.id}
                    className="flex items-center justify-between gap-2 py-2 text-[11px]"
                  >
                    <div className="min-w-0 flex-1">
                      <div className="truncate font-mono text-[var(--ink-primary)]">{item.endpoint}</div>
                      <div className="text-[10px] text-[var(--ink-muted)]">
                        {item.timestamp} · HTTP {item.httpStatus}
                      </div>
                    </div>
                    <div className="flex shrink-0 items-center gap-1.5">
                      <span
                        className={`rounded px-1.5 py-0.5 font-mono text-[10px] font-medium uppercase ${
                          item.dbMode === 'old'
                            ? 'bg-[var(--signal-warn-soft)] text-[var(--signal-warn-ink)]'
                            : 'bg-[var(--signal-ok-soft)] text-[var(--signal-ok-ink)]'
                        }`}
                      >
                        {item.dbMode}
                      </span>
                      <span className="w-16 text-right font-mono font-semibold tabular-nums text-[var(--ink-primary)]">
                        {item.executionTimeMs.toFixed(2)} ms
                      </span>
                    </div>
                  </div>
                ))
              )}
            </div>
          </div>
        </div>
      )}

      {/* Viên thuốc thu gọn góc dưới phải */}
      <button
        type="button"
        data-testid="telemetry-pill"
        onClick={() => setExpanded((prev) => !prev)}
        className="t-btn inline-flex items-center gap-2 rounded-full border border-[var(--line-strong)] bg-[var(--bg-canvas)] px-3 py-1.5 text-xs shadow-[var(--shadow-popover)] hover:border-[var(--ink-primary)] cursor-pointer"
        title="Mở bảng đối chiếu BCNF Gốc ⇄ Vật lý Mới & đo executionTimeMs"
      >
        <span
          className={`h-2 w-2 rounded-full ${
            !healthState.online
              ? 'bg-[var(--signal-danger)]'
              : isOld
                ? 'bg-[var(--signal-warn)]'
                : 'bg-[var(--signal-ok)]'
          }`}
        />
        <span className="font-medium text-[var(--ink-primary)]">
          {isOld ? 'BCNF Baseline' : 'Physical DB'}
        </span>
        <span className="text-[var(--line-strong)]">|</span>
        <span
          key={lastMetric?.id || 'init'}
          data-testid="telemetry-pill-ms"
          className="t-num-swap font-mono font-semibold tabular-nums text-[var(--ink-primary)]"
        >
          {displayMs}
        </span>
        <ChevronUp
          className={`h-3.5 w-3.5 text-[var(--ink-muted)] transition-transform duration-200 ${
            expanded ? 'rotate-180' : ''
          }`}
        />
      </button>
    </div>
  );
}
