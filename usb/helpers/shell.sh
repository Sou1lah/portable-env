#!/usr/bin/env bash
# The portable shell: zsh if there is one, otherwise bash with a small config. Arguments go to it.
if [ -x "$PORTABLE_RUNTIME/bin/zsh" ]; then
  exec "$PORTABLE_RUNTIME/bin/zsh" -d -i "$@"
elif command -v zsh >/dev/null 2>&1; then
  exec zsh -d -i "$@"
else
  exec bash --rcfile "$PORTABLE_RUNTIME/zsh/fallback.bashrc" -i "$@"
fi
