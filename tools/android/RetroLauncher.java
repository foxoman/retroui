package org.retro;

import android.app.Activity;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.pm.LauncherActivityInfo;
import android.content.pm.LauncherApps;
import android.content.pm.ShortcutInfo;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.drawable.Drawable;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.os.UserHandle;
import android.os.UserManager;

import java.nio.ByteBuffer;
import java.util.ArrayList;
import java.util.List;

/** (0.99.40) A launcher's calls (retroui/system's installedApps and the rest; Kaff's list): the
 *  apps with an icon, every profile's -- the work profile's too -- in one call; one opened, its
 *  details, removed; told when one comes, changes or goes; its shortcuts; its themed icon; the
 *  notification panel. "launcher.what" from the native side.
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net */
public final class RetroLauncher {
  private RetroLauncher() { }

  static final char SEP = '\t';
  static final char REC = '\u0001';
  static volatile boolean changed;            // (an app installed, updated or removed since asked)
  static boolean watching;

  static String clean(CharSequence s) {
    return s == null ? "" : s.toString().replace('\t', ' ').replace('\u0001', ' ').replace('\n', ' ');
  }

  static UserHandle userOf(Context c, String serial) {
    UserManager um = (UserManager) c.getSystemService(Context.USER_SERVICE);
    try { return um.getUserForSerialNumber(Long.parseLong(serial)); }
    catch (Throwable t) { return android.os.Process.myUserHandle(); }
  }

  public static String call(final Activity a, String what, final String[] args) throws Exception {
    LauncherApps la = (LauncherApps) a.getSystemService(Context.LAUNCHER_APPS_SERVICE);
    if (what.equals("apps")) return apps(a, la);
    if (what.equals("changed")) {
      watch(a, la);
      boolean was = changed;
      changed = false;
      return was ? "1" : "0";
    }
    if (what.equals("intents")) return RetroActivity.newIntents + " " + RetroActivity.homePresses;
    if (what.equals("notifications")) return notifications(a) ? "1" : "0";
    if (args.length < 3) return null;
    final ComponentName c = new ComponentName(args[0], args[1]);
    final UserHandle u = userOf(a, args[2]);
    if (what.equals("open")) {
      la.startMainActivity(c, u, null, null);
      return "1";
    }
    if (what.equals("details")) {
      la.startAppDetailsActivity(c, u, null, null);
      return "1";
    }
    if (what.equals("remove")) {
      // (the system's own question: the app is removed only when the user says so)
      Intent i = new Intent(Intent.ACTION_DELETE, Uri.fromParts("package", args[0], args[1]));
      i.putExtra(Intent.EXTRA_USER, u);
      i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_EXCLUDE_FROM_RECENTS);
      a.startActivity(i);
      return "1";
    }
    if (what.equals("shortcuts")) return shortcuts(la, args[0], u);
    if (what.equals("openShortcut") && args.length >= 4) {
      la.startShortcut(args[0], args[3], null, null, u);
      return "1";
    }
    return null;
  }

  /** Every app with an icon in a launcher, every profile's: label, package, activity, the
   *  profile's serial number, 1 when it is not this app's own profile. */
  static String apps(Context c, LauncherApps la) {
    UserManager um = (UserManager) c.getSystemService(Context.USER_SERVICE);
    UserHandle me = android.os.Process.myUserHandle();
    StringBuilder b = new StringBuilder();
    for (UserHandle u : um.getUserProfiles()) {
      long serial = um.getSerialNumberForUser(u);
      List<LauncherActivityInfo> l;
      try { l = la.getActivityList(null, u); } catch (Throwable t) { continue; }   // (a paused profile)
      for (LauncherActivityInfo i : l) {
        ComponentName cn = i.getComponentName();
        if (b.length() > 0) b.append(REC);
        b.append(clean(i.getLabel())).append(SEP).append(cn.getPackageName()).append(SEP)
         .append(cn.getClassName()).append(SEP).append(serial).append(SEP).append(u.equals(me) ? "0" : "1");
      }
    }
    return b.toString();
  }

  /** (told of every app installed, updated or removed -- every profile's -- from the first ask:
   *  the native side woken, which asks "changed" then) */
  static void watch(Context c, LauncherApps la) {
    if (watching) return;
    watching = true;
    la.registerCallback(new LauncherApps.Callback() {
      void told() { changed = true; RetroActivity.posted(); }
      @Override public void onPackageRemoved(String p, UserHandle u) { told(); }
      @Override public void onPackageAdded(String p, UserHandle u) { told(); }
      @Override public void onPackageChanged(String p, UserHandle u) { told(); }
      @Override public void onPackagesAvailable(String[] p, UserHandle u, boolean r) { told(); }
      @Override public void onPackagesUnavailable(String[] p, UserHandle u, boolean r) { told(); }
    }, new Handler(Looper.getMainLooper()));
  }

  /** An app's shortcuts (its own, those it publishes, those pinned): id and label. Only the
   *  launcher the user chose may read them: none otherwise. */
  static String shortcuts(LauncherApps la, String pkg, UserHandle u) {
    if (Build.VERSION.SDK_INT < 25) return "";
    try {
      if (!la.hasShortcutHostPermission()) return "";
      LauncherApps.ShortcutQuery q = new LauncherApps.ShortcutQuery();
      q.setPackage(pkg);
      q.setQueryFlags(LauncherApps.ShortcutQuery.FLAG_MATCH_DYNAMIC | LauncherApps.ShortcutQuery.FLAG_MATCH_MANIFEST |
                      LauncherApps.ShortcutQuery.FLAG_MATCH_PINNED);
      List<ShortcutInfo> l = la.getShortcuts(q, u);
      StringBuilder b = new StringBuilder();
      if (l == null) return "";
      for (ShortcutInfo s : l) {
        if (!s.isEnabled()) continue;
        CharSequence label = s.getShortLabel() != null ? s.getShortLabel() : s.getLongLabel();
        if (b.length() > 0) b.append(REC);
        b.append(clean(s.getId())).append(SEP).append(clean(label));
      }
      return b.toString();
    } catch (Throwable t) { return ""; }
  }

  /** An app's themed icon: its adaptive icon's monochrome layer (Android 13 on), `size` pixels
   *  square, its coverage a byte a pixel; none, empty. */
  public static byte[] themedIcon(Context c, String arg) {
    try {
      if (Build.VERSION.SDK_INT < 33) return new byte[0];
      String[] a = arg.split("\t", -1);
      int size = a.length > 1 ? Math.max(8, Math.min(512, Integer.parseInt(a[1]))) : 96;
      Drawable d = c.getPackageManager().getApplicationIcon(a[0]);
      if (!(d instanceof android.graphics.drawable.AdaptiveIconDrawable)) return new byte[0];
      Drawable m = ((android.graphics.drawable.AdaptiveIconDrawable) d).getMonochrome();
      if (m == null) return new byte[0];
      Bitmap bm = Bitmap.createBitmap(size, size, Bitmap.Config.ALPHA_8);
      // (the layer is 108 dp, the 72 in its middle shown: drawn a quarter wider each side)
      int pad = size / 4;
      m.setBounds(-pad, -pad, size + pad, size + pad);
      m.draw(new Canvas(bm));
      ByteBuffer buf = ByteBuffer.allocate(bm.getRowBytes() * size);
      bm.copyPixelsToBuffer(buf);
      byte[] all = buf.array();
      byte[] out = new byte[size * size];
      for (int y = 0; y < size; y++) System.arraycopy(all, y * bm.getRowBytes(), out, y * size, size);
      return out;
    } catch (Throwable t) { return new byte[0]; }
  }

  /** The notification panel pulled down (StatusBarManager's, not public: by reflection; the
   *  manifest's EXPAND_STATUS_BAR). */
  static boolean notifications(Context c) {
    try {
      Object sb = c.getSystemService("statusbar");
      sb.getClass().getMethod("expandNotificationsPanel").invoke(sb);
      return true;
    } catch (Throwable t) { return false; }
  }
}
