#!/bin/bash
# Exchange verified dependency installations between build jobs. Keep symlinks,
# modes and the original absolute prefix used in CMake exports and shebangs.
set -euo pipefail
cd "$(dirname "$0")/.."
case "$(uname -m)" in
    x86_64) host=x64 ;;
    arm64) host=arm64 ;;
    *) exit 69 ;;
esac
mode=$1
stage=$2
tools="vendor/build_darwin/deps_$host"
case "$stage" in
    host-llvm) paths=("$tools/Release/llvm") ;;
    host-deps)
        paths=("vendor/phone531/lib/macos_$host" "$tools/Release/python"
               "$tools/Release/brotli" "$tools/Release/ispc"
               "$tools/build/ispc/src/external_ispc-build/bin")
        ;;
    ios-llvm) paths=(vendor/build_ios/deps_arm64/Release/llvm) ;;
    ios-deps) paths=(vendor/phone531/lib/ios_arm64) ;;
    *) exit 2 ;;
esac
file="$RUNNER_TEMP/$stage.tar.gz"
manifest="build/$stage.manifest"
mkdir -p build
identity() {
    if [[ "$mode" == restore && "$stage" == host-llvm && "${PINNED_LLVM:-}" == true ]]; then
        # A single trusted prior run, additionally pinned by its inner tar SHA-256.
        echo "$stage 52481286661 e046ba79aa80c57a282cbc7c062eaee62a4b45cdd1b766fabc5abb2403f52f20 $host $PWD"
    else
        echo "$stage $GITHUB_RUN_ID $GITHUB_SHA $host $PWD"
    fi
    xcodebuild -version
    xcrun --sdk macosx --show-sdk-version
    xcrun --sdk iphoneos --show-sdk-version
    cat vendor/phone531/.studio-stamp
    shasum -a 256 scripts/deps-cmake.txt scripts/source531.sh
}
validate() {
    local dir
    for dir in "${paths[@]}"; do test -d "$dir"; done
    case "$stage" in
        host-llvm|ios-llvm) test -s "${paths[0]}/lib/libLLVMCore.a" ;;
        host-deps)
            test -x "${paths[0]}/python/bin/python3.13"
            test -x "$tools/Release/python/bin/meson"
            test -x "$tools/Release/ispc/bin/ispc"
            ;;
        ios-deps) test -s "${paths[0]}/python/lib/libpython3.13.a" ;;
    esac
}
case "$mode" in
    pack)
        validate
        identity > "$manifest"
        du -sh "${paths[@]}"
        COPYFILE_DISABLE=1 tar -cf - "$manifest" "${paths[@]}" | gzip -1 > "$file"
        digest=$(shasum -a 256 "$file")
        echo "digest=${digest%% *}" >> "$GITHUB_OUTPUT"
        du -h "$file"
        ;;
    restore)
        test -n "${STAGE_SHA256:-}"
        digest=$(shasum -a 256 "$file")
        test "${digest%% *}" = "$STAGE_SHA256"
        tar -xzOf "$file" "$manifest" > "$RUNNER_TEMP/$stage.identity"
        identity > "$RUNNER_TEMP/$stage.expected"
        cmp "$RUNNER_TEMP/$stage.expected" "$RUNNER_TEMP/$stage.identity"
        tar -xzf "$file"
        validate
        rm -f "$file"
        ;;
    *) exit 2 ;;
esac
