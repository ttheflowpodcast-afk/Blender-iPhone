#!/bin/bash
set -eu
cd "$(dirname "$0")/../.."
scripts="$PWD/build/madar-test/startup"
mkdir -p "$scripts"
c++ -std=c++17 -fPIC -shared -DPy_LIMITED_API=0x030B0000 -I"$(python3 -c "import sysconfig;print(sysconfig.get_path('include'))")" native/Module.cc -Wl,-soname,_phone_studio.so -o "$scripts/_phone_studio.so"
swiftc -emit-library -module-name MadarWire -import-objc-header native/Studio.h Madar/App/Scene.swift Madar/App/ChatContract.swift Madar/Tests/Wire.swift -module-cache-path "${TMPDIR:-/tmp}/madar-swift" -Xlinker "$scripts/_phone_studio.so" -Xlinker -rpath -Xlinker "$scripts" -o "$scripts/Wire.so"
