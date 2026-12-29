package org.retro;

import android.content.pm.PackageManager;
import android.graphics.Rect;
import android.hardware.SensorManager;
import android.view.DisplayCutout;
import android.view.WindowInsets;
import androidx.window.extensions.Phone;
import androidx.window.extensions.WindowExtensionsProvider;
import androidx.window.extensions.layout.FoldingFeature;
import androidx.window.extensions.layout.SupportedWindowFeatures;

/** (0.99.56) A foldable that is folded and opened: what RetroFold tells the program of it. */
public final class CheckFold {
  static int passed;

  static void check(boolean ok, String what) {
    if (!ok) throw new AssertionError(what);
    passed++;
    System.out.println("  ok   " + what);
  }

  static String ask(RetroActivity a, String what, String... with) {
    return RetroFold.call(a, what, with.length == 0 ? new String[] { "" } : with);
  }

  public static void main(String[] args) {
    Phone p = WindowExtensionsProvider.one;
    RetroActivity a = new RetroActivity();
    check(ask(a, "has").equals("0") && ask(a, "info").equals("") && ask(a, "angle").equals("-1.0"), "a phone that does not fold");
    RetroFold.watch(a);
    check(p.told.size() == 1 && p.told.containsValue(a), "its window watched, by the extensions' own way");
    int posts = RetroActivity.posts;
    p.fold();
    check(RetroActivity.posts == posts, "nothing new: the program not woken");
    p.fold(new FoldingFeature(new Rect(1000, 0, 1040, 2208), 2, 2));
    check(ask(a, "info").equals("2\t2\t1000\t0\t40\t2208") && RetroActivity.posts == posts + 1, "half open as a book: the hinge, the program woken");
    p.fold(new FoldingFeature(new Rect(1000, 0, 1040, 2208), 2, 2));
    check(RetroActivity.posts == posts + 1, "... once");
    check(ask(a, "has").equals("1"), "a phone that folds");
    RetroActivity.surfaceX = 10;
    RetroActivity.surfaceY = 60;
    check(ask(a, "info").equals("2\t2\t990\t-60\t40\t2208"), "a free window with a title bar: from the picture's own corner");
    RetroActivity.surfaceX = RetroActivity.surfaceY = 0;
    p.fold(new FoldingFeature(new Rect(0, 1104, 1840, 1104), 1, 1));
    check(ask(a, "info").equals("1\t1\t0\t1104\t1840\t0"), "flat, turned a quarter: the fold a line across");
    p.fold();
    check(ask(a, "info").equals(""), "shut: the window on the outer screen, no fold in it");

    // the window made again, and gone
    RetroActivity b = new RetroActivity();
    RetroFold.watch(b);
    check(p.told.size() == 1 && p.told.containsValue(b), "the window made again: the old one let go");
    RetroFold.unwatch(a);
    check(p.told.size() == 1, "... its end no end of the new one's");
    RetroFold.unwatch(b);
    check(p.told.isEmpty(), "the window gone: nothing keeps it");

    // the hinge
    SensorManager.hinge = true;
    posts = RetroActivity.posts;
    check(ask(a, "angle").equals("90.0") && SensorManager.on != null, "the hinge's sensor on when it is asked: 90 degrees");
    posts = RetroActivity.posts;
    SensorManager.turn(90.4f);
    check(RetroActivity.posts == posts && ask(a, "angle").equals("90.4"), "a tremble wakes nobody");
    SensorManager.turn(120);
    check(RetroActivity.posts == posts + 1 && ask(a, "angle").equals("120.0"), "opened further: the program woken");
    ask(a, "angleOff");
    check(SensorManager.on == null, "not asked any more: off");

    // the outer screen
    check(ask(a, "outer").equals("2"), "the outer screen can be had");
    p.status.accept(1);
    check(ask(a, "outer").equals("1") && ask(a, "outerOn", "1").equals("0"), "... not now, shut: not started");
    p.status.accept(2);
    check(ask(a, "outerOn", "0").equals("0"), "not there: nothing to end");
    check(ask(a, "outerOn", "1").equals("1") && ask(a, "outer").equals("3"), "the app on it");
    check(ask(a, "outerOn", "0").equals("1") && p.stopped == 1 && ask(a, "outer").equals("2"), "... and back");

    // the camera's place
    WindowInsets in = new WindowInsets();
    RetroFold.holesOf(in);
    check(ask(a, "holes").equals(""), "no cutout");
    in.cutout = new DisplayCutout(new Rect(0, 0, 0, 0), new Rect(500, 0, 580, 90), new Rect(0, 0, 0, 0));
    posts = RetroActivity.posts;
    RetroFold.holesOf(in);
    check(ask(a, "holes").equals("500\t0\t80\t90") && RetroActivity.posts == posts + 1, "a camera's hole at the top");
    in.cutout = new DisplayCutout(new Rect(500, 0, 580, 90), new Rect(0, 900, 60, 1000));
    RetroFold.holesOf(in);
    check(ask(a, "holes").equals("500\t0\t80\t90\n0\t900\t60\t100"), "two of them");

    // what else says it folds, and phones without the extensions
    RetroFold.seen = false;
    check(ask(a, "has").equals("0"), "said once, before the window had the fold");
    SensorManager.hinge = true;
    PackageManager.has = "android.hardware.sensor.hinge_angle";
    check(RetroFoldAgain.has(a), "the hinge's sensor says it folds");
    PackageManager.has = "";
    check(RetroFoldAgain.has(a), "... the sensor alone, where the feature is not said");
    SensorManager.hinge = false;
    SupportedWindowFeatures.all.add("a fold");
    check(RetroFoldAgain.has(a), "... or the screens' features, shut too");
    SupportedWindowFeatures.all.clear();
    WindowExtensionsProvider.one = null;
    check(!RetroFoldAgain.has(a), "no extensions: it does not");
    RetroFold.watch(a);
    check(ask(a, "holes").length() > 0, "... and nothing fails");
    System.out.println("android_input: " + passed + " checks of a fold passed");
  }

  /** (asked anew: the answer is kept, as a phone does not change) */
  static final class RetroFoldAgain {
    static boolean has(RetroActivity a) {
      try {
        java.lang.reflect.Field f = RetroFold.class.getDeclaredField("foldable");
        f.setAccessible(true);
        f.setInt(null, -1);
      } catch (Exception e) { throw new AssertionError(e.toString()); }
      return RetroFold.foldable(a);
    }
  }
}
