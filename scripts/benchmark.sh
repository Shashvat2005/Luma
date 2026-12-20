#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
mkdir -p .build
xcrun swiftc -swift-version 6 -default-isolation MainActor -O -parse-as-library \
    Tools/PlaybackProbe.swift Luma/Core/Desktop/DesktopWallpaperEngine.swift \
    Luma/Core/LockScreen/AerialStore.swift Luma/Core/Video/VideoProcessingService.swift \
    -o .build/playback-probe
.build/playback-probe "${1:-Luma/Samples/Solstice.mov}" "${2:-20}"
