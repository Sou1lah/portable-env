#!/usr/bin/env bash
# Module: residual traces. Forgotten copies of data: trash, old backups, crash dumps, swap. Read-only.
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib.sh"

size() { local s; s="$(SC_SOFT=1 SC_LABEL="size of ${1##*/}" sc_timeout 15 du -sh "$1" 2>/dev/null | cut -f1)"; echo "${s:-size unknown}"; }
skip=()
for d in "${SC_BULKY[@]}"; do skip+=(-E "$d"); done

trash="$SC_HOME/.local/share/Trash"
n="$(find "$trash/files" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l)"
sc_inv trash "$n items, $(size "$trash")"
echo "  Trash: $n items"
[ "$n" = 0 ] || sc_add low "Trash is not empty" "$n items, $(size "$trash"). Anyone using this account can restore them. Fix: empty it once you are sure."

old="$(SC_LABEL="old backups" sc_timeout 90 fd -H -I -t f --changed-before 180d "${skip[@]}" '\.(bak|old|sql|dump|sql\.gz|tar|tar\.gz|tgz|zip|7z|rar)$' "$SC_HOME" 2>/dev/null)"
n="$(printf '%s' "$old" | grep -c .)"
sc_inv old_backups_and_archives "$n"
echo "  Old backups and archives: $n"
[ "$n" = 0 ] || sc_add low "Old backups and archives" "$n older than 6 months, for example: $(printf '%s\n' "$old" | grep -iE 'backup|\.(bak|old|sql|dump)' | head -n 6 | sed "s#^$SC_HOME#~#" | paste -sd ';' | sed 's/;/ ; /g' | cut -c1-500) Fix: delete what you no longer need, or move it to an encrypted disk."

n="$(find /var/lib/systemd/coredump -name "core.*.$(id -u).*" 2>/dev/null | wc -l)"
sc_inv crash_dumps "$n"
echo "  Crash dumps: $n"
[ "$n" = 0 ] || sc_add low "Crash dumps of your programs" "$n dumps in /var/lib/systemd/coredump. A dump is a copy of the program's memory and can hold passwords. Fix: sudo coredumpctl can list them; delete old ones."

sc_inv cache_size "$(size "$SC_HOME/.cache")"
for f in .bash_history .zsh_history .local/share/atuin/history.db .python_history; do
  [ -s "$SC_HOME/$f" ] && sc_inv "history ~/$f" "$(size "$SC_HOME/$f")"
done

# Swap and hibernation keep copies of memory on disk.
while read -r dev _; do
  case "$dev" in /dev/zram*|'') continue ;; esac
  if ! lsblk -sno TYPE "$dev" 2>/dev/null | grep -q crypt && [ "$(sc_disk_encrypted)" != yes ]; then
    sc_add medium "Swap is not encrypted" "$dev can keep passwords and keys from memory after shutdown. Fix: use zram, or encrypt the disk."
  fi
done < <(tail -n +2 /proc/swaps)
if [ "$(sc_disk_encrypted)" = no ]; then
  sc_add low "Deleted files may be recoverable" "The disk is not encrypted, so deleted data can often be read back until it is overwritten. Fix: encrypt the disk; SSDs also need trim (sudo systemctl enable fstrim.timer)."
fi
exit 0
