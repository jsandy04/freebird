#!/bin/sh
# Installs or updates Freebird. Nothing here needs a password.
#   curl -fsSL https://raw.githubusercontent.com/jsandy04/freebird/main/install.sh | sh
set -eu
REPO=jsandy04/freebird
DIR=${FREEBIRD_DIR:-/Applications}          # where to put it
FROM=${FREEBIRD_FROM:-}                     # a folder with the zip, instead of downloading
say() { printf '%s\n' "$*"; }
stop() { say "$*"; exit 1; }

[ "$(uname -s)" = Darwin ] && [ "$(uname -m)" = arm64 ] || stop "Freebird needs a Mac with an Apple chip."
[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 26 ] || stop "Please update macOS to version 26 or later first (System Settings, General, Software Update)."
[ -w "$DIR" ] || { DIR="$HOME/Applications"; mkdir -p "$DIR"; }

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
for f in Freebird.zip SHA256SUMS; do
  if [ -n "$FROM" ]; then cp "$FROM/$f" "$TMP/"
  else curl -fsSL "https://github.com/$REPO/releases/latest/download/$f" -o "$TMP/$f" || stop "The download didn't work. Check the internet connection and try again."; fi
done
(cd "$TMP" && shasum -a 256 -c SHA256SUMS >/dev/null) || stop "The download was damaged. Nothing was changed. Try again."
ditto -x -k "$TMP/Freebird.zip" "$TMP/new"
codesign --verify --strict "$TMP/new/Freebird.app" || stop "The app didn't check out. Nothing was changed."

[ -n "${FREEBIRD_NO_OPEN:-}" ] || { pkill -x Freebird 2>/dev/null || true; sleep 1; }       # close the old one if this is an update
rm -rf "$DIR/Freebird.app"
ditto "$TMP/new/Freebird.app" "$DIR/Freebird.app"
say "Freebird is installed in $DIR."
[ -n "${FREEBIRD_NO_OPEN:-}" ] || open "$DIR/Freebird.app"
