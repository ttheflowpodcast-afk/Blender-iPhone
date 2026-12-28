#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
for f in scripts/*.sh; do bash -n "$f"; done
python3 -m compileall -q studio assistant scripts tests
python3 -m unittest discover -s tests -v
cmake -S . -B build/native
cmake --build build/native --parallel 2
ctest --test-dir build/native --output-on-failure
if command -v swiftc >/dev/null; then swiftc -frontend -parse -swift-version 6 ios/*.swift; fi
