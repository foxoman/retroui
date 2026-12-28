/* (0.99.54) What an Android app's touches become, tried on any computer: `translate` of android_glue.c itself, given
   made-up MotionEvents -- a finger, a pen with the places between two frames, its buttons, a hand resting beside it.

   Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net */
#include "android_glue.c"

struct AInputEvent {
  int action, source, buttons, flags, n;
  int id[4], tool[4];
  float x[4], y[4], press[4];
  int hist;                             /* the places before this one, of all its pointers */
  float hx[8], hy[8], hp[8];            /* (the pen's) */
  int64_t ns;
};

int32_t AInputEvent_getType(const AInputEvent *e) { return AINPUT_EVENT_TYPE_MOTION; }
int32_t AInputEvent_getSource(const AInputEvent *e) { return e->source; }
int32_t AInputEvent_getDeviceId(const AInputEvent *e) { return 1; }
int32_t AMotionEvent_getAction(const AInputEvent *e) { return e->action; }
int32_t AMotionEvent_getFlags(const AInputEvent *e) { return e->flags; }
int32_t AMotionEvent_getMetaState(const AInputEvent *e) { return 0; }
int32_t AMotionEvent_getButtonState(const AInputEvent *e) { return e->buttons; }
int64_t AMotionEvent_getEventTime(const AInputEvent *e) { return e->ns; }
size_t AMotionEvent_getPointerCount(const AInputEvent *e) { return e->n; }
int32_t AMotionEvent_getPointerId(const AInputEvent *e, size_t i) { return e->id[i]; }
int32_t AMotionEvent_getToolType(const AInputEvent *e, size_t i) { return e->tool[i]; }
float AMotionEvent_getX(const AInputEvent *e, size_t i) { return e->x[i]; }
float AMotionEvent_getY(const AInputEvent *e, size_t i) { return e->y[i]; }
float AMotionEvent_getPressure(const AInputEvent *e, size_t i) { return e->press[i]; }
float AMotionEvent_getAxisValue(const AInputEvent *e, int32_t axis, size_t i) { return axis == AMOTION_EVENT_AXIS_PRESSURE ? e->press[i] : 0; }
size_t AMotionEvent_getHistorySize(const AInputEvent *e) { return e->hist; }
int64_t AMotionEvent_getHistoricalEventTime(const AInputEvent *e, size_t h) { return e->ns - (int64_t)(e->hist - h) * 2000000; }
float AMotionEvent_getHistoricalX(const AInputEvent *e, size_t i, size_t h) { return e->hx[h]; }
float AMotionEvent_getHistoricalY(const AInputEvent *e, size_t i, size_t h) { return e->hy[h]; }
float AMotionEvent_getHistoricalPressure(const AInputEvent *e, size_t i, size_t h) { return e->hp[h]; }
int32_t AKeyEvent_getKeyCode(const AInputEvent *e) { return 0; }

static int bad = 0, good = 0;
static void check(int ok, const char *what) {
  printf(ok ? "  ok   %s\n" : "  FAIL %s\n", what);
  if (ok) good++; else bad++;
}

enum { FINGER = AMOTION_EVENT_TOOL_TYPE_FINGER, PEN = AMOTION_EVENT_TOOL_TYPE_STYLUS };
static int64_t now = 1000000000;
static UrEvent got[64];
static int n;

static AInputEvent ev(int action, int pointers) {
  AInputEvent e;
  memset(&e, 0, sizeof e);
  e.action = action; e.n = pointers; e.source = AINPUT_SOURCE_TOUCHSCREEN; e.ns = now += 8000000;
  return e;
}
static void at(AInputEvent *e, int i, int id, int tool, float x, float y) {
  e->id[i] = id; e->tool[i] = tool; e->x[i] = x; e->y[i] = y; e->press[i] = tool == PEN ? 0.5f : 1.0f;
}
static void give(AInputEvent *e) {
  g_evUs = e->ns / 1000;                /* (as the queue's reader has it) */
  translate(e);
  n = 0;
  while (n < 64 && pop(&got[n])) n++;
}
static int only(int kind) { int c = 0; for (int i = 0; i < n; i++) c += got[i].kind == kind; return c; }
static UrEvent *first(int kind) { for (int i = 0; i < n; i++) if (got[i].kind == kind) return &got[i]; return NULL; }
#define PDOWN(i) (AMOTION_EVENT_ACTION_POINTER_DOWN | (i) << AMOTION_EVENT_ACTION_POINTER_INDEX_SHIFT)
#define PUP(i) (AMOTION_EVENT_ACTION_POINTER_UP | (i) << AMOTION_EVENT_ACTION_POINTER_INDEX_SHIFT)

int main(void) {
  AInputEvent e;
  g.pointerId = -1; g.density = 320;

  /* a finger: no pen, its places between two frames joined */
  e = ev(AMOTION_EVENT_ACTION_DOWN, 1); at(&e, 0, 0, FINGER, 100, 100); give(&e);
  check(only(UR_DOWN) == 1 && first(UR_DOWN)->pressure < 0 && !(first(UR_DOWN)->meta & 0x100), "a finger's press is no pen's");
  e = ev(AMOTION_EVENT_ACTION_MOVE, 1); at(&e, 0, 0, FINGER, 120, 100); e.hist = 3; give(&e);
  check(only(UR_MOVE) == 1 && got[0].x == 120, "a finger's moves between two frames are one");
  e = ev(AMOTION_EVENT_ACTION_UP, 1); at(&e, 0, 0, FINGER, 120, 100); give(&e);
  check(only(UR_UP) == 1 && first(UR_UP)->pressure < 0, "a finger lifted is no pen lifted");

  /* a pen: every place, its pressure, its time */
  e = ev(AMOTION_EVENT_ACTION_DOWN, 1); at(&e, 0, 0, PEN, 200, 200); give(&e);
  check(only(UR_DOWN) == 1 && first(UR_DOWN)->pressure == 0.5f && first(UR_DOWN)->meta & 0x100, "a pen's press, how hard");
  e = ev(AMOTION_EVENT_ACTION_MOVE, 1); at(&e, 0, 0, PEN, 240, 200);
  e.hist = 3;
  for (int h = 0; h < 3; h++) { e.hx[h] = 210 + 10 * h; e.hy[h] = 205; e.hp[h] = 0.1f * (h + 1); }
  give(&e);
  check(n == 4 && got[0].x == 210 && got[1].x == 220 && got[2].x == 230 && got[3].x == 240, "the pen's places between two frames, each a move");
  check(got[0].pressure == 0.1f && got[2].pressure > 0.29f && got[3].pressure == 0.5f, "... how hard at each");
  check(got[1].moveUs - got[0].moveUs == 2000 && got[3].moveUs > got[2].moveUs, "... and when");
  e = ev(AMOTION_EVENT_ACTION_MOVE, 1); at(&e, 0, 0, PEN, 250, 200); e.buttons = 0x20; give(&e);
  check(n == 1 && got[0].meta & 0x200 && !(got[0].meta & 0x400), "the button on its side held");
  e.buttons = 0x40; e.x[0] = 251; give(&e);
  check(n == 1 && got[0].meta & 0x400 && !(got[0].meta & 0x200), "... the other one");
  e = ev(AMOTION_EVENT_ACTION_UP, 1); at(&e, 0, 0, PEN, 251, 200); give(&e);
  check(only(UR_UP) == 1 && first(UR_UP)->pressure >= 0 && !(first(UR_UP)->meta & 0x600), "lifted: still a pen, no button");

  /* a pen of another make, its button held: the actions have numbers of their own */
  e = ev(211, 1); at(&e, 0, 0, PEN, 300, 300); give(&e);
  check(only(UR_DOWN) == 1 && first(UR_DOWN)->meta & 0x200, "down by a number of its own: a press with the button");
  e = ev(213, 1); at(&e, 0, 0, PEN, 310, 300); give(&e);
  check(only(UR_MOVE) == 1 && got[0].x == 310, "... moved");
  e = ev(212, 1); at(&e, 0, 0, PEN, 310, 300); give(&e);
  check(only(UR_UP) == 1 && g.pointerId < 0, "... and lifted");

  /* a hand on the screen, the pen put down beside it */
  e = ev(AMOTION_EVENT_ACTION_DOWN, 1); at(&e, 0, 0, FINGER, 700, 900); give(&e);
  e = ev(PDOWN(1), 2); at(&e, 0, 0, FINGER, 700, 900); at(&e, 1, 1, PEN, 400, 400); give(&e);
  check(only(UR_UP) == 1 && first(UR_UP)->x < -50000, "the hand's press let go far away");
  check(only(UR_DOWN) == 1 && first(UR_DOWN)->x == 400 && first(UR_DOWN)->pressure == 0.5f && only(UR_GESTURE) == 0, "the pen's press, no pinch");
  e = ev(AMOTION_EVENT_ACTION_MOVE, 2); at(&e, 0, 0, FINGER, 701, 901); at(&e, 1, 1, PEN, 420, 400); give(&e);
  check(n == 1 && got[0].x == 420, "the pen draws, the hand does not");
  e = ev(PUP(1), 2); at(&e, 0, 0, FINGER, 701, 901); at(&e, 1, 1, PEN, 420, 400); give(&e);
  check(only(UR_UP) == 1 && first(UR_UP)->x == 420, "the pen lifted, the hand still there");
  e = ev(AMOTION_EVENT_ACTION_MOVE, 1); at(&e, 0, 0, FINGER, 705, 905); give(&e);
  check(n == 0, "the hand alone says nothing");
  /* (its number free again: the pen's is the lower one now, so it stands first in the list) */
  e = ev(AMOTION_EVENT_ACTION_UP, 1); at(&e, 0, 0, FINGER, 705, 905); give(&e);
  e = ev(AMOTION_EVENT_ACTION_DOWN, 1); at(&e, 0, 0, PEN, 500, 500); give(&e);
  e = ev(PDOWN(1), 2); at(&e, 0, 0, PEN, 500, 500); at(&e, 1, 1, FINGER, 800, 900); give(&e);
  check(only(UR_GESTURE) == 0 && only(UR_UP) == 0, "a hand put down while the pen draws: nothing");
  e = ev(PUP(0), 2); at(&e, 0, 0, PEN, 500, 500); at(&e, 1, 1, FINGER, 800, 900); give(&e);
  e = ev(PDOWN(0), 2); at(&e, 0, 0, PEN, 520, 500); at(&e, 1, 1, FINGER, 800, 900); give(&e);
  check(only(UR_DOWN) == 1 && first(UR_DOWN)->x == 520, "the pen again while the hand rests: its press, first in the list");
  e = ev(AMOTION_EVENT_ACTION_CANCEL, 2); at(&e, 0, 0, PEN, 520, 500); at(&e, 1, 1, FINGER, 800, 900); give(&e);
  check(only(UR_UP) == 1 && first(UR_UP)->x < -50000, "taken by the system: let go far away");

  /* two fingers: a pinch, as before */
  e = ev(AMOTION_EVENT_ACTION_DOWN, 1); at(&e, 0, 0, FINGER, 100, 100); give(&e);
  e = ev(PDOWN(1), 2); at(&e, 0, 0, FINGER, 100, 100); at(&e, 1, 1, FINGER, 300, 100); give(&e);
  check(only(UR_GESTURE) == 1 && only(UR_DOWN) == 0, "two fingers are a pinch");
  e = ev(AMOTION_EVENT_ACTION_MOVE, 2); at(&e, 0, 0, FINGER, 50, 100); at(&e, 1, 1, FINGER, 350, 100); give(&e);
  check(only(UR_GESTURE) == 1 && got[0].pressure > 1.4f, "... wider");
  /* ... and the pen among them */
  e = ev(PDOWN(2), 3); at(&e, 0, 0, FINGER, 50, 100); at(&e, 1, 1, FINGER, 350, 100); at(&e, 2, 2, PEN, 600, 600); give(&e);
  check(only(UR_DOWN) == 1 && first(UR_DOWN)->x == 600 && !g.g2, "a pen put down in a pinch: the pinch over, the pen's press");

  printf("android touch: %d passed, %d failed\n", good, bad);
  return bad != 0;
}
