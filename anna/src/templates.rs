use crate::state::AppState;
use std::collections::HashMap;
use std::fs;
use std::io;
use std::path::PathBuf;

/// Render all templates and write output files.
pub fn render_all(state: &AppState) -> io::Result<()> {
    let subs = build_substitutions(state);
    let home = crate::paths::home_dir();

    // Fragment-only outputs under ~/.config/accent/fragments/ — referenced by
    // declarative Nix configs via import / dofile / @import. The full app
    // configs live in /nix/store (managed by home-manager) and only the
    // colour layer is daemon-mutated.
    //
    // Exceptions written as full files (no native include mechanism):
    //   - kdeglobals             : KDE/Qt has no include directive
    //   - konsole.colorscheme    : Konsole reads a full .colorscheme file by name
    //
    // Live-reload triggers for the listed apps are handled either via file
    // watch (Alacritty, kitty) or D-Bus signals (KDE). Hyprland sources its
    // fragment and is reloaded with `hyprctl reload`; kitty also gets SIGUSR1,
    // and the open foot windows get the colours written to their ptys (see
    // `appctl.rs`).
    // Konsole picks up the new colorscheme on the next opened tab.
    let fragments = state.accent_dir.join("fragments");
    let templates: &[(&str, PathBuf)] = &[
        (
            "alacritty-colors.toml.tmpl",
            fragments.join("alacritty-colors.toml"),
        ),
        (
            "kitty-colors.conf.tmpl",
            fragments.join("kitty-colors.conf"),
        ),
        // foot: read when a window opens; appctl.rs re-reads this rendered
        // file to recolour the windows already open.
        ("foot-colors.ini.tmpl", fragments.join("foot-colors.ini")),
        (
            "hyprland-colors.lua.tmpl",
            fragments.join("hyprland-colors.lua"),
        ),
        ("gtk4-colors.css.tmpl", fragments.join("gtk4-colors.css")),
        // Vesktop/Vencord injects quickCss.css as an inline <style>; @import url("file://…")
        // is silently dropped in that context, so we write the full CSS directly to the
        // settings file (same pattern as kdeglobals / konsole below). Vencord
        // fs.watch()es that file's inode and re-injects it live, so it must be
        // rewritten in place (fs::write), never replaced by an atomic rename.
        (
            "vesktop-colors.css.tmpl",
            home.join(".config/vesktop/settings/quickCss.css"),
        ),
        ("kdeglobals.tmpl", home.join(".config/kdeglobals")),
        (
            "konsole.colorscheme.tmpl",
            home.join(".local/share/konsole/Accent.colorscheme"),
        ),
        ("tofi.config.tmpl", home.join(".config/tofi/config")),
        // Zed reads any JSON theme dropped in its themes dir; we render a full
        // theme file (no include mechanism) named "Accent", selected in zed.nix.
        (
            "zed-theme.json.tmpl",
            home.join(".config/zed/themes/accent.json"),
        ),
        // Foliate loads every JSON in its themes dir as a reading theme (page
        // background, text, links), but only at startup. The file carries
        // both palettes (@LIGHT_*@ / @DARK_*@) since Foliate itself switches
        // between its light and dark variants with the color scheme.
        (
            "foliate-theme.json.tmpl",
            home.join(".config/com.github.johnfactotum.Foliate/themes/karenine.json"),
        ),
    ];

    for (tmpl_name, out_path) in templates {
        let tmpl_path = state.template_dir.join(tmpl_name);
        if !tmpl_path.exists() {
            continue;
        }
        let content = fs::read_to_string(&tmpl_path)?;
        let rendered = apply_substitutions(&content, &subs);
        if let Some(parent) = out_path.parent() {
            fs::create_dir_all(parent)?;
        }
        fs::write(out_path, rendered)?;
    }

    write_chromium_policy(state, &home)?;
    Ok(())
}

/// Chromium has no colour file to import: its interface is tinted from one
/// seed colour, the `BrowserThemeColor` policy, which it re-reads live. The
/// palette's background stands for it (Chromium derives its own tones from
/// it: a grey seed gives matte neutral greys). Dark or light follows the
/// portal's color-scheme (see appctl.rs), not this file.
///
/// Written beside the home-manager policies in
/// ~/.config/chromium/policies/managed/, which the NixOS configuration links
/// to /etc/chromium/policies/managed (the only directory Chromium reads on
/// Linux). A machine without Chromium's profile gets nothing.
fn write_chromium_policy(state: &AppState, home: &std::path::Path) -> io::Result<()> {
    let profile = home.join(".config/chromium");
    if !profile.is_dir() {
        return Ok(());
    }
    let Some(background) = state.active_palette().get("base00") else {
        return Ok(());
    };
    let dir = profile.join("policies/managed");
    fs::create_dir_all(&dir)?;
    let json = serde_json::json!({ "BrowserThemeColor": background });
    // Atomic: Chromium watches the directory and may read a half-written file.
    let tmp = dir.join(".accent.json.tmp");
    fs::write(&tmp, format!("{json}\n"))?;
    fs::rename(&tmp, dir.join("accent.json"))
}

// ── Substitution map ──────────────────────────────────────────────────────

fn build_substitutions(state: &AppState) -> HashMap<String, String> {
    let accent = &state.accent;
    let palette = state.active_palette();

    let mut subs: HashMap<String, String> = HashMap::with_capacity(64);

    // Accent tokens
    subs.insert("@ACCENT@".into(), accent.to_hex());
    subs.insert("@ACCENT_DARK@".into(), accent.darker().to_hex());
    subs.insert("@ACCENT_MUTED@".into(), accent.muted().to_hex());
    subs.insert("@ACCENT_RGB@".into(), accent.to_rgb_str());
    subs.insert("@ACCENT_DARK_RGB@".into(), accent.darker().to_rgb_str());
    subs.insert("@ACCENT_MUTED_RGB@".into(), accent.muted().to_rgb_str());
    subs.insert("@ACCENT_ANSI@".into(), accent.to_ansi());
    subs.insert("@HEX@".into(), accent.hex_no_hash());

    // Misc tokens baked in by accent.nix
    subs.insert("@LOGO_PATH@".into(), state.logo_path.clone());
    subs.insert("@ICONS_THEME@".into(), state.icons_theme.clone());
    // "dark" | "light": Zed fills keys a theme leaves out from its default
    // theme of this appearance, so it must follow the active mode.
    subs.insert("@MODE@".into(), state.mode.clone());

    // Palette base16 tokens — `#rrggbb`, bare `rrggbb` (foot) and `r,g,b`
    for (key, hex) in palette {
        // key is lowercase "base00" … "base0f"
        let upper = key.to_uppercase(); // BASE00 … BASE0F

        subs.insert(format!("@{upper}@"), hex.clone());
        subs.insert(
            format!("@{upper}_BARE@"),
            hex.trim_start_matches('#').to_string(),
        );

        if let Some(c) = crate::color::Color::from_hex(hex) {
            subs.insert(format!("@{upper}_RGB@"), c.to_rgb_str());
        }
    }

    // Both palettes whatever the active mode, for apps that hold a light and
    // a dark variant and pick one themselves (Foliate).
    for (prefix, palette) in [
        ("LIGHT", &state.palette_light),
        ("DARK", &state.palette_dark),
    ] {
        for (key, hex) in palette {
            subs.insert(format!("@{prefix}_{}@", key.to_uppercase()), hex.clone());
        }
    }

    subs
}

fn apply_substitutions(content: &str, subs: &HashMap<String, String>) -> String {
    let mut result = content.to_string();
    for (token, value) in subs {
        result = result.replace(token.as_str(), value.as_str());
    }
    result
}

#[cfg(test)]
mod tests {
    use super::*;

    fn state() -> AppState {
        let dir = std::env::temp_dir().join(format!("anna-tmpl-{}", std::process::id()));
        AppState::load(dir)
    }

    #[test]
    fn chromium_is_tinted_from_the_active_background() {
        let home = std::env::temp_dir().join(format!("anna-chromium-{}", std::process::id()));
        let _ = fs::remove_dir_all(&home);
        let mut s = state();
        // No Chromium profile: nothing written.
        write_chromium_policy(&s, &home).unwrap();
        assert!(!home.join(".config/chromium").exists());

        fs::create_dir_all(home.join(".config/chromium")).unwrap();
        let read = || {
            let text =
                fs::read_to_string(home.join(".config/chromium/policies/managed/accent.json"))
                    .unwrap();
            serde_json::from_str::<serde_json::Value>(&text).unwrap()["BrowserThemeColor"]
                .as_str()
                .unwrap()
                .to_string()
        };
        s.set_mode("dark").unwrap();
        write_chromium_policy(&s, &home).unwrap();
        assert_eq!(read(), s.active_palette()["base00"]);
        s.set_mode("light").unwrap();
        write_chromium_policy(&s, &home).unwrap();
        assert_eq!(read(), s.active_palette()["base00"]);
        let _ = fs::remove_dir_all(&home);
    }

    #[test]
    fn substitutes_accent_and_palette_tokens() {
        let mut s = state();
        s.set_accent("#5277c3").unwrap();
        let subs = build_substitutions(&s);
        let out = apply_substitutions(
            "a=@ACCENT@ rgb=@ACCENT_RGB@ hex=@HEX@ bg=@BASE00@ bg_rgb=@BASE00_RGB@ bg_bare=@BASE00_BARE@ keep=@define",
            &subs,
        );
        assert_eq!(
            out,
            "a=#5277c3 rgb=82,119,195 hex=5277c3 bg=#1b1a18 bg_rgb=27,26,24 bg_bare=1b1a18 keep=@define"
        );
    }

    #[test]
    fn palette_tokens_follow_the_active_mode() {
        let mut s = state();
        s.set_mode("light").unwrap();
        let subs = build_substitutions(&s);
        assert_eq!(subs["@BASE00@"], s.palette_light["base00"]);
    }

    #[test]
    fn both_palettes_are_available_in_any_mode() {
        let mut s = state();
        s.set_mode("dark").unwrap();
        let subs = build_substitutions(&s);
        assert_eq!(subs["@LIGHT_BASE00@"], s.palette_light["base00"]);
        assert_eq!(subs["@DARK_BASE05@"], s.palette_dark["base05"]);
    }

    /// `@UPPER_CASE@` tokens left in `s` (CSS `@define-color` etc. are not).
    fn tokens(s: &str) -> Vec<String> {
        let b = s.as_bytes();
        let mut out = Vec::new();
        for (i, &c) in b.iter().enumerate() {
            if c != b'@' {
                continue;
            }
            let len = b[i + 1..]
                .iter()
                .take_while(|c| c.is_ascii_uppercase() || c.is_ascii_digit() || **c == b'_')
                .count();
            if len > 0 && b.get(i + 1 + len) == Some(&b'@') {
                out.push(s[i..i + len + 2].to_string());
            }
        }
        out
    }

    /// Every `@TOKEN@` used by a shipped template must be substituted —
    /// otherwise it lands verbatim in the app's config.
    #[test]
    fn every_template_token_is_known() {
        let subs = build_substitutions(&state());
        let dir = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("templates");
        for entry in fs::read_dir(&dir).unwrap() {
            let path = entry.unwrap().path();
            let rendered = apply_substitutions(&fs::read_to_string(&path).unwrap(), &subs);
            let leftover = tokens(&rendered);
            assert!(
                leftover.is_empty(),
                "{}: unknown tokens {leftover:?}",
                path.display()
            );
        }
    }
}
