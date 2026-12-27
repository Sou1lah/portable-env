# Session commands. Sourced by zsh and by the bash fallback.
menu() { command tmux -S "$PORTABLE_RUNTIME/tmux.sock" select-window -t '=hub:menu'; }
wipe() {
  printf 'Wipe the session? Anything not saved with sync is lost. [y/N] '
  read -r REPLY
  [ "$REPLY" = y ] && command tmux -S "$PORTABLE_RUNTIME/tmux.sock" kill-server
}
