#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d)
mkdir -p "$work/signed"
file="Play in Riff.shortcut"
plutil -convert binary1 -o "$work/$file" 'Play in Riff.plist'
# macOS validates the three generic shortcut actions with Apple.
shortcuts sign --mode anyone --input "$work/$file" --output "$work/signed/$file"
open -a Shortcuts "$work/signed/$file"
