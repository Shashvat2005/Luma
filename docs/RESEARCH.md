# Native video wallpaper feasibility

## Local evidence, 19 December 2026

Read-only inspection on Mac14,9, M2 Pro, 16 GB, arm64, macOS 27.0.1 (26A434), Xcode 27.3 (27C47), Swift 6.4.4. This is **not** a Tahoe 26.5.1 test. The original shared Luma scheme built before editing. The original project uses Xcode 27's project.xcproj format, automatic signing, hardened runtime, sandbox and read-only user selection. The initial SDK and Swift language targets were 27 and 5.

Under the user's Library/Application Support/com.apple.wallpaper, Store/Index.plist has AllSpacesAndDisplays, Displays, Spaces and SystemDefault. The initial snapshot contained image, default and screen-saver providers, an idle-only global record and nine movies. The local aerials/manifest/entries.json lists assets with id, categories, previews and rendition URLs, including high frame rate variants. A directory listing cannot establish selection or original Apple provenance. The installed ExtensionKit directory contains WallpaperAerialsExtension. Process inspection was restricted. No process was restarted and no settings, caches or assets were changed.

## Dubai Skyline follow-up, 20 December 2026

The later store on 27.0.1, last changed on 19 December at 17:50:53 IST, matches the supplied System Settings screenshots. Both AllSpacesAndDisplays and SystemDefault are linked projects. Each Linked.Content.Choices array holds one com.apple.wallpaper.choice.aerials choice. Its binary Configuration plist contains assetID `00BA71CD-2C54-415A-A68A-8358E677D750`. The Files array is empty. The UUID in EncodedOptionValues belongs to a separate appearance option. Both Displays and Spaces are empty. The linked choice is consistent with Automatic in the screenshot, without a separate Idle record. The start timer is Never. Neither automated inspection nor the reported manual lock required a timer change.

The observed Shuffle value is the string `$null`. Missing Shuffle is also covered by fixtures. [Apple's Wallpaper guide](https://support.apple.com/en-my/guide/mac-help/mchlp1103/27/mac/27) presents Shuffle Aerials as a separate choice. Manifest includeInShuffle is eligibility. Several entries share the accessibility label Dubai. The unique manifest match supplies localizedNameKey DB_D002_C003_NAME, which the manifest's TVIdleScreenStrings.bundle/Contents/Resources/Localizable.nocache.loctable maps to Dubai Skyline in English. This name is for display only.

Read-only inspection found 14 movies and verified the selected UUID's .mov with AVFoundation. It was 445,399,708 bytes, 3840 × 2160 HEVC, approximately 360.36 seconds with a nominal rate of 239.76 fps. The actual rendering cadence is unknown. The original parser also accepted this later snapshot. Its first guard rejects the earlier AllSpacesAndDisplays.Type of idle. All failures previously shared one message and the app retained the previous result until another check. The precise store contents at the time of the reported alert were unavailable. There is no evidence that the user enabled shuffle.

The reference Mac's owner reports Apple aerial motion during native lock and working Luma desktop playback. Static system wallpaper after unlock is expected. The local dry run read a copy of the later index, manifest and names table with generated fixture media. It did not exercise native lock playback of a substituted movie.

## Source review

These observations describe implementations, not independent verification. No code, artwork or movies were reused. The first five repositories have MIT license files at the inspected revisions. LiveDesk states MIT in its README without a root LICENSE at that revision.

- [LivePaper, AerialsInjector.swift, 552d6c6](https://github.com/Raunik2/LivePaper/blob/552d6c6/Sources/AerialsInjector.swift) creates custom manifest entries, linked provider choices and thumbnails, clears caches and restarts processes. Flexible, with many independently mutable files.
- [animated, LockScreenInstaller, 04960d1](https://github.com/vlzuiev/animated/blob/04960d1/Sources/LockScreenInstaller.swift) uses AVFoundation video-only passthrough, repeats short clips to at least 180 seconds, falls back to HEVC and changes poster state. Its [refresher](https://github.com/vlzuiev/animated/blob/04960d1/Sources/LockScreenRefresher.swift) reports black subsequent locks and resets the renderer after unlock. Choosing the first download or restarting on every unlock is unsuitable here.
- [aerial-manager, wallpaper.rs, 281cac6](https://github.com/kimmjen/aerial-manager/blob/281cac6/src-tauri/src/wallpaper.rs) reads nested binary configuration data and rewrites selection. [slots.rs](https://github.com/kimmjen/aerial-manager/blob/281cac6/src-tauri/src/slots.rs) backs up per UUID. [transcode.rs](https://github.com/kimmjen/aerial-manager/blob/281cac6/src-tauri/src/transcode.rs) favors landscape HEVC and caps high frame rates, differing from animated's H.264 report.
- [tahoe-live-lockscreen, installer, 3a6582d](https://github.com/AzhadArshad/tahoe-live-lockscreen/blob/3a6582d/install-lockscreen-video.sh) asks for a slot, encodes silent all-intra HEVC at 60 fps and repeats by stream copy to avoid freezing. It also changes thumbnails. Long all-intra output can be expensive.
- [mural, AerialCatalog, fdbc452](https://github.com/da-the-dev/mural/blob/fdbc452/Sources/WallpaperKit/AerialCatalog.swift) registers movies in the manifest. [WallpaperStore](https://github.com/da-the-dev/mural/blob/fdbc452/Sources/WallpaperKit/WallpaperStore.swift) rewrites Idle choices throughout the store for independent idle presentation. This risks conflicts with System Settings, Spaces and future schema changes.
- [LiveDesk, LockScreenManager, 64f5d7a](https://github.com/yoshidan/LiveDesk/blob/64f5d7a/LiveDesk/LiveDesk/LockScreenManager.swift) inspects linked records and uses privileged operations in some paths. [VideoWindowController](https://github.com/yoshidan/LiveDesk/blob/64f5d7a/LiveDesk/LiveDesk/VideoWindowController.swift) uses desktop level plus one, per-screen windows and coverage polling. Avoid ownership changes and polling.
- [Wallspace](https://wallspace.app/) advertises local import, displays and a gallery. Its [announcement](https://wallspace.app/blog/lock-screen-wallpapers-sequoia/) and [technical overview](https://wallspace.app/blog/lock-screen-support-deep-dive/) describe one action applying a shared movie on 26+, without specifying a public registration API. These are vendor claims, not a compatibility guarantee.

## Options and decision

[Apple's Wallpaper settings](https://support.apple.com/guide/mac-help/choose-your-desktop-picture-mchlp3013/mac) and [screen saver controls](https://support.apple.com/en-euro/guide/mac-help/mchl4b68853d/27/mac/27) link aerials with idle presentation and unlock. [NSWorkspace](https://developer.apple.com/documentation/appkit/nsworkspace/setdesktopimageurl(_:for:options:)) sets a desktop image. A ScreenSaver module is not a public arbitrary lock video registration interface. No equivalent public macOS API was found in the local SDK or documentation. A desktop window is reversible and independent, but cannot implement native authentication or control the secure session.

Prototype only the selected-file approach. Require one explicit linked aerial UUID, reject conflicts, check manifest membership, back up and swap that movie alone. Treat WallpaperAgent as the system's state coordinator and the aerial extension as a possible caching consumer, based on the above sources. Neither caching policy nor reload behavior is documented. Avoid rewriting the store, manifest, poster caches and permissions on existing files. Apple's updates, re-downloads and other apps may replace the target. Require explicit confirmation and revalidate at commit. The backup represents bytes immediately before Luma, not an authenticated Apple download. Use a fresh, dedicated Apple aerial and avoid concurrent wallpaper managers.

[Sandbox access](https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox) requires user selection of the wallpaper folder for read/write access. No root, Full Disk Access, Accessibility, Screen Recording, SIP changes or private frameworks are part of the design. Sandbox or system policy may still refuse. Direct distribution is the initial path. App Review acceptance is unknown.

| System or scenario | Evidence | Policy |
| --- | --- | --- |
| Sonoma / Sequoia and earlier | Store and asset locations can differ, no local run | Unsupported |
| Tahoe 26.x | Community examples of user-level linked aerials | Experimental, require exact schema and opt-in |
| 27.0.1 | Live Dubai Skyline selection, linked Automatic saver, verified Solstice substitution | Repeated animation and working desktop confirmed with layered HEVC on one Mac |
| Other major releases | No adapter evidence | Refuse installation, allow recovery |
| FileVault before login | Outside user session | Out of scope |

## First real replacement and player lifecycle, 20 December 2026

The user selected Solstice, granted folder access and reported Dubai motion after Control–Command–Q. Both the early check and a recheck nine hours later found the same movie, selection, journal and native processes. The detailed integrity logs stay local.

The installed file was a 180-second silent QuickTime HEVC video. An extracted frame matched Solstice and the first ten seconds scored 0.996225 SSIM against its source. The journal's prepared digest matched the installed file and the original backup matched the pre-install Dubai digest. There was no restored original at the selected path. The native extension retained an open, unlinked 445,399,708-byte Luma staging inode, the size of the original. This descriptor is distinct from the backup copy and the installed file. Its name predates the latest journal entry. The descriptor's bytes were not directly hashed.

WallpaperAgent and WallpaperAerialsExtension started before installation. The latter's unified log showed a Core Media asset reader around 01:37:05–13 IST and a player state change. The reader URL was private. File descriptor inspection supplied the missing file identity. The current wallpaper processes had no other visible movie open in this snapshot. A 90-second read-only watch still showed the displaced reader. No lock cycle is inferred from this watch. The live evidence explains how the original remains available after a verified swap. There is no need to posit an alternate provider, automatic redownload, immutable fallback or a second disk cache to explain that observation. It does not establish the replacement's compatibility after refresh.

RENAME_SWAP changes the directory entries. An existing open handle still addresses the old inode after its temporary name is unlinked. A new regression test reproduces this across installation and restoration. The original is protected separately in the backup. Do not change to truncating an active movie in place.

### Refresh comparison

The project revisions below were checked against their remote HEADs during the investigation. Their observations are implementation reports. Only Luma's local results are direct evidence for this Mac.

| Source | Refresh behavior and difference from Luma |
| --- | --- |
| [animated installer](https://github.com/vlzuiev/animated/blob/04960d1/Sources/LockScreenInstaller.swift#L294-L320) and [unlock observer](https://github.com/vlzuiev/animated/blob/04960d1/Sources/LockScreenRefresher.swift) | Refreshes the poster and can rewrite default desktop choices on 27. Restarts the extension then agent on install and restore. Reports that extension-only reset on 27 can leave it idle. Uses both on unlock on 27, extension alone on 26. Dubai already has an explicit linked choice. Luma avoids automatic unlock restarts. |
| [LivePaper](https://github.com/Raunik2/LivePaper/blob/552d6c6/Sources/AerialsInjector.swift#L315-L334) | Changes registration and configuration, clears extension bitmap cache files, resets cache version and restarts WallpaperAgent. No evidence here justifies modifying those caches. |
| [mural](https://github.com/da-the-dev/mural/blob/fdbc452/Sources/WallpaperKit/WallpaperStore.swift#L188-L197) and [reapply](https://github.com/da-the-dev/mural/blob/fdbc452/Sources/WallpaperKit/Reapply.swift) | Rewrites idle choices, restarts WallpaperAgent and rechecks desired state when reapplied. A matching linked selection already exists here. |
| [tahoe-live-lockscreen](https://github.com/AzhadArshad/tahoe-live-lockscreen/blob/3a6582d/install-lockscreen-video.sh#L293-L332) and [restore](https://github.com/AzhadArshad/tahoe-live-lockscreen/blob/3a6582d/restore-original.sh#L53) | Restarts the extension and suggests unlock and playback timers through Hammerspoon. It does not establish macOS 27 respawn behavior. |
| [aerial-manager slots](https://github.com/kimmjen/aerial-manager/blob/281cac6/src-tauri/src/slots.rs#L131-L164) and [restart routine](https://github.com/kimmjen/aerial-manager/blob/281cac6/src-tauri/src/wallpaper.rs#L50-L55) | Restarts the agent then the aerial extension on slot application and restoration. Its restart routine does not check which inode the relaunched player holds. |

The original Luma transaction verified the movie but left the player alone. The [NSWorkspace desktop APIs](https://developer.apple.com/documentation/appkit/nsworkspace/setdesktopimageurl(_:for:options:)) offer no documented way to invalidate an aerial reader. Apple documents that sandboxed apps cannot [terminate other applications](https://developer.apple.com/documentation/appkit/nsrunningapplication/terminate()). The signed app's own descriptor probe was also restricted. The separate [foreground companion](PLAYER.md) inspects files first, skips signalling if the verified inode is already open, and requires per-operation approval before targeting only a unique displaced extension and its agent. No manager, cache, poster or wallpaper store edits. This paired refresh is a candidate for macOS 27. Physical validation remains required.

## Approved native reopen

On 20 December 2026 at 11:07 IST the owner authorized a single paired refresh. The new WallpaperAerialsExtension opened the exact Solstice inode and reported a successful read and still-frame handling. The signed recovery audit and live hashes were unchanged afterward. This validates reopening on this configuration. It does not establish whether both processes must be restarted, whether every subsequent lock will animate or whether a restore needs another refresh.

## Unlock sample failure

At 11:09 IST the owner saw animated Solstice followed by black wallpaper on unlock. The extension started rendering at 11:09:15.597. At 11:09:24.531 it began ramping down. About 126 ms later it reported `WallpaperExtensionKit.VideoSampleReadingErrors Code=4` and the video layer failed to acquire its next sample. Both renderer readiness flags changed to false. This is a failure in the native handoff. The underlying reason for code 4 is undocumented. The renderer still had the correct inode open. No process restart or cache edit was performed after this observation.

AVSampleCursor inspection found 4,320 samples at 24 fps with 162 full sync samples in Solstice, and 86,401 at nominal 239.76 fps with 73 full sync samples in the verified original. Both timelines have reordered presentation timestamps in decode order, no non-increasing decode timestamps and no positive gaps in presentation order. Solstice has a single edit list entry and the next ten-second repetition starts with a sync sample. This does not attribute the error to the loop boundary, frame cadence, keyframe spacing or an unsupported codec. Test unlock before and beyond the first repeat before changing the export profile.

Luma was closed at the post-test process check. Its saved preferences had one unpaused assignment for all displays. Opening Luma should restore that independent desktop surface. This needs a physical check and does not establish that the underlying native wallpaper has recovered.

## Later locks with the desktop working

At 11:21:01 IST on 20 December a second completed transaction installed a newly encoded Solstice. The signed journal identified the old digest as the previous movie. The new digest matched the selected file. The backup and wallpaper index were unchanged. A comparison of the first ten seconds against the bundled sample gave SSIM 0.994258. WallpaperAerialsExtension still held the first Solstice movie, now with zero links under the new transaction’s staging name.

The extension logged Play at 11:21:38 and 11:22:33. Both filtered sequences ended in Pause with no action, unlike the initial successful read and render. The owner reported black while locked and a working animated desktop. The earlier native sample-reading failure predates this second file exchange. These observations do not establish why the player stopped rendering, and the new video was not open in the inspected reader. Do not re-encode again to troubleshoot this state.

The macOS 27 SDK documents that NSWorkspace ignores launch arguments from sandboxed callers. Luma therefore uses an explicit application URL for a read-only inspection and keeps restart approval in the foreground companion. Sandbox access to an adjacent app in a Desktop checkout can be denied. A standard open panel allows the user to select that app for signature verification.

## Reproduction on a current reader and temporal-layer comparison

At 11:45:43 IST a second individually approved refresh reopened the new Solstice inode. At 12:00:24 the owner saw animation. At 12:00:31.425 the video player entered ramp-down. One millisecond later it logged code 4, then flushed both layers and set both display readiness flags to false. Subsequent play calls at 12:00:34 and 12:00:44 were followed by no-op pauses without a new successful reader start. The owner confirmed a black second lock and ongoing animated desktop. The renderer still held the correct inode, with no intervening change in the movie, settings, journal or backup. The error occurred before the first ten-second loop boundary.

[AlexisBCD’s technical report](https://github.com/AlexisBCD/macos-custom-video-wallpaper-fix) associates this private code with missing temporal information during the slowdown. The [MIT-licensed example](https://github.com/AlexisBCD/macos-custom-video-wallpaper-fix/blob/main/encode_temporal.swift) uses a direct compression session. Luma’s implementation independently uses AVAssetWriter’s compression dictionary and async sample receivers. No third-party source or media was incorporated. Apple documents the [base-layer frame rate](https://developer.apple.com/documentation/videotoolbox/kvtcompressionpropertykey_baselayerframerate) and [sample attachment](https://developer.apple.com/documentation/coremedia/kcmsampleattachmentkey_hevctemporallevelinfo). Apple does not document this private wallpaper error or guarantee that two temporal levels are sufficient.

AVAssetReader compared compressed frames, skipping edit markers. Both the unmodified backup and the new candidate expose temporal information via Core Media. The ordinary HEVC preset produced none on the installed video.

| Movie | Frames | With temporal info | Temporal levels | Sublayer access points |
| --- | ---: | ---: | ---: | ---: |
| Verified Dubai backup | 86,401 | 86,401 | 5 | 81,000 |
| Installed Solstice at 12:00 | 4,320 | 0 | 0 | 0 |
| Isolated layered Solstice, 180 s | 4,320 | 4,320 | 2 | 2,106 |

The new MOV keeps the same content, resolution, 24 fps, SDR, silence and 180-second duration. It also changes the HEVC profile, keyframe spacing and bitrate. The physical trial below tested these changes together.

## Live layered trial on macOS 27.0.1

With the owner’s separate approval, a signed Luma trial build used the standard folder picker and existing transaction engine to install the exact tested 19,959,950-byte export. The installed file matched all 4,320 temporal sample checks. The original backup and index remained unchanged. Once again the existing reader held the prior, unlinked video. After the approved one-time paired refresh, the new renderer opened the correct file at 17:11:05 IST and successfully read its initial still. The owner then confirmed that the revised movie played on repeated native locks and the desktop worked after unlock. A focused review of the renderer events found three play and pause cycles with no video sample-reading errors. The observed export works in this configuration. Neither the three-minute duration nor any individual encoder option has been isolated as the sole cause.

## Outstanding experiments

On a consenting test account compare silent HEVC MOV against H.264 passthrough, SDR versus HDR, rotated versus normalized, short versus extended, first frame and poster after replacement, end-of-file freeze, repeated locks and post-unlock timing. Check native lock shortcut, inactivity, Touch ID, password, sleep, lid, reboot, Spaces and Settings changes separately. Log whether reselecting via Settings is necessary. No minimum duration, seamless frame handoff, restart requirement, compatibility or first-frame cache behavior has been established. Native animation may also affect the underlying desktop. Use an independent muted desktop loop and fade where appropriate.
