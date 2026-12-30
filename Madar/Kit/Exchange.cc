// The same single-owner C++ queue used by the built-in CPython module.
#include "../../native/Queue.cc"
extern "C" uint64_t madar_next(char *buffer, size_t capacity) {
  if (!buffer || capacity < 1048577) return 0;
  Message msg=studio_next();
  if (!msg.id) return 0;
  std::memcpy(buffer,msg.payload.c_str(),msg.payload.size()+1);
  return msg.id;
}
extern "C" int madar_stopped(uint64_t id) {return studio_stopped(id);}
extern "C" int madar_finish(uint64_t id,const char *value) {
  return value && studio_finish(id,value);
}
