# Madar 202 tool map

The JSON companion contains the exact input schemas, enums, ranges, annotations and examples. Run python3 Madar/Tools/tool_reference.py to regenerate both files from Engine/registry.py. Each row goes through gateway.py in the Blender timer. Read structuredContent and check isError before using any result. Parameter and method errors are JSON-RPC errors. A write normally includes a fresh scene summary and target. Renders and Studio jobs include their own job and status. No job identifier is a path.

Use the new target from madar_scene_get on every independent edit. Replace sentinel IDs and hashes with live values from prior replies. Replace uid with a current object UID. Generate a new operationID once per intent and retain it on a retry of exactly the same request. Check madar_operation_status after transport ambiguity. A different client or project must never retry the prior operation. A preview URI comes from previews, a graph digest from comfy_workflows, a plan ID from plan_preview and a local asset ID from comfy_results.

The MCP fixture column identifies a subset exercised by Tests/MCP/client.py, loss.py or casablanca.py in addition to schema validation. A schema result alone covers example shape and extra-key rejection. Blender undo applies to the edit, never to files or transfers. The actual operator and mode determine the available stack. The desk and device verification report lists the narrower device scope.

| Tool | Permission | Handler | Undo | Test | Operation | Example arguments |
|---|---|---|---|---|---|---|
| madar_scene_get | read | gateway.py | — | MCP fixture | Scene summary and opaque edit target. | `{}` |
| madar_capabilities | read | gateway.py | — | schema | Registered render engines and limits. | `{}` |
| madar_scene_check | read | gateway.py | — | schema | Resource warnings and estimated framing. | `{}` |
| madar_selection_get | read | gateway.py | — | schema | Active selection IDs and types. | `{}` |
| madar_timeline_get | read | gateway.py | — | MCP fixture | FPS, range and shot markers. | `{}` |
| madar_objects_list | read | gateway.py | — | schema | Page of at most 32 objects, starting at offset 0. | `{"offset":0}` |
| madar_operation_status | read | gateway.py | — | MCP fixture | Look up a write before retrying. | `{"operationID":"example_202"}` |
| madar_preview | preview | actions.py | — | MCP fixture | Render 320px PNG via Cycles CPU, one sample. Shares a thumbnail. | `{"target":"00000000000000000000000000000000","operationID":"example_202"}` |
| madar_light_set | edit | actions.py | Blender | MCP fixture | Create warm light behind selection, energy in W (Sun in W/m²). | `{"target":"00000000000000000000000000000000","operationID":"example_202","kind":"SUN","watts":350}` |
| madar_material_set | edit | actions.py | Blender | schema | Principled roughness, metallic and linear RGB on an independent material copy. | `{"target":"00000000000000000000000000000000","operationID":"example_202","roughness":0.42,"metallic":0,"r":0.05,"g":0.2,"b":0.65}` |
| madar_object_create | edit | actions.py | Blender | MCP fixture | Create and select a primitive in metres. | `{"target":"00000000000000000000000000000000","operationID":"example_202","kind":"cube"}` |
| madar_object_select | edit | actions.py | — | schema | Select an object by session UID. | `{"target":"00000000000000000000000000000000","operationID":"example_202","uid":1}` |
| madar_transform | edit | actions.py | Blender | schema | World translation in metres, rotation in degrees or positive scale factor. | `{"target":"00000000000000000000000000000000","operationID":"example_202","tool":"move","axis":"X","value":1}` |
| madar_duplicate | edit | actions.py | Blender | schema | Duplicate only the active object, optionally sharing geometry. | `{"target":"00000000000000000000000000000000","operationID":"example_202","linked":false}` |
| madar_delete | delete | actions.py | Blender | schema | Delete only the active local object. | `{"target":"00000000000000000000000000000000","operationID":"example_202"}` |
| madar_collection | edit | actions.py | Blender | schema | Link the active object to a new collection. | `{"target":"00000000000000000000000000000000","operationID":"example_202","label":"Shot 1"}` |
| madar_modifier | edit | actions.py | Blender | schema | Add a bounded modifier to a mesh. | `{"target":"00000000000000000000000000000000","operationID":"example_202","kind":"BEVEL","copies":4}` |
| madar_mesh_edit | edit | actions.py | — | schema | Change the edit mode selection or mesh. | `{"target":"00000000000000000000000000000000","operationID":"example_202","kind":"enter"}` |
| madar_world | edit | actions.py | Blender | schema | Set background color in a copy of the world. | `{"target":"00000000000000000000000000000000","operationID":"example_202","strength":1,"r":0.05,"g":0.2,"b":0.65}` |
| madar_camera_set | edit | actions.py | Blender | schema | Set lens (mm) and focus distance (m) or create a camera framing the selection. | `{"target":"00000000000000000000000000000000","operationID":"example_202","create":false,"lens":50,"focus":4}` |
| madar_camera_path | edit | actions.py | Blender | schema | Dolly towards the subject without overwriting camera keys. | `{"target":"00000000000000000000000000000000","operationID":"example_202","seconds":3}` |
| madar_timeline_set | edit | actions.py | Blender | schema | Set range and integer frame rate. | `{"target":"00000000000000000000000000000000","operationID":"example_202","first":1,"last":12,"fps":24}` |
| madar_shot_markers | edit | actions.py | Blender | schema | Add shot markers at distinct unoccupied frames. | `{"target":"00000000000000000000000000000000","operationID":"example_202","frames":[1,97]}` |
| madar_keyframes | edit | actions.py | Blender | schema | Insert transform keys at the current frame. | `{"target":"00000000000000000000000000000000","operationID":"example_202"}` |
| madar_animation_curves | edit | actions.py | Blender | schema | Change interpolation on the active object at the current frame. | `{"target":"00000000000000000000000000000000","operationID":"example_202","kind":"LINEAR"}` |
| madar_shape_key | edit | actions.py | Blender | schema | Key an existing non-basis shape by index. | `{"target":"00000000000000000000000000000000","operationID":"example_202","index":1,"value":1}` |
| madar_bone_pose | edit | actions.py | Blender | schema | Key a local pose bone by index with an XYZ Euler rotation in degrees. | `{"target":"00000000000000000000000000000000","operationID":"example_202","index":0,"x":0,"y":0,"z":0}` |
| madar_render_configure | edit | actions.py | Blender | schema | Apply a registered render engine and sample count. | `{"target":"00000000000000000000000000000000","operationID":"example_202","engine":"CYCLES","samples":1}` |
| madar_project_save_copy | save | gateway.py | — | MCP fixture | Save a new .blend alongside this project. Never overwrite. | `{"target":"00000000000000000000000000000000","operationID":"example_202","title":"Review202"}` |
| madar_project_export | export | gateway.py | — | schema | Build a local ZIP. No project bytes are sent. | `{"target":"00000000000000000000000000000000","operationID":"example_202"}` |
| madar_plan_preview | preview | gateway.py | — | MCP fixture | Review 1–3 unique actions. Warm W, dolly seconds, roughness %. Two CPU preview frames. | `{"target":"00000000000000000000000000000000","operationID":"example_202","steps":[{"action":"warm","amount":350},{"action":"dolly","amount":3}]}` |
| madar_plan_apply | edit | gateway.py | Blender | MCP fixture | Commit an approved, unchanged plan once. | `{"target":"00000000000000000000000000000000","operationID":"example_202","plan":"33333333333333333333333333333333"}` |
| madar_undo | edit | actions.py | — | MCP fixture | Undo last Blender operation. | `{"target":"00000000000000000000000000000000","operationID":"example_202"}` |
| madar_redo | edit | actions.py | — | MCP fixture | Redo last Blender operation. | `{"target":"00000000000000000000000000000000","operationID":"example_202"}` |
| madar_casablanca_layout | edit | actions.py | Blender | MCP fixture | Build a 30 second proxy animation on a fresh factory scene only. | `{"target":"00000000000000000000000000000000","operationID":"example_202"}` |
| madar_frame_set | edit | actions.py | — | MCP fixture | Seek to an existing frame. | `{"target":"00000000000000000000000000000000","operationID":"example_202","frame":1}` |
| madar_render_start | render | jobs.py | — | MCP fixture | Queue up to 120 local frames, Cycles CPU. Width 320/480/720/1080 px. No image sharing. | `{"target":"00000000000000000000000000000000","operationID":"example_202","first":1,"last":12,"width":320,"samples":1}` |
| madar_job_status | read | jobs.py | — | MCP fixture | Read the progress of your own render only. Completed frame numbers, not files. | `{"job":"11111111111111111111111111111111"}` |
| madar_job_cancel | render | jobs.py | — | MCP fixture | Pause only your own job after the current frame. Keep completed frames. | `{"target":"00000000000000000000000000000000","operationID":"example_202","job":"11111111111111111111111111111111"}` |
| madar_job_resume | render | jobs.py | — | MCP fixture | Recheck your completed PNGs and resume missing frames in the same scene. | `{"target":"00000000000000000000000000000000","operationID":"example_202","job":"11111111111111111111111111111111"}` |
| madar_models_list | read | gateway.py | — | schema | Supported local model formats. Does not download or activate anything. | `{}` |
| madar_ai_suggest | read | gateway.py | — | schema | Suggest a bounded review template without loading a model. | `{"goal":"warm"}` |
| madar_comfy_capabilities | read | studio.py | — | MCP fixture | MCP exposes only the offline, no-model studio subset. Server selection stays on the phone. | `{}` |
| madar_comfy_workflows | read | studio.py | — | MCP fixture | Reviewed local workflows and graph fingerprints. | `{}` |
| madar_comfy_validate | read | studio.py | — | MCP fixture | Check a local template fingerprint and a recent preview reference. | `{"template":"pass","graph":"4444444444444444444444444444444444444444444444444444444444444444","asset":"madar://preview/22222222222222222222222222222222"}` |
| madar_comfy_submit | studio | studio.py | — | MCP fixture | Save an approved preview via local LoadImage → SaveImage. No network, no generation charge. | `{"target":"00000000000000000000000000000000","operationID":"example_202","template":"pass","graph":"4444444444444444444444444444444444444444444444444444444444444444","asset":"madar://preview/22222222222222222222222222222222"}` |
| madar_comfy_status | read | studio.py | — | MCP fixture | Status of a local studio job for this client and scene. | `{"job":"11111111111111111111111111111111"}` |
| madar_comfy_cancel | studio | studio.py | — | MCP fixture | Cancel only a pending local studio job. Completed assets remain unchanged. | `{"target":"00000000000000000000000000000000","operationID":"example_202","job":"11111111111111111111111111111111"}` |
| madar_comfy_results | read | studio.py | — | MCP fixture | Local result reference and checksum. Does not send the image. | `{"job":"11111111111111111111111111111111"}` |
| madar_comfy_apply | edit | studio.py | Blender | MCP fixture | Apply only an approved studio image as sRGB base color on a material copy. | `{"target":"00000000000000000000000000000000","operationID":"example_202","job":"11111111111111111111111111111111","asset":"22222222222222222222222222222222"}` |
