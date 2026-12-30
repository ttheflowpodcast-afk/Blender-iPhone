# Madar · local development status

**2026-12-30 · Linux x86_64**. Community 5.2.0 iOS source 2bc556e58e82eb3a801895f2cb1881c0267e5cd5. Host tests use Blender 5.2.0 LTS fbe6228777e7. The eight references were reviewed and kept out of the target.

**Working host path** Swift command → C++ queue → Blender event timer → pick, transform, undo, redo, camera and frame → RoundTrip.blend → independent reopen. Further tests cover mesh edits, shader links, synthetic takes, archive handling, conflict recovery and Cycles. See [QA](docs/QA.md) and [coverage](docs/COMPATIBILITY.md).

**Latest checks** bash Madar/Tools/check.sh passed the Linux integration suite. bash Madar/Tools/hd.sh verified three frames in each orientation and both test codecs. bash Madar/Tools/bench.sh passed ten alternating opens.

**Blocker** bash Madar/Tools/apple.sh device returned 69 because xcodebuild and Apple SDKs are unavailable. SwiftUI, the Xcode generator, simulator, device, Metal, sensors and AVFoundation remain unverified. No new IPA, signing or publication.

**Next** On Apple Silicon with Xcode 26+, run bash Madar/Tools/apple.sh check and simulator-check, then generate and tools. Supply independent simulator libraries before simulator-test. Complete device tests from [QA](docs/QA.md). Keep previous experiments outside the active target.
