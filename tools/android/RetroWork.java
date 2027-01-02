package org.retro;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.net.wifi.WifiManager;
import android.os.Build;
import android.os.IBinder;
import android.os.PowerManager;

/** (0.99.62, from Ramsa TV) Work that goes on with the app away (retroui/workservice): downloads, a stream recorded. A
 *  foreground service of the data sync kind while there is any, its notification the work's own -- what, how
 *  far --, so Android does not end the app in the middle. Android 15 and newer give such work six hours a
 *  day: then it ends by itself, and the app may be ended as any other. In the manifest when the app asks for
 *  it (retroapk sees it).
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net */
public class RetroWork extends Service {
  static final int Id = 0x5265776B;              // "Rewk": its notification
  static final String Channel = "retro-work";
  // (its words; whether it is wanted, and whether Android has its startForeground: stopped before that,
  // Android ends the app)
  static volatile String title = "", text = "";
  static volatile int progress = -1;
  static volatile boolean on, foreground;

  static Notification build(Context c) {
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
    } else b = new Notification.Builder(c);
    b.setSmallIcon(RetroSystem.smallIcon(c)).setContentTitle(title).setContentText(text)
     .setOngoing(true).setOnlyAlertOnce(true).setShowWhen(false);
    if (progress >= 0) b.setProgress(100, Math.min(100, progress), false);
    Intent launch = c.getPackageManager().getLaunchIntentForPackage(c.getPackageName());
    if (launch != null)
      b.setContentIntent(PendingIntent.getActivity(c, Id, launch, 0x04000000 | 0x08000000));
    return b.build();
  }

  // (0.99.63, from Ramsa TV: with the screen off the processor sleeps, and the Wi-Fi with it, service or none -- a
  // download stopped, a recording had a hole. Both kept awake from its start to its end)
  static PowerManager.WakeLock awake;
  static WifiManager.WifiLock wifi;

  static synchronized void stayAwake(Context c, boolean on) {
    try {
      if (on && awake == null) {
        awake = ((PowerManager) c.getApplicationContext().getSystemService(Context.POWER_SERVICE))
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, c.getPackageName() + ":work");
        awake.setReferenceCounted(false);
      }
      if (awake != null) { if (on) { if (!awake.isHeld()) awake.acquire(); } else if (awake.isHeld()) awake.release(); }
    } catch (Throwable t) { }
    try {
      if (on && wifi == null) {
        // (FULL_HIGH_PERF: the network at its speed with the screen off; Android 14 on makes it its own newer kind)
        wifi = ((WifiManager) c.getApplicationContext().getSystemService(Context.WIFI_SERVICE))
            .createWifiLock(3, c.getPackageName() + ":work");
        wifi.setReferenceCounted(false);
      }
      if (wifi != null) { if (on) { if (!wifi.isHeld()) wifi.acquire(); } else if (wifi.isHeld()) wifi.release(); }
    } catch (Throwable t) { }
  }

  /** The processor and the Wi-Fi kept awake for the work (the tests'). */
  public static synchronized boolean awakeNow(Context c) {
    return awake != null && awake.isHeld() && wifi != null && wifi.isHeld();
  }

  boolean toForeground() {
    try {
      if (Build.VERSION.SDK_INT >= 29) {
        Service.class.getMethod("startForeground", int.class, Notification.class, int.class)
            .invoke(this, Id, build(this), 1);        // FOREGROUND_SERVICE_TYPE_DATA_SYNC
      } else startForeground(Id, build(this));
      foreground = true;
      if (on) stayAwake(this, true);
      return true;
    } catch (Throwable t) { return false; }
  }

  void end() {
    on = false;
    foreground = false;
    stayAwake(this, false);
    try { stopForeground(true); } catch (Throwable t) { }
    stopSelf();
  }

  @Override public void onCreate() { super.onCreate(); toForeground(); }

  @Override public int onStartCommand(Intent i, int flags, int startId) {
    if (!toForeground() || !on) end();
    return START_NOT_STICKY;
  }

  /** (Android 15: its six hours are over; not ended now, Android ends the app) */
  public void onTimeout(int startId, int type) { end(); }

  @Override public void onDestroy() { foreground = false; stayAwake(this, false); super.onDestroy(); }
  @Override public IBinder onBind(Intent i) { return null; }

  /** What goes on now: started, or its words brought up to date. False where there is no such service, or
   *  Android does not let it start (the app away already). */
  public static boolean show(Context c, String t, String x, int p) {
    Context a = c.getApplicationContext();
    title = t;
    text = x;
    progress = p;
    if (on) {
      if (foreground)
        ((NotificationManager) a.getSystemService(Context.NOTIFICATION_SERVICE)).notify(Id, build(a));
      return true;
    }
    try {
      a.getPackageManager().getServiceInfo(new ComponentName(a, RetroWork.class), 0);
      on = true;
      Intent i = new Intent(a, RetroWork.class);
      if (Build.VERSION.SDK_INT >= 26) a.startForegroundService(i); else a.startService(i);
      return true;
    } catch (Throwable e) {
      on = false;
      return false;
    }
  }

  public static boolean stop(Context c) {
    if (!on) return true;
    on = false;
    stayAwake(c, false);
    // (not in the foreground yet: it ends itself once it is)
    if (foreground) c.getApplicationContext().stopService(new Intent(c.getApplicationContext(), RetroWork.class));
    return true;
  }
}
