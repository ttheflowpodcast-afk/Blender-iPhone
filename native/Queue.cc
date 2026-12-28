#include "Studio.h"
#include <mutex>
#include <cstring>
#include <string>
#include <deque>

namespace {
struct Message {
  uint64_t id;
  std::string payload;
};
std::mutex gate;
uint64_t sequence = 0, active = 0;
bool stopped = false;
std::deque<Message> waiting, replies;
}
extern "C" uint64_t studio_send(const char *json) {
  std::lock_guard<std::mutex> lock(gate);
  if (!json || std::strlen(json) > 1048576 || waiting.size()+replies.size()+(active!=0) >= 8) return 0;
  waiting.push_back({++sequence,json});
  return sequence;
}
extern "C" void studio_cancel(uint64_t id) {
  std::lock_guard<std::mutex> lock(gate);
  if (active == id) stopped = true;
  for (auto it = waiting.begin(); it != waiting.end(); ++it) {
    if (it->id == id) {
      replies.push_back({id,"{\"error\":\"Cancelled\"}"});
      waiting.erase(it);
      break;
    }
  }
}
extern "C" int studio_read(uint64_t id, char *buffer, int capacity) {
  std::lock_guard<std::mutex> lock(gate);
  for (auto it = replies.begin(); it != replies.end(); ++it) {
    if (it->id != id) continue;
    int n = int(it->payload.size())+1;
    if (!buffer || capacity < n) return -n;
    std::memcpy(buffer,it->payload.c_str(),n);
    replies.erase(it);
    return n;
  }
  return 0;
}
static Message studio_next() {
  std::lock_guard<std::mutex> lock(gate);
  if (active || waiting.empty()) return {0,""};
  auto m = std::move(waiting.front());
  waiting.pop_front();
  active = m.id;
  stopped = false;
  return m;
}
static bool studio_stopped(uint64_t id) {
  std::lock_guard<std::mutex> lock(gate);
  return active != id || stopped;
}
static bool studio_finish(uint64_t id, const char *reply) {
  std::lock_guard<std::mutex> lock(gate);
  if (!active || id != active) return false;
  replies.push_back({id,std::strlen(reply) > 1048576 ? "{\"error\":\"Reply limit\"}" : reply});
  active = 0;
  return true;
}
