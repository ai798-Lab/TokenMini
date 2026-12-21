import React, { useCallback, useEffect, useRef, useState } from 'react';
import { AlertTriangle, ExternalLink, Loader2, RefreshCw, X } from 'lucide-react';
import { PrismSwitch } from '../components/PrismSwitch';
import { ThemePicker } from '../components/ThemePicker';
import { ZopcAvatar } from '../components/ZopcAvatars';
import { PrivacyLeaveModal } from '../components/modals/PrivacyLeaveModal';
import { ProfileEditorModal } from '../components/modals/ProfileEditorModal';
import { ZopcLoginModal } from '../components/modals/ZopcLoginModal';
import type { ThemeId } from '../lib/themes';
import {
  formatCurrency,
  formatMetricValue,
  formatRank,
  formatTimeShort,
  formatTokens,
  maskNickname,
  PRICING_SNAPSHOT_VERSION,
  RANKING_METRIC_LABELS,
  RANKING_PERIOD_LABELS,
} from '../lib/format';
import { tauriApi } from '../lib/tauri';
import type {
  CurrencyMode,
  RankingEntry,
  RankingListResponse,
  RankingMeResponse,
  RankingMetric,
  RankingPeriod,
  RankingProfile,
} from '../types/ipc';

interface LeaderboardViewProps {
  currency: CurrencyMode;
  onToggleCurrency: () => void;
  theme: ThemeId;
  onChangeTheme: (next: ThemeId) => void;
  isJoined: boolean;
  me: RankingMeResponse | null;
  onSessionStateChange: (joined: boolean, nextMe: RankingMeResponse | null) => void;
}

const METRICS: RankingMetric[] = ['tokens', 'cost'];
const PERIODS: RankingPeriod[] = ['day', 'week', 'month'];

export const LeaderboardView: React.FC<LeaderboardViewProps> = ({
  currency,
  onToggleCurrency,
  theme,
  onChangeTheme,
  isJoined,
  me,
  onSessionStateChange,
}) => {
  const [metric, setMetric] = useState<RankingMetric>('tokens');
  const [period, setPeriod] = useState<RankingPeriod>('day');
  const [ranking, setRanking] = useState<RankingListResponse | null>(null);
  const [loading, setLoading] = useState(true);
  const [syncing, setSyncing] = useState(false);
  const [lastSyncAtMs, setLastSyncAtMs] = useState<number | null>(null);
  const [rankingError, setRankingError] = useState<string | null>(null);
  const [noticeMessage, setNoticeMessage] = useState<string | null>(null);
  const didAutoSyncRef = useRef(false);
  const loadRankingsRef = useRef<() => Promise<void>>(async () => {});

  const [showLoginModal, setShowLoginModal] = useState(false);
  const [showProfileModal, setShowProfileModal] = useState(false);
  const [showPrivacyModal, setShowPrivacyModal] = useState(false);

  const loadRankings = useCallback(async () => {
    setLoading(true);
    setRankingError(null);
    try {
      const res = await tauriApi.zopcGetRankings(metric, period);
      setRanking(res.ranking);
      if (res.me) {
        onSessionStateChange(true, res.me);
      } else if (!isJoined) {
        onSessionStateChange(false, null);
      }
    } catch (err) {
      setRankingError(err instanceof Error ? err.message : '排行榜服务暂时不可用，请稍后重试');
    } finally {
      setLoading(false);
    }
  }, [metric, period, isJoined, onSessionStateChange]);

  loadRankingsRef.current = loadRankings;

  useEffect(() => {
    void loadRankings();
  }, [loadRankings]);

  useEffect(() => {
    if (!isJoined) {
      didAutoSyncRef.current = false;
      return;
    }
    if (didAutoSyncRef.current) return;
    didAutoSyncRef.current = true;
    let cancelled = false;
    setSyncing(true);
    void (async () => {
      try {
        const res = await tauriApi.zopcSyncUsage();
        if (cancelled) return;
        setLastSyncAtMs(res.syncedAtMs);
        await loadRankingsRef.current();
      } catch {
        // Silent auto-sync failure does not block browsing leaderboard.
      } finally {
        if (!cancelled) setSyncing(false);
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [isJoined]);

  const handleSyncNow = async () => {
    if (!isJoined || syncing) return;
    setSyncing(true);
    setNoticeMessage(null);
    try {
      const res = await tauriApi.zopcSyncUsage();
      setLastSyncAtMs(res.syncedAtMs);
      if (res.me) {
        onSessionStateChange(true, res.me);
      }
      await loadRankings();
    } catch (err) {
      setNoticeMessage(
        err instanceof Error ? err.message : '排行榜同步暂时不可用，本地监控不受影响',
      );
    } finally {
      setSyncing(false);
    }
  };

  const handleTogglePrivacy = async (publicProfile: boolean) => {
    setNoticeMessage(null);
    await tauriApi.zopcSetPrivacy(publicProfile);
    if (me) {
      onSessionStateChange(true, {
        ...me,
        profile: {
          ...me.profile,
          publicProfile,
          displayMode: publicProfile ? 'public' : 'masked',
        },
      });
    }
    await loadRankings();
  };

  const handleLeaveRanking = async () => {
    setNoticeMessage(null);
    await tauriApi.zopcLeaveRanking();
    onSessionStateChange(false, null);
    setLastSyncAtMs(null);
    await loadRankings();
  };

  const handleProfileMutated = (patch: Partial<RankingProfile>) => {
    if (me) {
      onSessionStateChange(true, {
        ...me,
        profile: { ...me.profile, ...patch },
      });
    }
    void loadRankings();
  };

  const handleLoginSuccess = (nextMe: RankingMeResponse) => {
    onSessionStateChange(true, nextMe);
    setLastSyncAtMs(Date.now());
    void loadRankings();
  };

  const profile = me?.profile ?? null;
  const isPublic = profile?.publicProfile ?? true;

  const reconcileEntry = (entry: RankingEntry): RankingEntry => {
    if (!entry.isMe || !profile) return entry;
    const freshName = profile.nickname?.trim();
    return {
      ...entry,
      name: freshName && freshName.length > 0 ? freshName : entry.name,
      avatarRef: profile.avatarRef ?? null,
      avatarUrl: profile.avatarUrl ?? null,
      isMasked: !profile.publicProfile,
    };
  };

  const displayEntries = (ranking?.entries ?? []).map(reconcileEntry);
  const displayMeEntry = ranking?.meEntry ? reconcileEntry(ranking.meEntry) : null;

  return (
    <div className="min-h-full tm-surface flex flex-col">
      {/* Header + Signature 96px Mint Divider */}
      <header className="sticky top-0 z-20 bg-tm-bg/95 backdrop-blur-sm">
        <div className="px-[18px] py-3.5 flex items-center justify-between gap-3">
          <div className="flex items-center gap-2.5 min-w-0">
            <span
              className={`h-2 w-2 rounded-full shrink-0 ${
                isJoined ? 'bg-tm-success' : 'bg-tm-secondary'
              }`}
            />
            <div className="min-w-0">
              <h1 className="text-[18px] font-bold text-tm-text leading-tight">消耗排行</h1>
              <p className="text-[11px] text-tm-secondary truncate mt-0.5">
                {isJoined
                  ? '已接入 ZOPC 官网账号 · 每日汇总自动同步'
                  : '查看你的 Token 消耗排在第几 · 无需登录也可浏览'}
              </p>
            </div>
          </div>

          <div className="flex items-center gap-2 shrink-0">
            <ThemePicker theme={theme} onChange={onChangeTheme} />
            <button
              type="button"
              onClick={onToggleCurrency}
              className="prism-btn tabular-nums"
              title="切换货币单位"
            >
              {currency === 'CNY' ? '¥ CNY' : '$ USD'}
            </button>
            <a
              href="https://tokenmini.cc/rankings"
              target="_blank"
              rel="noreferrer"
              className="prism-btn text-tm-accent hover:text-tm-accent"
            >
              <span>网页榜单</span>
              <ExternalLink className="w-3 h-3" />
            </a>
          </div>
        </div>
        <div className="prism-divider" />
      </header>

      {/* Scrollable Page Content */}
      <main className="flex-1 px-[18px] py-4 space-y-3.5 max-w-[760px] w-full mx-auto">
        {/* Warning / Notice Banner */}
        {noticeMessage && (
          <div className="flex items-center gap-2.5 rounded-[6px] border border-tm-warning/35 bg-tm-warning/10 px-3 py-2.5">
            <AlertTriangle className="w-4 h-4 text-tm-warning shrink-0" />
            <span className="text-[12px] text-tm-text flex-1">{noticeMessage}</span>
            <button
              type="button"
              onClick={() => setNoticeMessage(null)}
              aria-label="关闭提示"
              className="text-tm-secondary hover:text-tm-text cursor-pointer"
            >
              <X className="w-3.5 h-3.5" />
            </button>
          </div>
        )}

        {/* ZOPC Identity & Dual-Standing Card */}
        <section className="prism-panel overflow-hidden">
          <div className="prism-divider" />
          <div className="p-4">
            {isJoined && profile ? (
              <div className="space-y-3.5">
                {/* Identity Row */}
                <div className="flex flex-wrap items-center justify-between gap-3">
                  <div className="flex items-center gap-3 min-w-0">
                    <ZopcAvatar
                      avatarRef={profile.avatarRef}
                      avatarUrl={profile.avatarUrl}
                      fallbackText={profile.nickname}
                      isMember={profile.isMember}
                      size={42}
                    />
                    <div className="min-w-0">
                      <div className="flex items-center gap-1.5 flex-wrap">
                        <span className="text-[14px] font-semibold text-tm-text truncate max-w-[200px]">
                          {profile.nickname}
                        </span>
                        {profile.displayId && (
                          <span
                            className={`text-[11px] font-semibold tabular-nums px-1.5 py-0.5 rounded-[4px] border leading-none ${
                              profile.isMember
                                ? 'text-tm-accent bg-tm-accent/10 border-tm-accent/50'
                                : 'text-tm-secondary bg-transparent border-tm-line'
                            }`}
                          >
                            {profile.isMember ? profile.displayId : `ID ${profile.displayId}`}
                          </span>
                        )}
                      </div>
                      <div className="flex items-center gap-1.5 text-[11px] text-tm-muted mt-1">
                        <span>
                          {profile.isMember ? 'ZOPC 官网会员 · 资料双向同步' : 'ZOPC 官网注册用户'}
                        </span>
                        {syncing ? (
                          <span className="text-tm-accent">· 同步中</span>
                        ) : lastSyncAtMs ? (
                          <span className="tabular-nums">· {formatTimeShort(lastSyncAtMs)}</span>
                        ) : null}
                      </div>
                    </div>
                  </div>

                  <div className="flex items-center gap-1.5 shrink-0">
                    <button
                      type="button"
                      onClick={() => setShowProfileModal(true)}
                      className="prism-btn text-tm-text"
                    >
                      编辑资料
                    </button>
                    <button
                      type="button"
                      onClick={handleSyncNow}
                      disabled={syncing}
                      className="prism-btn text-tm-accent hover:text-tm-accent"
                    >
                      {syncing && <Loader2 className="w-3 h-3 animate-spin" />}
                      <span>立即同步</span>
                    </button>
                  </div>
                </div>

                {/* Dual KPI Standing Tiles */}
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
                  <StandingTile
                    title={`Token 消耗榜名次 · ${RANKING_PERIOD_LABELS[period]}`}
                    rank={me?.tokens.rank}
                    value={formatTokens(me?.tokens.value ?? 0)}
                  />
                  <StandingTile
                    title={`预估消费榜名次 · ${RANKING_PERIOD_LABELS[period]}`}
                    rank={me?.cost.rank}
                    value={formatCurrency((me?.cost.value ?? 0) / 1_000_000, currency)}
                  />
                </div>

                {/* Inline Default-Public Privacy Toggle Row */}
                <div className="pt-3 border-t border-tm-line/55 flex flex-wrap items-center justify-between gap-3">
                  <div className="flex items-center gap-3 min-w-0">
                    <PrismSwitch
                      checked={isPublic}
                      onChange={(next) => {
                        handleTogglePrivacy(next).catch((err) => {
                          setNoticeMessage(
                            err instanceof Error ? err.message : '隐私状态更新失败',
                          );
                        });
                      }}
                      ariaLabel="公开展示头像、昵称与 ID"
                    />
                    <div className="min-w-0">
                      <div className="text-[12px] text-tm-text">公开展示头像、昵称与 ID</div>
                      <div className="text-[11px] text-tm-muted truncate">
                        {isPublic
                          ? '默认公开 · 与 ZOPC 官网身份保持一致'
                          : `已开启隐私保护 · 他人看到：${maskNickname(profile.nickname)}`}
                      </div>
                    </div>
                  </div>
                  <button
                    type="button"
                    onClick={() => setShowPrivacyModal(true)}
                    className="prism-btn shrink-0"
                  >
                    隐私与退出
                  </button>
                </div>
              </div>
            ) : (
              /* Guest Join Card */
              <div className="space-y-3">
                <div className="flex items-center justify-between gap-2 flex-wrap">
                  <h2 className="text-[13px] font-semibold text-tm-text">
                    登录 ZOPC 账号，自动加入排行榜
                  </h2>
                  <span className="text-[11px] font-medium text-tm-accent">
                    默认公开 · 可随时打码
                  </span>
                </div>
                <p className="text-[12px] text-tm-secondary leading-relaxed">
                  App 内直接输入手机号验证码登录，无需跳浏览器。新手机号将自动注册成为 ZOPC
                  官网用户；ZOPC 会员自动同步官网头像、昵称与会员编号。仅上传上海时区每日总 Token
                  与预估消费，不上传对话、代码路径或凭证。
                </p>
                <div className="flex items-center justify-between gap-3 flex-wrap pt-0.5">
                  <button
                    type="button"
                    onClick={() => setShowLoginModal(true)}
                    className="prism-btn prism-btn-primary h-[30px] px-3.5 text-[12px]"
                  >
                    手机号验证码登录并加入
                  </button>
                  <span className="text-[11px] text-tm-muted">不登录不影响本地监控</span>
                </div>
              </div>
            )}
          </div>
        </section>

        {/* Dual Leaderboard List Card */}
        <section className="prism-panel overflow-hidden flex flex-col">
          {/* Metric + Period Controls */}
          <div className="px-4 py-3 border-b border-tm-line/70 flex flex-wrap items-center justify-between gap-2.5">
            <div
              className="inline-flex items-center rounded-[4px] border border-tm-line bg-tm-bg p-0.5"
              role="tablist"
              aria-label="榜单指标"
            >
              {METRICS.map((m) => {
                const active = metric === m;
                return (
                  <button
                    key={m}
                    type="button"
                    role="tab"
                    aria-selected={active}
                    onClick={() => setMetric(m)}
                    className={`h-[26px] px-3 rounded-[3px] text-[11px] transition-colors cursor-pointer ${
                      active
                        ? 'bg-tm-accent text-tm-on-accent font-bold'
                        : 'text-tm-secondary hover:text-tm-text hover:bg-tm-panel-hi font-medium'
                    }`}
                  >
                    {RANKING_METRIC_LABELS[m]}
                  </button>
                );
              })}
            </div>

            <div className="flex items-center gap-1.5">
              {PERIODS.map((p) => {
                const active = period === p;
                return (
                  <button
                    key={p}
                    type="button"
                    onClick={() => setPeriod(p)}
                    className={`h-[26px] px-2.5 rounded-[4px] border text-[11px] transition-colors cursor-pointer ${
                      active
                        ? 'border-tm-accent/60 bg-tm-panel-hi text-tm-accent font-semibold'
                        : 'border-tm-line bg-transparent text-tm-secondary hover:text-tm-text hover:bg-tm-panel-hi/60 font-medium'
                    }`}
                  >
                    {RANKING_PERIOD_LABELS[p]}
                  </button>
                );
              })}

              <button
                type="button"
                onClick={() => void loadRankings()}
                disabled={loading}
                aria-label="刷新榜单"
                className="prism-btn h-[26px] w-[26px] p-0"
              >
                <RefreshCw className={`w-3 h-3 ${loading ? 'animate-spin text-tm-accent' : ''}`} />
              </button>
            </div>
          </div>

          {/* Column Header */}
          <div className="px-4 py-2 border-b border-tm-line/55 bg-tm-bg/70 flex items-center justify-between text-[11px] text-tm-muted">
            <div className="flex items-center gap-3">
              <span className="w-7">名次</span>
              <span>成员 / ID</span>
            </div>
            <span>
              {metric === 'tokens' ? 'Token 消耗（含估算费用）' : '预估消费（含 Token）'}
            </span>
          </div>

          {/* Rows Area (with sticky bottom `meEntry` when present) */}
          <div className="relative max-h-[420px] overflow-y-auto">
            {loading ? (
              <div className="py-12 flex items-center justify-center gap-2 text-[12px] text-tm-secondary">
                <Loader2 className="w-4 h-4 animate-spin text-tm-accent" />
                <span>正在读取榜单…</span>
              </div>
            ) : rankingError ? (
              <div className="py-10 px-4 text-center space-y-2.5">
                <p className="text-[12px] text-tm-secondary">{rankingError}</p>
                <div>
                  <button
                    type="button"
                    onClick={() => void loadRankings()}
                    className="prism-btn text-tm-accent"
                  >
                    重新加载
                  </button>
                </div>
                <p className="text-[11px] text-tm-muted">本地监控不受影响</p>
              </div>
            ) : displayEntries.length > 0 ? (
              <>
                <div className="divide-y divide-tm-line/35">
                  {displayEntries.map((entry) => (
                    <RankingRow
                      key={`${entry.rank}-${entry.userId ?? entry.name}`}
                      entry={entry}
                      metric={metric}
                      currency={currency}
                    />
                  ))}
                </div>

                {/* Sticky bottom 「我的当前位置」when `meEntry` present */}
                {displayMeEntry && (
                  <div className="sticky bottom-0 z-10 border-t border-tm-accent/50 bg-tm-panel-hi shadow-[0_-6px_16px_rgba(11,13,12,0.75)]">
                    <div className="px-4 pt-2 text-[11px] font-medium text-tm-accent">
                      我的当前位置
                    </div>
                    <RankingRow entry={displayMeEntry} metric={metric} currency={currency} />
                  </div>
                )}
              </>
            ) : (
              <div className="py-12 px-4 text-center text-[12px] text-tm-secondary">
                当前周期还没有人上榜。登录后你可以成为第一位。
              </div>
            )}
          </div>

          {/* API Estimate Footnote */}
          <div className="px-4 py-2.5 border-t border-tm-line/55 bg-tm-bg/75 flex flex-wrap items-center justify-between gap-2 text-[11px] text-tm-muted">
            <span>
              {metric === 'cost'
                ? '费用为按公开模型价格计算的 API 等价预估，不代表订阅实际扣款。'
                : '按上海时区（UTC+8）按日汇总统计，仅上报总量。'}
            </span>
            <span className="tabular-nums">价格表 {PRICING_SNAPSHOT_VERSION}</span>
          </div>
        </section>
      </main>

      {/* Modals */}
      <ZopcLoginModal
        open={showLoginModal}
        onClose={() => setShowLoginModal(false)}
        onSuccess={handleLoginSuccess}
      />

      <ProfileEditorModal
        open={showProfileModal}
        onClose={() => setShowProfileModal(false)}
        profile={profile}
        onProfileMutated={handleProfileMutated}
      />

      <PrivacyLeaveModal
        open={showPrivacyModal}
        onClose={() => setShowPrivacyModal(false)}
        profile={profile}
        onTogglePublic={handleTogglePrivacy}
        onConfirmLeave={handleLeaveRanking}
      />
    </div>
  );
};

const StandingTile: React.FC<{
  title: string;
  rank: number | null | undefined;
  value: string;
}> = ({ title, rank, value }) => (
  <div className="rounded-[6px] border border-tm-line bg-tm-panel-hi px-3 py-2.5 space-y-1">
    <div className="text-[11px] text-tm-secondary">{title}</div>
    <div className="flex items-baseline justify-between gap-2">
      <span
        className={`text-[22px] font-bold tabular-nums leading-tight ${
          rank ? 'text-tm-accent' : 'text-tm-secondary'
        }`}
      >
        {formatRank(rank)}
      </span>
      <span className="text-[13px] font-semibold text-tm-text tabular-nums">{value}</span>
    </div>
  </div>
);

const RankingRow: React.FC<{
  entry: RankingEntry;
  metric: RankingMetric;
  currency: CurrencyMode;
}> = ({ entry, metric, currency }) => {
  const hideToOthers = entry.isMasked && !entry.isMe;
  const isTop3 = entry.rank <= 3;
  const primaryVal = formatMetricValue(entry.value, metric, currency);
  const secondaryVal =
    metric === 'tokens'
      ? entry.costMicroUsd > 0
        ? `约 ${formatCurrency(entry.costMicroUsd / 1_000_000, currency)}`
        : ''
      : entry.tokens > 0
        ? formatTokens(entry.tokens)
        : '';

  return (
    <div
      className={`relative px-4 py-2.5 flex items-center gap-3 ${
        entry.isMe
          ? 'bg-tm-accent/8'
          : isTop3
            ? 'bg-tm-panel-hi/45'
            : 'bg-transparent hover:bg-tm-panel-hi/35'
      } transition-colors`}
    >
      {entry.isMe && <span className="absolute left-0 top-0 bottom-0 w-[2px] bg-tm-accent" />}

      {/* Rank */}
      <span
        className={`w-7 shrink-0 text-[13px] font-bold tabular-nums ${
          entry.rank === 1 || entry.isMe
            ? 'text-tm-accent'
            : isTop3
              ? 'text-tm-text'
              : 'text-tm-muted'
        }`}
      >
        {String(entry.rank).padStart(2, '0')}
      </span>

      {/* Avatar */}
      <ZopcAvatar
        avatarRef={entry.avatarRef}
        avatarUrl={entry.avatarUrl}
        fallbackText={entry.name}
        isMember={entry.isMember}
        masked={hideToOthers}
        size={30}
      />

      {/* Name + Badges + ID */}
      <div className="flex-1 min-w-0">
        <div className="flex items-center gap-1.5 flex-wrap">
          <span
            className={`text-[13px] text-tm-text truncate max-w-[180px] ${
              isTop3 || entry.isMe ? 'font-semibold' : 'font-medium'
            }`}
          >
            {entry.name}
          </span>
          {entry.isMe && (
            <span className="rounded-[3px] bg-tm-accent px-1.5 py-[1px] text-[10px] font-bold text-tm-on-accent leading-tight">
              你
            </span>
          )}
          {entry.isMember && (
            <span className="rounded-[3px] border border-tm-accent/45 px-1.5 py-[1px] text-[10px] font-semibold text-tm-accent leading-tight">
              ZOPC
            </span>
          )}
          {entry.isMe && entry.isMasked && (
            <span className="text-[11px] text-tm-muted">（对外打码）</span>
          )}
        </div>
        {entry.displayId && (
          <div className="text-[11px] text-tm-muted tabular-nums truncate mt-0.5">
            {entry.displayId}
          </div>
        )}
      </div>

      {/* Values */}
      <div className="text-right shrink-0 tabular-nums">
        <div
          className={`text-[13px] font-bold ${
            entry.rank === 1 || entry.isMe ? 'text-tm-accent' : 'text-tm-text'
          }`}
        >
          {primaryVal}
        </div>
        {secondaryVal && <div className="text-[11px] text-tm-muted mt-0.5">{secondaryVal}</div>}
      </div>
    </div>
  );
};
