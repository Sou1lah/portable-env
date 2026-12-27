#!/usr/bin/env bash
R="${PORTABLE_RUNTIME:-}"
[ -n "$R" ] || { echo "Not inside a portable session."; exit 1; }
status() { if command -v "$1" >/dev/null 2>&1; then printf '  ✔ %-16s %s\n' "$1" "$(command -v "$1")"; else printf '  ✘ %-16s (not available)\n' "$1"; fi; }
echo "── Shell & prompt ───────────────────────────────────────────"
for c in zsh iris starship atuin fzf zoxide eza lsd bat fd rg; do status "$c"; done
echo "── Files, editors, TUIs ─────────────────────────────────────"
for c in yazi nvim lazygit tmux btop opencode sqlite3 age; do status "$c"; done
echo "── Security / supercheck ───────────────────────────────────"
for c in supercheck lynis nmap gitleaks osqueryi trivy grype syft osv-scanner clamscan rkhunter tcpdump; do status "$c"; done
echo "── Host tools (used if present) ────────────────────────────"
for c in git gh curl wget python3 node npm ssh gpg; do status "$c"; done
echo
echo "Runtime: $R"
echo "Mode:    ${PORTABLE_MODE:-unknown}"
