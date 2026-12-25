import type {
  DailyPoint,
  GetRankingsResponse,
  RankingEntry,
  RankingMeResponse,
  RankingMetric,
  RankingPeriod,
  RankingProfile,
  SelectBuiltinAvatarResponse,
  SendOtpResponse,
  SessionStatusResponse,
  SyncUsageResponse,
  UpdateNicknameResponse,
  UploadCustomAvatarResponse,
  UsageSnapshot,
} from '../types/ipc';
import { maskNickname, PRICING_SNAPSHOT_VERSION } from './format';

function build14DaySeries(): DailyPoint[] {
  const tokensBase = [
    18_420_000, 26_150_000, 21_890_000, 34_600_000, 29_140_000, 14_230_000, 19_750_000,
    38_920_000, 44_180_000, 31_560_000, 47_810_000, 52_340_000, 39_620_000, 28_460_000,
  ];
  const costBase = [
    14.2, 21.8, 17.4, 29.6, 24.1, 11.3, 15.9,
    32.8, 37.5, 26.2, 41.9, 46.8, 34.2, 24.65,
  ];
  const today = new Date();
  return tokensBase.map((tokens, idx) => {
    const d = new Date(today);
    d.setDate(today.getDate() - (tokensBase.length - 1 - idx));
    const y = d.getFullYear();
    const m = String(d.getMonth() + 1).padStart(2, '0');
    const day = String(d.getDate()).padStart(2, '0');
    return {
      localDay: `${y}-${m}-${day}`,
      tokens,
      costUsd: costBase[idx],
    };
  });
}

export function createMockUsageSnapshot(): UsageSnapshot {
  const dailySeries = build14DaySeries();
  const latest = dailySeries[dailySeries.length - 1];

  return {
    scannedAtMs: Date.now(),
    today: {
      tokens: 28_460_000,
      costUsd: 24.65,
      eventCount: 184,
      input: 3_180_000,
      output: 1_240_000,
      cacheWrite: 2_690_000,
      cacheRead: 21_350_000,
    },
    last24h: {
      tokens: 41_920_000,
      costUsd: 35.84,
      eventCount: 263,
      input: 4_720_000,
      output: 1_890_000,
      cacheWrite: 3_950_000,
      cacheRead: 31_360_000,
    },
    week: {
      tokens: 246_180_000,
      costUsd: 212.40,
      eventCount: 1_428,
      input: 28_450_000,
      output: 11_320_000,
      cacheWrite: 23_110_000,
      cacheRead: 183_300_000,
    },
    month: {
      tokens: 447_070_000,
      costUsd: 378.35,
      eventCount: 2_896,
      input: 52_640_000,
      output: 21_080_000,
      cacheWrite: 41_850_000,
      cacheRead: 331_500_000,
    },
    byProduct: [
      {
        id: 'claude-code',
        label: 'Claude Code',
        tokens: 189_420_000,
        costUsd: 164.20,
        eventCount: 1_184,
        input: 21_300_000,
        output: 8_940_000,
        cacheWrite: 19_480_000,
        cacheRead: 139_700_000,
      },
      {
        id: 'codex-cli',
        label: 'Codex CLI',
        tokens: 126_850_000,
        costUsd: 121.45,
        eventCount: 842,
        input: 16_200_000,
        output: 6_350_000,
        cacheWrite: 11_800_000,
        cacheRead: 92_500_000,
      },
      {
        id: 'antigravity',
        label: 'Antigravity',
        tokens: 94_310_000,
        costUsd: 78.90,
        eventCount: 628,
        input: 10_820_000,
        output: 4_290_000,
        cacheWrite: 8_420_000,
        cacheRead: 70_780_000,
      },
      {
        id: 'gemini-cli',
        label: 'Gemini CLI',
        tokens: 36_490_000,
        costUsd: 13.80,
        eventCount: 242,
        input: 4_320_000,
        output: 1_500_000,
        cacheWrite: 2_150_000,
        cacheRead: 28_520_000,
      },
    ],
    byModel: [
      {
        model: 'claude-opus-5-5',
        tokens: 158_640_000,
        costUsd: 148.60,
        priced: true,
        eventCount: 924,
      },
      {
        model: 'gpt-6.3-astra',
        tokens: 112_380_000,
        costUsd: 114.20,
        priced: true,
        eventCount: 736,
      },
      {
        model: 'claude-sonnet-5-5',
        tokens: 74_910_000,
        costUsd: 54.15,
        priced: true,
        eventCount: 548,
      },
      {
        model: 'gemini-4-neon',
        tokens: 58_420_000,
        costUsd: 38.40,
        priced: true,
        eventCount: 392,
      },
      {
        model: 'deepseek-v4.1-flash',
        tokens: 31_240_000,
        costUsd: 23.00,
        priced: true,
        eventCount: 214,
      },
      {
        model: 'local-preview-exp',
        tokens: 11_480_000,
        costUsd: 0,
        priced: false,
        eventCount: 82,
      },
    ],
    dailySeries,
    rankingAggregate: {
      localDay: latest.localDay,
      totalTokens: 28_460_000,
      estimatedCostMicroUsd: 24_650_000,
      pricingVersion: PRICING_SNAPSHOT_VERSION,
      appVersion: '0.18.4',
    },
  };
}

interface MockState {
  isJoined: boolean;
  profile: RankingProfile;
  profileVersionSeq: number;
  lastSyncedAtMs: number;
}

const mockState: MockState = {
  isJoined: true,
  profileVersionSeq: 4,
  lastSyncedAtMs: Date.now() - 4 * 60_000,
  profile: {
    id: 'usr_zopc_0128',
    displayId: 'ZOPC 0128',
    memberCode: 'ZOPC 0128',
    isMember: true,
    nickname: '林深见码',
    avatarRef: 'sym-prism',
    avatarUrl: null,
    avatarProfileVersion: 'v4',
    displayMode: 'public',
    publicProfile: true,
    joinedAt: '2026-11-02T08:15:00Z',
  },
};

export function setMockJoinedForPreview(joined: boolean): void {
  mockState.isJoined = joined;
}

interface PeerSeed {
  userId: string;
  name: string;
  displayId: string;
  memberCode: string | null;
  isMember: boolean;
  avatarRef: string;
  isMasked: boolean;
  dayTokens: number;
  dayCostMicro: number;
}

const PEER_SEEDS: PeerSeed[] = [
  {
    userId: 'u_001',
    name: '陈默架构',
    displayId: 'ZOPC 0007',
    memberCode: 'ZOPC 0007',
    isMember: true,
    avatarRef: 'sym-eclipse',
    isMasked: false,
    dayTokens: 89_420_000,
    dayCostMicro: 84_200_000,
  },
  {
    userId: 'u_002',
    name: 'Kai.Build',
    displayId: 'ZOPC 0042',
    memberCode: 'ZOPC 0042',
    isMember: true,
    avatarRef: 'sym-mobius',
    isMasked: false,
    dayTokens: 71_850_000,
    dayCostMicro: 63_900_000,
  },
  {
    userId: 'u_003',
    name: '＊＊＊川',
    displayId: 'ZOPC 会员',
    memberCode: null,
    isMember: true,
    avatarRef: 'sym-pyramid',
    isMasked: true,
    dayTokens: 64_120_000,
    dayCostMicro: 57_400_000,
  },
  {
    userId: 'u_004',
    name: '星尘工厂',
    displayId: 'ZOPC 0089',
    memberCode: 'ZOPC 0089',
    isMember: true,
    avatarRef: 'sym-lighthouse',
    isMasked: false,
    dayTokens: 52_340_000,
    dayCostMicro: 45_100_000,
  },
  {
    userId: 'u_005',
    name: 'Avery_Dev',
    displayId: 'U-84219',
    memberCode: null,
    isMember: false,
    avatarRef: 'sym-compass',
    isMasked: false,
    dayTokens: 43_680_000,
    dayCostMicro: 39_800_000,
  },
  {
    userId: 'u_006',
    name: '零度推理',
    displayId: 'ZOPC 0204',
    memberCode: 'ZOPC 0204',
    isMember: true,
    avatarRef: 'sym-labyrinth',
    isMasked: false,
    dayTokens: 38_910_000,
    dayCostMicro: 34_600_000,
  },
  {
    userId: 'u_007',
    name: '＊＊＊然',
    displayId: '已隐藏 ID',
    memberCode: null,
    isMember: false,
    avatarRef: 'sym-hourglass',
    isMasked: true,
    dayTokens: 34_500_000,
    dayCostMicro: 31_200_000,
  },
  {
    userId: 'u_008',
    name: '白鸦实验室',
    displayId: 'ZOPC 0311',
    memberCode: 'ZOPC 0311',
    isMember: true,
    avatarRef: 'sym-wave',
    isMasked: false,
    dayTokens: 31_220_000,
    dayCostMicro: 28_100_000,
  },
  {
    userId: 'u_009',
    name: 'Milo_Rust',
    displayId: 'U-91042',
    memberCode: null,
    isMember: false,
    avatarRef: 'sym-arch',
    isMasked: false,
    dayTokens: 24_180_000,
    dayCostMicro: 19_900_000,
  },
  {
    userId: 'u_010',
    name: '南山码农',
    displayId: 'ZOPC 0419',
    memberCode: 'ZOPC 0419',
    isMember: true,
    avatarRef: 'sym-infinity',
    isMasked: false,
    dayTokens: 19_650_000,
    dayCostMicro: 16_400_000,
  },
];

function periodMultiplier(period: RankingPeriod): number {
  if (period === 'day') return 1;
  if (period === 'week') return 6.4;
  return 18.2;
}

function periodStartDate(period: RankingPeriod): string {
  const now = new Date();
  const d = new Date(now);
  if (period === 'week') {
    const day = d.getDay() || 7;
    d.setDate(d.getDate() - (day - 1));
  } else if (period === 'month') {
    d.setDate(1);
  }
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
}

function buildMockRankings(metric: RankingMetric, period: RankingPeriod): GetRankingsResponse {
  const mult = periodMultiplier(period);
  const myTokens = Math.round(28_460_000 * mult);
  const myCostMicro = Math.round(24_650_000 * mult);

  const rawRows: Array<Omit<RankingEntry, 'rank'>> = PEER_SEEDS.map((p) => {
    const tokens = Math.round(p.dayTokens * mult);
    const costMicroUsd = Math.round(p.dayCostMicro * mult);
    return {
      userId: p.userId,
      name: p.name,
      displayId: p.displayId,
      memberCode: p.memberCode,
      isMember: p.isMember,
      avatarRef: p.avatarRef,
      avatarUrl: null,
      isMasked: p.isMasked,
      isMe: false,
      value: metric === 'tokens' ? tokens : costMicroUsd,
      tokens,
      costMicroUsd,
    };
  });

  if (mockState.isJoined) {
    const prof = mockState.profile;
    rawRows.push({
      userId: prof.id,
      name: prof.publicProfile ? prof.nickname : maskNickname(prof.nickname),
      displayId: prof.displayId,
      memberCode: prof.memberCode ?? null,
      isMember: prof.isMember,
      avatarRef: prof.avatarRef ?? null,
      avatarUrl: prof.avatarUrl ?? null,
      isMasked: !prof.publicProfile,
      isMe: true,
      value: metric === 'tokens' ? myTokens : myCostMicro,
      tokens: myTokens,
      costMicroUsd: myCostMicro,
    });
  }

  rawRows.sort((a, b) => b.value - a.value);

  const ranked: RankingEntry[] = rawRows.map((row, idx) => ({
    ...row,
    rank: idx + 1,
  }));

  const meInList = ranked.find((e) => e.isMe) ?? null;

  // Compute standing on both metrics for `me`
  const tokenSorted = [...rawRows].sort((a, b) => b.tokens - a.tokens);
  const costSorted = [...rawRows].sort((a, b) => b.costMicroUsd - a.costMicroUsd);
  const tokenRank = mockState.isJoined ? tokenSorted.findIndex((r) => r.isMe) + 1 : null;
  const costRank = mockState.isJoined ? costSorted.findIndex((r) => r.isMe) + 1 : null;

  const me: RankingMeResponse | null = mockState.isJoined
    ? {
        profile: { ...mockState.profile },
        period,
        periodStart: periodStartDate(period),
        tokens: { rank: tokenRank && tokenRank > 0 ? tokenRank : null, value: myTokens },
        cost: { rank: costRank && costRank > 0 ? costRank : null, value: myCostMicro },
      }
    : null;

  return {
    ranking: {
      metric,
      period,
      periodStart: periodStartDate(period),
      entries: ranked,
      meEntry: meInList,
    },
    me,
  };
}

export const mockBackend = {
  async scanUsage(): Promise<UsageSnapshot> {
    await delay(140);
    return createMockUsageSnapshot();
  },

  async getSessionStatus(): Promise<SessionStatusResponse> {
    return { isJoined: mockState.isJoined };
  },

  async sendOtp(phone: string): Promise<SendOtpResponse> {
    await delay(220);
    const digits = phone.replace(/\D/g, '');
    if (digits.length < 11) {
      throw new Error('请输入有效的 11 位中国大陆手机号');
    }
    return { retryAfterSeconds: 60 };
  },

  async verifyOtp(phone: string, code: string): Promise<RankingMeResponse> {
    await delay(280);
    const digits = phone.replace(/\D/g, '');
    if (digits.length < 11) {
      throw new Error('请输入有效的 11 位中国大陆手机号');
    }
    if (code.trim().length < 4) {
      throw new Error('验证码错误或已过期，请重新输入');
    }
    mockState.isJoined = true;
    mockState.lastSyncedAtMs = Date.now();
    return buildMockRankings('tokens', 'week').me!;
  },

  async specialLogin(code: string): Promise<RankingMeResponse> {
    await delay(260);
    if (code.trim().length < 4) {
      throw new Error('访问码无效或已过期，请核对后重试');
    }
    mockState.isJoined = true;
    mockState.lastSyncedAtMs = Date.now();
    return buildMockRankings('tokens', 'week').me!;
  },

  async getRankings(metric: RankingMetric, period: RankingPeriod): Promise<GetRankingsResponse> {
    await delay(150);
    return buildMockRankings(metric, period);
  },

  async syncUsage(): Promise<SyncUsageResponse> {
    await delay(220);
    mockState.lastSyncedAtMs = Date.now();
    return {
      syncedAtMs: mockState.lastSyncedAtMs,
      me: mockState.isJoined ? buildMockRankings('tokens', 'week').me : null,
    };
  },

  async setPrivacy(publicProfile: boolean): Promise<{ ok: boolean }> {
    await delay(140);
    mockState.profile = {
      ...mockState.profile,
      publicProfile,
      displayMode: publicProfile ? 'public' : 'masked',
    };
    return { ok: true };
  },

  async leaveRanking(): Promise<{ ok: boolean }> {
    await delay(200);
    mockState.isJoined = false;
    return { ok: true };
  },

  async updateNickname(nickname: string): Promise<UpdateNicknameResponse> {
    await delay(180);
    const trimmed = nickname.trim();
    const len = Array.from(trimmed).length;
    if (len < 1 || len > 24 || /[\r\n]/.test(trimmed)) {
      throw new Error('昵称长度需为 1 至 24 字且不含换行等控制字符');
    }
    mockState.profile = {
      ...mockState.profile,
      nickname: trimmed,
    };
    return { nickname: trimmed };
  },

  async selectBuiltinAvatar(avatarId: string): Promise<SelectBuiltinAvatarResponse> {
    await delay(160);
    mockState.profileVersionSeq += 1;
    const nextVersion = `v${mockState.profileVersionSeq}`;
    mockState.profile = {
      ...mockState.profile,
      avatarRef: avatarId,
      avatarUrl: null,
      avatarProfileVersion: nextVersion,
    };
    return {
      profileVersion: nextVersion,
      avatarRef: avatarId,
    };
  },

  async uploadCustomAvatar(pngBase64: string): Promise<UploadCustomAvatarResponse> {
    await delay(260);
    mockState.profileVersionSeq += 1;
    const nextVersion = `v${mockState.profileVersionSeq}`;
    const avatarRef = `custom:${nextVersion}`;
    const avatarUrl = `data:image/png;base64,${pngBase64}`;
    mockState.profile = {
      ...mockState.profile,
      avatarRef,
      avatarUrl,
      avatarProfileVersion: nextVersion,
    };
    return {
      profileVersion: nextVersion,
      avatarRef,
      avatarUrl,
    };
  },

  async checkAppUpdate() {
    await delay(120);
    return {
      currentVersion: '0.18.4',
      latestVersion: '0.18.4',
      updateAvailable: false,
      downloadUrl: 'https://tokenmini.cc/zh/',
      sha256: null,
      releaseNotesUrl: 'https://github.com/ai798-Lab/TokenMini/releases/tag/v0.18.4',
      checkedAtMs: Date.now(),
    };
  },
};

function delay(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}
