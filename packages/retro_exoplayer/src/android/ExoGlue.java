package org.retro.exoplayer;

import android.app.Activity;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.Surface;
import android.view.SurfaceView;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import android.widget.TextView;
import androidx.media3.common.C;
import androidx.media3.common.Format;
import androidx.media3.common.MediaItem;
import androidx.media3.common.PlaybackException;
import androidx.media3.common.PlaybackParameters;
import androidx.media3.common.Player;
import androidx.media3.common.TrackSelectionOverride;
import androidx.media3.common.Tracks;
import androidx.media3.common.VideoSize;
import androidx.media3.common.text.Cue;
import androidx.media3.common.text.CueGroup;
import androidx.media3.datasource.DefaultDataSource;
import androidx.media3.datasource.DefaultHttpDataSource;
import androidx.media3.exoplayer.DefaultLoadControl;
import androidx.media3.exoplayer.DefaultRenderersFactory;
import androidx.media3.exoplayer.ExoPlayer;
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory;
import androidx.media3.exoplayer.trackselection.DefaultTrackSelector;
import java.util.HashMap;
import java.util.Locale;
import org.retro.RetroGlue;
import org.retro.RetroMedia;

/** retro_exoplayer's Java: Media3's ExoPlayer for the app's Nim (retro_exoplayer.nim calls
 *  call(); what happens is posted back on the channel "exo" as "event", "key\tdata").
 *  A player lives on the main thread, as ExoPlayer asks; where it is, how long, whether it plays
 *  is kept here four times a second, read from any thread ("state").
 *
 *  0.2 (retroui 0.99.4, the streaming player of Ramsa TV's): HLS, DASH, MPEG-TS; a stream's own
 *  headers (User-Agent, Referer...); a short start and a broken stream tried again; FFmpeg's sound
 *  decoders where the app brings libffmpegJNI.so (AC-3, E-AC-3, DTS, TrueHD...); the sound's and
 *  the subtitles' tracks and the subtitles' words; a player opened and held, unseen (preload);
 *  its picture over the app's, under it, or into the kit's texture (`videoSurface`).
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net */
public final class ExoGlue {
  static final class Slot {
    final String key;
    ExoPlayer player;
    FrameLayout box;
    SurfaceView view;
    TextView words;
    String url = "";
    boolean under, texture, hidden, cues = true, live, ended, buffering;
    int boxW, boxH, vidW, vidH, retries, shape;
    Runnable reattach;
    Slot(String k) { key = k; }
  }

  private static final Handler main = new Handler(Looper.getMainLooper());
  private static final HashMap<String, Slot> slots = new HashMap<String, Slot>();       // (main thread)
  private static final HashMap<String, String> states = new HashMap<String, String>();  // (any thread)
  private static boolean ticking;

  private static void post(String event, String key, String data) {
    RetroGlue.post("exo", event, key + "\t" + data);
  }

  private static String clean(String t) {
    return t == null ? "" : t.replace('\t', ' ').replace('|', ' ').replace(';', ' ').replace('\n', ' ');
  }

  /** (where it is, read by "state": position, duration, playing, Player.STATE_*, buffering, live,
   *  ended -- ms, 1 or 0) */
  private static void keep(Slot s) {
    ExoPlayer p = s.player;
    if (p == null) return;
    long d = p.getDuration();
    s.live = p.isCurrentMediaItemLive() || p.isCurrentMediaItemDynamic();
    String st = Math.max(0, p.getCurrentPosition()) + "\t" + (d == C.TIME_UNSET || s.live ? 0 : Math.max(0, d)) +
                "\t" + (p.isPlaying() ? "1" : "0") + "\t" + p.getPlaybackState() + "\t" + (s.buffering ? "1" : "0") +
                "\t" + (s.live ? "1" : "0") + "\t" + (s.ended ? "1" : "0");
    synchronized (states) { states.put(s.key, st); }
  }

  private static void tick() {
    if (ticking) return;
    ticking = true;
    main.postDelayed(new Runnable() { public void run() {
      for (Slot s : slots.values()) keep(s);
      ticking = false;
      if (!slots.isEmpty()) tick();
    }}, 250);
  }

  /** The picture in its own shape inside its box: 0 whole (black round it), 1 filling it (cut),
   *  2 stretched. */
  private static void fit(Slot s) {
    if (s.view == null || s.boxW <= 0 || s.boxH <= 0) return;
    int w = s.boxW, h = s.boxH;
    if (s.vidW > 0 && s.vidH > 0 && s.shape != 2) {
      boolean wider = (long) s.boxW * s.vidH > (long) s.boxH * s.vidW;
      if (wider == (s.shape == 0)) w = (int) ((long) s.boxH * s.vidW / s.vidH);
      else h = (int) ((long) s.boxW * s.vidH / s.vidW);
    }
    FrameLayout.LayoutParams p = (FrameLayout.LayoutParams) s.view.getLayoutParams();
    if (p != null && (p.width != w || p.height != h)) {
      p.width = w;
      p.height = h;
      s.view.setLayoutParams(p);
    }
  }

  /** The sound's and the subtitles' tracks: kind|group|track|name|chosen|detail|language;... --
   *  a track named by its language ("Tamil", not a file's label), what kind of sound beside it. */
  private static String readTracks(Slot s) {
    StringBuilder b = new StringBuilder();
    String fmt = "";
    try {
      Tracks ts = s.player.getCurrentTracks();
      for (int g = 0; g < ts.getGroups().size(); g++) {
        Tracks.Group grp = ts.getGroups().get(g);
        int type = grp.getType();
        for (int i = 0; i < grp.length; i++) {
          Format f = grp.getTrackFormat(i);
          if (type == C.TRACK_TYPE_VIDEO) {
            if (grp.isTrackSelected(i)) {
              fmt = f.width + "x" + f.height + (f.codecs != null ? "  " + f.codecs : "") +
                    (f.bitrate > 0 ? "  " + String.format(Locale.US, "%.1f Mbps", f.bitrate / 1e6) : "");
            }
            continue;
          }
          if (type != C.TRACK_TYPE_AUDIO && type != C.TRACK_TYPE_TEXT) continue;
          if (!grp.isTrackSupported(i)) continue;
          String lang = "";
          if (f.language != null && f.language.length() > 0 && !f.language.equals("und")) {
            lang = new Locale(f.language).getDisplayLanguage();
            if (lang.length() > 0) lang = lang.substring(0, 1).toUpperCase() + lang.substring(1);
          }
          String name = lang.length() > 0 ? lang
              : (f.label != null && f.label.trim().length() > 0 ? f.label.trim()
                 : (type == C.TRACK_TYPE_AUDIO ? "Sound " : "Subtitles ") + (i + 1));
          String detail = "";
          if (type == C.TRACK_TYPE_AUDIO) {
            String m = f.sampleMimeType == null ? "" : f.sampleMimeType;
            String codec = m.contains("eac3") ? "Dolby Digital+" : m.contains("ac3") ? "Dolby Digital"
                : m.contains("mp4a") ? "AAC" : m.contains("mpeg") ? "MP3" : m.contains("opus") ? "Opus"
                : m.contains("dts") ? "DTS" : m.contains("flac") ? "FLAC" : m.contains("true-hd") ? "TrueHD" : "";
            String ch = f.channelCount == 1 ? "Mono" : f.channelCount == 2 ? "Stereo" : f.channelCount == 6 ? "5.1"
                : f.channelCount == 8 ? "7.1" : f.channelCount > 0 ? f.channelCount + " ch" : "";
            detail = (codec + " " + ch).trim();
          } else if ((f.selectionFlags & C.SELECTION_FLAG_FORCED) != 0) detail = "Forced";
          else if ((f.roleFlags & (C.ROLE_FLAG_CAPTION | C.ROLE_FLAG_DESCRIBES_MUSIC_AND_SOUND)) != 0) detail = "CC";
          b.append(type == C.TRACK_TYPE_AUDIO ? "a" : "s").append('|').append(g).append('|').append(i).append('|')
           .append(clean(name)).append('|').append(grp.isTrackSelected(i) ? "1" : "0").append('|')
           .append(clean(detail)).append('|')
           .append(f.language == null || f.language.equals("und") ? "" : clean(f.language)).append(';');
        }
      }
    } catch (Throwable t) { }
    post("format", s.key, fmt);
    return b.toString();
  }

  /** (the picture: a view of its own where the app lays it out -- over the app's drawing, or
   *  under it --, or the kit's texture, `videoSurface`) */
  private static void show(final Activity a, final Slot s) {
    if (s.player == null || s.hidden) return;
    if (s.texture) {
      Surface sf = RetroMedia.surface(s.key);
      if (sf != null) s.player.setVideoSurface(sf);
      // (made again with a new GPU context, or made after this: given to the player then)
      final ExoPlayer mine = s.player;
      s.reattach = new Runnable() { public void run() {
        main.post(new Runnable() { public void run() {
          if (s.player != mine) return;
          Surface n = RetroMedia.surface(s.key);
          if (n != null) mine.setVideoSurface(n);
        }});
      }};
      RetroMedia.onSurface(s.key, s.reattach);
      return;
    }
    if (s.box != null) return;
    s.view = new SurfaceView(a);
    if (!s.under) s.view.setZOrderMediaOverlay(true);
    s.box = new FrameLayout(a);
    s.box.setBackgroundColor(0xFF000000);
    s.box.addView(s.view, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,
        ViewGroup.LayoutParams.MATCH_PARENT, Gravity.CENTER));
    // (the subtitles over the picture: words of its own -- under the app's drawing the kit draws them)
    s.words = new TextView(a);
    s.words.setTextColor(0xFFFFFFFF);
    s.words.setTextSize(18);
    s.words.setGravity(Gravity.CENTER);
    s.words.setShadowLayer(4, 0, 0, 0xFF000000);
    s.words.setBackgroundColor(0x66000000);
    s.words.setPadding(16, 4, 16, 4);
    s.words.setVisibility(View.GONE);
    FrameLayout.LayoutParams wp = new FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT,
        ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL);
    wp.bottomMargin = 24;
    s.box.addView(s.words, wp);
    s.box.addOnLayoutChangeListener(new View.OnLayoutChangeListener() {
      @Override public void onLayoutChange(View v, int l, int t, int r, int b, int ol, int ot, int or, int ob) {
        if (r - l == s.boxW && b - t == s.boxH) return;
        s.boxW = r - l;
        s.boxH = b - t;
        main.post(new Runnable() { public void run() { fit(s); } });
      }
    });
    RetroGlue.view(a, s.key, s.box);
    s.player.setVideoSurfaceView(s.view);
  }

  private static void drop(Activity a, Slot s) {
    try { if (s.player != null) s.player.release(); } catch (Throwable t) { }
    s.player = null;
    if (s.box != null) RetroGlue.forget(a, s.key);
    if (s.reattach != null) RetroMedia.onSurface(s.key, null);
    s.reattach = null;
    s.box = null;
    s.view = null;
    s.words = null;
    s.url = "";
  }

  /** open: key url autoplay headers light audio-language text-language under texture hidden cues
   *  -- headers "Name: value" lines; light: a second, small picture (half the buffer, 480 lines at
   *  most); a text language "off": no subtitles; hidden: opened and held, paused and unseen, until
   *  it is opened again shown (preload). */
  private static void start(final Activity a, final Slot s, String[] args) {
    drop(a, s);
    String path = args[1];
    boolean auto = args.length > 2 && args[2].equals("1");
    String headers = args.length > 3 ? args[3] : "";
    boolean light = args.length > 4 && args[4].equals("1");
    String prefAudio = args.length > 5 ? args[5] : "";
    String prefText = args.length > 6 ? args[6] : "";
    s.url = path;
    s.ended = false;
    s.vidW = 0;
    s.vidH = 0;
    s.live = false;
    s.buffering = true;
    s.retries = 0;
    DefaultHttpDataSource.Factory http = new DefaultHttpDataSource.Factory()
        .setAllowCrossProtocolRedirects(true)
        .setConnectTimeoutMs(8000)
        .setReadTimeoutMs(12000);
    HashMap<String, String> hs = new HashMap<String, String>();
    for (String line : headers.split("\n")) {
      int c = line.indexOf(':');
      if (c <= 0) continue;
      String name = line.substring(0, c).trim(), value = line.substring(c + 1).trim();
      if (name.equalsIgnoreCase("User-Agent")) http.setUserAgent(value);
      else hs.put(name, value);
    }
    if (!hs.isEmpty()) http.setDefaultRequestProperties(hs);
    // (a short start: the picture after 0.7 s of it is in, 2 s after a stall; 15 s kept at most,
    // and no more than 32 MB of it -- half of that for a second, small picture)
    DefaultLoadControl load = new DefaultLoadControl.Builder()
        .setBufferDurationsMs(5000, 15000, 700, 2000)
        .setTargetBufferBytes(light ? 16 * 1024 * 1024 : 32 * 1024 * 1024)
        .setPrioritizeTimeOverSizeThresholds(false)
        .build();
    DefaultTrackSelector tracks = new DefaultTrackSelector(a);
    DefaultTrackSelector.Parameters.Builder want = tracks.buildUponParameters();
    if (light) want.setMaxVideoSize(854, 480);
    if (prefAudio.length() > 0) want.setPreferredAudioLanguage(prefAudio);
    if (prefText.equals("off")) want.setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true);
    else if (prefText.length() > 0) want.setPreferredTextLanguage(prefText);
    tracks.setParameters(want.build());
    // (FFmpeg's sound decoders after the device's own, where the app has libffmpegJNI.so: a film
    // whose sound the device cannot decode -- AC-3, DTS, TrueHD -- is not silent)
    DefaultRenderersFactory renderers = new DefaultRenderersFactory(a)
        .setExtensionRendererMode(DefaultRenderersFactory.EXTENSION_RENDERER_MODE_ON)
        .setEnableDecoderFallback(true);
    final ExoPlayer p = new ExoPlayer.Builder(a, renderers)
        .setMediaSourceFactory(new DefaultMediaSourceFactory(new DefaultDataSource.Factory(a, http)))
        .setLoadControl(load)
        .setTrackSelector(tracks)
        .build();
    s.player = p;
    p.addListener(new Player.Listener() {
      @Override public void onPlayerError(PlaybackException e) {
        if (s.player != p) return;
        // (a stream that broke: tried again three times -- at the live edge when it fell behind it)
        if (s.retries < 3) {
          s.retries++;
          final boolean behind = e.errorCode == PlaybackException.ERROR_CODE_BEHIND_LIVE_WINDOW;
          main.postDelayed(new Runnable() { public void run() {
            try {
              if (s.player != p) return;
              if (behind) p.seekToDefaultPosition();
              p.prepare();
            } catch (Throwable t) { }
          }}, behind ? 100 : 1200);
          s.buffering = true;
          keep(s);
          post("buffering", s.key, "");
          return;
        }
        Throwable c = e.getCause();
        s.buffering = false;
        keep(s);
        post("error", s.key, "It cannot be played (" + e.getErrorCodeName() +
             (c != null && c.getMessage() != null ? ": " + clean(c.getMessage()) : "") + ")");
      }
      @Override public void onPlaybackStateChanged(int state) {
        if (s.player != p) return;
        s.buffering = state == Player.STATE_BUFFERING;
        if (state == Player.STATE_ENDED) s.ended = true;
        if (state == Player.STATE_READY) s.retries = 0;
        keep(s);
        if (state == Player.STATE_READY) post("ready", s.key, "");
        else if (state == Player.STATE_ENDED) post("ended", s.key, "");
        else if (state == Player.STATE_BUFFERING) post("buffering", s.key, "");
      }
      @Override public void onIsPlayingChanged(boolean playing) {
        if (s.player != p) return;
        keep(s);
        post(playing ? "playing" : "paused", s.key, "");
      }
      @Override public void onTracksChanged(Tracks t) {
        if (s.player == p) post("tracks", s.key, readTracks(s));
      }
      @Override public void onCues(CueGroup group) {
        if (s.player != p) return;
        StringBuilder b = new StringBuilder();
        for (Cue c : group.cues) {
          if (c.text != null) { if (b.length() > 0) b.append('\n'); b.append(c.text); }
        }
        String w = b.toString();
        post("cue", s.key, w.replace('\t', ' ').replace('\n', '\u0001'));
        if (s.words != null) {
          s.words.setText(w);
          s.words.setVisibility(s.cues && !s.under && w.length() > 0 ? View.VISIBLE : View.GONE);
        }
      }
      @Override public void onVideoSizeChanged(VideoSize v) {
        if (s.player != p || v.width <= 0 || v.height <= 0) return;
        s.vidW = Math.round(v.width * v.pixelWidthHeightRatio);
        s.vidH = v.height;
        fit(s);
        if (s.texture) RetroMedia.surfaceSize(s.key, v.width, v.height);
        post("size", s.key, s.vidW + "\t" + s.vidH);
      }
    });
    show(a, s);
    Uri uri = path.startsWith("/") ? Uri.fromFile(new java.io.File(path)) : Uri.parse(path);
    p.setMediaItem(MediaItem.fromUri(uri));
    p.setPlayWhenReady(auto && !s.hidden);
    p.prepare();
    keep(s);
    tick();
  }

  /** open (see start), play, pause, seek ms, speed x, volume 0..1, choose group track, textoff,
   *  shape 0/1/2, close -- each with the player's key first; state key: "position\tduration\t
   *  playing\tstate\tbuffering\tlive\tended" (ms; Player.STATE_*; 1/0). */
  public static String call(final Activity a, final String what, final String[] args) {
    final String key = args.length > 0 ? args[0] : "";
    if (what.equals("state")) {
      synchronized (states) {
        String s = states.get(key);
        return s == null ? "" : s;
      }
    }
    a.runOnUiThread(new Runnable() { public void run() {
      Slot s = slots.get(key);
      try {
        if (what.equals("open")) {
          if (s == null) { s = new Slot(key); slots.put(key, s); }
          boolean under = args.length > 7 && args[7].equals("1");
          boolean texture = args.length > 8 && args[8].equals("1");
          boolean hidden = args.length > 9 && args[9].equals("1");
          s.cues = !(args.length > 10 && args[10].equals("0"));
          boolean auto = args.length > 2 && args[2].equals("1");
          if (s.player != null && args[1].equals(s.url) && s.hidden && !hidden) {
            // (held, now shown: the same player, its picture given a place)
            s.hidden = false;
            s.under = under;
            s.texture = texture;
            show(a, s);
            s.player.setPlayWhenReady(auto);
            keep(s);
            return;
          }
          if (s.player != null && args[1].equals(s.url) && s.under == under && s.texture == texture &&
              s.hidden == hidden) return;
          s.under = under;
          s.texture = texture;
          s.hidden = hidden;
          start(a, s, args);
          return;
        }
        if (s == null || s.player == null) return;
        ExoPlayer p = s.player;
        if (what.equals("play")) {
          if (p.getPlaybackState() == Player.STATE_ENDED) { p.seekToDefaultPosition(); s.ended = false; }
          if (p.getPlayerError() != null) { s.retries = 0; p.prepare(); }
          p.play();
        } else if (what.equals("pause")) p.pause();
        else if (what.equals("seek")) { p.seekTo(Long.parseLong(args[1])); s.ended = false; }
        else if (what.equals("speed")) p.setPlaybackParameters(new PlaybackParameters(Float.parseFloat(args[1])));
        else if (what.equals("volume")) p.setVolume(Float.parseFloat(args[1]));
        else if (what.equals("shape")) { s.shape = Integer.parseInt(args[1]); fit(s); }
        else if (what.equals("choose")) {
          Tracks.Group g = p.getCurrentTracks().getGroups().get(Integer.parseInt(args[1]));
          p.setTrackSelectionParameters(p.getTrackSelectionParameters().buildUpon()
              .setTrackTypeDisabled(g.getType(), false)
              .setOverrideForType(new TrackSelectionOverride(g.getMediaTrackGroup(), Integer.parseInt(args[2])))
              .build());
        } else if (what.equals("textoff")) {
          p.setTrackSelectionParameters(p.getTrackSelectionParameters().buildUpon()
              .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true).build());
          if (s.words != null) s.words.setVisibility(View.GONE);
          post("cue", key, "");
        } else if (what.equals("close")) {
          drop(a, s);
          slots.remove(key);
          synchronized (states) { states.remove(key); }
          return;
        }
        keep(s);
      } catch (Throwable e) {
        post("error", key, "The player failed: " + clean(String.valueOf(e.getMessage())));
      }
    }});
    return "1";
  }
}
