#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
out="$PWD/build/kit"
mkdir -p "$out"/{MadarKit.framework,assets,App.xcassets/AppIcon.appiconset}
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
export SDKROOT="$sdk"
bash Madar/Tools/runtime-build.sh build
runtime="$out/runtime"
triple=arm64-apple-ios26.0
xcrun clang++ -target "$triple" -isysroot "$sdk" -std=c++17 -Os -c Madar/Kit/Exchange.cc -o "$out/Exchange.o"
xcrun clang -target "$triple" -isysroot "$sdk" -Os -c Madar/Kit/DisabledFilter.c -o "$out/DisabledFilter.o"
kit="$out/MadarKit.framework/MadarKit"
xcrun swiftc -parse-as-library -swift-version 5 -target "$triple" -sdk "$sdk" \
  -import-objc-header native/Studio.h -module-name MadarKit -whole-module-optimization -emit-library \
  -Xlinker -install_name -Xlinker @rpath/MadarKit.framework/MadarKit \
  -Xlinker -compatibility_version -Xlinker 2.0.0 -Xlinker -current_version -Xlinker 2.3.3 \
  -Xlinker -rpath -Xlinker /usr/lib/swift -lc++ -Osize -D MADAR_QWEN -I "$runtime" -L "$runtime" -lWhisperKit -lArgmaxCore \
  "$runtime/Qwen.o" -F "$runtime" -framework llama -framework Metal -framework Accelerate \
  -framework AuthenticationServices -framework Network -framework Security -framework CoreImage -framework CryptoKit \
  -Xlinker -rpath -Xlinker @executable_path/Frameworks \
  Madar/App/*.swift Madar/Kit/Mount.swift "$out/Exchange.o" "$out/DisabledFilter.o" -o "$kit"
xcrun vtool -show-build "$kit"
xcrun otool -L "$kit"
xcrun nm -gUj "$kit" > "$out/exports"
for sym in _MadarAttach _madar_install _madar_next _madar_finish _studio_send _studio_read _madar_stopped; do
  grep -Fx "$sym" "$out/exports"
done
cp Madar/Resources/Madar.png "$out/App.xcassets/AppIcon.appiconset/Madar.png"
echo '{"info":{"author":"xcode","version":1}}' > "$out/App.xcassets/Contents.json"
echo '{"images":[{"filename":"Madar.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}' > "$out/App.xcassets/AppIcon.appiconset/Contents.json"
xcrun actool --compile "$out/assets" --target-device iphone --platform iphoneos --minimum-deployment-target 26.0 --app-icon AppIcon --output-partial-info-plist "$out/icon.plist" "$out/App.xcassets"
xcrun xcstringstool compile Madar/Resources/Localizable.xcstrings --output-directory "$out/assets"
