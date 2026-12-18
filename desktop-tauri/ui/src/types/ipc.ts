export type TimeScope = 'today' | 'last24h' | 'week' | 'month';
export type CurrencyMode = 'CNY' | 'USD';
export type RankingMetric = 'tokens' | 'cost';
export type RankingPeriod = 'day' | 'week' | 'month';
export type SurfaceView = 'popover' | 'dashboard' | 'leaderboard';

export interface UsageBucket {
  tokens: number;
  costUsd: number;
  eventCount: number;
  input: number;
  output: number;
  cacheWrite: number;
  cacheRead: number;
}

export interface ProductSummary {
  id: string;
  label: string;
  tokens: number;
  costUsd: number;
  eventCount: number;
  input: number;
  output: number;
  cacheWrite: number;
  cacheRead: number;
}

export interface ModelSummary {
  model: string;
  tokens: number;
  costUsd: number;
  priced: boolean;
  eventCount: number;
}

export interface DailyPoint {
  localDay: string;
  tokens: number;
  costUsd: number;
}

export interface RankingDailyAggregate {
  localDay: string;
  totalTokens: number;
  estimatedCostMicroUsd: number;
  pricingVersion: string;
  appVersion: string;
}

export interface UsageSnapshot {
  scannedAtMs: number;
  today: UsageBucket;
  last24h: UsageBucket;
  week: UsageBucket;
  month: UsageBucket;
  byProduct: ProductSummary[];
  byModel: ModelSummary[];
  dailySeries: DailyPoint[];
  rankingAggregate: RankingDailyAggregate;
  rankingBackfillAggregates?: RankingDailyAggregate[];
}

export interface RankingProfile {
  id: string;
  displayId: string;
  memberCode?: string | null;
  isMember: boolean;
  nickname: string;
  avatarRef?: string | null;
  avatarUrl?: string | null;
  avatarProfileVersion: string;
  displayMode: string;
  publicProfile: boolean;
  joinedAt: string;
}

export interface RankingStanding {
  rank: number | null;
  value: number;
}

export interface RankingEntry {
  rank: number;
  userId?: string | null;
  name: string;
  displayId?: string | null;
  memberCode?: string | null;
  isMember: boolean;
  avatarRef?: string | null;
  avatarUrl?: string | null;
  isMasked: boolean;
  isMe: boolean;
  value: number;
  tokens: number;
  costMicroUsd: number;
}

export interface RankingListResponse {
  metric: RankingMetric;
  period: string;
  periodStart: string;
  entries: RankingEntry[];
  meEntry?: RankingEntry | null;
}

export interface RankingMeResponse {
  profile: RankingProfile;
  period?: string | null;
  periodStart: string;
  tokens: RankingStanding;
  cost: RankingStanding;
}

export interface SessionStatusResponse {
  isJoined: boolean;
}

export interface SendOtpResponse {
  retryAfterSeconds: number;
}

export interface GetRankingsResponse {
  ranking: RankingListResponse;
  me: RankingMeResponse | null;
}

export interface SyncUsageResponse {
  syncedAtMs: number;
  me: RankingMeResponse | null;
}

export interface OkResponse {
  ok: boolean;
}

export interface UpdateNicknameResponse {
  nickname: string;
}

export interface SelectBuiltinAvatarResponse {
  profileVersion: string;
  avatarRef: string;
}

export interface UploadCustomAvatarResponse {
  profileVersion: string;
  avatarRef: string;
  avatarUrl: string | null;
}

export interface UpdateCheckResult {
  currentVersion: string;
  latestVersion: string;
  updateAvailable: boolean;
  downloadUrl: string;
  sha256?: string | null;
  releaseNotesUrl: string;
  checkedAtMs: number;
}
