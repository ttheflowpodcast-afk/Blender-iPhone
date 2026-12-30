#!/bin/bash
# Materialize only pinned source and library versions in a private build tree.
set -euo pipefail
cd "$(dirname "$0")/../.."
get_pin() { python3 -c 'import json,sys;print(json.load(open("Madar/Engine.lock.json"))[sys.argv[1]])' "$1"; }
mkdir -p vendor
src="$PWD/vendor/madar-source52"
if [ ! -d "$src" ]; then
  work=$(mktemp -d "$PWD/vendor/incoming.XXXXXXXX")
  archive="$work/source.tar.xz"
  curl --retry 4 -fsSL -o "$archive" "$(get_pin archive)"
  echo "$(get_pin sha256)  $archive" | shasum -a 256 -c -
  mkdir "$work/src"
  tar -xJf "$archive" -C "$work/src" --strip-components=1
  test "$(cat "$work/src/SOURCE_COMMIT.txt")" = "$(get_pin source)"
  test "$(wc -c < "$work/src/release/datafiles/startup.blend")" -gt 1024
  mv "$work/src" "$src"
  rm "$archive"
  rmdir "$work"
fi
test "$(cat "$src/SOURCE_COMMIT.txt")" = "$(get_pin source)"
for platform in ios_arm64 macos_arm64; do
  sha=$(get_pin "$platform")
  url="https://projects.blender.org/blender/lib-$platform.git"
  grep -Fx "$platform $url $sha" "$src/LIBRARIES.txt"
  dest="$src/lib/$platform"
  if [ ! -d "$dest/.git" ]; then
    git init -q "$dest"
    git -C "$dest" remote add origin "$url"
  fi
  test "$(git -C "$dest" remote get-url origin)" = "$url"
  if [ ! -f "$dest/.git/madar-ready" ]; then
    git -C "$dest" fetch --depth=1 --no-tags origin "$sha"
    GIT_LFS_SKIP_SMUDGE=1 git -C "$dest" checkout -q --detach "$sha"
    git -C "$dest" lfs install --local --skip-smudge
    exclude="openimagedenoise/**,oidn/**,**/*OpenImageDenoise*,**/*.onnx,**/*.mlmodel,**/*.safetensors,**/*.tflite"
    git -C "$dest" config --local lfs.fetchexclude "$exclude"
    git -C "$dest" lfs pull --exclude="$exclude"
    git -C "$dest" lfs fsck --objects HEAD
    if [[ "${RUNNER_ENVIRONMENT:-}" == github-hosted ]];then
      rm -rf "$dest/.git/lfs/objects"
    fi
    touch "$dest/.git/madar-ready"
  fi
  test "$(git -C "$dest" rev-parse HEAD)" = "$sha"
  git -C "$dest" diff --quiet HEAD --
  du -sh "$dest"
done
test -f "$src/lib/ios_arm64/python/include/python3.11/Python.h"
test -x "$src/lib/macos_arm64/python/bin/python3.13"
test -f "$src/lib/ios_arm64/python/lib/libpython3.11.a"
