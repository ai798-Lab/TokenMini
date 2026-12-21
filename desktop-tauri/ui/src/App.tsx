import React, { useCallback, useEffect, useState } from 'react';
import { listen } from '@tauri-apps/api/event';
import { UpdateBanner } from './components/UpdateBanner';
import { setMockJoinedForPreview } from './lib/mockData';
import { isTauriRuntime, tauriApi } from './lib/tauri';
import {
  applyThemeToDocument,
  loadSavedTheme,
  persistAndBroadcastTheme,
  subscribeThemeSync,
  type ThemeId,
} from './lib/themes';
import type {
  CurrencyMode,
  RankingMeResponse,
  SurfaceView,
  UpdateCheckResult,
  UsageSnapshot,
} from './types/ipc';
import { DashboardView } from './views/DashboardView';
import { LeaderboardView } from './views/LeaderboardView';
import { PopoverView } from './views/PopoverView';

function resolveSurfaceFromLocation(): SurfaceView {
  if (typeof window === 'undefined') return 'dashboard';
  const rawHash = window.location.hash.replace(/^#\/?/, '').toLowerCase();
  if (rawHash === 'popover' || rawHash === 'dashboard' || rawHash === 'leaderboard') {
    return rawHash;
  }
  const params = new URLSearchParams(window.location.search);
  const queryView = (params.get('view') || params.get('surface') || '').toLowerCase();
  if (queryView === 'popover' || queryView === 'dashboard' || queryView === 'leaderboard') {
    return queryView;
  }
  return 'dashboard';
}

function loadSavedCurrency(): CurrencyMode {
  try {
    const saved = window.localStorage.getItem('tokenmini.currency');
    if (saved === 'USD' || saved === 'CNY') return saved;
  } catch {
    // ignore storage errors
  }
  return 'CNY';
}

const VIEW_TITLES: Record<SurfaceView, string> = {
  popover: 'TokenMini',
  dashboard: 'TokenMini · 用量中控台',
  leaderboard: 'TokenMini · 消耗排行',
};

export const App: React.FC = () => {
  const inTauri = isTauriRuntime();
  const [surface, setSurface] = useState<SurfaceView>(resolveSurfaceFromLocation);
  const [currency, setCurrency] = useState<CurrencyMode>(loadSavedCurrency);
  const [theme, setTheme] = useState<ThemeId>(loadSavedTheme);
  const [usage, setUsage] = useState<UsageSnapshot | null>(null);
  const [scanning, setScanning] = useState(false);
  const [isJoined, setIsJoined] = useState(false);
  const [me, setMe] = useState<RankingMeResponse | null>(null);
  const [updateInfo, setUpdateInfo] = useState<UpdateCheckResult | null>(null);
  const [dismissedUpdateVersion, setDismissedUpdateVersion] = useState<string | null>(() => {
    try {
      return window.localStorage.getItem('tokenmini.dismissedUpdateVersion');
    } catch {
      return null;
    }
  });
  const [upToDateNotice, setUpToDateNotice] = useState<string | null>(null);

  useEffect(() => {
    document.title = VIEW_TITLES[surface];
  }, [surface]);

  useEffect(() => {
    applyThemeToDocument(theme);
  }, [theme]);

  useEffect(() => {
    return subscribeThemeSync((next) => setTheme(next));
  }, []);

  const handleChangeTheme = useCallback((next: ThemeId) => {
    setTheme(next);
    persistAndBroadcastTheme(next);
  }, []);

  useEffect(() => {
    const onHashChange = () => setSurface(resolveSurfaceFromLocation());
    window.addEventListener('hashchange', onHashChange);
    return () => window.removeEventListener('hashchange', onHashChange);
  }, []);

  const refreshUsage = useCallback(async () => {
    setScanning(true);
    try {
      const snapshot = await tauriApi.scanUsage();
      setUsage(snapshot);
    } catch {
      // Local scan errors are non-fatal; keep previous snapshot if any
    } finally {
      setScanning(false);
    }
  }, []);

  const refreshSession = useCallback(async () => {
    try {
      const status = await tauriApi.getSessionStatus();
      setIsJoined(status.isJoined);
      if (status.isJoined) {
        const res = await tauriApi.zopcGetRankings('tokens', 'day');
        setMe(res.me);
      } else {
        setMe(null);
      }
    } catch {
      // Non-fatal: local monitoring remains functional even if ZOPC is unreachable
    }
  }, []);

  useEffect(() => {
    void refreshUsage();
    void refreshSession();
  }, [refreshUsage, refreshSession]);

  useEffect(() => {
    let active = true;
    void tauriApi
      .checkAppUpdate(false)
      .then((res) => {
        if (active) setUpdateInfo(res);
      })
      .catch(() => {});

    if (!inTauri) {
      return () => {
        active = false;
      };
    }

    let unlistenAvailable: (() => void) | null = null;
    let unlistenCheck: (() => void) | null = null;
    let noticeTimer: number | null = null;

    void listen<UpdateCheckResult>('tokenmini://update-available', (event) => {
      if (!active) return;
      setUpdateInfo(event.payload);
    }).then((fn) => {
      unlistenAvailable = fn;
    });

    void listen<UpdateCheckResult>('tokenmini://update-check-result', (event) => {
      if (!active) return;
      const result = event.payload;
      setUpdateInfo(result);
      if (result.updateAvailable) {
        setDismissedUpdateVersion(null);
        setUpToDateNotice(null);
        try {
          window.localStorage.removeItem('tokenmini.dismissedUpdateVersion');
        } catch {
          // ignore storage errors
        }
      } else {
        setUpToDateNotice(`当前已是最新版本 v${result.currentVersion}`);
        if (noticeTimer !== null) window.clearTimeout(noticeTimer);
        noticeTimer = window.setTimeout(() => {
          if (active) setUpToDateNotice(null);
        }, 4000);
      }
    }).then((fn) => {
      unlistenCheck = fn;
    });

    return () => {
      active = false;
      if (noticeTimer !== null) window.clearTimeout(noticeTimer);
      unlistenAvailable?.();
      unlistenCheck?.();
    };
  }, [inTauri]);

  const handleDismissUpdate = useCallback((version: string) => {
    setDismissedUpdateVersion(version);
    try {
      window.localStorage.setItem('tokenmini.dismissedUpdateVersion', version);
    } catch {
      // ignore storage errors
    }
  }, []);

  const handleToggleCurrency = useCallback(() => {
    setCurrency((prev) => {
      const next: CurrencyMode = prev === 'CNY' ? 'USD' : 'CNY';
      try {
        window.localStorage.setItem('tokenmini.currency', next);
      } catch {
        // ignore storage errors
      }
      return next;
    });
  }, []);

  const handleSessionStateChange = useCallback(
    (joined: boolean, nextMe: RankingMeResponse | null) => {
      setIsJoined(joined);
      setMe(nextMe);
    },
    [],
  );

  const navigateSurface = useCallback((next: SurfaceView) => {
    window.location.hash = `#${next}`;
    setSurface(next);
  }, []);

  const handleOpenDashboard = useCallback(() => {
    void tauriApi.openDashboardWindow();
    if (!inTauri) setSurface('dashboard');
  }, [inTauri]);

  const handleOpenLeaderboard = useCallback(() => {
    void tauriApi.openLeaderboardWindow();
    if (!inTauri) setSurface('leaderboard');
  }, [inTauri]);

  const handleTogglePreviewAuth = useCallback(() => {
    if (inTauri) return;
    const nextJoined = !isJoined;
    setMockJoinedForPreview(nextJoined);
    void refreshSession();
  }, [inTauri, isJoined, refreshSession]);

  return (
    <div className="min-h-screen h-full tm-surface flex flex-col">
      {/* Browser-only preview switcher (automatically hidden inside Tauri native windows) */}
      {!inTauri && (
        <nav
          aria-label="预览视图切换"
          className="sticky top-0 z-30 bg-tm-panel border-b border-tm-line px-4 py-1.5 flex flex-wrap items-center justify-between gap-2 text-[11px]"
        >
          <div className="flex items-center gap-1.5">
            <span className="text-tm-muted mr-1">浏览器预览模式</span>
            {(
              [
                ['popover', '托盘浮窗 #popover'],
                ['dashboard', '中控台 #dashboard'],
                ['leaderboard', '消耗排行 #leaderboard'],
              ] as const
            ).map(([key, label]) => {
              const active = surface === key;
              return (
                <button
                  key={key}
                  type="button"
                  onClick={() => navigateSurface(key)}
                  className={`h-[24px] px-2.5 rounded-[var(--tm-radius-ctrl)] border transition-colors cursor-pointer ${
                    active
                      ? 'bg-tm-accent border-tm-accent text-tm-on-accent font-bold'
                      : 'bg-tm-bg border-tm-line text-tm-secondary hover:text-tm-text hover:bg-tm-panel-hi'
                  }`}
                >
                  {label}
                </button>
              );
            })}
          </div>

          <button
            type="button"
            onClick={handleTogglePreviewAuth}
            className="h-[24px] px-2.5 rounded-[var(--tm-radius-ctrl)] border border-tm-line bg-tm-bg text-tm-secondary hover:text-tm-text hover:bg-tm-panel-hi cursor-pointer transition-colors"
          >
            模拟身份：{isJoined ? '已登录 ZOPC（切访客）' : '未登录访客（切已登录）'}
          </button>
        </nav>
      )}

      {/* Update Notification Banner (shared across Popover / Dashboard / Leaderboard) */}
      <UpdateBanner
        updateInfo={updateInfo}
        dismissedVersion={dismissedUpdateVersion}
        upToDateNotice={upToDateNotice}
        compact={surface === 'popover'}
        onDismiss={handleDismissUpdate}
        onDismissUpToDate={() => setUpToDateNotice(null)}
      />

      {/* Active Surface */}
      <div
        className={`flex-1 flex flex-col ${
          surface === 'popover' && !inTauri ? 'items-center justify-center p-6' : ''
        }`}
      >
        {surface === 'popover' && (
          <div
            className={
              inTauri
                ? 'w-full h-full'
                : 'rounded-[var(--tm-radius-card)] border border-tm-line overflow-hidden shadow-2xl'
            }
          >
            <PopoverView
              usage={usage}
              scanning={scanning}
              onRefresh={() => void refreshUsage()}
              currency={currency}
              onToggleCurrency={handleToggleCurrency}
              theme={theme}
              onChangeTheme={handleChangeTheme}
              isJoined={isJoined}
              me={me}
              onOpenDashboard={handleOpenDashboard}
              onOpenLeaderboard={handleOpenLeaderboard}
            />
          </div>
        )}

        {surface === 'dashboard' && (
          <DashboardView
            usage={usage}
            scanning={scanning}
            onRefresh={() => void refreshUsage()}
            currency={currency}
            onToggleCurrency={handleToggleCurrency}
            theme={theme}
            onChangeTheme={handleChangeTheme}
            me={me}
            onOpenLeaderboard={handleOpenLeaderboard}
          />
        )}

        {surface === 'leaderboard' && (
          <LeaderboardView
            currency={currency}
            onToggleCurrency={handleToggleCurrency}
            theme={theme}
            onChangeTheme={handleChangeTheme}
            isJoined={isJoined}
            me={me}
            onSessionStateChange={handleSessionStateChange}
          />
        )}
      </div>
    </div>
  );
};

export default App;
