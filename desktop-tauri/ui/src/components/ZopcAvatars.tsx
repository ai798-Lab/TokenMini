import React, { useMemo, useState } from 'react';

export interface ZopcBuiltinAvatarSpec {
  id: string;
  label: string;
  group: string;
  bgHex: string;
  fgHex: string;
  /** Exact 16x16 pixel bitmap matching `Sources/TokenMini/UI/ZopcBuiltinAvatars.swift` */
  grid: readonly string[];
}

export const ZOPC_BUILTIN_AVATARS: readonly ZopcBuiltinAvatarSpec[] = [
  // 组 1 · 拓扑
  {
    id: 'sym-mobius',
    label: '莫比乌斯',
    group: '拓扑',
    bgHex: '#545F8C',
    fgHex: '#F2EFEA',
    grid: [
      '................', '................', '................', '.......##.......',
      '.....#####......', '....######......', '....##....##....', '...###....###...',
      '...###....###...', '....##....##....', '....########....', '.....######.....',
      '.......##.......', '................', '................', '................',
    ],
  },
  {
    id: 'sym-infinity',
    label: '无穷',
    group: '拓扑',
    bgHex: '#3E7159',
    fgHex: '#F2EFEA',
    grid: [
      '................', '................', '................', '................',
      '................', '...###....###...', '..#####..#####..', '..##..####..##..',
      '..##..####..##..', '..#####..#####..', '...###....###...', '................',
      '................', '................', '................', '................',
    ],
  },
  // 组 2 · 建造
  {
    id: 'sym-pyramid',
    label: '金字塔',
    group: '建造',
    bgHex: '#E6FD2D',
    fgHex: '#1B1B1B',
    grid: [
      '................', '................', '................', '................',
      '.......##.......', '.......##.......', '......####......', '.....######.....',
      '.....######.....', '....###..###....', '...####..####...', '...##########...',
      '................', '................', '................', '................',
    ],
  },
  {
    id: 'sym-babel',
    label: '巴别塔',
    group: '建造',
    bgHex: '#8A6634',
    fgHex: '#F2EFEA',
    grid: [
      '................', '................', '................', '.......##.......',
      '.......##.......', '......###.......', '......####......', '......#####.....',
      '.....######.....', '....#######.....', '....########....', '....#########...',
      '...##########...', '................', '................', '................',
    ],
  },
  // 组 3 · 路径
  {
    id: 'sym-tree',
    label: '树',
    group: '路径',
    bgHex: '#96574A',
    fgHex: '#F2EFEA',
    grid: [
      '................', '................', '................', '......####......',
      '.....######.....', '....#######.....', '....########....', '...##########...',
      '....########....', '.....#.###.#....', '.......##.......', '.......##.......',
      '......####......', '......####......', '................', '................',
    ],
  },
  {
    id: 'sym-labyrinth',
    label: '迷宫',
    group: '路径',
    bgHex: '#7E5480',
    fgHex: '#F2EFEA',
    grid: [
      '................', '................', '................', '...##########...',
      '............#...', '....#######.#...', '....#.....#.#...', '....#.###.#.#...',
      '....#.#.#.#.#...', '....#.#...#.#...', '....#.#####.#...', '....#.......#...',
      '....#########...', '................', '................', '................',
    ],
  },
  // 组 4 · 天与门
  {
    id: 'sym-ring',
    label: '星环',
    group: '天与门',
    bgHex: '#3D6E82',
    fgHex: '#F2EFEA',
    grid: [
      '................', '................', '................', '................',
      '................', '.......##.......', '......####......', '.....######.....',
      '...##########...', '......####......', '.......##.......', '................',
      '................', '................', '................', '................',
    ],
  },
  {
    id: 'sym-arch',
    label: '拱门',
    group: '天与门',
    bgHex: '#66713C',
    fgHex: '#F2EFEA',
    grid: [
      '................', '................', '................', '.......##.......',
      '.....######.....', '....###..###....', '....##....##....', '....##....##....',
      '....##....##....', '....##....##....', '....##....##....', '....##....##....',
      '...##########...', '................', '................', '................',
    ],
  },
  // 组 5 · 计时
  {
    id: 'sym-hourglass',
    label: '沙漏',
    group: '计时',
    bgHex: '#4A596E',
    fgHex: '#F2EFEA',
    grid: [
      '................', '................', '...##########...', '....#......#....',
      '....########....', '.....######.....', '......####......', '.......##.......',
      '......#..#......', '.....#.##.#.....', '....#..##..#....', '....#.####.#....',
      '....########....', '...##########...', '................', '................',
    ],
  },
  {
    id: 'sym-eclipse',
    label: '日食',
    group: '计时',
    bgHex: '#2D3532',
    fgHex: '#E6FD2D',
    grid: [
      '................', '................', '......###.......', '....####........',
      '...####....#....', '...###..........', '..###...........', '..###...........',
      '..###...........', '..####.......#..', '...####....###..', '...##########...',
      '....########....', '......####......', '................', '................',
    ],
  },
  // 组 6 · 航海
  {
    id: 'sym-compass',
    label: '罗盘',
    group: '航海',
    bgHex: '#356B6B',
    fgHex: '#F2EFEA',
    grid: [
      '................', '................', '.......##.......', '.......##.......',
      '......####......', '......####......', '....########....', '..#####..#####..',
      '..#####..#####..', '....########....', '......####......', '......####......',
      '.......##.......', '.......##.......', '................', '................',
    ],
  },
  {
    id: 'sym-lighthouse',
    label: '灯塔',
    group: '航海',
    bgHex: '#9B4A3C',
    fgHex: '#F2EFEA',
    grid: [
      '................', '................', '.......##.......', '..##..####..##..',
      '.###..#..#..###.', '..##..####..##..', '.....######.....', '......####......',
      '......#..#......', '.....######.....', '.....######.....', '....###..###....',
      '....###..###....', '...##########...', '................', '................',
    ],
  },
  // 组 7 · 器物
  {
    id: 'sym-key',
    label: '钥匙',
    group: '器物',
    bgHex: '#7B5E42',
    fgHex: '#F2EFEA',
    grid: [
      '................', '................', '................', '................',
      '...###..........', '..##.##.........', '..#...#.........', '..#...########..',
      '..#...########..', '..##.##..#..##..', '...###...#..##..', '.............#..',
      '................', '................', '................', '................',
    ],
  },
  {
    id: 'sym-scale',
    label: '天平',
    group: '器物',
    bgHex: '#5E548E',
    fgHex: '#F2EFEA',
    grid: [
      '................', '................', '................', '.......##.......',
      '...######.......', '...#...######...', '..#.#..##...#...', '.#####.##..#.#..',
      '..###..##.#####.', '.......##..###..', '.......##.......', '......####......',
      '....########....', '................', '................', '................',
    ],
  },
  // 组 8 · 信号
  {
    id: 'sym-prism',
    label: '棱镜',
    group: '信号',
    bgHex: '#F2EFEA',
    fgHex: '#1B1B1B',
    grid: [
      '................', '................', '................', '.......##.......',
      '......####......', '.....##..##.....', '....##....##.##.', '.####......##...',
      '...##......####.', '...##......##...', "..##........###.", '..############..',
      '..############..', '................', '................', '................',
    ],
  },
  {
    id: 'sym-wave',
    label: '脉冲',
    group: '信号',
    bgHex: '#3A4E3C',
    fgHex: '#F2EFEA',
    grid: [
      '................', '................', '................', '.......##.......',
      '.......##.......', '....##.##.##....', '....##.##.##....', '.##.##.##.##.##.',
      '.##.##.##.##.##.', '....##.##.##....', '....##.##.##....', '.......##.......',
      '.......##.......', '................', '................', '................',
    ],
  },
] as const;

export const ZOPC_AVATAR_BY_ID: Record<string, ZopcBuiltinAvatarSpec> = Object.fromEntries(
  ZOPC_BUILTIN_AVATARS.map((spec) => [spec.id, spec]),
);

export function getBuiltinAvatarSpec(avatarRef?: string | null): ZopcBuiltinAvatarSpec | null {
  if (!avatarRef) return null;
  return ZOPC_AVATAR_BY_ID[avatarRef] ?? null;
}

/** Exact 16×16 crispEdges SVG renderer for any built-in ZOPC pixel symbol avatar. */
export const ZopcPixelAvatarSvg: React.FC<{
  spec: ZopcBuiltinAvatarSpec;
  size?: number;
  className?: string;
}> = React.memo(({ spec, size = 32, className }) => {
  const pathData = useMemo(() => {
    const parts: string[] = [];
    for (let r = 0; r < spec.grid.length; r++) {
      const row = spec.grid[r];
      let c = 0;
      while (c < row.length) {
        if (row[c] === '#') {
          const start = c;
          while (c < row.length && row[c] === '#') c++;
          const run = c - start;
          parts.push(`M${start},${r}h${run}v1h-${run}z`);
        } else {
          c++;
        }
      }
    }
    return parts.join('');
  }, [spec]);

  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 16 16"
      shapeRendering="crispEdges"
      className={className}
      role="img"
      aria-label={spec.label}
    >
      <rect width="16" height="16" fill={spec.bgHex} />
      <path d={pathData} fill={spec.fgHex} />
    </svg>
  );
});

ZopcPixelAvatarSvg.displayName = 'ZopcPixelAvatarSvg';

export interface ZopcAvatarProps {
  avatarRef?: string | null;
  avatarUrl?: string | null;
  fallbackText?: string;
  isMember?: boolean;
  masked?: boolean;
  size?: number;
}

/**
 * Unified ZOPC Avatar view:
 * masked placeholder -> exact 16 built-in pixel SVG -> custom uploaded image -> initial letter fallback.
 */
export const ZopcAvatar: React.FC<ZopcAvatarProps> = ({
  avatarRef,
  avatarUrl,
  fallbackText = 'Z',
  isMember = false,
  masked = false,
  size = 32,
}) => {
  const [imgFailed, setImgFailed] = useState(false);
  const spec = !masked ? getBuiltinAvatarSpec(avatarRef) : null;
  const showCustom = !masked && !spec && Boolean(avatarUrl) && !imgFailed;
  const initial = (fallbackText.trim().slice(0, 1) || 'Z').toUpperCase();

  const ringClass =
    isMember && !masked
      ? 'ring-[1.5px] ring-[#B5FF39]'
      : 'ring-1 ring-[#404B39]';

  return (
    <div
      style={{ width: size, height: size }}
      className={`relative shrink-0 overflow-hidden rounded-full bg-[#1F261E] flex items-center justify-center ${ringClass}`}
    >
      {masked ? (
        <span
          style={{ fontSize: Math.max(11, Math.round(size * 0.38)) }}
          className="font-semibold text-[#9AA88E] leading-none select-none"
        >
          ＊
        </span>
      ) : spec ? (
        <ZopcPixelAvatarSvg spec={spec} size={size} className="w-full h-full block" />
      ) : showCustom && avatarUrl ? (
        <img
          src={avatarUrl}
          alt={fallbackText}
          onError={() => setImgFailed(true)}
          className="w-full h-full object-cover block"
        />
      ) : (
        <span
          style={{ fontSize: Math.max(11, Math.round(size * 0.4)) }}
          className={`font-bold leading-none select-none ${
            isMember ? 'text-[#B5FF39]' : 'text-[#F1F1E9]'
          }`}
        >
          {initial}
        </span>
      )}
    </div>
  );
};
