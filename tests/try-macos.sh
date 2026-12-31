#!/usr/bin/env bash
# Opens the built Mac app, takes a picture of a scene and one of the whole screen
# with the control panel, and checks that neither run ends badly.
set -uo pipefail
root=$(cd "$(dirname "$0")/.." && pwd); out=$root/build/try; app=$root/build/Bloodmilk.app/Contents/MacOS/Bloodmilk
rm -rf "$out"; mkdir -p "$out"
bad=0
within() { perl -e 'alarm shift; exec @ARGV' "$@"; } # seconds, command
"$app" --data "$out/one" --demo --scene neon_highway --seconds 3 --shot "$out/scene.png" > "$out/scene.txt" 2>&1 & pid=$!
for _ in $(seq 40); do kill -0 $pid 2>/dev/null || break; sleep 1; done
if kill -0 $pid 2>/dev/null; then
  echo 'FAIL  the picture took over 40 seconds. What it was doing:'; bad=1
  within 10 screencapture -x "$out/stuck.png"; within 20 sample $pid 2 -file "$out/stuck.txt" >/dev/null 2>&1; head -120 "$out/stuck.txt"; kill -9 $pid
else wait $pid || bad=1; fi
cat "$out/scene.txt"
[ -s "$out/scene.png" ] || { echo 'FAIL  no picture of the scene'; bad=1; }
"$app" --data "$out/two" --demo --scene plasma_veins --panel > "$out/panel.txt" 2>&1 & pid=$!
sleep 15
within 10 screencapture -x "$out/screen.png" || echo 'the screen could not be photographed'
if kill -0 $pid 2>/dev/null; then echo 'pass  still running with the control panel open'; else echo 'FAIL  it stopped with the control panel open'; bad=1; fi
kill -9 $pid 2>/dev/null; wait $pid 2>/dev/null
cat "$out/panel.txt"
[ -s "$out/two/settings.json" ] && echo 'pass  the control panel answered' || echo 'note  no settings were saved'
# With BLOODMILK_PRINT, small copies go in the log as text, for looking at from elsewhere.
if [ -n "${BLOODMILK_PRINT:-}" ]; then for p in "$out"/*.png; do
  within 10 sips -Z 1000 -s format jpeg -s formatOptions 60 "$p" --out "$p.jpg" >/dev/null && { echo "picture $(basename "$p")"; base64 -i "$p.jpg" | tr -d '\n'; echo; }
done; fi
exit $bad
