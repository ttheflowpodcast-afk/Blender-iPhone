#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p build/madar-test
python3 -m compileall -q Madar
swiftc -frontend -parse Madar/App/*.swift Madar/Tests/MadarUITests.swift
bash Madar/Tools/units.sh
swiftc -typecheck -import-objc-header native/Studio.h Madar/App/Scene.swift -module-cache-path "${TMPDIR:-/tmp}/madar-swift"
printf 'int test(void){return 1;}' | clang -target arm64-apple-ios26.0 -x c -c - -o build/madar-test/probe.o
python3 Madar/Tests/Storage.py -v
python3 -m unittest discover -s Madar/Tests -p 'test_*.py' -v
export MADAR_MORE=1
for size in 390x844 844x390; do
  SIZE=$size bash Madar/Tools/host.sh | tee "build/madar-$size.log"
  for k in MATERIAL_UNDO_PASS CAMERA_GATE_PASS CHECKPOINT_PASS SWIFT_CPP_BLENDER_PASS SWIFT_ROUND_TRIP_PASS EDIT_MOTION_RENDER_PASS RECOVERY_CONFLICT_PASS IMPORT_KORA_PASS EVENT_LOOP_PASS COLD_REOPEN_PASS; do
    grep -q "$k" "build/madar-$size.log"
  done
done
"$BLENDER" -b --factory-startup --disable-autoexec --python-exit-code 1 -P Madar/Tests/motion.py
frames="$(cat build/madar-last)/Documents/Madar/Exports/1234"
ffmpeg -loglevel error -framerate 24 -start_number 1 -i "$frames/%07d.png" -pix_fmt yuv420p -c:v libx264 -movflags +faststart "$frames/check.mp4"
ffprobe -v error -select_streams v -show_entries stream=width,height,nb_frames,r_frame_rate,duration -of json "$frames/check.mp4" | python3 -c '
import json,sys
v=json.load(sys.stdin)["streams"][0]
assert v["nb_frames"]=="3" and v["r_frame_rate"]=="24/1" and float(v["duration"])==.125 and v["width"]==320 and v["height"]==180
print("HOST_MEDIA_PASS",v)'
