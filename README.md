<div align="center">
  <img src="website/public/icon.png" width="112" alt="TokenMini app icon">
  <h1>TokenMini</h1>
  <p><strong>Track AI usage on macOS and Windows.</strong></p>
  <p>See token usage and estimated costs by product and model from the Mac menu bar or Windows system tray.</p>

  <p><a href="README.md">English</a> · <a href="README.zh-CN.md">简体中文</a></p>

  <p>
    <a href="https://github.com/ai798-Lab/TokenMini/releases"><img src="https://img.shields.io/github/v/release/ai798-Lab/TokenMini?style=flat-square&label=release" alt="Latest release"></a>
    <a href="https://github.com/ai798-Lab/TokenMini/actions/workflows/ci.yml"><img src="https://github.com/ai798-Lab/TokenMini/actions/workflows/ci.yml/badge.svg" alt="CI status"></a>
    <a href="LICENSE"><img src="https://img.shields.io/github/license/ai798-Lab/TokenMini?style=flat-square" alt="MIT license"></a>
  </p>
  <p>
    <img src="https://img.shields.io/badge/macOS-14%2B-000000?style=flat-square&logo=apple" alt="macOS 14 or later">
    <img src="https://img.shields.io/badge/Apple%20Silicon-arm64-222222?style=flat-square" alt="Apple Silicon arm64">
    <img src="https://img.shields.io/badge/Windows-x64-0078D4?style=flat-square" alt="Windows x64">
    <img src="https://img.shields.io/badge/privacy-local--first-2EA44F?style=flat-square" alt="Local-first privacy">
  </p>

  <p>
    <a href="https://download.tokenmini.cc/releases/v0.18.4/TokenMini-0.18.4.dmg"><strong>Download for macOS</strong></a>
    · <a href="https://download.tokenmini.cc/releases/v0.18.4/TokenMini_0.18.4_x64-setup.exe"><strong>Download for Windows</strong></a>
    · <a href="#download-and-requirements">Verify downloads</a>
    · <a href="https://tokenmini.cc">Website</a>
    · <a href="#gallery">Gallery</a>
    · <a href="PRIVACY.md">Privacy</a>
  </p>
</div>

![TokenMini brand](website/public/brand/hero.png)

> [!IMPORTANT]
> **[TokenMini 0.18.4 (Build 37)](https://github.com/ai798-Lab/TokenMini/releases/tag/v0.18.4)** combines leaderboard totals across computers. Each dashboard still shows local usage.
>
> - **Rankings** · Update and open TokenMini on each computer and sign in to the same ZOPC account. The leaderboard usually refreshes every 15 minutes.
> - **Windows** · TokenMini now reads local Kimi Code usage. Choose one of eight themes in the popover, dashboard or leaderboard to update all three windows.
> - **Cost estimates** · Both platforms update pricing and aliases for Claude Opus 5.6, Sonnet 5.6, Gemini Helium, Kimi K3.2 Flash, Tencent HY and Hunyuan, and ByteDance Seed. Seed 2.0 uses input length per request to select a price tier.

## Why TokenMini

| | What it gives you |
| --- | --- |
| **AI usage** | On both platforms, see input, output and cache tokens, estimated costs and usage trends. |
| **Leaderboards** | On both platforms, browse daily, weekly and monthly rankings for tokens and estimated spend. Sign in to join. |
| **System monitoring (macOS)** | See CPU, memory, network, disk, battery, temperature, fans and top processes in the menu bar. |
| **Account quotas (macOS)** | Connect supported accounts or open a quota file to check shared allowances, model limits, balances and reset times. |

On Windows, TokenMini reads local Claude Code, Codex, Antigravity, Gemini CLI and Kimi Code records. Open the dashboard for a 14-day trend and switch between USD and CNY. On macOS, use simple mode for a quick look at quota, costs and system load, or analysis mode for model and project details.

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

## macOS features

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
- Choose from eight macOS themes including Game Boy · 8-Bit LCD, Walkman · Clear Deck and Pop Art · Hippie Print.
- Local Skills discovery, installation, copying, and recoverable uninstall-to-Trash behavior.
- Optional quota-reset and wellbeing moments, each rate-limited and controlled by a master switch.
- Optional community ranking; local monitoring works without signing in.

</details>

## Download and requirements

| Platform | Installer | SHA-256 | Signing |
| --- | --- | --- | --- |
| macOS 14+ · Apple Silicon | [Download DMG](https://download.tokenmini.cc/releases/v0.18.4/TokenMini-0.18.4.dmg) | [DMG checksum](https://github.com/ai798-Lab/TokenMini/releases/download/v0.18.4/TokenMini-0.18.4.dmg.sha256) | Developer ID signed and Apple notarized |
| Windows x64 | [Download EXE](https://download.tokenmini.cc/releases/v0.18.4/TokenMini_0.18.4_x64-setup.exe) | [EXE checksum](https://github.com/ai798-Lab/TokenMini/releases/download/v0.18.4/TokenMini_0.18.4_x64-setup.exe.sha256) | Unsigned |

Download from the links above or [GitHub Releases](https://github.com/ai798-Lab/TokenMini/releases/tag/v0.18.4). In your downloads folder, run the command for your platform. Compare the SHA-256 value with the matching checksum above, ignoring letter case. If they differ, do not open the file.

- **macOS** · Run `shasum -a 256 TokenMini-0.18.4.dmg` in Terminal. Open the verified DMG, drag `TokenMini.app` into `/Applications` and launch it. Sparkle checks for signed updates.
- **Windows** · Run `Get-FileHash .\TokenMini_0.18.4_x64-setup.exe -Algorithm SHA256` in PowerShell. Run the verified EXE and choose English or Simplified Chinese for setup. If you use TokenMini 0.18.1 on Windows, download and run the 0.18.4 installer to upgrade.

Starting with 0.18.2, TokenMini for Windows checks for updates at startup and every six hours. You can also right-click the tray icon and select “检查更新” (Check for updates). When a new version is available, choose “立即更新” (Update now) in the popover, dashboard or leaderboard to open the download in your browser. Verify and run the installer to finish upgrading.

> [!NOTE]
> The Windows installer is unsigned. If SmartScreen appears, choose **More info → Run anyway** only if the option is available, you downloaded from an official source and the SHA-256 matches.

## Privacy model

Both apps process local usage records on your device. You can monitor usage and browse the public ZOPC leaderboards without signing in. Viewing rankings contacts `api.ai798lab.com`.

When you sign in to ZOPC through TokenMini, you automatically join the leaderboards. Your nickname, avatar and ID are public by default. If you mask your profile, TokenMini still shares your daily totals. Leave the leaderboards to stop syncing. Each summary includes the date, token total, estimated cost, app version and pricing version. Both apps sync daily totals for the current month and week, including weeks that span two months. While you participate in the rankings, the Windows app checks for new or changed totals every 15 minutes. Conversations, prompts and project paths stay local.

Starting with 0.18.4, daily reports include a random installation ID specific to rankings, the scan time and a usage digest. Days with costs but no tokens omit the digest. Each computer syncs the daily totals it can still read. Once a new version reports a day, the server ignores older versions’ reports for that day. Identical full-day records count once. Partial overlaps may still count twice.

The macOS app checks for signed price lists and software updates. Optional network features include provider quota queries, manual TRAE Work sync and Skill installation. Product analytics on macOS requires consent and a configured service. The Windows app uses a built-in price list and reads the release manifest from `tokenmini.cc/release.json` to check for updates. See the [Privacy Notice](PRIVACY.md) and [Security Policy](SECURITY.md).

## Build from source

For Windows, see the [Tauri 2 project](desktop-tauri/) and [Windows build workflow](.github/workflows/windows-tauri.yml) for the Rust tests, UI build and packaging steps.

On macOS, use the project scripts to build a runnable app bundle.

```bash
./scripts/test.sh
./scripts/build.sh 0.18.4 37
open dist/TokenMini.app
```

The package uses Swift 5 language mode, targets macOS 14+, and is built with Swift Package Manager. The build script compiles, assembles `dist/TokenMini.app`, generates the icon when needed, and applies an ad-hoc signature for local testing.

Public macOS releases require Developer ID signing, Apple notarization and signed Sparkle updates. Do not distribute builds produced with `SKIP_NOTARIZE=1`.

## macOS architecture highlights

- SwiftUI `MenuBarExtra(.window)` and Swift Charts; no Xcode project is required.
- Mach APIs for CPU and memory, `getifaddrs` for network, IOKit for disk/battery, and AppleSMC for temperature/fans.
- Serial sampling queues behind `@MainActor` observable stores.
- Sparkle 2 for signed application updates.

## Contributing and support

- Read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request.
- Use the structured [bug report](https://github.com/ai798-Lab/TokenMini/issues/new?template=bug_report.yml) and remove tokens, session text, usernames, and real project paths.
- Use GitHub's private vulnerability reporting flow for security issues; do not post credentials in a public Issue.
- Release history is maintained in [CHANGELOG.md](CHANGELOG.md).

## Acknowledgements

TokenMini was inspired by SystemPal and references ideas from [exelban/stats](https://github.com/exelban/stats) and [ccusage](https://github.com/ryoppippi/ccusage). Third-party license notices are listed in [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt).

## License

[MIT](LICENSE) © 2026 Liang Heping
