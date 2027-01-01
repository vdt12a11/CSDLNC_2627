import {
  Activity,
  CheckCircle2,
  DoorOpen,
  LogOut,
  QrCode,
  RefreshCw,
  ShieldAlert,
  Zap,
} from 'lucide-react';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { useOutletContext } from 'react-router-dom';
import { useDemoControl } from '../context/DemoControlContext';

const SAMPLE_PEAK_TIME = '2026-12-16T18:00';

function getCurrentLocalInputTime() {
  const now = new Date();
  const pad = (n) => String(n).padStart(2, '0');
  return `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())}T${pad(now.getHours())}:${pad(now.getMinutes())}`;
}

function formatDateTimeDisplay(isoStr) {
  if (!isoStr) return '—';
  const clean = String(isoStr).replace('T', ' ').slice(0, 19);
  const [datePart, timePart] = clean.split(' ');
  if (!datePart) return clean;
  const [y, m, d] = datePart.split('-');
  return `${d}/${m}/${y}${timePart ? ` · ${timePart.slice(0, 5)}` : ''}`;
}

function formatDateVN(dateStr) {
  if (!dateStr) return '—';
  const [y, m, d] = String(dateStr).slice(0, 10).split('-');
  return d && m && y ? `${d}/${m}/${y}` : dateStr;
}

function cleanUserMessage(raw = '') {
  return String(raw)
    .replace(/^\[[A-Z0-9_/]+\]\s*/i, '')
    .replace(/Hoi vien khong co goi hop le hoac chi nhanh khong cung cap dich vu\.?/i, 'Hội viên chưa có gói tập còn hiệu lực tại chi nhánh này.')
    .replace(/Hoi vien da co luot Check-in dang mo \(chua Check-out\)\.?/i, 'Hội viên đang có lượt tập chưa Check-out.')
    .replace(/Hoi vien khong ton tai trong he thong\.?/i, 'Không tìm thấy mã hội viên trong hệ thống.')
    .replace(/Hoi vien khong o trang thai Hoạt động, khong the Check-in\.?/i, 'Tài khoản hội viên hiện không ở trạng thái hoạt động.')
    .replace(/Cua kiem soat khong ton tai hoac khong thuoc chi nhanh nay\.?/i, 'Cửa kiểm soát không thuộc chi nhánh hiện tại.')
    .replace(/Cua kiem soat hien khong hoat dong\.?/i, 'Cửa kiểm soát hiện đang tạm ngưng hoạt động.')
    .replace(/Chi nhanh khong hoat dong hoac ngoai gio mo cua\.?/i, 'Chi nhánh hiện đang ngoài giờ mở cửa.')
    .trim();
}

function MemberQrMatrix({ code = 'HV000001', size = 152 }) {
  const cells = useMemo(() => {
    const N = 15;
    let hash = 2166136261;
    const seed = `${code}-FITLIFE-2026`;
    for (let i = 0; i < seed.length; i += 1) {
      hash ^= seed.charCodeAt(i);
      hash = Math.imul(hash, 16777619);
    }

    const isFinder = (r, c, r0, c0) => {
      const dr = r - r0;
      const dc = c - c0;
      if (dr < 0 || dr > 4 || dc < 0 || dc > 4) return null;
      if (dr === 0 || dr === 4 || dc === 0 || dc === 4) return true;
      if (dr >= 1 && dr <= 3 && dc >= 1 && dc <= 3) return dr === 2 && dc === 2;
      return false;
    };

    const grid = [];
    let state = hash >>> 0;
    for (let r = 0; r < N; r += 1) {
      for (let c = 0; c < N; c += 1) {
        const f1 = isFinder(r, c, 0, 0);
        const f2 = isFinder(r, c, 0, N - 5);
        const f3 = isFinder(r, c, N - 5, 0);
        let filled = false;
        if (f1 !== null) filled = f1;
        else if (f2 !== null) filled = f2;
        else if (f3 !== null) filled = f3;
        else if ((r === 5 && c <= 5) || (c === 5 && r <= 5)) filled = false;
        else {
          state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
          filled = (state & 3) !== 0 && (r + c + (state & 1)) % 2 === 0;
        }
        if (filled) grid.push({ r, c });
      }
    }
    return grid;
  }, [code]);

  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 17 17"
      role="img"
      aria-label={`Mã QR thẻ hội viên ${code}`}
      className="rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-white p-2"
    >
      <rect width="17" height="17" fill="#FFFFFF" />
      {cells.map(({ r, c }) => (
        <rect key={`${r}-${c}`} x={c + 1} y={r + 1} width="0.92" height="0.92" rx="0.16" fill="#111827" />
      ))}
    </svg>
  );
}

function TierBadge({ maHang, tenHang }) {
  const key = String(maHang || '').toUpperCase();
  const styles =
    key === 'PLATINUM'
      ? 'border-[var(--ink-primary)] bg-[var(--ink-primary)] text-white'
      : key === 'GOLD'
        ? 'border-[var(--signal-warn-border)] bg-[var(--signal-warn-soft)] text-[var(--signal-warn-ink)]'
        : 'border-[var(--line-hairline)] bg-[var(--surface-sunken)] text-[var(--ink-secondary)]';
  return (
    <span className={`inline-flex items-center rounded-full border px-2 py-0.5 text-[11px] font-medium ${styles}`}>
      {tenHang || maHang || 'Silver'}
    </span>
  );
}

export default function CheckinScanPage() {
  const { portal } = useOutletContext() || {};
  const isMember = portal === 'user';

  const { dbMode, setDbMode, activeBranchId, activeBranch, apiRequest, pushToast } = useDemoControl();

  const [maHV, setMaHV] = useState('HV000001');
  const [maCua, setMaCua] = useState('');
  const [timeMode, setTimeMode] = useState('sample');
  const [customTime, setCustomTime] = useState(SAMPLE_PEAK_TIME);

  const [contextData, setContextData] = useState({
    branch: null,
    gates: [],
    activeSessions: [],
    presets: null,
    memberProfile: null,
  });
  const [loadingContext, setLoadingContext] = useState(false);

  const [submitting, setSubmitting] = useState(false);
  const [comparing, setComparing] = useState(false);
  const [scanResult, setScanResult] = useState(null);
  const [modeTimings, setModeTimings] = useState({ old: null, new: null });
  const [shaking, setShaking] = useState(false);

  const cardRef = useRef(null);

  const effectiveTimeStr = useMemo(() => {
    const base = timeMode === 'live' ? getCurrentLocalInputTime() : customTime || SAMPLE_PEAK_TIME;
    return base.length === 16 ? `${base}:00` : base;
  }, [timeMode, customTime]);

  const loadContext = useCallback(
    async (targetHV) => {
      setLoadingContext(true);
      const hvQuery = isMember ? `&maHV=${encodeURIComponent(targetHV || maHV || 'HV000001')}` : '';
      const res = await apiRequest(
        `/checkin/context?maCN=${encodeURIComponent(activeBranchId)}&refTime=${encodeURIComponent(effectiveTimeStr)}${hvQuery}`,
        { silentTelemetry: true }
      );
      setLoadingContext(false);

      if (res.success && res.data) {
        setContextData(res.data);
        const gates = res.data.gates || [];
        const activeGate = gates.find((g) => g.TrangThai === 'Hoạt động') || gates[0];
        setMaCua((prev) => (gates.some((g) => g.MaCua === prev) ? prev : activeGate?.MaCua || ''));
        if (!isMember && res.data.presets?.ValidMaHV && maHV === 'HV000001') {
          setMaHV(res.data.presets.ValidMaHV);
        }
      }
    },
    [activeBranchId, apiRequest, effectiveTimeStr, isMember, maHV]
  );

  useEffect(() => {
    loadContext(maHV);
  }, [activeBranchId, dbMode, effectiveTimeStr]); // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => {
    if (isMember && maHV) loadContext(maHV);
  }, [isMember]); // eslint-disable-line react-hooks/exhaustive-deps

  function triggerShake() {
    setShaking(false);
    if (cardRef.current) void cardRef.current.offsetWidth;
    setShaking(true);
  }

  async function handleScan(overrideHV) {
    const targetHV = String(overrideHV || maHV || '').trim().toUpperCase();
    if (!targetHV || !maCua) {
      pushToast('warn', 'Thiếu thông tin', 'Vui lòng nhập mã hội viên và chọn cửa kiểm soát.');
      return;
    }

    setMaHV(targetHV);
    setSubmitting(true);
    const res = await apiRequest('/checkin/scan', {
      method: 'POST',
      body: { maHV: targetHV, maCN: activeBranchId, maCua, thoiGianVao: effectiveTimeStr },
    });
    setSubmitting(false);

    const allowed = Boolean(res.success && res.data?.allowed);
    setScanResult({
      actionType: 'CHECKIN',
      allowed,
      dbMode: res.dbMode,
      executionTimeMs: res.executionTimeMs,
      message: cleanUserMessage(res.message),
      payload: res.data || null,
    });
    setModeTimings((prev) => ({ ...prev, [res.dbMode]: res.executionTimeMs }));

    if (!allowed) triggerShake();
    await loadContext(targetHV);
  }

  async function handleCheckout(overrideHV) {
    const targetHV = String(overrideHV || maHV || '').trim().toUpperCase();
    if (!targetHV) return;

    setSubmitting(true);
    const res = await apiRequest('/checkin/checkout', {
      method: 'POST',
      body: { maHV: targetHV, thoiGianRa: timeMode === 'live' ? getCurrentLocalInputTime() : null },
    });
    setSubmitting(false);

    if (res.success) {
      setScanResult({
        actionType: 'CHECKOUT',
        allowed: true,
        dbMode: res.dbMode,
        executionTimeMs: res.executionTimeMs,
        message: cleanUserMessage(res.message),
        checkoutData: res.data,
      });
      pushToast('ok', 'Đã Check-out', `${res.data?.HoTen || targetHV} · ${res.executionTimeMs} ms`);
    } else {
      setScanResult({
        actionType: 'CHECKOUT',
        allowed: false,
        dbMode: res.dbMode,
        executionTimeMs: res.executionTimeMs,
        message: cleanUserMessage(res.message),
        payload: { ruleCode: 'RB21', member: { maHV: targetHV } },
      });
      triggerShake();
    }

    await loadContext(targetHV);
  }

  async function handleCompareBothDbs() {
    const targetHV = String(maHV || '').trim().toUpperCase();
    if (!targetHV || !maCua) return;

    setComparing(true);
    const res = await apiRequest('/checkin/compare', {
      method: 'POST',
      body: { maHV: targetHV, maCN: activeBranchId, maCua, thoiGianVao: effectiveTimeStr },
    });
    setComparing(false);

    if (res.success && res.data) {
      setModeTimings({ old: res.data.oldMs, new: res.data.newMs });
      const preview = res.data.previewResult;
      setScanResult({
        actionType: 'COMPARE',
        allowed: Boolean(preview?.allowed),
        dbMode,
        executionTimeMs: dbMode === 'old' ? res.data.oldMs : res.data.newMs,
        message: cleanUserMessage(preview?.reason || res.message),
        payload: preview,
      });
      if (!preview?.allowed) triggerShake();
    } else {
      pushToast('danger', 'Không thể đo đối chiếu', res.message);
    }
  }

  const presets = contextData.presets || {};
  const gates = contextData.gates || [];
  const branchInfo = contextData.branch;
  const activeSessions = contextData.activeSessions || [];
  const memberProfile = contextData.memberProfile;

  const speedupFactor =
    modeTimings.old !== null && modeTimings.new !== null && modeTimings.new > 0
      ? (modeTimings.old / modeTimings.new).toFixed(1)
      : null;

  /* ==========================================================================
     1. GIAO DIỆN HỘI VIÊN (/user/checkin) — THẺ THÀNH VIÊN ĐIỆN TỬ GỌN SẠCH
     ========================================================================== */
  if (isMember) {
    const hasOpen = Boolean(memberProfile?.OpenMaCheckIn);
    return (
      <div className="t-panel-reveal mx-auto w-full max-w-[440px] space-y-4">
        <section className="rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] p-5 shadow-[var(--shadow-ground)]">
          <div className="flex items-start justify-between gap-3 border-b border-[var(--line-hairline)] pb-3.5">
            <div className="min-w-0">
              <div className="text-[11px] font-medium text-[var(--ink-muted)]">Thẻ thành viên</div>
              <h1 className="mt-0.5 truncate text-lg font-bold text-[var(--ink-primary)]">
                {memberProfile?.HoTen || 'Hội viên FitLife'}
              </h1>
              <div className="mt-1 flex items-center gap-2">
                <span className="font-mono text-xs text-[var(--ink-secondary)]">{maHV}</span>
                <TierBadge maHang={memberProfile?.MaHang} tenHang={memberProfile?.TenHang} />
              </div>
            </div>

            <span
              className={`shrink-0 rounded-full border px-2.5 py-1 text-[11px] font-medium ${
                hasOpen
                  ? 'border-[var(--signal-ok-border)] bg-[var(--signal-ok-soft)] text-[var(--signal-ok-ink)]'
                  : 'border-[var(--line-hairline)] bg-[var(--surface-sunken)] text-[var(--ink-secondary)]'
              }`}
            >
              {hasOpen ? 'Đang trong phòng' : 'Chưa vào cổng'}
            </span>
          </div>

          <div className="my-5 flex flex-col items-center justify-center rounded-[var(--radius-md)] bg-[var(--surface-raised)] py-5">
            <MemberQrMatrix code={`${maHV}-${activeBranchId}`} size={156} />
            <div className="mt-2.5 font-mono text-xs text-[var(--ink-secondary)]">
              {activeBranchId} · {maCua || 'CUA001'}
            </div>
            <p className="mt-0.5 px-4 text-center text-xs text-[var(--ink-muted)]">
              Đưa mã QR vào đầu đọc tại {activeBranch?.TenCN || activeBranchId}
            </p>
          </div>

          <div className="rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-base)] p-3 text-xs">
            <div className="flex items-center justify-between gap-2">
              <span className="text-[var(--ink-muted)]">Gói tập hiện tại</span>
              <span
                className={`font-medium ${
                  memberProfile?.TrangThaiGoi === 'Còn hiệu lực'
                    ? 'text-[var(--signal-ok-ink)]'
                    : 'text-[var(--signal-danger-ink)]'
                }`}
              >
                {memberProfile?.TrangThaiGoi || 'Chưa có gói'}
              </span>
            </div>
            <div className="mt-1 font-semibold text-[var(--ink-primary)]">
              {memberProfile?.TenGoi || 'Chưa đăng ký gói'}
            </div>
            {memberProfile?.NgayKetThuc && (
              <div className="mt-0.5 tabular-nums text-[var(--ink-muted)]">
                Hiệu lực đến {formatDateVN(memberProfile.NgayKetThuc)}
              </div>
            )}
          </div>

          <div className="mt-4 space-y-2.5">
            <div className="grid grid-cols-2 gap-2">
              <select
                aria-label="Cửa kiểm soát"
                value={maCua}
                onChange={(e) => setMaCua(e.target.value)}
                className="w-full rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-2.5 py-2 text-xs font-medium text-[var(--ink-primary)]"
              >
                {gates.map((g) => (
                  <option key={g.MaCua} value={g.MaCua}>
                    {g.TenCua}
                  </option>
                ))}
              </select>
              <select
                aria-label="Thời điểm quét"
                value={timeMode}
                onChange={(e) => setTimeMode(e.target.value)}
                className="w-full rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-2.5 py-2 text-xs font-medium text-[var(--ink-primary)]"
              >
                <option value="sample">18:00 · 16/12/2026</option>
                <option value="live">Giờ hiện tại</option>
              </select>
            </div>

            <div className="grid grid-cols-2 gap-2">
              <button
                type="button"
                data-testid="member-scan-btn"
                disabled={submitting}
                onClick={() => handleScan(maHV)}
                className="t-btn inline-flex items-center justify-center gap-1.5 rounded-[var(--radius-md)] bg-[var(--ink-primary)] px-3.5 py-2.5 text-xs font-semibold text-white hover:opacity-90 disabled:opacity-50 cursor-pointer"
              >
                <QrCode className="h-3.5 w-3.5" />
                <span>{submitting ? 'Đang quét...' : 'Quét QR Vào cổng'}</span>
              </button>

              <button
                type="button"
                data-testid="member-checkout-btn"
                disabled={submitting}
                onClick={() => handleCheckout(maHV)}
                className="t-btn inline-flex items-center justify-center gap-1.5 rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-3.5 py-2.5 text-xs font-semibold text-[var(--ink-primary)] hover:bg-[var(--surface-sunken)] disabled:opacity-50 cursor-pointer"
              >
                <LogOut className="h-3.5 w-3.5" />
                <span>Check-out</span>
              </button>
            </div>
          </div>
        </section>

        {/* Chuyển nhanh hội viên mẫu (gọn 1 hàng) */}
        <div className="flex flex-wrap items-center justify-between gap-2 rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-3.5 py-2.5 text-xs shadow-[var(--shadow-ground)]">
          <span className="text-[var(--ink-muted)]">Thử thẻ:</span>
          <div className="flex flex-wrap items-center gap-1.5">
            {presets.ValidMaHV && (
              <button
                type="button"
                onClick={() => {
                  setMaHV(presets.ValidMaHV);
                  loadContext(presets.ValidMaHV);
                }}
                className="rounded-full border border-[var(--line-hairline)] bg-[var(--surface-raised)] px-2.5 py-0.5 text-[11px] font-medium text-[var(--ink-primary)] hover:bg-[var(--surface-sunken)] cursor-pointer"
              >
                Hợp lệ
              </button>
            )}
            {presets.ExpiredMaHV && (
              <button
                type="button"
                onClick={() => {
                  setMaHV(presets.ExpiredMaHV);
                  loadContext(presets.ExpiredMaHV);
                }}
                className="rounded-full border border-[var(--line-hairline)] bg-[var(--surface-raised)] px-2.5 py-0.5 text-[11px] font-medium text-[var(--ink-primary)] hover:bg-[var(--surface-sunken)] cursor-pointer"
              >
                Hết hạn
              </button>
            )}
            {presets.OpenMaHV && (
              <button
                type="button"
                onClick={() => {
                  setMaHV(presets.OpenMaHV);
                  loadContext(presets.OpenMaHV);
                }}
                className="rounded-full border border-[var(--line-hairline)] bg-[var(--surface-raised)] px-2.5 py-0.5 text-[11px] font-medium text-[var(--ink-primary)] hover:bg-[var(--surface-sunken)] cursor-pointer"
              >
                Đang tập
              </button>
            )}
          </div>
        </div>

        {scanResult && (
          <ScanResultBanner
            cardRef={cardRef}
            shaking={shaking}
            scanResult={scanResult}
            modeTimings={modeTimings}
            speedupFactor={speedupFactor}
            onQuickCheckout={handleCheckout}
          />
        )}
      </div>
    );
  }

  /* ==========================================================================
     2. GIAO DIỆN QUẦY LỄ TÂN & QUẢN LÝ (/staff/checkin, /admin/checkin)
     ========================================================================== */
  return (
    <div className="t-panel-reveal space-y-5">
      {/* Header tinh gọn */}
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-xl font-bold text-[var(--ink-primary)]">Cổng kiểm soát Check-in QR</h1>
          <p className="mt-0.5 text-[13px] text-[var(--ink-secondary)]">
            Xác thực thẻ hội viên và ghi nhận lượt vào/ra tại {branchInfo?.TenCN || activeBranchId}.
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          <div className="inline-flex items-center gap-1.5 rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-2.5 py-1 shadow-[var(--shadow-ground)]">
            <span className="text-[11px] font-medium text-[var(--ink-muted)]">Cơ sở dữ liệu:</span>
            <select
              aria-label="Chọn cơ sở dữ liệu"
              data-testid="checkin-db-select"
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
            onClick={() => loadContext(maHV)}
            disabled={loadingContext}
            className="t-btn inline-flex items-center gap-1.5 rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-3 py-1.5 text-xs font-medium text-[var(--ink-secondary)] hover:bg-[var(--surface-sunken)] hover:text-[var(--ink-primary)] cursor-pointer"
          >
            <RefreshCw className={`h-3.5 w-3.5 ${loadingContext ? 'animate-spin' : ''}`} />
            <span>Làm mới</span>
          </button>
        </div>
      </div>

      {/* Dải 4 KPI sạch, đúng tinh thần Umami */}
      <div className="grid grid-cols-1 gap-3 sm:grid-cols-2 lg:grid-cols-4">
        <div className="rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] p-4 shadow-[var(--shadow-ground)]">
          <div className="text-xs text-[var(--ink-muted)]">Chi nhánh</div>
          <div className="mt-1 truncate text-base font-bold text-[var(--ink-primary)]">
            {branchInfo?.TenCN || activeBranch?.TenCN || activeBranchId}
          </div>
          <div className="mt-1 text-xs tabular-nums text-[var(--ink-muted)]">
            Mở cửa {branchInfo?.GioMoCua || '05:00'} – {branchInfo?.GioDongCua || '22:00'}
          </div>
        </div>

        <div className="rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] p-4 shadow-[var(--shadow-ground)]">
          <div className="text-xs text-[var(--ink-muted)]">Đang tập tại chi nhánh</div>
          <div className="mt-1 flex items-baseline gap-1.5">
            <span className="text-2xl font-bold tabular-nums text-[var(--ink-primary)]">
              {branchInfo?.DangTapChiNhanh ?? activeSessions.length}
            </span>
            <span className="text-xs tabular-nums text-[var(--ink-muted)]">
              / {branchInfo?.SucChuaToiDa || 300} chỗ
            </span>
          </div>
          <div className="mt-1 text-xs text-[var(--ink-muted)]">Hội viên hiện trong phòng</div>
        </div>

        <div className="rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] p-4 shadow-[var(--shadow-ground)]">
          <div className="text-xs text-[var(--ink-muted)]">Đang tập toàn chuỗi</div>
          <div className="mt-1 text-2xl font-bold tabular-nums text-[var(--ink-primary)]">
            {branchInfo?.DangTapToanChuoi ?? '240'}
          </div>
          <div className="mt-1 text-xs text-[var(--ink-muted)]">{gates.length} cửa kiểm soát hoạt động</div>
        </div>

        <div className="rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] p-4 shadow-[var(--shadow-ground)]">
          <div className="text-xs text-[var(--ink-muted)]">Phản hồi lần quét gần nhất</div>
          <div className="mt-1 flex items-baseline gap-2">
            <span
              className={`text-2xl font-bold tabular-nums ${
                scanResult?.executionTimeMs !== undefined && scanResult.executionTimeMs < 50
                  ? 'text-[var(--signal-ok-ink)]'
                  : 'text-[var(--ink-primary)]'
              }`}
            >
              {scanResult ? `${scanResult.executionTimeMs} ms` : '—'}
            </span>
          </div>
          <div className="mt-1 text-xs text-[var(--ink-muted)]">
            {speedupFactor ? `Nhanh hơn ${speedupFactor}x so với bản gốc` : 'Ngưỡng phản hồi < 50 ms'}
          </div>
        </div>
      </div>

      {/* Bố cục 2 cột gọn gàng */}
      <div className="grid grid-cols-1 gap-5 lg:grid-cols-12">
        {/* CỘT TRÁI (7/12): Quét thẻ & Thẻ phản hồi */}
        <div className="space-y-4 lg:col-span-7">
          <section className="rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] p-5 shadow-[var(--shadow-ground)]">
            <div className="flex flex-wrap items-center justify-between gap-2 border-b border-[var(--line-hairline)] pb-3">
              <div className="flex items-center gap-2">
                <QrCode className="h-4 w-4 text-[var(--ink-primary)]" />
                <h2 className="text-sm font-bold text-[var(--ink-primary)]">Quét thẻ hội viên</h2>
              </div>

              {/* 3 chip thử nhanh siêu gọn trên cùng 1 hàng */}
              <div className="flex flex-wrap items-center gap-1.5 text-xs">
                <span className="text-[11px] text-[var(--ink-muted)]">Thử nhanh:</span>
                <button
                  type="button"
                  data-testid="preset-valid-btn"
                  disabled={!presets.ValidMaHV || submitting}
                  onClick={() => {
                    setMaHV(presets.ValidMaHV);
                    handleScan(presets.ValidMaHV);
                  }}
                  className="rounded-full border border-[var(--line-hairline)] bg-[var(--surface-raised)] px-2.5 py-0.5 text-[11px] font-medium text-[var(--ink-primary)] hover:bg-[var(--surface-sunken)] disabled:opacity-50 cursor-pointer"
                >
                  Hợp lệ
                </button>
                <button
                  type="button"
                  data-testid="preset-expired-btn"
                  disabled={!presets.ExpiredMaHV || submitting}
                  onClick={() => {
                    setMaHV(presets.ExpiredMaHV);
                    handleScan(presets.ExpiredMaHV);
                  }}
                  className="rounded-full border border-[var(--line-hairline)] bg-[var(--surface-raised)] px-2.5 py-0.5 text-[11px] font-medium text-[var(--ink-primary)] hover:bg-[var(--surface-sunken)] disabled:opacity-50 cursor-pointer"
                >
                  Hết hạn
                </button>
                <button
                  type="button"
                  data-testid="preset-open-btn"
                  disabled={!presets.OpenMaHV || submitting}
                  onClick={() => {
                    setMaHV(presets.OpenMaHV);
                    handleScan(presets.OpenMaHV);
                  }}
                  className="rounded-full border border-[var(--line-hairline)] bg-[var(--surface-raised)] px-2.5 py-0.5 text-[11px] font-medium text-[var(--ink-primary)] hover:bg-[var(--surface-sunken)] disabled:opacity-50 cursor-pointer"
                >
                  Đang tập
                </button>
              </div>
            </div>

            <form
              onSubmit={(e) => {
                e.preventDefault();
                handleScan(maHV);
              }}
              className="mt-4 space-y-3"
            >
              <div className="grid grid-cols-1 gap-3 sm:grid-cols-12">
                <div className="sm:col-span-5">
                  <label className="mb-1 block text-xs font-medium text-[var(--ink-secondary)]">
                    Mã hội viên
                  </label>
                  <input
                    type="text"
                    data-testid="scan-mahv-input"
                    value={maHV}
                    onChange={(e) => setMaHV(e.target.value.toUpperCase())}
                    placeholder="Nhập hoặc quét mã..."
                    className="w-full rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-3 py-2 font-mono text-sm font-semibold text-[var(--ink-primary)] focus:border-[var(--ink-primary)]"
                  />
                </div>

                <div className="sm:col-span-4">
                  <label className="mb-1 block text-xs font-medium text-[var(--ink-secondary)]">
                    Cửa kiểm soát
                  </label>
                  <select
                    data-testid="scan-macua-select"
                    value={maCua}
                    onChange={(e) => setMaCua(e.target.value)}
                    className="w-full rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-3 py-2 text-sm text-[var(--ink-primary)]"
                  >
                    {gates.map((g) => (
                      <option key={g.MaCua} value={g.MaCua}>
                        {g.TenCua}
                      </option>
                    ))}
                  </select>
                </div>

                <div className="sm:col-span-3">
                  <label className="mb-1 block text-xs font-medium text-[var(--ink-secondary)]">
                    Thời điểm
                  </label>
                  <select
                    value={timeMode}
                    onChange={(e) => setTimeMode(e.target.value)}
                    className="w-full rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-2.5 py-2 text-xs font-medium text-[var(--ink-primary)]"
                  >
                    <option value="sample">18:00 · 16/12/2026</option>
                    <option value="live">Giờ hiện tại</option>
                  </select>
                </div>
              </div>

              <div className="flex flex-wrap items-center gap-2 pt-1">
                <button
                  type="submit"
                  data-testid="submit-checkin-btn"
                  disabled={submitting}
                  className="t-btn inline-flex items-center gap-2 rounded-[var(--radius-md)] bg-[var(--ink-primary)] px-4 py-2 text-xs font-semibold text-white hover:opacity-90 disabled:opacity-50 cursor-pointer"
                >
                  <DoorOpen className="h-4 w-4" />
                  <span>{submitting ? 'Đang kiểm tra...' : 'Quét QR Check-in'}</span>
                </button>

                <button
                  type="button"
                  data-testid="submit-checkout-btn"
                  disabled={submitting}
                  onClick={() => handleCheckout(maHV)}
                  className="t-btn inline-flex items-center gap-1.5 rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-3.5 py-2 text-xs font-medium text-[var(--ink-primary)] hover:bg-[var(--surface-sunken)] disabled:opacity-50 cursor-pointer"
                >
                  <LogOut className="h-3.5 w-3.5" />
                  <span>Check-out</span>
                </button>

                <button
                  type="button"
                  data-testid="compare-dual-db-btn"
                  disabled={comparing || submitting}
                  onClick={handleCompareBothDbs}
                  className="t-btn ml-auto inline-flex items-center gap-1.5 rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-raised)] px-3 py-2 text-xs font-medium text-[var(--ink-secondary)] hover:bg-[var(--surface-sunken)] hover:text-[var(--ink-primary)] disabled:opacity-50 cursor-pointer"
                >
                  <Zap className="h-3.5 w-3.5" />
                  <span>{comparing ? 'Đang đo...' : 'So sánh tốc độ'}</span>
                </button>
              </div>
            </form>
          </section>

          {scanResult && (
            <ScanResultBanner
              cardRef={cardRef}
              shaking={shaking}
              scanResult={scanResult}
              modeTimings={modeTimings}
              speedupFactor={speedupFactor}
              onQuickCheckout={handleCheckout}
            />
          )}
        </div>

        {/* CỘT PHẢI (5/12): Danh sách đang tập trong phòng */}
        <div className="lg:col-span-5">
          <section className="flex h-full flex-col rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] shadow-[var(--shadow-ground)]">
            <div className="flex items-center justify-between gap-2 border-b border-[var(--line-hairline)] px-4 py-3.5">
              <div className="flex items-center gap-2">
                <Activity className="h-4 w-4 text-[var(--signal-ok)]" />
                <h2 className="text-sm font-bold text-[var(--ink-primary)]">
                  Đang tập tại {activeBranchId}
                </h2>
              </div>
              <span className="rounded-full bg-[var(--surface-sunken)] px-2.5 py-0.5 text-xs font-medium tabular-nums text-[var(--ink-secondary)]">
                {branchInfo?.DangTapChiNhanh ?? activeSessions.length} người
              </span>
            </div>

            <div className="max-h-[480px] flex-1 overflow-y-auto divide-y divide-[var(--line-hairline)]">
              {activeSessions.length === 0 ? (
                <div className="px-4 py-12 text-center text-xs text-[var(--ink-muted)]">
                  Chưa có hội viên nào đang trong phòng tập.
                </div>
              ) : (
                activeSessions.map((s) => (
                  <div
                    key={s.MaCheckIn}
                    className="flex items-center justify-between gap-3 px-4 py-3 hover:bg-[var(--surface-raised)]"
                  >
                    <div className="min-w-0 flex-1">
                      <div className="flex items-center gap-2">
                        <button
                          type="button"
                          onClick={() => setMaHV(s.MaHV)}
                          className="font-mono text-xs font-semibold text-[var(--ink-primary)] hover:underline cursor-pointer"
                        >
                          {s.MaHV}
                        </button>
                        <span className="truncate text-xs font-medium text-[var(--ink-primary)]">
                          {s.HoTen}
                        </span>
                        <TierBadge maHang={s.MaHang} tenHang={s.TenHang} />
                      </div>
                      <div className="mt-0.5 text-[11px] tabular-nums text-[var(--ink-muted)]">
                        {s.TenCua} · Vào {formatDateTimeDisplay(s.ThoiGianVao)}
                      </div>
                    </div>

                    <button
                      type="button"
                      disabled={submitting}
                      onClick={() => handleCheckout(s.MaHV)}
                      className="t-btn shrink-0 rounded-[var(--radius-sm)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-2.5 py-1.5 text-xs font-medium text-[var(--ink-primary)] hover:bg-[var(--surface-sunken)] disabled:opacity-50 cursor-pointer"
                    >
                      Check-out
                    </button>
                  </div>
                ))
              )}
            </div>
          </section>
        </div>
      </div>
    </div>
  );
}

function ScanResultBanner({
  cardRef,
  shaking,
  scanResult,
  modeTimings,
  speedupFactor,
  onQuickCheckout,
}) {
  const { allowed, actionType, executionTimeMs, message, payload, checkoutData } = scanResult;
  const member = payload?.member;
  const pkg = payload?.packageInfo;
  const gate = payload?.gate;
  const isOpenConflict = payload?.ruleCode === 'RB21';

  const borderBg = allowed
    ? 'border-[var(--signal-ok-border)] bg-[var(--signal-ok-soft)]'
    : 'border-[var(--signal-danger-border)] bg-[var(--signal-danger-soft)]';
  const titleInk = allowed ? 'text-[var(--signal-ok-ink)]' : 'text-[var(--signal-danger-ink)]';

  return (
    <div
      ref={cardRef}
      data-testid={allowed ? 'scan-card-approved' : 'scan-card-rejected'}
      className={`t-error-shake ${shaking && !allowed ? 'is-shaking' : ''} overflow-hidden rounded-[var(--radius-lg)] border ${borderBg} shadow-[var(--shadow-ground)]`}
    >
      <div className="p-4">
        <div className="flex items-start justify-between gap-3">
          <div className="flex items-start gap-2.5">
            {allowed ? (
              <CheckCircle2 className="mt-0.5 h-5 w-5 shrink-0 text-[var(--signal-ok)]" />
            ) : (
              <ShieldAlert className="mt-0.5 h-5 w-5 shrink-0 text-[var(--signal-danger)]" />
            )}
            <div>
              <div className={`text-sm font-bold ${titleInk}`}>
                {actionType === 'CHECKOUT' && allowed
                  ? 'Đã hoàn tất Check-out'
                  : allowed
                    ? 'Hợp lệ — Mở cổng chào mừng'
                    : 'Từ chối mở cổng'}
              </div>
              <p className="mt-0.5 text-xs text-[var(--ink-primary)]">{message}</p>
            </div>
          </div>

          <span className="shrink-0 rounded-[var(--radius-md)] bg-white px-2.5 py-1 font-mono text-xs font-bold tabular-nums text-[var(--ink-primary)] shadow-[var(--shadow-ground)]">
            {executionTimeMs} ms
          </span>
        </div>

        {actionType !== 'CHECKOUT' && (member || pkg) && (
          <div className="mt-3 grid grid-cols-1 gap-2 rounded-[var(--radius-md)] bg-white/90 p-3 text-xs sm:grid-cols-2">
            <div>
              <div className="text-[11px] text-[var(--ink-muted)]">Hội viên</div>
              <div className="mt-0.5 flex flex-wrap items-center gap-1.5 font-semibold text-[var(--ink-primary)]">
                <span>{member?.hoTen || '—'}</span>
                {member?.maHV && <span className="font-mono text-[11px] text-[var(--ink-muted)]">({member.maHV})</span>}
                {member?.maHang && <TierBadge maHang={member.maHang} tenHang={member.tenHang} />}
              </div>
            </div>
            <div>
              <div className="text-[11px] text-[var(--ink-muted)]">Gói tập</div>
              <div className="mt-0.5 font-semibold text-[var(--ink-primary)]">
                {pkg?.tenGoi || 'Chưa có gói hiệu lực'}
              </div>
              {pkg?.ngayKetThuc && (
                <div className="text-[11px] tabular-nums text-[var(--ink-muted)]">
                  Hạn đến {formatDateVN(pkg.ngayKetThuc)}
                  {gate?.tenCua ? ` · ${gate.tenCua}` : ''}
                </div>
              )}
            </div>
          </div>
        )}

        {actionType === 'CHECKOUT' && allowed && checkoutData && (
          <div className="mt-3 flex flex-wrap items-center justify-between gap-2 rounded-[var(--radius-md)] bg-white/90 px-3 py-2 text-xs">
            <span className="font-medium text-[var(--ink-primary)]">
              {checkoutData.HoTen} ({checkoutData.MaHV})
            </span>
            <span className="tabular-nums text-[var(--ink-secondary)]">
              Thời lượng: <strong>{checkoutData.ThoiLuongPhut} phút</strong>
            </span>
          </div>
        )}

        {((actionType === 'CHECKIN' && allowed) || (!allowed && isOpenConflict)) && member?.maHV && (
          <div className="mt-3 flex justify-end">
            <button
              type="button"
              onClick={() => onQuickCheckout(member.maHV)}
              className="t-btn inline-flex items-center gap-1.5 rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-white px-3 py-1.5 text-xs font-medium text-[var(--ink-primary)] hover:bg-[var(--surface-sunken)] cursor-pointer"
            >
              <LogOut className="h-3.5 w-3.5" />
              <span>Check-out lượt đang mở</span>
            </button>
          </div>
        )}
      </div>

      {/* Thanh so sánh gọn 1 dòng khi đã đo cả 2 DB */}
      {modeTimings.old !== null && modeTimings.new !== null && (
        <div className="flex flex-wrap items-center justify-between gap-2 border-t border-black/10 bg-white/95 px-4 py-2.5 text-xs">
          <div className="flex flex-wrap items-center gap-3 font-mono tabular-nums">
            <span className="text-[var(--signal-warn-ink)]">DB Gốc: <strong>{modeTimings.old} ms</strong></span>
            <span className="text-[var(--ink-muted)]">→</span>
            <span className="text-[var(--signal-ok-ink)]">DB Mới: <strong>{modeTimings.new} ms</strong></span>
          </div>
          {speedupFactor && (
            <span className="rounded-full bg-[var(--signal-ok-soft)] px-2.5 py-0.5 font-semibold tabular-nums text-[var(--signal-ok-ink)]">
              Nhanh hơn {speedupFactor}x
            </span>
          )}
        </div>
      )}
    </div>
  );
}
