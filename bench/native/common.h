/* What every comparison app measures, the same way as tools/bench.nim's "list" scene: the time
 * from the program's start to its first frame on the screen, the processor's time a frame while
 * the list scrolls 8 pixels each frame for 600 frames (after a second at rest), the memory it
 * held at most. One line of JSON at the end, as bench.nim writes. */
#ifndef RETRO_NATIVE_COMMON_H
#define RETRO_NATIVE_COMMON_H
#include <stdio.h>
#include <stdlib.h>
#define ROWS 100000
#define FRAMES 600
#define STEP 8
#ifdef _WIN32
#include <windows.h>
#include <psapi.h>
static double nowMs(void) {
  LARGE_INTEGER f, c;
  QueryPerformanceFrequency(&f);
  QueryPerformanceCounter(&c);
  return (double)c.QuadPart * 1000.0 / (double)f.QuadPart;
}
static double cpuMs(void) {
  FILETIME a, b, k, u;
  GetProcessTimes(GetCurrentProcess(), &a, &b, &k, &u);
  ULARGE_INTEGER kk, uu;
  kk.LowPart = k.dwLowDateTime; kk.HighPart = k.dwHighDateTime;
  uu.LowPart = u.dwLowDateTime; uu.HighPart = u.dwHighDateTime;
  return (double)(kk.QuadPart + uu.QuadPart) / 10000.0;
}
static long peakKb(void) {
  PROCESS_MEMORY_COUNTERS c;
  c.cb = sizeof c;
  return GetProcessMemoryInfo(GetCurrentProcess(), &c, sizeof c) ? (long)(c.PeakWorkingSetSize / 1024) : 0;
}
#else
#include <time.h>
#include <sys/resource.h>
static double nowMs(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return t.tv_sec * 1000.0 + t.tv_nsec / 1e6;
}
static double cpuMs(void) {
  struct rusage u;
  getrusage(RUSAGE_SELF, &u);
  return (u.ru_utime.tv_sec + u.ru_stime.tv_sec) * 1000.0 + (u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1000.0;
}
static long peakKb(void) {
  struct rusage u;
  getrusage(RUSAGE_SELF, &u);
#ifdef __APPLE__
  return u.ru_maxrss / 1024;      /* (bytes there) */
#else
  return u.ru_maxrss;
#endif
}
#endif

/* (a row's text, as bench.nim's: a time, a level, a request) */
static void rowText(char *buf, int n, int row) {
  snprintf(buf, n, "12:%02d:%02d\t%s\tRequest %d served in %d ms", row / 60 % 60, row % 60,
           row % 7 == 0 ? "WARN" : "INFO", row, row % 97);
}

/* The measuring: `frame` once a frame shown; true once it is done (the line written). */
typedef struct { double t0, firstMs, restUntil, cpu0; int phase, n; const char *kit; } Bench;
static void benchStart(Bench *b, const char *kit) { b->t0 = nowMs(); b->phase = 0; b->kit = kit; }
static int benchFrame(Bench *b) {
  double t = nowMs();
  if (b->phase == 0) { b->firstMs = t - b->t0; b->restUntil = t + 1000; b->phase = 1; return 0; }
  if (b->phase == 1) {
    if (t < b->restUntil) return 0;
    b->phase = 2; b->n = 0; b->cpu0 = cpuMs();
    return 0;
  }
  if (b->phase == 2 && ++b->n >= FRAMES) {
    printf("{\"kit\":\"%s\",\"scene\":\"list\",\"startupMs\":%.0f,\"cpuMsPerFrame\":%.3f,\"peakKb\":%ld}\n",
           b->kit, b->firstMs, (cpuMs() - b->cpu0) / FRAMES, peakKb());
    fflush(stdout);
    b->phase = 3;
    return 1;
  }
  return 0;
}
static int benchScrolling(Bench *b) { return b->phase == 2; }
#endif
