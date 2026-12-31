#!/bin/bash
# Builds build/TweakQ-<version>.dmg. For a download that opens without warnings, set
# SIGN_IDENTITY (see build.sh) and NOTARY_PROFILE (from `xcrun notarytool store-credentials`).
set -euo pipefail
cd "$(dirname "$0")"
./build.sh
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
dmg="build/TweakQ-$version.dmg"
staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
ditto "build/Tweak Q.app" "$staging/Tweak Q.app"
ln -s /Applications "$staging/Applications"
hdiutil create -quiet -ov -volname "Tweak Q" -srcfolder "$staging" -format UDZO "$dmg"
if [ -n "${SIGN_IDENTITY:-}" ]; then codesign --timestamp --sign "$SIGN_IDENTITY" "$dmg"; fi
if [ -n "${NOTARY_PROFILE:-}" ]; then
    xcrun notarytool submit "$dmg" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$dmg"
fi
echo "Packaged $PWD/$dmg"
