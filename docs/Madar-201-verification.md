# Madar 2.0.1 (201) · local verification

Build number 201 is the target for this source tree. No iOS binary was produced. The existing public IPA is 200. The community iPhone engine remains pinned in Madar/Kit/Engine.json. The app uses the existing C++ queue, embedded Python and GHOST MTKView. This is an opt-in local Core ML phase. Editing, file operations and raw rendering have no model dependency. No remote inference service, account, credential or startup download is used.

## Reproduction on an Apple development machine

Use Xcode 26 with the iPhoneOS SDK and Python 3.12. The shipping-kit path compiles an arm64 framework directly with xcrun swiftc. It has no separate Xcode app scheme. Run from the source root. The package command refuses to replace an existing file and verifies the digest of the external engine input.

```bash
bash Madar/Tools/apple.sh check
bash Madar/Kit/build.sh
url=$(python3 -c 'import json; print(json.load(open("Madar/Kit/Engine.json"))["binary"])')
curl --retry 3 -fsSL "$url" -o build/engine.ipa
python3 Madar/Kit/package.py build/engine.ipa dist/Madar-2.0.1-201-unsigned.ipa
python3 Madar/Kit/package.py --verify dist/Madar-2.0.1-201-unsigned.ipa
```

The separate source-port build uses the generated Madar scheme in build/madar-iphoneos-arm64/Blender.xcodeproj. See [build notes](madar-build.md) for source provisioning and simulator library requirements. Locally, the Apple check exited 69 because Xcode and its SDK are absent. Swift syntax checks alone cannot validate SwiftUI, Foundation Models macros, Core ML availability, app linking, embedding or signing. Use local signing for the entire bundle, including MadarKit and the embedded libraries.

## What was exercised

Linux x86_64, Blender 5.2.0 LTS fbe6228777e7, Swift 6.1.2, Python 3.12, Xvfb/Mesa, FFmpeg. Both Swift bridge routes were exercised with auto-execution disabled. See [selected log lines](Madar-201-host.txt). The fixtures were disposable. No user project or existing LiveContainer was opened.

* At 390×844 and 844×390, 20 close/open cycles per size, including ten edits followed by save and reopen per size. The active position advanced to 0.1 m. The original file checksums remained unchanged. Guest root binding used a nested test path different from Python HOME. Corrupt headers, conflicting saves, missing files, recovery, duplicate paths, Unicode, cancellation and ZIP limits were tested. Import progress, provider access and guest remounting on iOS await testing.
* The old 5.2 region setters in rna_space.cc update the tool header twice. The host reproduced a 390×27 TOOL_HEADER with the getter false. The fix avoids redundant visibility changes and suppresses Blender's region animation during setup. Actual WINDOW size was 390×844 in both screenshots. The paired X11 captures differ in 6,811 pixels on rows 0–26 and zero below. This verifies the Blender surface after load, before SwiftUI composition. It says nothing about UIKit launch frames. GHOST_WindowIOS.mm uses UIWindowLevelAlert for its root, a fullscreen GHOST_IOSViewController, MTKView auto-resizing and drawable-derived native scale. Do not filter the window by normal level.
* Both pinned community source and prior IPA were inspected. Cycles sources include the iOS MTLCreateSystemDefaultDevice branch, and kernel.metal and Metal device strings are present in the old package. There is no iPhone session trace. The UI probes the live render enum, Cycles preferences and METAL devices. The automatic Cycles policy is CPU. Manual Metal requests select only Metal, disable MetalRT, restore preferences afterwards and propagate failures. This does not rule out an internal engine fallback. No combined mode is advertised. EEVEE and Workbench were rendered on the Linux host with Mesa. The nonempty output and dimensions check does not certify all shaders or physically correct shadows.
* Offscreen CPU rendering, the motion fixture, sequence checkpoints and H.264/HEVC encode/decode passed. Each high-resolution test has three frames at 24 fps. This tests FFmpeg and Blender, not AVAssetWriter. The preview and final still use the same samples. Timing is elapsed host work for the requested frame. No neural postprocessing is applied.
* The optional system assistant checks supported locales and availability. Only a typed allowlist reaches the bridge with document, mutation, frame, object name and session UID. The host rejected unknown, stale and out-of-range commands. Temporary light preview left the light count unchanged. Applying then undoing restored it. The actual Foundation Models response is unverified.

## Model catalog and tests

The catalog uses direct Apple HTTPS assets, SHA-256 of transport bytes, exact file offsets and individual hashes for package contents. Fetches reject redirects. Only the manifest, model and matching weights of the audited packages are materialized. The raw model source and compiled output remain once per installation under Application Support/Madar/Models, excluded from backup. Recompile is explicit. The active pointer is written atomically after validation. Up to two installations per model are kept for rollback. Project outputs are separately packed into Blender. Imported files must match the pinned model or its complete verified components. Unrecognized model/code formats are intentionally unsupported. One entry per task currently serves as the default.

| Apple asset | Bytes | Contract | Terms |
|---|---:|---|---|
| Depth Anything V2 Small F16 v2.0 | 45,828,566 | image RGB 518×392 → depth gray float16 | [Apple model card](https://huggingface.co/apple/coreml-depth-anything-v2-small) · [Apache 2.0](model-licenses/Apache-2.0.txt) |
| FastViT T8 F16 v1.0 | 7,467,627 | image RGB 256×256 → classLabel and classLabel_probs | [Apple custom terms](model-licenses/FastViT.txt) |
| DeepLabV3 FP16 v1.3 | 4,342,971 | image RGB 513×513 → semanticPredictions Int32, 21 classes | Model metadata points to [TensorFlow terms](model-licenses/TensorFlow.txt) |

The exact URLs, checksums and embedded license notices are in [Models.json](../Madar/Resources/Models.json). The generator is developer-only. Never automatically accept a changed digest. Review the new source, license, specification, archive and numerical results first. No weights are redistributed.

The Swift URLSession delegate downloaded all three assets. The Linux test uses OpenSSL and raw DEFLATE in place of CryptoKit and Compression, and filesystem fixtures in place of compiled Core ML packages. Retaining sessions until the host process exits avoids a Linux FoundationNetworking teardown abort. Reimport, mismatch, truncation, candidate loss, staged cleanup and pointer rollback passed. Resume data, Wi-Fi policy, first Core ML compilation, model eviction, cold airplane-mode execution and disk pressure on a real device remain unverified.

The development-only tests execute the pinned graphs via CPU tensor operations with FP32 accumulation. No on-device or numerical equivalence claim follows. Kora yielded 2,459 graph operations for depth, finite raw output of 518×392 and a cropped 353×392 PNG16. Classification returned “spotlight, spot” with probability about 0.289 and segmentation returned class IDs 0, 1, 7. These are smoke tests of the assets. The fictional rover is not a labeled accuracy benchmark. The original image remained unchanged.

```bash
# Linux, Swift, C++, libssl-dev, zlib1g-dev, Python headers, xauth, Xvfb, Mesa and FFmpeg
# Python test packages include coremltools 9, protobuf 5.29.5, torch 2.7.1 CPU, numpy and Pillow.
export BLENDER=/path/to/blender-5.2.0-linux-x64/blender
export TMPDIR="$(mktemp -d)"
cache="$TMPDIR/models"
python3 Madar/Tools/catalog.py --cache "$cache" --check
bash Madar/Tools/model-host.sh "$cache" --network
# Remove --network for the cached verification pass.
export MADAR_DEPTH="$TMPDIR/kora-depth.png"
python3 Madar/Tests/depth_reference.py "$cache/DepthAnythingV2SmallF16.mlpackage.zip" Madar/Resources/Kora.png "$MADAR_DEPTH"
python3 Madar/Tests/vision_reference.py "$cache" Madar/Resources/Kora.png
bash Madar/Tools/check.sh
bash Madar/Kit/test.sh
bash Madar/Tools/hd.sh
export MADAR_MATRIX="$TMPDIR/matrix"
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a "$BLENDER" -b --factory-startup --disable-autoexec -t 3 --python-exit-code 1 -P Madar/Tests/render_matrix.py
export MADAR_CAPTURE="$TMPDIR/host-201.png"
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a -s '-screen 0 390x844x24 -nolisten tcp' "$BLENDER" --factory-startup --disable-autoexec -t 3 --python-exit-code 1 -P Madar/Tests/viewport.py
# To capture the prior revision set MADAR_PROBE_SOURCE to its extracted Madar directory.
mkdir "$TMPDIR/guest" "$TMPDIR/fresh"
HOME="$TMPDIR/guest" MADAR_WRITE_EXAMPLE="$TMPDIR/Kora.blend" "$BLENDER" -b --factory-startup --disable-autoexec --python-exit-code 1 Madar/Resources/Kora.blend -P Madar/Tests/packed_scene.py
HOME="$TMPDIR/fresh" "$BLENDER" -b --factory-startup --disable-autoexec --python-exit-code 1 "$TMPDIR/Kora.blend" -P Madar/Tests/packed_scene.py
```

## Physical-device acceptance log

| Build 201 target | OS and host | Project / display / import | Core ML / ANE | Render / video | Evidence |
|---|---|---|---|---|---|
| Normally signed iPhone 16e | Unavailable | Pending | Pending | Pending | None |
| Separate LiveContainer test guest on iPhone 16e | Unavailable | Pending | Pending | Pending | None |

Record app, signing method, device, iOS, host and LiveContainer versions per run. Keep normal and guest results separate. Test the [Arabic procedure](Madar-201-ar.md). Capture the status area on first frame, during rotation, background transitions, export, edit mode and 20 project cycles. Verify near-edge taps, accessibility sizes, both languages, VoiceOver, both themes and Reduce Motion. Test ten interrupted imports or inferences, ten cold launches after confirmed saves and a moved test root. Check for stranded files, failed upgrades, Wi-Fi pause, insufficient space, stale outputs and offline restart. Never delete the original guest.

The in-app benchmark uses 3 warmups and 20 timed predictions on the same input per policy. Compare mean absolute depth error ≤0.015, class grid disagreement ≤1% or identical top label against the CPU path. These are proposed acceptance thresholds, not measured phone scores. Automatic starts with .all. When at least two same-device, same-OS, same-version nominal-temperature profiles qualify, normal runs use the lowest eligible p95. Manual policy remains explicit. Verify load, conversion, inference and postprocessing in Instruments. Compare idle and moving scenes, thermal behavior, stable disk and frame time. The reported peak is process-wide. MLComputePlan reports preferences only. Capture Core ML and Metal System Trace before claiming ANE or render GPU execution.
