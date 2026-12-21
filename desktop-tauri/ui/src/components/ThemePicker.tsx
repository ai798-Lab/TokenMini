import React, { useEffect, useRef, useState } from 'react';
import { Check, SlidersHorizontal } from 'lucide-react';
import { THEME_LIST, type ThemeId } from '../lib/themes';

interface ThemePickerProps {
  theme: ThemeId;
  onChange: (next: ThemeId) => void;
  compact?: boolean;
  align?: 'left' | 'right';
}

export const ThemePicker: React.FC<ThemePickerProps> = ({
  theme,
  onChange,
  compact = false,
  align = 'right',
}) => {
  const [open, setOpen] = useState(false);
  const rootRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (!open) return;
    const onPointerDown = (e: MouseEvent) => {
      if (rootRef.current && !rootRef.current.contains(e.target as Node)) {
        setOpen(false);
      }
    };
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') setOpen(false);
    };
    window.addEventListener('mousedown', onPointerDown);
    window.addEventListener('keydown', onKeyDown);
    return () => {
      window.removeEventListener('mousedown', onPointerDown);
      window.removeEventListener('keydown', onKeyDown);
    };
  }, [open]);

  return (
    <div ref={rootRef} className="relative">
      <button
        type="button"
        onClick={() => setOpen((v) => !v)}
        aria-haspopup="menu"
        aria-expanded={open}
        title="切换外观主题"
        className={
          compact
            ? 'tm-pop-header-btn h-6 px-2 text-[10px] font-semibold inline-flex items-center gap-1 cursor-pointer transition-colors'
            : 'prism-btn h-[30px] px-2.5'
        }
      >
        <SlidersHorizontal className={compact ? 'w-3 h-3' : 'w-3.5 h-3.5'} />
        <span>外观</span>
      </button>

      {open && (
        <div
          role="menu"
          aria-label="选择外观主题"
          className={`absolute top-full mt-1.5 z-50 w-[236px] tm-theme-menu p-1.5 shadow-2xl ${
            align === 'right' ? 'right-0' : 'left-0'
          }`}
        >
          <div className="px-2 py-1 text-[10px] font-semibold text-tm-muted tracking-wide">
            外观主题（8 套）
          </div>
          <div className="space-y-0.5 max-h-[340px] overflow-y-auto">
            {THEME_LIST.map((item) => {
              const selected = item.id === theme;
              return (
                <button
                  key={item.id}
                  type="button"
                  role="menuitemradio"
                  aria-checked={selected}
                  onClick={() => {
                    onChange(item.id);
                    setOpen(false);
                  }}
                  className={`w-full flex items-center gap-2.5 px-2 py-1.5 text-left transition-colors cursor-pointer tm-theme-menu-item ${
                    selected ? 'tm-theme-menu-item-active' : ''
                  }`}
                >
                  <span
                    className="relative h-6 w-6 shrink-0 rounded-[5px] border overflow-hidden flex items-center justify-center"
                    style={{
                      backgroundColor: item.swatchBg,
                      borderColor: item.swatchAccent,
                    }}
                    aria-hidden="true"
                  >
                    <span
                      className="h-2.5 w-2.5 rounded-full"
                      style={{ backgroundColor: item.swatchAccent }}
                    />
                  </span>
                  <div className="min-w-0 flex-1">
                    <div className="text-[11px] font-semibold text-tm-text truncate">
                      {item.name}
                    </div>
                    <div className="text-[10px] text-tm-muted truncate">{item.subtitle}</div>
                  </div>
                  {selected && <Check className="w-3.5 h-3.5 shrink-0 text-tm-accent" />}
                </button>
              );
            })}
          </div>
        </div>
      )}
    </div>
  );
};
