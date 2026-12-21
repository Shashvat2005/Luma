# Luma for Apple Silicon

[Download Luma 1.0.0 beta 2](https://github.com/Shashvat2005/Luma/raw/refs/heads/dmg/Luma-1.0.0-beta.2.dmg) · [Source and release notes](https://github.com/Shashvat2005/Luma/blob/v1.0.0-beta.2/docs/RELEASE-1.0.0-beta.2.md) · [Lock screen instructions](https://github.com/Shashvat2005/Luma/blob/v1.0.0-beta.2/docs/instructions.md)

Build 3 requires macOS 26 or later on Apple Silicon. This ad hoc signed test image is unnotarized. Gatekeeper may block it. Leave security protections enabled and [build locally from source](https://github.com/Shashvat2005/Luma/blob/v1.0.0-beta.2/docs/BUILD.md) if needed.

**Already using a different build?** Restore your original wallpaper using the build that made the replacement before switching signing identities. This download uses a different library and backup folder from the team-signed Xcode app.

1. Download the disk image and [SHA256SUMS](SHA256SUMS) into the same folder. From that folder, run `shasum -a 256 -c SHA256SUMS` to check the download.
2. Open the image, read `instructions.md` and drag **Luma** to Applications. The player is built in.
3. Try **Set Desktop** first. Lock-screen support is optional and experimental. Keep the image for its recovery tools.

This branch contains download artifacts. The source is on [main](https://github.com/Shashvat2005/Luma/tree/main). This disk image was built from [29a7545](https://github.com/Shashvat2005/Luma/commit/29a754564f372f9cc70ae52ea09c2a3d4793e24a).
