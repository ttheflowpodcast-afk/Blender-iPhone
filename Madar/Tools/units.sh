#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p build/madar-test
c++ -std=c++17 -c native/Queue.cc -o build/madar-test/Queue.o
case "$(uname -s)" in
  Linux) cpp=-lstdc++ ;;
  Darwin) cpp=-lc++ ;;
  *) exit 69 ;;
esac
swiftc -import-objc-header native/Studio.h Madar/App/Scene.swift Madar/Tests/Units.swift build/madar-test/Queue.o "$cpp" -module-cache-path "${TMPDIR:-/tmp}/madar-swift" -o build/madar-test/units
build/madar-test/units
swiftc -import-objc-header native/Studio.h Madar/App/{Scene,Protocol,ChatContract}.swift Madar/Tests/ChatTests.swift build/madar-test/Queue.o "$cpp" -module-cache-path "${TMPDIR:-/tmp}/madar-swift" -o build/madar-test/chat
build/madar-test/chat
