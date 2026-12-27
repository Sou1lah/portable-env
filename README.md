<div align="center">

<img src="docs/images/banner.png" alt="PORTABLE: your dev workspace and security toolkit on a USB stick" width="100%">

<br>

<img src="https://img.shields.io/badge/platform-Linux_x86__64-00f0ff?style=for-the-badge&labelColor=0a0512" alt="Linux x86_64">
<img src="https://img.shields.io/badge/runs_in-RAM-ff1f8f?style=for-the-badge&labelColor=0a0512" alt="Runs in RAM">
<img src="https://img.shields.io/badge/vault-age_encrypted-39ff14?style=for-the-badge&labelColor=0a0512" alt="Vault encrypted with age">
<img src="https://img.shields.io/badge/works-offline-ffe600?style=for-the-badge&labelColor=0a0512" alt="Works offline">

<h3>Plug it in. Type your passphrase. Work. Wipe.</h3>

<a href="#features">Features</a> &nbsp;|&nbsp; <a href="#super-check">Super Check</a> &nbsp;|&nbsp; <a href="#agentguard">AgentGuard</a> &nbsp;|&nbsp; <a href="#start">Start</a> &nbsp;|&nbsp; <a href="#where-it-runs">Where it runs</a> &nbsp;|&nbsp; <a href="#build">Build</a>

<br><br>

<img src="docs/images/menu.png" alt="The PORTABLE menu with Work, Scan, Results, System and Session columns" width="92%">

</div>

## Features

<img src="docs/images/features.png" alt="Six features: plug in, runs in RAM, encrypted vault, Super Check, AgentGuard, you decide" width="100%">

- **A whole workspace:** zsh, Neovim (AstroNvim), OpenCode AI, tmux, yazi, lazygit, fzf, btop and more. Nothing to install.
- **Find anything:** press <kbd>Ctrl</kbd>+<kbd>P</kbd> in the menu and type.
- **Online or offline:** choose at the start, switch at any time.
- **Built for accidents:** it handles a pulled USB, a crash, a second start, damaged files and too little memory.
- **Reports in Neovim:** browse the scans of every PC you checked, or open them as HTML.

<div align="center"><img src="docs/images/palette.png" alt="Searching the menu for scan" width="80%"></div>

## Super Check

| Scan | What it looks for |
|------|-------------------|
| System info | hardware, system and software overview |
| System security | firewall, SSH, disk encryption, screen lock, Lynis audit |
| Secrets and keys | saved logins, SSH keys, `.env` files, keys in code and shell history |
| AI agent privacy | what your coding agents store and may do |
| Personal data | documents, browser profiles and backups left open |
| Network | open ports on this PC; another device only after you confirm it |
| Malware | ClamAV |
| Vulnerabilities | known flaws in installed software |
| Residual traces | trash, crash dumps, swap |
| OS database | the whole system as SQLite, ready for SQL |

Each finding says **where** it is, **why** it matters, **how sure** the scan is and **what to do**. A scan that could not see everything says so and is never shown as complete.

## AgentGuard

See what Claude Code, Codex, Gemini, Copilot, Cursor, OpenCode, VS Code, Windsurf and others can reach on your PC.

<div align="center"><img src="docs/images/agents.png" alt="Map of AI agents with their permissions and MCP servers" width="92%"></div>

### Nothing is fixed behind your back

<div align="center"><img src="docs/images/protect.png" alt="The protection center shows a change and asks before doing it" width="80%"></div>

## Start

```bash
./start.sh --check     # does this PC support it? changes nothing
./start.sh             # choose a mode, unlock the vault, work
./start.sh --wipe      # end the session and remove it from this PC
```

> [!IMPORTANT]
> Nobody can open the vault without your passphrase, and there is no reset. Try it once on another keyboard before you rely on it.

## Where it runs

| System | State |
|--------|-------|
| Fedora 44 | tested on a real PC |
| Debian 12, Ubuntu 24.04, Arch | scans tested in containers |
| Windows | not supported; `windows-check.cmd` only shows what the PC offers |
| macOS, ARM | not supported |

**What it does not promise:** the system you plug into can log that a USB was connected and which programs ran. PORTABLE removes its own files, but it cannot leave zero traces. Do not type your passphrase on a PC you do not trust. Only scan devices you are allowed to scan.

## Build

Needs a Linux x86_64 PC with `podman`, `rsync`, `zstd`, `python3`, and your own Neovim setup in `~/.local/share/nvim`.

```bash
bash scripts/fetch-binaries.sh     # download the tools
bash scripts/build-sqlite.sh       # static sqlite3
bash scripts/build-menu.sh         # the menu, written in Rust
bash scripts/prepare-nvim.sh       # pack Neovim plugins
bash build.sh "/run/media/$USER/PORTABLE"
```

OpenCode and Iris are not downloaded by these scripts: copy their programs to `vendor/bin/linux-x86_64/` yourself. Tests are in `test/`. The full manual is [usb/README.md](usb/README.md).

<div align="center"><sub>Built with age, tmux, Neovim, osquery, gitleaks, Lynis, Trivy, Grype, OSV-Scanner, ClamAV, Nmap and Ratatui.</sub></div>

## License

[MIT](LICENSE). The bundled zsh plugins keep their own licenses.
