# TokenMini 下载站历史实现

当前公开官网和下载页在 [site 目录](../site/README.md) 维护。本目录保留早期基于 vinext、Cloudflare Worker 和 D1 的下载站与排行榜实现，供本地开发和查阅。

- 当前官网：<https://tokenmini.cc>
- 下载页：`app/page.tsx`
- 公开榜单：`app/rankings/page.tsx`（无需登录）
- 隐私说明：`app/privacy/page.tsx`
- API：`worker/api.ts`
- D1 迁移：`drizzle/0001_rankings.sql`
- 样式：`app/globals.css`
- Sparkle feed：`public/appcast.xml`

排行榜仅存用户标识、名称显示方式、上海时区每日总 Token、费用汇总、价格表版本与 App 版本。不会存会话正文、项目名、路径、模型明细或第三方 AI 凭证。

## 本地验证

```bash
npm ci
npm run lint
npm test
npm run dev # 自动把 drizzle/0001_rankings.sql 应用到本地 D1 后启动
```

Google OAuth 与 D1 未配置时，下载页、隐私页和本地 App 功能仍可正常使用；排行榜接口会显示未配置或暂时不可用，不应阻断本地监控。

公开版本从[主仓库](https://github.com/ai798-Lab/TokenMini)发布。官网更新源的维护步骤见 [site 说明](../site/README.md)。
