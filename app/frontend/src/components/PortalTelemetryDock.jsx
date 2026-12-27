import { Activity, ChevronUp, Database, RefreshCw, Shield, X } from 'lucide-react';
import { useState } from 'react';
import { useDemoControl } from '../context/DemoControlContext';

/**
 * Viên thuốc Telemetry CSDL thu gọn ở góc dưới phải.
 * Bình thường không làm rối giao diện sản phẩm; khi bấm mở sẽ cho gạt
 * `DB BCNF Gốc (Mức 1) ⇄ DB Vật lý Mới (Mức 3)` và xem lịch sử executionTimeMs.
 */
export default function PortalTelemetryDock() {
  const { dbMode, setDbMode, currentRole, healthState, checkHealth, lastMetric, metricHistory } = useDemoControl();
  const [expanded, setExpanded] = useState(false);

  const isOld = dbMode === 'old';
  const displayMs = lastMetric ? `${lastMetric.executionTimeMs.toFixed(2)} ms` : '-- ms';

  return (
    <div className="fixed right-4 bottom-4 z-40 flex flex-col items-end">
      {expanded && (
        <div
          data-testid="telemetry-drawer"
          className="t-popover-open mb-2 w-[380px] max-w-[calc(100vw-2rem)] rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--bg-canvas)] shadow-[var(--shadow-popover)]"
        >
          {/* Header ngăn Telemetry */}
          <div className="flex items-center justify-between border-b border-[var(--line-hairline)] px-3.5 py-2.5">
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

          <div className="space-y-3 p-3.5">
            {/* Công tắc trượt BCNF Gốc <-> Vật lý Mới */}
            <div>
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
              <div className="grid grid-cols-2 gap-1 rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--bg-subtle)] p-1">
                <button
                  type="button"
                  data-testid="toggle-db-old"
                  onClick={() => setDbMode('old')}
                  className={`t-btn rounded-[var(--radius-sm)] px-2.5 py-1.5 text-xs font-medium cursor-pointer ${
                    isOld
                      ? 'bg-[var(--bg-canvas)] text-[var(--signal-warn-ink)] border border-[var(--signal-warn-border)] shadow-[var(--shadow-ground)]'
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
                      ? 'bg-[var(--bg-canvas)] text-[var(--signal-ok-ink)] border border-[var(--signal-ok-border)] shadow-[var(--shadow-ground)]'
                      : 'text-[var(--ink-secondary)] hover:text-[var(--ink-primary)]'
                  }`}
                >
                  Vật lý Mới (Mức 3)
                </button>
              </div>
            </div>

            {/* Trạng thái Pool & Role đang gắn bởi URL */}
            <div className="grid grid-cols-2 gap-2 rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--bg-rail)] p-2.5 text-[11px]">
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

            {/* Nhật ký 8 lượt truy vấn gần nhất */}
            <div>
              <div className="mb-1.5 flex items-center justify-between text-[11px] text-[var(--ink-muted)]">
                <span className="inline-flex items-center gap-1">
                  <Activity className="h-3 w-3" />
                  <span>Nhật ký thực thi SQL gần nhất</span>
                </span>
                <span className="font-mono tabular-nums">{metricHistory.length} lượt</span>
              </div>
              <div className="max-h-48 space-y-1 overflow-y-auto pr-0.5">
                {metricHistory.length === 0 ? (
                  <div className="py-3 text-center text-xs text-[var(--ink-muted)]">Chưa có truy vấn</div>
                ) : (
                  metricHistory.map((item) => (
                    <div
                      key={item.id}
                      className="flex items-center justify-between rounded-[var(--radius-sm)] border border-[var(--line-hairline)] bg-[var(--bg-canvas)] px-2.5 py-1.5 text-[11px]"
                    >
                      <div className="min-w-0 pr-2">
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
                        <span className="font-mono font-semibold tabular-nums text-[var(--ink-primary)]">
                          {item.executionTimeMs.toFixed(2)} ms
                        </span>
                      </div>
                    </div>
                  ))
                )}
              </div>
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
