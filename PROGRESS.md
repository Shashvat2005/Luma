# Luma development handoff

## 21 December 2026 · First public preview

The owner confirmed the revised Solstice on consecutive native locks and the desktop. The macOS 27.0.1 renderer recorded three play and pause cycles with no video sample errors. The test used the 180-second layered HEVC movie and one explicitly approved player refresh. The original Dubai Skyline backup and transaction journal were verified after installation. They remain local. All live test approvals have been used. No replacement, restore, settings change or process restart is authorized by this report.

An earlier plain HEVC export played once, then failed during unlock and left the next lock black. See [Research](docs/RESEARCH.md) for the sample comparison. Keep the temporal metadata checks on both the input and final exported movie. A stale file after an atomic swap is a separate issue.

## Current phase

Source beta **v1.0.0-beta.1**, version 1.0.0 build 2. Read [the complete release report](docs/RELEASE-1.0.0-beta.1.md) and [first-install guide](docs/INSTALL.md). The macOS 27 path now verifies the companion before replacement, reuses the folder grant for player review and preserves desktop assignments if recovery is cancelled. Three-minute output is the default for new users. Experimental access still requires opt-in. The existing team, automatic signing and App Sandbox remain configured.

## Beta verification

Xcode built the app and its test targets. The isolated Debug run passed 48 Swift Testing functions and 59 cases with zero failures or skips. Six first-run tests cover default settings, preserving a saved opt-out, onboarding with Set Both, unavailable access, companion rejection and a complete layered install, simulated reader check and restoration in a temporary store. No live system files were touched.

The team-signed Release DMG and a free local build from a clean source export passed checksums, read-only mount inspection and signature verification. The local application launched and quit in isolated mode. The same 59 cases passed from that clean export without a signing team. The screenshot-taking UI suite was compiled only. A first packaging attempt used human-readable entitlements. The corrected script requests XML and checks that the sandbox and file-selection entitlements survived. The same-team and local signing checks accepted their own companions and rejected substituted apps. The sandbox denied reading the adjacent app from a temporary folder. The signed app has a standard picker fallback. Verify this flow on a clean account.

Read [Build](docs/BUILD.md), [Testing](docs/TESTING.md), [Player](docs/PLAYER.md) and [Recovery](docs/RECOVERY.md). The original development log and detailed local test evidence have been preserved outside version control.

## Next work

1. On an authorized clean test account, follow Start Here from both apps in Applications. Exercise a missing player, the security-scoped picker and cancellation before any file changes.
2. With separate consent, run five locks, test both unlock methods and restore the original. Verify the backup checksum, current reader and visible Apple playback. Do not change the development Mac’s working setup to do this.
3. Continue the hardware matrix, long-duration measurements and upgrade tests. The macOS 26 adapter remains unverified. No Developer ID release, notarization or binary upload has been done.
