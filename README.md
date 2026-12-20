# DOS Mouse Fix

A macOS patch for missed clicks and flickering tooltips in **Divinity: Original Sin Enhanced Edition**. It fixes the issue where a button can lose its highlight even when the pointer stays inside it.

[Download DOS Mouse Fix for Mac](https://github.com/viktor-malieichyk/dos-mouse-fix/releases/latest/download/DOS-Mouse-Fix.zip)

## Install

1. Quit the game, unzip the download and open **DOS Mouse Fix.app**.
2. Check the game path. Use **Detected games** to switch between copies or **Choose** to select the game manually.
3. Click **Install Fix**. When the window says **Fix installed**, launch the game as usual.

Requires macOS 13 or later on Apple silicon or Intel. Tested on the Steam Mac build **2.0.119.430**. GOG detection was tested with simulated installations. The patcher checks the game version and the exact library hash before making changes.

This release has no Developer ID signature or Apple notarization. macOS may block the download from opening. You can also build the app locally.

## How it works

The game uses Iggy to check which control is under the pointer. When two mouse events report the same pixel, Iggy skips that check. The game treats the empty result as a miss. On the character screen, this can make the highlight and tooltip disappear on every other event.

The patch redirects one jump in `iggy_mac64.dylib` so Iggy repeats the check. It preserves the mouse coordinates and button sizes. The app backs up the original, signs the modified library locally and verifies it before replacing the installed file. It includes no game files and does not access saves.

## Restore

Quit the game and click **Restore Original**. Keep the backup at `~/Library/Application Support/DOS Mouse Fix/iggy_mac64.dylib`.

A game update or file verification can remove the patch. Click **Refresh** to check. If the backup is missing, repair or reinstall the game. This may also replace other mods.

## Build

On a Mac with Xcode command line tools and Python 3, run `./build.sh`. The script creates the universal app and `out/DOS-Mouse-Fix.zip`. Python is used only to clean up the temporary build directory.
