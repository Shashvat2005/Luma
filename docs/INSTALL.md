# Start here

Luma 1.0.0 beta 1 is for Apple Silicon. Build it from trusted source with Xcode 27.3 on your own Mac. There is no notarized download in this release. From the project folder, run `./scripts/package.sh --local` and open `dist/local/Luma.dmg`. A developer who can sign with the configured team can use `./scripts/package.sh` and `dist/Luma.dmg`.

1. Drag **Luma** and **Luma Player** from the same disk image to Applications. Keep the disk image for its recovery tool. Eject the image and open Luma. If macOS declines to open an app, check the build and signing identity. Leave Gatekeeper enabled.
2. In Discover, open Solstice and choose **Set Desktop**. This works independently of lock screen setup. Import personal movies with Command-I.
3. For the optional experiment on macOS 27, first restore any previous wallpaper substitution using the app that made it. Stop other wallpaper managers. In System Settings → Wallpaper, select one downloaded Apple aerial, enable **Show on all Spaces** and choose **Automatic** in Screen Saver. Leave its timer alone. Confirm that the Apple animation plays with Control–Command–Q before continuing.
4. In Luma, choose **Set Lock Screen** or **Set Both**. Choose **Check Selected Aerial**. Grant access to `~/Library/Application Support/com.apple.wallpaper` if prompted. Press Shift–Command–G to enter the folder path. Check the name and download status. Enable the experiment only if you accept that this also affects the underlying system wallpaper and screen saver.
5. Keep the three-minute setting for the tested Solstice setup. Choose **Review Replacement**. If a picker appears, select the matching **Luma Player.app**. Verify the target and backup paths, then choose **Back Up and Replace** only if they are correct.
6. Choose **Check Wallpaper Player**. This opens a read-only check. If the old movie is still open, review the separate **Restart Wallpaper Player Once** prompt and wait for macOS to reopen the movie. No Terminal command is needed. If the check fails, leave the installation in place and retry from Settings → Lock Screen.
7. Press Control–Command–Q, observe the animation, unlock normally and repeat. Report what played in Luma. Seeing a static system picture after unlocking is normal. Luma's desktop loop runs separately.

**Before uninstalling or switching builds**, choose **Restore Original Wallpaper**, grant folder access, check the player again and verify the original while locked. Keep the backup and journal. See RECOVERY.md if Luma cannot start. The local build and development-team build use different data folders. Never install over an active replacement made by another build.

Native playback depends on undocumented macOS behavior. The tested system was an M2 Pro running macOS 27.0.1 with Dubai Skyline. The player restart option is unavailable on macOS 26. Luma does not control the FileVault startup screen.
