# Blender 5.3.1 for iPhone — source experiment

No iOS artifact has passed the device gate. The ZIP contains our code, platform patch and build instructions. The scripts retrieve the full upstream checkout and library sources separately.

## Source and licensing

The engine base is the official [Blender v5.3.1](https://projects.blender.org/blender/blender/src/tag/v5.3.1) commit `6dba84d904e6d8ed72ba6c96396bd0417bf821b5`. The patch adapts Apple platform code from the Blender Authors' [iOS source branch](https://projects.blender.org/blender/blender/commit/a1de44dd54af75a4c8c4a29a5fed2a1334a87446). Platform changes were isolated by comparing that branch to v5.1.2, reconciled with the release source and edited for the phone. Neither a 5.2 engine nor an IPA is used by this path. The stable engine version header and dependency version recipes are unchanged. Preserve upstream license notices and source attribution. See [GPL](../docs/GPL-3.0.txt). Audit linked libraries and corresponding source before any redistribution.

## Local build

Use a clean checkout on an Apple silicon or Intel Mac with Xcode 26, a selected iPhoneOS SDK, Git LFS, Blender's macOS dependency build tools, CMake, Python 3.11+, Ninja, pkg-config and a large local build volume. These are experimental commands. Native compilation, package installation and device testing remain pending.

```sh
bash scripts/check.sh
bash scripts/metal-preflight.sh
bash scripts/device.sh swift-only
python3 -m venv build/deps-venv
build/deps-venv/bin/python -m pip install --only-binary=:all: --no-deps --require-hashes -r scripts/deps-cmake.txt
PATH="$PWD/build/deps-venv/bin:$PATH" CMAKE_POLICY_VERSION_MINIMUM=3.5 bash scripts/source531.sh deps
bash scripts/device.sh
```

The dependency script prepares a separate worktree from the locked tag and runs the host and iOS dependency recipes. Use a clean directory for a new source revision. No credentials are needed for signing during the unsigned build. The last command attempts the arm64 build, installs runtime data and checks the unsigned package under dist/. The GitHub Actions device workflow is manual. Neither an installed iPhone app nor a successful hosted build is implied.

## Desktop regression tests

Select the official Linux Blender 5.3.1 executable and run with a display. The test starts and exits a separate Blender process. Set STUDIO_TEST_ROOT to an existing writable temporary directory with more than 64 MiB available. Use an isolated test account.

```sh
export BLENDER=/absolute/path/to/blender-5.3.1-linux-x64/blender
bash scripts/test-engine.sh
bash scripts/test-view531.sh
```

The second command exercises the C++ message queue, trusted startup handlers, actual .blend saves, reimport, render sizes, full-screen Blender view, navigation, selection, camera and new-scene recovery. No Apple runtime is loaded. For the full list of open issues see [status](../docs/status.md).

## GitHub Actions

The [source and desktop workflow](../.github/workflows/blender531.yml) runs on standard Ubuntu runners. After applying the patch, it runs `bash scripts/test-ghost531.sh vendor/stable` to compile and dispatch synthetic events through Blender's GHOST event manager. The separate graphical job uses the verified Linux release. It requires Blender to discover the phone startup package and process queued commands through its own timer.

The [iPhone build workflow](../.github/workflows/ipa.yml) accepts the standard macos-15, macos-26, macos-15-intel and macos-26-intel runners. Intel hosts use a separate native tool directory. All device builds still require iPhoneOS arm64. To retry the source build from a GitHub CLI session with workflow access, run this from the repository.

```sh
gh workflow run ipa.yml --ref fix/iphone-blender-531 -f runner=macos-15
gh run list --workflow ipa.yml --branch fix/iphone-blender-531 --limit 3
```

The workflow checks the SDK, Metal toolchain and Swift interface before compiling dependencies. A successful package check uploads the unsigned IPA and SHA-256 checksum as a workflow artifact for three days. A runner acquisition failure happens before checkout and yields no app or build log. An unsigned app still needs signing and launch tests on a real iPhone.

### Staged builds

The workflow uses five dependent jobs. Keep the same architecture and Xcode throughout a run. On a transient runner or network failure, retry failed jobs in the same run before the two-day intermediate archives expire. The final job needs both the native and iPhone library archives. Only the final artifact named `Blender-5.3.1-iPhone-unsigned` contains an installable package after signing. Diagnostic logs and intermediate library archives cannot be installed as apps.
