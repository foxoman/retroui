/* A fake Android for testing the NativeActivity driver on a Linux desktop:
 * the NDK calls android_glue.c makes (looper, input queue, window, config,
 * activity, log) and a JNI that answers nothing. main() plays the system:
 * it creates the activity, gives it a window, taps, presses keys, takes
 * the window away and back, and presses Back.
 *
 * Needs the NDK's android/*.h and jni.h (see run.sh). Not part of the
 * library; only for its tests. */

#include <android/native_activity.h>
#include <android/looper.h>
#include <android/input.h>
#include <android/keycodes.h>
#include <android/native_window.h>
#include <android/configuration.h>
#include <android/asset_manager.h>
#include <android/asset_manager_jni.h>
#include <android/log.h>
#include <jni.h>
#include <pthread.h>
#include <poll.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>
#include <time.h>
#include <stddef.h>

static int realErr = 2;
static volatile int backs;            /* (0.99.56: the Backs the app took) */
volatile int mockTakesBack;           /* (the app takes them now: else one ends it) */
static volatile int sawClick, sawText, sawPause, finished, kbShown, kbHidden;
static volatile int sawArabic, clicks2, lastHandled = -1;
static volatile int sawCompose, sawKey;
static volatile int lastClicks;
static volatile int starts;
static char nameNow[4096];             /* (the field's text, as the app says it) */
static volatile int nameLen;
static char aroundNow[8192];           /* (what the app told the keyboard of it: input.around's words) */
static volatile int resets;            /* (input.reset asked) */
static ANativeActivity *volatile finishedAct;

/* ---- log -------------------------------------------------------------- */

int __android_log_write(int prio, const char *tag, const char *text) {
  (void)prio;
  dprintf(realErr, "[%s] %s\n", tag, text);
  if (strstr(text, "clicked 1")) sawClick = 1;
  if (strstr(text, "typed hi")) sawText = 1;
  if (strstr(text, "paused")) sawPause = 1;
  if (strstr(text, "arabic ok")) sawArabic = 1;
  if (strstr(text, "composing ok")) sawCompose = 1;
  if (strstr(text, "key ok")) sawKey = 1;
  if (strstr(text, "clicked 2")) clicks2 = 1;
  if (strstr(text, "gone back ")) backs = atoi(strstr(text, "gone back ") + 10);
  if (strstr(text, "the app starts")) starts++;
  const char *t = strstr(text, "the text: ");
  if (t) snprintf((char *)nameNow, sizeof nameNow, "%s", t + 10);
  const char *n = strstr(text, "the length: ");
  if (n) nameLen = atoi(n + 12);
  return 1;
}

int __android_log_print(int prio, const char *tag, const char *fmt, ...) {
  char buf[512];
  va_list ap;
  va_start(ap, fmt);
  vsnprintf(buf, sizeof buf, fmt, ap);
  va_end(ap);
  return __android_log_write(prio, tag, buf);
}

/* ---- looper ------------------------------------------------------------- */

struct ALooper { int fds[4], idents[4], n; int wake[2]; };
static __thread struct ALooper *threadLooper;

ALooper *ALooper_prepare(int opts) {
  (void)opts;
  if (!threadLooper) {
    threadLooper = calloc(1, sizeof(struct ALooper));
    /* (a pipe ALooper_wake writes to, from any thread: the poll returns
     * ALOOPER_POLL_WAKE, as Android's does) */
    if (pipe(threadLooper->wake) != 0) abort();
    fcntl(threadLooper->wake[0], F_SETFL, O_NONBLOCK);
    fcntl(threadLooper->wake[1], F_SETFL, O_NONBLOCK);
  }
  return threadLooper;
}

void ALooper_wake(ALooper *l) {
  char b = 1;
  if (write(l->wake[1], &b, 1) < 0) { /* (full: a wake is waiting already) */ }
}

int ALooper_addFd(ALooper *l, int fd, int ident, int events, ALooper_callbackFunc cb,
                  void *data) {
  (void)events; (void)cb; (void)data;
  for (int i = 0; i < l->n; i++)
    if (l->fds[i] == fd) { l->idents[i] = ident; return 1; }
  l->fds[l->n] = fd;
  l->idents[l->n++] = ident;
  return 1;
}

int ALooper_removeFd(ALooper *l, int fd) {
  for (int i = 0; i < l->n; i++)
    if (l->fds[i] == fd) {
      l->fds[i] = l->fds[l->n - 1];
      l->idents[i] = l->idents[l->n - 1];
      l->n--;
      return 1;
    }
  return 0;
}

int ALooper_pollOnce(int timeoutMillis, int *outFd, int *outEvents, void **outData) {
  (void)outFd; (void)outEvents; (void)outData;
  struct ALooper *l = threadLooper;
  struct pollfd p[5];
  for (int i = 0; i < l->n; i++) { p[i].fd = l->fds[i]; p[i].events = POLLIN; }
  p[l->n].fd = l->wake[0];
  p[l->n].events = POLLIN;
  int r = poll(p, l->n + 1, timeoutMillis);
  if (r < 0) return ALOOPER_POLL_ERROR;
  if (r == 0) return ALOOPER_POLL_TIMEOUT;
  for (int i = 0; i < l->n; i++)
    if (p[i].revents & POLLIN) return l->idents[i];
  if (p[l->n].revents & POLLIN) {
    char b[16];
    while (read(l->wake[0], b, sizeof b) > 0) {}
    return ALOOPER_POLL_WAKE;
  }
  return ALOOPER_POLL_TIMEOUT;
}

/* ---- input ---------------------------------------------------------------- */

struct AInputEvent {
  int type, source, action, keyCode, meta;
  float x, y;
  int64_t downTime;
  int repeat;
};

struct AInputQueue { int rd, wr; ALooper *looper; };

static AInputQueue *newQueue(void) {
  AInputQueue *q = calloc(1, sizeof *q);
  int fds[2];
  if (pipe(fds) != 0) abort();
  q->rd = fds[0];
  q->wr = fds[1];
  fcntl(q->rd, F_SETFL, O_NONBLOCK);
  return q;
}

static void send(AInputQueue *q, struct AInputEvent e) {
  AInputEvent *p = malloc(sizeof *p);
  *p = e;
  if (write(q->wr, &p, sizeof p) != sizeof p) abort();
}

void AInputQueue_attachLooper(AInputQueue *q, ALooper *l, int ident,
                              ALooper_callbackFunc cb, void *data) {
  q->looper = l;
  ALooper_addFd(l, q->rd, ident, ALOOPER_EVENT_INPUT, cb, data);
}

void AInputQueue_detachLooper(AInputQueue *q) {
  if (q->looper) ALooper_removeFd(q->looper, q->rd);
  q->looper = NULL;
}

int32_t AInputQueue_getEvent(AInputQueue *q, AInputEvent **out) {
  AInputEvent *p;
  if (read(q->rd, &p, sizeof p) != sizeof p) return -11;
  *out = p;
  return 0;
}

int32_t AInputQueue_preDispatchEvent(AInputQueue *q, AInputEvent *e) {
  (void)q; (void)e;
  return 0;
}

void AInputQueue_finishEvent(AInputQueue *q, AInputEvent *e, int handled) {
  (void)q;
  lastHandled = handled;
  free(e);
}

int32_t AInputEvent_getType(const AInputEvent *e) { return e->type; }
int32_t AInputEvent_getSource(const AInputEvent *e) { return e->source; }
int32_t AMotionEvent_getAction(const AInputEvent *e) { return e->action; }
float AMotionEvent_getX(const AInputEvent *e, size_t i) { (void)i; return e->x; }
float AMotionEvent_getY(const AInputEvent *e, size_t i) { (void)i; return e->y; }
size_t AMotionEvent_getPointerCount(const AInputEvent *e) { (void)e; return 1; }
int32_t AMotionEvent_getPointerId(const AInputEvent *e, size_t i) { (void)e; return (int32_t)i; }
int32_t AMotionEvent_getButtonState(const AInputEvent *e) { (void)e; return 0; }
/* (the modifier keys held with a click or a wheel: those the event has) */
int32_t AMotionEvent_getMetaState(const AInputEvent *e) { return e->meta; }
float AMotionEvent_getAxisValue(const AInputEvent *e, int32_t a, size_t i) {
  (void)e; (void)a; (void)i; return 1;
}
int64_t AMotionEvent_getEventTime(const AInputEvent *e) {
  (void)e;
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return (int64_t)t.tv_sec * 1000000000 + t.tv_nsec;
}
/* (no main of Nim's here: the command line a desktop driver may ask for) */
int cmdCount = 0;
char **cmdLine = 0;

int32_t AMotionEvent_getFlags(const AInputEvent *e) { (void)e; return 0; }
int32_t AMotionEvent_getToolType(const AInputEvent *e, size_t i) { (void)e; (void)i; return 1; /* finger */ }
size_t AMotionEvent_getHistorySize(const AInputEvent *e) { (void)e; return 0; }
int64_t AMotionEvent_getHistoricalEventTime(const AInputEvent *e, size_t h) { (void)e; (void)h; return 0; }
float AMotionEvent_getHistoricalX(const AInputEvent *e, size_t i, size_t h) { (void)i; (void)h; return e->x; }
float AMotionEvent_getHistoricalY(const AInputEvent *e, size_t i, size_t h) { (void)i; (void)h; return e->y; }
float AMotionEvent_getHistoricalPressure(const AInputEvent *e, size_t i, size_t h) { (void)e; (void)i; (void)h; return 1; }
float AMotionEvent_getPressure(const AInputEvent *e, size_t i) { (void)e; (void)i; return 1; }
int32_t AInputEvent_getDeviceId(const AInputEvent *e) { (void)e; return 1; }
int32_t AKeyEvent_getScanCode(const AInputEvent *e) { (void)e; return 0; }
int32_t AKeyEvent_getFlags(const AInputEvent *e) { (void)e; return 0; }
int32_t AKeyEvent_getKeyCode(const AInputEvent *e) { return e->keyCode; }
int32_t AKeyEvent_getAction(const AInputEvent *e) { return e->action; }
int32_t AKeyEvent_getMetaState(const AInputEvent *e) { return e->meta; }
int64_t AKeyEvent_getDownTime(const AInputEvent *e) { return e->downTime; }
int64_t AKeyEvent_getEventTime(const AInputEvent *e) { (void)e; return 0; }
int32_t AKeyEvent_getRepeatCount(const AInputEvent *e) { return e->repeat; }

/* ---- window ------------------------------------------------------------------ */

struct ANativeWindow { int w, h, posts, locked, format; uint32_t *px; };

int32_t ANativeWindow_setBuffersGeometry(ANativeWindow *w, int32_t a, int32_t b, int32_t f) {
  (void)a; (void)b;
  w->format = f;
  return 0;
}
int32_t ANativeWindow_getWidth(ANativeWindow *w) { return w->w; }
int32_t ANativeWindow_getHeight(ANativeWindow *w) { return w->h; }

int32_t ANativeWindow_lock(ANativeWindow *w, ANativeWindow_Buffer *b, ARect *dirty) {
  if (w->locked) { dprintf(realErr, "FAIL: locked twice\n"); _exit(1); }
  w->locked = 1;
  b->width = w->w; b->height = w->h; b->stride = w->w + 16;
  b->format = w->format; b->bits = w->px;
  /* like a real surface after a swap: sometimes everything is dirty */
  if (w->posts % 3 == 2 && dirty) { dirty->left = 0; dirty->top = 0;
    dirty->right = w->w; dirty->bottom = w->h; }
  return 0;
}

int32_t ANativeWindow_unlockAndPost(ANativeWindow *w) {
  w->locked = 0;
  w->posts++;
  return 0;
}

/* ---- configuration and activity ---------------------------------------------------- */

struct AConfiguration { int density; };
AConfiguration *AConfiguration_new(void) { return calloc(1, sizeof(AConfiguration)); }
void AConfiguration_fromAssetManager(AConfiguration *c, AAssetManager *m) {
  (void)m; c->density = 320;
}
int32_t AConfiguration_getDensity(AConfiguration *c) { return c->density; }

/* (0.99.59) the package's assets: one stored as it is -- in the middle of a file, as in an APK --, one deflated,
 * whose bytes are only read out, an empty one. `mockCopied`: how often the deflated one was read. */
struct AAsset { const char *name; int64_t len, at; };
volatile int mockCopied, mockAssetsOpen;
static char assetByte(int64_t i) { return (char)('a' + i % 23); }
AAssetManager *AAssetManager_fromJava(JNIEnv *env, jobject o) { (void)env; return (AAssetManager *)o; }
AAsset *AAssetManager_open(AAssetManager *m, const char *name, int mode) {
  (void)m; (void)mode;
  AAsset *a = calloc(1, sizeof *a);
  a->name = name;
  a->len = !strcmp(name, "kept.pack") ? 9000 : !strcmp(name, "sets/notes.txt") ? 150000 : !strcmp(name, "empty.txt") ? 0 : -1;
  if (a->len < 0) { free(a); return NULL; }
  mockAssetsOpen++;
  return a;
}
off64_t AAsset_getLength64(AAsset *a) { return a->len; }
void AAsset_close(AAsset *a) { mockAssetsOpen--; free(a); }
int AAsset_read(AAsset *a, void *buf, size_t n) {
  if (a->at == 0) mockCopied++;
  int64_t left = a->len - a->at;
  if ((int64_t)n > left) n = (size_t)left;
  if (n > 40000) n = 40000;                       /* (less than was asked for, as Android's may) */
  for (size_t i = 0; i < n; i++) ((char *)buf)[i] = assetByte(a->at + (int64_t)i);
  a->at += (int64_t)n;
  return (int)n;
}
int AAsset_openFileDescriptor64(AAsset *a, off64_t *start, off64_t *len) {
  if (strcmp(a->name, "kept.pack")) return -1;
  char path[] = "/tmp/retro-mock-apk-XXXXXX";
  int fd = mkstemp(path);
  if (fd < 0) return -1;
  unlink(path);
  *start = 4100;                                   /* (on no page's start) */
  *len = a->len;
  for (int64_t i = 0; i < a->len; i++) {
    char c = assetByte(i);
    if (pwrite(fd, &c, 1, 4100 + i) != 1) { close(fd); return -1; }
  }
  return fd;
}

void ANativeActivity_finish(ANativeActivity *a) { finishedAct = a; finished = 1; }
void ANativeActivity_showSoftInput(ANativeActivity *a, uint32_t f) { (void)a; (void)f; kbShown++; }
void ANativeActivity_hideSoftInput(ANativeActivity *a, uint32_t f) { (void)a; (void)f; kbHidden++; }

/* ---- a JNI that has no Java behind it ------------------------------------------------- */

static void *nothing(void) { return NULL; }
static int dummyClass;
static void *objectClass(void) { return &dummyClass; }
static JNINativeMethod natives[32];
static int nativeCount;
/* (the glue registers its natives in groups: each group added) */
static jint registerNatives(JNIEnv *env, jclass c, const JNINativeMethod *m, jint n) {
  (void)env; (void)c;
  for (int i = 0; i < n && nativeCount < 32; i++) natives[nativeCount++] = m[i];
  return 0;
}
/* a Java string here is { length, UTF-16 units } */
struct FakeString { jsize len; const jchar *chars; };
static jsize stringLength(JNIEnv *env, jstring s) { (void)env; return ((struct FakeString *)s)->len; }
static const jchar *stringChars(JNIEnv *env, jstring s, jboolean *copy) {
  (void)env; if (copy) *copy = 0; return ((struct FakeString *)s)->chars;
}
static void releaseChars(JNIEnv *env, jstring s, const jchar *c) { (void)env; (void)s; (void)c; }
static jstring newStringOf(JNIEnv *env, const jchar *u, jsize n) {
  (void)env;
  struct FakeString *s = malloc(sizeof *s);
  jchar *c = malloc(sizeof(jchar) * (size_t)(n + 1));
  memcpy(c, u, sizeof(jchar) * (size_t)n);
  s->len = n;
  s->chars = c;
  return (jstring)s;
}
/* ... as ASCII, a letter past it '?' */
static void asciiOf(jstring j, char *out, size_t room) {
  struct FakeString *s = (struct FakeString *)j;
  size_t k = 0;
  for (jsize i = 0; s && i < s->len && k + 1 < room; i++) out[k++] = s->chars[i] < 128 ? (char)s->chars[i] : '?';
  out[k] = 0;
}
#ifdef MOCK_IME
/* (android_ime.c's test: what the made-up service has waiting for the program, what the program did to the
 * made-up field) */
struct FakeBytes { jsize len; char bytes[1024]; };
static char imeWaits[1024];            /* (ime.heard's answer) */
static char imeDid[2048];              /* (each other call, a line each) */
static pthread_mutex_t imeMu = PTHREAD_MUTEX_INITIALIZER;
static jobject imeAsked(const char *n, jstring arg) {
  if (strncmp(n, "ime.", 4) != 0) return NULL;
  struct FakeBytes *b = calloc(1, sizeof *b);
  pthread_mutex_lock(&imeMu);
  if (strcmp(n, "ime.heard") == 0) {
    strcpy(b->bytes, imeWaits);
    imeWaits[0] = 0;
  } else {
    char a[256];
    asciiOf(arg, a, sizeof a);
    snprintf(imeDid + strlen(imeDid), sizeof imeDid - strlen(imeDid), "%s(%s)\n", n + 4, a);
    strcpy(b->bytes, "1");
  }
  pthread_mutex_unlock(&imeMu);
  b->len = (jsize)strlen(b->bytes);
  return (jobject)b;
}
static jsize arrayLength(JNIEnv *env, jarray a) { (void)env; return ((struct FakeBytes *)a)->len; }
static void byteRegion(JNIEnv *env, jbyteArray a, jsize at, jsize n, jbyte *out) {
  (void)env;
  memcpy(out, ((struct FakeBytes *)a)->bytes + at, (size_t)n);
}
#endif
#define CALL_METHOD ((jmethodID)0x53)
/* uirelaysCall: what the app tells the keyboard's side kept, all else not there */
static jobject callObject(JNIEnv *env, jobject o, jmethodID m, ...) {
  (void)env; (void)o;
  if (m != CALL_METHOD) return NULL;
  va_list ap;
  va_start(ap, m);
  jstring name = va_arg(ap, jstring), arg = va_arg(ap, jstring);
  va_end(ap);
  char n[64];
  asciiOf(name, n, sizeof n);
  if (strcmp(n, "input.around") == 0) asciiOf(arg, aroundNow, sizeof aroundNow);
  if (strcmp(n, "input.reset") == 0) resets++;
#ifdef MOCK_IME
  return imeAsked(n, arg);
#endif
  return NULL;
}
/* RetroActivity's methods the glue looks up: systemBars, isChangingConfigurations and uirelaysCall here */
#define BARS_METHOD ((jmethodID)0x51)
static volatile int barsCalls;
static volatile uint32_t barsTop, barsBottom;
#define CHANGING_METHOD ((jmethodID)0x52)
static volatile int changingConfig;    /* what isChangingConfigurations answers */
static volatile int methodsAsked;      /* (methods looked up that a keyboard's service has none of) */
static jmethodID methodId(JNIEnv *env, jclass c, const char *name, const char *sig) {
  (void)env; (void)c; (void)sig;
  static const char *const own[] = { "systemBars", "minimize", "hasStorage", "askStorage", "openFile", "decodeImage", "pointer", "uirelaysObject" };
  for (int i = 0; i < 8; i++) if (strcmp(name, own[i]) == 0) methodsAsked++;
  if (strcmp(name, "isChangingConfigurations") == 0) return CHANGING_METHOD;
  if (strcmp(name, "uirelaysCall") == 0) return CALL_METHOD;
  return strcmp(name, "systemBars") == 0 ? BARS_METHOD : NULL;
}
static jboolean callBoolean(JNIEnv *env, jobject o, jmethodID m, ...) {
  (void)env; (void)o;
  return m == CHANGING_METHOD && changingConfig;
}
static void callVoid(JNIEnv *env, jobject o, jmethodID m, ...) {
  (void)env; (void)o;
  if (m != BARS_METHOD) return;
  va_list ap;
  va_start(ap, m);
  barsTop = (uint32_t)va_arg(ap, jint);
  barsBottom = (uint32_t)va_arg(ap, jint);
  va_end(ap);
  barsCalls++;
}
static void *nativeNamed(const char *name) {
  for (int i = 0; i < nativeCount; i++)
    if (strcmp(natives[i].name, name) == 0) return natives[i].fnPtr;
  return NULL;
}
static jint attach(JavaVM *vm, JNIEnv **env, void *args);
static jint detach(JavaVM *vm) { (void)vm; return 0; }
static void *envTable[300];
static const struct JNINativeInterface *envPtr;
static struct JNIInvokeInterface vmTable;
static const struct JNIInvokeInterface *vmPtr = &vmTable;
static jint attach(JavaVM *vm, JNIEnv **env, void *args) {
  (void)vm; (void)args;
  *env = (JNIEnv *)&envPtr;
  return 0;
}

/* ---- the test ------------------------------------------------------------------------- */

extern void ANativeActivity_onCreate(ANativeActivity *, void *, size_t);

static void ms(int n) { struct timespec t = { n / 1000, (n % 1000) * 1000000L }; nanosleep(&t, NULL); }

static void check(int ok, const char *what) {
  dprintf(realErr, "%s: %s\n", ok ? "ok  " : "FAIL", what);
  if (!ok) _exit(1);
}

static void tap(AInputQueue *q, float x, float y) {
  send(q, (struct AInputEvent){ AINPUT_EVENT_TYPE_MOTION, AINPUT_SOURCE_TOUCHSCREEN,
                                AMOTION_EVENT_ACTION_DOWN, 0, 0, x, y });
  ms(60);
  send(q, (struct AInputEvent){ AINPUT_EVENT_TYPE_MOTION, AINPUT_SOURCE_TOUCHSCREEN,
                                AMOTION_EVENT_ACTION_UP, 0, 0, x, y });
  ms(150);
}

static void key(AInputQueue *q, int code) {
  send(q, (struct AInputEvent){ AINPUT_EVENT_TYPE_KEY, AINPUT_SOURCE_KEYBOARD,
                                AKEY_EVENT_ACTION_DOWN, code, 0, 0, 0 });
  send(q, (struct AInputEvent){ AINPUT_EVENT_TYPE_KEY, AINPUT_SOURCE_KEYBOARD,
                                AKEY_EVENT_ACTION_UP, code, 0, 0, 0 });
  ms(100);
}

static void setUp(void) {
  realErr = dup(2);
  for (int i = 0; i < 300; i++) envTable[i] = (void *)nothing;
#define SLOT(f) (offsetof(struct JNINativeInterface, f) / sizeof(void *))
  envTable[SLOT(GetObjectClass)] = (void *)objectClass;
  envTable[SLOT(RegisterNatives)] = (void *)registerNatives;
  envTable[SLOT(GetStringLength)] = (void *)stringLength;
  envTable[SLOT(GetStringChars)] = (void *)stringChars;
  envTable[SLOT(ReleaseStringChars)] = (void *)releaseChars;
  envTable[SLOT(GetMethodID)] = (void *)methodId;
  envTable[SLOT(CallVoidMethod)] = (void *)callVoid;
  envTable[SLOT(CallObjectMethod)] = (void *)callObject;
  envTable[SLOT(NewString)] = (void *)newStringOf;
  envTable[SLOT(CallBooleanMethod)] = (void *)callBoolean;
  setenv("RETRO_CAPTION", "1", 1);   /* the title bar, as on a phone */
  envPtr = (const struct JNINativeInterface *)envTable;
  memset(&vmTable, 0, sizeof vmTable);
  vmTable.AttachCurrentThread = attach;
  vmTable.DetachCurrentThread = detach;

}

#ifdef MOCK_IME
/* ---- a keyboard: the service in place of the activity (android_ime.c, retroui/ime) ---- */

#include <android/native_window_jni.h>
#include <android/asset_manager_jni.h>

extern void Java_org_retro_RetroIme_start(JNIEnv *, jclass, jobject, jobject, jstring, jint);
extern void Java_org_retro_RetroIme_window(JNIEnv *, jclass, jobject);
extern void Java_org_retro_RetroIme_resized(JNIEnv *, jclass);
extern void Java_org_retro_RetroIme_moved(JNIEnv *, jclass, jstring);

ANativeWindow *ANativeWindow_fromSurface(JNIEnv *env, jobject s) { (void)env; return (ANativeWindow *)s; }
void ANativeWindow_release(ANativeWindow *w) { (void)w; }
static jint javaVM(JNIEnv *env, JavaVM **vm) { (void)env; *vm = (JavaVM *)&vmPtr; return 0; }
static jobject same(JNIEnv *env, jobject o) { (void)env; return o; }
static const char *utfChars(JNIEnv *env, jstring s, jboolean *copy) { (void)env; (void)s; (void)copy; return "/tmp"; }

static JNIEnv *const E = (JNIEnv *)&envPtr;
static void hears(const char *s) {
  pthread_mutex_lock(&imeMu);
  if (imeWaits[0]) strcat(imeWaits, "\1");
  strcat(imeWaits, s);
  pthread_mutex_unlock(&imeMu);
  ((void (*)(JNIEnv *, jclass))nativeNamed("nativeWake"))(E, NULL);
}
static void finger(int kind, int x, int y) {
  ((void (*)(JNIEnv *, jclass, jint, jint, jint))nativeNamed("nativeTouch"))(E, NULL, kind, x, y);
}
static int did(const char *what) {
  pthread_mutex_lock(&imeMu);
  int at = strstr(imeDid, what) != NULL;
  pthread_mutex_unlock(&imeMu);
  return at;
}

int main(void) {
  setUp();
  envTable[SLOT(GetJavaVM)] = (void *)javaVM;
  envTable[SLOT(NewGlobalRef)] = (void *)same;
  envTable[SLOT(GetStringUTFChars)] = (void *)utfChars;
  envTable[SLOT(GetArrayLength)] = (void *)arrayLength;
  envTable[SLOT(GetByteArrayRegion)] = (void *)byteRegion;
  static int service, assets, files, again;
  Java_org_retro_RetroIme_start(E, NULL, (jobject)&service, (jobject)&assets, (jstring)&files, 34);
  ms(200);
  check(nativeNamed("nativeWake") != NULL && nativeNamed("nativeTouch") != NULL, "the service is the program's activity");
  check(methodsAsked == 0 && nativeNamed("nativeAccess") && !nativeNamed("nativeKey") && !nativeNamed("nativeWebChanged"),
        "nothing of an activity's looked for in it: no error in the log for each (0.99.51)");
  ANativeWindow w;
  memset(&w, 0, sizeof w);
  w.w = 640; w.h = 400;
  w.px = calloc((size_t)(w.w + 16) * w.h, 4);
  hears("draw");
  Java_org_retro_RetroIme_window(E, NULL, (jobject)&w);
  hears("field\t0\t2\t3\t96\t0\t0\torg.chat\tName");
  ms(500);
  check(strcmp(nameNow, "field kbText keDone kcWords name dark org.chat Name") == 0, "a field for a person's name");
  hears("field\t0\t5\t2\t33\t0\t0\torg.chat\tSay something");
  ms(500);
  check(w.posts > 0, "the keyboard draws in the service's window");
  check(did("drawn("), "... and says so once its first picture is there");
  check(strcmp(nameNow, "field kbText keSend kcSentences lines dark org.chat Say something") == 0, "the field it writes in is told");
  /* the first key; the second one pressed before it is let go */
  finger(0, 60, 60);
  ms(60);
  finger(2, 60, 60);
  finger(0, 220, 60);
  ms(60);
  finger(2, 220, 60);
  ms(200);
  check(did("commit(a)\ncommit(b)\n"), "two keys, the second down as the first is let go: both typed, in order");
  finger(0, 60, 200);
  ms(60);
  finger(2, 60, 200);
  ms(200);
  check(did("enter()"), "Enter as the field means it");
  hears("finger\t0\t3\t100\t80\t1234");
  ms(200);
  check(strstr(nameNow, "finger itDown 3 50 40 1234") != NULL, "each finger told, in the page's pixels");
  /* the window goes and comes: hidden, shown again */
  int before = w.posts;
  Java_org_retro_RetroIme_window(E, NULL, NULL);
  ms(100);
  check(!w.locked, "the window let go of when the keyboard hides");
  Java_org_retro_RetroIme_window(E, NULL, (jobject)&w);
  ms(300);
  check(w.posts > before, "... and drawn in when it is back");
  /* the service made again in the same process: the program goes on */
  Java_org_retro_RetroIme_start(E, NULL, (jobject)&again, (jobject)&assets, (jstring)&files, 34);
  finger(0, 60, 60);
  ms(60);
  finger(2, 60, 60);
  ms(200);
  check(did("enter()\ncommit(a)"), "the service made again: the program goes on in it");
  check(!finished && kbShown == 0, "no activity ended, no keyboard asked for");
  /* (0.99.51: the phone unlocked: the program's folder is its own again, and it is told) */
  Java_org_retro_RetroIme_moved(E, NULL, (jstring)&files);
  hears("unlocked");
  ms(200);
  check(strstr(nameNow, "unlocked now") != NULL, "the phone unlocked: told");
  dprintf(realErr, "android mock tests passed\n");
  _exit(0);
}
#else
ANativeWindow *ANativeWindow_fromSurface(JNIEnv *env, jobject s) { (void)env; (void)s; return NULL; }   /* (0.99.63: a live video's) */
int main(void) {
  setUp();
  ANativeActivityCallbacks cb;
  memset(&cb, 0, sizeof cb);
  ANativeActivity act;
  memset(&act, 0, sizeof act);
  act.callbacks = &cb;
  act.vm = (JavaVM *)&vmPtr;
  act.env = (JNIEnv *)&envPtr;
  mkdir("/tmp/retro-mock-data", 0755);
  mkdir("/tmp/retro-mock-data/files", 0755);
  act.internalDataPath = "/tmp/retro-mock-data/files";
  act.assetManager = (AAssetManager *)&dummyClass;
  act.sdkVersion = 34;

  ANativeActivity_onCreate(&act, NULL, 0);
  check(cb.onNativeWindowCreated && cb.onInputQueueCreated && cb.onDestroy,
        "the activity's callbacks are set");

  AInputQueue *q = newQueue();
  cb.onInputQueueCreated(&act, q);
  ANativeWindow win = { 600, 800, 0, 0, 0, NULL };
  win.px = calloc((size_t)(win.w + 16) * win.h, 4);
  cb.onNativeWindowCreated(&act, &win);
  ARect content = { 0, 50, 600, 800 };    /* a 50 pixel status bar */
  cb.onContentRectChanged(&act, &content);
  cb.onWindowFocusChanged(&act, 1);
  ms(400);
  for (int i = 0; i < 50 && win.posts == 0; i++) ms(100);   /* (a cold start: its fonts read) */
  check(win.posts > 0, "frames reach the window");
  uint32_t bg = win.px[(size_t)700 * (win.w + 16) + 590];
  check(bg == 0xFFFFFFFFu, "the window is white (Windows 3.1 background)");
  /* (0.99.51: see-through from its first image where one of the last runs laid a view under it) */
  if (getenv("MOCK_SEE_THROUGH")) check(win.format == WINDOW_FORMAT_RGBA_8888, "the window is see-through from its first image");
  else if (!getenv("MOCK_VIEW")) check(win.format == WINDOW_FORMAT_RGBX_8888, "the window takes RGBX pixels");
  /* the button: 2x zoom (320 dpi), under the status bar and the title bar */
  /* (the face: gray at the button's left, beside its label, somewhere
   * below the title bar -- 33 pixels tall at 2x) */
  int face = 0;
  for (int yy = 50 + 66; yy < 50 + 66 + 120 && !face; yy++)
    face = win.px[(size_t)yy * (win.w + 16) + 2 * 12] == 0xFFC0C0C0u;
  check(face, "the button face is drawn below the title bar");
  /* (the status bar over the title bar's navy, darker -- the kit's status bar color: navy mixed
   * a tenth with black; RGBX here, the blue in its third byte) */
  uint32_t sb = win.px[(size_t)10 * (win.w + 16) + 300];
  int sbBlue = (int)((sb >> 16) & 255);
  check((sb & 0xFF00FFFFu) == 0xFF000000u && sbBlue >= 0x60 && sbBlue < 0x80,
        "dark navy under the status bar (the title bar's color, darker)");
  check(barsCalls > 0 && (barsTop & 0xFFFF00) == 0 && (barsTop & 255) == sbBlue &&
        barsBottom == 0xFFFFFF,
        "the status bar is told it is over that navy, the navigation bar over white");

  tap(q, 2 * 20, 50 + 64 + 2 * 20);
  check(sawClick, "a tap on the button clicks it");

  tap(q, 2 * 20, 50 + 64 + 2 * (8 + 32 + 8 + 10));    /* the edit field */
  check(kbShown > 0, "an edit field with the focus shows the soft keyboard");
  key(q, AKEYCODE_MOVE_END);
  key(q, AKEYCODE_DEL);
  key(q, AKEYCODE_DEL);
  key(q, AKEYCODE_DEL);
  check(sawText, "Backspace on the keyboard edits the field");
  check(nativeNamed("nativeText") && nativeNamed("nativeInsets"),
        "the Java activity's native methods are registered");
  check(nativeNamed("nativeAccess") && nativeNamed("nativeCompose") && nativeNamed("nativeKey"),
        "the screen reader's and the keyboard's natives are registered");
  {                                             /* Gboard sends Arabic as text */
    static const jchar salam[] = { 0x0633, 0x0644, 0x0627, 0x0645 };
    struct FakeString fs = { 4, salam };
    void (*text)(JNIEnv *, jclass, jstring) =
      (void (*)(JNIEnv *, jclass, jstring))nativeNamed("nativeText");
    text((JNIEnv *)&envPtr, NULL, (jstring)&fs);
    ms(200);
    check(sawArabic, "text from the Java side reaches the focused field");
  }
  {                                             /* the keyboard composes (RetroInput) */
    static const jchar ka[] = { 0x0643, 0x062A };
    struct FakeString fs = { 2, ka };
    void (*compose)(JNIEnv *, jclass, jstring, jint) =
      (void (*)(JNIEnv *, jclass, jstring, jint))nativeNamed("nativeCompose");
    compose((JNIEnv *)&envPtr, NULL, (jstring)&fs, 2);
    ms(200);
    check(sawCompose, "what the keyboard composes reaches the focused field");
    compose((JNIEnv *)&envPtr, NULL, NULL, 0);
    void (*keyOf)(JNIEnv *, jclass, jint, jboolean) =
      (void (*)(JNIEnv *, jclass, jint, jboolean))nativeNamed("nativeKey");
    keyOf((JNIEnv *)&envPtr, NULL, AKEYCODE_DEL, 1);
    keyOf((JNIEnv *)&envPtr, NULL, AKEYCODE_DEL, 0);
    ms(200);
    check(sawKey, "the keyboard's Delete, sent as a key, edits the field");
    /* (0.99.50, Naqra's 4) words and keys in one go, in the order they were said: a word typed, taken
     * back, another in its place */
    void (*text)(JNIEnv *, jclass, jstring) =
      (void (*)(JNIEnv *, jclass, jstring))nativeNamed("nativeText");
    jint (*said)(JNIEnv *, jclass) = (jint (*)(JNIEnv *, jclass))nativeNamed("nativeSaid");
    check(said != NULL, "how much the keyboard said: known to its side");
    static const jchar teh[] = { ' ', 't', 'e', 'h' }, he[] = { 'h', 'e' };
    struct FakeString fteh = { 4, teh }, fhe = { 2, he };
    text((JNIEnv *)&envPtr, NULL, (jstring)&fteh);
    for (int i = 0; i < 2; i++) {
      keyOf((JNIEnv *)&envPtr, NULL, AKEYCODE_DEL, 1);
      keyOf((JNIEnv *)&envPtr, NULL, AKEYCODE_DEL, 0);
    }
    text((JNIEnv *)&envPtr, NULL, (jstring)&fhe);
    ms(300);
    check(strcmp(nameNow, "don the") == 0, "a word taken back and another put in its place, in order");
    char want[64];
    snprintf(want, sizeof want, "%d\t7\tdon the\t\t", (int)said((JNIEnv *)&envPtr, NULL));
    check(strcmp(aroundNow, want) == 0, "the keyboard told what is before the caret, and how much of its own words that has");
    /* a press while it composes: the word is settled in the box first */
    static const jchar end[] = { ' ', 'e', 'n', 'd' };
    struct FakeString fend = { 4, end };
    compose((JNIEnv *)&envPtr, NULL, (jstring)&fend, 4);
    ms(200);
    check(strcmp(nameNow, "don the") == 0, "a word being composed is not the text's yet");
    int r0 = resets;
    tap(q, 2 * 20, 50 + 64 + 2 * (8 + 32 + 8 + 10));
    check(strcmp(nameNow, "don the end") == 0 && resets == r0 + 1,
          "a press settles the word being composed, and the keyboard's side of it is dropped");
    /* a page pasted from the keyboard's clipboard: longer than the queue of events */
    key(q, AKEYCODE_MOVE_END);
    jchar *page = malloc(sizeof(jchar) * 3000);
    for (int i = 0; i < 3000; i++) page[i] = (jchar)('a' + i % 26);
    struct FakeString fpage = { 3000, page };
    text((JNIEnv *)&envPtr, NULL, (jstring)&fpage);
    ms(600);
    check(nameLen == 3011 && strncmp(nameNow, "don the endabc", 14) == 0,
          "a long text comes whole");
  }
  /* a cancelled touch (a system gesture) does not click */
  send(q, (struct AInputEvent){ AINPUT_EVENT_TYPE_MOTION, AINPUT_SOURCE_TOUCHSCREEN,
                                AMOTION_EVENT_ACTION_DOWN, 0, 0, 2 * 20, 50 + 64 + 2 * 20 });
  ms(60);
  send(q, (struct AInputEvent){ AINPUT_EVENT_TYPE_MOTION, AINPUT_SOURCE_TOUCHSCREEN,
                                AMOTION_EVENT_ACTION_CANCEL, 0, 0, 2 * 20, 50 + 64 + 2 * 20 });
  ms(150);
  check(!clicks2, "a cancelled touch does not click the button");
  key(q, AKEYCODE_VOLUME_UP);
  check(lastHandled == 0, "volume keys go on to the system");
  key(q, AKEYCODE_MEDIA_NEXT);
  check(lastHandled == 0, "media keys go on to the music app");
  tap(q, 2 * 20, 50 + 64 + 2 * 20);                   /* the button again */
  check(kbHidden > 0, "leaving the field hides the keyboard");

  int before = win.posts;
  cb.onNativeWindowDestroyed(&act, &win);
  ms(150);
  check(sawPause, "losing the window pauses the app");
  win.w = 800; win.h = 600;                      /* turned to landscape */
  cb.onNativeWindowCreated(&act, &win);
  ms(300);
  check(win.posts > before, "a new window gets a new frame");
  check(win.px[(size_t)590 * (win.w + 16) + 790] == 0xFFFFFFFFu,
        "the frame fills the turned window");

  {                                             /* (0.99.56) the night mode told, and that something changed */
    int uirelays_configured(int *night);
    void (*configured)(JNIEnv *, jclass, jint) = (void (*)(JNIEnv *, jclass, jint))nativeNamed("nativeConfigured");
    int night = 9, before = uirelays_configured(&night);
    check(configured != NULL && night == -1, "the night mode: not told yet");
    if (configured) {
      configured((JNIEnv *)&envPtr, NULL, 1);
      check(uirelays_configured(&night) == before + 1 && night == 1, "... dark, told by the activity");
      configured((JNIEnv *)&envPtr, NULL, 0);
      check(uirelays_configured(&night) == before + 2 && night == 0, "... and light again");
    }
  }
  {                                             /* insets from the Java side */
    void (*insets)(JNIEnv *, jclass, jint, jint, jint, jint) =
      (void (*)(JNIEnv *, jclass, jint, jint, jint, jint))nativeNamed("nativeInsets");
    insets((JNIEnv *)&envPtr, NULL, 100, 0, 0, 0);
    ms(300);
    /* (the first gray at the left -- the title bar's menu box -- is below
     * the 100 pixels of the bar now, not at 50 + 12 as before) */
    int first = -1;
    for (int yy = 0; yy < 400 && first < 0; yy++)
      if (win.px[(size_t)yy * (win.w + 16) + 2 * 12] == 0xFFC0C0C0u) first = yy;
    check(first >= 100, "the system bar insets move the content down");
    /* the picture in a surface view 40 down its window (a free window's title bar over it):
     * a touch there is moved by it, one on the title bar left to the window's views */
    void (*surfaceAt)(JNIEnv *, jclass, jint, jint) =
      (void (*)(JNIEnv *, jclass, jint, jint))nativeNamed("nativeSurfaceAt");
    check(surfaceAt != NULL, "the picture's place in its window: told by the activity");
    if (surfaceAt) {
      surfaceAt((JNIEnv *)&envPtr, NULL, 0, 40);
      ms(300);
      send(q, (struct AInputEvent){ AINPUT_EVENT_TYPE_MOTION, AINPUT_SOURCE_TOUCHSCREEN,
                                    AMOTION_EVENT_ACTION_DOWN, 0, 0, 400, 20 });
      ms(60);
      int onBar = lastHandled;
      send(q, (struct AInputEvent){ AINPUT_EVENT_TYPE_MOTION, AINPUT_SOURCE_TOUCHSCREEN,
                                    AMOTION_EVENT_ACTION_UP, 0, 0, 400, 20 });
      ms(60);
      int barUp = lastHandled;
      send(q, (struct AInputEvent){ AINPUT_EVENT_TYPE_MOTION, AINPUT_SOURCE_TOUCHSCREEN,
                                    AMOTION_EVENT_ACTION_DOWN, 0, 0, 400, 300 });
      ms(60);
      int inside = lastHandled;
      send(q, (struct AInputEvent){ AINPUT_EVENT_TYPE_MOTION, AINPUT_SOURCE_TOUCHSCREEN,
                                    AMOTION_EVENT_ACTION_UP, 0, 0, 400, 300 });
      ms(150);
      check(onBar == 0 && barUp == 0, "a touch on the title bar over the picture: left to the window's frame");
      check(inside == 1, "... one on the picture: the app's");
      surfaceAt((JNIEnv *)&envPtr, NULL, 0, 0);
      ms(300);
    }
  }
  {                                             /* (0.99.56) one press of Back is one Back */
    void (*keyOf)(JNIEnv *, jclass, jint, jboolean) =
      (void (*)(JNIEnv *, jclass, jint, jboolean))nativeNamed("nativeKey");
    struct AInputEvent d = { AINPUT_EVENT_TYPE_KEY, AINPUT_SOURCE_KEYBOARD, AKEY_EVENT_ACTION_DOWN, AKEYCODE_BACK, 0, 0, 0, 0, 0 };
    struct AInputEvent u = d;
    u.action = AKEY_EVENT_ACTION_UP;
    struct timespec t;
#define PRESSED() (clock_gettime(CLOCK_MONOTONIC, &t), (int64_t)t.tv_sec * 1000000000LL + t.tv_nsec)
#define LISTENER() (keyOf((JNIEnv *)&envPtr, NULL, AKEYCODE_BACK, 1), keyOf((JNIEnv *)&envPtr, NULL, AKEYCODE_BACK, 0))
    mockTakesBack = 1;
    d.downTime = u.downTime = PRESSED();
    send(q, d); send(q, u); ms(200);
    check(backs == 1, "Back as a key, whole: one");
    LISTENER(); ms(200);
    check(backs == 2, "the gesture, told by its listener: one");
    d.downTime = PRESSED(); ms(3);
    send(q, d); ms(200);
    int atPress = backs;
    LISTENER(); ms(200);
    check(atPress == 3 && backs == 3, "Android 16's buttons, the press to the input and the letting go to the listener: one");
    d.downTime = PRESSED(); ms(3);
    LISTENER(); send(q, d); ms(200);
    check(backs == 4, "... the same with the listener heard first");
    d.downTime = u.downTime = PRESSED(); ms(3);
    send(q, d); d.repeat = 1; send(q, d); send(q, d); send(q, u); d.repeat = 0; ms(200);
    check(backs == 5, "held down: one");
    d.downTime = PRESSED(); ms(3);
    send(q, d); ms(100);
    keyOf((JNIEnv *)&envPtr, NULL, AKEYCODE_BACK, 0);
    LISTENER(); ms(200);
    check(backs == 7, "a press given up, then the gesture: two");
    /* (0.99.57) Back left to Android (`setBackPreview` on the first page): its key is not the app's too */
    void (*left)(JNIEnv *, jclass, jboolean) = (void (*)(JNIEnv *, jclass, jboolean))nativeNamed("nativeBackLeft");
    left((JNIEnv *)&envPtr, NULL, 1);
    d.downTime = u.downTime = PRESSED(); ms(3);
    send(q, d); send(q, u); ms(200);
    check(backs == 7, "Back left to Android: none");
    left((JNIEnv *)&envPtr, NULL, 0);
    d.downTime = u.downTime = PRESSED(); ms(3);
    send(q, d); send(q, u); ms(200);
    check(backs == 8, "... and taken again: one");
    mockTakesBack = 0;
  }
  /* one more activity while the app runs (made beside it, or in its place):
   * the app goes on in it, the first one finished */
  ANativeActivityCallbacks cb2;
  memset(&cb2, 0, sizeof cb2);
  ANativeActivity act2 = act;
  act2.callbacks = &cb2;
  finishedAct = NULL;
  finished = 0;
  ANativeActivity_onCreate(&act2, NULL, 0);
  check(cb2.onDestroy && cb2.onNativeWindowCreated, "a second activity while the app runs takes the app");
  check(finishedAct == &act, "... the first one is finished");
  check(starts == 1, "... and the app's start does not run again");
  ms(200);
  sawPause = 0;
  cb.onNativeWindowDestroyed(&act, &win);        /* (the old one's window going: not the app's) */
  cb.onWindowFocusChanged(&act, 0);
  ms(200);
  check(!sawPause, "the old activity's callbacks are let go");
  AInputQueue *q2 = newQueue();
  cb2.onInputQueueCreated(&act2, q2);
  ANativeWindow win2 = { 600, 800, 0, 0, 0, NULL };
  win2.px = calloc((size_t)(win2.w + 16) * win2.h, 4);
  cb2.onNativeWindowCreated(&act2, &win2);
  cb2.onWindowFocusChanged(&act2, 1);
  ms(600);
  check(win2.posts > 0, "the app draws in the new activity's window");
  cb.onDestroy(&act);                            /* (the old one's end: the process goes on) */
  check(1, "the old activity's end leaves the process to the app");
  int p = win2.posts;
  cb2.onNativeWindowRedrawNeeded(&act2, &win2);
  ms(300);
  check(win2.posts > p, "the app goes on drawing");
  /* the system makes the activity again (a change it cannot hand it, such
   * as new paths for its resources): the app waits for the new one */
  cb2.onWindowFocusChanged(&act2, 0);
  cb2.onNativeWindowDestroyed(&act2, &win2);
  cb2.onInputQueueDestroyed(&act2, q2);
  static int fakeObject;
  act2.clazz = (jobject)&fakeObject;
  changingConfig = 1;
  finishedAct = NULL;
  finished = 0;
  cb2.onDestroy(&act2);                          /* (a plain end would end the process here) */
  changingConfig = 0;
  check(1, "the activity made again leaves the app running");
  ms(200);
  ANativeActivityCallbacks cbR;
  memset(&cbR, 0, sizeof cbR);
  ANativeActivity actR = act;
  actR.callbacks = &cbR;
  ANativeActivity_onCreate(&actR, NULL, 0);
  check(cbR.onDestroy && cbR.onNativeWindowCreated, "the new activity takes the app");
  check(finishedAct == NULL, "... nothing is finished");
  check(starts == 1, "... and the app's start does not run again");
  AInputQueue *qR = newQueue();
  cbR.onInputQueueCreated(&actR, qR);
  ANativeWindow winR = { 600, 800, 0, 0, 0, NULL };
  winR.px = calloc((size_t)(winR.w + 16) * winR.h, 4);
  cbR.onNativeWindowCreated(&actR, &winR);
  cbR.onWindowFocusChanged(&actR, 1);
  ms(600);
  check(winR.posts > 0, "the app draws in the activity made again");
  finished = 0;
  key(qR, AKEYCODE_BACK);
  ms(300);
  check(finished && finishedAct == &actR, "Back closes the app, which finishes its activity");
  {                                             /* a new activity before the old one's end */
    ANativeActivityCallbacks cb3;
    memset(&cb3, 0, sizeof cb3);
    ANativeActivity act3 = act;
    act3.callbacks = &cb3;
    ANativeActivity_onCreate(&act3, NULL, 0);
    check(cb3.onDestroy && cb3.onNativeWindowCreated, "an activity after the app ended takes it");
    cbR.onDestroy(&actR);                        /* (the old one's: the process is the new one's) */
    check(1, "the old activity's end leaves the process to the new one");
    AInputQueue *q3 = newQueue();
    cb3.onInputQueueCreated(&act3, q3);
    ANativeWindow win3 = { 600, 800, 0, 0, 0, NULL };
    win3.px = calloc((size_t)(win3.w + 16) * win3.h, 4);
    cb3.onNativeWindowCreated(&act3, &win3);
    cb3.onWindowFocusChanged(&act3, 1);
    ms(600);
    check(starts == 2, "the app starts again in the same process");
    check(win3.posts > 0, "... and draws in the new activity's window");
    finished = 0;
    key(q3, AKEYCODE_BACK);
    ms(300);
    check(finished && finishedAct == &act3, "Back closes it again");
    dprintf(realErr, "android mock tests passed\n");
    cb3.onDestroy(&act3);                        /* ends the process */
  }
  return 1;
}
#endif
