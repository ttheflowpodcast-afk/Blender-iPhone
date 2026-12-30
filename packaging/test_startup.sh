#!/bin/bash
# Run after packaging/test.sh, which stages the exact same startup scripts.
set -euo pipefail
root="$PWD/build/Probe.app"
mkdir -p "$root/Frameworks/Orbit.framework" "$root/scripts/startup"
cp -R build/teststudio/startup/phone_studio "$root/scripts/startup/"
cc -shared -fPIC -Wall -Werror packaging/test_entry.c -o "$root/Frameworks/Orbit.framework/Orbit"
# Keep this test's documents out of the user's actual project directory.
export HOME="$(mktemp -d)"
export BLENDER_USER_SCRIPTS="$root/scripts"
"$BLENDER" -t 3 --disable-autoexec --python-exit-code 1 --python-expr "import phone_studio as p; assert p.api and not p.panel_active"
