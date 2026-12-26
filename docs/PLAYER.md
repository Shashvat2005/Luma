# Verify and refresh the native player

A verified replacement can coexist with a running renderer that still holds the previous movie. **Do not install the same video again to refresh it.** This guide applies to a completed install or restore. An interrupted or damaged transaction needs [Recovery](RECOVERY.md) first.

## Check without Terminal

A refresh asks macOS to reopen the installed video. Use it only if the player still has the old copy open. The animated desktop is independent of the lock screen.

1. On macOS 27 beta 3 opens Luma Player automatically after a verified installation. Use **Settings → Lock Screen → Check Wallpaper Player** to retry or check after restoring. In beta 2 you can also use the verified movie alert. If a beta 2 review is still open, close it before starting a fresh check. Allow access to the wallpaper folder when prompted. Current builds locate the signed player inside Luma. If using Xcode, stop the previous run and run the **Luma** scheme again. The older beta 1 package may require selecting its separate **Luma Player.app**. Never select the main Luma app as the player. No command or password is needed.
2. Luma verifies the original backup, journal, selection and installed video. For a custom installation, Luma also checks for HEVC temporal layers. If it says **This lock video needs a new export**, stop the refresh workflow. See the next section. Otherwise it opens a separate review window. The check expires in two minutes. A current source build removes the expired restart button and can accept a fresh review without quitting the helper. A retry never approves a restart. If the verified movie is already open, the check ends without restarting anything. If the movie cannot be matched, keep the files in place.
3. Only when a verified exchange for the selected aerial displaced the open video on macOS 27 will the window offer **Restart Wallpaper Player Once**. Review the two processes. Cancel leaves them alone. Approval asks the listed WallpaperAerialsExtension and WallpaperAgent to quit once. The desktop may flash briefly. Stay unlocked for up to 15 seconds while macOS relaunches them. No videos, caches or settings are changed by the tool.
4. After the check, press Control–Command–Q and watch the background for three seconds. Unlock normally. Report what played in Luma. Repeat without reinstalling or refreshing. If the lock screen was black, choose **Report a Problem → Black While Locked** or **Black on a Later Lock**. Stop there. Write down whether it was the first or a later lock and whether the desktop resumed. An open file alone cannot prove the video played.

The first Solstice test on macOS 27.0.1 showed motion. The native player logged a sample error on unlock. A later installation left the same player holding the prior Solstice copy, and the owner reported a black lock screen with working desktop playback. A refresh can resolve a stale file reference. The revised layered HEVC export subsequently played on consecutive locks. The renderer logged three play and pause cycles without a sample-reading failure. Refresh alone did not resolve that earlier error.

## If macOS kept a movie through several changes

Apple can continue reading the first movie even after a second or third successful installation. New versions remember the staging name and file identity of up to eight displaced movies for the same aerial and backup. A match still requires the current installation, the original backup and a single consistent reader. Multiple file descriptors for the same file are allowed. Mixed files, a changed inode or an unknown exchange stop the review.

Older journals only identify the latest exchange. If an earlier movie is still open, repeating the same check cannot reconstruct the missing history. Keep the installed movie, journal and backup intact. If a verified one-time refresh is unavailable, saving your work and logging out and back in can give macOS a fresh session. Check the player again and test a real lock. This fallback has not been physically verified on every version.

## When the installed video needs a new export

Older Luma builds could create a video that plays once and leaves a black background on the next lock. Restarting the player cannot add missing frame information. After a separate decision to upgrade, open the original source in Discover or My Library and choose Set Lock Screen. Review the exact replacement. Existing backups stay intact. The new build checks the exported frames before exchanging any file. The upgrade changes the installed movie, so it requires confirmation. Check the player after installation and authorize any restart separately. No re-encoding is required on each lock.

## When the lock video plays but the desktop goes black

On macOS 27.0.1 the first owner-confirmed Solstice animation was followed by a native sample-reading error during unlock. This is a different symptom from a player holding the old movie. A still frame after unlock is expected. A completely black desktop is a failure.

Open Luma and leave it running in the menu bar. If you already have a desktop assignment, Luma loads it on launch. In Lock Screen settings choose Report a Problem → Animated, Then Black After Unlock to keep the lock playback confirmation and report the desktop symptom separately. Use Show Saved Desktop to re-present the existing assignment. If no video is assigned, choose Set Desktop in the library. None of these actions installs a lock movie or requests a process restart. Closing the window leaves desktop playback active. Quitting Luma exposes the native desktop.

Test a second lock and unlock after about three seconds, then a longer lock past the first ten seconds. Record what appears on both sides of unlock and whether Luma is running. Avoid another refresh while the current movie is open. The overlay can keep a desktop visible, but it cannot repair Apple's internal video reader.

## Optional read-only developer checks

Use the signed Luma build that owns your existing sandbox. The developer CLI is a separate build output in dist/ or dist/local/. Run these checks from the matching build folder. Run these commands in Terminal from that folder, such as the project's dist directory. The two app commands check the backup and journal, then report the original video's sample timing, desktop assignment count and pause state. The standalone tool checks which file the current user's Apple renderer has open. Its watch mode observes file identities for 90 seconds while you manually lock and unlock. It reports times and movie details to Terminal. It does not capture screens, passwords, Touch ID, keystrokes or login events.

```sh
./Luma.app/Contents/MacOS/Luma --audit-recovery
./Luma.app/Contents/MacOS/Luma --audit-original-video
./luma-player
./luma-player --watch
```

The audit uses the app's own sandbox. The optional standalone companion runs in your foreground Terminal session, without administrator access. The sandboxed app uses the separate signed review window for the user-facing check. It never runs the Terminal tool. The companion does not install a service or monitor future unlocks.

| Result | Meaning | Next step |
| --- | --- | --- |
| current | The extension has the selected file's current device, inode and size open. | Test native lock. This does not establish visible playback. |
| displaced | A renderer still has an unlinked Luma staging file open on this volume. | Review one refresh after confirming the selected movie and backup. |
| ambiguous | Conflicting readers or file identities were found. | Stop and review the diagnostic output. |
| unavailable | No matching open movie was visible at this instant. | Try the read-only watcher around a normal lock. |

The developer CLI still requires an interactive confirmation before any signals. A cancelled check cannot acknowledge a successful refresh. Neither companion can confirm visible animation. A missed result notification can leave Luma waiting for a report.

## Physical verification

Record the installed version of Solstice before testing. Check five successive lock and unlock cycles, including Touch ID and password, without recording any credentials. Check lid close and wake, then quit Luma and lock again. Record whether motion begins, which video plays and whether a second lock freezes. Verify another normal login after a restart when convenient. A file can be open and still fail to play.

Only with separate approval, test a second custom movie and return to the first. Preserve the first original backup. Use Restore Original Wallpaper when authorized, check its checksum against the saved original, then follow the same refresh procedure if a displaced custom movie remains open. Confirm Dubai Skyline visibly plays again. Do not remove the app or its container before completing recovery.
