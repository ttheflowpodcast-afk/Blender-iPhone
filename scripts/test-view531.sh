#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ${1:-} != --view-only ]]; then
    bash scripts/test-bridge.sh
fi
test -f build/_phone_studio.so
HOME=$(mktemp -d "${STUDIO_TEST_ROOT:-$PWD/build}/view.XXXXXXXX")
export HOME
# Give Blender the same startup package name as on device. Only the Linux
# extension needs a symlink because the iPhone binary embeds it instead.
export BLENDER_SYSTEM_SCRIPTS="$HOME/system"
mkdir -p "$BLENDER_SYSTEM_SCRIPTS/startup"
ln -s "$PWD/studio" "$BLENDER_SYSTEM_SCRIPTS/startup/phone_studio"
ln -s "$PWD/build/_phone_studio.so" "$BLENDER_SYSTEM_SCRIPTS/startup/"
"${BLENDER:-blender}" -t 3 --factory-startup --disable-autoexec --python-exit-code 1 --python tests/phone_view.py
