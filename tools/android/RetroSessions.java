package org.retro;

import android.app.Activity;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.graphics.Bitmap;
import android.media.MediaMetadata;
import android.media.session.MediaController;
import android.media.session.MediaSessionManager;
import android.media.session.PlaybackState;
import android.provider.Settings;
import android.service.notification.NotificationListenerService;

import java.io.ByteArrayOutputStream;
import java.util.List;

/** The media the OTHER apps play (retroui/mediasession's mediaSessions; an APK made with
 *  retroapk --media-sessions): each app's session -- what plays, its picture, where it is,
 *  whether it plays -- and its buttons pressed (play, pause, next, previous, seek, its own
 *  actions). Android gives them only to an app the user allowed "Notification access", which
 *  is given to a listener service the manifest declares (`Watch`, below): it reads no
 *  notification.
 *
 *  "sessions.what" from the native side: allowed, ask, list, art (PNG bytes), press. */
public final class RetroSessions {
  private RetroSessions() { }

  /** The listener Android asks for (only the system binds to it). */
  public static class Watch extends NotificationListenerService {
    static volatile Watch live;
    @Override public void onListenerConnected() { live = this; RetroActivity.posted(); }
    public void onListenerDisconnected() { live = null; }
    @Override public void onDestroy() { live = null; super.onDestroy(); }
    // (0.99.40: the native side woken to ask "notified" -- a launcher's dots -- when they change)
    @Override public void onNotificationPosted(android.service.notification.StatusBarNotification n) {
      RetroActivity.posted();
    }
    @Override public void onNotificationRemoved(android.service.notification.StatusBarNotification n) {
      RetroActivity.posted();
    }
  }

  static final char SEP = '\u0001';     // (between a session's fields)
  static final char REC = '\u0002';     // (between sessions)

  public static String call(final Activity a, String what, final String[] args) throws Exception {
    if (what.equals("allowed")) return allowed(a) ? "1" : "0";
    if (what.equals("ask")) {
      a.runOnUiThread(new Runnable() { public void run() {
        try {
          a.startActivity(new Intent("android.settings.ACTION_NOTIFICATION_LISTENER_SETTINGS")
              .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        } catch (Throwable t) { }
      }});
      return "1";
    }
    if (what.equals("list")) return list(a);
    if (what.equals("notified")) return notified();
    if (what.equals("press")) return press(a, args) ? "1" : "0";
    if (what.equals("open")) return open(a, args[0]) ? "1" : "0";
    if (what.equals("volume")) return volume(a, args[0], Integer.parseInt(args[1])) ? "1" : "0";
    return null;
  }

  /** (0.99.40) The packages with a notification now -- a launcher's dots: not a group's summary,
   *  not one its channel keeps off the icons; null with no notification access. */
  static String notified() {
    Watch w = Watch.live;
    if (w == null) return null;
    try {
      java.util.LinkedHashSet<String> seen = new java.util.LinkedHashSet<String>();
      NotificationListenerService.RankingMap rm = w.getCurrentRanking();
      NotificationListenerService.Ranking r = new NotificationListenerService.Ranking();
      for (android.service.notification.StatusBarNotification n : w.getActiveNotifications()) {
        if ((n.getNotification().flags & android.app.Notification.FLAG_GROUP_SUMMARY) != 0) continue;
        if (android.os.Build.VERSION.SDK_INT >= 26 && rm != null && rm.getRanking(n.getKey(), r) &&
            !r.canShowBadge()) continue;
        seen.add(n.getPackageName());
      }
      StringBuilder b = new StringBuilder();
      for (String p : seen) {
        if (b.length() > 0) b.append(SEP);
        b.append(p);
      }
      return b.toString();
    } catch (Throwable t) { return ""; }
  }

  static MediaController find(Context c, String pkg) {
    for (MediaController mc : sessions(c)) if (mc.getPackageName().equals(pkg)) return mc;
    return null;
  }

  /** The playing app brought up: its session's own page (else the app's start). */
  static boolean open(Context c, String pkg) {
    try {
      MediaController mc = find(c, pkg);
      if (mc != null && mc.getSessionActivity() != null) {
        mc.getSessionActivity().send();
        return true;
      }
      Intent i = c.getPackageManager().getLaunchIntentForPackage(pkg);
      if (i == null) return false;
      c.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
      return true;
    } catch (Throwable t) { return false; }
  }

  /** The session's own volume (a phone's music, a cast device's). */
  static boolean volume(Context c, String pkg, int v) {
    try {
      MediaController mc = find(c, pkg);
      if (mc == null) return false;
      mc.setVolumeTo(v, 0);
      return true;
    } catch (Throwable t) { return false; }
  }

  static byte[] png(android.graphics.drawable.Drawable d, int most) {
    if (d == null) return new byte[0];
    Bitmap bm;
    if (d instanceof android.graphics.drawable.BitmapDrawable) bm = ((android.graphics.drawable.BitmapDrawable) d).getBitmap();
    else {
      int w = Math.max(1, Math.min(most, d.getIntrinsicWidth() > 0 ? d.getIntrinsicWidth() : most));
      int h = Math.max(1, Math.min(most, d.getIntrinsicHeight() > 0 ? d.getIntrinsicHeight() : most));
      bm = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
      android.graphics.Canvas cv = new android.graphics.Canvas(bm);
      d.setBounds(0, 0, w, h);
      d.draw(cv);
    }
    return png(bm, most);
  }

  static byte[] png(Bitmap bm, int most) { return picture(bm, most, Bitmap.CompressFormat.PNG); }

  static byte[] picture(Bitmap bm, int most, Bitmap.CompressFormat as) {
    if (bm == null) return new byte[0];
    if (bm.getWidth() > most || bm.getHeight() > most) {
      float k = (float) most / Math.max(bm.getWidth(), bm.getHeight());
      bm = Bitmap.createScaledBitmap(bm, Math.max(1, Math.round(bm.getWidth() * k)),
                                     Math.max(1, Math.round(bm.getHeight() * k)), true);
    }
    ByteArrayOutputStream o = new ByteArrayOutputStream();
    bm.compress(as, as == Bitmap.CompressFormat.JPEG ? 95 : 100, o);
    return o.toByteArray();
  }

  /** The app's icon, PNG. */
  public static byte[] appIcon(Context c, String pkg) {
    try { return png(c.getPackageManager().getApplicationIcon(pkg), 192); }
    catch (Throwable t) { return new byte[0]; }
  }

  /** One of the session's own buttons' icon (`pkg` TAB `action`), PNG: from the app's own
   *  pictures. */
  public static byte[] actionIcon(Context c, String arg) {
    try {
      String[] a = arg.split("\t", -1);
      if (a.length > 1 && a[1].startsWith("n:")) {
        // (0.99.15: a button of the app's notification: its icon)
        android.app.Notification.Action[] na = notificationActions(a[0]);
        int i = Integer.parseInt(a[1].substring(2));
        if (na == null || i < 0 || i >= na.length || na[i] == null || na[i].getIcon() == null) return new byte[0];
        return png(na[i].getIcon().loadDrawable(c.createPackageContext(a[0], 0)), 96);
      }
      MediaController mc = find(c, a[0]);
      PlaybackState ps = mc == null ? null : mc.getPlaybackState();
      if (ps == null || ps.getCustomActions() == null) return new byte[0];
      for (PlaybackState.CustomAction ca : ps.getCustomActions()) {
        if (!ca.getAction().equals(a[1]) || ca.getIcon() == 0) continue;
        Context other = c.createPackageContext(a[0], 0);
        return png(other.getResources().getDrawable(ca.getIcon()), 96);
      }
    } catch (Throwable t) { }
    return new byte[0];
  }

  static boolean allowed(Context c) {
    try {
      String on = Settings.Secure.getString(c.getContentResolver(), "enabled_notification_listeners");
      return on != null && on.contains(new ComponentName(c, Watch.class).flattenToString());
    } catch (Throwable t) {
      return false;
    }
  }

  static List<MediaController> sessions(Context c) {
    MediaSessionManager m = (MediaSessionManager) c.getSystemService(Context.MEDIA_SESSION_SERVICE);
    return m.getActiveSessions(new ComponentName(c, Watch.class));
  }

  static String text(MediaMetadata md, String... keys) {
    if (md == null) return "";
    for (String k : keys) {
      CharSequence s = md.getText(k);
      if (s != null && s.length() > 0) return s.toString().replace(SEP, ' ').replace(REC, ' ');
    }
    return "";
  }

  /** Each session: package, app's name, title, artist, album, length ms, place ms (now), speed,
   *  state (0 none, 1 stopped, 2 paused, 3 playing, 6 buffering...), the actions it takes (bits
   *  of PlaybackState), its own actions (name=label, by \u0003), when the place was read. */
  static String list(Context c) {
    StringBuilder b = new StringBuilder();
    try {
      for (MediaController mc : sessions(c)) {
        MediaMetadata md = mc.getMetadata();
        PlaybackState ps = mc.getPlaybackState();
        String pkg = mc.getPackageName();
        String app = pkg;
        try {
          app = c.getPackageManager().getApplicationLabel(
              c.getPackageManager().getApplicationInfo(pkg, 0)).toString();
        } catch (Throwable t) { }
        StringBuilder own = new StringBuilder();
        if (ps != null && ps.getCustomActions() != null) {
          for (PlaybackState.CustomAction ca : ps.getCustomActions()) {
            if (own.length() > 0) own.append('\u0003');
            own.append(ca.getAction()).append('=').append(String.valueOf(ca.getName()));
          }
        }
        // (0.99.15: the buttons of the app's own notification -- a like, a close -- as "n:<index>":
        // pressed by `notificationAction`)
        android.app.Notification.Action[] na = notificationActions(pkg);
        for (int i = 0; na != null && i < na.length; i++) {
          if (na[i] == null || na[i].title == null) continue;
          if (own.length() > 0) own.append('\u0003');
          own.append("n:").append(i).append('=').append(String.valueOf(na[i].title).replace('=', ' '));
        }
        if (b.length() > 0) b.append(REC);
        b.append(pkg).append(SEP).append(app.replace(SEP, ' ')).append(SEP)
         .append(text(md, MediaMetadata.METADATA_KEY_TITLE, MediaMetadata.METADATA_KEY_DISPLAY_TITLE)).append(SEP)
         .append(text(md, MediaMetadata.METADATA_KEY_ARTIST, MediaMetadata.METADATA_KEY_ALBUM_ARTIST,
                      MediaMetadata.METADATA_KEY_DISPLAY_SUBTITLE)).append(SEP)
         .append(text(md, MediaMetadata.METADATA_KEY_ALBUM)).append(SEP)
         .append(md == null ? 0 : md.getLong(MediaMetadata.METADATA_KEY_DURATION)).append(SEP)
         .append(placeNow(ps)).append(SEP)
         .append(ps == null ? 0 : ps.getPlaybackSpeed()).append(SEP)
         .append(ps == null ? 0 : ps.getState()).append(SEP)
         .append(ps == null ? 0 : ps.getActions()).append(SEP)
         .append(own.toString().replace(SEP, ' ').replace(REC, ' ')).append(SEP)
         .append(ps == null ? 0 : ps.getLastPositionUpdateTime()).append(SEP)
         .append(volumeOf(mc)).append(SEP)
         .append(artStamp(md, pkg));
      }
    } catch (Throwable t) {
      return "";
    }
    return b.toString();
  }

  /** (0.99.15) The buttons of `pkg`'s notification that shows its media (the one with a media
   *  session, else its first ongoing one); null none (no notification access). */
  static android.app.Notification.Action[] notificationActions(String pkg) {
    if (Watch.live == null) return null;
    try {
      android.app.Notification.Action[] any = null;
      for (android.service.notification.StatusBarNotification n : Watch.live.getActiveNotifications()) {
        if (!n.getPackageName().equals(pkg)) continue;
        android.app.Notification no = n.getNotification();
        if (no.actions == null || no.actions.length == 0) continue;
        if (no.extras != null && no.extras.get(android.app.Notification.EXTRA_MEDIA_SESSION) != null) return no.actions;
        if (any == null) any = no.actions;
      }
      return any;
    } catch (Throwable t) { return null; }
  }

  /** (0.99.29) A number that moves when the session's picture does -- its size and sixteen of its
   *  pixels; else its address; else when its notification was posted --, 0 none: an app asks for
   *  the picture (`art`) once each time it moves, not over and over. */
  static long artStamp(MediaMetadata md, String pkg) {
    try {
      Bitmap bm = null;
      if (md != null) {
        bm = md.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART);
        if (bm == null) bm = md.getBitmap(MediaMetadata.METADATA_KEY_ART);
        if (bm == null) bm = md.getBitmap(MediaMetadata.METADATA_KEY_DISPLAY_ICON);
      }
      if (bm != null) {
        long h = bm.getWidth() * 65537L + bm.getHeight();
        try {
          int w = bm.getWidth(), ht = bm.getHeight();
          for (int i = 0; i < 16; i++)
            h = h * 1000003L + bm.getPixel((w - 1) * ((i % 4) * 2 + 1) / 8, (ht - 1) * ((i / 4) * 2 + 1) / 8);
        } catch (Throwable t) { h = h * 31 + bm.getGenerationId(); }   // (a picture not to be read)
        return h == 0 ? 1 : h;
      }
      if (md != null) {
        for (String k : new String[] { MediaMetadata.METADATA_KEY_ALBUM_ART_URI, MediaMetadata.METADATA_KEY_ART_URI,
                                       MediaMetadata.METADATA_KEY_DISPLAY_ICON_URI }) {
          String u = md.getString(k);
          if (u != null && u.length() > 0) return u.hashCode() * 2L + 1;
        }
      }
      if (Watch.live != null) {
        for (android.service.notification.StatusBarNotification n : Watch.live.getActiveNotifications())
          if (n.getPackageName().equals(pkg) &&
              n.getNotification().extras.get(android.app.Notification.EXTRA_LARGE_ICON) != null)
            return n.getPostTime() * 2 + 1;
      }
    } catch (Throwable t) { }
    return 0;
  }

  /** The session's volume: "now max settable" ("" none). */
  static String volumeOf(MediaController mc) {
    try {
      MediaController.PlaybackInfo pi = mc.getPlaybackInfo();
      if (pi == null) return "";
      return pi.getCurrentVolume() + " " + pi.getMaxVolume() + " " + (pi.getVolumeControl() != 0 ? 1 : 0);
    } catch (Throwable t) { return ""; }
  }

  /** Where it is now: as it was last told, on since then at its speed while it plays. */
  static long placeNow(PlaybackState ps) {
    if (ps == null) return 0;
    long p = ps.getPosition();
    if (ps.getState() == PlaybackState.STATE_PLAYING && ps.getLastPositionUpdateTime() > 0)
      p += (long) ((android.os.SystemClock.elapsedRealtime() - ps.getLastPositionUpdateTime()) *
                   ps.getPlaybackSpeed());
    return Math.max(0, p);
  }

  /** The session's picture, its file's bytes (none: empty): `pkg`, and after a TAB the most pixels a side
   *  (0.99.51: 512 always before). A PNG where it has clear parts, a JPEG else (made and read sooner). */
  public static byte[] art(Context c, String arg) {
    String[] a = arg.split("\t", 2);
    String pkg = a[0];
    int most = 1024;
    try { if (a.length > 1) most = Math.max(16, Math.min(4096, Integer.parseInt(a[1]))); } catch (Throwable t) { }
    try {
      for (MediaController mc : sessions(c)) {
        if (!mc.getPackageName().equals(pkg)) continue;
        MediaMetadata md = mc.getMetadata();
        if (md == null) return new byte[0];
        Bitmap bm = md.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART);
        if (bm == null) bm = md.getBitmap(MediaMetadata.METADATA_KEY_ART);
        if (bm == null) bm = md.getBitmap(MediaMetadata.METADATA_KEY_DISPLAY_ICON);
        // (else an address of it: content:// or http(s) -- this is not the app's UI thread --,
        // then the large picture of the app's notification)
        if (bm == null) {
          for (String k : new String[] { MediaMetadata.METADATA_KEY_ALBUM_ART_URI, MediaMetadata.METADATA_KEY_ART_URI,
                                         MediaMetadata.METADATA_KEY_DISPLAY_ICON_URI }) {
            String u = md.getString(k);
            if (u == null || u.length() == 0) continue;
            try {
              java.io.InputStream in;
              if (u.startsWith("http://") || u.startsWith("https://")) {
                java.net.URLConnection cn = new java.net.URL(u).openConnection();
                cn.setConnectTimeout(3000);
                cn.setReadTimeout(4000);
                in = cn.getInputStream();
              } else in = c.getContentResolver().openInputStream(android.net.Uri.parse(u));
              bm = android.graphics.BitmapFactory.decodeStream(in);
              in.close();
            } catch (Throwable t) { }
            if (bm != null) break;
          }
        }
        if (bm == null && Watch.live != null) {
          try {
            for (android.service.notification.StatusBarNotification n : Watch.live.getActiveNotifications()) {
              if (!n.getPackageName().equals(pkg)) continue;
              Object big = n.getNotification().extras.get(android.app.Notification.EXTRA_LARGE_ICON);
              if (big instanceof Bitmap) bm = (Bitmap) big;
              else if (big instanceof android.graphics.drawable.Icon)
                return png(((android.graphics.drawable.Icon) big).loadDrawable(c), most);
              if (bm != null) break;
            }
          } catch (Throwable t) { }
        }
        if (bm == null) return new byte[0];
        return picture(bm, most, bm.hasAlpha() ? Bitmap.CompressFormat.PNG : Bitmap.CompressFormat.JPEG);
      }
    } catch (Throwable t) { }
    return new byte[0];
  }

  /** A button of `pkg`'s session pressed: play, pause, toggle, next, previous, stop, seek (ms),
   *  or one of its own actions (`custom`, its name). */
  static boolean press(Context c, String[] a) {
    try {
      for (MediaController mc : sessions(c)) {
        if (!mc.getPackageName().equals(a[0])) continue;
        MediaController.TransportControls t = mc.getTransportControls();
        String what = a.length > 1 ? a[1] : "";
        if (what.equals("play")) t.play();
        else if (what.equals("pause")) t.pause();
        else if (what.equals("toggle")) {
          PlaybackState ps = mc.getPlaybackState();
          if (ps != null && ps.getState() == PlaybackState.STATE_PLAYING) t.pause(); else t.play();
        }
        else if (what.equals("next")) t.skipToNext();
        else if (what.equals("previous")) t.skipToPrevious();
        else if (what.equals("stop")) t.stop();
        else if (what.equals("seek")) t.seekTo(Long.parseLong(a[2]));
        else if (what.equals("custom") && a[2].startsWith("n:")) {
          // (0.99.15: a button of the app's notification: its own intent sent)
          android.app.Notification.Action[] na = notificationActions(a[0]);
          int i = Integer.parseInt(a[2].substring(2));
          if (na == null || i < 0 || i >= na.length || na[i] == null || na[i].actionIntent == null) return false;
          na[i].actionIntent.send();
        }
        else if (what.equals("custom")) t.sendCustomAction(a[2], null);
        else return false;
        return true;
      }
    } catch (Throwable t) { }
    return false;
  }
}
