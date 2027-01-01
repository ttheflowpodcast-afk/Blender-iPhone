#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
export MADAR_KIT=1 MADAR_MORE=1
mkdir -p build
export MADAR_PACKAGE=$(mktemp -d "$PWD/build/test.XXXXXXXX")/Madar.app
dir="$MADAR_PACKAGE/Frameworks/MadarKit.framework"
mkdir -p "$dir"
python3 Madar/Kit/stage.py "$MADAR_PACKAGE/Assets/5.2/scripts/startup/madar"
c++ -std=c++17 -fPIC -shared Madar/Kit/Exchange.cc Madar/Tests/HostMount.cc -Wl,-soname,MadarKit -o "$dir/MadarKit"
swiftc -emit-library -module-name MadarWire -import-objc-header native/Studio.h Madar/App/Scene.swift Madar/App/ChatContract.swift Madar/Tests/Wire.swift -module-cache-path "${TMPDIR:-/tmp}/madar-swift" -Xlinker "$dir/MadarKit" -Xlinker -rpath -Xlinker "$dir" -o "$dir/Wire.so"
for size in 390x844 844x390;do
  SIZE=$size bash Madar/Tools/host.sh | tee "build/kit-$size.log"
  for evidence in CHAT_BLENDER_PASS SWIFT_ROUND_TRIP_PASS CAMERA_CONTROL_PASS CAMERA_GATE_PASS MATERIAL_UNDO_PASS CHECKPOINT_PASS RECOVERY_CONFLICT_PASS IMPORT_KORA_PASS EVENT_LOOP_PASS COLD_REOPEN_PASS; do
    grep -q "$evidence" "build/kit-$size.log"
  done
done
