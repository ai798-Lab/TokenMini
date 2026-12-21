import React from 'react';
import { ArrowUpRight, LineChart, RefreshCw } from 'lucide-react';
import { PrismCoreRingAccent, TokenMiniMark } from '../components/BrandMark';
import { ThemePicker } from '../components/ThemePicker';
import { ZopcAvatar } from '../components/ZopcAvatars';
import {
  formatCurrency,
  formatPercent,
  formatRank,
  formatTimeShort,
  formatTokens,
} from '../lib/format';
import { getThemeMeta, type ThemeId } from '../lib/themes';
import type { CurrencyMode, RankingMeResponse, UsageSnapshot } from '../types/ipc';

interface PopoverViewProps {
  usage: UsageSnapshot | null;
  scanning: boolean;
  onRefresh: () => void;
  currency: CurrencyMode;
  onToggleCurrency: () => void;
  theme: ThemeId;
  onChangeTheme: (next: ThemeId) => void;
  isJoined: boolean;
  me: RankingMeResponse | null;
  onOpenDashboard: () => void;
  onOpenLeaderboard: () => void;
}

export const PopoverView: React.FC<PopoverViewProps> = ({
  usage,
  scanning,
  onRefresh,
  currency,
  onToggleCurrency,
  theme,
  onChangeTheme,
  isJoined,
  me,
  onOpenDashboard,
  onOpenLeaderboard,
}) => {
  const seriesColors = getThemeMeta(theme).seriesColors;
  const today = usage?.today;
  const products = (usage?.byProduct ?? []).slice(0, 4);
  const totalProductTokens = products.reduce((sum, p) => sum + p.tokens, 0);

  const profile = me?.profile ?? null;
  const rankingTitle =
    isJoined && profile?.nickname ? `消耗排行 · ${profile.nickname}` : '消耗排行';
  const rankingSubtitle =
    isJoined && me
      ? `本周 Token ${me.tokens.rank ? formatRank(me.tokens.rank) : '--'} · 消费 ${
          me.cost.rank ? formatRank(me.cost.rank) : '--'
        }`
      : '查看你的 Token 消耗排在第几';

  return (
    <div className="w-[360px] h-full min-h-[600px] max-h-[680px] tm-surface flex flex-col overflow-hidden">
      <header className="tm-pop-header px-4 py-2.5 flex items-center justify-between shrink-0">
        <div className="flex items-center gap-2">
          <TokenMiniMark
            size={18}
            theme={theme}
            barColor="var(--tm-pop-header-fg)"
            accentColor="var(--tm-pop-header-accent)"
          />
          <span className="text-[14px] font-bold tracking-tight">TokenMini</span>
        </div>
        <div className="flex items-center gap-1.5">
          <ThemePicker theme={theme} onChange={onChangeTheme} compact />
          <button
            type="button"
            onClick={onToggleCurrency}
            className="tm-pop-header-btn h-6 px-2 text-[10px] font-semibold tabular-nums cursor-pointer transition-colors"
            title="切换货币单位"
          >
            {currency === 'CNY' ? '¥ CNY' : '$ USD'}
          </button>
          <button
            type="button"
            onClick={onRefresh}
            disabled={scanning}
            aria-label="刷新本地数据"
            className="tm-pop-header-btn h-6 w-6 flex items-center justify-center cursor-pointer disabled:opacity-50 transition-colors"
          >
            <RefreshCw className={`w-3 h-3 ${scanning ? 'animate-spin' : ''}`} />
          </button>
        </div>
      </header>

      {/* Scrollable Body */}
      <div className="flex-1 overflow-y-auto px-[14px] py-3 space-y-3">
        {/* Today Token Hero Card */}
        <section className="relative overflow-hidden prism-panel">
          <div className="h-[22px] tm-hero-strip px-3 flex items-center justify-between">
            <span className="text-[11px] font-semibold">今日 Token</span>
            <span className="text-[10px] font-semibold opacity-80 tabular-nums">
              {today ? formatCurrency(today.costUsd, currency) : '—'}
            </span>
          </div>

          <div className="relative px-3 pt-2.5 pb-3">
            <PrismCoreRingAccent className="pointer-events-none absolute -right-4 top-0 h-[100px] w-[160px] opacity-90" />
            <div className="relative z-10 max-w-[200px]">
              <div className="text-[30px] font-bold leading-[1.15] tracking-tight text-tm-text tabular-nums">
                {today ? formatTokens(today.tokens) : '—'}
              </div>
              <div className="text-[10px] text-tm-secondary mt-1">输入、输出与缓存的合计</div>
            </div>

            {today && (
              <div className="relative z-10 mt-3 pt-2.5 border-t border-tm-line/60 grid grid-cols-4 gap-1.5">
                <MiniTokenStat label="输入" value={formatTokens(today.input)} />
                <MiniTokenStat label="输出" value={formatTokens(today.output)} />
                <MiniTokenStat label="缓写" value={formatTokens(today.cacheWrite)} />
                <MiniTokenStat label="缓读" value={formatTokens(today.cacheRead)} />
              </div>
            )}
          </div>
        </section>

        {/* 24h & Month Spend Runway */}
        <section className="prism-panel grid grid-cols-2 divide-x divide-tm-line/70 py-2.5">
          <div className="px-3 text-center">
            <div className="text-[10px] text-tm-secondary">24 小时预估</div>
            <div className="mt-0.5 text-[16px] font-bold text-tm-text tabular-nums">
              {usage ? formatCurrency(usage.last24h.costUsd, currency) : '—'}
            </div>
          </div>
          <div className="px-3 text-center">
            <div className="text-[10px] text-tm-secondary">本月预估</div>
            <div className="mt-0.5 text-[16px] font-bold text-tm-text tabular-nums">
              {usage ? formatCurrency(usage.month.costUsd, currency) : '—'}
            </div>
          </div>
        </section>

        {/* Active Products Summary */}
        <section className="prism-panel overflow-hidden">
          <div className="prism-divider" />
          <div className="px-3 py-2.5 space-y-2.5">
            <div className="flex items-center justify-between">
              <span className="text-[11px] font-semibold text-tm-text">活跃产品</span>
              <span className="text-[10px] text-tm-muted tabular-nums">
                {products.length} 个已检测
              </span>
            </div>

            {products.length === 0 ? (
              <p className="text-[11px] text-tm-muted py-2">暂未扫描到本地 AI 工具日志</p>
            ) : (
              <div className="space-y-2">
                {products.map((prod, idx) => {
                  const pct =
                    totalProductTokens > 0
                      ? Math.max(2, Math.round((prod.tokens / totalProductTokens) * 100))
                      : 0;
                  const barColor = seriesColors[idx % seriesColors.length];
                  return (
                    <div key={prod.id} className="space-y-1">
                      <div className="flex items-center justify-between gap-2 text-[11px]">
                        <div className="flex items-center gap-1.5 min-w-0">
                          <span
                            className="h-2 w-2 rounded-[2px] shrink-0"
                            style={{ backgroundColor: barColor }}
                          />
                          <span className="text-tm-text font-medium truncate">{prod.label}</span>
                        </div>
                        <div className="flex items-center gap-2 shrink-0 tabular-nums">
                          <span className="text-tm-text font-semibold">
                            {formatTokens(prod.tokens)}
                          </span>
                          <span className="text-tm-muted w-[42px] text-right">
                            {formatPercent(prod.tokens, totalProductTokens)}
                          </span>
                        </div>
                      </div>
                      <div className="h-[4px] w-full rounded-[2px] bg-tm-bg overflow-hidden">
                        <div
                          className="h-full rounded-[2px]"
                          style={{ width: `${pct}%`, backgroundColor: barColor }}
                        />
                      </div>
                    </div>
                  );
                })}
              </div>
            )}
          </div>
        </section>

        {/* 「消耗排行」Entry Card */}
        <button
          type="button"
          onClick={onOpenLeaderboard}
          className="w-full text-left rounded-[6px] border border-tm-accent/45 bg-tm-panel hover:bg-tm-panel-hi hover:border-tm-accent/80 px-3 py-2.5 flex items-center gap-2.5 cursor-pointer transition-colors active:scale-[0.99]"
        >
          {isJoined && profile ? (
            <ZopcAvatar
              avatarRef={profile.avatarRef}
              avatarUrl={profile.avatarUrl}
              fallbackText={profile.nickname}
              isMember={profile.isMember}
              size={30}
            />
          ) : (
            <div className="h-[30px] w-[30px] shrink-0 rounded-full border border-tm-accent bg-tm-accent/10 flex items-center justify-center">
              <span className="text-[12px] font-bold text-tm-accent leading-none">榜</span>
            </div>
          )}

          <div className="flex-1 min-w-0">
            <div className="text-[12px] font-semibold text-tm-text truncate">{rankingTitle}</div>
            <div className="text-[11px] text-tm-secondary tabular-nums truncate mt-0.5">
              {rankingSubtitle}
            </div>
          </div>

          <div className="flex items-center gap-0.5 shrink-0 text-[11px] font-semibold text-tm-accent">
            <span>进入</span>
            <ArrowUpRight className="w-3.5 h-3.5" />
          </div>
        </button>
      </div>

      {/* Bottom Action Footer */}
      <footer className="px-[14px] py-3 border-t border-tm-line/60 bg-tm-bg space-y-2.5 shrink-0">
        <button
          type="button"
          onClick={onOpenDashboard}
          className="w-full h-[38px] px-3.5 rounded-[4px] border border-tm-line bg-tm-panel hover:bg-tm-panel-hi hover:border-tm-accent/50 text-tm-text text-[12px] font-semibold flex items-center justify-between cursor-pointer transition-colors active:scale-[0.99]"
        >
          <span className="flex items-center gap-2">
            <LineChart className="w-4 h-4 text-tm-accent" />
            <span>打开完整的中控台</span>
          </span>
          <ArrowUpRight className="w-4 h-4 text-tm-secondary" />
        </button>

        <div className="flex items-center justify-between text-[10px] text-tm-muted">
          <span className="tabular-nums">
            {scanning
              ? '正在更新本地数据…'
              : usage?.scannedAtMs
                ? `更新于 ${formatTimeShort(usage.scannedAtMs)}`
                : '等待本地数据'}
          </span>
          <span>本地日志扫描 · 隐私优先</span>
        </div>
      </footer>
    </div>
  );
};

const MiniTokenStat: React.FC<{ label: string; value: string }> = ({ label, value }) => (
  <div className="min-w-0">
    <div className="text-[9px] text-tm-muted">{label}</div>
    <div className="text-[11px] font-semibold text-tm-text tabular-nums truncate mt-0.5">
      {value}
    </div>
  </div>
);
