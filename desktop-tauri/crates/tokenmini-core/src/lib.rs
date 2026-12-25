//! Pure Rust core library for TokenMini (zero Tauri/GUI dependencies).
//!
//! Modules:
//! - [`pricing`]: Model name normalization and official API-equivalent pricing table.
//! - [`scanner`]: Cross-platform local log scanners and UTC+8 Shanghai usage aggregation.
//! - [`zopc`]: Async HTTP client for ZOPC FC auth, profile/avatar management, and leaderboards.

pub mod pricing;
pub mod scanner;
pub mod updater;
pub mod zopc;

pub use pricing::{
    estimate_cost_usd, fast_multiplier, lookup_pricing, normalize_model, CostBreakdown,
    ModelPricing, PRICING_SNAPSHOT_VERSION,
};
pub use scanner::{
    scan_all_default, scan_from_roots, scan_from_roots_at, DailyPoint, ModelSummary,
    ProductSummary, RankingDailyAggregate, ScanRoots, UsageBucket, UsageSnapshot, APP_VERSION,
};
pub use updater::{
    check_for_update, check_for_update_from_url, compare_versions, evaluate_manifest,
    is_allowed_external_url, is_newer_version, PlatformReleaseAsset, ReleaseManifest,
    TargetPlatform, UpdateCheckResult, UpdaterError, DEFAULT_RELEASE_FEED_URL,
};
pub use zopc::{
    AvatarMutationResult, AvatarReadInfo, NicknameUpdateResponse, OtpSendResponse,
    OtpVerifyResponse, RankingDeviceIdentity, RankingEntry, RankingListResponse, RankingMeResponse,
    RankingMetric, RankingPeriod, RankingProfile, RankingStanding, RefreshTokenResponse,
    SpecialLoginResponse, ZopcClient, ZopcError, DEFAULT_ZOPC_API_BASE, MAX_CUSTOM_AVATAR_BYTES,
};

#[cfg(test)]
mod tests {
    use super::*;
    use chrono::{TimeZone, Utc};
    use std::fs;
    use std::path::Path;
    use tempfile::TempDir;
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    fn approx_eq(a: f64, b: f64) -> bool {
        (a - b).abs() < 1e-9
    }

    // ========================================================================
    // Pricing Tests
    // ========================================================================

    #[test]
    fn pricing_gpt_6_3_astra_standard_tiered_and_fast() {
        assert_eq!(PRICING_SNAPSHOT_VERSION, "2026-12-25");
        assert_eq!(
            normalize_model("openai/GPT-6.3-Astra-2026-12-13"),
            "gpt-6.3-astra"
        );

        let p = lookup_pricing("gpt-6.3-astra").expect("gpt-6.3-astra must be priced");
        assert!(approx_eq(p.input_per_mtok, 8.0));
        assert!(approx_eq(p.output_per_mtok, 40.0));
        assert!(approx_eq(p.cache_write_per_mtok, 10.0));
        assert!(approx_eq(p.cache_read_per_mtok, 0.4));
        assert_eq!(p.full_request_threshold, Some(272_000));
        assert!(approx_eq(fast_multiplier("gpt-6.3-astra"), 2.0));

        // Below 272K threshold: 100K in ($0.80) + 50K out ($2.00) + 20K cw ($0.20) + 100K cr ($0.04) = $3.04
        let std_cost = estimate_cost_usd("gpt-6.3-astra", 100_000, 50_000, 20_000, 0, 100_000, false)
            .expect("cost");
        assert!(approx_eq(std_cost, 3.04), "got {std_cost}");

        // Fast mode (2x): $6.08
        let fast_cost =
            estimate_cost_usd("gpt-6.3-astra", 100_000, 50_000, 20_000, 0, 100_000, true)
                .expect("cost");
        assert!(approx_eq(fast_cost, 6.08), "got {fast_cost}");

        // Above 272K prompt (200K in + 50K cw + 50K cr = 300K > 272K):
        // input/cw/cr 2x, output 1.5x:
        // in: 0.2 * 8 * 2 = 3.20
        // cw: 0.05 * 10 * 2 = 1.00
        // cr: 0.05 * 0.4 * 2 = 0.04
        // out (10K): 0.01 * 40 * 1.5 = 0.60
        // total = 4.84
        let tiered_cost =
            estimate_cost_usd("gpt-6.3-astra", 200_000, 10_000, 50_000, 0, 50_000, false)
                .expect("tiered cost");
        assert!(approx_eq(tiered_cost, 4.84), "got {tiered_cost}");
    }

    #[test]
    fn pricing_antigravity_effort_aliases_and_claude_1h_cache() {
        assert_eq!(
            normalize_model("claude-opus-5-5-medium"),
            "claude-opus-5-5"
        );
        assert_eq!(
            normalize_model("claude-sonnet-5-5-xhigh"),
            "claude-sonnet-5-5"
        );
        assert_eq!(
            normalize_model("claude-fable-5-2-extra"),
            "claude-fable-5-2"
        );
        assert_eq!(normalize_model("gemini-4-neon-high"), "gemini-4-neon");
        assert_eq!(
            normalize_model("gemini-4-hydrogen-tiered-xhigh"),
            "gemini-4-hydrogen"
        );
        assert_eq!(
            normalize_model("gemini-3.1-pro-preview-low"),
            "gemini-3.1-pro"
        );
        assert_eq!(
            normalize_model("us.anthropic.claude-opus-4-8-20260501-v1:0"),
            "claude-opus-4-8"
        );
        assert_eq!(
            normalize_model("vertex_ai/claude-fable-5.2@20261126"),
            "claude-fable-5-2"
        );
        assert_eq!(normalize_model("minimax-m4"), "minimax-m4");

        // Claude Opus 5.5 via Antigravity `-medium` alias: $4 in, $20 out, $5 cw5m, $8 cw1h, $0.20 cr
        // 1M in ($4) + 0.5M out ($10) + 1M cw (0.4M 5m = $2, 0.6M 1h = $4.80) + 1M cr ($0.20) = $21.00
        let cost = estimate_cost_usd(
            "claude-opus-5-5-medium",
            1_000_000,
            500_000,
            1_000_000,
            600_000,
            1_000_000,
            false,
        )
        .expect("opus 5.5 medium priced");
        assert!(approx_eq(cost, 21.0), "got {cost}");

        // MiniMax M4: $0.8/$3.1/cw 0/cr $0.05
        let mm_cost = estimate_cost_usd("minimax-m4", 1_000_000, 1_000_000, 0, 0, 1_000_000, false)
            .expect("minimax-m4 priced");
        assert!(approx_eq(mm_cost, 3.95), "got {mm_cost}");

        // DeepSeek / Kimi / GLM spot checks
        assert!(lookup_pricing("deepseek-v4-flash 正式版").is_some());
        assert!(lookup_pricing("k3.1-pro").is_some());
        assert!(lookup_pricing("glm-5.3").is_some());

        // Above-200K tiered pricing: claude-sonnet-4-5 ($3 <=200K, $6 >200K input; $15 <=200K, $22.5 >200K output)
        // 300K in = 0.2*3 + 0.1*6 = $1.20; 300K out = 0.2*15 + 0.1*22.5 = $5.25; total = $6.45
        let sonnet45 =
            estimate_cost_usd("claude-sonnet-4-5", 300_000, 300_000, 0, 0, 0, false).unwrap();
        assert!(approx_eq(sonnet45, 6.45), "got {sonnet45}");

        // Gemini 3.1 Pro above-200K including cacheRead ($0.20 <=200K, $0.40 >200K)
        // 300K cr = 0.2*0.2 + 0.1*0.4 = $0.08
        let gem31 = estimate_cost_usd("gemini-3.1-pro", 0, 0, 0, 0, 300_000, false).unwrap();
        assert!(approx_eq(gem31, 0.08), "got {gem31}");

        // Claude Haiku 5.5 >100K full-request 5x tier: 150K in ($0.1*5 = $0.5/M -> $0.075) + 10K out ($0.5*5 = $2.5/M -> $0.025) = $0.10
        let haiku55 =
            estimate_cost_usd("claude-haiku-5-5", 150_000, 10_000, 0, 0, 0, false).unwrap();
        assert!(approx_eq(haiku55, 0.10), "got {haiku55}");

        // Claude Opus 4.7 6x fast multiplier: 1M in ($5 * 6 = $30)
        let opus47_fast =
            estimate_cost_usd("claude-opus-4-7", 1_000_000, 0, 0, 0, 0, true).unwrap();
        assert!(approx_eq(opus47_fast, 30.0), "got {opus47_fast}");
    }

    #[test]
    fn pricing_kimi_flash_tencent_and_seed() {
        for id in ["kimi-k3.2-flash", "Kimi K3.2 Flash", "kimi-code/k3.2-flash", "k3.2"] {
            let cost = estimate_cost_usd(id, 100_000, 10_000, 60_000, 20_000, 500_000, false);
            assert!(approx_eq(cost.unwrap(), 0.069), "{id}");
        }
        for (id, input, output, read) in [
            ("tencent/HY3", 0.132, 0.528, 0.033),
            ("hy3-202608", 0.132, 0.528, 0.033),
            ("Hy4", 0.834, 2.501, 0.042),
            ("hy4-preview", 0.834, 2.501, 0.042),
            ("hy4-flash", 0.07, 0.281, 0.003),
            ("Hy4.1 Flash", 0.07, 0.281, 0.003),
            ("hunyuan-t1-latest", 1.0 / 7.2, 4.0 / 7.2, 1.0 / 7.2),
            ("tencent/hunyuan-turbos-latest", 0.8 / 7.2, 2.0 / 7.2, 0.8 / 7.2),
            ("hy-mt2-lite", 0.3 / 7.2, 1.2 / 7.2, 0.3 / 7.2),
            ("Seed-2.1-Turbo", 3.0 / 7.2, 15.0 / 7.2, 0.6 / 7.2),
            ("bytedance-seed/seed-2-1-turbo", 0.5, 2.5, 0.25),
            ("openrouter/bytedance-seed/seed-2-1-turbo", 0.5, 2.5, 0.25),
            ("bytedance/seed-2.1-turbo", 0.5, 2.5, 0.1),
            ("doubao-seed-2-2-turbo-261215", 3.0 / 7.2, 15.0 / 7.2, 0.15 / 7.2),
            ("doubao-seed-2-1-lite-260915", 0.8 / 7.2, 2.7 / 7.2, 0.16 / 7.2),
            ("volcengine/doubao-seed-2-1-pro-260915", 6.0 / 7.2, 30.0 / 7.2, 1.2 / 7.2),
        ] {
            let p = lookup_pricing(id).unwrap_or_else(|| panic!("{id}"));
            assert!(approx_eq(p.input_per_mtok, input), "{id}");
            assert!(approx_eq(p.output_per_mtok, output), "{id}");
            assert!(approx_eq(p.cache_read_per_mtok, read), "{id}");
        }
    }

    #[test]
    fn pricing_seed_full_request_tiers_include_cache() {
        for (id, prompt, input, output, read) in [
            ("Seed-2.0-Pro", 32_768, 3.2, 16.0, 0.64),
            ("doubao-seed-2-0-pro-260215", 32_769, 4.8, 24.0, 0.96),
            ("doubao-seed-2-0-lite-260428", 131_072, 0.9, 5.4, 0.18),
            ("Seed-2.0-Lite", 131_073, 1.8, 10.8, 0.36),
            ("doubao-seed-2-0-mini-260215", 32_769, 0.4, 4.0, 0.08),
            ("Seed-2.0-Mini", 131_073, 0.8, 8.0, 0.16),
            ("doubao-seed-character-260628", 32_769, 1.2, 6.0, 0.16),
        ] {
            let p = lookup_pricing(id).unwrap();
            let b = p.breakdown(1000, 2000, 1000, 0, prompt - 2000);
            assert!(approx_eq(b.input * 7.2, input * 0.001), "{id}");
            assert!(approx_eq(b.cache_write, b.input), "{id}");
            assert!(approx_eq(b.output * 7.2, output * 0.002), "{id}");
            assert!(approx_eq(b.cache_read * 7.2, read * (prompt - 2000) as f64 / 1e6), "{id}");
        }
    }

    #[test]
    fn pricing_strictly_rejects_unknown_variants() {
        for unknown in [
            "",
            "   ",
            "kimi-k3.2-pro",
            "kimi-k3.2-flash-highspeed",
            "hy4.1",
            "hy4-turbo",
            "hunyuan",
            "hy",
            "Seed-2.2-Pro",
            "doubao-seed-2-2-turbo-279999",
            "seedance-2.1-turbo",
            "deepinfra/hy3",
            "novita/hy3",
            "deepinfra/ByteDance/Seed-2.0-mini",
            "gpt-6.3-astra-turbo",
            "gpt-6.3-astra-high",
            "gpt-5.6-unknown",
            "claude-opus-5-5-ultra",
            "claude-opus-4-8-medium",
            "gemini-4-neon-ultra",
            "gemini-3.8-flash-xhigh",
            "totally-unknown-model",
        ] {
            assert!(
                lookup_pricing(unknown).is_none(),
                "expected None for unknown model `{unknown}`"
            );
            assert!(
                estimate_cost_usd(unknown, 1000, 1000, 0, 0, 0, false).is_none(),
                "expected None cost for unknown model `{unknown}`"
            );
        }
    }

    // ========================================================================
    // Scanner Fixture & UTC+8 Aggregation Tests
    // ========================================================================

    fn write_fixture(path: &Path, content: &str) {
        if let Some(parent) = path.parent() {
            fs::create_dir_all(parent).expect("create fixture parent dir");
        }
        fs::write(path, content).expect("write fixture");
    }

    #[test]
    fn scanner_parses_all_four_sources_and_aggregates_shanghai_utc8() {
        let tmp = TempDir::new().expect("tempdir");
        let home = tmp.path();

        // Fixed now: 2026-12-14 00:30:00Z == 2026-12-14 08:30:00+08:00 (Monday)
        let now_utc = Utc.with_ymd_and_hms(2026, 12, 14, 0, 30, 0).unwrap();

        // 1. Claude Code: streaming duplicate messageId:requestId + <synthetic> ignored + yesterday UTC+8 event
        let claude_jsonl = concat!(
            // Today in UTC+8: 2026-12-13T16:05:00Z == 2026-12-14 00:05:00+08:00 (streaming snapshot 1)
            r#"{"timestamp":"2026-12-13T16:05:00Z","requestId":"req-1","message":{"id":"msg-1","model":"claude-sonnet-5-5-20261107","usage":{"input_tokens":1000,"output_tokens":100,"cache_creation_input_tokens":500,"cache_read_input_tokens":2000,"cache_creation":{"ephemeral_1h_input_tokens":500}}}}"#,
            "\n",
            // Duplicate messageId:requestId with final larger output_tokens = 400 (must keep first & bump output to 400)
            r#"{"timestamp":"2026-12-13T16:05:02Z","requestId":"req-1","message":{"id":"msg-1","model":"claude-sonnet-5-5-20261107","usage":{"input_tokens":1000,"output_tokens":400,"cache_creation_input_tokens":500,"cache_read_input_tokens":2000,"cache_creation":{"ephemeral_1h_input_tokens":500}}}}"#,
            "\n",
            // Synthetic placeholder must be skipped
            r#"{"timestamp":"2026-12-13T16:06:00Z","requestId":"req-syn","message":{"id":"msg-syn","model":"<synthetic>","usage":{"input_tokens":9999,"output_tokens":9999}}}"#,
            "\n",
            // Yesterday in UTC+8 (Sunday): 2026-12-13T15:55:00Z == 2026-12-13 23:55:00+08:00
            // Should be in last24h & month, NOT in today and NOT in week (week starts Monday 2026-12-14)
            r#"{"timestamp":"2026-12-13T15:55:00Z","requestId":"req-sun","message":{"id":"msg-sun","model":"claude-sonnet-5-5","usage":{"input_tokens":500,"output_tokens":500}}}"#,
            "\n"
        );
        write_fixture(
            &home.join(".claude/projects/-Users-dev-demo/session-a.jsonl"),
            claude_jsonl,
        );

        // 2. Codex CLI: thread_settings_applied model fallback + duplicate total_token_usage dedupe
        let codex_jsonl = concat!(
            r#"{"timestamp":"2026-12-13T17:00:00Z","type":"event_msg","payload":{"type":"thread_settings_applied","thread_settings":{"model":"gpt-6.3-astra","service_tier":"default"}}}"#,
            "\n",
            r#"{"timestamp":"2026-12-13T17:01:00Z","type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":1000,"cached_input_tokens":400,"output_tokens":200},"total_token_usage":{"input_tokens":1000,"cached_input_tokens":400,"output_tokens":200}}}}"#,
            "\n",
            // Exact duplicate cumulative snapshot must be skipped!
            r#"{"timestamp":"2026-12-13T17:01:05Z","type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":1000,"cached_input_tokens":400,"output_tokens":200},"total_token_usage":{"input_tokens":1000,"cached_input_tokens":400,"output_tokens":200}}}}"#,
            "\n"
        );
        write_fixture(
            &home.join(".codex/sessions/2026/12/14/rollout-001.jsonl"),
            codex_jsonl,
        );

        // 3. Antigravity: brain/*/.system_generated/logs/transcript.jsonl + transcript_full.jsonl (ignored)
        let ag_jsonl = concat!(
            r#"{"created_at":"2026-12-13T18:00:00Z","step_index":1,"model":"claude-opus-5-5-medium","input_tokens":2000,"output_tokens":500,"cache_read_tokens":1000,"cache_creation_tokens":0}"#,
            "\n",
            // Updated snapshot for step_index 1 replaces earlier line
            r#"{"created_at":"2026-12-13T18:00:01Z","step_index":1,"model":"claude-opus-5-5-medium","input_tokens":2000,"output_tokens":1000,"cache_read_tokens":1000,"cache_creation_tokens":0}"#,
            "\n"
        );
        write_fixture(
            &home.join(".gemini/antigravity/brain/conv-1/.system_generated/logs/transcript.jsonl"),
            ag_jsonl,
        );
        write_fixture(
            &home.join(
                ".gemini/antigravity/brain/conv-1/.system_generated/logs/transcript_full.jsonl",
            ),
            ag_jsonl,
        );

        // 4. Gemini CLI: both .json and .jsonl under tmp/**/chats/
        let gemini_json = r#"{
            "sessionId": "gem-s1",
            "messages": [
                {
                    "id": "g1",
                    "type": "gemini",
                    "timestamp": "2026-12-13T19:00:00Z",
                    "model": "gemini-4-neon-high",
                    "tokens": { "input": 1000, "cached": 300, "tool": 100, "output": 200, "thoughts": 100 }
                }
            ]
        }"#;
        write_fixture(
            &home.join(".gemini/tmp/proj-x/chats/session-1.json"),
            gemini_json,
        );

        let gemini_jsonl = concat!(
            r#"{"type":"session_metadata","sessionId":"gem-s2"}"#,
            "\n",
            r#"{"type":"gemini","id":"g2","timestamp":"2026-12-13T20:00:00Z","model":"gemini-3.8-flash-medium"}"#,
            "\n",
            r#"{"type":"message_update","messageId":"g2","tokens":{"input":500,"cached":100,"output":250}}"#,
            "\n"
        );
        write_fixture(
            &home.join(".gemini/tmp/proj-x/chats/session-2.jsonl"),
            gemini_jsonl,
        );

        let roots = ScanRoots::from_home(home);
        let snap = scan_from_roots_at(&roots, now_utc);

        // Verify token totals for UTC+8 today (2026-12-14):
        // Claude today: 1000 in + 400 out + 500 cw + 2000 cr = 3900
        // Codex today: 600 in + 200 out + 400 cr = 1200
        // Antigravity today: 2000 in + 1000 out + 1000 cr = 4000
        // Gemini json: (1000-300+100)=800 in + (200+100)=300 out + 300 cr = 1400
        // Gemini jsonl: (500-100)=400 in + 250 out + 100 cr = 750
        // Total today = 3900 + 1200 + 4000 + 1400 + 750 = 11250
        assert_eq!(snap.today.tokens, 11_250);
        assert_eq!(snap.today.event_count, 5);
        assert_eq!(snap.week.tokens, 11_250); // Monday 2026-12-14 == today only

        // Sunday 23:55+08:00 (1000 tokens) is in last24h and month, NOT in today or week!
        assert_eq!(snap.last24h.tokens, 12_250);
        assert_eq!(snap.month.tokens, 12_250);
        assert_eq!(snap.month.event_count, 6);

        // Ranking aggregate matches UTC+8 today
        assert_eq!(snap.ranking_aggregate.local_day, "2026-12-14");
        assert_eq!(snap.ranking_aggregate.total_tokens, 11_250);
        assert_eq!(
            snap.ranking_aggregate.pricing_version,
            PRICING_SNAPSHOT_VERSION
        );
        assert!(snap.ranking_aggregate.estimated_cost_micro_usd > 0);

        // 14-day daily series ending 2026-12-14
        assert_eq!(snap.daily_series.len(), 14);
        assert_eq!(snap.daily_series.first().unwrap().local_day, "2026-12-01");
        assert_eq!(snap.daily_series.last().unwrap().local_day, "2026-12-14");
        assert_eq!(snap.daily_series.last().unwrap().tokens, 11_250);
        assert_eq!(snap.daily_series[12].local_day, "2026-12-13");
        assert_eq!(snap.daily_series[12].tokens, 1_000);

        // All 4 products present
        assert_eq!(snap.by_product.len(), 4);
        let prod_ids: Vec<&str> = snap.by_product.iter().map(|p| p.id.as_str()).collect();
        assert!(prod_ids.contains(&"claude"));
        assert!(prod_ids.contains(&"codex"));
        assert!(prod_ids.contains(&"antigravity"));
        assert!(prod_ids.contains(&"gemini"));

        // Verify camelCase JSON contract
        let json = serde_json::to_value(&snap).expect("serialize snapshot");
        assert!(json.get("scannedAtMs").is_some());
        assert!(json.get("last24h").is_some());
        assert!(json.get("byProduct").is_some());
        assert!(json.get("byModel").is_some());
        assert!(json.get("dailySeries").is_some());
        let agg = json.get("rankingAggregate").expect("rankingAggregate");
        assert_eq!(agg.get("localDay").and_then(|v| v.as_str()), Some("2026-12-14"));
        assert_eq!(agg.get("totalTokens").and_then(|v| v.as_i64()), Some(11_250));
        assert!(agg.get("estimatedCostMicroUsd").is_some());

        // Ranking backfill aggregates cover current month + cross-month week (ascending, skipping zero past days)
        assert_eq!(snap.ranking_backfill_aggregates.len(), 2);
        assert_eq!(snap.ranking_backfill_aggregates[0].local_day, "2026-12-13");
        assert_eq!(snap.ranking_backfill_aggregates[0].total_tokens, 1_000);
        assert_eq!(snap.ranking_backfill_aggregates[1].local_day, "2026-12-14");
        assert_eq!(snap.ranking_backfill_aggregates[1].total_tokens, 11_250);
        let backfill_sum: i64 = snap
            .ranking_backfill_aggregates
            .iter()
            .map(|a| a.total_tokens)
            .sum();
        assert_eq!(backfill_sum as u64, snap.month.tokens);
        assert!(json.get("rankingBackfillAggregates").is_some());
    }

    #[test]
    fn ranking_backfill_covers_current_month_and_cross_month_week() {
        let dir = TempDir::new().expect("tempdir");
        let root = dir.path();

        let claude_proj = root.join(".claude/projects/cross-month");
        fs::create_dir_all(&claude_proj).unwrap();
        // Now = 2026-12-02 10:00 UTC+8 (Wednesday).
        // Week starts Monday 2026-11-30; month starts 2026-12-01.
        // Backfill must include 2026-11-30, 2026-12-01, and always 2026-12-02 (even with 0 usage),
        // while excluding events older than window_start (2026-11-29).
        let claude_lines = [
            serde_json::json!({
                "timestamp": "2026-11-29T08:00:00Z",
                "requestId": "req-old",
                "message": {
                    "id": "msg-old",
                    "model": "claude-sonnet-4-6",
                    "usage": { "input_tokens": 999, "output_tokens": 1 }
                }
            })
            .to_string(),
            serde_json::json!({
                "timestamp": "2026-11-30T04:00:00Z",
                "requestId": "req-mon",
                "message": {
                    "id": "msg-mon",
                    "model": "claude-sonnet-4-6",
                    "usage": { "input_tokens": 2000, "output_tokens": 500 }
                }
            })
            .to_string(),
            serde_json::json!({
                "timestamp": "2026-12-01T04:00:00Z",
                "requestId": "req-dec1",
                "message": {
                    "id": "msg-dec1",
                    "model": "claude-sonnet-4-6",
                    "usage": { "input_tokens": 3000, "output_tokens": 1000, "cache_read_input_tokens": 5000 }
                }
            })
            .to_string(),
        ]
        .join("\n");
        fs::write(claude_proj.join("s.jsonl"), claude_lines).unwrap();

        let roots = ScanRoots::from_home(root);
        let now_utc = Utc.with_ymd_and_hms(2026, 12, 2, 2, 0, 0).unwrap();
        let snap = scan_from_roots_at(&roots, now_utc);

        let days: Vec<(&str, i64)> = snap
            .ranking_backfill_aggregates
            .iter()
            .map(|a| (a.local_day.as_str(), a.total_tokens))
            .collect();
        assert_eq!(
            days,
            vec![
                ("2026-11-30", 2_500),
                ("2026-12-01", 9_000),
                ("2026-12-02", 0),
            ]
        );
    }

    #[test]
    fn scanner_parses_kimi_modern_legacy_and_dedupes_migration_copies() {
        let dir = TempDir::new().expect("tempdir");
        let root = dir.path();

        let modern_wire = root.join(".kimi-code/sessions/proj/sess-1/agents/main/wire.jsonl");
        let legacy_wire = root.join(".kimi/sessions/proj/sess-1/wire.jsonl");
        fs::create_dir_all(modern_wire.parent().unwrap()).unwrap();
        fs::create_dir_all(legacy_wire.parent().unwrap()).unwrap();

        let ts_ms: i64 = 1_797_850_000_000; // 2026-12-21
        let turn_row = serde_json::json!({
            "type": "usage.record",
            "time": ts_ms,
            "model": "kimi-code/k3.1-pro",
            "usageScope": "turn",
            "usage": {
                "inputOther": 1_000,
                "output": 200,
                "inputCacheRead": 800,
                "inputCacheCreation": 50
            }
        })
        .to_string();
        let session_summary_row = serde_json::json!({
            "type": "usage.record",
            "time": ts_ms,
            "model": "kimi-code/k3.1-pro",
            "usageScope": "session",
            "usage": {
                "inputOther": 9_999,
                "output": 9_999
            }
        })
        .to_string();
        let legacy_status_row = serde_json::json!({
            "timestamp": ts_ms + 5_000,
            "message": {
                "type": "StatusUpdate",
                "payload": {
                    "message_id": "m-legacy-1",
                    "model": "kimi-code/k3",
                    "token_usage": {
                        "input_other": 500,
                        "output": 100,
                        "input_cache_read": 400,
                        "input_cache_creation": 0
                    }
                }
            }
        })
        .to_string();

        fs::write(&modern_wire, format!("{turn_row}\n{session_summary_row}\n")).unwrap();
        // Migration duplicate of turn_row + distinct legacy StatusUpdate
        fs::write(&legacy_wire, format!("{turn_row}\n{legacy_status_row}\n")).unwrap();

        let roots = ScanRoots::from_home(root);
        let now_utc = Utc.timestamp_millis_opt(ts_ms + 60_000).unwrap();
        let snap = scan_from_roots_at(&roots, now_utc);

        // turn_row (2050 tokens, deduped across .kimi-code & .kimi) + legacy_status_row (1000 tokens) = 3050
        assert_eq!(snap.today.tokens, 3_050);
        assert_eq!(snap.today.event_count, 2);
        assert!(snap.today.cost_usd > 0.0);
        let kimi = snap.by_product.iter().find(|p| p.id == "kimi").expect("kimi product");
        assert_eq!(kimi.label, "Kimi Code");
        assert_eq!(kimi.tokens, 3_050);
    }

    // ========================================================================
    // ZOPC Contract & HTTP Client Tests
    // ========================================================================

    #[test]
    fn zopc_json_contract_roundtrip_and_phone_normalization() {
        assert_eq!(ZopcClient::normalize_phone("+86 138-0013-8000"), "13800138000");
        assert_eq!(ZopcClient::normalize_phone("13800138000"), "13800138000");

        let me_json = r#"{
            "profile": {
                "id": "U-10086",
                "memberCode": "ZOPC-042",
                "nickname": "小智",
                "avatarRef": "builtin:sym-prism",
                "avatarProfileVersion": "v3",
                "publicProfile": true
            },
            "period": "week",
            "periodStart": "2026-12-14",
            "tokens": { "rank": 7, "value": 9800000 },
            "cost": { "rank": 12, "value": 24500000 }
        }"#;
        let mut me: RankingMeResponse = serde_json::from_str(me_json).expect("decode me");
        me.profile.normalize();
        assert_eq!(me.profile.display_id, "ZOPC-042");
        assert!(me.profile.is_member);
        assert_eq!(me.profile.avatar_profile_version, "v3");
        assert_eq!(me.profile.display_mode, "public");
        assert_eq!(me.tokens.rank, Some(7));

        let list_json = r#"{
            "metric": "tokens",
            "period": "week",
            "periodStart": "2026-12-14",
            "entries": [
                {
                    "rank": 1,
                    "userId": "U-10001",
                    "name": "Alice",
                    "isMember": true,
                    "isMe": false,
                    "value": 50000000,
                    "tokens": 50000000,
                    "costMicroUsd": 120000000
                }
            ],
            "meEntry": null
        }"#;
        let list: RankingListResponse = serde_json::from_str(list_json).expect("decode list");
        assert_eq!(list.metric, RankingMetric::Tokens);
        assert_eq!(list.entries.len(), 1);
        assert_eq!(list.entries[0].cost_micro_usd, 120_000_000);
    }

    async fn read_http_request(stream: &mut tokio::net::TcpStream) -> (String, String, Vec<u8>) {
        let mut buf = Vec::new();
        let mut chunk = [0u8; 4096];
        let header_end = loop {
            let n = stream.read(&mut chunk).await.expect("read");
            assert!(n > 0, "unexpected EOF");
            buf.extend_from_slice(&chunk[..n]);
            if let Some(pos) = buf.windows(4).position(|w| w == b"\r\n\r\n") {
                break pos + 4;
            }
        };
        let header_str = String::from_utf8_lossy(&buf[..header_end]).to_string();
        let first_line = header_str.lines().next().unwrap_or("").to_string();
        let content_length: usize = header_str
            .lines()
            .find_map(|l| {
                let (k, v) = l.split_once(':')?;
                if k.eq_ignore_ascii_case("content-length") {
                    v.trim().parse().ok()
                } else {
                    None
                }
            })
            .unwrap_or(0);
        while buf.len() < header_end + content_length {
            let n = stream.read(&mut chunk).await.expect("read body");
            if n == 0 {
                break;
            }
            buf.extend_from_slice(&chunk[..n]);
        }
        let body = buf[header_end..header_end + content_length].to_vec();
        (first_line, header_str, body)
    }

    async fn write_http_response(stream: &mut tokio::net::TcpStream, status: &str, body: &str) {
        let resp = format!(
            "HTTP/1.1 {status}\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{body}",
            body.len()
        );
        stream.write_all(resp.as_bytes()).await.expect("write resp");
    }

    #[tokio::test]
    async fn zopc_client_verify_otp_upload_usage_and_avatar_3_step() {
        let listener = TcpListener::bind("127.0.0.1:0").await.expect("bind");
        let addr = listener.local_addr().expect("local_addr");
        let base_url = format!("http://{addr}");
        let base_for_server = base_url.clone();

        // Fake minimal valid PNG header + payload
        let fake_png: Vec<u8> = vec![
            0x89, b'P', b'N', b'G', 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, b'I', b'H',
            b'D', b'R',
        ];
        let expected_sha256 = crate::zopc::sha256_hex_lowercase(&fake_png);
        let expected_sha256_srv = expected_sha256.clone();
        let expected_png_srv = fake_png.clone();

        let server = tokio::spawn(async move {
            // 1. POST /auth/otp/verify
            {
                let (mut s, _) = listener.accept().await.unwrap();
                let (line, _, body) = read_http_request(&mut s).await;
                assert!(line.starts_with("POST /auth/otp/verify "));
                let val: serde_json::Value = serde_json::from_slice(&body).unwrap();
                assert_eq!(val["phone"], "13800138000");
                assert_eq!(val["code"], "654321");
                assert_eq!(val["client"], "tokenmini");
                write_http_response(
                    &mut s,
                    "200 OK",
                    r#"{"ok":true,"token":"acc-1","refreshToken":"ref-1","expiresIn":3600}"#,
                )
                .await;
            }
            // 2. PUT /tokenmini/me/daily-usage (must be snake_case!)
            let mut previous_daily_body = None;
            for _ in 0..2 {
                let (mut s, _) = listener.accept().await.unwrap();
                let (line, headers, body) = read_http_request(&mut s).await;
                assert!(line.starts_with("PUT /tokenmini/me/daily-usage "));
                assert!(headers.contains("authorization: Bearer acc-1") || headers.contains("Authorization: Bearer acc-1"));
                let val: serde_json::Value = serde_json::from_slice(&body).unwrap();
                assert_eq!(val["local_day"], "2026-12-14");
                assert_eq!(val["total_tokens"], 12345);
                assert_eq!(val["estimated_cost_micro_usd"], 67890);
                assert_eq!(val["pricing_version"], PRICING_SNAPSHOT_VERSION);
                assert_eq!(val["app_version"], APP_VERSION);
                let device_id = val["device_id"].as_str().expect("device_id");
                let parsed_id = uuid::Uuid::parse_str(device_id).expect("UUID");
                assert_eq!(parsed_id.get_version_num(), 4);
                assert_eq!(parsed_id.to_string(), device_id);
                assert_eq!(val["sampled_at_ms"], 1_797_208_200_000i64);
                assert_eq!(val["usage_digest"], "ab".repeat(32));
                let mut keys: Vec<&str> = val
                    .as_object()
                    .unwrap()
                    .keys()
                    .map(String::as_str)
                    .collect();
                keys.sort_unstable();
                assert_eq!(keys, [
                    "app_version", "device_id", "estimated_cost_micro_usd", "local_day",
                    "pricing_version", "sampled_at_ms", "total_tokens", "usage_digest",
                ]);
                if let Some(previous) = previous_daily_body {
                    assert_eq!(body, previous, "同一次扫描重试必须保持同一请求体");
                }
                previous_daily_body = Some(body);
                write_http_response(&mut s, "200 OK", r#"{"ok":true}"#).await;
            }
            // 3. Custom avatar 3-step: upload-intent -> OSS PUT -> custom/commit
            {
                let (mut s, _) = listener.accept().await.unwrap();
                let (line, _, body) = read_http_request(&mut s).await;
                assert!(line.starts_with("POST /member/avatar/upload-intent "));
                let val: serde_json::Value = serde_json::from_slice(&body).unwrap();
                assert_eq!(val["checksumSha256"], expected_sha256_srv);
                assert_eq!(val["mime"], "image/png");
                assert_eq!(val["width"], 512);
                assert_eq!(val["height"], 512);
                assert_eq!(val["visibility"], "self");
                assert_eq!(val["expectedProfileVersion"], "v3");
                let resp = serde_json::json!({
                    "quarantineKey": "q/123.png",
                    "uploadUrl": format!("{base_for_server}/oss-upload"),
                    "requiredHeaders": {
                        "Content-Type": "image/png",
                        "x-oss-meta-test": "ok"
                    }
                })
                .to_string();
                write_http_response(&mut s, "200 OK", &resp).await;
            }
            {
                let (mut s, _) = listener.accept().await.unwrap();
                let (line, headers, body) = read_http_request(&mut s).await;
                assert!(line.starts_with("PUT /oss-upload "));
                assert!(headers.to_ascii_lowercase().contains("x-oss-meta-test: ok"));
                assert_eq!(body, expected_png_srv);
                write_http_response(&mut s, "200 OK", "").await;
            }
            {
                let (mut s, _) = listener.accept().await.unwrap();
                let (line, _, body) = read_http_request(&mut s).await;
                assert!(line.starts_with("POST /member/avatar/custom/commit "));
                let val: serde_json::Value = serde_json::from_slice(&body).unwrap();
                assert_eq!(val["quarantineKey"], "q/123.png");
                assert_eq!(val["checksumSha256"], expected_sha256_srv);
                assert_eq!(val["expectedProfileVersion"], "v3");
                write_http_response(
                    &mut s,
                    "200 OK",
                    r#"{"profileVersion":"v4","avatarRef":"custom:abc","read":{"signedGetUrl":"https://cdn.example/abc.png"}}"#,
                )
                .await;
            }
            // 4. 401 Unauthorized handling
            {
                let (mut s, _) = listener.accept().await.unwrap();
                let (_line, _, _) = read_http_request(&mut s).await;
                write_http_response(&mut s, "401 Unauthorized", r#"{"error":"unauthorized"}"#).await;
            }
        });

        let client = ZopcClient::new(base_url).expect("client");

        let auth = client
            .verify_otp("+86 138-0013-8000", "654321")
            .await
            .expect("verify_otp");
        assert!(auth.ok);
        assert_eq!(auth.token, "acc-1");
        assert_eq!(auth.refresh_token.as_deref(), Some("ref-1"));

        let agg = RankingDailyAggregate {
            local_day: "2026-12-14".to_string(),
            total_tokens: 12345,
            estimated_cost_micro_usd: 67890,
            pricing_version: PRICING_SNAPSHOT_VERSION.to_string(),
            app_version: APP_VERSION.to_string(),
            sampled_at_ms: 1_797_208_200_000,
            usage_digest: Some("ab".repeat(32)),
        };
        let identity_directory = TempDir::new().expect("identity tempdir");
        let identity = RankingDeviceIdentity::load_from_file(
            &identity_directory.path().join("ranking-device-id"),
        )
        .expect("ranking identity");
        for _ in 0..2 {
            client
                .upload_daily_usage(&agg, &identity, "acc-1")
                .await
                .expect("upload_daily_usage");
        }

        let avatar = client
            .upload_custom_avatar_png(&fake_png, 512, 512, "v3", "acc-1")
            .await
            .expect("upload_custom_avatar_png");
        assert_eq!(avatar.profile_version, "v4");
        assert_eq!(avatar.avatar_ref, "custom:abc");
        assert_eq!(
            avatar.avatar_url().as_deref(),
            Some("https://cdn.example/abc.png")
        );

        let err = client
            .get_my_ranking(RankingPeriod::Week, "expired")
            .await
            .expect_err("expected 401");
        assert!(err.is_unauthorized());

        // Invalid PNG magic rejected locally before network call
        let bad_png = client
            .upload_custom_avatar_png(b"not-a-png", 512, 512, "v4", "acc-1")
            .await
            .expect_err("expected invalid_image");
        assert!(matches!(bad_png, ZopcError::Server { status: 400, .. }));

        // Base64 PNG decoding with data-URL prefix
        let b64 = format!(
            "data:image/png;base64,{}",
            base64::Engine::encode(&base64::engine::general_purpose::STANDARD, &fake_png)
        );
        assert_eq!(ZopcClient::decode_png_base64(&b64).unwrap(), fake_png);

        server.await.expect("mock server clean exit");
    }

    #[tokio::test]
    async fn zopc_client_remaining_endpoints_contract() {
        let listener = TcpListener::bind("127.0.0.1:0").await.expect("bind");
        let addr = listener.local_addr().expect("local_addr");
        let base_url = format!("http://{addr}");

        let server = tokio::spawn(async move {
            // 1. send_otp
            {
                let (mut s, _) = listener.accept().await.unwrap();
                let (line, _, body) = read_http_request(&mut s).await;
                assert!(line.starts_with("POST /auth/otp/send "));
                let val: serde_json::Value = serde_json::from_slice(&body).unwrap();
                assert_eq!(val["phone"], "13900001111");
                write_http_response(&mut s, "200 OK", r#"{"ok":true,"retryAfterSeconds":60}"#).await;
            }
            // 2. special_login
            {
                let (mut s, _) = listener.accept().await.unwrap();
                let (line, _, body) = read_http_request(&mut s).await;
                assert!(line.starts_with("POST /auth/special "));
                let val: serde_json::Value = serde_json::from_slice(&body).unwrap();
                assert_eq!(val["code"], "OVERSEAS-123");
                write_http_response(&mut s, "200 OK", r#"{"ok":true,"token":"sp-tok"}"#).await;
            }
            // 3. refresh_token
            {
                let (mut s, _) = listener.accept().await.unwrap();
                let (line, _, body) = read_http_request(&mut s).await;
                assert!(line.starts_with("POST /tokenmini/auth/refresh "));
                let val: serde_json::Value = serde_json::from_slice(&body).unwrap();
                assert_eq!(val["refreshToken"], "ref-old");
                write_http_response(
                    &mut s,
                    "200 OK",
                    r#"{"ok":true,"accessToken":"acc-new","refreshToken":"ref-new","expiresIn":7200}"#,
                )
                .await;
            }
            // 4. get_rankings
            {
                let (mut s, _) = listener.accept().await.unwrap();
                let (line, _, _) = read_http_request(&mut s).await;
                assert!(line.starts_with("GET /tokenmini/rankings?metric=cost&period=month "));
                write_http_response(
                    &mut s,
                    "200 OK",
                    r#"{"metric":"cost","period":"month","periodStart":"2026-12-01","entries":[],"meEntry":null}"#,
                )
                .await;
            }
            // 5. set_privacy
            {
                let (mut s, _) = listener.accept().await.unwrap();
                let (line, _, body) = read_http_request(&mut s).await;
                assert!(line.starts_with("PATCH /tokenmini/me/privacy "));
                let val: serde_json::Value = serde_json::from_slice(&body).unwrap();
                assert_eq!(val["publicProfile"], false);
                write_http_response(&mut s, "200 OK", r#"{"ok":true}"#).await;
            }
            // 6. update_nickname
            {
                let (mut s, _) = listener.accept().await.unwrap();
                let (line, _, body) = read_http_request(&mut s).await;
                assert!(line.starts_with("POST /member/profile/nickname "));
                let val: serde_json::Value = serde_json::from_slice(&body).unwrap();
                assert_eq!(val["nickname"], "新昵称");
                write_http_response(&mut s, "200 OK", r#"{"ok":true,"nickname":"新昵称"}"#).await;
            }
            // 7. select_builtin_avatar
            {
                let (mut s, _) = listener.accept().await.unwrap();
                let (line, _, body) = read_http_request(&mut s).await;
                assert!(line.starts_with("POST /member/avatar/select-builtin "));
                let val: serde_json::Value = serde_json::from_slice(&body).unwrap();
                assert_eq!(val["avatarId"], "sym-prism");
                assert_eq!(val["visibility"], "self");
                assert_eq!(val["expectedProfileVersion"], "v1");
                assert!(val["idempotencyKey"].as_str().unwrap().starts_with("tm_"));
                write_http_response(
                    &mut s,
                    "200 OK",
                    r#"{"profileVersion":"v2","avatarRef":"builtin:sym-prism"}"#,
                )
                .await;
            }
            // 8. leave_ranking
            {
                let (mut s, _) = listener.accept().await.unwrap();
                let (line, _, _) = read_http_request(&mut s).await;
                assert!(line.starts_with("DELETE /tokenmini/me/ranking "));
                write_http_response(&mut s, "200 OK", r#"{"ok":true}"#).await;
            }
        });

        let client = ZopcClient::new(base_url).unwrap();
        let otp = client.send_otp("+86 13900001111").await.unwrap();
        assert_eq!(otp.retry_after_seconds, Some(60));

        let sp = client.special_login("OVERSEAS-123").await.unwrap();
        assert_eq!(sp.token, "sp-tok");

        let refreshed = client.refresh_token("ref-old").await.unwrap();
        assert_eq!(refreshed.access_token, "acc-new");
        assert_eq!(refreshed.refresh_token, "ref-new");

        let rankings = client
            .get_rankings(RankingMetric::Cost, RankingPeriod::Month, None)
            .await
            .unwrap();
        assert_eq!(rankings.metric, RankingMetric::Cost);

        client.set_privacy(false, "acc-new").await.unwrap();

        let nick = client.update_nickname("新昵称", "acc-new").await.unwrap();
        assert_eq!(nick.nickname.as_deref(), Some("新昵称"));

        let av = client
            .select_builtin_avatar("sym-prism", "v1", "acc-new")
            .await
            .unwrap();
        assert_eq!(av.profile_version, "v2");
        assert_eq!(av.avatar_ref, "builtin:sym-prism");

        client.leave_ranking("acc-new").await.unwrap();

        server.await.unwrap();
    }

    // ========================================================================
    // Release Feed Updater Tests
    // ========================================================================

    #[test]
    fn updater_semver_comparison_and_url_allowlist() {
        assert!(is_newer_version("0.18.1", "0.18.2"));
        assert!(is_newer_version("0.18.9", "0.18.10"));
        assert!(is_newer_version("0.18.2-beta.1", "0.18.2"));
        assert!(!is_newer_version("0.18.2", "0.18.2"));
        assert!(!is_newer_version("0.18.2", "0.18.1"));
        assert!(!is_newer_version("0.18.2", "0.18.2-beta.1"));

        assert!(is_allowed_external_url(
            "https://download.tokenmini.cc/releases/v0.18.2/TokenMini_0.18.2_x64-setup.exe"
        ));
        assert!(is_allowed_external_url("https://tokenmini.cc/zh/"));
        assert!(is_allowed_external_url(
            "https://github.com/ai798-Lab/TokenMini/releases/tag/v0.18.2"
        ));
        assert!(!is_allowed_external_url("http://download.tokenmini.cc/a.exe"));
        assert!(!is_allowed_external_url("https://evil.example.com/payload.exe"));
        assert!(!is_allowed_external_url("https://tokenmini.cc.evil.com/a.exe"));
    }

    #[tokio::test]
    async fn updater_fetches_release_json_and_picks_windows_installer() {
        let listener = TcpListener::bind("127.0.0.1:0").await.expect("bind");
        let addr = listener.local_addr().expect("addr");
        let server = tokio::spawn(async move {
            let (mut stream, _) = listener.accept().await.expect("accept");
            let (req_line, _, _) = read_http_request(&mut stream).await;
            assert!(req_line.starts_with("GET /release.json "));
            write_http_response(
                &mut stream,
                "200 OK",
                r#"{
                    "version": "0.18.2",
                    "build": 35,
                    "channel": "stable",
                    "download": "https://download.tokenmini.cc/releases/v0.18.2/TokenMini-0.18.2.dmg",
                    "sha256": "mac-sha",
                    "windows": {
                        "download": "https://download.tokenmini.cc/releases/v0.18.2/TokenMini_0.18.2_x64-setup.exe",
                        "sha256": "win-sha"
                    }
                }"#,
            )
            .await;
        });

        let feed_url = format!("http://{addr}/release.json");
        let res = check_for_update_from_url(&feed_url, "0.18.1", TargetPlatform::Windows)
            .await
            .expect("check update");
        assert!(res.update_available);
        assert_eq!(res.current_version, "0.18.1");
        assert_eq!(res.latest_version, "0.18.2");
        assert_eq!(
            res.download_url,
            "https://download.tokenmini.cc/releases/v0.18.2/TokenMini_0.18.2_x64-setup.exe"
        );
        assert_eq!(res.sha256.as_deref(), Some("win-sha"));
        assert_eq!(
            res.release_notes_url,
            "https://github.com/ai798-Lab/TokenMini/releases/tag/v0.18.2"
        );

        server.await.expect("server exit");
    }

    #[test]
    fn pricing_december_2026_helium_deepseek_1214_minimax_m31_and_auto_review() {
        let helium = lookup_pricing("gemini-helium-xhigh").expect("gemini-helium-xhigh");
        assert!(approx_eq(helium.input_per_mtok, 1.5));
        assert!(approx_eq(helium.output_per_mtok, 7.5));
        assert!(approx_eq(helium.cache_read_per_mtok, 0.075));
        assert_eq!(lookup_pricing("gemini-4-helium-high"), Some(helium));

        let ds = lookup_pricing("deepseek-v4.1-flash-1214").expect("deepseek-v4.1-flash-1214");
        assert!(approx_eq(ds.input_per_mtok, 0.3));
        assert!(approx_eq(ds.output_per_mtok, 1.2));
        assert!(approx_eq(ds.cache_read_per_mtok, 0.006));

        let m31 = lookup_pricing("minimax/MiniMax-M3.1-Flash").expect("minimax-m3.1-flash");
        assert!(approx_eq(m31.input_per_mtok, 0.15));
        assert!(approx_eq(m31.output_per_mtok, 0.6));
        assert!(approx_eq(m31.cache_read_per_mtok, 0.015));

        let ar = lookup_pricing("codex-auto-review").expect("codex-auto-review");
        assert!(approx_eq(ar.input_per_mtok, 0.2));
        assert!(approx_eq(ar.output_per_mtok, 1.2));
        assert!(approx_eq(ar.cache_read_per_mtok, 0.02));
    }

    #[test]
    fn pricing_december_2026_claude_5_6_and_gemini_helium_tiered() {
        let opus = lookup_pricing("anthropic/claude-opus-5-6").expect("claude-opus-5-6");
        assert!(approx_eq(opus.input_per_mtok, 4.0));
        assert!(approx_eq(opus.output_per_mtok, 20.0));
        assert!(approx_eq(opus.cache_write_per_mtok, 5.0));
        assert_eq!(opus.cache_write_1h_per_mtok, Some(8.0));
        assert!(approx_eq(opus.cache_read_per_mtok, 0.2));
        assert!(approx_eq(fast_multiplier("claude-opus-5-6"), 2.0));
        assert!(approx_eq(fast_multiplier("claude-opus-5.6"), 2.0));
        assert_eq!(lookup_pricing("claude-opus-5.6"), Some(opus.clone()));
        assert_eq!(lookup_pricing("claude-opus-5-6[1m]"), Some(opus.clone()));
        assert_eq!(lookup_pricing("claude-opus-5-6-xhigh"), Some(opus));
        assert!(lookup_pricing("claude-opus-5-6-turbo").is_none());

        let sonnet = lookup_pricing("claude-sonnet-5-6").expect("claude-sonnet-5-6");
        assert!(approx_eq(sonnet.input_per_mtok, 2.0));
        assert!(approx_eq(sonnet.output_per_mtok, 10.0));
        assert!(approx_eq(sonnet.cache_write_per_mtok, 2.5));
        assert_eq!(sonnet.cache_write_1h_per_mtok, Some(4.0));
        assert!(approx_eq(sonnet.cache_read_per_mtok, 0.1));
        assert!(approx_eq(fast_multiplier("claude-sonnet-5-6"), 1.0));
        assert_eq!(lookup_pricing("claude-sonnet-5.6"), Some(sonnet.clone()));
        assert_eq!(lookup_pricing("claude-sonnet-5-6-high"), Some(sonnet));
        assert!(lookup_pricing("claude-sonnet-5-6-turbo").is_none());

        let helium = lookup_pricing("gemini-helium-tiered-high").expect("gemini-helium-tiered-high");
        assert!(approx_eq(helium.input_per_mtok, 1.5));
        assert!(approx_eq(helium.output_per_mtok, 7.5));
        assert!(approx_eq(helium.cache_write_per_mtok, 0.0));
        assert!(approx_eq(helium.cache_read_per_mtok, 0.075));
        assert_eq!(lookup_pricing("gemini-4-helium-tiered-xhigh"), Some(helium));
        assert!(lookup_pricing("gemini-helium-ultra").is_none());
    }
}
