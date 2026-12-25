//! Model name normalization and official API-equivalent pricing table.
//!
//! Strictly mirrors `Sources/TokenMini/AIUsage/PricingTable.swift` (snapshot `2026-12-25`).
//! Unknown models and unknown suffixes MUST return `None` — never fuzzy-prefix fallback.

use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::sync::OnceLock;

/// Pricing snapshot version uploaded with daily leaderboard aggregates.
pub const PRICING_SNAPSHOT_VERSION: &str = "2026-12-25";

/// Tier threshold for per-token above-200K pricing (Claude Sonnet 4/4.5, Gemini Pro).
pub const ABOVE_200K_THRESHOLD: u64 = 200_000;

/// Pricing rates for a single normalized model, in USD per 1,000,000 tokens.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ModelPricing {
    pub input_per_mtok: f64,
    pub output_per_mtok: f64,
    /// 5-minute TTL cache write price (or standard cache write price).
    pub cache_write_per_mtok: f64,
    pub cache_read_per_mtok: f64,
    /// Optional 1-hour TTL cache write price (Anthropic 2x input; Kimi 2x input).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cache_write_1h_per_mtok: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub above_200k_input_per_mtok: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub above_200k_output_per_mtok: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub above_200k_cache_read_per_mtok: Option<f64>,
    /// Prompt token threshold above which the entire request uses multipliers (e.g., 272,000 for GPT-5.6/6.x).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub full_request_threshold: Option<u64>,
    pub full_request_input_multiplier: f64,
    pub full_request_output_multiplier: f64,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub prompt_tiers: Vec<PromptTier>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PromptTier {
    above: u64,
    input: f64,
    output: f64,
    read: f64,
}

// 与 Mac 共用固定换算基准。缓存写入已从普通输入中扣除，按未命中价计一次。
const CNY_PER_USD: f64 = 7.2;

fn yuan(input: f64, output: f64, read: f64) -> ModelPricing {
    ModelPricing::standard(
        input / CNY_PER_USD,
        output / CNY_PER_USD,
        input / CNY_PER_USD,
        read / CNY_PER_USD,
    )
}

fn tier(above_k: u64, input: f64, output: f64, read: f64) -> PromptTier {
    PromptTier {
        above: above_k * 1024,
        input: input / CNY_PER_USD,
        output: output / CNY_PER_USD,
        read: read / CNY_PER_USD,
    }
}

/// Four-component cost breakdown in USD.
#[derive(Debug, Clone, Copy, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct CostBreakdown {
    pub input: f64,
    pub output: f64,
    pub cache_write: f64,
    pub cache_read: f64,
}

impl CostBreakdown {
    pub fn total(&self) -> f64 {
        self.input + self.output + self.cache_write + self.cache_read
    }
}

impl ModelPricing {
    const fn standard(input: f64, output: f64, cache_write: f64, cache_read: f64) -> Self {
        Self {
            input_per_mtok: input,
            output_per_mtok: output,
            cache_write_per_mtok: cache_write,
            cache_read_per_mtok: cache_read,
            cache_write_1h_per_mtok: None,
            above_200k_input_per_mtok: None,
            above_200k_output_per_mtok: None,
            above_200k_cache_read_per_mtok: None,
            full_request_threshold: None,
            full_request_input_multiplier: 1.0,
            full_request_output_multiplier: 1.0,
            prompt_tiers: Vec::new(),
        }
    }

    const fn with_cache_1h(mut self, rate: f64) -> Self {
        self.cache_write_1h_per_mtok = Some(rate);
        self
    }

    const fn with_above_200k(
        mut self,
        input: f64,
        output: f64,
        cache_read: Option<f64>,
    ) -> Self {
        self.above_200k_input_per_mtok = Some(input);
        self.above_200k_output_per_mtok = Some(output);
        self.above_200k_cache_read_per_mtok = cache_read;
        self
    }

    const fn with_full_request_tier(
        mut self,
        threshold: u64,
        input_mult: f64,
        output_mult: f64,
    ) -> Self {
        self.full_request_threshold = Some(threshold);
        self.full_request_input_multiplier = input_mult;
        self.full_request_output_multiplier = output_mult;
        self
    }

    /// Compute the four-component USD cost breakdown (without fast-mode scaling).
    pub fn breakdown(
        &self,
        input: u64,
        output: u64,
        cache_write: u64,
        cache_write_1h: u64,
        cache_read: u64,
    ) -> CostBreakdown {
        fn tiered(n: u64, base: f64, above: Option<f64>) -> f64 {
            if n == 0 {
                return 0.0;
            }
            match above {
                Some(hi) if n > ABOVE_200K_THRESHOLD => {
                    (ABOVE_200K_THRESHOLD as f64) * base
                        + ((n - ABOVE_200K_THRESHOLD) as f64) * hi
                }
                _ => (n as f64) * base,
            }
        }

        // `cache_write` is total cache creation (5m + 1h). Clamp `cache_write_1h` to `cache_write`.
        let write_1h = cache_write_1h.min(cache_write);
        let write_5m = cache_write - write_1h;

        let prompt_tokens = (input as f64) + (cache_write as f64) + (cache_read as f64);
        if let Some(tier) = self.prompt_tiers.iter().rev().find(|t| prompt_tokens > t.above as f64) {
            return CostBreakdown {
                input: input as f64 * tier.input / 1e6,
                output: output as f64 * tier.output / 1e6,
                cache_write: cache_write as f64 * tier.input / 1e6,
                cache_read: cache_read as f64 * tier.read / 1e6,
            };
        }
        let is_full_request_tier = self
            .full_request_threshold
            .map(|t| prompt_tokens > t as f64)
            .unwrap_or(false);

        let input_mult = if is_full_request_tier {
            self.full_request_input_multiplier
        } else {
            1.0
        };
        let output_mult = if is_full_request_tier {
            self.full_request_output_multiplier
        } else {
            1.0
        };

        let write_1h_rate = self
            .cache_write_1h_per_mtok
            .unwrap_or(self.cache_write_per_mtok);

        CostBreakdown {
            input: tiered(input, self.input_per_mtok, self.above_200k_input_per_mtok)
                * input_mult
                / 1_000_000.0,
            output: tiered(output, self.output_per_mtok, self.above_200k_output_per_mtok)
                * output_mult
                / 1_000_000.0,
            cache_write: ((write_5m as f64) * self.cache_write_per_mtok
                + (write_1h as f64) * write_1h_rate)
                * input_mult
                / 1_000_000.0,
            cache_read: tiered(
                cache_read,
                self.cache_read_per_mtok,
                self.above_200k_cache_read_per_mtok,
            ) * input_mult
                / 1_000_000.0,
        }
    }
}

/// Normalize a raw model identifier from local logs to its canonical pricing table key.
///
/// Mirrors `PricingTable.normalize(_:)` in Swift:
/// 1. Trim + lowercase.
/// 2. Strip provider path prefixes (`anthropic/`, `openai/`, `vertex_ai/`, etc.) taking the last `/` segment.
/// 3. Strip Bedrock/Anthropic region prefixes (`us.anthropic.`, `eu.anthropic.`, ..., `anthropic.`).
/// 4. Strip trailing `[1m]`.
/// 5. Strip date snapshots (`-YYYYMMDD...`, `@YYYYMMDD...`, `-YYYY-MM-DD...`, `@YYYY-MM-DD...`).
/// 6. Strip Bedrock version suffixes (`-v2`, `-v2:0`).
/// 7. Strip `-latest` / `-preview`.
/// 8. Apply explicit alias map (never generic suffix stripping).
pub fn normalize_model(raw: &str) -> String {
    let mut m = raw.trim().to_lowercase();
    if m.is_empty() {
        return m;
    }

    if m.starts_with("openrouter/bytedance-seed/") {
        m = m["openrouter/".len()..].to_string();
    }
    if (m.starts_with("bytedance-seed/") || m.starts_with("bytedance/"))
        && pricing_table().contains_key(m.as_str())
    {
        return m;
    }
    if let Some((_, tail)) = m.rsplit_once('/') {
        // 这些渠道的 HY 和 Seed 有独立单价，不能按原厂估算。
        if (m.starts_with("deepinfra/") || m.starts_with("novita/"))
            && (tail == "hy3" || tail.starts_with("seed-2."))
        {
            return m;
        }
        m = tail.to_string();
    }

    for prefix in [
        "us.anthropic.",
        "eu.anthropic.",
        "au.anthropic.",
        "jp.anthropic.",
        "apac.anthropic.",
        "global.anthropic.",
    ] {
        if let Some(rest) = m.strip_prefix(prefix) {
            m = rest.to_string();
            break;
        }
    }
    if let Some(rest) = m.strip_prefix("anthropic.") {
        m = rest.to_string();
    }

    if let Some(rest) = m.strip_suffix("[1m]") {
        m = rest.to_string();
    }

    if let Some(idx) = find_date_snapshot_start(&m) {
        m.truncate(idx);
    }

    if let Some(idx) = find_version_suffix_start(&m) {
        m.truncate(idx);
    }

    if m == "hunyuan-role-latest" {
        return "hy-role".to_string();
    }
    if let Some(rest) = m.strip_suffix("-latest") {
        m = rest.to_string();
    } else if let Some(rest) = m.strip_suffix("-preview") {
        m = rest.to_string();
    }

    if let Some(canonical) = aliases().get(m.as_str()) {
        (*canonical).to_string()
    } else {
        m
    }
}

fn find_date_snapshot_start(s: &str) -> Option<usize> {
    let b = s.as_bytes();
    for i in 0..b.len() {
        if b[i] != b'-' && b[i] != b'@' {
            continue;
        }
        let rest = &b[i + 1..];
        // Match `20\d{6}`
        if rest.len() >= 8
            && rest[0] == b'2'
            && rest[1] == b'0'
            && rest[2..8].iter().all(|c| c.is_ascii_digit())
        {
            return Some(i);
        }
        // Match `20\d{2}-\d{2}-\d{2}`
        if rest.len() >= 10
            && rest[0] == b'2'
            && rest[1] == b'0'
            && rest[2].is_ascii_digit()
            && rest[3].is_ascii_digit()
            && rest[4] == b'-'
            && rest[5].is_ascii_digit()
            && rest[6].is_ascii_digit()
            && rest[7] == b'-'
            && rest[8].is_ascii_digit()
            && rest[9].is_ascii_digit()
        {
            return Some(i);
        }
    }
    None
}

fn find_version_suffix_start(s: &str) -> Option<usize> {
    let idx = s.rfind("-v")?;
    let tail = &s.as_bytes()[idx + 2..];
    if tail.is_empty() {
        return None;
    }
    let mut pos = 0;
    while pos < tail.len() && tail[pos].is_ascii_digit() {
        pos += 1;
    }
    if pos == 0 {
        return None;
    }
    if pos == tail.len() {
        return Some(idx);
    }
    if tail[pos] == b':' {
        pos += 1;
        let colon_digits_start = pos;
        while pos < tail.len() && tail[pos].is_ascii_digit() {
            pos += 1;
        }
        if pos > colon_digits_start && pos == tail.len() {
            return Some(idx);
        }
    }
    None
}

/// Fast-mode (`usage.speed == "fast"` or Codex `service_tier` `"fast"`/`"priority"`) multiplier.
pub fn fast_multiplier(model: &str) -> f64 {
    match normalize_model(model).as_str() {
        "gpt-6.3-astra"
        | "gpt-6.2-astra"
        | "gpt-6.2-sol"
        | "gpt-6-astra"
        | "gpt-6.1-sol"
        | "gpt-6.1-terra"
        | "gpt-6-sol"
        | "gpt-6-luna"
        | "gpt-5.6-sol"
        | "gpt-5.6-terra"
        | "gpt-5.6-luna"
        | "claude-fable-5-2"
        | "claude-opus-5-6"
        | "claude-opus-5-5"
        | "claude-opus-5"
        | "claude-opus-4-8" => 2.0,
        "claude-opus-4-7" => 6.0,
        _ => 1.0,
    }
}

/// Lookup exact model pricing after normalization. Returns `None` for any unknown model or variant.
pub fn lookup_pricing(model: &str) -> Option<ModelPricing> {
    let normalized = normalize_model(model);
    if normalized.is_empty() {
        return None;
    }
    pricing_table().get(normalized.as_str()).cloned()
}

/// Estimate total cost in USD for a single request.
///
/// Returns `None` if the model is not in the pricing table.
pub fn estimate_cost_usd(
    model: &str,
    input: u64,
    output: u64,
    cache_write: u64,
    cache_write_1h: u64,
    cache_read: u64,
    fast: bool,
) -> Option<f64> {
    let pricing = lookup_pricing(model)?;
    let breakdown = pricing.breakdown(input, output, cache_write, cache_write_1h, cache_read);
    let mult = if fast { fast_multiplier(model) } else { 1.0 };
    Some(breakdown.total() * mult)
}

fn aliases() -> &'static HashMap<&'static str, &'static str> {
    static ALIASES: OnceLock<HashMap<&'static str, &'static str>> = OnceLock::new();
    ALIASES.get_or_init(|| {
        let mut m = HashMap::new();
        // Dotted Claude & provider shorthand aliases
        m.insert("claude-opus-5.6", "claude-opus-5-6");
        m.insert("claude-sonnet-5.6", "claude-sonnet-5-6");
        m.insert("claude-fable-5.2", "claude-fable-5-2");
        m.insert("claude-fable-5.1", "claude-fable-5-1");
        m.insert("claude-mythos-5.1", "claude-mythos-5-1");
        m.insert("k3", "kimi-k3");
        m.insert("k3.1-pro", "kimi-k3.1-pro");
        m.insert("k3.1-pro-highspeed", "kimi-k3.1-pro-highspeed");
        // 方舟六位版本号逐个登记，避免未知版本误套价。
        for alias in [
            "k3.2-flash",
            "k3.2",
            "kimi-k3.2",
            "kimi k3.2",
            "kimi k3.2 flash",
            "k3.2 flash",
            "kimi-k3-2-flash",
        ] {
            m.insert(alias, "kimi-k3.2-flash");
        }
        for alias in [
            "hy-3",
            "hy3-202608",
            "hunyuan-hy3",
            "hunyuan-3.0",
            "混元hy3",
            "混元 hy3",
        ] {
            m.insert(alias, "hy3");
        }
        for alias in [
            "hy-4",
            "hunyuan-hy4",
            "hunyuan-4.0",
            "混元hy4",
            "混元 hy4",
        ] {
            m.insert(alias, "hy4");
        }
        for alias in [
            "hy4 flash",
            "hy4.1-flash",
            "hy4.1 flash",
            "hunyuan-hy4-flash",
            "hy-4-flash",
        ] {
            m.insert(alias, "hy4-flash");
        }
        m.insert("hy-mt2-plus", "hy-mt3-plus");
        m.insert("hy-mt2-pro", "hy-mt3-pro");
        m.insert("hy-mt2-lite", "hy-mt3-lite");
        for alias in [
            "hunyuan t1",
            "混元t1",
            "混元 t1",
        ] {
            m.insert(alias, "hunyuan-t1");
        }
        for alias in [
            "hunyuan turbo s",
            "hunyuan-turbo-s",
            "混元turbo s",
        ] {
            m.insert(alias, "hunyuan-turbos");
        }
        for alias in [
            "seed-2.2-turbo",
            "doubao-seed-2-2-turbo",
            "seed-2-2-turbo",
            "seed 2.2 turbo",
            "doubao-seed-2-2-turbo-261215",
        ] {
            m.insert(alias, "doubao-seed-2.2-turbo");
        }
        for alias in [
            "seed-2.1-pro",
            "doubao-seed-2-1-pro",
            "seed-2-1-pro",
            "seed 2.1 pro",
            "doubao-seed-2-1-pro-260628",
            "doubao-seed-2-1-pro-260915",
        ] {
            m.insert(alias, "doubao-seed-2.1-pro");
        }
        for alias in [
            "seed-2.1-lite",
            "doubao-seed-2-1-lite",
            "seed-2-1-lite",
            "seed 2.1 lite",
            "doubao-seed-2-1-lite-260915",
        ] {
            m.insert(alias, "doubao-seed-2.1-lite");
        }
        for alias in [
            "seed-2.1-turbo",
            "doubao-seed-2-1-turbo",
            "seed-2-1-turbo",
            "seed 2.1 turbo",
            "doubao-seed-2-1-turbo-260628",
        ] {
            m.insert(alias, "doubao-seed-2.1-turbo");
        }
        for alias in [
            "seed-2.0-pro",
            "doubao-seed-2-0-pro",
            "seed-2-0-pro",
            "seed 2.0 pro",
            "doubao-seed-2-0-pro-260215",
        ] {
            m.insert(alias, "doubao-seed-2.0-pro");
        }
        for alias in [
            "seed-2.0-code",
            "doubao-seed-2-0-code",
            "seed-2-0-code",
            "seed 2.0 code",
            "doubao-seed-2-0-code-preview-260215",
        ] {
            m.insert(alias, "doubao-seed-2.0-code");
        }
        for alias in [
            "seed-2.0-lite",
            "doubao-seed-2-0-lite",
            "seed-2-0-lite",
            "seed 2.0 lite",
            "doubao-seed-2-0-lite-260215",
            "doubao-seed-2-0-lite-260428",
        ] {
            m.insert(alias, "doubao-seed-2.0-lite");
        }
        for alias in [
            "seed-2.0-mini",
            "doubao-seed-2-0-mini",
            "seed-2-0-mini",
            "seed 2.0 mini",
            "doubao-seed-2-0-mini-260215",
            "doubao-seed-2-0-mini-260428",
        ] {
            m.insert(alias, "doubao-seed-2.0-mini");
        }
        for alias in [
            "seed-character",
            "doubao-seed-character-251128",
            "doubao-seed-character-260628",
        ] {
            m.insert(alias, "doubao-seed-character");
        }
        for alias in [
            "seed-translation",
            "doubao-seed-translation-250915",
        ] {
            m.insert(alias, "doubao-seed-translation");
        }
        m.insert("seed-evolving", "doubao-seed-evolving");
        m.insert("deepseek-v4-flash 正式版", "deepseek-v4-flash");
        m.insert("deepseek-v4-pro 正式版", "deepseek-v4-pro");
        m.insert("deepseek-v4.1-flash-1017", "deepseek-flash");
        m.insert("deepseek-v4.1-flash-1214", "deepseek-flash");
        m.insert("deepseek-v4-flash-vision-exp", "deepseek-flash");
        m.insert("deepseek-v4-pro-0813", "deepseek-v4-pro");

        // Explicit Antigravity / Gemini CLI thinking-effort & tier aliases (NEVER generic suffix stripping)
        for (base, canonical) in [
            ("gemini-4-neon", "gemini-4-neon"),
            ("gemini-4-hydrogen", "gemini-4-hydrogen"),
            ("gemini-4-hydrogen-tiered", "gemini-4-hydrogen"),
            ("gemini-4-carbon", "gemini-4-carbon"),
            ("gemini-4-argon", "gemini-4-argon"),
            ("claude-opus-5-5", "claude-opus-5-5"),
            ("claude-sonnet-5-5", "claude-sonnet-5-5"),
            ("claude-fable-5-2", "claude-fable-5-2"),
        ] {
            if base != canonical {
                m.insert(base, canonical);
            }
        }

        // Gemini 4 & Helium explicit effort aliases
        for (alias, target) in [
            ("gemini-helium-minimal", "gemini-helium"),
            ("gemini-helium-low", "gemini-helium"),
            ("gemini-helium-medium", "gemini-helium"),
            ("gemini-helium-high", "gemini-helium"),
            ("gemini-helium-extra", "gemini-helium"),
            ("gemini-helium-xhigh", "gemini-helium"),
            ("gemini-helium-tiered", "gemini-helium"),
            ("gemini-helium-tiered-minimal", "gemini-helium"),
            ("gemini-helium-tiered-low", "gemini-helium"),
            ("gemini-helium-tiered-medium", "gemini-helium"),
            ("gemini-helium-tiered-high", "gemini-helium"),
            ("gemini-helium-tiered-extra", "gemini-helium"),
            ("gemini-helium-tiered-xhigh", "gemini-helium"),
            ("gemini-4-helium-minimal", "gemini-4-helium"),
            ("gemini-4-helium-low", "gemini-4-helium"),
            ("gemini-4-helium-medium", "gemini-4-helium"),
            ("gemini-4-helium-high", "gemini-4-helium"),
            ("gemini-4-helium-extra", "gemini-4-helium"),
            ("gemini-4-helium-xhigh", "gemini-4-helium"),
            ("gemini-4-helium-tiered", "gemini-4-helium"),
            ("gemini-4-helium-tiered-minimal", "gemini-4-helium"),
            ("gemini-4-helium-tiered-low", "gemini-4-helium"),
            ("gemini-4-helium-tiered-medium", "gemini-4-helium"),
            ("gemini-4-helium-tiered-high", "gemini-4-helium"),
            ("gemini-4-helium-tiered-extra", "gemini-4-helium"),
            ("gemini-4-helium-tiered-xhigh", "gemini-4-helium"),
            ("gemini-4-neon-low", "gemini-4-neon"),
            ("gemini-4-neon-medium", "gemini-4-neon"),
            ("gemini-4-neon-high", "gemini-4-neon"),
            ("gemini-4-neon-extra", "gemini-4-neon"),
            ("gemini-4-neon-xhigh", "gemini-4-neon"),
            ("gemini-4-hydrogen-low", "gemini-4-hydrogen"),
            ("gemini-4-hydrogen-medium", "gemini-4-hydrogen"),
            ("gemini-4-hydrogen-high", "gemini-4-hydrogen"),
            ("gemini-4-hydrogen-extra", "gemini-4-hydrogen"),
            ("gemini-4-hydrogen-xhigh", "gemini-4-hydrogen"),
            ("gemini-4-hydrogen-tiered-low", "gemini-4-hydrogen"),
            ("gemini-4-hydrogen-tiered-medium", "gemini-4-hydrogen"),
            ("gemini-4-hydrogen-tiered-high", "gemini-4-hydrogen"),
            ("gemini-4-hydrogen-tiered-extra", "gemini-4-hydrogen"),
            ("gemini-4-hydrogen-tiered-xhigh", "gemini-4-hydrogen"),
            ("gemini-4-carbon-low", "gemini-4-carbon"),
            ("gemini-4-carbon-medium", "gemini-4-carbon"),
            ("gemini-4-carbon-high", "gemini-4-carbon"),
            ("gemini-4-carbon-extra", "gemini-4-carbon"),
            ("gemini-4-carbon-xhigh", "gemini-4-carbon"),
            ("gemini-4-argon-low", "gemini-4-argon"),
            ("gemini-4-argon-medium", "gemini-4-argon"),
            ("gemini-4-argon-high", "gemini-4-argon"),
            ("gemini-4-argon-extra", "gemini-4-argon"),
            ("gemini-4-argon-xhigh", "gemini-4-argon"),
            // Gemini 3.x explicit effort aliases
            ("gemini-3.8-flash-low", "gemini-3.8-flash"),
            ("gemini-3.8-flash-medium", "gemini-3.8-flash"),
            ("gemini-3.8-flash-high", "gemini-3.8-flash"),
            ("gemini-3.7-flash-low", "gemini-3.7-flash"),
            ("gemini-3.7-flash-medium", "gemini-3.7-flash"),
            ("gemini-3.7-flash-high", "gemini-3.7-flash"),
            ("gemini-3.6-flash-low", "gemini-3.6-flash"),
            ("gemini-3.6-flash-medium", "gemini-3.6-flash"),
            ("gemini-3.6-flash-high", "gemini-3.6-flash"),
            ("gemini-3.1-pro-low", "gemini-3.1-pro"),
            ("gemini-3.1-pro-medium", "gemini-3.1-pro"),
            ("gemini-3.1-pro-high", "gemini-3.1-pro"),
            ("gemini-3.1-pro-preview-low", "gemini-3.1-pro"),
            ("gemini-3.1-pro-preview-high", "gemini-3.1-pro"),
            // Antigravity-routed Claude explicit thinking-effort aliases
            ("claude-opus-5-6-low", "claude-opus-5-6"),
            ("claude-opus-5-6-medium", "claude-opus-5-6"),
            ("claude-opus-5-6-high", "claude-opus-5-6"),
            ("claude-opus-5-6-extra", "claude-opus-5-6"),
            ("claude-opus-5-6-xhigh", "claude-opus-5-6"),
            ("claude-sonnet-5-6-low", "claude-sonnet-5-6"),
            ("claude-sonnet-5-6-medium", "claude-sonnet-5-6"),
            ("claude-sonnet-5-6-high", "claude-sonnet-5-6"),
            ("claude-sonnet-5-6-extra", "claude-sonnet-5-6"),
            ("claude-sonnet-5-6-xhigh", "claude-sonnet-5-6"),
            ("claude-opus-5-5-low", "claude-opus-5-5"),
            ("claude-opus-5-5-medium", "claude-opus-5-5"),
            ("claude-opus-5-5-high", "claude-opus-5-5"),
            ("claude-opus-5-5-extra", "claude-opus-5-5"),
            ("claude-opus-5-5-xhigh", "claude-opus-5-5"),
            ("claude-sonnet-5-5-low", "claude-sonnet-5-5"),
            ("claude-sonnet-5-5-medium", "claude-sonnet-5-5"),
            ("claude-sonnet-5-5-high", "claude-sonnet-5-5"),
            ("claude-sonnet-5-5-extra", "claude-sonnet-5-5"),
            ("claude-sonnet-5-5-xhigh", "claude-sonnet-5-5"),
            ("claude-fable-5-2-low", "claude-fable-5-2"),
            ("claude-fable-5-2-medium", "claude-fable-5-2"),
            ("claude-fable-5-2-high", "claude-fable-5-2"),
            ("claude-fable-5-2-extra", "claude-fable-5-2"),
            ("claude-fable-5-2-xhigh", "claude-fable-5-2"),
        ] {
            m.insert(alias, target);
        }
        m
    })
}

fn pricing_table() -> &'static HashMap<&'static str, ModelPricing> {
    static TABLE: OnceLock<HashMap<&'static str, ModelPricing>> = OnceLock::new();
    TABLE.get_or_init(|| {
        let mut t = HashMap::new();

        // ---- OpenAI GPT-6.x / GPT-5.x / o-series ----
        t.insert(
            "gpt-6.3-astra",
            ModelPricing::standard(8.0, 40.0, 10.0, 0.4).with_full_request_tier(272_000, 2.0, 1.5),
        );
        t.insert(
            "gpt-6.2-astra",
            ModelPricing::standard(8.0, 40.0, 10.0, 0.4).with_full_request_tier(272_000, 2.0, 1.5),
        );
        t.insert(
            "gpt-6.2-sol",
            ModelPricing::standard(2.0, 10.0, 2.5, 0.1).with_full_request_tier(272_000, 2.0, 1.5),
        );
        t.insert(
            "gpt-6.1-sol",
            ModelPricing::standard(2.0, 10.0, 2.5, 0.1).with_full_request_tier(272_000, 2.0, 1.5),
        );
        t.insert(
            "gpt-6.1-terra",
            ModelPricing::standard(1.0, 5.0, 1.25, 0.05).with_full_request_tier(272_000, 2.0, 1.5),
        );
        t.insert(
            "gpt-6-astra",
            ModelPricing::standard(10.0, 50.0, 12.5, 1.0).with_full_request_tier(272_000, 2.0, 1.5),
        );
        t.insert(
            "gpt-6-sol",
            ModelPricing::standard(2.0, 10.0, 2.5, 0.2).with_full_request_tier(272_000, 2.0, 1.5),
        );
        t.insert(
            "gpt-6-luna",
            ModelPricing::standard(0.1, 0.5, 0.125, 0.01).with_full_request_tier(272_000, 2.0, 1.5),
        );
        t.insert(
            "gpt-5.6-sol",
            ModelPricing::standard(4.0, 20.0, 5.0, 0.4).with_full_request_tier(272_000, 2.0, 1.5),
        );
        t.insert(
            "gpt-5.6",
            ModelPricing::standard(4.0, 20.0, 5.0, 0.4).with_full_request_tier(272_000, 2.0, 1.5),
        );
        t.insert(
            "gpt-5.6-terra",
            ModelPricing::standard(2.0, 12.0, 2.5, 0.2).with_full_request_tier(272_000, 2.0, 1.5),
        );
        t.insert(
            "gpt-5.6-luna",
            ModelPricing::standard(0.2, 1.2, 0.25, 0.02).with_full_request_tier(272_000, 2.0, 1.5),
        );
        t.insert("gpt-5.5", ModelPricing::standard(5.0, 30.0, 0.0, 0.5));
        t.insert("gpt-5.4", ModelPricing::standard(2.5, 15.0, 0.0, 0.25));
        t.insert("gpt-5.3-codex", ModelPricing::standard(1.75, 14.0, 0.0, 0.175));
        t.insert("gpt-5.2-codex", ModelPricing::standard(1.75, 14.0, 0.0, 0.175));
        t.insert("gpt-5-codex", ModelPricing::standard(1.25, 10.0, 0.0, 0.125));
        t.insert("gpt-5.2", ModelPricing::standard(1.75, 14.0, 0.0, 0.175));
        t.insert("gpt-5.1", ModelPricing::standard(1.25, 10.0, 0.0, 0.125));
        t.insert("gpt-5-mini", ModelPricing::standard(0.25, 2.0, 0.0, 0.025));
        t.insert("gpt-5-nano", ModelPricing::standard(0.05, 0.4, 0.0, 0.005));
        t.insert("gpt-5", ModelPricing::standard(1.25, 10.0, 0.0, 0.125));
        t.insert("o3-mini", ModelPricing::standard(1.1, 4.4, 0.0, 0.55));
        t.insert("o3-pro", ModelPricing::standard(20.0, 80.0, 0.0, 0.0));
        t.insert("o4-mini", ModelPricing::standard(1.1, 4.4, 0.0, 0.275));
        t.insert("o3", ModelPricing::standard(2.0, 8.0, 0.0, 0.5));

        // ---- Anthropic Claude ----
        t.insert(
            "claude-opus-5-6",
            ModelPricing::standard(4.0, 20.0, 5.0, 0.2).with_cache_1h(8.0),
        );
        t.insert(
            "claude-sonnet-5-6",
            ModelPricing::standard(2.0, 10.0, 2.5, 0.1).with_cache_1h(4.0),
        );
        t.insert(
            "claude-fable-5-2",
            ModelPricing::standard(8.0, 40.0, 10.0, 0.2).with_cache_1h(16.0),
        );
        t.insert(
            "claude-fable-5-1",
            ModelPricing::standard(10.0, 50.0, 12.5, 0.25).with_cache_1h(20.0),
        );
        t.insert(
            "claude-mythos-5-1",
            ModelPricing::standard(10.0, 50.0, 12.5, 0.25).with_cache_1h(20.0),
        );
        t.insert(
            "claude-fable-5",
            ModelPricing::standard(10.0, 50.0, 12.5, 1.0).with_cache_1h(20.0),
        );
        t.insert(
            "claude-mythos-5",
            ModelPricing::standard(10.0, 50.0, 12.5, 1.0).with_cache_1h(20.0),
        );
        t.insert(
            "claude-opus-5-5",
            ModelPricing::standard(4.0, 20.0, 5.0, 0.2).with_cache_1h(8.0),
        );
        t.insert(
            "claude-sonnet-5-5",
            ModelPricing::standard(2.0, 10.0, 2.5, 0.1).with_cache_1h(4.0),
        );
        t.insert(
            "claude-haiku-5-5",
            ModelPricing::standard(0.1, 0.5, 0.125, 0.01)
                .with_cache_1h(0.2)
                .with_full_request_tier(100_000, 5.0, 5.0),
        );
        t.insert(
            "claude-opus-5",
            ModelPricing::standard(5.0, 25.0, 6.25, 0.5).with_cache_1h(10.0),
        );
        t.insert(
            "claude-sonnet-5",
            ModelPricing::standard(2.0, 10.0, 2.5, 0.2).with_cache_1h(4.0),
        );
        t.insert(
            "claude-opus-4-8",
            ModelPricing::standard(5.0, 25.0, 6.25, 0.5).with_cache_1h(10.0),
        );
        t.insert(
            "claude-opus-4-7",
            ModelPricing::standard(5.0, 25.0, 6.25, 0.5).with_cache_1h(10.0),
        );
        t.insert(
            "claude-opus-4-6",
            ModelPricing::standard(5.0, 25.0, 6.25, 0.5).with_cache_1h(10.0),
        );
        t.insert(
            "claude-opus-4-5",
            ModelPricing::standard(5.0, 25.0, 6.25, 0.5).with_cache_1h(10.0),
        );
        t.insert(
            "claude-opus-4-1",
            ModelPricing::standard(15.0, 75.0, 18.75, 1.5).with_cache_1h(30.0),
        );
        t.insert(
            "claude-sonnet-4-6",
            ModelPricing::standard(3.0, 15.0, 3.75, 0.3).with_cache_1h(6.0),
        );
        t.insert(
            "claude-sonnet-4-5",
            ModelPricing::standard(3.0, 15.0, 3.75, 0.3)
                .with_cache_1h(6.0)
                .with_above_200k(6.0, 22.5, None),
        );
        t.insert(
            "claude-sonnet-4",
            ModelPricing::standard(3.0, 15.0, 3.75, 0.3)
                .with_cache_1h(6.0)
                .with_above_200k(6.0, 22.5, None),
        );
        t.insert(
            "claude-haiku-4-5",
            ModelPricing::standard(1.0, 5.0, 1.25, 0.1).with_cache_1h(2.0),
        );

        // ---- Google Gemini ----
        t.insert("gemini-4-carbon", ModelPricing::standard(4.0, 20.0, 0.0, 0.2));
        t.insert("gemini-4-argon", ModelPricing::standard(4.0, 20.0, 0.0, 0.2));
        t.insert("gemini-4-neon", ModelPricing::standard(3.0, 15.0, 0.0, 0.15));
        t.insert(
            "gemini-4-hydrogen",
            ModelPricing::standard(1.5, 7.5, 0.0, 0.075),
        );
        t.insert(
            "gemini-helium",
            ModelPricing::standard(1.5, 7.5, 0.0, 0.075),
        );
        t.insert(
            "gemini-4-helium",
            ModelPricing::standard(1.5, 7.5, 0.0, 0.075),
        );
        t.insert(
            "codex-auto-review",
            ModelPricing::standard(0.2, 1.2, 0.0, 0.02),
        );
        t.insert(
            "gemini-3.8-flash",
            ModelPricing::standard(0.75, 3.75, 0.0, 0.075),
        );
        t.insert(
            "gemini-3.7-flash",
            ModelPricing::standard(0.75, 3.75, 0.0, 0.075),
        );
        t.insert(
            "gemini-3.6-flash",
            ModelPricing::standard(0.75, 3.75, 0.0, 0.075),
        );
        t.insert(
            "gemini-3.5-flash",
            ModelPricing::standard(1.5, 9.0, 0.0, 0.15),
        );
        t.insert(
            "gemini-3.5-flash-lite",
            ModelPricing::standard(0.3, 2.5, 0.0, 0.03),
        );
        t.insert(
            "gemini-3.1-pro",
            ModelPricing::standard(2.0, 12.0, 0.0, 0.2).with_above_200k(4.0, 18.0, Some(0.4)),
        );
        t.insert(
            "gemini-3.1-flash-lite",
            ModelPricing::standard(0.25, 1.5, 0.0, 0.025),
        );
        t.insert(
            "gemini-3-pro",
            ModelPricing::standard(2.0, 12.0, 0.0, 0.2).with_above_200k(4.0, 18.0, Some(0.4)),
        );
        t.insert("gemini-3-flash", ModelPricing::standard(0.5, 3.0, 0.0, 0.05));
        t.insert(
            "gemini-2.5-pro",
            ModelPricing::standard(1.25, 10.0, 0.0, 0.125).with_above_200k(2.5, 15.0, Some(0.25)),
        );
        t.insert("gemini-2.5-flash", ModelPricing::standard(0.3, 2.5, 0.0, 0.03));
        t.insert(
            "gemini-2.5-flash-lite",
            ModelPricing::standard(0.1, 0.4, 0.0, 0.01),
        );

        // ---- DeepSeek ----
        t.insert("deepseek-flash", ModelPricing::standard(0.3, 1.2, 0.0, 0.006));
        t.insert(
            "deepseek-v4-flash",
            ModelPricing::standard(0.3, 1.2, 0.0, 0.006),
        );
        t.insert(
            "deepseek-v4.1-flash",
            ModelPricing::standard(0.3, 1.2, 0.0, 0.006),
        );
        t.insert(
            "deepseek-v4-pro",
            ModelPricing::standard(1.32, 3.96, 0.0, 0.044),
        );

        // ---- Kimi ----
        // https://platform.kimi.ai/docs/pricing/chat
        t.insert(
            "kimi-k3.2-flash",
            ModelPricing::standard(0.30, 1.20, 0.30, 0.006).with_cache_1h(0.60),
        );
        t.insert(
            "kimi-k3.1-pro",
            ModelPricing::standard(2.0, 10.0, 2.0, 0.2).with_cache_1h(4.0),
        );
        t.insert(
            "kimi-k3.1-pro-highspeed",
            ModelPricing::standard(4.0, 20.0, 4.0, 0.2).with_cache_1h(8.0),
        );
        t.insert(
            "kimi-k3",
            ModelPricing::standard(3.0, 15.0, 3.0, 0.3).with_cache_1h(6.0),
        );
        t.insert(
            "kimi-k2.7-code",
            ModelPricing::standard(0.95, 4.0, 0.0, 0.19),
        );
        t.insert(
            "kimi-k2.7-code-highspeed",
            ModelPricing::standard(1.9, 8.0, 0.0, 0.38),
        );
        t.insert("kimi-k2.6", ModelPricing::standard(0.95, 4.0, 0.0, 0.16));

        // 腾讯云在线推理目录价，不含限时优惠。Hy4.1 Flash 仍用 hy4-flash。
        // https://www.tencentcloud.com/document/product/1300/78937
        t.insert("hy4-flash", ModelPricing::standard(0.07, 0.281, 0.07, 0.003));
        t.insert("hy4", ModelPricing::standard(0.834, 2.501, 0.834, 0.042));
        t.insert("hy3", ModelPricing::standard(0.132, 0.528, 0.132, 0.033));

        // https://cloud.tencent.com/document/product/1823/130055
        // https://cloud.tencent.com/document/product/1729/97731
        // https://main.qcloudimg.com/raw/document/product/pdf/1759_104196_cn.pdf#page=45
        for (id, input, output) in [
            ("hy-role", 2.4, 9.6),
            ("hy-mt3-pro", 0.5, 2.0),
            ("hy-mt3-plus", 0.5, 2.0),
            ("hy-mt3-lite", 0.3, 1.2),
            ("hy-vision-2.0-instruct", 7.5, 17.5),
            ("hy-vision-1.5-thinking", 3.0, 9.0),
            ("hy-vision-1.5-instruct", 3.0, 9.0),
            ("hy-vision-video", 3.0, 9.0),
            ("hunyuan-t1", 1.0, 4.0),
            ("hunyuan-turbos", 0.8, 2.0),
            ("hunyuan-a13b", 0.5, 2.0),
            ("hunyuan-translation", 1.2, 3.6),
            ("hunyuan-translation-lite", 1.0, 3.0),
            ("hunyuan-t1-vision", 3.0, 9.0),
            ("hunyuan-turbos-vision", 3.0, 9.0),
            ("hunyuan-turbos-vision-video", 3.0, 9.0),
            ("hunyuan-embedding", 0.7, 0.7),
        ] {
            t.insert(id, yuan(input, output, input));
        }

        // 随包 CommunityPrices 的独立渠道价。https://openrouter.ai/bytedance-seed/seed-2-1-turbo
        t.insert("bytedance-seed/seed-2-1-turbo", ModelPricing::standard(0.5, 2.5, 0.5, 0.25));
        t.insert("bytedance/seed-2.1-turbo", ModelPricing::standard(0.5, 2.5, 0.5, 0.1));
        t.insert("bytedance/doubao-seed-2.1-turbo", ModelPricing::standard(0.5, 2.5, 0.5, 0.25));
        t.insert("bytedance/doubao-seed-2.1-pro", ModelPricing::standard(1.0, 5.0, 1.0, 0.5));
        t.insert("bytedance/doubao-seed-character", ModelPricing::standard(0.1179, 0.2947, 0.0025, 0.0236));

        // 火山方舟常规非音频价，显式缓存存储按时长另计。
        // https://docs.volcengine.com/docs/ark/model-pricing?lang=zh
        // https://console.volcengine.com/ark/region:cn-beijing/model/detail?Id=doubao-seed-2-0-code
        t.insert("doubao-seed-evolving", yuan(3.0, 15.0, 0.15));
        t.insert("doubao-seed-2.2-turbo", yuan(3.0, 15.0, 0.15));
        t.insert("doubao-seed-2.1-pro", yuan(6.0, 30.0, 1.2));
        t.insert("doubao-seed-2.1-turbo", yuan(3.0, 15.0, 0.6));
        t.insert("doubao-seed-2.1-lite", yuan(0.8, 2.7, 0.16));
        let seed_pro = ModelPricing {
            prompt_tiers: vec![tier(32, 4.8, 24.0, 0.96), tier(128, 9.6, 48.0, 1.92)],
            ..yuan(3.2, 16.0, 0.64)
        };
        t.insert("doubao-seed-2.0-pro", seed_pro.clone());
        t.insert("doubao-seed-2.0-code", seed_pro);
        t.insert("doubao-seed-2.0-lite", ModelPricing {
            prompt_tiers: vec![tier(32, 0.9, 5.4, 0.18), tier(128, 1.8, 10.8, 0.36)],
            ..yuan(0.6, 3.6, 0.12)
        });
        t.insert("doubao-seed-2.0-mini", ModelPricing {
            prompt_tiers: vec![tier(32, 0.4, 4.0, 0.08), tier(128, 0.8, 8.0, 0.16)],
            ..yuan(0.2, 2.0, 0.04)
        });
        t.insert("doubao-seed-character", ModelPricing {
            prompt_tiers: vec![tier(32, 1.2, 6.0, 0.16)],
            ..yuan(0.8, 2.0, 0.16)
        });
        t.insert("doubao-seed-translation", yuan(1.2, 3.6, 1.2));

        // ---- MiniMax ----
        t.insert("minimax-m4", ModelPricing::standard(0.8, 3.1, 0.0, 0.05));
        t.insert(
            "minimax-m3.1-flash",
            ModelPricing::standard(0.15, 0.6, 0.0, 0.015),
        );
        t.insert(
            "minimax-m3",
            ModelPricing::standard(0.3, 1.2, 0.0, 0.06).with_full_request_tier(512_000, 2.0, 2.0),
        );
        t.insert(
            "minimax-m2.7",
            ModelPricing::standard(0.3, 1.2, 0.375, 0.06),
        );
        t.insert(
            "minimax-m2.7-highspeed",
            ModelPricing::standard(0.6, 2.4, 0.375, 0.06),
        );

        // ---- GLM (Zhipu) ----
        t.insert("glm-5.3", ModelPricing::standard(1.4, 4.4, 0.0, 0.26));
        t.insert("glm-5.2", ModelPricing::standard(1.4, 4.4, 0.0, 0.26));
        t.insert("glm-5.1", ModelPricing::standard(1.4, 4.4, 0.0, 0.26));
        t.insert("glm-5", ModelPricing::standard(1.0, 3.2, 0.0, 0.2));
        t.insert(
            "glm-5.3-flash",
            ModelPricing::standard(0.15, 0.5, 0.0, 0.03),
        );
        t.insert(
            "glm-5.3-flashx",
            ModelPricing::standard(0.37, 1.25, 0.0, 0.075),
        );
        t.insert("glm-4.7", ModelPricing::standard(0.6, 2.2, 0.0, 0.11));
        t.insert("glm-4.6", ModelPricing::standard(0.6, 2.2, 0.0, 0.11));

        t
    })
}
