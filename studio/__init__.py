"""iPhone Studio's trusted Blender startup package."""
def register():
    from . import runtime
    runtime.register()

def unregister():
    from . import runtime
    runtime.unregister()
