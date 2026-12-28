# Platform decision record
The official [source](https://projects.blender.org/blender/blender) advertised v5.3.1 at 6dba84d904e6d8ed72ba6c96396bd0417bf821b5, release commit 2026-12-07, BKE header 503 / 1 / release. Direct [download](https://www.blender.org/download/) and [releases](https://www.blender.org/releases/) pages returned HTTP 403 here. Checked release listings on dotsrc, OCF and [RWTH](https://ftp.halifax.rwth-aachen.de/blender/release/Blender5.3/) with 2026-12-08 package dates. Verified the Linux archive against the mirror SHA-256 then checked the binary build hash. The date is package evidence. The exact announcement date remains unverified. Recheck tags and pages on a separate update branch before changing the lock.

No GHOST_SystemIOS.mm, release/ios bundle or ios_arm64 gitlink in the stable tree. The independent official ios branch is a1de44dd54af75a4c8c4a29a5fed2a1334a87446 dated 2026-07-07, version 5.1.2. ios-workshop at 97232b0f3357a9ac188dcaa9b8e2eda33e30a1e5 is older. The historical a32d29f414569e980240b12e66bd272181bd7432 merge cites an outstanding runtime rebuild and uses the same library gitlink. Its iPad changes are excluded from this experiment. No existing iPhone-VCam checkout was found.

## Ownership and translation boundaries
GHOST_SystemIOS.mm calls UIApplicationMain, then main_ios_callback. Its MTKView draw callback enters WM_main_loop_body. GHOST_WindowIOS.mm creates the host controller. The adapter attaches a child UIHostingController after assigning its renderer. GHOST_ContextIOS.mm owns drawable and Metal resources. No additional scene renderer or frame pump. Check parent gesture recognizers against child buttons on hardware.

UIKit state stays on MainActor. Swift serializes a command through native/Studio.h. The built-in module is added to bpy_internal_modules before PyImport_ExtendInittab. The installed startup package drains one request via a persistent bpy timer on the Blender event loop. Only values cross the boundary. Eight requests maximum including unread replies, one active and 1 MiB per payload. Revision increments on open and new through the bridge. Native document changes outside this path need a load handler. ZIP work uses a single worker with no bpy calls. Queue cancellation handles queued work and active extraction. Synchronous save, export and render do not yet implement mid-call cancellation. A blocked MTKView loop can stall UIKit. Test render-job dispatch before increasing resolution. Use only trusted test files until security and provider handling are reviewed.

## Dependencies
The lock records version expressions, hashes, license labels, source URL templates and all submodule IDs from both checkouts. Hashes copied from versions.cmake describe upstream inputs. Confirm actual installed binary manifests independently on macOS.

| Component | Stable / iOS source | Purpose and disabled effect |
|---|---|---|
| OpenColorIO | 2.5.0 / 2.5.0 | Color transforms and configuration |
| OpenImageIO | 3.1.16.0 / 3.1.7.0 | Texture and image readers |
| OpenEXR | 3.4.10 / 3.4.3 | HDR and multilayer support |
| TBB | 2022.3.0 / 2022.3.0 | Task scheduling |
| OpenSubdiv | 3.7.0 / 3.7.0 | Subdivision |
| OpenVDB | 13.0.0 / 13.0.0 | Sparse volumes |
| FFmpeg | 8.1 / 7.1.1 | Codec coverage depends on configuration |
| CPython | 3.13.13 / 3.13.9 | Required embedded interpreter and startup modules |
| NumPy | 2.3.4 / 2.3.4 | Array-dependent tools |

platform_apple.cmake disables USD, Audaspace, Hydra, OSL, OpenXR, SDL, Vulkan and OpenGL for the device. The experimental script also disables Cycles Metal pending kernel tests. The iOS library repository advertises main at the pinned gitlink. Dependency binaries and licenses still require inspection. The stock deployment floor is 16. This interface chooses 26 for SwiftUI glass and requires Xcode 26. Keep simulator and device libraries separate. Check SDK load commands with vtool, static archives, frameworks, embedded modules, Metal assets, fonts and OCIO before signing.

## Distribution
Experimental source distribution. Blender GPL obligations include corresponding source, build instructions, notices and applicable modification terms. Before redistribution audit code ownership, specific linked libraries and codec licenses, model rights, Blender trademark usage, Apple's latest signing, downloaded-code and store terms, plus compatibility with GPL freedoms. Get qualified review. No public release, App Store approval or TestFlight assumption.

References include [Apple HIG](https://developer.apple.com/design/human-interface-guidelines/), [Liquid Glass](https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views), [ARKit](https://developer.apple.com/documentation/arkit/arworldtrackingconfiguration), [Python iOS](https://docs.python.org/3/using/ios.html), [MCP](https://modelcontextprotocol.io/specification/latest).

## IPA build update
The 5.1.2 CMake inputs described above are source recipes. Inspection of the actual pinned device library tree 393201c7 showed python/include/python3.11/Python.h and python/lib/libpython3.11.a, no Python 3.13 and no standalone fmt. That prevents the unmodified official ios build. Keep its reference for comparison. The stable reference stays at 5.3.1.

A separate experimental package candidate now uses an [unofficial Blender 5.2 source archive](https://github.com/ReiAyanami0/Blender-IOS/releases/tag/source), commit 2bc556e58e82eb3a801895f2cb1881c0267e5cd5, distributed as GPLv3 or later. See docs/GPL-3.0.txt and ios/device-source.json. This build compiles source with Studio modifications. No third-party executable IPA is used. The archive SHA-256 was verified. Its Apple platform module detects host and target Python separately, handles the missing fmt package and copies scripts and runtime via an app post-build stage. The Swift static library, C++ module, GHOST hook, embedded Python timer and iPhone privacy strings are applied by scripts/prepare.py. Using this experimental tree does not establish compatibility with Blender 5.3.1 projects. Review upstream modifications, third-party code and complete corresponding source obligations before distributing any combined binary.
