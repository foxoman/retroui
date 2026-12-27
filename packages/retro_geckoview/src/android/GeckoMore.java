package org.retro.gecko;

import android.accessibilityservice.AccessibilityServiceInfo;
import android.app.Activity;
import android.content.Context;
import android.graphics.Bitmap;
import android.os.Bundle;
import android.os.CancellationSignal;
import android.os.Environment;
import android.os.ParcelFileDescriptor;
import android.print.PageRange;
import android.print.PrintAttributes;
import android.print.PrintDocumentAdapter;
import android.print.PrintDocumentInfo;
import android.print.PrintManager;
import android.view.accessibility.AccessibilityManager;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.util.Map;
import org.mozilla.geckoview.GeckoSession;
import org.mozilla.geckoview.MediaSession;
import org.mozilla.geckoview.WebResponse;

/** What a page plays, its files, its printing, and whether the device has a screen reader.
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net */
final class GeckoMore {
  private GeckoMore() { }

  static String s(String x) { return x == null ? "" : x; }

  static boolean png(Bitmap b, String path) {
    if (b == null) return false;
    try {
      File t = new File(path + ".new");
      FileOutputStream o = new FileOutputStream(t);
      (b.getConfig() == Bitmap.Config.HARDWARE ? b.copy(Bitmap.Config.ARGB_8888, false) : b).compress(Bitmap.CompressFormat.PNG, 100, o);
      o.close();
      return t.renameTo(new File(path));
    } catch (Throwable x) { return false; }
  }

  // ---- what it plays ------------------------------------------------------------------------------

  static MediaSession.Delegate media(final RetroGecko.Tab t) {
    return new MediaSession.Delegate() {
      @Override public void onActivated(GeckoSession g, MediaSession m) { t.media = m; }
      @Override public void onDeactivated(GeckoSession g, MediaSession m) {
        t.media = null;
        RetroGecko.post("media", RetroGecko.j("k", t.key, "off", true));
      }
      @Override public void onMetadata(GeckoSession g, MediaSession m, MediaSession.Metadata d) {
        RetroGecko.post("media", RetroGecko.j("k", t.key, "title", s(d.title), "artist", s(d.artist), "album", s(d.album)));
        if (d.artwork == null) return;
        final File dir = RetroGecko.app.getCacheDir();
        final String path = new File(dir, "gecko-art-" + t.key.hashCode() + "-" + (++t.arts) + ".png").getAbsolutePath();
        final File was = t.art;
        d.artwork.getBitmap(320).accept(b -> {
          if (!png(b, path)) return;
          t.art = new File(path);
          if (was != null) was.delete();
          RetroGecko.post("media", RetroGecko.j("k", t.key, "art", path));
        }, x -> { });
      }
      @Override public void onFeatures(GeckoSession g, MediaSession m, long f) {
        RetroGecko.post("media", RetroGecko.j("k", t.key, "next", (f & MediaSession.Feature.NEXT_TRACK) != 0,
            "prev", (f & MediaSession.Feature.PREVIOUS_TRACK) != 0, "seek", (f & MediaSession.Feature.SEEK_TO) != 0));
      }
      @Override public void onPlay(GeckoSession g, MediaSession m) { t.media = m; RetroGecko.post("media", RetroGecko.j("k", t.key, "on", true)); }
      @Override public void onPause(GeckoSession g, MediaSession m) { RetroGecko.post("media", RetroGecko.j("k", t.key, "on", false)); }
      @Override public void onStop(GeckoSession g, MediaSession m) { RetroGecko.post("media", RetroGecko.j("k", t.key, "on", false)); }
      @Override public void onPositionState(GeckoSession g, MediaSession m, MediaSession.PositionState p) {
        RetroGecko.post("media", RetroGecko.j("k", t.key, "at", p.position, "of", p.duration));
      }
    };
  }

  static void play(RetroGecko.Tab t, String what, String arg) {
    MediaSession m = t.media;
    if (m == null) return;
    switch (what) {
      case "play": m.play(); return;
      case "pause": m.pause(); return;
      case "stop": m.stop(); return;
      case "next": m.nextTrack(); return;
      case "previous": m.previousTrack(); return;
      case "seek": m.seekTo(Double.parseDouble(arg), false); return;
      default: return;
    }
  }

  // ---- files --------------------------------------------------------------------------------------

  static String header(WebResponse r, String name) {
    for (Map.Entry<String, String> e : r.headers.entrySet()) if (name.equalsIgnoreCase(e.getKey())) return e.getValue();
    return null;
  }

  /** A new file of `dir` called `name`, or "name (1)" and on where there is one: made as it is asked,
   *  so two downloads of one name that come together are two files. */
  static File apart(File dir, String name) throws Exception {
    dir.mkdirs();
    int dot = name.lastIndexOf('.');
    String a = dot > 0 ? name.substring(0, dot) : name, e = dot > 0 ? name.substring(dot) : "";
    File f = new File(dir, name);
    for (int i = 1; !f.createNewFile(); i++) f = new File(dir, a + " (" + i + ")" + e);
    return f;
  }

  /** A download: into the app's Downloads folder, told as it goes ("d" url, file, percent, done, its
   *  name, type and size). */
  static void download(final Activity a, final RetroGecko.Tab t, final WebResponse r) {
    final String url = r.uri;
    String type = header(r, "Content-Type"), len = header(r, "Content-Length");
    final String mime = type == null ? "" : type.split(";")[0].trim();
    long sz = -1;
    try { if (len != null) sz = Long.parseLong(len.trim()); } catch (Throwable x) { }
    final long size = sz;
    final String name = android.webkit.URLUtil.guessFileName(url, header(r, "Content-Disposition"), mime.length() == 0 ? null : mime);
    final InputStream in = r.body;
    if (in == null) {
      RetroGecko.note(t, "d" + url + "\u0003\u00030\u0003-1\u0003" + name + "\u0003" + mime + "\u0003" + size);
      return;
    }
    r.setReadTimeoutMillis(120000);
    new Thread(new Runnable() { public void run() {
      File file = null;
      String info = name + "\u0003" + mime + "\u0003" + size;
      long got = 0, said = 0;
      try {
        file = apart(a.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS), name);
        info = file.getName() + "\u0003" + mime + "\u0003" + size;
        String at = "d" + url + "\u0003" + file.getAbsolutePath() + "\u0003";
        RetroGecko.note(t, at + "0\u00030\u0003" + info);
        FileOutputStream o = new FileOutputStream(file);
        byte[] b = new byte[1 << 17];
        int n;
        while ((n = in.read(b)) > 0) {
          o.write(b, 0, n);
          got += n;
          long now = System.currentTimeMillis();
          if (now - said > 200) {
            said = now;
            RetroGecko.note(t, at + (size > 0 ? got * 100 / size : 0) + "\u00030\u0003" + info);
          }
        }
        o.close();
        RetroGecko.note(t, at + "100\u00031\u0003" + file.getName() + "\u0003" + mime + "\u0003" + got);
      } catch (Throwable x) {
        if (file != null) file.delete();
        RetroGecko.note(t, "d" + url + "\u0003\u00030\u0003-1\u0003" + info);
      } finally {
        try { in.close(); } catch (Throwable x) { }
      }
    }}).start();
  }

  /** The page printed: the engine's own PDF of it, given to Android's print dialog. */
  static void print(final Activity a, final InputStream in, final String title) {
    if (in == null) return;
    new Thread(() -> {
      try {
        final File f = new File(a.getCacheDir(), "gecko-print.pdf");
        FileOutputStream o = new FileOutputStream(f);
        copy(in, o);
        o.close();
        a.runOnUiThread(() -> ((PrintManager) a.getSystemService(Context.PRINT_SERVICE)).print(title, new PrintDocumentAdapter() {
          @Override public void onLayout(PrintAttributes x, PrintAttributes y, CancellationSignal c, LayoutResultCallback cb, Bundle e) {
            cb.onLayoutFinished(new PrintDocumentInfo.Builder(title + ".pdf").setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT).build(), true);
          }
          @Override public void onWrite(PageRange[] p, ParcelFileDescriptor to, CancellationSignal c, WriteResultCallback cb) {
            try {
              FileInputStream i = new FileInputStream(f);
              FileOutputStream w = new FileOutputStream(to.getFileDescriptor());
              copy(i, w);
              i.close();
              w.close();
              cb.onWriteFinished(new PageRange[] {PageRange.ALL_PAGES});
            } catch (Throwable x) { cb.onWriteFailed(String.valueOf(x)); }
          }
        }, null));
      } catch (Throwable x) { RetroGecko.trouble("print", x); }
    }).start();
  }

  /** The page as a PDF into `path`. */
  static void pdf(final RetroGecko.Tab t, final InputStream in, final String path) {
    if (in == null) return;
    new Thread(() -> {
      try {
        FileOutputStream o = new FileOutputStream(path);
        copy(in, o);
        o.close();
        RetroGecko.post("saved", RetroGecko.j("k", t.key, "path", path));
      } catch (Throwable x) { RetroGecko.trouble("pdf", x); }
    }).start();
  }

  private static void copy(InputStream in, FileOutputStream out) throws Exception {
    byte[] b = new byte[65536];
    int n;
    while ((n = in.read(b)) > 0) out.write(b, 0, n);
    in.close();
  }

  // ---- screen readers ------------------------------------------------------------------------------

  /** Whether a page's tree for helpers is wanted: a screen reader, a braille line, Switch or Voice
   *  Access is on. The engine makes that tree -- a second one of every page, made anew as it changes --
   *  as soon as any app of the device has an accessibility service: a launcher's gestures, a cleaner. */
  static boolean reader(Context c) {
    try {
      AccessibilityManager m = (AccessibilityManager) c.getSystemService(Context.ACCESSIBILITY_SERVICE);
      if (m == null || !m.isEnabled()) return false;
      if (m.isTouchExplorationEnabled()) return true;
      if (!m.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_BRAILLE).isEmpty()) return true;
      for (AccessibilityServiceInfo i : m.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK)) {
        String id = i.getId() == null ? "" : i.getId().toLowerCase(java.util.Locale.ROOT);
        for (String w : new String[] {"talkback", "voiceaccess", "voiceassist", "switchaccess", "screenreader", "selecttospeak", "accessibility.reader"})
          if (id.contains(w)) return true;
      }
    } catch (Throwable x) { }
    return false;
  }
}
