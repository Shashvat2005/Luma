# Luma v1.0.0-beta.2

21 December 2026 · Version 1.0.0 · Build 3 · Apple Silicon

[Tagged source](https://github.com/Shashvat2005/Luma/tree/v1.0.0-beta.2) · [DMG and checksum](https://github.com/Shashvat2005/Luma/tree/dmg) · [Lock screen guide](instructions.md)

## What changed since beta 1

- The Luma scheme embeds Luma Player. Xcode users can check the native wallpaper player without finding a second app. A separate confirmation is still required for any eligible restart.
- After a wallpaper change, macOS 27 can keep distinct desktop and screen saver choices. Luma checks both for the same unshuffled Apple aerial. An inconsistent display, Space, file reference or identifier stops review. A mode change invalidates an earlier selection.
- The recovery journal can retain up to eight verified displaced movies for one aerial and original backup. The player refuses unknown or mixed readers. Existing journals remain readable.
- The supplied L artwork appears in the Dock, menu bar and sidebar. The player shares the icon. Stop the old Xcode run and press Command-R on the Luma scheme to see build 3.
- The disk image includes `instructions.md`, the player guide, recovery instructions and standalone recovery tools. Native authentication remains under macOS control.

## Verification

Debug and Release built with Xcode 27.3 on an M2 Pro running macOS 27.0.1. All 68 isolated non-UI cases passed in 56 Swift Testing functions. The running test host’s Dock artwork matched the bundled logo at the same display size. Both generated images passed checksum, read-only mount, version, icon, code signature and embedded player checks. The downloadable app retains App Sandbox and user-selected file access, with debugger access removed.

The owner reported working custom playback and confirmed the lock screen worked again after the wallpaper reselection fix. The exact sequence and cycle count were not independently observed. Live restoration, a fresh account, macOS 26, other hardware and long-duration playback still need manual verification. The screenshot-producing UI suite was compiled only. See [Testing](TESTING.md) and [known issues](KNOWN_ISSUES.md).

## Download and upgrade

The separate `dmg` branch contains an ad hoc signed, unnotarized test build. Gatekeeper may refuse a download. Use the [local build instructions](BUILD.md) if needed. No developer certificate or provisioning profile is bundled with the download.

The download uses `org.luma.local.Luma`. The team-signed Xcode build uses `com.shashvatgarg.Luma`. Keep using the build that made a replacement until you [restore the original](RECOVERY.md). Never install over an existing replacement from another build or manager.

SHA-256 of `Luma-1.0.0-beta.2.dmg`

```text
1e139de836472c2bd6f714f24be59bf29b89fb8f45f5096428301d9c7ab4b343
```
