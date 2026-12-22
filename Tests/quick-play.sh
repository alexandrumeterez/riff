#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
cd "${1:-tests-run}"
logdir=$(mktemp -d)
url='riffmusictest://search?q=massive%20attack%20teardrop'
/usr/bin/open -n -W -a "$PWD/Smoke.app" --stdout "$logdir/picker.log" --stderr "$logdir/picker-err.log" "$url" --args --picker
cat "$logdir/picker.log"
tail -4 "$logdir/picker-err.log"
grep -q "^PASS warm" "$logdir/picker.log"

# Send the same link to a running test player with its main window visible.
./Smoke.app/Contents/MacOS/Smoke --visible-picker > "$logdir/visible.log" 2>&1 &
pid=$!
for i in {1..120}; do
  if grep -q '^Ready for search' "$logdir/visible.log"; then break; fi
  sleep 0.25
done
grep -q "^Ready for search" "$logdir/visible.log" || { cat "$logdir/visible.log"; exit 1; }
/usr/bin/open -a "$PWD/Smoke.app" "$url"
wait "$pid" || { tail -12 "$logdir/visible.log"; exit 1; }
tail -8 "$logdir/visible.log"
