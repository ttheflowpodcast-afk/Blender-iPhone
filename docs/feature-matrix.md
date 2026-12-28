# Coverage ledger

Reference population is the 2,560 operator names enumerated in a factory background session of Blender 5.3.1 for Linux, recorded in [operators.json](../evidence/operators.json). The count includes context-specific operators. Runtime enumeration cannot establish interactive availability. Editor directory inventory, including space_project, lives in [blender.lock.json](../blender.lock.json). **Phone verified 0 / 2,560**. No iOS source below is compiled or linked yet. Touch paths are implemented drafts unless marked planned. Every row requires a real phone check. Preserve the original for desktop fallback.

| Domain | Route | Engine evidence | Device limit and next check |
|---|---|---|---|
| Project manager, scenes, recovery | Projects → new, import, local copies, save, share | Desktop ZIP round trip and three .blend entries including library | Add autosave recovery, progress and download state. Compare 5.3 Project editor with 5.1 |
| Outliner, collections, properties, assets, link, append, override | Scene → objects, missing names. Full hierarchy planned | Linked material survived relocation | 256 displayed objects. Add paging, collection tree and relink preview |
| Object mode, transforms, selection, hide, snap | Scene → axis, numeric offset, whole units. Tools → hide | Custom undoable Blender operator exercised | Verify GHOST tap, pan, pinch, gizmo precedence and mouse |
| Mesh edit and modifiers | Tools → edit, subdivide | 26 vertices after subdivision, bevel in render | Add selection filters and modifier inspector |
| Curves, text, constraints, sculpt, texture paint, vertex paint, weights, UV, baking, Grease Pencil | Dedicated modes planned | Operator inventory only | Brush latency, undo budget and UV panel |
| Materials, lights, World, HDRI | Scene → material tint, other settings planned | Principled color and light verified in CPU scene | Preserve multi-material assignments during future per-slot edits |
| Shader nodes, Geometry Nodes, compositor | Search, focus, link planned | Engine inventory | Port touch targets and preview throttling |
| Armatures, pose, shape keys, drivers, motion tracking, camera solving | Planned | Engine inventory | Avoid auto scripts, test rig dependencies |
| Timeline, Dope Sheet, Graph, NLA | Scene → frame 1–250, insert position key | Desktop location at frame 24 after reopen | Dockable timeline and interpolation UI pending |
| Virtual camera | Scene → record take | Relative transforms, smoothing code, rotation and gap tests, duplicate camera keys | ARKit / Core Motion authorization, recenter, raycast and drift pending |
| Hair, particles, cloth, rigid bodies, fluids, smoke, simulation caches | Planned | Inventory only | Estimate storage, bake cancellation, proxy budgets |
| Workbench / EEVEE | Upstream viewport | No Apple rendering result | Check Metal shaders, memory, colors and frame pacing separately |
| Cycles CPU | Tools → render preview | Desktop PNG tests | Synchronous engine call. Move to cancelable render job before device use |
| Cycles Metal | Disabled in device script | No kernel validation | Check GPU family, BVH and ray tracing parity |
| Passes, view layers, color management | Planned | AgX desktop reference | Validate OCIO resources and linear HDR |
| Video sequencer, audio | Planned | Desktop inventory | Audaspace disabled upstream. Review FFmpeg codecs |
| Text, console, addons, CPython | Trusted startup module | Embedded bpy, mathutils, operators and C++ extension tested on Linux | Verify signed iOS modules, no imported scripts |
| Core ML, MetalFX | Planned, off | CPU denoising and bicubic baselines | License and test an appropriate model before enabling. No ANE or energy claims |
| MCP | Separate read-only stdio tool | Snapshot tests, Arabic fixed proposal | No live connection. Add pairing, revocation and explicit approval before edits |

## File tests
The [nine export/import results](../evidence/formats.json) use a factory mesh, a fresh empty scene and a nonempty vertex check. They certify neither materials nor animation fidelity. The iPhone picker exposes ZIP and .blend only. Verify units, orientation, texture paths and keyframes per format before enabling any additional import route.

| Format | Linux export | Linux import | Next gate |
|---|---|---|---|
| GLB, glTF | Pass | Pass | Bundled io_scene_gltf2, textures and Draco |
| FBX | Pass | Pass | Add-on exporter and native importer axes |
| OBJ, PLY, STL | Pass | Pass | Unit scale and vertex color |
| USD, USDZ | Pass | Pass | USD disabled in ios branch |
| Alembic | One frame | Pass | Cache playback |
| SVG | Unchecked | Unchecked | Grease Pencil |
| OpenEXR, HDR, JPEG | Unchecked | Unchecked | IO libraries, scene linear data |
| PNG | Rendered | Image references relocated | Alpha and ICC |
| Audio, video | Unchecked | Unchecked | Container and codec support |
