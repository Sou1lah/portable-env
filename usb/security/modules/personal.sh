#!/usr/bin/env bash
# Module: personal data. Looks at file names, browser profiles and sharing. Never opens documents,
# and never reads passwords or cookies.
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib.sh"

skip=()
for d in "${SC_BULKY[@]}"; do skip+=(-E "$d"); done
docs='\.(pdf|docx?|odt|xlsx?|ods|csv|txt|md|jpe?g|png|heic|zip|rar|7z)$'
dirs=()
for d in Downloads Desktop Documents Pictures Public Data Bureau Documents Images Téléchargements; do
  [ -d "$SC_HOME/$d" ] && [ ! -L "$SC_HOME/$d" ] && dirs+=("$SC_HOME/$d")
done

[ "${#dirs[@]}" = 0 ] || sc_unreadable "${dirs[@]}"

# names SEVERITY TITLE REGEX ADVICE
names() {
  local hits n
  [ "${#dirs[@]}" -gt 0 ] || return 0
  hits="$(SC_LABEL="$2" sc_timeout 60 fd -i -t f -d 7 "${skip[@]}" "$3" "${dirs[@]}" 2>/dev/null | grep -iE "$docs" | sort -u)"
  n="$(printf '%s' "$hits" | grep -c .)"
  sc_inv "$2" "$n"
  echo "  $2: $n"
  [ "$n" = 0 ] || sc_add "$1" "$2" "$n files, by name only: $(printf '%s\n' "$hits" | head -n 6 | sed "s#^$SC_HOME#~#" | paste -sd ';' | sed 's/;/ ; /g' | cut -c1-560) Fix: $4"
}
edge='(^|[^a-z])'; end='([^a-z]|$)'
names high "Files that look like saved passwords" "${edge}(passwords?|passwd|mots?.?de.?passe|recovery.?codes?|backup.?codes?|seed.?phrase|credentials|client_secret.*)${end}" "move them into a password manager, then delete the files."
names medium "Identity documents" "${edge}(passports?|passeport|identity.?card|carte.?(d.?)?identit.*|cni|driv(er|ing).?licen[cs]e|permis.?(de.?)?conduire|birth.?certificate|acte.?(de.?)?naissance|visa|residence.?permit)${end}" "keep them in an encrypted folder instead of Downloads or Desktop."
names medium "Financial documents" "${edge}(iban|rib|bank.?statement|relev[eé].?(de.?)?(compte|bancaire).*|payslip|salary|bulletin.?(de.?)?paie|fiche.?(de.?)?paie|tax.?return|imp[oô]ts?|ccp)${end}" "keep them in an encrypted folder."
names low "Medical documents" "${edge}(medical|m[eé]dical|ordonnance|prescription|analyses?.?(de.?)?sang)${end}" "keep them in an encrypted folder."

# ── Browsers ──────────────────────────────────────────────────────
db() { sqlite3 "file:$(printf %s "$1" | sed 's/%/%25/g;s/?/%3f/g;s/#/%23/g')?immutable=1" "$2" 2>/dev/null; }
browser() { # NAME ROOT
  local name="$1" root="$SC_HOME/$2" p n saved=0 cards=0 wide=0 list="" m
  [ -d "$root" ] || return 0
  for p in "$root"/Default "$root"/Profile\ *; do
    [ -d "$p" ] || continue
    if [ -f "$p/Login Data" ]; then n="$(db "$p/Login Data" 'select count(*) from logins where blacklisted_by_user = 0')"; saved=$((saved + ${n:-0})); fi
    if [ -f "$p/Web Data" ]; then n="$(db "$p/Web Data" 'select count(*) from credit_cards')"; cards=$((cards + ${n:-0})); fi
    for m in "$p"/Extensions/*/*/manifest.json; do
      [ -f "$m" ] && grep -qE '<all_urls>|"(\*|https?)://\*/\*"' "$m" || continue
      wide=$((wide + 1))
      n="$(sqlite3 :memory: "select json_extract(readfile('$(printf %s "$m" | sed "s/'/''/g")'), '\$.name')" 2>/dev/null)"
      case "$n" in ''|__MSG_*) n="$(basename "$(dirname "$(dirname "$m")")")" ;; esac
      list="$list ; $n"
    done
  done
  sc_inv "$name" "$saved saved passwords, $cards cards, $wide extensions that can read every site"
  echo "  $name: $saved saved passwords, $wide powerful extensions"
  [ "$saved" = 0 ] || sc_add low "$name: saved passwords" "$saved passwords can be opened by anyone using this unlocked account. Fix: use a password manager with its own master password."
  [ "$cards" = 0 ] || sc_add low "$name: saved payment cards" "$cards cards. Fix: remove them in the browser settings if this PC is shared."
  [ "$wide" = 0 ] || sc_add low "$name: extensions that can read every site" "$wide extensions:$(printf '%s' "${list# ;}" | cut -c1-500) Fix: remove the ones you do not use."
  if sc_exposed "$root"; then
    sc_add critical "$name: other users can open its profile" "It holds your login sessions. Fix: use the protection center to make it private."
    sc_fix "$root" 700 "$name profile"
  fi
}
browser Chrome .config/google-chrome
browser Chromium .config/chromium
browser Brave .config/BraveSoftware/Brave-Browser
browser Edge .config/microsoft-edge
browser Vivaldi .config/vivaldi
for r in .mozilla/firefox .config/mozilla/firefox .zen .config/zen; do
  for f in "$SC_HOME/$r"/*/logins.json; do
    [ -f "$f" ] || continue
    n="$(grep -o '"encryptedPassword"' "$f" | wc -l)"
    [ "$n" = 0 ] || sc_add low "Firefox or Zen: saved passwords in ~/$r" "$n passwords. Without a primary password, anyone with these files can read them. Fix: Settings, Privacy, Use a Primary Password."
  done
done

# ── Sharing ───────────────────────────────────────────────────────
if sc_exposed "$SC_HOME"; then
  sc_add medium "Home folder open to other users" "Mode $(stat -c %a "$SC_HOME"). Fix: use the protection center to make it private."
  sc_fix "$SC_HOME" 700 "Your whole home folder is open to other users. Say no if a web server (XAMPP, Apache) serves files from it"
  ww="$(SC_LABEL="shared files" sc_timeout 20 find "$SC_HOME" -xdev -maxdepth 3 -perm -0002 ! -type l ! -type s 2>/dev/null | head -n 8 | sed "s#^$SC_HOME#~#" | paste -sd ' ')"
  [ -z "$ww" ] || sc_add high "Other users can change files in your home" "$ww Fix: chmod o-w on these."
fi
shares="$(ls /var/lib/samba/usershares 2>/dev/null | paste -sd ' ')"
[ -z "$shares" ] || sc_add medium "Folders shared on the network" "$shares Fix: remove shares you no longer use."
exit 0
