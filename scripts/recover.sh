#!/bin/zsh
set -eu
cd "${0:A:h:h}"
work=$(mktemp -d)
trap 'rm -f "$work/luma-recover"; rmdir "$work"' EXIT
xcrun swiftc -swift-version 6 -D LUMA_STANDALONE Luma/Core/LockScreen/*.swift Tools/Recover.swift -o "$work/luma-recover"
"$work/luma-recover" "$@"
