#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-$PWD/tests-run}"
mkdir -p "$out/Smoke.app/Contents/MacOS" "$out/Smoke.app/Contents/Resources" .cache
cp Resources/* "$out/Smoke.app/Contents/Resources/"
sed -e 's/local.riff.music/local.riff.smoke/g' -e 's/>Riff</>Smoke</g' Info.plist > "$out/Smoke.app/Contents/Info.plist"
plutil -remove CFBundleURLTypes "$out/Smoke.app/Contents/Info.plist"
swiftc -Osize -whole-module-optimization -DTEST -target "$(uname -m)-apple-macosx14.0" -module-cache-path "${SWIFT_MODULECACHE_PATH:-$PWD/.cache}" -swift-version 5 Shared/*.swift Riff/*.swift Tests/Smoke.swift -o "$out/Smoke.app/Contents/MacOS/Smoke"
codesign --force --sign - "$out/Smoke.app"
