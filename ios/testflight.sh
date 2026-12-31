#!/bin/bash
# Builds the iPhone app and uploads it to App Store Connect: ios/testflight.sh <team id>
# Needs Xcode signed in to the team, and an app record for com.tweakq.remote in App Store Connect.
set -euo pipefail
cd "$(dirname "$0")"
team="${1:?Usage: testflight.sh <team id>}"
out=../build/ios
rm -rf "$out"
mkdir -p "$out"
xcodebuild -project TweakQRemote.xcodeproj -scheme TweakQRemote -destination generic/platform=iOS -archivePath "$out/TweakQ.xcarchive" \
  -allowProvisioningUpdates DEVELOPMENT_TEAM="$team" CURRENT_PROJECT_VERSION="$(date +%Y%m%d%H%M)" archive
plutil -create xml1 "$out/export.plist"
plutil -insert method -string app-store-connect "$out/export.plist"
plutil -insert destination -string upload "$out/export.plist"
plutil -insert teamID -string "$team" "$out/export.plist"
xcodebuild -exportArchive -archivePath "$out/TweakQ.xcarchive" -exportOptionsPlist "$out/export.plist" -exportPath "$out" -allowProvisioningUpdates
