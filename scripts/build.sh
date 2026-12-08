#!/bin/zsh
# Builds build/Wee Mac Sentinel.app.
# Signs ad-hoc by default. Set SIGN_IDENTITY to a code signing identity to use
# it instead: then macOS keeps the permissions you granted across rebuilds.
set -euo pipefail

root="${0:A:h:h}"
cd "$root"

swift build -c release
bin="$(swift build -c release --show-bin-path)/WeeMacSentinel"

app="build/Wee Mac Sentinel.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/WeeMacSentinel"
cp Resources/Info.plist "$app/Contents/Info.plist"

codesign --force --sign "${SIGN_IDENTITY:--}" --identifier dev.wee.mac-sentinel "$app"
echo "Built $root/$app"
