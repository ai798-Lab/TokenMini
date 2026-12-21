import React from 'react';
import { ArrowUpRight, CheckCircle2, Download, X } from 'lucide-react';
import { tauriApi } from '../lib/tauri';
import type { UpdateCheckResult } from '../types/ipc';

interface UpdateBannerProps {
  updateInfo: UpdateCheckResult | null;
  dismissedVersion: string | null;
  upToDateNotice: string | null;
  compact?: boolean;
  onDismiss: (version: string) => void;
  onDismissUpToDate: () => void;
}

export const UpdateBanner: React.FC<UpdateBannerProps> = ({
  updateInfo,
  dismissedVersion,
  upToDateNotice,
  compact = false,
  onDismiss,
  onDismissUpToDate,
}) => {
  if (updateInfo?.updateAvailable && dismissedVersion !== updateInfo.latestVersion) {
    return (
      <div
        role="status"
        className={`bg-tm-panel border-b border-tm-line flex items-center justify-between gap-2 ${
          compact ? 'px-3 py-2 text-[11px]' : 'px-[18px] py-2 text-[12px]'
        }`}
      >
        <div className="flex items-center gap-2 min-w-0">
          <span className="shrink-0 inline-flex items-center px-1.5 py-0.5 rounded-[3px] bg-tm-accent text-tm-on-accent text-[10px] font-bold tracking-wide">
            新版本
          </span>
          <span className="text-tm-text font-medium truncate">
            v{updateInfo.latestVersion}
            {!compact && (
              <span className="text-tm-muted font-normal ml-1.5">
                （当前 v{updateInfo.currentVersion}，下载安装即可覆盖升级）
              </span>
            )}
          </span>
        </div>

        <div className="flex items-center gap-1.5 shrink-0">
          <button
            type="button"
            onClick={() => void tauriApi.openExternalUrl(updateInfo.downloadUrl)}
            className="prism-btn prism-btn-primary h-[24px] min-h-[24px] px-2.5 text-[11px]"
          >
            <Download className="w-3 h-3" />
            <span>立即更新</span>
          </button>

          {!compact && (
            <button
              type="button"
              onClick={() => void tauriApi.openExternalUrl(updateInfo.releaseNotesUrl)}
              className="prism-btn h-[24px] min-h-[24px] px-2 text-[11px]"
            >
              <span>更新说明</span>
              <ArrowUpRight className="w-3 h-3" />
            </button>
          )}

          <button
            type="button"
            aria-label="暂不提示此版本"
            onClick={() => onDismiss(updateInfo.latestVersion)}
            className="h-[24px] w-[24px] rounded-[var(--tm-radius-ctrl)] text-tm-muted hover:text-tm-text hover:bg-tm-panel-hi inline-flex items-center justify-center transition-colors cursor-pointer"
          >
            <X className="w-3.5 h-3.5" />
          </button>
        </div>
      </div>
    );
  }

  if (upToDateNotice && !compact) {
    return (
      <div
        role="status"
        className="bg-tm-panel border-b border-tm-line px-[18px] py-2 text-[12px] flex items-center justify-between gap-2"
      >
        <div className="flex items-center gap-2 text-tm-secondary">
          <CheckCircle2 className="w-3.5 h-3.5 text-tm-success shrink-0" />
          <span>{upToDateNotice}</span>
        </div>
        <button
          type="button"
          aria-label="关闭提示"
          onClick={onDismissUpToDate}
          className="h-[22px] w-[22px] rounded-[var(--tm-radius-ctrl)] text-tm-muted hover:text-tm-text inline-flex items-center justify-center cursor-pointer"
        >
          <X className="w-3.5 h-3.5" />
        </button>
      </div>
    );
  }

  return null;
};
