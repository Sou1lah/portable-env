#!/usr/bin/env bash
# Module: secrets and credentials. Read-only; reports where and what kind, never the value.
#   secrets          this user's logins, SSH keys, .env files, shell history and code folders
#   secrets REPO     one git repository including its whole history
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib.sh"
source "$SC_RUNTIME/security/leaks.sh"

rel() { printf '%s' "${1/#"$SC_HOME"/\~}"; }
# Settings inside a scanned repository must not run anything.
safe_git() { GIT_OPTIONAL_LOCKS=0 git -c core.fsmonitor=false -c core.hooksPath=/dev/null "$@"; }
sc_have gitleaks || sc_skip "" "gitleaks is missing, so files were not searched for secrets"
ADVICE="revoke and replace the key at its provider. Deleting the file does not undo a leak."

if [ -n "${1:-}" ]; then
  repo="$(cd "$1" 2>/dev/null && pwd -P)" || { echo "  No such folder: $1"; exit 1; }
  sc_have gitleaks || exit 3
  SC_LABEL="files" leak_scan full dir "$repo" || sc_gap "some files were not checked"
  sc_unreadable "$repo"
  if [ -e "$repo/.git" ]; then SC_LABEL="git history" leak_scan full git "$repo" || sc_gap "the git history was not fully checked"; fi
  echo "  $(wc -l 2>/dev/null < "$LEAKS" || echo 0) matches in $repo"
  leak_report "$(basename "$repo")" "$ADVICE If it was pushed, also clean the git history."
  exit 0
fi

# ── Saved logins ──────────────────────────────────────────────────
login() { # NAME FILE PATTERN ADVICE
  local f="$SC_HOME/$2" sev=low who="only this user can read it"
  [ -s "$f" ] && grep -qE "$3" "$f" 2>/dev/null || return 0
  if sc_exposed "$f"; then sev=critical; who="OTHER USERS can read it"; fi
  sc_add "$sev" "Saved login: $1" "~/$2 is plain text, $who. Fix: $4"
  sc_loose "$f" && sc_fix "$f" 600 "it holds a saved login"
}
login "Git passwords" .git-credentials '://' "use the desktop keyring: git config --global credential.helper libsecret"
login "GitHub CLI" .config/gh/hosts.yml 'oauth_token' "run: gh auth login, which can store it in the keyring"
login "npm" .npmrc '_authToken|_password' "use a short-lived token, or remove it when you are not publishing"
login "PyPI" .pypirc 'password' "use a token limited to one project"
login "netrc" .netrc 'password' "remove entries you no longer use"
login "Docker" .docker/config.json '"auth"[[:space:]]*:' "use a Docker credential helper"
login "Kubernetes" .kube/config 'token|client-key-data' "use short-lived logins"
login "AWS" .aws/credentials 'aws_secret_access_key' "use aws sso login"
login "Google Cloud" .config/gcloud/application_default_credentials.json 'refresh_token|private_key' "run: gcloud auth application-default revoke when done"
login "Azure" .azure/msal_token_cache.json '.' "run: az logout when done"
login "Claude Code" .claude/.credentials.json '.' "log out on PCs that are not yours"
login "Codex" .codex/auth.json '.' "log out on PCs that are not yours"
login "OpenCode" .local/share/opencode/auth.json '"(key|access|refresh)"' "log out on PCs that are not yours"
login "Gemini" .gemini/oauth_creds.json '.' "log out on PCs that are not yours"

# ── SSH keys ──────────────────────────────────────────────────────
keys=0
if [ -d "$SC_HOME/.ssh" ]; then
  sc_loose "$SC_HOME/.ssh" && sc_fix "$SC_HOME/.ssh" 700 "SSH folder"
  while IFS= read -r f; do
    keys=$((keys + 1))
    if sc_loose "$f"; then
      sc_add high "SSH key with weak permissions: $(basename "$f")" "$(rel "$f") has mode $(stat -c %a "$f"). Fix: use the protection center to make it private."
      sc_fix "$f" 600 "private SSH key"
    fi
    if sc_have ssh-keygen && ssh-keygen -y -P '' -f "$f" >/dev/null 2>&1 </dev/null; then
      sc_add medium "SSH key without a passphrase: $(basename "$f")" "Anyone who copies $(rel "$f") can use it. Fix: ssh-keygen -p -f $(rel "$f")"
    fi
  done < <(grep -lsE -m1 'BEGIN .*PRIVATE KEY' "$SC_HOME"/.ssh/* 2>/dev/null)
fi
sc_inv ssh_private_keys "$keys"

# ── .env files and git repositories ───────────────────────────────
skip=()
for d in "${SC_BULKY[@]}"; do skip+=(-E "$d"); done
envs=0; list=""
while IFS= read -r f; do
  case "$f" in *.example|*.sample|*.template|*.dist) continue ;; esac
  envs=$((envs + 1)); list="$list $(rel "$f")"
  if sc_exposed "$f"; then
    sc_add high ".env readable by other users: $(rel "$f")" "Fix: use the protection center to make it private."
    sc_fix "$f" 600 ".env file"
  fi
  if sc_have git && safe_git -C "$(dirname "$f")" ls-files --error-unmatch "$(basename "$f")" >/dev/null 2>&1; then
    sc_add high ".env saved in git: $(rel "$f")" "Everyone with the repository has it. Fix: replace the keys inside, then: git rm --cached, and add .env to .gitignore."
  fi
done < <(SC_LABEL=".env files" sc_timeout 90 fd -H -I -t f "${skip[@]}" '^\.env(\..+)?$' "$SC_HOME" 2>/dev/null)
sc_inv env_files "$envs"
[ "$envs" = 0 ] || sc_add info ".env files on this PC" "$envs files:$(printf '%s' "$list" | cut -c1-600)"

roots=(); repos=0
while IFS= read -r g; do
  repos=$((repos + 1))
  if [ -f "$g/config" ] && grep -qE 'url *= *https?://[^/@:]+:[^/@:]{6,}@' "$g/config" 2>/dev/null; then
    sc_add high "Password inside a git address: $(rel "$(dirname "$g")")" "It is in .git/config as plain text. Fix: replace the token, then: git remote set-url origin with the address without it."
  fi
  top="${g#"$SC_HOME"/}"; top="${top%%/*}"
  case "$top" in .*) continue ;; esac
  case " ${roots[*]:-} " in *" $top "*) ;; *) roots+=("$top") ;; esac
done < <(SC_LABEL="git repositories" sc_timeout 60 fd -H -I -d 6 "${skip[@]}" --prune '^\.git$' "$SC_HOME" 2>/dev/null | sed 's:/$::')
sc_inv git_repositories "$repos"
echo "  $keys SSH keys, $envs .env files, $repos git repositories"

# ── Search files for secrets ──────────────────────────────────────
sc_have gitleaks || exit 0
for f in .bash_history .zsh_history .local/share/fish/fish_history .python_history .psql_history .mysql_history .node_repl_history; do
  [ -s "$SC_HOME/$f" ] || continue
  sc_loose "$SC_HOME/$f" && sc_fix "$SC_HOME/$f" 600 "shell history"
  SC_LABEL="shell history" leak_scan full dir "$SC_HOME/$f" || sc_skip "Shell history:" "shell history was not fully checked"
done
[ ! -f "$SC_HOME/.local/share/atuin/history.db" ] || SC_LABEL="atuin history" leak_scan strict db "$SC_HOME/.local/share/atuin/history.db" || sc_skip "Shell history:" "shell history was not fully checked"
leak_report "Shell history" "$ADVICE Then delete those lines from the history."
for top in "${roots[@]:-}"; do
  [ -n "$top" ] || continue
  LEAK_MAX_MB=5 SC_LABEL="~/$top" leak_scan strict dir "$SC_HOME/$top" || { sc_skip "Code folders:" "~/$top was not fully checked"; sc_add low "Code folder check incomplete: ~/$top" "It took too long. Scan one project: supercheck secrets FOLDER"; }
done
[ "${#roots[@]}" = 0 ] || sc_unreadable "${roots[@]/#/$SC_HOME/}"
leak_report "Code folders" "$ADVICE To check a repository's history too: supercheck secrets FOLDER"
leak_repeats
exit 0
