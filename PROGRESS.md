# Luma development handoff

## 26 December 2026 · v1.0.0-beta.3 · Build 4

The native renderer retained a previous, unlinked aerial after installation on macOS 27.0.1. After a later replacement and renderer relaunch, the owner confirmed custom playback. Read-only checks matched the open movie, installed digest and original backup. Reinstalling is unnecessary to refresh the renderer. The new build opens a read-only review before any desktop export. Explicit restart approval remains mandatory. New journals record source identity and repeat settings to avoid duplicate exchanges. Beta 2 journals stay recoverable.

The intermittent desktop freeze was not observed live. Reapplying a video previously reused a stalled queue. Manual application now recreates it. Active desktops retry a stopped media clock, bound failed queue rebuilds and report pause reasons. Foreground events reconcile missed session notifications. The 60 fps Balanced export failure was reproduced with a local fixture and fixed by specifying the composition frame timing.

Xcode Debug and local Release builds passed during playback development. The isolated non-UI run passed 63 Swift Testing functions across six suites. A paused AVQueuePlayer resumed automatically in the integration test. The 60 fps fixture verified Eco, Balanced and Quality behavior. A read-only check of the test package and previous GitHub download showed identical recovery audits. See [the release report](docs/RELEASE-1.0.0-beta.3.md) for package details.

Next, check the new player review and its expiry on a disposable account, then verify two locks, a sleep and wake cycle, and restoration. Test longer battery operation and export the session log if the desktop stops unexpectedly. No live approval carries forward.

## 24 December 2026 · Recovery across builds

A local GitHub installation made over a team-signed development replacement backed up the earlier custom movie. With owner approval the two journals were verified and restored newest first. The original Apple movie matched its backup and the renderer reopened it. A temporary two-container fixture reproduced the stale reader, refused out-of-order recovery and verified another install and restore after preserving the completed record. Restore before changing signing identities.

## 21 December 2026 · v1.0.0-beta.2 · Build 3

The owner confirmed that playback works after the Dubai Skyline follow-up. No further wallpaper exchange, process restart or recovery action was requested. Keep the working team-signed Xcode installation when testing in that sandbox.

**Release checkpoint.** The Xcode product already resolved the new icon through NSWorkspace, while the menu still showed a sun and the window had no logo. Debug now loads the bundled Dock image directly. The menu bar and sidebar also display it. The test host returned different TIFF representation sizes, so the regression renders both images at the same size. The Dock and bundle images matched visually. The manual appearance of an existing pinned Dock shortcut remains unverified.

Debug and Release built. All 68 isolated cases in 56 Swift Testing functions passed. The UI suite compiled only. Both disk images passed read-only mount checks, signature and icon verification, embedded-player audits and exact document comparisons, including `instructions.md`. A trial that omitted all base entitlements failed the sandbox guard and was discarded. Local packaging now removes only debugger access before pinning the player. The downloadable artifact contains the three original samples, no user media and no recovery data. See the [release report](docs/RELEASE-1.0.0-beta.2.md).

The owner authorized this source tag and a separate `dmg` branch. The ad hoc beta is unnotarized. No Developer ID Application identity was available. The development-team DMG stays local. On a different signing identity, restore in the original build before switching. The next hardware milestone is a clean-account trial with explicit permission for installation and restoration.

## 21 December 2026 · Dubai Skyline reselected after a wallpaper change

The owner reports that the custom video worked and later had trouble with the lock screen after changing wallpaper in Wallspace and reselecting Dubai Skyline. No evidence attributes a file change to Wallspace. On macOS 27.0.1 at 11:41 IST, the selection in both global and system default records had changed from a linked project to separate Desktop and Idle choices. Both named the same Dubai Skyline aerial with shuffle off. The previous parser and player CLI rejected this layout before comparing the choices.

The signed recovery audit verified the preserved original backup, installed movie and journal. The 180-second installed movie closely matched Glacier in a comparison with local samples. The selected Apple name identifies the file slot, not its current contents. Apple's extension had the current inode open. AVFoundation reported playable media, all 4,320 samples had temporal data across two levels, and the entire movie decoded. The recent play and pause messages cannot establish what appeared on screen. No restart was indicated.

The updated macOS 27 parser accepts separate choices only after checking both providers, shuffle fields, movie IDs and all applicable overrides. Changing the mode invalidates an earlier review. Setup now explains shared movie use. The new fixtures reproduced the old rejection before the fix. Debug and Release built, 67 isolated cases across 55 Swift Testing functions passed, and the updated read-only CLI returned current on this Mac. UI tests were excluded to avoid screen capture. The live app folder grant was not tested. The journal, live movie and original backup matched on recheck. No live installation, restoration, settings change, Wallspace action or process restart was performed.

The owner later confirmed playback. The number of cycles and exact settings used were not reported. Selecting the Apple thumbnail does not undo a replacement.

## 21 December 2026 · Personal MP4 and app artwork

The owner confirmed the preceding player fix worked. They did not specify a cycle count. No additional live changes were made.

AVFoundation reported the supplied AV1 MP4 as unplayable on this M2 Pro and Luma rejected it. A separate silent H.264 copy retained 3840 × 2160, 30 fps and all 473 frames. The original file is unchanged. The copy is in the Git-ignored `dist/Wallpapers/` folder and is excluded from the application. In an isolated library, import, digest verification, thumbnail creation, 4K Quality playback preparation and the 1440p Balanced export succeeded. The three-minute lock setting created a 189.2-second silent HEVC movie with two temporal levels. All 5,676 samples had temporal metadata and the whole export decoded. This verifies preparation only.

The supplied logo is now the source for all ten macOS icon slots. Debug and Release built successfully. The signed host and embedded player in both builds passed signature verification and contained identical compiled icons. Inspected the extracted Release icon. All 63 non-UI cases in 52 Swift Testing functions passed. UI automation was excluded because it captures screenshots.

**Next check** — import the compatible copy with Command-I and preview it. Native playback of this particular clip still requires an owner-approved installation and physical lock tests. The live library, aerial, journal, backup and Apple processes were left alone.

## 21 December 2026 · Reader retained across multiple changes

**Current checkpoint.** The owner saw the old Solstice while locked and a matching error in the embedded Luma Player. The earlier check below was accurate at the time. Another movie was installed at 01:47. The installed digest and original backup still matched the newer journal. Apple retained one unlinked reader from a different exchange. Its renderer, agent, descriptor, inode, size and aerial UUID matched the preserved observation of the successful Solstice trial. The historical movie’s digest matched the retained test export. All 4,320 compressed samples of the current install had temporal metadata. The signed app and helper were already communicating.

The journal previously stored only the last staging UUID. Consecutive changes could lose the link to an older reader. New transactions keep up to eight verified displaced file identities and staging IDs for the same aerial and original. The short-lived inspection binds those observations to the current request. Unknown and mixed readers still fail closed. A legacy record alone cannot reconstruct an earlier swap. Its latest ID check still works. There is no automatic restart.

Debug and Release built. The signed embedded-player check passed. All 63 cases in 52 non-UI Swift Testing functions passed, including repeated swaps, restore, legacy journals, history bounds and mixed or mismatched files. A separate read-only probe reproduced the live rejection and validated the independently observed old reader in memory. No backup, journal or wallpaper was modified. The signed Luma Player opened a read-only, one-time review using that corroborated observation. Subsequent independent inspection found a new WallpaperAgent and WallpaperAerialsExtension with the correct live movie open. The original backup and installed digest remained verified. A fresh standard review using only the unmodified original journal now passes and finds no eligible restart. The standalone recovery and player tools compile. No further refresh or installation is needed. No live action is authorized by this handoff.

The owner subsequently confirmed playback. See the personal MP4 checkpoint above.

## 21 December 2026 · Xcode Run follow-up

The original beta built Luma Player only during packaging. An Xcode Run lacked the player, and the sandbox could not read a sibling in Debug even when one was present. The user saw an app picker and a failed signature check. The existing project now builds a Luma Player target and embeds it under Luma.app/Contents/Helpers. The signed sandboxed Debug audit changed from an unreadable sibling with status -67028 to a readable embedded player with signature status 0. The existing team and local pin requirements remain enforced.

The owner’s latest installed file and original backup matched the recorded digests. A read-only check found a displaced reader with the matching transaction staging name. No files were exchanged and no Apple processes were restarted. Stop the previous Xcode run, run **Luma**, then use Settings → Lock Screen → Check Wallpaper Player. Do not reinstall the video. The player will independently recheck the live state and ask for permission if a restart is still appropriate. User observation of the new video remains pending.

Xcode built the updated project and test targets. All 60 non-UI cases passed, including a new signed player, executable and URL registration check. Team-signed and locally pinned Release builds from an isolated export both passed DMG checksums and the sandboxed embedded-player audit. This follow-up is local and separate from the published beta tag.

## 21 December 2026 · First public preview

The owner confirmed the revised Solstice on consecutive native locks and the desktop. The macOS 27.0.1 renderer recorded three play and pause cycles with no video sample errors. The test used the 180-second layered HEVC movie and one explicitly approved player refresh. The original Dubai Skyline backup and transaction journal were verified after installation. They remain local. All live test approvals have been used. No replacement, restore, settings change or process restart is authorized by this report.

An earlier plain HEVC export played once, then failed during unlock and left the next lock black. See [Research](docs/RESEARCH.md) for the sample comparison. Keep the temporal metadata checks on both the input and final exported movie. A stale file after an atomic swap is a separate issue.

## Published baseline

Source beta **v1.0.0-beta.1**, version 1.0.0 build 2. Read [the complete release report](docs/RELEASE-1.0.0-beta.1.md) and [first-install guide](docs/INSTALL.md). The macOS 27 path now verifies the companion before replacement, reuses the folder grant for player review and preserves desktop assignments if recovery is cancelled. Three-minute output is the default for new users. Experimental access still requires opt-in. The existing team, automatic signing and App Sandbox remain configured.

## Beta verification

Xcode built the app and its test targets. The isolated Debug run passed 48 Swift Testing functions and 59 cases with zero failures or skips. Six first-run tests cover default settings, preserving a saved opt-out, onboarding with Set Both, unavailable access, companion rejection and a complete layered install, simulated reader check and restoration in a temporary store. No live system files were touched.

The team-signed Release DMG and a free local build from a clean source export passed checksums, read-only mount inspection and signature verification. The local application launched and quit in isolated mode. The same 59 cases passed from that clean export without a signing team. The screenshot-taking UI suite was compiled only. A first packaging attempt used human-readable entitlements. The corrected script requests XML and checks that the sandbox and file-selection entitlements survived. The same-team and local signing checks accepted their own companions and rejected substituted apps. The sandbox denied reading the adjacent app from a temporary folder. The signed app has a standard picker fallback. Verify this flow on a clean account.

Read [Build](docs/BUILD.md), [Testing](docs/TESTING.md), [Player](docs/PLAYER.md) and [Recovery](docs/RECOVERY.md). The original development log and detailed local test evidence have been preserved outside version control.

## Next work

1. On an authorized clean test account, follow instructions.md with the current single-app install. Exercise a missing player, the security-scoped picker and cancellation before any file changes.
2. With separate consent, run five locks, test both unlock methods and restore the original. Verify the backup checksum, current reader and visible Apple playback. Do not change the development Mac’s working setup to do this.
3. Continue the hardware matrix, long-duration measurements and upgrade tests. The macOS 26 adapter remains unverified. Developer ID signing and notarization remain outstanding.
