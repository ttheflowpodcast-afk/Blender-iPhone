#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p build/madar-test
c++ -std=c++17 -c native/Queue.cc -o build/madar-test/Queue.o
swiftc -D MADAR_LINUX_CHECK -import-objc-header Madar/Tests/ModelHost.h \
  Madar/App/{Scene,ModelTransfer,ModelFiles}.swift Madar/Tests/ModelHost.swift \
  build/madar-test/Queue.o -lstdc++ -lcrypto -lz -module-cache-path "${TMPDIR:-/tmp}/madar-swift" \
  -o build/madar-test/models
build/madar-test/models "$@"
