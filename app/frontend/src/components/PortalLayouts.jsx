import {
  Activity,
  ArrowLeft,
  BarChart3,
  Building2,
  Calendar,
  CreditCard,
  Lock,
  Package,
  QrCode,
  ShieldAlert,
  UserSearch,
  Users,
} from 'lucide-react';
import { useEffect, useRef, useState } from 'react';
import { Link, NavLink, Outlet, useLocation, useNavigate } from 'react-router-dom';
import {
  ADMIN_PORTAL_NAV,
  ROLE_PROFILES,
  STAFF_RECEPTION_NAV,
  STAFF_TRAINER_NAV,
  USER_PORTAL_NAV,
} from '../constants/portals';
import { useDemoControl } from '../context/DemoControlContext';
import SlidingTabs from './SlidingTabs';

const NAV_ICONS = {
  'checkin-scan': QrCode,
  'checkin-history': Activity,
  'booking-pt': Calendar,
  inventory: Package,
  members: UserSearch,
  'hr-commission': Users,
  'pos-checkout': CreditCard,
  'dashboard-revenue': BarChart3,
};

function BrandMark({ subtitle }) {
  return (
    <Link
      to="/"
      className="flex items-center gap-2.5 text-[var(--ink-primary)] hover:opacity-85 transition-opacity"
      title="Quay lại trang chọn cổng FitLife Hub"
    >
      <div className="flex h-7 w-7 items-center justify-center rounded-[6px] bg-[var(--ink-primary)] text-[13px] font-bold text-white">
        F
      </div>
      <div className="leading-tight">
        <div className="text-[13px] font-bold tracking-tight">FitLife Hub</div>
        {subtitle && <div className="text-[11px] text-[var(--ink-muted)]">{subtitle}</div>}
      </div>
    </Link>
  );
}

export function AccessDeniedView({ title, requiredRoles = [], pingEndpoint = '/reports/revenue/ping' }) {
  const { currentRole, apiRequest } = useDemoControl();
  const [probe, setProbe] = useState(null);
  const [probing, setProbing] = useState(false);
  const [shaking, setShaking] = useState(false);
  const boxRef = useRef(null);

  useEffect(() => {
    setProbe(null);
  }, [currentRole.roleKey, pingEndpoint]);

  async function verifyBackend403() {
    setProbing(true);
    const res = await apiRequest(pingEndpoint);
    setProbe(res);
    setProbing(false);
    if (res.httpStatus === 403 && boxRef.current) {
      setShaking(false);
      void boxRef.current.offsetWidth;
      setShaking(true);
    }
  }

  const requiredLabels = requiredRoles.map((rk) => ROLE_PROFILES[rk]?.label || rk).join(', ');

  return (
    <div className="t-panel-reveal mx-auto max-w-xl py-10">
      <div
        ref={boxRef}
        data-testid="access-denied-panel"
        className={`t-error-shake ${shaking ? 'is-shaking' : ''} rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--bg-canvas)]`}
      >
        <div className="p-6">
          <div className="flex items-start gap-4">
            <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-[var(--radius-md)] border border-[var(--signal-danger-border)] bg-[var(--signal-danger-soft)] text-[var(--signal-danger)]">
              <ShieldAlert className="h-5 w-5" />
            </div>
            <div className="min-w-0 flex-1">
              <span className="inline-flex items-center rounded bg-[var(--signal-danger-soft)] px-2 py-0.5 text-[11px] font-medium text-[var(--signal-danger-ink)]">
                Quyền truy cập bị giới hạn
              </span>
              <h2
                className="mt-2 text-lg font-semibold text-[var(--ink-primary)]"
                style={{ textWrap: 'balance' }}
              >
                Tài khoản {currentRole.label} không có quyền truy cập {title}
              </h2>
              <p className="mt-1.5 text-[13px] leading-relaxed text-[var(--ink-secondary)]">
                Phiên làm việc hiện tại thuộc vai trò <strong className="font-medium text-[var(--ink-primary)]">{currentRole.label}</strong> ({currentRole.account}). Chức năng này chỉ cấp phép cho <strong className="font-medium text-[var(--ink-primary)]">{requiredLabels}</strong>.
              </p>

              <div className="mt-4 flex flex-wrap items-center gap-2.5">
                <button
                  type="button"
                  data-testid="verify-backend-403-btn"
                  onClick={verifyBackend403}
                  disabled={probing}
                  className="t-btn inline-flex items-center gap-2 rounded-[var(--radius-md)] bg-[var(--btn-primary-bg)] px-3.5 py-2 text-xs font-medium text-[var(--btn-primary-ink)] hover:bg-[var(--btn-primary-hover)] disabled:opacity-60 cursor-pointer"
                >
                  <span>{probing ? 'Đang kiểm tra máy chủ...' : 'Kiểm tra phản hồi phân quyền'}</span>
                </button>
              </div>
            </div>
          </div>
        </div>

        {/* Dải phản hồi phẳng (không lồng card) */}
        {probe && (
          <div
            data-testid="backend-403-response"
            className="border-t border-[var(--line-hairline)] bg-[var(--bg-rail)] px-6 py-4 text-xs"
          >
            <div className="flex items-center justify-between">
              <span className="font-medium text-[var(--ink-primary)]">Kết quả kiểm tra từ máy chủ</span>
              <span className="rounded bg-[var(--signal-danger-soft)] px-2 py-0.5 font-mono text-[11px] font-semibold text-[var(--signal-danger-ink)]">
                HTTP {probe.httpStatus}
              </span>
            </div>
            <p className="mt-1.5 text-[var(--ink-secondary)]">
              Máy chủ đã từ chối yêu cầu truy cập từ vai trò <strong className="text-[var(--ink-primary)]">{currentRole.label}</strong> ({currentRole.account}) — yêu cầu quyền <strong className="text-[var(--ink-primary)]">{requiredLabels}</strong>.
            </p>
          </div>
        )}
      </div>
    </div>
  );
}

/* ============================================================================
   1. PORTAL /user — FitLife Member App (Topbar ngang + Member Balance Pill)
   ============================================================================ */
export function UserPortalLayout() {
  const { setRoleKey, activeBranchId, setActiveBranchId, branches, memberBanner } = useDemoControl();
  const location = useLocation();
  const navigate = useNavigate();

  useEffect(() => {
    setRoleKey('Role_HoiVien');
  }, [setRoleKey]);

  const activeTab = USER_PORTAL_NAV.find((n) => location.pathname.startsWith(n.path))?.id || 'booking-pt';

  return (
    <div className="flex min-h-screen flex-col bg-[var(--bg-canvas)]">
      <header className="sticky top-0 z-30 border-b border-[var(--line-hairline)] bg-[var(--bg-canvas)]/95 backdrop-blur-xs">
        <div className="mx-auto flex h-14 max-w-[1360px] items-center justify-between gap-4 px-5">
          <div className="flex items-center gap-4">
            <BrandMark subtitle="Member" />
            <span className="hidden h-4 w-px bg-[var(--line-hairline)] sm:block" />
            <SlidingTabs
              tabs={USER_PORTAL_NAV}
              activeId={activeTab}
              testIdPrefix="user-tab"
              onChange={(id) => {
                const target = USER_PORTAL_NAV.find((n) => n.id === id);
                if (target) navigate(target.path);
              }}
            />
          </div>

          <div className="flex items-center gap-2.5">
            {/* Member Balance Pill theo đúng DESIGN.md */}
            {memberBanner && (
              <div
                data-testid="user-balance-pill"
                className="hidden items-center gap-2 rounded-full border border-[var(--line-hairline)] bg-[var(--bg-rail)] px-3 py-1 text-xs md:inline-flex"
              >
                <span className="font-medium text-[var(--ink-primary)]">{memberBanner.hoTen}</span>
                <span className="text-[var(--line-strong)]">|</span>
                <span className="font-semibold tabular-nums text-[var(--signal-ok-ink)]">
                  Còn {memberBanner.soBuoiPTConLai} buổi PT
                </span>
              </div>
            )}

            <select
              aria-label="Chọn chi nhánh tập"
              value={activeBranchId}
              onChange={(e) => setActiveBranchId(e.target.value)}
              className="rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--bg-canvas)] px-2.5 py-1.5 text-xs font-medium text-[var(--ink-primary)] hover:border-[var(--line-strong)] cursor-pointer"
            >
              {branches.map((b) => (
                <option key={b.MaCN} value={b.MaCN}>
                  {b.MaCN} — {b.TenCN}
                </option>
              ))}
            </select>

            <Link
              to="/"
              className="t-btn hidden items-center gap-1 rounded-[var(--radius-md)] border border-[var(--line-hairline)] px-2.5 py-1.5 text-xs text-[var(--ink-secondary)] hover:bg-[var(--bg-subtle)] hover:text-[var(--ink-primary)] sm:inline-flex"
            >
              <ArrowLeft className="h-3.5 w-3.5" />
              <span>Cổng khác</span>
            </Link>
          </div>
        </div>
      </header>

      <main className="mx-auto w-full max-w-[1360px] flex-1 px-5 py-5">
        <Outlet context={{ portal: 'user' }} />
      </main>
    </div>
  );
}

/* ============================================================================
   2. PORTAL /staff — FitLife Staff Workspace (Sticky 100vh Umami Rail)
   ============================================================================ */
export function StaffPortalLayout() {
  const { roleKey, setRoleKey, activeBranchId, setActiveBranchId, activeBranch, branches } = useDemoControl();
  const [shift, setShift] = useState('reception');
  const location = useLocation();
  const navigate = useNavigate();

  useEffect(() => {
    setRoleKey(shift === 'trainer' ? 'Role_HLV' : 'Role_LeTan');
  }, [shift, setRoleKey]);

  const navGroups = shift === 'trainer' ? STAFF_TRAINER_NAV : STAFF_RECEPTION_NAV;
  const allItems = navGroups.flatMap((g) => g.items);
  const currentItem = allItems.find((item) => location.pathname.startsWith(item.path));

  function handleShiftChange(nextShift) {
    setShift(nextShift);
    if (nextShift === 'trainer' && !['/staff/pt', '/staff/commission'].includes(location.pathname)) {
      navigate('/staff/pt');
    } else if (nextShift === 'reception' && location.pathname === '/staff/commission') {
      navigate('/staff/pt');
    }
  }

  return (
    <div className="flex h-screen overflow-hidden bg-[var(--bg-canvas)]">
      {/* Sticky 100vh Umami Quiet Left Sidebar */}
      <aside className="sticky top-0 flex h-screen w-[232px] shrink-0 flex-col border-r border-[var(--line-hairline)] bg-[var(--bg-rail)]">
        <div className="flex h-14 shrink-0 items-center border-b border-[var(--line-hairline)] px-4">
          <BrandMark subtitle={shift === 'trainer' ? 'Studio HLV' : 'Quầy chi nhánh'} />
        </div>

        <div className="shrink-0 border-b border-[var(--line-hairline)] p-3">
          <label className="mb-1 flex items-center gap-1 text-[11px] font-medium text-[var(--ink-muted)]">
            <Building2 className="h-3 w-3" />
            <span>Chi nhánh đang trực</span>
          </label>
          <select
            data-testid="staff-branch-select"
            value={activeBranchId}
            onChange={(e) => setActiveBranchId(e.target.value)}
            className="w-full rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--bg-canvas)] px-2.5 py-1.5 text-xs font-medium text-[var(--ink-primary)] hover:border-[var(--line-strong)] cursor-pointer"
          >
            {branches.map((b) => (
              <option key={b.MaCN} value={b.MaCN}>
                {b.MaCN} — {b.TenCN}
              </option>
            ))}
          </select>
        </div>

        <nav aria-label="Điều hướng nhân viên" className="flex-1 overflow-y-auto px-2.5 py-3 space-y-4">
          {navGroups.map((group) => (
            <div key={group.section}>
              <div className="mb-1 px-2.5 text-[11px] font-medium text-[var(--ink-muted)]">
                {group.section}
              </div>
              <div className="space-y-0.5">
                {group.items.map((item) => {
                  const Icon = NAV_ICONS[item.id] || Activity;
                  return (
                    <NavLink
                      key={item.path}
                      to={item.path}
                      data-testid={`staff-nav-${item.id}`}
                      className={({ isActive }) =>
                        `flex items-center gap-2.5 rounded-[var(--radius-md)] px-2.5 py-1.5 text-[13px] transition-colors duration-150 ${
                          isActive
                            ? 'bg-[var(--bg-active)] font-semibold text-[var(--ink-primary)]'
                            : 'text-[var(--ink-secondary)] hover:bg-[var(--bg-subtle)] hover:text-[var(--ink-primary)]'
                        }`
                      }
                    >
                      <Icon className="h-4 w-4 shrink-0 opacity-80" />
                      <span className="truncate">{item.label}</span>
                    </NavLink>
                  );
                })}
              </div>
            </div>
          ))}
        </nav>

        <div className="shrink-0 border-t border-[var(--line-hairline)] p-3 space-y-2">
          <div className="grid grid-cols-2 gap-1 rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--bg-subtle)] p-0.5 text-[11px]">
            <button
              type="button"
              data-testid="shift-reception-btn"
              onClick={() => handleShiftChange('reception')}
              className={`rounded-[5px] py-1 font-medium cursor-pointer transition-colors ${
                shift === 'reception'
                  ? 'bg-[var(--bg-canvas)] text-[var(--ink-primary)] shadow-[var(--shadow-ground)]'
                  : 'text-[var(--ink-muted)] hover:text-[var(--ink-primary)]'
              }`}
            >
              Lễ tân
            </button>
            <button
              type="button"
              data-testid="shift-trainer-btn"
              onClick={() => handleShiftChange('trainer')}
              className={`rounded-[5px] py-1 font-medium cursor-pointer transition-colors ${
                shift === 'trainer'
                  ? 'bg-[var(--bg-canvas)] text-[var(--ink-primary)] shadow-[var(--shadow-ground)]'
                  : 'text-[var(--ink-muted)] hover:text-[var(--ink-primary)]'
              }`}
            >
              HLV (PT)
            </button>
          </div>
          <div className="flex items-center justify-between px-1 text-[11px] text-[var(--ink-muted)]">
            <span className="font-mono">{ROLE_PROFILES[roleKey]?.account}</span>
            <Link to="/" className="hover:text-[var(--ink-primary)]">
              Đổi cổng
            </Link>
          </div>
        </div>
      </aside>

      {/* Main Scrollable Workspace */}
      <div className="flex min-w-0 flex-1 flex-col overflow-hidden">
        <header className="flex h-14 shrink-0 items-center justify-between border-b border-[var(--line-hairline)] bg-[var(--bg-canvas)] px-6">
          <div className="flex items-center gap-2 text-[13px] text-[var(--ink-muted)]">
            <span>{activeBranch ? `${activeBranch.MaCN} — ${activeBranch.TenCN}` : activeBranchId}</span>
            <span>/</span>
            <span className="font-semibold text-[var(--ink-primary)]">
              {currentItem?.label || 'Không gian nhân viên'}
            </span>
          </div>
          <div className="text-xs text-[var(--ink-muted)]">
            {shift === 'trainer' ? 'Ca huấn luyện viên · nv0001' : 'Quầy lễ tân · nv0229'}
          </div>
        </header>

        <main className="flex-1 overflow-y-auto p-6 pb-16">
          <Outlet context={{ portal: 'staff', shift }} />
        </main>
      </div>
    </div>
  );
}

/* ============================================================================
   3. PORTAL /admin — FitLife Backoffice & HQ (Sticky 100vh Umami Rail)
   ============================================================================ */
export function AdminPortalLayout() {
  const { roleKey, setRoleKey, activeBranchId, setActiveBranchId, activeBranch, branches } = useDemoControl();
  const [scope, setScope] = useState('director');
  const location = useLocation();

  useEffect(() => {
    setRoleKey(scope === 'manager' ? 'Role_QuanLyCN' : 'Role_GiamDoc');
  }, [scope, setRoleKey]);

  const allItems = ADMIN_PORTAL_NAV.flatMap((g) => g.items);
  const currentItem = allItems.find((item) => location.pathname.startsWith(item.path));
  const effectiveRoleKey = scope === 'manager' ? 'Role_QuanLyCN' : 'Role_GiamDoc';
  const isAllowed = !currentItem?.requiredRoles || currentItem.requiredRoles.includes(effectiveRoleKey);

  return (
    <div className="flex h-screen overflow-hidden bg-[var(--bg-canvas)]">
      {/* Sticky 100vh Umami Quiet Left Sidebar — Đồng bộ active pill sáng dịu */}
      <aside className="sticky top-0 flex h-screen w-[232px] shrink-0 flex-col border-r border-[var(--line-hairline)] bg-[var(--bg-rail)]">
        <div className="flex h-14 shrink-0 items-center border-b border-[var(--line-hairline)] px-4">
          <BrandMark subtitle={scope === 'manager' ? 'Quản lý CN' : 'Trụ sở chính'} />
        </div>

        <div className="shrink-0 border-b border-[var(--line-hairline)] p-3">
          <label className="mb-1 flex items-center gap-1 text-[11px] font-medium text-[var(--ink-muted)]">
            <Building2 className="h-3 w-3" />
            <span>Chi nhánh đang xem</span>
          </label>
          <select
            data-testid="admin-branch-select"
            value={activeBranchId}
            onChange={(e) => setActiveBranchId(e.target.value)}
            className="w-full rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--bg-canvas)] px-2.5 py-1.5 text-xs font-medium text-[var(--ink-primary)] hover:border-[var(--line-strong)] cursor-pointer"
          >
            {branches.map((b) => (
              <option key={b.MaCN} value={b.MaCN}>
                {b.MaCN} — {b.TenCN}
              </option>
            ))}
          </select>
        </div>

        <nav aria-label="Điều hướng quản trị" className="flex-1 overflow-y-auto px-2.5 py-3 space-y-4">
          {ADMIN_PORTAL_NAV.map((group) => (
            <div key={group.section}>
              <div className="mb-1 px-2.5 text-[11px] font-medium text-[var(--ink-muted)]">
                {group.section}
              </div>
              <div className="space-y-0.5">
                {group.items.map((item) => {
                  const Icon = NAV_ICONS[item.id] || Activity;
                  const locked = item.requiredRoles && !item.requiredRoles.includes(effectiveRoleKey);
                  return (
                    <NavLink
                      key={item.path}
                      to={item.path}
                      data-testid={`admin-nav-${item.id}`}
                      className={({ isActive }) =>
                        `flex items-center justify-between gap-2 rounded-[var(--radius-md)] px-2.5 py-1.5 text-[13px] transition-colors duration-150 ${
                          isActive
                            ? 'bg-[var(--bg-active)] font-semibold text-[var(--ink-primary)]'
                            : locked
                              ? 'text-[var(--ink-muted)] hover:bg-[var(--bg-subtle)]'
                              : 'text-[var(--ink-secondary)] hover:bg-[var(--bg-subtle)] hover:text-[var(--ink-primary)]'
                        }`
                      }
                    >
                      <span className="flex min-w-0 items-center gap-2.5">
                        <Icon className="h-4 w-4 shrink-0 opacity-80" />
                        <span className="truncate">{item.label}</span>
                      </span>
                      {locked && <Lock data-testid={`admin-lock-${item.id}`} className="h-3 w-3 shrink-0 opacity-70" />}
                    </NavLink>
                  );
                })}
              </div>
            </div>
          ))}
        </nav>

        <div className="shrink-0 border-t border-[var(--line-hairline)] p-3 space-y-2">
          <div className="grid grid-cols-2 gap-1 rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--bg-subtle)] p-0.5 text-[11px]">
            <button
              type="button"
              data-testid="scope-director-btn"
              onClick={() => setScope('director')}
              className={`rounded-[5px] py-1 font-medium cursor-pointer transition-colors ${
                scope === 'director'
                  ? 'bg-[var(--bg-canvas)] text-[var(--ink-primary)] shadow-[var(--shadow-ground)]'
                  : 'text-[var(--ink-muted)] hover:text-[var(--ink-primary)]'
              }`}
            >
              Giám đốc
            </button>
            <button
              type="button"
              data-testid="scope-manager-btn"
              onClick={() => setScope('manager')}
              className={`rounded-[5px] py-1 font-medium cursor-pointer transition-colors ${
                scope === 'manager'
                  ? 'bg-[var(--bg-canvas)] text-[var(--ink-primary)] shadow-[var(--shadow-ground)]'
                  : 'text-[var(--ink-muted)] hover:text-[var(--ink-primary)]'
              }`}
            >
              Quản lý CN
            </button>
          </div>
          <div className="flex items-center justify-between px-1 text-[11px] text-[var(--ink-muted)]">
            <span className="font-mono">{ROLE_PROFILES[roleKey]?.account}</span>
            <Link to="/" className="hover:text-[var(--ink-primary)]">
              Đổi cổng
            </Link>
          </div>
        </div>
      </aside>

      {/* Single 100vh Main Workspace */}
      <div className="flex min-w-0 flex-1 flex-col overflow-hidden">
        <header className="flex h-14 shrink-0 items-center justify-between border-b border-[var(--line-hairline)] bg-[var(--bg-canvas)] px-6">
          <div className="flex items-center gap-2 text-[13px] text-[var(--ink-muted)]">
            <span>{scope === 'manager' ? (activeBranch?.TenCN || activeBranchId) : 'Toàn chuỗi 12 chi nhánh'}</span>
            <span>/</span>
            <span className="font-semibold text-[var(--ink-primary)]">
              {currentItem?.label || 'Quản trị hệ thống'}
            </span>
          </div>
          <div className="text-xs text-[var(--ink-muted)]">
            {scope === 'manager' ? 'Quản lý chi nhánh · nv0218' : 'Ban Giám đốc · gd0001'}
          </div>
        </header>

        <main className="flex-1 overflow-y-auto p-6 pb-16">
          {isAllowed ? (
            <Outlet context={{ portal: 'admin', scope }} />
          ) : (
            <AccessDeniedView
              title={currentItem?.label || 'chức năng này'}
              requiredRoles={currentItem?.requiredRoles || ['Role_GiamDoc']}
              pingEndpoint={currentItem?.pingEndpoint || '/reports/revenue/ping'}
            />
          )}
        </main>
      </div>
    </div>
  );
}
