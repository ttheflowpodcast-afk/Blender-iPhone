#!/bin/bash
# Xcode ships an old Bison, and Blender explicitly checks for Homebrew Bison.
set -euo pipefail
formula=$1
case "$formula" in
  bison) tool=bison ;;
  libtool) tool=glibtoolize ;;
  pkgconf) tool=pkg-config ;;
  autoconf|automake|dos2unix|flex|ninja|yasm) tool=$formula ;;
  *) echo "Unknown build prerequisite: $formula" >&2; exit 2 ;;
esac
exec > >(tee -a "$RUNNER_TEMP/prerequisites.log") 2>&1
echo "Checking $tool"
if [[ $formula != bison && $formula != flex ]] && command -v "$tool"; then exit 0; fi
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1
prefix=$(brew --prefix "$formula")
if [[ ! -x "$prefix/bin/$tool" ]]; then
    brew install "$formula"
fi
test -x "$prefix/bin/$tool"
echo "$prefix/bin" >> "$GITHUB_PATH"
echo "Using $prefix/bin/$tool"
