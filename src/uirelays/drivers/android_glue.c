/* android_glue.c -- the Android side of the uirelays NativeActivity driver.
 *
 * Android starts a NativeActivity, which loads libmain.so and calls
 * ANativeActivity_onCreate on the UI thread. We start the app on a thread
 * of its own -- it runs NimMain(), so the app's ordinary main loop -- and
 * turn the activity's callbacks and input into a queue of simple events the
 * Nim driver reads. Pixels go into a shadow buffer and from there into the
 * window with ANativeWindow_lock. Java services (clipboard, text with the
 * system font, opening links, key characters) are reached over JNI.
 *
 * The activity can be a plain NativeActivity, or a small subclass of it
 * (android/UiRelaysActivity.java) for what C cannot reach: text without key
 * codes from the soft keyboard (Arabic, emoji), showing the keyboard, and
 * the insets of the system bars and the keyboard. Its native methods are
 * registered here; the methods it lacks are simply not used.
 *
 * A job of the system (the app's JobService) may start the process without
 * an activity, for the app's background check: see "the background check"
 * below.
 */

#include <android/native_activity.h>
#include <android/looper.h>
#include <android/input.h>
#include <android/keycodes.h>
#include <android/native_window.h>
#include <android/native_window_jni.h>
#include <android/configuration.h>
#include <android/log.h>
#include <android/asset_manager.h>
#include <android/asset_manager_jni.h>
#include <jni.h>
#include <math.h>
#include <pthread.h>
#include <unistd.h>
#include <string.h>
#include <stdlib.h>
#include <stdio.h>
#include <stdint.h>
#include <time.h>
#include <dlfcn.h>
#include <sys/resource.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>

#define TAG "uirelays"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, TAG, __VA_ARGS__)

extern void NimMain(void);

/* Events for the Nim side; keep in sync with android_driver.nim. */
enum {
  UR_NONE, UR_MOVE, UR_DOWN, UR_UP, UR_WHEEL, UR_KEYDOWN, UR_KEYUP,
  UR_TEXT, UR_RESIZE, UR_METRICS, UR_FOCUS, UR_UNFOCUS, UR_PAUSE,
  UR_RESUME, UR_QUIT, UR_GESTURE, UR_COMPOSE
  /* UR_GESTURE: two fingers -- x, y their middle, button the phase (0
   * begun, 1 moved, 2 ended), pressure the scale since the last one, tilt
   * and azimuth how far the middle moved, clicks and key the first finger's place from the middle; UR_COMPOSE: what the keyboard
   * composes changed (uirelays_compose_take) */
};

typedef struct {
  int32_t kind, x, y, button, clicks, key, meta;
  char text[8];
  float pressure, tilt, azimuth, twist;   /* a pen's (pressure < 0: not a pen) */
  int64_t time;                           /* (0.99.25) when it happened: CLOCK_MONOTONIC ms, 0 not known */
  int64_t moveUs;                         /* (0.99.26) a move: when its place was, us -- the latest's of those
                                             joined --; 0 not known */
} UrEvent;

enum {
  CMD_INPUT = 1, CMD_WINDOW, CMD_RESIZE, CMD_RECT, CMD_FOCUS, CMD_UNFOCUS,
  CMD_CONFIG, CMD_DESTROY, CMD_START, CMD_STOP, CMD_TEXT, CMD_ACCESS,
  CMD_TOUCH
};

#define QN 512
#define LOOPER_ID_CMD 1
#define LOOPER_ID_INPUT 2

static struct {
  ANativeActivity *activity;
  JNIEnv *env;                       /* of the app thread */
  pthread_t appThread;
  pthread_mutex_t mu;
  pthread_cond_t cond;
  int msgread, msgwrite;
  ALooper *looper;
  AInputQueue *queue, *pendingQueue;
  ANativeWindow *window, *pendingWindow;
  ARect rect, pendingRect;
  AConfiguration *config;
  int running, finished, destroyRequested;
  int density, winW, winH;
  int toldDensity;            /* (as the activity was told of a change: `nativeDensity`; 0 not since it came) */
  /* events for Nim */
  UrEvent q[QN];
  int qHead, qLen;
  /* pixels */
  uint32_t *shadow;
  int shW, shH, dirty0, dirty1;
  struct { int x, y, w, h; } clip, clipStack[8];
  int clipDepth;
  /* gestures */
  int64_t lastDownT;
  int lastDownX, lastDownY, clicks, pointerId, downButton;
  int lastDownButton;      /* (clicks are counted for one button at a time) */
  float wheelX, wheelY;    /* the wheel's turns not a notch yet (a touch pad's) */
  /* two fingers: their ids, their last middle and distance; a gesture over,
   * the finger left waits to be lifted (no new press) */
  int g2, g2a, g2b, g2wait;
  float g2x, g2y, g2d;
  int keyboardShown, reshow;
  /* from the Java side (UI thread), under mu */
  int insets[4], haveInsets;
  int stopped;                /* the activity is not seen (onStop .. onStart) */
  /* where the app's picture is in its window (RetroActivity's surface view: a free window's
   * title bar over it); touches are moved by it (UI thread writes, app thread reads) */
  volatile int surfX, surfY;
  int beside;              /* the touch now came down beside the picture: the window's views have it */
  char *inbox;
  size_t inboxLen;
  /* JNI: cached classes and methods (global references) */
  jclass keyEventCls, paintCls, canvasCls, bitmapCls, clipDataCls,
         intentCls, uriCls;
  jmethodID keyEventInit, getUnicodeChar, keyboardMethod, keyboardKindMethod;
  int kbKind, kbEnter;     /* the keyboard a field wants (uirelays_keyboard_kind) */
  /* UiRelaysActivity's services */
  jmethodID fullMethod, barsMethod, minimizeMethod, hasStorageMethod, askStorageMethod,
            openFileMethod, decodeImageMethod, callMethod, pointerMethod, objectMethod;
  uint32_t barTop, barBottom;
  int barsKnown;
  jobject clipMgr, bitmapConfig;
  jmethodID getPrimaryClip, setPrimaryClip, getItemCount, getItemAt,
            coerceToText, toString, newPlainText, newHtmlText, getHtmlText;
  jmethodID paintInit, setTextSize, setColor, measureText, getAscent;
  jclass typefaceCls;
  jmethodID setTypeface, faceFromStyle;
  jmethodID createBitmap, canvasInit, drawColor, drawText, getPixels,
            recycle, eraseColor;
  jobject textBmp, textCanvas;       /* (the system font's runs drawn in: kept, grown) */
  jintArray textArr;
  int textW, textH, textArrN;
  uint32_t *textPx;                  /* (... their pixels read here) */
  int textPxN;
  jmethodID intentInit, addFlags, uriParse, startActivity;
  jobject paint;                     /* reused Paint */
  int paintSize;
  /* An activity the system makes again (a change it cannot hand the old
   * one, such as new paths for its resources: Activity.isChangingConfigurations):
   * from the old one's end to the new one's start the app goes on, with no
   * window, and `activity` points at `gone`, a copy of the old one's fields
   * (its own is freed when its end returns). Calls to the activity wait for
   * the new one meanwhile (`liveActivity`). */
  int relaunching;
  ANativeActivity gone;
  jobject goneObj;                   /* (`gone.clazz`: a global reference of the glue's own) */
  char *goneData;                    /* (`gone.internalDataPath`, copied) */
  jmethodID changingMethod;          /* Activity.isChangingConfigurations */
  pthread_t uiThread;
} g;

/* (a touch's place on the app's picture: in the window, less where the picture is in it) */
static float evX(const AInputEvent *ev, size_t i) { return AMotionEvent_getX(ev, i) - (float)g.surfX; }
static float evY(const AInputEvent *ev, size_t i) { return AMotionEvent_getY(ev, i) - (float)g.surfY; }

/* ---- the background check -------------------------------------------------
 * A job of the system (the app's JobService) may start this process with no
 * activity: the app's start (NimMain) then runs on a thread of its own, the
 * host, until the app registers its check (onBackgroundCheck) or asks for its
 * window, and waits there; the check runs on the job's thread. NimMain runs
 * once a process: an activity created later makes the host its app thread,
 * which goes on from where it waited. With the activity there first, the job
 * only runs the check, beside the app. Outside `g`, which every activity
 * clears. */

enum { BG_NONE, BG_STARTING, BG_PARKED, BG_APP, BG_ENDED };

static struct {
  pthread_mutex_t mu;
  pthread_cond_t cond;
  int nim;                 /* NimMain: 0 not run, 1 by the activity's thread, 2 by the host */
  int state;               /* the host's: BG_* */
  int appWanted;           /* an activity came: the host becomes its app thread */
  JavaVM *vm;
  JNIEnv *hostEnv;
  jclass cls;              /* the job's class */
  jmethodID call;          /* its static uirelaysCall: the Java parts without an activity */
  char dataDir[1024];      /* the app's files folder (the activity's internalDataPath) */
} bg = { PTHREAD_MUTEX_INITIALIZER, PTHREAD_COND_INITIALIZER };

static __thread int bgIsHost;      /* this thread is the host */

/* The app's: runs its background check once, 1 when it ran (absent when the
 * app has none) */
extern int uirelays_background_check(void) __attribute__((weak));

/* 0x00RRGGBB -> the window's bytes R, G, B, X (0xFFBBGGRR) and back */
static int alphaOn;    /* the window shows what is behind it (uirelays_set_alpha): its alpha kept */

static inline uint32_t toWindow(uint32_t c) {
  return (alphaOn ? (c & 0xFF000000u) : 0xFF000000u) |
         ((c & 0xFF) << 16) | (c & 0xFF00) | ((c >> 16) & 0xFF);
}
static inline uint32_t fromWindow(uint32_t c) {
  return ((c & 0xFF) << 16) | (c & 0xFF00) | ((c >> 16) & 0xFF);
}

/* The frame lent to the program (uirelays_lock_surface): drawn straight in the program's colors,
 * 0x00RRGGBB -- put in the window's own in the one copy the screen's buffer needs (refresh), not
 * copied in first. A picture put (uirelays_blit) is the frame in the window's colors again. */
static int g_lent;
static inline uint32_t shadowOf(uint32_t c) { return g_lent ? (c & 0xFFFFFFu) : toWindow(c); }
static inline uint32_t colorOf(uint32_t s) { return g_lent ? (s & 0xFFFFFFu) : fromWindow(s); }

static int64_t nowMs(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return (int64_t)t.tv_sec * 1000 + t.tv_nsec / 1000000;
}

/* ---- the event queue (app thread only) --------------------------------- */

static int64_t g_evTime;     /* (0.99.25: the input event being read: its time, ms; 0 none) */
static int64_t g_evUs;       /* (0.99.26: ... in us, for a move's place) */

/* (0.99.50) 1 where a service of the app's stands in for its activity (android_ime.c: a keyboard) */
int uirelays_service = 0;

static UrEvent *push(int kind) {
  if (g.qLen == QN) { g.qHead = (g.qHead + 1) % QN; g.qLen--; }
  UrEvent *e = &g.q[(g.qHead + g.qLen) % QN];
  g.qLen++;
  memset(e, 0, sizeof *e);
  e->kind = kind;
  e->pressure = -1;          /* (0.99.54: no pen, unless `withPen` says so: every finger that lifted was one) */
  if (kind >= UR_MOVE && kind <= UR_TEXT) e->time = g_evTime;
  if (kind == UR_MOVE) e->moveUs = g_evUs;
  return e;
}

static UrEvent *lastQueued(void) {
  return g.qLen ? &g.q[(g.qHead + g.qLen - 1) % QN] : NULL;
}

static void inboxGoesOn(void);

static int pop(UrEvent *out) {
  if (!g.qLen) return 0;
  *out = g.q[g.qHead];
  g.qHead = (g.qHead + 1) % QN;
  g.qLen--;
  inboxGoesOn();
  return 1;
}

static int g_mouse;          /* the pointer of the event being read is a mouse */
static int g_meta;           /* ... and the keyboard's modifiers with it (AMETA_*) */

static int g_penButton;      /* (0.99.54) the button on a pen's side held: 0x200 the first, 0x400 the other */

/* An event's `meta`: the modifiers held, 0x100 for a mouse or a pen, 0x200 and 0x400 for a pen's
   buttons (no AMETA_ bit is one of these). */
static int pointerMeta(void) { return (g_meta & ~0x700) | (g_mouse ? 0x100 : 0) | g_penButton; }

/* The pen of the event being read: pressure, tilt, azimuth, twist. */
static float g_pen[4] = {-1, 0, 0, 0};

static void penOf(AInputEvent *ev, size_t i) {
  /* a stylus (or its eraser end): how hard, how far it leans and which way */
  int tool = AMotionEvent_getToolType(ev, i);
  if (tool == AMOTION_EVENT_TOOL_TYPE_STYLUS || tool == AMOTION_EVENT_TOOL_TYPE_ERASER) {
    g_pen[0] = AMotionEvent_getPressure(ev, i);
    if (g_pen[0] < 0) g_pen[0] = 0;
    g_pen[1] = AMotionEvent_getAxisValue(ev, AMOTION_EVENT_AXIS_TILT, i);
    /* Android: 0 when the pen points up the screen, + to the right. */
    g_pen[2] = AMotionEvent_getAxisValue(ev, AMOTION_EVENT_AXIS_ORIENTATION, i) - 1.5707963f;
    g_pen[3] = tool == AMOTION_EVENT_TOOL_TYPE_ERASER ? -1 : 0;
  } else {
    g_pen[0] = -1; g_pen[1] = 0; g_pen[2] = 0; g_pen[3] = 0;
  }
}

static int isPen(int tool) { return tool == AMOTION_EVENT_TOOL_TYPE_STYLUS || tool == AMOTION_EVENT_TOOL_TYPE_ERASER; }

static void withPen(UrEvent *e) {
  e->pressure = g_pen[0]; e->tilt = g_pen[1]; e->azimuth = g_pen[2]; e->twist = g_pen[3];
}

static void pushMove(int x, int y) {
  UrEvent *l = lastQueued();
  if (l && l->kind == UR_MOVE) {
    l->x = x; l->y = y; l->meta = pointerMeta();
    withPen(l);
    if (!l->time) l->time = g_evTime;   /* (the first one's time kept: the move waited since) */
    l->moveUs = g_evUs;                 /* (0.99.26: the place's own time: the latest's) */
    return;
  }
  UrEvent *e = push(UR_MOVE);
  e->x = x; e->y = y;
  e->meta = pointerMeta();
  withPen(e);
}

/* (0.99.54) A pen's moves, each a move of its own, those between two frames too: a digitizer says where its pen
   is two to four times as often as the screen is drawn, and joined into the last one a quick curve had corners.
   With the queue filling up -- the app busy a good while -- they are joined, as a finger's are. */
static void pushPenMoves(AInputEvent *ev, size_t i) {
  size_t n = AMotionEvent_getHistorySize(ev);
  int64_t us = g_evUs;
  if (g.qLen + (int)n < QN / 2)
    for (size_t h = 0; h < n; h++) {
      g_evUs = AMotionEvent_getHistoricalEventTime(ev, h) / 1000;
      UrEvent *e = push(UR_MOVE);
      e->x = (int)(AMotionEvent_getHistoricalX(ev, i, h) - (float)g.surfX);
      e->y = (int)(AMotionEvent_getHistoricalY(ev, i, h) - (float)g.surfY);
      e->meta = pointerMeta();
      withPen(e);
      e->pressure = AMotionEvent_getHistoricalPressure(ev, i, h);
      if (e->pressure < 0) e->pressure = 0;
    }
  g_evUs = us;
  if (g.qLen < QN / 2) {
    UrEvent *e = push(UR_MOVE);
    e->x = (int)evX(ev, i); e->y = (int)evY(ev, i);
    e->meta = pointerMeta();
    withPen(e);
  } else pushMove((int)evX(ev, i), (int)evY(ev, i));
}

static void pushResize(void) {
  UrEvent *l = lastQueued();
  if (l && l->kind == UR_RESIZE) return;
  UrEvent *e = push(UR_RESIZE);
  e->x = g.winW; e->y = g.winH;
}

/* ---- JNI helpers --------------------------------------------------------- */

static int jniFailed(JNIEnv *env) {
  if ((*env)->ExceptionCheck(env)) {
    (*env)->ExceptionDescribe(env);
    (*env)->ExceptionClear(env);
    return 1;
  }
  return 0;
}

static jclass globalClass(JNIEnv *env, const char *name) {
  jclass c = (*env)->FindClass(env, name);
  if (!c || jniFailed(env)) { LOGE("class %s not found", name); return NULL; }
  jclass gc = (jclass)(*env)->NewGlobalRef(env, c);
  (*env)->DeleteLocalRef(env, c);
  return gc;
}

/* UTF-8 <-> Java strings (UTF-16, so emoji and Arabic survive intact). */
static jstring newString(JNIEnv *env, const char *s, int n) {
  jchar *u = (jchar *)malloc(sizeof(jchar) * (n + 1) * 2);
  int k = 0, i = 0;
  while (i < n) {
    uint32_t c = (unsigned char)s[i];
    int len = c < 0x80 ? 1 : c < 0xE0 ? 2 : c < 0xF0 ? 3 : 4;
    if (i + len > n) break;
    if (len == 2) c = ((c & 0x1F) << 6) | (s[i+1] & 0x3F);
    else if (len == 3) c = ((c & 0x0F) << 12) | ((s[i+1] & 0x3F) << 6) | (s[i+2] & 0x3F);
    else if (len == 4) c = ((c & 0x07) << 18) | ((s[i+1] & 0x3F) << 12) |
                           ((s[i+2] & 0x3F) << 6) | (s[i+3] & 0x3F);
    i += len;
    if (c >= 0x10000) {
      c -= 0x10000;
      u[k++] = (jchar)(0xD800 + (c >> 10));
      u[k++] = (jchar)(0xDC00 + (c & 0x3FF));
    } else u[k++] = (jchar)c;
  }
  jstring r = (*env)->NewString(env, u, k);
  free(u);
  return r;
}

static int utf8Of(uint32_t c, char *out) {
  if (c < 0x80) { out[0] = (char)c; return 1; }
  if (c < 0x800) { out[0] = 0xC0 | (c >> 6); out[1] = 0x80 | (c & 0x3F); return 2; }
  if (c < 0x10000) {
    out[0] = 0xE0 | (c >> 12); out[1] = 0x80 | ((c >> 6) & 0x3F);
    out[2] = 0x80 | (c & 0x3F); return 3;
  }
  out[0] = 0xF0 | (c >> 18); out[1] = 0x80 | ((c >> 12) & 0x3F);
  out[2] = 0x80 | ((c >> 6) & 0x3F); out[3] = 0x80 | (c & 0x3F); return 4;
}

/* A Java string as malloc'ed UTF-8. */
static char *utf8String(JNIEnv *env, jstring s, int *outLen) {
  int n = (*env)->GetStringLength(env, s);
  const jchar *u = (*env)->GetStringChars(env, s, NULL);
  char *r = (char *)malloc(n * 4 + 1);
  int k = 0;
  for (int i = 0; i < n; i++) {
    uint32_t c = u[i];
    if (c >= 0xD800 && c < 0xDC00 && i + 1 < n && u[i+1] >= 0xDC00 && u[i+1] < 0xE000) {
      c = 0x10000 + ((c - 0xD800) << 10) + (u[i+1] - 0xDC00);
      i++;
    }
    k += utf8Of(c, r + k);
  }
  r[k] = 0;
  (*env)->ReleaseStringChars(env, s, u);
  *outLen = k;
  return r;
}

static void initJni(JNIEnv *env, jobject activity) {
  g.keyEventCls = globalClass(env, "android/view/KeyEvent");
  if (g.keyEventCls) {
    /* the 10-argument form keeps the device, so its keyboard layout is used */
    g.keyEventInit = (*env)->GetMethodID(env, g.keyEventCls, "<init>", "(JJIIIIIIII)V");
    g.getUnicodeChar = (*env)->GetMethodID(env, g.keyEventCls, "getUnicodeChar", "(I)I");
  }
  jclass objCls = (*env)->FindClass(env, "java/lang/Object");
  g.toString = (*env)->GetMethodID(env, objCls, "toString", "()Ljava/lang/String;");
  (*env)->DeleteLocalRef(env, objCls);
  /* clipboard: the manager is made here, on the UI thread, which has a Looper */
  jclass actCls = (*env)->GetObjectClass(env, activity);
  jmethodID getSvc = (*env)->GetMethodID(env, actCls, "getSystemService",
                                         "(Ljava/lang/String;)Ljava/lang/Object;");
  g.startActivity = (*env)->GetMethodID(env, actCls, "startActivity",
                                        "(Landroid/content/Intent;)V");
  g.changingMethod = (*env)->GetMethodID(env, actCls, "isChangingConfigurations", "()Z");
  if (!g.changingMethod) jniFailed(env);
  jstring name = (*env)->NewStringUTF(env, "clipboard");
  jobject cm = (*env)->CallObjectMethod(env, activity, getSvc, name);
  (*env)->DeleteLocalRef(env, name);
  if (!jniFailed(env) && cm) {
    g.clipMgr = (*env)->NewGlobalRef(env, cm);
    jclass cmCls = (*env)->GetObjectClass(env, cm);
    g.getPrimaryClip = (*env)->GetMethodID(env, cmCls, "getPrimaryClip",
                                           "()Landroid/content/ClipData;");
    g.setPrimaryClip = (*env)->GetMethodID(env, cmCls, "setPrimaryClip",
                                           "(Landroid/content/ClipData;)V");
    (*env)->DeleteLocalRef(env, cmCls);
    (*env)->DeleteLocalRef(env, cm);
  }
  (*env)->DeleteLocalRef(env, actCls);
  g.clipDataCls = globalClass(env, "android/content/ClipData");
  if (g.clipDataCls) {
    g.getItemCount = (*env)->GetMethodID(env, g.clipDataCls, "getItemCount", "()I");
    g.getItemAt = (*env)->GetMethodID(env, g.clipDataCls, "getItemAt",
                                      "(I)Landroid/content/ClipData$Item;");
    g.newPlainText = (*env)->GetStaticMethodID(env, g.clipDataCls, "newPlainText",
      "(Ljava/lang/CharSequence;Ljava/lang/CharSequence;)Landroid/content/ClipData;");
    g.newHtmlText = (*env)->GetStaticMethodID(env, g.clipDataCls, "newHtmlText",
      "(Ljava/lang/CharSequence;Ljava/lang/CharSequence;Ljava/lang/String;)Landroid/content/ClipData;");
    jclass itemCls = (*env)->FindClass(env, "android/content/ClipData$Item");
    g.getHtmlText = (*env)->GetMethodID(env, itemCls, "getHtmlText", "()Ljava/lang/String;");
    g.coerceToText = (*env)->GetMethodID(env, itemCls, "coerceToText",
      "(Landroid/content/Context;)Ljava/lang/CharSequence;");
    (*env)->DeleteLocalRef(env, itemCls);
  }
  /* text with the system font: Paint, Canvas, Bitmap */
  g.paintCls = globalClass(env, "android/graphics/Paint");
  g.canvasCls = globalClass(env, "android/graphics/Canvas");
  g.bitmapCls = globalClass(env, "android/graphics/Bitmap");
  if (g.paintCls && g.canvasCls && g.bitmapCls) {
    g.paintInit = (*env)->GetMethodID(env, g.paintCls, "<init>", "(I)V");
    g.setTextSize = (*env)->GetMethodID(env, g.paintCls, "setTextSize", "(F)V");
    g.setColor = (*env)->GetMethodID(env, g.paintCls, "setColor", "(I)V");
    g.typefaceCls = globalClass(env, "android/graphics/Typeface");
    if (g.typefaceCls) {
      g.faceFromStyle = (*env)->GetStaticMethodID(env, g.typefaceCls, "defaultFromStyle", "(I)Landroid/graphics/Typeface;");
      g.setTypeface = (*env)->GetMethodID(env, g.paintCls, "setTypeface",
                                          "(Landroid/graphics/Typeface;)Landroid/graphics/Typeface;");
      if (jniFailed(env) || !g.faceFromStyle) g.setTypeface = NULL;
    }
    g.measureText = (*env)->GetMethodID(env, g.paintCls, "measureText",
                                        "(Ljava/lang/String;)F");
    g.getAscent = (*env)->GetMethodID(env, g.paintCls, "ascent", "()F");
    g.canvasInit = (*env)->GetMethodID(env, g.canvasCls, "<init>",
                                       "(Landroid/graphics/Bitmap;)V");
    g.drawColor = (*env)->GetMethodID(env, g.canvasCls, "drawColor", "(I)V");
    g.drawText = (*env)->GetMethodID(env, g.canvasCls, "drawText",
                                     "(Ljava/lang/String;FFLandroid/graphics/Paint;)V");
    g.createBitmap = (*env)->GetStaticMethodID(env, g.bitmapCls, "createBitmap",
      "(IILandroid/graphics/Bitmap$Config;)Landroid/graphics/Bitmap;");
    g.getPixels = (*env)->GetMethodID(env, g.bitmapCls, "getPixels", "([IIIIIII)V");
    g.recycle = (*env)->GetMethodID(env, g.bitmapCls, "recycle", "()V");
    g.eraseColor = (*env)->GetMethodID(env, g.bitmapCls, "eraseColor", "(I)V");
    jclass cfgCls = (*env)->FindClass(env, "android/graphics/Bitmap$Config");
    jfieldID f = (*env)->GetStaticFieldID(env, cfgCls, "ARGB_8888",
                                          "Landroid/graphics/Bitmap$Config;");
    jobject cfg = (*env)->GetStaticObjectField(env, cfgCls, f);
    g.bitmapConfig = (*env)->NewGlobalRef(env, cfg);
    (*env)->DeleteLocalRef(env, cfg);
    (*env)->DeleteLocalRef(env, cfgCls);
  }
  /* links */
  g.intentCls = globalClass(env, "android/content/Intent");
  g.uriCls = globalClass(env, "android/net/Uri");
  if (g.intentCls && g.uriCls) {
    g.intentInit = (*env)->GetMethodID(env, g.intentCls, "<init>",
                                       "(Ljava/lang/String;Landroid/net/Uri;)V");
    g.addFlags = (*env)->GetMethodID(env, g.intentCls, "addFlags",
                                     "(I)Landroid/content/Intent;");
    g.uriParse = (*env)->GetStaticMethodID(env, g.uriCls, "parse",
                                           "(Ljava/lang/String;)Landroid/net/Uri;");
  }
  jniFailed(env);
}

/* The character a key press types, from KeyEvent.getUnicodeChar. */
static int unicodeChar(AInputEvent *ev) {
  JNIEnv *env = g.env;
  if (!env || !g.keyEventInit) return 0;
  (*env)->PushLocalFrame(env, 4);
  jobject ke = (*env)->NewObject(env, g.keyEventCls, g.keyEventInit,
                                 (jlong)(AKeyEvent_getDownTime(ev) / 1000000),
                                 (jlong)(AKeyEvent_getEventTime(ev) / 1000000),
                                 (jint)AKeyEvent_getAction(ev),
                                 (jint)AKeyEvent_getKeyCode(ev),
                                 (jint)AKeyEvent_getRepeatCount(ev),
                                 (jint)AKeyEvent_getMetaState(ev),
                                 (jint)AInputEvent_getDeviceId(ev),
                                 (jint)AKeyEvent_getScanCode(ev),
                                 (jint)AKeyEvent_getFlags(ev),
                                 (jint)AInputEvent_getSource(ev));
  int c = 0;
  if (ke && !jniFailed(env))
    c = (*env)->CallIntMethod(env, ke, g.getUnicodeChar,
                              (jint)AKeyEvent_getMetaState(ev));
  jniFailed(env);
  (*env)->PopLocalFrame(env, NULL);
  return c;
}


/* Text from the Java side (a soft keyboard's characters without key codes):
 * a key press, then a text event per character. App thread. */
/* ... (0.99.50) with its keys and what it composes in between, as they were said: a word taken back and
 * another put in its place came out of order when they waited apart. A key is INBOX_KEY, 1 down or 0 up,
 * its code in two bytes; INBOX_COMPOSE is what it composes changed (`composeText`). What the queue has no
 * room for waits (a page pasted from the keyboard's clipboard lost its start). */
#define INBOX_KEY 1
#define INBOX_COMPOSE 2
static char *taking = NULL;           /* (the app's thread's: the part being read) */
static size_t takingN = 0, takingAt = 0;
static int takingText = 0;            /* (in a run of letters: one frame's) */

static void takeInbox(void) {
  for (;;) {
    if (!taking) {
      pthread_mutex_lock(&g.mu);
      taking = g.inbox;
      takingN = g.inboxLen;
      g.inbox = NULL;
      g.inboxLen = 0;
      pthread_mutex_unlock(&g.mu);
      takingAt = 0;
      takingText = 0;
      if (!taking) return;
    }
    while (takingAt < takingN) {
      if (g.qLen > QN - 16) return;
      unsigned char *u = (unsigned char *)taking + takingAt;
      size_t left = takingN - takingAt;
      if (u[0] == INBOX_KEY && left >= 4) {
        UrEvent *e = push(u[1] ? UR_KEYDOWN : UR_KEYUP);
        e->key = u[2] | (u[3] << 8);
        takingAt += 4;
        takingText = 0;
        continue;
      }
      if (u[0] == INBOX_COMPOSE) {
        push(UR_COMPOSE);
        takingAt += 1;
        takingText = 0;
        continue;
      }
      size_t len = u[0] < 0x80 ? 1 : u[0] < 0xE0 ? 2 : u[0] < 0xF0 ? 3 : 4;
      if (len > left) { takingAt = takingN; break; }
      if (!takingText) push(UR_KEYDOWN);
      takingText = 1;
      UrEvent *t = push(UR_TEXT);
      memcpy(t->text, u, len);
      takingAt += len;
    }
    free(taking);
    taking = NULL;
  }
}

/* (room again for more of a long text) */
static void inboxGoesOn(void) { if (taking) takeInbox(); }

static void writeCmd(int8_t cmd);

/* how many times the keyboard's side said something (text, a key, what it composes): under g.mu */
static int saidByKeyboard = 0;

/* `n` bytes more for the app's thread (under g.mu) */
static void inboxAdd(const char *u, size_t n) {
  char *grown = (char *)realloc(g.inbox, g.inboxLen + n + 1);
  if (grown) {
    memcpy(grown + g.inboxLen, u, n);
    g.inbox = grown;
    g.inboxLen += n;
  }
  saidByKeyboard++;
}

/* UiRelaysActivity.nativeText, on the UI thread */
static void JNICALL nativeText(JNIEnv *env, jclass cls, jstring s) {
  (void)cls;
  if (!s) return;
  int n = 0;
  char *u = utf8String(env, s, &n);
  size_t k = 0;
  for (int i = 0; i < n; i++)
    if (u[i] != INBOX_KEY && u[i] != INBOX_COMPOSE) u[k++] = u[i];
  pthread_mutex_lock(&g.mu);
  inboxAdd(u, k);
  pthread_mutex_unlock(&g.mu);
  free(u);
  writeCmd(CMD_TEXT);
}

/* UiRelaysActivity.nativeInsets, on the UI thread: system bars + keyboard */
static void JNICALL nativeInsets(JNIEnv *env, jclass cls, jint top, jint left,
                                 jint bottom, jint right) {
  (void)env; (void)cls;
  pthread_mutex_lock(&g.mu);
  g.insets[0] = top; g.insets[1] = left; g.insets[2] = bottom; g.insets[3] = right;
  g.haveInsets = 1;
  pthread_mutex_unlock(&g.mu);
  writeCmd(CMD_RECT);
}

/* RetroActivity.nativeDensity, on the UI thread, just before onConfigurationChanged: how fine the screen is
 * now, dots an inch. The asset manager the activity began with is not renewed when only that changes -- a folding
 * phone's other screen, "Display size" in the settings --: read from it, it stayed as it had been. */
static void JNICALL nativeDensity(JNIEnv *env, jclass cls, jint d) {
  (void)env; (void)cls;
  if (d > 0) __atomic_store_n(&g.toldDensity, (int)d, __ATOMIC_RELEASE);
}

/* (0.99.56, from Qaws) What the activity was told of its configuration: the night mode (1 dark, 0 light, -1 not told
 * here), and how many times it was told of anything -- the language among it. Nim keeps what it asked until then: each
 * word from Java had asked for the night mode again, 5 to 28 ms of a frame. */
static volatile int nightTold = -1, configTold = 0;
void uirelays_config_told(int night) {
  __atomic_store_n(&nightTold, night, __ATOMIC_RELEASE);
  __atomic_add_fetch(&configTold, 1, __ATOMIC_RELEASE);
}
int uirelays_configured(int *night) {
  int n = __atomic_load_n(&configTold, __ATOMIC_ACQUIRE);
  *night = __atomic_load_n(&nightTold, __ATOMIC_ACQUIRE);
  return n;
}
static void JNICALL nativeConfigured(JNIEnv *env, jclass cls, jint night) {
  (void)env; (void)cls;
  uirelays_config_told((int)night);
}

/* RetroActivity.nativeSurfaceAt, on the UI thread: where the app's picture is in its window
 * (the insets it sends are the picture's already) */
static void JNICALL nativeSurfaceAt(JNIEnv *env, jclass cls, jint x, jint y) {
  (void)env; (void)cls;
  g.surfX = x;
  g.surfY = y;
  writeCmd(CMD_RECT);
}

/* ---- the keyboard's input connection (RetroInput): what it composes, its keys ---- */

static char *composeText = NULL;      /* malloc'ed UTF-8, under g.mu */
static int composeCaret = 0;

/* RetroActivity.nativeCompose, on the UI thread */
static void JNICALL nativeCompose(JNIEnv *env, jclass cls, jstring s, jint caret) {
  (void)cls;
  int n = 0;
  char *u = s ? utf8String(env, s, &n) : NULL;
  pthread_mutex_lock(&g.mu);
  free(composeText);
  composeText = u;
  composeCaret = (int)caret;
  const char said[1] = { INBOX_COMPOSE };
  inboxAdd(said, 1);
  pthread_mutex_unlock(&g.mu);
  writeCmd(CMD_TEXT);
}

/* RetroActivity.nativeKey, on the UI thread */
/* (0.99.56) One press of Back is one Back. An app made for Android 16 hears it through its listener
 * (OnBackInvokedCallback: RetroActivity's onBack, `nativeKey` here) as the key is let go -- but where Back is a key, the
 * buttons under the screen, a remote's, the press itself comes to the app's input as before: a dialog closed at
 * the press, and the app at the letting go. (The gesture is no key: it was never two.) Whichever comes first is taken, the
 * other left: a listener's after a press that was taken, a press that began before the listener spoke. */
static int64_t backKeyAt = 0;         /* the press taken from the input, not let go yet (its time, ns) */
static int64_t backToldAt = 0;        /* when the listener spoke last */
static int backTold = 0;              /* its press passed on, its letting go to come */
static int backLeft = 0;              /* (0.99.57) no listener now: Android has Back (`setBackPreview`), its key too */

static void JNICALL nativeBackLeft(JNIEnv *env, jclass cls, jboolean left) {
  (void)env; (void)cls;
  pthread_mutex_lock(&g.mu);
  backLeft = left ? 1 : 0;
  pthread_mutex_unlock(&g.mu);
}

static int64_t monotonicNs(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return (int64_t)t.tv_sec * 1000000000LL + t.tv_nsec;
}

static int backOfListener(int down) {
  int pass;
  pthread_mutex_lock(&g.mu);
  if (down) {
    pass = backKeyAt == 0;
    backToldAt = monotonicNs();
    backTold = pass;
  } else {
    pass = backKeyAt != 0 || backTold;       /* (a gesture given up says only this: nothing to let go of) */
    backKeyAt = 0;
    backTold = 0;
  }
  pthread_mutex_unlock(&g.mu);
  return pass;
}

static int backOfInput(int down, int64_t at, int repeat) {
  int pass;
  if (at <= 0) at = monotonicNs();
  pthread_mutex_lock(&g.mu);
  if (down) {
    pass = !backLeft && repeat == 0 && at > backToldAt;   /* (held down it is one Back too) */
    if (pass) backKeyAt = at;
  } else {
    pass = backKeyAt != 0;
    backKeyAt = 0;
  }
  pthread_mutex_unlock(&g.mu);
  return pass;
}

static void JNICALL nativeKey(JNIEnv *env, jclass cls, jint code, jboolean down) {
  (void)env; (void)cls;
  if (code == AKEYCODE_BACK && !backOfListener(down ? 1 : 0)) return;
  const char said[4] = { INBOX_KEY, down ? 1 : 0, (char)(code & 255), (char)((code >> 8) & 255) };
  pthread_mutex_lock(&g.mu);
  inboxAdd(said, 4);
  pthread_mutex_unlock(&g.mu);
  writeCmd(CMD_TEXT);
}

/* RetroActivity.nativeSaid, on the UI thread: how many times it said something */
static jint JNICALL nativeSaid(JNIEnv *env, jclass cls) {
  (void)env; (void)cls;
  pthread_mutex_lock(&g.mu);
  int n = saidByKeyboard;
  pthread_mutex_unlock(&g.mu);
  return n;
}

/* The same number for the app's thread once all of it was read -- its text box is as the keyboard left
 * it --, -1 while something waits. */
int uirelays_keyboard_said(void) {
  pthread_mutex_lock(&g.mu);
  int n = (g.inbox || taking || g.qLen) ? -1 : saidByKeyboard;
  pthread_mutex_unlock(&g.mu);
  return n;
}

char *uirelays_call(const char *name, int nn, const char *arg, int na, int *len);

/* A press: the word the keyboard still composes is settled into its box first, as in any text box --
 * a button pressed (Send, Save) had the text without its last word. The app's thread. */
static void settleComposed(void) {
  pthread_mutex_lock(&g.mu);
  char *u = composeText;
  composeText = NULL;
  composeCaret = 0;
  if (u && *u) inboxAdd(u, strlen(u));
  pthread_mutex_unlock(&g.mu);
  if (u && *u) {
    takeInbox();
    int len = 0;
    free(uirelays_call("input.reset", 11, "", 0, &len));    /* (the keyboard's own part of it dropped) */
  }
  free(u);
}

/* ---- touches from a window of the app's besides its activity's (RetroFloat) ---- */

static int touchAsks[128][3];         /* (0 down, 1 move, 2 up, 3 cancelled; x, y) */
static int touchAskN = 0;

/* RetroActivity.nativeTouch, on the UI thread */
static void JNICALL nativeTouch(JNIEnv *env, jclass cls, jint kind, jint x, jint y) {
  (void)env; (void)cls;
  pthread_mutex_lock(&g.mu);
  if (kind == 1 && touchAskN > 0 && touchAsks[touchAskN - 1][0] == 1) touchAskN--;  /* moves: the last */
  if (touchAskN < 128) {
    touchAsks[touchAskN][0] = (int)kind;
    touchAsks[touchAskN][1] = (int)x;
    touchAsks[touchAskN][2] = (int)y;
    touchAskN++;
  }
  pthread_mutex_unlock(&g.mu);
  writeCmd(CMD_TOUCH);
}

/* What the keyboard composes now, malloc'ed UTF-8 (NULL: nothing), and its
 * caret in characters. */
char *uirelays_compose_take(int *caret) {
  pthread_mutex_lock(&g.mu);
  char *s = composeText ? strdup(composeText) : NULL;
  *caret = composeCaret;
  pthread_mutex_unlock(&g.mu);
  return s;
}

/* ---- screen readers (TalkBack): what one asked, for the app's thread ---- */

typedef struct { int action; unsigned int id; double num; char *text; } AccessAsk;
static AccessAsk accessAsks[64];
static int accessAskN = 0;

/* RetroActivity.nativeAccess, on the UI thread: action -1 a screen reader
 * came, -2 it went; else what it asked of node `id` */
static void JNICALL nativeAccess(JNIEnv *env, jclass cls, jint action, jint id,
                                 jstring s, jdouble num) {
  (void)cls;
  int n = 0;
  char *u = s ? utf8String(env, s, &n) : NULL;
  pthread_mutex_lock(&g.mu);
  if (accessAskN < 64) {
    AccessAsk a = { (int)action, (unsigned int)id, (double)num, u };
    accessAsks[accessAskN++] = a;
    u = NULL;
  }
  pthread_mutex_unlock(&g.mu);
  free(u);
  writeCmd(CMD_ACCESS);
}

/* The next request of a screen reader (0: none); *text malloc'ed or NULL. */
int uirelays_access_take(int *action, unsigned int *id, double *num, char **text) {
  pthread_mutex_lock(&g.mu);
  if (accessAskN == 0) {
    pthread_mutex_unlock(&g.mu);
    return 0;
  }
  *action = accessAsks[0].action;
  *id = accessAsks[0].id;
  *num = accessAsks[0].num;
  *text = accessAsks[0].text;
  memmove(&accessAsks[0], &accessAsks[1], sizeof(AccessAsk) * (size_t)(accessAskN - 1));
  accessAskN--;
  pthread_mutex_unlock(&g.mu);
  return 1;
}

void uirelays_wake(void);

/* (0.99.16) how many times Java said something came for the app (nativeWake): the native side
 * asks Java for it only when this changed -- not every frame, each ask its strings in Java */
static volatile int javaPosted;
int uirelays_java_posted(void) { return __atomic_load_n(&javaPosted, __ATOMIC_ACQUIRE); }

/* RetroActivity.nativeWake, from any thread (0.99.4): the loop woken -- a notification's
 * button pressed with the app where it is, taken in its next frame; 0.99.16: anything Java kept
 * for the app (a share, a package's event, a media key), counted */
static void JNICALL nativeWake(JNIEnv *env, jclass cls) {
  (void)env;
  (void)cls;
  __atomic_add_fetch(&javaPosted, 1, __ATOMIC_RELEASE);
  uirelays_wake();
}

/* (0.99.33) how many times a page of the WebView changed (RetroWeb: nativeWebChanged): the app
 * takes a page then -- at rest it asks Java nothing, not once a second */
static volatile int webChanged;
int uirelays_web_changed(void) { return __atomic_load_n(&webChanged, __ATOMIC_ACQUIRE); }

static void JNICALL nativeWebChanged(JNIEnv *env, jclass cls) {
  (void)env;
  (void)cls;
  __atomic_add_fetch(&webChanged, 1, __ATOMIC_RELEASE);
  uirelays_wake();
}

static void registerNatives(JNIEnv *env, jobject activity) {
  jclass cls = (*env)->GetObjectClass(env, activity);
  if (!cls) return;
  /* (0.99.51, Naqra's 4: a keyboard's service has none of an activity's -- asked for, each was an exception
     and its trace in the log at every start, 14 of them. Every caller looks first whether it is there) */
  int service = uirelays_service;
  JNINativeMethod m[] = {
    { "nativeText", "(Ljava/lang/String;)V", (void *)nativeText },
    { "nativeInsets", "(IIII)V", (void *)nativeInsets },
  };
  if ((*env)->RegisterNatives(env, cls, m, 2) != 0) jniFailed(env);   /* plain NativeActivity */
  JNINativeMethod ma[] = {
    { "nativeAccess", "(IILjava/lang/String;D)V", (void *)nativeAccess },
  };
  if ((*env)->RegisterNatives(env, cls, ma, 1) != 0) jniFailed(env);  /* (an activity without it; 0.99.58: a keyboard's too) */
  JNINativeMethod mw[] = {
    { "nativeSurfaceAt", "(II)V", (void *)nativeSurfaceAt },
  };
  if (!service && (*env)->RegisterNatives(env, cls, mw, 1) != 0) jniFailed(env);  /* (an activity without it) */
  JNINativeMethod mt[] = {
    { "nativeTouch", "(III)V", (void *)nativeTouch },
  };
  if ((*env)->RegisterNatives(env, cls, mt, 1) != 0) jniFailed(env);  /* (an activity without it) */
  JNINativeMethod mk[] = {
    { "nativeWake", "()V", (void *)nativeWake },
  };
  if ((*env)->RegisterNatives(env, cls, mk, 1) != 0) jniFailed(env);  /* (an activity without it) */
  JNINativeMethod mweb[] = {
    { "nativeWebChanged", "()V", (void *)nativeWebChanged },
  };
  if (!service && (*env)->RegisterNatives(env, cls, mweb, 1) != 0) jniFailed(env);  /* (an activity of before 0.99.33) */
  JNINativeMethod mi[] = {
    { "nativeCompose", "(Ljava/lang/String;I)V", (void *)nativeCompose },
    { "nativeKey", "(IZ)V", (void *)nativeKey },
  };
  if (!service && (*env)->RegisterNatives(env, cls, mi, 2) == 0) {
    /* (the keyboard goes through RetroInput from now on) */
    jmethodID have = (*env)->GetStaticMethodID(env, cls, "haveInputNatives", "()V");
    if (have) (*env)->CallStaticVoidMethod(env, cls, have);
  }
  jniFailed(env);
  JNINativeMethod md[] = {
    { "nativeDensity", "(I)V", (void *)nativeDensity },
  };
  if (!service && (*env)->RegisterNatives(env, cls, md, 1) != 0) jniFailed(env);   /* (an activity without it) */
  JNINativeMethod mc[] = {
    { "nativeConfigured", "(I)V", (void *)nativeConfigured },
  };
  if (!service && (*env)->RegisterNatives(env, cls, mc, 1) != 0) jniFailed(env);   /* (an activity without it) */
  JNINativeMethod mb[] = {
    { "nativeBackLeft", "(Z)V", (void *)nativeBackLeft },
  };
  if (!service && (*env)->RegisterNatives(env, cls, mb, 1) != 0) jniFailed(env);   /* (an activity without it) */
  JNINativeMethod ms1[] = {
    { "nativeSaid", "()I", (void *)nativeSaid },
  };
  if (!service && (*env)->RegisterNatives(env, cls, ms1, 1) != 0) jniFailed(env);  /* (an activity without it) */
  g.keyboardMethod = (*env)->GetMethodID(env, cls, "keyboard", "(Z)V");
  if (!g.keyboardMethod) jniFailed(env);
  g.keyboardKindMethod = (*env)->GetMethodID(env, cls, "keyboardKind", "(II)V");
  if (!g.keyboardKindMethod) jniFailed(env);   /* (an activity without it: letters always) */
  struct { jmethodID *m; const char *name, *sig; } ms[] = {
    { &g.barsMethod, "systemBars", "(II)V" },
    { &g.fullMethod, "fullScreen", "(Z)V" },
    { &g.minimizeMethod, "minimize", "()V" },
    { &g.hasStorageMethod, "hasStorage", "()Z" },
    { &g.askStorageMethod, "askStorage", "()V" },
    { &g.openFileMethod, "openFile", "(Ljava/lang/String;I)Z" },
    { &g.decodeImageMethod, "decodeImage", "(Ljava/lang/String;II)[I" },
    { &g.callMethod, "uirelaysCall", "(Ljava/lang/String;Ljava/lang/String;)[B" },
    { &g.pointerMethod, "pointer", "(I)V" },
    { &g.objectMethod, "uirelaysObject", "(Ljava/lang/String;Ljava/lang/String;)Ljava/lang/Object;" },
  };
  for (size_t i = 0; i < sizeof ms / sizeof ms[0]; i++) {
    *ms[i].m = NULL;
    if (service && ms[i].m != &g.callMethod) continue;
    *ms[i].m = (*env)->GetMethodID(env, cls, ms[i].name, ms[i].sig);
    if (!*ms[i].m) jniFailed(env);       /* a plain NativeActivity */
  }
  (*env)->DeleteLocalRef(env, cls);
}

/* ---- the activity now ------------------------------------------------------ */

/* The activity the app's calls go to: while the system makes it again
 * (`relaunching`), NULL at once (`wait` 0) or once the new one has come --
 * waited for up to 5 seconds, never on the UI thread, which makes it. */
static ANativeActivity *liveActivity(int wait) {
  if (!__atomic_load_n(&g.relaunching, __ATOMIC_ACQUIRE)) return g.activity;
  if (!wait || pthread_equal(pthread_self(), g.uiThread)) return NULL;
  pthread_mutex_lock(&g.mu);
  struct timespec until;
  clock_gettime(CLOCK_REALTIME, &until);
  until.tv_sec += 5;
  while (g.relaunching && !g.finished)
    if (pthread_cond_timedwait(&g.cond, &g.mu, &until) != 0) break;
  ANativeActivity *a = g.relaunching ? NULL : g.activity;
  pthread_mutex_unlock(&g.mu);
  return a;
}

/* ---- services for the Nim side ------------------------------------------- */

char *uirelays_clipboard_get(int *len) {
  JNIEnv *env = g.env;
  *len = 0;
  if (!env || !g.clipMgr || !g.getPrimaryClip) return NULL;
  char *r = NULL;
  (*env)->PushLocalFrame(env, 8);
  jobject clip = (*env)->CallObjectMethod(env, g.clipMgr, g.getPrimaryClip);
  if (!jniFailed(env) && clip &&
      (*env)->CallIntMethod(env, clip, g.getItemCount) > 0) {
    jobject item = (*env)->CallObjectMethod(env, clip, g.getItemAt, 0);
    ANativeActivity *act = liveActivity(1);
    if (!jniFailed(env) && item && act) {
      jobject cs = (*env)->CallObjectMethod(env, item, g.coerceToText, act->clazz);
      if (!jniFailed(env) && cs) {
        jstring s = (jstring)(*env)->CallObjectMethod(env, cs, g.toString);
        if (!jniFailed(env) && s) r = utf8String(env, s, len);
      }
    }
  }
  jniFailed(env);
  (*env)->PopLocalFrame(env, NULL);
  return r;
}

/* (0.99.62) The HTML of what is on the clipboard, and HTML put there with its plain text. */
char *uirelays_clipboard_get_html(int *len) {
  JNIEnv *env = g.env;
  *len = 0;
  if (!env || !g.clipMgr || !g.getPrimaryClip || !g.getHtmlText) return NULL;
  char *r = NULL;
  (*env)->PushLocalFrame(env, 8);
  jobject clip = (*env)->CallObjectMethod(env, g.clipMgr, g.getPrimaryClip);
  if (!jniFailed(env) && clip && (*env)->CallIntMethod(env, clip, g.getItemCount) > 0) {
    jobject item = (*env)->CallObjectMethod(env, clip, g.getItemAt, 0);
    jstring s = jniFailed(env) || !item ? NULL : (jstring)(*env)->CallObjectMethod(env, item, g.getHtmlText);
    if (!jniFailed(env) && s) r = utf8String(env, s, len);
  }
  jniFailed(env);
  (*env)->PopLocalFrame(env, NULL);
  return r;
}

int uirelays_clipboard_put_html(const char *h, int hn, const char *s, int n) {
  JNIEnv *env = g.env;
  if (!env || !g.clipMgr || !g.newHtmlText) return 0;
  int ok = 0;
  (*env)->PushLocalFrame(env, 8);
  jstring label = (*env)->NewStringUTF(env, "html");
  jstring text = newString(env, s, n), html = newString(env, h, hn);
  jobject clip = (*env)->CallStaticObjectMethod(env, g.clipDataCls, g.newHtmlText, label, text, html);
  if (!jniFailed(env) && clip) {
    (*env)->CallVoidMethod(env, g.clipMgr, g.setPrimaryClip, clip);
    ok = !jniFailed(env);
  }
  (*env)->PopLocalFrame(env, NULL);
  return ok;
}

void uirelays_clipboard_put(const char *s, int n) {
  JNIEnv *env = g.env;
  if (!env || !g.clipMgr || !g.newPlainText) return;
  (*env)->PushLocalFrame(env, 8);
  jstring label = (*env)->NewStringUTF(env, "text");
  jstring text = newString(env, s, n);
  jobject clip = (*env)->CallStaticObjectMethod(env, g.clipDataCls, g.newPlainText,
                                                label, text);
  if (!jniFailed(env) && clip)
    (*env)->CallVoidMethod(env, g.clipMgr, g.setPrimaryClip, clip);
  jniFailed(env);
  (*env)->PopLocalFrame(env, NULL);
}

int uirelays_open_url(const char *s, int n) {
  JNIEnv *env = g.env;
  if (!env || !g.intentInit || !g.startActivity) return 0;
  ANativeActivity *act = liveActivity(1);
  if (!act) return 0;
  int ok = 0;
  (*env)->PushLocalFrame(env, 8);
  jstring us = newString(env, s, n);
  jobject uri = (*env)->CallStaticObjectMethod(env, g.uriCls, g.uriParse, us);
  if (!jniFailed(env) && uri) {
    jstring action = (*env)->NewStringUTF(env, "android.intent.action.VIEW");
    jobject intent = (*env)->NewObject(env, g.intentCls, g.intentInit, action, uri);
    if (!jniFailed(env) && intent) {
      (*env)->CallObjectMethod(env, intent, g.addFlags, (jint)0x10000000);
      (*env)->CallVoidMethod(env, act->clazz, g.startActivity, intent);
      ok = !jniFailed(env);   /* ActivityNotFoundException: nothing opens it */
    }
  }
  jniFailed(env);
  (*env)->PopLocalFrame(env, NULL);
  return ok;
}

const char *uirelays_data_dir(void) {
  if (g.activity && g.activity->internalDataPath) return g.activity->internalDataPath;
  return bg.dataDir;     /* a background check's process: the job told it */
}

int uirelays_sdk(void) { return g.activity ? g.activity->sdkVersion : 0; }

/* The keyboard the field with the focus wants -- 0 letters, 1 digits, 2 a decimal number,
 * 3 a phone number, 4 an email, 5 a web address, 6 a password, 7 letters as typed, 16 more its shift on at a sentence's
 * start, 32 at each word's, 48 for every letter -- and what its Enter key says
 * (0 Return, 1 Next, 2 Done, 3 Search, 4 Go): told to the activity when it changes, which
 * shows that keyboard from then on (RetroActivity.keyboardKind). */
void uirelays_keyboard_kind(int kind, int enter) {
  if (kind == g.kbKind && enter == g.kbEnter) return;
  ANativeActivity *act = liveActivity(0);
  if (!act || !g.keyboardKindMethod || !g.env) return;
  g.kbKind = kind;
  g.kbEnter = enter;
  (*g.env)->CallVoidMethod(g.env, act->clazz, g.keyboardKindMethod, (jint)kind, (jint)enter);
  jniFailed(g.env);
}

void uirelays_keyboard(int show) {
  /* asked again after every touch while a field wants text: the user may
   * have closed the keyboard (Back, its own key) without the app knowing */
  int again = show && g.reshow;
  g.reshow = 0;
  ANativeActivity *act = liveActivity(0);   /* (none while it is made again: a touch asks again) */
  if (!act || (show == g.keyboardShown && !again)) return;
  g.keyboardShown = show;
  if (g.keyboardMethod && g.env) {         /* UiRelaysActivity.keyboard */
    (*g.env)->CallVoidMethod(g.env, act->clazz, g.keyboardMethod,
                             (jboolean)(show != 0));
    if (!jniFailed(g.env)) return;
  }
  if (uirelays_service) return;           /* (a keyboard asks for none) */
  if (show) ANativeActivity_showSoftInput(act, 0);
  else ANativeActivity_hideSoftInput(act, 0);
}

/* ---- UiRelaysActivity's services (app thread) ------------------------------- */

/* The keys to the window's views, not the app (a view under the picture with the focus). */
static volatile int g_keysAway;
void uirelays_keys_away(int on) { g_keysAway = on; }

/* the activity's window (0.99.2): for a GPU's API that shows frames on it (Vulkan) -- NULL while
 * the app has none (in the background) */
void *uirelays_native_window(void) { return g.window; }

/* The mouse's pointer over the picture, CursorKind's number (an activity with `pointer(int)`:
 * shown by its views; nothing without). */
void uirelays_pointer(int kind) {
  ANativeActivity *act = liveActivity(0);
  if (!g.env || !g.pointerMethod || !act) return;
  (*g.env)->CallVoidMethod(g.env, act->clazz, g.pointerMethod, (jint)kind);
  jniFailed(g.env);
}

/* The system's bars away, the picture over all of the screen (`on`), or back (an activity with
 * `fullScreen(boolean)`). */
void uirelays_full_screen(int on) {
  ANativeActivity *act = liveActivity(1);
  if (!g.env || !g.fullMethod || !act) return;
  (*g.env)->CallVoidMethod(g.env, act->clazz, g.fullMethod, (jboolean)(on != 0));
  jniFailed(g.env);
}

int uirelays_minimize(void) {
  ANativeActivity *act = liveActivity(1);
  if (!g.env || !g.minimizeMethod || !act) return 0;
  (*g.env)->CallVoidMethod(g.env, act->clazz, g.minimizeMethod);
  return !jniFailed(g.env);
}

int uirelays_has_storage(void) {
  if (!g.env || !g.hasStorageMethod) return 1;   /* nothing to ask then */
  ANativeActivity *act = liveActivity(1);
  if (!act) return 0;
  jboolean b = (*g.env)->CallBooleanMethod(g.env, act->clazz, g.hasStorageMethod);
  return jniFailed(g.env) ? 0 : b != 0;
}

void uirelays_ask_storage(void) {
  ANativeActivity *act = liveActivity(1);
  if (!g.env || !g.askStorageMethod || !act) return;
  (*g.env)->CallVoidMethod(g.env, act->clazz, g.askStorageMethod);
  jniFailed(g.env);
}

/* mode 0: open in its app, 1: choose the app, 2: share */
int uirelays_open_file(const char *path, int n, int mode) {
  JNIEnv *env = g.env;
  ANativeActivity *act = liveActivity(1);
  if (!env || !g.openFileMethod || !act) return 0;
  (*env)->PushLocalFrame(env, 4);
  jstring js = newString(env, path, n);
  jboolean ok = (*env)->CallBooleanMethod(env, act->clazz, g.openFileMethod,
                                         js, (jint)mode);
  if (jniFailed(env)) ok = 0;
  (*env)->PopLocalFrame(env, NULL);
  return ok != 0;
}

/* A photo through BitmapFactory, upright: malloc'ed 0xAARRGGBB pixels. */
/* The JNI environment of the calling thread: worker threads (pictures
 * decoded in the background) are attached on their first call and stay
 * attached; they live as long as the app. Without an activity (a
 * background check), the job's Java VM. */
static JNIEnv *threadEnv(void) {
  if (g.env && pthread_equal(pthread_self(), g.appThread)) return g.env;
  ANativeActivity *a = g.activity;
  JavaVM *vm = a && a->vm ? a->vm : bg.vm;
  if (!vm) return NULL;
  JNIEnv *env = NULL;
  jint r = (*vm)->GetEnv(vm, (void **)&env, JNI_VERSION_1_6);
  if (r == JNI_EDETACHED &&
      (*vm)->AttachCurrentThread(vm, &env, NULL) != JNI_OK) return NULL;
  return env;
}

uint32_t *uirelays_decode_image(const char *path, int n, int maxW, int maxH,
                           int *w, int *h) {
  JNIEnv *env = threadEnv();
  *w = *h = 0;
  ANativeActivity *act = env && g.decodeImageMethod && g.activity ? liveActivity(1) : NULL;
  if (!act) return NULL;
  uint32_t *px = NULL;
  (*env)->PushLocalFrame(env, 4);
  jstring js = newString(env, path, n);
  jintArray arr = (jintArray)(*env)->CallObjectMethod(env, act->clazz,
      g.decodeImageMethod, js, (jint)maxW, (jint)maxH);
  if (!jniFailed(env) && arr) {
    jsize len = (*env)->GetArrayLength(env, arr);
    if (len >= 2) {
      jint head[2];
      (*env)->GetIntArrayRegion(env, arr, 0, 2, head);
      if (head[0] > 0 && head[1] > 0 && (jlong)head[0] * head[1] == (jlong)len - 2) {
        px = (uint32_t *)malloc((size_t)(len - 2) * 4);
        if (px) {
          (*env)->GetIntArrayRegion(env, arr, 2, len - 2, (jint *)px);
          *w = head[0];
          *h = head[1];
        }
      }
    }
  }
  jniFailed(env);
  (*env)->PopLocalFrame(env, NULL);
  return px;
}

/* A call into the activity's uirelaysCall (documents of other apps, ...):
 * malloc'ed UTF-8 text in *len bytes, NULL when it failed. Any thread. */
char *uirelays_call(const char *name, int nn, const char *arg, int na, int *len) {
  *len = 0;
  if (nn == 10 && !memcmp(name, "input.said", 10)) {       /* (this side's own: asked each frame) */
    char *n = (char *)malloc(16);
    if (n) *len = snprintf(n, 16, "%d", uirelays_keyboard_said());
    return n;
  }
  JNIEnv *env = threadEnv();
  /* no activity (a background check), or one not set up yet:
   * the job class's static uirelaysCall */
  int viaJob = bg.cls && bg.call && (!g.activity || !g.callMethod);
  ANativeActivity *act = viaJob || !env ? NULL : liveActivity(1);
  if (!env || (!viaJob && (!g.callMethod || !act))) return NULL;
  char *out = NULL;
  (*env)->PushLocalFrame(env, 4);
  jstring jn = newString(env, name, nn);
  jstring ja = newString(env, arg, na);
  jbyteArray r = viaJob
      ? (jbyteArray)(*env)->CallStaticObjectMethod(env, bg.cls, bg.call, jn, ja)
      : (jbyteArray)(*env)->CallObjectMethod(env, act->clazz, g.callMethod, jn, ja);
  if (!jniFailed(env) && r) {
    jsize n = (*env)->GetArrayLength(env, r);
    out = (char *)malloc((size_t)n + 1);
    if (out) {
      (*env)->GetByteArrayRegion(env, r, 0, n, (jbyte *)out);
      out[n] = 0;
      *len = n;
    }
  }
  jniFailed(env);
  (*env)->PopLocalFrame(env, NULL);
  return out;
}

/* A call into the activity's uirelaysObject that gives a HardwareBuffer (a video's picture as
 * its decoder left it, for the GPU to read in place): the system's AHardwareBuffer, borrowed --
 * valid while the Java side keeps the HardwareBuffer --, NULL when none (no such call, Android
 * before 8). Any thread. */
void *uirelays_hardware_buffer(const char *name, int nn, const char *arg, int na) {
  static void *(*fromJava)(JNIEnv *, jobject);
  static int looked;
  if (!looked) {
    looked = 1;
    void *lib = dlopen("libandroid.so", RTLD_NOW);
    if (lib) fromJava = (void *(*)(JNIEnv *, jobject))dlsym(lib, "AHardwareBuffer_fromHardwareBuffer");
  }
  JNIEnv *env = threadEnv();
  ANativeActivity *act = env && fromJava && g.objectMethod ? liveActivity(1) : NULL;
  if (!act) return NULL;
  void *out = NULL;
  (*env)->PushLocalFrame(env, 4);
  jstring jn = newString(env, name, nn);
  jstring ja = newString(env, arg, na);
  jobject o = (*env)->CallObjectMethod(env, act->clazz, g.objectMethod, jn, ja);
  if (!jniFailed(env) && o) out = fromJava(env, o);
  jniFailed(env);
  (*env)->PopLocalFrame(env, NULL);
  return out;
}

/* The Surface of the kit's texture `key` (the activity's uirelaysObject, "media.surface") as a window a decoder
 * draws its pictures into: to be let go of with ANativeWindow_release; NULL when there is none. Any thread. */
void *uirelays_surface_window(const char *key, int n) {
  JNIEnv *env = threadEnv();
  ANativeActivity *act = env && g.objectMethod ? liveActivity(1) : NULL;
  if (!act) return NULL;
  void *out = NULL;
  (*env)->PushLocalFrame(env, 4);
  jstring jn = newString(env, "media.surface", 13);
  jstring ja = newString(env, key, n);
  jobject o = (*env)->CallObjectMethod(env, act->clazz, g.objectMethod, jn, ja);
  if (!jniFailed(env) && o) out = ANativeWindow_fromSurface(env, o);
  jniFailed(env);
  (*env)->PopLocalFrame(env, NULL);
  return out;
}

/* The status and navigation bars take the colors drawn under them: `t` under the status bar,
   `b` under the navigation bar (RGB), told to the activity when they change. */
static void reportSystemBars(uint32_t t, uint32_t b) {
  ANativeActivity *act = liveActivity(0);
  if (!g.env || !g.barsMethod || !act) return;
  if (g.barsKnown && t == g.barTop && b == g.barBottom) return;
  g.barsKnown = 1;
  g.barTop = t;
  g.barBottom = b;
  (*g.env)->CallVoidMethod(g.env, act->clazz, g.barsMethod, (jint)t, (jint)b);
  jniFailed(g.env);
}

/* (the rows under the middle of the status bar and of the navigation bar, in a picture `h` tall) */
static void barRows(int h, int *yt, int *yb) {
  int top = g.haveInsets ? g.insets[0] : g.rect.top;
  int bottom = g.haveInsets ? g.insets[2] : (g.winH - g.rect.bottom);
  *yt = top > 0 ? top / 2 : 0;
  *yb = bottom > 0 ? h - 1 - bottom / 2 : h - 1;
  if (*yb < 0) *yb = 0;
  if (*yt >= h) *yt = h - 1;
  if (*yb >= h) *yb = h - 1;
}

/* Drawn on the CPU: the colors read from the frame drawn. */
static void syncSystemBars(void) {
  if (!g.shadow || g.shH < 2) return;
  int yt, yb;
  barRows(g.shH, &yt, &yb);
  reportSystemBars(colorOf(g.shadow[(size_t)yt * g.shW + g.shW / 2]),
                   colorOf(g.shadow[(size_t)yb * g.shW + g.shW / 2]));
}

void uirelays_finish(void) {
  ANativeActivity *act = liveActivity(1);
  if (act && !g.destroyRequested && !uirelays_service) ANativeActivity_finish(act);
}

void uirelays_layout(int *w, int *h, int *density, int *top, int *left,
                int *bottom, int *right) {
  pthread_mutex_lock(&g.mu);
  *w = g.winW;
  *h = g.winH;
  *density = g.density > 0 ? g.density : 160;
  ARect r = g.rect;
  int have = g.haveInsets;
  int in[4] = { g.insets[0], g.insets[1], g.insets[2], g.insets[3] };
  pthread_mutex_unlock(&g.mu);
  if (have) {                    /* from UiRelaysActivity: bars and keyboard over the picture */
    *top = in[0]; *left = in[1]; *bottom = in[2]; *right = in[3];
  } else if (r.right > r.left && r.bottom > r.top) {
    *top = r.top; *left = r.left;
    *bottom = g.winH - r.bottom; *right = g.winW - r.right;
    if (*bottom < 0) *bottom = 0;
    if (*right < 0) *right = 0;
  } else {
    *top = *left = *bottom = *right = 0;
  }
}

int64_t uirelays_ticks(void) { return nowMs(); }

/* ---- pixels ---------------------------------------------------------------- */

static void ensureShadow(void) {
  if (g.shW == g.winW && g.shH == g.winH && g.shadow) return;
  free(g.shadow);
  g.shW = g.winW > 0 ? g.winW : 1;
  g.shH = g.winH > 0 ? g.winH : 1;
  g.shadow = (uint32_t *)calloc((size_t)g.shW * g.shH, 4);
  g.dirty0 = 0;
  g.dirty1 = g.shH;
}

static void markDirty(int y0, int y1) {
  if (y0 < 0) y0 = 0;
  if (y1 > g.shH) y1 = g.shH;
  if (y0 >= y1) return;
  if (g.dirty0 >= g.dirty1) { g.dirty0 = y0; g.dirty1 = y1; return; }
  if (y0 < g.dirty0) g.dirty0 = y0;
  if (y1 > g.dirty1) g.dirty1 = y1;
}

/* Copy w*h pixels (0x00RRGGBB) to (dx, dy) of the frame, which is kept in
 * the window's format: putting it on the screen is then a plain copy. */
int uirelays_blit(const uint32_t *p, int w, int h, int dx, int dy) {
  ensureShadow();
  g_lent = 0;     /* (the program draws in a buffer of its own again: all of it put, in the window's colors) */
  int x0 = dx < 0 ? 0 : dx, x1 = dx + w > g.shW ? g.shW : dx + w;
  int y0 = dy < 0 ? 0 : dy, y1 = dy + h > g.shH ? g.shH : dy + h;
  if (x0 >= x1 || y0 >= y1) return 1;
  for (int y = y0; y < y1; y++) {
    uint32_t *dst = g.shadow + (size_t)y * g.shW + x0;
    const uint32_t *src = p + (size_t)(y - dy) * w + (x0 - dx);
    for (int x = 0; x < x1 - x0; x++) dst[x] = toWindow(src[x]);
  }
  markDirty(y0, y1);
  return 1;
}

/* Fill a rectangle of the frame, inside the clip, with a 0xAARRGGBB
 * color; one that is not opaque is blended over what is there. */
void uirelays_fill(int x, int y, int w, int h, uint32_t c) {
  ensureShadow();
  uint32_t a = c >> 24;
  if (a == 0 || w <= 0 || h <= 0) return;
  int x0 = x, y0 = y, x1 = x + w, y1 = y + h;
  if (g.clip.w > 0 && g.clip.h > 0) {
    if (x0 < g.clip.x) x0 = g.clip.x;
    if (y0 < g.clip.y) y0 = g.clip.y;
    if (x1 > g.clip.x + g.clip.w) x1 = g.clip.x + g.clip.w;
    if (y1 > g.clip.y + g.clip.h) y1 = g.clip.y + g.clip.h;
  }
  if (x0 < 0) x0 = 0;
  if (y0 < 0) y0 = 0;
  if (x1 > g.shW) x1 = g.shW;
  if (y1 > g.shH) y1 = g.shH;
  if (x0 >= x1 || y0 >= y1) return;
  uint32_t solid = shadowOf(c & 0xFFFFFF);
  for (int yy = y0; yy < y1; yy++) {
    uint32_t *dst = g.shadow + (size_t)yy * g.shW;
    for (int xx = x0; xx < x1; xx++) {
      if (a == 255) { dst[xx] = solid; continue; }
      uint32_t d = colorOf(dst[xx]), r = 0;
      for (int s = 0; s <= 16; s += 8) {
        uint32_t cs = (c >> s) & 0xFF, ds = (d >> s) & 0xFF;
        r |= ((cs * a + ds * (255 - a) + 127) / 255) << s;
      }
      dst[xx] = shadowOf(r);
    }
  }
  markDirty(y0, y1);
}

/* (0.99.63) The window the processor drew on last: Android lends a window to one at a time, and
 * ANativeWindow_lock takes it for the processor for good -- EGL and Vulkan are refused on it then
 * (EGL_BAD_ALLOC, VK_ERROR_NATIVE_WINDOW_IN_USE_KHR). */
static ANativeWindow *cpuWindow;
static int64_t freshAskedAt;       /* (a new window asked for: when; -1 it never came) */

/* (0.99.63) 1: the window is the processor's, and a new one was asked for (`pictureAnew`): it comes as
 * the app's start brought the first. 0: the graphics card may have this one, or there is no other. */
int uirelays_fresh_window(void) {
  if (!g.window || cpuWindow != g.window || freshAskedAt < 0) return 0;
  int64_t t = nowMs();
  if (freshAskedAt) {
    if (t - freshAskedAt < 1500) return 1;
    freshAskedAt = -1;
    return 0;
  }
  int len = 0;
  char *s = uirelays_call("pictureAnew", 11, "", 0, &len);
  int ok = s && len == 1 && s[0] == '1';
  free(s);
  freshAskedAt = ok ? t : -1;
  return ok;
}

/* Put the changed rows of the frame on the screen. */
void uirelays_refresh(void) {
  /* g.window changes only on this (the app) thread: no lock, so a slow
   * buffer swap never stalls the UI thread */
  ANativeWindow *win = g.window;
  if (!win || !g.shadow || g.dirty0 >= g.dirty1) return;
  ANativeWindow_Buffer buf;
  ARect dirty = { 0, g.dirty0, g.shW, g.dirty1 };
  if (ANativeWindow_lock(win, &buf, &dirty) == 0) {
    cpuWindow = win;
    /* the system may ask for more than we changed: copy all it wants */
    int top = dirty.top < 0 ? 0 : dirty.top;
    int bottom = dirty.bottom > buf.height ? buf.height : dirty.bottom;
    int w = buf.width < g.shW ? buf.width : g.shW;
    for (int y = top; y < bottom; y++) {
      uint32_t *dst = (uint32_t *)buf.bits + (size_t)y * buf.stride;
      if (y >= g.shH) { memset(dst, 0x80, (size_t)buf.width * 4); continue; }
      const uint32_t *src = g.shadow + (size_t)y * g.shW;
      if (g_lent) {
        /* (the program's colors made the window's on the way: the one copy) */
        for (int x = 0; x < w; x++) {
          uint32_t c = src[x];
          dst[x] = 0xFF000000u | ((c & 0xFF) << 16) | (c & 0xFF00) | ((c >> 16) & 0xFF);
        }
      } else memcpy(dst, src, (size_t)w * 4);
      if (buf.width > w) memset(dst + w, 0x80, (size_t)(buf.width - w) * 4);
    }
    ANativeWindow_unlockAndPost(win);
    g.dirty0 = g.dirty1 = 0;
  }
  syncSystemBars();
}

/* (0.99.1) the frame lent to the program: its buffer when it is the window's size and the window
 * is opaque (else NULL: pictures are put) */
uint32_t *uirelays_lock_surface(int w, int h) {
  if (alphaOn || !g.window) return NULL;
  ensureShadow();
  if (w != g.shW || h != g.shH) return NULL;
  g_lent = 1;
  return g.shadow;
}

void uirelays_present_surface(int x, int y, int w, int h) {
  (void)x; (void)w;
  markDirty(y, y + h);
}

void uirelays_clip(int x, int y, int w, int h) {
  g.clip.x = x; g.clip.y = y; g.clip.w = w; g.clip.h = h;
}
void uirelays_save(void) { if (g.clipDepth < 8) g.clipStack[g.clipDepth++] = g.clip; }
void uirelays_restore(void) { if (g.clipDepth > 0) g.clip = g.clipStack[--g.clipDepth]; }

/* A font is its size in pixels and how it looks: 1 << 16 bold, 1 << 17 italic (surface_driver.nim's `fontOf`) --
 * Typeface's own numbers, and Android thickens and slants itself the letters of a script with no such face. */
#define FONT_SIZE(f) ((f) & 0xFFFF)
#define FONT_LOOK(f) (((f) >> 16) & 3)

static void usePaint(JNIEnv *env, int size) {
  if (!g.paint) {
    jobject p = (*env)->NewObject(env, g.paintCls, g.paintInit, (jint)1 /* ANTI_ALIAS */);
    if (jniFailed(env) || !p) return;
    g.paint = (*env)->NewGlobalRef(env, p);
    (*env)->DeleteLocalRef(env, p);
    g.paintSize = 0;
  }
  if (g.paintSize != size) {
    (*env)->CallVoidMethod(env, g.paint, g.setTextSize, (jfloat)(FONT_SIZE(size) * 10 / 13.0f));
    if (g.setTypeface && FONT_LOOK(g.paintSize) != FONT_LOOK(size)) {
      jobject face = (*env)->CallStaticObjectMethod(env, g.typefaceCls, g.faceFromStyle, (jint)FONT_LOOK(size));
      if (!jniFailed(env) && face) {
        jobject same = (*env)->CallObjectMethod(env, g.paint, g.setTypeface, face);
        jniFailed(env);
        if (same) (*env)->DeleteLocalRef(env, same);
      }
      if (face) (*env)->DeleteLocalRef(env, face);
    }
    g.paintSize = size;
  }
}

/* (0.99.17) One Bitmap, its Canvas and an int[] kept for the system font's runs, grown as a
 * run needs, and their pixels read into memory of our own: a new Bitmap, Canvas and int[] for
 * each run drawn was Java's garbage every frame text of the system's was drawn. The run is
 * drawn at the bitmap's corner; the rest of it is not read. 0 when Java could not make them. */
static int textRoom(JNIEnv *env, int w, int h) {
  if (!g.textBmp || w > g.textW || h > g.textH) {
    int nw = w > g.textW ? (w + 63) & ~63 : g.textW;
    int nh = h > g.textH ? (h + 15) & ~15 : g.textH;
    if (g.textBmp) {
      (*env)->CallVoidMethod(env, g.textBmp, g.recycle);
      jniFailed(env);
      (*env)->DeleteGlobalRef(env, g.textBmp);
      (*env)->DeleteGlobalRef(env, g.textCanvas);
      g.textBmp = g.textCanvas = NULL;
      g.textW = g.textH = 0;
    }
    jobject bmp = (*env)->CallStaticObjectMethod(env, g.bitmapCls, g.createBitmap,
                                                 (jint)nw, (jint)nh, g.bitmapConfig);
    if (jniFailed(env) || !bmp) return 0;
    jobject canvas = (*env)->NewObject(env, g.canvasCls, g.canvasInit, bmp);
    if (jniFailed(env) || !canvas) {
      (*env)->CallVoidMethod(env, bmp, g.recycle);
      jniFailed(env);
      (*env)->DeleteLocalRef(env, bmp);
      return 0;
    }
    g.textBmp = (*env)->NewGlobalRef(env, bmp);
    g.textCanvas = (*env)->NewGlobalRef(env, canvas);
    (*env)->DeleteLocalRef(env, bmp);
    (*env)->DeleteLocalRef(env, canvas);
    g.textW = nw;
    g.textH = nh;
  }
  if (!g.textArr || w * h > g.textArrN) {
    if (g.textArr) (*env)->DeleteGlobalRef(env, g.textArr);
    g.textArr = NULL;
    g.textArrN = 0;
    jintArray a = (*env)->NewIntArray(env, g.textW * g.textH);
    if (jniFailed(env) || !a) return 0;
    g.textArr = (jintArray)(*env)->NewGlobalRef(env, a);
    (*env)->DeleteLocalRef(env, a);
    g.textArrN = g.textW * g.textH;
  }
  if (w * h > g.textPxN) {
    uint32_t *p = (uint32_t *)realloc(g.textPx, (size_t)g.textArrN * 4);
    if (!p) return 0;
    g.textPx = p;
    g.textPxN = g.textArrN;
  }
  return 1;
}

/* (the run `s` drawn on `ground` -- 0: none --, its w x h pixels into g.textPx, unpremultiplied) */
static int textIntoAt(JNIEnv *env, const char *s, int n, float base, int w, int h, uint32_t fg,
                      jint ground) {
  if (!g.eraseColor || !textRoom(env, w, h)) return 0;
  (*env)->CallVoidMethod(env, g.textBmp, g.eraseColor, ground);
  (*env)->CallVoidMethod(env, g.paint, g.setColor, (jint)(0xFF000000u | fg));
  jstring js = newString(env, s, n);
  (*env)->CallVoidMethod(env, g.textCanvas, g.drawText, js, 0.0f,
                         (jfloat)base, g.paint);
  if (jniFailed(env)) return 0;
  (*env)->CallVoidMethod(env, g.textBmp, g.getPixels, g.textArr, 0, w, 0, 0, w, h);
  if (jniFailed(env)) return 0;
  (*env)->GetIntArrayRegion(env, g.textArr, 0, w * h, (jint *)g.textPx);
  return !jniFailed(env);
}

static int textInto(JNIEnv *env, const char *s, int n, int size, int w, int h, uint32_t fg, jint ground) {
  return textIntoAt(env, s, n, FONT_SIZE(size) * 11 / 13.0f, w, h, fg, ground);
}

/* Width in pixels of UTF-8 text in the system font, `size` a font as above: its pixels a line, its look. */
int uirelays_text_width(const char *s, int n, int size) {
  JNIEnv *env = g.env;
  if (!env || !g.paintInit || n <= 0) return 0;
  (*env)->PushLocalFrame(env, 4);
  usePaint(env, size);
  int w = 0;
  if (g.paint) {
    jstring js = newString(env, s, n);
    w = (int)((*env)->CallFloatMethod(env, g.paint, g.measureText, js) + 0.99f);
  }
  jniFailed(env);
  (*env)->PopLocalFrame(env, NULL);
  return w;
}

/* Draw text with the system font -- Android shapes and orders Arabic and
 * other scripts -- on `bg` at (x, y) of the frame, inside the clip. */
int uirelays_text_draw(const char *s, int n, int size, int x, int y, uint32_t fg,
                  uint32_t bg) {
  JNIEnv *env = g.env;
  if (!env || !g.paintInit || !g.bitmapConfig || n <= 0) return 0;
  ensureShadow();
  int w = uirelays_text_width(s, n, size);
  int h = FONT_SIZE(size);
  if (w <= 0) return 0;
  int cx0 = g.clip.w > 0 ? g.clip.x : 0, cy0 = g.clip.h > 0 ? g.clip.y : 0;
  int cx1 = g.clip.w > 0 ? g.clip.x + g.clip.w : g.shW;
  int cy1 = g.clip.h > 0 ? g.clip.y + g.clip.h : g.shH;
  if (cx0 < 0) cx0 = 0;
  if (cy0 < 0) cy0 = 0;
  if (cx1 > g.shW) cx1 = g.shW;
  if (cy1 > g.shH) cy1 = g.shH;
  if (x >= cx1 || y >= cy1 || x + w <= cx0 || y + h <= cy0) return w;
  (*env)->PushLocalFrame(env, 8);
  usePaint(env, size);
  if (g.paint && textInto(env, s, n, size, w, h, fg, (jint)(0xFF000000u | bg))) {
    const uint32_t *px = g.textPx;
    for (int j = 0; j < h; j++) {
      int yy = y + j;
      if (yy < cy0 || yy >= cy1) continue;
      for (int i = 0; i < w; i++) {
        int xx = x + i;
        if (xx < cx0 || xx >= cx1) continue;
        g.shadow[(size_t)yy * g.shW + xx] = shadowOf(px[j * w + i] & 0xFFFFFF);
      }
    }
    markDirty(y, y + h);
  }
  jniFailed(env);
  (*env)->PopLocalFrame(env, NULL);
  return w;
}

/* The run as `uirelays_text_draw` draws it, on transparency instead of the
 * frame (renderText: the toolkit blends it into its frame itself, under
 * what is drawn over it, or puts it on the GPU): w x h premultiplied ARGB
 * pixels in `*out` (malloc'd: the caller frees them); returns the width,
 * 0 for none. */
static int textRender(const char *s, int n, int size, int h, float base, uint32_t fg, uint32_t **out, int *outH) {
  JNIEnv *env = g.env;
  *out = NULL;
  *outH = 0;
  if (!env || !g.paintInit || !g.bitmapConfig || n <= 0) return 0;
  int w = uirelays_text_width(s, n, size);
  if (w <= 0 || h <= 0) return 0;
  int done = 0;
  (*env)->PushLocalFrame(env, 8);
  usePaint(env, size);
  if (g.paint && textIntoAt(env, s, n, base, w, h, fg, 0)) {
    uint32_t *p = (uint32_t *)malloc((size_t)w * h * 4);
    if (p) {
      /* getPixels gives them unpremultiplied. */
      for (int k = 0; k < w * h; k++) {
        uint32_t v = g.textPx[k];
        uint32_t a = v >> 24;
        uint32_t r = ((v >> 16) & 255) * a / 255;
        uint32_t gg = ((v >> 8) & 255) * a / 255;
        uint32_t b = (v & 255) * a / 255;
        p[k] = (a << 24) | (r << 16) | (gg << 8) | b;
      }
      *out = p;
      *outH = h;
      done = 1;
    }
  }
  jniFailed(env);
  (*env)->PopLocalFrame(env, NULL);
  return done ? w : 0;
}

int uirelays_text_render(const char *s, int n, int size, uint32_t fg, uint32_t **out, int *outH) {
  return textRender(s, n, size, FONT_SIZE(size), FONT_SIZE(size) * 11 / 13.0f, fg, out, outH);
}

/* An emoji (retroui/emojifont), in a font of `size` * 10 / 13: with room over a line's letters and under
 * them -- the pictures of Android's font of them go a little lower than a line does. */
int uirelays_emoji_render(const char *s, int n, int size, uint32_t fg, uint32_t **out, int *outH) {
  return textRender(s, n, size, size * 3 / 2, (float)size, fg, out, outH);
}

/* ---- commands from the UI thread, run on the app thread ---------------------- */

static void readDensity(void) {
  ANativeActivity *act = liveActivity(0);   /* (made again: its start sends CMD_CONFIG) */
  if (!act) return;
  if (!g.config) g.config = AConfiguration_new();
  AConfiguration_fromAssetManager(g.config, act->assetManager);
  int d = __atomic_load_n(&g.toldDensity, __ATOMIC_ACQUIRE);
  if (d <= 0) d = AConfiguration_getDensity(g.config);
  g.density = (d <= 0 || d == ACONFIGURATION_DENSITY_ANY ||
               d == ACONFIGURATION_DENSITY_NONE) ? 160 : d;
}


/* ---- OpenGL ES (EGL) ------------------------------------------------------
 * When the app draws with the GPU: an EGL context on the window instead of
 * ANativeWindow_lock. libEGL and libGLESv2 are opened at run time (no NDK
 * headers, nothing linked); the surface follows the window as it comes and
 * goes, and a context the system lost is made again (the app then draws
 * everything anew). */

typedef void *EGLDisplay_, *EGLConfig_, *EGLContext_, *EGLSurface_;
typedef int32_t EGLint_;
typedef unsigned int EGLBoolean_;

#define R_EGL_NONE 0x3038
#define R_EGL_SURFACE_TYPE 0x3033
#define R_EGL_WINDOW_BIT 0x0004
#define R_EGL_RENDERABLE_TYPE 0x3040
#define R_EGL_OPENGL_ES2_BIT 0x0004
#define R_EGL_RED_SIZE 0x3024
#define R_EGL_GREEN_SIZE 0x3023
#define R_EGL_BLUE_SIZE 0x3022
#define R_EGL_ALPHA_SIZE 0x3021
#define R_EGL_DEPTH_SIZE 0x3025
#define R_EGL_NATIVE_VISUAL_ID 0x302E
#define R_EGL_CONTEXT_CLIENT_VERSION 0x3098
#define R_EGL_EXTENSIONS 0x3055
#define R_EGL_HEIGHT 0x3056
#define R_EGL_BUFFER_AGE_EXT 0x313D
#define R_EGL_CONTEXT_LOST 0x300E
#define R_EGL_BAD_ALLOC 0x3003
#define R_EGL_BAD_CURRENT_SURFACE 0x3007
#define R_EGL_BAD_NATIVE_WINDOW 0x300B
#define R_EGL_BAD_SURFACE 0x300D

static struct {
  void *lib, *gles;
  EGLDisplay_ dpy;
  EGLConfig_ cfg;
  EGLContext_ ctx;
  EGLSurface_ surf;
  int on, gen;
  EGLDisplay_ (*GetDisplay)(void *);
  EGLBoolean_ (*Initialize)(EGLDisplay_, EGLint_ *, EGLint_ *);
  EGLBoolean_ (*ChooseConfig)(EGLDisplay_, const EGLint_ *, EGLConfig_ *, EGLint_, EGLint_ *);
  EGLBoolean_ (*GetConfigAttrib)(EGLDisplay_, EGLConfig_, EGLint_, EGLint_ *);
  EGLContext_ (*CreateContext)(EGLDisplay_, EGLConfig_, EGLContext_, const EGLint_ *);
  EGLSurface_ (*CreateWindowSurface)(EGLDisplay_, EGLConfig_, void *, const EGLint_ *);
  EGLBoolean_ (*MakeCurrent)(EGLDisplay_, EGLSurface_, EGLSurface_, EGLContext_);
  EGLBoolean_ (*SwapBuffers)(EGLDisplay_, EGLSurface_);
  EGLBoolean_ (*SwapInterval)(EGLDisplay_, EGLint_);
  EGLBoolean_ (*DestroySurface)(EGLDisplay_, EGLSurface_);
  EGLBoolean_ (*DestroyContext)(EGLDisplay_, EGLContext_);
  EGLBoolean_ (*Terminate)(EGLDisplay_);
  EGLint_ (*GetError)(void);
  void *(*GetProcAddress)(const char *);
  /* (0.99.24: what changed shown alone -- the buffer's age known, the frame drawn into it where
     it changed; told to the system, which composes only that. Each nil where the driver lacks it) */
  const char *(*QueryString)(EGLDisplay_, EGLint_);
  EGLBoolean_ (*QuerySurface)(EGLDisplay_, EGLSurface_, EGLint_, EGLint_ *);
  EGLBoolean_ (*SwapWithDamage)(EGLDisplay_, EGLSurface_, EGLint_ *, EGLint_);
  int hasAge;
  /* (0.99.26: when each frame was on the glass -- EGL_ANDROID_get_frame_timestamps; nil without) */
  EGLBoolean_ (*SurfaceAttrib)(EGLDisplay_, EGLSurface_, EGLint_, EGLint_);
  EGLBoolean_ (*GetNextFrameId)(EGLDisplay_, EGLSurface_, uint64_t *);
  EGLBoolean_ (*TimestampSupported)(EGLDisplay_, EGLSurface_, EGLint_);
  EGLBoolean_ (*GetFrameTimestamps)(EGLDisplay_, EGLSurface_, uint64_t, EGLint_, const EGLint_ *, int64_t *);
  int timestamps;              /* the surface tells them */
  int mutableOk, autoRefresh, front;   /* (0.99.28: front-buffer ink -- see uirelays_gl_front) */
  int64_t frameNo;             /* frames swapped, by our count */
  uint64_t frameIds[64];       /* EGL's id of each of the last ones + 1 (0: none), by frameNo % 64 */
} gl;

static int glLoad(void) {
  if (gl.lib) return 1;
  gl.lib = dlopen("libEGL.so", RTLD_NOW | RTLD_LOCAL);
  if (!gl.lib) return 0;
#define SYM(f, n) if (!(*(void **)&gl.f = dlsym(gl.lib, n))) return 0
  SYM(GetDisplay, "eglGetDisplay"); SYM(Initialize, "eglInitialize");
  SYM(ChooseConfig, "eglChooseConfig"); SYM(GetConfigAttrib, "eglGetConfigAttrib");
  SYM(CreateContext, "eglCreateContext"); SYM(CreateWindowSurface, "eglCreateWindowSurface");
  SYM(MakeCurrent, "eglMakeCurrent"); SYM(SwapBuffers, "eglSwapBuffers");
  SYM(SwapInterval, "eglSwapInterval"); SYM(DestroySurface, "eglDestroySurface");
  SYM(DestroyContext, "eglDestroyContext"); SYM(Terminate, "eglTerminate");
  SYM(GetError, "eglGetError"); SYM(GetProcAddress, "eglGetProcAddress");
#undef SYM
  *(void **)&gl.QueryString = dlsym(gl.lib, "eglQueryString");
  *(void **)&gl.QuerySurface = dlsym(gl.lib, "eglQuerySurface");
  gl.gles = dlopen("libGLESv2.so", RTLD_NOW | RTLD_LOCAL);
  return 1;
}

/* (0.99.4) Drawn by a GPU's API that shows frames itself (Vulkan): its rows under the bars, and
   the colors it read there from a frame it showed (0xRRGGBB each) -- as `syncSystemBarsGl`. */
void uirelays_bar_rows(int h, int *yt, int *yb) { barRows(h, yt, yb); }
void uirelays_system_bars(uint32_t top, uint32_t bottom) {
  if (g.stopped || !g.env || !g.barsMethod) return;
  reportSystemBars(top, bottom);
}

/* Drawn with the GPU: the colors read from the frame about to be shown (the CPU's picture is not
   drawn then -- read from it, the bars' icons went white on a light window). */
static void syncSystemBarsGl(void) {
  static void (*readPixels)(int, int, int, int, unsigned, unsigned, void *);
  if (!readPixels && gl.gles) *(void **)&readPixels = dlsym(gl.gles, "glReadPixels");
  if (!readPixels && gl.GetProcAddress) *(void **)&readPixels = gl.GetProcAddress("glReadPixels");
  int w = g.winW, h = g.winH;
  if (!readPixels || w < 2 || h < 2 || !g.env || !g.barsMethod) return;
  /* (the activity not seen -- behind the other apps, its picture a floating window's --: its bars
     are not to be colored, nothing read back, the GPU not waited for) */
  if (g.stopped) return;
  int yt, yb;
  barRows(h, &yt, &yb);
  unsigned char px[8] = {0};
  /* (GL counts rows from the bottom; GL_RGBA, GL_UNSIGNED_BYTE) */
  readPixels(w / 2, h - 1 - yt, 1, 1, 0x1908, 0x1401, px);
  readPixels(w / 2, h - 1 - yb, 1, 1, 0x1908, 0x1401, px + 4);
  reportSystemBars(((uint32_t)px[0] << 16) | ((uint32_t)px[1] << 8) | px[2],
                   ((uint32_t)px[4] << 16) | ((uint32_t)px[5] << 8) | px[6]);
}

static int glContext(void) {
  /* (0.99.24: OpenGL ES 3 asked for first -- the frame's rectangles as records, ETC2 read by the
     GPU --, 2 where the device has no 3) */
  const EGLint_ c3[] = { R_EGL_CONTEXT_CLIENT_VERSION, 3, R_EGL_NONE };
  const EGLint_ ca[] = { R_EGL_CONTEXT_CLIENT_VERSION, 2, R_EGL_NONE };
  gl.ctx = gl.CreateContext(gl.dpy, gl.cfg, 0, c3);
  if (!gl.ctx) gl.ctx = gl.CreateContext(gl.dpy, gl.cfg, 0, ca);
  if (!gl.ctx) return 0;
  gl.gen++;
  return 1;
}

static void glSurfaceDrop(void) {
  if (!gl.dpy) return;
  gl.MakeCurrent(gl.dpy, 0, 0, 0);
  if (gl.surf) gl.DestroySurface(gl.dpy, gl.surf);
  gl.surf = 0;
}

/* A surface on the window, the context current on it. */
int uirelays_gl_front(int on);

static int glSurfaceMake(void) {
  if (!g.window || !gl.ctx) return 0;
  EGLint_ vid = 0;
  gl.GetConfigAttrib(gl.dpy, gl.cfg, R_EGL_NATIVE_VISUAL_ID, &vid);
  ANativeWindow_setBuffersGeometry(g.window, 0, 0, vid);
  gl.surf = gl.CreateWindowSurface(gl.dpy, gl.cfg, g.window, 0);
  if (!gl.surf) return 0;
  /* (0.99.26: the frames' times on the glass asked for, where the surface tells them; a new surface's
     frames numbered on, the old ones' ids forgotten) */
  memset(gl.frameIds, 0, sizeof gl.frameIds);
  gl.timestamps = gl.SurfaceAttrib && gl.GetNextFrameId && gl.GetFrameTimestamps && gl.TimestampSupported &&
                  gl.TimestampSupported(gl.dpy, gl.surf, 0x343A) &&      /* EGL_DISPLAY_PRESENT_TIME_ANDROID */
                  gl.SurfaceAttrib(gl.dpy, gl.surf, 0x3430, 1);           /* EGL_TIMESTAMPS_ANDROID */
  if (!gl.MakeCurrent(gl.dpy, gl.surf, gl.surf, gl.ctx)) {
    if (gl.GetError() != R_EGL_CONTEXT_LOST) { glSurfaceDrop(); return 0; }
    /* the context was lost while away: a new one */
    gl.DestroyContext(gl.dpy, gl.ctx);
    if (!glContext() || !gl.MakeCurrent(gl.dpy, gl.surf, gl.surf, gl.ctx)) {
      glSurfaceDrop();
      return 0;
    }
  }
  {
    const char *tear = getenv("RETRO_TEARING");   /* (0.99.28: "1", at once, tearing: a game's) */
    gl.SwapInterval(gl.dpy, tear && strcmp(tear, "1") == 0 ? 0 : 1);
  }
  if (gl.front) {                                 /* (0.99.28: a new surface drawn as the last was) */
    gl.front = 0;
    uirelays_gl_front(1);
  }
  return 1;
}

/* The configuration the window's surfaces are made with. (0.99.28) With RETRO_FRONT_BUFFER=1, one
   whose surface may be drawn straight on the screen's buffer (EGL_KHR_mutable_render_buffer), where
   there is one -- else as before. */
static int glChoose(int alpha, EGLint_ *n) {
  const char *fb = getenv("RETRO_FRONT_BUFFER");
  if (gl.mutableOk && fb && strcmp(fb, "1") == 0) {
    const EGLint_ am[] = { R_EGL_SURFACE_TYPE, R_EGL_WINDOW_BIT | 0x1000,   /* EGL_MUTABLE_RENDER_BUFFER_BIT_KHR */
                           R_EGL_RENDERABLE_TYPE, R_EGL_OPENGL_ES2_BIT,
                           R_EGL_RED_SIZE, 8, R_EGL_GREEN_SIZE, 8, R_EGL_BLUE_SIZE, 8,
                           R_EGL_ALPHA_SIZE, alpha ? 8 : 0,
                           R_EGL_DEPTH_SIZE, 0, R_EGL_NONE };
    if (gl.ChooseConfig(gl.dpy, am, &gl.cfg, 1, n) && *n >= 1) return 1;
    gl.mutableOk = 0;
  }
  const EGLint_ at[] = { R_EGL_SURFACE_TYPE, R_EGL_WINDOW_BIT,
                         R_EGL_RENDERABLE_TYPE, R_EGL_OPENGL_ES2_BIT,
                         R_EGL_RED_SIZE, 8, R_EGL_GREEN_SIZE, 8, R_EGL_BLUE_SIZE, 8,
                         R_EGL_ALPHA_SIZE, alpha ? 8 : 0,
                         R_EGL_DEPTH_SIZE, 0, R_EGL_NONE };
  return gl.ChooseConfig(gl.dpy, at, &gl.cfg, 1, n);
}

/* (0.99.28) Front-buffer ink: the window's frames drawn straight on the buffer the screen shows (`on`),
   not on one queued behind it -- a pen's stroke on the glass a refresh or two sooner, what changes
   seen as it is drawn (a big change may tear) --, or as before. Only where the surface was made for
   it (RETRO_FRONT_BUFFER=1, EGL_KHR_mutable_render_buffer); from the next frame shown. 1 when so. */
int uirelays_gl_front(int on) {
  on = on ? 1 : 0;
  if (!gl.on || !gl.surf || !gl.mutableOk || !gl.SurfaceAttrib) return 0;
  if (on == gl.front) return 1;
  if (!gl.SurfaceAttrib(gl.dpy, gl.surf, 0x3086, on ? 0x3085 : 0x3084)) return 0;   /* EGL_RENDER_BUFFER: SINGLE / BACK */
  if (on && gl.autoRefresh) gl.SurfaceAttrib(gl.dpy, gl.surf, 0x314C, 1);   /* EGL_FRONT_BUFFER_AUTO_REFRESH_ANDROID */
  gl.front = on;
  return 1;
}

int uirelays_gl_start(void) {
  if (gl.on) return 1;
  /* (0.99.63: no window now -- the app in the background --: a context with no surface is current
     nowhere, and the first question asked of it ended the app) */
  if (!g.window) return 0;
  if (!glLoad()) return 0;
  gl.dpy = gl.GetDisplay(0);
  EGLint_ ma, mi;
  if (!gl.dpy || !gl.Initialize(gl.dpy, &ma, &mi)) { gl.dpy = 0; return 0; }
  {
    const char *ext = gl.QueryString ? gl.QueryString(gl.dpy, R_EGL_EXTENSIONS) : 0;
    gl.hasAge = ext && gl.QuerySurface && strstr(ext, "EGL_EXT_buffer_age") != 0;
    /* (0.99.28: front-buffer ink, where the surface may be single-buffered) */
    gl.mutableOk = ext && strstr(ext, "EGL_KHR_mutable_render_buffer") != 0;
    gl.autoRefresh = ext && strstr(ext, "EGL_ANDROID_front_buffer_auto_refresh") != 0;
    if (gl.mutableOk && !gl.SurfaceAttrib) *(void **)&gl.SurfaceAttrib = dlsym(gl.lib, "eglSurfaceAttrib");
    gl.SwapWithDamage = 0;
    if (ext && strstr(ext, "EGL_KHR_swap_buffers_with_damage"))
      *(void **)&gl.SwapWithDamage = gl.GetProcAddress("eglSwapBuffersWithDamageKHR");
    if (!gl.SwapWithDamage && ext && strstr(ext, "EGL_EXT_swap_buffers_with_damage"))
      *(void **)&gl.SwapWithDamage = gl.GetProcAddress("eglSwapBuffersWithDamageEXT");
    gl.GetNextFrameId = 0; gl.GetFrameTimestamps = 0; gl.TimestampSupported = 0;
    const char *timing = getenv("RETRO_GL_TIMING");      /* ("0": not asked) */
    if (ext && strstr(ext, "EGL_ANDROID_get_frame_timestamps") && !(timing && strcmp(timing, "0") == 0)) {
      *(void **)&gl.SurfaceAttrib = dlsym(gl.lib, "eglSurfaceAttrib");
      *(void **)&gl.GetNextFrameId = gl.GetProcAddress("eglGetNextFrameIdANDROID");
      *(void **)&gl.GetFrameTimestamps = gl.GetProcAddress("eglGetFrameTimestampsANDROID");
      *(void **)&gl.TimestampSupported = gl.GetProcAddress("eglGetFrameTimestampSupportedANDROID");
    }
  }
  EGLint_ n = 0;
  if (!glChoose(alphaOn, &n) || n < 1 || !glContext()) {
    gl.Terminate(gl.dpy);
    gl.dpy = 0;
    return 0;
  }
  if (!glSurfaceMake()) {
    gl.DestroyContext(gl.dpy, gl.ctx);
    gl.ctx = 0;
    gl.Terminate(gl.dpy);
    gl.dpy = 0;
    return 0;
  }
  gl.on = 1;
  /* The CPU's copy of the screen is not needed while the GPU draws. */
  free(g.shadow);
  g.shadow = 0;
  g.shW = g.shH = 0;
  return 1;
}

void uirelays_gl_stop(void) {
  if (!gl.on) return;
  glSurfaceDrop();
  if (gl.ctx) gl.DestroyContext(gl.dpy, gl.ctx);
  gl.ctx = 0;
  gl.Terminate(gl.dpy);
  gl.dpy = 0;
  gl.on = 0;
  if (g.window)
    ANativeWindow_setBuffersGeometry(g.window, 0, 0,
                                     alphaOn ? WINDOW_FORMAT_RGBA_8888 : WINDOW_FORMAT_RGBX_8888);
  ensureShadow();
  markDirty(0, g.shH);
}

int uirelays_gl_ready(void) {
  /* (0.99.63: the window there and no surface on it -- the system was not done with the old one as it
     came --: asked for again, ten times a second) */
  static int64_t last;
  if (gl.on && !gl.surf && g.window && nowMs() - last >= 100) {
    last = nowMs();
    glSurfaceMake();
  }
  return gl.on && gl.surf != 0;
}

/* The window shows what is behind it where its pixels are clear (`on`), or is opaque: its
 * buffers' format with alpha or without, and -- drawing with the GPU -- a context whose
 * configuration has alpha (made again: what the GPU kept is sent again). On the app's thread. */
int uirelays_set_alpha(int on) {
  on = on ? 1 : 0;
  if (on == alphaOn) return 1;
  alphaOn = on;
  if (g.window)
    ANativeWindow_setBuffersGeometry(g.window, 0, 0,
                                     on ? WINDOW_FORMAT_RGBA_8888 : WINDOW_FORMAT_RGBX_8888);
  if (gl.on) {
    glSurfaceDrop();
    gl.DestroyContext(gl.dpy, gl.ctx);
    gl.ctx = 0;
    EGLint_ n = 0;
    if (!glChoose(on, &n) || n < 1 || !glContext()) return 0;
    if (g.window) glSurfaceMake();
  }
  if (g.shadow) markDirty(0, g.shH);
  push(UR_RESUME);                    /* everything is drawn again */
  return 1;
}
int uirelays_gl_gen(void) { return gl.gen; }

void *uirelays_gl_proc(const char *name) {
  void *p = gl.GetProcAddress ? gl.GetProcAddress(name) : 0;
  if (!p && gl.gles) p = dlsym(gl.gles, name);
  return p;
}

/* How many frames old the window's buffer is about to be drawn into: 1 the frame shown last, 0 not
   known (no EGL_EXT_buffer_age, a new surface). (0.99.24) */
int uirelays_gl_age(void) {
  if (!gl.on || !gl.surf || !gl.hasAge) return 0;
  EGLint_ v = 0;
  if (!gl.QuerySurface(gl.dpy, gl.surf, R_EGL_BUFFER_AGE_EXT, &v)) return 0;
  return v;
}

static int glSwapWith(const int *rects, int n);

/* The frame drawn shown. 0: drawing with the GPU cannot go on. */
int uirelays_gl_swap(void) { return glSwapWith(0, 0); }

/* The same, only `rects` (x, y, w, h each, rows from the top) changed since the last: the system
   composes only them where it can. (0.99.24) */
int uirelays_gl_swap_damage(const int *rects, int n) { return glSwapWith(rects, n); }

/* (0.99.26) The last frame swapped's number, by our count -- 0 none yet --; -1 where the surface
   does not tell when frames were on the glass. */
int64_t uirelays_gl_frame_id(void) { return gl.on && gl.surf && gl.timestamps ? gl.frameNo : -1; }

/* (0.99.26) When frame `no` was on the glass: CLOCK_MONOTONIC ns; -2 not yet known, -1 never. */
int64_t uirelays_gl_glass_ns(int64_t no) {
  if (!gl.on || !gl.surf || !gl.timestamps || no <= 0 || no > gl.frameNo || gl.frameNo - no >= 64) return -1;
  uint64_t id = gl.frameIds[no % 64];
  if (!id) return -1;
  const EGLint_ names[1] = { 0x343A };         /* EGL_DISPLAY_PRESENT_TIME_ANDROID */
  int64_t v = -1;
  if (!gl.GetFrameTimestamps(gl.dpy, gl.surf, id - 1, 1, names, &v)) return -1;
  return v;                                    /* (-2: EGL_TIMESTAMP_PENDING_ANDROID) */
}

static int glSwapWith(const int *rects, int n) {
  if (!gl.on) return 0;
  if (!gl.surf) return 1;            /* no window now: nothing to show */
  syncSystemBarsGl();
  if (gl.timestamps) {
    uint64_t id = 0;
    if (gl.GetNextFrameId(gl.dpy, gl.surf, &id)) {
      gl.frameNo++;
      gl.frameIds[gl.frameNo % 64] = id + 1;
    }
  }
  EGLBoolean_ ok;
  EGLint_ h = 0;
  if (rects && n > 0 && n <= 64 && gl.SwapWithDamage && gl.QuerySurface &&
      gl.QuerySurface(gl.dpy, gl.surf, R_EGL_HEIGHT, &h) && h > 0) {
    EGLint_ r[256];
    for (int i = 0; i < n; i++) {
      r[4 * i] = rects[4 * i];
      r[4 * i + 1] = h - rects[4 * i + 1] - rects[4 * i + 3];    /* (EGL's rows count from the bottom) */
      r[4 * i + 2] = rects[4 * i + 2];
      r[4 * i + 3] = rects[4 * i + 3];
    }
    ok = gl.SwapWithDamage(gl.dpy, gl.surf, r, n);
  } else ok = gl.SwapBuffers(gl.dpy, gl.surf);
  if (!ok) {
    EGLint_ e = gl.GetError();
    if (e == R_EGL_CONTEXT_LOST) {
      glSurfaceDrop();
      gl.DestroyContext(gl.dpy, gl.ctx);
      if (!glContext() || !glSurfaceMake()) return 0;
    } else if (e == R_EGL_BAD_SURFACE || e == R_EGL_BAD_NATIVE_WINDOW ||
               e == R_EGL_BAD_CURRENT_SURFACE || e == R_EGL_BAD_ALLOC) {
      /* the window's surface went from under the frame -- its picture moved to another surface
         (a floating window's), or the system made it anew --: made again on the window there is
         now (none now: it comes with the next one) */
      glSurfaceDrop();
      if (g.window && !glSurfaceMake()) return 0;
    } else return 0;
    push(UR_RESUME);              /* everything is drawn again */
  }
  return 1;
}

static void processCmd(int cmd) {
  switch (cmd) {
  case CMD_INPUT:
    pthread_mutex_lock(&g.mu);
    if (g.queue) AInputQueue_detachLooper(g.queue);
    g.queue = g.pendingQueue;
    if (g.queue)
      AInputQueue_attachLooper(g.queue, g.looper, LOOPER_ID_INPUT, NULL, NULL);
    pthread_cond_broadcast(&g.cond);
    pthread_mutex_unlock(&g.mu);
    break;
  case CMD_WINDOW:
    pthread_mutex_lock(&g.mu);
    if (gl.on) glSurfaceDrop();     /* off the old window before it goes */
    if (g.window != g.pendingWindow) { cpuWindow = NULL; freshAskedAt = 0; }
    g.window = g.pendingWindow;
    if (g.window) {
      ANativeWindow_setBuffersGeometry(g.window, 0, 0,
                                       alphaOn ? WINDOW_FORMAT_RGBA_8888 : WINDOW_FORMAT_RGBX_8888);
      g.winW = ANativeWindow_getWidth(g.window);
      g.winH = ANativeWindow_getHeight(g.window);
      if (gl.on) glSurfaceMake();
    }
    pthread_cond_broadcast(&g.cond);
    pthread_mutex_unlock(&g.mu);
    if (g.window) {
      if (!gl.on) ensureShadow();
      markDirty(0, g.shH);
      pushResize();
      push(UR_RESUME);
    } else {
      g.keyboardShown = 0;
      push(UR_PAUSE);
    }
    break;
  case CMD_RESIZE:
    pthread_mutex_lock(&g.mu);
    if (g.window) {
      g.winW = ANativeWindow_getWidth(g.window);
      g.winH = ANativeWindow_getHeight(g.window);
    }
    pthread_mutex_unlock(&g.mu);
    if (!gl.on) ensureShadow();
    markDirty(0, g.shH);
    pushResize();
    break;
  case CMD_RECT:
    pthread_mutex_lock(&g.mu);
    g.rect = g.pendingRect;
    pthread_mutex_unlock(&g.mu);
    pushResize();
    break;
  case CMD_FOCUS: push(UR_FOCUS); break;
  case CMD_UNFOCUS:
    g.keyboardShown = 0;
    push(UR_UNFOCUS);
    break;
  case CMD_TEXT: takeInbox(); break;
  case CMD_ACCESS: push(UR_NONE); break;     /* (the app's loop goes on: a screen reader asked) */
  case CMD_TOUCH: {
    int t[128][3];
    int n;
    pthread_mutex_lock(&g.mu);
    n = touchAskN;
    memcpy(t, touchAsks, sizeof(int) * 3 * (size_t)n);
    touchAskN = 0;
    pthread_mutex_unlock(&g.mu);
    g_mouse = 0;
    for (int i = 0; i < n; i++) {
      int x = t[i][1], y = t[i][2];
      if (t[i][0] == 3) { x = -100000; y = -100000; }
      pushMove(x, y);
      if (t[i][0] == 0) {
        UrEvent *e = push(UR_DOWN);
        e->x = x; e->y = y; e->button = 0; e->clicks = 1;
      } else if (t[i][0] >= 2) {
        UrEvent *e = push(UR_UP);
        e->x = x; e->y = y; e->button = 0;
      }
    }
    break;
  }
  case CMD_CONFIG: {
    int old = g.density;
    readDensity();
    if (old != g.density) {
      UrEvent *e = push(UR_METRICS);
      e->x = g.winW; e->y = g.winH;
    }
    break;
  }
  case CMD_STOP: g.stopped = 1; break;
  case CMD_START: g.stopped = 0; break;
  case CMD_DESTROY:
    g.destroyRequested = 1;
    push(UR_QUIT);
    break;
  }
}

/* ---- input ------------------------------------------------------------------- */

static int pointerIndex(AInputEvent *ev) {
  size_t n = AMotionEvent_getPointerCount(ev);
  for (size_t i = 0; i < n; i++)
    if (AMotionEvent_getPointerId(ev, i) == g.pointerId) return (int)i;
  return -1;
}

/* Two fingers: where their middle is and how far apart they are. */
/* The two fingers of the gesture now (the picture's pixels): a view under the picture is given
 * them as they are (uirelays_fingers), a pinch in a web page or a map its own. */
static volatile float g_fingers[4];
int uirelays_fingers(float *xy) {
  for (int i = 0; i < 4; i++) xy[i] = g_fingers[i];
  return 2;
}

static int twoFingers(AInputEvent *ev, float *cx, float *cy, float *d) {
  size_t n = AMotionEvent_getPointerCount(ev);
  int ia = -1, ib = -1;
  for (size_t i = 0; i < n; i++) {
    int id = AMotionEvent_getPointerId(ev, i);
    if (id == g.g2a) ia = (int)i;
    if (id == g.g2b) ib = (int)i;
  }
  if (ia < 0 || ib < 0) return 0;
  float ax = evX(ev, ia), ay = evY(ev, ia);
  float bx = evX(ev, ib), by = evY(ev, ib);
  g_fingers[0] = ax; g_fingers[1] = ay; g_fingers[2] = bx; g_fingers[3] = by;
  *cx = (ax + bx) / 2;
  *cy = (ay + by) / 2;
  float dx = ax - bx, dy = ay - by;
  *d = sqrtf(dx * dx + dy * dy);
  return 1;
}

/* (0.99.62) where the first finger is from their middle: the other is as far on its other side */
static void gestureFingers(UrEvent *e, float cx, float cy) {
  e->clicks = (int)lroundf(g_fingers[0] - cx);
  e->key = (int)lroundf(g_fingers[1] - cy);
}

static void pushGesture(int phase, float cx, float cy, float scale, float dx, float dy) {
  UrEvent *e = push(UR_GESTURE);
  e->x = (int)cx; e->y = (int)cy; e->button = phase;
  e->pressure = scale; e->tilt = dx; e->azimuth = dy;
  gestureFingers(e, cx, cy);
}

static void endGesture(void) {
  if (!g.g2) return;
  pushGesture(2, g.g2x, g.g2y, 1, 0, 0);
  g.g2 = 0;
  g.g2wait = 1;
}

/* (a place in the window beside the app's picture: a free window's title bar over it, or the
 * edges of a free window -- where the system's frame takes a drag to size it) */
static int besidePicture(const AInputEvent *ev) {
  float x = AMotionEvent_getX(ev, 0), y = AMotionEvent_getY(ev, 0);
  int sx = g.surfX, sy = g.surfY;
  if (x < sx || y < sy) return 1;
  if (sx > 0 || sy > 0) {                  /* (a free window: its edges too) */
    int edge = (g.density > 0 ? g.density : 160) * 8 / 160;
    if (x < sx + edge || (g.winW > 0 && x >= sx + g.winW - edge) ||
        (g.winH > 0 && y >= sy + g.winH - edge)) return 1;
  }
  return 0;
}

/* The parts of the picture that are a system view's under it -- a web page, a map --, and in them the
 * places of what the app draws on it that takes presses (its picture's pixels: x, y, w, h). A touch, a
 * wheel's turn, a hover there goes straight on to the window's views, as Android made it: no frame of the
 * app's is waited for, none drawn. The app says them as a frame ends, on this thread. */
#define UR_ZONES 8
#define UR_HOLES 64
static struct { int n, m, z[UR_ZONES * 4], h[UR_HOLES * 4]; } g_pass;
static int g_passPressed = -1, g_passHover;

int uirelays_pass_zones(const int *zones, int n, const int *holes, int m) {
  if (n > UR_ZONES || m > UR_HOLES) n = m = 0;           /* (too many: the app hands them on itself) */
  g_pass.n = n;
  g_pass.m = m;
  if (n) memcpy(g_pass.z, zones, sizeof(int) * 4 * n);
  if (m) memcpy(g_pass.h, holes, sizeof(int) * 4 * m);
  return n;
}

/* The zone a press went to since it was last asked, -1 none. */
int uirelays_pass_pressed(void) {
  int p = g_passPressed;
  g_passPressed = -1;
  return p;
}

static int inBox(const int *r, int x, int y) {
  return x >= r[0] && y >= r[1] && x < r[0] + r[2] && y < r[1] + r[3];
}

static int passZone(const AInputEvent *ev) {
  if (!g_pass.n) return -1;
  int x = (int)evX(ev, 0), y = (int)evY(ev, 0);
  for (int i = 0; i < g_pass.m; i++) if (inBox(g_pass.h + i * 4, x, y)) return -1;
  for (int i = g_pass.n - 1; i >= 0; i--) if (inBox(g_pass.z + i * 4, x, y)) return i;
  return -1;
}

/* A mouse's or a pen's hover, the app's and the window's views' too when the activity shows the
 * app's pointer (uirelays_pointer): Android shows the pointer of the view under it, and finds it
 * as the moves go through them. (0.99.57) A finger's hover too: a screen reader's exploring, which the picture's
 * view tells it of (RetroAccess.hover). */
static int hoverHandled(int finger) {
  return finger || (g.pointerMethod && g_mouse) ? 0 : 1;
}

/* Game controllers (an InputDevice that is a gamepad or a joystick): their sticks, triggers and
 * buttons kept as they are now, for uirelays_pads -- the order of the web's standard gamepad:
 * A B X Y, bumpers, triggers, back start, the sticks pressed, up down left right, the guide. */
#define UR_PADS 4
static struct { int id; uint32_t btn; float axes[6]; float hatX, hatY; } g_pads[UR_PADS];

static int padSlot(int dev) {
  for (int i = 0; i < UR_PADS; i++) if (g_pads[i].id == dev) return i;
  for (int i = 0; i < UR_PADS; i++)
    if (!g_pads[i].id) { memset(&g_pads[i], 0, sizeof g_pads[i]); g_pads[i].id = dev; return i; }
  return -1;
}

static int padBit(int code) {
  switch (code) {
  case AKEYCODE_BUTTON_A: return 0;       case AKEYCODE_BUTTON_B: return 1;
  case AKEYCODE_BUTTON_X: return 2;       case AKEYCODE_BUTTON_Y: return 3;
  case AKEYCODE_BUTTON_L1: return 4;      case AKEYCODE_BUTTON_R1: return 5;
  case AKEYCODE_BUTTON_L2: return 6;      case AKEYCODE_BUTTON_R2: return 7;
  case AKEYCODE_BUTTON_SELECT: return 8;  case AKEYCODE_BUTTON_START: return 9;
  case AKEYCODE_BUTTON_THUMBL: return 10; case AKEYCODE_BUTTON_THUMBR: return 11;
  case AKEYCODE_DPAD_UP: return 12;       case AKEYCODE_DPAD_DOWN: return 13;
  case AKEYCODE_DPAD_LEFT: return 14;     case AKEYCODE_DPAD_RIGHT: return 15;
  case AKEYCODE_BUTTON_MODE: return 16;
  }
  return -1;
}

/* (a pad's event kept; 1 when it is a pad's motion -- nothing else of the app's) */
static int padEvent(AInputEvent *ev, int type) {
  int src = AInputEvent_getSource(ev);
  int isPad = (src & AINPUT_SOURCE_GAMEPAD) == AINPUT_SOURCE_GAMEPAD ||
              (src & AINPUT_SOURCE_JOYSTICK) == AINPUT_SOURCE_JOYSTICK;
  if (!isPad) return 0;
  int s = padSlot(AInputEvent_getDeviceId(ev));
  if (s < 0) return 0;
  if (type == AINPUT_EVENT_TYPE_KEY) {
    int bit = padBit(AKeyEvent_getKeyCode(ev));
    if (bit >= 0) {
      if (AKeyEvent_getAction(ev) == AKEY_EVENT_ACTION_UP) g_pads[s].btn &= ~(1u << bit);
      else g_pads[s].btn |= 1u << bit;
    }
    return 0;                 /* (its keys still the app's: a menu walked with the cross) */
  }
  if ((src & AINPUT_SOURCE_JOYSTICK) != AINPUT_SOURCE_JOYSTICK) return 0;
  static const int axis[6] = {AMOTION_EVENT_AXIS_X, AMOTION_EVENT_AXIS_Y, AMOTION_EVENT_AXIS_Z,
                              AMOTION_EVENT_AXIS_RZ, AMOTION_EVENT_AXIS_LTRIGGER,
                              AMOTION_EVENT_AXIS_RTRIGGER};
  for (int k = 0; k < 6; k++) g_pads[s].axes[k] = AMotionEvent_getAxisValue(ev, axis[k], 0);
  /* (some pads give their triggers as the brake and the gas) */
  if (g_pads[s].axes[4] == 0) g_pads[s].axes[4] = AMotionEvent_getAxisValue(ev, AMOTION_EVENT_AXIS_BRAKE, 0);
  if (g_pads[s].axes[5] == 0) g_pads[s].axes[5] = AMotionEvent_getAxisValue(ev, AMOTION_EVENT_AXIS_GAS, 0);
  g_pads[s].hatX = AMotionEvent_getAxisValue(ev, AMOTION_EVENT_AXIS_HAT_X, 0);
  g_pads[s].hatY = AMotionEvent_getAxisValue(ev, AMOTION_EVENT_AXIS_HAT_Y, 0);
  return 1;
}

/* The game controllers as they are now: each one's buttons (bit 31: there is one) and its six
 * axes -- the sticks -1..1, y down, the triggers 0..1 --; how many slots were filled. */
int uirelays_pads(uint32_t *buttons, float *axes, int most) {
  int n = 0;
  for (int i = 0; i < most; i++) {
    uint32_t b = 0;
    float a[6] = {0, 0, 0, 0, 0, 0};
    if (i < UR_PADS && g_pads[i].id) {
      b = g_pads[i].btn | 0x80000000u;
      if (g_pads[i].hatX < -0.5f) b |= 1u << 14;
      if (g_pads[i].hatX > 0.5f) b |= 1u << 15;
      if (g_pads[i].hatY < -0.5f) b |= 1u << 12;
      if (g_pads[i].hatY > 0.5f) b |= 1u << 13;
      if (g_pads[i].axes[4] > 0.12f) b |= 1u << 6;
      if (g_pads[i].axes[5] > 0.12f) b |= 1u << 7;
      memcpy(a, g_pads[i].axes, sizeof a);
      n = i + 1;
    }
    buttons[i] = b;
    memcpy(axes + i * 6, a, sizeof a);
  }
  return n;
}

static int translate(AInputEvent *ev) {
  int type = AInputEvent_getType(ev);
  if (padEvent(ev, type)) return 1;
  if (type == AINPUT_EVENT_TYPE_MOTION) {
    int action = AMotionEvent_getAction(ev);
    int a = action & AMOTION_EVENT_ACTION_MASK;
    /* (0.99.54: Samsung's pen with its button held says down, up, move and cancel by numbers of its own) */
    int buttonHeld = a >= 211 && a <= 214;
    if (buttonHeld) {
      static const int as[4] = {AMOTION_EVENT_ACTION_DOWN, AMOTION_EVENT_ACTION_UP, AMOTION_EVENT_ACTION_MOVE, AMOTION_EVENT_ACTION_CANCEL};
      a = as[a - 211];
    }
    /* a touch that comes down beside the picture -- a free window's title bar, its edges --:
     * not the app's, the whole of it; the window's own views take it (its buttons, a drag that
     * moves or sizes the window), as they do in other apps */
    if (a == AMOTION_EVENT_ACTION_DOWN) g.beside = besidePicture(ev);
    if (g.beside) {
      if (a == AMOTION_EVENT_ACTION_UP || a == AMOTION_EVENT_ACTION_CANCEL) g.beside = 0;
      return 0;
    }
    if ((a == AMOTION_EVENT_ACTION_HOVER_MOVE || a == AMOTION_EVENT_ACTION_HOVER_ENTER ||
         a == AMOTION_EVENT_ACTION_SCROLL) && besidePicture(ev)) return 0;
    /* (a system view's place under the picture: the same, straight on to it) */
    if (a == AMOTION_EVENT_ACTION_DOWN && !g.g2) {
      int z = passZone(ev);
      if (z >= 0) {
        g.beside = 1;
        g_passPressed = z;
        uirelays_wake();                           /* (the app told: the keys are the page's now) */
        return 0;
      }
    }
    if (a == AMOTION_EVENT_ACTION_HOVER_MOVE || a == AMOTION_EVENT_ACTION_HOVER_ENTER ||
        a == AMOTION_EVENT_ACTION_SCROLL) {
      int in = passZone(ev) >= 0;
      if (in && !g_passHover && a != AMOTION_EVENT_ACTION_SCROLL) pushMove(-100000, -100000);
      g_passHover = in;
      if (in) return 0;
    }
    int src = AInputEvent_getSource(ev);
    /* (0.99.54: of the pointer that is pressed -- the pen's, where a palm lay on the screen before it) */
    int at = g.pointerId >= 0 ? pointerIndex(ev) : 0;
    int tool = AMotionEvent_getToolType(ev, at > 0 ? at : 0);
    /* a pen that comes down beside a palm, or beside two of its fingers: the pen's from here on, what they
       were at let go far away. (With nothing pressed too: a pen lifted and put down again while the hand
       rests comes back before the hand in the list, its place the first) */
    int penAt = 0;
    if (a == AMOTION_EVENT_ACTION_POINTER_DOWN && (g.pointerId < 0 || !isPen(tool))) {
      int k = (action & AMOTION_EVENT_ACTION_POINTER_INDEX_MASK) >> AMOTION_EVENT_ACTION_POINTER_INDEX_SHIFT;
      if (isPen(AMotionEvent_getToolType(ev, k))) {
        g_mouse = 0;
        g_penButton = 0;
        if (g.g2) endGesture();
        g.g2wait = 0;
        if (g.pointerId >= 0) {
          pushMove(-100000, -100000);
          UrEvent *u = push(UR_UP);
          u->x = -100000; u->y = -100000;
          g.pointerId = -1;
        }
        penAt = k;
        tool = AMotionEvent_getToolType(ev, k);
        a = AMOTION_EVENT_ACTION_DOWN;
      }
    }
    /* a mouse, a touchpad or a pen: hovers, clicks, no drag-to-scroll */
    g_mouse = tool == AMOTION_EVENT_TOOL_TYPE_MOUSE || isPen(tool) ||
              (src & AINPUT_SOURCE_MOUSE) == AINPUT_SOURCE_MOUSE;
    /* (the buttons on a pen's side; before Android 6 they came as a mouse's second and third) */
    int held = isPen(tool) ? AMotionEvent_getButtonState(ev) : 0;
    g_penButton = buttonHeld || held & (0x20 | 0x02) ? 0x200 : held & (0x40 | 0x04) ? 0x400 : 0;
    /* the modifiers held with it: a Ctrl let go is let go for the wheel too */
    g_meta = AMotionEvent_getMetaState(ev);
    /* two fingers on the screen (not a mouse, not a pen): a gesture -- the
     * first one's press let go far away, so nothing is clicked */
    if (a == AMOTION_EVENT_ACTION_POINTER_DOWN && !g_mouse && !g.g2 &&
        AMotionEvent_getPointerCount(ev) == 2) {
      if (g.pointerId >= 0) {
        pushMove(-100000, -100000);
        UrEvent *u = push(UR_UP);
        u->x = -100000; u->y = -100000;
        g.pointerId = -1;
      }
      g.g2a = AMotionEvent_getPointerId(ev, 0);
      g.g2b = AMotionEvent_getPointerId(ev, 1);
      float cx, cy, d;
      if (twoFingers(ev, &cx, &cy, &d)) {
        g.g2 = 1;
        g.g2x = cx; g.g2y = cy; g.g2d = d > 1 ? d : 1;
        pushGesture(0, cx, cy, 1, 0, 0);
      }
      return 1;
    }
    if (g.g2) {
      if (a == AMOTION_EVENT_ACTION_MOVE) {
        float cx, cy, d;
        if (twoFingers(ev, &cx, &cy, &d)) {
          if (d < 1) d = 1;
          UrEvent *l = lastQueued();
          float scale = d / g.g2d, dx = cx - g.g2x, dy = cy - g.g2y;
          if (l && l->kind == UR_GESTURE && l->button == 1) {
            /* Moves not read yet become one: their changes multiplied and added. */
            l->x = (int)cx; l->y = (int)cy;
            l->pressure *= scale; l->tilt += dx; l->azimuth += dy;
            gestureFingers(l, cx, cy);
          } else pushGesture(1, cx, cy, scale, dx, dy);
          g.g2x = cx; g.g2y = cy; g.g2d = d;
        }
        return 1;
      }
      if (a == AMOTION_EVENT_ACTION_POINTER_UP || a == AMOTION_EVENT_ACTION_UP ||
          a == AMOTION_EVENT_ACTION_CANCEL) {
        endGesture();
        if (a != AMOTION_EVENT_ACTION_POINTER_UP) g.g2wait = 0;
        return 1;
      }
      if (a == AMOTION_EVENT_ACTION_POINTER_DOWN) return 1;   /* a third finger */
    }
    if (g.g2wait) {
      /* After a gesture the finger left is not a press, until all are up. */
      if (a == AMOTION_EVENT_ACTION_UP || a == AMOTION_EVENT_ACTION_CANCEL) g.g2wait = 0;
      if (a != AMOTION_EVENT_ACTION_DOWN) return 1;
      g.g2wait = 0;
    }
    switch (a) {
    case AMOTION_EVENT_ACTION_DOWN: {
      settleComposed();
      g.pointerId = AMotionEvent_getPointerId(ev, penAt);
      penOf(ev, penAt);
      int x = (int)evX(ev, penAt), y = (int)evY(ev, penAt);
      int64_t t = AMotionEvent_getEventTime(ev) / 1000000;   /* when it happened */
      g.reshow = 1;
      int slop = g.density * 24 / 160;
      g.downButton = 0;
      if ((src & AINPUT_SOURCE_MOUSE) == AINPUT_SOURCE_MOUSE &&
          (AMotionEvent_getButtonState(ev) & AMOTION_EVENT_BUTTON_SECONDARY))
        g.downButton = 1;
      if (g.downButton == g.lastDownButton && t - g.lastDownT < 400 &&
          abs(x - g.lastDownX) < slop && abs(y - g.lastDownY) < slop) g.clicks++;
      else g.clicks = 1;
      g.lastDownT = t; g.lastDownX = x; g.lastDownY = y;
      g.lastDownButton = g.downButton;
      pushMove(x, y);
      UrEvent *e = push(UR_DOWN);
      e->x = x; e->y = y; e->button = g.downButton; e->clicks = g.clicks;
      e->meta = pointerMeta();
      withPen(e);
      return 1;
    }
    case AMOTION_EVENT_ACTION_HOVER_EXIT:       /* the mouse left the window */
      pushMove(-100000, -100000);
      return hoverHandled(tool == AMOTION_EVENT_TOOL_TYPE_FINGER);
    case AMOTION_EVENT_ACTION_MOVE:
    case AMOTION_EVENT_ACTION_HOVER_ENTER:
    case AMOTION_EVENT_ACTION_HOVER_MOVE: {
      int i = a == AMOTION_EVENT_ACTION_MOVE ? pointerIndex(ev) : 0;
      if (i >= 0) {
        penOf(ev, i);
        if (a == AMOTION_EVENT_ACTION_MOVE && isPen(tool)) pushPenMoves(ev, i);
        else pushMove((int)evX(ev, i), (int)evY(ev, i));
      }
      return a == AMOTION_EVENT_ACTION_MOVE ? 1 : hoverHandled(tool == AMOTION_EVENT_TOOL_TYPE_FINGER);
    }
    case AMOTION_EVENT_ACTION_POINTER_UP: {
      int i = (action & AMOTION_EVENT_ACTION_POINTER_INDEX_MASK) >>
              AMOTION_EVENT_ACTION_POINTER_INDEX_SHIFT;
      if (AMotionEvent_getPointerId(ev, i) != g.pointerId) return 1;
    } /* our finger left: an up */
    /* fall through */
    case AMOTION_EVENT_ACTION_UP:
    case AMOTION_EVENT_ACTION_CANCEL: {
      if (g.pointerId < 0) return 1;
      /* cancelled (a system gesture took the touch, FLAG_CANCELED on 13+):
       * let go far away, so nothing under the finger is clicked */
      int cancelled = a == AMOTION_EVENT_ACTION_CANCEL ||
                      (AMotionEvent_getFlags(ev) & 0x20) != 0;
      int i = pointerIndex(ev);
      if (i < 0) i = 0;
      int x = cancelled ? -100000 : (int)evX(ev, i);
      int y = cancelled ? -100000 : (int)evY(ev, i);
      penOf(ev, i);
      if (!cancelled) pushMove(x, y);
      UrEvent *e = push(UR_UP);
      e->x = x; e->y = y; e->button = g.downButton;
      e->meta = pointerMeta();
      withPen(e);
      g.pointerId = -1;
      return 1;
    }
    case AMOTION_EVENT_ACTION_SCROLL: {
      /* A wheel's notch is 1; a touch pad sends fractions of one, which are
       * kept until they make one (as long as they go the same way). Up and
       * right are > 0, as ours. */
      float v = AMotionEvent_getAxisValue(ev, AMOTION_EVENT_AXIS_VSCROLL, 0);
      float h = AMotionEvent_getAxisValue(ev, AMOTION_EVENT_AXIS_HSCROLL, 0);
      if (v * g.wheelY < 0) g.wheelY = 0;
      if (h * g.wheelX < 0) g.wheelX = 0;
      g.wheelY += v;
      g.wheelX += h;
      int ny = (int)g.wheelY, nx = (int)g.wheelX;
      g.wheelY -= ny;
      g.wheelX -= nx;
      /* (0.99.48: a part of a notch is a touch pad's -- or a fine wheel's: its pixels told too, 64
       * points a notch as Android's own views go, and the page follows) */
      static int64_t fineAt = 0;
      if (v != (float)(int)v || h != (float)(int)h) fineAt = AMotionEvent_getEventTime(ev);
      int fine = fineAt && AMotionEvent_getEventTime(ev) - fineAt < 400000000LL;
      if (nx == 0 && ny == 0 && !(fine && (v != 0 || h != 0))) return 1;
      UrEvent *e = push(UR_WHEEL);
      e->x = nx; e->y = ny;
      if (fine) {
        float notch = 64.0f * (g.density > 0 ? g.density : 160) / 160.0f;
        e->tilt = h * notch; e->azimuth = v * notch;
      }
      e->meta = pointerMeta();
      return 1;
    }
    default:
      return 1;
    }
  }
  if (type == AINPUT_EVENT_TYPE_KEY) {
    int code = AKeyEvent_getKeyCode(ev);
    int action = AKeyEvent_getAction(ev);
    int meta = AKeyEvent_getMetaState(ev);
    /* the keyboard a view's under the picture (keysAway): the window's views take the keys --
     * the one with the focus -- but Back and Esc, which give it back */
    if (g_keysAway && code != AKEYCODE_BACK && code != AKEYCODE_ESCAPE) return 0;
    if (code == AKEYCODE_BACK && action != AKEY_EVENT_ACTION_MULTIPLE &&
        !backOfInput(action == AKEY_EVENT_ACTION_DOWN, AKeyEvent_getDownTime(ev), AKeyEvent_getRepeatCount(ev))) return 1;
    switch (code) {        /* keys for the system and for other apps */
    case AKEYCODE_VOLUME_UP: case AKEYCODE_VOLUME_DOWN: case AKEYCODE_VOLUME_MUTE:
    case AKEYCODE_HOME: case AKEYCODE_POWER: case AKEYCODE_CAMERA:
    case AKEYCODE_APP_SWITCH: case AKEYCODE_HEADSETHOOK: case AKEYCODE_MUTE:
    case AKEYCODE_MEDIA_PLAY_PAUSE: case AKEYCODE_MEDIA_STOP: case AKEYCODE_MEDIA_NEXT:
    case AKEYCODE_MEDIA_PREVIOUS: case AKEYCODE_MEDIA_REWIND:
    case AKEYCODE_MEDIA_FAST_FORWARD: case AKEYCODE_MEDIA_PLAY: case AKEYCODE_MEDIA_PAUSE:
    case AKEYCODE_MEDIA_RECORD: case AKEYCODE_MEDIA_EJECT: case AKEYCODE_SEARCH:
    case AKEYCODE_NOTIFICATION: case AKEYCODE_BRIGHTNESS_DOWN: case AKEYCODE_BRIGHTNESS_UP:
    case AKEYCODE_SLEEP: case AKEYCODE_WAKEUP: case AKEYCODE_ASSIST: case AKEYCODE_VOICE_ASSIST:
    case AKEYCODE_CALL: case AKEYCODE_ENDCALL:
      return 0;
    }
    if (action == AKEY_EVENT_ACTION_MULTIPLE) {
      /* text without key codes: UiRelaysActivity reads its characters */
      return 0;
    }
    if (!(meta & 0x200000)) {          /* AMETA_NUM_LOCK_ON */
      /* Num Lock off: the keypad's keys are the arrows, Home, End... they
       * are marked with (as on the other systems) */
      switch (code) {
      case AKEYCODE_NUMPAD_7: code = AKEYCODE_MOVE_HOME; break;
      case AKEYCODE_NUMPAD_8: code = AKEYCODE_DPAD_UP; break;
      case AKEYCODE_NUMPAD_9: code = AKEYCODE_PAGE_UP; break;
      case AKEYCODE_NUMPAD_4: code = AKEYCODE_DPAD_LEFT; break;
      case AKEYCODE_NUMPAD_6: code = AKEYCODE_DPAD_RIGHT; break;
      case AKEYCODE_NUMPAD_1: code = AKEYCODE_MOVE_END; break;
      case AKEYCODE_NUMPAD_2: code = AKEYCODE_DPAD_DOWN; break;
      case AKEYCODE_NUMPAD_3: code = AKEYCODE_PAGE_DOWN; break;
      case AKEYCODE_NUMPAD_0: code = AKEYCODE_INSERT; break;
      case AKEYCODE_NUMPAD_DOT: code = AKEYCODE_FORWARD_DEL; break;
      }
    }
    if (action == AKEY_EVENT_ACTION_DOWN) {
      UrEvent *e = push(UR_KEYDOWN);
      e->key = code; e->meta = meta;
      /* Ctrl, Meta and the left Alt make shortcuts; AltGr (right Alt) types */
      int shortcut = (meta & (AMETA_CTRL_ON | AMETA_META_ON)) ||
                     ((meta & AMETA_ALT_LEFT_ON) && !(meta & AMETA_ALT_RIGHT_ON));
      if (!shortcut) {
        int c = unicodeChar(ev);
        if (c >= 32 && c != 127 && !(c & 0x80000000)) {
          e->meta &= ~(AMETA_ALT_ON | AMETA_ALT_RIGHT_ON | AMETA_ALT_LEFT_ON);
          UrEvent *t = push(UR_TEXT);
          utf8Of((uint32_t)c, t->text);
        }
      }
    } else if (action == AKEY_EVENT_ACTION_UP) {
      UrEvent *e = push(UR_KEYUP);
      e->key = code; e->meta = meta;
    }
    return 1;
  }
  return 0;
}

static void processInput(void) {
  AInputEvent *ev = NULL;
  while (g.queue && AInputQueue_getEvent(g.queue, &ev) >= 0) {
    if (AInputQueue_preDispatchEvent(g.queue, ev)) continue;  /* the IME has it */
    /* (0.99.25: its time -- the system's CLOCK_MONOTONIC, ns -- on what it makes) */
    int type = AInputEvent_getType(ev);
    int64_t evNs = type == AINPUT_EVENT_TYPE_MOTION ? AMotionEvent_getEventTime(ev)
                   : type == AINPUT_EVENT_TYPE_KEY ? AKeyEvent_getEventTime(ev) : 0;
    g_evTime = evNs / 1000000;
    g_evUs = evNs / 1000;
    int handled = translate(ev);
    g_evTime = 0;
    g_evUs = 0;
    AInputQueue_finishEvent(g.queue, ev, handled);
  }
}

/* ---- the display's own beat (0.97) -----------------------------------------------------------
 * While something moves (a frame asked for within two beats), the next frame waits for the
 * display's vsync -- Choreographer, Android 7 on --, not a timer: frames at the screen's own
 * 60, 90 or 120 Hz, in step with it. The window is told the rate it wants while things move and
 * at rest (ANativeWindow_setFrameRate, Android 11 on), and the device's heat is asked now and
 * then (AThermal, Android 11 on): how hot the device is, for an app to do less (`uirelays_heat`). Each looked up
 * as the app runs: nothing missing on older Androids. */
typedef void (*UrFrameCb64)(int64_t frameTimeNanos, void *data);
typedef void (*UrFrameCb)(long frameTimeNanos, void *data);
typedef void (*UrVsyncCb)(const void *frameData, void *data);
static struct {
  int tried;
  void *(*getInstance)(void);
  void (*post64)(void *ch, UrFrameCb64 cb, void *data);
  void (*post)(void *ch, UrFrameCb cb, void *data);
  /* (0.99.29, Android 13 on: the vsync with its frame timelines -- each frame's deadline and when
     it will be on the glass, as the system plans them) */
  void (*postVsync)(void *ch, UrVsyncCb cb, void *data);
  int64_t (*cbTime)(const void *d);
  size_t (*cbPreferred)(const void *d);
  int64_t (*cbPresent)(const void *d, size_t i);
  int64_t (*cbDeadline)(const void *d, size_t i);
  int32_t (*setFrameRate)(ANativeWindow *w, float rate, int8_t compat);
  void *(*thermalAcquire)(void);
  int (*thermalStatus)(void *mgr);
  void *thermal;
  int pending, fired;
  float rateAsked;
  int64_t heatAt;
  int heat;
} vs;

static void vsTry(void) {
  if (vs.tried) return;
  vs.tried = 1;
  void *lib = dlopen("libandroid.so", RTLD_NOW);
  if (!lib) return;
  *(void **)&vs.getInstance = dlsym(lib, "AChoreographer_getInstance");
  *(void **)&vs.post64 = dlsym(lib, "AChoreographer_postFrameCallback64");
  *(void **)&vs.post = dlsym(lib, "AChoreographer_postFrameCallback");
  const char *tl = getenv("RETRO_FRAME_TIMELINES");
  if (!tl || strcmp(tl, "0") != 0) {
    *(void **)&vs.postVsync = dlsym(lib, "AChoreographer_postVsyncCallback");
    *(void **)&vs.cbTime = dlsym(lib, "AChoreographerFrameCallbackData_getFrameTimeNanos");
    *(void **)&vs.cbPreferred = dlsym(lib, "AChoreographerFrameCallbackData_getPreferredFrameTimelineIndex");
    *(void **)&vs.cbPresent = dlsym(lib, "AChoreographerFrameCallbackData_getFrameTimelineExpectedPresentationTimeNanos");
    *(void **)&vs.cbDeadline = dlsym(lib, "AChoreographerFrameCallbackData_getFrameTimelineDeadlineNanos");
    if (!vs.cbTime || !vs.cbPreferred || !vs.cbPresent || !vs.cbDeadline) vs.postVsync = NULL;
  }
  *(void **)&vs.setFrameRate = dlsym(lib, "ANativeWindow_setFrameRate");
  *(void **)&vs.thermalAcquire = dlsym(lib, "AThermal_acquireManager");
  *(void **)&vs.thermalStatus = dlsym(lib, "AThermal_getCurrentThermalStatus");
}
/* (0.99.25) The screen's own beat, from the vsyncs' times Choreographer gives: the shortest of
   the last 32 gaps between two (a frame that took two beats leaves a gap of two) -- the rate the
   window's frames are shown at, an app's override of Android 12 too; Java's getRefreshRate()
   said 60 and 72 on a 120 Hz Huawei where the frames came at 120. */
static int64_t vsLast, vsLastAt, vsGaps[32];
static int vsGapN;
static void noteVsync(int64_t t) {
  if (vsLast > 0 && t > vsLast) {
    int64_t d = t - vsLast;
    if (d > 3000000 && d < 50000000) vsGaps[vsGapN++ % 32] = d;
  }
  vsLast = t;
  vsLastAt = nowMs();
}
static void onVsync64(int64_t t, void *d) { (void)d; noteVsync(t); vs.pending = 0; vs.fired = 1; }
/* (0.99.29) The preferred frame timeline of the last vsync: the frame begun now must be queued by
   `vsDeadline` to be on the glass at `vsPresent` (CLOCK_MONOTONIC ns; 0: not told). */
static int64_t vsDeadline, vsPresent;
static int vsTimelines;
static void onVsyncData(const void *fd, void *d) {
  (void)d;
  noteVsync(vs.cbTime(fd));
  size_t i = vs.cbPreferred(fd);
  vsDeadline = vs.cbDeadline(fd, i);
  vsPresent = vs.cbPresent(fd, i);
  vsTimelines++;
  vs.pending = 0;
  vs.fired = 1;
}
static void onVsync(long t, void *d) { (void)d; noteVsync((int64_t)t); vs.pending = 0; vs.fired = 1; }

/* The rate `n` gaps between vsyncs, ns, are of, in Hz. (0.99.51, Ramsa TV's 7: "134 Hz", "121 Hz" as a
   screen went from one rate to another: a single gap cut short was the shortest. The shortest that three
   others are like, their middle; and a rate within two in a hundred of one screens have is that one.) */
int uirelays_rate_of(const int64_t *vsGaps, int n) {
  if (n < 1) return 0;
  int64_t m = 0;
  for (int i = 0; i < n; i++) {
    int64_t g = vsGaps[i], sum = 0;
    int like = 0;
    for (int k = 0; k < n; k++)
      if (vsGaps[k] >= g && vsGaps[k] - g <= g / 40) { like++; sum += vsGaps[k]; }
    if (like >= 4 && (m == 0 || sum / like < m)) m = sum / like;
  }
  if (m == 0) {
    m = vsGaps[0];
    for (int i = 1; i < n; i++) if (vsGaps[i] < m) m = vsGaps[i];
  }
  double hz = 1e9 / (double)m;
  static const short rates[] = {24, 30, 40, 48, 50, 60, 72, 80, 90, 96, 100, 120, 144, 165, 185, 240};
  for (int i = 0; i < (int)(sizeof rates / sizeof rates[0]); i++)
    if (hz > rates[i] * 0.98 && hz < rates[i] * 1.02) return rates[i];
  return (int)(hz + 0.5);
}

/* (0.99.25) The screen's rate as its vsyncs come lately, in Hz; 0 before 8 gaps were seen or 10 s
   after the last (nothing moved since: not known now). */
int uirelays_vsync_hz(void) {
  int n = vsGapN < 32 ? vsGapN : 32;
  if (n < 8 || nowMs() - vsLastAt > 10000) return 0;
  return uirelays_rate_of(vsGaps, n);
}

/* A frame wanted at the next vsync: 1 when it will come so. */
static int askVsync(void) {
  vsTry();
  if (vs.pending) return 1;
  void *ch = vs.getInstance ? vs.getInstance() : NULL;
  if (!ch) return 0;
  if (vs.postVsync) vs.postVsync(ch, onVsyncData, NULL);
  else if (vs.post64) vs.post64(ch, onVsync64, NULL);
  else if (vs.post) vs.post(ch, onVsync, NULL);
  else return 0;
  vs.pending = 1;
  return 1;
}

/* (0.99.28) The screen's highest refresh rate, as the activity says it (its display's modes): 0 not
   known -- 120 asked then, as before. */
static float maxHz;
void uirelays_max_hz(int hz) { maxHz = (float)hz; }

/* The rate the window would have: high while things move -- the screen's highest (0.99.28: 120
   before, a 144 Hz tablet's gestures held at 120) --, the system's at rest. */
static void askRate(int moving) {
  vsTry();
  float want = moving ? (maxHz > 0 ? maxHz : 120.0f) : 0.0f;
  if (!vs.setFrameRate || !g.window || want == vs.rateAsked) return;
  vs.rateAsked = want;
  vs.setFrameRate(g.window, want, 0);       /* ANATIVEWINDOW_FRAME_RATE_COMPATIBILITY_DEFAULT */
}

/* How hot the device is (AThermal: 0 none .. 6 shutdown; -1 not known), asked every 5 s. */
int uirelays_heat(void) {
  vsTry();
  if (!vs.thermalAcquire || !vs.thermalStatus) return -1;
  int64_t t = nowMs();
  if (vs.heatAt && t - vs.heatAt < 5000) return vs.heat;
  vs.heatAt = t;
  if (!vs.thermal) vs.thermal = vs.thermalAcquire();
  vs.heat = vs.thermal ? vs.thermalStatus(vs.thermal) : -1;
  return vs.heat;
}

/* (0.99.26) Frames paced to the display's beat while something moves: a move that comes between
   two beats waits for the next with the others -- not a frame of its own, a second one in the same
   refresh, queued behind the first at the screen --; a press, a release, a key at once. At the beat,
   a finger on the screen whose moves of this refresh are not here yet (Android hands them over a
   thread later) is given a moment for them: the frame shows where the finger is now. Off:
   uirelays_pacing(0). */
static int paceOn = 1;
void uirelays_pacing(int on) { paceOn = on; }

static int64_t nowNs(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return (int64_t)t.tv_sec * 1000000000 + t.tv_nsec;
}

static int queuedKind(int move) {
  /* 1: a move is queued (move), or something else is (!move) */
  for (int i = 0; i < g.qLen; i++) {
    int k = g.q[(g.qHead + i) % QN].kind;
    if (move ? k == UR_MOVE : k != UR_MOVE) return 1;
  }
  return 0;
}

/* ---- (0.99.28) the system told how long frames take: Android's performance hints -------------
 * A session of the app's thread (APerformanceHint, Android 13 on) told the time a frame may take --
 * the screen's refresh -- and the time each frame that moves took: the system raises the processor's
 * clock before a frame is late, not after (a gesture's first frames, on a phone that has slowed
 * down at rest). The app's thread at the display's priority, where Android lets an app set it. */
static struct {
  int tried, on, nice;
  void *(*getManager)(void);
  void *(*create)(void *mgr, const int32_t *tids, size_t n, int64_t targetNs);
  int (*update)(void *s, int64_t targetNs);
  int (*report)(void *s, int64_t ns);
  void *session;
  int64_t target;
  int reported;
} ph = { 0, 0, 99 };

/* The performance hints on for this thread (the app's), its priority the display's: the priority
   got (a nice value; 99 not changed). */
int uirelays_perf_start(int on) {
  ph.on = on;
  if (!on || ph.nice != 99) return ph.nice;
  pid_t tid = gettid();
  /* (Android's THREAD_PRIORITY_URGENT_DISPLAY, else _DISPLAY: what its own render thread has) */
  if (setpriority(PRIO_PROCESS, tid, -8) == 0) ph.nice = -8;
  else if (setpriority(PRIO_PROCESS, tid, -4) == 0) ph.nice = -4;
  return ph.nice;
}

/* A frame that moved took `workNs` of the app's thread; it may take `targetNs` (the refresh). 1 when
   the system was told. */
int uirelays_perf_report(int64_t workNs, int64_t targetNs) {
  if (!ph.on || targetNs <= 0) return 0;
  if (!ph.tried) {
    ph.tried = 1;
    void *lib = dlopen("libandroid.so", RTLD_NOW);
    if (lib) {
      *(void **)&ph.getManager = dlsym(lib, "APerformanceHint_getManager");
      *(void **)&ph.create = dlsym(lib, "APerformanceHint_createSession");
      *(void **)&ph.update = dlsym(lib, "APerformanceHint_updateTargetWorkDuration");
      *(void **)&ph.report = dlsym(lib, "APerformanceHint_reportActualWorkDuration");
    }
    if (!ph.getManager || !ph.create || !ph.update || !ph.report) ph.getManager = NULL;
  }
  if (!ph.getManager) return 0;
  if (!ph.session) {
    void *mgr = ph.getManager();
    int32_t tid = (int32_t)gettid();
    ph.session = mgr ? ph.create(mgr, &tid, 1, targetNs) : NULL;
    if (!ph.session) { ph.getManager = NULL; return 0; }
    ph.target = targetNs;
  }
  if (targetNs != ph.target && ph.update(ph.session, targetNs) == 0) ph.target = targetNs;
  if (workNs <= 0 || ph.report(ph.session, workNs) != 0) return 0;
  ph.reported++;
  return 1;
}

/* How many frames the system was told of (0: no hints here). */
int uirelays_perf_reported(void) { return ph.reported; }

/* (0.99.26) The last vsync's time, CLOCK_MONOTONIC ns (0: none seen). */
int64_t uirelays_vsync_last_ns(void) { return vsLast; }

/* (0.99.29, Android 13 on) When the frame begun at the last vsync is planned to be on the glass, and
   by when it must be queued for that (CLOCK_MONOTONIC ns): the system's frame timeline; 0 where
   it does not tell (older Androids, RETRO_FRAME_TIMELINES=0). How many vsyncs told them. */
int64_t uirelays_present_expected(void) { return vsPresent; }
int64_t uirelays_frame_deadline(void) { return vsDeadline; }
int uirelays_frame_timelines(void) { return vsTimelines; }

/* (0.99.28) A frame begun late: while a finger is on the screen, its moves are held until just
   before the next refresh -- `lateLead` ns before it, what the app's frames take lately and a
   margin (the app says, each frame) -- so the frame shows where the finger is then, not where it
   was at the refresh before. A press, a release, a key at once. 0 lead: off. */
static int lateOn;
static int64_t lateLead, lateTarget;
void uirelays_late_start(int on, int64_t leadNs) { lateOn = on; lateLead = leadNs; }
/* The refresh the frame now begun was held for (CLOCK_MONOTONIC ns), 0 when it was not. */
int64_t uirelays_late_target(void) { return lateTarget; }

/* The next event, waiting up to `timeoutMs` (-1: for ever). */
int uirelays_wait(UrEvent *out, int timeoutMs) {
  int64_t deadline = timeoutMs < 0 ? -1 : nowMs() + timeoutMs;
  /* (something moves: the frame comes with the display's next beat, the deadline as a fallback) */
  int moving = timeoutMs > 0 && timeoutMs <= 34;
  int fingerOn = g.pointerId >= 0 && !g_mouse;
  int late = lateOn && lateLead > 0 && fingerOn && timeoutMs != 0;   /* (0.99.28) */
  askRate(moving || fingerOn);
  int paced = 0;
  if ((moving || late) && askVsync()) {
    if (moving) deadline = nowMs() + 50;
    paced = paceOn || late;
  }
  vs.fired = 0;
  if (timeoutMs != 0) lateTarget = 0;          /* (the drain after a frame's first event keeps it) */
  int64_t startAt = 0;        /* (paced: when the frame starts, its beat come; 1 at once) */
  int held = 0;               /* (0.99.28: startAt is the late start's -- moves wait for it) */
  for (;;) {
    if (paced) {
      if (queuedKind(0)) { lateTarget = 0; return pop(out); }   /* a press, a release, a key: at once */
      int touching = g.pointerId >= 0 && !g_mouse;
      if (vs.fired && !startAt) {
        vs.fired = 0;
        /* (a moment -- a quarter of a refresh, 2 ms at most -- for the finger's moves) */
        int n = vsGapN < 32 ? vsGapN : 32;
        int64_t beat = 16666667;
        for (int i = 0; i < n; i++) if (vsGaps[i] < beat) beat = vsGaps[i];
        int64_t grace = beat / 4 < 2000000 ? beat / 4 : 2000000;
        /* (0.99.29: by the system's own deadline for the frame where it tells -- Android 13 on --,
           else the next refresh) */
        int64_t due = vsDeadline > vsLast && vsDeadline - vsLast < beat * 3 ? vsDeadline : vsLast + beat;
        if (late && touching && lateLead < (due - vsLast) * 3 / 4) {
          /* (0.99.28: the frame begun its lead before it is due) */
          startAt = due - lateLead;
          lateTarget = due;
          held = 1;
        } else startAt = touching && !queuedKind(1) ? vsLast + grace : 1;
      }
      if (held && startAt > 1 && nowNs() >= startAt) {
        if (queuedKind(1)) return pop(out);
        /* (nothing moved this refresh: the next one waited for, no empty frame) */
        startAt = 0;
        held = 0;
        lateTarget = 0;
        if (!askVsync()) return pop(out);
      } else if (!held && (startAt == 1 || (startAt > 1 && (nowNs() >= startAt || queuedKind(1))))) {
        return pop(out);
      }
    } else {
      if (pop(out)) return 1;
      if (vs.fired) { vs.fired = 0; return pop(out); }
    }
    int t = -1;
    if (deadline >= 0) {
      int64_t left = deadline - nowMs();
      t = left < 0 ? 0 : (int)left;
    }
    if (startAt > 1) {
      int64_t left = (startAt - nowNs() + 999999) / 1000000;
      if (left < 0) left = 0;
      if (t < 0 || left < t) t = (int)left;
    }
    int ident = ALooper_pollOnce(t, NULL, NULL, NULL);
    if (ident == LOOPER_ID_CMD) {
      int8_t cmd;
      if (read(g.msgread, &cmd, 1) == 1) processCmd(cmd);
    } else if (ident == LOOPER_ID_INPUT) {
      processInput();
    } else if (ident == ALOOPER_POLL_TIMEOUT && held) {
      /* (0.99.28: the late start's time come -- looked at above) */
    } else if (ident == ALOOPER_POLL_TIMEOUT || ident == ALOOPER_POLL_ERROR ||
               ident == ALOOPER_POLL_WAKE) {
      /* (ALOOPER_POLL_WAKE: uirelays_wake, interruptWaitEvent) */
      return pop(out);
    }
    if (deadline >= 0 && nowMs() >= deadline) return pop(out);
  }
}

static void bgPark(void);

/* How many times the loop was woken so far (an app that waits in short pieces tells a wake from a
 * piece's end by it). */
static volatile int wakes;
int uirelays_wakes(void) { return __atomic_load_n(&wakes, __ATOMIC_ACQUIRE); }

/* interruptWaitEvent, from any thread: the looper uirelays_wait sleeps in woken
 * (ALooper_wake may be called from any thread). */
void uirelays_wake(void) {
  __atomic_add_fetch(&wakes, 1, __ATOMIC_RELEASE);
  if (g.looper) ALooper_wake(g.looper);
}

/* Wait until the activity has a window (the app's createWindow). */
void uirelays_wait_window(void) {
  /* started for a background check, with no activity: the host waits for
   * one (the user opening the app), then goes on as its app thread */
  if (bgIsHost && bg.state != BG_APP) bgPark();
  /* commands and input are handled; their events stay queued, in order */
  while (!g.window && !g.destroyRequested) {
    int ident = ALooper_pollOnce(1000, NULL, NULL, NULL);
    if (ident == LOOPER_ID_CMD) {
      int8_t cmd;
      if (read(g.msgread, &cmd, 1) == 1) processCmd(cmd);
    } else if (ident == LOOPER_ID_INPUT) {
      processInput();
    }
  }
}

/* ---- the app thread ----------------------------------------------------------- */

/* This thread becomes the app's: the activity's commands come to its looper. */
static void appStart(JNIEnv *env) {
  g.env = env;
  g.appThread = pthread_self();
  g.looper = ALooper_prepare(ALOOPER_PREPARE_ALLOW_NON_CALLBACKS);
  ALooper_addFd(g.looper, g.msgread, LOOPER_ID_CMD, ALOOPER_EVENT_INPUT, NULL, NULL);
  readDensity();
  pthread_mutex_lock(&g.mu);
  g.running = 1;
  pthread_cond_broadcast(&g.cond);
  pthread_mutex_unlock(&g.mu);
}

/* The app ended (its window closed): the activity finishes. (Its activity
 * is taken under the lock: once `finished` is set, a new activity may clear
 * `g` for a new start.) */
static void appEnd(void) {
  pthread_mutex_lock(&g.mu);
  if (g.queue) AInputQueue_detachLooper(g.queue);
  g.queue = NULL;
  g.window = NULL;
  ANativeActivity *act = g.destroyRequested || g.relaunching ? NULL : g.activity;
  g.finished = 1;
  pthread_cond_broadcast(&g.cond);
  pthread_mutex_unlock(&g.mu);
  if (act && !uirelays_service) ANativeActivity_finish(act);
}

/* (the Nim side, android_driver.nim) NimMain has returned on this thread:
 * the cycles it left are collected, so a start run again on another thread
 * finds none of this thread's roots in its objects. */
void uirelays_main_ended(void);

static void *appThread(void *arg) {
  (void)arg;
  JavaVM *vm = g.activity->vm;
  JNIEnv *env = NULL;
  (*vm)->AttachCurrentThread(vm, &env, NULL);
  appStart(env);
  NimMain();          /* the app: runs until its window closes */
  uirelays_main_ended();
  appEnd();
  (*vm)->DetachCurrentThread(vm);
  return NULL;
}

/* ---- stdout and stderr to logcat ------------------------------------------------ */

static int logPipe[2];

static void *logThread(void *arg) {
  (void)arg;
  char buf[2048];
  size_t have = 0;
  ssize_t n;
  while ((n = read(logPipe[0], buf + have, sizeof buf - 1 - have)) > 0) {
    have += (size_t)n;
    size_t start = 0;
    for (size_t i = 0; i < have; i++) {      /* one log line per text line */
      if (buf[i] == '\n') {
        buf[i] = 0;
        if (i > start) __android_log_write(ANDROID_LOG_INFO, TAG, buf + start);
        start = i + 1;
      }
    }
    if (start == 0 && have == sizeof buf - 1) {   /* a very long line */
      buf[have] = 0;
      __android_log_write(ANDROID_LOG_INFO, TAG, buf);
      start = have;
    }
    memmove(buf, buf + start, have - start);
    have -= start;
  }
  return NULL;
}

static void logToLogcat(void) {
  static int started = 0;
  if (started || pipe(logPipe) != 0) return;
  started = 1;
  setvbuf(stdout, NULL, _IOLBF, 0);
  setvbuf(stderr, NULL, _IONBF, 0);
  dup2(logPipe[1], 1);
  dup2(logPipe[1], 2);
  pthread_t t;
  pthread_create(&t, NULL, logThread, NULL);
  pthread_detach(t);
}

/* ---- the background check: the host and the job's call ---------------------------- */

/* (the host) The app's start is as far as it goes without a window: tell the
 * job, and wait for an activity -- then this thread is the app's and the
 * start goes on. */
static void bgPark(void) {
  pthread_mutex_lock(&bg.mu);
  bg.state = BG_PARKED;
  pthread_cond_broadcast(&bg.cond);
  while (!bg.appWanted) pthread_cond_wait(&bg.cond, &bg.mu);
  bg.state = BG_APP;
  pthread_mutex_unlock(&bg.mu);
  appStart(bg.hostEnv);
}

/* The app registered its background check: a host started for a check waits
 * there (for an activity); the app's own start goes on. */
void uirelays_bg_registered(void) {
  if (bgIsHost && bg.state != BG_APP) bgPark();
}

/* This thread runs the app's start with no window, for a background check. */
int uirelays_bg_headless(void) {
  return bgIsHost && bg.state != BG_APP;
}

static void *bgHost(void *arg) {
  (void)arg;
  JNIEnv *env = NULL;
  if ((*bg.vm)->AttachCurrentThread(bg.vm, &env, NULL) != JNI_OK) env = NULL;
  bgIsHost = 1;
  bg.hostEnv = env;
  NimMain();          /* the app's start: it waits in bgPark */
  uirelays_main_ended();
  pthread_mutex_lock(&bg.mu);
  int wasApp = bg.state == BG_APP;
  bg.state = BG_ENDED;
  pthread_cond_broadcast(&bg.cond);
  pthread_mutex_unlock(&bg.mu);
  if (wasApp) appEnd();
  (*bg.vm)->DetachCurrentThread(bg.vm);
  return NULL;
}

/* The app's start has run in this process -- by the activity's thread, or
 * by the host started here, which is waited for until it registered the
 * check or asked for its window. bg.mu held. */
static void bgStartApp(void) {
  if (bg.nim == 0) {
    bg.nim = 2;
    bg.state = BG_STARTING;
    pthread_attr_t attr;
    pthread_attr_init(&attr);
    pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED);
    pthread_attr_setstacksize(&attr, 8 << 20);   /* as the app's thread */
    pthread_t t;
    if (pthread_create(&t, &attr, bgHost, NULL) != 0) {
      LOGE("background check: no thread for the app");
      bg.state = BG_ENDED;
    }
    pthread_attr_destroy(&attr);
  }
  if (bg.nim == 2)
    while (bg.state == BG_STARTING) pthread_cond_wait(&bg.cond, &bg.mu);
}

/* The job's native method calls this, on the job's thread, with its class
 * (whose static `byte[] uirelaysCall(String, String)` stands in for the
 * activity's) and the app's files folder: the app's check, run here (the
 * app started first when this process has not); 1 when it ran. */
__attribute__((visibility("default")))
jint uirelays_bg_native_check(JNIEnv *env, jclass cls, jstring dataDir) {
  pthread_mutex_lock(&bg.mu);
  logToLogcat();
  if (!bg.vm) (*env)->GetJavaVM(env, &bg.vm);
  if (!bg.cls && cls) {
    bg.call = (*env)->GetStaticMethodID(env, cls, "uirelaysCall",
                                        "(Ljava/lang/String;Ljava/lang/String;)[B");
    if (bg.call) bg.cls = (jclass)(*env)->NewGlobalRef(env, cls);
    else jniFailed(env);
  }
  if (dataDir && !bg.dataDir[0]) {
    int n = 0;
    char *s = utf8String(env, dataDir, &n);
    if (n > 0 && (size_t)n < sizeof bg.dataDir) memcpy(bg.dataDir, s, (size_t)n + 1);
    free(s);
  }
  bgStartApp();
  pthread_mutex_unlock(&bg.mu);
  if (!uirelays_background_check) {
    LOGE("background check: the app registers none");
    return 0;
  }
  return uirelays_background_check();
}

/* (0.99.34) The job's, a receiver's, a tile's, a service's call for the app's other work with no
 * window -- run at the boot (`onBoot`), a Quick Settings tile pressed (`onTile`), a running
 * service started again by the system (`retroui/service`) --: as the check, the app's start run
 * first when this process has not; then the Nim side's `uirelays_headless_call`. */
extern int uirelays_headless_call(const char *what, const char *arg) __attribute__((weak));

__attribute__((visibility("default")))
jint uirelays_bg_native_call(JNIEnv *env, jclass cls, jstring dataDir, jstring what, jstring arg) {
  pthread_mutex_lock(&bg.mu);
  logToLogcat();
  if (!bg.vm) (*env)->GetJavaVM(env, &bg.vm);
  if (!bg.cls && cls) {
    bg.call = (*env)->GetStaticMethodID(env, cls, "uirelaysCall",
                                        "(Ljava/lang/String;Ljava/lang/String;)[B");
    if (bg.call) bg.cls = (jclass)(*env)->NewGlobalRef(env, cls);
    else jniFailed(env);
  }
  if (dataDir && !bg.dataDir[0]) {
    int n = 0;
    char *s = utf8String(env, dataDir, &n);
    if (n > 0 && (size_t)n < sizeof bg.dataDir) memcpy(bg.dataDir, s, (size_t)n + 1);
    free(s);
  }
  bgStartApp();
  pthread_mutex_unlock(&bg.mu);
  if (!uirelays_headless_call) {
    LOGE("a call with no window: the app has no retroui/bgcheck");
    return 0;
  }
  int nw = 0, na = 0;
  char *w = what ? utf8String(env, what, &nw) : NULL;
  char *a = arg ? utf8String(env, arg, &na) : NULL;
  jint r = uirelays_headless_call(w ? w : "", a ? a : "");
  free(w);
  free(a);
  return r;
}

/* (0.99.34) A service of the app's runs (retroui/service): its activity going -- swiped away, Back --
 * does not end the process; the app goes on with no window, as while its activity is made again,
 * till the user opens it. */
static volatile int gServiceOn;
__attribute__((visibility("default")))
void uirelays_service_on(int on) { __atomic_store_n(&gServiceOn, on, __ATOMIC_RELEASE); }

/* ---- activity callbacks (UI thread) --------------------------------------------- */

static void writeCmd(int8_t cmd) {
  if (write(g.msgwrite, &cmd, 1) != 1) LOGE("command pipe: %d", cmd);
}

static void onInputQueueCreated(ANativeActivity *a, AInputQueue *q) {
  if (a != g.activity) return;     /* (an activity replaced by a newer one: its end is not the app's) */
  pthread_mutex_lock(&g.mu);
  g.pendingQueue = q;
  writeCmd(CMD_INPUT);
  while (g.queue != g.pendingQueue && !g.finished) pthread_cond_wait(&g.cond, &g.mu);
  pthread_mutex_unlock(&g.mu);
}

static void onInputQueueDestroyed(ANativeActivity *a, AInputQueue *q) {
  (void)q;
  onInputQueueCreated(a, NULL);
}

static void onNativeWindowCreated(ANativeActivity *a, ANativeWindow *w) {
  if (a != g.activity) return;
  pthread_mutex_lock(&g.mu);
  g.pendingWindow = w;
  writeCmd(CMD_WINDOW);
  while (g.window != g.pendingWindow && !g.finished) pthread_cond_wait(&g.cond, &g.mu);
  pthread_mutex_unlock(&g.mu);
}

static void onNativeWindowDestroyed(ANativeActivity *a, ANativeWindow *w) {
  (void)w;
  onNativeWindowCreated(a, NULL);
}

static void onNativeWindowResized(ANativeActivity *a, ANativeWindow *w) {
  (void)w;
  if (a != g.activity) return;
  writeCmd(CMD_RESIZE);
}

static void onNativeWindowRedrawNeeded(ANativeActivity *a, ANativeWindow *w) {
  (void)w;
  if (a != g.activity) return;
  writeCmd(CMD_RESIZE);
}

static void onContentRectChanged(ANativeActivity *a, const ARect *r) {
  if (a != g.activity) return;
  pthread_mutex_lock(&g.mu);
  g.pendingRect = *r;
  pthread_mutex_unlock(&g.mu);
  writeCmd(CMD_RECT);
}

static void onWindowFocusChanged(ANativeActivity *a, int focused) {
  if (a != g.activity) return;
  writeCmd(focused ? CMD_FOCUS : CMD_UNFOCUS);
}

static void onConfigurationChanged(ANativeActivity *a) {
  if (a != g.activity) return;
  writeCmd(CMD_CONFIG);
}

static void onStart(ANativeActivity *a) { if (a == g.activity) writeCmd(CMD_START); }
static void onStop(ANativeActivity *a) { if (a == g.activity) writeCmd(CMD_STOP); }

/* The system short of memory (onLowMemory): told to the app's caches by uirelays_memory_warning,
 * the next frame or poll -- 0.99.29: the app's loop woken for it, so an app in the background, its
 * loop waiting with nothing to draw, lets go then, not once it comes back. */
static volatile int g_memWarn;
static void onLowMemory(ANativeActivity *a) {
  if (a != g.activity) return;
  g_memWarn = 2;
  uirelays_wake();
}
int uirelays_memory_warning(void) { int w = g_memWarn; g_memWarn = 0; return w; }

/* ---- a file of the package's assets/, read where it lies (0.99.59) --------------- */

/* The package's assets: the activity's, or -- a service, a job, the app left -- the application's own. */
static AAssetManager *appAssets(void) {
  static AAssetManager *kept;
  if (g.activity && g.activity->assetManager) return g.activity->assetManager;
  AAssetManager *m = __atomic_load_n(&kept, __ATOMIC_ACQUIRE);
  JNIEnv *env = m ? NULL : threadEnv();
  if (m || !env || (*env)->PushLocalFrame(env, 8) != 0) return m;
  jclass at = (*env)->FindClass(env, "android/app/ActivityThread");
  jmethodID now = at ? (*env)->GetStaticMethodID(env, at, "currentApplication", "()Landroid/app/Application;") : NULL;
  jobject app = now ? (*env)->CallStaticObjectMethod(env, at, now) : NULL;
  if (!jniFailed(env) && app) {
    jmethodID get = (*env)->GetMethodID(env, (*env)->GetObjectClass(env, app), "getAssets", "()Landroid/content/res/AssetManager;");
    jobject a = get ? (*env)->CallObjectMethod(env, app, get) : NULL;
    if (!jniFailed(env) && a) {
      m = AAssetManager_fromJava(env, (*env)->NewGlobalRef(env, a));     /* (kept as long as the process) */
      __atomic_store_n(&kept, m, __ATOMIC_RELEASE);
    }
  }
  jniFailed(env);
  (*env)->PopLocalFrame(env, NULL);
  return m;
}

/* One the package holds deflated, copied out: into the app's cache, once for each installed version
 * (the name ends in when and where the app's library was put there); the copies of older ones go. */
static int assetCopied(AAsset *a, const char *name) {
  Dl_info me;
  struct stat st;
  char lib[1024], dir[1100], flat[256], path[1500], part[1510];
  const char *files = uirelays_data_dir();
  if (!files || !*files) return -1;
  uint64_t h = 1469598103934665603ull;
  memset(&st, 0, sizeof st);
  if (dladdr((void *)uirelays_memory_warning, &me) && me.dli_fname) {
    snprintf(lib, sizeof lib, "%s", me.dli_fname);
    for (const char *p = lib; *p; p++) h = (h ^ (unsigned char)*p) * 1099511628211ull;
    stat(lib, &st);     /* (a library read out of the APK has no file of its own: its path says the version) */
  }
  int64_t len = AAsset_getLength64(a);
  h = (h ^ (uint64_t)st.st_mtime) * 1099511628211ull;
  h = (h ^ (uint64_t)len) * 1099511628211ull;
  size_t n = 0;
  for (const char *p = name; *p && n + 1 < sizeof flat; p++) flat[n++] = *p == '/' ? '_' : *p;
  flat[n] = 0;
  snprintf(dir, sizeof dir, "%s/../cache", files);
  mkdir(dir, 0771);
  snprintf(dir, sizeof dir, "%s/../cache/assets", files);
  mkdir(dir, 0700);
  snprintf(path, sizeof path, "%s/%s.%016llx", dir, flat, (unsigned long long)h);
  int fd = open(path, O_RDONLY | O_CLOEXEC);
  if (fd >= 0) {
    if (fstat(fd, &st) == 0 && st.st_size == len) return fd;
    close(fd);
  }
  DIR *d = opendir(dir);
  if (d) {
    struct dirent *e;
    while ((e = readdir(d)))
      if (strncmp(e->d_name, flat, n) == 0 && e->d_name[n] == '.' && !strchr(e->d_name + n + 1, '.')) {
        char old[1500];
        snprintf(old, sizeof old, "%s/%s", dir, e->d_name);
        unlink(old);
      }
    closedir(d);
  }
  snprintf(part, sizeof part, "%s.%d", path, (int)gettid());
  fd = open(part, O_RDWR | O_CREAT | O_TRUNC | O_CLOEXEC, 0600);
  if (fd < 0) return -1;
  char *buf = malloc(65536);
  int64_t done = 0;
  int ok = buf != NULL;
  while (ok && done < len) {
    int got = AAsset_read(a, buf, 65536);
    if (got <= 0) { ok = 0; break; }
    for (int at = 0; ok && at < got;) {
      ssize_t w = write(fd, buf + at, got - at);
      if (w > 0) at += (int)w;
      else if (errno != EINTR) ok = 0;
    }
    done += got;
  }
  free(buf);
  if (!ok || rename(part, path) != 0) {
    unlink(part);
    close(fd);
    return -1;
  }
  return fd;
}

/* The bytes of `name` in the package's assets/, mapped: in the package itself when it is stored there as it
 * is. `base` and `mapped`: what to give munmap. `why`: 0 fine, 1 no such file, 2 no room to copy it out (or
 * no app yet), 3 not mapped. */
const void *uirelays_asset_map(const char *name, void **base, int64_t *mapped, int64_t *size, int *why) {
  *base = NULL; *mapped = 0; *size = 0; *why = 2;
  AAssetManager *m = appAssets();
  if (!m) return NULL;
  AAsset *a = AAssetManager_open(m, name, AASSET_MODE_UNKNOWN);
  if (!a) { *why = 1; return NULL; }
  int64_t len = AAsset_getLength64(a);
  if (len <= 0) { AAsset_close(a); *why = 0; return NULL; }
  off64_t start = 0, room = 0;
  int fd = AAsset_openFileDescriptor64(a, &start, &room);
  if (fd < 0) { start = 0; fd = assetCopied(a, name); }
  AAsset_close(a);
  if (fd < 0) return NULL;
  int64_t off = start % sysconf(_SC_PAGESIZE);
  void *p = mmap64(NULL, (size_t)(len + off), PROT_READ, MAP_PRIVATE, fd, start - off);
  close(fd);
  if (p == MAP_FAILED) { *why = 3; return NULL; }
  *base = p; *mapped = len + off; *size = len; *why = 0;
  return (const char *)p + off;
}

/* (a relaunch's new activity came in time, or the app ended: nothing to do) */
static void *relaunchWatch(void *arg) {
  (void)arg;
  struct timespec until;
  clock_gettime(CLOCK_REALTIME, &until);
  until.tv_sec += 10;
  pthread_mutex_lock(&g.mu);
  while (g.relaunching && !g.finished)
    if (pthread_cond_timedwait(&g.cond, &g.mu, &until) != 0) break;
  int lost = g.relaunching && !g.finished;
  pthread_mutex_unlock(&g.mu);
  if (!lost) return NULL;
  /* No new activity: the app ends as at a plain end. */
  LOGI("the activity made again did not come: the app ends");
  writeCmd(CMD_DESTROY);
  clock_gettime(CLOCK_REALTIME, &until);
  until.tv_sec += 3;
  pthread_mutex_lock(&g.mu);
  while (!g.finished)
    if (pthread_cond_timedwait(&g.cond, &g.mu, &until) != 0) break;
  pthread_mutex_unlock(&g.mu);
  fflush(NULL);
  _exit(0);
  return NULL;
}

/* The system ends this activity to make it again at once (a change of its
 * configuration it could not hand it): the app goes on, without a window,
 * till the new one comes (ANativeActivity_onCreate). */
static int keepWithoutActivity(ANativeActivity *a, int watch);

static int relaunchStarts(ANativeActivity *a) {
  if (!g.changingMethod || !a->env || !a->clazz) return 0;
  jboolean changing = (*a->env)->CallBooleanMethod(a->env, a->clazz, g.changingMethod);
  if (jniFailed(a->env) || !changing) return 0;
  return keepWithoutActivity(a, 1);
}

/* (the app goes on with no activity: the one going kept as `gone`, the next one taken as the
 * app's -- `watch`: ended if none comes soon, as for one made again) */
static int keepWithoutActivity(ANativeActivity *a, int watch) {
  if (!a->env || !a->clazz) return 0;
  pthread_mutex_lock(&g.mu);
  int ended = g.finished;
  if (!ended) {
    g.gone = *a;
    g.goneObj = (*a->env)->NewGlobalRef(a->env, a->clazz);
    g.gone.clazz = g.goneObj;
    g.goneData = a->internalDataPath ? strdup(a->internalDataPath) : NULL;
    g.gone.internalDataPath = g.goneData;
    g.gone.externalDataPath = NULL;
    g.gone.obbPath = NULL;
    g.gone.assetManager = NULL;     /* (the old one's: let go with it -- see readDensity) */
    g.gone.callbacks = NULL;
    g.activity = &g.gone;
    __atomic_store_n(&g.relaunching, 1, __ATOMIC_RELEASE);
  }
  pthread_mutex_unlock(&g.mu);
  if (ended) return 0;
  if (!watch) {
    LOGI("the activity went while a service runs: the app goes on with no window");
    return 1;
  }
  LOGI("the activity is made again: the app waits for the new one");
  pthread_t t;
  if (pthread_create(&t, NULL, relaunchWatch, NULL) == 0) pthread_detach(t);
  return 1;
}

static void onDestroy(ANativeActivity *a) {
  /* (an activity whose app ended and was started again in a newer one: the
   * process is the newer one's now) */
  if (a != g.activity) return;
  if (relaunchStarts(a)) return;
  if (__atomic_load_n(&gServiceOn, __ATOMIC_ACQUIRE) && keepWithoutActivity(a, 0)) return;
  writeCmd(CMD_DESTROY);
  /* Give the app a moment to finish (it gets a QuitEvent); then end the
   * process, so the next start runs NimMain in a fresh one. */
  struct timespec until;
  clock_gettime(CLOCK_REALTIME, &until);
  until.tv_sec += 3;
  pthread_mutex_lock(&g.mu);
  while (!g.finished)
    if (pthread_cond_timedwait(&g.cond, &g.mu, &until) != 0) break;
  int done = g.finished;
  pthread_mutex_unlock(&g.mu);
  (void)done;
  fflush(NULL);
  _exit(0);      /* no destructors while other threads still run */
}

static void setCallbacks(ANativeActivity *activity) {
  activity->callbacks->onDestroy = onDestroy;
  activity->callbacks->onStart = onStart;
  activity->callbacks->onStop = onStop;
  activity->callbacks->onLowMemory = onLowMemory;
  activity->callbacks->onConfigurationChanged = onConfigurationChanged;
  activity->callbacks->onWindowFocusChanged = onWindowFocusChanged;
  activity->callbacks->onNativeWindowCreated = onNativeWindowCreated;
  activity->callbacks->onNativeWindowDestroyed = onNativeWindowDestroyed;
  activity->callbacks->onNativeWindowResized = onNativeWindowResized;
  activity->callbacks->onNativeWindowRedrawNeeded = onNativeWindowRedrawNeeded;
  activity->callbacks->onContentRectChanged = onContentRectChanged;
  activity->callbacks->onInputQueueCreated = onInputQueueCreated;
  activity->callbacks->onInputQueueDestroyed = onInputQueueDestroyed;
}

__attribute__((visibility("default")))
void ANativeActivity_onCreate(ANativeActivity *activity, void *savedState,
                              size_t savedStateSize) {
  (void)savedState; (void)savedStateSize;
  /* The app's start may have run in this process already, with no window,
   * for a background check: its thread (the host) becomes the app's, as
   * NimMain runs once a process. It is waited for until it waits itself. */
  pthread_mutex_lock(&bg.mu);
  logToLogcat();
  int hosted = bg.nim == 2;
  if (hosted) {
    while (bg.state == BG_STARTING) pthread_cond_wait(&bg.cond, &bg.mu);
    /* (a start that ended without asking for a window runs again) */
    if (bg.state == BG_ENDED) hosted = 0;
  }
  if (!hosted) bg.nim = 1;
  pthread_mutex_unlock(&bg.mu);
  pthread_mutex_lock(&g.mu);
  int relaunched = g.activity && g.relaunching && !g.finished;
  if (relaunched) {
    /* The activity the system made again: the app goes on in it. */
    g.activity = activity;
    g.uiThread = pthread_self();
    __atomic_store_n(&g.relaunching, 0, __ATOMIC_RELEASE);
    pthread_cond_broadcast(&g.cond);
  }
  pthread_mutex_unlock(&g.mu);
  if (relaunched) {
    LOGI("the activity made again: the app goes on in it");
    setCallbacks(activity);
    __atomic_store_n(&g.toldDensity, 0, __ATOMIC_RELEASE);     /* (its own assets are as the screen is) */
    if (g.goneObj) (*activity->env)->DeleteGlobalRef(activity->env, g.goneObj);
    g.goneObj = NULL;
    /* (g.goneData stays: the app may hold the path it gave) */
    onNativeWindowDestroyed(activity, NULL);   /* (gone with the old one, if not yet) */
    onInputQueueDestroyed(activity, NULL);
    writeCmd(CMD_CONFIG);                      /* its resources, its density */
    return;
  }
  if (g.activity) {
    /* One more activity while this process has one (made beside it or in
     * its place: the system's, an intent's -- the manifest's singleTask
     * aside). NimMain runs once at a time. While the app runs, it goes on
     * in the new one: the old one's window and input are let go first (the
     * app waits for the new ones), then it finishes, and what it says from
     * then on is not the app's. An app that has ended (its activity not
     * gone yet) starts again in the new one, whose process it is now. */
    pthread_mutex_lock(&g.mu);
    int ended = g.finished;
    pthread_mutex_unlock(&g.mu);
    if (!ended) {
      ANativeActivity *old = g.activity;
      LOGI("a second activity while the app runs: the app goes on in it");
      onNativeWindowDestroyed(old, NULL);
      onInputQueueDestroyed(old, NULL);
      pthread_mutex_lock(&g.mu);
      g.activity = activity;
      pthread_mutex_unlock(&g.mu);
      setCallbacks(activity);
      if (!uirelays_service) ANativeActivity_finish(old);
      return;
    }
    LOGI("the app ended in another activity: it starts again here");
  }
  memset(&g, 0, sizeof g);
  g.activity = activity;
  g.uiThread = pthread_self();
  g.pointerId = -1;
  setCallbacks(activity);
  pthread_mutex_init(&g.mu, NULL);

  pthread_cond_init(&g.cond, NULL);
  int fds[2];
  if (pipe(fds) != 0) { LOGE("pipe failed"); return; }
  g.msgread = fds[0];
  g.msgwrite = fds[1];
  initJni(activity->env, activity->clazz);
  registerNatives(activity->env, activity->clazz);
  if (hosted) {                 /* the host goes on as the app's thread */
    pthread_mutex_lock(&bg.mu);
    bg.appWanted = 1;
    pthread_cond_broadcast(&bg.cond);
    pthread_mutex_unlock(&bg.mu);
  } else {
    pthread_attr_t attr;
    pthread_attr_init(&attr);
    pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED);
    pthread_attr_setstacksize(&attr, 8 << 20);   /* Nim likes a real stack */
    pthread_t t;
    pthread_create(&t, &attr, appThread, NULL);
  }
  pthread_mutex_lock(&g.mu);
  while (!g.running) pthread_cond_wait(&g.cond, &g.mu);
  pthread_mutex_unlock(&g.mu);
}
