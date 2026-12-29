#!/bin/bash
# Preserve Blender 5.3.1's exact dependency even if gmplib.org is unreachable.
set -euo pipefail
dest=$1
mkdir -p "$dest"
name=gmp-6.3.0.tar.xz
sha=a3c2b80201b89e68616f4ad30bc66aee4927c3ce50e33929ca819d5c43538898
check_gmp() {
    local actual
    actual=$(shasum -a 256 "$1") || return 1
    [[ ${actual%% *} == "$sha" ]]
}
if [[ -e "$dest/$name" ]]; then
    check_gmp "$dest/$name" || { echo "Cached GMP checksum mismatch" >&2; exit 1; }
    exit 0
fi
stage=$(mktemp "$dest/gmp.XXXXXXXX")
trap 'rm -f "$stage"' EXIT
for base in https://ftp.gnu.org/gnu/gmp \
    https://projects.blender.org/blender/lib-source/media/branch/blender-v5.3-release \
    https://gmplib.org/download/gmp; do
    if curl -fsSL --proto '=https' --connect-timeout 12 --max-time 120 "$base/$name" -o "$stage" && check_gmp "$stage"; then
        mv "$stage" "$dest/$name"
        echo "Verified $name from $base"
        exit 0
    fi
done
echo "Could not obtain verified $name" >&2
exit 1
