# TokenMini 多工具与模型接入

实现日期：2026-09-22。此版本仅本机更新，没有公开发布。

## 开源方案与取舍

- [ccusage](https://github.com/ccusage/ccusage)，MIT：复用 Kimi 新旧 wire 格式、turn 范围计数和多路径去重规则；将 models.dev 离线价格快照转为本机参考目录。
- [TokenTracker](https://github.com/xiufengsun/TokenTracker)，MIT：移植 Cursor CSV 缓存字段归一化、Trae Work CN 官方会话接口、分页完整性校验、tc-v5 登录状态兼容逻辑和公开合成测试样例。
- [CodexBar](https://github.com/steipete/CodexBar)，MIT：考察了其 macOS 多数据源组织方式。此次不捆绑整个应用，避免增加第二套菜单栏和账号状态管理。

原项目版本、源码位置和许可证见 Resources/ThirdParty/NOTICE.md；许可证随 app 分发。只移植适合现有 Swift 管线的部分，没有运行上游安装脚本、上传服务或 hooks。

## 用户入口

打开 TokenMini → AI 用量监控台 → 数据源。

| 工具 | 当前接入方式 | 范围 |
|---|---|---|
| Claude Code、Codex | 本地会话自动扫描 | 60 秒自动更新 |
| Kimi Code | 本地 wire.jsonl，新旧目录去重 | 60 秒自动更新；缺少模型标识时不猜价格 |
| Gemini CLI | 本地 session JSON | 60 秒自动更新 |
| DeepSeek Harness | 本地 ~/.dsh/sessions 会话（v4 / v3 / 无版本号，zstd 流式读） | 60 秒自动更新；只认 assistant/message 的 usage，stream chunk 与 assistant/chunk 重复快照不计 |
| MiniMax Code | 本机 SQLite 用量账本（v2 运行时与旧运行时），只读 | 60 秒自动更新；运行时 0 费用视为缺价格，按待定价处理 |
| OpenCode | 本地 SQLite，只读 | 60 秒自动更新 |
| Cursor | 官方 CSV 导入 | 手动导入，重复记录去重 |
| Trae Work CN | 可选的官方只读查询 | 点击同步近 30 天，保存会话汇总；不是后台持续同步 |
| Trae 国际版、Windsurf、Copilot、Cline、Roo Code、Kilo Code、Qoder、WorkBuddy、Antigravity、其他 | 通用 CSV / JSON / JSONL 导入 | 需按模板转换；不是自动抓取这些工具账号 |

不同工具的文件导入使用同一统计、筛选和图表管线。模板仅含时间、模型、Token、可选费用、项目和会话；不收录聊天正文。

## 模型和价格的真实含义

- 模型名字没有白名单限制：任何模型都能统计 Token。
- 先应用自定义价格，其次内置核实价格，最后社区目录的完整模型 ID 精确匹配。
- 开源目录保留 2,595 条平价记录（含渠道与版本，非 2,595 个独立基础模型），未适配的 254 条阶梯定价先排除。它与官方表可能重叠。
- 缺失缓存价格时，社区估价采用普通输入价格；未知模型、无法确认的别名保持“待定价”，用量仍计入。
- 自定义价格可在数据源窗口补充；单位是 USD / 百万 Token。
- MiniMax-M4 目前没有核实价格，Token 照常计入、金额显示“待定价”，不套用其他 MiniMax 型号的价格。
- 文件已有费用时优先采用文件费用，其余用当前 API 参考价估算。金额不是套餐实际扣款，也不是按历史价格复算的账单。部分多模态、区域折扣、批量计费和动态高峰价格不适用。
- 离线目录固定于 2026-09-22，随应用更新；不会在后台下载任意第三方价格。

## 安全和边界

Trae 同步默认关闭。开启后只读取本机 Trae Work CN 登录状态，凭证仅在内存使用，请求固定发往 HTTPS api.trae.cn，不跟随重定向。缺少登录、接口变化、页数不足或超过 2,000 个会话时显示错误并保留旧记录。其他 Trae 版本没有假称原生支持。

Cursor 当前已登录账号在最近一周、2026 年 8 月均显示无记录，CSV 导出不可用；格式兼容性用开源公开样例和合成记录验证，未取得真实有数据 CSV。

现有 Prism 皮肤和矢量图标改动从既有 TokenMini 工作树保留，本次数据接入未重新设计皮肤。

## 本机验收记录（2026-09-22）

- 开源价格目录已随应用资源打包；安装版面板确认实际载入 2,595 条记录。
- 首轮完整实机回归：47 项全部通过。读取 Claude/Codex 162,768 条记录；热扫描约 0.31 秒，Debug 首次扫描与聚合校验约 124 秒。
- 最终回归：49 项、0 失败，3 项显式实机测试默认跳过；相应实机检查在上一轮已运行通过。
- 安装版数据源面板实际显示 Claude 52,415 条、Codex 110,427 条（持续增长）、Kimi 1,893 条、OpenCode 9 条。
- 经用户明确授权，安装版按钮直接查询 Trae 官方接口；56 个会话成功落入本机缓存，并可筛选到独立图表。缓存未保存任何凭证或聊天内容。
- Trae 实际返回包含 Kimi-K3、GLM-5.3、DeepSeek V4 正式版、Seed-2.1-Turbo，以及 8 个缺少模型名的会话。补充明确的 DeepSeek 中文别名；缺失名称保留 unknown，不推断。
- DeepSeek 使用官方高峰基准价覆盖社区旧快照，不推算低谷优惠。Seed 的人民币/缓存时长计价尚未原生适配，可记录 Token、补充自定义单价；不虚构费用。
- 安装版没有点击手动刷新时，监控台时间从 16:43:37 更新到 16:44:37；新 Codex 用量持续进入统计。
- 没有实际 Gemini CLI 本地记录，使用合成格式样例验证；Cursor 当前真实后台无数据，不能宣称真实 CSV 已验收。
- 仅本机安装；没有公开发布安装包、推送仓库、更新网站或 appcast。

最终交付：TokenMini 0.12.0（构建 11），/Applications/TokenMini.app。与构建产物二进制 SHA-256 一致，沿用 Team S389BQ7955，严格签名校验通过，冷启动后真实记录和 Trae 缓存均恢复。

最后检查了导入文件选择器能打开；原生自动化在定位测试文件时受到窗口焦点干扰，取消后没有导入任何测试记录。文件错误处理与去重已由自动化测试验证；不将这一过程计作完整 GUI 文件导入验收。

DeepSeek 基准价依据：https://api-docs.deepseek.com/quick_start/pricing/ 。源码保留原始模型名，仅采用明确的中文显示别名映射。社区目录的后续更新可使用 scripts/update-community-prices.py，并同步更新许可证和快照版本。
