"""Blender must discover the package and service native requests on its own."""
import ctypes
import json
import os
import sys
import time
import traceback

import bpy

assert bpy.app.version == (5, 3, 1)
assert bpy.app.build_hash.startswith(b'6dba84d904e6')
assert not bpy.context.preferences.filepaths.use_scripts_auto_execute
runtime = sys.modules['phone_studio.runtime']
assert bpy.app.timers.is_registered(runtime.tick)
lib = ctypes.CDLL(sys.modules['_phone_studio'].__file__)
lib.studio_send.restype = ctypes.c_uint64
lib.studio_read.argtypes = (ctypes.c_uint64, ctypes.c_char_p, ctypes.c_int)
revision = 0


def call(op, **props):
    global revision
    cmd = dict(op=op, rev=revision, **props)
    token = lib.studio_send(json.dumps(cmd).encode())
    assert token, cmd
    buf = ctypes.create_string_buffer(1048577)
    deadline = time.monotonic() + 20
    while True:
        yield .02
        count = lib.studio_read(token, buf, len(buf))
        if count:
            assert count > 0, (cmd, count)
            break
        if time.monotonic() >= deadline:
            raise TimeoutError(cmd)
    reply = json.loads(buf.value)
    assert 'error' not in reply, (cmd, reply)
    revision = reply['rev']
    return reply


def wait_for_scene():
    deadline = time.monotonic() + 20
    while not (yield from call('ready'))['ready']:
        if time.monotonic() >= deadline:
            raise TimeoutError('Viewport never became ready')
        yield .1
    assert bpy.context.screen.show_fullscreen
    assert not bpy.context.preferences.filepaths.use_scripts_auto_execute
    assert not bpy.context.preferences.view.show_splash


def scenario():
    yield from wait_for_scene()
    print('STARTUP_PASS', flush=True)
    print('VIEW', bpy.context.window.width, bpy.context.window.height, flush=True)
    assert (yield from call('pick', x=.5, y=.5))['active'] == 'Cube'
    yield from call('orbit', x=52, y=28)
    yield from call('zoom', scale=1.5)
    yield from call('pan', x=7, y=-6)
    yield from call('viewCamera')
    yield from call('aspect')
    assert bpy.context.scene.render.resolution_y == 1920
    yield from call('aspect')
    assert bpy.context.scene.render.resolution_x == 1920
    yield from call('aspect')
    yield from call('viewCamera')
    yield from call('move', axis='Z', value=.5)
    yield from call('key')
    yield from call('save')
    project = (yield from call('list'))['projects'][0]
    yield from call('open', name=project)
    assert revision == 1
    yield from wait_for_scene()
    assert bpy.data.objects['Cube'].location.z == .5
    yield from call('new')
    assert revision == 2
    yield from wait_for_scene()
    assert bpy.data.objects['Cube'].location.z == 0
    assert not bpy.data.filepath


steps = scenario()


def check():
    try:
        return next(steps)
    except StopIteration:
        print('PHONE_VIEW_PASS', flush=True)
        os._exit(0)
    except Exception:
        traceback.print_exc()
        os._exit(1)


bpy.app.timers.register(check, first_interval=.4, persistent=True)
