import React, { useEffect, useRef, useState } from 'react';
import { ImagePlus, Loader2 } from 'lucide-react';
import { PrismModal } from '../PrismModal';
import { ZOPC_BUILTIN_AVATARS, ZopcAvatar, ZopcPixelAvatarSvg } from '../ZopcAvatars';
import { cropImageFileToSquare512Png } from '../../lib/imageCrop';
import { tauriApi } from '../../lib/tauri';
import type { RankingProfile } from '../../types/ipc';

interface ProfileEditorModalProps {
  open: boolean;
  onClose: () => void;
  profile: RankingProfile | null;
  onProfileMutated: (patch: Partial<RankingProfile>) => void;
}

export const ProfileEditorModal: React.FC<ProfileEditorModalProps> = ({
  open,
  onClose,
  profile,
  onProfileMutated,
}) => {
  const [nicknameDraft, setNicknameDraft] = useState('');
  const [saving, setSaving] = useState(false);
  const [statusMessage, setStatusMessage] = useState<string | null>(null);
  const [isError, setIsError] = useState(false);
  const fileInputRef = useRef<HTMLInputElement | null>(null);

  useEffect(() => {
    if (open) {
      setNicknameDraft(profile?.nickname ?? '');
      setStatusMessage(null);
      setIsError(false);
    }
  }, [open, profile?.nickname]);

  const trimmedNickname = nicknameDraft.trim();
  const charCount = Array.from(trimmedNickname).length;
  const nicknameValid = charCount >= 1 && charCount <= 24 && !/[\r\n]/.test(trimmedNickname);

  const handleSaveNickname = async (e: React.FormEvent) => {
    e.preventDefault();
    if (saving || !nicknameValid) return;
    setSaving(true);
    setStatusMessage(null);
    try {
      const res = await tauriApi.zopcUpdateNickname(trimmedNickname);
      onProfileMutated({ nickname: res.nickname || trimmedNickname });
      setIsError(false);
      setStatusMessage('昵称已更新并同步到 ZOPC 官网');
    } catch (err) {
      setIsError(true);
      setStatusMessage(err instanceof Error ? err.message : '昵称更新失败，请稍后重试');
    } finally {
      setSaving(false);
    }
  };

  const handlePickBuiltin = async (avatarId: string) => {
    if (saving) return;
    setSaving(true);
    setStatusMessage(null);
    try {
      const res = await tauriApi.zopcSelectBuiltinAvatar(avatarId);
      onProfileMutated({
        avatarRef: res.avatarRef,
        avatarUrl: null,
        avatarProfileVersion: res.profileVersion,
      });
      setIsError(false);
      setStatusMessage('头像已切换并同步到 ZOPC 官网');
    } catch (err) {
      setIsError(true);
      setStatusMessage(err instanceof Error ? err.message : '头像切换失败，请稍后重试');
    } finally {
      setSaving(false);
    }
  };

  const handleFileChange = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    e.target.value = '';
    if (!file || saving) return;

    setSaving(true);
    setStatusMessage(null);
    try {
      const cropped = await cropImageFileToSquare512Png(file);
      const res = await tauriApi.zopcUploadCustomAvatar(cropped.pngBase64);
      onProfileMutated({
        avatarRef: res.avatarRef,
        avatarUrl: res.avatarUrl ?? cropped.dataUrl,
        avatarProfileVersion: res.profileVersion,
      });
      setIsError(false);
      setStatusMessage('自定义头像已上传并同步到 ZOPC 官网');
    } catch (err) {
      setIsError(true);
      setStatusMessage(err instanceof Error ? err.message : '头像上传失败，请换一张图片重试');
    } finally {
      setSaving(false);
    }
  };

  return (
    <PrismModal
      open={open}
      onClose={onClose}
      title="编辑个人资料"
      subtitle="修改后的昵称与头像会同步写回 ZOPC 官网用户资料体系"
      widthClass="max-w-[448px]"
    >
      {statusMessage && (
        <div
          className={`mb-3.5 rounded-[4px] border px-2.5 py-2 text-[11px] ${
            isError
              ? 'border-tm-danger/35 bg-tm-danger/10 text-tm-danger'
              : 'border-tm-accent/40 bg-tm-accent/10 text-tm-accent'
          }`}
        >
          {statusMessage}
        </div>
      )}

      {/* Current preview + nickname form */}
      <form onSubmit={handleSaveNickname} className="flex items-center gap-3 pb-4 border-b border-tm-line/50">
        <ZopcAvatar
          avatarRef={profile?.avatarRef}
          avatarUrl={profile?.avatarUrl}
          fallbackText={trimmedNickname || profile?.nickname || 'Z'}
          isMember={profile?.isMember}
          size={48}
        />
        <div className="flex-1 min-w-0 space-y-1.5">
          <div className="flex items-center justify-between text-[11px]">
            <label className="font-medium text-tm-secondary">昵称（1–24 字）</label>
            <span className={`tabular-nums ${charCount > 24 ? 'text-tm-danger' : 'text-tm-muted'}`}>
              {charCount}/24
            </span>
          </div>
          <div className="flex items-center gap-2">
            <input
              type="text"
              maxLength={32}
              value={nicknameDraft}
              onChange={(e) => setNicknameDraft(e.target.value)}
              placeholder="输入新昵称"
              className="prism-input flex-1 h-[30px] px-2.5"
            />
            <button
              type="submit"
              disabled={saving || !nicknameValid}
              className="prism-btn prism-btn-primary h-[30px] shrink-0"
            >
              保存昵称
            </button>
          </div>
        </div>
      </form>

      {/* 16 Built-in pixel avatars + local upload */}
      <div className="pt-4 space-y-2.5">
        <div className="flex items-center justify-between gap-2">
          <h3 className="text-[12px] font-semibold text-tm-text">官网内置像素头像（16 款）</h3>
          <input
            ref={fileInputRef}
            type="file"
            accept="image/png,image/jpeg,image/webp"
            onChange={handleFileChange}
            className="hidden"
          />
          <button
            type="button"
            disabled={saving}
            onClick={() => fileInputRef.current?.click()}
            className="prism-btn"
          >
            <ImagePlus className="w-3.5 h-3.5 text-tm-accent" />
            <span>上传本地图片</span>
          </button>
        </div>

        <div className="grid grid-cols-4 gap-2 max-h-[252px] overflow-y-auto pr-1">
          {ZOPC_BUILTIN_AVATARS.map((spec) => {
            const selected = profile?.avatarRef === spec.id;
            return (
              <button
                key={spec.id}
                type="button"
                disabled={saving}
                onClick={() => handlePickBuiltin(spec.id)}
                className={`flex flex-col items-center gap-1.5 rounded-[6px] border py-2 px-1 transition-colors cursor-pointer disabled:opacity-50 ${
                  selected
                    ? 'border-tm-accent/70 bg-tm-accent/10'
                    : 'border-tm-line/65 bg-tm-bg hover:bg-tm-panel-hi hover:border-tm-line'
                }`}
              >
                <div
                  className={`rounded-full overflow-hidden ${
                    selected ? 'ring-2 ring-tm-accent' : 'ring-1 ring-tm-line'
                  }`}
                >
                  <ZopcPixelAvatarSvg spec={spec} size={42} className="block" />
                </div>
                <span
                  className={`text-[11px] truncate max-w-full ${
                    selected ? 'font-semibold text-tm-accent' : 'text-tm-secondary'
                  }`}
                >
                  {spec.label}
                </span>
              </button>
            );
          })}
        </div>
      </div>

      {/* Footer */}
      <div className="mt-4 pt-3 border-t border-tm-line/50 flex items-center justify-between gap-3">
        <div className="flex items-center gap-1.5 text-[11px] text-tm-muted">
          {saving ? (
            <>
              <Loader2 className="w-3.5 h-3.5 animate-spin text-tm-accent" />
              <span className="text-tm-secondary">正在同步至 ZOPC 官网…</span>
            </>
          ) : (
            <span>上传图片会自动居中裁切为 512×512 PNG</span>
          )}
        </div>
        <button type="button" onClick={onClose} className="prism-btn shrink-0">
          完成
        </button>
      </div>
    </PrismModal>
  );
};
