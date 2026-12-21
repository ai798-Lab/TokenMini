import React from 'react';
import type { ThemeId } from '../lib/themes';

/** Theme-aware TokenMini vector mark (defaults to 4-bar logo, adapts for Klein / GameBoy / Walkman / PopArt). */
export const TokenMiniMark: React.FC<{
  size?: number;
  barColor?: string;
  accentColor?: string;
  theme?: ThemeId;
  className?: string;
}> = ({
  size = 20,
  barColor = 'var(--tm-text)',
  accentColor = 'var(--tm-accent)',
  theme,
  className,
}) => {
  if (theme === 'klein') {
    return (
      <svg width={size} height={size} viewBox="0 0 28 28" fill="none" className={className} aria-hidden="true">
        <rect x="1.5" y="1.5" width="25" height="25" rx="7" fill="url(#kleinTile)" stroke="#B2CEFF" strokeOpacity="0.45" strokeWidth="1.2" />
        <path
          d="M7.5 14c0-2.6 2-4.4 4.2-4.4 2.5 0 4.3 4.4 6.8 4.4 1.6 0 2.8-1.2 2.8-2.8S20.1 8.4 18.5 8.4c-2.5 0-4.3 4.4-6.8 4.4-1.4 0-2.5 1.1-2.5 2.5s1.1 2.5 2.5 2.5c2.5 0 4.3-4.4 6.8-4.4 1.6 0 2.8 1.2 2.8 2.8s-1.2 2.8-2.8 2.8c-2.5 0-4.3-4.4-6.8-4.4-2.2 0-4.2-1.8-4.2-4.6z"
          stroke="#F8FAFF"
          strokeWidth="1.9"
          strokeLinecap="round"
        />
        <defs>
          <linearGradient id="kleinTile" x1="2" y1="2" x2="26" y2="26" gradientUnits="userSpaceOnUse">
            <stop offset="0%" stopColor="#002FA7" />
            <stop offset="100%" stopColor="#1C54FF" />
          </linearGradient>
        </defs>
      </svg>
    );
  }

  if (theme === 'gameboy') {
    return (
      <svg width={size} height={size} viewBox="0 0 24 24" fill="none" className={className} aria-hidden="true">
        <rect x="2" y="2" width="20" height="20" stroke="#0F380F" strokeWidth="2" fill="#D7E894" />
        <rect x="5" y="5" width="14" height="8" fill="#0F380F" />
        <rect x="7" y="7" width="3" height="4" fill="#9BBC0F" />
        <rect x="11" y="8" width="2" height="3" fill="#9BBC0F" />
        <rect x="14" y="6" width="3" height="5" fill="#9BBC0F" />
        <rect x="6" y="15" width="4" height="2" fill="#0F380F" />
        <rect x="7" y="14" width="2" height="4" fill="#0F380F" />
        <rect x="14" y="16" width="2" height="2" fill="#0F380F" />
        <rect x="17" y="15" width="2" height="2" fill="#0F380F" />
      </svg>
    );
  }

  if (theme === 'walkman') {
    return (
      <svg width={size} height={size} viewBox="0 0 24 24" fill="none" className={className} aria-hidden="true">
        <rect x="2" y="4" width="20" height="16" rx="3" stroke="#E6ECF5" strokeWidth="1.6" fill="rgba(255,107,26,0.14)" />
        <circle cx="8.5" cy="12" r="2.6" stroke="#FF6B1A" strokeWidth="1.6" />
        <circle cx="15.5" cy="12" r="2.6" stroke="#FF6B1A" strokeWidth="1.6" />
        <line x1="8.5" y1="9.4" x2="15.5" y2="9.4" stroke="#E6ECF5" strokeOpacity="0.6" strokeWidth="1.2" />
      </svg>
    );
  }

  if (theme === 'popart') {
    return (
      <svg width={size} height={size} viewBox="0 0 24 24" fill="none" className={className} aria-hidden="true">
        <rect x="2" y="2" width="20" height="20" rx="5" fill="#FF2D78" stroke="#16141C" strokeWidth="2" />
        <path d="M7 16V8h3v8H7zm4.5 0v-6h3v6h-3zm4.5 0v-3.5h2.5V16H16z" fill="#FFD600" />
      </svg>
    );
  }

  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 242 200"
      fill="none"
      className={className}
      aria-hidden="true"
    >
      <path
        fill={barColor}
        d="M3.0486,39.6135L80.4886,3.5026A5.28,5.28 0 0 1 88,8.2879L88,156.6363A5.28,5.28 0 0 1 84.9514,161.4216L7.5114,197.5324A5.28,5.28 0 0 1 0,192.7471L0,44.3988A5.28,5.28 0 0 1 3.0486,39.6135Z"
      />
      <path
        fill={accentColor}
        d="M105.8361,55.8581L152.4761,34.1095A3.18,3.18 0 0 1 157,36.9916L157,157.9741A3.18,3.18 0 0 1 155.1639,160.8562L108.5239,182.6048A3.18,3.18 0 0 1 104,179.7227L104,58.7402A3.18,3.18 0 0 1 105.8361,55.8581Z"
      />
      <path
        fill={barColor}
        d="M174.1086,110.4049L202.2686,97.2737A1.92,1.92 0 0 1 205,99.0138L205,158.7768A1.92,1.92 0 0 1 203.8914,160.5169L175.7314,173.6482A1.92,1.92 0 0 1 173,171.908L173,112.145A1.92,1.92 0 0 1 174.1086,110.4049Z"
      />
      <path
        fill={barColor}
        d="M221.7275,143.4532L240.2075,134.8359A1.26,1.26 0 0 1 242,135.9778L242,159.1973A1.26,1.26 0 0 1 241.2725,160.3392L222.7925,168.9566A1.26,1.26 0 0 1 221,167.8147L221,144.5952A1.26,1.26 0 0 1 221.7275,143.4532Z"
      />
    </svg>
  );
};

/** Static geometric core ring accent adapted via theme CSS variables. */
export const PrismCoreRingAccent: React.FC<{ className?: string }> = ({ className }) => (
  <svg
    viewBox="0 0 180 120"
    fill="none"
    className={className}
    aria-hidden="true"
  >
    <defs>
      <linearGradient id="prismBeam" x1="0" y1="60" x2="180" y2="60" gradientUnits="userSpaceOnUse">
        <stop offset="0%" stopColor="var(--tm-accent)" stopOpacity="0" />
        <stop offset="50%" stopColor="var(--tm-accent)" stopOpacity="0.48" />
        <stop offset="100%" stopColor="var(--tm-accent)" stopOpacity="0.06" />
      </linearGradient>
    </defs>
    <rect x="0" y="57" width="180" height="6" fill="url(#prismBeam)" />
    <circle cx="116" cy="60" r="46" stroke="var(--tm-line)" strokeWidth="1" />
    <circle cx="116" cy="60" r="35" stroke="var(--tm-accent)" strokeOpacity="0.32" strokeWidth="1.2" strokeDasharray="4 4" />
    <circle cx="116" cy="60" r="22" stroke="var(--tm-text)" strokeOpacity="0.22" strokeWidth="1" />
    <circle cx="116" cy="60" r="6" fill="var(--tm-accent)" fillOpacity="0.75" />
    <line x1="70" y1="60" x2="162" y2="60" stroke="var(--tm-accent)" strokeOpacity="0.45" strokeWidth="1" />
    <line x1="116" y1="14" x2="116" y2="106" stroke="var(--tm-line)" strokeOpacity="0.7" strokeWidth="1" />
  </svg>
);
