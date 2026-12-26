# Luma

Free, offline live wallpapers for Apple Silicon Macs running macOS 26 or later. Built with Swift 6, SwiftUI, AppKit, SwiftData and AVFoundation. No server, account, ads or bundled third-party wallpaper collections. The source and original sample loops are available under the [MIT license](LICENSE).

**[v1.0.0-beta.3](docs/RELEASE-1.0.0-beta.3.md) · [Download the Apple Silicon DMG](https://github.com/Shashvat2005/Luma/raw/refs/heads/dmg/Luma-1.0.0-beta.3.dmg) · [Checksum](https://github.com/Shashvat2005/Luma/blob/dmg/SHA256SUMS)**

Open the DMG, select **Luma** and **Luma Player**, then drag both icons onto the **Applications** shortcut. Eject the image and launch **Luma** from Applications. Choose **Help → Lock Screen Guide** for the offline instructions.

This test build is ad hoc signed and unnotarized. Gatekeeper may block a downloaded copy. You can [build locally](docs/BUILD.md) with Xcode. If you already use a team-signed Xcode build, stay on that build while a replacement is active. The DMG uses a separate library and recovery folder.

Desktop playback works independently. Native lock screen support is opt-in and experimental. Read the [lock screen guide](docs/instructions.md) and [recovery steps](docs/RECOVERY.md) before replacing an aerial.

## Try it

1. On an Apple Silicon Mac with Xcode 27.3, run `./scripts/package.sh --local` in the project directory. Open `dist/local/Luma.dmg` and drag both apps onto **Applications**. This builds for your Mac without a paid membership. Running the Luma scheme with the configured signing team embeds Luma Player automatically. [Build options](docs/BUILD.md)
2. Try Solstice, Glacier or Violet Tide in Discover. Import local H.264 or HEVC MOV, MP4 and M4V files with Command-I or drag them into the window.
3. Select a thumbnail to feature it. Open Preview to choose a display, fit, fill or crop, inspect metadata, trim a copy or choose the paused frame. Set Desktop starts a muted loop. Closing the window leaves playback active.
4. Use the menu bar for playback, shuffle, settings and restoration. Playlists rotate all desktops by interval or at 7 AM and 7 PM. Favourites and recently used items stay local.
5. Settings → Storage controls whether future imports are copied or referenced. Keep referenced drives mounted. Locate a missing video by selecting the same file again.

An MP4 can contain different video codecs. If a file uses AV1, export a separate H.264 or HEVC copy before importing it. Keep the original for editing and audio.

The desktop engine never changes the saved system picture. Quitting stops desktop rendering. An explicitly installed aerial can remain after quit. **Restore Original Wallpaper before uninstalling.**

## Development

- [Architecture](docs/ARCHITECTURE.md) and [technical research](docs/RESEARCH.md)
- [Testing](docs/TESTING.md), [measurements](docs/PERFORMANCE.md) and [known issues](docs/KNOWN_ISSUES.md)
- [Current status](PROGRESS.md), [roadmap](ROADMAP.md) and [change history](CHANGELOG.md)

The [dmg branch](https://github.com/Shashvat2005/Luma/tree/dmg) holds the downloadable beta separately from the source. A successful build or fixture test does not verify macOS lock screen behavior.
