# portable-env

A plug-and-play, password-gated, **ephemeral** Linux developer workspace on a USB stick.
Everything runs from RAM (`/run/user/<uid>/portable-*` or `/dev/shm/portable-*`); when you wipe the session
(or unplug the USB) the runtime and all private data are wiped from the PC. Only an encrypted
vault (`auth/vault.age`) stays on the USB.

## Quick start

```bash
# from the USB mount
./start.sh                 # unlock vault -> animated menu in tmux; run again to rejoin
./start.sh --offline       # or --online: skip the mode question
./start.sh --check         # does this PC support PORTABLE? changes nothing
./start.sh --wipe          # end the session and erase it from the PC
./start.sh --exec 'supercheck quick'   # one-off command inside the environment
```

First launch creates `auth/vault.age` (age passphrase encryption). `sync` inside the session
asks for that passphrase once and re-encrypts changed private state (history, notes, host DB, secrets, git/copilot config) back to
the USB. `sync --change` sets a new passphrase; the vault from before the last save stays as
`auth/vault.age.previous`. Without a passphrase that fits, nobody can open a vault.

## What's inside

- **Shell:** zsh + Starship + Iris autocomplete + fzf + zoxide + Atuin + autosuggestions/syntax highlighting (bash fallback if zsh missing).
- **Editor:** bundled Neovim 0.13 with slim AstroNvim, blink.cmp + Copilot, treesitter parsers, pre-installed LSPs (`lua-language-server`, `gopls`, `bash-language-server`, `pyright`, `rust-analyzer`, `stylua`, `shfmt`, `prettier`).
- **AI:** OpenCode with sanitized portable config (agents/commands/skills/themes/fallback plugin).
- **Tools:** yazi, lazygit, tmux (prefix `C-s`), btop, bat, eza, fd, rg, git, age, sqlite3, supercheck.
- **Diagnostics & security (`supercheck`):** per-PC findings DB in the encrypted vault.
  - `supercheck` (interactive menu), `supercheck quick`, `supercheck full`
  - `supercheck system|osdb|secrets|agents|personal|net|malware|vuln|traces`: one area each; `full` runs all
  - Every scan ends as completed, partial, failed, skipped or cancelled, with the reason. Reports say INCOMPLETE ASSESSMENT until every scan completed; without root some never do. `coverage` lists them
  - Results are saved after every scan to `auth/scans.age`, encrypted with a key that is inside the vault. A vault from before this asks for its passphrase once more to store that key
  - `net` only looks at this PC and sends nothing. `netscan TARGET` scans another device or a range up to /24, after you type the target again to confirm you are authorized
  - `osdb` stores programs, users, ports, startup items, installed software and more in one SQLite database with osquery; `sql` reads it. Command lines, environment variables and shell history are never stored. `osdb --root` adds a few tables through sudo
  - `secrets` finds saved logins, SSH keys, `.env` files and keys in shell history and code; `secrets FOLDER` also searches that repository's git history
  - `agents` searches the sessions, databases, settings and MCP files of Claude Code, OpenCode, Codex, Gemini, Copilot, Cursor, VS Code, Windsurf, Continue and Aider
  - Scans only read, and only this user's files. A found key is never stored: only its type, file and line
  - `agents` also reads MCP servers and permissions, and draws what each agent can reach (`map`). It judges settings, not what a server really does
  - Every finding says where, why it matters, how sure it is and what to do. `ignore <id> [why]` hides a false alarm; a fixed problem that returns is marked reopened
  - `compare [first]` shows what changed between scans, `health` what each scan can do on this PC, `privacy` checks PORTABLE itself
  - `protect` shows each change first, asks, applies it, checks it and logs it (`actions`); `undo` reverts them. Nothing is automatic
  - Follows the session mode. Offline uses the databases on the USB; online looks packages up at osv.dev (sends their names and versions). Switch with `netmode online|offline` or the menu. The mode does not block other programs.
  - `supercheck findings|history|report|show <id>|ignore <id>|unignore <id>|note <text>|update`
  - `supercheck reports` (menu: `r`): browse the reports of every PC in Neovim
  - Reports: HTML + JSON in `$PORTABLE_RUNTIME/private/hostdb/hosts/<hostkey>/reports/`
  - Bundled `lynis`, `trivy`, `grype`, `syft`, `osv-scanner`, `gitleaks`, `osquery`, `nmap`, `clamscan`. Scanner databases live on the USB under `security/databases/`.
- **Portable helpers:** `menu` (edit `helpers/menu.toml`), `help`, `tools`, `tkeys`, `y` (yazi with cd), `tmux` (runtime-private socket), `sync`, `home-host`, `portable-mode`.

## Where it runs

| System | State |
|--------|-------|
| Fedora 44 | tested on a real PC |
| Debian 12, Ubuntu 24.04, Arch | scans tested in containers; the full session is not tested on a real PC |
| Windows | not supported. `windows-check.cmd` only looks at the PC and saves what it found in `reports/` |
| Windows with WSL 2 | untested; scans would see the Linux system, not Windows |
| macOS, ARM | not supported, no tools for them on the USB |

At start every file loaded from the USB is compared with `manifest.sha256`. This finds damage, not
an attacker, who could change that list too.

## Layout (USB)

```
start.sh setup-vault.sh unlock.sh sync.sh README.md
auth/            vault.age (encrypted private state)
bin/<plat>/      static tools + opencode
config/          zsh + XDG configs (nvim, opencode, starship, atuin, tmux, git, yazi, ...)
runtime/         env-runtime.tar.gz (nvim plugins, treesitter, LSPs, nvim tree)
security/        supercheck + modules + bundled lynis
helpers/         banner, cleanup, help, tools, supercheck wrapper
private-template/  initial contents of the encrypted vault
reports/         scratch dir (private reports live inside the vault)
```

## Build / maintain (repo)

```bash
bash scripts/fetch-binaries.sh     # static binaries + neovim + lynis -> vendor/
bash scripts/prepare-nvim.sh       # stage AstroNvim plugins/LSPs from host -> vendor/stage
bash scripts/build-menu.sh         # static portable-menu from menu/ (needs podman)
bash scripts/build-sqlite.sh       # static sqlite3 (needs podman); run after fetch-binaries.sh
bash build.sh "/run/media/$USER/PORTABLE"
```

Requires: Linux x86_64 host with `rsync`, `tar`, `zstd`, `python3`, and host Neovim data at
`~/.local/share/nvim` (override with `HOST_NVIM_DATA`). Binaries are vendored under `vendor/`.
