package org.retro;

import android.app.Activity;
import android.os.SystemClock;
import android.view.Gravity;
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

  /** `v` (the view `key`) under the app's picture at x, y, w, h -- the picture's own pixels --,
   *  behind every other view of the window; false where it cannot be (the app drawing in the
   *  window's own surface: RETRO_WINDOW_SURFACE=1 -- the caller shows it over, as before). On the
   *  UI thread. */
  static boolean place(Activity a, String key, View v, int x, int y, int w, int h) {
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
    v.setVisibility(View.VISIBLE);
    views.put(key, v);
    places.put(key, new int[] {x, y, w, h});
    return true;
  }

  /** The view `key` hidden (kept: shown again where it is placed next). On the UI thread. */
  static void hide(String key) {
    View v = views.get(key);
    if (v != null) v.setVisibility(View.GONE);
  }

  /** The view `key` taken out of the window. On the UI thread. */
  static void remove(String key) {
    View v = views.remove(key);
    places.remove(key);
    if (v != null && v.getParent() instanceof ViewGroup) ((ViewGroup) v.getParent()).removeView(v);
  }

  public static String call(final Activity a, String what, final String[] args) throws Exception {
    if (what.equals("touch") && args.length >= 4) {
      // key, action (0 down, 1 up, 2 move, 3 cancel), x, y: the picture's pixels
      final String key = args[0];
      final int action = Integer.parseInt(args[1]);
      final int x = Integer.parseInt(args[2]), y = Integer.parseInt(args[3]);
      a.runOnUiThread(new Runnable() { public void run() {
        View v = views.get(key);
        int[] p = places.get(key);
        if (v == null || p == null || v.getVisibility() != View.VISIBLE) return;
        long now = SystemClock.uptimeMillis();
        if (action == MotionEvent.ACTION_DOWN) {
          downAt = now;
          if (v.isFocusable()) v.requestFocus();     // (a web page's box takes the keyboard)
        }
        MotionEvent e = MotionEvent.obtain(downAt, now, action, x - p[0], y - p[1], 0);
        try { v.dispatchTouchEvent(e); } catch (Throwable t) { }
        e.recycle();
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
