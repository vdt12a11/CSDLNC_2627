import { AlertTriangle, CheckCircle2, Info, X } from 'lucide-react';
import { useDemoControl } from '../context/DemoControlContext';

export default function ToastStack() {
  const { toasts, dismissToast } = useDemoControl();
  if (toasts.length === 0) return null;

  return (
    <div
      aria-live="polite"
      className="fixed right-4 bottom-16 z-50 flex w-96 max-w-[calc(100vw-2rem)] flex-col gap-2 pointer-events-none"
    >
      {toasts.map((t) => {
        const tone =
          t.type === 'success'
            ? {
                border: 'border-[var(--signal-ok-border)]',
                bg: 'bg-[var(--bg-canvas)]',
                icon: <CheckCircle2 className="h-4 w-4 text-[var(--signal-ok)] shrink-0" />,
              }
            : t.type === 'error'
              ? {
                  border: 'border-[var(--signal-danger-border)]',
                  bg: 'bg-[var(--bg-canvas)]',
                  icon: <AlertTriangle className="h-4 w-4 text-[var(--signal-danger)] shrink-0" />,
                }
              : {
                  border: 'border-[var(--line-hairline)]',
                  bg: 'bg-[var(--bg-canvas)]',
                  icon: <Info className="h-4 w-4 text-[var(--ink-secondary)] shrink-0" />,
                };

        return (
          <div
            key={t.id}
            className={`t-toast-in pointer-events-auto flex items-start gap-2.5 rounded-[var(--radius-md)] border ${tone.border} ${tone.bg} px-3.5 py-2.5 shadow-[var(--shadow-popover)]`}
          >
            <div className="mt-0.5">{tone.icon}</div>
            <div className="min-w-0 flex-1">
              <div className="text-[13px] font-semibold text-[var(--ink-primary)]">{t.title}</div>
              {t.detail && (
                <div className="mt-0.5 text-xs text-[var(--ink-secondary)] leading-snug">{t.detail}</div>
              )}
            </div>
            <button
              type="button"
              onClick={() => dismissToast(t.id)}
              className="rounded p-0.5 text-[var(--ink-muted)] hover:bg-[var(--bg-subtle)] hover:text-[var(--ink-primary)] cursor-pointer"
              aria-label="Đóng thông báo"
            >
              <X className="h-3.5 w-3.5" />
            </button>
          </div>
        );
      })}
    </div>
  );
}
