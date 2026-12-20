#!/bin/zsh
# Local, unpublished disk image. Pass a built app or build the existing scheme.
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
        CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM='' 'PRODUCT_BUNDLE_IDENTIFIER=org.luma.local.$(PRODUCT_NAME:rfc1034identifier)' build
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
xcrun swiftc -O -swift-version 6 -target arm64-apple-macos26.0 -D LUMA_STANDALONE \
    Luma/Core/LockScreen/*.swift Tools/Recover.swift -o "$work/image/luma-recover"
xcrun swiftc -O -swift-version 6 -target arm64-apple-macos26.0 -D LUMA_STANDALONE \
    Luma/Core/LockScreen/*.swift Tools/Player.swift -o "$work/image/luma-player"
"$work/image/luma-player" --help
# Keep the foreground reviewer separate from the sandboxed host.
companion="$work/image/Luma Player.app"
mkdir -p "$companion/Contents/MacOS"
cp Tools/PlayerInfo.plist "$companion/Contents/Info.plist"
xcrun swiftc -O -swift-version 6 -target arm64-apple-macos26.0 -D LUMA_STANDALONE -D PLAYER_APP \
    Luma/Core/LockScreen/*.swift Tools/Player.swift Tools/PlayerApp.swift -o "$companion/Contents/MacOS/LumaPlayer"
authority=$(codesign -dv --verbose=2 "$app" 2>&1 | awk -F'Authority=' '/^Authority=/ && !seen++ {print $2}')
host="$work/image/Luma.app"
if (( localBuild )); then
    # Pin this exact companion in the signed local host. Never relax the
    # same-team requirement in a developer or distribution build.
    codesign --force --options runtime --sign - "$companion"
    hash=$(codesign -dv --verbose=4 "$companion" 2>&1 | awk -F= '/^CDHash=/{print $2}')
    [[ ${#hash} == 40 && "$hash" != *[^[:xdigit:]]* ]]
    codesign --verify --strict -R="identifier \"org.luma.mac.PlayerReview\" and cdhash H\"$hash\"" "$companion"
    codesign -d --entitlements - --xml "$host" > "$work/host.plist"
    plutil -insert LumaLocalPlayerCDHash -string "$hash" "$host/Contents/Info.plist"
    codesign --force --options runtime --sign - --entitlements "$work/host.plist" "$host"
elif [[ -n "$authority" ]]; then
    codesign --force --options runtime --timestamp=none --sign "$authority" "$companion"
else
    echo "This app has no signing team. Run ./scripts/package.sh --local to build a matched pair." >&2
    exit 1
fi
codesign --verify --strict --deep "$companion"
codesign --verify --strict --deep "$host"
codesign -d --entitlements - --xml "$host" > "$work/verified.plist"
for key in com.apple.security.app-sandbox com.apple.security.files.user-selected.read-write; do
    [[ "$(/usr/libexec/PlistBuddy -c "Print :$key" "$work/verified.plist")" == true ]]
done
for sample in Solstice Glacier "Violet Tide"; do
    test -s "$host/Contents/Resources/$sample.mov"
done
cp docs/INSTALL.md "$work/image/Start Here.md"
cp docs/RECOVERY.md docs/PLAYER.md LICENSE "$work/image/"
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
cp "$work/image/luma-recover" "$work/image/luma-player" "$output/"
shasum -a 256 "$output/Luma.dmg"
