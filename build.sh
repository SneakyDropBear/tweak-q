#!/bin/bash
# SIGN_IDENTITY="Developer ID Application: …" signs for distribution; the default is ad hoc.
set -euo pipefail
cd "$(dirname "$0")"
identity="${SIGN_IDENTITY:--}"
universal=(-c release --arch arm64 --arch x86_64)
swift build "${universal[@]}"
app="build/Tweak Q.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
cp AppIcon.icns "$app/Contents/Resources/"
cp "$(swift build "${universal[@]}" --show-bin-path)/TweakQ" "$app/Contents/MacOS/"
timestamp=--timestamp
[ "$identity" = - ] && timestamp=--timestamp=none
codesign --force --options runtime $timestamp --entitlements TweakQ.entitlements --sign "$identity" "$app"
echo "Built $PWD/$app"
