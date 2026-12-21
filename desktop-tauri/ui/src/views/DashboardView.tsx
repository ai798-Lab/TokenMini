import React, { useMemo, useState } from 'react';
import { RefreshCw, Trophy } from 'lucide-react';
import { TokenMiniMark } from '../components/BrandMark';
import { ThemePicker } from '../components/ThemePicker';
import {
  formatCurrency,
  formatPercent,
  formatRank,
  formatShortDay,
  formatTimeShort,
  formatTokens,
  PRICING_SNAPSHOT_VERSION,
  TIME_SCOPE_LABELS,
} from '../lib/format';
import { getThemeMeta, type ThemeId } from '../lib/themes';
import type {
  CurrencyMode,
  RankingMeResponse,
  TimeScope,
  UsageBucket,
  UsageSnapshot,
} from '../types/ipc';

interface DashboardViewProps {
  usage: UsageSnapshot | null;
  scanning: boolean;
  onRefresh: () => void;
  currency: CurrencyMode;
  onToggleCurrency: () => void;
  theme: ThemeId;
  onChangeTheme: (next: ThemeId) => void;
  me: RankingMeResponse | null;
  onOpenLeaderboard: () => void;
}

const SCOPES: TimeScope[] = ['today', 'last24h', 'week', 'month'];

export const DashboardView: React.FC<DashboardViewProps> = ({
  usage,
  scanning,
  onRefresh,
  currency,
  onToggleCurrency,
  theme,
  onChangeTheme,
  me,
  onOpenLeaderboard,
}) => {
  const seriesColors = getThemeMeta(theme).seriesColors;
  const [scope, setScope] = useState<TimeScope>('today');
  const [chartMetric, setChartMetric] = useState<'tokens' | 'cost'>('tokens');
  const [hoveredDay, setHoveredDay] = useState<string | null>(null);

  const bucket: UsageBucket | null = useMemo(() => {
    if (!usage) return null;
    return usage[scope];
  }, [usage, scope]);

  const products = usage?.byProduct ?? [];
  const models = usage?.byModel ?? [];
  const dailySeries = (usage?.dailySeries ?? []).slice(-14);

  const totalProductTokens = products.reduce((sum, p) => sum + p.tokens, 0);
  const totalModelTokens = models.reduce((sum, m) => sum + m.tokens, 0);

  const cacheDenominator = bucket ? bucket.input + bucket.cacheWrite + bucket.cacheRead : 0;
  const cacheHitPct =
    bucket && cacheDenominator > 0 ? (bucket.cacheRead / cacheDenominator) * 100 : 0;

  const maxSeriesValue = useMemo(() => {
    const vals = dailySeries.map((d) => (chartMetric === 'tokens' ? d.tokens : d.costUsd));
    return Math.max(...vals, 1);
  }, [dailySeries, chartMetric]);

  const activeHoverPoint = useMemo(() => {
    if (!hoveredDay) return dailySeries[dailySeries.length - 1] ?? null;
    return dailySeries.find((d) => d.localDay === hoveredDay) ?? null;
  }, [dailySeries, hoveredDay]);

  const myRankBadge = me?.tokens.rank ? formatRank(me.tokens.rank) : null;

  return (
    <div className="min-h-full tm-surface flex flex-col">
      {/* Continuous Theme-Aware Top Toolbar */}
      <header className="sticky top-0 z-20 bg-tm-bg/92 backdrop-blur-md">
        <div className="px-5 py-3 flex flex-wrap items-center justify-between gap-3">
          {/* Left: Brand + Time Scope Segmented Control */}
          <div className="flex items-center gap-4 flex-wrap">
            <div className="flex items-center gap-2.5">
              <TokenMiniMark size={20} theme={theme} />
              <div className="flex items-baseline gap-2">
                <span className="text-[15px] font-bold text-tm-text tracking-tight">
                  TokenMini
                </span>
                <span className="text-[11px] font-medium text-tm-muted">用量中控台</span>
              </div>
            </div>

            <div
              className="inline-flex items-center rounded-[4px] border border-tm-line bg-tm-panel p-0.5"
              role="tablist"
              aria-label="统计时间范围"
            >
              {SCOPES.map((item) => {
                const active = scope === item;
                return (
                  <button
                    key={item}
                    type="button"
                    role="tab"
                    aria-selected={active}
                    onClick={() => setScope(item)}
                    className={`h-[26px] px-3 rounded-[3px] text-[11px] transition-colors cursor-pointer ${
                      active
                        ? 'bg-tm-accent text-tm-on-accent font-bold'
                        : 'text-tm-secondary hover:text-tm-text hover:bg-tm-panel-hi font-medium'
                    }`}
                  >
                    {TIME_SCOPE_LABELS[item]}
                  </button>
                );
              })}
            </div>
          </div>

          {/* Right: Leaderboard button with #XX badge + Currency toggle + Refresh */}
          <div className="flex items-center gap-2">
            <button
              type="button"
              onClick={onOpenLeaderboard}
              className="prism-btn prism-btn-subtle h-[30px] px-3"
              title="打开消耗排行"
            >
              <Trophy className="w-3.5 h-3.5" />
              <span>排行</span>
              {myRankBadge && (
                <span className="ml-0.5 rounded-[3px] bg-tm-accent px-1.5 py-0.5 text-[10px] font-bold text-tm-on-accent tabular-nums leading-none">
                  {myRankBadge}
                </span>
              )}
            </button>

            <button
              type="button"
              onClick={onToggleCurrency}
              className="prism-btn h-[30px] px-2.5 tabular-nums"
              title="切换人民币 / 美元显示"
            >
              <span className={currency === 'CNY' ? 'text-tm-accent font-semibold' : 'text-tm-muted'}>
                ¥ CNY
              </span>
              <span className="text-tm-line">/</span>
              <span className={currency === 'USD' ? 'text-tm-accent font-semibold' : 'text-tm-muted'}>
                $ USD
              </span>
            </button>

            <button
              type="button"
              onClick={onRefresh}
              disabled={scanning}
              className="prism-btn h-[30px] px-2.5"
              title="重新扫描本地日志"
            >
              <RefreshCw className={`w-3.5 h-3.5 ${scanning ? 'animate-spin text-tm-accent' : ''}`} />
              <span>{scanning ? '扫描中' : '刷新'}</span>
            </button>

            <ThemePicker theme={theme} onChange={onChangeTheme} />
          </div>
        </div>
        <div className="prism-divider" />
      </header>

      {/* Main Content */}
      <main className="flex-1 px-5 py-4 space-y-4 max-w-[1280px] w-full mx-auto">
        {/* Status strip */}
        <div className="flex items-center justify-between text-[11px] text-tm-muted">
          <span>
            当前统计范围：
            <strong className="text-tm-text font-semibold ml-1">
              {TIME_SCOPE_LABELS[scope]}
            </strong>
            <span className="mx-2 text-tm-line">|</span>
            上海时区（UTC+8）按本地日志聚合
          </span>
          <span className="tabular-nums">
            {usage?.scannedAtMs ? `更新于 ${formatTimeShort(usage.scannedAtMs)}` : '等待扫描'}
          </span>
        </div>

        {/* 4 KPI Metric Tiles (uniform baseline & 36px numeric readout area) */}
        <section className="grid grid-cols-2 lg:grid-cols-4 gap-3">
          <KpiTile
            label={`总 Token 消耗 · ${TIME_SCOPE_LABELS[scope]}`}
            value={bucket ? formatTokens(bucket.tokens) : '—'}
            accent
            detail={
              bucket
                ? `入 ${formatTokens(bucket.input)} · 出 ${formatTokens(bucket.output)}`
                : '等待本地数据'
            }
          />
          <KpiTile
            label={`API 等价预估 · ${TIME_SCOPE_LABELS[scope]}`}
            value={bucket ? formatCurrency(bucket.costUsd, currency) : '—'}
            detail="按公开模型价格估算，非订阅账单"
          />
          <KpiTile
            label="有效调用次数"
            value={bucket ? bucket.eventCount.toLocaleString('en-US') : '—'}
            detail={`覆盖 ${products.length} 个本地 AI 编程工具`}
          />
          <KpiTile
            label="缓存读取占比"
            value={bucket ? `${cacheHitPct.toFixed(1)}%` : '—'}
            detail={
              bucket
                ? `缓读 ${formatTokens(bucket.cacheRead)} · 缓写 ${formatTokens(bucket.cacheWrite)}`
                : '—'
            }
          />
        </section>

        {/* By-Product & By-Model Breakdown Cards */}
        <section className="grid grid-cols-1 lg:grid-cols-2 gap-3.5">
          {/* By Product */}
          <div className="prism-panel overflow-hidden flex flex-col">
            <div className="prism-divider" />
            <div className="px-4 py-3 border-b border-tm-line/60 flex items-center justify-between">
              <div>
                <h2 className="text-[13px] font-semibold text-tm-text">按产品分布</h2>
                <p className="text-[11px] text-tm-muted mt-0.5">
                  Claude Code · Codex CLI · Antigravity · Gemini CLI · Kimi Code
                </p>
              </div>
              <span className="text-[11px] text-tm-muted tabular-nums">
                共 {products.length} 项
              </span>
            </div>

            <div className="p-4 space-y-3.5 flex-1">
              {products.length === 0 ? (
                <div className="py-10 text-center text-[12px] text-tm-muted">
                  当前范围内没有检测到产品用量记录
                </div>
              ) : (
                products.map((prod, idx) => {
                  const ratio =
                    totalProductTokens > 0 ? (prod.tokens / totalProductTokens) * 100 : 0;
                  const color = seriesColors[idx % seriesColors.length];
                  return (
                    <div
                      key={prod.id}
                      className="rounded-[4px] border border-tm-line/60 bg-tm-bg/55 hover:bg-tm-panel-hi/55 p-3 space-y-2 transition-colors"
                    >
                      <div className="flex items-center justify-between gap-2">
                        <div className="flex items-center gap-2 min-w-0">
                          <span
                            className="h-2.5 w-2.5 rounded-[2px] shrink-0"
                            style={{ backgroundColor: color }}
                          />
                          <span className="text-[12px] font-semibold text-tm-text truncate">
                            {prod.label}
                          </span>
                          <span className="text-[10px] text-tm-muted tabular-nums">
                            {prod.eventCount.toLocaleString('en-US')} 次
                          </span>
                        </div>
                        <div className="flex items-center gap-2.5 shrink-0 tabular-nums">
                          <span className="text-[12px] font-bold text-tm-text">
                            {formatTokens(prod.tokens)}
                          </span>
                          <span className="text-[11px] text-tm-secondary min-w-[54px] text-right">
                            {formatCurrency(prod.costUsd, currency)}
                          </span>
                        </div>
                      </div>

                      <div className="h-[5px] w-full rounded-[2px] bg-tm-bg overflow-hidden">
                        <div
                          className="h-full rounded-[2px]"
                          style={{ width: `${Math.max(2, ratio)}%`, backgroundColor: color }}
                        />
                      </div>

                      <div className="flex items-center justify-between text-[10px] text-tm-muted tabular-nums">
                        <span>
                          输入 {formatTokens(prod.input)} · 输出 {formatTokens(prod.output)} · 缓读{' '}
                          {formatTokens(prod.cacheRead)}
                        </span>
                        <span className="text-tm-secondary font-medium">
                          {formatPercent(prod.tokens, totalProductTokens)}
                        </span>
                      </div>
                    </div>
                  );
                })
              )}
            </div>
          </div>

          {/* By Model */}
          <div className="prism-panel overflow-hidden flex flex-col">
            <div className="prism-divider" />
            <div className="px-4 py-3 border-b border-tm-line/60 flex items-center justify-between">
              <div>
                <h2 className="text-[13px] font-semibold text-tm-text">按模型分布</h2>
                <p className="text-[11px] text-tm-muted mt-0.5">
                  归一化模型名称与对应 API 等价预估
                </p>
              </div>
              <span className="text-[11px] text-tm-muted tabular-nums">
                共 {models.length} 个模型
              </span>
            </div>

            <div className="p-4 space-y-3 flex-1">
              {models.length === 0 ? (
                <div className="py-10 text-center text-[12px] text-tm-muted">
                  当前范围内没有模型用量记录
                </div>
              ) : (
                models.map((item, idx) => {
                  const ratio =
                    totalModelTokens > 0 ? (item.tokens / totalModelTokens) * 100 : 0;
                  const color = seriesColors[idx % seriesColors.length];
                  return (
                    <div key={item.model} className="space-y-1.5">
                      <div className="flex items-center justify-between gap-2 text-[12px]">
                        <div className="flex items-center gap-2 min-w-0">
                          <span
                            className="h-2 w-2 rounded-[2px] shrink-0"
                            style={{ backgroundColor: color }}
                          />
                          <span className="font-medium text-tm-text truncate">
                            {item.model}
                          </span>
                          {!item.priced && (
                            <span className="shrink-0 rounded-[3px] border border-tm-warning/45 bg-tm-warning/10 px-1.5 py-0.5 text-[9px] font-semibold text-tm-warning leading-none">
                              未计价
                            </span>
                          )}
                        </div>
                        <div className="flex items-center gap-2.5 shrink-0 tabular-nums">
                          <span className="font-semibold text-tm-text">
                            {formatTokens(item.tokens)}
                          </span>
                          <span className="text-[11px] text-tm-secondary min-w-[54px] text-right">
                            {item.priced ? formatCurrency(item.costUsd, currency) : '—'}
                          </span>
                        </div>
                      </div>
                      <div className="flex items-center gap-2.5">
                        <div className="h-[5px] flex-1 rounded-[2px] bg-tm-bg overflow-hidden">
                          <div
                            className="h-full rounded-[2px]"
                            style={{ width: `${Math.max(2, ratio)}%`, backgroundColor: color }}
                          />
                        </div>
                        <span className="w-[38px] text-right text-[10px] text-tm-muted tabular-nums">
                          {formatPercent(item.tokens, totalModelTokens)}
                        </span>
                      </div>
                    </div>
                  );
                })
              )}
            </div>
          </div>
        </section>

        {/* 14-Day Bar Trend Chart */}
        <section className="prism-panel overflow-hidden">
          <div className="prism-divider" />
          <div className="px-4 py-3 border-b border-tm-line/60 flex flex-wrap items-center justify-between gap-3">
            <div>
              <h2 className="text-[13px] font-semibold text-tm-text">近 14 天消耗趋势</h2>
              <p className="text-[11px] text-tm-muted mt-0.5">
                {activeHoverPoint ? (
                  <span className="tabular-nums">
                    {activeHoverPoint.localDay} · Token{' '}
                    <strong className="text-tm-text font-semibold">
                      {formatTokens(activeHoverPoint.tokens)}
                    </strong>{' '}
                    · 预估{' '}
                    <strong className="text-tm-accent font-semibold">
                      {formatCurrency(activeHoverPoint.costUsd, currency)}
                    </strong>
                  </span>
                ) : (
                  '按自然日汇总（UTC+8）'
                )}
              </p>
            </div>

            <div className="inline-flex items-center rounded-[4px] border border-tm-line bg-tm-bg p-0.5">
              <button
                type="button"
                onClick={() => setChartMetric('tokens')}
                className={`h-[24px] px-2.5 rounded-[3px] text-[11px] cursor-pointer transition-colors ${
                  chartMetric === 'tokens'
                    ? 'bg-tm-accent text-tm-on-accent font-bold'
                    : 'text-tm-secondary hover:text-tm-text'
                }`}
              >
                Token 量
              </button>
              <button
                type="button"
                onClick={() => setChartMetric('cost')}
                className={`h-[24px] px-2.5 rounded-[3px] text-[11px] cursor-pointer transition-colors ${
                  chartMetric === 'cost'
                    ? 'bg-tm-accent text-tm-on-accent font-bold'
                    : 'text-tm-secondary hover:text-tm-text'
                }`}
              >
                预估费用
              </button>
            </div>
          </div>

          <div className="p-4">
            {dailySeries.length === 0 ? (
              <div className="h-[180px] flex items-center justify-center text-[12px] text-tm-muted">
                暂无 14 天趋势数据
              </div>
            ) : (
              <div className="space-y-2">
                {/* Chart Grid + Bars */}
                <div className="relative h-[184px] pt-5 pb-1 flex items-end gap-1.5 sm:gap-2.5">
                  {/* Horizontal reference gridlines */}
                  <div className="pointer-events-none absolute inset-x-0 top-5 bottom-1 flex flex-col justify-between">
                    {[1, 0.5, 0].map((tick) => (
                      <div key={tick} className="relative w-full border-t border-tm-line/40">
                        {tick > 0 && (
                          <span className="absolute -top-3.5 right-0 text-[9px] text-tm-muted tabular-nums bg-tm-panel pl-1">
                            {chartMetric === 'tokens'
                              ? formatTokens(maxSeriesValue * tick)
                              : formatCurrency(maxSeriesValue * tick, currency)}
                          </span>
                        )}
                      </div>
                    ))}
                  </div>

                  {dailySeries.map((pt, idx) => {
                    const val = chartMetric === 'tokens' ? pt.tokens : pt.costUsd;
                    const heightPct = Math.max(3, Math.round((val / maxSeriesValue) * 100));
                    const isLatest = idx === dailySeries.length - 1;
                    const isHovered = hoveredDay === pt.localDay;
                    const highlighted = isHovered || (!hoveredDay && isLatest);

                    return (
                      <div
                        key={pt.localDay}
                        onMouseEnter={() => setHoveredDay(pt.localDay)}
                        onMouseLeave={() => setHoveredDay(null)}
                        className="relative z-10 flex-1 h-full flex flex-col justify-end group cursor-pointer"
                      >
                        <div className="w-full flex-1 flex items-end">
                          <div
                            style={{ height: `${heightPct}%` }}
                            className={`w-full rounded-t-[3px] transition-colors ${
                              highlighted
                                ? 'bg-tm-accent'
                                : 'bg-tm-text/35 group-hover:bg-tm-accent/80'
                            }`}
                          />
                        </div>
                      </div>
                    );
                  })}
                </div>

                {/* X-Axis Day Labels */}
                <div className="flex items-center gap-1.5 sm:gap-2.5">
                  {dailySeries.map((pt, idx) => {
                    const isLatest = idx === dailySeries.length - 1;
                    const isHovered = hoveredDay === pt.localDay;
                    const showLabel = idx % 2 === 0 || isLatest || isHovered;
                    return (
                      <div
                        key={pt.localDay}
                        className={`flex-1 text-center text-[10px] tabular-nums truncate ${
                          isHovered || (!hoveredDay && isLatest)
                            ? 'text-tm-accent font-semibold'
                            : 'text-tm-muted'
                        }`}
                      >
                        {showLabel ? formatShortDay(pt.localDay) : ''}
                      </div>
                    );
                  })}
                </div>
              </div>
            )}
          </div>

          <div className="px-4 py-2.5 border-t border-tm-line/60 bg-tm-bg/65 flex flex-wrap items-center justify-between gap-2 text-[11px] text-tm-muted">
            <span>费用按公开 API 定价表估算，不代表订阅计划实际扣款。</span>
            <span className="tabular-nums">
              价格表 {usage?.rankingAggregate.pricingVersion || PRICING_SNAPSHOT_VERSION}
            </span>
          </div>
        </section>
      </main>
    </div>
  );
};

const KpiTile: React.FC<{
  label: string;
  value: string;
  detail: string;
  accent?: boolean;
}> = ({ label, value, detail, accent = false }) => (
  <div className="prism-panel prism-panel-interactive overflow-hidden min-h-[104px] flex flex-col justify-between">
    <div className="prism-divider" />
    <div className="px-3.5 py-3 flex-1 flex flex-col justify-between gap-1.5">
      <div className="text-[11px] font-medium text-tm-secondary truncate">{label}</div>
      <div
        className={`h-[36px] flex items-center text-[26px] font-bold tracking-tight tabular-nums leading-none ${
          accent ? 'text-tm-accent' : 'text-tm-text'
        }`}
      >
        {value}
      </div>
      <div className="text-[10px] text-tm-muted tabular-nums truncate">{detail}</div>
    </div>
  </div>
);
