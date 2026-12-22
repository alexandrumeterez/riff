#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-$PWD/build}"
app="$out/Riff.app"
widget="$app/Contents/PlugIns/RiffControls.appex"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$widget/Contents/MacOS" .cache
cp Info.plist "$app/Contents/"
cp Resources/* "$app/Contents/Resources/"
cp Widget/Info.plist "$widget/Contents/"
flags=(-Osize -whole-module-optimization -target "$(uname -m)-apple-macosx14.0"
       -module-cache-path "${SWIFT_MODULECACHE_PATH:-$PWD/.cache}" -swift-version 5)
# Notification Center launches the extension through Foundation. The normal
# command-line entry point exits before WidgetKit can answer the host.
swiftc "${flags[@]}" -Xlinker -e -Xlinker _NSExtensionMain -parse-as-library -application-extension -module-name RiffControls \
    Shared/*.swift Widget/*.swift -o "$widget/Contents/MacOS/RiffControls"
strip -x "$widget/Contents/MacOS/RiffControls"
codesign --force --sign - --options runtime --entitlements Widget/Widget.entitlements "$widget"
swiftc "${flags[@]}" Shared/*.swift Riff/*.swift -o "$app/Contents/MacOS/Riff"
strip -x "$app/Contents/MacOS/Riff"
codesign --force --sign - --options runtime "$app"
codesign --verify --deep --strict "$app"
du -sh "$app"
