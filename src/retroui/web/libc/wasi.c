/* The rl_ calls of a WASI program (RL_WASI): the files, the clock, the environment and the
   arguments through WASI preview 1, which Wasmtime, Wasmer, WAMR, wasm3 and Node give -- the
   same program in any of them. The files are the folders the runtime hands it (`wasmtime run
   --dir=. app.wasm`): a path is looked for in the one whose name begins it, "." being "/". */

#define WASI(name) __attribute__((import_module("wasi_snapshot_preview1"), import_name(#name)))
typedef struct { void *buf; size_t len; } WasiIov;

WASI(args_sizes_get) int wasi_args_sizes_get(size_t *argc, size_t *size);
WASI(args_get) int wasi_args_get(char **argv, char *buf);
WASI(environ_sizes_get) int wasi_environ_sizes_get(size_t *count, size_t *size);
WASI(environ_get) int wasi_environ_get(char **env, char *buf);
WASI(clock_time_get) int wasi_clock_time_get(int id, uint64_t precision, uint64_t *time);
WASI(fd_close) int wasi_fd_close(int fd);
WASI(fd_read) int wasi_fd_read(int fd, const WasiIov *iov, size_t n, size_t *done);
WASI(fd_write) int wasi_fd_write(int fd, const WasiIov *iov, size_t n, size_t *done);
WASI(fd_seek) int wasi_fd_seek(int fd, int64_t off, int whence, uint64_t *at);
WASI(fd_filestat_get) int wasi_fd_filestat_get(int fd, void *st);
WASI(fd_fdstat_get) int wasi_fd_fdstat_get(int fd, void *st);
WASI(fd_filestat_set_size) int wasi_fd_filestat_set_size(int fd, uint64_t size);
WASI(fd_prestat_get) int wasi_fd_prestat_get(int fd, void *pre);
WASI(fd_prestat_dir_name) int wasi_fd_prestat_dir_name(int fd, char *path, size_t len);
WASI(fd_readdir) int wasi_fd_readdir(int fd, void *buf, size_t len, uint64_t cookie, size_t *used);
WASI(path_create_directory) int wasi_path_create_directory(int fd, const char *p, size_t n);
WASI(path_filestat_get) int wasi_path_filestat_get(int fd, int flags, const char *p, size_t n, void *st);
WASI(path_filestat_set_times) int wasi_path_filestat_set_times(int fd, int flags, const char *p, size_t n,
                                                               uint64_t atim, uint64_t mtim, int what);
WASI(path_open) int wasi_path_open(int fd, int dirflags, const char *p, size_t n, int oflags,
                                   uint64_t rights, uint64_t inheriting, int fdflags, int *out);
WASI(path_remove_directory) int wasi_path_remove_directory(int fd, const char *p, size_t n);
WASI(path_rename) int wasi_path_rename(int fd, const char *a, size_t an, int fd2, const char *b, size_t bn);
WASI(path_unlink_file) int wasi_path_unlink_file(int fd, const char *p, size_t n);
WASI(proc_exit) _Noreturn void wasi_proc_exit(int code);
WASI(random_get) int wasi_random_get(void *buf, size_t n);

typedef struct {
  uint64_t dev, ino;
  uint8_t type, pad[7];
  uint64_t nlink, size, atim, mtim, ctim;
} WasiStat;

static int wasiErr(int e) {
  /* WASI's error numbers as the library's (Linux's), negative */
  switch (e) {
  case 0: return 0;
  case 2: return -EACCES; case 8: return -EBADF; case 20: return -EEXIST; case 28: return -EINVAL;
  case 31: return -EISDIR; case 44: return -ENOENT; case 51: return -ENOSPC; case 54: return -ENOTDIR;
  case 55: return -ENOTEMPTY; case 58: return -ENOTSUP; case 63: return -EPERM; case 69: return -EROFS;
  case 37: return -ENAMETOOLONG; case 52: return -ENOSYS; case 76: return -ENOTSUP;
  default: return -EIO;
  }
}

/* ---- the folders the runtime gave ---- */

static struct { int fd; char name[256]; } pre[16];
static int preCount = -1;

static void findPreopens(void) {
  if (preCount >= 0) return;
  preCount = 0;
  for (int fd = 3; fd < 64 && preCount < 16; fd++) {
    struct { uint8_t tag, pad[3]; uint32_t len; } p;
    if (wasi_fd_prestat_get(fd, &p) != 0) break;
    if (p.tag != 0 || p.len >= 255) continue;
    char n[256];
    if (wasi_fd_prestat_dir_name(fd, n, p.len) != 0) continue;
    n[p.len] = 0;
    /* (as an absolute path: "." and "./" are "/", "data" is "/data") */
    char *s = n;
    while (s[0] == '.' && (s[1] == '/' || !s[1])) s += s[1] ? 2 : 1;
    pre[preCount].fd = fd;
    pre[preCount].name[0] = '/';
    strlcpy(pre[preCount].name + (s[0] == '/' ? 0 : 1), s, sizeof pre[preCount].name - 1);
    size_t k = strlen(pre[preCount].name);
    while (k > 1 && pre[preCount].name[k - 1] == '/') pre[preCount].name[--k] = 0;
    preCount++;
  }
}

static int under(const char *path, const char **rel) {
  /* (the folder fd `path` -- absolute -- is in, and its path there; -1: none) */
  findPreopens();
  int best = -1;
  size_t bestLen = 0;
  for (int i = 0; i < preCount; i++) {
    size_t k = strlen(pre[i].name);
    int root = k == 1;
    if ((root || (!strncmp(path, pre[i].name, k) && (path[k] == '/' || !path[k]))) && (best < 0 || k > bestLen)) {
      best = i;
      bestLen = root ? 0 : k;
    }
  }
  if (best < 0) return -1;
  const char *r = path + bestLen;
  while (*r == '/') r++;
  *rel = *r ? r : ".";
  return pre[best].fd;
}

#define ALL_RIGHTS 0x1fffffffULL

int rl_open(const char *path, int flags, int mode) {
  (void)mode;
  const char *rel;
  int dir = under(path, &rel);
  if (dir < 0) return -ENOENT;
  int of = 0, ff = 0;
  if (flags & O_CREAT) of |= 1;
  if (flags & O_DIRECTORY) of |= 2;
  if (flags & O_EXCL) of |= 4;
  if (flags & O_TRUNC) of |= 8;
  if (flags & O_APPEND) ff |= 1;
  /* (the rights the folder passes on, no more: a runtime refuses a file asked with others) */
  struct { uint8_t type, pad; uint16_t flags; uint32_t pad2; uint64_t base, inheriting; } st;
  uint64_t rights = wasi_fd_fdstat_get(dir, &st) == 0 ? st.inheriting : ALL_RIGHTS;
  /* (and only those its use needs: a runtime opens a file read-write -- a folder not at all --
     when the rights to write are asked: fd_datasync, fd_write, fd_allocate, fd_sync,
     fd_filestat_set_size; to read: fd_read, fd_readdir) */
  const uint64_t writing = (1ULL << 0) | (1ULL << 4) | (1ULL << 6) | (1ULL << 8) | (1ULL << 22);
  const uint64_t reading = (1ULL << 1) | (1ULL << 14);
  if ((flags & O_ACCMODE) == O_RDONLY) rights &= ~writing;
  else if ((flags & O_ACCMODE) == O_WRONLY) rights &= ~reading;
  int fd = -1;
  int e = wasi_path_open(dir, 1, rel, strlen(rel), of, rights, rights, ff, &fd);
  return e ? wasiErr(e) : fd;
}

int rl_close(int fd) { return wasiErr(wasi_fd_close(fd)); }

int rl_read(int fd, void *p, size_t n) {
  WasiIov v = { p, n };
  size_t done = 0;
  int e = wasi_fd_read(fd, &v, 1, &done);
  return e ? wasiErr(e) : (int)done;
}

int rl_write(int fd, const void *p, size_t n) {
  WasiIov v = { (void *)p, n };
  size_t done = 0;
  int e = wasi_fd_write(fd, &v, 1, &done);
  return e ? wasiErr(e) : (int)done;
}

double rl_seek(int fd, double off, int whence) {
  uint64_t at = 0;
  int e = wasi_fd_seek(fd, (int64_t)off, whence, &at);
  return e ? wasiErr(e) : (double)at;
}

static void fromWasi(const WasiStat *w, void *buf) {
  RlStat *r = buf;
  r->mode = (w->type == 3 ? S_IFDIR : w->type == 4 ? S_IFREG : w->type == 7 ? S_IFLNK : S_IFCHR) | 0644;
  r->nlink = (unsigned)w->nlink;
  r->size = (double)w->size;
  r->mtime = (double)(w->mtim / 1000000);
  r->ino = (double)w->ino;
}

int rl_stat(const char *path, void *buf) {
  const char *rel;
  int dir = under(path, &rel);
  if (dir < 0) return -ENOENT;
  WasiStat w;
  int e = wasi_path_filestat_get(dir, 1, rel, strlen(rel), &w);
  if (e) return wasiErr(e);
  fromWasi(&w, buf);
  return 0;
}

int rl_fstat(int fd, void *buf) {
  WasiStat w;
  int e = wasi_fd_filestat_get(fd, &w);
  if (e) return wasiErr(e);
  fromWasi(&w, buf);
  return 0;
}

#define AT_PATH(path, call) do { const char *rel; int dir = under(path, &rel); \
  if (dir < 0) return -ENOENT; return wasiErr(call); } while (0)

int rl_mkdir(const char *path) { AT_PATH(path, wasi_path_create_directory(dir, rel, strlen(rel))); }
int rl_rmdir(const char *path) { AT_PATH(path, wasi_path_remove_directory(dir, rel, strlen(rel))); }
int rl_unlink(const char *path) { AT_PATH(path, wasi_path_unlink_file(dir, rel, strlen(rel))); }

int rl_rename(const char *a, const char *b) {
  const char *ra, *rb;
  int da = under(a, &ra), db = under(b, &rb);
  if (da < 0 || db < 0) return -ENOENT;
  return wasiErr(wasi_path_rename(da, ra, strlen(ra), db, rb, strlen(rb)));
}

int rl_truncate(int fd, double size) { return wasiErr(wasi_fd_filestat_set_size(fd, (uint64_t)size)); }

int rl_utime(const char *path, double ms) {
  AT_PATH(path, wasi_path_filestat_set_times(dir, 1, rel, strlen(rel), 0, (uint64_t)(ms * 1e6), 4 | 2));
}

int rl_listdir(const char *path, char *buf, int cap) {
  /* ([type][name]\0 ... as sys.c reads them: the length, more than `cap` when it is short) */
  int fd = rl_open(path, O_RDONLY | O_DIRECTORY, 0);
  if (fd < 0) return fd;
  static char raw[8192];
  uint64_t cookie = 0;
  int len = 0;
  for (;;) {
    size_t used = 0;
    int e = wasi_fd_readdir(fd, raw, sizeof raw, cookie, &used);
    if (e) { wasi_fd_close(fd); return wasiErr(e); }
    size_t at = 0;
    int whole = 0;
    while (at + 24 <= used) {
      uint64_t next; uint32_t nl; uint8_t type;
      memcpy(&next, raw + at, 8);
      memcpy(&nl, raw + at + 16, 4);
      type = (uint8_t)raw[at + 20];
      if (at + 24 + nl > used) break;               /* (cut at the buffer's end: read again) */
      const char *name = raw + at + 24;
      if (!(nl == 1 && name[0] == '.') && !(nl == 2 && name[0] == '.' && name[1] == '.')) {
        if (buf && len + (int)nl + 2 <= cap) {
          buf[len] = (char)(type == 3 ? DT_DIR : type == 4 ? DT_REG : type == 7 ? DT_LNK : DT_UNKNOWN);
          memcpy(buf + len + 1, name, nl);
          buf[len + 1 + nl] = 0;
        }
        len += (int)nl + 2;
      }
      cookie = next;
      at += 24 + nl;
      whole = 1;
    }
    if (used < sizeof raw || !whole) break;
  }
  wasi_fd_close(fd);
  return len;
}

double rl_now(int clock) {
  uint64_t t = 0;
  wasi_clock_time_get(clock ? 1 : 0, 1000, &t);
  return (double)t / 1e6;
}

int rl_tzoffset(double ms) { (void)ms; return 0; }    /* (WASI says no time zone: UTC) */
void rl_random(void *p, size_t n) { wasi_random_get(p, n); }
_Noreturn void rl_exit(int code) { wasi_proc_exit(code); }

_Noreturn void rl_abort(const char *why) {
  if (why) { rl_write(2, why, strlen(why)); rl_write(2, "\n", 1); }
  wasi_proc_exit(134);
}

int rl_env(char *buf, int cap) {
  /* (NAME=value\0 ...: its length, the space it needs when `buf` is 0) */
  size_t count = 0, size = 0;
  if (wasi_environ_sizes_get(&count, &size) != 0) return 0;
  if (!buf || cap < (int)size) return (int)size;
  char **ptrs = malloc((count + 1) * sizeof(char *));
  if (!ptrs) return 0;
  wasi_environ_get(ptrs, buf);
  free(ptrs);
  return (int)size;
}

int rl_cpus(void) { return 1; }
int rl_charset(const char *name) { (void)name; return 0; }  /* (only UTF-8, no other set) */
int rl_decode(const char *from, const char *in, int inLen, char *out, int outCap) {
  (void)from; (void)in; (void)inLen; (void)out; (void)outCap;
  return -1;
}

/* ---- the start: its constructors, the runtime's arguments as Nim's command line, the
   program (built with --noMain, as for a page) ---- */

extern void __wasm_call_ctors(void);
void NimMain(void);

void _start(void) {
  __wasm_call_ctors();
  size_t argc = 0, size = 0;
  wasi_args_sizes_get(&argc, &size);
  char **argv = calloc(argc + 1, sizeof(char *));
  char *buf = malloc(size + 1);
  if (argc && argv && buf && wasi_args_get(argv, buf) == 0) {
    cmdLine = argv;
    cmdCount = (int)argc;
  }
  NimMain();
  exit(0);
}
