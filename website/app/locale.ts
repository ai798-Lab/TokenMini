export type Locale = "en" | "zh";
export function pageCopy(path: string, locale: Locale) {
  const zh = locale === "zh";
  if (path === "/privacy") return {
    title: zh ? "隐私说明 · TokenMini" : "Privacy policy · TokenMini",
    description: zh ? "了解 TokenMini 如何在本机处理用量与账单，以及连接额度账户和下载更新时会使用哪些数据。" : "Learn how TokenMini handles local usage and billing records, quota account connections and software updates.",
  };
  if (path === "/rankings") return {
    title: zh ? "社区排行 · TokenMini" : "Community rankings · TokenMini",
    description: zh ? "TokenMini 用户自愿加入的本周 Token 消耗与 API 等价费用排行榜。" : "Opt-in weekly rankings for TokenMini token usage and API-equivalent cost.",
  };
  return {
    title: zh ? "TokenMini · 免费的 macOS 与 Windows AI 用量监控工具" : "TokenMini · Free AI Usage Monitor for macOS and Windows",
    description: zh ? "在 macOS 菜单栏或 Windows 系统托盘查看 AI 用量与预估费用，按产品和模型了解消耗。免费开源，支持本地监控。" : "Track AI usage and estimated costs by product and model from the macOS menu bar or Windows system tray. Free, open source and local by default.",
  };
}
