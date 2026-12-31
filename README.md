# Tweak Q

A menu bar parametric EQ for everything your Mac plays. Eight bands from 300 Hz to 20 kHz, each with adjustable gain, frequency and width. No audio driver needed.

Requires macOS 14.4 or later, on Apple silicon or Intel.

## Install

1. Download the `.dmg` from the [latest release](https://github.com/SneakyDropBear/tweak-q/releases/latest), open it and drag Tweak Q to Applications.
2. Open Tweak Q. If macOS says it can't verify the app, go to System Settings > Privacy & Security, scroll down and click **Open Anyway**.
3. Allow audio access when asked. Tweak Q processes sound live and never records or saves it.
4. Click the sliders icon in the menu bar.

## Build

`./build.sh` builds the app, `./package.sh` builds the disk image, and `swift test` runs the audio tests.
