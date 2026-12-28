# Reproduction

## Portable and Linux checks
Use Python 3.11+ with headers, CMake 3.20+, C++17 and optional Swift. Start at the repository root. The desktop commands need an extracted official Blender release. Desktop hashes accepted by tests/engine.py are 6dba84d904e6, fbe6228777e7 and ec6e62d40fa9. Compare SHA-256 with the matching mirror manifest before running the binary. The script creates only synthetic data in build/.

~~~sh
bash scripts/check.sh
export BLENDER=/absolute/path/to/blender
bash scripts/test-bridge.sh
"$BLENDER" -b --factory-startup --disable-autoexec --python-exit-code 1 --python tests/motion.py
bash scripts/test-engine.sh
FORMAT_OUTPUT=build/formats.json "$BLENDER" -b --factory-startup --disable-autoexec --python-exit-code 1 --python tests/formats.py
python3 scripts/metrics.py evidence
~~~

test-bridge uses a Linux CPython stable ABI extension. The iOS patch registers an equivalent built-in module. Do not copy the Linux binary to the phone. Metrics need NumPy and Pillow. Test scripts print an output directory. Unzip scene.zip there, preserving nested folders. Open مشهد.blend in Blender. Inspect Cube position on frames 1 and 24, the bevel, two texture paths and linked material. Use a new project copy for experimentation.

## Device prototype — unexecuted Apple commands
Use a dedicated Apple silicon Mac, Xcode 26+, Git LFS, CMake and ample free disk. Free runners are not assumed. No scheduled builds. First verify the Swift library separately.

~~~sh
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-path
bash scripts/device.sh swift-only
bash scripts/fetch.sh stable
bash scripts/device.sh
~~~

The last script fetches the verified 5.2 source archive plus pinned macOS and iOS Git LFS libraries, applies the patch on a clean disposable vendor tree and invokes the branch's blender_cross_tools_compile target. It generates the Xcode project, uses host makesdna, makesrna and shader_tool from vendor/build_ios/build_darwin_tools/Release/bin, checks their platform and attempts unsigned device link, resource staging and IPA validation. If already patched and the input hash changes, preserve the checkout by moving it aside before rebuilding. Do not use device libraries for simulator builds. Confirm deployment, bundle IDs and entitlements locally before any separate signing workflow.

Before installing, inspect staged Blender.app for the executable platform, signed native Python modules, Assets/5.2/scripts/startup/phone_studio, fonts, shaders and color configuration. Ensure _phone_studio imports and the bpy timer starts. Validate NSHomeDirectory against the embedded Python HOME. Neither CI nor the Linux tests prove that the app links. Verify the unmodified official port first on a separate clean checkout if generator setup fails. Keep host and target caches isolated.

## Optional assistant
Run python3 assistant/stdio.py assistant/example.json as a local stdio MCP process with an explicit snapshot containing only an integer frame and approved object names. The process does not inspect the live phone. Only scene.inspect and object.list respond. Other methods fail closed. Arabic proposal mapping is a deterministic fixture separate from MCP. No networking, file requests, camera frames, Python execution tool or model provider. Pairing and editable tools remain gated.


## GitHub Actions build
The iPhone Studio unsigned IPA workflow uses the standard GitHub macos-26 hosted runner for public repositories. It runs manually or on main when device build inputs change. It skips private repositories to avoid using paid minutes. No GitHub Release is created. The workflow stops after 350 minutes and retains artifacts for three days. The diagnostic log and IPA are separate. On a Mac the same scripts/device.sh produces dist/Blender-iPhone-unsigned.ipa and dist/SHA256SUMS. Verify with python3 scripts/verify_ipa.py dist/Blender-iPhone-unsigned.ipa. The archive verifier checks ZIP integrity, Mach-O platform, bundle metadata and runtime resources. Real signing, installation and device testing remain separate.
