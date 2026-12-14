# TokenMini Rust + Tauri 2 Architecture & IPC Contract

## Directory Ownership (Strict Boundaries)
- `desktop-tauri/crates/tokenmini-core/` — Pure Rust library crate (ZERO Tauri/WebView dependencies; 100% reusable for future Flutter FFI via `flutter_rust_bridge`).
- `desktop-tauri/ui/` — React 19 + TypeScript + Vite + Tailwind Prism UI (Desktop Dashboard, Tray Popover, Leaderboard, ZOPC In-App OTP Login, Profile Editor).
- `desktop-tauri/src-tauri/` & `.github/workflows/windows-tauri.yml` — Tauri 2 thin shell (system tray, low-memory hide/destroy WebView, OS keyring via `keyring` crate, Tauri IPC commands delegating to `tokenmini-core`, Windows NSIS `.exe` & `.msi` build/CI).

## Core Rust Public API (`tokenmini_core`)

### 1. Pricing (`tokenmini_core::pricing`)
- `pub const PRICING_SNAPSHOT_VERSION: &str = "2026-12-13";`
- Exact rates matching `Sources/TokenMini/AIUsage/PricingTable.swift` INCLUDING:
  - `gpt-6.3-astra`: input `$8`, output `$40`, cache_write `$10`, cache_read `$0.40`, >272K tier (2x input/cache, 1.5x output), 2x fast.
  - `gpt-6.2-astra` (`$8/$40`), `gpt-6.2-sol` (`$2/$10`), `gpt-6.1-sol` (`$2/$10`), `gpt-6.1-terra` (`$1/$5`), `gpt-6-astra` (`$10/$50`), `gpt-6-sol` (`$2/$10`), `gpt-6-luna` (`$0.1/$0.5`), `gpt-5.6-sol` (`$4/$20`), `gpt-5.6-terra` (`$2/$12`), `gpt-5.6-luna` (`$0.2/$1.2`), `gpt-5.5`/`5.4`/`5.3-codex`/`5.2-codex`/`5-codex`/`5.2`/`5.1`/`5`/`5-mini`/`5-nano`.
  - `claude-fable-5-2` (`$8/$40`, cache_read `$0.2`, cache_write `$10`, cache_write_1h `$16`), `claude-opus-5-5` (`$4/$20`, cache_read `$0.2`, cache_write `$5`, cache_write_1h `$8`), `claude-sonnet-5-5` (`$2/$10`), `claude-haiku-5-5` (`$0.1/$0.5`), `claude-opus-5` (`$5/$25`), `claude-sonnet-5` (`$2/$10`), `claude-opus-4-8`/`4-7`/`4-6`/`4-5`, `claude-sonnet-4-6`/`4-5`/`4`, `claude-haiku-4-5`.
  - Gemini 4 / 3.x / 2.5 (`gemini-4-neon`, `gemini-4-hydrogen`, `gemini-4-carbon`, `gemini-4-argon`, `gemini-3.8-flash`, `gemini-3.7-flash`, `gemini-3.6-flash`, `gemini-3.1-pro`, `gemini-2.5-pro`, `gemini-2.5-flash`).
  - DeepSeek (`deepseek-flash`, `deepseek-v4-flash`, `deepseek-v4.1-flash`, `deepseek-v4-pro`), Kimi (`kimi-k3.1-pro`, `kimi-k3`), MiniMax (`minimax-m4`, `minimax-m3`, `minimax-m2.7`), GLM (`glm-5.3`, `glm-5.2`, `glm-5.1`, `glm-5`).
  - Explicit Antigravity thinking-effort aliases: `-low`, `-medium`, `-high`, `-extra`, `-xhigh` for `gemini-4-*`, `gemini-3.*`, `claude-opus-5-5`, `claude-sonnet-5-5`, `claude-fable-5-2`. Unknown variants MUST return `None` (never fuzzy-prefix fallback!).
- `pub fn normalize_model(raw: &str) -> String`
- `pub fn lookup_pricing(model: &str) -> Option<ModelPricing>`
- `pub fn estimate_cost_usd(model: &str, input: u64, output: u64, cache_write: u64, cache_write_1h: u64, cache_read: u64, fast: bool) -> Option<f64>`

### 2. Cross-Platform Local Scanners (`tokenmini_core::scanner`)
Uses `dirs::home_dir()` so it works identically on Windows (`%USERPROFILE%\...`) and macOS (`~/...`):
- Claude Code: `<home>/.claude/projects/**/*.jsonl`
- Codex CLI: `<home>/.codex/sessions/**/*.jsonl` (deduplicating cumulative token snapshots + `thread_settings_applied` model fallback)
- Antigravity / agy: `<home>/.gemini/antigravity/brain/*/.system_generated/logs/*.jsonl`
- Gemini CLI: `<home>/.gemini/tmp/**/chats/*.json` and `*.jsonl`
- `pub fn scan_all_default() -> UsageSnapshot`
- `pub fn scan_from_roots(roots: &ScanRoots) -> UsageSnapshot` (for deterministic unit tests)
- `UsageSnapshot` (Serialize/Deserialize, camelCase JSON):
  - `scannedAtMs: i64`
  - `today: UsageBucket` (UTC+8 Shanghai today)
  - `last24h: UsageBucket`
  - `week: UsageBucket` (UTC+8 Monday..today)
  - `month: UsageBucket` (UTC+8 1st..today)
  - `byProduct: Vec<ProductSummary>` (`id`, `label`, `tokens`, `costUsd`, `eventCount`, `input`, `output`, `cacheWrite`, `cacheRead`)
  - `byModel: Vec<ModelSummary>` (`model`, `tokens`, `costUsd`, `priced`, `eventCount`)
  - `dailySeries: Vec<DailyPoint>` (`localDay`, `tokens`, `costUsd`)
  - `rankingAggregate: RankingDailyAggregate` (`localDay`, `totalTokens`, `estimatedCostMicroUsd`, `pricingVersion`, `appVersion`)

### 3. ZOPC HTTP Client (`tokenmini_core::zopc`)
Default base URL: `https://zopc-paywall-furjraqgon.cn-beijing.fcapp.run` (overridable via `TOKENMINI_ZOPC_API_BASE` env or config).
Endpoints (matching `ai798-Lab/ai798lab` `fc/zopc-paywall`):
- `POST /auth/otp/send` `{ phone }` → `{ ok, retryAfterSeconds? }`
- `POST /auth/otp/verify` `{ phone, code, client: "tokenmini" }` → `{ ok, token, refreshToken?, expiresIn? }`
- `POST /auth/special` `{ code }` → `{ ok, token }`
- `POST /tokenmini/auth/refresh` `{ refreshToken }` → `{ ok, accessToken, refreshToken, expiresIn }`
- `GET /tokenmini/rankings?metric=tokens|cost&period=day|week|month` (optional Bearer) → `RankingListResponse`
- `GET /tokenmini/rankings/me?period=day|week|month` (Bearer) → `RankingMeResponse`
- `PUT /tokenmini/me/daily-usage` (Bearer) `{ local_day, total_tokens, estimated_cost_micro_usd, pricing_version, app_version }`
- `PATCH /tokenmini/me/privacy` (Bearer) `{ publicProfile }`
- `DELETE /tokenmini/me/ranking` (Bearer)
- `POST /member/profile/nickname` (Bearer) `{ nickname }` → `{ ok, nickname }`
- `POST /member/avatar/select-builtin` (Bearer) `{ avatarId, visibility: "self", idempotencyKey, expectedProfileVersion }`
- `POST /member/avatar/upload-intent` + OSS `PUT` + `POST /member/avatar/custom/commit` (512×512 PNG + lowercase 64-hex SHA-256)

## Tauri 2 IPC Commands (`invoke(...)`)
All commands return JSON camelCase objects or string error messages:
1. `scan_usage() -> UsageSnapshot`
2. `get_session_status() -> { isJoined: boolean }`
3. `zopc_send_otp({ phone: string }) -> { retryAfterSeconds: number }`
4. `zopc_verify_otp({ phone: string, code: string }) -> RankingMeResponse`
5. `zopc_special_login({ code: string }) -> RankingMeResponse`
6. `zopc_get_rankings({ metric: "tokens" | "cost", period: "day" | "week" | "month" }) -> { ranking: RankingListResponse, me: RankingMeResponse | null }`
7. `zopc_sync_usage() -> { syncedAtMs: number, me: RankingMeResponse | null }`
8. `zopc_set_privacy({ publicProfile: boolean }) -> { ok: boolean }`
9. `zopc_leave_ranking() -> { ok: boolean }`
10. `zopc_update_nickname({ nickname: string }) -> { nickname: string }`
11. `zopc_select_builtin_avatar({ avatarId: string }) -> { profileVersion: string, avatarRef: string }`
12. `zopc_upload_custom_avatar({ pngBase64: string }) -> { profileVersion: string, avatarRef: string, avatarUrl: string | null }`
13. `open_dashboard_window() -> void`
14. `open_leaderboard_window() -> void`

## Visual Design Rules (TokenMini Prism — `docs/tokenmini-prism-skin.md`)
- Background `#0B0D0C`, Panel `#151A16`, Panel Hover `#1F261E`, Border `1px solid #404B39`
- Primary ink `#F1F1E9`, Secondary `#B7C1B1`, Faint `#9AA88E`, Brand Mint `#B5FF39` (solid active buttons use `#0B0D0C` text)
- Panel radius `6px`, Control radius `4px`, Primary control height `28–30px`, 96px top-left mint accent line
- System sans-serif typography everywhere (`-apple-system, "Segoe UI", "Microsoft YaHei UI", "PingFang SC", sans-serif`); ONLY numeric readouts use `font-variant-numeric: tabular-nums`
- Built-in 16 pixel avatars (`sym-mobius`, `sym-infinity`, `sym-pyramid`, `sym-babel`, `sym-tree`, `sym-labyrinth`, `sym-ring`, `sym-arch`, `sym-hourglass`, `sym-eclipse`, `sym-compass`, `sym-lighthouse`, `sym-key`, `sym-scale`, `sym-prism`, `sym-wave`) rendered as exact 16×16 `crispEdges` SVGs.
- Tray popover entry card title: `消耗排行`, subtitle when guest: `查看你的 Token 消耗排在第几`.
