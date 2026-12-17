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
    className={`relative inline-flex h-[20px] w-[36px] shrink-0 items-center rounded-[4px] border transition-colors cursor-pointer disabled:opacity-40 disabled:cursor-not-allowed ${
      checked
        ? 'bg-[#B5FF39] border-[#B5FF39]'
        : 'bg-[#0B0D0C] border-[#404B39] hover:border-[#9AA88E]'
    }`}
  >
    <span
      className={`inline-block h-[14px] w-[14px] rounded-[2px] transition-transform ${
        checked ? 'translate-x-[18px] bg-[#0B0D0C]' : 'translate-x-[2px] bg-[#B7C1B1]'
      }`}
    />
  </button>
);
