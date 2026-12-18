//! Lightweight release feed checker backed by `https://tokenmini.cc/release.json`.
//!
//! Reads the official release manifest (shared by macOS and Windows downloads),
//! performs strict SemVer comparison against [`APP_VERSION`], and enforces an
//! HTTPS allowlist on all outbound download and release-notes links.

use std::cmp::Ordering;
use std::time::Duration;

use chrono::Utc;
use reqwest::Client;
use serde::{Deserialize, Serialize};
use thiserror::Error;

use crate::scanner::APP_VERSION;

pub const DEFAULT_RELEASE_FEED_URL: &str = "https://tokenmini.cc/release.json";
pub const DEFAULT_FALLBACK_DOWNLOAD_URL: &str = "https://tokenmini.cc/zh/";
const GITHUB_RELEASES_BASE: &str = "https://github.com/ai798-Lab/TokenMini/releases/tag/v";

#[derive(Debug, Error)]
pub enum UpdaterError {
    #[error("无法初始化更新检查客户端: {0}")]
    HttpInit(String),
    #[error("检查更新请求失败: {0}")]
    Network(String),
    #[error("更新清单响应异常 (HTTP {0})")]
    HttpStatus(u16),
    #[error("解析更新清单失败: {0}")]
    InvalidManifest(String),
}

#[derive(Debug, Clone, Deserialize)]
pub struct PlatformReleaseAsset {
    pub download: String,
    pub sha256: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct ReleaseManifest {
    pub version: String,
    pub build: Option<u64>,
    pub channel: Option<String>,
    pub download: Option<String>,
    pub sha256: Option<String>,
    pub windows: Option<PlatformReleaseAsset>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct UpdateCheckResult {
    pub current_version: String,
    pub latest_version: String,
    pub update_available: bool,
    pub download_url: String,
    pub sha256: Option<String>,
    pub release_notes_url: String,
    pub checked_at_ms: i64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TargetPlatform {
    Windows,
    MacOS,
    Other,
}

impl TargetPlatform {
    pub fn current() -> Self {
        if cfg!(target_os = "windows") {
            Self::Windows
        } else if cfg!(target_os = "macos") {
            Self::MacOS
        } else {
            Self::Other
        }
    }
}

/// Only allow trusted official HTTPS destinations for update downloads and release notes.
pub fn is_allowed_external_url(url: &str) -> bool {
    let trimmed = url.trim();
    const ALLOWED_PREFIXES: &[&str] = &[
        "https://tokenmini.cc",
        "https://download.tokenmini.cc/",
        "https://github.com/ai798-Lab/TokenMini",
    ];
    ALLOWED_PREFIXES.iter().any(|prefix| {
        if let Some(rest) = trimmed.strip_prefix(prefix) {
            prefix.ends_with('/') || rest.is_empty() || rest.starts_with('/') || rest.starts_with('?')
        } else {
            false
        }
    })
}

fn parse_semver(raw: &str) -> Option<(Vec<u64>, Option<String>)> {
    let trimmed = raw.trim().trim_start_matches(['v', 'V']);
    if trimmed.is_empty() {
        return None;
    }
    let without_build = trimmed.split('+').next().unwrap_or(trimmed);
    let (core, pre) = match without_build.split_once('-') {
        Some((c, p)) => (c, Some(p.to_string())),
        None => (without_build, None),
    };
    let mut parts = Vec::new();
    for seg in core.split('.') {
        if seg.is_empty() || !seg.chars().all(|c| c.is_ascii_digit()) {
            return None;
        }
        parts.push(seg.parse::<u64>().ok()?);
    }
    if parts.is_empty() {
        return None;
    }
    Some((parts, pre))
}

/// Compare two SemVer strings (`0.18.1` vs `0.18.2`, `0.18.2-beta.1` < `0.18.2`).
pub fn compare_versions(a: &str, b: &str) -> Option<Ordering> {
    let (pa, pre_a) = parse_semver(a)?;
    let (pb, pre_b) = parse_semver(b)?;
    let max_len = pa.len().max(pb.len());
    for i in 0..max_len {
        let va = *pa.get(i).unwrap_or(&0);
        let vb = *pb.get(i).unwrap_or(&0);
        match va.cmp(&vb) {
            Ordering::Equal => continue,
            ord => return Some(ord),
        }
    }
    Some(match (pre_a, pre_b) {
        (None, None) => Ordering::Equal,
        (Some(_), None) => Ordering::Less,
        (None, Some(_)) => Ordering::Greater,
        (Some(sa), Some(sb)) => sa.cmp(&sb),
    })
}

pub fn is_newer_version(current: &str, latest: &str) -> bool {
    matches!(compare_versions(current, latest), Some(Ordering::Less))
}

pub fn evaluate_manifest(
    manifest: &ReleaseManifest,
    current_version: &str,
    platform: TargetPlatform,
    checked_at_ms: i64,
) -> UpdateCheckResult {
    let latest_version = manifest.version.trim().trim_start_matches(['v', 'V']).to_string();
    let update_available = is_newer_version(current_version, &latest_version);

    let (raw_download, sha256) = match platform {
        TargetPlatform::Windows => match manifest.windows.as_ref() {
            Some(win) if !win.download.trim().is_empty() => {
                (win.download.trim().to_string(), win.sha256.clone())
            }
            _ => (DEFAULT_FALLBACK_DOWNLOAD_URL.to_string(), None),
        },
        TargetPlatform::MacOS | TargetPlatform::Other => match manifest.download.as_ref() {
            Some(dl) if !dl.trim().is_empty() => (dl.trim().to_string(), manifest.sha256.clone()),
            _ => (DEFAULT_FALLBACK_DOWNLOAD_URL.to_string(), None),
        },
    };

    let download_url = if is_allowed_external_url(&raw_download) {
        raw_download
    } else {
        DEFAULT_FALLBACK_DOWNLOAD_URL.to_string()
    };

    let release_notes_url = format!("{GITHUB_RELEASES_BASE}{latest_version}");

    UpdateCheckResult {
        current_version: current_version.trim().trim_start_matches(['v', 'V']).to_string(),
        latest_version,
        update_available,
        download_url,
        sha256,
        release_notes_url,
        checked_at_ms,
    }
}

pub fn release_feed_url_from_env() -> String {
    std::env::var("TOKENMINI_RELEASE_FEED_URL")
        .ok()
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| DEFAULT_RELEASE_FEED_URL.to_string())
}

pub async fn check_for_update_from_url(
    feed_url: &str,
    current_version: &str,
    platform: TargetPlatform,
) -> Result<UpdateCheckResult, UpdaterError> {
    let client = Client::builder()
        .timeout(Duration::from_secs(8))
        .user_agent(format!("TokenMini/{APP_VERSION}"))
        .build()
        .map_err(|e| UpdaterError::HttpInit(e.to_string()))?;

    let resp = client
        .get(feed_url)
        .header("Accept", "application/json")
        .send()
        .await
        .map_err(|e| UpdaterError::Network(e.to_string()))?;

    let status = resp.status();
    if !status.is_success() {
        return Err(UpdaterError::HttpStatus(status.as_u16()));
    }

    let manifest: ReleaseManifest = resp
        .json()
        .await
        .map_err(|e| UpdaterError::InvalidManifest(e.to_string()))?;

    if parse_semver(&manifest.version).is_none() {
        return Err(UpdaterError::InvalidManifest(format!(
            "非法版本号: {}",
            manifest.version
        )));
    }

    Ok(evaluate_manifest(
        &manifest,
        current_version,
        platform,
        Utc::now().timestamp_millis(),
    ))
}

pub async fn check_for_update() -> Result<UpdateCheckResult, UpdaterError> {
    let url = release_feed_url_from_env();
    check_for_update_from_url(&url, APP_VERSION, TargetPlatform::current()).await
}
