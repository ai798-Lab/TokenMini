<div align="center">
  <img src="website/public/icon.png" width="112" alt="TokenMini 应用图标">
  <h1>TokenMini</h1>
  <p><strong>在 macOS 和 Windows 上看懂 AI 用量。</strong></p>
  <p>从 Mac 菜单栏或 Windows 系统托盘打开 TokenMini，按产品和模型查看 Token 消耗与预估费用。</p>

  <p><a href="README.md">English</a> · <a href="README.zh-CN.md">简体中文</a></p>

  <p>
    <a href="https://github.com/ai798-Lab/TokenMini/releases"><img src="https://img.shields.io/github/v/release/ai798-Lab/TokenMini?style=flat-square&label=release" alt="最新版本"></a>
    <a href="https://github.com/ai798-Lab/TokenMini/actions/workflows/ci.yml"><img src="https://github.com/ai798-Lab/TokenMini/actions/workflows/ci.yml/badge.svg" alt="CI 状态"></a>
    <a href="LICENSE"><img src="https://img.shields.io/github/license/ai798-Lab/TokenMini?style=flat-square" alt="MIT 许可证"></a>
  </p>
  <p>
    <img src="https://img.shields.io/badge/macOS-14%2B-000000?style=flat-square&logo=apple" alt="macOS 14 或更高版本">
    <img src="https://img.shields.io/badge/Apple%20Silicon-arm64-222222?style=flat-square" alt="Apple Silicon arm64">
    <img src="https://img.shields.io/badge/Windows-x64-0078D4?style=flat-square" alt="Windows x64">
    <img src="https://img.shields.io/badge/privacy-local--first-2EA44F?style=flat-square" alt="本地优先隐私">
  </p>

  <p>
    <a href="https://download.tokenmini.cc/releases/v0.18.3/TokenMini-0.18.3.dmg"><strong>下载 macOS 版</strong></a>
    · <a href="https://download.tokenmini.cc/releases/v0.18.3/TokenMini_0.18.3_x64-setup.exe"><strong>下载 Windows 版</strong></a>
    · <a href="#下载与要求">校验安装包</a>
    · <a href="https://tokenmini.cc/zh/">官网</a>
    · <a href="#产品图集">产品图集</a>
    · <a href="PRIVACY.md">隐私说明</a>
  </p>
</div>

![TokenMini 品牌主视觉](website/public/brand/hero.png)

> [!IMPORTANT]
> **[TokenMini 0.18.3（Build 36）](https://github.com/ai798-Lab/TokenMini/releases/tag/v0.18.3)** 修复了排行榜用量可能被空记录覆盖的问题，新增多款模型的费用估算。
>
> - **macOS** · 启动后先扫描本机记录，再同步排行榜。应用会复用未变动日志的扫描结果，加快时间范围和筛选条件的切换。已选标签会随主题改变样式。
> - **Windows** · 同步排行榜时跳过 Token 用量和费用均为零的日期。0.18.2 用户可右键点击托盘图标检查更新，0.18.1 用户请手动下载安装包。
> - **两端** · 支持估算 Gemini Helium、DeepSeek V4.1 Flash 1214、MiniMax M3.1 Flash 和 Codex Auto Review 的费用。Antigravity 记录缺少模型名时，会尝试从同一会话的其他记录推断。

## 为什么是 TokenMini

| | 你能得到什么 |
| --- | --- |
| **AI 用量** | 两端均可查看输入、输出、缓存 Token、预估费用和用量趋势。 |
| **消耗排行** | 两端均可浏览 Token 消耗和预估消费的日榜、周榜、月榜，登录即可参与。 |
| **系统监控（macOS）** | 在菜单栏查看 CPU、内存、网络、磁盘、电池、温度、风扇和高占用进程。 |
| **账户额度（macOS）** | 连接支持的账户或打开额度文件，查看共享额度、模型专属额度、余额与重置时间。 |

Windows 版读取本机的 Claude Code、Codex、Antigravity 和 Gemini CLI 用量记录，可查看近 14 天趋势并切换人民币或美元。macOS 版可在「一眼看懂」模式下快速查看额度、费用与系统负载，切换到分析模式可查看模型和项目明细。

## 产品图集

### 三套视觉系统

以下截图展示更名前的主题功能；0.11.0 已统一为 TokenMini 名称和新图标。

| HUD | LED | 经典 |
| --- | --- | --- |
| ![HUD 监控台](docs/assets/github/dashboard-hud.png) | ![LED 监控台](docs/assets/github/dashboard-led.png) | ![经典监控台](docs/assets/github/dashboard-classic.png) |

### 分析模式

![开启隐私别名的 Token 分析模式](docs/assets/github/analysis-mode.png)

### 公开官网

![TokenMini 公开官网](docs/assets/github/website-home.png)

以上 App 截图均来自实际构建的 macOS 应用，并已开启隐私模式：真实项目名被替换成稳定别名。服务不可用、凭证、管理后台和私人路径等画面不会用于公开展示。

## macOS 版功能

<details open>
<summary><strong>系统监控</strong></summary>

- 菜单栏以固定宽度稳定显示 CPU、内存与可选的最紧张额度剩余比例；今日 AI API 等价预估保留在点击后的弹窗中。
- CPU 总量/用户/系统占比、实时曲线和 AppleSMC 温度采样。
- 内存压力与压缩、磁盘和网络吞吐、电池健康与风扇转速。
- CPU/内存高占用进程排行；发送 `SIGTERM` 前必须确认。
- 缓存清理使用纯词法路径校验、保护目录和沙盒式回归测试守住删除边界。

</details>

<details open>
<summary><strong>AI 用量与额度</strong></summary>

- 读取本机 Claude Code（`~/.claude/projects`）与 Codex（`~/.codex/sessions`）JSONL。
- 今日与本月 API 等价预估、近一小时速度、七日趋势、模型/项目下钻和缓存复用率。
- 两个标识都存在时按 `messageId:requestId` 全局去重，与 ccusage 语义保持一致。
- Claude OAuth 额度默认关闭且完全可选；Codex 额度从本地 rollout 事件推导。
- 在 114 款产品中，11 项支持读取本机记录，包括有计量明细的 WorkBuddy 会话和 Grok Build 终端记录。OpenCode Go 仅统计有 Go 服务商标记的记录。豆包工作、千问办公和 Grok 对话等可接入已有的真实计量。[查看产品用量文件格式](Resources/Integrations/PRODUCT-USAGE.md)。
- 工作台区分官方账单实扣、来源报告的费用和按模型定价计算的估算。未披露的模型、Token 或额度保留未知状态。
- 在监控台的「用量来源」可接入受支持的服务商、已授权的原厂命令行工具或本地额度文件。可以连接多个账户，共用套餐的模型会标明共享额度。

</details>

<details>
<summary><strong>体验与可选工具</strong></summary>

- 一眼看懂与分析模式两套信息密度。
- macOS 提供八套主题，包括「掌机点阵 · Game Boy」「透明随身听 · Walkman」和「波普嬉皮 · Pop Art」。
- 本机 Skills 发现、安装、复制，以及移动到废纸篓的可恢复卸载。
- 可选额度重置和久坐关怀提醒；均有节流并受总开关控制。
- 可选社区排行；不登录不影响本地监控。

</details>

## 下载与要求

| 系统 | 安装包 | SHA-256 | 签名 |
| --- | --- | --- | --- |
| macOS 14 及以上 · Apple Silicon | [下载 DMG](https://download.tokenmini.cc/releases/v0.18.3/TokenMini-0.18.3.dmg) | [DMG 校验值](https://github.com/ai798-Lab/TokenMini/releases/download/v0.18.3/TokenMini-0.18.3.dmg.sha256) | Developer ID 签名，已通过 Apple 公证 |
| Windows x64 | [下载 EXE](https://download.tokenmini.cc/releases/v0.18.3/TokenMini_0.18.3_x64-setup.exe) | [EXE 校验值](https://github.com/ai798-Lab/TokenMini/releases/download/v0.18.3/TokenMini_0.18.3_x64-setup.exe.sha256) | 未签名 |

从上表或 [GitHub Releases](https://github.com/ai798-Lab/TokenMini/releases/tag/v0.18.3) 下载安装包。在下载目录执行对应命令，将结果与表中的 SHA-256 校验值逐位核对（不区分大小写）。若不一致，请勿打开文件。

- **macOS** · 在终端执行 `shasum -a 256 TokenMini-0.18.3.dmg`。校验通过后打开 DMG，将 `TokenMini.app` 拖入「应用程序」并启动。后续可通过 Sparkle 获取已签名更新。
- **Windows** · 在 PowerShell 执行 `Get-FileHash .\TokenMini_0.18.3_x64-setup.exe -Algorithm SHA256`。校验通过后运行 EXE，选择简体中文或英文安装。如果正在使用 Windows 版 TokenMini 0.18.1，请手动下载并运行 0.18.3 安装包，覆盖升级。

从 0.18.2 起，Windows 版在启动时及运行期间每 6 小时检查更新。你也可以右键点击托盘图标，选择「检查更新」。发现新版后，点击浮窗、中控台或排行榜顶部的「立即更新」，即可在浏览器中下载安装包。校验通过后自行运行安装程序完成升级。

> [!NOTE]
> Windows 安装包尚未签名。如果 SmartScreen 弹出提示，请先确认文件来自官方渠道且 SHA-256 一致。仅在这两项都确认后，才可选择「更多信息」→「仍要运行」（如有此选项）。

## 隐私模型

两端都在本机处理用量记录。无需登录即可查看本机用量或浏览 ZOPC 公开榜单。查看榜单时会访问 `api.ai798lab.com`。

在 TokenMini 中登录 ZOPC 后会自动加入排行，默认公开昵称、头像和 ID。开启打码后仍会同步每日汇总，退出排行即可停止同步。汇总包含日期、Token 总量、预估费用、应用版本和价格表版本。两端均会自动同步本月和本周的日汇总，覆盖跨月周。加入排行后，Windows 版在运行期间每 15 分钟检查一次，发送尚未同步或有变化的日汇总。会话正文、提示词和项目路径保留在本机。

从 0.18.4 起，日汇总会附带排行榜专用的随机安装标识、扫描时间和用量摘要。使用多台电脑时，请全部升级并各打开一次，让每台电脑补传本地仍可读取的记录。榜单按账号汇总，监控台只显示本机。某天收到新版上报后，服务端会忽略旧版对这一天的上报。整日明细相同的两份用量只计一次，部分重叠的记录仍可能重复。

macOS 版联网获取签名模型价格表与应用更新，也可按需查询服务商额度、手动同步 TRAE Work 或安装 Skill。macOS 产品统计需配置接收服务并获得用户同意。Windows 版使用内置价格表，并从 `tokenmini.cc/release.json` 读取版本清单以检查更新。详见[隐私说明](PRIVACY.md)与[安全策略](SECURITY.md)。

## 从源码构建

Windows 版的 Rust 测试、界面构建和打包步骤见 [Tauri 2 项目](desktop-tauri/)和 [Windows 构建流程](.github/workflows/windows-tauri.yml)。

在 macOS 上运行以下脚本可构建本地测试用的应用包。

```bash
./scripts/test.sh
./scripts/build.sh 0.18.3 36
open dist/TokenMini.app
```

项目采用 Swift 5 语言模式、目标 macOS 14+，使用 Swift Package Manager。构建脚本会编译、组装 `dist/TokenMini.app`、按需生成图标，并为本地测试执行 ad-hoc 签名。

macOS 正式版需经过 Developer ID 签名和 Apple 公证，并通过 Sparkle 分发签名更新。`SKIP_NOTARIZE=1` 生成的产物不得公开分发。

## macOS 架构要点

- SwiftUI `MenuBarExtra(.window)` 与 Swift Charts；不依赖 Xcode 工程文件。
- CPU/内存使用 Mach API，网络使用 `getifaddrs`，磁盘/电池使用 IOKit，温度/风扇使用 AppleSMC。
- `@MainActor` 可观察状态背后使用各自串行采样队列。
- Sparkle 2 提供签名应用更新。

## 贡献与反馈

- 提交 Pull Request 前请阅读 [CONTRIBUTING.md](CONTRIBUTING.md)。
- 使用结构化[错误报告](https://github.com/ai798-Lab/TokenMini/issues/new?template=bug_report.yml)，并移除 token、会话正文、用户名和真实项目路径。
- 安全问题请使用 GitHub 私密漏洞报告，不要在公开 Issue 中粘贴凭证。
- 版本历史见 [CHANGELOG.md](CHANGELOG.md)。

## 致谢

TokenMini 的灵感来自 SystemPal，并参考了 [exelban/stats](https://github.com/exelban/stats) 与 [ccusage](https://github.com/ryoppippi/ccusage)。第三方许可见 [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt)。

## 许可证

[MIT](LICENSE) © 2026 Liang Heping
