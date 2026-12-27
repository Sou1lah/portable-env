use crate::config::Item;
use std::{
    io,
    os::unix::process::CommandExt,
    path::Path,
    process::{Command, Stdio},
};

const SESSION: &str = "hub";
pub const MENU: &str = "menu";

// Tags the window while the command runs, so picking the item again returns to it. Then keeps
// the output readable after a failure, or always when hold is set.
const WRAP: &str = r#"trap : INT
tmux set-option -w -t "$TMUX_PANE" @hub "$3"
eval "$1"; s=$?
if [ "$s" != 0 ] || [ "$2" = true ]; then
  tmux set-option -wu -t "$TMUX_PANE" @hub
  printf '\n\033[7m finished, exit code %s \033[0m  mouse wheel: scroll   Enter: close ' "$s"
  read -r _
fi"#;

fn tmux(args: &[&str]) -> Result<String, String> {
    let out = Command::new("tmux")
        .args(args)
        .stdin(Stdio::null())
        .output()
        .map_err(|e| format!("tmux: {e}"))?;
    if out.status.success() {
        Ok(String::from_utf8_lossy(&out.stdout).trim().to_string())
    } else {
        Err(String::from_utf8_lossy(&out.stderr).trim().to_string())
    }
}

fn exe() -> Result<String, String> {
    let p = std::env::current_exe().map_err(|e| e.to_string())?;
    // Linux adds this suffix when the binary was reinstalled while running.
    Ok(p.to_string_lossy().trim_end_matches(" (deleted)").to_string())
}

/// Window of the hub session tagged with this name, if it is open.
fn find(name: &str) -> Option<String> {
    let list = tmux(&["list-windows", "-t", "=hub", "-F", "#{window_id} #{@hub}"]).ok()?;
    list.lines()
        .filter_map(|l| l.split_once(' '))
        .find(|(_, tag)| *tag == name)
        .map(|(id, _)| id.to_string())
}

/// Show the menu, creating whatever is missing. `client` is set by the prefix+h binding.
pub fn show_menu(client: Option<&str>) -> Result<(), String> {
    let exe = exe()?;
    let inside = client.is_some() || std::env::var_os("TMUX").is_some();
    if tmux(&["has-session", "-t", "=hub"]).is_err() {
        if !inside {
            return Err(exec(&["new-session", "-s", SESSION, "-n", MENU, &exe, "--menu"]));
        }
        tmux(&["new-session", "-d", "-s", SESSION, "-n", MENU, &exe, "--menu"])?;
    } else if let Some(id) = find(MENU) {
        tmux(&["select-window", "-t", &id])?;
    } else {
        tmux(&["new-window", "-t", "=hub:", "-n", MENU, &exe, "--menu"])?;
    }
    match client {
        Some(c) => tmux(&["switch-client", "-c", c, "-t", "=hub"]).map(drop),
        None if inside => tmux(&["switch-client", "-t", "=hub"]).map(drop),
        None => Err(exec(&["attach-session", "-t", "=hub"])),
    }
}

fn exec(args: &[&str]) -> String {
    let e: io::Error = Command::new("tmux").args(args).exec();
    format!("tmux: {e}")
}

/// Called by the menu process: tag its window and bind prefix+h on the running server.
pub fn register() -> Result<(), String> {
    let pane = std::env::var("TMUX_PANE").map_err(|_| "run `hub`, not `hub --menu`")?;
    tmux(&["set-option", "-w", "-t", &pane, "@hub", MENU])?;
    let back = format!("'{}' --focus '#{{client_name}}'", exe()?);
    tmux(&["bind-key", "h", "run-shell", &back]).map(drop)
}

/// Jump to the item's window, or open it.
pub fn open(item: &Item) -> Result<(), String> {
    if let Some(id) = find(&item.label) {
        return tmux(&["select-window", "-t", &id]).map(drop);
    }
    if !Path::new(&item.dir).is_dir() {
        return Err(format!("{}: folder not found: {}", item.label, item.dir));
    }
    let hold = item.hold.to_string();
    tmux(&[
        "new-window", "-t", "=hub:", "-n", &item.label, "-c", &item.dir,
        "sh", "-c", WRAP, "hub", &item.cmd, &hold, &item.label,
    ])
    .map(drop)
}

/// Leave tmux and everything in it running.
pub fn detach() -> Result<(), String> {
    tmux(&["detach-client"]).map(drop)
}
