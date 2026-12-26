# Luma for Apple Silicon

**[Download Luma 1.0.0 beta 3](https://github.com/Shashvat2005/Luma/raw/refs/heads/dmg/Luma-1.0.0-beta.3.dmg)** · [Release notes](https://github.com/Shashvat2005/Luma/blob/v1.0.0-beta.3/docs/RELEASE-1.0.0-beta.3.md) · [Lock screen guide](https://github.com/Shashvat2005/Luma/blob/v1.0.0-beta.3/docs/instructions.md)

Build 4 requires macOS 26 or later on Apple Silicon. This ad hoc signed image is unnotarized. If Gatekeeper blocks it, leave security protections enabled and [build from source](https://github.com/Shashvat2005/Luma/blob/v1.0.0-beta.3/docs/BUILD.md).

## Install or update

1. Quit Luma and Luma Player. Download the image and [SHA256SUMS](SHA256SUMS) to the same folder. To verify the download, run `shasum -a 256 -c SHA256SUMS` in that folder.
2. Open the image. Select **Luma** and **Luma Player**, then drag both icons onto the **Applications** shortcut.
3. Eject the image. Open **Luma** from Applications. Luma opens its player when needed.
4. Try **Set Desktop**. For optional native lock screen playback, read **Help → Lock Screen Guide**. Keep the image for [standalone recovery](https://github.com/Shashvat2005/Luma/blob/v1.0.0-beta.3/docs/RECOVERY.md).

Upgrading from the beta 2 GitHub download preserves the same data location. Leave a working video installed and use **Check Wallpaper Player** to verify it. When switching from a team-signed Xcode build or another wallpaper manager, restore the original with the old app before switching.

This branch holds the installer. The source is on [main](https://github.com/Shashvat2005/Luma/tree/main). This build came from [ea62a4d](https://github.com/Shashvat2005/Luma/commit/ea62a4d546288e11575522732216bde8f6c65c2f).
