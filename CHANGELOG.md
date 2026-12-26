# Changelog

## v1.0.0-beta.3 — 26 December 2026

- Drag Luma and Luma Player onto the Applications shortcut. The installer keeps the offline guide, license and recovery tool inside Luma. Open **Help → Lock Screen Guide** after installation.
- Check the native player after a verified installation on macOS 27, before desktop conversion. Reuse verified installations from this build when the input and repeat policy match. Expired reviews allow a new check. Restarting the player still requires explicit approval.
- Recover stalled desktop playback, recreate a player on manual reapplication, reconcile missed session events and show why playback paused.
- Fix the desktop export timing that caused a 60 fps input to fail Balanced validation. See the [beta 3 release report](docs/RELEASE-1.0.0-beta.3.md).

## v1.0.0-beta.2 — 21 December 2026

- Recognize a reselected macOS 27 aerial when the desktop and screen saver independently select the same movie. Reject conflicting settings and require a fresh review if the screen saver mode changes.
- Luma and its embedded player share the new silk L app icon. The Xcode Debug build loads the Dock icon directly. The sidebar and menu bar also display the logo.
- Recognize an older verified wallpaper still open across several installations and restoration. Retain up to eight verified exchanges for the same asset and backup, reject mixed readers and explain individual check failures. Legacy journals remain readable.
- Xcode Run now builds and signs Luma Player and embeds it inside Luma. Check Wallpaper Player finds the built-in copy first. The existing signed companion fallback remains available for older installations.
- Added a regression test for the embedded executable, inspection URL and signature requirement. Local packaging pins the same player that Xcode embedded.
- Added [instructions.md](docs/instructions.md) to the disk image and checked the packaged icons, signatures and entitlements. See the [beta 2 release report](docs/RELEASE-1.0.0-beta.2.md).

## v1.0.0-beta.1 — 21 December 2026

- First source release. [Release report](docs/RELEASE-1.0.0-beta.1.md) and [installation instructions](docs/INSTALL.md).
- Confirmed repeated native animation and a working desktop with layered Solstice on one macOS 27.0.1 Mac. Enabled three-minute preparation for new users while preserving saved preferences. Lock screen access remains off by default.
- Added a pre-install companion signature check on macOS 27 and a direct player check from the success alert. Cancelled or denied restoration keeps desktop playback and rotation intact.
- Added a free local package mode with a separate identifier and a pinned companion, verified signing and sandbox entitlements, bundled first-use instructions and six new regression tests.

### 20 December 2026

- Request hierarchical HEVC for lock movies and verify temporal metadata after repetition. Detect legacy installations missing that data before offering a player restart. Tested conversion, cancellation, a three-minute Solstice upgrade and restoration in fixtures. The initial export failed on a second lock.

- Replaced the in-app Terminal command with a signed foreground Luma Player review window. A file check and a restart are separate actions. Black while locked can now be reported separately from black after unlocking. Fixed a cancelled command-line refresh sending a success notification.

- Verified an actual user-installed Solstice file and found the original-sized unlinked movie still open in Apple's renderer. Added separate transaction, refresh and physical playback status, a signed recovery audit and a standalone, opt-in player diagnostic. The owner confirmed native Solstice animation after one approved refresh. A black desktop followed on unlock. Added separate unlock reporting, sample timing checks and a way to show the saved desktop without changing the lock video.

- Added read-only aerial verification before opt-in, guided setup that retains the selected video, field-specific compatibility errors and diagnostics for linked macOS 27 choices. Review shows the target and original backup paths.
- Added macOS 27 fixture, permission and conflict tests. Verified live Dubai Skyline discovery and a temporary movie replacement and restore.

### 19 December 2026

- Replaced the generated item list with Luma's offline SwiftData library, original icon and three original loops.
- Added native per-display AVFoundation playback, a menu bar controller, power policies, video preparation, settings, crop, trim, favourites and playlists.
- Added an opt-in experimental linked-aerial adapter with per-target consent, SHA-256 backup checks, atomic file exchange, transaction recovery and a separate recovery tool.
- Fixed a startup crash by retaining the SwiftData container and addressed a first-run layout hang with inline onboarding and bounded gallery geometry.
- Added fixture, media, persistence and UI tests, local performance tooling and DMG packaging.
