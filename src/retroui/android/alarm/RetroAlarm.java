package org.retro;

import android.app.Activity;
import android.app.AlarmManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Build;
import java.util.Calendar;

/** retroui/notifyat's notifications at a time (0.99.9): each kept in the app's preferences, set
 *  with the system's alarm clock (`setAlarmClock`: on time, even with the phone asleep; an
 *  alarm at a time the system may move a little where the app may not set exact ones), posted
 *  here when it comes -- the app need not run --, set again for its next day when it repeats,
 *  and all set again when the phone starts, the app is updated or the clock or zone changes.
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net */
public class RetroAlarm extends BroadcastReceiver {
  static final String PREFS = "retro.notifyat";
  static final String CHANNEL = "retro.notifyat";

  /** retroui/glue's call: "set" tag, when (ms since 1970), title, body, days (Monday 1 ..
   *  Sunday 64; 0 once); "cancel" tag; "tags" (those set, one a line); "exact" (the app may set
   *  alarms on time: "1"); "askExact"
   *  (the system's page that allows it). */
  public static String call(Activity a, String what, String[] args) {
    try {
      if (what.equals("set") && args.length >= 5) {
        if (Build.VERSION.SDK_INT >= 33 &&
            a.checkSelfPermission("android.permission.POST_NOTIFICATIONS") != 0)
          a.requestPermissions(new String[] {"android.permission.POST_NOTIFICATIONS"}, 7302);
        long at = Long.parseLong(args[1]);
        int days = Integer.parseInt(args[4]);
        prefs(a).edit().putString(args[0], at + "\n" + days + "\n" + args[2] + "\n" + args[3]).apply();
        arm(a, args[0], at);
        return "1";
      }
      if (what.equals("cancel") && args.length >= 1) {
        prefs(a).edit().remove(args[0]).apply();
        AlarmManager am = (AlarmManager) a.getSystemService(Context.ALARM_SERVICE);
        am.cancel(intent(a, args[0]));
        ((NotificationManager) a.getSystemService(Context.NOTIFICATION_SERVICE)).cancel(args[0], 7);
        return "1";
      }
      if (what.equals("tags")) {
        // (0.99.17: the tags set and still to come, one a line -- the Nim side keeps its own
        // from then on, a cancel of one never set no call here)
        StringBuilder b = new StringBuilder();
        for (String tag : prefs(a).getAll().keySet()) b.append(tag).append('\n');
        return b.toString();
      }
      if (what.equals("exact")) return exact(a) ? "1" : "0";
      if (what.equals("askExact") && Build.VERSION.SDK_INT >= 31) {
        Intent i = new Intent("android.settings.REQUEST_SCHEDULE_EXACT_ALARM");
        i.setData(android.net.Uri.parse("package:" + a.getPackageName()));
        a.startActivity(i);
        return "1";
      }
    } catch (Exception e) {
      return "";
    }
    return "";
  }

  // (0.99.63: an alarm that wakes the app, not one that is shown: this in the title's place)
  static final String WAKE = "\u0001wake";

  /** 0.99.63 (retroui/notifyat's `wakeAppAt`): the app's process woken at `at` (ms since 1970), again on `days` (Monday
   *  1 .. Sunday 64; 0 once), its `onAppWoken` run with `tag` -- no window, no notification. */
  public static boolean wake(Context c, String tag, String at, String days) {
    try {
      prefs(c).edit().putString(tag, at + "\n" + days + "\n" + WAKE + "\n").apply();
      arm(c, tag, Long.parseLong(at));
      return true;
    } catch (Throwable t) {
      return false;
    }
  }

  public static boolean unwake(Context c, String tag) {
    prefs(c).edit().remove(tag).apply();
    ((AlarmManager) c.getSystemService(Context.ALARM_SERVICE)).cancel(intent(c, tag));
    return true;
  }

  /** The alarm came: the work on a thread of the app's (the kit's RetroBackground), the phone kept awake till it
   *  returns, ten minutes at most; the broadcast itself over in nine seconds, as Android wants it -- what goes on
   *  longer says so (`holdWork`, `keepRunning`), which an alarm on time may begin with the app away. */
  void woken(Context c, String tag) {
    final PendingResult done = goAsync();
    final boolean[] over = new boolean[1];
    final Runnable finish = new Runnable() { public void run() {
      synchronized (over) { if (over[0]) return; over[0] = true; }
      try { done.finish(); } catch (Throwable t) { }
    } };
    android.os.PowerManager.WakeLock lock = null;
    try {
      lock = ((android.os.PowerManager) c.getSystemService(Context.POWER_SERVICE))
          .newWakeLock(android.os.PowerManager.PARTIAL_WAKE_LOCK, c.getPackageName() + ":woken");
      lock.acquire(10 * 60 * 1000L);
    } catch (Throwable t) { }
    final android.os.PowerManager.WakeLock held = lock;
    new android.os.Handler(android.os.Looper.getMainLooper()).postDelayed(finish, 9000);
    Runnable then = new Runnable() { public void run() {
      finish.run();
      try { if (held != null && held.isHeld()) held.release(); } catch (Throwable t) { }
    } };
    try {
      java.lang.reflect.Method m = Class.forName("org.retro.RetroBackground")
          .getDeclaredMethod("run", Context.class, String.class, String.class, Runnable.class);
      m.setAccessible(true);
      m.invoke(null, c, "wake", tag, then);
    } catch (Throwable t) {
      then.run();
    }
  }

  static SharedPreferences prefs(Context c) {
    return c.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
  }

  static PendingIntent intent(Context c, String tag) {
    Intent i = new Intent(c, RetroAlarm.class);
    i.setAction("org.retro.NOTIFY_AT");
    i.setData(android.net.Uri.parse("retro-notify-at:" + android.net.Uri.encode(tag)));
    i.putExtra("tag", tag);
    return PendingIntent.getBroadcast(c, 0, i, PendingIntent.FLAG_UPDATE_CURRENT | 0x04000000);  // FLAG_IMMUTABLE
  }

  public static boolean exact(Context c) {
    if (Build.VERSION.SDK_INT < 31) return true;
    try {
      AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
      return (Boolean) AlarmManager.class.getMethod("canScheduleExactAlarms").invoke(am);
    } catch (Exception e) {
      return false;
    }
  }

  static void arm(Context c, String tag, long at) {
    AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
    PendingIntent pi = intent(c, tag);
    if (exact(c)) {
      Intent launch = c.getPackageManager().getLaunchIntentForPackage(c.getPackageName());
      PendingIntent show = launch == null ? pi :
          PendingIntent.getActivity(c, 1, launch, PendingIntent.FLAG_UPDATE_CURRENT | 0x04000000);
      am.setAlarmClock(new AlarmManager.AlarmClockInfo(at, show), pi);
    } else if (Build.VERSION.SDK_INT >= 23) {
      am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi);
    } else {
      am.set(AlarmManager.RTC_WAKEUP, at, pi);
    }
  }

  /** The next time after `at` -- and after now -- on a day of `days` (Monday 1 .. Sunday 64), at
   *  its hour (a phone off for weeks: still the next one, as notifyat.nim's `nextDay`). */
  static long next(long at, int days) {
    Calendar k = Calendar.getInstance();
    k.setTimeInMillis(at);
    for (int i = 0; i < 400; i++) {
      k.add(Calendar.DAY_OF_MONTH, 1);
      int dow = (k.get(Calendar.DAY_OF_WEEK) + 5) % 7;   // (Monday 0 .. Sunday 6)
      if ((days & (1 << dow)) != 0 && k.getTimeInMillis() > System.currentTimeMillis())
        return k.getTimeInMillis();
    }
    return 0;
  }

  @Override public void onReceive(Context c, Intent i) {
    SharedPreferences p = prefs(c);
    String action = i.getAction();
    if (!"org.retro.NOTIFY_AT".equals(action)) {
      // (the phone started, the app was updated, the clock or zone changed: all set again --
      // one whose time passed meanwhile shown now, once)
      for (String tag : p.getAll().keySet()) {
        String[] e = p.getString(tag, "").split("\n", 4);
        if (e.length < 4) continue;
        long at = Long.parseLong(e[0]);
        arm(c, tag, Math.max(at, System.currentTimeMillis() + 1000));
      }
      return;
    }
    String tag = i.getStringExtra("tag");
    if (tag == null) return;
    String[] e = p.getString(tag, "").split("\n", 4);
    if (e.length < 4) return;
    long at = Long.parseLong(e[0]);
    int days = Integer.parseInt(e[1]);
    if (e[2].equals(WAKE)) woken(c, tag); else post(c, tag, e[2], e[3]);
    long n = days != 0 ? next(at, days) : 0;
    if (n > 0) {
      p.edit().putString(tag, n + "\n" + days + "\n" + e[2] + "\n" + e[3]).apply();
      arm(c, tag, n);
    } else {
      p.edit().remove(tag).apply();
    }
  }

  static void post(Context c, String tag, String title, String body) {
    NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
    Notification.Builder b;
    if (Build.VERSION.SDK_INT >= 26) {
      NotificationChannel ch = new NotificationChannel(CHANNEL, "Reminders", NotificationManager.IMPORTANCE_HIGH);
      nm.createNotificationChannel(ch);
      b = new Notification.Builder(c, CHANNEL);
    } else {
      b = new Notification.Builder(c);
      b.setPriority(Notification.PRIORITY_HIGH);
      b.setDefaults(Notification.DEFAULT_ALL);
    }
    b.setSmallIcon(c.getApplicationInfo().icon);
    b.setContentTitle(title);
    b.setContentText(body);
    b.setStyle(new Notification.BigTextStyle().bigText(body));
    b.setAutoCancel(true);
    b.setCategory(Notification.CATEGORY_REMINDER);
    Intent launch = c.getPackageManager().getLaunchIntentForPackage(c.getPackageName());
    if (launch != null)
      b.setContentIntent(PendingIntent.getActivity(c, 2, launch,
          PendingIntent.FLAG_UPDATE_CURRENT | 0x04000000));
    nm.notify(tag, 7, b.build());
  }
}
