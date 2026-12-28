#!/bin/bash
set -eu
dest="$PWD/build/teststudio/startup/phone_studio"
mkdir -p "$dest"
cp packaging/startup.py "$dest/__init__.py"
cp studio/{actions,motion}.py packaging/{viewport,panel,movie}.py "$dest/"
BLENDER_USER_SCRIPTS="$PWD/build/teststudio" "$BLENDER" -t 3 --disable-autoexec --python-exit-code 1 --python packaging/test_view.py
