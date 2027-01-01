/* The system failing while an app runs (tools/faults.sh, 0.99.59): loaded before libc (LD_PRELOAD), it makes calls of the
 * app's fail now and then as a real one does -- a disk that is full, a file not allowed, a folder that will not open, a
 * rename refused, a network cut, no more threads, a program that does not start. An app of the kit's says so or goes on
 * without; it does not end.
 *
 *   FAULT_RATE=20           of a thousand calls of each kind, how many fail
 *   FAULT_KINDS=open,write  which: open write close rename dir net thread spawn map (all when not said)
 *   FAULT_SEED=1            another turn
 *   FAULT_AFTER=0           milliseconds after the start before the first one
 *   FAULT_LOG=file          each one said: the last lines before an end are why
 *
 * What the window itself stands on is let through: the X server's socket, what the loader opens.
 *
 * Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net */
#define _GNU_SOURCE
#include <dirent.h>
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <spawn.h>
#include <stdarg.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/uio.h>
#include <sys/un.h>
#include <time.h>
#include <unistd.h>

enum { kOpen, kWrite, kClose, kRename, kDir, kNet, kThread, kSpawn, kMap, kKinds };
static const char *const names[kKinds] = {"open", "write", "close", "rename", "dir", "net", "thread", "spawn", "map"};
static int on[kKinds], rate, logfd = -1, after;
static _Atomic unsigned long long state = 88172645463325252ull;
static struct timespec begun;
static _Atomic int ready;

#define REAL(name) ({ static __typeof__(&name) f; if (!f) f = (__typeof__(&name)) dlsym(RTLD_NEXT, #name); f; })

__attribute__((constructor)) static void setup(void) {
  const char *r = getenv("FAULT_RATE"), *k = getenv("FAULT_KINDS"), *s = getenv("FAULT_SEED"),
             *l = getenv("FAULT_LOG"), *a = getenv("FAULT_AFTER");
  rate = r ? atoi(r) : 20;
  after = a ? atoi(a) : 0;
  for (int i = 0; i < kKinds; i++) on[i] = !k || !*k || strstr(k, names[i]) != 0;
  if (s) for (int i = 0; i < 20; i++) state = (state ^ (unsigned long long) atoll(s)) * 6364136223846793005ull + 1442695040888963407ull;
  if (l) logfd = REAL(open)(l, O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, 0644);
  clock_gettime(CLOCK_MONOTONIC, &begun);
  unsetenv("LD_PRELOAD");               /* (the programs it starts are not tried) */
  ready = 1;
}

static int fails(int kind, const char *what) {
  if (!ready || !on[kind]) return 0;
  if (after > 0) {
    struct timespec n;
    clock_gettime(CLOCK_MONOTONIC, &n);
    if ((n.tv_sec - begun.tv_sec) * 1000 + (n.tv_nsec - begun.tv_nsec) / 1000000 < after) return 0;
  }
  unsigned long long x = state;
  x ^= x << 13; x ^= x >> 7; x ^= x << 17;
  state = x;
  if ((int) ((x >> 20) % 1000) >= rate) return 0;
  if (logfd >= 0) {
    char b[400];
    int e = errno, n = snprintf(b, sizeof b, "%s %s\n", names[kind], what ? what : "");
    if (n > (int) sizeof b) n = sizeof b;
    if (REAL(write)(logfd, b, n) < 0) {}
    errno = e;
  }
  return 1;
}

static int spared(const char *p) {       /* what the window stands on, and what is no file of the app's */
  return !p || !strncmp(p, "/proc/", 6) || !strncmp(p, "/sys/", 5) || !strncmp(p, "/dev/", 5) || strstr(p, "Xauthority") ||    /* (xvfb-run's has no dot) */
         strstr(p, "/share/mime") ||            /* (GTK ends the program itself when it cannot tell a PNG) */
         strstr(p, ".so");
}

static int openError(int flags) {
  unsigned long long x = state;
  if (flags & (O_WRONLY | O_RDWR | O_CREAT)) return (int[]) {ENOSPC, EACCES, EROFS, EMFILE}[(x >> 40) & 3];
  return (int[]) {EACCES, EIO, EMFILE, ENOENT}[(x >> 40) & 3];
}

#define OPENING(fn) \
  int fn(const char *p, int flags, ...) { \
    mode_t m = 0; \
    if (flags & (O_CREAT | O_TMPFILE)) { va_list v; va_start(v, flags); m = va_arg(v, mode_t); va_end(v); } \
    if (!spared(p) && fails(kOpen, p)) { errno = openError(flags); return -1; } \
    return REAL(fn)(p, flags, m); \
  }
OPENING(open)
OPENING(open64)

int openat(int d, const char *p, int flags, ...) {
  mode_t m = 0;
  if (flags & (O_CREAT | O_TMPFILE)) { va_list v; va_start(v, flags); m = va_arg(v, mode_t); va_end(v); }
  if (!spared(p) && fails(kOpen, p)) { errno = openError(flags); return -1; }
  return REAL(openat)(d, p, flags, m);
}

#define FOPENING(fn) \
  FILE *fn(const char *p, const char *mode) { \
    if (!spared(p) && fails(kOpen, p)) { errno = openError(mode && mode[0] != 'r' ? O_WRONLY : 0); return 0; } \
    return REAL(fn)(p, mode); \
  }
FOPENING(fopen)
FOPENING(fopen64)

static int isFile(int fd) { struct stat s; return fstat(fd, &s) == 0 && S_ISREG(s.st_mode); }

ssize_t write(int fd, const void *b, size_t n) {
  if (fd != logfd && fd > 2 && isFile(fd) && fails(kWrite, "write")) {
    if (n > 1 && (state >> 41 & 1)) return REAL(write)(fd, b, n / 2);       /* (a part of it, as a full disk takes) */
    errno = ENOSPC; return -1;
  }
  return REAL(write)(fd, b, n);
}

size_t fwrite(const void *b, size_t size, size_t n, FILE *f) {
  if (f != stdout && f != stderr && n > 0 && fails(kWrite, "fwrite")) { errno = ENOSPC; return REAL(fwrite)(b, size, n / 2, f); }
  return REAL(fwrite)(b, size, n, f);
}

int fflush(FILE *f) {
  if (f && f != stdout && f != stderr && fails(kWrite, "fflush")) { errno = ENOSPC; return EOF; }
  return REAL(fflush)(f);
}

int fclose(FILE *f) {
  int r = REAL(fclose)(f);
  if (r == 0 && fails(kClose, "fclose")) { errno = ENOSPC; return EOF; }
  return r;
}

int fsync(int fd) {
  if (fails(kClose, "fsync")) { errno = EIO; return -1; }
  return REAL(fsync)(fd);
}

int ftruncate(int fd, off_t n) {
  if (isFile(fd) && fails(kWrite, "ftruncate")) { errno = ENOSPC; return -1; }
  return REAL(ftruncate)(fd, n);
}

int rename(const char *a, const char *b) {
  if (fails(kRename, b)) { errno = (int[]) {EACCES, EXDEV, ENOSPC, EBUSY}[(state >> 40) & 3]; return -1; }
  return REAL(rename)(a, b);
}
int unlink(const char *a) {
  if (fails(kRename, a)) { errno = EACCES; return -1; }
  return REAL(unlink)(a);
}
int remove(const char *a) {
  if (fails(kRename, a)) { errno = EACCES; return -1; }
  return REAL(remove)(a);
}
int rmdir(const char *a) {
  if (fails(kRename, a)) { errno = EBUSY; return -1; }
  return REAL(rmdir)(a);
}
int mkdir(const char *a, mode_t m) {
  if (fails(kRename, a)) { errno = (state >> 40) & 1 ? EACCES : ENOSPC; return -1; }
  return REAL(mkdir)(a, m);
}
int symlink(const char *a, const char *b) {
  if (fails(kRename, b)) { errno = EPERM; return -1; }
  return REAL(symlink)(a, b);
}
int chmod(const char *a, mode_t m) {
  if (fails(kRename, a)) { errno = EPERM; return -1; }
  return REAL(chmod)(a, m);
}

DIR *opendir(const char *p) {
  if (!spared(p) && fails(kDir, p)) { errno = (state >> 40) & 1 ? EACCES : EMFILE; return 0; }
  return REAL(opendir)(p);
}
#define READING(fn, T) \
  T *fn(DIR *d) { \
    if (fails(kDir, #fn)) { errno = EIO; return 0; } \
    return REAL(fn)(d); \
  }
READING(readdir, struct dirent)
READING(readdir64, struct dirent64)

static int isWindow(const struct sockaddr *a, socklen_t n) {
  if (!a || a->sa_family != AF_UNIX) return 0;
  const struct sockaddr_un *u = (const struct sockaddr_un *) a;
  char b[120] = {0};
  size_t k = n - offsetof(struct sockaddr_un, sun_path);
  if (k >= sizeof b) k = sizeof b - 1;
  memcpy(b, u->sun_path, k);
  return strstr(b, "X11-unix") || strstr(b + 1, "X11-unix") || strstr(b, "wayland");
}
int connect(int fd, const struct sockaddr *a, socklen_t n) {
  if (!isWindow(a, n) && fails(kNet, "connect")) { errno = (int[]) {ECONNREFUSED, ENETUNREACH, ETIMEDOUT, EACCES}[(state >> 40) & 3]; return -1; }
  return REAL(connect)(fd, a, n);
}
int socket(int d, int t, int p) {
  if (d != AF_UNIX && fails(kNet, "socket")) { errno = EMFILE; return -1; }
  return REAL(socket)(d, t, p);
}
static int isNet(int fd) {
  struct sockaddr_storage s;
  socklen_t n = sizeof s;
  return getsockname(fd, (struct sockaddr *) &s, &n) == 0 && (s.ss_family == AF_INET || s.ss_family == AF_INET6);
}
ssize_t recv(int fd, void *b, size_t n, int f) {
  if (isNet(fd) && fails(kNet, "recv")) { if (state >> 40 & 1) return 0; errno = ECONNRESET; return -1; }
  return REAL(recv)(fd, b, n, f);
}
ssize_t send(int fd, const void *b, size_t n, int f) {
  if (isNet(fd) && fails(kNet, "send")) { errno = EPIPE; return -1; }
  return REAL(send)(fd, b, n, f);
}

/* (the app's own threads and programs alone: GLib and WebKitGTK end the program themselves when they get none) */
static int fromLibrary(void *where) {
  Dl_info i;
  return dladdr(where, &i) && i.dli_fname && strstr(i.dli_fname, ".so");
}

int pthread_create(pthread_t *t, const pthread_attr_t *a, void *(*f)(void *), void *arg) {
  if (!fromLibrary(__builtin_return_address(0)) && fails(kThread, "pthread_create")) return EAGAIN;
  return REAL(pthread_create)(t, a, f, arg);
}

int posix_spawn(pid_t *pid, const char *p, const posix_spawn_file_actions_t *fa, const posix_spawnattr_t *at, char *const v[], char *const e[]) {
  if (!fromLibrary(__builtin_return_address(0)) && fails(kSpawn, p)) return ENOENT;
  return REAL(posix_spawn)(pid, p, fa, at, v, e);
}
int posix_spawnp(pid_t *pid, const char *p, const posix_spawn_file_actions_t *fa, const posix_spawnattr_t *at, char *const v[], char *const e[]) {
  if (!fromLibrary(__builtin_return_address(0)) && fails(kSpawn, p)) return ENOENT;
  return REAL(posix_spawnp)(pid, p, fa, at, v, e);
}
pid_t fork(void) {
  if (!fromLibrary(__builtin_return_address(0)) && fails(kSpawn, "fork")) { errno = EAGAIN; return -1; }
  return REAL(fork)();
}
int pipe(int p[2]) {
  if (!fromLibrary(__builtin_return_address(0)) && fails(kSpawn, "pipe")) { errno = EMFILE; return -1; }
  return REAL(pipe)(p);
}

#define MAPPING(fn, T) \
  void *fn(void *a, size_t n, int prot, int flags, int fd, T off) { \
    if (fd >= 0 && isFile(fd) && fails(kMap, "mmap")) { errno = ENODEV; return MAP_FAILED; } \
    return REAL(fn)(a, n, prot, flags, fd, off); \
  }
MAPPING(mmap, off_t)
MAPPING(mmap64, off64_t)
