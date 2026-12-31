#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
: "$TMPDIR"
dir=$(mktemp -d "$TMPDIR/qwen.XXXXXXXX")
lib="$1"
head="$2"
echo "9465e63a22add5354d9bb4b99e90117043c7124007664907259bd16d043bb031  $3" | sha256sum -c -
c++ -std=c++17 -DMADAR_TEST_CPU -I"$head" -c native/Qwen.cc -o "$dir/q.o"
c++ -std=c++17 -c native/Queue.cc -o "$dir/queue.o"
swiftc -import-objc-header native/Studio.h Madar/App/{Scene,Protocol}.swift Madar/Tests/QwenHost.swift "$dir/"*.o \
 -lstdc++ -L "$lib" -lggml -lggml-base -lllama -module-cache-path "$TMPDIR/madar-swift" -o "$dir/test"
MADAR_CPU_LIB="$lib" LD_LIBRARY_PATH="$lib" "$dir/test" "$3"
