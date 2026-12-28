#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p build/orbit
out=build/orbit/Orbit
flags=(-target arm64-apple-ios26.0 -fobjc-arc -fblocks -Os -Wall -Werror -fvisibility=hidden)
if [[ $(uname) == Darwin ]]; then
  xcrun --sdk iphoneos clang "${flags[@]}" -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -dynamiclib -framework UIKit -framework QuartzCore -framework AVFoundation -framework CoreMedia -framework CoreGraphics -framework CoreVideo -Wno-deprecated-declarations -framework Foundation -framework ARKit -framework UniformTypeIdentifiers -install_name @rpath/Orbit.framework/Orbit packaging/Orbit/Orbit.m -o "$out"
else
  clang "${flags[@]}" -DORBIT_PORTABLE -c packaging/Orbit/Orbit.m -o "$out.o"
  python3 packaging/Orbit/link.py
fi
file "$out"
