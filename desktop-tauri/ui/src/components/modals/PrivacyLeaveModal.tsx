import React, { useEffect, useState } from 'react';
import { AlertTriangle, Loader2 } from 'lucide-react';
import { PrismModal } from '../PrismModal';
import { PrismSwitch } from '../PrismSwitch';
import { ZopcAvatar } from '../ZopcAvatars';
import { maskNickname } from '../../lib/format';
import type { RankingProfile } from '../../types/ipc';

interface PrivacyLeaveModalProps {
  open: boolean;
  onClose: () => void;
  profile: RankingProfile | null;
  onTogglePublic: (publicProfile: boolean) => Promise<void>;
  onConfirmLeave: () => Promise<void>;
}

export const PrivacyLeaveModal: React.FC<PrivacyLeaveModalProps> = ({
  open,
  onClose,
  profile,
  onTogglePublic,
  onConfirmLeave,
}) => {
  const [confirmingLeave, setConfirmingLeave] = useState(false);
  const [busy, setBusy] = useState(false);
  const [errorText, setErrorText] = useState<string | null>(null);

  useEffect(() => {
    if (open) {
      setConfirmingLeave(false);
      setErrorText(null);
    }
  }, [open]);

  const isPublic = profile?.publicProfile ?? true;
  const displayName = profile?.nickname ?? '';

  const handleToggle = async (next: boolean) => {
    setErrorText(null);
    setBusy(true);
    try {
      await onTogglePublic(next);
    } catch (err) {
      setErrorText(err instanceof Error ? err.message : '隐私设置更新失败');
    } finally {
      setBusy(false);
    }
  };

  const handleLeave = async () => {
    setErrorText(null);
    setBusy(true);
    try {
      await onConfirmLeave();
      onClose();
    } catch (err) {
      setErrorText(err instanceof Error ? err.message : '退出失败，请稍后重试');
    } finally {
      setBusy(false);
    }
  };

  return (
    <PrismModal
      open={open}
      onClose={onClose}
      title={confirmingLeave ? '退出排行榜？' : '隐私设置与退出'}
      widthClass="max-w-[404px]"
    >
      {errorText && (
        <div className="mb-3.5 rounded-[4px] border border-[#F06464]/35 bg-[#F06464]/10 px-2.5 py-2 text-[11px] text-[#F06464]">
          {errorText}
        </div>
      )}

      {!confirmingLeave ? (
        <div className="space-y-4">
          {/* Privacy toggle box */}
          <div className="flex items-start justify-between gap-3 rounded-[6px] border border-[#404B39] bg-[#1F261E] p-3">
            <div className="space-y-1">
              <div className="text-[12px] font-semibold text-[#F1F1E9]">
                公开展示头像、昵称与 ID
              </div>
              <p className="text-[11px] text-[#B7C1B1] leading-relaxed">
                关闭后，其他用户在排行榜里看不到你的真实头像与编号，昵称仅保留末位字。
              </p>
            </div>
            <div className="pt-0.5">
              <PrismSwitch
                checked={isPublic}
                onChange={handleToggle}
                disabled={busy}
                ariaLabel="公开展示头像、昵称与 ID"
              />
            </div>
          </div>

          {/* Live masked preview */}
          <div className="rounded-[4px] border border-[#404B39] bg-[#0B0D0C] p-3 space-y-2">
            <div className="text-[11px] text-[#9AA88E]">其他用户在榜单里看到的你：</div>
            <div className="flex items-center gap-2.5">
              <ZopcAvatar
                avatarRef={profile?.avatarRef}
                avatarUrl={profile?.avatarUrl}
                fallbackText={displayName || 'Z'}
                isMember={profile?.isMember}
                masked={!isPublic}
                size={30}
              />
              <div className="min-w-0">
                <div className="text-[12px] font-semibold text-[#F1F1E9] truncate">
                  {isPublic ? displayName : maskNickname(displayName)}
                </div>
                <div className="text-[11px] text-[#9AA88E] tabular-nums">
                  {isPublic
                    ? profile?.displayId ?? ''
                    : profile?.isMember
                      ? 'ZOPC 会员'
                      : '已隐藏 ID'}
                </div>
              </div>
            </div>
          </div>

          <div className="pt-3 border-t border-[#404B39]/50 flex items-center justify-between">
            <button
              type="button"
              disabled={busy}
              onClick={() => setConfirmingLeave(true)}
              className="text-[12px] font-medium text-[#F06464] hover:text-[#ff8080] cursor-pointer disabled:opacity-40 transition-colors"
            >
              退出并删除榜单数据
            </button>
            <button
              type="button"
              onClick={onClose}
              className="prism-btn prism-btn-primary"
            >
              完成
            </button>
          </div>
        </div>
      ) : (
        <div className="space-y-4">
          <div className="flex items-start gap-2.5 rounded-[6px] border border-[#F06464]/35 bg-[#F06464]/10 p-3">
            <AlertTriangle className="w-4 h-4 text-[#F06464] shrink-0 mt-0.5" />
            <p className="text-[12px] text-[#F1F1E9] leading-relaxed">
              退出后会停止同步并删除公开排行榜数据，你在 ZOPC 官网的账号与资料不受影响；TokenMini 的全部本地监控功能仍可正常使用。
            </p>
          </div>

          <div className="flex items-center justify-end gap-2">
            <button
              type="button"
              disabled={busy}
              onClick={() => setConfirmingLeave(false)}
              className="prism-btn"
            >
              取消
            </button>
            <button
              type="button"
              disabled={busy}
              onClick={handleLeave}
              className="prism-btn border-[#F06464] bg-[#F06464] text-[#0B0D0C] font-bold hover:bg-[#f57a7a] hover:text-[#0B0D0C]"
            >
              {busy && <Loader2 className="w-3.5 h-3.5 animate-spin" />}
              <span>确认退出并删除</span>
            </button>
          </div>
        </div>
      )}
    </PrismModal>
  );
};
