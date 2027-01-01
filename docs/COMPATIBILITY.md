## Madar 2.0.4 · Beta 5 (204)

[Arabic walkthrough](Madar-204-ar.md) · [Build, evidence and open checks](Madar-204-verification.md)

[Unsigned iPhone IPA](../IPA/) · [Build and Blender tests](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/53126991051) · [Release validation](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/53127899888)

Xcode 26.6 compiled and linked MadarKit for arm64 iPhoneOS and checked Swift against the simulator SDK. The app has no startup download or bundled weights. Ad-hoc signing and strict verification passed on a disposable copy including all 18 dylibs, llama and MadarKit. Personal provisioning, physical iPhone, LiveContainer, account sign-in and live inference tests remain open.

| Current route | Linux result | Apple status |
|---|---|---|
| Guest paths and fullscreen viewport | Repeated reopen, save and before/after pixel check passed | First frame, Files, gestures and LiveContainer pending |
| Local depth, labels and masks | Three asset transfers and independent CPU reference graphs passed. PNG16 depth packed and reopened | [Mac CPU compile, inference and reopen passed](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/52954665167). iPhone accuracy, resume, offline lifecycle and ANE pending |
| ChatGPT editing | 42 actions on test scenes and MP4 frame checks | Live account, phone UI and hardware video encoding pending |
| Local assistant | Command validation, temporary light, undo passed | Foundation Models availability and language support pending |
| Cycles, Workbench and EEVEE | Registered engines produced nonempty stills. Explicit unsupported Metal rejected | Device kernel, UI, GPU and codec traces pending |

---

# Madar compatibility

The intended device is iPhone 16e with iOS 26.0 or newer. The [arm64 IPA](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/53126991051) passed packaging checks with the prebuilt community engine. Simulator and device validation remain pending. **Host** below means the desktop Blender 5.2.0 event loop on Linux with the Swift model and native queue. **Source** means the relevant implementation is present but awaits the listed integration check. **Open** means no working path is claimed.

| Area and phone surface | Engine or system path | Evidence | Open work |
|---|---|---|---|
| Home, Library, Assets | SwiftUI tabs, local copies, Kora, covers, recents, favorites, sharing | Source in Library.swift and Madar.swift. Host opens Kora in event_loop.py | Files providers and cloud conflicts, folders, visual approval |
| Documents | wm.open_mainfile, save_as_mainfile, ZIP, atomic replacement, recovery | Host in event_loop.py, reopen.py, extra.py, Storage.py, test_projects.py | Linked collections, full relinking, first unsaved project recovery, compressed future versions |
| Viewport | GHOST MTKView, full VIEW_3D, evaluated ray cast, overlay | Host tests normalized pick and camera bounds in event_loop.py and extra.py | Metal, first frame, actual taps, multi-touch and hardware shortcuts |
| Object mode | Matrix transforms, local or world axis, undo, cancel, number entry | Host in extra.py, event_loop.py, Units.swift | Hierarchy edge cases, multi-object transforms, surface and vertex snapping |
| Edit mesh | Native select, bevel, extrude, inset, subdivide, weld, normals, unwrap | Host tested bevel topology, undo and redo in extra.py. Other tools have source | Loop cut, knife, advanced UV and loop selection |
| Modifiers | Subdivision, mirror, bevel, solidify, array, boolean, stack commands | Host tested subdivision and undo in extra.py | All modifier parameters, missing operands and device previews |
| Materials and shader nodes | Principled BSDF, socket discovery, links, noise and color ramp | Host in extra.py, including material and link undo and persistence | General node graph editing, texture management, Geometry Nodes and compositor editors |
| Lights and camera | Light primitives, power, lens and framing camera | Host checks camera fit in reopen.py and bounds in extra.py | Lighting presets, HDRI, focus controls, depth of field |
| Motion | Core Motion, ARKit, sample math, take to camera Action | Source for sensors. Host synthetic tracks in motion.py and extra.py | Real 10 s take, preview, denied camera permission, rebase without jumping, drift and horizon lock |
| Timeline | Key insertion, F-curve retiming, interpolation and scrubbing | Host in extra.py | Complex actions, pose, IK, skinning, shape keys and NLA |
| Output | CPU Cycles PNG, resumable frames, silent MP4 | Host in extra.py and sequence.py. AVAssetWriter has source | Phone codecs and color charts, EEVEE and Metal render probes, process restart, within-frame cancellation, 4K |
| Performance | Small, medium and stepped pressure fixtures | Host I/O sample in bench.py | Release phone traces, memory and temperature adaptation, 60/30 fps targets |
| Other authoring | Sculpt, brushes, weights, painting, Grease Pencil, cloth, physics, particles, hair and volumes | Open | No phone tools validated |
| Interchange | Native blend and ZIP | Host in test_projects.py and event_loop.py | glTF, GLB, OBJ, EXR, FBX, USD and other importers |
| Accessibility | Arabic and English string catalog, haptics toggle, native controls, Reduce Motion and transparency paths | Source in App and MadarUITests.swift | Incomplete translations, VoiceOver and reachability, larger text, RTL layout, hands, both themes and orientations |

Payloads are capped at 1 MiB per bridge message. The inspector currently lists up to 512 objects, 128 materials, 96 animation tracks, 512 key times per track and 64 nodes of the active shader. The scene itself stays in Blender. Archive limits include 4096 entries, 2 GiB expanded, 64 path segments and a compression ratio of 250. Phone memory safety below these limits remains unproven. The export panel caps video at 1800 frames. A still render runs to completion before a cancellation can take effect. Resume state is currently tied to the active job.
