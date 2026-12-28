#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p ../build/Madar
c++ -std=c++17 -Wall -Wextra -Werror Tests/layout.cc Core/Edit.cc -o ../build/Madar/layout
../build/Madar/layout
bash Build/compile.sh
python3 Build/package.py
unzip -tq ../dist/Madar-1.0.1-preview.ipa
(cd ../dist && shasum -a 256 -c Madar-1.0.1-preview.sha256)
