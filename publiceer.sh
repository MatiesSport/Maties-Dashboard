#!/bin/bash
# publiceer.sh - zet het Maties Sport Security Dashboard live op GitHub Pages.
#
# Gebruik (in Terminal, in deze map):
#   ./publiceer.sh "korte omschrijving van de wijziging"
#   ./publiceer.sh --nieuw-wachtwoord      (opgeslagen wachtwoord vergeten/vervangen)
#
# Wat het doet:
#   1. pakt de onversleutelde bron (dashboard-bron.html, staat NIET in git)
#   2. versleutelt die met StatiCrypt tot index.html (zelfde salt, dus
#      "Remember me" blijft werken voor wie al ingelogd is)
#   3. commit index.html en pusht naar zowel main als site
#   4. wacht tot https://maties-sport-security.github.io/Maties-Dashboard/ de nieuwe versie toont
#
# Het wachtwoord staat alleen in de macOS-sleutelhanger (Keychain), nooit in de repo.

set -euo pipefail
cd "$(dirname "$0")"

BRON="${MS_BRON:-dashboard-bron.html}"
SITE_URL="${MS_SITE_URL:-https://maties-sport-security.github.io/Maties-Dashboard/}"
SALT="0dbcb0947501cbd9ea2e599769ece45d"
STATICRYPT="staticrypt@3.5.4"
KC_SERVICE="maties-dashboard-staticrypt"
KC_ACCOUNT="${USER:-maties}"
WACHT_MAX="${MS_WACHT_MAX:-60}"         # x 10 seconden = 10 minuten wachten op GitHub Pages

rood() { printf '\033[31m%s\033[0m\n' "$*"; }
groen() { printf '\033[32m%s\033[0m\n' "$*"; }
stap() { printf '\n\033[1m%s\033[0m\n' "$*"; }
stop() { rood "STOP: $*"; exit 1; }
hash() { shasum -a 256 "$1" | cut -d' ' -f1; }

heeft_keychain() { command -v security >/dev/null 2>&1; }
wachtwoord_wissen() {
  if heeft_keychain; then
    security delete-generic-password -s "$KC_SERVICE" -a "$KC_ACCOUNT" >/dev/null 2>&1 || true
  fi
}

if [ "${1:-}" = "--nieuw-wachtwoord" ]; then
  wachtwoord_wissen
  echo "Opgeslagen wachtwoord gewist. Bij de volgende keer publiceren vraag ik het opnieuw."
  exit 0
fi

BERICHT="${1:-Dashboard update $(date '+%Y-%m-%d %H:%M')}"

# ---------------------------------------------------------------- controles
stap "1/6  Controles"
for c in git node npx curl shasum; do
  command -v "$c" >/dev/null 2>&1 || stop "'$c' ontbreekt. Zie HOE-PUBLICEREN.md, stap 1."
done
[ -f "$BRON" ] || stop "$BRON niet gevonden in $(pwd). Laat Claude de nieuwe versie hier neerzetten."
grep -q '<title>Maties Sport Security Dashboard' "$BRON" || stop "$BRON lijkt niet op het dashboard (titel ontbreekt)."
tail -c 200 "$BRON" | grep -qi '</html>' || stop "$BRON is niet compleet (geen </html> aan het eind)."
git check-ignore -q "$BRON" || stop "$BRON staat niet in .gitignore. Zo zou de onversleutelde versie in git kunnen komen."
echo "Bron: $BRON ($(( $(wc -c < "$BRON") / 1024 )) KB)"

# ---------------------------------------------------------------- git bijwerken
stap "2/6  Laatste versie van GitHub ophalen"
[ -z "$(git status --porcelain)" ] || { git status --short; stop "Er staan losse wijzigingen in deze map (zie hierboven)."; }
git fetch -q origin main site
git checkout -q main
git merge -q --ff-only origin/main || stop "main loopt anders dan GitHub. Vraag Claude om hulp."
if ! git merge-base --is-ancestor origin/site origin/main; then
  stop "Branch 'site' heeft wijzigingen die niet in 'main' zitten. Vraag Claude om hulp."
fi
echo "OK, op $(git log -1 --format='%h %s' | cut -c1-70)"

# ---------------------------------------------------------------- klaarzetten
# Sinds 6 dec 2026 (stap 4) is er geen gedeeld wachtwoord (StatiCrypt) meer: iedereen logt in met een
# eigen account en de plannen komen pas na inloggen uit de database. index.html is dus de bron zelf.
stap "3/6  Klaarzetten"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
grep -q 'const Auth = ' "$BRON" || stop "$BRON mist het inloggen (Auth). Gebruik de nieuwste versie."
if cmp -s "$BRON" index.html; then groen "Geen wijzigingen: de bron is precies wat er al live staat. Klaar."; exit 0; fi
stap "4/6  Kopieren"
cp "$BRON" index.html
echo "OK, index.html bijgewerkt."

# ---------------------------------------------------------------- commit en push
stap "5/6  Opslaan en naar GitHub sturen (main en site)"
git add index.html
git diff --cached --name-only | grep -qv '^index.html$' && stop "Er zou meer dan index.html meegaan. Afgebroken."
git commit -q -m "$BERICHT"
git push -q --atomic origin main:main main:site || stop "Pushen mislukt. Controleer je internet of 'gh auth status'."
VERWACHT="$(hash index.html)"
echo "OK, $(git log -1 --format='%h') staat op main en site."

# ---------------------------------------------------------------- live controleren
stap "6/6  Wachten tot de live site de nieuwe versie toont"
i=0
while [ "$i" -lt "$WACHT_MAX" ]; do
  if curl -fsSL -H 'Cache-Control: no-cache' "${SITE_URL}?v=$(date +%s)$i" -o "$TMP/live.html" 2>/dev/null \
     && [ "$(hash "$TMP/live.html")" = "$VERWACHT" ]; then
    echo
    groen "OK: de nieuwe versie staat live op $SITE_URL (even verversen in je browser)."
    exit 0
  fi
  printf '.'
  sleep 10
  i=$((i + 1))
done
echo
rood "Na 10 minuten toont de site nog de oude versie. De push is wel gelukt."
rood "Kijk op https://github.com/maties-sport-security/Maties-Dashboard/actions of draai het script later nog eens."
exit 2
