# Build, install and remove

## First build on your own Mac

From the root of a trusted clone, use the local package mode. It builds both apps without a developer account, checks the host entitlements, signs the companion locally and records its exact CodeDirectory hash inside the signed host. No saved Xcode settings are changed. Use both apps from a single build. The separate bundle identifier `org.luma.local.Luma` uses a different library and recovery directory. **Restore an existing replacement with the original build before changing signing identity.**

```sh
./scripts/package.sh --local
open dist/local/Luma.dmg
```

Follow [Start here](INSTALL.md). A bare Xcode Run is sufficient for desktop development. For the macOS 27 experiment Luma checks the companion before offering a replacement. Do not send an ad hoc package to somebody else.

## Local development

The folder-synchronized project uses Xcode 27's project.xcproj format. Use Xcode 27.3 or a compatible later version. Xcode 26.6 project-format support is unverified. The app and unit tests target macOS 26, the generated Swift Testing UI runner targets 27. Swift 6 mode, automatic signing, original team and bundle identifiers are preserved. App Sandbox and hardened runtime remain enabled. User-selected file access is read/write for the explicitly selected wallpaper directory and local export panels.

Open Luma.xcodeproj, choose the shared Luma scheme and My Mac. Use Product → Run or Product → Test. The following commands run from the project root.

```sh
xcodebuild -project Luma.xcodeproj -scheme Luma -destination 'platform=macOS,arch=arm64' -configuration Debug -derivedDataPath .build/DebugData build
xcodebuild -project Luma.xcodeproj -scheme Luma -destination 'platform=macOS,arch=arm64' -configuration Debug -derivedDataPath .build/IsolatedData -xcconfig Tools/Isolated.xcconfig test
xcodebuild -project Luma.xcodeproj -scheme Luma -destination 'platform=macOS,arch=arm64' -configuration Release -derivedDataPath .build/ReleaseData build
./scripts/package.sh
```

The separate test configuration uses a disposable bundle identifier per target. No project signing changes are saved. Tests use temporary libraries and test mode refuses live lock operations. If an earlier ad hoc app conflicts with an existing sandbox container, decline the OS request to open that build and return to the original signed application. Avoid alternating signing identities against a shared app identifier.

For an isolated command-line test without a signing team, use the Debug test command above with `CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=''` and a separate bundle identifier per product. The UI suite attaches screenshots. Use `-only-testing:LumaTests` for non-UI verification.

## Packaging and distribution

The script accepts an optional path to an existing signed .app. Otherwise it builds Release with the saved project settings. It verifies the signature, builds arm64 luma-recover, the developer CLI and a separate foreground [Luma Player](PLAYER.md) app signed with the host identity, and includes instructions and license in a verified compressed image. Outputs are dist/Luma.app, dist/Luma Player.app, dist/luma-recover, dist/luma-player and dist/Luma.dmg. Prior local products are archived under .build. Build directories and products are ignored by Git. Nothing is uploaded. If given a prebuilt app without a team the script stops and recommends --local. For --local all products are in dist/local. To test the companion with a signed Xcode build, keep the two apps together or put the companion in Applications. Run `dist/Luma.app/Contents/MacOS/Luma --audit-player` for a signature check of its sibling without starting any player. A sandbox denial can make the adjacent bundle unreadable in a Desktop checkout or temporary directory. The diagnostic can then report siblingReadable=false. In that case select Luma Player.app in the app picker. Both paths enforce the same signing requirement. The picker grants read access to the companion. Its launch and any restart remain separate actions.

For a public build, use an authorized Developer ID Application certificate, hardened runtime, timestamped signatures and distribution entitlements without get-task-allow. Sign the CLI separately before creating the image. Verify signatures and the DMG. Only after explicit authorization, use Apple's notarytool with a Keychain profile, staple the successful ticket and validate on a clean Mac. The local development signature is not a distribution signature. Never bypass Gatekeeper.

## Install and uninstall

For local testing, open the signed app or mount the verified image and drag Luma and Luma Player to Applications. Keep the recovery tool and instructions accessible separately. Verify the signing origin. On another Mac a development build may be refused. Use a trusted local build or a notarized release.

To uninstall, restore the wallpaper in Luma first, verify the original, disable Launch at Login and quit. Remove the application from Applications. Preserve the sandbox container until you have copied out all wanted managed videos and verified backups. Reference originals remain in their chosen locations. See [Recovery](RECOVERY.md). No files belonging to another wallpaper utility should be removed.
