# The vault passphrase, for unlock.sh, sync.sh and setup-vault.sh. Expects USB_DIR and AGE.
# It is typed once, kept in PASS only, and given to age through a pipe: never a file or an argument.
PASS=""; SHOW_PASS=""
ask_pass() { # PROMPT
  while :; do
    { printf '%s' "$1" > /dev/tty; } 2>/dev/null || { echo "Cannot ask for the passphrase: open a terminal and start it there." >&2; return 2; }
    if [ -n "$SHOW_PASS" ]; then IFS= read -r PASS < /dev/tty || return 2
    else IFS= read -rs PASS < /dev/tty || return 2; echo > /dev/tty; fi
    [ "$PASS" = "?" ] || return 0
    SHOW_PASS=1; echo "What you type is now visible." > /dev/tty
  done
}
# New passphrase, typed twice
new_pass() {
  local first
  while :; do
    ask_pass "Enter passphrase (? shows what you type): " || return
    if [ -z "$PASS" ]; then echo "It cannot be empty."; continue; fi
    first="$PASS"; ask_pass "Confirm passphrase: " || return
    [ "$PASS" != "$first" ] || return 0
    echo "They are not the same. Again."
  done
}
with_pass() { # AGE ARGUMENTS...
  PATH="$(dirname "$AGE"):$PATH" AGE_PASSPHRASE_FD=9 "$AGE" "$@" 9< <(printf '%s' "$PASS")
}
open_vault() { with_pass -d -j batchpass "$1"; }
# lock_vault ARCHIVE VAULT: encrypt, then prove that this passphrase opens it again
lock_vault() {
  with_pass -e -j batchpass -o "$2" "$1" && open_vault "$2" | cmp -s - "$1" && return 0
  rm -f "$2"; echo "The new vault could not be opened again, so it was not used." >&2; return 1
}
