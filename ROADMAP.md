# Roadmap

## Implemented in v1.0.0-beta.2

- [x] Embed the player in the Xcode app, match older verified readers and validate separate desktop and screen saver selections on macOS 27.
- [x] Show the new logo, verify the running Debug icon and include the lock screen guide and recovery tools in the DMG.

## Implemented in v1.0.0-beta.1

- [x] Project and environment inspection, source research, candidate linked-aerial schema and isolated recovery tests.
- [x] Video metadata and thumbnails, silent MOV preparation, layered HEVC lock export and sample validation, trimming, optional repetition and desktop output limits.
- [x] Native desktop windows, muted loops, active selections, menu controls, local library, original samples and onboarding.
- [x] Power and display event handling, favourites, playlists, shuffle, day/night presets, crop and speed settings, local diagnostic export.
- [x] Local Debug and Release builds, isolated test run, player probe, recovery executable and DMG tooling.

## Before a stable release

- [ ] Review the sandbox grant and a fresh linked aerial on an authorized macOS 26 test account. Repeat separately on macOS 27. Verify native authentication and approved restoration before increasing cycle counts.
- [x] Repeated native Solstice playback confirmed on one M2 Pro with macOS 27.0.1. Three renderer cycles showed no sample-reading errors.
- [ ] Verify both apps from a new account, including permission cancellation, a stale reader, restoration and a longer run. Keep native integration opt-in.
- [ ] Verify Finder, Stage Manager, Spaces, sleep, display changes, login, external bookmarks and rotation over time. Finish [the hardware checklist](docs/TESTING.md).
- [ ] Profile whole-application CPU, GPU, memory, startup, switching, energy and eight-hour stability. Add orphan export reconciliation and large-library stress tests.
- [ ] Validate upgrades, removal, accessibility and distribution signing on clean devices. Obtain authorization before notarization or release.

## Later options

Evaluate optional seamless loop editing, flexible clock schedules, stricter source-change detection and an opt-in, rights-cleared catalogue. Keep the offline experience complete. No fake download section.
