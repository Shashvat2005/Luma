# Luma v1.0.0-beta.1

21 December 2026 · App and player version 1.0.0, build 2 · MIT · [Source at this tag](https://github.com/Shashvat2005/Luma/tree/v1.0.0-beta.1)

## Can a new user expect it to work on the first try?

The desktop player can start with the included samples. The native lock screen requires an Apple aerial, a folder grant and explicit consent. The revised Solstice movie worked on consecutive native locks on one M2 Pro. An independent clean-account lock and restore remains the main release check. This is a **source beta** for local builds. There is no notarized installer.

Follow [Start here](INSTALL.md). A new user with Xcode 27.3 can build both apps with `./scripts/package.sh --local`. Keep both from the same image. If you already have a working replacement, keep the build that owns its backup. Restore and verify the original before changing signing identities or uninstalling.

## What ships

| Area | Implemented behavior |
| --- | --- |
| Desktop | Muted AVFoundation loops behind Finder icons, per-display assignments, fit, fill, crop, paused frame, speed, fade, pause and resume. Closing the library keeps playback running. |
| Library | SwiftData persistence, original Solstice, Glacier and Violet Tide loops, managed imports or bookmarked references, duplicate checks, thumbnails, search, favourites, recent items and relinking. |
| Preview and editing | Bounded gallery playback, video metadata, desktop and lock previews and trimming to a new movie. |
| Controls | Native sidebar and settings, menu bar, launch at login, playlists, interval rotation, shuffle and day/night switching at 7 AM and 7 PM. |
| Power | Eco, Balanced and Quality limits. Pause decisions include manual state, sleep, session changes, battery level, Low Power Mode and thermal pressure. |
| Native lock | Opt-in selection checks for linked aerials on macOS 26 and 27. Desktop and lock can use separate sources. Authentication stays with macOS. FileVault startup is outside scope. |
| Preparation | Local H.264 and HEVC inspection, rotation and format checks, thumbnail and silent MOV export, layered HEVC validation, passthrough repetition where appropriate, progress and cancellation. Lock export requires landscape SDR. |
| Safety | Per-target review, original backup, SHA-256 verification, journal, atomic exchange, conflict refusal, recovery after interruption and a standalone recovery executable. |
| Player | User-initiated inspection, separate approval for a one-time macOS 27 player restart when a matching displaced file is still open, and explicit physical playback reporting. No automatic process restarts. |
| Distribution | Original Xcode project, generated artwork and clips, source generators, tests, benchmark tool, local packaging, recovery and diagnostic tools. No hosted services, tracking, authentication or paid features. |

## What fixed Solstice

1. **Selection.** A linked global aerial can inherit the Automatic screen saver. Missing shuffle and the observed null marker are valid for that configuration. The parser still refuses conflicting displays, Spaces, providers, unknown shuffle settings and missing downloads.
2. **The old movie kept playing.** The original backup and replacement checksums were correct. After atomic exchange, Apple’s renderer still had an unlinked file open. Luma now distinguishes the installed file, the reader’s file and what the user actually sees. A player check does not export or replace the movie again.
3. **The next lock turned black.** A plain HEVC export played once, then logged a sample-reading failure as the player slowed down on unlock. The corrected 180-second Solstice carried temporal information on all 4,320 frames. The owner confirmed consecutive native playback and the working desktop. Three play and pause cycles showed no sample-reading errors. Multiple encoder settings changed together. The minimum duration and exact causal parameter remain unknown.

See [research and source comparisons](RESEARCH.md) and [the player guide](PLAYER.md).

## First-install changes in this release

- The native integration starts disabled. New users get the tested three-minute setting for short lock videos. Previously saved choices survive. Desktop imports do not create extended lock copies.
- Setup keeps the selected video and Set Both intent. A missing wallpaper store gives a specific download and permission instruction.
- On macOS 27 Luma verifies the companion before offering replacement, after export and before launch. An unreadable sibling can be selected with the app picker. The verified-file alert offers the next check directly and reuses the temporary permissions. The player still requires separate approval to restart anything.
- Cancelling or failing a native restore preserves desktop assignments and rotation. The recovery path remains available without the companion.
- Team builds check the companion identifier and signing team. The separate local build pins the exact companion CodeDirectory hash in the signed host. The build script checks the sandbox, user-selected read/write access, samples, signatures and disk image. The main app’s project signing settings remain unchanged.

## Verification

| Check | Evidence |
| --- | --- |
| Environment | Apple M2 Pro, 16 GB, macOS 27.0.1 build 26A434, Xcode 27.3, Swift 6 mode. Deployment target 26 for the app and unit tests, 27 for UI tests. |
| Xcode | Debug app and test targets built. Both Release packaging modes built. Xcode reported skipping App Intents metadata extraction because the app has no App Intents dependency. |
| Isolated tests | 48 Swift Testing functions in six suites, 59 cases including parameters, zero failures or skips. The same suite passed again in a clean source export with ad hoc signing and separate identifiers. Counts refer to each run. |
| First use | Six new tests cover setup and consent, preserving an existing opt-out, missing store, refused restore, untrusted companion and a full temporary Solstice install with simulated readers and byte-verified restore. |
| Packaging | Both disk images passed checksum verification. Read-only mounts contained the two verified apps, both command-line tools, license, instructions and Applications link. Matching pairs passed signature checks. Wrong bundles and swapped companions failed. |
| Launch | A local package launched and quit using an isolated library with live changes disabled. In a temporary directory, the sandbox blocked automatic sibling access. Interactive picker fallback remains a manual check. |
| Physical | The owner verified desktop playback and consecutive native Solstice locks using Dubai Skyline on the test Mac. No new system wallpaper change or player restart was performed during release validation. |
| Performance | Earlier 20-second component probes measured 2.007% process CPU and 44.45 MiB peak RSS at 1080p, and 1.969% and 44.95 MiB with 4K scaled to a panel. See [measurement conditions](PERFORMANCE.md). These figures exclude the full app and separate media services. |

## Remaining release checks

The screenshot-recording UI suite was compiled and excluded from execution. Test first-run permissions and both apps in Applications on a new account. Verify live restoration against the original digest and visible Apple animation. Exercise five, then 20 and 100 cycles, both authentication methods, sleep, lid wake, reboot, another custom video, external displays and drives. Check macOS 26 separately. Measure full-app energy use and eight-hour stability. Developer ID signing, notarization and binary distribution are outstanding.

See [testing](TESTING.md), [known limitations](KNOWN_ISSUES.md), [recovery](RECOVERY.md), [build and removal](BUILD.md), [architecture](ARCHITECTURE.md) and [change history](../CHANGELOG.md).
