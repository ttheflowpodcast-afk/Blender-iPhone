#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v xcodebuild >/dev/null; then echo "xcodebuild unavailable. Requires macOS arm64 and Xcode 26+." >&2; exit 69; fi
test "$(uname -m)" = arm64
xcodebuild -version
if [[ -n "${DEVELOPER_DIR:-}" ]] && [[ "$(xcode-select -p)" != "$DEVELOPER_DIR" ]]; then
  echo "Ensure Xcode 26 is the active developer directory for host tools."
fi
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
build="$PWD/build/iphone52"
mkdir -p "$build"
swiftlib="$build/libPhoneStudio.a"
xcrun --sdk iphoneos swiftc -parse-as-library -swift-version 5 -target arm64-apple-ios26.0 \
 -sdk "$sdk" -import-objc-header native/Studio.h -emit-library -static -module-name PhoneStudio ios/*.swift -o "$swiftlib"
if [[ "${1:-}" == swift-only ]]; then exit 0; fi
bash scripts/device-source.sh
src="$PWD/vendor/phone52"
stamp=$(cat scripts/prepare.py ios/device-source.json studio/*.py native/* | shasum -a 256)
if [[ ! -e "$src/.studio-stamp" ]]; then
  python3 scripts/prepare.py "$src"
  echo "$stamp" > "$src/.studio-stamp"
fi
test "$(cat "$src/.studio-stamp")" = "$stamp" || { echo "Preserve your previous vendor/phone52 and start with a clean checkout."; exit 1; }
sdkdir="$(dirname "$sdk")"
cmake -S "$src" -B "$build" -G Xcode -DAPPLE_TARGET_DEVICE=ios -DWITH_APPLE_CROSSPLATFORM=ON \
 -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=iphoneos -DCMAKE_OSX_ARCHITECTURES=arm64 \
 -DCMAKE_FIND_ROOT_PATH="$sdkdir;$(dirname "$sdkdir");$src/lib/ios_arm64" \
 -DCMAKE_BUILD_TYPE=Release -DSTUDIO_SWIFT_LIB="$swiftlib" -DWITH_PYTHON=ON -DWITH_PYTHON_SECURITY=ON \
 -DCMAKE_XCODE_GENERATE_SCHEME=ON -DBLENDER_BUNDLE_IDENTIFIER=org.localstudio.iphone \
 -DWITH_METAL_BACKEND=ON -DWITH_CYCLES=ON -DWITH_CYCLES_DEVICE_METAL=OFF \
 -DCMAKE_XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED=NO
project="$build/Blender.xcodeproj"
xcodebuild -list -project "$project"
xcodebuild -project "$project" -target blender_cross_tools_compile -configuration Release -sdk iphoneos CODE_SIGNING_ALLOWED=NO build
for tool in makesdna makesrna shader_tool; do
  exe="$PWD/vendor/build_ios/build_darwin_tools/Release/bin/$tool"
  file "$exe"
  xcrun vtool -show-build "$exe" | grep MACOS
done
xcodebuild -project "$project" -scheme blender -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' -jobs "$(sysctl -n hw.ncpu)" -xcconfig "$PWD/ios/Studio.xcconfig" \
  COMPILER_INDEX_STORE_ENABLE=NO CODE_SIGN_IDENTITY= ARCHS=arm64 build
app=$(find "$build" -type d -name Blender.app -path '*iphoneos*' -prune -print -quit)
if [[ -z "$app" ]]; then app=$(find "$build" -name Blender.app -type d -exec test -f '{}/Blender' \; -print -quit); fi
test -n "$app"
test -x "$app/Blender"
xcrun vtool -show-build "$app/Blender"
xcrun otool -L "$app/Blender"
mkdir -p dist
stage=$(mktemp -d "$build/ipa.XXXXXX")
mkdir "$stage/Payload"
ditto "$app" "$stage/Payload/Blender.app"
out="$PWD/dist/Blender-iPhone-unsigned.ipa"
test ! -e "$out" || { echo "Move the previous IPA out of dist first."; exit 1; }
(cd "$stage" && zip -qry app.ipa Payload)
python3 scripts/verify_ipa.py "$stage/app.ipa"
mv "$stage/app.ipa" "$out"
(cd dist && shasum -a 256 Blender-iPhone-unsigned.ipa > SHA256SUMS && shasum -a 256 -c SHA256SUMS)
