package org.retro;

import android.content.BroadcastReceiver;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;

/** (0.99.34) The app's work once the device has started (retroui/bgcheck's onBoot): the system's
 *  BOOT_COMPLETED, the app's process started with no window and the work run (RetroBackground.run),
 *  when the app turned it on (runAtBoot: kept in its own settings). In the manifest with
 *  `retroapk --boot`.
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net */
public class RetroBoot extends BroadcastReceiver {
  static final String Key = "runAtBoot";

  @Override
  public void onReceive(Context c, Intent i) {
    String a = i == null ? null : i.getAction();
    if (!Intent.ACTION_BOOT_COMPLETED.equals(a) && !"android.intent.action.LOCKED_BOOT_COMPLETED".equals(a)) return;
    if (!prefs(c).getBoolean(Key, false)) return;
    // (the receiver may take its time: the work on a thread, the system told when it ends)
    final PendingResult done = goAsync();
    RetroBackground.run(c, "boot", "", new Runnable() {
      public void run() { done.finish(); }
    });
  }

  static SharedPreferences prefs(Context c) {
    return c.getSharedPreferences("org.retro", Context.MODE_PRIVATE);
  }

  /** The work run at each start of the device, or no more. False when the APK has no receiver. */
  public static boolean enable(Context c, boolean on) {
    if (!present(c)) return false;
    prefs(c).edit().putBoolean(Key, on).commit();
    return true;
  }

  public static boolean enabled(Context c) { return present(c) && prefs(c).getBoolean(Key, false); }

  /** The APK has the receiver (made with --boot). */
  public static boolean present(Context c) {
    try {
      c.getPackageManager().getReceiverInfo(new ComponentName(c, RetroBoot.class), 0);
      return true;
    } catch (Throwable t) {
      return false;
    }
  }
}
