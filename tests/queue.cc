#include "../native/Queue.cc"
#include <cassert>
#include <thread>
int main() {
  assert(!studio_send(nullptr));
  for(int i=0;i<8;i++) assert(studio_send("move"));
  assert(!studio_send("overflow"));
  char buf[64];
  studio_cancel(2);
  assert(studio_read(2,buf,64)>0 && strstr(buf,"Cancelled"));
  auto m = studio_next();
  assert(!studio_next().id);
  std::thread worker([=]{studio_cancel(m.id);});
  worker.join();
  assert(studio_stopped(m.id));
  assert(!studio_finish(9,"stale") && studio_finish(m.id,"stopped"));
  assert(studio_read(m.id,buf,3)==-8 && studio_read(m.id,buf,64)==8);
  for(int i=3;i<=8;i++) {
    assert(studio_next().id==uint64_t(i));
    assert(studio_finish(i,"ok"));
    assert(studio_read(i,buf,64)==3);
  }
  assert(!studio_next().id);
}
