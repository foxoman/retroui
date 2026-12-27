package org.retro;

import android.app.Activity;
import android.graphics.PixelFormat;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowManager;
import android.widget.FrameLayout;
import java.lang.reflect.Method;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;

/** Retro packages' glue (retroui/glue): a package's Java called from Nim -- the static
 *  call(Activity, String what, String[] args) of its class --, its events posted back to the
 *  app's onGlue, and its views laid over the app's window where the app draws them
 *  (glueView), as videoView's video is. */
public final class RetroGlue {
  private static final ArrayList<String> posted = new ArrayList<String>();

  private static final class Panel {
    View view;
    FrameLayout box;
    WindowManager.LayoutParams lp;
    boolean added;
    boolean under;                     // (in the window's views behind the app's picture: RetroUnder,
                                       // 0.99 -- over it or under it, 0.99.3)
    boolean over;                      // (over the other views' pictures: 0.99.52)
  }

  /** (0.99.52) The surfaces in `v` over the window's other ones, or among them: two of one window have no
   *  order one can count on. A surface takes its place as it is made: another format has it made anew. */
  private static void order(View v, boolean over) {
    if (v instanceof android.view.SurfaceView) {
      android.view.SurfaceView s = (android.view.SurfaceView) v;
      s.setZOrderMediaOverlay(over);
      s.getHolder().setFormat(over ? PixelFormat.RGBX_8888 : PixelFormat.OPAQUE);
    } else if (v instanceof ViewGroup) {
      ViewGroup g = (ViewGroup) v;
      for (int i = 0; i < g.getChildCount(); i++) order(g.getChildAt(i), over);
    }
  }
  private static final HashMap<String, Panel> panels = new HashMap<String, Panel>();

  /** An event on `channel` for the app (its onGlue handlers, between its frames). Any thread. */
  public static void post(String channel, String event, String data) {
    synchronized (posted) {
      posted.add(channel + '\u0002' + event + '\u0002' + (data == null ? "" : data));
    }
    RetroActivity.posted();             // (0.99.16: the native side asks for it now, not every frame)
  }

  /** `view` as the view `key` the app shows with glueView(key, rect): over its window, in a
   *  panel of its own (not focusable, not touchable: the app's touches stay the app's). */
  public static void view(final Activity a, final String key, final View view) {
    a.runOnUiThread(new Runnable() { public void run() {
      Panel p = panels.get(key);
      if (p != null && p.under) RetroUnder.remove("glue:" + key);
      else if (p != null && p.added) a.getWindowManager().removeView(p.box);
      p = new Panel();
      p.view = view;
      p.box = new FrameLayout(a);
      p.box.setBackgroundColor(0xFF000000);
      p.box.addView(view, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,
          ViewGroup.LayoutParams.MATCH_PARENT, Gravity.CENTER));
      p.lp = new WindowManager.LayoutParams(WindowManager.LayoutParams.TYPE_APPLICATION_PANEL,
          WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE | WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE,
          PixelFormat.OPAQUE);
      p.lp.gravity = Gravity.TOP | Gravity.LEFT;
      p.box.setVisibility(View.GONE);
      panels.put(key, p);
    }});
  }

  /** The view `key` taken off the window and let go of (its player closed). */
  public static void forget(final Activity a, final String key) {
    a.runOnUiThread(new Runnable() { public void run() {
      Panel p = panels.remove(key);
      if (p != null && p.under) RetroUnder.remove("glue:" + key);
      else if (p != null && p.added) a.getWindowManager().removeView(p.box);
    }});
  }

  public static String call(final Activity a, String what, final String[] args) throws Exception {
    if (what.equals("call")) {
      // a package's class, from the app's own dex: call(Activity, what, args)
      Class<?> c = Class.forName(args[0], true, a.getClassLoader());
      Method m = c.getMethod("call", Activity.class, String.class, String[].class);
      Object r = m.invoke(null, a, args.length > 1 ? args[1] : "",
                          args.length > 2 ? Arrays.copyOfRange(args, 2, args.length) : new String[0]);
      return r == null ? "" : r.toString();
    }
    if (what.equals("take")) {
      synchronized (posted) {
        StringBuilder b = new StringBuilder();
        for (String e : posted) {
          if (b.length() > 0) b.append('\u0001');
          b.append(e);
        }
        posted.clear();
        return b.toString();
      }
    }
    final String key = args.length > 0 ? args[0] : "";
    if (!panels.containsKey(key)) return null;              // (no such view: "\0" for Nim)
    if (what.equals("show") && args.length >= 5) {
      final int x = Integer.parseInt(args[1]), y = Integer.parseInt(args[2]);
      final int w = Integer.parseInt(args[3]), h = Integer.parseInt(args[4]);
      final boolean under = args.length > 5 && args[5].startsWith("u");
      final boolean over = args.length > 5 && args[5].endsWith("o");
      a.runOnUiThread(new Runnable() { public void run() {
        Panel p = panels.get(key);
        if (p == null) return;
        if (over != p.over) {
          p.over = over;
          order(p.view, over);
        }
        if (RetroUnder.canPlace(a)) {
          // (in the window's views, behind the app's picture, for its whole life -- under it the
          // app draws on it, over it the app leaves its place clear: 0.99.3. The picture's
          // surface not there this moment -- a freeform window resized --: the next frame)
          if (RetroUnder.place(a, "glue:" + key, p.box, x, y, w, h, under)) p.under = true;
          return;
        }
        p.lp.x = x + RetroActivity.surfaceX;          // (the app's picture's place in the window)
        p.lp.y = y + RetroActivity.surfaceY;
        p.lp.width = Math.max(1, w);
        p.lp.height = Math.max(1, h);
        if (p.lp.token == null) p.lp.token = a.getWindow().getDecorView().getWindowToken();
        if (p.lp.token == null) return;               // (not on the screen yet: the next show)
        p.box.setVisibility(View.VISIBLE);
        if (!p.added) {
          a.getWindowManager().addView(p.box, p.lp);
          p.added = true;
        } else a.getWindowManager().updateViewLayout(p.box, p.lp);
      }});
      return "1";
    }
    if (what.equals("hide")) {
      a.runOnUiThread(new Runnable() { public void run() {
        Panel p = panels.get(key);
        if (p != null) p.box.setVisibility(View.GONE);
      }});
      return "1";
    }
    return null;
  }
}
