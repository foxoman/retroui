package org.retro.gecko;

import android.content.Context;
import android.os.Build;
import android.os.SystemClock;
import android.view.Display;
import android.view.InputDevice;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.PointerIcon;
import android.view.SurfaceHolder;
import android.view.SurfaceView;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import android.widget.FrameLayout;
import org.mozilla.geckoview.GeckoDisplay;

/** What a page is drawn on: GeckoDisplay into a surface, the touches, the wheel, the keys and the
 *  keyboard on the screen to its session. The kit lays it out (glueView), over the app's drawing or
 *  under it, and Android hands it its touches past the app (0.99.52). It is a view that holds
 *  another -- the surface --, as GeckoView's own is: the engine tells a screen reader of the page
 *  through it as such a one, and stopped an app whose view was a plain one.
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net */
final class GeckoPage extends FrameLayout implements SurfaceHolder.Callback {
  final RetroGecko.Tab tab;
  final SurfaceView picture;
  GeckoDisplay display;
  boolean drawn;                               // (it has a surface)
  float atX, atY;                              // (where it was last pressed)
  long atTime;
  private int w, h;

  GeckoPage(Context c, RetroGecko.Tab t) {
    super(c);
    tab = t;
    picture = new SurfaceView(c);
    picture.getHolder().addCallback(this);
    addView(picture, new LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT));
    setFocusable(true);
    setFocusableInTouchMode(true);
    setDescendantFocusability(FOCUS_BLOCK_DESCENDANTS);
  }

  void take(GeckoDisplay d) {
    display = d;
    if (drawn) give(picture.getHolder());
  }

  GeckoDisplay let() {
    GeckoDisplay d = display;
    if (d != null && drawn) d.surfaceDestroyed();
    display = null;
    return d;
  }

  private void give(SurfaceHolder s) {
    if (display == null || w <= 0 || h <= 0) return;
    display.surfaceChanged(new GeckoDisplay.SurfaceInfo.Builder(s.getSurface()).size(w, h).build());
    if (bar > 0) {
      display.setDynamicToolbarMaxHeight(bar);
      display.setVerticalClipping(-down);
    }
    origin();
  }

  // ---- a bar of the app's over the page's foot (`geckoFootBar`, 0.99.52: Qaws') ----
  // The page is laid out once, as high as its place: the bar lies over its foot and goes down as one reads on. The
  // engine knows of it -- what a page fixes to its own foot stands on the bar, and goes with it.
  private int bar, down;                       // (its height, how much of it is down: the screen's pixels)
  private int lastY, sum;                      // (where the page is scrolled to, how far it went one way)
  private boolean away;

  void foot(int b, int d) {
    boolean other = b != bar;
    bar = b;
    down = d;
    if (other || d == 0) { away = false; sum = 0; }
    else if (d >= b) away = true;
    if (display == null) return;
    if (other) display.setDynamicToolbarMaxHeight(b);
    display.setVerticalClipping(-d);
  }

  void scrolled(int y) {
    int d = y - lastY;
    lastY = y;
    if (bar <= 0 || d == 0) return;
    float k = bar / 56f;                       // (the bar is 56 of Android's points high, about)
    if ((d > 0) != (sum > 0)) sum = 0;
    sum += d;
    if (!away && sum > 40 * k && y > bar) turn(true);
    else if (away && (sum < -24 * k || y <= 2)) turn(false);
  }

  /** (another page begins: from its top, the bar there) */
  void top() {
    lastY = 0;
    sum = 0;
    if (away) turn(false);
  }

  private void turn(boolean off) {
    away = off;
    sum = 0;
    RetroGecko.post("foot", RetroGecko.j("k", tab.key, "on", !off));
  }

  private void origin() {
    if (display == null) return;
    int[] at = new int[2];
    getLocationOnScreen(at);
    display.screenOriginChanged(at[0], at[1]);
  }

  @Override public void surfaceCreated(SurfaceHolder s) { }
  @Override public void surfaceChanged(SurfaceHolder s, int format, int width, int height) {
    w = width;
    h = height;
    drawn = true;
    rate(s);
    give(s);
  }
  @Override public void surfaceDestroyed(SurfaceHolder s) {
    drawn = false;
    if (display != null) display.surfaceDestroyed();
  }

  /** (the screen's fastest rate asked for the page's surface: many tablets keep to 60 pictures a
   *  second for one that says nothing) */
  private void rate(SurfaceHolder s) {
    if (Build.VERSION.SDK_INT < 30) return;
    try {
      Display d = getDisplay();
      if (d == null) return;
      Display.Mode now = d.getMode();
      float best = now.getRefreshRate();
      for (Display.Mode m : d.getSupportedModes())
        if (m.getPhysicalWidth() == now.getPhysicalWidth() && m.getPhysicalHeight() == now.getPhysicalHeight())
          best = Math.max(best, m.getRefreshRate());
      if (best > 61) s.getSurface().setFrameRate(best, android.view.Surface.FRAME_RATE_COMPATIBILITY_DEFAULT);
    } catch (Throwable x) { }
  }

  @Override protected void onLayout(boolean changed, int l, int t, int r, int b) {
    super.onLayout(changed, l, t, r, b);
    origin();
  }

  @Override protected void onFocusChanged(boolean on, int dir, android.graphics.Rect from) {
    super.onFocusChanged(on, dir, from);
    focus(on);
  }

  /** The page told that it has the keys, or not -- not while a list or a date of its own is up: the
   *  engine takes those away from a page that has lost them, before the person has answered. */
  void focus(boolean on) {
    if (tab.session == null || (!on && tab.holds > 0)) return;
    tab.session.setFocused(on);
  }

  @Override public boolean onTouchEvent(MotionEvent e) {
    if (tab.session == null) return false;
    if (e.getActionMasked() == MotionEvent.ACTION_DOWN) {
      requestUnbufferedDispatch(e);            // (each move as the screen feels it, not once a frame)
      if (!isFocused()) requestFocus();
      atX = e.getX();
      atY = e.getY();
      atTime = SystemClock.uptimeMillis();
    }
    if (e.getToolType(0) == MotionEvent.TOOL_TYPE_MOUSE) tab.session.getPanZoomController().onMouseEvent(e);
    else tab.session.getPanZoomController().onTouchEvent(e);
    return true;
  }
  @Override public boolean onInterceptTouchEvent(MotionEvent e) { return true; }

  @Override public boolean onGenericMotionEvent(MotionEvent e) {
    if (tab.session == null) return false;
    tab.session.getPanZoomController().onMotionEvent(e);
    return true;
  }
  @Override public boolean onInterceptHoverEvent(MotionEvent e) { return true; }     // (its surface has nothing to say)
  @Override public boolean onHoverEvent(MotionEvent e) {
    if (tab.session == null) return false;
    if (tab.read && e.getToolType(0) == MotionEvent.TOOL_TYPE_FINGER) {
      // (0.99.57: a screen reader's finger exploring: the engine says what of the page is under it. It takes a touch
      // screen's alone, by its exact name; one that takes a pen too has another)
      MotionEvent m = MotionEvent.obtain(e);
      m.setSource(InputDevice.SOURCE_TOUCHSCREEN);
      boolean said = tab.session.getAccessibility().onMotionEvent(m);
      m.recycle();
      if (said) return true;
    }
    tab.session.getPanZoomController().onMotionEvent(e);
    return true;
  }
  private PointerIcon icon;
  void icon(PointerIcon i) {
    icon = i;
    setPointerIcon(i);
  }
  @Override public PointerIcon onResolvePointerIcon(MotionEvent e, int i) {
    return icon != null ? icon : super.onResolvePointerIcon(e, i);
  }

  @Override public boolean onKeyPreIme(int code, KeyEvent e) {
    return tab.session != null && tab.session.getTextInput().onKeyPreIme(code, e);
  }
  @Override public boolean onKeyDown(int code, KeyEvent e) {
    int k = RetroGecko.appKey(code, e);        // (0.99.33: the app's shortcuts, not the page's)
    if (k >= 0) {
      if (e.getRepeatCount() == 0) RetroGecko.note(tab, "K" + k);
      return true;
    }
    return tab.session != null && tab.session.getTextInput().onKeyDown(code, e);
  }
  @Override public boolean onKeyUp(int code, KeyEvent e) {
    if (RetroGecko.appKey(code, e) >= 0) return true;
    return tab.session != null && tab.session.getTextInput().onKeyUp(code, e);
  }
  @Override public boolean onKeyLongPress(int code, KeyEvent e) {
    return tab.session != null && tab.session.getTextInput().onKeyLongPress(code, e);
  }
  @Override public boolean onKeyMultiple(int code, int n, KeyEvent e) {
    return tab.session != null && tab.session.getTextInput().onKeyMultiple(code, n, e);
  }
  @Override public boolean onCheckIsTextEditor() { return tab.session != null; }
  @Override public InputConnection onCreateInputConnection(EditorInfo out) {
    return tab.session == null ? null : tab.session.getTextInput().onCreateInputConnection(out);
  }
}
