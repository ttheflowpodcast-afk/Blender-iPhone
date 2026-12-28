# Studio Orbit 2.0 beta 1 · 2026-12-28

Unofficial Blender 5.2.0 iPhone experiment, package version 5.2.1. Signed installation and testing on hardware are pending. Sign the nested Orbit framework and host app together. Back up files before updating. If framework loading fails, the Studio sidebar is retained for recovery. Keep untrusted Blender scripts disabled.

Upstream iOS executable (unmodified)
https://github.com/ReiAyanami0/Blender-IOS/releases/download/latest/Blender.ipa

Corresponding engine source and build scripts
https://github.com/ReiAyanami0/Blender-IOS/releases/download/source/Blender-source.tar.xz
https://github.com/ReiAyanami0/Blender-IOS/tree/main

Studio's modifications, icon, framework, startup code and build instructions (GPL-3.0-or-later)
https://github.com/ttheflowpodcast-afk/Blender-iPhone/tree/studio-orbit-2.0-beta.1

From the repository root on macOS with Xcode 26, or Linux with upstream Clang and LLVM LLD 19 on PATH, use Python 3.11+ with assertions enabled.

```sh
bash packaging/Orbit/build.sh
python3 packaging/package.py Blender.ipa Studio-Orbit-2.0-beta1.ipa
```

The Linux build uses the public arm64 declarations in Surface.h and generates linker descriptors. The Apple path uses Apple's SDK headers and libraries. The framework uses public UIKit, ARKit and AVFoundation APIs. The Blender startup module loads the packaged framework via the host's built-in ctypes. No downloaded plugins. This package does not compile the separate SwiftUI experiment in ios/.

For an interactive desktop engine test use a clean profile with a functioning display, e.g. `BLENDER=/path/to/blender-5.2.0 bash packaging/test.sh`. The test exits its own Blender process. This covers viewport operations and synthetic camera poses, not UIKit or device signing. See docs/status.md for limitations.
