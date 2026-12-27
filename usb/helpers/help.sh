#!/usr/bin/env bash
cat <<'EOF'
════════════════════════════════════════════════════════════════
 portable-env — quick reference
════════════════════════════════════════════════════════════════
  F12 or menu       back to the main menu (each item is a tmux window)
  q in the menu     leave; start.sh brings you back without the passphrase
  wipe              end the session and erase it from this PC
  help              this overview
  start.sh --check  (outside a session) does this PC support PORTABLE? changes nothing
  tools             list available bundled tools
  supercheck        PC diagnostics & security toolkit (interactive)
  supercheck quick  fast summary run (system + network + security)
  supercheck full   every scan (several minutes)
  supercheck protect    review fixes, apply them one at a time; supercheck undo reverts
  supercheck map | compare | health | privacy   agent access, changes, scanner state, self-check
  supercheck reports    browse all reports in Neovim (menu: r)
  supercheck vuln   follows the mode below; add --online or --offline to override once
  netmode           show the mode; netmode online | offline switches it
  supercheck update     download or remove the offline databases

  nvim              Neovim (AstroNvim + blink.cmp + Copilot)
  opencode          AI coding agent
  tmux / ta         tmux (prefix C-s; tkeys for keybinds)
  yazi, lazygit, btop, atuin, fzf, zoxide, eza, bat, fd, rg

  sync              save private state to the encrypted USB vault, same passphrase
  sync --change     choose a new passphrase
  hosthome          cd to this PC's real home folder (~/host)
  portable-mode     show whether runtime is RAM or cache fallback

DATA
  Everything you create while inside lives in the RAM runtime and is
  wiped by Wipe and exit or USB unplug. Scan results are saved to the USB by themselves,
  encrypted, after every scan. Notes, history and secrets/ only when you sync.
  The host's own OS logs are outside our control.

SECURITY
  supercheck system   → system info, lynis, disk encryption, screen lock
  supercheck osdb     → this system as one SQLite database (osquery); --root adds the sudo tables
  supercheck sql      → look inside it: sql processes | users | ports | startup | software
  supercheck secrets  → saved logins, SSH keys, .env, shell history, code
  supercheck secrets FOLDER   → one project, including its git history
  supercheck agents   → AI agent sessions, settings and MCP files
  supercheck personal → private documents (by name), browsers, sharing
  supercheck traces   → trash, old backups, crash dumps, swap
  supercheck vuln     → trivy / grype / syft / osv-scanner on home dir
  supercheck net      → open ports, VPN and DNS of this PC only; sends nothing
  supercheck netscan TARGET → open ports of another device, after you confirm you are authorized
  supercheck coverage → which scans completed, and what the others did not check
  supercheck malware  → ClamAV, bundled
  Scans only read. Found keys are never stored: only their type, file and line.
  Files are private under $PORTABLE_RUNTIME/private; vault: $PORTABLE_USB/auth/vault.age
════════════════════════════════════════════════════════════════
EOF
