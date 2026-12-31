// Only for the Linux integration test. X11 owns this viewport, UIKit isn't run.
#include <sys/syscall.h>
#include <unistd.h>
extern "C" int madar_install() { return getpid() == syscall(SYS_gettid); }
