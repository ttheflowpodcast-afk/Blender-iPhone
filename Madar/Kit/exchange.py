"""Access only the native code shipped and linked in this application."""
import ctypes as c
from pathlib import Path

bundle=next(p for p in Path(__file__).resolve().parents if p.suffix=='.app')
location=bundle/'Frameworks/MadarKit.framework/MadarKit'
library=c.CDLL(str(location))
library.madar_install.argtypes=[]
library.madar_install.restype=c.c_int
library.madar_next.argtypes=[c.c_char_p,c.c_size_t]
library.madar_next.restype=c.c_uint64
library.madar_stopped.argtypes=[c.c_uint64]
library.madar_stopped.restype=c.c_int
library.madar_finish.argtypes=[c.c_uint64,c.c_char_p]
library.madar_finish.restype=c.c_int
buffer=c.create_string_buffer(1048577)
attached=False

def attach():
    global attached
    if not attached:
        attached=bool(library.madar_install())
    return attached

def receive():
    token=library.madar_next(buffer,len(buffer))
    if token:
        return token,buffer.value.decode('utf-8')

def cancelled(token):
    return bool(library.madar_stopped(token))

def complete(token,result):
    return bool(library.madar_finish(token,result.encode('utf-8')))
