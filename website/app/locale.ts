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
    title: zh ? "TokenMini · 免费的 Mac AI 用量监控工具" : "TokenMini · Free AI Usage Monitor for Mac",
    description: zh ? "在 Mac 上按产品和模型查看 AI 用量、费用与账户额度，菜单栏还能查看系统状态。Apple Silicon 免费开源工具。" : "Track AI usage, costs and account quotas by product and model, with Mac vitals in the menu bar. Free and open source for Apple Silicon.",
  };
}
