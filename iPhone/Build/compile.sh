#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=../build/Madar
mkdir -p "$out"
flags=(-target arm64-apple-ios26.0 -fobjc-arc -fblocks -Os -Wall -Werror -Wno-deprecated-declarations -fvisibility=hidden)
if [[ "$(uname)" == Darwin ]]; then
    sdk=$(xcrun --sdk iphoneos --show-sdk-path)
    xcrun clang++ -target arm64-apple-ios26.0 -isysroot "$sdk" -std=c++17 -Os -c Core/Edit.cc -o "$out/Edit.o"
    xcrun clang "${flags[@]}" -isysroot "$sdk" Sources/*.m "$out/Edit.o" -o "$out/Madar" -framework AVFoundation -framework UIKit -framework QuartzCore -framework Foundation -framework UniformTypeIdentifiers -framework CoreMedia -framework CoreGraphics
else
    clang++ -target arm64-apple-ios26.0 -std=c++17 -Os -fno-exceptions -fno-rtti -c Core/Edit.cc -o "$out/Edit.o"
    for unit in Shot Madar; do
        clang "${flags[@]}" -DMADAR_DECLARATIONS -c Sources/$unit.m -o "$out/$unit.o"
    done
    python3 Build/link.py
fi
file "$out/Madar"
