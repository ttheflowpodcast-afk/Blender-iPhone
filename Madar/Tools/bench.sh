#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
: "${BLENDER:?Set BLENDER to a Blender 5.2 executable}"
export MADAR_BENCH="$(mktemp -d "${TMPDIR:-/tmp}/madar-stress.XXXXXXXX")/cases"
"$BLENDER" -b --factory-startup -t 3 --disable-autoexec --python-exit-code 1 -P Madar/Tests/bench.py
echo "$MADAR_BENCH/results.json"
