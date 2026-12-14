import React from 'react';

/** Exact 4-bar TokenMini vector mark derived from `logo icon.svg`. */
export const TokenMiniMark: React.FC<{
  size?: number;
  barColor?: string;
  accentColor?: string;
  className?: string;
}> = ({ size = 20, barColor = '#F1F1E9', accentColor = '#B5FF39', className }) => (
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

/** Static geometric Prism core ring accent (no continuous 3D rendering). */
export const PrismCoreRingAccent: React.FC<{ className?: string }> = ({ className }) => (
  <svg
    viewBox="0 0 180 120"
    fill="none"
    className={className}
    aria-hidden="true"
  >
    <defs>
      <linearGradient id="prismBeam" x1="0" y1="60" x2="180" y2="60" gradientUnits="userSpaceOnUse">
        <stop offset="0%" stopColor="#B5FF39" stopOpacity="0" />
        <stop offset="50%" stopColor="#B5FF39" stopOpacity="0.48" />
        <stop offset="100%" stopColor="#B5FF39" stopOpacity="0.06" />
      </linearGradient>
    </defs>
    <rect x="0" y="57" width="180" height="6" fill="url(#prismBeam)" />
    <circle cx="116" cy="60" r="46" stroke="#404B39" strokeWidth="1" />
    <circle cx="116" cy="60" r="35" stroke="#B5FF39" strokeOpacity="0.32" strokeWidth="1.2" strokeDasharray="4 4" />
    <circle cx="116" cy="60" r="22" stroke="#F1F1E9" strokeOpacity="0.22" strokeWidth="1" />
    <circle cx="116" cy="60" r="6" fill="#B5FF39" fillOpacity="0.75" />
    <line x1="70" y1="60" x2="162" y2="60" stroke="#B5FF39" strokeOpacity="0.45" strokeWidth="1" />
    <line x1="116" y1="14" x2="116" y2="106" stroke="#404B39" strokeOpacity="0.7" strokeWidth="1" />
  </svg>
);
