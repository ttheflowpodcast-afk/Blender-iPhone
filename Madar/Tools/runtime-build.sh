#!/bin/bash
# Pinned build inputs only. The application never downloads executable code.
set -euo pipefail
cd "$(dirname "$0")/../.."
out="$PWD/build/kit/runtime"
mkdir -p "$out"
cp Madar/Kit/*-LICENSE.txt "$out/"
fetch_verified(){
  if ! test -f "$out/$1"; then
    curl --proto '=https' --proto-redir '=https' -fLsS --retry 2 -o "$out/$1.download" "$2"
    echo "$3  $out/$1.download" | shasum -a 256 -c -
    mv "$out/$1.download" "$out/$1"
  fi
  echo "$3  $out/$1" | shasum -a 256 -c -
}
fetch_verified llama.zip https://github.com/ggml-org/llama.cpp/releases/download/b13854/llama-b13854-xcframework.zip 7db30cf887ef6f16e2fb7dbd27518e7883ce186826b8d4398e9b56f6a64ae2f3
fetch_verified whisper.tgz https://codeload.github.com/argmaxinc/argmax-oss-swift/tar.gz/refs/tags/v1.2.0 40e75cfa44f6363e28dad2ff6fdc5e7b0fdb8b245b3ad4188cea79b84da054e1
tmp=$(mktemp -d "$out/src.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
unzip -q "$out/llama.zip" 'build-apple/llama.xcframework/ios-arm64/llama.framework/*' -d "$tmp"
fw="$tmp/build-apple/llama.xcframework/ios-arm64/llama.framework"
echo "e5350401f542a881ede8287559f0d6e97f85e8b255fc0c69a445d5aa7dba8301  $fw/llama" | shasum -a 256 -c -
mkdir -p "$out/llama.framework"
cp "$fw/llama" "$fw/Info.plist" "$out/llama.framework/"
tar -xzf "$out/whisper.tgz" -C "$tmp"
src="$tmp/argmax-oss-swift-1.2.0/Sources"
# Tokenizer must already exist in the verified, private installation. No fallback to the Hub.
python3 - "$src/WhisperKit/Utilities/ModelUtilities.swift" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1]);s=p.read_text()
start=s.index('        // Fallback to downloading from the Hub')
end=s.index('\n    }',start)
p.write_text(s[:start]+'        throw WhisperError.tokenizerUnavailable()'+s[end:])
PY
if [[ "$1" = pins ]]; then
  swiftc -frontend -parse $(find "$src/ArgmaxCore" "$src/WhisperKit" -name '*.swift')
  exit
fi
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
for name in ArgmaxCore WhisperKit; do
  find "$src/$name" -name '*.swift' | LC_ALL=C sort > "$out/$name.sources"
  xcrun swiftc -target arm64-apple-ios26.0 -sdk "$sdk" -swift-version 5 -parse-as-library -Osize \
    -whole-module-optimization -I "$out" -emit-module -emit-module-path "$out/$name.swiftmodule" \
    -package-name argmax_oss_swift -module-name "$name" -emit-library -static -o "$out/lib$name.a" @"$out/$name.sources"
done
xcrun clang++ -target arm64-apple-ios26.0 -isysroot "$sdk" -std=c++17 -Os -I"$fw/Headers" -c native/Qwen.cc -o "$out/Qwen.o"
