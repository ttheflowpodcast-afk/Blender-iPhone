import _phone_studio as module
import ctypes as c
bridge=c.CDLL(module.__file__)
bridge.studio_send.restype=c.c_uint64
token=bridge.studio_send(b'{"op":"inspect"}')
assert module.receive()==(token,'{"op":"inspect"}')
assert not module.cancelled(token)
assert module.complete(token,'{"active":"Cube"}')
buf=c.create_string_buffer(128)
assert bridge.studio_read(token,buf,len(buf))>0 and buf.value==b'{"active":"Cube"}'
