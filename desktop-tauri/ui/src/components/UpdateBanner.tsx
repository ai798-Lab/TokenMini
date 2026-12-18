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
        className={`bg-[#151A16] border-b border-[#404B39] flex items-center justify-between gap-2 ${
          compact ? 'px-3 py-2 text-[11px]' : 'px-[18px] py-2 text-[12px]'
        }`}
      >
        <div className="flex items-center gap-2 min-w-0">
          <span className="shrink-0 inline-flex items-center px-1.5 py-0.5 rounded-[3px] bg-[#B5FF39] text-[#0B0D0C] text-[10px] font-bold tracking-wide">
            新版本
          </span>
          <span className="text-[#F1F1E9] font-medium truncate">
            v{updateInfo.latestVersion}
            {!compact && (
              <span className="text-[#9AA88E] font-normal ml-1.5">
                （当前 v{updateInfo.currentVersion}，下载安装即可覆盖升级）
              </span>
            )}
          </span>
        </div>

        <div className="flex items-center gap-1.5 shrink-0">
          <button
            type="button"
            onClick={() => void tauriApi.openExternalUrl(updateInfo.downloadUrl)}
            className="h-[24px] px-2.5 rounded-[4px] bg-[#B5FF39] text-[#0B0D0C] hover:bg-[#c5ff61] text-[11px] font-bold inline-flex items-center gap-1 transition-colors cursor-pointer"
          >
            <Download className="w-3 h-3" />
            <span>立即更新</span>
          </button>

          {!compact && (
            <button
              type="button"
              onClick={() => void tauriApi.openExternalUrl(updateInfo.releaseNotesUrl)}
              className="h-[24px] px-2 rounded-[4px] border border-[#404B39] bg-[#0B0D0C] text-[#B7C1B1] hover:text-[#F1F1E9] hover:bg-[#1F261E] text-[11px] inline-flex items-center gap-0.5 transition-colors cursor-pointer"
            >
              <span>更新说明</span>
              <ArrowUpRight className="w-3 h-3" />
            </button>
          )}

          <button
            type="button"
            aria-label="暂不提示此版本"
            onClick={() => onDismiss(updateInfo.latestVersion)}
            className="h-[24px] w-[24px] rounded-[4px] text-[#9AA88E] hover:text-[#F1F1E9] hover:bg-[#1F261E] inline-flex items-center justify-center transition-colors cursor-pointer"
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
        className="bg-[#151A16] border-b border-[#404B39] px-[18px] py-2 text-[12px] flex items-center justify-between gap-2"
      >
        <div className="flex items-center gap-2 text-[#B7C1B1]">
          <CheckCircle2 className="w-3.5 h-3.5 text-[#4ADE80] shrink-0" />
          <span>{upToDateNotice}</span>
        </div>
        <button
          type="button"
          aria-label="关闭提示"
          onClick={onDismissUpToDate}
          className="h-[22px] w-[22px] rounded-[4px] text-[#9AA88E] hover:text-[#F1F1E9] inline-flex items-center justify-center cursor-pointer"
        >
          <X className="w-3.5 h-3.5" />
        </button>
      </div>
    );
  }

  return null;
};
