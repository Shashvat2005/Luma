# Luma

Free, offline live wallpapers for Apple Silicon Macs running macOS 26 or later. Built with Swift 6, SwiftUI, AppKit, SwiftData and AVFoundation. No server, account, ads or bundled third-party wallpaper collections. The source, original sample loops and icon are available under the [MIT license](LICENSE).

**[v1.0.0-beta.1](docs/RELEASE-1.0.0-beta.1.md) · Source release.** Desktop playback works independently. Native lock screen support is opt-in and experimental. Solstice played on consecutive locks on one M2 Pro running macOS 27.0.1 with Dubai Skyline. Other configurations still need testing. Start with the [installation guide](docs/INSTALL.md) and read [recovery instructions](docs/RECOVERY.md) before replacing an aerial.

## Try it

1. On an Apple Silicon Mac with Xcode 27.3, run `./scripts/package.sh --local` in the project directory. Open `dist/local/Luma.dmg` and copy **both Luma and Luma Player** into Applications. This builds for your Mac without a paid membership. A standalone Xcode Run only builds the main app. [Build options](docs/BUILD.md)
2. Try Solstice, Glacier or Violet Tide in Discover. Import local H.264 or HEVC MOV, MP4 and M4V files with Command-I or drag them into the window.
3. Select a thumbnail to feature it. Open Preview to choose a display, fit, fill or crop, inspect metadata, trim a copy or choose the paused frame. Set Desktop starts a muted loop. Closing the window leaves playback active.
4. Use the menu bar for playback, shuffle, settings and restoration. Playlists rotate all desktops by interval or at 7 AM and 7 PM. Favourites and recently used items stay local.
5. Settings → Storage controls whether future imports are copied or referenced. Keep referenced drives mounted. Locate a missing video by selecting the same file again.

The desktop engine never changes the saved system picture. Quitting stops desktop rendering. An explicitly installed aerial can remain after quit. **Restore Original Wallpaper before uninstalling.**

## Development

- [Architecture](docs/ARCHITECTURE.md) and [technical research](docs/RESEARCH.md)
- [Testing](docs/TESTING.md), [measurements](docs/PERFORMANCE.md) and [known issues](docs/KNOWN_ISSUES.md)
- [Current status](PROGRESS.md), [roadmap](ROADMAP.md) and [change history](CHANGELOG.md)

Local packages are not published or notarized. A successful build or fixture test does not verify macOS lock screen behavior.
