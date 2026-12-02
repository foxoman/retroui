package org.retro.exoplayer;

import android.app.Activity;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.view.SurfaceView;
import androidx.media3.common.MediaItem;
import androidx.media3.common.PlaybackException;
import androidx.media3.common.PlaybackParameters;
import androidx.media3.common.Player;
import androidx.media3.common.VideoSize;
import androidx.media3.exoplayer.ExoPlayer;
import java.util.HashMap;
import org.retro.RetroGlue;

/** retro_exoplayer's Java: Media3's ExoPlayer for the app's Nim (retro_exoplayer.nim calls
 *  call(); what happens is posted back on the channel "exo" as "event", "key\tdata").
 *  A player lives on the main thread, as ExoPlayer asks; what the app reads of it -- where it
 *  is, how long, whether it plays -- is kept here four times a second, read from any thread. */
public final class ExoGlue {
  private static final Handler main = new Handler(Looper.getMainLooper());
  private static final HashMap<String, ExoPlayer> players = new HashMap<String, ExoPlayer>();
  private static final HashMap<String, String> states = new HashMap<String, String>();
  private static boolean ticking;

  private static void post(String event, String key, String data) {
    RetroGlue.post("exo", event, key + "\t" + data);
  }

  private static void keep(String key, ExoPlayer p) {
    String s = Math.max(0, p.getCurrentPosition()) + "\t" + Math.max(0, p.getDuration()) + "\t" +
               (p.isPlaying() ? "1" : "0") + "\t" + p.getPlaybackState();
    synchronized (states) { states.put(key, s); }
  }

  private static void tick() {
    if (ticking) return;
    ticking = true;
    main.postDelayed(new Runnable() { public void run() {
      for (String k : players.keySet()) keep(k, players.get(k));
      ticking = false;
      if (!players.isEmpty()) tick();
    }}, 250);
  }

  private static ExoPlayer open(final Activity a, final String key) {
    ExoPlayer p = players.get(key);
    if (p != null) return p;
    final ExoPlayer np = new ExoPlayer.Builder(a).build();
    SurfaceView sv = new SurfaceView(a);
    np.setVideoSurfaceView(sv);
    RetroGlue.view(a, key, sv);
    np.addListener(new Player.Listener() {
      @Override public void onPlaybackStateChanged(int state) {
        keep(key, np);
        if (state == Player.STATE_READY) post("ready", key, "");
        else if (state == Player.STATE_ENDED) post("ended", key, "");
        else if (state == Player.STATE_BUFFERING) post("buffering", key, "");
      }
      @Override public void onIsPlayingChanged(boolean playing) {
        keep(key, np);
        post(playing ? "playing" : "paused", key, "");
      }
      @Override public void onPlayerError(PlaybackException e) {
        post("error", key, String.valueOf(e.getMessage()));
      }
      @Override public void onVideoSizeChanged(VideoSize v) {
        post("size", key, v.width + "\t" + v.height);
      }
    });
    players.put(key, np);
    tick();
    return np;
  }

  /** open key url autoplay(1/0), play key, pause key, seek key ms, speed key x, volume key 0..1,
   *  close key; state key: "position\tduration\tplaying(1/0)\tstate" (ms; Player.STATE_*). */
  public static String call(final Activity a, final String what, final String[] args) {
    final String key = args.length > 0 ? args[0] : "";
    if (what.equals("state")) {
      synchronized (states) {
        String s = states.get(key);
        return s == null ? "" : s;
      }
    }
    a.runOnUiThread(new Runnable() { public void run() {
      try {
        if (what.equals("open")) {
          ExoPlayer p = open(a, key);
          p.setMediaItem(MediaItem.fromUri(Uri.parse(args[1])));
          p.prepare();
          p.setPlayWhenReady(args.length > 2 && args[2].equals("1"));
          keep(key, p);
          return;
        }
        ExoPlayer p = players.get(key);
        if (p == null) return;
        if (what.equals("play")) {
          if (p.getPlaybackState() == Player.STATE_ENDED) p.seekTo(0);
          p.play();
        } else if (what.equals("pause")) p.pause();
        else if (what.equals("seek")) p.seekTo(Long.parseLong(args[1]));
        else if (what.equals("speed")) p.setPlaybackParameters(new PlaybackParameters(Float.parseFloat(args[1])));
        else if (what.equals("volume")) p.setVolume(Float.parseFloat(args[1]));
        else if (what.equals("close")) {
          players.remove(key);
          p.release();
          RetroGlue.forget(a, key);
          synchronized (states) { states.remove(key); }
          return;
        }
        keep(key, p);
      } catch (RuntimeException e) {
        post("error", key, String.valueOf(e.getMessage()));
      }
    }});
    return "1";
  }
}
