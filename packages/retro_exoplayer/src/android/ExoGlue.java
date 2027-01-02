package org.retro.exoplayer;

import android.app.Activity;
import android.app.Application;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.view.Gravity;
import android.view.Surface;
import android.view.SurfaceView;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import android.widget.TextView;
import androidx.media3.common.AudioAttributes;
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
import androidx.media3.datasource.DataSource;
import androidx.media3.datasource.DataSpec;
import androidx.media3.datasource.DefaultHttpDataSource;
import androidx.media3.datasource.DataSink;
import androidx.media3.datasource.TeeDataSource;
import androidx.media3.datasource.TransferListener;
import androidx.media3.exoplayer.analytics.AnalyticsListener;
import androidx.media3.exoplayer.DefaultLoadControl;
import androidx.media3.exoplayer.DefaultRenderersFactory;
import androidx.media3.exoplayer.ExoPlayer;
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory;
import androidx.media3.exoplayer.trackselection.DefaultTrackSelector;
import java.util.HashMap;
import java.util.Locale;
import org.retro.RetroGlue;
import org.retro.RetroMedia;
import org.retro.RetroPlayback;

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
 *  0.3 (retroui 0.99.7): what it waits for while nothing shows -- connecting, reading the
 *  header, a key frame -- and a time out the app sets; the state posted when it changes (not
 *  asked each frame); the sounds no decoder here plays, and whether FFmpeg's are here.
 *
 *  0.4 (retroui 0.99.9): the subtitles' look (size, color, plate); what it plays at -- the bit
 *  rate, the frames dropped, the sound's format --; what it plays written to a file as it comes
 *  (a recording); the picture's shape changed while it plays.
 *
 *  0.7 (retroui 0.99.62, from Ramsa TV): the sound's place among the other apps' -- a call or
 *  another player pauses it, and it goes on after a call; headphones pulled out pause it --, the
 *  device and its network awake while it plays, and with the app away the kit's service of a sound
 *  that plays (RetroPlayback), so Android leaves it be.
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
    int boxW, boxH, vidW, vidH, retries, shape, timeoutMs;
    // (0.3: what nothing showing waits for -- connected, the tracks read, the first picture)
    volatile boolean connected;
    boolean tracksKnown, hasVideo, shown, timedOut;
    int pausedBy;                        // (0.8: 0 nobody, 1 the user or the app, 2 the audio focus, 3 headphones pulled out)
    long opened;
    String posted = "";
    Runnable reattach;
    // (0.4: the subtitles' look -- px, ARGB, ARGB; 0 the default --; what it plays at; a recording)
    float cueSize;
    int cueInk, cuePlate;
    boolean cueStyled;
    volatile long bitrate, estimate;
    volatile int dropped;
    String sound = "", postedStats = "";
    volatile java.io.OutputStream rec;
    volatile long recBytes;
    float volume = 1;
    Slot(String k) { key = k; }
  }

  private static final Handler main = new Handler(Looper.getMainLooper());
  private static final HashMap<String, Slot> slots = new HashMap<String, Slot>();       // (main thread)
  private static final HashMap<String, String> states = new HashMap<String, String>();  // (any thread)
  private static boolean ticking;

  private static void post(String event, String key, String data) {
    RetroGlue.post("exo", event, key + "\t" + data);
  }

  private static int parse(String t) {
    try { return Integer.parseInt(t.trim()); } catch (Throwable e) { return 0; }
  }

  private static String clean(String t) {
    return t == null ? "" : t.replace('\t', ' ').replace('|', ' ').replace(';', ' ').replace('\n', ' ');
  }

  /** What nothing showing waits for: "connect" (no answer yet), "header" (its first bytes in, its
   *  tracks not read), "key" (the tracks read, no picture yet); "" once it shows -- a sound alone
   *  once it is ready -- or when it stopped. */
  private static String waitsFor(Slot s, ExoPlayer p) {
    if (!s.shown && s.tracksKnown && !s.hasVideo && p.getPlaybackState() == Player.STATE_READY) s.shown = true;
    if (s.shown || s.timedOut || s.ended || p.getPlayerError() != null) return "";
    if (!s.connected) return "connect";
    return s.tracksKnown ? "key" : "header";
  }

  /** (0.8) Who paused it: 0 nobody -- it plays, it waits for more, it ended --, 1 the user or the app, 2 another
   *  app's sound (the audio focus gone; or for a moment, and it goes on by itself), 3 its sound had nowhere to go
   *  (headphones pulled out). */
  private static int pausedBy(Slot s, ExoPlayer p) {
    if (!p.getPlayWhenReady()) return s.ended ? 0 : s.pausedBy;
    int why = p.getPlaybackSuppressionReason();
    return why == Player.PLAYBACK_SUPPRESSION_REASON_NONE ? 0
         : why == Player.PLAYBACK_SUPPRESSION_REASON_TRANSIENT_AUDIO_FOCUS_LOSS ? 2 : 3;
  }

  /** (where it is: position, duration, playing, Player.STATE_*, buffering, live, ended, what it
   *  waits for, for how long, who paused it -- ms, 1 or 0; read by "state", and posted when it changes, so the
   *  app's frame asks nothing) */
  private static void keep(Slot s) {
    ExoPlayer p = s.player;
    if (p == null) return;
    long d = p.getDuration();
    s.live = p.isCurrentMediaItemLive() || p.isCurrentMediaItemDynamic();
    String w = waitsFor(s, p);
    long waited = w.length() > 0 ? SystemClock.uptimeMillis() - s.opened : 0;
    String st = Math.max(0, p.getCurrentPosition()) + "\t" + (d == C.TIME_UNSET || s.live ? 0 : Math.max(0, d)) +
                "\t" + (p.isPlaying() ? "1" : "0") + "\t" + p.getPlaybackState() + "\t" + (s.buffering ? "1" : "0") +
                "\t" + (s.live ? "1" : "0") + "\t" + (s.ended ? "1" : "0") + "\t" + w + "\t" + (waited / 250 * 250) +
                "\t" + pausedBy(s, p);
    synchronized (states) { states.put(s.key, st); }
    if (!st.equals(s.posted)) {
      s.posted = st;
      post("state", s.key, st);
    }
    // (0.4: what it plays at -- bits a second, the picture's or the network's estimate; frames
    // dropped; the sound's format; the bytes recorded -- posted when they change)
    String stats = (s.bitrate > 0 ? s.bitrate : s.estimate) + "\t" + s.dropped + "\t" + clean(s.sound) +
                   "\t" + s.recBytes;
    if (!stats.equals(s.postedStats)) {
      s.postedStats = stats;
      post("stats", s.key, stats);
    }
    // (nothing shown in the time the app gave: stopped, and said what it waited for)
    if (w.length() > 0 && s.timeoutMs > 0 && waited > s.timeoutMs && !s.hidden) {
      s.timedOut = true;
      try { p.stop(); } catch (Throwable t) { }
      s.buffering = false;
      post("error", s.key, "Nothing to show after " + (s.timeoutMs / 1000) + " s (" +
           (w.equals("connect") ? "no answer from it" : w.equals("header") ? "its header not read"
            : "no key frame") + ")");
      keep(s);
    }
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
    String nosound = "";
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
              s.bitrate = Math.max(0, f.bitrate);
            }
            continue;
          }
          if (type != C.TRACK_TYPE_AUDIO && type != C.TRACK_TYPE_TEXT) continue;
          if (!grp.isTrackSupported(i)) {
            // (a sound no decoder here plays: what it is, told -- "sounds")
            if (type == C.TRACK_TYPE_AUDIO) nosound += (nosound.length() > 0 ? ";" : "") +
                clean(f.sampleMimeType != null ? f.sampleMimeType : "?");
            continue;
          }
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
            if (grp.isTrackSelected(i))
              s.sound = (detail + (f.sampleRate > 0 ? " " + (f.sampleRate / 1000) + "." +
                         (f.sampleRate % 1000 / 100) + " kHz" : "")).replace(".0 kHz", " kHz").trim();
          } else if ((f.selectionFlags & C.SELECTION_FLAG_FORCED) != 0) detail = "Forced";
          else if ((f.roleFlags & (C.ROLE_FLAG_CAPTION | C.ROLE_FLAG_DESCRIBES_MUSIC_AND_SOUND)) != 0) detail = "CC";
          b.append(type == C.TRACK_TYPE_AUDIO ? "a" : "s").append('|').append(g).append('|').append(i).append('|')
           .append(clean(name)).append('|').append(grp.isTrackSelected(i) ? "1" : "0").append('|')
           .append(clean(detail)).append('|')
           .append(f.language == null || f.language.equals("und") ? "" : clean(f.language)).append(';');
        }
      }
    } catch (Throwable t) { }
    // (what a report of a silent film needs: the sounds that cannot be played, and whether
    // FFmpeg's decoders are here -- "sounds": "1|0\tmime;mime")
    boolean ff = false;
    try { ff = androidx.media3.decoder.ffmpeg.FfmpegLibrary.isAvailable(); } catch (Throwable t) { }
    post("format", s.key, fmt);
    post("sounds", s.key, (ff ? "1" : "0") + "\t" + nosound);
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
    styleWords(s);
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

  /** (0.4: the subtitles' look the app asked for -- "cuestyle" --, on the words of its own view) */
  private static void styleWords(Slot s) {
    if (s.words == null || !s.cueStyled) return;
    if (s.cueSize > 0) s.words.setTextSize(android.util.TypedValue.COMPLEX_UNIT_PX, s.cueSize);
    s.words.setTextColor(s.cueInk);
    s.words.setBackgroundColor(s.cuePlate);
  }

  /** (0.4: what the player reads written on to a file as it comes -- a recording: the pieces of a
   *  stream, not its playlists; an MPEG-TS stream, or HLS of TS pieces, plays back as it was) */
  static final class RecordSink implements DataSink {
    final Slot s;
    boolean on;
    RecordSink(Slot slot) { s = slot; }
    @Override public void open(DataSpec spec) {
      String path = spec.uri.getPath() == null ? "" : spec.uri.getPath().toLowerCase(Locale.US);
      on = s.rec != null && !path.endsWith(".m3u8") && !path.endsWith(".m3u") && !path.endsWith(".mpd");
    }
    @Override public void write(byte[] buf, int off, int len) {
      java.io.OutputStream o = s.rec;
      if (!on || o == null) return;
      try { o.write(buf, off, len); s.recBytes += len; } catch (Throwable t) { on = false; }
    }
    @Override public void close() { }
  }

  private static void stopRecording(Slot s) {
    java.io.OutputStream o = s.rec;
    s.rec = null;
    if (o != null) try { o.close(); } catch (Throwable t) { }
  }

  private static void drop(Activity a, Slot s) {
    stopRecording(s);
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
   *  timeout-ms -- headers "Name: value" lines; light: a second, small picture (half the buffer, 480 lines at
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
    s.connected = false;
    s.tracksKnown = false;
    s.hasVideo = false;
    s.shown = false;
    s.timedOut = false;
    s.opened = SystemClock.uptimeMillis();
    s.timeoutMs = args.length > 11 ? parse(args[11]) : 0;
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
    final DataSource.Factory up = new DefaultDataSource.Factory(a, http)
        .setTransferListener(new TransferListener() {
          // (the first answer -- a server's or a file's: "connect" is over)
          @Override public void onTransferInitializing(DataSource d, DataSpec sp, boolean net) { }
          @Override public void onTransferStart(DataSource d, DataSpec sp, boolean net) { s.connected = true; }
          @Override public void onBytesTransferred(DataSource d, DataSpec sp, boolean net, int n) { }
          @Override public void onTransferEnd(DataSource d, DataSpec sp, boolean net) { }
        });
    s.dropped = 0;
    s.bitrate = 0;
    s.estimate = 0;
    s.sound = "";
    // (0.4: what it reads teed to the recording, when there is one)
    DataSource.Factory teed = new DataSource.Factory() {
      @Override public DataSource createDataSource() { return new TeeDataSource(up.createDataSource(), new RecordSink(s)); }
    };
    final ExoPlayer p = new ExoPlayer.Builder(a, renderers)
        .setMediaSourceFactory(new DefaultMediaSourceFactory(teed))
        .setLoadControl(load)
        .setTrackSelector(tracks)
        .setHandleAudioBecomingNoisy(true)
        .build();
    s.player = p;
    s.volume = 1;
    place(s);
    if (a.checkSelfPermission("android.permission.WAKE_LOCK") == PackageManager.PERMISSION_GRANTED)
      p.setWakeMode(C.WAKE_MODE_NETWORK);
    watch(a);
    p.addAnalyticsListener(new AnalyticsListener() {
      @Override public void onDroppedVideoFrames(AnalyticsListener.EventTime t, int count, long elapsedMs) {
        if (s.player == p) s.dropped += count;
      }
      @Override public void onBandwidthEstimate(AnalyticsListener.EventTime t, int loadMs, long bytes, long estimate) {
        if (s.player == p) s.estimate = estimate;
      }
    });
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
        if (away) hold(a);
      }
      @Override public void onPlayWhenReadyChanged(boolean want, int why) {
        if (s.player != p) return;
        s.pausedBy = want || why == Player.PLAY_WHEN_READY_CHANGE_REASON_END_OF_MEDIA_ITEM ? 0
                   : why == Player.PLAY_WHEN_READY_CHANGE_REASON_AUDIO_FOCUS_LOSS ||
                     why == Player.PLAY_WHEN_READY_CHANGE_REASON_SUPPRESSED_TOO_LONG ? 2
                   : why == Player.PLAY_WHEN_READY_CHANGE_REASON_AUDIO_BECOMING_NOISY ? 3 : 1;
        keep(s);
        if (away) hold(a);
      }
      @Override public void onPlaybackSuppressionReasonChanged(int why) { if (s.player == p) keep(s); }
      @Override public void onIsPlayingChanged(boolean playing) {
        if (s.player != p) return;
        keep(s);
        post(playing ? "playing" : "paused", s.key, "");
      }
      @Override public void onTracksChanged(Tracks t) {
        if (s.player != p) return;
        if (!t.getGroups().isEmpty()) {
          s.tracksKnown = true;
          s.connected = true;
          s.hasVideo = t.containsType(C.TRACK_TYPE_VIDEO);
        }
        post("tracks", s.key, readTracks(s));
        keep(s);
      }
      @Override public void onRenderedFirstFrame() {
        if (s.player != p) return;
        s.shown = true;
        keep(s);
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

  /** (0.7) The sound is a film's. One that is heard asks for its place among the other apps'; a silent one
   *  -- a small picture beside another, a wall of them -- takes it from nobody. */
  private static void place(Slot s) {
    if (s.player == null) return;
    s.player.setAudioAttributes(new AudioAttributes.Builder().setUsage(C.USAGE_MEDIA)
        .setContentType(C.AUDIO_CONTENT_TYPE_MOVIE).build(), s.volume > 0);
  }

  // (0.7: the app's window out of sight -- not one made small, whose picture is on the screen --, and a stream
  // that is heard: under the kit's service, or Android stops the sound after a while. Asked as it goes: a moment
  // later Android 12 and newer let no app start one)
  private static boolean watching, away;

  private static boolean heard() {
    for (Slot s : slots.values()) {
      ExoPlayer p = s.player;
      if (p == null || s.hidden || s.volume <= 0 || !p.getPlayWhenReady()) continue;
      int st = p.getPlaybackState();
      if (st == Player.STATE_READY || st == Player.STATE_BUFFERING) return true;
    }
    return false;
  }

  private static void hold(Activity a) {
    try { RetroPlayback.hold(a, "stream", away && heard()); } catch (Throwable t) { }     // (an older kit: none)
  }

  private static void watch(final Activity mine) {
    if (watching) return;
    watching = true;
    mine.getApplication().registerActivityLifecycleCallbacks(new Application.ActivityLifecycleCallbacks() {
      @Override public void onActivityStopped(final Activity a) {
        if (a.getClass() != mine.getClass()) return;
        away = true;
        // (an app that pauses its film as it goes does it now: nothing to hold then)
        main.postDelayed(new Runnable() { public void run() { hold(a); }}, 300);
      }
      @Override public void onActivityStarted(Activity a) {
        if (a.getClass() != mine.getClass()) return;
        away = false;
        hold(a);
      }
      @Override public void onActivityCreated(Activity a, Bundle b) { }
      @Override public void onActivityResumed(Activity a) { }
      @Override public void onActivityPaused(Activity a) { }
      @Override public void onActivitySaveInstanceState(Activity a, Bundle b) { }
      @Override public void onActivityDestroyed(Activity a) { }
    });
  }

  /** open (see start), play, pause, seek ms, speed x, volume 0..1, choose group track, textoff,
   *  shape 0/1/2, cuestyle px ink plate (0.4), record path (0.4), stoprecord (0.4), close -- each
   *  with the player's key first; state key: "position\tduration\t
   *  playing\tstate\tbuffering\tlive\tended\twaits-for\twaited\tpaused-by" (ms; Player.STATE_*; 1/0; see
   *  keep), also posted as "state" when it changes. */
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
            s.timeoutMs = args.length > 11 ? parse(args[11]) : 0;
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
          if (p.getPlayerError() != null || s.timedOut) {
            s.retries = 0;
            if (s.timedOut) { s.timedOut = false; s.opened = SystemClock.uptimeMillis(); }
            p.prepare();
          }
          p.play();
        } else if (what.equals("pause")) p.pause();
        else if (what.equals("seek")) { p.seekTo(Long.parseLong(args[1])); s.ended = false; }
        else if (what.equals("speed")) p.setPlaybackParameters(new PlaybackParameters(Float.parseFloat(args[1])));
        else if (what.equals("volume")) {
          boolean was = s.volume > 0;
          s.volume = Float.parseFloat(args[1]);
          p.setVolume(s.volume);
          if (was != s.volume > 0) place(s);
        }
        else if (what.equals("shape")) { s.shape = Integer.parseInt(args[1]); fit(s); }
        else if (what.equals("cuestyle")) {
          s.cueSize = Float.parseFloat(args[1]);
          s.cueInk = (int) Long.parseLong(args[2]);
          s.cuePlate = (int) Long.parseLong(args[3]);
          s.cueStyled = true;
          styleWords(s);
        } else if (what.equals("record")) {
          stopRecording(s);
          s.recBytes = 0;
          s.rec = new java.io.BufferedOutputStream(new java.io.FileOutputStream(args[1]), 1 << 16);
        } else if (what.equals("stoprecord")) stopRecording(s);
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
          if (away) hold(a);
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
