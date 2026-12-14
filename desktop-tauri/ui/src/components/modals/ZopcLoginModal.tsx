import React, { useEffect, useState } from 'react';
import { Loader2 } from 'lucide-react';
import { PrismModal } from '../PrismModal';
import { normalizePhoneDigits } from '../../lib/format';
import { tauriApi } from '../../lib/tauri';
import type { RankingMeResponse } from '../../types/ipc';

interface ZopcLoginModalProps {
  open: boolean;
  onClose: () => void;
  onSuccess: (me: RankingMeResponse) => void;
}

export const ZopcLoginModal: React.FC<ZopcLoginModalProps> = ({
  open,
  onClose,
  onSuccess,
}) => {
  const [useSpecialCode, setUseSpecialCode] = useState(false);
  const [phone, setPhone] = useState('');
  const [otpCode, setOtpCode] = useState('');
  const [specialCode, setSpecialCode] = useState('');
  const [countdown, setCountdown] = useState(0);
  const [sendingOtp, setSendingOtp] = useState(false);
  const [signingIn, setSigningIn] = useState(false);
  const [errorText, setErrorText] = useState<string | null>(null);

  useEffect(() => {
    if (!open) {
      setErrorText(null);
      return;
    }
  }, [open]);

  useEffect(() => {
    if (countdown <= 0) return;
    const timer = window.setInterval(() => {
      setCountdown((prev) => (prev <= 1 ? 0 : prev - 1));
    }, 1000);
    return () => window.clearInterval(timer);
  }, [countdown]);

  const phoneDigits = normalizePhoneDigits(phone);
  const phoneReady = phoneDigits.length >= 11;
  const otpReady = otpCode.trim().length >= 4;

  const handleSendOtp = async () => {
    if (!phoneReady || countdown > 0 || sendingOtp) return;
    setErrorText(null);
    setSendingOtp(true);
    try {
      const res = await tauriApi.zopcSendOtp(phoneDigits);
      const wait = Math.max(res.retryAfterSeconds ?? 60, 30);
      setCountdown(wait);
    } catch (err) {
      setErrorText(err instanceof Error ? err.message : '发送验证码失败，请稍后重试');
    } finally {
      setSendingOtp(false);
    }
  };

  const handleVerifyOtp = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!phoneReady || !otpReady || signingIn) return;
    setErrorText(null);
    setSigningIn(true);
    try {
      const me = await tauriApi.zopcVerifyOtp(phoneDigits, otpCode.trim());
      onSuccess(me);
      onClose();
    } catch (err) {
      setErrorText(err instanceof Error ? err.message : '登录失败，请核对验证码后重试');
    } finally {
      setSigningIn(false);
    }
  };

  const handleSpecialLogin = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!specialCode.trim() || signingIn) return;
    setErrorText(null);
    setSigningIn(true);
    try {
      const me = await tauriApi.zopcSpecialLogin(specialCode.trim());
      onSuccess(me);
      onClose();
    } catch (err) {
      setErrorText(err instanceof Error ? err.message : '访问码验证失败，请核对后重试');
    } finally {
      setSigningIn(false);
    }
  };

  return (
    <PrismModal
      open={open}
      onClose={onClose}
      title="登录 ZOPC 账号"
      subtitle="App 内直接验证 · 自动同步官网资料并加入消耗排行"
      widthClass="max-w-[400px]"
    >
      {errorText && (
        <div className="mb-3.5 rounded-[4px] border border-[#F06464]/35 bg-[#F06464]/10 px-2.5 py-2 text-[11px] text-[#F06464]">
          {errorText}
        </div>
      )}

      {!useSpecialCode ? (
        <form onSubmit={handleVerifyOtp} className="space-y-3">
          <div>
            <label className="block text-[11px] font-medium text-[#B7C1B1] mb-1.5">
              中国大陆手机号
            </label>
            <div className="prism-input flex items-center gap-2 px-2.5">
              <span className="text-[12px] text-[#9AA88E] tabular-nums select-none">+86</span>
              <input
                type="tel"
                inputMode="numeric"
                maxLength={14}
                value={phone}
                onChange={(e) => setPhone(e.target.value)}
                placeholder="请输入 11 位手机号"
                className="w-full bg-transparent text-[12px] text-[#F1F1E9] tabular-nums outline-none placeholder:text-[#9AA88E]/70"
                autoFocus
              />
            </div>
          </div>

          <div>
            <label className="block text-[11px] font-medium text-[#B7C1B1] mb-1.5">
              短信验证码
            </label>
            <div className="flex items-center gap-2">
              <input
                type="text"
                inputMode="numeric"
                maxLength={6}
                value={otpCode}
                onChange={(e) => setOtpCode(e.target.value.replace(/\D/g, '').slice(0, 6))}
                placeholder="6 位验证码"
                className="prism-input flex-1 px-2.5 tabular-nums"
              />
              <button
                type="button"
                onClick={handleSendOtp}
                disabled={countdown > 0 || sendingOtp || !phoneReady}
                className="prism-btn min-w-[92px] h-[32px] tabular-nums"
              >
                {sendingOtp ? (
                  <Loader2 className="w-3.5 h-3.5 animate-spin" />
                ) : countdown > 0 ? (
                  `${countdown}s`
                ) : (
                  '获取验证码'
                )}
              </button>
            </div>
          </div>

          <button
            type="submit"
            disabled={signingIn || !phoneReady || !otpReady}
            className="prism-btn prism-btn-primary w-full h-[32px] text-[12px]"
          >
            {signingIn && <Loader2 className="w-3.5 h-3.5 animate-spin" />}
            <span>登录并加入排行榜</span>
          </button>

          <div className="rounded-[4px] border border-[#404B39]/60 bg-[#0B0D0C] p-2.5 space-y-1 text-[11px] text-[#9AA88E] leading-relaxed">
            <p>• 未注册手机号验证后将自动注册成为 ZOPC 官网用户</p>
            <p>• ZOPC 会员将自动同步官网头像、昵称与会员编号</p>
            <p>• 排行榜默认公开展示资料，可随时在 App 内切换隐私打码</p>
          </div>

          <div className="text-center pt-0.5">
            <button
              type="button"
              onClick={() => {
                setErrorText(null);
                setUseSpecialCode(true);
              }}
              className="text-[11px] text-[#B7C1B1] hover:text-[#F1F1E9] cursor-pointer transition-colors"
            >
              海外会员？使用访问码登录
            </button>
          </div>
        </form>
      ) : (
        <form onSubmit={handleSpecialLogin} className="space-y-3">
          <div>
            <label className="block text-[11px] font-medium text-[#B7C1B1] mb-1.5">
              海外会员专属访问码
            </label>
            <input
              type="text"
              value={specialCode}
              onChange={(e) => setSpecialCode(e.target.value)}
              placeholder="请输入 ZOPC 发放的访问码"
              className="prism-input w-full px-2.5"
              autoFocus
            />
          </div>

          <button
            type="submit"
            disabled={signingIn || !specialCode.trim()}
            className="prism-btn prism-btn-primary w-full h-[32px] text-[12px]"
          >
            {signingIn && <Loader2 className="w-3.5 h-3.5 animate-spin" />}
            <span>验证访问码并登录</span>
          </button>

          <div className="text-center pt-0.5">
            <button
              type="button"
              onClick={() => {
                setErrorText(null);
                setUseSpecialCode(false);
              }}
              className="text-[11px] text-[#B7C1B1] hover:text-[#F1F1E9] cursor-pointer transition-colors"
            >
              返回手机号验证码登录
            </button>
          </div>
        </form>
      )}
    </PrismModal>
  );
};
