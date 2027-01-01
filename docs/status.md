## Madar 2.0.4 · Beta 5 (204)

[Arabic walkthrough](Madar-204-ar.md) · [Build, evidence and open checks](Madar-204-verification.md)

[Unsigned iPhone IPA](../IPA/) · [Build and Blender tests](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/53126991051) · [Release validation](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/53127899888)

Xcode 26.6 compiled and linked MadarKit for arm64 iPhoneOS and checked Swift against the simulator SDK. The app has no startup download or bundled weights. Ad-hoc signing and strict verification passed on a disposable copy including all 18 dylibs, llama and MadarKit. Personal provisioning, physical iPhone, LiveContainer, account sign-in and live inference tests remain open.

In 204, the editor requests a single structured batch with up to 12 validated local actions. A reviewed change must match the original project, active object, frame and mutation. Simple auto-apply is opt-in. Deletion requires separate confirmation. Writes have safety copies, and a failed batch reports completed steps without promising rollback. No hosted MCP or arbitrary code. Session token counts and server usage limits are distinct. A live account, iPhone and native encoder were unavailable for verification.

The extended Linux test covers 42 local action types with synthetic completed tool calls, plus validation and three rendered frames for MP4. The panel check covers the returned panel name only. From main, run `MADAR_CHAT_ALL=1 bash Madar/Kit/test.sh` with BLENDER set to the host executable. The extended fixture is a post-build test addition. Arabic and English physical UI, VoiceOver, Dynamic Type, touch, reduced motion and transparency, rotation, cancellation and LiveContainer remain open.

[Archived 203](Madar-203-ar.md) · [203 verification](Madar-203-verification.md)

## Madar 2.0.2 · Beta 3 (202)

[Arabic walkthrough](Madar-202-ar.md) · [Build, evidence and open checks](Madar-202-verification.md)

[Archived IPA 202](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/tag/madar-2.0.2-beta.3) · [Build and Blender tests](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/53039571315) · [Release validation](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/53040178645)

Xcode 26.6 compiled and linked MadarKit for arm64 iPhoneOS and checked Swift against the simulator SDK. The app has no startup download or bundled weights. Ad-hoc signing and strict verification passed on a disposable copy including all 18 dylibs, llama and MadarKit. Personal provisioning, physical iPhone and LiveContainer tests remain open.

The public IPA and Kora downloads passed SHA-256 verification. The downloaded IPA passed its package audit and all 1,176 required local symbol references resolved across 21 iPhoneOS binaries.

Host coverage includes Blender 5.2.0 event-loop operations through the Kit queue, local TLS MCP and Codex CLI, CPU model checks, ComfyUI 0.50.0 and media exports. [Tool map](Madar-202-tools.md). Native pairing, the microphone and on-device inference still need testing on an iPhone.

## Madar 2.0.1 · Beta 2 (201)

[Arabic walkthrough](Madar-201-ar.md) · [Build, evidence and open checks](Madar-201-verification.md)

[Unsigned iPhone IPA](../IPA/) · [Build and Blender tests](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/52954460885) · [Release validation](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/52956131813)

Xcode 26.6 compiled and linked MadarKit for arm64 iPhoneOS and checked Swift against the simulator SDK. The app has no startup download or bundled weights. Ad-hoc signing and strict verification passed on a disposable copy including all 18 dylibs and MadarKit. Personal provisioning, physical iPhone and LiveContainer tests remain open.

The following entries record earlier builds.

---

# Madar 2.0 · GitHub verification · 2026-12-31

The [Madar iPhone workflow](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/52912817614) built the arm64 iPhoneOS framework with Xcode and assembled the unsigned app using the pinned community engine. The host build of the same exchange ran inside desktop Blender at two virtual screen sizes. Both cold reopen checks, material undo, synthetic camera keys and checkpoint validation passed. FFmpeg decoded the test H.264 and HEVC MP4s at 1920×1080 and 1080×1920. The earlier [source-build attempt](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/52831521648) completed Apple SDK checks and Linux integration. No Apple Silicon runner acquired the full engine build job. The earlier local observations below describe that stage of development.

Physical installation, UIKit mounting, Metal output, touch gestures, haptics, motion permissions, on-device video encoding and 16e performance remain unverified. No simulator or device screenshots are available.

---

# Studio Orbit 2.1 · iPhone download · 2026-12-30

The [IPA download page](../IPA/) points to the unsigned arm64 build for iOS 26. [Xcode 26.4.1 with the iPhoneOS 26.4 SDK](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/52764047552) compiled the UIKit framework and packaged the community Blender 5.2.0 executable from the pinned upstream IPA. The application source revision is `57c1fd8463c2bfa9b3e169b66e3b8934e18037bc812c606a683eb19b5b516d6d`.

The [Orbit 2.1 prerelease](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/tag/studio-orbit-2.1-beta.1) hosts the [unsigned Xcode IPA](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/studio-orbit-2.1-beta.1/Studio-Orbit-2.1-iPhone.ipa) and SHA-256 checksum. On 2026-12-30, anonymous requests for the previous Actions artifact returned HTTP 404. The release page and both release assets returned HTTP 200 without authentication. The complete download (242,355,947 bytes) matched the original Xcode SHA-256 and passed ZIP integrity testing. Only the download route changed. Installation on an iPhone remains unverified.

[Linux engine tests](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/52764047565) passed with Blender 5.2 at 390×844 and 844×390, including save and reopen, synthetic camera motion, Cycles PNG output and the startup timer with a test library. This does not verify signing, launch, UIKit layout, ARKit, haptics or video encoding on an iPhone.

---

# Session checkpoint

## Verified
Linux x86_64, Swift 6.1.2, GCC 14.2, CPython 3.12.14. Existing Blender 4.3.2 was excluded. Used release binaries matching the locked 5.3.1 commit and the desktop 5.1.2 tag. 5.1.2 Linux archive SHA-256 aaccb355f50183979b698bcce7467103a76261b5fa59f4972295842662a285fb. The 5.1.2 desktop tag differs from the mobile SHA.

* Eight Python cases passed for paths, links, duplicates, CRC, storage, cancellation, relocation and read-only assistant operations. Native queue and CPython binding passed both CTest targets. Desktop integration passed on both versions, including input revision rejection, movement, local saves, reopen, ZIP export, reimport and material commands. No app SDK was used.
* Factory Cube test passed native undo/redo, edit subdivision, keyframes, linked library and two same-named files under different Arabic paths, new-camera distance and aim at 2 m, camera undo and separate keyed take. Early harness expected two project files. The linked library is a third .blend, so the test now checks all three names. The first render used the material display color alone. Corrected the Principled shader and verified it after reopening.
* Motion tests cover fixed input, ± quaternion sign, right/up/forward, rotation, ground restriction, frame spacing at 24/1.001, 24, 25, 30 and 60 fps and discontinuity rejection. No physical measurements. AR sampling draft stops at a gap, orientation change or loss of tracking. Live preview, raycast, physical distance, lens matching, axes on device and ground calibration remain open.
* Cycles reference measured on Linux CPU, factory AgX sRGB output, 384 px square, fixed seed, 32 samples vs two. One run, times in desktop.txt. metrics.json measures 8-bit display RGB PSNR and nonoverlapping 8×8 block SSIM, with bicubic scaling of the 192 px image. Blender's built-in CPU denoiser improved this test scene. No ANE measurement, linear HDR assessment or performance extrapolation.
* Source preparation tested against clean sparse ios worktrees. git diff --check passed. Swift frontend parsing passed. The first Apple gate failed with exit 69, xcodebuild unavailable. No Apple type checking, link, signing, Metal launch, VoiceOver, device screenshots, simulator, FPS, thermal or 15-minute tests. The first local checkpoint preceded publication. The source is now on GitHub with separate portable, iOS Swift and full device build jobs.
* Only GitHub and local CLI tooling were usable for source control. No Xcode or Blender MCP server. Official docs and sources were accessed directly. Desktop tests use no MCP.

## Next session
1. Run scripts/device.sh swift-only then device.sh on a Mac. Resolve the first platform error. Verify Xcode linkage and bundle startup before further polish. Run the GHOST cube gate on iPhone 16e, including a freshly saved project reopened on desktop. Backport platform work one subsystem at a time in an independent branch and regenerate the iOS dependency set for 5.3.1.
2. Capture real portrait and landscape images in both languages. Test adaptive controls, gesture conflicts, 44 pt targets, Dynamic Type, keyboard, focus area, reduced motion and transparency. Measure on actual hardware. The native draft still needs portrait and landscape usability work, persistent recovery and complete localization. Swift controls, AR capture and Python timer integration on a phone are unverified.
3. Test only trusted copies. File provider download feedback, atomic replacement, archive manifest, autosave, relinking, cancellation of synchronous jobs, background handling and sandbox path policy need work. ZIP inputs are capped at 2 GiB, 4096 entries and 250× compression. Nested ZIP signatures, common archive or executable suffixes, case conflicts and symlinks are rejected. Signature probing is preliminary and Blender validates the actual document. ZIP exports include the selected local folder only. Inspect contents before sharing. External assets are not collected. Saved copies do not make the copy the active file.
4. Measure pressure, footprint, thermal state and 15-minute p50/p95 on A18 before quality profiles. Validate hardware capabilities, Cycles kernels and a licensed neural model separately. Implement secure pairing before live MCP. See feature-matrix.md for missing domains.

## Device packaging checkpoint
The official 5.1.2 iOS source requires a newer Python and fmt than its binary gitlink supplies. The experimental 5.2 build path and provenance are described in platform.md. Verified the archive checksum, both pinned library trees and application of the four integration edits to selected files from the real 5.2 source. Confirmed no duplicates in the patch anchors. Updated the Swift host to guard repeated attachment. The Linux Blender 5.2.0 LTS release (fbe6228777e7, archive SHA-256 96f6c181a30f4950607839dc84d42a354b250d8a0231b098b59b7bc69c351c48) passed the bridge, camera math, file round trip and CPU render. This local extraction excluded translation data, asset packs and Rigify and produced the expected locale warning. The system's unpinned Blender 4.3.2 did not pass the bridge test. Use an explicit BLENDER path.
All 12 portable Python tests and both CTest targets passed, including negative IPA header checks. actionlint 1.7.12 accepted the workflows. Swift syntax passed. No macOS compile, link, real IPA or device test. The public build uses a standard hosted macOS runner. See GitHub Actions for the latest log.

## Experimental iOS panel package
This branch packages the upstream 5.2.0 arm64 iPhoneOS executable with the Studio Python tools. See packaging/README.md. It does not use the Swift host or the C++ bridge. The first GitHub Action for native compilation failed to acquire a Mac. CRC, platform, binary equality and metadata checks passed for Studio-5.2.ipa (SHA-256 ca3bafbab91b879d8bd80ae9e8dac3e071898ab0a90a053bfc00a9fd0e79300d). Extract the two phone_studio scripts to build/packed/startup/phone_studio and run
`BLENDER_USER_SCRIPTS="$PWD/build/packed" blender -b --python-exit-code 1 -P packaging/check.py`.
Registration, key insertion and two-meter camera tests passed on Blender 5.2 Linux. Signing, launch, UI, touch, languages, accessibility, orientation, rendering and stability remain unverified on iPhone.

## Orbit 2.0 beta 1 · 2026-12-28

The Orbit package now uses an original UIKit framework loaded by the packaged Blender 5.2.0 runtime. The executable stays byte-identical to the pinned community build. The earlier SwiftUI dock and panel-only build are separate experiments. The sidebar remains a recovery path if the framework is unavailable. The app must be signed with its nested framework. This is a prerelease with no device validation.

* Clang plus LLVM LLD linked the arm64 iPhoneOS 26 library locally and on [GitHub Actions](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/52265306984). Verified application and framework platform headers, CRC, unchanged engine, required Python files, executable flags and permission strings. The local declarations and link descriptors do not verify actual Apple framework availability at launch. The independent [Apple SDK check](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/52265306954) is distinct from packaging.
* All 12 Python tests and two CTest checks passed. With a virtual X11 display, Blender 5.2.0 Linux and packaging/test.sh, the viewport filled 900×600. A screenshot showed the unobstructed scene. Picking, transforms, cancellation, keys, timing, lens, aspect swap and a synthetic take from frame 16 to 40 passed. This desktop screenshot contains no UIKit.
* Running packaging/test_render.py in the same script environment with Blender -b rendered 160×90 and 90×160 PNGs and three 1280×720 frames at 24/1.001. A test sink verified 60000 Hz timestamps 0, 2503 and 5005, cancellation and cleanup on encoder failure. No H.264 file was tested.
* Pending on iPhone 16e with iOS 26: nested signing, ctypes loading, UIKit event routing, glass, icon, touch comfort and latency, haptics, accessibility, both orientations and languages, ARKit motion and permissions, thermal impact, video, sandbox access and sharing. The renderer can block UI during a frame. AR previews poll the latest frame; tracking quality and drift must be measured. The key strip is for the active object and shows at most 128 markers. No claim of feature parity or performance.

## Madar phone-only preview, rebuild/iphone16e

Independent application in iPhone/, no IPA input. The previous phone screenshot showed the desktop toolbar. This target contains no desktop UI or fallback. The agreed first deliverable is a local filmed-shot editor. Blender 5.3.1 is the latest verified stable tag (6dba84d904e6d8ed72ba6c96396bd0417bf821b5). Rechecked tags, lib/ gitlinks and the separate ios branch. The stable source has no GHOST iOS backend or ios_arm64 gitlink. Official landing pages returned 403. No Xcode or iOS SDK in the Linux workspace. Full engine integration is still open. Never count this application as the Metal engine milestone.

The pinned desktop Blender rendered 48 original frames at 768×432 and 24 fps and saved the project. FFmpeg decoded the complete example. Native C++ tests covered 1,460 crop-to-output comparisons plus control bounds and overlap across five safe-area fixtures and four aspect options. The review board is a geometry study with approximate symbols, not an Apple screenshot. Clang and LLVM LLD produced an arm64 Mach-O executable with iPhoneOS 26 deployment, LC_MAIN and scene manifest. Verified ZIP and application metadata. Device acceptance pending for install, launch, UIKit including accessibility, importing, trimming, orientation, haptics and PNG/MP4 export. No public release or paid runner used.
