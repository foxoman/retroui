/* What big blocks an app holds, and where each was made (0.99.39): loaded before the app
 * (LD_PRELOAD, Linux), it notes every block of 256 KB or more the app asks for -- its size and
 * the calls that made it -- and forgets it when it is freed; every minute it writes those still
 * held to $BIG_DUMP.001, .002, ... `tools/heldblocks.py` reads them: where the memory that stays
 * was made, grouped, the biggest first. For a soak whose count grows, or an app that holds more
 * than it should.
 *
 *   cc -O2 -shared -fPIC -o build/heldblocks.so tools/heldblocks.c -ldl -lpthread
 *   nim c --debugger:native --passL:-no-pie --passC:-fno-pie -o:build/app examples/app.nim
 *   BIG_DUMP=build/big LD_PRELOAD=build/heldblocks.so build/app
 *   python3 tools/heldblocks.py build/app build/big.*
 *
 * (no PIE: the addresses written are the binary's own, as addr2line reads them)
 *
 * Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <execinfo.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define BIG (256 * 1024)          /* the smallest block noted */
#define SLOTS (1 << 20)           /* blocks held at once, at most */
#define DEPTH 14                  /* calls kept of each */

typedef struct { void *p; size_t n; void *bt[DEPTH]; int d; } Rec;
static Rec recs[SLOTS];           /* (open addressing; p == 1: one freed, the chain goes on) */
static pthread_mutex_t mu = PTHREAD_MUTEX_INITIALIZER;
static void *(*rmalloc)(size_t);
static void (*rfree)(void *);
static void *(*rcalloc)(size_t, size_t);
static void *(*rrealloc)(void *, size_t);
static __thread int inside;       /* (backtrace's own allocations not noted) */
static char boot[1 << 16];        /* (dlsym's calloc, before the real one is known) */
static size_t bootAt;

static void init(void) {
  if (rmalloc) return;
  rmalloc = dlsym(RTLD_NEXT, "malloc");
  rfree = dlsym(RTLD_NEXT, "free");
  rcalloc = dlsym(RTLD_NEXT, "calloc");
  rrealloc = dlsym(RTLD_NEXT, "realloc");
}

static size_t slotOf(void *p) { return ((size_t)p >> 4) * 0x9E3779B97F4A7C15ull >> 44; }

static void note(void *p, size_t n) {
  if (!p || n < BIG || inside) return;
  inside = 1;
  void *bt[DEPTH];
  int d = backtrace(bt, DEPTH);
  pthread_mutex_lock(&mu);
  size_t h = slotOf(p);
  for (int k = 0; k < SLOTS; k++) {
    size_t i = (h + k) & (SLOTS - 1);
    if (!recs[i].p || recs[i].p == (void *)1) {
      recs[i].p = p;
      recs[i].n = n;
      memcpy(recs[i].bt, bt, sizeof bt);
      recs[i].d = d;
      break;
    }
  }
  pthread_mutex_unlock(&mu);
  inside = 0;
}

static void forget(void *p) {
  if (!p) return;
  pthread_mutex_lock(&mu);
  size_t h = slotOf(p);
  for (int k = 0; k < SLOTS; k++) {
    size_t i = (h + k) & (SLOTS - 1);
    if (recs[i].p == p) { recs[i].p = (void *)1; break; }
    if (!recs[i].p) break;
  }
  pthread_mutex_unlock(&mu);
}

void *malloc(size_t n) {
  if (!rmalloc) init();
  void *p = rmalloc(n);
  note(p, n);
  return p;
}

void *calloc(size_t a, size_t b) {
  if (!rcalloc) {
    size_t n = a * b;
    if (bootAt + n > sizeof boot) return 0;
    void *p = boot + bootAt;
    bootAt += (n + 15) & ~(size_t)15;
    return p;
  }
  void *p = rcalloc(a, b);
  note(p, a * b);
  return p;
}

void *realloc(void *q, size_t n) {
  if (!rrealloc) init();
  if (q) forget(q);
  void *p = rrealloc(q, n);
  note(p, n);
  return p;
}

void free(void *p) {
  if ((char *)p >= boot && (char *)p < boot + sizeof boot) return;
  if (!rfree) init();
  forget(p);
  rfree(p);
}

/* Each block held: its size, then the calls that made it (the newest first); "total" the sum. */
void retro_dump_big(const char *path) {
  FILE *f = fopen(path, "w");
  if (!f) return;
  pthread_mutex_lock(&mu);
  size_t total = 0;
  for (int i = 0; i < SLOTS; i++) {
    if (!recs[i].p || recs[i].p == (void *)1) continue;
    total += recs[i].n;
    fprintf(f, "%zu", recs[i].n);
    for (int k = 1; k < recs[i].d; k++) fprintf(f, " %p", recs[i].bt[k]);
    fprintf(f, "\n");
  }
  fprintf(f, "total %zu\n", total);
  pthread_mutex_unlock(&mu);
  fclose(f);
}

static void *dumper(void *arg) {
  (void)arg;
  const char *p = getenv("BIG_DUMP");
  for (int n = 1;; n++) {
    sleep(60);
    char path[512];
    snprintf(path, sizeof path, "%s.%03d", p, n);
    retro_dump_big(path);
  }
  return 0;
}

__attribute__((constructor)) static void atStart(void) {
  if (getenv("BIG_DUMP")) {
    pthread_t t;
    pthread_create(&t, 0, dumper, 0);
  }
}
