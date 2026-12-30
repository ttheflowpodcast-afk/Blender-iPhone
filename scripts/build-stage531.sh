#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$RUNNER_TEMP/cmake-deps/bin:$PATH" CMAKE_POLICY_VERSION_MINIMUM=3.5
case "$(uname -m)" in
    x86_64) host=x64 ;;
    arm64) host=arm64 ;;
    *) exit 69 ;;
esac
case "$1" in
    host-deps) export STUDIO_VERIFIED_LLVM="$PWD/vendor/build_darwin/deps_$host/Release/llvm" ;;
    ios-deps) export STUDIO_VERIFIED_LLVM="$PWD/vendor/build_ios/deps_arm64/Release/llvm" ;;
    host-llvm|ios-llvm) unset STUDIO_VERIFIED_LLVM ;;
    *) exit 2 ;;
esac
if [[ "$1" == host-deps || "$1" == ios-deps ]]; then
    python3 scripts/phone-deps.py vendor/phone531
fi
df -h .
bash scripts/source531.sh "$1" 2>&1 | tee "$RUNNER_TEMP/$1.log"
