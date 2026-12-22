#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-$PWD/build}"
mkdir -p "$out" .cache
app="$out/Riff.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
cp Resources/* "$app/Contents/Resources/"
swiftc -Osize -whole-module-optimization -target "$(uname -m)-apple-macosx14.0" \
    -module-cache-path "${SWIFT_MODULECACHE_PATH:-$PWD/.cache}" \
    -swift-version 5 Riff/*.swift -o "$app/Contents/MacOS/Riff"
strip -x "$app/Contents/MacOS/Riff"
codesign --force --sign - --options runtime "$app"
codesign --verify --strict "$app"
du -sh "$app"
