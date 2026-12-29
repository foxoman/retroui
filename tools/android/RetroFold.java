package org.retro;

import android.app.Activity;
import android.content.Context;
import android.graphics.Rect;
import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import android.os.Build;
import android.view.WindowInsets;
import java.lang.reflect.InvocationHandler;
import java.lang.reflect.Method;
import java.lang.reflect.Proxy;
import java.util.List;

/** (0.99.56; the fold itself 0.99.44, in RetroActivity then) A foldable: the fold across the window, how far it is
 *  open, whether the phone has one at all, its outer screen for the app -- a selfie with the good cameras --, and
 *  the places of the window a camera covers. The phone's window extensions (androidx.window.extensions, on every
 *  foldable's system) are asked by reflection: no AndroidX in the app. What changes is told to the program, which
 *  asks for it then ("fold.info" and the like: core.nim's foldState, hingeAngle, isFoldable, cameraHoles, device.nim's
 *  outerScreen). */
public final class RetroFold {
  /** "state\ttype\tx\ty\tw\th" in the window's pixels (state 1 flat, 2 half open; type 1 a fold, 2 a hinge); "" none. */
  static volatile String info = "";
  /** The places a camera covers, "x\ty\tw\th" each, a line apart. */
  static volatile String holes = "";
  static volatile boolean seen;                 // (a fold was there once: a foldable)

  private static Object layout;                 // the extensions' WindowLayoutComponent
  private static Object layoutFor, layoutTold;  // the window it watches, its listener

  private interface Told { void told(Object what); }

  /** The program told that something is new: the app's, or a keyboard's in its own process. */
  static void tell() {
    if (layoutFor instanceof android.inputmethodservice.InputMethodService) RetroIme.wake();
    else RetroActivity.posted();
  }

  /** A Consumer of the extensions' own -- or Java's: each version of them has its own -- that calls `t`. */
  private static Object consumer(Class<?> type, final Told t) {
    return Proxy.newProxyInstance(type.getClassLoader(), new Class<?>[] { type }, new InvocationHandler() {
      public Object invoke(Object proxy, Method m, Object[] args) {
        if (m.getName().equals("accept") && args != null && args.length == 1) t.told(args[0]);
        else if (m.getName().equals("hashCode")) return System.identityHashCode(proxy);
        else if (m.getName().equals("equals")) return proxy == args[0];
        else if (m.getName().equals("toString")) return "RetroFold";
        return null;
      }
    });
  }

  /** The method `name` of `o` that takes `n` things. (Of an interface where it is one's: the class behind it is
   *  the system's own and may not be public.) */
  private static Method method(Object o, String name, int n) {
    for (Class<?> c = o.getClass(); c != null; c = c.getSuperclass())
      for (Class<?> i : c.getInterfaces())
        for (Method m : i.getMethods())
          if (m.getName().equals(name) && m.getParameterTypes().length == n) return m;
    for (Method m : o.getClass().getMethods())
      if (m.getName().equals(name) && m.getParameterTypes().length == n) return m;
    return null;
  }

  private static Object ask(Object o, String name, Object... with) throws Exception {
    Method m = o == null ? null : method(o, name, with.length);
    return m == null ? null : m.invoke(o, with);
  }

  private static Object extensions() throws Exception {
    return Class.forName("androidx.window.extensions.WindowExtensionsProvider").getMethod("getWindowExtensions").invoke(null);
  }

  // ---- the fold across the window ----

  /** `c`'s window watched -- an activity, a keyboard --: each change of its fold told to the program. */
  static void watch(Context c) {
    try {
      unwatch(layoutFor);
      layout = ask(extensions(), "getWindowLayoutComponent");
      if (layout == null) return;
      Method add = null;
      for (Method m : layout.getClass().getMethods()) {
        Class<?>[] p = m.getParameterTypes();
        // (the newer one, a Context and the extensions' own Consumer, first; else an activity's)
        if (m.getName().equals("addWindowLayoutInfoListener") && p.length == 2 && p[1].isInterface()
            && p[0].isInstance(c) && (add == null || p[0] == Context.class)) add = m;
      }
      if (add == null) return;
      layoutTold = consumer(add.getParameterTypes()[1], new Told() { public void told(Object w) { changed(w); } });
      layoutFor = c;
      add.setAccessible(true);
      add.invoke(layout, c, layoutTold);
    } catch (Throwable t) {
      // (no window extensions: not a foldable -- or an old one: the window's size alone)
    }
  }

  /** `c`'s window gone: it is watched no more, and nothing keeps it. */
  static void unwatch(Object c) {
    if (c == null || c != layoutFor) return;
    try {
      for (Method m : layout.getClass().getMethods())
        if (m.getName().equals("removeWindowLayoutInfoListener") && m.getParameterTypes().length == 1
            && m.getParameterTypes()[0].isInstance(layoutTold)) {
          m.setAccessible(true);
          m.invoke(layout, layoutTold);
          break;
        }
    } catch (Throwable t) { }
    layoutFor = null;
    layoutTold = null;
  }

  static void changed(Object what) {
    String now = "";
    try {
      for (Object f : (List<?>) what.getClass().getMethod("getDisplayFeatures").invoke(what)) {
        if (!f.getClass().getName().endsWith("FoldingFeature")) continue;
        Rect b = (Rect) f.getClass().getMethod("getBounds").invoke(f);
        int state = (Integer) f.getClass().getMethod("getState").invoke(f);
        int type = (Integer) f.getClass().getMethod("getType").invoke(f);
        now = state + "\t" + type + "\t" + b.left + "\t" + b.top + "\t" + (b.right - b.left) + "\t" + (b.bottom - b.top);
        seen = true;
        break;
      }
    } catch (Throwable t) { }
    if (now.equals(info)) return;
    info = now;
    tell();
  }

  /** `s`'s place told from the picture's own corner, `x`, `y` in the window: a line's first two numbers after `skip`. */
  static String from(String s, int skip, int x, int y) {
    if (s.length() == 0 || (x == 0 && y == 0)) return s;
    StringBuilder b = new StringBuilder();
    for (String line : s.split("\n")) {
      String[] f = line.split("\t");
      f[skip] = String.valueOf(Integer.parseInt(f[skip]) - x);
      f[skip + 1] = String.valueOf(Integer.parseInt(f[skip + 1]) - y);
      if (b.length() > 0) b.append('\n');
      for (int i = 0; i < f.length; i++) b.append(i > 0 ? "\t" : "").append(f[i]);
    }
    return b.toString();
  }

  // ---- is it one at all ----

  private static int foldable = -1;

  static boolean foldable(Context c) {
    if (seen) return true;
    if (foldable < 0) {
      foldable = 0;
      try {
        // (FEATURE_SENSOR_HINGE_ANGLE, Android 11 on)
        if (c.getPackageManager().hasSystemFeature("android.hardware.sensor.hinge_angle")) foldable = 1;
        // (the sensor there and the feature not said: Android's own emulator of a foldable)
        SensorManager sm = foldable == 1 ? null : (SensorManager) c.getSystemService(Context.SENSOR_SERVICE);
        if (sm != null && sm.getDefaultSensor(36) != null) foldable = 1;
        // (what folds of it, whatever screen the window is on now: the newer extensions, level 6)
        if (foldable == 0) {
          Object can = ask(ask(extensions(), "getWindowLayoutComponent"), "getSupportedWindowFeatures");
          Object all = can == null ? null : can.getClass().getMethod("getDisplayFoldFeatures").invoke(can);
          if (all instanceof List && !((List<?>) all).isEmpty()) foldable = 1;
        }
      } catch (Throwable t) { }
    }
    return foldable == 1;
  }

  // ---- how far it is open ----

  private static SensorManager sensors;
  static volatile float angle = -1;
  private static float said = -1;
  private static final SensorEventListener hinge = new SensorEventListener() {
    public void onSensorChanged(SensorEvent e) { turned(e.values[0]); }
    public void onAccuracyChanged(Sensor s, int a) { }
  };

  static void turned(float degrees) {
    angle = degrees;
    if (Math.abs(degrees - said) < 1) return;      // (a hand's tremble: not a frame each)
    said = degrees;
    tell();
  }

  /** The hinge's sensor on, and what it says: degrees, 0 shut and 180 flat; -1 none, or nothing yet. */
  static float angleOf(Context c) {
    if (sensors != null) return angle;
    if (Build.VERSION.SDK_INT < 30) return -1;
    SensorManager sm = (SensorManager) c.getSystemService(Context.SENSOR_SERVICE);
    Sensor s = sm == null ? null : sm.getDefaultSensor(36);          // TYPE_HINGE_ANGLE
    if (s == null || !sm.registerListener(hinge, s, SensorManager.SENSOR_DELAY_UI)) return -1;
    sensors = sm;
    return angle;
  }

  /** The sensor off: nobody asks for the angle, or the app is not seen. */
  static void rest() {
    if (sensors == null) return;
    sensors.unregisterListener(hinge);
    sensors = null;
    angle = said = -1;
  }

  // ---- the outer screen ----

  private static Object areas, areaTold;           // the extensions' WindowAreaComponent, its listener
  private static volatile int area = -1, session;  // (0 none, 1 not now, 2 it can, 3 it is there -- and the session: 1, 2 on)

  /** The app on the screen outside, asked: 0 the phone cannot, 1 not now, 2 it can, 3 the app is there. */
  static int outer() {
    if (area < 0) {
      area = 0;
      try {
        areas = ask(extensions(), "getWindowAreaComponent");
        Method add = areas == null ? null : method(areas, "addRearDisplayStatusListener", 1);
        if (add != null) {
          areaTold = consumer(add.getParameterTypes()[0], new Told() {
            public void told(Object w) { area = (Integer) w; tell(); }
          });
          add.invoke(areas, areaTold);             // (said at once, and as it changes)
        }
      } catch (Throwable t) { area = 0; }
    }
    return session > 0 ? 3 : area;
  }

  /** The app moved to it (`on`), or back: the system asks the user to turn the phone over, and says when it did. */
  static boolean outer(Activity a, boolean on) {
    int now = outer();
    try {
      if (!on) {
        if (now != 3) return false;
        method(areas, "endRearDisplaySession", 0).invoke(areas);
        return true;
      }
      if (now != 2) return false;
      Method start = method(areas, "startRearDisplaySession", 2);
      start.invoke(areas, a, consumer(start.getParameterTypes()[1], new Told() {
        public void told(Object w) { session = (Integer) w; tell(); }
      }));
      return true;
    } catch (Throwable t) { return false; }
  }

  // ---- the places a camera covers ----

  /** The cutouts of the screen in the window, as its insets say them (Android 9 on). */
  static void holesOf(WindowInsets in) {
    if (Build.VERSION.SDK_INT < 28) return;
    StringBuilder b = new StringBuilder();
    try {
      Object c = WindowInsets.class.getMethod("getDisplayCutout").invoke(in);
      if (c != null)
        for (Object o : (List<?>) c.getClass().getMethod("getBoundingRects").invoke(c)) {
          Rect r = (Rect) o;
          if (r.right <= r.left || r.bottom <= r.top) continue;
          if (b.length() > 0) b.append('\n');
          b.append(r.left).append('\t').append(r.top).append('\t').append(r.right - r.left).append('\t').append(r.bottom - r.top);
        }
    } catch (Throwable t) { }
    String now = b.toString();
    if (now.equals(holes)) return;
    holes = now;
    tell();
  }

  // ---- what the program asks ----

  static String asked(Context c, String what, int x, int y) {
    if (what.equals("info")) return from(info, 2, x, y);
    if (what.equals("holes")) return from(holes, 0, x, y);
    if (what.equals("has")) return foldable(c) ? "1" : "0";
    if (what.equals("angle")) return String.valueOf(angleOf(c));
    if (what.equals("angleOff")) { rest(); return ""; }
    return null;
  }

  public static String call(final Activity a, String what, final String[] args) {
    if (what.equals("outer")) return String.valueOf(outer());
    if (what.equals("outerOn")) {
      if (outer() != (args[0].equals("1") ? 2 : 3)) return "0";
      a.runOnUiThread(new Runnable() { public void run() { outer(a, args[0].equals("1")); } });
      return "1";
    }
    return asked(a, what, Math.max(0, RetroActivity.surfaceX), Math.max(0, RetroActivity.surfaceY));
  }
}
