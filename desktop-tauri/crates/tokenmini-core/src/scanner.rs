//! Cross-platform local log scanners and UTC+8 Shanghai usage aggregator.
//!
//! Uses `dirs::home_dir()` so paths resolve identically on Windows (`%USERPROFILE%\...`)
//! and macOS/Linux (`~/...`).

use crate::pricing::{estimate_cost_usd, lookup_pricing, normalize_model, PRICING_SNAPSHOT_VERSION};
use chrono::{DateTime, Datelike, Duration, FixedOffset, NaiveDate, TimeZone, Utc};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::collections::{BTreeMap, HashMap, HashSet};
use std::fs::{self, File};
use std::io::{BufRead, BufReader};
use std::path::{Path, PathBuf};
use walkdir::WalkDir;

/// Crate / app version reported alongside daily ranking aggregates.
pub const APP_VERSION: &str = env!("CARGO_PKG_VERSION");

const MAX_JSON_LINE_BYTES: usize = 32 * 1024 * 1024;
const MAX_TOKENS_PER_EVENT: u64 = 1_000_000_000;
const MAX_COST_PER_EVENT: f64 = 1_000_000.0;
const DAILY_SERIES_DAYS: i64 = 14;

/// Configurable scan roots for deterministic testing and cross-platform discovery.
#[derive(Debug, Clone, Default)]
pub struct ScanRoots {
    /// Claude Code `projects` directories (e.g. `<home>/.claude/projects`).
    pub claude_dirs: Vec<PathBuf>,
    /// Codex CLI session directories (e.g. `<home>/.codex/sessions`, `<home>/.codex/archived_sessions`).
    pub codex_dirs: Vec<PathBuf>,
    /// Antigravity brain directory (`<home>/.gemini/antigravity/brain`).
    pub antigravity_brain_dir: Option<PathBuf>,
    /// Gemini CLI temp directory (`<home>/.gemini/tmp`).
    pub gemini_tmp_dir: Option<PathBuf>,
    /// Kimi Code session directories (e.g. `<home>/.kimi-code/sessions`, `<home>/.kimi/sessions`, `%APPDATA%/kimi*`, env overrides).
    pub kimi_dirs: Vec<PathBuf>,
}

impl ScanRoots {
    /// Build default scan roots from a given home directory (pure, no env lookups).
    pub fn from_home(home: &Path) -> Self {
        let mut claude_dirs = Vec::new();
        let xdg_claude = home.join(".config").join("claude").join("projects");
        if xdg_claude.is_dir() {
            claude_dirs.push(xdg_claude);
        }
        claude_dirs.push(home.join(".claude").join("projects"));

        let codex_base = home.join(".codex");
        let codex_dirs = vec![
            codex_base.join("sessions"),
            codex_base.join("archived_sessions"),
        ];

        let kimi_dirs = vec![
            home.join(".kimi-code").join("sessions"),
            home.join(".kimi").join("sessions"),
        ];

        Self {
            claude_dirs,
            codex_dirs,
            antigravity_brain_dir: Some(home.join(".gemini").join("antigravity").join("brain")),
            gemini_tmp_dir: Some(home.join(".gemini").join("tmp")),
            kimi_dirs,
        }
    }

    /// Build default scan roots for the current OS user (`dirs::home_dir()` + standard env overrides).
    pub fn default_for_home() -> Self {
        let Some(home) = dirs::home_dir() else {
            return Self::default();
        };

        let claude_dirs = if let Ok(raw) = std::env::var("CLAUDE_CONFIG_DIR") {
            let trimmed = raw.trim();
            if !trimmed.is_empty() {
                trimmed
                    .split(',')
                    .map(|p| PathBuf::from(p.trim()).join("projects"))
                    .filter(|p| p.is_dir())
                    .collect()
            } else {
                default_claude_dirs(&home)
            }
        } else {
            default_claude_dirs(&home)
        };

        let codex_base = std::env::var("CODEX_HOME")
            .ok()
            .map(|v| v.trim().to_string())
            .filter(|v| !v.is_empty())
            .map(PathBuf::from)
            .unwrap_or_else(|| home.join(".codex"));

        let codex_dirs = vec![
            codex_base.join("sessions"),
            codex_base.join("archived_sessions"),
        ];

        let kimi_dirs = default_kimi_dirs(&home);

        Self {
            claude_dirs,
            codex_dirs,
            antigravity_brain_dir: Some(home.join(".gemini").join("antigravity").join("brain")),
            gemini_tmp_dir: Some(home.join(".gemini").join("tmp")),
            kimi_dirs,
        }
    }
}

fn default_kimi_dirs(home: &Path) -> Vec<PathBuf> {
    let mut dirs = Vec::new();
    let mut push_unique = |path: PathBuf| {
        if !dirs.contains(&path) {
            dirs.push(path);
        }
    };

    for var in ["KIMI_CODE_HOME", "KIMI_SHARE_DIR", "KIMI_HOME"] {
        if let Ok(raw) = std::env::var(var) {
            let trimmed = raw.trim();
            if !trimmed.is_empty() {
                push_unique(PathBuf::from(trimmed).join("sessions"));
            }
        }
    }

    push_unique(home.join(".kimi-code").join("sessions"));
    push_unique(home.join(".kimi").join("sessions"));

    // Windows %APPDATA% / %LOCALAPPDATA% & corporate OneDrive fallbacks (only added if present).
    if let Some(cfg) = dirs::config_dir() {
        for sub in ["kimi-code", "kimi", ".kimi-code", ".kimi"] {
            let candidate = cfg.join(sub).join("sessions");
            if candidate.is_dir() {
                push_unique(candidate);
            }
        }
    }
    if let Some(local) = dirs::data_local_dir() {
        for sub in ["kimi-code", "kimi", ".kimi-code", ".kimi"] {
            let candidate = local.join(sub).join("sessions");
            if candidate.is_dir() {
                push_unique(candidate);
            }
        }
    }
    for var in ["OneDrive", "OneDriveCommercial", "OneDriveConsumer"] {
        if let Ok(raw) = std::env::var(var) {
            let trimmed = raw.trim();
            if !trimmed.is_empty() {
                for sub in [".kimi-code", ".kimi"] {
                    let candidate = PathBuf::from(trimmed).join(sub).join("sessions");
                    if candidate.is_dir() {
                        push_unique(candidate);
                    }
                }
            }
        }
    }

    dirs
}

fn default_claude_dirs(home: &Path) -> Vec<PathBuf> {
    let mut dirs = Vec::new();
    let xdg_base = std::env::var("XDG_CONFIG_HOME")
        .ok()
        .map(|v| v.trim().to_string())
        .filter(|v| !v.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| home.join(".config"));
    let xdg_projects = xdg_base.join("claude").join("projects");
    let dot_projects = home.join(".claude").join("projects");
    if xdg_projects.is_dir() {
        dirs.push(xdg_projects);
    }
    if dot_projects.is_dir() && !dirs.contains(&dot_projects) {
        dirs.push(dot_projects);
    }
    dirs
}

/// Aggregated token & cost metrics for a time window.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct UsageBucket {
    pub tokens: u64,
    pub cost_usd: f64,
    pub input: u64,
    pub output: u64,
    pub cache_write: u64,
    pub cache_read: u64,
    pub event_count: u64,
}

impl UsageBucket {
    fn add(&mut self, ev: &PricedUsageEvent) {
        self.tokens = self.tokens.saturating_add(ev.total_tokens());
        self.cost_usd += ev.cost_usd;
        self.input = self.input.saturating_add(ev.input);
        self.output = self.output.saturating_add(ev.output);
        self.cache_write = self.cache_write.saturating_add(ev.cache_write);
        self.cache_read = self.cache_read.saturating_add(ev.cache_read);
        self.event_count = self.event_count.saturating_add(1);
    }
}

/// Per-product usage breakdown.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ProductSummary {
    pub id: String,
    pub label: String,
    pub tokens: u64,
    pub cost_usd: f64,
    pub event_count: u64,
    pub input: u64,
    pub output: u64,
    pub cache_write: u64,
    pub cache_read: u64,
}

/// Per-model usage breakdown.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ModelSummary {
    pub model: String,
    pub tokens: u64,
    pub cost_usd: f64,
    pub priced: bool,
    pub event_count: u64,
}

/// Single day point in the UTC+8 daily trend series.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct DailyPoint {
    pub local_day: String,
    pub tokens: u64,
    pub cost_usd: f64,
}

/// Daily summary formatted for ZOPC leaderboard sync (`PUT /tokenmini/me/daily-usage`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RankingDailyAggregate {
    pub local_day: String,
    pub total_tokens: i64,
    pub estimated_cost_micro_usd: i64,
    pub pricing_version: String,
    pub app_version: String,
    /// 同步专用元数据不经过前端。
    #[serde(skip)]
    pub sampled_at_ms: i64,
    #[serde(skip)]
    pub usage_digest: Option<String>,
}

/// Full local usage snapshot returned to the UI / Tauri shell.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct UsageSnapshot {
    pub scanned_at_ms: i64,
    pub today: UsageBucket,
    pub last24h: UsageBucket,
    pub week: UsageBucket,
    pub month: UsageBucket,
    pub by_product: Vec<ProductSummary>,
    pub by_model: Vec<ModelSummary>,
    pub daily_series: Vec<DailyPoint>,
    pub ranking_aggregate: RankingDailyAggregate,
    pub ranking_backfill_aggregates: Vec<RankingDailyAggregate>,
}

#[derive(Debug, Clone)]
struct RawUsageEvent {
    timestamp: DateTime<Utc>,
    product_id: &'static str,
    model: String,
    input: u64,
    output: u64,
    cache_write: u64,
    cache_write_1h: u64,
    cache_read: u64,
    fast: bool,
    authoritative_cost_usd: Option<f64>,
}

#[derive(Debug, Clone)]
struct PricedUsageEvent {
    timestamp: DateTime<Utc>,
    product_id: &'static str,
    model: String,
    input: u64,
    output: u64,
    cache_write: u64,
    cache_read: u64,
    cost_usd: f64,
    priced: bool,
}

impl PricedUsageEvent {
    fn total_tokens(&self) -> u64 {
        self.input
            .saturating_add(self.output)
            .saturating_add(self.cache_write)
            .saturating_add(self.cache_read)
    }

    fn from_raw(raw: RawUsageEvent) -> Self {
        let trimmed = raw.model.trim();
        let display_model = if trimmed.is_empty() {
            "unknown".to_string()
        } else {
            let norm = normalize_model(trimmed);
            if norm.is_empty() {
                "unknown".to_string()
            } else {
                norm
            }
        };

        let estimated = estimate_cost_usd(
            &raw.model,
            raw.input,
            raw.output,
            raw.cache_write,
            raw.cache_write_1h,
            raw.cache_read,
            raw.fast,
        );
        let priced = raw.authoritative_cost_usd.is_some() || lookup_pricing(&raw.model).is_some();
        let cost_usd = raw
            .authoritative_cost_usd
            .or(estimated)
            .unwrap_or(0.0);

        Self {
            timestamp: raw.timestamp,
            product_id: raw.product_id,
            model: display_model,
            input: raw.input,
            output: raw.output,
            cache_write: raw.cache_write,
            cache_read: raw.cache_read,
            cost_usd,
            priced,
        }
    }
}

/// Scan all default local directories for the current OS user.
pub fn scan_all_default() -> UsageSnapshot {
    let roots = ScanRoots::default_for_home();
    scan_from_roots(&roots)
}

/// Scan from explicit roots using the current UTC time.
pub fn scan_from_roots(roots: &ScanRoots) -> UsageSnapshot {
    scan_from_roots_at(roots, Utc::now())
}

/// Scan from explicit roots evaluated at a fixed UTC timestamp (deterministic for unit tests).
pub fn scan_from_roots_at(roots: &ScanRoots, now_utc: DateTime<Utc>) -> UsageSnapshot {
    let cutoff = now_utc - Duration::days(366);
    let mut raw_events = Vec::new();

    raw_events.extend(scan_claude(&roots.claude_dirs, cutoff));
    raw_events.extend(scan_codex(&roots.codex_dirs, cutoff));
    if let Some(ref brain) = roots.antigravity_brain_dir {
        raw_events.extend(scan_antigravity(brain, cutoff));
    }
    if let Some(ref gemini_tmp) = roots.gemini_tmp_dir {
        raw_events.extend(scan_gemini(gemini_tmp, cutoff));
    }
    raw_events.extend(scan_kimi(&roots.kimi_dirs, cutoff));

    let priced: Vec<PricedUsageEvent> = raw_events
        .into_iter()
        .map(PricedUsageEvent::from_raw)
        .collect();

    aggregate_events(&priced, now_utc)
}

fn product_label(id: &str) -> &'static str {
    match id {
        "claude" => "Claude Code",
        "codex" => "Codex CLI",
        "antigravity" => "Antigravity",
        "gemini" => "Gemini CLI",
        "kimi" => "Kimi Code",
        _ => "Other",
    }
}

/// Aggregate priced events into UTC+8 Shanghai buckets, breakdowns, 14-day series, and ranking payload.
fn aggregate_events(events: &[PricedUsageEvent], now_utc: DateTime<Utc>) -> UsageSnapshot {
    let shanghai = FixedOffset::east_opt(8 * 3600).expect("valid UTC+8 offset");
    let now_sh = now_utc.with_timezone(&shanghai);
    let today_date = now_sh.date_naive();

    let days_from_monday = i64::from(today_date.weekday().num_days_from_monday());
    let week_start = today_date - Duration::days(days_from_monday);
    let month_start = NaiveDate::from_ymd_opt(today_date.year(), today_date.month(), 1)
        .unwrap_or(today_date);
    let earliest_backfill = today_date - Duration::days(34);
    let backfill_start = earliest_backfill.max(month_start.min(week_start));
    let series_start = today_date - Duration::days(DAILY_SERIES_DAYS - 1);
    let last24h_start = now_utc - Duration::hours(24);

    let mut today = UsageBucket::default();
    let mut last24h = UsageBucket::default();
    let mut week = UsageBucket::default();
    let mut month = UsageBucket::default();

    let mut by_product_map: HashMap<&'static str, ProductSummary> = HashMap::new();
    let mut by_model_map: HashMap<String, ModelSummary> = HashMap::new();
    let mut daily_map: BTreeMap<NaiveDate, (u64, f64)> = BTreeMap::new();
    for offset in 0..DAILY_SERIES_DAYS {
        let day = series_start + Duration::days(offset);
        daily_map.insert(day, (0, 0.0));
    }
    let mut backfill_map: BTreeMap<NaiveDate, (u64, f64)> = BTreeMap::new();
    let mut digest_lines: BTreeMap<NaiveDate, Vec<String>> = BTreeMap::new();

    for ev in events {
        let ev_sh = ev.timestamp.with_timezone(&shanghai);
        let ev_date = ev_sh.date_naive();

        if ev_date == today_date {
            today.add(ev);
        }
        if ev.timestamp >= last24h_start && ev.timestamp <= now_utc + Duration::hours(1) {
            last24h.add(ev);
        }
        if ev_date >= week_start && ev_date <= today_date {
            week.add(ev);
        }
        if ev_date >= month_start && ev_date <= today_date {
            month.add(ev);

            let prod = by_product_map
                .entry(ev.product_id)
                .or_insert_with(|| ProductSummary {
                    id: ev.product_id.to_string(),
                    label: product_label(ev.product_id).to_string(),
                    tokens: 0,
                    cost_usd: 0.0,
                    event_count: 0,
                    input: 0,
                    output: 0,
                    cache_write: 0,
                    cache_read: 0,
                });
            prod.tokens = prod.tokens.saturating_add(ev.total_tokens());
            prod.cost_usd += ev.cost_usd;
            prod.event_count = prod.event_count.saturating_add(1);
            prod.input = prod.input.saturating_add(ev.input);
            prod.output = prod.output.saturating_add(ev.output);
            prod.cache_write = prod.cache_write.saturating_add(ev.cache_write);
            prod.cache_read = prod.cache_read.saturating_add(ev.cache_read);

            let mdl = by_model_map
                .entry(ev.model.clone())
                .or_insert_with(|| ModelSummary {
                    model: ev.model.clone(),
                    tokens: 0,
                    cost_usd: 0.0,
                    priced: ev.priced,
                    event_count: 0,
                });
            mdl.tokens = mdl.tokens.saturating_add(ev.total_tokens());
            mdl.cost_usd += ev.cost_usd;
            mdl.priced = mdl.priced || ev.priced;
            mdl.event_count = mdl.event_count.saturating_add(1);
        }

        if let Some(entry) = daily_map.get_mut(&ev_date) {
            entry.0 = entry.0.saturating_add(ev.total_tokens());
            entry.1 += ev.cost_usd;
        }
        if ev_date >= backfill_start && ev_date <= today_date {
            let entry = backfill_map.entry(ev_date).or_insert((0, 0.0));
            entry.0 = entry.0.saturating_add(ev.total_tokens());
            entry.1 += ev.cost_usd.max(0.0);
            if ev.total_tokens() > 0 {
                let timestamp_ms = ev.timestamp.timestamp_millis()
                    + i64::from(ev.timestamp.timestamp_subsec_nanos() % 1_000_000 >= 500_000);
                digest_lines.entry(ev_date).or_default().push(format!(
                    "{}:{}:{}:{}:{}:{}",
                    timestamp_ms, ev.product_id, ev.input, ev.output, ev.cache_write, ev.cache_read
                ));
            }
        }
    }

    let usage_digests: BTreeMap<NaiveDate, String> = digest_lines
        .into_iter()
        .map(|(day, mut lines)| {
            lines.sort_unstable();
            let mut hasher = Sha256::new();
            for line in lines {
                hasher.update(line.as_bytes());
                hasher.update(b"\n");
            }
            (day, hex::encode(hasher.finalize()))
        })
        .collect();

    let mut by_product: Vec<ProductSummary> = by_product_map.into_values().collect();
    by_product.sort_by(|a, b| {
        b.tokens
            .cmp(&a.tokens)
            .then_with(|| b.cost_usd.total_cmp(&a.cost_usd))
            .then_with(|| a.id.cmp(&b.id))
    });

    let mut by_model: Vec<ModelSummary> = by_model_map.into_values().collect();
    by_model.sort_by(|a, b| {
        b.tokens
            .cmp(&a.tokens)
            .then_with(|| b.cost_usd.total_cmp(&a.cost_usd))
            .then_with(|| a.model.cmp(&b.model))
    });

    let daily_series: Vec<DailyPoint> = daily_map
        .into_iter()
        .map(|(day, (tokens, cost_usd))| DailyPoint {
            local_day: day.format("%Y-%m-%d").to_string(),
            tokens,
            cost_usd,
        })
        .collect();

    let ranking_aggregate = RankingDailyAggregate {
        local_day: today_date.format("%Y-%m-%d").to_string(),
        total_tokens: i64::try_from(today.tokens).unwrap_or(i64::MAX),
        estimated_cost_micro_usd: (today.cost_usd.max(0.0) * 1_000_000.0).round() as i64,
        pricing_version: PRICING_SNAPSHOT_VERSION.to_string(),
        app_version: APP_VERSION.to_string(),
        sampled_at_ms: now_utc.timestamp_millis(),
        usage_digest: usage_digests.get(&today_date).cloned(),
    };

    let mut ranking_backfill_aggregates = Vec::new();
    let mut cursor = backfill_start;
    while cursor <= today_date {
        let (tokens_u64, cost_usd) = backfill_map.get(&cursor).copied().unwrap_or((0, 0.0));
        let total_tokens = i64::try_from(tokens_u64).unwrap_or(i64::MAX);
        let estimated_cost_micro_usd = (cost_usd.max(0.0) * 1_000_000.0).round() as i64;
        if cursor == today_date || total_tokens > 0 || estimated_cost_micro_usd > 0 {
            ranking_backfill_aggregates.push(RankingDailyAggregate {
                local_day: cursor.format("%Y-%m-%d").to_string(),
                total_tokens,
                estimated_cost_micro_usd,
                pricing_version: PRICING_SNAPSHOT_VERSION.to_string(),
                app_version: APP_VERSION.to_string(),
                sampled_at_ms: now_utc.timestamp_millis(),
                usage_digest: usage_digests.get(&cursor).cloned(),
            });
        }
        cursor += Duration::days(1);
    }

    UsageSnapshot {
        scanned_at_ms: now_utc.timestamp_millis(),
        today,
        last24h,
        week,
        month,
        by_product,
        by_model,
        daily_series,
        ranking_aggregate,
        ranking_backfill_aggregates,
    }
}

// ============================================================================
// 1. Claude Code Scanner (`<home>/.claude/projects/**/*.jsonl`)
// ============================================================================

#[derive(Deserialize)]
struct ClaudeRecord {
    timestamp: Option<serde_json::Value>,
    #[serde(rename = "requestId")]
    request_id: Option<String>,
    #[serde(rename = "costUSD")]
    cost_usd: Option<f64>,
    message: Option<ClaudeMessage>,
}

#[derive(Deserialize)]
struct ClaudeMessage {
    id: Option<String>,
    model: Option<String>,
    usage: Option<ClaudeUsage>,
}

#[derive(Deserialize)]
struct ClaudeUsage {
    input_tokens: Option<f64>,
    output_tokens: Option<f64>,
    cache_creation_input_tokens: Option<f64>,
    cache_read_input_tokens: Option<f64>,
    cache_creation: Option<ClaudeCacheCreation>,
    speed: Option<String>,
}

#[derive(Deserialize)]
struct ClaudeCacheCreation {
    ephemeral_1h_input_tokens: Option<f64>,
}

struct ClaudeParsedLine {
    timestamp: DateTime<Utc>,
    model: String,
    input: u64,
    output: u64,
    cache_write: u64,
    cache_write_1h: u64,
    cache_read: u64,
    fast: bool,
    cost_usd: Option<f64>,
    metering_key: Option<String>,
}

fn scan_claude(roots: &[PathBuf], cutoff: DateTime<Utc>) -> Vec<RawUsageEvent> {
    let mut visited = HashSet::new();
    let mut per_file: Vec<(Option<DateTime<Utc>>, String, Vec<ClaudeParsedLine>)> = Vec::new();

    for root in roots {
        if !root.is_dir() {
            continue;
        }
        for entry in WalkDir::new(root)
            .follow_links(false)
            .into_iter()
            .filter_map(Result::ok)
        {
            if !entry.file_type().is_file() {
                continue;
            }
            let path = entry.path();
            if path.extension().and_then(|s| s.to_str()) != Some("jsonl") {
                continue;
            }
            let canonical = fs::canonicalize(path).unwrap_or_else(|_| path.to_path_buf());
            if !visited.insert(canonical.clone()) {
                continue;
            }

            let mut lines = Vec::new();
            let mut min_ts: Option<DateTime<Utc>> = None;
            let _ = for_each_line(path, |raw_line| {
                if raw_line.len() > MAX_JSON_LINE_BYTES {
                    return;
                }
                if !raw_line.contains("\"usage\"")
                    || !raw_line.contains("\"input_tokens\"")
                    || !raw_line.contains("\"output_tokens\"")
                {
                    return;
                }
                let Ok(rec) = serde_json::from_str::<ClaudeRecord>(raw_line) else {
                    return;
                };
                let Some(ts) = rec.timestamp.as_ref().and_then(parse_timestamp_value) else {
                    return;
                };
                if ts < cutoff {
                    return;
                }
                let Some(msg) = rec.message else { return };
                let Some(usage) = msg.usage else { return };
                let (Some(raw_in), Some(raw_out)) = (usage.input_tokens, usage.output_tokens)
                else {
                    return;
                };
                let model = msg.model.unwrap_or_else(|| "unknown".to_string());
                if model == "<synthetic>" {
                    return;
                }

                let metering_key = match (msg.id.as_deref(), rec.request_id.as_deref()) {
                    (Some(m), Some(r)) if !m.is_empty() && !r.is_empty() => {
                        Some(format!("{m}:{r}"))
                    }
                    _ => None,
                };

                min_ts = Some(match min_ts {
                    Some(prev) if prev <= ts => prev,
                    _ => ts,
                });

                lines.push(ClaudeParsedLine {
                    timestamp: ts,
                    model,
                    input: sanitize_tokens(Some(raw_in)),
                    output: sanitize_tokens(Some(raw_out)),
                    cache_write: sanitize_tokens(usage.cache_creation_input_tokens),
                    cache_write_1h: sanitize_tokens(
                        usage
                            .cache_creation
                            .and_then(|c| c.ephemeral_1h_input_tokens),
                    ),
                    cache_read: sanitize_tokens(usage.cache_read_input_tokens),
                    fast: usage.speed.as_deref() == Some("fast"),
                    cost_usd: sanitize_cost(rec.cost_usd),
                    metering_key,
                });
            });

            per_file.push((min_ts, canonical.to_string_lossy().into_owned(), lines));
        }
    }

    // Order files by earliest timestamp ascending, then path ascending.
    per_file.sort_by(|a, b| match (a.0, b.0) {
        (Some(ta), Some(tb)) => ta.cmp(&tb).then_with(|| a.1.cmp(&b.1)),
        (Some(_), None) => std::cmp::Ordering::Less,
        (None, Some(_)) => std::cmp::Ordering::Greater,
        (None, None) => a.1.cmp(&b.1),
    });

    // Keep-first attribution + max(output_tokens) across streaming snapshots of the same messageId:requestId.
    let mut seen_idx: HashMap<String, usize> = HashMap::new();
    let mut events: Vec<RawUsageEvent> = Vec::new();

    for (_, _, lines) in per_file {
        for line in lines {
            if let Some(key) = line.metering_key {
                if let Some(&idx) = seen_idx.get(&key) {
                    if line.output > events[idx].output {
                        events[idx].output = line.output;
                    }
                    continue;
                }
                seen_idx.insert(key, events.len());
            }
            events.push(RawUsageEvent {
                timestamp: line.timestamp,
                product_id: "claude",
                model: line.model,
                input: line.input,
                output: line.output,
                cache_write: line.cache_write,
                cache_write_1h: line.cache_write_1h,
                cache_read: line.cache_read,
                fast: line.fast,
                authoritative_cost_usd: line.cost_usd,
            });
        }
    }

    events
}

// ============================================================================
// 2. Codex CLI Scanner (`<home>/.codex/sessions/**/*.jsonl`)
// ============================================================================

#[derive(Deserialize)]
struct CodexRecord {
    timestamp: Option<serde_json::Value>,
    #[serde(rename = "type")]
    record_type: Option<String>,
    payload: Option<CodexPayload>,
}

#[derive(Deserialize)]
struct CodexPayload {
    #[serde(rename = "type")]
    payload_type: Option<String>,
    model: Option<String>,
    service_tier: Option<String>,
    thread_settings: Option<CodexThreadSettings>,
    info: Option<CodexTokenInfo>,
}

#[derive(Deserialize)]
struct CodexThreadSettings {
    model: Option<String>,
    service_tier: Option<String>,
}

#[derive(Deserialize)]
struct CodexTokenInfo {
    last_token_usage: Option<CodexTokenUsage>,
    total_token_usage: Option<CodexTokenUsage>,
}

#[derive(Deserialize, Clone, PartialEq)]
struct CodexTokenUsage {
    input_tokens: Option<f64>,
    cached_input_tokens: Option<f64>,
    output_tokens: Option<f64>,
    cache_write_input_tokens: Option<f64>,
}

fn scan_codex(roots: &[PathBuf], cutoff: DateTime<Utc>) -> Vec<RawUsageEvent> {
    let mut files: Vec<PathBuf> = Vec::new();
    let mut visited = HashSet::new();

    for root in roots {
        if !root.is_dir() {
            continue;
        }
        for entry in WalkDir::new(root)
            .follow_links(false)
            .into_iter()
            .filter_map(Result::ok)
        {
            if !entry.file_type().is_file() {
                continue;
            }
            let path = entry.path();
            if path.extension().and_then(|s| s.to_str()) != Some("jsonl") {
                continue;
            }
            let canonical = fs::canonicalize(path).unwrap_or_else(|_| path.to_path_buf());
            if visited.insert(canonical.clone()) {
                files.push(canonical);
            }
        }
    }
    files.sort();

    let mut events = Vec::new();
    let mut seen_keys = HashSet::new();

    for path in files {
        let session = path
            .file_stem()
            .and_then(|s| s.to_str())
            .unwrap_or("unknown")
            .to_string();

        let mut model = "unknown".to_string();
        let mut fast = false;
        let mut previous_total: Option<CodexTokenUsage> = None;

        let _ = for_each_line(&path, |raw_line| {
            if raw_line.len() > MAX_JSON_LINE_BYTES {
                return;
            }
            if !raw_line.contains("token_count")
                && !raw_line.contains("turn_context")
                && !raw_line.contains("thread_settings_applied")
            {
                return;
            }
            let Ok(rec) = serde_json::from_str::<CodexRecord>(raw_line) else {
                return;
            };
            let Some(rec_type) = rec.record_type.as_deref() else {
                return;
            };
            let Some(payload) = rec.payload else { return };

            match rec_type {
                "turn_context" => {
                    if let Some(m) = payload.model.as_deref().map(str::trim) {
                        if !m.is_empty() {
                            model = m.to_string();
                        }
                    }
                    fast = matches!(
                        payload.service_tier.as_deref(),
                        Some("fast") | Some("priority")
                    );
                }
                "event_msg" => {
                    if payload.payload_type.as_deref() == Some("thread_settings_applied") {
                        if let Some(ts) = payload.thread_settings {
                            if let Some(m) = ts.model.as_deref().map(str::trim) {
                                if !m.is_empty() {
                                    model = m.to_string();
                                }
                            }
                            if let Some(tier) = ts.service_tier.as_deref() {
                                fast = matches!(tier, "fast" | "priority");
                            }
                        }
                        return;
                    }
                    if payload.payload_type.as_deref() != Some("token_count") {
                        return;
                    }
                    let Some(info) = payload.info else { return };
                    let Some(last) = info.last_token_usage else {
                        return;
                    };
                    let Some(ts) = rec.timestamp.as_ref().and_then(parse_timestamp_value) else {
                        return;
                    };
                    if let Some(total) = info.total_token_usage {
                        if previous_total.as_ref() == Some(&total) {
                            return;
                        }
                        previous_total = Some(total);
                    }
                    if ts < cutoff {
                        return;
                    }

                    let input_raw = sanitize_tokens(last.input_tokens);
                    let cached = sanitize_tokens(last.cached_input_tokens).min(input_raw);
                    let output = sanitize_tokens(last.output_tokens);
                    let write =
                        sanitize_tokens(last.cache_write_input_tokens).min(input_raw - cached);
                    let non_cached = input_raw.saturating_sub(cached).saturating_sub(write);
                    if non_cached + cached + write + output == 0 {
                        return;
                    }

                    let dedupe_key = format!(
                        "{session}|{}|{model}|{input_raw}|{cached}|{write}|{output}",
                        ts.timestamp_millis()
                    );
                    if !seen_keys.insert(dedupe_key) {
                        return;
                    }

                    events.push(RawUsageEvent {
                        timestamp: ts,
                        product_id: "codex",
                        model: model.clone(),
                        input: non_cached,
                        output,
                        cache_write: write,
                        cache_write_1h: 0,
                        cache_read: cached,
                        fast,
                        authoritative_cost_usd: None,
                    });
                }
                _ => {}
            }
        });
    }

    events
}

// ============================================================================
// 3. Antigravity / agy Scanner (`<home>/.gemini/antigravity/brain/*/.system_generated/logs/*.jsonl`)
// ============================================================================

fn scan_antigravity(brain_root: &Path, cutoff: DateTime<Utc>) -> Vec<RawUsageEvent> {
    if !brain_root.is_dir() {
        return Vec::new();
    }
    let Ok(read_dir) = fs::read_dir(brain_root) else {
        return Vec::new();
    };

    let mut conv_dirs: Vec<PathBuf> = read_dir
        .filter_map(Result::ok)
        .map(|e| e.path())
        .filter(|p| p.is_dir())
        .collect();
    conv_dirs.sort();

    let mut events = Vec::new();

    for conv_dir in conv_dirs {
        let conv_id = conv_dir
            .file_name()
            .and_then(|s| s.to_str())
            .unwrap_or("unknown")
            .to_string();
        let logs_dir = conv_dir.join(".system_generated").join("logs");
        if !logs_dir.is_dir() {
            continue;
        }
        let Ok(log_entries) = fs::read_dir(&logs_dir) else {
            continue;
        };

        let mut jsonl_files: Vec<PathBuf> = log_entries
            .filter_map(Result::ok)
            .map(|e| e.path())
            .filter(|p| p.is_file() && p.extension().and_then(|s| s.to_str()) == Some("jsonl"))
            .collect();
        jsonl_files.sort();

        // Avoid double-reading `transcript_full.jsonl` when `transcript.jsonl` is present.
        let has_compact_transcript = jsonl_files
            .iter()
            .any(|p| p.file_name().and_then(|s| s.to_str()) == Some("transcript.jsonl"));
        if has_compact_transcript {
            jsonl_files.retain(|p| {
                p.file_name().and_then(|s| s.to_str()) != Some("transcript_full.jsonl")
            });
        }

        let mut order: Vec<String> = Vec::new();
        let mut step_entries: HashMap<String, RawUsageEvent> = HashMap::new();
        let mut last_known_model: Option<String> = None;
        let mut first_known_model: Option<String> = None;
        let mut inherited_keys: Vec<String> = Vec::new();

        for file in jsonl_files {
            let _ = for_each_line(&file, |raw_line| {
                if raw_line.len() > MAX_JSON_LINE_BYTES {
                    return;
                }
                if !raw_line.contains("input_tokens")
                    && !raw_line.contains("output_tokens")
                    && !raw_line.contains("cache_read_tokens")
                    && !raw_line.contains("cache_creation_tokens")
                {
                    return;
                }
                let Ok(val) = serde_json::from_str::<serde_json::Value>(raw_line) else {
                    return;
                };
                let Some(obj) = val.as_object() else { return };
                let Some(ts) = obj
                    .get("created_at")
                    .or_else(|| obj.get("timestamp"))
                    .and_then(parse_timestamp_value)
                else {
                    return;
                };

                let input = json_token(obj, "input_tokens");
                let output = json_token(obj, "output_tokens");
                let cache_read = json_token(obj, "cache_read_tokens");
                let cache_write = json_token(obj, "cache_creation_tokens");
                if input + output + cache_read + cache_write == 0 {
                    return;
                }

                let raw_model = obj
                    .get("model")
                    .and_then(|v| v.as_str())
                    .map(str::trim)
                    .filter(|s| !s.is_empty());
                let is_placeholder = raw_model
                    .map(|m| m.starts_with("MODEL_PLACEHOLDER_"))
                    .unwrap_or(false);
                let (model, needs_backfill) = match raw_model {
                    Some(m) if !is_placeholder => {
                        let owned = m.to_string();
                        if first_known_model.is_none() {
                            first_known_model = Some(owned.clone());
                        }
                        last_known_model = Some(owned.clone());
                        (owned, false)
                    }
                    _ => match &last_known_model {
                        Some(known) => (known.clone(), false),
                        None => ("unknown".to_string(), true),
                    },
                };

                let step_key = if let Some(idx) = obj.get("step_index").and_then(|v| v.as_i64()) {
                    format!("step:{conv_id}:{idx}")
                } else {
                    let digest = sha256_hex(
                        format!(
                            "{}|{}|{model}|{input}|{output}|{cache_write}|{cache_read}",
                            conv_id,
                            ts.timestamp_millis()
                        )
                        .as_bytes(),
                    );
                    format!("hash:{conv_id}:{digest}")
                };

                if !step_entries.contains_key(&step_key) {
                    order.push(step_key.clone());
                }
                if needs_backfill {
                    inherited_keys.push(step_key.clone());
                }
                step_entries.insert(
                    step_key,
                    RawUsageEvent {
                        timestamp: ts,
                        product_id: "antigravity",
                        model,
                        input,
                        output,
                        cache_write,
                        cache_write_1h: 0,
                        cache_read,
                        fast: false,
                        authoritative_cost_usd: None,
                    },
                );
            });
        }

        if let Some(ref fallback) = first_known_model {
            for key in inherited_keys {
                if let Some(ev) = step_entries.get_mut(&key) {
                    if ev.model == "unknown" {
                        ev.model = fallback.clone();
                    }
                }
            }
        }

        for key in order {
            if let Some(ev) = step_entries.remove(&key) {
                if ev.timestamp >= cutoff {
                    events.push(ev);
                }
            }
        }
    }

    events
}

// ============================================================================
// 4. Gemini CLI Scanner (`<home>/.gemini/tmp/**/chats/*.json` and `*.jsonl`)
// ============================================================================

fn scan_gemini(tmp_root: &Path, cutoff: DateTime<Utc>) -> Vec<RawUsageEvent> {
    if !tmp_root.is_dir() {
        return Vec::new();
    }

    let mut files: Vec<PathBuf> = Vec::new();
    for entry in WalkDir::new(tmp_root)
        .follow_links(false)
        .into_iter()
        .filter_map(Result::ok)
    {
        if !entry.file_type().is_file() {
            continue;
        }
        let path = entry.path();
        let ext = path
            .extension()
            .and_then(|s| s.to_str())
            .map(|s| s.to_ascii_lowercase());
        if !matches!(ext.as_deref(), Some("json") | Some("jsonl")) {
            continue;
        }
        let in_chats_dir = path
            .parent()
            .and_then(|p| p.file_name())
            .and_then(|s| s.to_str())
            == Some("chats");
        let is_session_file = path
            .file_name()
            .and_then(|s| s.to_str())
            .map(|s| s.starts_with("session-"))
            .unwrap_or(false);
        if in_chats_dir || is_session_file {
            files.push(path.to_path_buf());
        }
    }
    files.sort();

    let mut events = Vec::new();
    let mut seen_ids = HashSet::new();

    for path in files {
        let ext = path
            .extension()
            .and_then(|s| s.to_str())
            .map(|s| s.to_ascii_lowercase());
        let rows = if ext.as_deref() == Some("jsonl") {
            parse_gemini_jsonl(&path, cutoff)
        } else {
            parse_gemini_json(&path, cutoff)
        };
        for (id, ev) in rows {
            if seen_ids.insert(id) {
                events.push(ev);
            }
        }
    }

    events
}

fn gemini_token_counts(t: &serde_json::Map<String, serde_json::Value>) -> (u64, u64, u64) {
    let raw_input = json_token(t, "input");
    let cached = raw_input.min(json_token(t, "cached").max(json_token(t, "cacheRead")));
    let tool_tokens = json_token(t, "tool");
    let thoughts = json_token(t, "thoughts")
        .max(json_token(t, "thought"))
        .max(json_token(t, "reasoningTokens"));
    let input = raw_input.saturating_sub(cached).saturating_add(tool_tokens);
    let output = json_token(t, "output").saturating_add(thoughts);
    (input, output, cached)
}

fn parse_gemini_json(path: &Path, cutoff: DateTime<Utc>) -> Vec<(String, RawUsageEvent)> {
    let Ok(bytes) = fs::read(path) else {
        return Vec::new();
    };
    if bytes.len() > MAX_JSON_LINE_BYTES {
        return Vec::new();
    }
    let Ok(val) = serde_json::from_slice::<serde_json::Value>(&bytes) else {
        return Vec::new();
    };
    let Some(obj) = val.as_object() else {
        return Vec::new();
    };
    let Some(messages) = obj.get("messages").and_then(|v| v.as_array()) else {
        return Vec::new();
    };

    let session = obj
        .get("sessionId")
        .and_then(|v| v.as_str())
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(ToString::to_string)
        .unwrap_or_else(|| {
            path.file_name()
                .and_then(|s| s.to_str())
                .unwrap_or("unknown")
                .to_string()
        });

    let mut out = Vec::new();
    for msg in messages {
        let Some(m) = msg.as_object() else { continue };
        if m.get("type").and_then(|v| v.as_str()) != Some("gemini") {
            continue;
        }
        let Some(tokens) = m.get("tokens").and_then(|v| v.as_object()) else {
            continue;
        };
        let Some(ts) = m.get("timestamp").and_then(parse_timestamp_value) else {
            continue;
        };
        if ts < cutoff {
            continue;
        }
        let (input, output, cache_read) = gemini_token_counts(tokens);
        if input + output + cache_read == 0 {
            continue;
        }
        let suffix = m
            .get("id")
            .and_then(|v| v.as_str())
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(ToString::to_string)
            .unwrap_or_else(|| {
                sha256_hex(
                    format!("{}|{input}|{output}|{cache_read}", ts.timestamp_millis()).as_bytes(),
                )
            });
        let model = m
            .get("model")
            .and_then(|v| v.as_str())
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .unwrap_or("unknown")
            .to_string();

        out.push((
            format!("gemini:{session}:{suffix}"),
            RawUsageEvent {
                timestamp: ts,
                product_id: "gemini",
                model,
                input,
                output,
                cache_write: 0,
                cache_write_1h: 0,
                cache_read,
                fast: false,
                authoritative_cost_usd: None,
            },
        ));
    }
    out
}

fn parse_gemini_jsonl(path: &Path, cutoff: DateTime<Utc>) -> Vec<(String, RawUsageEvent)> {
    #[derive(Default)]
    struct GeminiEntry {
        explicit_id: Option<String>,
        timestamp: Option<DateTime<Utc>>,
        model: Option<String>,
        tokens: Option<(u64, u64, u64)>,
        is_gemini: bool,
    }

    let mut session = path
        .file_stem()
        .and_then(|s| s.to_str())
        .unwrap_or("unknown")
        .to_string();
    let mut order: Vec<String> = Vec::new();
    let mut entries: HashMap<String, GeminiEntry> = HashMap::new();
    let mut anon_index: usize = 0;

    let _ = for_each_line(path, |raw_line| {
        if raw_line.len() > MAX_JSON_LINE_BYTES {
            return;
        }
        let Ok(val) = serde_json::from_str::<serde_json::Value>(raw_line) else {
            return;
        };
        let Some(d) = val.as_object() else { return };
        if let Some(sid) = d
            .get("sessionId")
            .and_then(|v| v.as_str())
            .map(str::trim)
            .filter(|s| !s.is_empty())
        {
            session = sid.to_string();
        }
        let rec_type = d.get("type").and_then(|v| v.as_str()).unwrap_or("");
        if rec_type == "session_metadata" {
            return;
        }
        if rec_type != "gemini" && rec_type != "message_update" {
            return;
        }

        let nested = d
            .get("update")
            .and_then(|v| v.as_object())
            .or_else(|| d.get("message").and_then(|v| v.as_object()))
            .or_else(|| d.get("data").and_then(|v| v.as_object()));

        let clean_id = d
            .get("id")
            .and_then(|v| v.as_str())
            .or_else(|| d.get("messageId").and_then(|v| v.as_str()))
            .or_else(|| nested.and_then(|n| n.get("id").and_then(|v| v.as_str())))
            .map(str::trim)
            .filter(|s| !s.is_empty());

        let key = if let Some(cid) = clean_id {
            format!("id:{cid}")
        } else {
            if rec_type != "gemini" {
                return;
            }
            anon_index += 1;
            format!("anon:{anon_index}")
        };

        if !entries.contains_key(&key) {
            order.push(key.clone());
            entries.insert(
                key.clone(),
                GeminiEntry {
                    explicit_id: clean_id.map(ToString::to_string),
                    ..Default::default()
                },
            );
        }
        let entry = entries.get_mut(&key).expect("just inserted");
        if rec_type == "gemini" {
            entry.is_gemini = true;
        }
        let ts = d
            .get("timestamp")
            .or_else(|| nested.and_then(|n| n.get("timestamp")))
            .and_then(parse_timestamp_value);
        if let Some(date) = ts {
            if entry.timestamp.is_none() || rec_type == "gemini" {
                entry.timestamp = Some(date);
            }
        }
        if let Some(model) = d
            .get("model")
            .and_then(|v| v.as_str())
            .or_else(|| nested.and_then(|n| n.get("model").and_then(|v| v.as_str())))
            .map(str::trim)
            .filter(|s| !s.is_empty())
        {
            entry.model = Some(model.to_string());
        }
        if let Some(t) = d
            .get("tokens")
            .and_then(|v| v.as_object())
            .or_else(|| nested.and_then(|n| n.get("tokens").and_then(|v| v.as_object())))
        {
            entry.tokens = Some(gemini_token_counts(t));
            entry.is_gemini = true;
        }
    });

    let mut out = Vec::new();
    for key in order {
        let Some(entry) = entries.remove(&key) else {
            continue;
        };
        if !entry.is_gemini {
            continue;
        }
        let Some((input, output, cache_read)) = entry.tokens else {
            continue;
        };
        if input + output + cache_read == 0 {
            continue;
        }
        let Some(ts) = entry.timestamp else { continue };
        if ts < cutoff {
            continue;
        }
        let suffix = entry.explicit_id.unwrap_or_else(|| {
            sha256_hex(
                format!(
                    "{}|{input}|{output}|{cache_read}|{key}",
                    ts.timestamp_millis()
                )
                .as_bytes(),
            )
        });
        out.push((
            format!("gemini:{session}:{suffix}"),
            RawUsageEvent {
                timestamp: ts,
                product_id: "gemini",
                model: entry.model.unwrap_or_else(|| "unknown".to_string()),
                input,
                output,
                cache_write: 0,
                cache_write_1h: 0,
                cache_read,
                fast: false,
                authoritative_cost_usd: None,
            },
        ));
    }
    out
}

// ============================================================================
// Helpers
// ============================================================================

fn for_each_line<F>(path: &Path, mut f: F) -> std::io::Result<()>
where
    F: FnMut(&str),
{
    let file = File::open(path)?;
    let mut reader = BufReader::new(file);
    let mut buf = String::new();
    loop {
        buf.clear();
        let n = reader.read_line(&mut buf)?;
        if n == 0 {
            break;
        }
        let line = buf.trim_end_matches(['\r', '\n']);
        if !line.is_empty() {
            f(line);
        }
    }
    Ok(())
}

fn sanitize_tokens(v: Option<f64>) -> u64 {
    match v {
        Some(n) if n.is_finite() && n > 0.0 => (n.trunc() as u64).min(MAX_TOKENS_PER_EVENT),
        _ => 0,
    }
}

fn sanitize_cost(v: Option<f64>) -> Option<f64> {
    match v {
        Some(n) if n.is_finite() && n >= 0.0 => Some(n.min(MAX_COST_PER_EVENT)),
        _ => None,
    }
}

fn json_token(obj: &serde_json::Map<String, serde_json::Value>, key: &str) -> u64 {
    let Some(val) = obj.get(key) else {
        return 0;
    };
    if let Some(u) = val.as_u64() {
        return u.min(MAX_TOKENS_PER_EVENT);
    }
    if let Some(i) = val.as_i64() {
        return if i > 0 {
            (i as u64).min(MAX_TOKENS_PER_EVENT)
        } else {
            0
        };
    }
    sanitize_tokens(val.as_f64())
}

fn parse_timestamp_value(v: &serde_json::Value) -> Option<DateTime<Utc>> {
    if let Some(s) = v.as_str() {
        return parse_iso8601(s);
    }
    if let Some(num) = v.as_f64() {
        if !num.is_finite() || num <= 0.0 {
            return None;
        }
        // Heuristic: > 1e11 is epoch milliseconds, otherwise epoch seconds.
        let (secs, nanos) = if num > 100_000_000_000.0 {
            let secs = (num / 1000.0).floor() as i64;
            let rem_ms = num - (secs as f64) * 1000.0;
            (secs, (rem_ms * 1_000_000.0).round() as u32)
        } else {
            let secs = num.floor() as i64;
            let rem = num - (secs as f64);
            (secs, (rem * 1_000_000_000.0).round() as u32)
        };
        return Utc.timestamp_opt(secs, nanos.min(999_999_999)).single();
    }
    None
}

fn parse_iso8601(raw: &str) -> Option<DateTime<Utc>> {
    let s = raw.trim();
    if let Ok(dt) = DateTime::parse_from_rfc3339(s) {
        return Some(dt.with_timezone(&Utc));
    }
    // Support space separator (`YYYY-MM-DD HH:MM:SSZ` or `+08:00`)
    if s.len() >= 20 && s.as_bytes()[10] == b' ' {
        let mut owned = s.to_string();
        owned.replace_range(10..11, "T");
        if let Ok(dt) = DateTime::parse_from_rfc3339(&owned) {
            return Some(dt.with_timezone(&Utc));
        }
    }
    None
}

fn sha256_hex(bytes: &[u8]) -> String {
    let mut hasher = Sha256::new();
    hasher.update(bytes);
    hex::encode(hasher.finalize())
}

// ============================================================================
// 5. Kimi Code Scanner (`<home>/.kimi-code/sessions/**/wire.jsonl` & `.kimi/sessions/**/wire.jsonl`)
// ============================================================================

fn scan_kimi(roots: &[PathBuf], cutoff: DateTime<Utc>) -> Vec<RawUsageEvent> {
    let mut events = Vec::new();
    let mut seen_keys: HashSet<String> = HashSet::new();

    for root in roots {
        if !root.is_dir() {
            continue;
        }
        for entry in WalkDir::new(root).follow_links(false).into_iter().flatten() {
            let path = entry.path();
            if !path.is_file() {
                continue;
            }
            let is_wire = path
                .file_name()
                .and_then(|n| n.to_str())
                .map(|n| n.eq_ignore_ascii_case("wire.jsonl"))
                .unwrap_or(false);
            if !is_wire {
                continue;
            }
            if let Ok(meta) = fs::metadata(path) {
                if let Ok(mtime) = meta.modified() {
                    if DateTime::<Utc>::from(mtime) < cutoff {
                        continue;
                    }
                }
            }
            parse_kimi_file(path, cutoff, &mut seen_keys, &mut events);
        }
    }

    events
}

fn parse_kimi_file(
    path: &Path,
    cutoff: DateTime<Utc>,
    seen_keys: &mut HashSet<String>,
    out: &mut Vec<RawUsageEvent>,
) {
    let Ok(file) = File::open(path) else {
        return;
    };
    let reader = BufReader::with_capacity(64 * 1024, file);

    // Extract session directory: parent before `agents/` if present, else immediate parent dir.
    let components: Vec<String> = path
        .components()
        .map(|c| c.as_os_str().to_string_lossy().into_owned())
        .collect();
    let session = components
        .iter()
        .position(|c| c == "agents")
        .and_then(|idx| idx.checked_sub(1).and_then(|p| components.get(p)))
        .cloned()
        .or_else(|| {
            path.parent()
                .and_then(|p| p.file_name())
                .map(|n| n.to_string_lossy().into_owned())
        })
        .unwrap_or_else(|| "kimi".to_string());

    for line_res in reader.lines() {
        let Ok(line) = line_res else {
            continue;
        };
        if line.len() > 1_048_576 {
            continue;
        }
        if !line.contains("\"usage.record\"") && !line.contains("\"StatusUpdate\"") {
            continue;
        }
        let Ok(val) = serde_json::from_str::<serde_json::Value>(&line) else {
            continue;
        };
        let Some(root_obj) = val.as_object() else {
            continue;
        };
        let msg = root_obj
            .get("message")
            .and_then(|v| v.as_object())
            .unwrap_or(root_obj);
        let msg_type = msg.get("type").and_then(|v| v.as_str()).unwrap_or("");
        let modern = msg_type == "usage.record";
        if modern {
            if msg.get("usageScope").and_then(|v| v.as_str()) != Some("turn") {
                continue;
            }
        } else if msg_type != "StatusUpdate" {
            continue;
        }

        let payload = msg.get("payload").and_then(|v| v.as_object());
        let usage = if modern {
            msg.get("usage").and_then(|v| v.as_object())
        } else {
            payload
                .and_then(|p| p.get("token_usage"))
                .and_then(|v| v.as_object())
        };
        let Some(usage) = usage else {
            continue;
        };

        let ts_val = if modern {
            msg.get("time").or_else(|| root_obj.get("timestamp"))
        } else {
            root_obj.get("timestamp").or_else(|| msg.get("time"))
        };
        let Some(timestamp) = ts_val.and_then(parse_timestamp_value) else {
            continue;
        };
        if timestamp < cutoff {
            continue;
        }

        let model = if modern {
            msg.get("model").and_then(|v| v.as_str())
        } else {
            payload
                .and_then(|p| p.get("model"))
                .and_then(|v| v.as_str())
        }
        .unwrap_or("unknown")
        .to_string();

        let input = json_token(usage, if modern { "inputOther" } else { "input_other" });
        let output = json_token(usage, "output");
        let cache_read = json_token(
            usage,
            if modern {
                "inputCacheRead"
            } else {
                "input_cache_read"
            },
        );
        let cache_write = json_token(
            usage,
            if modern {
                "inputCacheCreation"
            } else {
                "input_cache_creation"
            },
        );
        if input + output + cache_read + cache_write == 0 {
            continue;
        }

        let message_id = payload
            .and_then(|p| p.get("message_id"))
            .and_then(|v| v.as_str())
            .unwrap_or("");
        let dedupe_raw = format!(
            "{}|{}|{}|{}|{}|{}|{}|{}",
            session,
            message_id,
            timestamp.timestamp_millis(),
            model,
            input,
            output,
            cache_write,
            cache_read
        );
        let dedupe_key = sha256_hex(dedupe_raw.as_bytes());
        if !seen_keys.insert(dedupe_key) {
            continue;
        }

        out.push(RawUsageEvent {
            timestamp,
            product_id: "kimi",
            model,
            input,
            output,
            cache_write,
            cache_write_1h: 0,
            cache_read,
            fast: false,
            authoritative_cost_usd: None,
        });
    }
}

#[cfg(test)]
mod ranking_digest_tests {
    use super::*;

    fn event(timestamp: &str, counts: [u64; 4]) -> PricedUsageEvent {
        PricedUsageEvent {
            timestamp: DateTime::parse_from_rfc3339(timestamp)
                .unwrap()
                .with_timezone(&Utc),
            product_id: "codex",
            model: "unknown".to_string(),
            input: counts[0],
            output: counts[1],
            cache_write: counts[2],
            cache_read: counts[3],
            cost_usd: 0.0,
            priced: false,
        }
    }

    #[test]
    fn ranking_digest_matches_shared_cross_platform_fixture() {
        let now = Utc.with_ymd_and_hms(2026, 12, 25, 4, 0, 0).unwrap();
        let events = [
            event("2026-12-25T02:00:01.999Z", [11, 22, 33, 44]),
            event("2026-12-25T02:00:00.001Z", [120, 40, 10, 30]),
        ];
        let snapshot = aggregate_events(&events, now);
        assert_eq!(
            snapshot.ranking_aggregate.usage_digest.as_deref(),
            Some("e970eefec5ef02ebf4408b823cceba1bd2b8b866e60d6dbd952521edd87c4408")
        );
        assert_eq!(
            snapshot.ranking_aggregate.sampled_at_ms,
            now.timestamp_millis()
        );
        assert_eq!(
            snapshot.ranking_backfill_aggregates,
            [snapshot.ranking_aggregate.clone()]
        );
    }

    #[test]
    fn ranking_digest_uses_shanghai_days_ascii_order_and_repeated_rows() {
        let now = Utc.with_ymd_and_hms(2026, 12, 25, 4, 0, 0).unwrap();
        let events = [
            event("2026-12-24T16:00:00.001Z", [2, 1, 0, 9]),
            event("2026-12-24T16:00:00.001Z", [10, 2, 3, 4]),
            event("2026-12-24T16:00:00.001400Z", [10, 2, 3, 4]),
            event("2026-12-24T15:59:59.999Z", [99, 0, 0, 0]),
        ];
        let snapshot = aggregate_events(&events, now);
        let canonical = concat!(
            "1798128000001:codex:10:2:3:4\n",
            "1798128000001:codex:10:2:3:4\n",
            "1798128000001:codex:2:1:0:9\n",
        );
        let digest = snapshot.ranking_aggregate.usage_digest.as_deref().unwrap();
        assert_eq!(digest, sha256_hex(canonical.as_bytes()));
        assert_eq!(digest.len(), 64);
        assert!(digest
            .bytes()
            .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b)));
        assert_eq!(
            snapshot.ranking_backfill_aggregates[0].local_day,
            "2026-12-24"
        );
        assert_eq!(
            snapshot.ranking_backfill_aggregates[0]
                .usage_digest
                .as_deref(),
            Some(sha256_hex(b"1798127999999:codex:99:0:0:0\n").as_str())
        );
        assert!(snapshot
            .ranking_backfill_aggregates
            .iter()
            .all(|aggregate| { aggregate.sampled_at_ms == now.timestamp_millis() }));

        let mut changed_metadata = events.to_vec();
        changed_metadata.reverse();
        for event in &mut changed_metadata {
            event.model = "a-priced-model".to_string();
            event.priced = true;
            event.cost_usd = 0.01;
        }
        assert_eq!(
            aggregate_events(&changed_metadata, now)
                .ranking_aggregate
                .usage_digest
                .as_deref(),
            Some(digest)
        );
        assert_ne!(
            aggregate_events(&events[..2], now)
                .ranking_aggregate
                .usage_digest
                .as_deref(),
            Some(digest)
        );
    }

    #[test]
    fn ranking_digest_distinguishes_products_and_rounded_milliseconds() {
        let now = Utc.with_ymd_and_hms(2026, 12, 25, 4, 0, 0).unwrap();
        let digest = |usage: PricedUsageEvent| {
            aggregate_events(&[usage], now)
                .ranking_aggregate
                .usage_digest
                .unwrap()
        };
        let original = event("2026-12-25T02:00:00.001Z", [120, 40, 10, 30]);
        let original_digest = digest(original.clone());
        let mut other_product = original.clone();
        other_product.product_id = "gemini";
        assert_ne!(original_digest, digest(other_product));
        assert_eq!(
            original_digest,
            digest(event("2026-12-25T02:00:00.001499999Z", [120, 40, 10, 30]))
        );
        let next_millisecond = digest(event("2026-12-25T02:00:00.002Z", [120, 40, 10, 30]));
        assert_ne!(original_digest, next_millisecond);
        assert_eq!(
            next_millisecond,
            digest(event("2026-12-25T02:00:00.001500Z", [120, 40, 10, 30]))
        );
    }

    #[test]
    fn ranking_digest_is_omitted_for_cost_only_days_and_internal_metadata_stays_private() {
        let now = Utc.with_ymd_and_hms(2026, 12, 25, 4, 0, 0).unwrap();
        let mut cost_only = event("2026-12-24T02:00:00Z", [0; 4]);
        cost_only.cost_usd = 1.0;
        let snapshot = aggregate_events(&[cost_only], now);
        assert!(snapshot
            .ranking_backfill_aggregates
            .iter()
            .all(|aggregate| aggregate.usage_digest.is_none()));
        assert_eq!(
            snapshot.ranking_backfill_aggregates[0].estimated_cost_micro_usd,
            1_000_000
        );
        let json = serde_json::to_string(&snapshot).unwrap();
        for private_field in [
            "device_id",
            "deviceId",
            "sampled_at_ms",
            "sampledAtMs",
            "usage_digest",
            "usageDigest",
        ] {
            assert!(!json.contains(private_field));
        }
    }
}
