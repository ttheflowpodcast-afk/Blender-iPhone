"""Built-in Madar startup. All RNA references stay on Blender's event loop."""
def register():
    from . import runtime
    runtime.register()


def unregister():
    from . import runtime
    runtime.unregister()
