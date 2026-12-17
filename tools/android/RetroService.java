package org.retro;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Build;
import android.os.IBinder;

/** (0.99.34) The app's running service (retroui/service): a foreground service of the "special
 *  use" kind with an ongoing notification -- its title, its line, a bar, up to three buttons whose
 *  presses come to the app as its notifications' do ("service\t<button>") --, the app's process
 *  kept while it runs, its window closed or not. Its words kept in the app's settings: started
 *  again by the system, it shows them and the app's ticks begin again (RetroBackground.run,
 *  "service"). In the manifest when the app calls startService (retroapk sees it).
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net */
public class RetroService extends Service {
  static final int Id = 0x52657473;              // "Rets": its notification
  static final String Channel = "retro-service";
  static volatile boolean running;

  static SharedPreferences prefs(Context c) {
    return c.getSharedPreferences("org.retro.service", Context.MODE_PRIVATE);
  }

  static Notification build(Context c) {
    SharedPreferences p = prefs(c);
    Notification.Builder b;
    if (Build.VERSION.SDK_INT >= 26) {
      NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
      if (nm.getNotificationChannel(Channel) == null) {
        NotificationChannel ch = new NotificationChannel(Channel,
            String.valueOf(c.getApplicationInfo().loadLabel(c.getPackageManager())), NotificationManager.IMPORTANCE_LOW);
        ch.setShowBadge(false);
        nm.createNotificationChannel(ch);
      }
      b = new Notification.Builder(c, Channel);
    } else {
      b = new Notification.Builder(c);
    }
    b.setSmallIcon(c.getApplicationInfo().icon)
     .setContentTitle(p.getString("title", ""))
     .setContentText(p.getString("text", ""))
     .setOngoing(true)
     .setOnlyAlertOnce(true)
     .setShowWhen(false);
    int progress = p.getInt("progress", -1);
    if (progress >= 0) b.setProgress(100, Math.min(100, progress), false);
    Intent launch = c.getPackageManager().getLaunchIntentForPackage(c.getPackageName());
    if (launch != null)
      b.setContentIntent(PendingIntent.getActivity(c, Id, launch, 0x04000000 | 0x08000000));
    String buttons = p.getString("buttons", "");
    if (buttons.length() > 0) RetroActivity.addNotifyActions(c, b, "service", buttons);
    if (Build.VERSION.SDK_INT >= 31) {
      try {   // (shown at once, not after the ten seconds Android 12 waits for a short one)
        Notification.Builder.class.getMethod("setForegroundServiceBehavior", int.class).invoke(b, 1);
      } catch (Throwable t) { }
    }
    return b.build();
  }

  @Override
  public int onStartCommand(Intent i, int flags, int startId) {
    Notification n = build(this);
    try {
      if (Build.VERSION.SDK_INT >= 29) {
        // (FOREGROUND_SERVICE_TYPE_SPECIAL_USE on Android 14; DATA_SYNC's place before it)
        int type = Build.VERSION.SDK_INT >= 34 ? 0x40000000 : 1;
        Service.class.getMethod("startForeground", int.class, Notification.class, int.class)
            .invoke(this, Id, n, type);
      } else startForeground(Id, n);
    } catch (Throwable t) {
      stopSelf();
      return START_NOT_STICKY;
    }
    running = true;
    // (started again by the system -- the app's process ended and made anew --: the app's ticks)
    if (i == null) RetroBackground.run(this, "service", "", null);
    return START_STICKY;
  }

  @Override public void onDestroy() { running = false; super.onDestroy(); }
  @Override public IBinder onBind(Intent i) { return null; }

  static void keep(Context c, String title, String text, int progress, String buttons) {
    SharedPreferences.Editor e = prefs(c).edit().putString("title", title).putString("text", text)
        .putInt("progress", progress);
    if (buttons != null) e.putString("buttons", buttons);
    e.commit();
  }

  /** Starts it (again: its words now), its buttons apart by \u0001. */
  public static boolean start(Context c, String title, String text, String glyph, String buttons) {
    if (!present(c)) return false;
    Context a = c.getApplicationContext();
    keep(a, title, text, -1, buttons);
    Intent it = new Intent(a, RetroService.class);
    try {
      if (Build.VERSION.SDK_INT >= 26) a.startForegroundService(it);
      else a.startService(it);
      return true;
    } catch (Throwable t) {
      return false;
    }
  }

  /** Its words and bar now (-1: none). */
  public static boolean update(Context c, String title, String text, int progress) {
    Context a = c.getApplicationContext();
    keep(a, title, text, progress, null);
    if (!running) return false;
    ((NotificationManager) a.getSystemService(Context.NOTIFICATION_SERVICE)).notify(Id, build(a));
    return true;
  }

  public static boolean stop(Context c) {
    Context a = c.getApplicationContext();
    return a.stopService(new Intent(a, RetroService.class));
  }

  /** The APK has the service (the app calls startService). */
  public static boolean present(Context c) {
    try {
      c.getPackageManager().getServiceInfo(new ComponentName(c, RetroService.class), 0);
      return true;
    } catch (Throwable t) {
      return false;
    }
  }
}
