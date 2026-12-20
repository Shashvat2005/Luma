# Restore Original Wallpaper

Stop other wallpaper managers. In Luma use the menu bar or Settings → General → Restore Original Wallpaper. This closes the desktop windows and stops rotation. The underlying macOS desktop picture was never changed by the desktop engine. For a recorded aerial replacement, grant access to the original com.apple.wallpaper folder when prompted. Cancelling the picker or encountering a failed native restore leaves desktop assignments and rotation in place.

If an installation or restoration was interrupted, the Lock Screen settings show the journal. Check the UUID, then restore before applying another movie. A completed transaction can survive quitting the app. Never uninstall or delete the sandbox container before restoring.

After restoration, verify that the live digest matches the original. A player can still hold the displaced custom movie. Follow [Verify and refresh the native player](PLAYER.md) to check the restored file and test native playback. Do not install another video to refresh a reader. A file restore does not itself restart any process.

## If the app cannot open

Quit Luma. In Finder use Go → Go to Folder. For the original bundle identifier the default sandbox data folder is

```text
~/Library/Containers/com.shashvatgarg.Luma/Data/Library/Application Support/Luma
```

For a package built with `./scripts/package.sh --local`, replace `com.shashvatgarg.Luma` with `org.luma.local.Luma` in the path and command below. Always use the container of the build that installed the movie.

Find Recovery/transaction.json there. Verify the id and original checksum. The backup is `Backups/OriginalAerials/<id>.mov`. Keep a separate copy of the journal and backup. From the project directory run the following with the actual recorded UUID in place of UUID.

```sh
support="$HOME/Library/Containers/com.shashvatgarg.Luma/Data/Library/Application Support/Luma"
cat "$support/Recovery/transaction.json"
./scripts/recover.sh "$support" UUID
```

The source script requires Xcode. The standalone arm64 executable in the disk image accepts the same two arguments without Xcode. Run it from a trusted local build. Verify the displayed path and digest before typing RESTORE. The tool can only restore a recorded movie under the logged-in user's aerial video directory. It does not request root privileges, write the wallpaper store, alter the manifest or restart a process.

The transaction checks the backup and current hashes, stages a sibling copy, swaps atomically and verifies the result. A second restore is safe. If a file is missing, a link is detected, either digest is unknown, a partial staging copy is present or the journal is unreadable, stop. Preserve the files and do not force an overwrite. Compare checksums with `shasum -a 256` and investigate Settings changes or another manager. If the original backup is unavailable, choose a different Apple wallpaper and download a fresh one through System Settings. This cannot reconstruct a missing custom or third-party asset. macOS may retain a cached image. A backup contains the pre-Luma bytes and may itself be a third-party substitution.
