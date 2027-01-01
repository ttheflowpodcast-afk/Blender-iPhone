import json
from concurrent.futures import ThreadPoolExecutor
from . import documents as io
import errno

def public_error(exc):
    if isinstance(exc, FileNotFoundError): return 'missingFile'
    if isinstance(exc, PermissionError): return 'permission'
    if isinstance(exc, FileExistsError): return 'conflict'
    if isinstance(exc, InterruptedError): return 'cancelled'
    if isinstance(exc, OSError) and (exc.errno==errno.ENOSPC or str(exc) in ('space','Insufficient free space')):
        return 'space'
    if isinstance(exc, ValueError) and str(exc) in {
        'busy','camera','lockedCamera','cancelled','invalid','outside','newer','incomplete','conflict','gesture',
        'range','select','storage','stale','unsaved','unavailable','render','metal','model','unsupported',
        'mesh','key','linked','occupied','mode','material','shape','invalidMap','noDevice','notBuilt','dataMap','limit','read'}:
        return str(exc)
    return 'failed'

import bpy
import _phone_studio as bridge
from .session import Session, fullscreen

session=Session()
pending=None
worker=None
transfer=None
stage="idle"


def tick():
    global pending, worker, transfer, stage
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
            if any(r.type in ('HEADER','TOOL_HEADER','TOOLS','UI','ASSET_SHELF')
                   and r.height>1 and r.width>1 for r in area.regions):
                fullscreen(ctx)
                area.tag_redraw()
                return .016
            if transfer is not None:
                if not transfer.done():
                    return .04
                done,transfer=transfer,None
                pending=pending[0],dict(projects=done.result())
            if pending is None:
                item=bridge.receive()
                if not item:
                    if not session.drag and not session.tracking:
                        session.gateway.studio.pump(session,ctx,session.gateway.target)
                    return .016
                token,raw=item
                pending=(token,{})
                cmd=json.loads(raw)
                stage=cmd.get('op') if cmd.get('op') in ('open','save','import','inspect','new','saveRecovery','dataMap') else 'edit'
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
                if session.initial or cmd['op'] in ('undo','redo','chatEdit'):
                    return .04
            token,extra=pending
            reply=session.snapshot(ctx)
            reply.update(extra)
            bridge.complete(token,json.dumps(reply,ensure_ascii=False,allow_nan=False))
            pending=None
    except Exception as exc:
        print("Madar", stage, type(exc).__name__,
              getattr(exc, 'errno', None), public_error(exc), flush=True)
        if pending:
            bridge.complete(pending[0],json.dumps(dict(error=public_error(exc),rev=session.epoch)))
            pending=None
        return .05
    return .008


def register():
    bpy.context.preferences.view.show_splash=False
    bpy.context.preferences.filepaths.use_scripts_auto_execute=False
    if not bpy.app.timers.is_registered(tick):
        bpy.app.timers.register(tick,first_interval=0.0,persistent=True)


def unregister():
    if worker:
        worker.shutdown(wait=True,cancel_futures=True)
    if bpy.app.timers.is_registered(tick):
        bpy.app.timers.unregister(tick)
