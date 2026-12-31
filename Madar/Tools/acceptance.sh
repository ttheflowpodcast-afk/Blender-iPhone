#!/bin/bash
# Linux event-loop test. Use a fresh output directory and a dedicated Blender installation.
set -euo pipefail
cd "$(dirname "$0")/../.."
: "$BLENDER" "$TMPDIR"
export TEST_HOME=$(mktemp -d "$TMPDIR/mcp.XXXXXXXX")
export RESULT="$TEST_HOME/results"
mkdir "$RESULT"
echo "$RESULT"
sha256sum Madar/Resources/Kora.blend > "$TEST_HOME/original.sha"
mkdir -p build/madar-test
c++ -std=c++17 -c native/Queue.cc -o build/madar-test/Queue.o
for spec in Protocol Graph; do
  part="$spec"
  if [[ "$spec" == Graph ]]; then part=Workflow; fi
  swiftc -D MADAR_LINUX_CHECK -import-objc-header Madar/Tests/ModelHost.h Madar/App/{Scene,RuntimeModels,ModelFiles}.swift -lcrypto -lz "Madar/App/$part.swift" \
    "Madar/Tests/$spec"Test.swift build/madar-test/Queue.o -lstdc++ \
    -module-cache-path "$TMPDIR/madar-swift" -o "$TEST_HOME/$spec"
  "$TEST_HOME/$spec"
done
bash Madar/Tests/MCP/host.sh >"$TEST_HOME/host.log" 2>&1 &
pid=$!
trap 'touch "$TEST_HOME/stop"' EXIT
for n in {1..80}; do [[ -f "$TEST_HOME/ready" ]] && break; kill -0 "$pid"; sleep 1; done
test -f "$TEST_HOME/ready"
python3 Madar/Tests/MCP/client.py
timeout 90 python3 Madar/Tests/MCP/codex_local.py
cp "$TEST_HOME"/*.png "$RESULT/"
cp "$(find "$TEST_HOME/Documents" -name Approved.blend -print -quit)" "$RESULT/"
python3 Madar/Tests/MCP/casablanca.py "$RESULT"
python3 Madar/Tests/MCP/loss.py
touch "$TEST_HOME/stop"
wait "$pid"
trap - EXIT
cold() { "$BLENDER" -b --factory-startup --disable-autoexec --python-exit-code 1 "$RESULT/$1.blend" -P "Madar/Tests/MCP/$2.py"; }
cold Approved reopen
cold Casablanca timing
if [[ $# -ge 1 ]]; then
  cp "$1" "$RESULT/Tile.png"
  export TEST_HOME=$(mktemp -d "$TMPDIR/wall.XXXXXXXX")
  FIXTURE=wall bash Madar/Tests/MCP/host.sh >"$RESULT/wall.log" 2>&1
  grep WALL_SHARED_SLOT_UNDO_REDO_PASS "$RESULT/wall.log"
  cold Zellige packed
fi
sha256sum -c "$(dirname "$RESULT")/original.sha"
