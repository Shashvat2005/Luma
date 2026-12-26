#!/bin/zsh
# Build and verify a disk image locally. This script never uploads it.
set -euo pipefail
cd "$(dirname "$0")/.."
output="$PWD/dist"
localBuild=0
if (( $# > 1 )); then
    echo "Usage: $0 [--local | path/to/signed/Luma.app]" >&2
    exit 2
elif [[ "${1:-}" == --local ]]; then
    localBuild=1
    output="$output/local"
    xcodebuild -project Luma.xcodeproj -scheme Luma -configuration Release \
        -destination 'platform=macOS,arch=arm64' -derivedDataPath "$PWD/.build/LocalRelease" \
        -xcconfig Tools/Isolated.xcconfig CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM='' LUMA_BUNDLE_PREFIX=org.luma.local build
    app="$PWD/.build/LocalRelease/Build/Products/Release/Luma.app"
elif (( $# )); then
    app="$1"
else
    xcodebuild -project Luma.xcodeproj -scheme Luma -configuration Release \
        -destination 'platform=macOS,arch=arm64' -derivedDataPath "$PWD/.build/ReleaseData" build
    app="$PWD/.build/ReleaseData/Build/Products/Release/Luma.app"
fi
test -x "$app/Contents/MacOS/Luma"
codesign --verify --strict --deep "$app"
mkdir -p .build "$output"
work=$(mktemp -d "$PWD/.build/luma-package.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir "$work/image"
ditto "$app" "$work/image/Luma.app"
ln -s /Applications "$work/image/Applications"
# Finder layout contains only window settings and positions for the three items.
cp scripts/InstallerLayout.dsstore "$work/image/.DS_Store"
xcrun swiftc -O -swift-version 6 -target arm64-apple-macos26.0 -D LUMA_STANDALONE \
    Luma/Core/LockScreen/*.swift Tools/Recover.swift -o "$work/luma-recover"
xcrun swiftc -O -swift-version 6 -target arm64-apple-macos26.0 -D LUMA_STANDALONE \
    Luma/Core/LockScreen/*.swift Tools/Player.swift -o "$work/luma-player"
"$work/luma-player" --help
"$work/luma-recover" --help
host="$work/image/Luma.app"
embedded="$host/Contents/Helpers/Luma Player.app"
companion="$work/image/Luma Player.app"
authority=$(codesign -dv --verbose=2 "$app" 2>&1 | awk -F'Authority=' '/^Authority=/ && !seen++ {print $2}')
if (( localBuild )); then
    # Only the local packaging path owns the staged host signature. Leave
    # pre-signed inputs intact. Keep the rescue tool runnable without the UI.
    guides="$host/Contents/Resources/Guides"
    mkdir -p "$guides"
    cp docs/instructions.md docs/RECOVERY.md docs/PLAYER.md LICENSE "$guides/"
    codesign --force --options runtime --sign - --identifier org.luma.local.Recover "$work/luma-recover"
    cp "$work/luma-recover" "$host/Contents/Helpers/luma-recover"
    # Xcode can grant debugger access even for an ad hoc Release build.
    # Preserve the sandbox and file grants. Only edit the staged signatures.
    codesign -d --entitlements - --xml "$host" > "$work/host.plist"
    codesign -d --entitlements - --xml "$embedded" > "$work/player.plist"
    for entitlementFile in "$work/host.plist" "$work/player.plist"; do
        if [[ -s "$entitlementFile" ]]; then
            plutil -lint -s "$entitlementFile"
            if /usr/libexec/PlistBuddy -c 'Print :com.apple.security.get-task-allow' "$entitlementFile" >/dev/null 2>&1; then
                /usr/libexec/PlistBuddy -c 'Delete :com.apple.security.get-task-allow' "$entitlementFile"
            fi
        fi
    done
    if [[ -s "$work/player.plist" ]]; then
        codesign --force --options runtime --sign - --entitlements "$work/player.plist" "$embedded"
    fi
fi
if [[ -d "$embedded" ]]; then
    # Keep the standalone copy for older installs. Never build a second
    # binary with a different hash from the one shipped inside the host.
    ditto "$embedded" "$companion"
elif [[ -n "$authority" && "$#" == 1 && "$localBuild" == 0 ]]; then
    # Compatibility for a signed pre-embedding app supplied on the command line.
    mkdir -p "$companion/Contents/MacOS"
    cp Tools/PlayerInfo.plist "$companion/Contents/Info.plist"
    xcrun swiftc -O -swift-version 6 -target arm64-apple-macos26.0 -D LUMA_STANDALONE -D PLAYER_APP \
        Luma/Core/LockScreen/*.swift Tools/Player.swift Tools/PlayerApp.swift -o "$companion/Contents/MacOS/LumaPlayer"
    codesign --force --options runtime --timestamp=none --sign "$authority" "$companion"
else
    echo "Missing built-in Luma Player. Rebuild the Luma scheme or use --local." >&2
    exit 1
fi
if (( localBuild )); then
    # Pin this exact companion in the signed local host. Never relax the
    # same-team requirement in a developer or distribution build.
    hash=$(codesign -dv --verbose=4 "$companion" 2>&1 | awk -F= '/^CDHash=/{print $2}')
    [[ ${#hash} == 40 && "$hash" != *[^[:xdigit:]]* ]]
    codesign --verify --strict -R="identifier \"org.luma.mac.PlayerReview\" and cdhash H\"$hash\"" "$companion"
    plutil -insert LumaLocalPlayerCDHash -string "$hash" "$host/Contents/Info.plist"
    codesign --force --options runtime --sign - --entitlements "$work/host.plist" "$host"
elif [[ -z "$authority" ]]; then
    echo "This app has no signing team. Run ./scripts/package.sh --local to build a matched pair." >&2
    exit 1
fi
codesign --verify --strict --deep "$companion"
codesign --verify --strict --deep "$host"
if [[ -d "$embedded" ]]; then
    codesign --verify --strict --deep "$embedded"
    cmp "$embedded/Contents/MacOS/LumaPlayer" "$companion/Contents/MacOS/LumaPlayer"
    for bundle in "$host" "$embedded"; do
        [[ "$(plutil -extract CFBundleIconName raw "$bundle/Contents/Info.plist")" == AppIcon ]]
        test -s "$bundle/Contents/Resources/AppIcon.icns"
    done
    cmp "$host/Contents/Resources/AppIcon.icns" "$embedded/Contents/Resources/AppIcon.icns"
fi
codesign -d --entitlements - --xml "$host" > "$work/verified.plist"
for key in com.apple.security.app-sandbox com.apple.security.files.user-selected.read-write; do
    [[ "$(/usr/libexec/PlistBuddy -c "Print :$key" "$work/verified.plist")" == true ]]
done
if (( localBuild )); then
    codesign --verify --strict "$host/Contents/Helpers/luma-recover"
    test -s "$host/Contents/Resources/Guides/instructions.md"
    for bundle in "$host" "$companion"; do
        codesign -d --entitlements - --xml "$bundle" > "$work/entitlements.plist"
        if [[ -s "$work/entitlements.plist" ]]; then
            plutil -lint -s "$work/entitlements.plist"
            if [[ "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.get-task-allow' "$work/entitlements.plist" 2>/dev/null || true)" == true ]]; then
                echo "Refusing to package an app with debugger access enabled." >&2
                exit 1
            fi
        fi
    done
fi
for sample in Solstice Glacier "Violet Tide"; do
    test -s "$host/Contents/Resources/$sample.mov"
done
items=("$work/image"/*(N))
[[ ${#items} == 3 && -d "$host" && -d "$companion" && "$(readlink "$work/image/Applications")" == /Applications ]]
hdiutil create -quiet -volname Luma -srcfolder "$work/image" -format UDZO "$work/Luma.dmg"
hdiutil verify "$work/Luma.dmg"
ditto "$work/image/Luma.app" "$work/Luma.app"
archive=$(mktemp -d "$PWD/.build/previous-package.XXXXXXXX")
for item in Luma.app "Luma Player.app" Luma.dmg luma-recover luma-player; do
    if [[ -e "$output/$item" ]]; then mv "$output/$item" "$archive/"; fi
done
mv "$work/Luma.app" "$output/Luma.app"
ditto "$companion" "$output/Luma Player.app"
mv "$work/Luma.dmg" "$output/Luma.dmg"
cp "$work/luma-recover" "$work/luma-player" "$output/"
shasum -a 256 "$output/Luma.dmg"
