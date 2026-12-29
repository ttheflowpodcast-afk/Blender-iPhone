#!/bin/bash
set -euo pipefail
# Xcode 26 distributes Metal as an optional component. Probe actual
# compiler and linker execution, not only xcrun's tool lookup.
work=$(mktemp -d "${TMPDIR:-/tmp}/studio-metal.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
cd "$work"
printf '%s\n' '#include <metal_stdlib>' 'using namespace metal;' 'kernel void studio_probe(device uint *p [[buffer(0)]], uint i [[thread_position_in_grid]]) { p[i] = i; }' > probe.metal
metal_probe() {
  local platform
  for platform in macosx iphoneos; do
    xcrun --sdk "$platform" metal -c probe.metal -o "$platform.air" || return 1
    xcrun --sdk "$platform" metallib "$platform.air" -o "$platform.metallib" || return 1
    test -s "$platform.metallib" || return 1
  done
}
if ! metal_probe; then
  xcodebuild -downloadComponent metalToolchain
  metal_probe
fi
echo 'Metal compilation and linking passed for macOS and iPhoneOS SDKs'
