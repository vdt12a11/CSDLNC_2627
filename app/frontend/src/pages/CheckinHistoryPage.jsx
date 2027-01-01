import {
  BarChart3,
  Filter,
  Layers,
  RefreshCw,
  Search,
  Zap,
} from 'lucide-react';
import { useCallback, useEffect, useMemo, useState } from 'react';
import { useOutletContext } from 'react-router-dom';
import { useDemoControl } from '../context/DemoControlContext';

const DATE_PRESETS = [
  { id: 'peak-dec', label: '10–16/12/2026', tuNgay: '2026-12-10', denNgay: '2026-12-16' },
  { id: 'q1-2026', label: 'Quý 1/2026', tuNgay: '2026-01-01', denNgay: '2026-03-31' },
  { id: 'q3-2026', label: 'Quý 3/2026', tuNgay: '2026-07-01', denNgay: '2026-09-30' },
];

function formatDateTimeVN(isoStr) {
  if (!isoStr) return '—';
  const clean = String(isoStr).replace('T', ' ').slice(0, 19);
  const [dPart, tPart] = clean.split(' ');
  if (!dPart) return clean;
  const [y, m, d] = dPart.split('-');
  return `${d}/${m}/${y} ${tPart ? tPart.slice(0, 5) : ''}`;
}

export default function CheckinHistoryPage() {
  const { portal } = useOutletContext() || {};
  const isAdmin = portal === 'admin';

  const {
    dbMode,
    setDbMode,
    activeBranchId,
    setActiveBranchId,
    branches,
    apiRequest,
    pushToast,
  } = useDemoControl();

  const [branchFilter, setBranchFilter] = useState(activeBranchId || 'CN01');
  const [tuNgay, setTuNgay] = useState('2026-12-10');
  const [denNgay, setDenNgay] = useState('2026-12-16');
  const [maHVSearch, setMaHVSearch] = useState('');
  const [onlyOpen, setOnlyOpen] = useState(false);

  const [loading, setLoading] = useState(false);
  const [comparing, setComparing] = useState(false);

  const [occupancyState, setOccupancyState] = useState({
    hourlySummary: [],
    executionTimeMs: null,
  });

  const [historyState, setHistoryState] = useState({
    rows: [],
    summary: { TongLuotKhoangLoc: 0, DangMoKhoangLoc: 0 },
    partitions: [],
    executionTimeMs: null,
  });

  const [compareBench, setCompareBench] = useState(null);

  useEffect(() => {
    if (!isAdmin) setBranchFilter(activeBranchId);
  }, [activeBranchId, isAdmin]);

  const fetchAllData = useCallback(async () => {
    setLoading(true);
    const qsOcc = `maCN=${encodeURIComponent(branchFilter)}&tuNgay=${encodeURIComponent(tuNgay)}&denNgay=${encodeURIComponent(denNgay)}`;
    const qsHist = `${qsOcc}&maHV=${encodeURIComponent(maHVSearch)}&onlyOpen=${onlyOpen}&limit=60`;

    const [occRes, histRes] = await Promise.all([
      apiRequest(`/reports/occupancy?${qsOcc}`),
      apiRequest(`/checkin/history?${qsHist}`),
    ]);
    setLoading(false);

    if (occRes.success && occRes.data) {
      setOccupancyState({
        hourlySummary: occRes.data.hourlySummary || [],
        executionTimeMs: occRes.executionTimeMs,
      });
    }

    if (histRes.success && histRes.data) {
      setHistoryState({
        rows: histRes.data.rows || [],
        summary: histRes.data.summary || { TongLuotKhoangLoc: 0, DangMoKhoangLoc: 0 },
        partitions: histRes.data.partitions || [],
        executionTimeMs: histRes.executionTimeMs,
      });
    }
  }, [apiRequest, branchFilter, denNgay, maHVSearch, onlyOpen, tuNgay]);

  useEffect(() => {
    fetchAllData();
  }, [dbMode, branchFilter, tuNgay, denNgay, onlyOpen]); // eslint-disable-line react-hooks/exhaustive-deps

  async function handleCompareBothDbs() {
    setComparing(true);
    const qs = `maCN=${encodeURIComponent(branchFilter)}&tuNgay=${encodeURIComponent(tuNgay)}&denNgay=${encodeURIComponent(denNgay)}&maHV=${encodeURIComponent(maHVSearch)}`;
    const res = await apiRequest(`/reports/occupancy/compare?${qs}`);
    setComparing(false);

    if (res.success && res.data) {
      setCompareBench(res.data);
      pushToast('ok', 'Đã đo so sánh tốc độ', res.message);
    } else {
      pushToast('danger', 'Không đo được đối chiếu', res.message);
    }
  }

  const chartHours = useMemo(() => {
    const map = new Map();
    for (const row of occupancyState.hourlySummary) {
      map.set(Number(row.KhungGio), row);
    }
    const list = [];
    for (let h = 6; h <= 22; h += 1) {
      const found = map.get(h);
      list.push({
        hour: h,
        label: `${String(h).padStart(2, '0')}h`,
        isPeakWindow: h >= 17 && h <= 20,
        tongLuotVao: Number(found?.TongLuotVao || 0),
        dinhDongThoi: Number(found?.DinhDongThoiMax || 0),
        tyLePct: Number(found?.TyLeLapDayTrungBinhPct || 0),
      });
    }
    return list;
  }, [occupancyState.hourlySummary]);

  const maxPctOnChart = useMemo(() => Math.max(...chartHours.map((c) => c.tyLePct), 25), [chartHours]);

  const peakWindowStats = useMemo(() => {
    const peakItems = chartHours.filter((c) => c.isPeakWindow && c.tongLuotVao > 0);
    if (peakItems.length === 0) return { avgPct: 0, maxConcurrent: 0, totalEntries: 0 };
    const avgPct = (peakItems.reduce((acc, cur) => acc + cur.tyLePct, 0) / peakItems.length).toFixed(1);
    const maxConcurrent = Math.max(...peakItems.map((c) => c.dinhDongThoi));
    const totalEntries = peakItems.reduce((acc, cur) => acc + cur.tongLuotVao, 0);
    return { avgPct, maxConcurrent, totalEntries };
  }, [chartHours]);

  const scannedPartitions = useMemo(
    () => historyState.partitions.filter((p) => Number(p.IsScanned) === 1),
    [historyState.partitions]
  );

  return (
    <div className="t-panel-reveal space-y-5">
      {/* Header gọn */}
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-xl font-bold text-[var(--ink-primary)]">
            Lịch sử Check-in &amp; Mật độ Phòng tập
          </h1>
          <p className="mt-0.5 text-[13px] text-[var(--ink-secondary)]">
            Theo dõi tỷ lệ lấp đầy theo khung giờ (cao điểm 17:00 – 20:00) và nhật ký ra/vào theo khoảng ngày.
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          <div className="inline-flex items-center gap-1.5 rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-2.5 py-1 shadow-[var(--shadow-ground)]">
            <span className="text-[11px] font-medium text-[var(--ink-muted)]">Cơ sở dữ liệu:</span>
            <select
              aria-label="Chọn cơ sở dữ liệu"
              data-testid="occ-db-select"
              value={dbMode}
              onChange={(e) => setDbMode(e.target.value)}
              className="bg-transparent py-0.5 text-xs font-semibold text-[var(--ink-primary)] focus:outline-none cursor-pointer"
            >
              <option value="new">Vật lý Mới</option>
              <option value="old">BCNF</option>
            </select>
          </div>

          <button
            type="button"
            data-testid="occ-compare-btn"
            disabled={comparing || loading}
            onClick={handleCompareBothDbs}
            className="t-btn inline-flex items-center gap-1.5 rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-3 py-1.5 text-xs font-medium text-[var(--ink-secondary)] hover:bg-[var(--surface-sunken)] hover:text-[var(--ink-primary)] disabled:opacity-50 cursor-pointer"
          >
            <Zap className="h-3.5 w-3.5" />
            <span>{comparing ? 'Đang đo...' : 'So sánh tốc độ'}</span>
          </button>
        </div>
      </div>

      {/* Bộ lọc gọn */}
      <section className="rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] p-4 shadow-[var(--shadow-ground)]">
        <div className="flex flex-wrap items-end gap-3">
          <div>
            <label className="mb-1 block text-[11px] font-medium text-[var(--ink-muted)]">Chi nhánh</label>
            <select
              value={branchFilter}
              onChange={(e) => {
                const val = e.target.value;
                setBranchFilter(val);
                if (val !== 'ALL') setActiveBranchId(val);
              }}
              className="rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-3 py-2 text-xs font-medium text-[var(--ink-primary)]"
            >
              {isAdmin && <option value="ALL">Tất cả 12 chi nhánh</option>}
              {branches.map((b) => (
                <option key={b.MaCN} value={b.MaCN}>
                  {b.MaCN} — {b.TenCN}
                </option>
              ))}
            </select>
          </div>

          <div>
            <label className="mb-1 block text-[11px] font-medium text-[var(--ink-muted)]">Từ ngày</label>
            <input
              type="date"
              value={tuNgay}
              onChange={(e) => setTuNgay(e.target.value)}
              className="rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-3 py-1.5 font-mono text-xs text-[var(--ink-primary)]"
            />
          </div>

          <div>
            <label className="mb-1 block text-[11px] font-medium text-[var(--ink-muted)]">Đến ngày</label>
            <input
              type="date"
              value={denNgay}
              onChange={(e) => setDenNgay(e.target.value)}
              className="rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-3 py-1.5 font-mono text-xs text-[var(--ink-primary)]"
            />
          </div>

          <form
            onSubmit={(e) => {
              e.preventDefault();
              fetchAllData();
            }}
            className="flex min-w-[200px] flex-1 items-end gap-2"
          >
            <div className="flex-1">
              <label className="mb-1 block text-[11px] font-medium text-[var(--ink-muted)]">Hội viên</label>
              <div className="relative">
                <Search className="pointer-events-none absolute left-2.5 top-2.5 h-3.5 w-3.5 text-[var(--ink-muted)]" />
                <input
                  type="text"
                  value={maHVSearch}
                  onChange={(e) => setMaHVSearch(e.target.value)}
                  placeholder="Tìm mã hoặc họ tên..."
                  className="w-full rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-base)] py-1.5 pl-8 pr-3 text-xs text-[var(--ink-primary)]"
                />
              </div>
            </div>

            <button
              type="submit"
              disabled={loading}
              className="t-btn inline-flex items-center gap-1.5 rounded-[var(--radius-md)] bg-[var(--ink-primary)] px-3.5 py-2 text-xs font-semibold text-white hover:opacity-90 disabled:opacity-50 cursor-pointer"
            >
              <Filter className="h-3.5 w-3.5" />
              <span>Lọc</span>
            </button>

            <button
              type="button"
              onClick={fetchAllData}
              disabled={loading}
              className="t-btn rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-base)] p-2 text-[var(--ink-secondary)] hover:bg-[var(--surface-sunken)] cursor-pointer"
              title="Làm mới"
            >
              <RefreshCw className={`h-3.5 w-3.5 ${loading ? 'animate-spin' : ''}`} />
            </button>
          </form>
        </div>

        <div className="mt-3 flex flex-wrap items-center justify-between gap-2 border-t border-[var(--line-hairline)] pt-2.5">
          <div className="flex flex-wrap items-center gap-1.5">
            <span className="text-[11px] text-[var(--ink-muted)]">Khoảng nhanh:</span>
            {DATE_PRESETS.map((p) => {
              const active = tuNgay === p.tuNgay && denNgay === p.denNgay;
              return (
                <button
                  key={p.id}
                  type="button"
                  onClick={() => {
                    setTuNgay(p.tuNgay);
                    setDenNgay(p.denNgay);
                  }}
                  className={`rounded-full border px-2.5 py-0.5 text-[11px] font-medium transition-colors cursor-pointer ${
                    active
                      ? 'border-[var(--ink-primary)] bg-[var(--ink-primary)] text-white'
                      : 'border-[var(--line-hairline)] bg-[var(--surface-raised)] text-[var(--ink-secondary)] hover:bg-[var(--surface-sunken)]'
                  }`}
                >
                  {p.label}
                </button>
              );
            })}
          </div>

          <label className="inline-flex items-center gap-1.5 text-xs text-[var(--ink-secondary)] cursor-pointer">
            <input
              type="checkbox"
              checked={onlyOpen}
              onChange={(e) => setOnlyOpen(e.target.checked)}
              className="rounded border-[var(--line-strong)]"
            />
            <span>Chỉ hiện lượt đang tập</span>
          </label>
        </div>
      </section>

      {/* Dải 4 KPI gọn sạch */}
      <div className="grid grid-cols-1 gap-3 sm:grid-cols-2 lg:grid-cols-4">
        <div className="rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] p-4 shadow-[var(--shadow-ground)]">
          <div className="text-xs text-[var(--ink-muted)]">Tổng lượt vào</div>
          <div className="mt-1 text-2xl font-bold tabular-nums text-[var(--ink-primary)]">
            {Number(historyState.summary?.TongLuotKhoangLoc || 0).toLocaleString('vi-VN')}
          </div>
          <div className="mt-1 text-xs text-[var(--ink-muted)]">
            Đang trong phòng: {historyState.summary?.DangMoKhoangLoc || 0}
          </div>
        </div>

        <div className="rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] p-4 shadow-[var(--shadow-ground)]">
          <div className="text-xs text-[var(--ink-muted)]">Mật độ cao điểm (17h – 20h)</div>
          <div className="mt-1 flex items-baseline gap-2">
            <span className="text-2xl font-bold tabular-nums text-[var(--ink-primary)]">
              {peakWindowStats.avgPct}%
            </span>
            <span className="text-xs tabular-nums text-[var(--ink-muted)]">
              Đỉnh {peakWindowStats.maxConcurrent} người
            </span>
          </div>
          <div className="mt-1 text-xs tabular-nums text-[var(--ink-muted)]">
            {peakWindowStats.totalEntries.toLocaleString('vi-VN')} lượt vào khung 17h–20h
          </div>
        </div>

        <div className="rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] p-4 shadow-[var(--shadow-ground)]">
          <div className="text-xs text-[var(--ink-muted)]">Tốc độ báo cáo lấp đầy</div>
          <div className="mt-1 flex items-baseline gap-2">
            <span
              className={`text-2xl font-bold tabular-nums ${
                occupancyState.executionTimeMs !== null && occupancyState.executionTimeMs < 30
                  ? 'text-[var(--signal-ok-ink)]'
                  : 'text-[var(--signal-warn-ink)]'
              }`}
            >
              {occupancyState.executionTimeMs !== null ? `${occupancyState.executionTimeMs} ms` : '—'}
            </span>
          </div>
          <div className="mt-1 text-xs tabular-nums text-[var(--ink-muted)]">
            {compareBench?.occupancy
              ? `${compareBench.occupancy.oldMs} → ${compareBench.occupancy.newMs} ms (${compareBench.occupancy.speedup || '—'}x)`
              : 'Mục tiêu < 30 ms'}
          </div>
        </div>

        <div className="rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] p-4 shadow-[var(--shadow-ground)]">
          <div className="text-xs text-[var(--ink-muted)]">Tốc độ tra cứu lịch sử</div>
          <div className="mt-1 flex items-baseline gap-2">
            <span
              className={`text-2xl font-bold tabular-nums ${
                dbMode === 'new' ? 'text-[var(--signal-ok-ink)]' : 'text-[var(--signal-warn-ink)]'
              }`}
            >
              {historyState.executionTimeMs !== null ? `${historyState.executionTimeMs} ms` : '—'}
            </span>
          </div>
          <div className="mt-1 text-xs tabular-nums text-[var(--ink-muted)]">
            {compareBench?.history
              ? `${compareBench.history.oldMs} → ${compareBench.history.newMs} ms (${compareBench.history.speedup || '—'}x)`
              : dbMode === 'new'
                ? `Đọc ${scannedPartitions.length}/7 phân vùng`
                : 'Quét toàn bảng'}
          </div>
        </div>
      </div>

      {/* Biểu đồ mật độ theo khung giờ */}
      <section className="rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] p-5 shadow-[var(--shadow-ground)]">
        <div className="flex flex-wrap items-center justify-between gap-2 border-b border-[var(--line-hairline)] pb-3">
          <div className="flex items-center gap-2">
            <BarChart3 className="h-4 w-4 text-[var(--ink-primary)]" />
            <h2 className="text-sm font-bold text-[var(--ink-primary)]">
              Tỷ lệ lấp đầy trung bình theo khung giờ (06:00 – 22:00)
            </h2>
          </div>

          <div className="flex items-center gap-3 text-xs text-[var(--ink-secondary)]">
            <span className="inline-flex items-center gap-1.5">
              <span className="h-2.5 w-2.5 rounded-sm bg-[#60A5FA]" />
              Giờ thường
            </span>
            <span className="inline-flex items-center gap-1.5 font-medium text-[var(--ink-primary)]">
              <span className="h-2.5 w-2.5 rounded-sm bg-[var(--ink-primary)]" />
              Cao điểm 17h – 20h
            </span>
          </div>
        </div>

        <div className="mt-4 overflow-x-auto">
          <div className="grid min-w-[660px] items-end gap-2 pt-3" style={{ gridTemplateColumns: 'repeat(17, minmax(0, 1fr))' }}>
            {chartHours.map((item) => {
              const heightPct = Math.max(
                item.tyLePct > 0 ? Math.round((item.tyLePct / maxPctOnChart) * 100) : 3,
                3
              );
              return (
                <div
                  key={item.hour}
                  className={`flex flex-col items-center rounded-[var(--radius-sm)] px-1 py-1.5 ${
                    item.isPeakWindow ? 'bg-[var(--surface-raised)]' : ''
                  }`}
                  title={`${item.label}: Lấp đầy TB ${item.tyLePct}% · Đỉnh ${item.dinhDongThoi} người · ${item.tongLuotVao} lượt`}
                >
                  <span
                    className={`mb-1.5 font-mono text-[10px] tabular-nums ${
                      item.isPeakWindow ? 'font-bold text-[var(--ink-primary)]' : 'text-[var(--ink-muted)]'
                    }`}
                  >
                    {item.tyLePct > 0 ? `${item.tyLePct.toFixed(0)}%` : '0%'}
                  </span>

                  <div className="flex h-36 w-full items-end justify-center rounded-[4px] bg-[var(--surface-sunken)] p-0.5">
                    <div
                      style={{ height: `${Math.min(heightPct, 100)}%` }}
                      className={`w-full rounded-[3px] transition-all duration-300 ${
                        item.isPeakWindow
                          ? item.tyLePct >= 80
                            ? 'bg-[var(--signal-danger)]'
                            : 'bg-[var(--ink-primary)]'
                          : 'bg-[#60A5FA]'
                      }`}
                    />
                  </div>

                  <span
                    className={`mt-2 font-mono text-[11px] tabular-nums ${
                      item.isPeakWindow ? 'font-bold text-[var(--ink-primary)]' : 'text-[var(--ink-secondary)]'
                    }`}
                  >
                    {item.label}
                  </span>
                </div>
              );
            })}
          </div>
        </div>
      </section>

      {/* Thanh phân vùng dữ liệu gọn (chỉ hiện ở DB Mới khi có Partition) */}
      {dbMode === 'new' && historyState.partitions.length > 0 && (
        <section className="rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] p-4 shadow-[var(--shadow-ground)]">
          <div className="flex flex-wrap items-center justify-between gap-2 text-xs">
            <span className="inline-flex items-center gap-1.5 font-semibold text-[var(--ink-primary)]">
              <Layers className="h-3.5 w-3.5" />
              Phân vùng dữ liệu đang truy xuất ({scannedPartitions.length}/7)
            </span>
            <span className="font-mono text-[11px] text-[var(--ink-muted)]">
              {scannedPartitions.map((p) => `P${p.PartitionNo} · ${p.FilegroupName}`).join(', ')}
            </span>
          </div>

          <div className="mt-2.5 grid grid-cols-2 gap-2 sm:grid-cols-4 lg:grid-cols-7">
            {historyState.partitions.map((p) => {
              const active = Number(p.IsScanned) === 1;
              return (
                <div
                  key={p.PartitionNo}
                  className={`rounded-[var(--radius-md)] border px-2.5 py-2 text-xs ${
                    active
                      ? 'border-[var(--signal-ok-border)] bg-[var(--signal-ok-soft)]'
                      : 'border-[var(--line-hairline)] bg-[var(--surface-raised)] opacity-60'
                  }`}
                >
                  <div className="flex items-center justify-between font-mono text-[11px] font-semibold">
                    <span className={active ? 'text-[var(--signal-ok-ink)]' : 'text-[var(--ink-muted)]'}>
                      P{p.PartitionNo}
                    </span>
                    <span className="text-[10px] text-[var(--ink-muted)]">
                      {Number(p.SoDong || 0).toLocaleString('vi-VN')}
                    </span>
                  </div>
                  <div className="mt-0.5 truncate font-mono text-[10px] text-[var(--ink-secondary)]">
                    {p.FilegroupName}
                  </div>
                </div>
              );
            })}
          </div>
        </section>
      )}

      {/* Bảng nhật ký ra/vào */}
      <section className="overflow-hidden rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] shadow-[var(--shadow-ground)]">
        <div className="flex items-center justify-between gap-2 border-b border-[var(--line-hairline)] px-4 py-3">
          <h2 className="text-sm font-bold text-[var(--ink-primary)]">
            Nhật ký ra/vào ({historyState.rows.length} lượt gần nhất)
          </h2>
          <span className="font-mono text-xs tabular-nums text-[var(--ink-muted)]">
            {historyState.executionTimeMs ?? 0} ms
          </span>
        </div>

        <div className="overflow-x-auto">
          <table className="w-full border-collapse text-left text-xs">
            <thead>
              <tr className="border-b border-[var(--line-hairline)] bg-[var(--surface-raised)] text-[11px] font-semibold text-[var(--ink-muted)]">
                <th className="px-4 py-2.5">Mã lượt</th>
                <th className="px-4 py-2.5">Hội viên</th>
                <th className="px-4 py-2.5">Chi nhánh / Cửa</th>
                <th className="px-4 py-2.5">Giờ vào</th>
                <th className="px-4 py-2.5">Giờ ra</th>
                <th className="px-4 py-2.5 text-right">Thời lượng</th>
                <th className="px-4 py-2.5 text-right">Trạng thái</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[var(--line-hairline)]">
              {historyState.rows.length === 0 ? (
                <tr>
                  <td colSpan={7} className="px-4 py-10 text-center text-xs text-[var(--ink-muted)]">
                    Không có lượt Check-in nào trong khoảng ngày đã chọn.
                  </td>
                </tr>
              ) : (
                historyState.rows.map((r) => {
                  const isOpen = !r.ThoiGianRa;
                  return (
                    <tr key={r.MaCheckIn} className="hover:bg-[var(--surface-raised)]">
                      <td className="px-4 py-2.5 font-mono text-[var(--ink-secondary)]">#{r.MaCheckIn}</td>
                      <td className="px-4 py-2.5">
                        <div className="font-medium text-[var(--ink-primary)]">{r.HoTen}</div>
                        <div className="font-mono text-[11px] text-[var(--ink-muted)]">{r.MaHV}</div>
                      </td>
                      <td className="px-4 py-2.5">
                        <div className="text-[var(--ink-primary)]">{r.TenCN}</div>
                        <div className="text-[11px] text-[var(--ink-muted)]">{r.TenCua}</div>
                      </td>
                      <td className="px-4 py-2.5 font-mono tabular-nums text-[var(--ink-primary)]">
                        {formatDateTimeVN(r.ThoiGianVao)}
                      </td>
                      <td className="px-4 py-2.5 font-mono tabular-nums text-[var(--ink-secondary)]">
                        {r.ThoiGianRa ? formatDateTimeVN(r.ThoiGianRa) : '—'}
                      </td>
                      <td className="px-4 py-2.5 text-right tabular-nums text-[var(--ink-secondary)]">
                        {r.ThoiLuongPhut !== null && r.ThoiLuongPhut !== undefined
                          ? `${r.ThoiLuongPhut} phút`
                          : '—'}
                      </td>
                      <td className="px-4 py-2.5 text-right">
                        <span
                          className={`inline-flex rounded-full border px-2 py-0.5 text-[11px] font-medium ${
                            isOpen
                              ? 'border-[var(--signal-ok-border)] bg-[var(--signal-ok-soft)] text-[var(--signal-ok-ink)]'
                              : 'border-[var(--line-hairline)] bg-[var(--surface-sunken)] text-[var(--ink-secondary)]'
                          }`}
                        >
                          {isOpen ? 'Đang tập' : 'Đã ra'}
                        </span>
                      </td>
                    </tr>
                  );
                })
              )}
            </tbody>
          </table>
        </div>
      </section>
    </div>
  );
}
