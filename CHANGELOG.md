# Changelog

## 0.18.4 (37)

- Combine daily leaderboard totals from computers signed in to the same ZOPC account. Update and open the app on every device. Dashboards remain local. Identical full-day records count once, but partial overlaps may still count twice.
- Include a ranking-specific random installation ID, scan time and usage digest in daily reports. See the [privacy policy](https://tokenmini.cc/privacy/) for details.
- Read local Kimi Code usage on Windows and apply any of eight themes across the popover, dashboard and leaderboard.
- Update pricing and aliases for Claude Opus 5.6, Claude Sonnet 5.6, Gemini Helium, Kimi K3.2 Flash, Tencent HY and Hunyuan, and ByteDance Seed. Apply Seed 2.0 tiers per request. Keep token counts visible on Mac when TRAE Work session totals cannot establish the applicable tier.

## 0.18.3 (36)

- Skip empty daily reports on macOS and Windows so they cannot overwrite existing leaderboard totals. On macOS, wait for the first scan and refresh rankings after syncing.
- Reuse local scan results on macOS, speed up date range changes and improve filter styling across themes.
- Use known model names in the same Antigravity conversation to fill in missing or placeholder model names on both platforms.
- Update cost estimates for Gemini Helium, DeepSeek V4.1 Flash 1214, MiniMax M3.1 Flash and Codex Auto Review.

## 0.18.2 (35)

- Add three macOS themes inspired by the Game Boy LCD, a transparent Walkman and 1968 pop art.
- Match leaderboards, switches and sign-in, profile and privacy dialogs to all eight macOS themes. Add leaderboard shortcuts to Classic, HUD and LED in Pro mode.
- Fix Windows weekly and monthly totals by backfilling daily aggregates for the current month and the full current week across month boundaries. Sync every 15 minutes in the background and show daily rankings by default.
- Check for Windows updates on startup, every six hours and from the tray. Offer a direct installer download in the popover, dashboard and leaderboard.
- Refresh your own leaderboard entry immediately after nickname or avatar changes on macOS and Windows.

## 0.18.1 (34)

- End public testing and remove the preview badge from the macOS and Windows apps.
- Keep sensor and battery values on one line across themes in the macOS System panel.
- Add a Windows x64 installer with English and Simplified Chinese installation options.

## 0.18.0 (33)

- Add the in-app leaderboard, Klein Aurora Glass theme and initial Windows desktop source.

- Price GPT-6.3 Astra at OpenAI's official standard rates: $8.00 input, $40.00 output, $0.40 cached input and $10.00 cache writes per million tokens, including the 272K long-context tier and 2x fast mode.
- Map Antigravity Claude thinking-effort model aliases (`claude-opus-5-5`, `claude-sonnet-5-5`, and `claude-fable-5-2` with `-low`/`-medium`/`-high`/`-extra`/`-xhigh` suffixes) to their official Anthropic rates.

## 0.17.0 (32)

- Explore the Mac usage dashboard by product or by model, drill into an individual entry, and inspect token totals, cache reads, recorded charges and estimated costs.
- Browse domestic and international AI products and see which ones have local readers, official usage integrations or an import path. Add supported WorkBuddy and Grok Build terminal sessions to local usage history.
- Connect quota sources per account. See remaining balances, plan windows, applicable models, reset times and the last successful reading in the units reported by the provider.

## 0.16.0 (31)

- Hover over cost bars in the menu bar popover or dashboard to see the exact Token count, included cache reads and estimated cost for that period. Explore 90 days, six months or one year, and select a weekly bar to see its individual days.
- Open Token activity in either the popover or dashboard to explore daily, weekly and cumulative calendar views. Select a day to inspect usage in 15-minute intervals on its local clock.
- Show the activity calendar on the popover overview. Compact the header, simplify section titles and make narrow layouts and dark panels easier to read.
- Keep the four dashboard metrics in one evenly spaced row as the window resizes. Show the remaining quota as a percentage and wrap longer cost comparisons.
- Use TokenMini throughout the app, source tree and project links. Existing installations keep their settings and update identity.

## 0.15.5 (30)

- Track DeepSeek Harness usage from local `~/.dsh/sessions` logs (v4 / v3 / unversioned formats, zstd streaming). Each `assistant/message` usage is counted once; duplicated stream and chunk snapshots are ignored, and reasoning tokens are not added on top of output.
- Track MiniMax Code usage from the local read-only SQLite ledgers (`~/.minimax/v2/sqlite/runtime-state.sqlite` and the legacy `~/.minimax/sqlite.db`). A runtime `cost_usd` of 0 is treated as missing pricing, not as a $0 bill.
- Add `DeepSeek Harness` and `MiniMax Code` to the tool filters and the data-source list.
- Add official MiniMax-M4 pricing: $0.80 input, $3.10 output and $0.05 cache read per million tokens. No cache-write price is published, so cache writes are not charged.

## 0.15.4 (29)

- Fix upside-down text in the cleanup categories and memory process list in the maintenance panel on macOS 26.

## 0.15.3 (28)

- Add official API pricing and 2x Fast multipliers for OpenAI GPT-6.2 (`gpt-6.2-sol`, `gpt-6.2-astra`, including >272K long-context scaling) and Anthropic Claude Fable 5.2 (`claude-fable-5-2` / `claude-fable-5.2`).
- Support Codex `thread_settings_applied` metadata fallback (`model`, `cwd`, `service_tier`) in `CodexScanner`.
- Migrate existing Codex usage records on upgrade so corrected model assignments do not double-count tokens. Preserve history from deleted logs.

## 0.15.2 (27)

- Add local automatic usage scanning for Antigravity (including `agy` CLI) with SQLite workspace project attribution and deduplicated streaming reads.
- Upgrade Gemini CLI scanning to support streaming `session-*.jsonl` (`message_update` merging, `thought` and `tool` tokens) alongside legacy `session-*.json`.
- Add official Google API pricing and explicit aliases for Gemini 4 (Neon, Hydrogen, Carbon, Argon) and Gemini 3.5 / 3.1 / 2.5 models.
- Break `$0` ties by total tokens in popover Top-5 model lists and dashboard slices, and switch Kimi `wire.jsonl` parsing to streaming reads.

## 0.15.1 (26)

- Recover Codex usage from compressed and archived sessions. Persist verified metering across source rotation and application restarts, and deduplicate overlapping copies.
- Show per-day token totals in trend details. Add the rolling 24-hour view and six interface languages.
- Add opt-in DeepSeek official balance and model discovery, and ingest request-level API usage from connected projects and agents.
- Update model pricing for GPT-6.1 Sol and Terra, Claude Sonnet and Haiku 5.5, Kimi K3.1 Pro and DeepSeek Flash.

## 0.14.1 (24)

- 修复菜单栏短数值（如“1亿”）仍占用长数值宽度的问题，图标与数值按实际内容紧凑排列。
- 补齐全主题紧凑更新提示：面板内显示“新版本可用”，展开后可滚动查看说明，“跳过此版本”和“下载更新”并排显示。
- 保留多选筛选按钮整块可点击、统一 Prism 外观、完整中控台、多工具多模型筛选和签名模型目录更新。
- 更新官网下载入口与签名更新清单；更新清单要求缓存重新验证。
- 可选匿名产品统计仍默认关闭，未配置正式接收服务，不上传产品统计。

Apple Silicon · macOS 14+ · Build 24。费用是 API 等价估算，不是订阅实际扣款。

Fixes excessive menu-bar spacing for short token values. Includes the existing in-panel update notice, release notes, download action and skip-version control. Preserves previous UI fixes and local-first features.


## 0.14.0 — 2026-09-24

- 平衡菜单栏图标与数值左右留白，首次扫描时使用紧凑占位，扫描后保持固定宽度。
- 修复多选筛选器只有文字可点的问题，背景、箭头与留白区域统一响应点击。
- 增加默认关闭、主动同意后才可启用的匿名产品统计基础；未配置服务时禁用并说明原因。
- 提供免费的 GitHub 安装包下载报表与 JSON/CSV 导出；日活、周活尚待接通正式服务，不以下载量代替。
- 更新中英文官网、签名安装包与更新源至构建 23。
- 移除发布二进制中的编译机路径和调试记录，增加安装包隐私检查。

## 0.13.1 — 2026-09-23

- 移除 Prism AI 用量页重复的外观与监控台入口，保留统一外观和「打开完整的中控台」。
- 同步官网中英文下载入口、应用版本与签名更新信息至构建 22。

## 0.13.0 — 2026-09-23

- 菜单栏默认只显示品牌图标和今日 Token，采用三位有效数字；CPU、内存、费用和剩余额度可在外观设置中自行开启。
- 恢复标准 TokenMini 品牌组合与 Beta 标识，统一菜单栏页签宽度、内容对齐、一级与二级 Tab 的层级。
- 统一工具、项目、模型和 Token 多选筛选，改进搜索、选中状态、计数、外观设置、数据源、社区排行和维护页面的主题一致性。
- 恢复跟随鼠标的局部描边扫光，避免悬停时整个边框同时点亮。
- 改善趋势图稀疏刻度、跨天日期和时间明细，保留完整统计数据。
- 新增签名模型目录和自动重算；目录验证失败或离线时保留已验证的价格。未知模型继续标为未定价。
- 支持 GPT-6 Sol、GPT-6 Luna、Claude Opus 5.5 的精确模型计价和生效日期。
- Claude 额度实验默认关闭，凭证读取需用户主动开启确认。
- 更新提示收在菜单栏浮层中，支持查看说明、主动下载和跳过版本；后台检查不主动弹窗。

需要 Apple Silicon 与 macOS 14 或更新版本。费用为 API 等价估算，不是订阅实际扣款。社区排行的在线可用性取决于服务配置；本地监控无需账号。


## 0.11.0 — 2026-09-20

- Rebrand MacPulse as TokenMini; keep application identity, settings, callback and update-key compatibility.
- Adopt the selected four-slice logo across app icons, menu bar, native headers, website and repository.
- Rebuild tokenmini.cc around the approved editorial layout, layered mechanical hero and optional motion.
- Carry forward locally accepted 0.10.1 maintenance safety and usability fixes; include their regression tests.


本项目采用语义化版本号；构建号单独递增，用于 Sparkle 比较更新。

## [0.10.0] - 2026-08-29

### Added

- 可选 Google 登录；登录成功即以打码昵称加入 Token 与 API 等价费用周榜。
- 游客无需登录即可浏览公开榜单，且所有本地监控功能保持可用。
- 登录用户可查看个人名次、主动公开完整昵称、立即同步或退出并删除榜单数据。
- 轻量运营后台：排行榜成员、日活、次日/7 日/30 日留存、版本分布和异常用户隐藏。
- 官网公开榜单与独立隐私说明页。

### Fixed

- 菜单栏改为固定尺寸原生模板图，修复数值刷新时弹窗抖动、重新锚定或偶发裁切；额度明确显示“剩余”。
- Claude 额度后台刷新改为禁止交互，不再在启动或定时刷新时突然弹出钥匙串认证框；关闭功能后也不会被迟到请求重新写回。
- 补全 Claude Opus 5 的精确计价、缓存价与 fast 模式倍率，避免显示未知模型或漏算费用。

### Privacy and security

- 排行榜只同步上海时区每日 Token 总量、费用汇总、价格表版本和 App 版本。
- Google 会话保存在 macOS Keychain；服务端只保存哈希后的刷新凭据。
- 非管理员无法通过后台登录误加入榜单，后台登录不创建长期刷新凭据。

## [0.9.0] - 2026-07-17

### Added

- 首个免费公开 Beta，支持 Apple Silicon 与 macOS 14+。
- 系统、AI 用量、额度、Skills、清理、三主题与刘海提醒。
- 首次启动隐私说明，Claude 额度和通知均改为主动开启。
- Sparkle 2.9.4 应用内更新、EdDSA 签名 feed、Developer ID 公证发布链。
- MIT 许可证、公开隐私与安全政策、下载站与 CI。

### Known limitations

- 暂不支持 Intel Mac 与 Mac App Store。
- Claude 额度依赖实验性端点。
- 不同 M 系列芯片的温度与风扇键可用性可能不同。
