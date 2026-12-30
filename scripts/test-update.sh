#!/bin/sh
# Tries the switch-over with pretend apps: a good update, one that never starts, and an app that won't close.
cd "$(dirname "$0")/.."; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; bad=0
.build/debug/bird swap > "$T/swap.sh"; mkdir "$T/bin"
printf '#!/bin/sh\n[ "$1" = -g ] && shift\nA=$1; shift; [ "$1" = --args ] && shift\n"$A/Contents/MacOS/Freebird" "$@" &\n' > "$T/bin/open"; chmod +x "$T/bin/open"
app() { mkdir -p "$1/Contents/MacOS"; echo "$2" > "$1/Contents/version"; printf '#!/bin/sh\n%s\n' "$3" > "$1/Contents/MacOS/Freebird"; chmod +x "$1/Contents/MacOS/Freebird"; }
go() { W="$T/$1"; mkdir -p "$W/work/next" "$W/Applications"; app "$W/Applications/Freebird.app" 1 "echo old-started \$* >> '$W/log'"; app "$W/work/next/Freebird.app" 2 "$2"; }
ok() { if [ "$1" = "$2" ]; then echo "ok   $3"; else echo "FAIL $3 (got '$1')"; bad=1; fi; }
run() { FREEBIRD_WAIT=4 PATH="$T/bin:$PATH" sh "$T/swap.sh" "$1" "$W/work/next/Freebird.app" "$W/Applications/Freebird.app" "$W/work/alive" 2 "$W/work" --hidden; sleep 1; }
go good "echo new-started \$* >> '$T/good/log'; echo 2 > '$T/good/work/alive'"; sleep 0.6 & run $!
ok "$(cat "$W/Applications/Freebird.app/Contents/version")" 2 "a good update goes in"; ok "$(cat "$W/log")" "new-started --updated --hidden" "and opens again, still put away if it was"; ok "$(ls "$W/work" | tr '\n' ' ')" "alive " "and tidies up"
go broken "exit 1"; run 999999
ok "$(cat "$W/Applications/Freebird.app/Contents/version")" 1 "one that never starts is taken out again"; ok "$(cat "$W/log")" "old-started" "and the old one opens"; ok "$(cat "$W/work/bad")" 2 "and it remembers not to try that one again"
go stuck "true"; sed -i '' 's/-lt 150/-lt 5/' "$T/swap.sh"; sleep 30 & S=$!; run $S; ok "$(cat "$W/Applications/Freebird.app/Contents/version")" 1 "nothing changes if the app hasn't closed"; kill $S 2>/dev/null; wait $S 2>/dev/null
[ $bad = 0 ] && echo "Updates are safe."; exit $bad
