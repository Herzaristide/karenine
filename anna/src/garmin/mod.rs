//! The Garmin account: where the « Santé » tab reads the watch's data
//! (health.rs).
//!
//!   anna garmin status       → {"ok":true,"connected":…,"name":…,"displayName":…}
//!   anna garmin login        → signs in; reads its answers on stdin, one JSON
//!                              line each: {"email":…,"password":…}, then
//!                              {"code":…} if Garmin asks for one (it prints
//!                              {"state":"mfa"} first). Last line: the result.
//!   anna garmin disconnect   → the tokens forgotten
//!   anna garmin health <day> → the day's figures (health.rs)
//!   anna garmin activity <id> → one activity's curves (activity.rs)
//!
//! `anna agenda` also shows the activities and the planned workouts, in a
//! read-only « Garmin » calendar (agenda.rs).
//!
//! Garmin has no API open to a person: this is the one its own mobile app
//! uses, unofficial — the flow the `garth` library documented. Signing in
//! goes through Garmin's SSO pages (an embedded login form: its CSRF token,
//! then the email and password, then the two-step code if the account has
//! one), which give a ticket; the ticket is traded, with OAuth 1 requests
//! signed by the mobile app's consumer key, for an OAuth 1 token (about a
//! year) and that one, whenever needed, for an OAuth 2 access token (about
//! a day) that the API takes as a bearer.
//!
//! The password goes no further than Garmin's login form: it is read on
//! stdin (never on the command line, which `ps` shows) and not kept. The
//! OAuth 1 token and the consumer key live in the Secret Service (GNOME
//! Keyring), through `secret-tool`; the access token is cached in
//! `$XDG_RUNTIME_DIR/anna-garmin-token.json`; who the account is, in
//! `~/.config/anna/garmin.json`.
//!
//! Garmin changes this flow from time to time, and may refuse an account
//! that signs in too often (HTTP 429): signing in is done once, the
//! OAuth 1 token keeps the account in afterwards.

pub mod activity;
pub mod agenda;
pub mod health;
pub mod oauth1;

use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::collections::BTreeMap;
use std::io::{BufRead, Read, Write};
use std::path::PathBuf;
use std::process::{Command, Stdio};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

const SSO: &str = "https://sso.garmin.com/sso";
const API: &str = "https://connectapi.garmin.com";
const OAUTH: &str = "https://connectapi.garmin.com/oauth-service/oauth";
/// Where `garth` publishes the mobile app's consumer key.
const CONSUMER_URL: &str = "https://thegarth.s3.amazonaws.com/oauth_consumer.json";

/// The user agents Garmin expects: its iOS app for the pages and the API,
/// its Android app for `oauth-service`.
const UA_APP: &str = "GCM-iOS-5.7.2.1";
const UA_OAUTH: &str = "com.garmin.android.apps.connectmobile";

const SECRET_SERVICE: &str = "karenine-garmin";

// ── The account ─────────────────────────────────────────────────────────────

#[derive(Serialize, Deserialize, Clone, Debug, Default, PartialEq)]
#[serde(default)]
pub struct Config {
    /// The name the API files the user's data under (`displayName`).
    pub display_name: String,
    /// The name to show.
    pub full_name: String,
}

pub fn config_path() -> PathBuf {
    crate::paths::home_dir().join(".config/anna/garmin.json")
}

impl Config {
    pub fn load() -> Config {
        std::fs::read_to_string(config_path())
            .ok()
            .and_then(|t| serde_json::from_str::<Config>(&t).ok())
            .unwrap_or_default()
    }

    fn save(&self) -> Result<(), String> {
        let path = config_path();
        if let Some(dir) = path.parent() {
            std::fs::create_dir_all(dir).map_err(|e| e.to_string())?;
        }
        let tmp = path.with_extension("json.tmp");
        let text = serde_json::to_string_pretty(self).map_err(|e| e.to_string())?;
        std::fs::write(&tmp, text).map_err(|e| e.to_string())?;
        std::fs::rename(&tmp, &path).map_err(|e| e.to_string())
    }

    pub fn connected(&self) -> bool {
        !self.display_name.is_empty()
    }
}

/// What the keyring keeps: the consumer and the OAuth 1 token.
#[derive(Serialize, Deserialize, Clone, Debug, Default)]
#[serde(default)]
struct Grant {
    consumer_key: String,
    consumer_secret: String,
    token: String,
    token_secret: String,
    mfa_token: String,
}

impl Grant {
    fn keys(&self) -> oauth1::Keys<'_> {
        oauth1::Keys {
            consumer_key: &self.consumer_key,
            consumer_secret: &self.consumer_secret,
            token: &self.token,
            token_secret: &self.token_secret,
        }
    }
}

// ── The keyring ─────────────────────────────────────────────────────────────

const SECRET_ATTRS: [&str; 4] = ["service", SECRET_SERVICE, "kind", "oauth1"];

fn secret_lookup() -> Result<Grant, String> {
    let out = Command::new("secret-tool")
        .arg("lookup")
        .args(SECRET_ATTRS)
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .output()
        .map_err(|e| format!("secret-tool : {e}"))?;
    let text = String::from_utf8_lossy(&out.stdout).trim().to_string();
    if !out.status.success() || text.is_empty() {
        return Err(crate::i18n::tr("garmin.no_secret"));
    }
    serde_json::from_str(&text).map_err(|_| crate::i18n::tr("garmin.no_secret"))
}

fn secret_store(grant: &Grant) -> Result<(), String> {
    let mut child = Command::new("secret-tool")
        .arg("store")
        .arg("--label=karenine · Garmin")
        .args(SECRET_ATTRS)
        .stdin(Stdio::piped())
        .stdout(Stdio::null())
        .stderr(Stdio::piped())
        .spawn()
        .map_err(|e| format!("secret-tool : {e}"))?;
    let text = serde_json::to_string(grant).map_err(|e| e.to_string())?;
    child
        .stdin
        .take()
        .ok_or("secret-tool")?
        .write_all(text.as_bytes())
        .map_err(|e| e.to_string())?;
    let out = child.wait_with_output().map_err(|e| e.to_string())?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr).trim().to_string();
        return Err(format!("secret-tool : {err}"));
    }
    Ok(())
}

fn secret_clear() {
    let _ = Command::new("secret-tool")
        .arg("clear")
        .args(SECRET_ATTRS)
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .status();
}

// ── Requests ────────────────────────────────────────────────────────────────

fn agent() -> ureq::Agent {
    ureq::AgentBuilder::new()
        .timeout_connect(Duration::from_secs(10))
        .timeout(Duration::from_secs(30))
        // Redirects are followed by hand, to keep the SSO's cookies.
        .redirects(0)
        .build()
}

fn now() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0)
}

fn nonce() -> String {
    let mut bytes = [0u8; 16];
    let _ = std::fs::File::open("/dev/urandom").and_then(|mut f| f.read_exact(&mut bytes));
    bytes.iter().map(|b| format!("{b:02x}")).collect()
}

/// A form body / query string.
fn form(fields: &[(&str, &str)]) -> String {
    fields
        .iter()
        .map(|(k, v)| format!("{}={}", oauth1::enc(k), oauth1::enc(v)))
        .collect::<Vec<_>>()
        .join("&")
}

/// `a=1&b=x%20y` → its fields, decoded.
fn parse_form(text: &str) -> Vec<(String, String)> {
    text.trim()
        .split('&')
        .filter(|p| !p.is_empty())
        .map(|p| {
            let (k, v) = p.split_once('=').unwrap_or((p, ""));
            (decode(k), decode(v))
        })
        .collect()
}

fn decode(s: &str) -> String {
    let b = s.as_bytes();
    let mut out = Vec::with_capacity(b.len());
    let mut i = 0;
    while i < b.len() {
        match b[i] {
            b'+' => out.push(b' '),
            b'%' if i + 2 < b.len() => {
                let hex = std::str::from_utf8(&b[i + 1..i + 3]).unwrap_or("");
                match u8::from_str_radix(hex, 16) {
                    Ok(x) => {
                        out.push(x);
                        i += 2;
                    }
                    Err(_) => out.push(b'%'),
                }
            }
            c => out.push(c),
        }
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

/// Why a request failed: an HTTP status (and the start of its body), or no
/// answer at all.
fn failure(e: ureq::Error) -> String {
    match e {
        ureq::Error::Status(429, _) => crate::i18n::tr("garmin.too_many"),
        ureq::Error::Status(code, r) => {
            let body = r.into_string().unwrap_or_default();
            let short: String = body.chars().take(160).collect();
            if short.trim().is_empty() {
                format!("HTTP {code}")
            } else {
                format!("HTTP {code} ({})", short.trim())
            }
        }
        ureq::Error::Transport(t) => t.to_string(),
    }
}

// ── The SSO pages ───────────────────────────────────────────────────────────

/// A browser of sorts: cookies kept, redirects followed by hand, the last
/// page's address sent as `Referer`.
struct Sso {
    agent: ureq::Agent,
    cookies: BTreeMap<String, String>,
    last_url: String,
}

impl Sso {
    fn new() -> Sso {
        Sso {
            agent: agent(),
            cookies: BTreeMap::new(),
            last_url: String::new(),
        }
    }

    fn keep_cookies(&mut self, r: &ureq::Response) {
        for c in r.all("set-cookie") {
            let pair = c.split(';').next().unwrap_or("");
            if let Some((k, v)) = pair.split_once('=') {
                self.cookies.insert(k.trim().to_string(), v.trim().to_string());
            }
        }
    }

    fn cookie_header(&self) -> String {
        self.cookies
            .iter()
            .map(|(k, v)| format!("{k}={v}"))
            .collect::<Vec<_>>()
            .join("; ")
    }

    /// A page (GET, or POST of a form), after its redirects; its text.
    fn page(&mut self, url: &str, body: Option<&str>) -> Result<String, String> {
        let mut url = url.to_string();
        let mut body = body.map(str::to_string);
        for _ in 0..6 {
            let method = if body.is_some() { "POST" } else { "GET" };
            let mut req = self
                .agent
                .request(method, &url)
                .set("User-Agent", UA_APP)
                .set("Cookie", &self.cookie_header());
            if !self.last_url.is_empty() {
                req = req.set("Referer", &self.last_url);
            }
            let res = match &body {
                Some(b) => req
                    .set("Content-Type", "application/x-www-form-urlencoded")
                    .send_string(b),
                None => req.call(),
            };
            let r = match res {
                Ok(r) => r,
                Err(ureq::Error::Status(code, r)) if (300..400).contains(&code) => r,
                Err(e) => return Err(failure(e)),
            };
            self.keep_cookies(&r);
            if (300..400).contains(&r.status()) {
                let next = r.header("location").unwrap_or("").to_string();
                if next.is_empty() {
                    return Err(format!("HTTP {}", r.status()));
                }
                url = if next.starts_with("http") {
                    next
                } else {
                    format!("https://sso.garmin.com{next}")
                };
                body = None;
                continue;
            }
            self.last_url = url.clone();
            return r.into_string().map_err(|e| e.to_string());
        }
        Err("SSO : trop de redirections".into())
    }
}

/// The text between `start` and the next `end`, after `start`.
fn between<'a>(text: &'a str, start: &str, end: &str) -> Option<&'a str> {
    let from = text.find(start)? + start.len();
    let len = text[from..].find(end)?;
    Some(&text[from..from + len])
}

/// The login form's CSRF token: `name="_csrf" value="…"`.
pub fn csrf(page: &str) -> Option<String> {
    let at = page.find("name=\"_csrf\"")?;
    between(&page[at..], "value=\"", "\"").map(str::to_string)
}

pub fn title(page: &str) -> String {
    between(page, "<title>", "</title>")
        .unwrap_or("")
        .trim()
        .to_string()
}

/// The service ticket on the success page: `embed?ticket=ST-…"`.
pub fn ticket(page: &str) -> Option<String> {
    between(page, "embed?ticket=", "\"").map(str::to_string)
}

fn signin_params() -> String {
    let embed = format!("{SSO}/embed");
    form(&[
        ("id", "gauth-widget"),
        ("embedWidget", "true"),
        ("gauthHost", &embed),
        ("service", &embed),
        ("source", &embed),
        ("redirectAfterAccountLoginUrl", &embed),
        ("redirectAfterAccountCreationUrl", &embed),
    ])
}

/// Email and password in, a ticket out. `ask_code` is called if Garmin asks
/// for the two-step code.
fn sso_ticket(
    email: &str,
    password: &str,
    ask_code: &mut dyn FnMut() -> Result<String, String>,
) -> Result<String, String> {
    let mut sso = Sso::new();
    sso.page(
        &format!(
            "{SSO}/embed?{}",
            form(&[
                ("id", "gauth-widget"),
                ("embedWidget", "true"),
                ("gauthHost", SSO)
            ])
        ),
        None,
    )?;
    let signin = format!("{SSO}/signin?{}", signin_params());
    let page = sso.page(&signin, None)?;
    let token = csrf(&page).ok_or_else(|| crate::i18n::tr("garmin.sso_changed"))?;
    let mut page = sso.page(
        &signin,
        Some(&form(&[
            ("username", email),
            ("password", password),
            ("embed", "true"),
            ("_csrf", &token),
        ])),
    )?;

    if title(&page).contains("MFA") {
        let token = csrf(&page).ok_or_else(|| crate::i18n::tr("garmin.sso_changed"))?;
        let code = ask_code()?;
        page = sso.page(
            &format!("{SSO}/verifyMFA/loginEnterMfaCode?{}", signin_params()),
            Some(&form(&[
                ("mfa-code", code.trim()),
                ("embed", "true"),
                ("_csrf", &token),
                ("fromPage", "setupEnterMfaCode"),
            ])),
        )?;
    }

    let t = title(&page);
    if t != "Success" {
        // The form again, or an account locked: Garmin's own words.
        return Err(if t.is_empty() || t.contains("Sign In") || t.contains("GARMIN") {
            crate::i18n::tr("garmin.bad_login")
        } else {
            format!("{} ({t})", crate::i18n::tr("garmin.bad_login"))
        });
    }
    ticket(&page).ok_or_else(|| crate::i18n::tr("garmin.sso_changed"))
}

// ── The tokens ──────────────────────────────────────────────────────────────

/// The mobile app's consumer key, as `garth` publishes it; the one it
/// published last (December 2026) if the bucket does not answer.
fn consumer() -> Result<(String, String), String> {
    Ok(published_consumer().unwrap_or_else(|_| {
        (
            "fc3e99d2-118c-44b8-8ae3-03370dde24c0".into(),
            "E08WAR897WEy2knn7aFBrvegVAf0AFdWBBF".into(),
        )
    }))
}

fn published_consumer() -> Result<(String, String), String> {
    let r = ureq::AgentBuilder::new()
        .timeout(Duration::from_secs(8))
        .build()
        .get(CONSUMER_URL)
        .call()
        .map_err(failure)?
        .into_string()
        .map_err(|e| e.to_string())?;
    let v: Value = serde_json::from_str(&r).map_err(|e| e.to_string())?;
    let get = |k: &str| v[k].as_str().unwrap_or("").to_string();
    let (key, secret) = (get("consumer_key"), get("consumer_secret"));
    if key.is_empty() || secret.is_empty() {
        return Err(crate::i18n::tr("garmin.no_consumer"));
    }
    Ok((key, secret))
}

/// The ticket → an OAuth 1 token.
fn preauthorize(ticket: &str, consumer: (String, String)) -> Result<Grant, String> {
    let url = format!("{OAUTH}/preauthorized");
    let login_url = format!("{SSO}/embed");
    let params: Vec<(String, String)> = vec![
        ("ticket".into(), ticket.into()),
        ("login-url".into(), login_url.clone()),
        ("accepts-mfa-tokens".into(), "true".into()),
    ];
    let mut grant = Grant {
        consumer_key: consumer.0,
        consumer_secret: consumer.1,
        ..Default::default()
    };
    let auth = oauth1::header("GET", &url, &params, &grant.keys(), &nonce(), now());
    let query = form(&[
        ("ticket", ticket),
        ("login-url", &login_url),
        ("accepts-mfa-tokens", "true"),
    ]);
    let text = agent()
        .get(&format!("{url}?{query}"))
        .set("User-Agent", UA_OAUTH)
        .set("Authorization", &auth)
        .call()
        .map_err(failure)?
        .into_string()
        .map_err(|e| e.to_string())?;
    for (k, v) in parse_form(&text) {
        match k.as_str() {
            "oauth_token" => grant.token = v,
            "oauth_token_secret" => grant.token_secret = v,
            "mfa_token" => grant.mfa_token = v,
            _ => {}
        }
    }
    if grant.token.is_empty() || grant.token_secret.is_empty() {
        return Err(crate::i18n::tr("garmin.sso_changed"));
    }
    Ok(grant)
}

/// The OAuth 1 token → an access token, and how long it lasts.
fn exchange(grant: &Grant) -> Result<(String, u64), String> {
    let url = format!("{OAUTH}/exchange/user/2.0");
    let mut fields: Vec<(&str, &str)> = Vec::new();
    if !grant.mfa_token.is_empty() {
        fields.push(("mfa_token", &grant.mfa_token));
    }
    let params: Vec<(String, String)> = fields
        .iter()
        .map(|(k, v)| (k.to_string(), v.to_string()))
        .collect();
    let auth = oauth1::header("POST", &url, &params, &grant.keys(), &nonce(), now());
    let res = agent()
        .post(&url)
        .set("User-Agent", UA_OAUTH)
        .set("Authorization", &auth)
        .set("Content-Type", "application/x-www-form-urlencoded")
        .send_string(&form(&fields));
    let text = match res {
        Ok(r) => r.into_string().map_err(|e| e.to_string())?,
        Err(ureq::Error::Status(401, _)) => return Err(crate::i18n::tr("garmin.expired")),
        Err(e) => return Err(failure(e)),
    };
    let v: Value = serde_json::from_str(&text).map_err(|e| e.to_string())?;
    let token = v["access_token"].as_str().unwrap_or("").to_string();
    if token.is_empty() {
        return Err(crate::i18n::tr("garmin.sso_changed"));
    }
    Ok((token, v["expires_in"].as_u64().unwrap_or(3600)))
}

fn token_path() -> PathBuf {
    PathBuf::from(crate::paths::runtime_dir()).join("anna-garmin-token.json")
}

fn cached_token() -> Option<String> {
    let text = std::fs::read_to_string(token_path()).ok()?;
    let v: Value = serde_json::from_str(&text).ok()?;
    if v["expires_at"].as_u64()? <= now() + 60 {
        return None;
    }
    v["access_token"].as_str().map(str::to_string)
}

fn cache_token(token: &str, lifetime: u64) {
    let path = token_path();
    let text = json!({ "access_token": token, "expires_at": now() + lifetime }).to_string();
    let tmp = path.with_extension("json.tmp");
    if std::fs::write(&tmp, text).is_ok() {
        use std::os::unix::fs::PermissionsExt;
        let _ = std::fs::set_permissions(&tmp, std::fs::Permissions::from_mode(0o600));
        let _ = std::fs::rename(&tmp, &path);
    }
}

fn fresh_token() -> Result<String, String> {
    let grant = secret_lookup()?;
    let (token, lifetime) = exchange(&grant)?;
    cache_token(&token, lifetime);
    Ok(token)
}

// ── The API ─────────────────────────────────────────────────────────────────

/// A connected account, ready to make requests.
pub struct Account {
    pub config: Config,
    token: String,
}

impl Account {
    pub fn load() -> Result<Account, String> {
        let config = Config::load();
        if !config.connected() {
            return Err(crate::i18n::tr("garmin.not_connected"));
        }
        let token = match cached_token() {
            Some(t) => t,
            None => fresh_token()?,
        };
        Ok(Account { config, token })
    }

    /// GET on the API (`path` from `/`), as JSON. A token refused is
    /// renewed once. An empty answer (no data that day) is null.
    pub fn get(&mut self, path: &str) -> Result<Value, String> {
        let attempt = |token: &str| {
            agent()
                .get(&format!("{API}{path}"))
                .set("User-Agent", UA_APP)
                .set("Authorization", &format!("Bearer {token}"))
                .call()
        };
        let res = match attempt(&self.token) {
            Err(ureq::Error::Status(401, _)) => {
                self.token = fresh_token()?;
                attempt(&self.token)
            }
            other => other,
        };
        let r = match res {
            Ok(r) => r,
            Err(ureq::Error::Status(204 | 404, _)) => return Ok(Value::Null),
            Err(e) => return Err(failure(e)),
        };
        let text = r.into_string().map_err(|e| e.to_string())?;
        if text.trim().is_empty() {
            return Ok(Value::Null);
        }
        serde_json::from_str(&text).map_err(|e| e.to_string())
    }
}

// ── Signing in ──────────────────────────────────────────────────────────────

fn emit(v: Value) {
    println!("{v}");
    let _ = std::io::stdout().flush();
}

fn read_line() -> Result<Value, String> {
    let mut line = String::new();
    std::io::stdin()
        .lock()
        .read_line(&mut line)
        .map_err(|e| e.to_string())?;
    if line.trim().is_empty() {
        return Err(crate::i18n::tr("garmin.cancelled"));
    }
    serde_json::from_str(&line).map_err(|e| e.to_string())
}

fn login() -> Result<Config, String> {
    let creds = read_line()?;
    let email = creds["email"].as_str().unwrap_or("").trim().to_string();
    let password = creds["password"].as_str().unwrap_or("").to_string();
    if email.is_empty() || password.is_empty() {
        return Err(crate::i18n::tr("garmin.bad_login"));
    }
    let mut ask_code = || {
        emit(json!({ "state": "mfa" }));
        let v = read_line()?;
        Ok(v["code"].as_str().unwrap_or("").to_string())
    };
    let ticket = sso_ticket(&email, &password, &mut ask_code)?;
    drop(password);
    let grant = preauthorize(&ticket, consumer()?)?;
    let (token, lifetime) = exchange(&grant)?;

    // Who it is: the name the API files the data under.
    let mut account = Account {
        config: Config::default(),
        token: token.clone(),
    };
    let profile = account.get("/userprofile-service/socialProfile")?;
    let s = |k: &str| profile[k].as_str().unwrap_or("").to_string();
    let config = Config {
        display_name: s("displayName"),
        full_name: Some(s("fullName"))
            .filter(|n| !n.is_empty())
            .unwrap_or_else(|| s("userName")),
    };
    if !config.connected() {
        return Err(crate::i18n::tr("garmin.sso_changed"));
    }
    secret_store(&grant)?;
    cache_token(&token, lifetime);
    config.save()?;
    Ok(config)
}

fn disconnect() {
    secret_clear();
    let _ = std::fs::remove_file(config_path());
    let _ = std::fs::remove_file(token_path());
    let _ = std::fs::remove_file(health::cache_path());
}

fn status() -> Value {
    let config = Config::load();
    json!({
        "ok": true,
        "connected": config.connected(),
        "name": config.full_name,
        "displayName": config.display_name,
    })
}

// ── The command line ────────────────────────────────────────────────────────

/// `anna garmin …`: JSON lines on stdout, the last one the result.
pub fn run(args: &[String]) {
    let arg = |i: usize| args.get(i).map(String::as_str).unwrap_or("");
    let result = match arg(2) {
        "" | "status" => Ok(status()),
        "login" => login().map(|c| json!({ "ok": true, "name": c.full_name })),
        "disconnect" => {
            disconnect();
            Ok(json!({ "ok": true }))
        }
        "health" => health::run(arg(3)),
        "activity" => activity::run(arg(3)),
        other => Err(format!("garmin : action inconnue « {other} »")),
    };
    emit(result.unwrap_or_else(|e| json!({ "ok": false, "error": e })));
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_login_page_is_read() {
        let page = r#"<html><head><title>GARMIN Authentication Application</title></head>
            <form><input type="hidden" name="_csrf" value="3F2A-9c"/></form>"#;
        assert_eq!(csrf(page).as_deref(), Some("3F2A-9c"));
        assert_eq!(title(page), "GARMIN Authentication Application");
        let ok = r#"<title>Success</title><script>var response_url = "https:\/\/sso.garmin.com\/sso\/embed?ticket=ST-0123-abc-cas";</script>"#;
        assert_eq!(title(ok), "Success");
        assert_eq!(ticket(ok).as_deref(), Some("ST-0123-abc-cas"));
        assert!(csrf("<title>x</title>").is_none());
    }

    #[test]
    fn forms_go_both_ways() {
        assert_eq!(
            form(&[("login-url", "https://sso.garmin.com/sso/embed")]),
            "login-url=https%3A%2F%2Fsso.garmin.com%2Fsso%2Fembed"
        );
        assert_eq!(
            parse_form("oauth_token=a%2Bb&oauth_token_secret=c+d&mfa_token="),
            vec![
                ("oauth_token".into(), "a+b".into()),
                ("oauth_token_secret".into(), "c d".into()),
                ("mfa_token".into(), "".into()),
            ]
        );
        assert_eq!(decode("100%"), "100%");
    }
}
