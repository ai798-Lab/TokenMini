<div align="center">
  <img src="website/public/icon.png" width="112" alt="TokenMini app icon">
  <h1>TokenMini</h1>
  <p><strong>Monitor your Mac. Understand your AI.</strong></p>
  <p>See AI usage and costs by product or model, account quotas and Mac system health in a native Apple Silicon menu bar app.</p>

  <p><a href="README.md">English</a> · <a href="README.zh-CN.md">简体中文</a></p>

  <p>
    <a href="https://github.com/ai798-Lab/TokenMini/releases"><img src="https://img.shields.io/github/v/release/ai798-Lab/TokenMini?include_prereleases&style=flat-square&label=release" alt="Latest release"></a>
    <a href="https://github.com/ai798-Lab/TokenMini/actions/workflows/ci.yml"><img src="https://github.com/ai798-Lab/TokenMini/actions/workflows/ci.yml/badge.svg" alt="CI status"></a>
    <a href="LICENSE"><img src="https://img.shields.io/github/license/ai798-Lab/TokenMini?style=flat-square" alt="MIT license"></a>
    <img src="https://img.shields.io/badge/status-public%20beta-F0A54A?style=flat-square" alt="Public beta">
  </p>
  <p>
    <img src="https://img.shields.io/badge/macOS-14%2B-000000?style=flat-square&logo=apple" alt="macOS 14 or later">
    <img src="https://img.shields.io/badge/Apple%20Silicon-arm64-222222?style=flat-square" alt="Apple Silicon arm64">
    <img src="https://img.shields.io/badge/SwiftUI-Swift%205-F05138?style=flat-square&logo=swift&logoColor=white" alt="SwiftUI and Swift 5">
    <img src="https://img.shields.io/badge/privacy-local--first-2EA44F?style=flat-square" alt="Local-first privacy">
  </p>

  <p>
    <a href="https://github.com/ai798-Lab/TokenMini/releases"><strong>Download latest signed DMG</strong></a>
    · <a href="https://tokenmini.cc">Website</a>
    · <a href="#gallery">Gallery</a>
    · <a href="PRIVACY.md">Privacy</a>
  </p>
</div>

![TokenMini brand](website/public/brand/hero.png)

> [!IMPORTANT]
> **TokenMini 0.17.0 (Build 32)** adds a usage workbench for products and models. Browse 114 products, see which ones have local readers or import options, and connect supported accounts to view their allowances and reset times. [Download the notarized installer](https://download.tokenmini.cc/releases/v0.17.0/TokenMini-0.17.0.dmg).

## Why TokenMini

| | What it gives you |
| --- | --- |
| **System pulse** | CPU, memory, network, disk, battery, temperature, fans, and top processes in a menu bar app. |
| **AI usage** | View inputs, outputs, cache tokens and costs by product or model. Select either to see its contributors and usage history. |
| **Quota awareness** | Connect supported accounts or open a quota file. Shared allowances, model-specific limits, balances and reset times retain the units reported by the source. |
| **Local-first tools** | Privacy mode, safe cache cleanup, memory usage management, process termination, and recoverable Skills management. |

TokenMini is designed for people who use AI coding tools heavily but still want a clear view of the Mac underneath them. The default simple mode answers three practical questions: how long the quota may last, whether today's pace is expensive, and whether the computer is under pressure. Analysis mode keeps the detailed token and model breakdown available when needed.

## Gallery

### Three visual systems

The screenshots below illustrate the existing theme features before the 0.11.0 brand update.

| HUD | LED | Classic |
| --- | --- | --- |
| ![HUD dashboard](docs/assets/github/dashboard-hud.png) | ![LED dashboard](docs/assets/github/dashboard-led.png) | ![Classic dashboard](docs/assets/github/dashboard-classic.png) |

### Analysis mode

![Token analysis mode with privacy aliases](docs/assets/github/analysis-mode.png)

### Public website

![TokenMini public website](docs/assets/github/website-home.png)

All app screenshots above were captured from the built macOS app with privacy mode enabled. Project names are replaced with stable aliases. Screens showing unavailable services, credentials, admin tools, or private paths are intentionally excluded.

## Features

<details open>
<summary><strong>System monitoring</strong></summary>

- Stable fixed-width menu bar label for CPU and memory, with an optional tightest-quota remaining indicator; today's AI API-equivalent estimate remains in the popover.
- CPU total/user/system load, real-time chart, and AppleSMC temperature sampling.
- Memory pressure, compression, disk and network throughput, battery health, and fan speed.
- Top processes by CPU or memory, with confirmation before sending `SIGTERM`.
- Safe cache cleanup guarded by lexical path validation, protected paths, and sandbox-style regression tests.

</details>

<details open>
<summary><strong>AI usage and quotas</strong></summary>

- Reads Claude Code logs and Codex sessions, including archived and Zstandard-compressed rollouts. A local ledger preserves previously observed Codex usage.
- Enable official DeepSeek balance and model queries in Data Sources. For per-request token tracking, connect the project's response usage using the [local integration guide](Resources/Integrations/README.md).
- Daily and monthly API-equivalent estimates, recent burn rate, seven-day trends, model/project drill-down, and cache reuse.
- Global `messageId:requestId` de-duplication aligned with ccusage semantics when both identifiers exist.
- Claude OAuth quota access is optional and disabled by default; Codex quota is derived from local rollout events.
- The directory lists 114 products and identifies 11 with local readers, including supported WorkBuddy sessions and Grok Build terminal logs. OpenCode Go usage requires an explicit Go provider identifier. Doubao Work, Qwen Work and Grok chat can use actual metering records you provide. See the [product usage file guide](Resources/Integrations/PRODUCT-USAGE.md).
- The workbench labels official billed charges, costs reported by the source and model-price estimates separately. Missing token, model and quota information remains visible as unknown.
- In **Dashboard → Data Sources**, connect a supported provider, use its authorized command-line tool, or select a local quota file. Multiple accounts are supported, and models on a shared plan show the same pool.

</details>

<details>
<summary><strong>Experience and optional tools</strong></summary>

- Simple and professional information modes.
- Classic, HUD, and LED themes across the popover, dashboard, and notch surfaces.
- Local Skills discovery, installation, copying, and recoverable uninstall-to-Trash behavior.
- Optional quota-reset and wellbeing moments, each rate-limited and controlled by a master switch.
- Optional community ranking; local monitoring works without signing in.

</details>

## Download and requirements

| Requirement | Support |
| --- | --- |
| Hardware | Apple Silicon (`arm64`) |
| macOS | 14 or later |
| Distribution | GitHub Releases, Developer ID signed and Apple notarized |
| App Store | Not available; sandboxing would block SMC and local session access |

1. Download the latest `.dmg` from [GitHub Releases](https://github.com/ai798-Lab/TokenMini/releases).
2. Drag `TokenMini.app` to `/Applications`.
3. Open the app and review the first-run privacy explanation before enabling optional features.

> [!NOTE]
> Install TokenMini from the signed release linked above.

## Privacy model

Usage history, imported billing details and quota snapshots are stored on your Mac. Conversation text, prompts and private project paths stay local. Product analytics requires consent and a configured collection service. Advertising telemetry and automatic crash reporting are disabled.

Network features include signed model prices and updates, optional provider quota queries, user-initiated TRAE Work sync and Skill installation. Credentials entered for quota connections stay in macOS Keychain and are used only for the selected provider. Tencent Cloud requests are signed locally. See the full [Privacy Notice](PRIVACY.md) and [Security Policy](SECURITY.md).

## Build from source

Use the project scripts rather than a bare `swift build` when you need a runnable app bundle:

```bash
./scripts/test.sh
./scripts/build.sh 0.11.0 5
open dist/TokenMini.app
```

The package uses Swift 5 language mode, targets macOS 14+, and is built with Swift Package Manager. The build script compiles, assembles `dist/TokenMini.app`, generates the icon when needed, and applies an ad-hoc signature for local testing.

Public release artifacts must be Developer ID-signed, notarized by Apple, and delivered through a signed Sparkle appcast. Maintainer credentials and operational runbooks are intentionally kept outside this public repository. Do not distribute artifacts produced with `SKIP_NOTARIZE=1`.

## Architecture highlights

- SwiftUI `MenuBarExtra(.window)` and Swift Charts; no Xcode project is required.
- Mach APIs for CPU and memory, `getifaddrs` for network, IOKit for disk/battery, and AppleSMC for temperature/fans.
- Serial sampling queues behind `@MainActor` observable stores.
- Sparkle 2 for signed application updates.
- A separate website and lightweight worker for the optional public ranking.

## Contributing and support

- Read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request.
- Use the structured [bug report](https://github.com/ai798-Lab/TokenMini/issues/new?template=bug_report.yml) and remove tokens, session text, usernames, and real project paths.
- Use GitHub's private vulnerability reporting flow for security issues; do not post credentials in a public Issue.
- Release history is maintained in [CHANGELOG.md](CHANGELOG.md).

## Acknowledgements

TokenMini was inspired by SystemPal and references ideas from [exelban/stats](https://github.com/exelban/stats) and [ccusage](https://github.com/ryoppippi/ccusage). Third-party license notices are listed in [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt).

## License

[MIT](LICENSE) © 2026 Liang Heping
