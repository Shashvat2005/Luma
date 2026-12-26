# Luma 1.0.0 beta 3

Build 4 · 26 December 2026 · Apple Silicon · macOS 26 or later

[Download the disk image](https://github.com/Shashvat2005/Luma/raw/refs/heads/dmg/Luma-1.0.0-beta.3.dmg) · [Verify the checksum](https://github.com/Shashvat2005/Luma/blob/dmg/SHA256SUMS) · [Read the guide](instructions.md)

Quit Luma and Luma Player. Select both apps in the image, drag them onto **Applications**, then eject the image. Open **Luma** from Applications. The offline instructions are under **Help → Lock Screen Guide**. Keep the image for [standalone recovery](RECOVERY.md).

The GitHub beta 2 and 3 downloads use the same library and recovery directory. If the existing video works, leave it installed. Use **Settings → Lock Screen → Check Wallpaper Player** to check it. If you are switching signing identities, restore the original with the build that made the change first.

## Playback fixes

- On macOS 27, verification now opens the player review before a desktop conversion begins. The review can be retried after expiry. Only a separate confirmation can restart Apple's wallpaper processes.
- New installations record the source digest and repeat setting. Repeating a matching request verifies the installation and checks the player without exporting or replacing the movie again. Older journals retain their recovery information and can be checked manually.
- An active desktop that stops advancing gets a resume attempt and up to two player rebuilds without progress. Manually setting the same video creates a fresh player. The sidebar and menu show automatic pause reasons.
- Balanced and Eco conversions now use the requested output timing. Quality can play a supported 1080p60 input directly.

## Verification and limits

Xcode 27.3 built Debug and local Release on macOS 27.0.1. All 63 non-UI Swift Testing functions passed in six suites. The tests included a paused AVQueuePlayer resuming automatically, 60 fps conversion and cache reuse, repeat requests, expired reviews and isolated recovery.

The 10,052,070-byte image passed disk verification. A read-only mount confirmed the two apps, the Applications link, the Finder positions and the bundled documentation. Both apps passed signature checks. The embedded player matched its standalone copy and passed Luma's verification. The recovery executable ran its help command.

SHA-256 for `Luma-1.0.0-beta.3.dmg`

```text
00c7aa6996b04f929492e1e22c963edff8ba0c79e58730a43397bedac617b99b
```

This ad hoc signed beta is unnotarized. Leave Gatekeeper enabled and [build locally](BUILD.md) if necessary. Native lock playback remains experimental. The new installation flow, physical lock cycles, prolonged battery operation and restoration still need testing on this build. No user wallpaper was replaced during release verification.
