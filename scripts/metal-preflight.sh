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
    rm -f "$platform.air" "$platform.metallib" || return 1
    xcrun --sdk "$platform" metal -c probe.metal -o "$platform.air" || return 1
    xcrun --sdk "$platform" metallib "$platform.air" -o "$platform.metallib" || return 1
    test -s "$platform.metallib" || return 1
  done
}
# A downloaded component may not be visible to xcrun immediately on a fresh
# runner. Refresh the tool lookup and allow a bounded registration window.
metal_ready() {
  local attempt
  for attempt in 1 2 3 4; do
    xcrun --kill-cache || return 1
    if metal_probe; then
      return 0
    fi
    echo "Metal toolchain not ready (probe $attempt/4)"
    if [[ "$attempt" != 4 ]]; then sleep 5; fi
  done
  return 1
}
if ! metal_probe; then
  xcodebuild -downloadComponent metalToolchain
  if ! metal_ready; then
    # Apple's documented separate download/import flow, only on failure.
    mkdir -p "$work/component"
    xcodebuild -downloadComponent metalToolchain -exportPath "$work/component"
    test -s "$work/component/metalToolchain.dmg"
    xcodebuild -importComponent metalToolchain "$work/component/metalToolchain.dmg"
    metal_ready || { echo "Metal Toolchain still unavailable after import" >&2; exit 1; }
  fi
fi
echo 'Metal compilation and linking passed for macOS and iPhoneOS SDKs'
