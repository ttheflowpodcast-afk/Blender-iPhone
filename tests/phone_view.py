"""Real Blender GUI, driven by the same native queue as the phone."""
import bpy
import ctypes
import json
import os
import sys
import traceback
from pathlib import Path

sys.path[:0] = [str(Path.cwd() / 'build'), str(Path.cwd())]
import _phone_studio
from studio import runtime

assert bpy.app.version == (5, 3, 1)
assert bpy.app.build_hash.startswith(b'6dba84d904e6')
lib = ctypes.CDLL(_phone_studio.__file__)
lib.studio_send.restype = ctypes.c_uint64


def call(op, **props):
    cmd = dict(op=op, rev=runtime.revision, **props)
    token = lib.studio_send(json.dumps(cmd).encode())
    runtime.tick()
    buf = ctypes.create_string_buffer(1048577)
    assert lib.studio_read(token, buf, len(buf)) > 0, cmd
    reply = json.loads(buf.value)
    assert 'error' not in reply, (cmd, reply)
    return reply


def check():
    global stage, attempts
    try:
        attempts += 1
        assert attempts < 40, 'Viewport never became ready'
        if not call('ready')['ready']:
            return .15
        if stage == 0:
            print('VIEW', bpy.context.window.width, bpy.context.window.height, flush=True)
            assert call('pick', x=.5, y=.5)['active'] == 'Cube'
            call('orbit', x=52, y=28)
            call('zoom', scale=1.5)
            call('pan', x=7, y=-6)
            call('viewCamera')
            call('aspect')
            assert bpy.context.scene.render.resolution_y == 1920
            call('aspect')
            assert bpy.context.scene.render.resolution_x == 1920
            call('aspect')
            call('viewCamera')
            call('move', axis='Z', value=.5)
            call('key')
            call('save')
            stage = 1
        elif stage == 1:
            call('open', name=call('list')['projects'][0])
            stage = 2
        elif stage == 2:
            assert bpy.data.objects['Cube'].location.z == .5
            assert bpy.context.screen.show_fullscreen
            assert not bpy.context.preferences.filepaths.use_scripts_auto_execute
            call('new')
            stage = 3
        elif stage == 3:
            assert bpy.context.screen.show_fullscreen
            assert bpy.data.objects['Cube'].location.z == 0
            assert not bpy.data.filepath
            print('PHONE_VIEW_PASS', flush=True)
            os._exit(0)
        return .45
    except Exception:
        traceback.print_exc()
        os._exit(1)


stage = attempts = 0
bpy.context.preferences.view.show_splash = False
runtime.register()
bpy.app.timers.register(check, first_interval=.4, persistent=True)
