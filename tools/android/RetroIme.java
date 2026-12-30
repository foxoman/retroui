package org.retro;

import android.app.Activity;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.SharedPreferences;
import android.content.res.Configuration;
import android.graphics.PixelFormat;
import android.inputmethodservice.InputMethodService;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.os.UserManager;
import android.provider.Settings;
import android.text.InputType;
import android.view.HapticFeedbackConstants;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.SurfaceHolder;
import android.view.SurfaceView;
import android.view.View;
import android.view.Window;
import android.view.WindowInsets;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import android.view.inputmethod.InputMethodInfo;
import android.view.inputmethod.InputMethodManager;
import java.util.ArrayDeque;

/** (0.99.50) An app that is a keyboard (retroapk --ime, retroui/ime): the service Android binds to when the
 *  user picks it. It has a process of its own, where the app's program runs drawing in the keyboard's window
 *  -- android_ime.c stands this service in for the activity the kit's driver starts from --; opened from its
 *  icon, the same program is an ordinary app, its settings.
 *
 *  What the service hears -- the field it writes in, the caret, the fingers -- waits in a list the program
 *  takes each frame ("ime.heard"); what the program does to the field comes as "ime.commit" and the like. */
public class RetroIme extends InputMethodService implements SurfaceHolder.Callback2 {
  // (android_ime.c's)
  static native void start(Object service, Object assets, String files, int sdk);
  static native void window(Object surface);
  static native void resized();
  static native void configured();
  static native void lowMemory();
  static native void moved(String files);             // (0.99.51: the phone unlocked: the program's own folder)
  // (android_glue.c's, given as it starts)
  static native void nativeWake();
  static native void nativeTouch(int kind, int x, int y);
  static native void nativeText(String text);          // (never called here: given with the next one)
  static native void nativeInsets(int top, int left, int bottom, int right);
  static native void nativeAccess(int action, int id, String text, double num);

  static final String TOLD = ".RETRO_IME_TOLD";
  static final int MOST = 512;
  static boolean loaded;
  final Handler main = new Handler(Looper.getMainLooper());
  final ArrayDeque<String> heard = new ArrayDeque<String>();
  Pane pane;
  volatile EditorInfo field;
  int ground, under;                    // (the color behind the first picture; the system's bar under the keys)

  /** `s` put with what waits, the program woken. */
  void hear(String s) {
    synchronized (heard) {
      if (heard.size() >= MOST) heard.removeFirst();
      heard.addLast(s);
    }
    wake();
  }

  /** A finger's move: in place of its last one the program has not taken yet. */
  void hearMove(int id, String s) {
    synchronized (heard) {
      java.util.Iterator<String> i = heard.descendingIterator();
      while (i.hasNext()) {
        String was = i.next();
        if (!was.startsWith("finger\t1\t")) break;
        if (was.startsWith("finger\t1\t" + id + "\t")) {
          i.remove();
          break;
        }
      }
    }
    hear(s);
  }

  static void wake() {
    try { nativeWake(); } catch (Throwable t) { }       // (the program not started yet)
  }

  final BroadcastReceiver told = new BroadcastReceiver() {
    @Override public void onReceive(Context c, Intent i) {
      String s = i.getStringExtra("text");
      hear("told\t" + flat(s));
    }
  };

  // ---- the service's life ----

  @Override public void onCreate() {
    super.onCreate();
    if (!loaded) {
      System.loadLibrary("main");
      loaded = true;
    }
    RetroBackground.app = getApplicationContext();
    // (0.99.51, Naqra's 3: after a restart the keyboard types the phone's password, before the app's own folder
    // can be read: until then its folder is the one that always can, and it is told when the phone is unlocked)
    open = unlocked(this);
    start(this, getAssets(), (open ? this : safe(this)).getFilesDir().getPath(), Build.VERSION.SDK_INT);
    RetroFold.watch(this);                               // (0.99.56: a foldable's fold, across the keys)
    if (!open) {
      registerReceiver(opened, new IntentFilter("android.intent.action.USER_UNLOCKED"));
      if (unlocked(this)) opened.onReceive(this, null);     // (just now, before it was listened for)
    }
    IntentFilter f = new IntentFilter(getPackageName() + TOLD);
    if (Build.VERSION.SDK_INT >= 33) registerReceiver(told, f, 4);      // RECEIVER_NOT_EXPORTED
    else registerReceiver(told, f);
  }

  /** The phone was unlocked once since it started: the app's own folder and settings can be read. */
  volatile boolean open;
  static boolean unlocked(Context c) {
    if (Build.VERSION.SDK_INT < 24) return true;
    try { return ((UserManager) c.getSystemService(USER_SERVICE)).isUserUnlocked(); } catch (Throwable t) { return true; }
  }
  /** The app's storage that can be read before that. */
  static Context safe(Context c) {
    if (Build.VERSION.SDK_INT < 24) return c;
    try { return c.createDeviceProtectedStorageContext(); } catch (Throwable t) { return c; }
  }
  /** The folder both runs of the program can read at any time ("ime.files"). */
  static String common(Context c) {
    java.io.File d = new java.io.File(safe(c).getFilesDir(), "ime");
    d.mkdirs();
    return d.getPath();
  }

  final BroadcastReceiver opened = new BroadcastReceiver() {
    @Override public void onReceive(Context c, Intent i) {
      if (open) return;
      open = true;
      moved(getFilesDir().getPath());
      hear("unlocked");
    }
  };

  @Override public void onDestroy() {
    main.removeCallbacks(gone);
    main.removeCallbacks(looked);
    RetroFold.unwatch(this);
    RetroFold.rest();
    try { unregisterReceiver(told); } catch (RuntimeException e) { }
    try { unregisterReceiver(opened); } catch (RuntimeException e) { }
    super.onDestroy();
  }

  @Override public View onCreateInputView() {
    pane = new Pane(this);
    if (RetroAccess.keys != null) RetroAccess.attach(pane);       // (0.99.58: a screen reader's keys, in the new window)
    return pane;
  }

  /** (0.99.51, Naqra's 2: after a change of the screen's density on Android 16 the window sometimes had a view
   *  and no surface for it: keys that typed, and nothing seen. Looked at once, a moment after the keyboard is
   *  shown or the screen changed: none, and the view is made again -- three times at most) */
  int remade;
  final Runnable looked = new Runnable() {
    @Override public void run() {
      if (pane == null || !isInputViewShown()) return;
      SurfaceHolder h = now;
      if (h != null && h == pane.getHolder() && h.getSurface() != null && h.getSurface().isValid()) {
        remade = 0;
        return;
      }
      if (remade++ >= 3) return;
      setInputView(onCreateInputView());
      main.postDelayed(this, 700);
    }
  };
  void lookSoon() {
    main.removeCallbacks(looked);
    main.postDelayed(looked, 600);
  }

  @Override public boolean onEvaluateFullscreenMode() { return false; }

  @Override public void onConfigurationChanged(Configuration c) {
    // (0.99.52: the service's own does one thing, it makes the view again, unless `configChanges` says not to; and
    // Android 16 reads that option before it has come to it, so it is never there: not asked, from Android 12 on)
    if (Build.VERSION.SDK_INT < 31) super.onConfigurationChanged(c);
    configured();
    // (0.99.51: Android 12 on leaves the keyboard's view as it is -- retroapk's `configChanges` --: its height
    // and its colors are the service's to see to; before that it makes it again, as ever)
    if (pane != null) {
      if (now == null) pane.cover();
      pane.requestLayout();
    }
    if (field != null && night() != dark) tell(field, true);
    remade = 0;
    lookSoon();
  }

  @Override public void onTrimMemory(int level) {
    super.onTrimMemory(level);
    if (level >= TRIM_MEMORY_BACKGROUND) lowMemory();
  }

  // ---- the field ----

  /** The keyboard `t` asks for, as retroui's `KeyboardKind` counts them. */
  static int kindOf(int t) {
    int v = t & InputType.TYPE_MASK_VARIATION;
    switch (t & InputType.TYPE_MASK_CLASS) {
      case InputType.TYPE_CLASS_NUMBER:
        return (t & (InputType.TYPE_NUMBER_FLAG_DECIMAL | InputType.TYPE_NUMBER_FLAG_SIGNED)) != 0 ? 2 : 1;
      case InputType.TYPE_CLASS_DATETIME: return 1;
      case InputType.TYPE_CLASS_PHONE: return 3;
      case InputType.TYPE_CLASS_TEXT:
        if (v == InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS || v == InputType.TYPE_TEXT_VARIATION_WEB_EMAIL_ADDRESS) return 4;
        if (v == InputType.TYPE_TEXT_VARIATION_URI) return 5;
        if (v == InputType.TYPE_TEXT_VARIATION_PASSWORD || v == InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD) return 6;
        if (v == InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD) return 7;
        return 0;
    }
    return 7;                             // (no kind at all: a terminal)
  }

  static boolean secretOf(int t) {
    int k = kindOf(t);
    return k == 6 || k == 7 && (t & InputType.TYPE_MASK_CLASS) != 0
        || (t & InputType.TYPE_MASK_CLASS) == InputType.TYPE_CLASS_NUMBER
           && (t & InputType.TYPE_MASK_VARIATION) == InputType.TYPE_NUMBER_VARIATION_PASSWORD;
  }

  /** What the Enter key does there, as `KeyboardEnter` counts them. */
  static int enterOf(int options) {
    if ((options & EditorInfo.IME_FLAG_NO_ENTER_ACTION) != 0) return 0;
    switch (options & EditorInfo.IME_MASK_ACTION) {
      case EditorInfo.IME_ACTION_NEXT: return 1;
      case EditorInfo.IME_ACTION_DONE: return 2;
      case EditorInfo.IME_ACTION_SEARCH: return 3;
      case EditorInfo.IME_ACTION_GO: return 4;
      case EditorInfo.IME_ACTION_SEND: return 5;
    }
    return 0;
  }

  static int capsOf(int t) {
    if ((t & InputType.TYPE_MASK_CLASS) != InputType.TYPE_CLASS_TEXT) return 1;
    if ((t & InputType.TYPE_TEXT_FLAG_CAP_CHARACTERS) != 0) return 4;
    if ((t & InputType.TYPE_TEXT_FLAG_CAP_WORDS) != 0) return 3;
    if ((t & InputType.TYPE_TEXT_FLAG_CAP_SENTENCES) != 0) return 2;
    return 1;
  }

  static String flat(CharSequence s) {
    return s == null ? "" : s.toString().replace('\t', ' ').replace('\u0001', ' ');
  }

  @Override public void onStartInputView(EditorInfo info, boolean again) {
    super.onStartInputView(info, again);
    field = info;
    main.removeCallbacks(gone);           // (from one field to the next: not hidden)
    tell(info, again);
    if (now == null) lookSoon();
  }

  boolean dark;                           // (as the program was told last)
  void tell(EditorInfo info, boolean again) {
    dark = night();
    int t = info.inputType;
    int flags = ((t & InputType.TYPE_MASK_CLASS) == InputType.TYPE_CLASS_TEXT
                 && (t & InputType.TYPE_TEXT_FLAG_MULTI_LINE) != 0 ? 1 : 0)
        | (secretOf(t) ? 2 : 0)
        | ((info.imeOptions & 0x1000000) != 0 ? 4 : 0)          // IME_FLAG_NO_PERSONALIZED_LEARNING
        | ((t & InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS) != 0 ? 8 : 0)
        | (again ? 16 : 0) | (dark ? 32 : 0)
        | ((t & InputType.TYPE_MASK_CLASS) == InputType.TYPE_CLASS_TEXT                       // (0.99.54, Naqra's)
           && (t & InputType.TYPE_MASK_VARIATION) == InputType.TYPE_TEXT_VARIATION_PERSON_NAME ? 64 : 0);
    hear("field\t" + kindOf(t) + "\t" + enterOf(info.imeOptions) + "\t" + capsOf(t) + "\t" + flags + "\t"
         + info.initialSelStart + "\t" + info.initialSelEnd + "\t" + flat(info.packageName) + "\t" + flat(info.hintText));
  }

  @Override public void onFinishInputView(boolean finishing) {
    super.onFinishInputView(finishing);
    // (0.99.51, Naqra's 5: said only when no other field follows at once -- between two boxes of a code the
    // finger already on the next key was let go of)
    main.removeCallbacks(gone);
    main.postDelayed(gone, 60);
  }
  final Runnable gone = new Runnable() {
    @Override public void run() { hear("hidden"); }
  };

  @Override public void onUpdateSelection(int os, int oe, int ns, int ne, int cs, int ce) {
    super.onUpdateSelection(os, oe, ns, ne, cs, ce);
    hear("caret\t" + ns + "\t" + ne);
  }

  boolean night() {
    return (getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES;
  }

  // ---- the window ----

  /** (0.99.51: kept where it can be read before the phone is unlocked; what 0.99.50 kept, moved there once) */
  SharedPreferences kept() {
    Context c = safe(this);
    if (c != this && open && !movedOver) {
      movedOver = true;
      try { c.moveSharedPreferencesFrom(this, "retro.ime"); } catch (Throwable t) { }
    }
    return c.getSharedPreferences("retro.ime", MODE_PRIVATE);
  }
  boolean movedOver;

  /** The keyboard's height, dp: what the program asked (`setImeHeight`), else a hand's. */
  int heightDp() {
    Configuration c = getResources().getConfiguration();
    boolean wide = c.orientation == Configuration.ORIENTATION_LANDSCAPE;
    int asked = kept().getInt(wide ? "wide" : "tall", 0);
    int h = c.screenHeightDp;
    if (asked <= 0) asked = wide ? Math.min(h / 2, 260) : Math.min(h * 36 / 100, c.smallestScreenWidthDp >= 600 ? 380 : 290);
    return Math.max(80, Math.min(asked, h * 3 / 4));
  }

  final class Pane extends SurfaceView {
    int down = -1;                          // (the finger the program's pointer follows)

    Pane(Context c) {
      super(c);
      getHolder().setFormat(PixelFormat.RGBX_8888);
      getHolder().addCallback(RetroIme.this);
      setHapticFeedbackEnabled(true);
      cover();
    }

    /** The keyboard's own color over the empty window, until its first picture is there. */
    void cover() { setBackgroundColor(ground != 0 ? ground : night() ? 0xFF202124 : 0xFFE4E6EA); }

    @Override protected void onMeasure(int ws, int hs) {
      setMeasuredDimension(MeasureSpec.getSize(ws),
                           Math.round(heightDp() * getResources().getDisplayMetrics().density) + under);
    }

    /** (Android 15 on: the keyboard's window reaches under the system's bar) */
    @Override public WindowInsets onApplyWindowInsets(WindowInsets in) {
      int b = Build.VERSION.SDK_INT >= 35 ? in.getSystemWindowInsetBottom() : 0;
      if (b != under) {
        under = b;
        try { nativeInsets(0, 0, b, 0); } catch (Throwable t) { }
        requestLayout();
      }
      return super.onApplyWindowInsets(in);
    }

    void finger(int kind, MotionEvent e, int i) {
      int id = i < 0 ? -1 : e.getPointerId(i);
      String s = "finger\t" + kind + "\t" + id + "\t" + (i < 0 ? 0 : (int) e.getX(i)) + "\t"
          + (i < 0 ? 0 : (int) e.getY(i)) + "\t" + e.getEventTime();
      if (kind == 1) hearMove(id, s);
      else hear(s);
    }

    /** (0.99.58) A finger that explores the keys (TalkBack): the one it is on is said. */
    @Override protected boolean dispatchHoverEvent(MotionEvent e) {
      return RetroAccess.keys != null && RetroAccess.nodes.length > 1 && RetroAccess.hover(e) || super.dispatchHoverEvent(e);
    }

    /** Every finger told ("finger": 0 down, 1 moved, 2 up, 3 all let go of), and one of them the program's
     *  pointer, so that a page of ordinary buttons is a keyboard: the next finger down lets the one before
     *  go -- a letter is typed as fast as two thumbs overlap. */
    @Override public boolean onTouchEvent(MotionEvent e) {
      int i = e.getActionIndex(), id = e.getPointerId(i);
      int x = (int) e.getX(i), y = (int) e.getY(i);
      switch (e.getActionMasked()) {
        case MotionEvent.ACTION_DOWN:
        case MotionEvent.ACTION_POINTER_DOWN:
          finger(0, e, i);
          if (down >= 0) {
            int k = e.findPointerIndex(down);
            if (k >= 0) nativeTouch(2, (int) e.getX(k), (int) e.getY(k));
          }
          down = id;
          nativeTouch(0, x, y);
          break;
        case MotionEvent.ACTION_MOVE:
          for (int k = 0; k < e.getPointerCount(); k++) {
            finger(1, e, k);
            if (e.getPointerId(k) == down) nativeTouch(1, (int) e.getX(k), (int) e.getY(k));
          }
          break;
        case MotionEvent.ACTION_UP:
        case MotionEvent.ACTION_POINTER_UP:
          finger(2, e, i);
          if (id == down) {
            nativeTouch(2, x, y);
            down = -1;
          }
          break;
        case MotionEvent.ACTION_CANCEL:
          finger(3, e, -1);
          if (down >= 0) nativeTouch(3, 0, 0);
          down = -1;
      }
      return true;
    }
  }

  /** (0.99.58) A key pressed by a screen reader: a finger comes down there and is lifted -- or held a while --, told
   *  as a real one's is. */
  void tap(final int x, final int y, boolean hold) {
    hear("finger\t0\t" + READER + "\t" + x + "\t" + y + "\t" + SystemClock.uptimeMillis());
    nativeTouch(0, x, y);
    main.postDelayed(new Runnable() {
      @Override public void run() {
        hear("finger\t2\t" + READER + "\t" + x + "\t" + y + "\t" + SystemClock.uptimeMillis());
        nativeTouch(2, x, y);
      }
    }, hold ? 700 : 20);
  }
  static final int READER = 31;           // (no hand has so many fingers)

  /** (the window drawn in: a turned phone makes the keyboard's view again, and may take the old one down
   *  after the new one is up) */
  SurfaceHolder now;

  @Override public void surfaceCreated(SurfaceHolder h) {
    now = h;
    window(h.getSurface());
  }
  @Override public void surfaceChanged(SurfaceHolder h, int f, int w, int hh) { resized(); }
  @Override public void surfaceDestroyed(SurfaceHolder h) {
    if (h != now) return;
    now = null;
    window(null);
    if (pane != null) pane.cover();
  }
  @Override public void surfaceRedrawNeeded(SurfaceHolder h) { resized(); }

  /** The window shown with its first picture in it -- or after a moment without. */
  final java.util.ArrayList<Runnable> waiting = new java.util.ArrayList<Runnable>();
  final Runnable shown = new Runnable() {
    @Override public void run() {
      main.removeCallbacks(this);
      Runnable[] all = waiting.toArray(new Runnable[0]);
      waiting.clear();
      for (Runnable r : all) r.run();
    }
  };
  @Override public void surfaceRedrawNeededAsync(SurfaceHolder h, Runnable done) {
    waiting.add(done);
    main.postDelayed(shown, 400);
    hear("draw");
    resized();
  }

  // ---- what the program asks (its thread) ----

  static byte[] bytes(String s) {
    try { return s.getBytes("UTF-8"); } catch (java.io.UnsupportedEncodingException e) { return new byte[0]; }
  }

  public byte[] uirelaysCall(final String name, final String arg) {
    try {
      if (name.startsWith("fold.")) return bytes(fold(name.substring(5)));      // (0.99.56)
      if (name.startsWith("access.")) {                                         // (0.99.58)
        String r = RetroAccess.ofKeys(this, name.substring(7), arg);
        return r == null ? null : bytes(r);
      }
      if (!name.startsWith("ime.")) return RetroBackground.uirelaysCall(name, arg);
      String r = asked(name.substring(4), arg);
      return r == null ? null : bytes(r);
    } catch (Throwable t) { return null; }
  }

  /** (0.99.56) What RetroFold says, for the keys: the fold where it goes across them -- a foldable held as a book,
   *  a keyboard's halves apart --; none where it lies over them, a phone held as a laptop. */
  String fold(String what) {
    int[] at = new int[2];
    if (pane != null) pane.getLocationOnScreen(at);
    String r = RetroFold.asked(this, what, at[0], at[1]);
    if (r == null || r.length() == 0 || pane == null || !what.equals("info")) return r == null ? "" : r;
    String[] f = r.split("\t");
    int x = Integer.parseInt(f[2]), y = Integer.parseInt(f[3]), w = Integer.parseInt(f[4]), h = Integer.parseInt(f[5]);
    int y1 = Math.min(pane.getHeight(), y + h);
    y = Math.max(0, y);
    if (x + w < 0 || x > pane.getWidth() || y1 <= y) return "";
    return f[0] + "\t" + f[1] + "\t" + x + "\t" + y + "\t" + w + "\t" + (y1 - y);
  }

  String asked(final String what, final String arg) {
    if (what.equals("is")) return "1";
    if (what.equals("files")) return common(this);
    if (what.equals("open")) return open ? "1" : "0";
    if (what.equals("heard")) {
      synchronized (heard) {
        if (heard.isEmpty()) return "";
        StringBuilder b = new StringBuilder();
        for (String s : heard) {
          if (b.length() > 0) b.append('\u0001');
          b.append(s);
        }
        heard.clear();
        return b.toString();
      }
    }
    InputConnection c = getCurrentInputConnection();
    if (what.equals("commit")) return c != null && c.commitText(arg, 1) ? "1" : "0";
    if (what.equals("compose")) return c != null && c.setComposingText(arg, 1) ? "1" : "0";
    if (what.equals("settle")) return c != null && c.finishComposingText() ? "1" : "0";
    if (what.equals("replace")) {
      // (the letters before the caret taken back, after it too, and others in their place, at once)
      String[] a = arg.split("\t", 3);
      if (c == null) return "0";
      c.beginBatchEdit();
      c.deleteSurroundingText(Integer.parseInt(a[0]), Integer.parseInt(a[1]));
      if (a[2].length() > 0) c.commitText(a[2], 1);
      c.endBatchEdit();
      return "1";
    }
    if (what.equals("key")) {
      String[] a = arg.split("\t");
      for (int n = Integer.parseInt(a[1]); n > 0; n--) sendDownUpKeyEvents(Integer.parseInt(a[0]));
      return "1";
    }
    if (what.equals("enter")) {
      EditorInfo f = field;
      int o = f == null ? 0 : f.imeOptions, act = o & EditorInfo.IME_MASK_ACTION;
      if (c != null && f != null && f.actionLabel != null && f.actionId != 0) c.performEditorAction(f.actionId);
      else if (c != null && (o & EditorInfo.IME_FLAG_NO_ENTER_ACTION) == 0 && act != EditorInfo.IME_ACTION_NONE
               && act != EditorInfo.IME_ACTION_UNSPECIFIED) c.performEditorAction(act);
      else sendDownUpKeyEvents(KeyEvent.KEYCODE_ENTER);
      return "1";
    }
    if (what.equals("before") || what.equals("after") || what.equals("chosen")) {
      if (c == null) return null;
      CharSequence s = what.equals("chosen") ? c.getSelectedText(0)
          : what.equals("before") ? c.getTextBeforeCursor(Integer.parseInt(arg), 0)
          : c.getTextAfterCursor(Integer.parseInt(arg), 0);
      return s == null ? null : s.toString();
    }
    if (what.equals("caps")) {
      EditorInfo f = field;
      return c != null && f != null && f.inputType != 0 && c.getCursorCapsMode(f.inputType) != 0 ? "1" : "0";
    }
    if (what.equals("select")) {
      String[] a = arg.split("\t");
      return c != null && c.setSelection(Integer.parseInt(a[0]), Integer.parseInt(a[1])) ? "1" : "0";
    }
    main.post(new Runnable() { public void run() { try { onMain(what, arg); } catch (Throwable t) { } } });
    return "1";
  }

  void onMain(String what, String arg) {
    if (what.equals("drawn")) {
      if (pane != null) pane.setBackground(null);
      shown.run();
    } else if (what.equals("hide")) requestHideSelf(0);
    else if (what.equals("choose")) ((InputMethodManager) getSystemService(INPUT_METHOD_SERVICE)).showInputMethodPicker();
    else if (what.equals("next")) {
      if (Build.VERSION.SDK_INT >= 28) switchToNextInputMethod(false);
      else ((InputMethodManager) getSystemService(INPUT_METHOD_SERVICE)).showInputMethodPicker();
    } else if (what.equals("tap")) {
      if (pane != null) pane.performHapticFeedback(arg.equals("long") ? HapticFeedbackConstants.LONG_PRESS
                                                                      : HapticFeedbackConstants.KEYBOARD_TAP);
    } else if (what.equals("height")) {
      String[] a = arg.split("\t");
      kept().edit().putInt("tall", Integer.parseInt(a[0])).putInt("wide", Integer.parseInt(a[1])).apply();
      if (pane != null) pane.requestLayout();
    } else if (what.equals("app")) {
      Intent i = getPackageManager().getLaunchIntentForPackage(getPackageName());
      if (i != null) startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
      requestHideSelf(0);
    } else if (what.equals("ground")) {
      ground = 0xFF000000 | Integer.parseInt(arg, 16);
      Window w = getWindow().getWindow();
      if (w == null) return;
      boolean dark = ((ground >> 16) & 255) * 3 + ((ground >> 8) & 255) * 6 + (ground & 255) < 1280;
      w.setNavigationBarColor(Build.VERSION.SDK_INT >= 26 || dark ? ground : 0xFF000000);
      if (Build.VERSION.SDK_INT >= 26) {
        View d = w.getDecorView();
        int f = d.getSystemUiVisibility();
        d.setSystemUiVisibility(dark ? f & ~View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR : f | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
      }
    }
  }

  // (what the glue looks for in an activity, and a keyboard has none of)
  void keyboard(boolean on) { }
  void keyboardKind(int kind, int enter) { }
  boolean isChangingConfigurations() { return false; }

  // ---- the app's side: its settings page, opened from the icon (retroui/ime) ----

  public static String call(final Activity a, String what, String[] args) {
    final InputMethodManager imm = (InputMethodManager) a.getSystemService(Context.INPUT_METHOD_SERVICE);
    if (what.equals("is")) return "0";
    if (what.equals("files")) return common(a);
    if (what.equals("open")) return "1";
    if (what.equals("state")) {
      // (0 not turned on in the system's list, 1 turned on, 2 the one in use)
      String me = a.getPackageName();
      String now = Settings.Secure.getString(a.getContentResolver(), Settings.Secure.DEFAULT_INPUT_METHOD);
      if (now != null && now.startsWith(me + "/")) return "2";
      for (InputMethodInfo i : imm.getEnabledInputMethodList()) if (i.getPackageName().equals(me)) return "1";
      return "0";
    }
    if (what.equals("list")) {
      a.startActivity(new Intent(Settings.ACTION_INPUT_METHOD_SETTINGS));
      return "1";
    }
    if (what.equals("choose")) {
      a.runOnUiThread(new Runnable() { public void run() { imm.showInputMethodPicker(); } });
      return "1";
    }
    if (what.equals("tell")) {
      a.sendBroadcast(new Intent(a.getPackageName() + TOLD).setPackage(a.getPackageName()).putExtra("text", args[0]));
      return "1";
    }
    return null;
  }
}
