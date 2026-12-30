import json
from concurrent.futures import ThreadPoolExecutor
from . import documents as io
import traceback
import bpy
import _phone_studio as bridge
from .session import Session, fullscreen

session=Session()
pending=None
worker=None
transfer=None


def tick():
    global pending, worker, transfer
    try:
        ctx=bpy.context
        if not ctx.window_manager.windows:
            return .1
        window=ctx.window_manager.windows[0]
        area=next((a for a in window.screen.areas if a.type=='VIEW_3D'),None)
        if not area:
            return .1
        region=next((r for r in area.regions if r.type=='WINDOW'),None)
        if not region:
            return .1
        with ctx.temp_override(window=window,area=area,region=region):
            if session.initial:
                fullscreen(ctx)
                session.initial=False
                return .08
            if not ctx.screen.show_fullscreen:
                session.initial=True
                return .1
            if transfer is not None:
                if not transfer.done():
                    return .04
                done,transfer=transfer,None
                pending=pending[0],dict(projects=done.result())
            if pending is None:
                item=bridge.receive()
                if not item:
                    return .016
                token,raw=item
                pending=(token,{})
                cmd=json.loads(raw)
                if bridge.cancelled(token):
                    raise ValueError("cancelled")
                if cmd['op']=='import':
                    if cmd.get('rev')!=session.epoch or session.dirty:
                        raise ValueError("stale")
                    if worker is None:
                        worker=ThreadPoolExecutor(max_workers=1)
                    transfer=worker.submit(io.import_copy,cmd['name'],lambda: bridge.cancelled(token))
                    return .04
                result=session.apply(ctx,cmd)
                pending=token,result
                if session.initial or cmd['op'] in ('undo','redo'):
                    return .04
            token,extra=pending
            reply=session.snapshot(ctx)
            reply.update(extra)
            bridge.complete(token,json.dumps(reply,ensure_ascii=False,allow_nan=False))
            pending=None
    except Exception as exc:
        if not isinstance(exc, ValueError):
            traceback.print_exc()
        if pending:
            bridge.complete(pending[0],json.dumps(dict(error=str(exc)[:160],rev=session.epoch)))
            pending=None
        return .05
    return .008


def register():
    bpy.context.preferences.view.show_splash=False
    bpy.context.preferences.filepaths.use_scripts_auto_execute=False
    bpy.app.timers.register(tick,first_interval=.15,persistent=True)


def unregister():
    if worker:
        worker.shutdown(wait=True,cancel_futures=True)
    if bpy.app.timers.is_registered(tick):
        bpy.app.timers.unregister(tick)
