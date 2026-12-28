#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
export OUTPUT="$(mktemp -d "$PWD/build/test.XXXXXXXX")"
echo "$OUTPUT"
"${BLENDER:-blender}" --background --factory-startup --disable-autoexec -t 4 --python-exit-code 1 --python tests/engine.py | tee "$OUTPUT/log"
grep -q ENGINE_PASS "$OUTPUT/log"
