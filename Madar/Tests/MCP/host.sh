#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
: "${BLENDER:?}" "${TEST_HOME:?}"
export HOME="$TEST_HOME" XDG_RUNTIME_DIR="$TEST_HOME" LIBGL_ALWAYS_SOFTWARE=1
export MADAR_PACKAGE="$HOME/Madar.app"
dir="$MADAR_PACKAGE/Frameworks/MadarKit.framework"
mkdir -p "$dir" "$HOME/Documents/Madar/Projects/test"
cp Madar/Resources/Kora.blend "$HOME/Documents/Madar/Projects/test/"
export BLENDER_USER_SCRIPTS="$MADAR_PACKAGE/Assets/5.2/scripts"
python3 Madar/Kit/stage.py "$BLENDER_USER_SCRIPTS/startup/madar"
c++ -std=c++17 -fPIC -shared Madar/Kit/Exchange.cc Madar/Tests/HostMount.cc -Wl,-soname,MadarKit -o "$dir/MadarKit"
swiftc -emit-library -module-name MadarWire -import-objc-header native/Studio.h Madar/App/Scene.swift Madar/App/ChatContract.swift Madar/Tests/Wire.swift -module-cache-path "$TMPDIR/madar-swift" -Xlinker "$dir/MadarKit" -Xlinker -rpath -Xlinker "$dir" -o "$dir/Wire.so"
timeout 540 xvfb-run -a -s "-screen 0 390x844x24 -nolisten tcp" "$BLENDER" -t 2 --disable-autoexec --python-exit-code 1 -P "Madar/Tests/MCP/${FIXTURE:-worker}.py"
