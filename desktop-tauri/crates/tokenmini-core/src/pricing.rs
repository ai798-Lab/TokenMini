//! Model name normalization and official API-equivalent pricing table.
//!
//! Strictly mirrors `Sources/TokenMini/AIUsage/PricingTable.swift` (snapshot `2026-12-22`).
//! Unknown models and unknown suffixes MUST return `None` — never fuzzy-prefix fallback.

use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::sync::OnceLock;

/// Pricing snapshot version uploaded with daily leaderboard aggregates.
pub const PRICING_SNAPSHOT_VERSION: &str = "2026-12-22";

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

    if let Some((_, tail)) = m.rsplit_once('/') {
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
