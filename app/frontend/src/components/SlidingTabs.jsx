import { useEffect, useLayoutEffect, useRef, useState } from 'react';

/**
 * transitions.dev — 16-tabs-sliding
 * Đế trượt (active pill) đo đúng vị trí & độ rộng nút đang chọn;
 * lần render đầu tiên và lúc resize tắt transition để không trượt từ X=0.
 */
export default function SlidingTabs({ tabs, activeId, onChange, className = '', testIdPrefix = 'tab' }) {
  const containerRef = useRef(null);
  const btnRefs = useRef({});
  const mountedRef = useRef(false);
  const [pill, setPill] = useState({ left: 0, width: 0, ready: false, animate: false });

  const measure = (animate) => {
    const container = containerRef.current;
    const activeBtn = btnRefs.current[activeId];
    if (!container || !activeBtn) return;

    const cRect = container.getBoundingClientRect();
    const bRect = activeBtn.getBoundingClientRect();
    setPill({
      left: bRect.left - cRect.left,
      width: bRect.width,
      ready: true,
      animate,
    });
  };

  useLayoutEffect(() => {
    measure(mountedRef.current);
    mountedRef.current = true;
  }, [activeId, tabs.length]); // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => {
    const onResize = () => measure(false);
    window.addEventListener('resize', onResize);
    return () => window.removeEventListener('resize', onResize);
  }, [activeId]); // eslint-disable-line react-hooks/exhaustive-deps

  return (
    <div ref={containerRef} role="tablist" className={`t-tabs ${className}`}>
      {pill.ready && (
        <span
          aria-hidden="true"
          className={`t-tab-pill ${pill.animate ? '' : 'no-transition'}`}
          style={{
            transform: `translateX(${pill.left}px)`,
            width: `${pill.width}px`,
          }}
        />
      )}
      {tabs.map((tab) => {
        const isActive = tab.id === activeId;
        return (
          <button
            key={tab.id}
            ref={(el) => {
              btnRefs.current[tab.id] = el;
            }}
            type="button"
            role="tab"
            aria-selected={isActive}
            data-testid={`${testIdPrefix}-${tab.id}`}
            onClick={() => onChange(tab.id)}
            className={`relative z-10 inline-flex items-center gap-1.5 rounded-[var(--radius-sm)] px-3 py-1.5 text-xs font-medium whitespace-nowrap transition-colors duration-150 cursor-pointer ${
              isActive
                ? 'text-[var(--ink-primary)]'
                : 'text-[var(--ink-secondary)] hover:text-[var(--ink-primary)]'
            }`}
          >
            <span>{tab.label}</span>
            {tab.count !== undefined && (
              <span
                className={`rounded px-1.5 py-0.2 font-mono text-[10px] tabular-nums ${
                  isActive
                    ? 'bg-[var(--bg-subtle)] text-[var(--ink-primary)]'
                    : 'text-[var(--ink-muted)]'
                }`}
              >
                {tab.count}
              </span>
            )}
          </button>
        );
      })}
    </div>
  );
}
