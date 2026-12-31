# Madar 2.0.1 (201) · iPhone development build

Madar is an independent, modified distribution. Blender Foundation does not sponsor or endorse it. Blender is copyright its contributors. Preserve all upstream notices and licenses. See the accompanying GNU GPL texts and individual SPDX statements.

The bundled Blender 5.2.0 iOS port comes from ReiAyanami0/Blender-IOS. The mobile host retains the original GHOST Metal viewport and embedded Python event loop. This build updates the linked libraries, disables the unavailable image filter, removes its runtime and unused OSL libraries, changes app metadata and assets, and adds MadarKit, project scripts, and an editable scene. The unavailable feature reports zero supported devices. No denoising is provided. The iPhone implementation is experimental.

* [Previous beta source, tests and rebuild instructions](https://github.com/ttheflowpodcast-afk/Blender-iPhone/tree/madar-2.0-beta.1)
* [Community source and build files](https://github.com/ReiAyanami0/Blender-IOS/releases/download/source/Blender-source.tar.xz)
* [Upstream build repository](https://github.com/ReiAyanami0/Blender-IOS)
* [Blender source, component notices and licenses](https://projects.blender.org/blender/blender/src/tag/v5.2.0/doc/license)
* [iOS library tree](https://projects.blender.org/blender/lib-ios_arm64/src/commit/393201c7c8525941553f6a96e19b909d6b3bfc4f)

Use the exact archives pinned in Engine.json. The corresponding tools, library pins and changes are in Madar/Engine.lock.json, Madar/Kit, Madar/Engine, Madar/App and native. Read the documentation before installing. Back up project files. The app requires local signing including its framework and bundled libraries.
