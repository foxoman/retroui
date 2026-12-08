package org.retro;

import android.app.Activity;
import android.app.Application;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Canvas;
import android.graphics.PixelFormat;
import android.graphics.Rect;
import android.graphics.SurfaceTexture;
import android.graphics.drawable.ColorDrawable;
import android.graphics.drawable.GradientDrawable;
import android.app.Dialog;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.provider.Settings;
import android.util.DisplayMetrics;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.Surface;
import android.view.SurfaceHolder;
import android.view.SurfaceView;
import android.view.TextureView;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowManager;
import android.widget.FrameLayout;

/** The app's window floating over the other apps (retroui/floating's setFloatingWindow; an APK
 *  made with retroapk --overlay, the user's "Display over other apps").
 *
 *  The app draws as it always does: its native side draws into the surface its activity hands
 *  it. Here that surface is a floating window's -- the same calls Android makes
 *  (surfaceCreated, surfaceChanged, surfaceDestroyed) with the floating window's surface in
 *  place of the activity's --, and the activity goes behind the other apps. Hidden again, or
 *  the app opened from its icon, the activity's own picture comes back.
 *
 *  Its picture is `room` big (the most it will be) and the window shows `w` x `h` of it from
 *  its top left: the window grows and shrinks without a new surface, never stretched while the
 *  app draws the new size (`size`). A finger on one of the app's controls (the places the app
 *  sends with `zones`) is the app's, as a touch on its activity is (nativeTouch); anywhere else
 *  it drags the window -- a tap there, the app's too. Where the window is is kept. */
public final class RetroFloat {
  private RetroFloat() { }

  static volatile boolean shown;      // the window is up (or coming up)
  static volatile boolean ready;      // the app draws in it
  static volatile boolean pinned;     // the app floats only: opened from its icon, it floats again
  static volatile boolean clear;      // its picture shows what is behind it (see-through)
  static RetroActivity act;
  static WindowManager wm;
  static WindowManager.LayoutParams lp;
  static FrameLayout root;
  static TextureView tv;
  static Surface surface;
  static Holder holder;
  static SurfaceView ownView;
  static boolean hooked;
  // what is behind blurred by the system (Android 12 and later, `blur`): the window is then a
  // dialog's, whose window blurs behind its background -- rounded `blurCorner` --, not a bare view
  static int blurDp, blurCornerDp;
  static Dialog dlg;
  static GradientDrawable blurBack;
  static volatile boolean resumed = true;
  static int roomW, roomH;            // its picture, pixels
  static volatile int[] zone = new int[0];

  public static String call(final Activity a, String what, final String[] args) throws Exception {
    if (what.equals("can")) return can(a) ? "1" : "0";
    if (what.equals("ask")) {
      a.runOnUiThread(new Runnable() { public void run() {
        try {
          a.startActivity(new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
              Uri.parse("package:" + a.getPackageName())).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        } catch (Throwable t) {
          try {
            a.startActivity(new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
          } catch (Throwable t2) { }
        }
      }});
      return "1";
    }
    if (what.equals("show")) {
      // w h roomW roomH (dp) clear(0/1) x y (pixels; -1: as it was, else in the middle)
      if (shown || !can(a) || !(a instanceof RetroActivity)) return shown ? "1" : "0";
      final int[] v = new int[7];
      for (int i = 0; i < 7; i++) v[i] = i < args.length ? (int) Double.parseDouble(args[i]) : -1;
      shown = true;
      a.runOnUiThread(new Runnable() { public void run() {
        try {
          showNow((RetroActivity) a, v);
        } catch (Throwable t) {
          dropView();
          shown = false;
        }
      }});
      return "1";
    }
    if (what.equals("hide")) {
      final boolean front = args.length > 0 && args[0].equals("1");
      if (!shown || act == null) return "0";
      act.runOnUiThread(new Runnable() { public void run() { hideNow(front); } });
      return "1";
    }
    if (what.equals("size")) {
      // the window's size (dp) changed, its picture not
      final int w = (int) Double.parseDouble(args[0]), h = (int) Double.parseDouble(args[1]);
      if (!shown || act == null) return "0";
      act.runOnUiThread(new Runnable() { public void run() { sizeNow(w, h); } });
      return "1";
    }
    if (what.equals("blur")) {
      // radius corner (dp): what is behind blurred, from the next time it floats (at once when
      // it floats blurred now); "1" where the system blurs
      blurDp = Math.max(0, (int) Double.parseDouble(args[0]));
      blurCornerDp = args.length > 1 ? Math.max(0, (int) Double.parseDouble(args[1])) : 0;
      final Activity on = act != null ? act : a;
      on.runOnUiThread(new Runnable() { public void run() { blurNow(); } });
      return canBlur(a) ? "1" : "0";
    }
    if (what.equals("blurs")) return dlg != null && blurDp > 0 && canBlur(a) ? "1" : "0";
    if (what.equals("px")) {
      // the system's pixels of w x h dp: the part of the picture the window shows
      float d = a.getResources().getDisplayMetrics().density;
      int w = Math.round((float) Double.parseDouble(args[0]) * d);
      int h = Math.round((float) Double.parseDouble(args[1]) * d);
      return w + "\t" + h;
    }
    if (what.equals("place")) {
      // (0.99.10) x y -- the window's top left on the screen, pixels -- and the screen's w h, all
      // of it (its bars too); "" while it does not float
      if (!shown || root == null) return "";
      int[] at = new int[2];
      root.getLocationOnScreen(at);
      DisplayMetrics m = new DisplayMetrics();
      ((WindowManager) a.getSystemService(Context.WINDOW_SERVICE)).getDefaultDisplay().getRealMetrics(m);
      return at[0] + "\t" + at[1] + "\t" + m.widthPixels + "\t" + m.heightPixels;
    }
    if (what.equals("moveTo")) {
      final int x = (int) Double.parseDouble(args[0]), y = (int) Double.parseDouble(args[1]);
      if (!shown || act == null) return "0";
      act.runOnUiThread(new Runnable() { public void run() {
        if (lp == null || root == null) return;
        lp.x = x;
        lp.y = y;
        keepOnScreen();
        relayout();
      }});
      return "1";
    }
    if (what.equals("zones")) {
      String s = args.length > 0 ? args[0] : "";
      String[] parts = s.length() == 0 ? new String[0] : s.split(";");
      int[] z = new int[parts.length * 4];
      for (int i = 0; i < parts.length; i++) {
        String[] n = parts[i].split(",");
        for (int j = 0; j < 4 && j < n.length; j++) z[i * 4 + j] = Integer.parseInt(n[j].trim());
      }
      zone = z;
      return "1";
    }
    if (what.equals("state")) return ready ? "1" : "0";
    if (what.equals("front")) return resumed ? "1" : "0";
    if (what.equals("pin")) {
      pinned = args.length > 0 && args[0].equals("1");
      hook(a);
      return "1";
    }
    if (what.equals("clear")) {
      // the activity's own picture see-through (`setTransparentWindow`): its surface and its
      // window with alpha, the apps behind it shown (a translucent activity: --float-only)
      final boolean on = args.length > 0 && args[0].equals("1");
      a.runOnUiThread(new Runnable() { public void run() { clearActivity(a, on); } });
      return "1";
    }
    return null;
  }

  static boolean can(Activity a) {
    try {
      return Build.VERSION.SDK_INT < 23 || Settings.canDrawOverlays(a);
    } catch (Throwable t) {
      return false;
    }
  }

  static void clearActivity(Activity a, boolean on) {
    try {
      if (a instanceof RetroActivity && ((RetroActivity) a).surface != null) {
        SurfaceView sv = ((RetroActivity) a).surface;
        sv.getHolder().setFormat(on ? PixelFormat.TRANSLUCENT : PixelFormat.OPAQUE);
        sv.setZOrderOnTop(on);
      }
      a.getWindow().setFormat(on ? PixelFormat.TRANSLUCENT : PixelFormat.OPAQUE);
      if (on) a.getWindow().setBackgroundDrawable(new ColorDrawable(0));
      if (Build.VERSION.SDK_INT >= 30) {
        try { a.getClass().getMethod("setTranslucent", boolean.class).invoke(a, on); }
        catch (Throwable t) { }
      }
    } catch (Throwable t) { }
  }

  static void hook(Activity a) {
    if (hooked) return;
    hooked = true;
    a.getApplication().registerActivityLifecycleCallbacks(new Application.ActivityLifecycleCallbacks() {
      public void onActivityCreated(Activity x, Bundle b) { }
      public void onActivityStarted(Activity x) { }
      public void onActivityResumed(Activity x) {
        resumed = true;
        // (the app opened again: its own picture back -- or, floating only, behind again)
        if (x == act && shown && ready) {
          if (pinned) {
            final Activity back = x;
            x.getWindow().getDecorView().post(new Runnable() { public void run() {
              try { back.moveTaskToBack(true); } catch (Throwable t) { }
            }});
          } else {
            hideNow(false);
          }
        }
      }
      public void onActivityPaused(Activity x) { resumed = false; }
      public void onActivityStopped(Activity x) { }
      public void onActivitySaveInstanceState(Activity x, Bundle b) { }
      public void onActivityDestroyed(Activity x) {
        if (x == act && shown) {
          ready = false;
          shown = false;
          dropView();
        }
      }
    });
  }

  static boolean canBlur(Context c) {
    if (Build.VERSION.SDK_INT < 31) return false;
    try {
      WindowManager m = (WindowManager) c.getApplicationContext().getSystemService(Context.WINDOW_SERVICE);
      return (Boolean) m.getClass().getMethod("isCrossWindowBlurEnabled").invoke(m);
    } catch (Throwable t) {
      return false;
    }
  }

  /** The dialog's blur as asked (its radius and its corners). */
  static void blurNow() {
    if (dlg == null || act == null || Build.VERSION.SDK_INT < 31) return;
    try {
      if (blurBack != null) blurBack.setCornerRadius(dp(blurCornerDp));
      Window w = dlg.getWindow();
      w.setBackgroundDrawable(blurBack);
      w.getClass().getMethod("setBackgroundBlurRadius", int.class).invoke(w, dp(blurDp));
    } catch (Throwable t) { }
  }

  /** The window where `lp` says, its size. */
  static void relayout() {
    try {
      if (dlg != null) dlg.getWindow().setAttributes(lp);
      else if (root != null && wm != null) wm.updateViewLayout(root, lp);
    } catch (Throwable t) { }
  }

  static int dp(float v) {
    return Math.round(v * act.getResources().getDisplayMetrics().density);
  }

  static void showNow(final RetroActivity a, int[] v) {
    if (root != null) dropView();
    act = a;
    final Context app = a.getApplicationContext();
    wm = (WindowManager) app.getSystemService(Context.WINDOW_SERVICE);
    DisplayMetrics dm = app.getResources().getDisplayMetrics();
    int w = dp(v[0]), h = dp(v[1]);
    roomW = Math.max(w, v[2] > 0 ? dp(v[2]) : w);
    roomH = Math.max(h, v[3] > 0 ? dp(v[3]) : h);
    clear = v[4] == 1;
    root = new FrameLayout(app);
    root.setClipChildren(true);
    tv = new TextureView(app);
    tv.setOpaque(!clear);
    // (the picture its full size, the window a part of it from its top left)
    root.addView(tv, new FrameLayout.LayoutParams(roomW, roomH, Gravity.TOP | Gravity.LEFT));
    lp = new WindowManager.LayoutParams(w, h,
        Build.VERSION.SDK_INT >= 26 ? 2038 /* TYPE_APPLICATION_OVERLAY */
                                    : WindowManager.LayoutParams.TYPE_PHONE,
        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE |
        WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED |
        WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
        PixelFormat.TRANSLUCENT);
    lp.gravity = Gravity.TOP | Gravity.LEFT;
    SharedPreferences p = app.getSharedPreferences("retro-float", 0);
    lp.x = v[5] >= 0 ? v[5] : p.getInt("x", (dm.widthPixels - w) / 2);
    lp.y = v[6] >= 0 ? v[6] : p.getInt("y", dm.heightPixels / 8);
    keepOnScreen();
    tv.setSurfaceTextureListener(new TextureView.SurfaceTextureListener() {
      public void onSurfaceTextureAvailable(SurfaceTexture st, int sw, int sh) {
        try {
          st.setDefaultBufferSize(roomW, roomH);
          surface = new Surface(st);
          holder = new Holder(surface, roomW, roomH);
          attach();
        } catch (Throwable t) {
          hideNow(false);
        }
      }
      public void onSurfaceTextureSizeChanged(SurfaceTexture st, int sw, int sh) { }
      public boolean onSurfaceTextureDestroyed(SurfaceTexture st) {
        if (ready) {
          ready = false;
          try { if (!gone(act)) act.surfaceDestroyed(holder); } catch (Throwable t) { }
        }
        return true;
      }
      public void onSurfaceTextureUpdated(SurfaceTexture st) { }
    });
    final int slop = ViewConfiguration.get(app).getScaledTouchSlop();
    tv.setOnTouchListener(new View.OnTouchListener() {
      int mode;                       // 1: the app's, 2: the window dragged
      float downX, downY;
      int startX, startY;
      boolean moved;
      public boolean onTouch(View view, MotionEvent e) {
        int x = Math.round(e.getX()), y = Math.round(e.getY());
        switch (e.getActionMasked()) {
          case MotionEvent.ACTION_DOWN:
            mode = inZone(x, y) ? 1 : 2;
            if (mode == 1) {
              touch(0, x, y);
            } else {
              downX = e.getRawX();
              downY = e.getRawY();
              startX = lp.x;
              startY = lp.y;
              moved = false;
            }
            break;
          case MotionEvent.ACTION_MOVE:
            if (mode == 1) {
              touch(1, x, y);
            } else if (mode == 2) {
              float dx = e.getRawX() - downX, dy = e.getRawY() - downY;
              if (!moved && Math.abs(dx) + Math.abs(dy) > slop) moved = true;
              if (moved) {
                lp.x = startX + Math.round(dx);
                lp.y = startY + Math.round(dy);
                keepOnScreen();
                relayout();
              }
            }
            break;
          case MotionEvent.ACTION_UP:
          case MotionEvent.ACTION_CANCEL:
            boolean up = e.getActionMasked() == MotionEvent.ACTION_UP;
            if (mode == 1) {
              touch(up ? 2 : 3, x, y);
            } else if (mode == 2) {
              if (moved) {
                app.getSharedPreferences("retro-float", 0).edit()
                    .putInt("x", lp.x).putInt("y", lp.y).apply();
              } else if (up) {
                touch(0, x, y);           // (a tap beside the controls: the app's too)
                touch(2, x, y);
              }
            }
            mode = 0;
            break;
          default:
            break;
        }
        return true;
      }
    });
    hook(a);
    if (blurDp > 0 && canBlur(app)) {
      // (Android 12 and later, a blur asked for: the window a dialog's -- the system blurs
      // behind a window's background, rounded as it is --; else a bare view's)
      try {
        dlg = new Dialog(app, android.R.style.Theme_Translucent_NoTitleBar);
        dlg.setCancelable(false);
        dlg.setCanceledOnTouchOutside(false);
        Window dw = dlg.getWindow();
        dw.setType(lp.type);
        dw.clearFlags(WindowManager.LayoutParams.FLAG_DIM_BEHIND);
        dw.addFlags(lp.flags | WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL);
        dw.setFormat(PixelFormat.TRANSLUCENT);
        blurBack = new GradientDrawable();
        blurBack.setColor(0x01000000);       // (all but clear: an outline the blur follows)
        dlg.setContentView(root, new ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,
                                                            ViewGroup.LayoutParams.MATCH_PARENT));
        blurNow();
        WindowManager.LayoutParams at = dw.getAttributes();
        at.gravity = lp.gravity;
        at.x = lp.x;
        at.y = lp.y;
        at.width = lp.width;
        at.height = lp.height;
        at.flags = lp.flags | WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL;
        at.flags &= ~WindowManager.LayoutParams.FLAG_DIM_BEHIND;
        at.format = PixelFormat.TRANSLUCENT;
        dw.setAttributes(at);
        lp = at;
        dlg.show();
        return;
      } catch (Throwable t) {
        try { if (dlg != null) dlg.dismiss(); } catch (Throwable t2) { }
        dlg = null;
        if (root != null && root.getParent() instanceof ViewGroup)
          ((ViewGroup) root.getParent()).removeView(root);
      }
    }
    wm.addView(root, lp);
  }

  static void touch(int kind, int x, int y) {
    try { RetroActivity.nativeTouch(kind, x, y); } catch (UnsatisfiedLinkError e) { }
  }

  static boolean inZone(int x, int y) {
    int[] z = zone;
    for (int i = 0; i + 3 < z.length; i += 4)
      if (x >= z[i] && y >= z[i + 1] && x < z[i] + z[i + 2] && y < z[i + 1] + z[i + 3]) return true;
    return false;
  }

  static void sizeNow(int wDp, int hDp) {
    if (lp == null || root == null) return;
    lp.width = Math.min(roomW, dp(wDp));
    lp.height = Math.min(roomH, dp(hDp));
    keepOnScreen();
    relayout();
  }

  static void keepOnScreen() {
    DisplayMetrics dm = act.getResources().getDisplayMetrics();
    lp.x = Math.max(-lp.width / 2, Math.min(dm.widthPixels - lp.width / 2, lp.x));
    lp.y = Math.max(0, Math.min(dm.heightPixels - lp.height / 2, lp.y));
  }

  static boolean gone(Activity a) {
    return a == null || a.isDestroyed();
  }

  /** The app's picture from its activity's view to the floating window's. */
  static void attach() throws Exception {
    ownView = act.surface;
    if (ownView == null) throw new IllegalStateException("the app draws in its window's surface");
    SurfaceHolder own = ownView.getHolder();
    own.removeCallback(act);
    if (own.getSurface() != null && own.getSurface().isValid()) act.surfaceDestroyed(own);
    try {
      RetroActivity.nativeInsets(0, 0, 0, 0);
      RetroActivity.nativeSurfaceAt(0, 0);
    } catch (UnsatisfiedLinkError e) { }
    act.surfaceCreated(holder);
    act.surfaceChanged(holder, PixelFormat.RGBA_8888, roomW, roomH);
    ready = true;
    if (resumed) act.moveTaskToBack(true);
  }

  static void dropView() {
    try {
      if (dlg != null) dlg.dismiss();
      else if (root != null && wm != null) wm.removeViewImmediate(root);
    } catch (Throwable t) { }
    dlg = null;
    blurBack = null;
    try { if (surface != null) surface.release(); } catch (Throwable t) { }
    root = null;
    tv = null;
    surface = null;
    zone = new int[0];
  }

  static void hideNow(boolean front) {
    if (!shown) return;
    shown = false;
    boolean was = ready;
    ready = false;
    RetroActivity a = act;
    try { if (was && !gone(a)) a.surfaceDestroyed(holder); } catch (Throwable t) { }
    dropView();
    if (gone(a)) return;
    // the activity's own picture back, and its bars' margins
    try {
      if (was && ownView != null) {
        SurfaceHolder own = ownView.getHolder();
        own.addCallback(a);
        RetroActivity.surfaceX = -1;
        RetroActivity.surfaceY = -1;
        a.resendInsets();
        if (own.getSurface() != null && own.getSurface().isValid()) {
          a.surfaceCreated(own);
          a.surfaceChanged(own, PixelFormat.RGBA_8888, ownView.getWidth(), ownView.getHeight());
        }
      }
    } catch (Throwable t) { }
    if (front) {
      try {
        a.getApplicationContext().startActivity(new Intent(a, a.getClass())
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_REORDER_TO_FRONT |
                      Intent.FLAG_ACTIVITY_SINGLE_TOP));
      } catch (Throwable t) { }
    }
  }

  /** The floating picture's surface as a SurfaceHolder: what NativeActivity asks of it. */
  static final class Holder implements SurfaceHolder {
    final Surface s;
    final Rect frame;
    Holder(Surface s, int w, int h) { this.s = s; this.frame = new Rect(0, 0, w, h); }
    public void addCallback(Callback c) { }
    public void removeCallback(Callback c) { }
    public boolean isCreating() { return false; }
    public void setType(int type) { }
    public void setFixedSize(int w, int h) { }
    public void setSizeFromLayout() { }
    public void setFormat(int format) { }
    public void setKeepScreenOn(boolean on) { }
    public Canvas lockCanvas() { return null; }
    public Canvas lockCanvas(Rect dirty) { return null; }
    public void unlockCanvasAndPost(Canvas c) { }
    public Rect getSurfaceFrame() { return frame; }
    public Surface getSurface() { return s; }
  }
}
