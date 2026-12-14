//! Async HTTP client for ZOPC FC authentication, profile/avatar management, and TokenMini leaderboards.

use crate::scanner::{RankingDailyAggregate, APP_VERSION};
use base64::Engine;
use reqwest::header::{HeaderMap, HeaderName, HeaderValue, ACCEPT, AUTHORIZATION, CONTENT_TYPE};
use serde::{de::DeserializeOwned, Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::collections::HashMap;
use std::str::FromStr;
use std::time::Duration;
use thiserror::Error;
use uuid::Uuid;

/// Default ZOPC FC API base URL.
pub const DEFAULT_ZOPC_API_BASE: &str = "https://zopc-paywall-furjraqgon.cn-beijing.fcapp.run";

/// Maximum accepted custom avatar upload size (4 MiB, matching ZOPC backend).
pub const MAX_CUSTOM_AVATAR_BYTES: usize = 4 * 1024 * 1024;

/// Errors returned by `ZopcClient`.
#[derive(Debug, Error)]
pub enum ZopcError {
    #[error("invalid configuration: {0}")]
    Configuration(String),
    #[error("登录已过期，请重新登录 ZOPC 账号")]
    Unauthorized,
    #[error("network error: {0}")]
    Network(#[from] reqwest::Error),
    #[error("invalid response: {0}")]
    InvalidResponse(String),
    #[error("{message}")]
    Server {
        status: u16,
        code: Option<String>,
        message: String,
    },
}

impl ZopcError {
    /// Returns `true` when the server rejected the bearer/refresh token with HTTP 401.
    pub fn is_unauthorized(&self) -> bool {
        matches!(self, Self::Unauthorized)
    }
}

/// Leaderboard metric selector.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum RankingMetric {
    Tokens,
    Cost,
}

impl RankingMetric {
    pub fn as_str(&self) -> &'static str {
        match self {
            Self::Tokens => "tokens",
            Self::Cost => "cost",
        }
    }
}

impl FromStr for RankingMetric {
    type Err = ZopcError;

    fn from_str(s: &str) -> Result<Self, Self::Err> {
        match s.trim().to_ascii_lowercase().as_str() {
            "tokens" => Ok(Self::Tokens),
            "cost" => Ok(Self::Cost),
            other => Err(ZopcError::Configuration(format!(
                "unsupported ranking metric: {other}"
            ))),
        }
    }
}

/// Leaderboard period selector.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum RankingPeriod {
    Day,
    Week,
    Month,
}

impl RankingPeriod {
    pub fn as_str(&self) -> &'static str {
        match self {
            Self::Day => "day",
            Self::Week => "week",
            Self::Month => "month",
        }
    }
}

impl FromStr for RankingPeriod {
    type Err = ZopcError;

    fn from_str(s: &str) -> Result<Self, Self::Err> {
        match s.trim().to_ascii_lowercase().as_str() {
            "day" => Ok(Self::Day),
            "week" => Ok(Self::Week),
            "month" => Ok(Self::Month),
            other => Err(ZopcError::Configuration(format!(
                "unsupported ranking period: {other}"
            ))),
        }
    }
}

/// Single row on the TokenMini leaderboard.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RankingEntry {
    pub rank: i64,
    #[serde(default)]
    pub user_id: Option<String>,
    pub name: String,
    #[serde(default)]
    pub display_id: Option<String>,
    #[serde(default)]
    pub member_code: Option<String>,
    #[serde(default)]
    pub is_member: bool,
    #[serde(default)]
    pub avatar_ref: Option<String>,
    #[serde(default)]
    pub avatar_url: Option<String>,
    #[serde(default)]
    pub is_masked: bool,
    #[serde(default)]
    pub is_me: bool,
    pub value: i64,
    #[serde(default)]
    pub tokens: i64,
    #[serde(default)]
    pub cost_micro_usd: i64,
}

/// Response from `GET /tokenmini/rankings`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RankingListResponse {
    pub metric: RankingMetric,
    pub period: String,
    pub period_start: String,
    pub entries: Vec<RankingEntry>,
    #[serde(default)]
    pub me_entry: Option<RankingEntry>,
}

fn default_avatar_profile_version() -> String {
    "v0".to_string()
}

fn default_display_mode() -> String {
    "public".to_string()
}

fn default_true() -> bool {
    true
}

/// Authenticated user's ZOPC + TokenMini profile.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RankingProfile {
    pub id: String,
    #[serde(default)]
    pub display_id: String,
    #[serde(default)]
    pub member_code: Option<String>,
    #[serde(default)]
    pub is_member: bool,
    pub nickname: String,
    #[serde(default)]
    pub avatar_ref: Option<String>,
    #[serde(default)]
    pub avatar_url: Option<String>,
    #[serde(default = "default_avatar_profile_version")]
    pub avatar_profile_version: String,
    #[serde(default = "default_display_mode")]
    pub display_mode: String,
    #[serde(default = "default_true")]
    pub public_profile: bool,
    #[serde(default)]
    pub joined_at: String,
}

impl RankingProfile {
    /// Normalize fallback fields (`display_id`, `is_member`, `display_mode`) after deserialization.
    pub fn normalize(&mut self) {
        if self.display_id.is_empty() {
            self.display_id = self
                .member_code
                .clone()
                .unwrap_or_else(|| self.id.clone());
        }
        if !self.is_member && self.member_code.is_some() {
            self.is_member = true;
        }
        if self.display_mode.is_empty() {
            self.display_mode = if self.public_profile {
                "public".to_string()
            } else {
                "masked".to_string()
            };
        }
    }
}

/// User standing in a single metric (`tokens` or `cost`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RankingStanding {
    #[serde(default)]
    pub rank: Option<i64>,
    pub value: i64,
}

/// Response from `GET /tokenmini/rankings/me`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RankingMeResponse {
    pub profile: RankingProfile,
    #[serde(default)]
    pub period: Option<String>,
    pub period_start: String,
    pub tokens: RankingStanding,
    pub cost: RankingStanding,
}

/// Response from `POST /auth/otp/send`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct OtpSendResponse {
    pub ok: bool,
    #[serde(default)]
    pub retry_after_seconds: Option<u64>,
}

/// Response from `POST /auth/otp/verify`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct OtpVerifyResponse {
    pub ok: bool,
    pub token: String,
    #[serde(default)]
    pub refresh_token: Option<String>,
    #[serde(default)]
    pub expires_in: Option<i64>,
}

/// Response from `POST /auth/special`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SpecialLoginResponse {
    pub ok: bool,
    pub token: String,
}

/// Response from `POST /tokenmini/auth/refresh`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RefreshTokenResponse {
    #[serde(default)]
    pub ok: Option<bool>,
    pub access_token: String,
    pub refresh_token: String,
    pub expires_in: i64,
}

/// Response from `POST /member/profile/nickname`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct NicknameUpdateResponse {
    pub ok: bool,
    #[serde(default)]
    pub nickname: Option<String>,
}

/// Signed read URL info for custom avatars.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct AvatarReadInfo {
    pub signed_get_url: String,
}

/// Result returned by built-in avatar selection and custom avatar commit endpoints.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct AvatarMutationResult {
    pub profile_version: String,
    pub avatar_ref: String,
    #[serde(default)]
    pub read: Option<AvatarReadInfo>,
}

impl AvatarMutationResult {
    pub fn avatar_url(&self) -> Option<String> {
        self.read.as_ref().map(|r| r.signed_get_url.clone())
    }
}

// ---- Wire request/response helpers ----

#[derive(Serialize)]
struct SendOtpBody<'a> {
    phone: &'a str,
}

#[derive(Serialize)]
struct VerifyOtpBody<'a> {
    phone: &'a str,
    code: &'a str,
    client: &'static str,
}

#[derive(Serialize)]
struct SpecialLoginBody<'a> {
    code: &'a str,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct RefreshTokenBody<'a> {
    refresh_token: &'a str,
}

#[derive(Serialize)]
struct DailyUsageUploadBody<'a> {
    local_day: &'a str,
    total_tokens: i64,
    estimated_cost_micro_usd: i64,
    pricing_version: &'a str,
    app_version: &'a str,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct PrivacyBody {
    public_profile: bool,
}

#[derive(Serialize)]
struct NicknameBody<'a> {
    nickname: &'a str,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct SelectBuiltinAvatarBody<'a> {
    avatar_id: &'a str,
    visibility: &'static str,
    idempotency_key: &'a str,
    expected_profile_version: &'a str,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct AvatarUploadIntentBody<'a> {
    checksum_sha256: &'a str,
    size: usize,
    mime: &'static str,
    width: u32,
    height: u32,
    visibility: &'static str,
    idempotency_key: &'a str,
    expected_profile_version: &'a str,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct AvatarUploadIntentResponse {
    quarantine_key: String,
    upload_url: String,
    #[serde(default)]
    required_headers: HashMap<String, String>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct AvatarCustomCommitBody<'a> {
    quarantine_key: &'a str,
    checksum_sha256: &'a str,
    size: usize,
    mime: &'static str,
    width: u32,
    height: u32,
    visibility: &'static str,
    idempotency_key: &'a str,
    expected_profile_version: &'a str,
}

#[derive(Deserialize)]
struct ZopcErrorBody {
    error: Option<String>,
    code: Option<String>,
    message: Option<String>,
}

/// Async client for the ZOPC FC backend (`fc/zopc-paywall`).
#[derive(Debug, Clone)]
pub struct ZopcClient {
    base_url: String,
    http: reqwest::Client,
}

impl ZopcClient {
    /// Construct a new client pointing at `base_url`.
    pub fn new(base_url: impl Into<String>) -> Result<Self, ZopcError> {
        let trimmed = base_url.into().trim().trim_end_matches('/').to_string();
        if trimmed.is_empty()
            || (!trimmed.starts_with("https://") && !trimmed.starts_with("http://"))
        {
            return Err(ZopcError::Configuration(format!(
                "invalid ZOPC API base URL: {trimmed}"
            )));
        }

        let http = reqwest::Client::builder()
            .connect_timeout(Duration::from_secs(10))
            .timeout(Duration::from_secs(30))
            .user_agent(format!("TokenMini/{APP_VERSION}"))
            .build()
            .map_err(ZopcError::Network)?;

        Ok(Self {
            base_url: trimmed,
            http,
        })
    }

    /// Construct a client from `TOKENMINI_ZOPC_API_BASE` or `DEFAULT_ZOPC_API_BASE`.
    pub fn from_env() -> Result<Self, ZopcError> {
        let base = std::env::var("TOKENMINI_ZOPC_API_BASE")
            .ok()
            .map(|v| v.trim().to_string())
            .filter(|v| !v.is_empty())
            .unwrap_or_else(|| DEFAULT_ZOPC_API_BASE.to_string());
        Self::new(base)
    }

    pub fn base_url(&self) -> &str {
        &self.base_url
    }

    /// Normalize a phone input string (strips non-digits; strips leading `86` on 13-digit China numbers).
    pub fn normalize_phone(raw: &str) -> String {
        let digits: String = raw.chars().filter(|c| c.is_ascii_digit()).collect();
        if digits.len() == 13 && digits.starts_with("86") {
            digits[2..].to_string()
        } else {
            digits
        }
    }

    /// Decode a PNG base64 string (with or without a `data:image/png;base64,` data-URL prefix).
    pub fn decode_png_base64(png_base64: &str) -> Result<Vec<u8>, ZopcError> {
        let trimmed = png_base64.trim();
        let payload = trimmed
            .split_once("base64,")
            .map(|(_, rest)| rest.trim())
            .unwrap_or(trimmed);
        base64::engine::general_purpose::STANDARD
            .decode(payload)
            .map_err(|e| ZopcError::InvalidResponse(format!("invalid base64 png: {e}")))
    }

    /// `POST /auth/otp/send`
    pub async fn send_otp(&self, phone: &str) -> Result<OtpSendResponse, ZopcError> {
        let normalized = Self::normalize_phone(phone);
        self.post_json("/auth/otp/send", &SendOtpBody { phone: &normalized }, None)
            .await
    }

    /// `POST /auth/otp/verify` with `client: "tokenmini"`.
    pub async fn verify_otp(&self, phone: &str, code: &str) -> Result<OtpVerifyResponse, ZopcError> {
        let normalized = Self::normalize_phone(phone);
        self.post_json(
            "/auth/otp/verify",
            &VerifyOtpBody {
                phone: &normalized,
                code: code.trim(),
                client: "tokenmini",
            },
            None,
        )
        .await
    }

    /// `POST /auth/special`
    pub async fn special_login(&self, code: &str) -> Result<SpecialLoginResponse, ZopcError> {
        self.post_json(
            "/auth/special",
            &SpecialLoginBody { code: code.trim() },
            None,
        )
        .await
    }

    /// `POST /tokenmini/auth/refresh`
    pub async fn refresh_token(
        &self,
        refresh_token: &str,
    ) -> Result<RefreshTokenResponse, ZopcError> {
        self.post_json(
            "/tokenmini/auth/refresh",
            &RefreshTokenBody { refresh_token },
            None,
        )
        .await
    }

    /// `GET /tokenmini/rankings?metric=...&period=...`
    pub async fn get_rankings(
        &self,
        metric: RankingMetric,
        period: RankingPeriod,
        access_token: Option<&str>,
    ) -> Result<RankingListResponse, ZopcError> {
        let url = format!("{}/tokenmini/rankings", self.base_url);
        let mut req = self
            .http
            .get(url)
            .query(&[("metric", metric.as_str()), ("period", period.as_str())])
            .header(ACCEPT, "application/json");
        if let Some(tok) = access_token {
            req = req.header(AUTHORIZATION, format!("Bearer {tok}"));
        }
        let resp = req.send().await?;
        parse_json_response(resp).await
    }

    /// `GET /tokenmini/rankings/me?period=...`
    pub async fn get_my_ranking(
        &self,
        period: RankingPeriod,
        access_token: &str,
    ) -> Result<RankingMeResponse, ZopcError> {
        let url = format!("{}/tokenmini/rankings/me", self.base_url);
        let resp = self
            .http
            .get(url)
            .query(&[("period", period.as_str())])
            .header(ACCEPT, "application/json")
            .header(AUTHORIZATION, format!("Bearer {access_token}"))
            .send()
            .await?;
        let mut parsed: RankingMeResponse = parse_json_response(resp).await?;
        parsed.profile.normalize();
        Ok(parsed)
    }

    /// `PUT /tokenmini/me/daily-usage` (serializes snake_case wire body required by FC backend).
    pub async fn upload_daily_usage(
        &self,
        aggregate: &RankingDailyAggregate,
        access_token: &str,
    ) -> Result<(), ZopcError> {
        let url = format!("{}/tokenmini/me/daily-usage", self.base_url);
        let body = DailyUsageUploadBody {
            local_day: &aggregate.local_day,
            total_tokens: aggregate.total_tokens,
            estimated_cost_micro_usd: aggregate.estimated_cost_micro_usd,
            pricing_version: &aggregate.pricing_version,
            app_version: &aggregate.app_version,
        };
        let resp = self
            .http
            .put(url)
            .header(ACCEPT, "application/json")
            .header(AUTHORIZATION, format!("Bearer {access_token}"))
            .json(&body)
            .send()
            .await?;
        check_empty_response(resp).await
    }

    /// `PATCH /tokenmini/me/privacy`
    pub async fn set_privacy(
        &self,
        public_profile: bool,
        access_token: &str,
    ) -> Result<(), ZopcError> {
        let url = format!("{}/tokenmini/me/privacy", self.base_url);
        let resp = self
            .http
            .patch(url)
            .header(ACCEPT, "application/json")
            .header(AUTHORIZATION, format!("Bearer {access_token}"))
            .json(&PrivacyBody { public_profile })
            .send()
            .await?;
        check_empty_response(resp).await
    }

    /// `DELETE /tokenmini/me/ranking`
    pub async fn leave_ranking(&self, access_token: &str) -> Result<(), ZopcError> {
        let url = format!("{}/tokenmini/me/ranking", self.base_url);
        let resp = self
            .http
            .delete(url)
            .header(ACCEPT, "application/json")
            .header(AUTHORIZATION, format!("Bearer {access_token}"))
            .send()
            .await?;
        check_empty_response(resp).await
    }

    /// `POST /member/profile/nickname`
    pub async fn update_nickname(
        &self,
        nickname: &str,
        access_token: &str,
    ) -> Result<NicknameUpdateResponse, ZopcError> {
        self.post_json(
            "/member/profile/nickname",
            &NicknameBody { nickname },
            Some(access_token),
        )
        .await
    }

    /// `POST /member/avatar/select-builtin`
    pub async fn select_builtin_avatar(
        &self,
        avatar_id: &str,
        expected_profile_version: &str,
        access_token: &str,
    ) -> Result<AvatarMutationResult, ZopcError> {
        let idempotency_key = make_idempotency_key();
        self.post_json(
            "/member/avatar/select-builtin",
            &SelectBuiltinAvatarBody {
                avatar_id,
                visibility: "self",
                idempotency_key: &idempotency_key,
                expected_profile_version,
            },
            Some(access_token),
        )
        .await
    }

    /// 3-step custom PNG avatar upload:
    /// 1. `POST /member/avatar/upload-intent` (with lowercase 64-hex SHA-256)
    /// 2. `PUT <uploadUrl>` to OSS with all `requiredHeaders`
    /// 3. `POST /member/avatar/custom/commit`
    pub async fn upload_custom_avatar_png(
        &self,
        png_bytes: &[u8],
        width: u32,
        height: u32,
        expected_profile_version: &str,
        access_token: &str,
    ) -> Result<AvatarMutationResult, ZopcError> {
        if png_bytes.is_empty() {
            return Err(ZopcError::Server {
                status: 400,
                code: Some("invalid_image".to_string()),
                message: friendly_error(Some("invalid_image")),
            });
        }
        if png_bytes.len() > MAX_CUSTOM_AVATAR_BYTES {
            return Err(ZopcError::Server {
                status: 413,
                code: Some("upload_too_large".to_string()),
                message: friendly_error(Some("upload_too_large")),
            });
        }
        // Validate PNG signature (`89 50 4E 47 0D 0A 1A 0A`).
        const PNG_MAGIC: [u8; 8] = [0x89, b'P', b'N', b'G', 0x0D, 0x0A, 0x1A, 0x0A];
        if png_bytes.len() < PNG_MAGIC.len() || png_bytes[..8] != PNG_MAGIC {
            return Err(ZopcError::Server {
                status: 400,
                code: Some("invalid_image".to_string()),
                message: friendly_error(Some("invalid_image")),
            });
        }

        let checksum_sha256 = sha256_hex_lowercase(png_bytes);
        let idempotency_key = make_idempotency_key();

        // Step 1: upload-intent
        let intent: AvatarUploadIntentResponse = self
            .post_json(
                "/member/avatar/upload-intent",
                &AvatarUploadIntentBody {
                    checksum_sha256: &checksum_sha256,
                    size: png_bytes.len(),
                    mime: "image/png",
                    width,
                    height,
                    visibility: "self",
                    idempotency_key: &idempotency_key,
                    expected_profile_version,
                },
                Some(access_token),
            )
            .await?;

        // Step 2: PUT raw PNG bytes to OSS with required headers
        let mut headers = HeaderMap::new();
        for (k, v) in &intent.required_headers {
            let name = HeaderName::from_bytes(k.as_bytes()).map_err(|e| {
                ZopcError::InvalidResponse(format!("invalid OSS header name `{k}`: {e}"))
            })?;
            let val = HeaderValue::from_str(v).map_err(|e| {
                ZopcError::InvalidResponse(format!("invalid OSS header value for `{k}`: {e}"))
            })?;
            headers.insert(name, val);
        }
        if !headers.contains_key(CONTENT_TYPE) {
            headers.insert(CONTENT_TYPE, HeaderValue::from_static("image/png"));
        }

        let put_resp = self
            .http
            .put(&intent.upload_url)
            .headers(headers)
            .body(png_bytes.to_vec())
            .send()
            .await?;
        if !put_resp.status().is_success() {
            return Err(ZopcError::Server {
                status: put_resp.status().as_u16(),
                code: Some("avatar_upload_failed".to_string()),
                message: "头像上传失败，请重试".to_string(),
            });
        }

        // Step 3: commit
        self.post_json(
            "/member/avatar/custom/commit",
            &AvatarCustomCommitBody {
                quarantine_key: &intent.quarantine_key,
                checksum_sha256: &checksum_sha256,
                size: png_bytes.len(),
                mime: "image/png",
                width,
                height,
                visibility: "self",
                idempotency_key: &idempotency_key,
                expected_profile_version,
            },
            Some(access_token),
        )
        .await
    }

    async fn post_json<Req: Serialize, Resp: DeserializeOwned>(
        &self,
        path: &str,
        body: &Req,
        access_token: Option<&str>,
    ) -> Result<Resp, ZopcError> {
        let url = format!("{}{}", self.base_url, path);
        let mut req = self
            .http
            .post(url)
            .header(ACCEPT, "application/json")
            .json(body);
        if let Some(tok) = access_token {
            req = req.header(AUTHORIZATION, format!("Bearer {tok}"));
        }
        let resp = req.send().await?;
        parse_json_response(resp).await
    }
}

async fn parse_json_response<T: DeserializeOwned>(resp: reqwest::Response) -> Result<T, ZopcError> {
    let status = resp.status();
    if status.as_u16() == 401 {
        return Err(ZopcError::Unauthorized);
    }
    let bytes = resp.bytes().await?;
    if !status.is_success() {
        return Err(decode_server_error(status.as_u16(), &bytes));
    }
    serde_json::from_slice(&bytes)
        .map_err(|e| ZopcError::InvalidResponse(format!("failed to decode JSON response: {e}")))
}

async fn check_empty_response(resp: reqwest::Response) -> Result<(), ZopcError> {
    let status = resp.status();
    if status.as_u16() == 401 {
        return Err(ZopcError::Unauthorized);
    }
    if !status.is_success() {
        let bytes = resp.bytes().await?;
        return Err(decode_server_error(status.as_u16(), &bytes));
    }
    Ok(())
}

fn decode_server_error(status: u16, bytes: &[u8]) -> ZopcError {
    let body = serde_json::from_slice::<ZopcErrorBody>(bytes).ok();
    let code = body
        .as_ref()
        .and_then(|b| b.error.clone().or_else(|| b.code.clone()));
    let raw_msg = code
        .as_deref()
        .or_else(|| body.as_ref().and_then(|b| b.message.as_deref()));
    ZopcError::Server {
        status,
        code: code.clone(),
        message: friendly_error(raw_msg),
    }
}

fn friendly_error(code: Option<&str>) -> String {
    match code {
        Some("invalid_phone") => "请输入有效的 11 位中国大陆手机号".to_string(),
        Some("invalid_code") => "验证码错误或已过期，请重新输入".to_string(),
        Some("too_many_attempts" | "rate_limited") => "操作过于频繁，请稍后再试".to_string(),
        Some("invalid_nickname") => "昵称长度需为 1 至 24 字且不含换行等控制字符".to_string(),
        Some("invalid_builtin_avatar" | "builtin_manifest_unavailable") => {
            "所选内置头像暂不可用，请刷新后重试".to_string()
        }
        Some("profile_conflict") => "资料版本已更新，请重试一次".to_string(),
        Some("upload_too_large") => "头像文件超过 4 MB 上限".to_string(),
        Some("invalid_image") => "图片格式不受支持，请选择 PNG 或 JPG".to_string(),
        Some("tokenmini_rankings_unavailable" | "tokenmini_unavailable") => {
            "排行榜服务正在维护中，本地监控不受影响".to_string()
        }
        Some(other) if !other.is_empty() => other.to_string(),
        _ => "服务暂时不可用，请稍后重试".to_string(),
    }
}

fn make_idempotency_key() -> String {
    format!("tm_{}", Uuid::new_v4().simple())
}

pub(crate) fn sha256_hex_lowercase(bytes: &[u8]) -> String {
    let mut hasher = Sha256::new();
    hasher.update(bytes);
    hex::encode(hasher.finalize())
}
