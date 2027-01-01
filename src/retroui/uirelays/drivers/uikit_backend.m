/* uikit_backend.m -- the iOS side of the uirelays phone driver.
 *
 * main() starts UIKit; once it has launched, the app's own main loop runs
 * (NimMain) on the main thread and pumps the run loop while it waits for
 * input, the way SDL does on iOS. A view shows the app's pixels as its
 * layer's image, takes touches and keys (UITextInput brings up the
 * keyboard, and what an input method composes -- Chinese, Japanese,
 * Korean, a word being swiped -- goes to the app, which draws it in the
 * box), and CoreText draws text the built-in font lacks.
 *
 * Offers the same uirelays_* functions as android_glue.c (see surface_driver).
 * Built with -fobjc-arc. Needs iOS 14 (UILaunchScreen in Info.plist). */

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreText/CoreText.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

extern void NimMain(void);

enum {
  UR_NONE, UR_MOVE, UR_DOWN, UR_UP, UR_WHEEL, UR_KEYDOWN, UR_KEYUP,
  UR_TEXT, UR_RESIZE, UR_METRICS, UR_FOCUS, UR_UNFOCUS, UR_PAUSE,
  UR_RESUME, UR_QUIT,
  UR_GESTURE,           /* (0.99.62) two fingers, as Android's: x, y their middle, button the phase (0 begun, 1 moved,
                           2 ended), pressure the scale since the last one, tilt and azimuth how far the middle moved,
                           clicks and key the first finger's place from the middle */
  UR_COMPOSE            /* what an input method composes changed: uirelays_compose_take */
};

typedef struct {
  int32_t kind, x, y, button, clicks, key, meta;
  char text[8];
  float pressure, tilt, azimuth, twist;   /* a pen's (pressure < 0: not a pen) */
  int64_t time;                           /* (0.99.25: Android's input time; 0 here, not known) */
  int64_t moveUs;                         /* (0.99.26: Android's move's own time; 0 here) */
} UrEvent;

/* meta bits as on Android, so the Nim side reads both the same way */
enum { META_SHIFT = 0x1, META_ALT = 0x2, META_CTRL = 0x1000, META_GUI = 0x10000 };
/* key codes that are not HID usages: soft keyboard Return and Backspace */
enum { HID_RETURN = 40, HID_BACKSPACE = 42, HID_TAB = 43 };

#define QN 512
static UrEvent q[QN];
static int qHead, qLen;

static float gPen[4] = {-1, 0, 0, 0};   /* the Apple Pencil now: pressure, tilt, azimuth, twist */

static UrEvent *push(int kind) {
  if (qLen == QN) { qHead = (qHead + 1) % QN; qLen--; }
  UrEvent *e = &q[(qHead + qLen) % QN];
  qLen++;
  memset(e, 0, sizeof *e);
  e->kind = kind;
  e->pressure = gPen[0]; e->tilt = gPen[1]; e->azimuth = gPen[2]; e->twist = gPen[3];
  return e;
}

static int pop(UrEvent *out) {
  if (!qLen) return 0;
  *out = q[qHead];
  qHead = (qHead + 1) % QN;
  qLen--;
  return 1;
}

static int gTouchMeta;   /* the keyboard's modifiers with the touch now (META_*) */

static void pushMove(int x, int y) {
  if (qLen) {
    UrEvent *l = &q[(qHead + qLen - 1) % QN];
    if (l->kind == UR_MOVE) {
      l->x = x; l->y = y; l->meta = gTouchMeta;
      l->pressure = gPen[0]; l->tilt = gPen[1]; l->azimuth = gPen[2]; l->twist = gPen[3];
      return;
    }
  }
  UrEvent *e = push(UR_MOVE);
  e->x = x; e->y = y; e->meta = gTouchMeta;
}

/* (0.99.54) A Pencil's place between two frames, a move of its own: joined into the last one a quick curve had
   corners. With the queue filling up they are joined, as a finger's are. */
static void pushPenMove(int x, int y) {
  if (qLen >= QN / 2) { pushMove(x, y); return; }
  UrEvent *e = push(UR_MOVE);
  e->x = x; e->y = y; e->meta = gTouchMeta;
}

/* (0.99.62) Two fingers on the glass: the second one, their middle and distance at the last event; a gesture over, the
   finger left is no press until all are up. */
static CGPoint gPinchAt;
static double gPinchD;
static int gPinchWait;

static void pushGesture(int phase, CGPoint a, CGPoint b) {
  CGPoint m = CGPointMake((a.x + b.x) / 2, (a.y + b.y) / 2);
  double d = hypot(a.x - b.x, a.y - b.y);
  if (d < 1) d = 1;
  if (phase == 0) { gPinchAt = m; gPinchD = d; }
  float scale = (float)(d / gPinchD), dx = (float)(m.x - gPinchAt.x), dy = (float)(m.y - gPinchAt.y);
  gPinchAt = m;
  gPinchD = d;
  UrEvent *e = qLen ? &q[(qHead + qLen - 1) % QN] : NULL;
  if (phase == 1 && e && e->kind == UR_GESTURE && e->button == 1) {
    /* (moves not read yet become one: their changes multiplied and added) */
    e->pressure *= scale; e->tilt += dx; e->azimuth += dy;
  } else {
    e = push(UR_GESTURE);
    e->button = phase;
    e->pressure = scale; e->tilt = dx; e->azimuth = dy; e->twist = 0;
  }
  e->x = (int)m.x; e->y = (int)m.y;
  e->clicks = (int)lround(a.x - m.x); e->key = (int)lround(a.y - m.y);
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

/* ---- state -------------------------------------------------------------- */

@class UrView;
static UrView *gView;
static UIWindow *gWindow;
static CGFloat gScale = 1;
static int winW, winH;
static struct { int top, left, bottom, right; } safe;
static uint32_t *framePx;
static int shW, shH, dirty;
static CGContextRef frameCtx;
static CGColorSpaceRef rgb;
static struct { int x, y, w, h; } clip, clipStack[8];
static int clipDepth;
static int launched, finishing;
static int wantText, reshow;       /* a field wants the keyboard; a new tap */
static int kbKind, kbEnter;        /* the keyboard it wants and its Return key (uirelays_keyboard_kind) */
static int kbInset;                /* pixels the on-screen keyboard covers */
static int lightBackground = 1;    /* for the status bar's text color */
static UIView *noKeyboard;         /* inputView while no field wants text */
static char *composeText;          /* what an input method composes (UTF-8, malloc'ed) */
static int composeCaret;           /* ... its caret, in characters */
static struct { int x, y, w, h; } textCaret = {0, 0, 1, 16};   /* the box's caret (pixels) */
@class UrViewController;
static UrViewController *gController;
static BOOL fullScreenOn = NO;         /* (`fullScreenWindow`) */
static int scenesOn;                   /* (0.99.56: the window came from a scene, `UrSceneDelegate`) */

/* The screen the window is on (0.99.56: an iPhone Duo's inner or outer one, an iPad's second), and its scale:
 * the window's own, not the main screen's. */
static UIScreen *ourScreen(void) {
  UIScreen *s = gWindow.screen;
  return s ? s : UIScreen.mainScreen;
}
static CGFloat ourScale(void) {
  CGFloat k = gWindow.traitCollection.displayScale;
  if (k <= 0) k = ourScreen().scale;
  return k > 0 ? k : 1;
}

/* ---- a fold across the window (0.99.56) ---------------------------------------------------------
 * An iPhone that folds, iOS 27.1 on: where the fold parts the window and where a camera covers it
 * (UIView's reserved regions), how far it is open (UIHingeInteraction). Asked by name as the app runs
 * -- an older Xcode's SDK has none of it, and the app is built with it all the same --: UrView reads
 * them, core.nim's foldState, hingeAngle, isFoldable and cameraHoles take them from here. */
@protocol UrHinges
- (instancetype)initWithUpdateHandler:(void (^)(id interaction, id update))handler;
@end
@protocol UrRegions
- (NSArray *)reservedRegionsOfKind:(id)kind options:(NSUInteger)options;
@end
@protocol UrRegionKinds
+ (id)divisionRegionKind;
+ (id)occlusionRegionKind;
@end
enum { HINGE_NONE = -1, HINGE_UNKNOWN, HINGE_SHUT, HINGE_HALF, HINGE_OPEN };
static int hingeIs = HINGE_NONE;        /* UIHinge's status; -1: no hinge */
static double hingeTurned = -1;         /* its angle, degrees: 0 shut, 180 flat */
static char foldSays[96];               /* "state\ttype\tx\ty\tw\th" in the window's pixels, as Android's; "" none */
static char holesSay[256];              /* "x\ty\tw\th" a line: the places a camera covers */

static void ensureShadow(void) {
  if (framePx && shW == winW && shH == winH) return;
  if (frameCtx) CGContextRelease(frameCtx);
  free(framePx);
  shW = winW > 0 ? winW : 1;
  shH = winH > 0 ? winH : 1;
  framePx = (uint32_t *)calloc((size_t)shW * shH, 4);
  if (!rgb) rgb = CGColorSpaceCreateDeviceRGB();
  /* 0x00RRGGBB words, little-endian: what the app draws */
  frameCtx = CGBitmapContextCreate(framePx, shW, shH, 8, (size_t)shW * 4, rgb,
      kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little);
  dirty = 1;
}

/* ---- the view ------------------------------------------------------------- */

/* UITextInput's positions and ranges: places in the text being composed,
 * the only text the view holds (the app keeps the box's own). */
@interface UrTextPosition : UITextPosition
@property (nonatomic) NSInteger index;
+ (instancetype)at:(NSInteger)i;
@end

@implementation UrTextPosition
+ (instancetype)at:(NSInteger)i {
  UrTextPosition *p = [UrTextPosition new];
  p.index = i;
  return p;
}
@end

@interface UrTextRange : UITextRange
@property (nonatomic) NSInteger from, to;
+ (instancetype)from:(NSInteger)a to:(NSInteger)b;
@end

@implementation UrTextRange
+ (instancetype)from:(NSInteger)a to:(NSInteger)b {
  UrTextRange *r = [UrTextRange new];
  r.from = MIN(a, b);
  r.to = MAX(a, b);
  return r;
}
- (UITextPosition *)start { return [UrTextPosition at:self.from]; }
- (UITextPosition *)end { return [UrTextPosition at:self.to]; }
- (BOOL)isEmpty { return self.from == self.to; }
@end

@interface UrView : UIView <UITextInput, UIPointerInteractionDelegate>
@property (nonatomic, weak) id<UITextInputDelegate> inputDelegate;
@property (nonatomic, copy) NSDictionary *markedTextStyle;
- (void)dropComposing;
@end

static int gPointerKind;   /* (0.99.34) the cursor the app asks for (uirelays_pointer): its look on an iPad */

@implementation UrView {
  UITouch *tracked, *second;
  CGFloat wheelX, wheelY;           /* (0.99.34) a trackpad's scroll not yet a notch */
  int downButton;                   /* (0.99.34) the button of the press now (1: the right)*/
  CGPoint panLast;
  NSMutableString *marked;          /* what an input method composes now */
  NSRange markedSel;                /* ... its selection (the caret: empty) */
  id<UITextInputTokenizer> tok;
  id hinges;                        /* (0.99.56) the hinge's interaction, where there is one */
}

- (instancetype)initWithFrame:(CGRect)f {
  self = [super initWithFrame:f];
  self.multipleTouchEnabled = YES;
  self.layer.magnificationFilter = kCAFilterNearest;
  self.layer.contentsGravity = kCAGravityResize;
  self.backgroundColor = UIColor.whiteColor;
  /* no shortcut bar over the app on iPads */
  self.inputAssistantItem.leadingBarButtonGroups = @[];
  self.inputAssistantItem.trailingBarButtonGroups = @[];
  /* (0.99.34: an iPad's mouse or trackpad -- the pointer over the app hovers as a computer's does,
     its wheel and two-finger scroll scroll, its own cursor follows the app's: a beam in text) */
  if (@available(iOS 13.0, *)) {
    UIHoverGestureRecognizer *h = [[UIHoverGestureRecognizer alloc] initWithTarget:self action:@selector(hovered:)];
    [self addGestureRecognizer:h];
  }
  if (@available(iOS 13.4, *)) {
    /* (0.99.48: a wheel's notches and a trackpad's fingers apart) */
    for (int k = 0; k < 2; k++) {
      UIPanGestureRecognizer *sp = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(scrolled:)];
      sp.allowedScrollTypesMask = k ? UIScrollTypeMaskContinuous : UIScrollTypeMaskDiscrete;
      sp.allowedTouchTypes = @[];      /* (no finger: a finger's drag is the app's own) */
      [self addGestureRecognizer:sp];
    }
    [self addInteraction:[[UIPointerInteraction alloc] initWithDelegate:self]];
  }
  NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
  [nc addObserver:self selector:@selector(keyboardChanged:)
             name:UIKeyboardWillChangeFrameNotification object:nil];
  [nc addObserver:self selector:@selector(keyboardChanged:)
             name:UIKeyboardWillHideNotification object:nil];
  [nc addObserver:self selector:@selector(memoryWarned:)
             name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
  return self;
}

/* (the system short of memory: told to the app's caches by uirelays_memory_warning) */
static volatile int memWarn;
- (void)memoryWarned:(NSNotification *)n { (void)n; memWarn = 2; }

- (void)keyboardChanged:(NSNotification *)n {
  int inset = 0;
  if (![n.name isEqualToString:UIKeyboardWillHideNotification]) {
    CGRect k = [n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGRect mine = [self convertRect:self.bounds toView:nil];
    CGFloat overlap = CGRectGetMaxY(mine) - CGRectGetMinY(k);
    if (CGRectGetWidth(k) > 0 && overlap > 0) inset = (int)(overlap * gScale + 0.5);
  }
  if (inset != kbInset) {
    kbInset = inset;
    [self updateMetrics];
  }
}

/* The view stays first responder, so hardware keys always arrive; the
 * on-screen keyboard comes and goes with its inputView. */
- (UIView *)inputView { return wantText ? nil : noKeyboard; }

- (void)updateMetrics {
  gScale = ourScale();
  self.layer.contentsScale = gScale;
  CGSize s = self.bounds.size;
  winW = (int)(s.width * gScale + 0.5);
  winH = (int)(s.height * gScale + 0.5);
  UIEdgeInsets in = self.safeAreaInsets;
  safe.top = (int)(in.top * gScale + 0.5);
  safe.left = (int)(in.left * gScale + 0.5);
  safe.bottom = (int)(in.bottom * gScale + 0.5);
  safe.right = (int)(in.right * gScale + 0.5);
  /* iOS does not shrink the view for the keyboard: keep clear of it here */
  if (kbInset > safe.bottom) safe.bottom = kbInset;
  UrEvent *e = push(UR_RESIZE);
  e->x = winW; e->y = winH;
}

- (void)layoutSubviews { [super layoutSubviews]; [self updateMetrics]; [self readFold]; }
- (void)safeAreaInsetsDidChange { [super safeAreaInsetsDidChange]; [self updateMetrics]; [self readFold]; }

/* (0.99.56) The hinge listened to once the view is in a window. The regions are read in
 * `updateConstraints`: UIKit runs it again when one it gave there changes -- no other call says so. */
- (void)didMoveToWindow {
  [super didMoveToWindow];
  if (!self.window) return;
  Class c = NSClassFromString(@"UIHingeInteraction");
  if (c && !hinges && [c instancesRespondToSelector:@selector(initWithUpdateHandler:)]) {
    __weak UrView *me = self;
    hinges = [(id<UrHinges>)[c alloc] initWithUpdateHandler:^(id interaction, id update) {
      (void)interaction;
      [me hingeMoved:update];
    }];
    if (hinges) [self addInteraction:(id<UIInteraction>)hinges];
  }
  [self setNeedsUpdateConstraints];
}

+ (BOOL)requiresConstraintBasedLayout { return NSClassFromString(@"UIHingeInteraction") != nil; }

- (void)updateConstraints {
  [self readFold];
  [super updateConstraints];
}

- (void)hingeMoved:(id)update {
  int is = HINGE_NONE;
  double turned = -1;
  @try {
    id hinge = [update valueForKey:@"hinge"];          /* (nil: this window is on no screen that folds) */
    if (hinge) {
      is = (int)[[hinge valueForKey:@"status"] integerValue];
      turned = [[hinge valueForKey:@"angle"] doubleValue] * 180 / M_PI;
    }
  } @catch (NSException *e) { (void)e; }
  BOOL other = is != hingeIs;
  BOOL far = turned < 0 || hingeTurned < 0 || fabs(turned - hingeTurned) >= 1;    /* (not a hand's tremble) */
  hingeIs = is;
  if (!other && !far) return;
  hingeTurned = turned;
  if (other) {
    /* (the regions say it a moment after the hinge: read now, and once more when it has settled) */
    [self setNeedsUpdateConstraints];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(readFold) object:nil];
    [self performSelector:@selector(readFold) withObject:nil afterDelay:0.3];
    [self readFold];
  }
  [self foldChanged];
}

/* The app told: it asks for the fold then. */
- (void)foldChanged {
  UrEvent *e = push(UR_RESIZE);
  e->x = winW; e->y = winH;
}

- (NSArray *)regions:(BOOL)division {
  Class kinds = NSClassFromString(@"UIViewReservedRegionKind");
  if (!kinds || ![self respondsToSelector:@selector(reservedRegionsOfKind:options:)]) return nil;
  SEL which = division ? @selector(divisionRegionKind) : @selector(occlusionRegionKind);
  if (![kinds respondsToSelector:which]) return nil;
  id kind = division ? [(Class<UrRegionKinds>)kinds divisionRegionKind] : [(Class<UrRegionKinds>)kinds occlusionRegionKind];
  /* (1: those not in use now too -- the fold of a phone lying open) */
  return kind ? [(id<UrRegions>)self reservedRegionsOfKind:kind options:division ? 1 : 0] : nil;
}

static BOOL regionRect(id region, CGRect *r, BOOL *active) {
  @try {
    *r = [[region valueForKey:@"frame"] CGRectValue];
    *active = [[region valueForKey:@"active"] boolValue];
    return r->size.width > 0 || r->size.height > 0;
  } @catch (NSException *e) { (void)e; }
  return NO;
}

- (void)readFold {
  char fold[sizeof foldSays] = "", holes[sizeof holesSay] = "";
  for (id region in [self regions:YES]) {
    CGRect r;
    BOOL active = NO;
    if (!regionRect(region, &r, &active)) continue;
    /* (open flat by the hinge, its region still in use for a moment: flat) */
    BOOL half = active && hingeIs != HINGE_OPEN;
    /* (flat, the fold is a line: nothing keeps clear of it) */
    if (!half && r.size.width <= r.size.height) { r.origin.x += r.size.width / 2; r.size.width = 0; }
    else if (!half) { r.origin.y += r.size.height / 2; r.size.height = 0; }
    snprintf(fold, sizeof fold, "%d\t1\t%d\t%d\t%d\t%d", half ? 2 : 1, (int)lround(r.origin.x * gScale),
             (int)lround(r.origin.y * gScale), (int)lround(r.size.width * gScale), (int)lround(r.size.height * gScale));
    break;
  }
  size_t n = 0;
  for (id region in [self regions:NO]) {
    CGRect r;
    BOOL active = NO;
    if (!regionRect(region, &r, &active) || !active) continue;
    int m = snprintf(holes + n, sizeof holes - n, "%s%d\t%d\t%d\t%d", n ? "\n" : "", (int)floor(r.origin.x * gScale),
                     (int)floor(r.origin.y * gScale), (int)ceil(r.size.width * gScale), (int)ceil(r.size.height * gScale));
    if (m < 0 || n + (size_t)m >= sizeof holes) { holes[n] = 0; break; }
    n += (size_t)m;
  }
  if (!strcmp(fold, foldSays) && !strcmp(holes, holesSay)) return;
  memcpy(foldSays, fold, sizeof foldSays);
  memcpy(holesSay, holes, sizeof holesSay);
  [self foldChanged];
}

- (CGPoint)pixelOf:(UITouch *)t {
  /* An Apple Pencil: how hard, how far it leans and which way, kept for
   * the events that follow. */
  if (@available(iOS 9.1, *)) {
    if (t.type == UITouchTypePencil) {
      gPen[0] = t.maximumPossibleForce > 0 ? (float)(t.force / t.maximumPossibleForce) : 1.0f;
      gPen[1] = (float)(M_PI_2 - t.altitudeAngle);
      gPen[2] = (float)[t azimuthAngleInView:self];
      gPen[3] = 0;
    } else {
      gPen[0] = -1; gPen[1] = 0; gPen[2] = 0; gPen[3] = 0;
    }
  }
  CGPoint p = [t locationInView:self];
  return CGPointMake(p.x * gScale, p.y * gScale);
}

static int metaOf(UIKeyModifierFlags f);

/* The modifiers of a hardware keyboard held with a touch (iOS 13.4 on). */
static int touchMeta(UIEvent *event) {
  gTouchMeta = 0;
  if (@available(iOS 13.4, *)) gTouchMeta = metaOf(event.modifierFlags);
  return gTouchMeta;
}

/* (0.99.62) A second finger beside the tracked one: its press let go far away, so nothing is clicked, and the two are a
   gesture from now on. */
- (void)pinchWith:(NSSet<UITouch *> *)touches {
  if (second || !tracked || tracked.type != UITouchTypeDirect) return;
  for (UITouch *t in touches) {
    if (t == tracked || t.type != UITouchTypeDirect) continue;
    second = t;
    CGPoint a = [self pixelOf:tracked], b = [self pixelOf:t];
    pushMove(-100000, -100000);
    UrEvent *e = push(UR_UP);
    e->x = -100000; e->y = -100000;
    pushGesture(0, a, b);
    return;
  }
}

/* (one of the two lifted, or both taken by the system: the gesture over) */
- (BOOL)pinchOver:(NSSet<UITouch *> *)touches event:(UIEvent *)event {
  if (gPinchWait) {
    gPinchWait = 0;
    for (UITouch *t in event.allTouches)
      if (t.phase != UITouchPhaseEnded && t.phase != UITouchPhaseCancelled) gPinchWait = 1;
  }
  if (!second) return NO;
  if (![touches containsObject:tracked] && ![touches containsObject:second]) return YES;
  pushGesture(2, [self pixelOf:tracked], [self pixelOf:second]);
  tracked = second = nil;
  for (UITouch *t in event.allTouches)
    if (t.phase != UITouchPhaseEnded && t.phase != UITouchPhaseCancelled) gPinchWait = 1;
  return YES;
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
  if (gPinchWait) return;
  if (tracked) { [self pinchWith:touches]; return; }
  tracked = touches.anyObject;
  reshow = 1;
  CGPoint p = [self pixelOf:tracked];
  int meta = touchMeta(event);
  /* (0.99.34: a mouse's or a trackpad's click -- an indirect pointer --: a mouse's, its right
     button the right one; a finger's as before) */
  int button = 0;
  if (@available(iOS 13.4, *)) {
    if (tracked.type == UITouchTypeIndirectPointer) {
      meta |= 0x100;
      gTouchMeta |= 0x100;
      if (event.buttonMask & UIEventButtonMaskSecondary) button = 1;
    }
  }
  pushMove((int)p.x, (int)p.y);
  UrEvent *e = push(UR_DOWN);
  e->x = (int)p.x; e->y = (int)p.y; e->clicks = (int)tracked.tapCount;
  e->meta = meta;
  e->button = button;
  downButton = button;
  if (touches.count > 1) [self pinchWith:touches];      /* (two that came down at once) */
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
  if (second) {
    if ([touches containsObject:tracked] || [touches containsObject:second])
      pushGesture(1, [self pixelOf:tracked], [self pixelOf:second]);
    return;
  }
  if (!tracked || ![touches containsObject:tracked]) return;
  touchMeta(event);
  if (@available(iOS 13.4, *)) {
    if (tracked.type == UITouchTypeIndirectPointer) gTouchMeta |= 0x100;
  }
  if (@available(iOS 9.1, *)) {
    if (tracked.type == UITouchTypePencil) {
      NSArray<UITouch *> *all = [event coalescedTouchesForTouch:tracked];
      if (all.count > 0) {
        for (UITouch *t in all) {
          CGPoint q = [self pixelOf:t];
          pushPenMove((int)q.x, (int)q.y);
        }
        return;
      }
    }
  }
  CGPoint p = [self pixelOf:tracked];
  pushMove((int)p.x, (int)p.y);
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
  if ([self pinchOver:touches event:event]) return;
  if (!tracked || ![touches containsObject:tracked]) return;
  CGPoint p = [self pixelOf:tracked];
  int meta = touchMeta(event);
  if (@available(iOS 13.4, *)) {
    if (tracked.type == UITouchTypeIndirectPointer) {
      meta |= 0x100;
      gTouchMeta |= 0x100;
    }
  }
  pushMove((int)p.x, (int)p.y);
  UrEvent *e = push(UR_UP);
  e->x = (int)p.x; e->y = (int)p.y;
  e->meta = meta;
  e->button = downButton;
  tracked = nil;
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
  /* the system took the touch (Control Center, a call): let go far away,
   * so the widget under the finger is not clicked */
  if ([self pinchOver:touches event:event]) return;
  if (!tracked || ![touches containsObject:tracked]) return;
  UrEvent *e = push(UR_UP);
  e->x = -100000; e->y = -100000;
  tracked = nil;
}

/* (0.99.34) The pointer of an iPad's mouse or trackpad over the app, no button down: moves as a
   computer's (`fromMouse`), what is under it hovered; gone from the view: far away, nothing hovered. */
- (void)hovered:(UIHoverGestureRecognizer *)g API_AVAILABLE(ios(13.0)) {
  if (tracked) return;                  /* (a button down: its own moves) */
  if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
    pushMove(-100000, -100000);
    return;
  }
  CGPoint p = [g locationInView:self];
  int keep = gTouchMeta;
  if (@available(iOS 13.4, *)) gTouchMeta = metaOf(g.modifierFlags);
  gTouchMeta |= 0x100;
  pushMove((int)(p.x * gScale), (int)(p.y * gScale));
  gTouchMeta = keep;
}

/* (0.99.34) A mouse's wheel, a trackpad's two fingers: notches of the wheel, as a computer's -- a
   trackpad's points kept until they make one (a line, 16 points), up and right above 0 as ours. */
- (void)scrolled:(UIPanGestureRecognizer *)g API_AVAILABLE(ios(13.4)) {
  if (g.state == UIGestureRecognizerStateBegan) {
    panLast = CGPointZero;
    wheelX = wheelY = 0;
  }
  CGPoint t = [g translationInView:self];
  CGFloat dx = t.x - panLast.x, dy = t.y - panLast.y;
  panLast = t;
  if (dy * wheelY < 0) wheelY = 0;
  if (dx * wheelX < 0) wheelX = 0;
  wheelY += dy / 16.0;
  wheelX -= dx / 16.0;
  int ny = (int)wheelY, nx = (int)wheelX;
  wheelY -= ny;
  wheelX -= nx;
  BOOL over = g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled;
  if (over) panLast = CGPointZero;
  /* (a mouse's wheel: notches, gliding; a trackpad's fingers are followed, and the app glides on when
     they leave it: button 1) */
  BOOL pad = g.allowedScrollTypesMask == UIScrollTypeMaskContinuous;
  if (nx == 0 && ny == 0 && !(pad && (dx != 0 || dy != 0 || over))) return;
  CGPoint p = [g locationInView:self];
  pushMove((int)(p.x * gScale), (int)(p.y * gScale));
  UrEvent *e = push(UR_WHEEL);
  e->x = nx; e->y = ny;
  if (pad) {
    e->tilt = (float)(-dx * gScale);     /* (UR_WHEEL: the pad's pixels, right and up > 0) */
    e->azimuth = (float)(dy * gScale);
    e->button = over ? 1 : 0;
  }
  e->meta = metaOf(g.modifierFlags) | 0x100;
}

/* (0.99.34) The iPad's pointer as the app's cursor: a beam over text, the system's own round
   pointer for the rest. */
- (UIPointerStyle *)pointerInteraction:(UIPointerInteraction *)i styleForRegion:(UIPointerRegion *)r
    API_AVAILABLE(ios(13.4)) {
  switch (gPointerKind) {
    case 2: return [UIPointerStyle styleWithShape:[UIPointerShape beamWithPreferredLength:20 axis:UIAxisVertical]
                                   constrainedAxes:UIAxisNeither];
    default: return nil;
  }
}
- (UIPointerRegion *)pointerInteraction:(UIPointerInteraction *)i regionForRequest:(UIPointerRegionRequest *)q
                          defaultRegion:(UIPointerRegion *)d API_AVAILABLE(ios(13.4)) {
  /* (a region of its own for each cursor: the style asked again when the app's changes) */
  return [UIPointerRegion regionWithRect:self.bounds identifier:@(gPointerKind)];
}

/* UIKeyInput: the soft keyboard (and typing on a hardware one) */
- (BOOL)canBecomeFirstResponder { return YES; }
- (BOOL)hasText { return YES; }
- (UITextAutocorrectionType)autocorrectionType { return UITextAutocorrectionTypeNo; }
- (UITextAutocapitalizationType)autocapitalizationType {
  switch (kbKind >> 4) {
    case 1: return UITextAutocapitalizationTypeSentences;
    case 2: return UITextAutocapitalizationTypeWords;
    case 3: return UITextAutocapitalizationTypeAllCharacters;
    default: return UITextAutocapitalizationTypeNone;
  }
}
- (UITextSpellCheckingType)spellCheckingType { return UITextSpellCheckingTypeNo; }
/* the keyboard the field wants: digits, a phone number's, an email's, a web address's */
- (UIKeyboardType)keyboardType {
  switch (kbKind & 15) {
    case 1: return UIKeyboardTypeNumberPad;
    case 2: return UIKeyboardTypeDecimalPad;
    case 3: return UIKeyboardTypePhonePad;
    case 4: return UIKeyboardTypeEmailAddress;
    case 5: return UIKeyboardTypeURL;
    default: return UIKeyboardTypeDefault;
  }
}
- (BOOL)isSecureTextEntry { return (kbKind & 15) == 6; }
- (UIReturnKeyType)returnKeyType {
  switch (kbEnter) {
    case 1: return UIReturnKeyNext;
    case 2: return UIReturnKeyDone;
    case 3: return UIReturnKeySearch;
    case 4: return UIReturnKeyGo;
    case 5: return UIReturnKeySend;
    default: return UIReturnKeyDefault;
  }
}

static void keyPress(int code, int meta) {
  UrEvent *d = push(UR_KEYDOWN);
  d->key = code; d->meta = meta;
  UrEvent *u = push(UR_KEYUP);
  u->key = code; u->meta = meta;
}

/* ---- UITextInput: what an input method composes ---- */

static NSInteger clampIndex(NSInteger i, NSUInteger n) {
  return i < 0 ? 0 : (i > (NSInteger)n ? (NSInteger)n : i);
}

- (NSMutableString *)markedText {
  if (!marked) marked = [NSMutableString new];
  return marked;
}

/* The app told what is composed now (the box draws it at its caret). */
- (void)composeChanged {
  NSString *m = self.markedText;
  free(composeText);
  const char *u = m.UTF8String;
  composeText = strdup(u ? u : "");
  /* (its caret in characters, not UTF-16's halves of one) */
  NSUInteger at = MIN(markedSel.location, m.length);
  int chars = 0;
  for (NSUInteger i = 0; i < at; i++) {
    unichar c = [m characterAtIndex:i];
    if (!(c >= 0xDC00 && c < 0xE000)) chars++;
  }
  composeCaret = chars;
  push(UR_COMPOSE);
}

/* (the composing given up: the box's focus left, the keyboard went) */
- (void)dropComposing {
  if (self.markedText.length == 0) return;
  [self.inputDelegate textWillChange:self];
  [self.markedText setString:@""];
  markedSel = NSMakeRange(0, 0);
  [self.inputDelegate textDidChange:self];
  [self composeChanged];
}

- (NSString *)textInRange:(UITextRange *)range {
  UrTextRange *r = (UrTextRange *)range;
  NSUInteger n = self.markedText.length;
  NSInteger a = clampIndex(r.from, n), b = clampIndex(r.to, n);
  return [self.markedText substringWithRange:NSMakeRange((NSUInteger)a, (NSUInteger)(b - a))];
}

- (void)replaceRange:(UITextRange *)range withText:(NSString *)text {
  /* (the composed text is all the text the view has: what replaces it is
   * typed, as a word picked from the suggestions is) */
  [self insertText:text];
}

- (UITextRange *)selectedTextRange {
  return [UrTextRange from:(NSInteger)markedSel.location
                        to:(NSInteger)(markedSel.location + markedSel.length)];
}

- (void)setSelectedTextRange:(UITextRange *)range {
  UrTextRange *r = (UrTextRange *)range;
  NSUInteger n = self.markedText.length;
  NSInteger a = clampIndex(r.from, n), b = clampIndex(r.to, n);
  markedSel = NSMakeRange((NSUInteger)a, (NSUInteger)(b - a));
}

- (UITextRange *)markedTextRange {
  NSUInteger n = self.markedText.length;
  return n ? [UrTextRange from:0 to:(NSInteger)n] : nil;
}

- (void)setMarkedText:(NSString *)text selectedRange:(NSRange)range {
  [self.markedText setString:text ? text : @""];
  NSUInteger n = self.markedText.length;
  NSUInteger at = MIN(range.location, n);
  markedSel = NSMakeRange(at, MIN(range.length, n - at));
  [self composeChanged];
}

- (void)unmarkText {
  /* (what was composed stays: it is typed) */
  NSString *t = [self.markedText copy];
  [self.markedText setString:@""];
  markedSel = NSMakeRange(0, 0);
  [self composeChanged];
  if (t.length) [self typeText:t];
}

- (UITextPosition *)beginningOfDocument { return [UrTextPosition at:0]; }
- (UITextPosition *)endOfDocument { return [UrTextPosition at:(NSInteger)self.markedText.length]; }

- (UITextRange *)textRangeFromPosition:(UITextPosition *)a toPosition:(UITextPosition *)b {
  return [UrTextRange from:((UrTextPosition *)a).index to:((UrTextPosition *)b).index];
}

- (UITextPosition *)positionFromPosition:(UITextPosition *)p offset:(NSInteger)offset {
  NSInteger i = ((UrTextPosition *)p).index + offset;
  if (i < 0 || i > (NSInteger)self.markedText.length) return nil;
  return [UrTextPosition at:i];
}

- (UITextPosition *)positionFromPosition:(UITextPosition *)p
                             inDirection:(UITextLayoutDirection)d offset:(NSInteger)offset {
  BOOL back = d == UITextLayoutDirectionLeft || d == UITextLayoutDirectionUp;
  return [self positionFromPosition:p offset:back ? -offset : offset];
}

- (NSComparisonResult)comparePosition:(UITextPosition *)a toPosition:(UITextPosition *)b {
  NSInteger x = ((UrTextPosition *)a).index, y = ((UrTextPosition *)b).index;
  return x < y ? NSOrderedAscending : (x > y ? NSOrderedDescending : NSOrderedSame);
}

- (NSInteger)offsetFromPosition:(UITextPosition *)a toPosition:(UITextPosition *)b {
  return ((UrTextPosition *)b).index - ((UrTextPosition *)a).index;
}

- (id<UITextInputTokenizer>)tokenizer {
  if (!tok) tok = [[UITextInputStringTokenizer alloc] initWithTextInput:self];
  return tok;
}

- (UITextPosition *)positionWithinRange:(UITextRange *)range
                    farthestInDirection:(UITextLayoutDirection)d {
  BOOL back = d == UITextLayoutDirectionLeft || d == UITextLayoutDirectionUp;
  return back ? range.start : range.end;
}

- (UITextRange *)characterRangeByExtendingPosition:(UITextPosition *)p
                                       inDirection:(UITextLayoutDirection)d {
  NSInteger i = ((UrTextPosition *)p).index;
  NSUInteger n = self.markedText.length;
  BOOL back = d == UITextLayoutDirectionLeft || d == UITextLayoutDirectionUp;
  return back ? [UrTextRange from:clampIndex(i - 1, n) to:i]
              : [UrTextRange from:i to:clampIndex(i + 1, n)];
}

- (NSWritingDirection)baseWritingDirectionForPosition:(UITextPosition *)p
                                          inDirection:(UITextStorageDirection)d {
  return NSWritingDirectionNatural;
}

- (void)setBaseWritingDirection:(NSWritingDirection)d forRange:(UITextRange *)range {}

/* Where the box's caret is (uirelays_text_caret): the input method shows
 * its suggestions by it. */
- (CGRect)caretRect {
  CGFloat k = gScale > 0 ? gScale : 1;
  return CGRectMake(textCaret.x / k, textCaret.y / k, MAX(1, textCaret.w / k), MAX(1, textCaret.h / k));
}
- (CGRect)firstRectForRange:(UITextRange *)range { return [self caretRect]; }
- (CGRect)caretRectForPosition:(UITextPosition *)p { return [self caretRect]; }
- (NSArray<UITextSelectionRect *> *)selectionRectsForRange:(UITextRange *)range { return @[]; }
- (UITextPosition *)closestPositionToPoint:(CGPoint)pt { return self.endOfDocument; }
- (UITextPosition *)closestPositionToPoint:(CGPoint)pt withinRange:(UITextRange *)range {
  return range.end;
}
- (UITextRange *)characterRangeAtPoint:(CGPoint)pt {
  NSInteger n = (NSInteger)self.markedText.length;
  return [UrTextRange from:n to:n];
}

- (void)insertText:(NSString *)text {
  /* (typed, or what was composed taken: nothing is composed now) */
  if (self.markedText.length) {
    [self.markedText setString:@""];
    markedSel = NSMakeRange(0, 0);
    [self composeChanged];
  }
  [self typeText:text];
}

- (void)typeText:(NSString *)text {
  NSUInteger n = text.length;
  NSUInteger i = 0;
  while (i < n) {
    uint32_t c = [text characterAtIndex:i++];
    if (c >= 0xD800 && c < 0xDC00 && i < n) {
      uint32_t lo = [text characterAtIndex:i];
      if (lo >= 0xDC00 && lo < 0xE000) { c = 0x10000 + ((c - 0xD800) << 10) + (lo - 0xDC00); i++; }
    }
    /* (the Return key: Next moves to the next field, as Tab) */
    if (c == '\n' || c == '\r') { keyPress(kbEnter == 1 ? HID_TAB : HID_RETURN, 0); continue; }
    push(UR_KEYDOWN);              /* a key press opens the way for text */
    UrEvent *t = push(UR_TEXT);
    utf8Of(c, t->text);
  }
}

- (void)deleteBackward { keyPress(HID_BACKSPACE, 0); }

/* Cmd+V (and the edit menu) paste through UIKit, so iOS does not ask
 * "Allow Paste?" each time: the paste arrives as typed text. */
- (BOOL)canPerformAction:(SEL)action withSender:(id)sender {
  if (action == @selector(paste:)) return wantText && UIPasteboard.generalPasteboard.hasStrings;
  return [super canPerformAction:action withSender:sender];
}

- (void)paste:(id)sender {
  NSString *s = UIPasteboard.generalPasteboard.string;
  if (s.length) [self typeText:s];
}

/* Hardware keyboards: keys that edit text go through UIKeyInput while the
 * keyboard is up; the others (arrows, Esc, shortcuts...) come here. */
static int metaOf(UIKeyModifierFlags f) {
  int m = 0;
  if (f & UIKeyModifierShift) m |= META_SHIFT;
  if (f & UIKeyModifierAlternate) m |= META_ALT;
  if (f & (UIKeyModifierControl | UIKeyModifierCommand)) m |= META_CTRL;  /* Cmd+C copies */
  return m;
}

static BOOL typesText(long usage) {
  return (usage >= 4 && usage <= 39) || (usage >= 44 && usage <= 56) ||
         usage == HID_RETURN || usage == HID_BACKSPACE || usage == 43 /* Tab */;
}

- (void)pressesBegan:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)event {
  BOOL passOn = NO;
  if (@available(iOS 13.4, *)) {
    for (UIPress *p in presses) {
      UIKey *k = p.key;
      if (!k) { passOn = YES; continue; }
      int meta = metaOf(k.modifierFlags);
      long usage = (long)k.keyCode;
      /* (Option types too: @, { and the rest on many layouts) */
      if (wantText && typesText(usage) && !(meta & META_CTRL)
          && usage != 43) {
        passOn = YES;               /* UIKit calls insertText / deleteBackward */
        continue;
      }
      if (wantText && usage == 25 /* V */ && (k.modifierFlags & UIKeyModifierCommand)) {
        passOn = YES;               /* UIKit calls paste: */
        continue;
      }
      UrEvent *e = push(UR_KEYDOWN);
      e->key = (int)usage; e->meta = meta;
    }
  } else passOn = YES;
  if (passOn) [super pressesBegan:presses withEvent:event];
}

- (void)pressesEnded:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)event {
  if (@available(iOS 13.4, *)) {
    for (UIPress *p in presses) {
      if (!p.key) continue;
      UrEvent *e = push(UR_KEYUP);
      e->key = (int)p.key.keyCode; e->meta = metaOf(p.key.modifierFlags);
    }
  }
  [super pressesEnded:presses withEvent:event];
}

@end

/* ---- view controller and app delegate -------------------------------------------- */

@interface UrViewController : UIViewController
@end

@implementation UrViewController
- (void)loadView {
  noKeyboard = [[UIView alloc] initWithFrame:CGRectZero];
  gView = [[UrView alloc] initWithFrame:ourScreen().bounds];
  self.view = gView;
  gController = self;
}
- (BOOL)prefersStatusBarHidden { return fullScreenOn; }
- (UIStatusBarStyle)preferredStatusBarStyle {
  /* the app's own background is under the status bar, not the system's */
  if (@available(iOS 13.0, *))
    return lightBackground ? UIStatusBarStyleDarkContent : UIStatusBarStyleLightContent;
  return lightBackground ? UIStatusBarStyleDefault : UIStatusBarStyleLightContent;
}
- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
  return UIInterfaceOrientationMaskAll;
}
- (BOOL)prefersHomeIndicatorAutoHidden { return fullScreenOn; }
@end

/* The status bar away, the line at the foot once nothing is touched for a moment (`on`), or back. */
void uirelays_full_screen(int on) {
  if (fullScreenOn == (on != 0)) return;
  fullScreenOn = on != 0;
  [gController setNeedsStatusBarAppearanceUpdate];
  if (@available(iOS 11.0, *)) [gController setNeedsUpdateOfHomeIndicatorAutoHidden];
}

@interface UrAppDelegate : UIResponder <UIApplicationDelegate>
@property (strong, nonatomic) UIWindow *window;
@end

/* the links the app was opened with (a scheme of its own: CFBundleURLTypes), oldest first:
   taken by uirelays_take_link (retroui/device's takeLink) */
static NSMutableArray *openedLinks = nil;

/* The app's window, `w`, with its one view -- the same as before when the system made the scene
 * again --, and the app started, once. */
static void openWindow(UIWindow *w) {
  if (!gController) gController = [[UrViewController alloc] init];
  if (gWindow && gWindow != w) {
    gWindow.hidden = YES;
    gWindow.rootViewController = nil;
  }
  gWindow = w;
  w.rootViewController = gController;
  [w makeKeyAndVisible];
}

/* the files the app was opened with -- "Open in ..." in another app's share sheet (CFBundleDocumentTypes) --, each a
   copy in the app's temporary folder, oldest first: taken by uirelays_take_file (retroui/system's sharedIn) */
static NSMutableArray *openedFiles = nil;

static void keepFile(NSURL *url) {
  NSFileManager *files = NSFileManager.defaultManager;
  NSString *dir = [[NSTemporaryDirectory() stringByAppendingPathComponent:@"shared"]
                    stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
  NSString *to = [dir stringByAppendingPathComponent:url.lastPathComponent];
  BOOL lent = [url startAccessingSecurityScopedResource];
  BOOL ok = [files createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil] &&
            [files copyItemAtPath:url.path toPath:to error:nil];
  if (lent) [url stopAccessingSecurityScopedResource];
  /* (the copy iOS made for the app is the app's to take away) */
  if (ok && [url.path containsString:@"/Documents/Inbox/"]) [files removeItemAtPath:url.path error:nil];
  if (!ok) return;
  @synchronized ([UrAppDelegate class]) {
    if (openedFiles == nil) openedFiles = [[NSMutableArray alloc] init];
    [openedFiles addObject:to];
  }
}

const char *uirelays_take_file(void) {
  static char *last = NULL;
  @synchronized ([UrAppDelegate class]) {
    if (openedFiles == nil || openedFiles.count == 0) return "";
    NSString *s = openedFiles[0];
    [openedFiles removeObjectAtIndex:0];
    free(last);
    last = strdup(s.fileSystemRepresentation);
    return last;
  }
}

static void keepLink(NSURL *url) {
  if (url == nil) return;
  dirty = 1;
  if (url.isFileURL) { keepFile(url); return; }
  @synchronized ([UrAppDelegate class]) {
    if (openedLinks == nil) openedLinks = [[NSMutableArray alloc] init];
    [openedLinks addObject:url.absoluteString];
  }
}

const char *uirelays_take_link(void) {
  static char *last = NULL;
  @synchronized ([UrAppDelegate class]) {
    if (openedLinks == nil || openedLinks.count == 0) return "";
    NSString *s = openedLinks[0];
    [openedLinks removeObjectAtIndex:0];
    free(last);
    last = strdup(s.UTF8String);
    return last;
  }
}

@implementation UrAppDelegate

- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url options:(NSDictionary *)o {
  keepLink(url);
  return YES;
}

- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
  keepLink(opts[UIApplicationLaunchOptionsURLKey]);
  if ([NSBundle.mainBundle objectForInfoDictionaryKey:@"UIApplicationSceneManifest"]) {
    /* (0.99.56: the window comes with its scene, `UrSceneDelegate` -- an app built with iOS 27's SDK must have
       one --, and the app starts with it. Started by the system to check for news, no scene comes: started a
       moment after without one, its view there and in no window) */
    scenesOn = 1;
    [self performSelector:@selector(runApp) withObject:nil afterDelay:1];
    return YES;
  }
  self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
  openWindow(self.window);
  /* The app runs after this returns, inside the run loop it pumps. */
  [self performSelector:@selector(runApp) withObject:nil afterDelay:0];
  return YES;
}

- (void)runApp {
  if (launched) return;
  launched = 1;
  if (!gController) {
    gController = [[UrViewController alloc] init];
    [gController loadViewIfNeeded];
  }
  [gView becomeFirstResponder];     /* for hardware keys; no keyboard yet */
  [gView updateMetrics];
  NimMain();
  exit(0);    /* the app's window was closed */
}

/* (with scenes these are the scene's, below: UIKit calls none of the four then) */
- (void)applicationDidEnterBackground:(UIApplication *)app { push(UR_PAUSE); }
- (void)applicationWillEnterForeground:(UIApplication *)app {
  push(UR_RESUME);
  dirty = 1;
}
- (void)applicationDidBecomeActive:(UIApplication *)app { push(UR_FOCUS); }
- (void)applicationWillResignActive:(UIApplication *)app { push(UR_UNFOCUS); }
- (void)applicationWillTerminate:(UIApplication *)app { push(UR_QUIT); }

@end

/* (0.99.56) The app's one window as a scene: retroios names this class in the Info.plist
 * (UIApplicationSceneManifest). An app built with iOS 27's SDK is stopped at its start without it. */
@interface UrSceneDelegate : UIResponder <UIWindowSceneDelegate>
@property (strong, nonatomic) UIWindow *window;
@end

@implementation UrSceneDelegate {
  BOOL away;                  /* (it went to the background: the first way to the front is no return) */
}

- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session
      options:(UISceneConnectionOptions *)options {
  if (![scene isKindOfClass:[UIWindowScene class]]) return;
  for (UIOpenURLContext *c in options.URLContexts) keepLink(c.URL);
  self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
  openWindow(self.window);
  id app = UIApplication.sharedApplication.delegate;
  if (!launched && [app respondsToSelector:@selector(runApp)]) {
    /* (after this returns, inside the run loop it pumps) */
    [NSObject cancelPreviousPerformRequestsWithTarget:app selector:@selector(runApp) object:nil];
    [app performSelector:@selector(runApp) withObject:nil afterDelay:0];
  } else if (launched) {
    /* (the system let go of the scene of an app in the background, and it is opened again) */
    [gView becomeFirstResponder];
    [gView updateMetrics];
    push(UR_RESUME);
    dirty = 1;
  }
}

- (void)scene:(UIScene *)scene openURLContexts:(NSSet<UIOpenURLContext *> *)contexts {
  for (UIOpenURLContext *c in contexts) keepLink(c.URL);
}

- (void)sceneDidEnterBackground:(UIScene *)scene { away = YES; push(UR_PAUSE); }
- (void)sceneWillEnterForeground:(UIScene *)scene {
  if (!away) return;
  away = NO;
  push(UR_RESUME);
  dirty = 1;
}
- (void)sceneDidBecomeActive:(UIScene *)scene { push(UR_FOCUS); }
- (void)sceneWillResignActive:(UIScene *)scene { push(UR_UNFOCUS); }

@end

int main(int argc, char *argv[]) {
  @autoreleasepool {
    return UIApplicationMain(argc, argv, nil, NSStringFromClass([UrAppDelegate class]));
  }
}

/* ---- the uirelays_* API ------------------------------------------------------------------- */

int64_t uirelays_ticks(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return (int64_t)t.tv_sec * 1000 + t.tv_nsec / 1000000;
}

/* interruptWaitEvent, from any thread: the main run loop uirelays_wait runs stopped
 * (CFRunLoopStop may be called from any thread), the wait ended by the flag. */
static volatile int gWake = 0;

void uirelays_wake(void) {
  __atomic_store_n(&gWake, 1, __ATOMIC_SEQ_CST);
  CFRunLoopStop(CFRunLoopGetMain());
}

/* ---- the display's own beat (0.99.29) ---------------------------------------------------------
 * While something moves (a frame asked for within two refreshes), the next frame waits for the
 * display's refresh -- CADisplayLink --, not a timer: frames in step with the screen, and on a
 * ProMotion screen at its 120 Hz while they move (iOS 15 on; the Info.plist retroios writes lets an
 * iPhone go past 60), the system's own rate at rest. A press, a release, a key at once; the moves
 * wait for the refresh, one frame for all of them. RETRO_FRAME_PACING=0: a timer, as before. */
@interface RetroBeat : NSObject
- (void)tick:(CADisplayLink *)link;
@end

static CADisplayLink *gLink;
static RetroBeat *gBeatTarget;
static volatile int gBeatFired;
static int gBeatFast = -1, gBeatOff = -1;

@implementation RetroBeat
- (void)tick:(CADisplayLink *)link {
  gBeatFired = 1;
  link.paused = YES;          /* (one refresh a frame asks for: none at rest) */
}
@end

static void beatRate(int fast) {
  if (!gLink || fast == gBeatFast) return;
  gBeatFast = fast;
  if (@available(iOS 15.0, *)) {
    float top = (float)ourScreen().maximumFramesPerSecond;
    gLink.preferredFrameRateRange = fast && top > 60 ? CAFrameRateRangeMake(60, top, top)
                                                     : CAFrameRateRangeDefault;
  }
}

/* The next refresh asked for: 1 when it will come so. */
static int beatAsk(void) {
  if (gBeatOff < 0) {
    const char *p = getenv("RETRO_FRAME_PACING");
    gBeatOff = p && strcmp(p, "0") == 0;
  }
  if (gBeatOff) return 0;
  if (!gLink) {
    gBeatTarget = [RetroBeat new];
    gLink = [CADisplayLink displayLinkWithTarget:gBeatTarget selector:@selector(tick:)];
    if (!gLink) return 0;
    gLink.paused = YES;
    [gLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
  }
  beatRate(1);
  gBeatFired = 0;
  gLink.paused = NO;
  return 1;
}

static int queuedBut(int kind) {
  /* (1: something other than `kind` is queued) */
  for (int i = 0; i < qLen; i++) if (q[(qHead + i) % QN].kind != kind) return 1;
  return 0;
}

int uirelays_wait(UrEvent *out, int timeoutMs) {
  @autoreleasepool {
    int moving = timeoutMs > 0 && timeoutMs <= 34;
    int paced = moving && beatAsk();
    if (!moving) beatRate(0);
    if (!paced && pop(out)) return 1;
    /* (gWake is not cleared here: a wake that came just before this wait ends it;
     * a stale one only ends a later wait early, as waitEvent allows) */
    int64_t deadline = timeoutMs < 0 ? -1 : uirelays_ticks() + (paced ? 50 : timeoutMs);
    for (;;) {
      if (paced && (queuedBut(UR_MOVE) || gBeatFired)) {
        gBeatFired = 0;
        if (pop(out)) return 1;
        return 0;
      }
      double wait = 1.0;
      if (deadline >= 0) {
        int64_t left = deadline - uirelays_ticks();
        wait = left > 0 ? left / 1000.0 : 0;
      }
      CFRunLoopRunInMode(kCFRunLoopDefaultMode, wait, true);
      if (!paced && pop(out)) return 1;
      if (__atomic_exchange_n(&gWake, 0, __ATOMIC_SEQ_CST)) return paced ? pop(out) : 0;
      if (deadline >= 0 && uirelays_ticks() >= deadline) return pop(out);
    }
  }
}

void uirelays_wait_window(void) {
  /* the view exists once UIKit has launched; it is sized in layoutSubviews */
  while (!gView || winW == 0) CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, true);
}

void uirelays_layout(int *w, int *h, int *density, int *top, int *left, int *bottom,
                int *right) {
  *w = winW; *h = winH;
  *density = (int)(160 * gScale);   /* 2x screens: 200%, 3x: 300% */
  *top = safe.top; *left = safe.left; *bottom = safe.bottom; *right = safe.right;
}

/* (0.99.56) The app's window, for what shows a page of the system's own over it (a picker, a share). */
void *uirelays_window(void) { return (__bridge void *)gWindow; }

/* (0.99.56) What core.nim asks of a foldable: the fold, the hinge's degrees, whether there is one, the places a
 * camera covers. */
const char *uirelays_fold_info(void) { return foldSays; }
const char *uirelays_camera_holes(void) { return holesSay; }
double uirelays_hinge_angle(void) { return hingeIs == HINGE_NONE ? -1 : hingeTurned; }
int uirelays_foldable(void) { return hingeIs != HINGE_NONE || foldSays[0] != 0; }

int uirelays_blit(const uint32_t *p, int w, int h, int dx, int dy) {
  ensureShadow();
  int x0 = dx < 0 ? 0 : dx, x1 = dx + w > shW ? shW : dx + w;
  int y0 = dy < 0 ? 0 : dy, y1 = dy + h > shH ? shH : dy + h;
  if (x0 >= x1 || y0 >= y1) return 1;
  for (int y = y0; y < y1; y++)
    memcpy(framePx + (size_t)y * shW + x0, p + (size_t)(y - dy) * w + (x0 - dx),
           (size_t)(x1 - x0) * 4);
  dirty = 1;
  return 1;
}

/* Fill a rectangle of the frame, inside the clip, with a 0xAARRGGBB
 * color; one that is not opaque is blended over what is there. */
void uirelays_fill(int x, int y, int w, int h, uint32_t c) {
  ensureShadow();
  uint32_t a = c >> 24;
  if (a == 0 || w <= 0 || h <= 0) return;
  int x0 = x, y0 = y, x1 = x + w, y1 = y + h;
  if (clip.w > 0 && clip.h > 0) {
    if (x0 < clip.x) x0 = clip.x;
    if (y0 < clip.y) y0 = clip.y;
    if (x1 > clip.x + clip.w) x1 = clip.x + clip.w;
    if (y1 > clip.y + clip.h) y1 = clip.y + clip.h;
  }
  if (x0 < 0) x0 = 0;
  if (y0 < 0) y0 = 0;
  if (x1 > shW) x1 = shW;
  if (y1 > shH) y1 = shH;
  if (x0 >= x1 || y0 >= y1) return;
  for (int yy = y0; yy < y1; yy++) {
    uint32_t *dst = framePx + (size_t)yy * shW;
    for (int xx = x0; xx < x1; xx++) {
      if (a == 255) { dst[xx] = c & 0xFFFFFF; continue; }
      uint32_t d = dst[xx], r = 0;
      for (int s = 0; s <= 16; s += 8) {
        uint32_t cs = (c >> s) & 0xFF, ds = (d >> s) & 0xFF;
        r |= ((cs * a + ds * (255 - a) + 127) / 255) << s;
      }
      dst[xx] = r;
    }
  }
  dirty = 1;
}

void uirelays_refresh(void) {
  if (!dirty || !frameCtx || !gView) return;
  /* the color under the status bar decides its text color */
  uint32_t c = framePx[0];
  int light = ((c >> 16 & 0xFF) * 3 + (c >> 8 & 0xFF) * 6 + (c & 0xFF)) > 1280;
  if (light != lightBackground) {
    lightBackground = light;
    [gController setNeedsStatusBarAppearanceUpdate];
  }
  @autoreleasepool {
    CGImageRef img = CGBitmapContextCreateImage(frameCtx);   /* copy on write */
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    gView.layer.contents = (__bridge id)img;
    [CATransaction commit];
    CGImageRelease(img);
  }
  dirty = 0;
}

void uirelays_clip(int x, int y, int w, int h) { clip.x = x; clip.y = y; clip.w = w; clip.h = h; }
void uirelays_save(void) { if (clipDepth < 8) clipStack[clipDepth++] = clip; }
void uirelays_restore(void) { if (clipDepth > 0) clip = clipStack[--clipDepth]; }

/* A font is its size in pixels and how it looks: 1 << 16 bold, 1 << 17 italic (surface_driver.nim's `fontOf`). */
#define FONT_SIZE(f) ((f) & 0xFFFF)

static CTLineRef makeLine(const char *s, int n, int size, uint32_t fg) {
  CFStringRef str = CFStringCreateWithBytes(NULL, (const UInt8 *)s, n,
                                            kCFStringEncodingUTF8, false);
  if (!str) return NULL;
  CTFontRef font = CTFontCreateUIFontForLanguage(kCTFontUIFontSystem,
                                                 FONT_SIZE(size) * 10.0 / 13.0, NULL);
  CTFontSymbolicTraits look = ((size >> 16) & 1 ? kCTFontTraitBold : 0) | ((size >> 17) & 1 ? kCTFontTraitItalic : 0);
  if (look && font) {
    CTFontRef other = CTFontCreateCopyWithSymbolicTraits(font, 0, NULL, look, look);
    if (other) { CFRelease(font); font = other; }
  }
  CGFloat comp[4] = { ((fg >> 16) & 0xFF) / 255.0, ((fg >> 8) & 0xFF) / 255.0,
                      (fg & 0xFF) / 255.0, 1.0 };
  if (!rgb) rgb = CGColorSpaceCreateDeviceRGB();
  CGColorRef color = CGColorCreate(rgb, comp);
  const void *keys[] = { kCTFontAttributeName, kCTForegroundColorAttributeName };
  const void *vals[] = { font, color };
  CFDictionaryRef attrs = CFDictionaryCreate(NULL, keys, vals, 2,
      &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
  CFAttributedStringRef as = CFAttributedStringCreate(NULL, str, attrs);
  CTLineRef line = CTLineCreateWithAttributedString(as);
  CFRelease(as); CFRelease(attrs); CGColorRelease(color); CFRelease(font); CFRelease(str);
  return line;
}

static int textWidthImpl(const char *s, int n, int size) {
  CTLineRef line = makeLine(s, n, size, 0);
  if (!line) return 0;
  double w = CTLineGetTypographicBounds(line, NULL, NULL, NULL);
  CFRelease(line);
  return (int)(w + 0.99);
}

/* CoreText shapes and orders Arabic and every other script. */
static int textDrawImpl(const char *s, int n, int size, int x, int y, uint32_t fg, uint32_t bg) {
  ensureShadow();
  CTLineRef line = makeLine(s, n, size, fg);
  if (!line) return 0;
  int w = (int)(CTLineGetTypographicBounds(line, NULL, NULL, NULL) + 0.99);
  size = FONT_SIZE(size);
  int cx0 = clip.w > 0 ? clip.x : 0, cy0 = clip.h > 0 ? clip.y : 0;
  int cx1 = clip.w > 0 ? clip.x + clip.w : shW, cy1 = clip.h > 0 ? clip.y + clip.h : shH;
  if (x > cx0) cx0 = x;
  if (y > cy0) cy0 = y;
  if (x + w < cx1) cx1 = x + w;
  if (y + size < cy1) cy1 = y + size;
  if (cx0 < 0) cx0 = 0;
  if (cy0 < 0) cy0 = 0;
  if (cx1 > shW) cx1 = shW;
  if (cy1 > shH) cy1 = shH;
  if (cx0 < cx1 && cy0 < cy1) {
    int cw = cx1 - cx0, ch = cy1 - cy0;
    CGContextRef ctx = CGBitmapContextCreate(framePx + (size_t)cy0 * shW + cx0, cw, ch, 8,
        (size_t)shW * 4, rgb, kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little);
    if (ctx) {
      CGContextSetRGBFillColor(ctx, ((bg >> 16) & 0xFF) / 255.0, ((bg >> 8) & 0xFF) / 255.0,
                               (bg & 0xFF) / 255.0, 1);
      CGContextFillRect(ctx, CGRectMake(0, 0, cw, ch));
      /* CoreGraphics counts rows from the bottom */
      double baseline = (y - cy0) + size * 11.0 / 13.0;
      CGContextSetTextPosition(ctx, x - cx0, ch - baseline);
      CTLineDraw(line, ctx);
      CGContextRelease(ctx);
      dirty = 1;
    }
  }
  CFRelease(line);
  return w;
}

static char *clipboardGetImpl(int *len) {
  NSString *s = UIPasteboard.generalPasteboard.string;
  *len = 0;
  if (!s) return NULL;
  const char *u = s.UTF8String;
  size_t n = strlen(u);
  char *r = (char *)malloc(n + 1);
  memcpy(r, u, n + 1);
  *len = (int)n;
  return r;
}

static void clipboardPutImpl(const char *s, int n) {
  NSString *str = [[NSString alloc] initWithBytes:s length:n encoding:NSUTF8StringEncoding];
  if (str) UIPasteboard.generalPasteboard.string = str;
}

/* (0.99.62) HTML on the clipboard, its plain text beside it. */
static char *clipboardGetHtmlImpl(int *len) {
  *len = 0;
  NSData *d = [UIPasteboard.generalPasteboard dataForPasteboardType:@"public.html"];
  if (!d.length) return NULL;
  char *r = (char *)malloc(d.length + 1);
  if (!r) return NULL;
  memcpy(r, d.bytes, d.length);
  r[d.length] = 0;
  *len = (int)d.length;
  return r;
}

static int clipboardPutHtmlImpl(const char *h, int hn, const char *s, int n) {
  NSData *html = [NSData dataWithBytes:h length:(NSUInteger)hn], *text = [NSData dataWithBytes:s length:(NSUInteger)n];
  UIPasteboard.generalPasteboard.items = @[@{@"public.html": html, @"public.utf8-plain-text": text}];
  return 1;
}

static int openUrlImpl(const char *s, int n) {
  NSString *str = [[NSString alloc] initWithBytes:s length:n encoding:NSUTF8StringEncoding];
  NSURL *url = str ? [NSURL URLWithString:str] : nil;
  if (!url) return 0;
  [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
  return 1;
}

static const char *dataDirImpl(void) {
  static char path[1024];
  NSArray *dirs = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,
                                                      NSUserDomainMask, YES);
  NSString *d = dirs.firstObject ?: NSTemporaryDirectory();
  [NSFileManager.defaultManager createDirectoryAtPath:d withIntermediateDirectories:YES
                                           attributes:nil error:nil];
  strncpy(path, d.fileSystemRepresentation, sizeof path - 1);
  return path;
}

void uirelays_keyboard_kind(int kind, int enter) {
  if (kind == kbKind && enter == kbEnter) return;
  kbKind = kind;
  kbEnter = enter;
  if (gView && gView.isFirstResponder) {
    @autoreleasepool { [gView reloadInputViews]; }
  }
}

void uirelays_keyboard(int show) {
  if (!gView) return;
  @autoreleasepool {
    /* asked again after each tap while a field wants text: the user may
     * have hidden the keyboard with its own key */
    int tapped = reshow;
    int again = show && reshow;
    reshow = 0;
    if (show == wantText && !again) {
      /* a view put inside this one (a web view) keeps the keys it was
       * given until this view is touched */
      if (!gView.isFirstResponder && !show && (tapped || gView.subviews.count == 0))
        [gView becomeFirstResponder];
      return;
    }
    wantText = show;
    if (!show) [gView dropComposing];   /* (the box let go: what was composed with it) */
    if (gView.isFirstResponder) [gView reloadInputViews];
    else [gView becomeFirstResponder];
  }
}

/* What an input method composes now (malloc'ed UTF-8, NULL: nothing) and
 * its caret in characters: UR_COMPOSE says it changed. */
char *uirelays_compose_take(int *caret) {
  *caret = composeCaret;
  return composeText && composeText[0] ? strdup(composeText) : NULL;
}

/* The system's memory warning since asked last: 2, else 0. */
int uirelays_memory_warning(void) { int w = memWarn; memWarn = 0; return w; }

/* Where the box being typed in has its caret (pixels): an input method's
 * suggestions go by it. */
void uirelays_text_caret(int x, int y, int w, int h) {
  textCaret.x = x; textCaret.y = y; textCaret.w = w; textCaret.h = h;
}

void uirelays_finish(void) {
  /* iOS apps do not quit themselves; the app's loop ends, runApp exits. */
  finishing = 1;
}

/* ---- files and pictures ------------------------------------------------------ */

int uirelays_minimize(void) { return 0; }        /* iOS apps cannot */

/* (0.99.34) The cursor the app asks for (CursorKind's number): an iPad's pointer takes its look
   (UIPointerInteraction asked again); a phone's finger has none. */
void uirelays_pointer(int kind) {
  if (kind == gPointerKind) return;
  gPointerKind = kind;
  if (@available(iOS 13.4, *)) {
    for (id<UIInteraction> i in gView.interactions)
      if ([i isKindOfClass:UIPointerInteraction.class]) [(UIPointerInteraction *)i invalidate];
  }
}
int uirelays_has_storage(void) { return 1; }     /* the app's own sandbox */
void uirelays_ask_storage(void) {}

static int openFileImpl(const char *path, int n, int mode) {
  NSString *p = [[NSString alloc] initWithBytes:path length:n encoding:NSUTF8StringEncoding];
  if (!p || !gController) return 0;
  NSURL *url = [NSURL fileURLWithPath:p];
  /* iOS has no "open in the default app": both open and share use the
   * share sheet, which offers the apps that take this kind of file */
  UIActivityViewController *vc =
    [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
  vc.popoverPresentationController.sourceView = gView;
  vc.popoverPresentationController.sourceRect = CGRectMake(gView.bounds.size.width / 2,
                                                           gView.bounds.size.height / 2, 1, 1);
  [gController presentViewController:vc animated:YES completion:nil];
  (void)mode;
  return 1;
}

int uirelays_open_file(const char *path, int n, int mode) {
  @autoreleasepool { return openFileImpl(path, n, mode); }
}

static uint32_t *decodeImageImpl(const char *path, int n, int maxW, int maxH,
                                 int *w, int *h) {
  *w = *h = 0;
  NSString *p = [[NSString alloc] initWithBytes:path length:n encoding:NSUTF8StringEncoding];
  UIImage *img = p ? [UIImage imageWithContentsOfFile:p] : nil;
  if (!img || img.size.width <= 0 || img.size.height <= 0) return NULL;
  CGFloat sw = img.size.width * img.scale, sh = img.size.height * img.scale;
  CGFloat k = MIN(1.0, MIN(maxW / sw, maxH / sh));
  int tw = MAX(1, (int)(sw * k)), th = MAX(1, (int)(sh * k));
  uint32_t *px = (uint32_t *)calloc((size_t)tw * th, 4);
  if (!px) return NULL;
  if (!rgb) rgb = CGColorSpaceCreateDeviceRGB();
  CGContextRef ctx = CGBitmapContextCreate(px, tw, th, 8, (size_t)tw * 4, rgb,
      kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
  if (!ctx) { free(px); return NULL; }
  UIGraphicsPushContext(ctx);
  CGContextTranslateCTM(ctx, 0, th);       /* UIKit draws top down */
  CGContextScaleCTM(ctx, 1, -1);
  [img drawInRect:CGRectMake(0, 0, tw, th)];   /* applies the photo's orientation */
  UIGraphicsPopContext();
  CGContextRelease(ctx);
  for (size_t i = 0; i < (size_t)tw * th; i++) {   /* un-premultiply */
    uint32_t c = px[i], a = c >> 24;
    if (a != 0 && a != 255) {
      uint32_t r = MIN(255u, ((c >> 16) & 255) * 255 / a);
      uint32_t g2 = MIN(255u, ((c >> 8) & 255) * 255 / a);
      uint32_t b2 = MIN(255u, (c & 255) * 255 / a);
      px[i] = (a << 24) | (r << 16) | (g2 << 8) | b2;
    }
  }
  *w = tw;
  *h = th;
  return px;
}

uint32_t *uirelays_decode_image(const char *path, int n, int maxW, int maxH, int *w, int *h) {
  @autoreleasepool { return decodeImageImpl(path, n, maxW, maxH, w, h); }
}

/* Nim calls these outside any autorelease pool of UIKit's: give each one */

int uirelays_text_width(const char *s, int n, int size) {
  @autoreleasepool { return textWidthImpl(s, n, size); }
}

int uirelays_text_draw(const char *s, int n, int size, int x, int y, uint32_t fg, uint32_t bg) {
  @autoreleasepool { return textDrawImpl(s, n, size, x, y, fg, bg); }
}

char *uirelays_clipboard_get_html(int *len) {
  @autoreleasepool { return clipboardGetHtmlImpl(len); }
}

int uirelays_clipboard_put_html(const char *h, int hn, const char *s, int n) {
  @autoreleasepool { return clipboardPutHtmlImpl(h, hn, s, n); }
}

char *uirelays_clipboard_get(int *len) {
  @autoreleasepool { return clipboardGetImpl(len); }
}

void uirelays_clipboard_put(const char *s, int n) {
  @autoreleasepool { clipboardPutImpl(s, n); }
}

int uirelays_open_url(const char *s, int n) {
  @autoreleasepool { return openUrlImpl(s, n); }
}

const char *uirelays_data_dir(void) {
  @autoreleasepool { return dataDirImpl(); }
}

/* ---- screen readers: UIAccessibility (VoiceOver) ----------------------
   The program's tree (uirelays_access_update) as accessibility elements of
   the view; what VoiceOver asks (activate, a step, a value) is queued for
   the program's loop (uirelays_access_take). */

typedef struct {
  unsigned int nodeId;
  int parent, role;
  unsigned int states;
  int x, y, w, h;
  double lo, hi, now, step;
  int caret, selA, selB, pos, count, level;
  const char *name, *value, *help, *key;
  const char *actions, *testId;   /* (its own actions, a line each; what tests find it by) */
} UrAccessNode;

enum { UAX_FOCUSED = 1 << 1, UAX_DISABLED = 1 << 2, UAX_CHECKED = 1 << 3, UAX_SELECTED = 1 << 5,
       UAX_PRESSED = 1 << 10 };
enum { UAXR_WINDOW, UAXR_PANE, UAXR_GROUP, UAXR_LABEL, UAXR_BUTTON, UAXR_TOGGLE, UAXR_CHECK,
       UAXR_RADIO, UAXR_FIELD, UAXR_AREA, UAXR_PASSWORD, UAXR_COMBO, UAXR_LIST, UAXR_LISTITEM,
       UAXR_SLIDER, UAXR_SPIN, UAXR_PROGRESS, UAXR_SCROLLBAR, UAXR_MENUBAR, UAXR_MENU,
       UAXR_MENUITEM, UAXR_TOOLBAR, UAXR_STATUS, UAXR_TABLIST, UAXR_TAB, UAXR_TREE, UAXR_TREEITEM,
       UAXR_TABLE, UAXR_ROW, UAXR_CELL, UAXR_COLHEADER, UAXR_DIALOG, UAXR_LINK, UAXR_IMAGE,
       UAXR_HEADING };

typedef struct { int action; unsigned int nodeId; double num; char *text; } UrAccessAsk;
static UrAccessAsk uaxAsks[64];
static int uaxAskN = 0;
static int uaxListening = -1;          /* -1: not told yet */

static void uaxAsk(int action, unsigned int nodeId, NSString *text, double num) {
  if (uaxAskN >= 64) return;
  UrAccessAsk a = { action, nodeId, num, text ? strdup([text UTF8String]) : NULL };
  uaxAsks[uaxAskN++] = a;
  push(UR_NONE);                       /* (the program's loop goes on) */
}

int uirelays_access_take(int *action, unsigned int *nodeId, double *num, char **text) {
  int on = UIAccessibilityIsVoiceOverRunning() ? 1 : 0;
  if (on != uaxListening) {
    /* (VoiceOver came or went: the program builds its tree or not) */
    uaxListening = on;
    *action = on ? -1 : -2;
    *nodeId = 0;
    *num = 0;
    *text = NULL;
    return 1;
  }
  if (uaxAskN == 0) return 0;
  *action = uaxAsks[0].action;
  *nodeId = uaxAsks[0].nodeId;
  *num = uaxAsks[0].num;
  *text = uaxAsks[0].text;
  memmove(&uaxAsks[0], &uaxAsks[1], sizeof(UrAccessAsk) * (size_t)(uaxAskN - 1));
  uaxAskN--;
  return 1;
}

@interface UrAXElement : UIAccessibilityElement
@property unsigned int nodeId;
@property int axRole;
@property unsigned int axStates;
@property CGRect local;
@property double now;
@end

@implementation UrAXElement
- (CGRect)accessibilityFrame {
  return gView ? UIAccessibilityConvertFrameToScreenCoordinates(self.local, gView) : CGRectZero;
}
- (BOOL)accessibilityActivate {
  uaxAsk(0, self.nodeId, nil, 0);
  return YES;
}
- (void)accessibilityIncrement { uaxAsk(3, self.nodeId, nil, 0); }
- (void)accessibilityDecrement { uaxAsk(4, self.nodeId, nil, 0); }
@end

static NSMutableDictionary *uaxById = nil;
static NSArray *uaxEls = nil;

@implementation UrView (UrAccess)
- (BOOL)isAccessibilityElement { return NO; }
- (NSArray *)accessibilityElements { return uaxEls ? uaxEls : @[]; }
@end

void uirelays_access_update(const UrAccessNode *nodes, int n, int focus) {
  @autoreleasepool {
    if (!uaxById) uaxById = [NSMutableDictionary new];
    NSMutableDictionary *next = [NSMutableDictionary dictionaryWithCapacity:n];
    NSMutableArray *els = [NSMutableArray arrayWithCapacity:n];
    BOOL shape = NO;
    UrAXElement *focused = nil;
    for (int i = 1; i < n; i++) {
      const UrAccessNode *a = &nodes[i];
      if (a->role == UAXR_PANE || a->role == UAXR_GROUP || a->role == UAXR_MENUBAR ||
          a->role == UAXR_TOOLBAR || a->role == UAXR_TABLIST || a->role == UAXR_LIST) continue;
      NSNumber *key = @(a->nodeId);
      UrAXElement *e = uaxById[key];
      if (!e) {
        e = [[UrAXElement alloc] initWithAccessibilityContainer:gView];
        shape = YES;
      }
      e.nodeId = a->nodeId;
      e.axRole = a->role;
      e.axStates = a->states;
      /* (points: the program's units are the view's) */
      e.local = CGRectMake(a->x, a->y, a->w, a->h);
      e.now = a->now;
      NSString *name = a->name ? [NSString stringWithUTF8String:a->name] : @"";
      NSString *value = a->value ? [NSString stringWithUTF8String:a->value] : @"";
      e.accessibilityLabel = name;
      UIAccessibilityTraits t = UIAccessibilityTraitNone;
      switch (a->role) {
        case UAXR_BUTTON: case UAXR_TOGGLE: case UAXR_CHECK: case UAXR_RADIO: case UAXR_TAB:
        case UAXR_MENUITEM: case UAXR_MENU: case UAXR_COMBO: case UAXR_LISTITEM:
          t |= UIAccessibilityTraitButton; break;
        case UAXR_LINK: t |= UIAccessibilityTraitLink; break;
        case UAXR_IMAGE: t |= UIAccessibilityTraitImage; break;
        case UAXR_HEADING: t |= UIAccessibilityTraitHeader; break;
        case UAXR_SLIDER: case UAXR_SPIN: t |= UIAccessibilityTraitAdjustable; break;
        case UAXR_LABEL: case UAXR_STATUS: t |= UIAccessibilityTraitStaticText; break;
        default: break;
      }
      if (a->states & (UAX_SELECTED | UAX_CHECKED | UAX_PRESSED)) t |= UIAccessibilityTraitSelected;
      if (a->states & UAX_DISABLED) t |= UIAccessibilityTraitNotEnabled;
      e.accessibilityTraits = t;
      if (a->role == UAXR_FIELD || a->role == UAXR_AREA || a->role == UAXR_COMBO ||
          a->role == UAXR_SLIDER || a->role == UAXR_SPIN || a->role == UAXR_PROGRESS)
        e.accessibilityValue = value;
      else if (a->role == UAXR_CHECK || a->role == UAXR_TOGGLE)
        e.accessibilityValue = (a->states & (UAX_CHECKED | UAX_PRESSED)) ? @"1" : @"0";
      else e.accessibilityValue = nil;
      e.accessibilityHint = a->help && a->help[0] ? [NSString stringWithUTF8String:a->help] : nil;
      /* (0.99.43) what tests find it by (XCUITest's identifier), and its own actions -- VoiceOver's
         Actions rotor, swiped up or down through --, each the program's aaCustom */
      e.accessibilityIdentifier = a->testId && a->testId[0] ? [NSString stringWithUTF8String:a->testId] : nil;
      NSMutableArray *acts = nil;
      if (a->actions && a->actions[0]) {
        if (@available(iOS 13.0, *)) {
          acts = [NSMutableArray new];
          NSArray *names = [[NSString stringWithUTF8String:a->actions] componentsSeparatedByString:@"\n"];
          unsigned int nid = a->nodeId;
          for (NSUInteger k = 0; k < names.count; k++)
            [acts addObject:[[UIAccessibilityCustomAction alloc] initWithName:names[k]
                actionHandler:^BOOL(UIAccessibilityCustomAction *c) { uaxAsk(10, nid, nil, (double)k); return YES; }]];
        }
      }
      e.accessibilityCustomActions = acts;
      next[key] = e;
      [els addObject:e];
      if (i == focus) focused = e;
    }
    if (next.count != uaxById.count) shape = YES;
    uaxById = next;
    uaxEls = els;
    if (shape) UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, focused);
  }
}

/* ---- (0.99.3) the GPU renderer's OpenGL ES ------------------------------------------------------ */

/* The kit's GPU renderer draws the app with OpenGL ES (3, else 2) into a view of its own laid over
   the app's view -- a CAEAGLLayer, its framebuffer and renderbuffer --, which takes no touches
   (they stay the app's view's, with the keys and the text input). Every frame drawn by it and
   shown (presentRenderbuffer); before it, and if it fails, the CPU's frames as before. */
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#if __has_include(<OpenGLES/EAGL.h>)
#import <OpenGLES/EAGL.h>
#import <OpenGLES/ES2/gl.h>
#import <OpenGLES/ES2/glext.h>
#include <dlfcn.h>

@interface UrGLView : UIView
@end
@implementation UrGLView
+ (Class)layerClass { return [CAEAGLLayer class]; }
@end

static EAGLContext *glCtx;
static UrGLView *glView;
static GLuint glFbo, glRbo;
static int glW, glH;

void uirelays_gl_stop(void);

int uirelays_gl_ready(void) {
  if (!glCtx || !glView) return 0;
  if ([EAGLContext currentContext] != glCtx) [EAGLContext setCurrentContext:glCtx];
  int w = (int)(glView.bounds.size.width * gScale + 0.5);
  int h = (int)(glView.bounds.size.height * gScale + 0.5);
  if (w != glW || h != glH) {
    /* (the view's size: its renderbuffer made again from the layer) */
    glView.contentScaleFactor = gScale;
    glBindRenderbuffer(GL_RENDERBUFFER, glRbo);
    if (![glCtx renderbufferStorage:GL_RENDERBUFFER fromDrawable:(CAEAGLLayer *)glView.layer]) return 0;
    glBindFramebuffer(GL_FRAMEBUFFER, glFbo);
    glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, glRbo);
    if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE) return 0;
    glW = w;
    glH = h;
  }
  glBindFramebuffer(GL_FRAMEBUFFER, glFbo);
  return 1;
}

int uirelays_gl_start(void) {
  if (glCtx) return 1;
  if (!gView) return 0;
  EAGLContext *c = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES3];
  if (!c) c = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2];
  if (!c || ![EAGLContext setCurrentContext:c]) return 0;
  glCtx = c;
  glView = [[UrGLView alloc] initWithFrame:gView.bounds];
  glView.userInteractionEnabled = NO;
  glView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  glView.contentScaleFactor = gScale;
  CAEAGLLayer *l = (CAEAGLLayer *)glView.layer;
  l.opaque = YES;
  l.drawableProperties = @{ kEAGLDrawablePropertyRetainedBacking: @NO,
                            kEAGLDrawablePropertyColorFormat: kEAGLColorFormatRGBA8 };
  [gView addSubview:glView];
  glGenFramebuffers(1, &glFbo);
  glGenRenderbuffers(1, &glRbo);
  glW = glH = 0;
  if (!uirelays_gl_ready()) {
    uirelays_gl_stop();
    return 0;
  }
  return 1;
}

void uirelays_gl_stop(void) {
  if (glCtx) {
    [EAGLContext setCurrentContext:glCtx];
    if (glFbo) glDeleteFramebuffers(1, &glFbo);
    if (glRbo) glDeleteRenderbuffers(1, &glRbo);
    [EAGLContext setCurrentContext:nil];
  }
  glFbo = glRbo = 0;
  glW = glH = 0;
  [glView removeFromSuperview];
  glView = nil;
  glCtx = nil;
  dirty = 1;           /* (the CPU's frames again) */
}

int uirelays_gl_swap(void) {
  if (!glCtx) return 0;
  glBindRenderbuffer(GL_RENDERBUFFER, glRbo);
  return [glCtx presentRenderbuffer:GL_RENDERBUFFER] ? 1 : 0;
}

void *uirelays_gl_proc(const char *name) { return dlsym(RTLD_DEFAULT, name); }
#else
/* (0.99.56: an SDK without OpenGL ES, which Apple calls deprecated: Metal draws, or the CPU) */
int uirelays_gl_ready(void) { return 0; }
int uirelays_gl_start(void) { return 0; }
void uirelays_gl_stop(void) {}
int uirelays_gl_swap(void) { return 0; }
void *uirelays_gl_proc(const char *name) { (void)name; return NULL; }
#endif

/* (0.99.5) The app's view: a GPU's API that draws on it itself (Metal) lays its layer there. */
void *uirelays_main_view(void) { return (__bridge void *)gView; }
#pragma clang diagnostic pop
