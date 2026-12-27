# portable-env zshrc — everything lives in the ephemeral runtime
[[ -n "${PORTABLE_RUNTIME:-}" ]] || return

export SHELL="${PORTABLE_RUNTIME}/bin/zsh"
[ -x "$SHELL" ] || export SHELL="$(command -v zsh)"

# History lives in the RAM runtime (private); only `sync` persists it.
export HISTFILE="$PORTABLE_RUNTIME/private/history/zsh_history"
export HISTSIZE=20000
export SAVEHIST=20000
setopt appendhistory
setopt sharehistory
setopt hist_ignore_space
setopt hist_ignore_dups
setopt hist_reduce_blanks
setopt prompt_subst
setopt interactive_comments

# Stty: disable flow control so Ctrl-S works for tmux prefix
[[ -t 1 ]] && stty -ixon 2>/dev/null

# ── Completions & line editing ─────────────────────────────────────
autoload -Uz compinit && compinit -D -d "$PORTABLE_RUNTIME/cache/zcompdump"
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
bindkey '^[[A' up-line-or-beginning-search
bindkey '^[[B' down-line-or-beginning-search
bindkey '^H' backward-kill-word

# ── Prompt: starship (noctalia palette) ───────────────────────────
if command -v starship >/dev/null 2>&1; then
  eval "$(starship init zsh)"
fi

# ── Autocomplete / search / navigation ────────────────────────────
if command -v iris >/dev/null 2>&1; then
  eval "$(iris init zsh)"
fi
if command -v fzf >/dev/null 2>&1; then
  source <(fzf --zsh) 2>/dev/null || true
  export FZF_CTRL_T_OPTS="--height 100% --layout reverse --prompt '🔎 ' --pointer '👉' --marker '⇒' --preview 'if [ -d {} ]; then eza --icons --color=always --tree {} | head -200; elif file --mime-type {} 2>/dev/null | grep -q image; then echo \"🖼  {}\"; else bat --style=numbers --color=always --line-range=:120 {} 2>/dev/null; fi'"
  export FZF_CTRL_T_COMMAND="ls -A"
fi
if command -v zoxide >/dev/null 2>&1; then
  eval "$(zoxide init zsh)"
fi
if command -v atuin >/dev/null 2>&1; then
  eval "$(atuin init zsh --disable-up-arrow)"
fi
if [ -r "$PORTABLE_RUNTIME/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh" ]; then
  source "$PORTABLE_RUNTIME/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh"
  ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=#665c54'
fi
if [ -r "$PORTABLE_RUNTIME/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh" ]; then
  source "$PORTABLE_RUNTIME/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
fi

# ── Aliases ────────────────────────────────────────────────────────
if command -v eza >/dev/null 2>&1; then
  alias ls='eza --icons --group-directories-first'
  alias l='eza -l --icons --group-directories-first'
  alias la='eza -la --icons --group-directories-first'
  alias lla='eza -la --icons --group-directories-first'
  alias lt='eza --tree --icons --level=2'
elif command -v lsd >/dev/null 2>&1; then
  alias ls='lsd'
  alias l='lsd -l'; alias la='lsd -a'; alias lla='lsd -la'; alias lt='lsd --tree'
fi
alias c='clear'
alias vim='nvim'
alias vi='nvim'
alias t='tmux'
alias ta='tmux attach'
alias ll='ls -la'
alias grep='grep --color=auto'
alias ports='ss -tulpn 2>/dev/null || netstat -tulpn 2>/dev/null'
alias myip='hostname -I 2>/dev/null || ipconfig getifaddr en0'
alias home-host='cd "$PORTABLE_RUNTIME/home/host"'

# tmux wired to this runtime's own socket + config
tmux() {
  command tmux -S "$PORTABLE_RUNTIME/tmux.sock" -f "$XDG_CONFIG_HOME/tmux/tmux.conf" "$@"
}

tkeys() {
  printf '\n\033[1;36m%-18s %-28s\033[0m\n' 'SHORTCUT' 'ACTION'
  printf '%-18s %-28s\n' '---------------' '---------------------------'
  printf '%-18s %-28s\n' 'Ctrl-S, l' 'Split pane horizontally'
  printf '%-18s %-28s\n' 'Ctrl-S, u' 'Split pane vertically'
  printf '%-18s %-28s\n' 'Ctrl-S, g' 'New window'
  printf '%-18s %-28s\n' 'Ctrl-S, n / p' 'Next / previous window'
  printf '%-18s %-28s\n' 'Ctrl-S, r' 'Reload tmux config'
  printf '%-18s %-28s\n' 'Ctrl-S, [ ' 'Copy mode (vi keys)'
  printf '\n'
}

y() {
  local tmp cwd
  tmp="$(mktemp 2>/dev/null || echo "$PORTABLE_RUNTIME/tmp/yazi-cwd.$$")"
  yazi --cwd-file="$tmp" "$@"
  cwd="$(cat -- "$tmp" 2>/dev/null)"
  rm -f -- "$tmp"
  [ -n "$cwd" ] && cd -- "$cwd"
}

sync() {
  if [ ! -f "$PORTABLE_USB/sync.sh" ]; then
    echo "USB not mounted — cannot sync."; return 1
  fi
  bash "$PORTABLE_USB/sync.sh" "$@"
}

help() { bash "$PORTABLE_RUNTIME/helpers/help.sh"; }
tools() { bash "$PORTABLE_RUNTIME/helpers/tools.sh"; }
portable-mode() { echo "mode=${PORTABLE_MODE:-?} runtime=$PORTABLE_RUNTIME usb=$PORTABLE_USB"; }

export PAGER=less
export LESS='-R'
export EDITOR=nvim
export VISUAL=nvim

# The session is wiped by helpers/watch.sh, so closing this shell only closes its window.
source "$PORTABLE_RUNTIME/helpers/menu.sh"
