## Madar 2.0.3 · Beta 4 (203)

[Arabic walkthrough](Madar-203-ar.md) · [Build, evidence and open checks](Madar-203-verification.md)

[Unsigned iPhone IPA](../IPA/) · [Build and Blender tests](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/53045913933) · [Release validation](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/53047042625)

Xcode 26.6 compiled and linked MadarKit for arm64 iPhoneOS and checked Swift against the simulator SDK. The app has no startup download or bundled weights. Ad-hoc signing and strict verification passed on a disposable copy including all 18 dylibs, llama and MadarKit. Personal provisioning, physical iPhone, LiveContainer, account sign-in and live inference tests remain open.

The following entries record earlier builds.

---

## GitHub verification · 2026-12-31

The [Madar iPhone workflow](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/52912817614) built the arm64 iPhoneOS framework with Xcode and assembled the unsigned app using the pinned community engine. The host build of the same exchange ran inside desktop Blender at two virtual screen sizes. Both cold reopen checks, material undo, synthetic camera keys and checkpoint validation passed. FFmpeg decoded the test H.264 and HEVC MP4s at 1920×1080 and 1080×1920. The earlier [source-build attempt](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/52831521648) completed Apple SDK checks and Linux integration. No Apple Silicon runner acquired the full engine build job. The earlier local observations below describe that stage of development.

Physical installation, UIKit mounting, Metal output, touch gestures, haptics, motion permissions, on-device video encoding and 16e performance remain unverified. No simulator or device screenshots are available.

---

# Madar verification · 2026-12-30

## What ran

Linux x86_64, Swift 6.1.2, Clang 17, Python 3.12.14, CMake 4.5.2. Blender 5.2.0 LTS Linux hash fbe6228777e7 was the desktop test binary. It is a separate build from the community iOS source. The source archive passed SHA-256 verification and the integration patch applied to the real affected upstream files extracted from it. No Apple SDK, simulator or physical device was available.

Run from the project root using the desktop executable in the BLENDER environment variable. The tested binary was blender-5.2.0-linux-x64/blender. The test scripts set up a fresh temporary HOME and leave the most recent case path in build/madar-last. A missing locale path warning from the desktop runtime and Blender 6.0 deprecation warnings for use_nodes were observed.

| Command or evidence | Result |
|---|---|
| bash Madar/Tools/units.sh | Compiled and ran Swift with the C++ queue. Arabic numerals, metres, cm, mm, percent, degree values, invalid units, custom aspect and export pixel dimensions checked. |
| bash Madar/Tools/check.sh | Swift source parsing and Foundation type check. Four storage or architecture tests plus six project tests and one scheme transformation test. |
| Native bridge in check.sh | Built a Linux shared C++ CPython extension and Swift test library. Each integration command ran through Scene.swift and the native queue into the actual Blender UI event loop. |
| Virtual X screens at 390×844 and 844×390 | Separate integrations, each followed by process termination and an independent desktop open. These are X screen sizes. The virtual screens do not run SwiftUI. |
| Document | Centre ray selected مكعب. A single drag from 0 to 1 m on world X, undo to 0, redo to 1, added an active framing camera, frame 24 and saved RoundTrip.blend. The original fixture, working Input.blend and adjacent لون.png SHA-256 checks passed. |
| Cold open | reopen.py checked translation, metric scale, active camera, all eight projected vertices, frame number, previous camera and light, preserved custom field, Clay color and //لون.png. |
| Editing | Aborted rotation restored state. Bevel increased vertex count and passed native undo and redo. Subdivision, metallic value 0.65 and links passed undo and redo. Connected Noise to Color Ramp to Principled to Material Output. Reopened Edited.blend and checked its mesh, modifier, material, links and active take. |
| Animation | Changed key 30 to 36, set linear interpolation. 601 synthetic poses over 10 s at 60 Hz produced 241 key times including the end frame at 24 fps. Separate tests covered fixed and known motion, sign flips, axes, scene scale, 24/1.001, 24, 25, 30 and 60 fps and timestamp gaps. |
| Storage | Fresh project and save, recovery and previous revision, external change conflict, invalid and newer headers, missing image, stale requests, two-project ZIP and Kora. Interrupted intake, low space via injected free space, CRC failures, symlinks, traversal and name collisions. Ten separate import cycles. |
| Render recovery | Real Cycles preview and three sequence frames. An unchanged checkpoint was reused without touching its timestamp. A byte flip in a PNG forced regeneration. The new chunk checksums and dimensions passed. |
| bash Madar/Tools/hd.sh | Cycles CPU with one sample at 1920×1080 and 1080×1920. External FFmpeg encoded and decoded H.264 and HEVC for both orientations. Three frames at 24 fps and 0.125 s per sample. No audio. No AVFoundation result is claimed. |
| Kora | 249 editable objects. The [Cycles render](../Madar/Resources/Kora.png) comes from [Kora.blend](../Madar/Resources/Kora.blend). These are a project and its render, separate from UI screenshots. |
| Apple checks | check, simulator-check, simulator, simulator-test and device modes stopped at the missing xcodebuild guard with exit 69. The Mach-O test compiled a tiny arm64 iOS object and verified rejection by the simulator platform check. No Apple application binary exists from this run. |

The first verification used coordinated copies made by the test harness and normalized pick coordinates. The iOS Files picker, screen coordinates, haptic engine and iOS lifecycle were not involved. The independent reopen test uses --disable-autoexec. The tests cover named invariants only and do not certify all internal scene data.

## Workload samples

bash Madar/Tools/bench.sh generated each scene and measured a single local save and reopen with three Blender threads, in a temporary memory-backed filesystem. Every image is a separately packed 256×256 RGBA8 texture. Additional scene objects are the camera and light. Timing excludes app startup. Viewport resolution and frame latency are unavailable in these background tests. Regenerate the scenes on the target before comparing changes.

| Workload | Objects | Evaluated triangles | Images | Pixel bytes | Open ms | Save ms |
|---|---:|---:|---:|---:|---:|---:|
| Small | 3 | 12 | 1 | 262144 | 7.18 | 4.49 |
| Medium | 66 | 12288 | 4 | 1048576 | 25.34 | 10.58 |
| Stress 1 | 258 | 49152 | 8 | 2097152 | 54.72 | 15.73 |
| Stress 2 | 514 | 98304 | 16 | 4194304 | 131.43 | 28.96 |

The test verified ten further alternating opens. It did not measure memory leaks or system pressure recovery.

## Pending Apple acceptance

Run the simulator-test command in the README on a disposable booted iPhone 16e simulator. Check the xcresult attachments from MadarUITests for navigation and hit areas in both languages, orientations and themes. No iOS screenshots exist yet. Compare the actual screens with the eight supplied references outside the app. Review large text, RTL, VoiceOver focus, contrast, clipping, status and home indicators, reduced motion and transparency, handedness, rotation during a drag and error recovery. Check the fully collapsed viewport area.

On an authorized physical test device, run the Files to RoundTrip sequence and the independent reopen verifier. Test startup offline, permission refusal, an interrupted spatial take, a real ten-second take, color charts, frame loss, AVFoundation playback, background cancellation, memory warnings, full disk, pressure recovery and clean temporary storage. Measure Release navigation with Instruments, Metal System Trace and Allocations, including p50, p95 and p99, first frame, interaction latency, peak memory, storage and ten minutes of thermal behavior. The 60 and 30 fps targets remain unmeasured.
