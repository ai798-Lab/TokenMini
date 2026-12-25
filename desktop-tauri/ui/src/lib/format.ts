import type { CurrencyMode, RankingMetric, RankingPeriod, TimeScope } from '../types/ipc';

export const USD_TO_CNY_RATE = 7.25;
export const PRICING_SNAPSHOT_VERSION = '2026-12-25';

export const PRISM_SERIES_COLORS = [
  '#B5FF39', // Brand Mint
  '#F1F1E9', // Warm White
  '#52C299', // Teal
  '#9EC2E0', // Ice Blue
  '#CCB875', // Sand Amber
  '#9EBA63', // Olive Mint
] as const;

export function formatTokens(n: number): string {
  const abs = Math.abs(n);
  if (abs >= 1_000_000_000) {
    return `${(n / 1_000_000_000).toFixed(2)}B`;
  }
  if (abs >= 1_000_000) {
    return `${(n / 1_000_000).toFixed(abs >= 100_000_000 ? 1 : 2)}M`;
  }
  if (abs >= 1_000) {
    return `${(n / 1_000).toFixed(abs >= 100_000 ? 0 : 1)}K`;
  }
  return Math.round(n).toLocaleString('en-US');
}

export function formatCurrency(usd: number, currency: CurrencyMode): string {
  const val = currency === 'CNY' ? usd * USD_TO_CNY_RATE : usd;
  const symbol = currency === 'CNY' ? '¥' : '$';
  if (val >= 1000) {
    return `${symbol}${val.toLocaleString('en-US', { minimumFractionDigits: 0, maximumFractionDigits: 0 })}`;
  }
  if (val >= 100) {
    return `${symbol}${val.toFixed(1)}`;
  }
  return `${symbol}${val.toFixed(2)}`;
}

export function formatMetricValue(
  value: number,
  metric: RankingMetric,
  currency: CurrencyMode,
): string {
  if (metric === 'tokens') {
    return formatTokens(value);
  }
  return formatCurrency(value / 1_000_000, currency);
}

export function formatRank(rank: number | null | undefined, pad = true): string {
  if (rank == null || rank <= 0) return '暂未上榜';
  return pad ? `#${String(rank).padStart(2, '0')}` : `#${rank}`;
}

export function formatTimeShort(ms: number | null | undefined): string {
  if (!ms) return '';
  const d = new Date(ms);
  const hh = String(d.getHours()).padStart(2, '0');
  const mm = String(d.getMinutes()).padStart(2, '0');
  return `${hh}:${mm}`;
}

export function formatShortDay(localDay: string): string {
  const parts = localDay.split('-');
  if (parts.length === 3) {
    return `${parts[1]}-${parts[2]}`;
  }
  return localDay;
}

export function formatPercent(part: number, total: number): string {
  if (total <= 0) return '0%';
  const pct = (part / total) * 100;
  if (pct < 0.1 && pct > 0) return '<0.1%';
  return `${pct >= 10 ? pct.toFixed(0) : pct.toFixed(1)}%`;
}

/** Exact parity with Swift `RankingProfile.masked(_:)` */
export function maskNickname(raw: string): string {
  const chars = Array.from(raw.trim());
  if (chars.length <= 1) return '＊＊＊';
  return `＊＊＊${chars[chars.length - 1]}`;
}

export function normalizePhoneDigits(raw: string): string {
  const digits = raw.replace(/\D/g, '');
  if (digits.startsWith('86') && digits.length === 13) {
    return digits.slice(2);
  }
  return digits;
}

export const TIME_SCOPE_LABELS: Record<TimeScope, string> = {
  today: '今日',
  last24h: '24h',
  week: '本周',
  month: '本月',
};

export const RANKING_PERIOD_LABELS: Record<RankingPeriod, string> = {
  day: '今日',
  week: '本周',
  month: '本月',
};

export const RANKING_METRIC_LABELS: Record<RankingMetric, string> = {
  tokens: 'Token 消耗榜',
  cost: '预估消费榜',
};
