import React from 'react';

interface PrismSwitchProps {
  checked: boolean;
  onChange: (next: boolean) => void;
  disabled?: boolean;
  ariaLabel?: string;
}

export const PrismSwitch: React.FC<PrismSwitchProps> = ({
  checked,
  onChange,
  disabled = false,
  ariaLabel,
}) => (
  <button
    type="button"
    role="switch"
    aria-checked={checked}
    aria-label={ariaLabel}
    disabled={disabled}
    onClick={() => onChange(!checked)}
    className={`relative inline-flex h-[20px] w-[36px] shrink-0 items-center rounded-[var(--tm-radius-ctrl)] border transition-colors cursor-pointer disabled:opacity-40 disabled:cursor-not-allowed ${
      checked
        ? 'bg-tm-accent border-tm-accent'
        : 'bg-tm-bg border-tm-line hover:border-tm-muted'
    }`}
  >
    <span
      className={`inline-block h-[14px] w-[14px] rounded-[2px] transition-transform ${
        checked ? 'translate-x-[18px] bg-tm-on-accent' : 'translate-x-[2px] bg-tm-secondary'
      }`}
    />
  </button>
);
