#!/usr/bin/env bash
# Compare the files in memory with the list made when the USB was written (manifest.sha256).
# Finds damaged and incomplete copies. It cannot prove that nobody changed both the files and the list.
# usage: verify.sh RUNTIME MANIFEST   prints the bad files; exit 0 fine, 1 bad files, 2 no list
set -uo pipefail
R="${1:?}"; list="${2:?}"
[ -s "$list" ] && command -v sha256sum >/dev/null 2>&1 || exit 2
cd "$R" || exit 1
if command -v split >/dev/null 2>&1; then
  out="$(SHELL=/bin/sh split -n r/4 --filter='sha256sum --quiet -c - 2>&1' "$list" 2>/dev/null)"
else out="$(sha256sum --quiet -c "$list" 2>&1)"; fi
out="$(printf '%s\n' "$out" | sed -nE 's/^(.*): FAILED.*$/\1/p' | sort -u)"
[ -z "$out" ] && exit 0
printf '%s\n' "$out"; exit 1
