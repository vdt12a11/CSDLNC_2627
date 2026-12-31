import { ArrowRight, Building2, Calendar, ExternalLink, Package, QrCode, ShieldCheck, Users } from 'lucide-react';
import { useEffect, useRef, useState } from 'react';
import { Link } from 'react-router-dom';
import { useDemoControl } from '../context/DemoControlContext';

export default function PortalLauncherPage() {
  const { dbMode, apiRequest } = useDemoControl();
  const [overview, setOverview] = useState(null);
  const lastModeRef = useRef('');

  useEffect(() => {
    if (lastModeRef.current === dbMode) return;
    lastModeRef.current = dbMode;
    apiRequest('/meta/overview', { roleKey: 'Role_GiamDoc' }).then((res) => {
      if (res.success && res.data) setOverview(res.data);
    });
  }, [dbMode, apiRequest]);

  const portals = [
    {
      id: 'user',
      path: '/user/pt',
      urlLabel: '/user',
      title: 'FitLife Member',
      badge: 'Hội viên',
      description: 'Ứng dụng dành cho hội viên câu lạc bộ: quét thẻ QR vào cổng, đặt lịch tập 1-1 với HLV và đánh giá buổi tập.',
      icon: QrCode,
      rows: [
        { label: 'Giao diện', value: 'Thanh điều hướng gọn, tối ưu đặt lịch' },
        { label: 'Chức năng chính', value: 'Thẻ Check-in · Đặt lịch PT 1-1' },
        { label: 'Tài khoản phiên', value: 'hv000001 (Hội viên)' },
      ],
    },
    {
      id: 'staff',
      path: '/staff/pt',
      urlLabel: '/staff',
      title: 'Quầy Lễ tân & Studio HLV',
      badge: 'Nhân viên CN',
      description: 'Không gian tác nghiệp hằng ngày tại chi nhánh: tiếp đón check-in, điều phối lịch PT, thu ngân và tra cứu tồn kho.',
      icon: Calendar,
      rows: [
        { label: 'Chi nhánh mặc định', value: 'CN01 — FitLife Quận 1' },
        { label: 'Chế độ ca trực', value: 'Lễ tân (nv0229) ⇄ HLV (nv0001)' },
        {
          label: 'Tổng lịch PT hệ thống',
          value: overview ? `${Number(overview.totalPtSessions).toLocaleString('vi-VN')} buổi` : 'Đang tải...',
        },
      ],
    },
    {
      id: 'admin',
      path: '/admin/inventory',
      urlLabel: '/admin',
      title: 'Quản trị & Ban Giám đốc',
      badge: 'Backoffice',
      description: 'Điều hành chuỗi 12 câu lạc bộ: quản trị kho & sổ thẻ kho Cardex, điều chuyển nhân sự, tính hoa hồng và doanh thu.',
      icon: Package,
      rows: [
        { label: 'Phạm vi quản trị', value: 'Ban Giám đốc (gd0001) ⇄ Quản lý CN' },
        {
          label: 'Tồn kho CN01',
          value: overview
            ? `${overview.totalSkuCn01} mặt hàng (${overview.lowStockCn01} chạm ngưỡng)`
            : 'Đang tải...',
        },
        {
          label: 'Quy mô hội viên',
          value: overview ? `${Number(overview.totalMembers).toLocaleString('vi-VN')} hội viên` : 'Đang tải...',
        },
      ],
    },
  ];

  return (
    <div className="flex min-h-screen flex-col bg-[var(--surface-raised)]">
      {/* Umami Floating Top Bar */}
      <header className="px-4 pt-3">
        <div className="mx-auto flex h-14 max-w-[1200px] items-center justify-between rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-5 shadow-[var(--shadow-ground)]">
          <div className="flex items-center gap-2.5">
            <div className="flex h-7 w-7 items-center justify-center rounded-[6px] bg-[var(--primary)] text-[13px] font-bold text-white">
              F
            </div>
            <span className="text-sm font-bold tracking-tight text-[var(--ink-primary)]">FitLife Hub</span>
          </div>

          <div className="flex items-center gap-4 text-xs text-[var(--ink-secondary)]">
            <span className="inline-flex items-center gap-1.5 rounded-full bg-[var(--signal-ok-soft)] px-2.5 py-1 text-[11px] font-semibold text-[var(--signal-ok-ink)]">
              <span className="h-2 w-2 rounded-full bg-[var(--signal-ok)]" />
              <span>{overview ? `${overview.activeBranches} chi nhánh đang hoạt động` : '12 chi nhánh TP.HCM'}</span>
            </span>
          </div>
        </div>
      </header>

      {/* Main Content */}
      <main className="mx-auto flex w-full max-w-[1200px] flex-1 flex-col justify-center px-6 py-10">
        <div className="t-panel-reveal">
          <div className="max-w-2xl border-b border-[var(--line-hairline)] pb-5">
            <h1 className="text-2xl font-bold tracking-tight text-[var(--ink-primary)] sm:text-[28px]">
              Chọn cổng làm việc FitLife Hub
            </h1>
            <p className="mt-1.5 text-sm text-[var(--ink-secondary)]">
              Mỗi đường dẫn hoạt động như một ứng dụng độc lập theo đúng vai trò sử dụng — bạn có thể mở song song nhiều tab trình duyệt để vận hành đồng thời.
            </p>
          </div>

          {/* 3-Portal Grid */}
          <div className="mt-6 grid grid-cols-1 gap-4 lg:grid-cols-3">
            {portals.map((p) => {
              const Icon = p.icon;
              return (
                <div
                  key={p.id}
                  data-testid={`portal-card-${p.id}`}
                  className="flex flex-col rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] p-6 shadow-[var(--shadow-ground)] transition-colors hover:border-[var(--line-strong)]"
                >
                  <div className="flex items-start justify-between gap-3">
                    <div className="flex items-center gap-3">
                      <div className="flex h-9 w-9 items-center justify-center rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--bg-rail)] text-[var(--ink-primary)]">
                        <Icon className="h-4 w-4" />
                      </div>
                      <div>
                        <h2 className="text-[15px] font-semibold text-[var(--ink-primary)]">{p.title}</h2>
                        <div className="font-mono text-xs text-[var(--ink-muted)]">{p.urlLabel}</div>
                      </div>
                    </div>
                    <span className="rounded bg-[var(--bg-subtle)] px-2 py-0.5 text-[11px] font-medium text-[var(--ink-secondary)]">
                      {p.badge}
                    </span>
                  </div>

                  <p className="mt-3.5 text-[13px] leading-relaxed text-[var(--ink-secondary)]">
                    {p.description}
                  </p>

                  <div className="mt-4 flex-1 divide-y divide-[var(--line-hairline)] border-y border-[var(--line-hairline)] text-xs">
                    {p.rows.map((r) => (
                      <div key={r.label} className="flex items-center justify-between gap-3 py-2">
                        <span className="text-[var(--ink-muted)]">{r.label}</span>
                        <span className="text-right font-medium tabular-nums text-[var(--ink-primary)]">
                          {r.value}
                        </span>
                      </div>
                    ))}
                  </div>

                  <div className="mt-5 flex items-center gap-2">
                    <Link
                      to={p.path}
                      data-testid={`open-portal-${p.id}`}
                      className="t-btn inline-flex flex-1 items-center justify-center gap-1.5 rounded-[var(--radius-md)] bg-[var(--btn-primary-bg)] px-3.5 py-2 text-xs font-medium text-[var(--btn-primary-ink)] hover:bg-[var(--btn-primary-hover)]"
                    >
                      <span>Mở ứng dụng</span>
                      <ArrowRight className="h-3.5 w-3.5" />
                    </Link>
                    <a
                      href={p.path}
                      target="_blank"
                      rel="noreferrer"
                      className="t-btn inline-flex items-center justify-center gap-1 rounded-[var(--radius-md)] border border-[var(--line-hairline)] bg-[var(--bg-canvas)] px-3 py-2 text-xs font-medium text-[var(--ink-secondary)] hover:bg-[var(--bg-subtle)] hover:text-[var(--ink-primary)]"
                      title={`Mở ${p.urlLabel} trong tab mới`}
                    >
                      <span>Tab mới</span>
                      <ExternalLink className="h-3 w-3" />
                    </a>
                  </div>
                </div>
              );
            })}
          </div>

          {/* Separate Umami MetricCards */}
          <div className="mt-5 grid grid-cols-2 gap-3 sm:grid-cols-4">
            <div className="flex items-center gap-3 rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-5 py-4 shadow-[var(--shadow-ground)]">
              <Building2 className="h-4 w-4 text-[var(--primary)]" />
              <div>
                <div className="text-xs font-medium text-[var(--ink-muted)]">Chi nhánh</div>
                <div className="text-lg font-bold tabular-nums text-[var(--ink-primary)]">
                  {overview ? `${overview.activeBranches} cơ sở` : '12 cơ sở'}
                </div>
              </div>
            </div>
            <div className="flex items-center gap-3 rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-5 py-4 shadow-[var(--shadow-ground)]">
              <Users className="h-4 w-4 text-[var(--primary)]" />
              <div>
                <div className="text-xs font-medium text-[var(--ink-muted)]">Hội viên hệ thống</div>
                <div className="text-lg font-bold tabular-nums text-[var(--ink-primary)]">
                  {overview ? Number(overview.totalMembers).toLocaleString('vi-VN') : '80.000'}
                </div>
              </div>
            </div>
            <div className="flex items-center gap-3 rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-5 py-4 shadow-[var(--shadow-ground)]">
              <Calendar className="h-4 w-4 text-[var(--primary)]" />
              <div>
                <div className="text-xs font-medium text-[var(--ink-muted)]">Lịch tập PT</div>
                <div className="text-lg font-bold tabular-nums text-[var(--ink-primary)]">
                  {overview ? Number(overview.totalPtSessions).toLocaleString('vi-VN') : '102.303'}
                </div>
              </div>
            </div>
            <div className="flex items-center gap-3 rounded-[var(--radius-lg)] border border-[var(--line-hairline)] bg-[var(--surface-base)] px-5 py-4 shadow-[var(--shadow-ground)]">
              <ShieldCheck className="h-4 w-4 text-[var(--signal-ok)]" />
              <div>
                <div className="text-xs font-medium text-[var(--ink-muted)]">Phân quyền cổng</div>
                <div className="text-lg font-bold text-[var(--ink-primary)]">5 vai trò</div>
              </div>
            </div>
          </div>
        </div>
      </main>
    </div>
  );
}
