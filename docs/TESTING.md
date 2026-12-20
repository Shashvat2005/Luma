# Verification

## Automated

The 21 December beta passed 48 non-UI Swift Testing functions in six suites, 59 cases including parameters, zero failures and zero skips. Xcode also compiled the existing UI suite. The UI test records screenshots, so it was excluded for this investigation. Use the command below when screen capture is prohibited. The full suite command is in [Build](BUILD.md).

```sh
xcodebuild -project Luma.xcodeproj -scheme Luma -destination 'platform=macOS,arch=arm64' -configuration Debug -derivedDataPath .build/IsolatedData -xcconfig Tools/Isolated.xcconfig -only-testing:LumaTests test
```

- FirstRunTests checks a fresh catalog and disabled experiment, the Set Both setup route, a missing store, saved short-clip preferences, a refused restore, invalid companions and the full three-minute Solstice path in a temporary macOS 27 fixture. The fixture simulates reader identity. It cannot run the native lock screen.
- NativePlaybackTests retains an open reader across both swaps and reads the displaced bytes while a new handle sees the current movie. It also checks the progress events, confirmation gate, one-use notification challenge, no-write retry, backup/selection conflicts, interrupted journals, exact process paths and rejection of mixed or unrelated readers. The review tests also reject stale times, changed staging IDs, mismatched movies, altered URLs and unknown readers. Checking the current reader records neither a restart nor playback. A black lock after prior success preserves the earlier observation.

- LockScreenTests builds temporary binary nested plists, manifest entries and regular files. It checks UUID selection, conflicts, stale approval, symlinks, unsupported versions, absent catalogue entries, switching, backup integrity, interrupted swaps, damage, missing assets, wrong recovery UUID, foreign changes and idempotent restore.
- AerialDetectionTests reproduces the observed macOS 27 linked layout, absent and null shuffle values, automatic saver inheritance, duplicate city labels, eligibility metadata, unrelated appearance values, an earlier idle-only project and fresh recheck. It checks matching and conflicting display and Space records, a changed display after review, malformed configurations, wrong providers, duplicate manifest entries, missing files and read-only discovery with installation refusal.
- Temporal regression coverage checks ordinary HEVC → hierarchical HEVC, retention of temporal information through a passthrough loop, mid-conversion cancellation and cleanup, upgrade of a previously replaced movie, and restoration of the first backup in a fixture. The legacy format warning invalidates old refresh receipts. A full offline decode of the isolated 180-second Solstice output completed all 4,320 frames. This does not establish native playback.
- VideoTests checks playable metadata, dimensions, duration, codec, JPEG generation, bad input, passthrough, cancellation, scaling policy, actual HEVC conversion, trim, repetition, audio-free output, window flags, queue teardown and a real movie installed and restored within a fixture.
- LibraryTests covers copied and referenced media, duplicate rejection, cache separation, the first-run sample catalog, disk-backed SwiftData reopen, playlists, preferences, display assignments and pause predicates.
- The app and tests built through Xcode. The native player probe exercised generated clips for multiple loop durations. See [Performance](PERFORMANCE.md). API checks and isolated media do not certify the actual wallpaper renderer.

## Focused macOS 27 trial

The Mac owner confirmed desktop playback, the existing interface, the dynamic folder grant, Solstice installation and a native lock still showing Dubai Skyline. The signed audit verified the backup and journal, and the live digest matched prepared Solstice. The renderer retained an unlinked original-sized file nine hours later. A 90-second companion watch also saw the displaced reader throughout. No physical lock is inferred from this baseline observation. The first real custom playback test failed.

On 20 December 2026 at 11:07 IST, the owner-approved single refresh on 27.0.1 (26A434) succeeded at the file-reader level. The new extension opened the installed Solstice movie. The movie, index, journal and original backup digests stayed unchanged. At 11:09 IST the owner confirmed animated Solstice during native lock and a black background after unlock. The system renderer reported sample error 4 while slowing down. The app was closed at the later process check. A separate test should compare a three-second lock with one longer than ten seconds, both with Luma open. No repeated cycle, authentication method or restore is certified by the first observation.

At 11:21 IST a new installation of Solstice was present. The same extension still held the prior Solstice file. The owner observed black on lock with a working animated desktop. Both subsequent play requests in the filtered log were followed by no-op pauses. Do not infer that either a stale handle or the prior read error alone caused this result.

At 12:00 IST following the second authorized refresh, the owner verified animation on the first lock and a black second lock while the desktop continued playing. The same extension still held the right file. During unlock it flushed both layers after sample error 4. See [the temporal metadata comparison](RESEARCH.md).

At 17:10 IST the owner-approved replacement installed the layered 180-second Solstice using the actual signed sandbox, folder grant and existing atomic exchange. The app verified all 4,320 samples in the installed file, the unchanged original backup and the new journal. After a single separately approved refresh, the new extension opened the revised movie at 17:11:05 and successfully loaded the initial frame. The owner subsequently confirmed successful consecutive native Solstice locks with working desktop animation. The renderer recorded three play and pause cycles without sample-reading errors. No inference about the authentication method or duration of each lock is warranted.

The new packaging path was exercised from a source export without Xcode user settings. Both signature policies accepted their expected companion and rejected the other package’s same-identifier app and a wrong bundle. The local package started and quit in isolated mode. A sandboxed sibling audit from the temporary folder returned unreadable. Test the real picker from Applications on a new account.

The sandbox could not read the companion beside Luma in the development folder. Outside this restriction the signature check accepted the expected signed companion and rejected the host bundle as a substitute. On hardware, check the open panel fallback, cancel at each step, then verify the result of an explicitly approved refresh. Also test a current reader, time-out, a changed movie and the original after restore. Never trigger a live restart from a fixture test.

An additional local dry run used a temporary copy of the actual Index.plist, entries.json and localization table, with Glacier in place of the system movie. The restricted shell reported VideoToolbox invalid session (-12903) during export. Running the same isolated fixture with normal macOS media service access passed twice. Solstice exported to 1920 × 1080, 24 fps, 10 seconds, SDR HEVC with no audio track. Frames at zero and five seconds differed. Backup and swap digests matched. Restore returned the fixture movie to its original digest and mode 0600 with an unchanged index. No live asset was replaced.

Follow [the player guide](PLAYER.md) without repeating installation. Record the old and new process IDs, open inode, installed digest, and the observer's result separately. Check the first lock and five consecutive cycles including both authentication methods, lid wake, Luma quit and normal login after a restart. Only with separate approval, check two different custom movies, restore Dubai and verify a second refresh if necessary. The system desktop becoming static after unlock is expected.

## Manual hardware checklist

The full scenarios below remain **pending**. Record OS build, device, displays, source digest, codec, duration, power state and actual result for each session. On a clean test account, confirm the selected aerial and get explicit approval for that file before making a change. Retain an independent checksum and have the recovery tool available. Do not use Wallspace's active asset or change an existing installation.

- [ ] macOS 26.5.1 and 27.0.1 separately. Install, launch, reopen, import and drag a personal MOV, MP4 and M4V. Test 1080p, 1440p and 4K, H.264 and HEVC, 24/25/30/60 fps, audio, portrait, rotation, HDR, short clips and malformed files.
- [ ] Desktop behind icons. Click, drag, rename and select Finder items. Verify keyboard focus, Spaces, Mission Control, Stage Manager, Show Desktop, fullscreen apps, window coverage and transitions.
- [ ] Connect and disconnect displays. Test mirroring, Retina scaling, resolution changes, independent assignments, startup restoration, secondary monitor removal and reconnect.
- [ ] Disconnect and reconnect a referenced external SSD while idle and playing. Relink a moved video, reject a different file, restart, verify bookmark persistence, then delete the entry and check that the source survives.
- [ ] Confirm album changes, favourites, all rotation modes, clock changes, login registration, window close and menu-only operation. Check light/dark appearances, reduced motion, VoiceOver and keyboard-only navigation.
- [ ] Verify the user-selected folder grant with the actual sandbox. Test cancel, denied access, wrong folder, competing Settings edits, insufficient disk space, read-only movies, missing backup and unknown schema. Exercise fault injection only in fixtures.
- [ ] Capture the exact original checksum. Approve one target. Compare short and extended silent HEVC, poster caching, end-of-file, black frames and first playback. Compare other codecs only in separate controlled builds.
- [ ] Control-Command-Q and inactivity lock. Confirm native Touch ID and password authentication. Record animation timing, unlock fade, relock behavior, no unintended desktop or screen saver changes.
- [ ] Complete 20 consecutive lock/unlock cycles during development and 100 before release. Log every failure. Do not count pre-boot FileVault.
- [ ] Display sleep and wake, system sleep, lid close/open, user switching, restart and ordinary login. Verify manual pause survives each event.
- [ ] Change wallpapers through System Settings, including multiple Spaces. Verify conflicting files are never silently replaced or restored.
- [ ] Battery thresholds, AC connection, Low Power Mode, thermal pressure and simultaneous pause reasons. Check covered windows on each screen.
- [ ] Eight-hour continuous playback and repeated switching. Record CPU, GPU, memory, energy, dropped frames and allocation trends.
- [ ] Simulate crashes in a test account before and after swap. Recover from the app and standalone executable. Confirm byte-for-byte original, permissions, Settings choices, authentication and subsequent restarts.
- [ ] Validate the signed build, DMG, install, upgrade and uninstall on a separate Mac before any release.
