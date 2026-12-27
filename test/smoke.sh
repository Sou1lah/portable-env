#!/usr/bin/env bash
# End-to-end check in a throwaway copy: open, leave, rejoin, wipe, unplug.
set -euo pipefail
# shellcheck source=test/session.sh
. "$(dirname "${BASH_SOURCE[0]}")/session.sh"

open; see 'nter passphrase'; term send-keys smoke-test Enter; see onfirm; term send-keys smoke-test Enter
see "Choose a mode"; term send-keys 2 Enter; see SESSION; see offline; echo "ok: first launch"
sleep 1; term send-keys q; see LEFT; open; see SESSION; echo "ok: rejoined without passphrase"
sleep 1; term send-keys q; see LEFT; term kill-server; sleep 0.5
term new-session -d -x 130 -y 38 "bash '$STICK/start.sh' --online; echo LEFT; sleep 60"
see 'NET online'; see SESSION; echo "ok: rejoined and switched to online"
bash "$STICK/start.sh" --wipe; wiped "wipe"
open; see "Choose a mode"; term send-keys Enter; see 'VAULT LOCKED'; term send-keys smoke-test Enter; see SESSION; echo "ok: vault unlocked"
mv "$STICK/start.sh" "$STICK/gone"; wiped "unplug"
echo "All good."
