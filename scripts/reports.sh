#!/bin/sh
# For the maker of Freebird: brings new reports from the drop box, opens them on this Mac, and clears them from the server.
# The server's address is in ~/.config/freebird/server, such as root@example.com. The key that opens reports is in the keychain.
set -e; cd "$(dirname "$0")/.."; H=$(cat "$HOME/.config/freebird/server"); D="$HOME/Documents/Freebird/reports"; BOX=/var/lib/private/freebird-reports
mkdir -p "$D"; chmod 700 "$D"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
N=$(ssh -o BatchMode=yes "$H" "ls $BOX 2>/dev/null | grep -E '^[0-9]{8}-[0-9]{6}-[A-Z2-9]{6}\.locked$' || true"); [ -n "$N" ] || { echo "No new reports."; exit 0; }
for f in $N; do scp -q -o BatchMode=yes "$H:$BOX/$f" "$T/"; done
[ -x .build/debug/bird ] || swift build --product bird >/dev/null; .build/debug/bird report-key "$T"
# Only what opened here is removed there.
for f in $N; do t="${f%.locked}.txt"; if [ -f "$T/$t" ]; then mv "$T/$t" "$D/"; echo; sed -n 1,3p "$D/$t"; awk '/^---- In their own words/{p=1;next} /^---- /{p=0} p' "$D/$t"; ssh -o BatchMode=yes "$H" "rm -f $BOX/$f"; fi; done; echo "In $D"
