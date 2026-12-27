use serde::Deserialize;
use std::{collections::HashSet, path::{Path, PathBuf}};

#[derive(Deserialize, Clone, Debug)]
#[serde(deny_unknown_fields)]
pub struct Item {
    pub group: String,
    pub key: char,
    pub label: String,
    pub cmd: String,
    #[serde(default = "home")]
    pub dir: String,
    #[serde(default)]
    pub confirm: bool,
    #[serde(default)]
    pub hold: bool,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Raw {
    #[serde(default = "hub")]
    title: String,
    #[serde(default)]
    theme: Theme,
    #[serde(default)]
    detach: bool,
    item: Vec<Item>,
}

#[derive(Deserialize, Clone, Copy, Default, PartialEq, Debug)]
#[serde(rename_all = "lowercase")]
pub enum Theme {
    #[default]
    Mocha,
    Cyberpunk,
}

pub struct Menu {
    pub title: String,
    pub theme: Theme,
    /// q leaves tmux running instead of closing the menu.
    pub detach: bool,
    pub items: Vec<Item>,
}

fn hub() -> String {
    "HUB".into()
}

fn home() -> String {
    "~".into()
}

pub fn load() -> Result<Menu, String> {
    let path = std::env::var_os("HUB_CONFIG")
        .map(PathBuf::from)
        .unwrap_or_else(|| concat!(env!("CARGO_MANIFEST_DIR"), "/menu.toml").into());
    load_from(&path)
}

pub fn load_from(path: &Path) -> Result<Menu, String> {
    let text = std::fs::read_to_string(path).map_err(|e| format!("{}: {e}", path.display()))?;
    parse(&text).map_err(|e| format!("{}: {e}", path.display()))
}

pub fn parse(text: &str) -> Result<Menu, String> {
    let Raw { title, theme, detach, item: mut items } = toml::from_str(text).map_err(|e| e.to_string())?;
    if items.is_empty() {
        return Err("no items".into());
    }
    let (mut keys, mut labels) = (HashSet::new(), HashSet::new());
    let home = std::env::var("HOME").map_err(|_| "HOME is not set")?;
    for it in &mut items {
        if matches!(it.key, 'q' | '/') || it.key.is_control() || it.key.is_whitespace() {
            return Err(format!("\"{}\": key {:?} is reserved", it.label, it.key));
        }
        if !keys.insert(it.key) {
            return Err(format!("\"{}\": key {:?} is used twice", it.label, it.key));
        }
        // Labels identify open windows, so they must be unique too.
        if it.label == crate::tmux::MENU || !labels.insert(it.label.clone()) {
            return Err(format!("label \"{}\" is reserved or used twice", it.label));
        }
        if it.dir == "~" || it.dir.starts_with("~/") {
            it.dir.replace_range(..1, &home);
        }
    }
    Ok(Menu { title, theme, detach, items })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn item(key: &str, label: &str) -> String {
        format!("[[item]]\ngroup='g'\nkey='{key}'\nlabel='{label}'\ncmd='true'\n")
    }

    #[test]
    fn shipped_menu_is_valid() {
        assert!(!parse(include_str!("../menu.toml")).unwrap().items.is_empty());
    }

    #[test]
    fn rejects_bad_items() {
        let dup = |a: (&str, &str), b: (&str, &str)| parse(&(item(a.0, a.1) + &item(b.0, b.1)));
        assert!(dup(("a", "x"), ("a", "y")).err().unwrap().contains("twice"));
        assert!(dup(("a", "x"), ("b", "x")).err().unwrap().contains("twice"));
        assert!(dup(("a", "x"), ("q", "y")).err().unwrap().contains("reserved"));
        assert!(parse(&(item("a", "x") + "typo=1\n")).is_err());
        assert!(dup(("a", "x"), ("b", "y")).is_ok());
    }
}
