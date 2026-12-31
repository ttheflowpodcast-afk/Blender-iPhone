#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d "$TMPDIR/runtime.XXXXXXXX")
c++ -std=c++17 -c native/Queue.cc -o "$work/Queue.o"
swiftc -D MADAR_LINUX_CHECK -import-objc-header Madar/Tests/ModelHost.h \
 Madar/App/{Scene,ModelFiles,RuntimeModels}.swift Madar/Tests/RuntimeHost.swift "$work/Queue.o" \
 -lstdc++ -lcrypto -lz -module-cache-path "$TMPDIR/madar-swift" -o "$work/test"
"$work/test" "$@"
