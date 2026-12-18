import { invoke } from '@tauri-apps/api/core';
import type {
  GetRankingsResponse,
  OkResponse,
  RankingMeResponse,
  RankingMetric,
  RankingPeriod,
  SelectBuiltinAvatarResponse,
  SendOtpResponse,
  SessionStatusResponse,
  SyncUsageResponse,
  UpdateCheckResult,
  UpdateNicknameResponse,
  UploadCustomAvatarResponse,
  UsageSnapshot,
} from '../types/ipc';
import { mockBackend } from './mockData';

declare global {
  interface Window {
    __TAURI_INTERNALS__?: unknown;
  }
}

export function isTauriRuntime(): boolean {
  return typeof window !== 'undefined' && typeof window.__TAURI_INTERNALS__ !== 'undefined';
}

function normalizeError(err: unknown): Error {
  if (err instanceof Error) return err;
  if (typeof err === 'string' && err.trim().length > 0) return new Error(err);
  if (err && typeof err === 'object' && 'message' in err) {
    return new Error(String((err as { message: unknown }).message));
  }
  return new Error('服务暂时不可用，请稍后重试');
}

async function callCommand<T>(
  cmd: string,
  args: Record<string, unknown> | undefined,
  fallback: () => Promise<T>,
): Promise<T> {
  if (!isTauriRuntime()) {
    return fallback();
  }
  try {
    return await invoke<T>(cmd, args);
  } catch (err) {
    throw normalizeError(err);
  }
}

/**
 * Clean Tauri 2 IPC adapter covering all 14 commands in `desktop-tauri/IPC-CONTRACT.md`,
 * with automatic realistic mock fallback when running in a standard browser preview.
 */
export const tauriApi = {
  scanUsage(): Promise<UsageSnapshot> {
    return callCommand('scan_usage', undefined, () => mockBackend.scanUsage());
  },

  getSessionStatus(): Promise<SessionStatusResponse> {
    return callCommand('get_session_status', undefined, () => mockBackend.getSessionStatus());
  },

  zopcSendOtp(phone: string): Promise<SendOtpResponse> {
    return callCommand('zopc_send_otp', { phone }, () => mockBackend.sendOtp(phone));
  },

  zopcVerifyOtp(phone: string, code: string): Promise<RankingMeResponse> {
    return callCommand('zopc_verify_otp', { phone, code }, () => mockBackend.verifyOtp(phone, code));
  },

  zopcSpecialLogin(code: string): Promise<RankingMeResponse> {
    return callCommand('zopc_special_login', { code }, () => mockBackend.specialLogin(code));
  },

  zopcGetRankings(metric: RankingMetric, period: RankingPeriod): Promise<GetRankingsResponse> {
    return callCommand('zopc_get_rankings', { metric, period }, () =>
      mockBackend.getRankings(metric, period),
    );
  },

  zopcSyncUsage(): Promise<SyncUsageResponse> {
    return callCommand('zopc_sync_usage', undefined, () => mockBackend.syncUsage());
  },

  zopcSetPrivacy(publicProfile: boolean): Promise<OkResponse> {
    return callCommand('zopc_set_privacy', { publicProfile }, () =>
      mockBackend.setPrivacy(publicProfile),
    );
  },

  zopcLeaveRanking(): Promise<OkResponse> {
    return callCommand('zopc_leave_ranking', undefined, () => mockBackend.leaveRanking());
  },

  zopcUpdateNickname(nickname: string): Promise<UpdateNicknameResponse> {
    return callCommand('zopc_update_nickname', { nickname }, () =>
      mockBackend.updateNickname(nickname),
    );
  },

  zopcSelectBuiltinAvatar(avatarId: string): Promise<SelectBuiltinAvatarResponse> {
    return callCommand('zopc_select_builtin_avatar', { avatarId }, () =>
      mockBackend.selectBuiltinAvatar(avatarId),
    );
  },

  zopcUploadCustomAvatar(pngBase64: string): Promise<UploadCustomAvatarResponse> {
    return callCommand('zopc_upload_custom_avatar', { pngBase64 }, () =>
      mockBackend.uploadCustomAvatar(pngBase64),
    );
  },

  async openDashboardWindow(): Promise<void> {
    if (isTauriRuntime()) {
      await invoke<void>('open_dashboard_window');
      return;
    }
    window.location.hash = '#dashboard';
  },

  async openLeaderboardWindow(): Promise<void> {
    if (isTauriRuntime()) {
      await invoke<void>('open_leaderboard_window');
      return;
    }
    window.location.hash = '#leaderboard';
  },

  checkAppUpdate(force = false): Promise<UpdateCheckResult> {
    return callCommand('check_app_update', { force }, () => mockBackend.checkAppUpdate());
  },

  async openExternalUrl(url: string): Promise<void> {
    if (isTauriRuntime()) {
      await invoke<void>('open_external_url', { url });
      return;
    }
    window.open(url, '_blank', 'noopener,noreferrer');
  },
};
