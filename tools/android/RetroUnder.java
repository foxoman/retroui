package org.retro;

import android.app.Activity;
import android.os.SystemClock;
import android.view.Gravity;
import android.view.InputDevice;
import android.view.MotionEvent;
import android.view.SurfaceView;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import java.util.HashMap;

/** Views under the app's picture (0.99): a video, a web page, a view of the app's own (glueView)
 *  laid in the window's own views beneath the app's picture -- which is then in front of the
 *  window, see-through where the app draws a hole (`hole`, `underView`) -- so the app draws its
 *  own controls, a caption, a card on them. A press that no control of the app takes there comes
 *  here (`under.touch`) and goes to the view, the gesture's moves and its end after it. */
final class RetroUnder {
  static final HashMap<String, View> views = new HashMap<String, View>();
  static final HashMap<String, int[]> places = new HashMap<String, int[]>();
  private static long downAt;

  /** The app's picture in front of the window's views from now on (once: kept for the
   *  activity's life -- its surface made again in front, see-through). On the UI thread. */
  static void pictureOver(Activity a) {
    if (a instanceof RetroActivity) ((RetroActivity) a).pictureOver(true);
  }

  /** (0.99.3) The app draws in a surface view of its own, so a view can be laid under its picture
   *  (0.99.31: always; a moment without the surface -- a freeform window resized -- is not a
   *  reason against it). */
  static boolean canPlace(Activity a) {
    // (0.99.42: and its picture in a view of its own -- made in onCreate, before any view is
    // placed: none, it never will be, and a view placed here was never shown -- a page never
    // loaded. The window's own panels then, as an activity not the kit's)
    return a instanceof RetroActivity && ((RetroActivity) a).surface != null;
  }

  /** `v` (the view `key`) under the app's picture at x, y, w, h -- the picture's own pixels --,
   *  behind every other view of the window; false where it cannot be (not the kit's activity, or
   *  its surface not made yet). On the
   *  UI thread. (0.99.3) A view over the app's drawing is laid here too -- the app leaves its
   *  place clear over all it draws but its menus and dialogs --: one parent for its whole life,
   *  over or under only how the app draws round it. (0.99.57: a screen reader reads it either way,
   *  after the app's controls: `RetroAccess.ownViews`.) */
  static boolean place(Activity a, String key, View v, int x, int y, int w, int h, boolean under) {
    if (!(a instanceof RetroActivity) || ((RetroActivity) a).surface == null) return false;
    pictureOver(a);
    ViewGroup content = (ViewGroup) a.findViewById(android.R.id.content);
    if (content == null) return false;
    int ox = 0, oy = 0;
    if (a instanceof RetroActivity) {
      SurfaceView sv = ((RetroActivity) a).surface;
      if (sv != null && sv.getParent() == content) {
        ox = sv.getLeft();
        oy = sv.getTop();
      }
    }
    FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(Math.max(1, w), Math.max(1, h));
    lp.gravity = Gravity.TOP | Gravity.LEFT;
    lp.leftMargin = ox + x;
    lp.topMargin = oy + y;
    if (v.getParent() != content) {
      if (v.getParent() instanceof ViewGroup) ((ViewGroup) v.getParent()).removeView(v);
      content.addView(v, 0, lp);                   // (first: behind the app's picture and all)
    } else {
      FrameLayout.LayoutParams was = (FrameLayout.LayoutParams) v.getLayoutParams();
      if (was == null || was.width != lp.width || was.height != lp.height ||
          was.leftMargin != lp.leftMargin || was.topMargin != lp.topMargin) v.setLayoutParams(lp);
    }
    int[] was = places.put(key, new int[] {x, y, w, h});
    boolean came = views.put(key, v) != v || v.getVisibility() != View.VISIBLE || was == null || was[0] != x ||
        was[1] != y || was[2] != w || was[3] != h;
    v.setVisibility(View.VISIBLE);
    if (came) RetroAccess.viewsChanged();
    return true;
  }

  /** The view `key` hidden (kept: shown again where it is placed next). On the UI thread. */
  static void hide(String key) {
    View v = views.get(key);
    if (v == null || v.getVisibility() == View.GONE) return;
    v.setVisibility(View.GONE);
    RetroAccess.viewsChanged();
  }

  /** The view `key` taken out of the window. On the UI thread. */
  static void remove(String key) {
    View v = views.remove(key);
    places.remove(key);
    if (v != null && v.getParent() instanceof ViewGroup) ((ViewGroup) v.getParent()).removeView(v);
    if (v != null) RetroAccess.viewsChanged();
  }

  public static String call(final Activity a, String what, final String[] args) throws Exception {
    if (what.equals("touch") && args.length >= 4) {
      // key, action (0 down, 1 up, 2 move, 3 cancel; 5 a second finger down, 6 one up), x, y
      // [, x2, y2: two fingers -- 0.99.1]: the picture's pixels
      final String key = args[0];
      final int action = Integer.parseInt(args[1]);
      final int x = Integer.parseInt(args[2]), y = Integer.parseInt(args[3]);
      final boolean two = args.length >= 6;
      final int x2 = two ? Integer.parseInt(args[4]) : 0, y2 = two ? Integer.parseInt(args[5]) : 0;
      a.runOnUiThread(new Runnable() { public void run() {
        View v = views.get(key);
        int[] p = places.get(key);
        if (v == null || p == null || v.getVisibility() != View.VISIBLE) return;
        long now = SystemClock.uptimeMillis();
        if (action == MotionEvent.ACTION_DOWN) {
          downAt = now;
          if (v.isFocusable()) v.requestFocus();     // (a web page's box takes the keyboard)
        }
        // (0.99.40: one finger as two are -- a finger's, said so: the short obtain's pointer is of
        // no known tool, and Android 11's and 15's WebViews took no tap from it)
        int n = two ? 2 : 1;
        MotionEvent.PointerProperties[] pp = new MotionEvent.PointerProperties[n];
        MotionEvent.PointerCoords[] pc = new MotionEvent.PointerCoords[n];
        for (int i = 0; i < n; i++) {
          pp[i] = new MotionEvent.PointerProperties();
          pp[i].id = i;
          pp[i].toolType = MotionEvent.TOOL_TYPE_FINGER;
          pc[i] = new MotionEvent.PointerCoords();
          pc[i].x = (i == 0 ? x : x2) - p[0];
          pc[i].y = (i == 0 ? y : y2) - p[1];
          pc[i].pressure = 1;
          pc[i].size = 1;
        }
        int act = two && (action == 5 || action == 6) ? action | (1 << 8) : action;  // (the second's)
        MotionEvent e = MotionEvent.obtain(downAt, now, act, n, pp, pc, 0, 0, 1, 1, 0, 0,
                                           InputDevice.SOURCE_TOUCHSCREEN, 0);
        try { v.dispatchTouchEvent(e); } catch (Throwable t) { }
        e.recycle();
      }});
      return "1";
    }
    if (what.equals("focus")) {
      // (0.99.1) the keyboard to the view `key` -- its keys come to it past the app's picture --,
      // or back to the app ("")
      final String key = args.length > 0 ? args[0] : "";
      a.runOnUiThread(new Runnable() { public void run() {
        View v = views.get(key);
        if (v != null && v.getVisibility() == View.VISIBLE) {
          // (0.99.36: to the view in it that takes the keys first -- a page's own, not the box round
          // it, which took the focus from the page: Android 16's audit, "the letters typed did not
          // reach the page")
          if (v instanceof ViewGroup)
            ((ViewGroup) v).setDescendantFocusability(ViewGroup.FOCUS_AFTER_DESCENDANTS);
          v.setFocusable(true);
          v.setFocusableInTouchMode(true);
          v.requestFocus();
        } else {
          View f = a.getCurrentFocus();
          if (f != null && views.containsValue(f)) f.clearFocus();
          for (View w : views.values()) if (w.hasFocus()) w.clearFocus();
        }
      }});
      return "1";
    }
    if (what.equals("over")) {
      a.runOnUiThread(new Runnable() { public void run() { pictureOver(a); }});
      return "1";
    }
    return null;
  }
}
