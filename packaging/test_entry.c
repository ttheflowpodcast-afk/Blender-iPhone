// Linux-only command source for Blender's startup test. Never bundled in the IPA.
#include <stdio.h>
#include <string.h>
#include <stdlib.h>

static char command[4096];
static int step;
static int restored;

int orbit_start(void) { return 1; }
int orbit_pose(double *pose) { return 0; }
void orbit_end(void) { _Exit(3); }

const char *orbit_next(void) {
    switch (step++) {
        case 0: return "number 2.5";
        case 1: return "share";
        case 2: return "number 8";
        case 3: return command;
        default: return NULL;
    }
}

void orbit_share(const char *path) {
    int length = snprintf(command, sizeof(command), "open %s", path);
    if (length < 0 || (size_t)length >= sizeof(command)) _Exit(4);
}

void orbit_state(double *values, const char *label) {
    restored = step > 4 && values[6] == 1 && !strcmp(label, "2.500");
}

void orbit_note(const char *message, int kind) {
    if (kind >= 4) _Exit(5);
    if (!strcmp(message, "Project opened")) {
        if (!restored) _Exit(6);
        puts("EMBEDDED_PASS");
        fflush(stdout);
        _Exit(0);
    }
}

void orbit_progress(int n, int total) {}
int movie_open(const char *path, int w, int h) { return 0; }
int movie_frame(const char *path, int pts) { return 0; }
void movie_clear(void) {}
void movie_finish(int end) {}
int movie_status(void) { return 0; }
