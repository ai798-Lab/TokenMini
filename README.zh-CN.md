<div align="center">
  <img src="website/public/icon.png" width="112" alt="TokenMini 应用图标">
  <h1>TokenMini</h1>
  <p><strong>看懂你的 Mac，也看懂 AI 用量。</strong></p>
  <p>在 Apple Silicon Mac 的菜单栏查看系统状态，打开监控台可按产品、模型和账户查看 AI 用量、费用与额度。</p>

  <p><a href="README.md">English</a> · <a href="README.zh-CN.md">简体中文</a></p>

  <p>
    <a href="https://github.com/ai798-Lab/TokenMini/releases"><img src="https://img.shields.io/github/v/release/ai798-Lab/TokenMini?include_prereleases&style=flat-square&label=release" alt="最新版本"></a>
    <a href="https://github.com/ai798-Lab/TokenMini/actions/workflows/ci.yml"><img src="https://github.com/ai798-Lab/TokenMini/actions/workflows/ci.yml/badge.svg" alt="CI 状态"></a>
    <a href="LICENSE"><img src="https://img.shields.io/github/license/ai798-Lab/TokenMini?style=flat-square" alt="MIT 许可证"></a>
    <img src="https://img.shields.io/badge/status-public%20beta-F0A54A?style=flat-square" alt="公开测试版">
  </p>
  <p>
    <img src="https://img.shields.io/badge/macOS-14%2B-000000?style=flat-square&logo=apple" alt="macOS 14 或更高版本">
    <img src="https://img.shields.io/badge/Apple%20Silicon-arm64-222222?style=flat-square" alt="Apple Silicon arm64">
    <img src="https://img.shields.io/badge/SwiftUI-Swift%205-F05138?style=flat-square&logo=swift&logoColor=white" alt="SwiftUI 与 Swift 5">
    <img src="https://img.shields.io/badge/privacy-local--first-2EA44F?style=flat-square" alt="本地优先隐私">
  </p>

  <p>
    <a href="https://github.com/ai798-Lab/TokenMini/releases"><strong>下载最新签名 DMG</strong></a>
    · <a href="https://tokenmini.cc">官网</a>
    · <a href="#产品图集">产品图集</a>
    · <a href="PRIVACY.md">隐私说明</a>
  </p>
</div>

![TokenMini 品牌主视觉](website/public/brand/hero.png)

> [!IMPORTANT]
> **TokenMini 0.17.0（Build 32）** 新增用量工作台，可按产品或模型查看消耗。目录收录 114 款产品，标明可读取本机记录或导入用量的产品。连接支持的账户后，还可查看额度和重置时间。[下载已公证安装包](https://download.tokenmini.cc/releases/v0.17.0/TokenMini-0.17.0.dmg)。

## 为什么是 TokenMini

| | 你能得到什么 |
| --- | --- |
| **系统脉搏** | 在菜单栏查看 CPU、内存、网络、磁盘、电池、温度、风扇和高占用进程。 |
| **AI 用量** | 按产品或模型查看输入、输出、缓存和费用，点开可看其用量构成和历史。 |
| **额度感知** | 连接支持的账户或打开额度文件，可查看共享额度、模型专属额度、余额与重置时间，保留来源使用的单位。 |
| **本地优先工具** | 隐私模式、安全缓存清理、内存占用管理、进程结束和可恢复的 Skills 管理。 |

TokenMini 面向高频使用 AI 编程工具、同时又希望看清电脑状态的人。默认“一眼看懂”模式先回答三个实际问题：额度还能撑多久、今天的速度会不会太贵、电脑现在是否吃力；需要时再切换分析模式查看 Token、模型和项目明细。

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

## 功能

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
- 经典、HUD、LED 三套主题，覆盖弹窗、监控台和刘海界面。
- 本机 Skills 发现、安装、复制，以及移动到废纸篓的可恢复卸载。
- 可选额度重置和久坐关怀提醒；均有节流并受总开关控制。
- 可选社区排行；不登录不影响本地监控。

</details>

## 下载与要求

| 要求 | 支持情况 |
| --- | --- |
| 硬件 | Apple Silicon（`arm64`） |
| macOS | 14 或更高版本 |
| 分发 | GitHub Releases、Developer ID 签名与 Apple 公证 |
| App Store | 不提供；沙盒会阻止 SMC 和本机会话读取 |

1. 从 [GitHub Releases](https://github.com/ai798-Lab/TokenMini/releases) 下载最新 `.dmg`。
2. 将 `TokenMini.app` 拖入 `/Applications`。
3. 打开应用，先阅读首次启动隐私说明，再决定是否开启可选功能。

> [!NOTE]
> 请从上方链接下载 TokenMini 的已签名安装包。

## 隐私模型

用量历史、导入的账单和额度快照保存在本机。会话正文、提示词与真实项目路径留在这台 Mac 上。产品统计需要用户同意并配置接收服务。广告追踪和自动崩溃上报默认关闭。

联网功能包括签名模型价格与软件更新、可选的服务商额度查询、手动同步 TRAE Work，以及从指定仓库安装 Skill。用户为额度连接输入的凭证保存在本机钥匙串，仅用于对应服务商。腾讯云请求在本机签名。详细边界见 [隐私说明](PRIVACY.md) 与 [安全策略](SECURITY.md)。

## 从源码构建

需要得到可运行 App 包时请使用项目脚本，不要把裸 `swift build` 当成分发结果：

```bash
./scripts/test.sh
./scripts/build.sh 0.11.0 5
open dist/TokenMini.app
```

项目采用 Swift 5 语言模式、目标 macOS 14+，使用 Swift Package Manager。构建脚本会编译、组装 `dist/TokenMini.app`、按需生成图标，并为本地测试执行 ad-hoc 签名。

公开发布产物必须经过 Developer ID 签名、Apple 公证，并通过已签名的 Sparkle appcast 分发。维护者凭证与内部发布手册刻意保留在公开仓库之外；`SKIP_NOTARIZE=1` 生成的产物不得公开分发。

## 架构要点

- SwiftUI `MenuBarExtra(.window)` 与 Swift Charts；不依赖 Xcode 工程文件。
- CPU/内存使用 Mach API，网络使用 `getifaddrs`，磁盘/电池使用 IOKit，温度/风扇使用 AppleSMC。
- `@MainActor` 可观察状态背后使用各自串行采样队列。
- Sparkle 2 提供签名应用更新。
- 独立官网与轻量 worker 承载可选社区排行。

## 贡献与反馈

- 提交 Pull Request 前请阅读 [CONTRIBUTING.md](CONTRIBUTING.md)。
- 使用结构化[错误报告](https://github.com/ai798-Lab/TokenMini/issues/new?template=bug_report.yml)，并移除 token、会话正文、用户名和真实项目路径。
- 安全问题请使用 GitHub 私密漏洞报告，不要在公开 Issue 中粘贴凭证。
- 版本历史见 [CHANGELOG.md](CHANGELOG.md)。

## 致谢

TokenMini 的灵感来自 SystemPal，并参考了 [exelban/stats](https://github.com/exelban/stats) 与 [ccusage](https://github.com/ryoppippi/ccusage)。第三方许可见 [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt)。

## 许可证

[MIT](LICENSE) © 2026 Liang Heping
