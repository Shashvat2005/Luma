# Luma · Lock screen guide

**1.0.0 beta 2 · Apple Silicon · macOS 26 or later**

For desktop wallpaper only, copy **Luma** to Applications, open it, choose a sample or import a video with **⌘I**, then select **Set Desktop**. You can stop here. Desktop playback leaves the Apple aerial file alone.

## Before you use the lock screen

**Already using Luma or another wallpaper manager?** If it replaced an Apple aerial, use that same app and build to restore the original before switching managers or signing identities. Quit the other manager. Keep the working app, its backup and its recovery journal until you have seen the original play again. The downloadable beta and a team-signed Xcode build use different libraries and backups.

The downloadable DMG is an ad hoc signed, unnotarized test build. If macOS blocks it, leave Gatekeeper enabled and follow the [source build instructions](https://github.com/Shashvat2005/Luma/blob/v1.0.0-beta.2/docs/BUILD.md). Current Luma includes its player. You only need to copy **Luma.app**. Keep the disk image for recovery.

### What changes

- **Set Lock Screen** replaces the movie of one downloaded Apple aerial in your account. The system desktop, screen saver and Spaces that share it can also change. **Set Both** additionally starts Luma’s independent desktop loop.
- System Settings can keep showing the Apple name and thumbnail. Choosing that thumbnail again does **not** put its original movie back. The replacement can remain after you quit Luma, log out or restart.
- Luma verifies a backup of the file it finds before making the change. If another app already changed the movie, that file may be what gets backed up. Start with an Apple aerial you recognize.
- Luma prepares a silent movie. Repeating short clips, keeping the original and staging the replacement use extra disk space. Use a landscape SDR clip without private material. Anyone who can see your locked Mac can see it.
- macOS handles the real lock screen, Touch ID and passwords. Luma never asks for login credentials or changes FileVault startup. This experiment uses undocumented wallpaper behavior. It has worked on macOS 27.0.1 with Dubai Skyline. Other versions and Macs may behave differently.

## Set a video

1. In **System Settings → Wallpaper**, download and select **one** Apple aerial, such as **Cityscape → Dubai Skyline**. Enable **Show on all Spaces**. Avoid Shuffle Aerials.
2. Open **Screen Saver…** and select **Automatic**. Leave the start timer alone. On macOS 27, Luma also recognizes separate desktop and screen saver selections when both use the same aerial. If the screen stays still, use Automatic.
3. Press **Control–Command–Q** and verify the Apple animation, then unlock normally. If it is already wrong or black, stop here and resolve that first.
4. In Luma, open a sample or import an H.264 or HEVC MP4, MOV or M4V. Choose **Set Lock Screen** or **Set Both**. In **Settings → Lock Screen**, choose **Check Selected Aerial**.
5. In the folder picker press **Shift–Command–G**, enter `~/Library/Application Support/com.apple.wallpaper`, then choose that folder. The check reads the selection. Confirm the name and access in **Aerial Diagnostics**.
6. Turn on **Enable Experimental Lock Screen** and keep **Repeat Short Movies to at Least 3 Minutes** enabled for the first test. Choose **Review Replacement**. Check the video, target and original backup location. Only choose **Back Up and Replace** if they match. Wait for verification.
7. Choose **Check Wallpaper Player**. If macOS still has a verified older movie open, Luma Player may offer **Restart Wallpaper Player Once** on macOS 27. This optional action asks WallpaperAerialsExtension and WallpaperAgent to quit once. The desktop can flash. Stay unlocked for up to 15 seconds as macOS reopens them. No Terminal command is required. If the right movie is open, skip the restart.
8. Lock with **Control–Command–Q**, observe for several seconds, unlock and repeat. Report **Expected Movie Played** only if you saw it animate. A still Apple background after unlocking is normal. Keep Luma running for continuous desktop playback.

## If something looks wrong

- **Old movie** — use **Check Wallpaper Player** before trying another install. File verification alone cannot confirm visible playback.
- **Black or frozen** — check **Wallpaper → Screen Saver → Automatic**, then **Check Selected Aerial**. Use **Report a Problem** in Luma. Avoid repeated replacements or restarts. See [PLAYER.md](PLAYER.md).
- **Conflicting movie, failed verification or missing backup** — stop. Keep the files, app and journal. Do not erase the container or overwrite another manager’s changes. See [RECOVERY.md](RECOVERY.md).

## Restore before uninstalling

In the build that installed the movie, choose **Restore Original Wallpaper** from the menu bar or **Settings → Lock Screen**. Grant the folder again if asked. Restoration also stops Luma’s desktop loops and playlist rotation. Run **Check Wallpaper Player**, then lock twice to confirm the original plays. If Luma cannot open, keep this image and use the standalone recovery instructions in [RECOVERY.md](RECOVERY.md).
