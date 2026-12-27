# Minimal fallback when zsh is not installed on the host (bash)
[[ -n "${PORTABLE_RUNTIME:-}" ]] || return
export HISTFILE="$PORTABLE_RUNTIME/private/history/bash_history"
export HISTSIZE=20000 SAVEHIST=20000
shopt -s histappend checkwinsize 2>/dev/null || true

if command -v starship >/dev/null 2>&1; then eval "$(starship init bash)"; fi
if command -v fzf >/dev/null 2>&1; then eval "$(fzf --bash 2>/dev/null)"; fi
if command -v zoxide >/dev/null 2>&1; then eval "$(zoxide init bash)"; fi
if command -v eza >/dev/null 2>&1; then
  alias ls='eza --icons --group-directories-first'
  alias ll='eza -la --icons --group-directories-first'
elif command -v lsd >/dev/null 2>&1; then
  alias ls='lsd'; alias ll='lsd -la'
fi
alias vim='nvim' c='clear' t='tmux' ta='tmux attach'
alias home-host='cd "$PORTABLE_RUNTIME/home/host"'
help() { bash "$PORTABLE_RUNTIME/helpers/help.sh"; }
tools() { bash "$PORTABLE_RUNTIME/helpers/tools.sh"; }
sync() { bash "$PORTABLE_USB/sync.sh" "$@"; }
portable-mode() { echo "mode=${PORTABLE_MODE:-?} runtime=$PORTABLE_RUNTIME usb=$PORTABLE_USB"; }
PS1='\u@\h:\w\$ '
cd "$HOME/host" 2>/dev/null || cd "$HOME"

. "$PORTABLE_RUNTIME/helpers/menu.sh"
