import {
  Activity,
  ArrowLeft,
  BarChart3,
  Building2,
  Calendar,
  CreditCard,
  Lock,
  Package,
  PanelLeft,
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

function BrandMark({ collapsed = false }) {
  return (
    <Link
      to="/"
      className="flex items-center gap-2 text-[var(--ink-primary)] hover:opacity-80 transition-opacity"
      title="Quay lại trang chọn cổng FitLife Hub"
    >
      <div className="flex h-6 w-6 shrink-0 items-center justify-center rounded-full bg-[var(--ink-primary)] text-[12px] font-bold text-white">
        F
      </div>
      {!collapsed && <span className="text-[15px] font-bold tracking-tight">fitlife</span>}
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
    <div className="t-panel-reveal mx-auto max-w-xl py-12">
      <div
        ref={boxRef}
        data-testid="access-denied-panel"
        className={`t-error-shake ${shaking ? 'is-shaking' : ''} rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] shadow-[var(--shadow-ground)]`}
      >
        <div className="p-6">
          <div className="flex items-start gap-4">
            <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-[var(--radius-md)] bg-[var(--signal-danger-soft)] text-[var(--signal-danger)]">
              <ShieldAlert className="h-5 w-5" />
            </div>
            <div className="min-w-0 flex-1">
              <span className="inline-flex items-center rounded-full bg-[var(--signal-danger-soft)] px-2.5 py-0.5 text-[11px] font-medium text-[var(--signal-danger-ink)]">
                Quyền truy cập bị giới hạn
              </span>
              <h2
                className="mt-2.5 text-lg font-bold text-[var(--ink-primary)]"
                style={{ textWrap: 'balance' }}
              >
                Tài khoản {currentRole.label} không có quyền truy cập {title}
              </h2>
              <p className="mt-1.5 text-[13px] leading-relaxed text-[var(--ink-secondary)]">
                Phiên hiện tại thuộc vai trò <strong className="font-semibold text-[var(--ink-primary)]">{currentRole.label}</strong> ({currentRole.account}). Mục này chỉ cấp phép cho{' '}
                <strong className="font-semibold text-[var(--ink-primary)]">{requiredLabels}</strong>.
              </p>

              <div className="mt-4">
                <button
                  type="button"
                  data-testid="verify-backend-403-btn"
                  onClick={verifyBackend403}
                  disabled={probing}
                  className="t-btn inline-flex items-center gap-2 rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-3.5 py-2 text-xs font-medium text-[var(--ink-primary)] hover:bg-[var(--surface-sunken)] disabled:opacity-60 cursor-pointer"
                >
                  <span>{probing ? 'Đang kiểm tra máy chủ...' : 'Kiểm tra phản hồi phân quyền'}</span>
                </button>
              </div>
            </div>
          </div>
        </div>

        {probe && (
          <div
            data-testid="backend-403-response"
            className="border-t border-[var(--line-hairline)] bg-[var(--surface-raised)] px-6 py-4 text-xs"
          >
            <div className="flex items-center justify-between">
              <span className="font-medium text-[var(--ink-primary)]">Kết quả kiểm tra từ máy chủ</span>
              <span className="rounded-full bg-[var(--signal-danger-soft)] px-2.5 py-0.5 font-mono text-[11px] font-semibold text-[var(--signal-danger-ink)]">
                HTTP {probe.httpStatus}
              </span>
            </div>
            <p className="mt-1.5 text-[var(--ink-secondary)]">
              Máy chủ đã từ chối yêu cầu từ vai trò <strong className="text-[var(--ink-primary)]">{currentRole.label}</strong> ({currentRole.account}) — yêu cầu quyền <strong className="text-[var(--ink-primary)]">{requiredLabels}</strong>.
            </p>
          </div>
        )}
      </div>
    </div>
  );
}

/* ============================================================================
   1. PORTAL /user — FitLife Member App (Umami Floating White Topbar on #F8F9FA)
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
    <div className="flex min-h-screen flex-col bg-[var(--surface-raised)]">
      <div className="mx-auto w-full max-w-[1320px] px-3 pt-3 sm:px-6">
        <header className="flex min-h-14 flex-wrap items-center justify-between gap-2.5 rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-3.5 py-2 shadow-[var(--shadow-ground)] sm:h-14 sm:flex-nowrap sm:gap-4 sm:px-4 sm:py-0">
          <div className="flex min-w-0 flex-wrap items-center gap-2.5 sm:flex-nowrap sm:gap-4">
            <BrandMark />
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

          <div className="flex w-full items-center justify-between gap-2 sm:w-auto sm:justify-end sm:gap-2.5">
            {memberBanner && (
              <div
                data-testid="user-balance-pill"
                className="hidden items-center gap-2 rounded-full bg-[var(--signal-ok-soft)] px-3 py-1 text-xs md:inline-flex"
              >
                <span className="h-1.5 w-1.5 rounded-full bg-[var(--signal-ok)]" />
                <span className="font-medium text-[var(--ink-primary)]">{memberBanner.hoTen}</span>
                <span className="font-semibold tabular-nums text-[var(--signal-ok-ink)]">
                  {memberBanner.soBuoiPTConLai} buổi PT
                </span>
              </div>
            )}

            <select
              aria-label="Chọn chi nhánh tập"
              value={activeBranchId}
              onChange={(e) => setActiveBranchId(e.target.value)}
              className="min-w-0 flex-1 truncate rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-2.5 py-1.5 text-xs font-medium text-[var(--ink-primary)] hover:border-[var(--line-strong)] cursor-pointer sm:flex-none"
            >
              {branches.map((b) => (
                <option key={b.MaCN} value={b.MaCN}>
                  {b.MaCN} — {b.TenCN}
                </option>
              ))}
            </select>

            <Link
              to="/"
              className="t-btn inline-flex shrink-0 items-center gap-1 rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-2.5 py-1.5 text-xs text-[var(--ink-secondary)] hover:bg-[var(--surface-sunken)] hover:text-[var(--ink-primary)]"
            >
              <ArrowLeft className="h-3.5 w-3.5" />
              <span>Cổng khác</span>
            </Link>
          </div>
        </header>
      </div>

      <main className="mx-auto w-full max-w-[1320px] flex-1 px-4 py-6 pb-16 sm:px-6">
        <Outlet context={{ portal: 'user' }} />
      </main>
    </div>
  );
}

/* ============================================================================
   2. PORTAL /staff — Authentic Umami Floating White SideNav (240px <-> 60px)
   ============================================================================ */
export function StaffPortalLayout() {
  const { roleKey, setRoleKey, activeBranchId, setActiveBranchId, branches } = useDemoControl();
  const [shift, setShift] = useState('reception');
  const [collapsed, setCollapsed] = useState(false);
  const location = useLocation();
  const navigate = useNavigate();

  useEffect(() => {
    setRoleKey(shift === 'trainer' ? 'Role_HLV' : 'Role_LeTan');
  }, [shift, setRoleKey]);

  const navGroups = shift === 'trainer' ? STAFF_TRAINER_NAV : STAFF_RECEPTION_NAV;

  function handleShiftChange(nextShift) {
    setShift(nextShift);
    if (nextShift === 'trainer' && !['/staff/pt', '/staff/commission'].includes(location.pathname)) {
      navigate('/staff/pt');
    } else if (nextShift === 'reception' && location.pathname === '/staff/commission') {
      navigate('/staff/pt');
    }
  }

  return (
    <div className="flex h-screen overflow-hidden bg-[var(--surface-raised)]">
      {/* Authentic Umami SideNav: Floating white rounded panel (m-2, border, rounded-[10px]) */}
      <aside
        style={{ width: collapsed ? '60px' : '240px', transition: 'width 200ms ease-in-out' }}
        className="m-2 flex shrink-0 flex-col overflow-hidden rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] p-2 shadow-[var(--shadow-ground)]"
      >
        <div className={`flex h-10 shrink-0 items-center px-2 ${collapsed ? 'justify-center' : 'justify-between'}`}>
          {!collapsed && <BrandMark />}
          <button
            type="button"
            onClick={() => setCollapsed((c) => !c)}
            className="rounded-[var(--radius-sm)] p-1.5 text-[var(--ink-muted)] hover:bg-[var(--surface-sunken)] hover:text-[var(--ink-primary)] cursor-pointer"
            title={collapsed ? 'Mở rộng menu' : 'Thu gọn menu'}
            aria-label="Thu gọn hoặc mở rộng thanh điều hướng"
          >
            <PanelLeft className="h-4 w-4" />
          </button>
        </div>

        {!collapsed && (
          <div className="my-2 px-1">
            <select
              data-testid="staff-branch-select"
              aria-label="Chọn chi nhánh đang trực"
              value={activeBranchId}
              onChange={(e) => setActiveBranchId(e.target.value)}
              className="w-full rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-raised)] px-2.5 py-1.5 text-xs font-medium text-[var(--ink-primary)] hover:border-[var(--line-strong)] cursor-pointer"
            >
              {branches.map((b) => (
                <option key={b.MaCN} value={b.MaCN}>
                  {b.MaCN} — {b.TenCN}
                </option>
              ))}
            </select>
          </div>
        )}

        <nav aria-label="Điều hướng nhân viên" className="mt-1 flex-1 space-y-4 overflow-y-auto px-0.5">
          {navGroups.map((group) => (
            <div key={group.section}>
              {!collapsed && (
                <div className="mb-1 px-2.5 text-[11px] font-medium text-[var(--ink-muted)]">
                  {group.section}
                </div>
              )}
              <div className="space-y-1">
                {group.items.map((item) => {
                  const Icon = NAV_ICONS[item.id] || Activity;
                  return (
                    <NavLink
                      key={item.path}
                      to={item.path}
                      data-testid={`staff-nav-${item.id}`}
                      title={collapsed ? item.label : undefined}
                      className={({ isActive }) =>
                        `flex min-h-[36px] items-center gap-2.5 rounded-[var(--radius-md)] px-2.5 text-[13px] transition-colors duration-150 ${
                          collapsed ? 'justify-center px-0' : ''
                        } ${
                          isActive
                            ? 'bg-[var(--surface-sunken)] font-bold text-[var(--ink-primary)]'
                            : 'text-[var(--ink-secondary)] hover:bg-[var(--surface-sunken)] hover:text-[var(--ink-primary)]'
                        }`
                      }
                    >
                      <Icon className="h-4 w-4 shrink-0" />
                      {!collapsed && <span className="truncate">{item.label}</span>}
                    </NavLink>
                  );
                })}
              </div>
            </div>
          ))}
        </nav>

        {/* Bottom shift toggle */}
        {!collapsed ? (
          <div className="mt-2 shrink-0 space-y-2 border-t border-[var(--line-hairline)] pt-2.5 px-1">
            <div className="grid grid-cols-2 gap-1 rounded-[var(--radius-md)] bg-[var(--surface-sunken)] p-0.5 text-[11px]">
              <button
                type="button"
                data-testid="shift-reception-btn"
                onClick={() => handleShiftChange('reception')}
                className={`rounded-[5px] py-1 font-medium cursor-pointer transition-colors ${
                  shift === 'reception'
                    ? 'bg-[var(--surface-base)] text-[var(--ink-primary)] shadow-[var(--shadow-ground)]'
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
                    ? 'bg-[var(--surface-base)] text-[var(--ink-primary)] shadow-[var(--shadow-ground)]'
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
        ) : (
          <div className="mt-2 flex shrink-0 justify-center border-t border-[var(--line-hairline)] pt-2">
            <Link to="/" className="rounded p-1.5 text-[var(--ink-muted)] hover:bg-[var(--surface-sunken)]" title="Đổi cổng">
              <Building2 className="h-4 w-4" />
            </Link>
          </div>
        )}
      </aside>

      {/* Main Umami Canvas (#F8F9FA) — NO heavy boxed top header */}
      <main className="flex-1 overflow-y-auto px-6 py-5 pb-16 lg:px-8">
        <div className="mx-auto max-w-[1280px]">
          <Outlet context={{ portal: 'staff', shift }} />
        </div>
      </main>
    </div>
  );
}

/* ============================================================================
   3. PORTAL /admin — Authentic Umami Floating White SideNav (240px <-> 60px)
   ============================================================================ */
export function AdminPortalLayout() {
  const { roleKey, setRoleKey, activeBranchId, setActiveBranchId, branches } = useDemoControl();
  const [scope, setScope] = useState('director');
  const [collapsed, setCollapsed] = useState(false);
  const location = useLocation();

  useEffect(() => {
    setRoleKey(scope === 'manager' ? 'Role_QuanLyCN' : 'Role_GiamDoc');
  }, [scope, setRoleKey]);

  const allItems = ADMIN_PORTAL_NAV.flatMap((g) => g.items);
  const currentItem = allItems.find((item) => location.pathname.startsWith(item.path));
  const effectiveRoleKey = scope === 'manager' ? 'Role_QuanLyCN' : 'Role_GiamDoc';
  const isAllowed = !currentItem?.requiredRoles || currentItem.requiredRoles.includes(effectiveRoleKey);

  return (
    <div className="flex h-screen overflow-hidden bg-[var(--surface-raised)]">
      {/* Authentic Umami SideNav */}
      <aside
        style={{ width: collapsed ? '60px' : '240px', transition: 'width 200ms ease-in-out' }}
        className="m-2 flex shrink-0 flex-col overflow-hidden rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] p-2 shadow-[var(--shadow-ground)]"
      >
        <div className={`flex h-10 shrink-0 items-center px-2 ${collapsed ? 'justify-center' : 'justify-between'}`}>
          {!collapsed && <BrandMark />}
          <button
            type="button"
            onClick={() => setCollapsed((c) => !c)}
            className="rounded-[var(--radius-sm)] p-1.5 text-[var(--ink-muted)] hover:bg-[var(--surface-sunken)] hover:text-[var(--ink-primary)] cursor-pointer"
            title={collapsed ? 'Mở rộng menu' : 'Thu gọn menu'}
            aria-label="Thu gọn hoặc mở rộng thanh điều hướng"
          >
            <PanelLeft className="h-4 w-4" />
          </button>
        </div>

        {!collapsed && (
          <div className="my-2 px-1">
            <select
              data-testid="admin-branch-select"
              aria-label="Chọn chi nhánh đang xem"
              value={activeBranchId}
              onChange={(e) => setActiveBranchId(e.target.value)}
              className="w-full rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--surface-raised)] px-2.5 py-1.5 text-xs font-medium text-[var(--ink-primary)] hover:border-[var(--line-strong)] cursor-pointer"
            >
              {branches.map((b) => (
                <option key={b.MaCN} value={b.MaCN}>
                  {b.MaCN} — {b.TenCN}
                </option>
              ))}
            </select>
          </div>
        )}

        <nav aria-label="Điều hướng quản trị" className="mt-1 flex-1 space-y-4 overflow-y-auto px-0.5">
          {ADMIN_PORTAL_NAV.map((group) => (
            <div key={group.section}>
              {!collapsed && (
                <div className="mb-1 px-2.5 text-[11px] font-medium text-[var(--ink-muted)]">
                  {group.section}
                </div>
              )}
              <div className="space-y-1">
                {group.items.map((item) => {
                  const Icon = NAV_ICONS[item.id] || Activity;
                  const locked = item.requiredRoles && !item.requiredRoles.includes(effectiveRoleKey);
                  return (
                    <NavLink
                      key={item.path}
                      to={item.path}
                      data-testid={`admin-nav-${item.id}`}
                      title={collapsed ? item.label : undefined}
                      className={({ isActive }) =>
                        `flex min-h-[36px] items-center justify-between gap-2 rounded-[var(--radius-md)] px-2.5 text-[13px] transition-colors duration-150 ${
                          collapsed ? 'justify-center px-0' : ''
                        } ${
                          isActive
                            ? 'bg-[var(--surface-sunken)] font-bold text-[var(--ink-primary)]'
                            : locked
                              ? 'text-[var(--ink-muted)] hover:bg-[var(--surface-sunken)]'
                              : 'text-[var(--ink-secondary)] hover:bg-[var(--surface-sunken)] hover:text-[var(--ink-primary)]'
                        }`
                      }
                    >
                      <span className="flex min-w-0 items-center gap-2.5">
                        <Icon className="h-4 w-4 shrink-0" />
                        {!collapsed && <span className="truncate">{item.label}</span>}
                      </span>
                      {!collapsed && locked && (
                        <Lock data-testid={`admin-lock-${item.id}`} className="h-3 w-3 shrink-0 opacity-70" />
                      )}
                    </NavLink>
                  );
                })}
              </div>
            </div>
          ))}
        </nav>

        {!collapsed ? (
          <div className="mt-2 shrink-0 space-y-2 border-t border-[var(--line-hairline)] pt-2.5 px-1">
            <div className="grid grid-cols-2 gap-1 rounded-[var(--radius-md)] bg-[var(--surface-sunken)] p-0.5 text-[11px]">
              <button
                type="button"
                data-testid="scope-director-btn"
                onClick={() => setScope('director')}
                className={`rounded-[5px] py-1 font-medium cursor-pointer transition-colors ${
                  scope === 'director'
                    ? 'bg-[var(--surface-base)] text-[var(--ink-primary)] shadow-[var(--shadow-ground)]'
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
                    ? 'bg-[var(--surface-base)] text-[var(--ink-primary)] shadow-[var(--shadow-ground)]'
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
        ) : (
          <div className="mt-2 flex shrink-0 justify-center border-t border-[var(--line-hairline)] pt-2">
            <Link to="/" className="rounded p-1.5 text-[var(--ink-muted)] hover:bg-[var(--surface-sunken)]" title="Đổi cổng">
              <Building2 className="h-4 w-4" />
            </Link>
          </div>
        )}
      </aside>

      {/* Main Umami Canvas (#F8F9FA) */}
      <main className="flex-1 overflow-y-auto px-6 py-5 pb-16 lg:px-8">
        <div className="mx-auto max-w-[1280px]">
          {isAllowed ? (
            <Outlet context={{ portal: 'admin', scope }} />
          ) : (
            <AccessDeniedView
              title={currentItem?.label || 'chức năng này'}
              requiredRoles={currentItem?.requiredRoles || ['Role_GiamDoc']}
              pingEndpoint={currentItem?.pingEndpoint || '/reports/revenue/ping'}
            />
          )}
        </div>
      </main>
    </div>
  );
}
