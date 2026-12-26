# Build, install and remove

## First build on your own Mac

From the root of a trusted clone, use the local package mode. It builds both apps without a developer account, checks the host entitlements, signs the companion locally and records its exact CodeDirectory hash inside the signed host. No saved Xcode settings are changed. Use both apps from a single build. The separate bundle identifier `org.luma.local.Luma` uses a different library and recovery directory. **Restore an existing replacement with the original build before changing signing identity.**

```sh
./scripts/package.sh --local
open dist/local/Luma.dmg
```

Follow [Start here](INSTALL.md). For a team-signed Xcode Run, select the **Luma** scheme and My Mac. Stop the previous run and press Command-R. Xcode builds Luma Player as a dependency and embeds the signed app in `Luma.app/Contents/Helpers`. No disk image or manual helper selection is needed. The unconfigured ad hoc Xcode Run has no pinned hash. Use --local for an ad hoc build. The beta 3 test image on the `dmg` branch uses this local mode. It is unnotarized, so another Mac may block it. Leave Gatekeeper enabled and rebuild locally if necessary.

## Local development

The folder-synchronized project uses Xcode 27's project.xcproj format. Use Xcode 27.3 or a compatible later version. Xcode 26.6 project-format support is unverified. The app and unit tests target macOS 26, the generated Swift Testing UI runner targets 27. Swift 6 mode, automatic signing, original team and bundle identifiers are preserved. App Sandbox and hardened runtime remain enabled. User-selected file access is read/write for the explicitly selected wallpaper directory and local export panels.

Open Luma.xcodeproj, choose the shared Luma scheme and My Mac. Use Product → Run or Product → Test. The following commands run from the project root.

```sh
xcodebuild -project Luma.xcodeproj -scheme Luma -destination 'platform=macOS,arch=arm64' -configuration Debug -derivedDataPath .build/DebugData build
xcodebuild -project Luma.xcodeproj -scheme Luma -destination 'platform=macOS,arch=arm64' -configuration Debug -derivedDataPath .build/IsolatedData -xcconfig Tools/Isolated.xcconfig test
xcodebuild -project Luma.xcodeproj -scheme Luma -destination 'platform=macOS,arch=arm64' -configuration Release -derivedDataPath .build/ReleaseData build
./scripts/package.sh
```

The separate test configuration uses disposable host and test identifiers. The embedded player keeps the identifier required by the signature check. No project signing changes are saved. Tests use temporary libraries and test mode refuses live lock operations. If an earlier ad hoc app conflicts with an existing sandbox container, decline the OS request to open that build and return to the original signed application. Avoid alternating signing identities against a shared app identifier.

For an isolated command-line test without a signing team, use the Debug test command above with `CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=''` and a separate bundle identifier per product. The UI suite attaches screenshots. Use `-only-testing:LumaTests` for non-UI verification.

## App icon

Luma and its embedded player share the checked-in AppIcon catalog. To regenerate its ten PNGs after replacing the square source artwork in `Tools/Artwork/Luma.png`, run `xcrun swift Tools/Icon.swift` from the repository root. The source must be at least 1024 × 1024 pixels. Normal Xcode builds use the generated assets directly. Stop an older run before running the Luma scheme again. Debug sets the Dock image from the bundled icon on launch. The menu bar and sidebar use the same artwork.

## Packaging and distribution

The script accepts an optional path to an existing signed .app. Otherwise it builds Release with the saved project settings. It verifies the signature, builds arm64 luma-recover, the developer CLI and a separate foreground [Luma Player](PLAYER.md) app signed with the host identity, and creates a compressed image with Luma, Luma Player and an Applications link. In local mode it places `instructions.md`, `PLAYER.md`, `RECOVERY.md` and `LICENSE` in `Luma.app/Contents/Resources/Guides` and signs the standalone recovery executable in `Contents/Helpers`. The two command-line tools are also kept in the build output directory. Pre-signed bundles are left intact. Local packaging removes the debugger entitlement from the staged signatures before pinning the player. It verifies the host still has sandbox and file access entitlements. Outputs are dist/Luma.app, dist/Luma Player.app, dist/luma-recover, dist/luma-player and dist/Luma.dmg. Prior local products are archived under .build. Build directories and products are ignored by Git. Nothing is uploaded. If given a prebuilt app without a team the script stops and recommends --local. For --local all products are in dist/local. Run `dist/Luma.app/Contents/MacOS/Luma --audit-player` on a current build to inspect the embedded copy without launching it. Expect `embeddedReadable=true signatureStatus=0`. This diagnostic deliberately ignores other installed copies. Legacy separate companions are a fallback for normal use and require the same signature checks. An inspection never approves a restart.

For a notarized distribution build, use an authorized Developer ID Application certificate, hardened runtime, timestamped signatures and distribution entitlements without get-task-allow. Sign the CLI separately before creating the image. Verify signatures and the DMG. Only after explicit authorization, use Apple's notarytool with a Keychain profile, staple the successful ticket and validate on a clean Mac. The local development signature is not a distribution signature. Never bypass Gatekeeper.

The checked-in `scripts/InstallerLayout.dsstore` is a generated Finder layout, copied to `.DS_Store` only in the image. It stores a 620 × 230 icon view with 100-point icons at (105, 98), (284, 98) and (514, 98). It contains no machine-specific paths, bookmarks or background image. Packaging requires no Finder automation.

## Install and uninstall

For local testing, open the signed app or mount the verified image and drag both Luma and Luma Player onto Applications. Keep the recovery tool and instructions accessible separately. Verify the signing origin. On another Mac a development build may be refused. Use a trusted local build or a notarized release.

To uninstall, restore the wallpaper in Luma first, verify the original, disable Launch at Login and quit. Remove the application from Applications. Preserve the sandbox container until you have copied out all wanted managed videos and verified backups. Reference originals remain in their chosen locations. See [Recovery](RECOVERY.md). No files belonging to another wallpaper utility should be removed.
