#!/bin/bash
# Compile portable pieces of the patched engine on Linux without Apple frameworks.
set -euo pipefail
project=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$project/build"
cd "${1:-$project/vendor/stable}"
c++ -std=c++20 -pthread -UNDEBUG -DHAVE_MALLOC_STATS_H \
    -Iintern/ghost -Iintern/ghost/intern -Iintern/guardedalloc -Iintern/atomic \
    -Iintern/profile -Isource/blender/blenlib \
    intern/guardedalloc/intern/*.cc intern/ghost/intern/GHOST_EventManager.cc \
    "$project/tests/ghost_events.cc" -o "$project/build/ghost_events"
"$project/build/ghost_events"
