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

## Phone remote

Click **Phone remote…** in the Tweak Q window, turn it on and scan the QR code with a phone on the same Wi-Fi. The page controls the Mac's volume and mute, the EQ, level, pan and presets. In Safari, tap Share, then Add to Home Screen to open it like an app.

It is off until you turn it on, accepts only devices on your local network, and needs the pairing code. The connection isn't encrypted, so use it on networks you trust. **New code** disconnects every phone. While the remote is on, the Mac doesn't go to sleep by itself, though its screen can turn off. Tweak Q must stay open, and closing a laptop's lid still puts it to sleep.

A native iPhone app is in progress in `ios/` and isn't available to download yet.

## Desktop widget

Choose **View > Add Widget** to keep a small, see-through set of sliders on your wallpaper, below your other windows. Drag it by its title to move it.

## Updates

Tweak Q asks GitHub for the latest version number when it opens and once a day, and shows a Download button if there is a newer one. It sends no audio or settings.

## Build

`./build.sh` builds the app, `./package.sh` builds the disk image, and `swift test` runs the audio tests.
