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
    @Override public void onListenerConnected() { live = this; }
    public void onListenerDisconnected() { live = null; }
    @Override public void onDestroy() { live = null; super.onDestroy(); }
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
    if (what.equals("press")) return press(a, args) ? "1" : "0";
    return null;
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
         .append(ps == null ? 0 : ps.getLastPositionUpdateTime());
      }
    } catch (Throwable t) {
      return "";
    }
    return b.toString();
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

  /** The session's picture as PNG bytes (none: empty). */
  public static byte[] art(Context c, String pkg) {
    try {
      for (MediaController mc : sessions(c)) {
        if (!mc.getPackageName().equals(pkg)) continue;
        MediaMetadata md = mc.getMetadata();
        if (md == null) return new byte[0];
        Bitmap bm = md.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART);
        if (bm == null) bm = md.getBitmap(MediaMetadata.METADATA_KEY_ART);
        if (bm == null) bm = md.getBitmap(MediaMetadata.METADATA_KEY_DISPLAY_ICON);
        if (bm == null) return new byte[0];
        if (bm.getWidth() > 512 || bm.getHeight() > 512) {
          float k = 512f / Math.max(bm.getWidth(), bm.getHeight());
          bm = Bitmap.createScaledBitmap(bm, Math.max(1, Math.round(bm.getWidth() * k)),
                                         Math.max(1, Math.round(bm.getHeight() * k)), true);
        }
        ByteArrayOutputStream o = new ByteArrayOutputStream();
        bm.compress(Bitmap.CompressFormat.PNG, 100, o);
        return o.toByteArray();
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
        else if (what.equals("custom")) t.sendCustomAction(a[2], null);
        else return false;
        return true;
      }
    } catch (Throwable t) { }
    return false;
  }
}
