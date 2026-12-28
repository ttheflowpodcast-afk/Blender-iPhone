#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
bash scripts/test-bridge.sh
HOME=$(mktemp -d "${STUDIO_TEST_ROOT:-$PWD/build}/view.XXXXXXXX") "${BLENDER:-blender}" -t 3 --factory-startup --disable-autoexec --python-exit-code 1 --python tests/phone_view.py
