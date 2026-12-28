#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p vendor
key=${1:-stable}
case "$key" in
 stable) branch=v5.3.1 ;;
 experimental) branch=ios ;;
 *) exit 2 ;;
esac
sha=$(python3 -c "import json;print(json.load(open('blender.lock.json'))['$key']['sha'])")
dir="$PWD/vendor/$key"
if [[ ! -d "$dir/.git" ]]; then
  git clone --depth 1 --filter=blob:none --branch "$branch" --no-checkout https://projects.blender.org/blender/blender.git "$dir"
  git -C "$dir" fetch --depth 1 origin "$sha"
  git -C "$dir" checkout --detach "$sha"
fi
test "$(git -C "$dir" rev-parse HEAD)" = "$sha"
if [[ "$key" == experimental && "${SDK_LIBS:-0}" == 1 ]]; then
  git lfs version
  git -C "$dir" submodule update --init --checkout lib/macos_arm64 lib/ios_arm64
  for platform in macos_arm64 ios_arm64; do
    git -C "$dir/lib/$platform" lfs pull
    test -d "$dir/lib/$platform/python"
    git -C "$dir/lib/$platform" lfs fsck
  done
fi
