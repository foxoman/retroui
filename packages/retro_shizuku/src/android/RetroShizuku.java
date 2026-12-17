/* retro_shizuku's Java: Shizuku's API reached by its class names alone (no jar to build against),
 * for the package's Nim (`canRunAsShell`, `runAsShell`).
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net */
package org.retro.shizuku;

import android.app.Activity;
import android.content.pm.PackageManager;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.lang.reflect.Method;

/** retro_shizuku: shell commands with the shell's rights (uid 2000) through Shizuku, for an app on a
 *  phone that is not rooted -- /proc/swaps, zram, the memory's pressure, every process. Shizuku's
 *  API reached by its class names alone (rikka.shizuku.Shizuku, taken into the APK by retroapk
 *  --maven): nothing of it is needed to build this. Answers, as text: "1"/"0", or the command's
 *  exit code, a tab, its output. */
public final class RetroShizuku {
  static final int Ask = 0x52537a;      // (the permission's request code)

  static Class<?> api() throws ClassNotFoundException { return Class.forName("rikka.shizuku.Shizuku"); }

  static boolean ping() {
    try { return (Boolean) api().getMethod("pingBinder").invoke(null); }
    catch (Throwable t) { return false; }
  }

  static boolean granted() {
    try {
      return ((Integer) api().getMethod("checkSelfPermission").invoke(null)) == PackageManager.PERMISSION_GRANTED;
    } catch (Throwable t) { return false; }
  }

  static String run(String command) {
    try {
      // (Shizuku.newProcess: private in API 13, as Shizuku asks apps to prefer its user services --
      // a shell command is what this package is for)
      Method m = api().getDeclaredMethod("newProcess", String[].class, String[].class, String.class);
      m.setAccessible(true);
      Process p = (Process) m.invoke(null, new String[] {"sh", "-c", command}, null, null);
      ByteArrayOutputStream o = new ByteArrayOutputStream();
      InputStream in = p.getInputStream();
      byte[] b = new byte[8192];
      int n;
      while ((n = in.read(b)) > 0) o.write(b, 0, n);
      int code = p.waitFor();
      return code + "\t" + o.toString("UTF-8");
    } catch (Throwable t) {
      return "-1\t" + t;
    }
  }

  public static String call(final Activity a, final String what, final String[] args) {
    if (what.equals("available")) return ping() ? "1" : "0";
    if (what.equals("granted")) return ping() && granted() ? "1" : "0";
    if (what.equals("ask")) {
      try {
        if (!ping()) return "0";
        if (granted()) return "1";
        api().getMethod("requestPermission", int.class).invoke(null, Ask);
        return "0";
      } catch (Throwable t) { return "0"; }
    }
    if (what.equals("run")) return ping() && granted() && args.length > 0 ? run(args[0]) : "-1\tnot allowed";
    return "";
  }
}
