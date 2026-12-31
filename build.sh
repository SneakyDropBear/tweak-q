#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
app="build/Tweak Q.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
cp "$(swift build -c release --show-bin-path)/TweakQ" "$app/Contents/MacOS/"
codesign --force --sign - "$app"
echo "Built $PWD/$app"
