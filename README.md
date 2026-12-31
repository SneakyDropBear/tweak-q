# Tweak Q

A menu bar parametric EQ for everything your Mac plays. Eight bands from 300 Hz to 20 kHz, each with adjustable gain, frequency and width. No audio driver needed.

Requires macOS 14.4 or later, on Apple silicon or Intel.

## Install

1. Download the `.dmg` from the [latest release](https://github.com/SneakyDropBear/tweak-q/releases/latest), open it and drag Tweak Q to Applications.
2. Open Tweak Q. If macOS says it can't verify the app, go to System Settings > Privacy & Security, scroll down and click **Open Anyway**.
3. Allow audio access when asked. Tweak Q processes sound live and never records or saves it.
4. Adjust the EQ in the Tweak Q window, or from the sliders icon in the menu bar. Closing the window leaves the EQ running; quit Tweak Q to stop it.

## Inputs and outputs

The Tweak Q window lists the inputs and outputs your Mac can use, such as built-in, USB, Bluetooth and HDMI. Picking one changes the Mac's own sound setting. The EQ applies to the output only. AirPlay speakers appear once macOS has connected to them.

## Desktop widget

Choose **View > Add Widget** to keep a small, see-through set of sliders on your wallpaper, below your other windows. Drag it by its title to move it.

## Updates

Tweak Q asks GitHub for the latest version number when it opens and once a day, and shows a Download button if there is a newer one. It sends no audio or settings.

## Build

`./build.sh` builds the app, `./package.sh` builds the disk image, and `swift test` runs the audio tests.
