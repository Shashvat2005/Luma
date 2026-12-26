# Luma · Lock screen guide

**1.0.0 beta 3 · Build 4 · Apple Silicon · macOS 26 or later**

Quit any running copies of Luma and Luma Player. Open the disk image, select **Luma** and **Luma Player**, then drag both icons onto the **Applications** shortcut. Eject the image and open **Luma** from Applications. Luma opens the player when needed. Find this guide again under **Help → Lock Screen Guide**.

For desktop wallpaper only, choose a sample or import a video with **⌘I**, then select **Set Desktop**. You can stop here. Desktop playback leaves the Apple aerial file alone.

## Before you use the lock screen

**Updating the GitHub beta 2 download?** The new download uses the same library and recovery folder. Keep the existing container and use **Check Wallpaper Player** before considering a replacement.

**Switching from a team-signed Xcode build or another wallpaper manager?** If it replaced an Apple aerial, use that same app and build to restore the original before switching managers or signing identities. Quit the other manager. Keep the working app, its backup and its recovery journal until you have seen the original play again. The downloadable beta and a team-signed Xcode build use different libraries and backups.

The downloadable DMG is an ad hoc signed, unnotarized test build. If macOS blocks it, leave Gatekeeper enabled and follow the [source build instructions](https://github.com/Shashvat2005/Luma/blob/v1.0.0-beta.3/docs/BUILD.md). Keep both apps from the same image. Keep the disk image for recovery.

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
7. On macOS 27 this build opens Luma Player after a verified install, before any desktop conversion. If you closed the review or it expired, choose **Settings → Lock Screen → Check Wallpaper Player**. If macOS still has a verified older movie open, Luma Player may offer **Restart Wallpaper Player Once** on macOS 27. This optional action asks WallpaperAerialsExtension and WallpaperAgent to quit once. The desktop can flash. Stay unlocked for up to 15 seconds as macOS reopens them. No Terminal command is required. If the right movie is open, skip the restart.
8. Lock with **Control–Command–Q**, observe for several seconds, unlock and repeat. Report **Expected Movie Played** only if you saw it animate. A still Apple background after unlocking is normal. Keep Luma running for continuous desktop playback.

## If something looks wrong

- **Old movie** — use **Check Wallpaper Player**. Reinstalling cannot force macOS to close an earlier movie. For an installation from an older build, use **Check Installed Video Instead** if offered. The new build recognizes the same input and repeat setting on subsequent installations.
- **Still desktop** — check the sidebar or menu bar for a pause reason. The default 15% battery threshold applies even when Pause on Battery is off. If playback is allowed, give the player a few seconds to recover. Choose **Set Desktop** to start a fresh loop without touching the lock screen. For a recurring issue, use **Settings → Advanced → Export Session Log**.
- **Black or frozen** — check **Wallpaper → Screen Saver → Automatic**, then **Check Selected Aerial**. Use **Report a Problem** in Luma. Avoid repeated replacements or restarts. See [PLAYER.md](PLAYER.md).
- **Conflicting movie, failed verification or missing backup** — stop. Keep the files, app and journal. Do not erase the container or overwrite another manager’s changes. See [RECOVERY.md](RECOVERY.md).

## Restore before uninstalling

In the build that installed the movie, choose **Restore Original Wallpaper** from the menu bar or **Settings → Lock Screen**. Grant the folder again if asked. Restoration also stops Luma’s desktop loops and playlist rotation. Run **Check Wallpaper Player**, then lock twice to confirm the original plays. If Luma cannot open, keep this image and use the standalone recovery instructions in [RECOVERY.md](RECOVERY.md).
