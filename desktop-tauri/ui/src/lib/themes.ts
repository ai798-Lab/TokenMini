import { emit, listen } from '@tauri-apps/api/event';
import { isTauriRuntime } from './tauri';

export type ThemeId =
  | 'prism'
  | 'klein'
  | 'gameboy'
  | 'walkman'
  | 'popart'
  | 'led'
  | 'hud'
  | 'classic';

export interface ThemeMeta {
  id: ThemeId;
  name: string;
  subtitle: string;
  isLight: boolean;
  swatchBg: string;
  swatchCard: string;
  swatchAccent: string;
  seriesColors: readonly string[];
}

export const THEME_LIST: readonly ThemeMeta[] = [
  {
    id: 'prism',
    name: '现代极简 · 默认',
    subtitle: '黑曜石 + 荧光薄荷',
    isLight: false,
    swatchBg: '#0B0D0C',
    swatchCard: '#151A16',
    swatchAccent: '#B5FF39',
    seriesColors: ['#B5FF39', '#67E8F9', '#FACC15', '#C084FC', '#FB923C'],
  },
  {
    id: 'klein',
    name: '克莱因蓝 · 极光玻璃',
    subtitle: '国际群青 + 雾面玻璃',
    isLight: false,
    swatchBg: '#040C2C',
    swatchCard: '#0B1E64',
    swatchAccent: '#1C54FF',
    seriesColors: ['#6091FF', '#A8C5FF', '#2E62FF', '#818CF8', '#64DCC4'],
  },
  {
    id: 'gameboy',
    name: '掌机点阵 · Game Boy',
    subtitle: '8-Bit 橄榄绿 LCD',
    isLight: true,
    swatchBg: '#9BBC0F',
    swatchCard: '#C4D96A',
    swatchAccent: '#0F380F',
    seriesColors: ['#0F380F', '#306230', '#4A7C2C', '#1D4D1D', '#5F8F2F'],
  },
  {
    id: 'walkman',
    name: '透明随身听 · Walkman',
    subtitle: '烟熏透壳 + 索尼运动橙',
    isLight: false,
    swatchBg: '#10141A',
    swatchCard: '#1A2029',
    swatchAccent: '#FF6B1A',
    seriesColors: ['#FF6B1A', '#FFB36B', '#60A5FA', '#34D399', '#E2E8F0'],
  },
  {
    id: 'popart',
    name: '波普嬉皮 · Pop Art',
    subtitle: '丝网版画 + 高饱和撞色',
    isLight: true,
    swatchBg: '#F6EFE2',
    swatchCard: '#FFFFFF',
    swatchAccent: '#FF2D78',
    seriesColors: ['#FF2D78', '#1B4DFF', '#FFB800', '#00A878', '#8B5CF6'],
  },
  {
    id: 'led',
    name: '跑马灯 · LED 矩阵',
    subtitle: '琥珀数码管控制台',
    isLight: false,
    swatchBg: '#090806',
    swatchCard: '#15120D',
    swatchAccent: '#FFB020',
    seriesColors: ['#FFB020', '#FF7849', '#FFE066', '#4ADE80', '#38BDF8'],
  },
  {
    id: 'hud',
    name: '赛博终端 · HUD',
    subtitle: '深空青色遥测面板',
    isLight: false,
    swatchBg: '#050B10',
    swatchCard: '#0A1620',
    swatchAccent: '#00E5FF',
    seriesColors: ['#00E5FF', '#38BDF8', '#34D399', '#A78BFA', '#FBBF24'],
  },
  {
    id: 'classic',
    name: '经典浅色 · Classic',
    subtitle: '纯净浅灰 + 蓝宝石高亮',
    isLight: true,
    swatchBg: '#F4F6F9',
    swatchCard: '#FFFFFF',
    swatchAccent: '#2563EB',
    seriesColors: ['#2563EB', '#0EA5E9', '#10B981', '#8B5CF6', '#F59E0B'],
  },
];

export const THEME_STORAGE_KEY = 'tokenmini.theme';
export const THEME_CHANGE_EVENT = 'tokenmini://theme-changed';

const VALID_THEME_IDS = new Set<string>(THEME_LIST.map((t) => t.id));

export function isValidThemeId(value: string | null | undefined): value is ThemeId {
  return Boolean(value && VALID_THEME_IDS.has(value));
}

export function getThemeMeta(id: ThemeId): ThemeMeta {
  return THEME_LIST.find((t) => t.id === id) ?? THEME_LIST[0];
}

export function loadSavedTheme(): ThemeId {
  try {
    const saved = window.localStorage.getItem(THEME_STORAGE_KEY);
    if (isValidThemeId(saved)) return saved;
  } catch {
    // ignore storage errors
  }
  return 'prism';
}

export function applyThemeToDocument(theme: ThemeId): void {
  if (typeof document === 'undefined') return;
  document.documentElement.setAttribute('data-theme', theme);
  const meta = getThemeMeta(theme);
  document.documentElement.style.colorScheme = meta.isLight ? 'light' : 'dark';
}

export function persistAndBroadcastTheme(theme: ThemeId): void {
  applyThemeToDocument(theme);
  try {
    window.localStorage.setItem(THEME_STORAGE_KEY, theme);
  } catch {
    // ignore storage errors
  }
  if (isTauriRuntime()) {
    void emit(THEME_CHANGE_EVENT, theme).catch(() => {});
  }
}

export function subscribeThemeSync(onTheme: (theme: ThemeId) => void): () => void {
  const onStorage = (e: StorageEvent) => {
    if (e.key === THEME_STORAGE_KEY && isValidThemeId(e.newValue)) {
      applyThemeToDocument(e.newValue);
      onTheme(e.newValue);
    }
  };
  window.addEventListener('storage', onStorage);

  let unlistenTauri: (() => void) | null = null;
  let active = true;
  if (isTauriRuntime()) {
    void listen<string>(THEME_CHANGE_EVENT, (event) => {
      if (!active) return;
      if (isValidThemeId(event.payload)) {
        applyThemeToDocument(event.payload);
        onTheme(event.payload);
      }
    }).then((fn) => {
      if (active) {
        unlistenTauri = fn;
      } else {
        fn();
      }
    });
  }

  return () => {
    active = false;
    window.removeEventListener('storage', onStorage);
    unlistenTauri?.();
  };
}
