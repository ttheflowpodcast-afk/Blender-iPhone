#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
c++ -std=c++17 -fPIC -shared -DPy_LIMITED_API=0x030B0000 -I"$(python3 -c "import sysconfig;print(sysconfig.get_path('include'))")" native/Module.cc -o build/_phone_studio.so
HOME=$(mktemp -d "${STUDIO_TEST_ROOT:-$PWD/build}/bridge.XXXXXXXX") "${BLENDER:-blender}" -b --factory-startup --disable-autoexec --python-exit-code 1 --python tests/bridge.py
