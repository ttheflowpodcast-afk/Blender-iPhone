## Madar 2.0.4 · Beta 5 (204)

[Arabic walkthrough](docs/Madar-204-ar.md) · [Build, evidence and open checks](docs/Madar-204-verification.md)

[Unsigned iPhone IPA](IPA/) · [Build and Blender tests](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/53126991051) · [Release validation](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/53127899888)

Xcode 26.6 compiled and linked MadarKit for arm64 iPhoneOS and checked Swift against the simulator SDK. The app has no startup download or bundled weights. Ad-hoc signing and strict verification passed on a disposable copy including all 18 dylibs, llama and MadarKit. Personal provisioning, physical iPhone, LiveContainer, account sign-in and live inference tests remain open.

The following entries record earlier builds.

---

# Madar 2.0 Beta 1 · 2.0.0 (200)

[IPA and checksums](IPA/README.md) · [Rebuild](docs/madar-build.md) · [Coverage](docs/COMPATIBILITY.md)

## GitHub verification · 2026-12-31

The [Madar iPhone workflow](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/52912817614) built the arm64 iPhoneOS framework with Xcode and assembled the unsigned app using the pinned community engine. The host build of the same exchange ran inside desktop Blender at two virtual screen sizes. Both cold reopen checks, material undo, synthetic camera keys and checkpoint validation passed. FFmpeg decoded the test H.264 and HEVC MP4s at 1920×1080 and 1080×1920. The earlier [source-build attempt](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/52831521648) completed Apple SDK checks and Linux integration. No Apple Silicon runner acquired the full engine build job. The earlier local observations below describe that stage of development.

Physical installation, UIKit mounting, Metal output, touch gestures, haptics, motion permissions, on-device video encoding and 16e performance remain unverified. No simulator or device screenshots are available.

Next acceptance on a signed iPhone 16e should cover first launch, file import, live camera, undo, save and cold reopen. Keep the full engine source build separate until the Apple Silicon pipeline succeeds.
