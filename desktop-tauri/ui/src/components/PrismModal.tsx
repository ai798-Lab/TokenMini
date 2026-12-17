import React, { useEffect } from 'react';
import { X } from 'lucide-react';

interface PrismModalProps {
  open: boolean;
  onClose: () => void;
  title: string;
  subtitle?: string;
  widthClass?: string;
  children: React.ReactNode;
}

export const PrismModal: React.FC<PrismModalProps> = ({
  open,
  onClose,
  title,
  subtitle,
  widthClass = 'max-w-[420px]',
  children,
}) => {
  useEffect(() => {
    if (!open) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') onClose();
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [open, onClose]);

  if (!open) return null;

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4"
      onMouseDown={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
      role="dialog"
      aria-modal="true"
      aria-label={title}
    >
      <div
        className={`w-full ${widthClass} rounded-[6px] border border-[#404B39] bg-[#151A16] shadow-2xl overflow-hidden`}
      >
        <div className="prism-divider" />
        <div className="p-5">
          <div className="flex items-start justify-between gap-3 mb-4">
            <div className="min-w-0">
              <h2 className="text-[16px] font-bold text-[#F1F1E9] leading-snug">{title}</h2>
              {subtitle && (
                <p className="text-[11px] text-[#B7C1B1] mt-0.5 leading-normal">{subtitle}</p>
              )}
            </div>
            <button
              type="button"
              onClick={onClose}
              aria-label="关闭"
              className="flex h-7 w-7 shrink-0 items-center justify-center rounded-[4px] border border-transparent text-[#B7C1B1] hover:border-[#404B39] hover:bg-[#1F261E] hover:text-[#F1F1E9] cursor-pointer transition-colors"
            >
              <X className="w-4 h-4" />
            </button>
          </div>
          {children}
        </div>
      </div>
    </div>
  );
};
