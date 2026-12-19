/* A crash of the app's own code written down (Android apps): the signal,
 * the address, and the code addresses on the way there, each as a library
 * and an offset in it -- into the app's fault log, which the next start
 * shows (retroui's "stopped" screen). Android's runtime keeps its own
 * signals first (Java's null checks, its stack checks): only what it does
 * not handle reaches here, and after the note the signal goes on to the
 * handler that was there before (the system's crash report).
 *
 * Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net */

#define _GNU_SOURCE
#include <signal.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <dlfcn.h>
#include <stdint.h>
#include <ucontext.h>
#include <pthread.h>
#include <time.h>
#include <sys/syscall.h>

static char logPath[1024];
static struct sigaction before[32];
static const int caught[] = { SIGSEGV, SIGBUS, SIGFPE, SIGILL, SIGABRT };
static volatile sig_atomic_t inside = 0;

static void put(int fd, const char *s) { if (s) (void)!write(fd, s, strlen(s)); }

static void putHex(int fd, uintptr_t v) {
  char b[2 + 2 * sizeof v + 1];
  int n = sizeof b - 1;
  b[n] = 0;
  do { b[--n] = "0123456789abcdef"[v & 15]; v >>= 4; } while (v && n > 2);
  b[--n] = 'x'; b[--n] = '0';
  put(fd, b + n);
}

static void putDec(int fd, long v) {
  char b[24];
  int n = sizeof b - 1;
  b[n] = 0;
  int neg = v < 0;
  unsigned long u = neg ? -(unsigned long)v : (unsigned long)v;
  do { b[--n] = (char)('0' + u % 10); u /= 10; } while (u && n > 1);
  if (neg) b[--n] = '-';
  put(fd, b + n);
}

static const char *nameOf(int sig) {
  switch (sig) {
    case SIGSEGV: return "SIGSEGV: memory that is not the program's";
    case SIGBUS: return "SIGBUS: memory that cannot be reached";
    case SIGFPE: return "SIGFPE: arithmetic (a division by zero)";
    case SIGILL: return "SIGILL: an instruction this processor does not have";
    case SIGABRT: return "SIGABRT: the program was aborted";
    default: return "a signal";
  }
}

static void frame(int fd, int i, uintptr_t pc) {
  put(fd, "  #"); if (i < 10) put(fd, "0"); putDec(fd, i); put(fd, " "); putHex(fd, pc);
  Dl_info info;
  if (pc && dladdr((void *)pc, &info) && info.dli_fname) {
    const char *f = strrchr(info.dli_fname, '/');
    put(fd, " "); put(fd, f ? f + 1 : info.dli_fname);
    put(fd, "+"); putHex(fd, pc - (uintptr_t)info.dli_fbase);
    if (info.dli_sname) {
      put(fd, " ("); put(fd, info.dli_sname);
      put(fd, "+"); putHex(fd, pc - (uintptr_t)info.dli_saddr); put(fd, ")");
    }
  }
  put(fd, "\n");
}

/* (the code addresses on the way to where the thread is: its registers, then the frame pointers) */
static void walk(int fd, void *ctx) {
  ucontext_t *uc = (ucontext_t *)ctx;
  uintptr_t pc = 0, lr = 0, fp = 0, sp = 0;
#if defined(__aarch64__)
  pc = uc->uc_mcontext.pc; lr = uc->uc_mcontext.regs[30];
  fp = uc->uc_mcontext.regs[29]; sp = uc->uc_mcontext.sp;
#elif defined(__x86_64__)
  pc = uc->uc_mcontext.gregs[REG_RIP]; fp = uc->uc_mcontext.gregs[REG_RBP];
  sp = uc->uc_mcontext.gregs[REG_RSP];
#elif defined(__arm__)
  pc = uc->uc_mcontext.arm_pc; lr = uc->uc_mcontext.arm_lr; fp = uc->uc_mcontext.arm_fp;
  sp = uc->uc_mcontext.arm_sp;
#elif defined(__i386__)
  pc = uc->uc_mcontext.gregs[REG_EIP]; fp = uc->uc_mcontext.gregs[REG_EBP];
  sp = uc->uc_mcontext.gregs[REG_ESP];
#endif
  int n = 0;
  frame(fd, n++, pc);
  if (lr) frame(fd, n++, lr);
  /* (the frame pointers' chain, while it looks like one: on the stack,
   * aligned, going up) */
  while (n < 32 && fp && (fp & (sizeof(void *) - 1)) == 0 && fp >= sp && fp - sp < (1u << 20)) {
    uintptr_t next = ((uintptr_t *)fp)[0];
    uintptr_t ret = ((uintptr_t *)fp)[1];
    if (!ret) break;
    frame(fd, n++, ret);
    if (next <= fp) break;
    fp = next;
  }
}

static void caughtSignal(int sig, siginfo_t *si, void *ctx) {
  if (!inside && logPath[0]) {
    inside = 1;
    int fd = open(logPath, O_WRONLY | O_CREAT | O_APPEND, 0600);
    if (fd >= 0) {
      put(fd, "--- the app stopped\n");
      put(fd, nameOf(sig)); put(fd, " (signal "); putDec(fd, sig); put(fd, ")");
      if (sig != SIGABRT) { put(fd, " at address "); putHex(fd, (uintptr_t)si->si_addr); }
      put(fd, "\n");
      walk(fd, ctx);
      close(fd);
    }
  }
  /* on to the handler that was there (the system's report), as if never here */
  sigaction(sig, &before[sig], NULL);
  if (sig == SIGABRT) raise(sig);
}

/* ---- (0.99.29) the app's thread that does not answer ---------------------------------------
 * A thread watches the app's: when a frame's work -- its events, its drawing -- has gone on for
 * `hangMs` without the app's loop coming back to wait for the next event, the app's thread is
 * told by a signal (SIGURG: ignored when not caught) to write where it is, as a crash does, into
 * the fault log -- Android says "not responding" after five seconds of a touch not taken, and the
 * next start's report shows where. Once each time, six times a run at most; not before the app
 * has drawn (`retro_hang_up`). */
static volatile int64_t busySince;     /* (ms; 0: the loop waits) */
static volatile int64_t backAt;        /* (0.99.38: ms the app came back from the background; 0: never) */
static volatile int hangUpOk, hangAsked, hangPaused;
static pid_t appTid;
static int hangMs, hangReports;

static int64_t monoMs(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return (int64_t)t.tv_sec * 1000 + t.tv_nsec / 1000000;
}

static void hangSignal(int sig, siginfo_t *si, void *ctx) {
  (void)sig; (void)si;
  if (!hangAsked || !logPath[0]) return;
  hangAsked = 0;
  int fd = open(logPath, O_WRONLY | O_CREAT | O_APPEND, 0600);
  if (fd < 0) return;
  int64_t b = busySince;
  put(fd, "--- the app did not answer for ");
  int64_t now = monoMs();
  putDec(fd, b ? (long)((now - b) / 1000) : 0);
  put(fd, " seconds: its thread was in\n");
  if (backAt) {     /* (0.99.38: whether it was away -- what a report from a minute out of sight needs) */
    put(fd, "  (back from the background ");
    putDec(fd, (long)((now - backAt) / 1000));
    put(fd, " seconds before)\n");
  }
  walk(fd, ctx);
  close(fd);
}

static void *hangWatch(void *arg) {
  (void)arg;
  int64_t toldFor = 0;          /* (the work told of: told again only when other work stops) */
  int64_t last = monoMs();
  for (;;) {
    struct timespec d = {0, 250000000};
    nanosleep(&d, NULL);
    /* (0.99.38: a quarter of a second that took two seconds -- the process frozen, as Android does
       to an app in the background, or the device asleep --: the work timed from now, not from
       before; and nothing while the app is paused -- Jamra's "57 seconds", its minute away) */
    int64_t now = monoMs();
    if (now - last > 2000 && busySince) busySince = now;
    last = now;
    int64_t b = busySince;
    if (hangPaused || !b || b == toldFor || !hangUpOk || hangReports >= 6 || now - b < hangMs) continue;
    toldFor = b;
    hangReports++;
    hangAsked = 1;
    syscall(SYS_tgkill, getpid(), appTid, SIGURG);
  }
  return NULL;
}

/* On the app's thread, the fault log given (retro_crash_log): watched from now on, `ms` of work
   without a wait told (0: 3 s). */
void retro_hang_watch(int ms) {
  if (hangMs || !logPath[0]) return;
  hangMs = ms > 0 ? ms : 3000;
  appTid = (pid_t)syscall(SYS_gettid);
  struct sigaction sa;
  memset(&sa, 0, sizeof sa);
  sa.sa_sigaction = hangSignal;
  sa.sa_flags = SA_SIGINFO | SA_ONSTACK | SA_RESTART;   /* (what it was doing goes on as it was) */
  sigemptyset(&sa.sa_mask);
  sigaction(SIGURG, &sa, NULL);
  pthread_attr_t at;
  pthread_attr_init(&at);
  pthread_attr_setdetachstate(&at, PTHREAD_CREATE_DETACHED);
  pthread_t t;
  if (pthread_create(&t, &at, hangWatch, NULL) != 0) hangMs = 0;
  pthread_attr_destroy(&at);
}

void retro_hang_up(void) { hangUpOk = 1; }

/* The app's loop: about to wait for an event (0), or taking events -- back from the wait, or one
   polled -- its work timed from now (1). */
void retro_hang_busy(int on) { busySince = on ? monoMs() : 0; }

/* (0.99.38) The app put in the background (1) or back (0): not watched meanwhile, its work timed
   again from its return. */
void retro_hang_paused(int on) {
  hangPaused = on;
  if (!on) {
    backAt = monoMs();
    if (busySince) busySince = backAt;
  }
}

void retro_crash_log(const char *path) {
  size_t n = strlen(path);
  if (n >= sizeof logPath) return;
  memcpy(logPath, path, n + 1);
  for (size_t i = 0; i < sizeof caught / sizeof caught[0]; i++) {
    struct sigaction sa;
    memset(&sa, 0, sizeof sa);
    sa.sa_sigaction = caughtSignal;
    sa.sa_flags = SA_SIGINFO | SA_ONSTACK;
    sigemptyset(&sa.sa_mask);
    sigaction(caught[i], &sa, &before[caught[i]]);
  }
}
