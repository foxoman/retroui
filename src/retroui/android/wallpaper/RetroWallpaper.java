package org.retro;

import android.app.Activity;
import android.app.WallpaperManager;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.drawable.Drawable;
import android.os.Build;
import android.util.DisplayMetrics;
import android.view.WindowManager;
import java.io.File;
import java.io.FileOutputStream;
import java.nio.ByteBuffer;

/** retroui/wallpaper's home screen wallpaper (0.99.10): drawn as the home screen shows it --
 *  covering the screen, its middle in the screen's --, made smaller to a size asked, its pixels
 *  written to a file the Nim reads. Android 12 and before: the storage permission asked the
 *  first time; Android 13 and on give it to few apps: none then.
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net */
public class RetroWallpaper {
  static boolean asked;
  static String read = "";   // (0.99.15: what the last read gave -- "none" when this system gave none)

  /** retroui/glue's call: "read" most (the longer side at most, pixels; 0 the screen's): the
   *  file's path -- its width and height, two big-endian ints, then RGBA rows --; "ask" while
   *  the user is asked to allow it; "" none. */
  public static String call(Activity a, String what, String[] args) {
    if (what.equals("state")) {
      // (0.99.15) ready: a read gives it now (or asks first, the first time); asking: the user is
      // asked (the dialog over the app); refused: the user said no; none: this system gives none
      if (read.equals("none")) return "none";
      if (Build.VERSION.SDK_INT >= 27 && Build.VERSION.SDK_INT <= 32 &&
          a.checkSelfPermission("android.permission.READ_EXTERNAL_STORAGE") != 0 && asked)
        return a.hasWindowFocus() ? "refused" : "asking";
      return "ready";
    }
    if (!what.equals("read")) return "";
    try {
      if (Build.VERSION.SDK_INT >= 27 && Build.VERSION.SDK_INT <= 32 &&
          a.checkSelfPermission("android.permission.READ_EXTERNAL_STORAGE") != 0) {
        if (asked) return "";
        asked = true;
        a.requestPermissions(new String[] {"android.permission.READ_EXTERNAL_STORAGE"}, 7303);
        return "ask";
      }
      Drawable d = WallpaperManager.getInstance(a).getDrawable();
      if (d == null) {
        read = "none";
        return "";
      }
      DisplayMetrics m = new DisplayMetrics();
      ((WindowManager) a.getSystemService(Activity.WINDOW_SERVICE)).getDefaultDisplay().getRealMetrics(m);
      int sw = m.widthPixels, sh = m.heightPixels;
      int most = args.length > 0 ? (int) Double.parseDouble(args[0]) : 0;
      float k = most > 0 && Math.max(sw, sh) > most ? (float) most / Math.max(sw, sh) : 1f;
      int w = Math.max(1, Math.round(sw * k)), h = Math.max(1, Math.round(sh * k));
      // (the wallpaper covering the screen, its middle in the screen's: as the home screen shows it)
      int iw = d.getIntrinsicWidth() > 0 ? d.getIntrinsicWidth() : sw;
      int ih = d.getIntrinsicHeight() > 0 ? d.getIntrinsicHeight() : sh;
      float c = Math.max((float) w / iw, (float) h / ih);
      int dw = Math.round(iw * c), dh = Math.round(ih * c);
      Bitmap bm = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
      d.setBounds((w - dw) / 2, (h - dh) / 2, (w - dw) / 2 + dw, (h - dh) / 2 + dh);
      d.draw(new Canvas(bm));
      ByteBuffer buf = ByteBuffer.allocate(8 + w * h * 4);
      buf.putInt(w).putInt(h);
      bm.copyPixelsToBuffer(buf);
      bm.recycle();
      File f = new File(a.getCacheDir(), "retro-wallpaper.px");
      FileOutputStream out = new FileOutputStream(f);
      try { out.write(buf.array()); } finally { out.close(); }
      read = "ok";
      return f.getAbsolutePath();
    } catch (SecurityException t) {
      read = "none";   // (Android 13 and on: not this app's to read)
      return "";
    } catch (Throwable t) {
      return "";
    }
  }
}
