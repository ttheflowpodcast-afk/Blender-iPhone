#include "../../native/Studio.h"
#define OPENSSL_SUPPRESS_DEPRECATED
#include <openssl/sha.h>
#include <zlib.h>

static inline size_t madar_inflate(void *out, size_t out_size, const void *in, size_t n) {
  z_stream s = {0};
  s.next_in = (Bytef *)in;
  s.avail_in = n;
  s.next_out = out;
  s.avail_out = out_size;
  if (inflateInit2(&s, -MAX_WBITS) != Z_OK) return 0;
  int result = inflate(&s, Z_FINISH);
  inflateEnd(&s);
  return result == Z_STREAM_END ? s.total_out : 0;
}
