#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mode="${1:-device}"
case "$mode" in
  check|simulator-check|generate|tools|simulator|simulator-test|device) ;;
  *) echo "Usage: $0 check|simulator-check|generate|tools|simulator|simulator-test|device" >&2; exit 64;;
esac
if ! command -v xcodebuild >/dev/null; then echo "Xcode 26+ and Apple SDK required for $mode" >&2; exit 69; fi
xcodebuild -version
xcodebuild -showsdks
xcrun simctl list devices available
swift --version
cmake --version
sdk=iphoneos
target_device=ios
destination='generic/platform=iOS'
arch=arm64
suffix=''
if [[ "$mode" == simulator* ]]; then
  sdk=iphonesimulator
  target_device=ios-simulator
  suffix=-simulator
  arch=$(uname -m)
  destination='generic/platform=iOS Simulator'
fi
sdkpath=$(xcrun --sdk "$sdk" --show-sdk-path)
export MADAR_RUNTIME="$PWD/build/kit/runtime"
extras=(-I "$MADAR_RUNTIME/empty")
if [[ "$sdk" == iphoneos ]]; then
  bash Madar/Tools/runtime-build.sh build
  extras=(-I "$MADAR_RUNTIME" -D MADAR_QWEN)
fi
xcrun --sdk "$sdk" swiftc -typecheck "${extras[@]}" -swift-version 5 -target "$arch-apple-ios26.0$suffix" -sdk "$sdkpath" -import-objc-header native/Studio.h Madar/App/*.swift
if [[ "$mode" == check || "$mode" == simulator-check ]]; then exit 0; fi
src="$PWD/vendor/madar-$sdk/phone52"
build="$PWD/build/madar-$sdk-$arch"
libs="$src/lib/ios_arm64"
if [[ "$sdk" == iphonesimulator ]]; then
  : "${MADAR_SIM_LIBS:?Supply matching simulator-built libraries. Device libraries are not simulator libraries.}"
  libs=$(cd "$MADAR_SIM_LIBS" && pwd -P)
fi
test "$(uname -m)" = arm64
stamp=$(cat Madar/Tools/patch.py Madar/Engine.lock.json Madar/Resources/Madar.png | shasum -a 256)
if [[ ! -e "$src/.madar" ]]; then
  test ! -e "$src" || { echo "Keep existing source. Choose a clean worktree."; exit 1; }
  bash Madar/Tools/fetch.sh
  mkdir -p "$(dirname "$src")"
  # Stage a disposable tree, retaining immutable dependency checkouts separately.
  mkdir -p "$src/lib"
  rsync -a --exclude=/lib/ vendor/madar-source52/ "$src/"
  ln -s "$PWD/vendor/madar-source52/lib/macos_arm64" "$src/lib/macos_arm64"
  if [[ "$sdk" == iphoneos ]]; then ln -s "$PWD/vendor/madar-source52/lib/ios_arm64" "$src/lib/ios_arm64"; else ln -s "$libs" "$src/lib/ios-simulator_arm64"; fi
  python3 Madar/Tools/patch.py "$src"
  printf '%s\n' "$stamp" > "$src/.madar"
fi
test "$(cat "$src/.madar")" = "$stamp" || { echo "Move $src to a backup and regenerate after the patch change."; exit 1; }
if [[ "$sdk" == iphonesimulator ]];then test "$(readlink "$src/lib/ios-simulator_arm64")" = "$libs";fi
# Check the actual Apple platform of Python, not just the arm64 architecture.
platform=2
if [[ "$sdk" == iphonesimulator ]]; then platform=7; fi
python3 Madar/Tools/apple_platform.py "$libs" "$platform"
rsync -a --delete --exclude=__pycache__ Madar/Engine/ "$src/scripts/startup/madar/"
rsync -a --delete Madar/App/ "$src/madar-native/App/"
rsync -a --delete Madar/Resources/ "$src/madar-native/Resources/"
cp Madar/Tests/MadarUITests.swift native/{Module.cc,Studio.h,Queue.cc} Madar/Tools/Madar.cmake "$src/madar-native/"
mkdir -p "$build"
cmake -S "$src" -B "$build" -G Xcode -DAPPLE_TARGET_DEVICE="$target_device" -DWITH_APPLE_CROSSPLATFORM=ON \
 -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT="$sdk" -DCMAKE_OSX_ARCHITECTURES="$arch" -DCMAKE_OSX_DEPLOYMENT_TARGET=26.0 \
 -DCMAKE_FIND_ROOT_PATH="$(dirname "$sdkpath");$(dirname "$(dirname "$sdkpath")");$libs" \
 -DCMAKE_BUILD_TYPE=Release -DWITH_PYTHON=ON -DWITH_PYTHON_SECURITY=ON -DWITH_OPENIMAGEDENOISE=OFF -DWITH_CYCLES_DEVICE_OPTIX=OFF \
 -DCMAKE_XCODE_GENERATE_SCHEME=ON -DBLENDER_BUNDLE_IDENTIFIER=org.madar.editor \
 -DWITH_METAL_BACKEND=ON -DWITH_CYCLES=ON -DWITH_CYCLES_DEVICE_METAL=OFF \
 -DCMAKE_SUPPRESS_REGENERATION=ON -DCMAKE_XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED=NO 2>&1 | tee "$build/configure.log"
if grep -q 'Manually-specified variables were not used' "$build/configure.log"; then exit 1; fi
project="$build/Blender.xcodeproj"
if [[ "$sdk" == iphonesimulator ]];then
  python3 Madar/Tools/scheme.py "$project" --ui
else
  python3 Madar/Tools/scheme.py "$project"
fi
xcodebuild -project "$project" -scheme Madar -showdestinations
if [[ "$mode" == generate ]];then exit 0;fi
xcodebuild -project "$project" -target blender_cross_tools_compile -configuration Release -sdk "$sdk" CODE_SIGNING_ALLOWED=NO build
for tool in makesdna makesrna shader_tool; do
  xcrun vtool -show-build "$src/../build_ios/build_darwin_tools/Release/bin/$tool" | grep MACOS
done
if [[ "$mode" == tools ]];then exit 0;fi
xcodebuild -project "$project" -scheme Madar -sdk "$sdk" -destination "$destination" -configuration Release \
  -derivedDataPath "$build/Derived" CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY='' COMPILER_INDEX_STORE_ENABLE=NO build
app=$(find "$build" -name Blender.app -type d -exec test -f '{}/Blender' \; -print -quit)
test -n "$app"
test -f "$app/Assets/5.2/scripts/startup/madar/runtime.py"
test -s "$app/Kora.blend"
xcrun vtool -show-build "$app/Blender"
if xcrun otool -L "$app/Blender" | grep -iE 'OpenImageDenoise'; then exit 1;fi
if find "$app" -iname '*openimagedenoise*.dylib' | grep -q .;then exit 1;fi
if [[ "$sdk" == iphonesimulator ]];then
  if [[ "$mode" == simulator-test ]]; then
    : "${MADAR_SIM_ID:?Set the UDID of a booted, disposable iPhone 16e simulator}"
    for style in light dark; do
      xcrun simctl ui "$MADAR_SIM_ID" appearance "$style"
      xcodebuild -project "$project" -scheme Madar -sdk "$sdk" -configuration Release \
        -destination "platform=iOS Simulator,id=$MADAR_SIM_ID" -derivedDataPath "$build/Derived" \
        -resultBundlePath "$build/$style-$(date +%Y%m%d-%H%M%S).xcresult" \
        -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY='' test
    done
    exit 0
  fi
  xcrun simctl install booted "$app"
  xcrun simctl launch booted org.madar.editor
  exit 0
fi
mkdir -p dist
stage=$(mktemp -d "$build/unsigned.XXXXXXXX")
mkdir "$stage/Payload"
ditto "$app" "$stage/Payload/Madar.app"
(cd "$stage" && zip -qry Madar.ipa Payload)
python3 Madar/Tools/audit.py "$stage/Madar.ipa"
out="$PWD/dist/Madar-$(date +%Y%m%d-%H%M%S)-unsigned.ipa"
test ! -e "$out"
mv "$stage/Madar.ipa" "$out"
shasum -a 256 "$out"
