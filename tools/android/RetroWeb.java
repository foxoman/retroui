package org.retro;

import android.app.Activity;
import android.app.Application;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.PixelFormat;
import android.net.Uri;
import android.os.Bundle;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowManager;
import android.app.DownloadManager;
import android.content.Context;
import android.graphics.Canvas;
import android.os.Environment;
import android.print.PrintManager;
import android.webkit.CookieManager;
import android.webkit.GeolocationPermissions;
import android.webkit.JavascriptInterface;
import android.webkit.MimeTypeMap;
import android.webkit.PermissionRequest;
import android.webkit.URLUtil;
import android.webkit.ValueCallback;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.graphics.Rect;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.view.Choreographer;
import android.view.PixelCopy;
import android.view.ViewTreeObserver;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import android.webkit.WebChromeClient;
import android.webkit.WebSettings;
import android.webkit.WebStorage;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;
import java.util.ArrayList;
import java.util.HashMap;

/** Web pages: the system's WebView over a part of the window (webView in
 *  src/retroui/htmlview.nim), reached as "web.show", "web.hide",
 *  "web.close", "web.back", "web.forward", "web.reload", "web.stop",
 *  "web.run", "web.allow", "web.zoom", "web.script" (the app's script for
 *  each page), "web.clear" (cookies, storage, caches) and "web.info" through
 *  RetroActivity.uirelaysCall. The page's scripts post to the app with
 *  retro.post(text); what they post comes with "web.info".
 *
 *  NativeActivity reads the window's input itself: a WebView inside the
 *  window would never get a touch. So each page lives in a small panel
 *  window of its own over the activity, placed where the app draws it
 *  (window pixels). The panel takes the keyboard only once it is touched
 *  (the app's own text boxes keep theirs until then) and gives it back on a
 *  touch outside it. Back goes back in the page; with no page before, the
 *  app is told (web.info) and the keyboard goes back to it. */
public final class RetroWeb {
  private RetroWeb() { }

  static final class Web {
    Activity act;
    WebView view;
    Root root;
    WindowManager.LayoutParams lp;
    boolean added;
    boolean hidden;                    // added, but out of sight and out of the touches' way
    boolean placedUnder;               // laid under the app's picture (RetroUnder, 0.99)
    String key = "";
    String loaded = "";
    volatile String url = "", title = "";
    volatile int progress = 100;
    volatile boolean canBack, canForward, backOut;
    volatile String[] hosts = new String[0];
    volatile String permit = "";       // what the page may use: "camera,microphone,location"
    String start = "";                 // the app's script for each page ("web.script")
    final Object[] ownName = new Object[2];   // (0.99.61: what its requests said of it before `webUserAgent`)
    volatile int kept;                 // requests the block list refused since the last info
    volatile boolean full;             // its video (or other element) full screen
    final ArrayList<String> notes = new ArrayList<String>();   // "m" text, "b" address,
                                       // "p" a permission refused, "d" a download
    final ArrayList<long[]> downloads = new ArrayList<long[]>();   // DownloadManager ids
    final ArrayList<String> downloadUrls = new ArrayList<String>();
    // (0.99.19) a page drawn in the app's frame: laid under the app's picture, its part of the
    // window copied as it draws (PixelCopy), the newest copy taken by the app ("web.picture")
    volatile boolean framed;
    Bitmap frame, spare;               // the newest copy; the one copied into next
    int frameVer, frameX, frameY;      // its number; where it starts in the page (a part off the window)
    boolean copying, drawnAgain;       // a copy on its way; the page drew again meanwhile
    long postedAt;                     // when the app was last woken for a copy
    ViewTreeObserver.OnDrawListener onDraw;
    int[] pixels;                      // (the copy's pixels as the app takes them, kept)
    byte[] sent;
    // (0.99.21, Android 10 and later, the app drawing with Vulkan) the page drawn into
    // HardwareBuffers the GPU reads in place -- no copy through the processor: its root's drawing
    // made into an ImageReader's Surface instead of the window's (the page lies under the app's
    // picture: nothing of it was seen there), the newest buffer taken by the app ("web.hbTake",
    // "web.buffer")
    boolean hb;
    android.media.ImageReader reader;
    android.view.Surface surface;
    int rw, rh, hbVer;
    final ArrayList<android.media.Image> held = new ArrayList<android.media.Image>();
    final ArrayList<Object> heldBufs = new ArrayList<Object>();
    Object now;                        // (the newest HardwareBuffer the app was told of)
    volatile boolean gone;             // (0.99.19) its engine gone: made afresh when shown again
    // (0.99.32) a browser's: its icon (a PNG's path), how safely it came (1 https, 2 http, 3 its
    // certificate wrong), what find in page looks for, where the finger was last (a menu's place)
    volatile String favicon = "";
    volatile boolean iconTold = true;
    volatile int security;
    String findText = "";
    volatile float touchX, touchY;
    final ArrayList<String> downloadInfo = new ArrayList<String>();   // name \3 type \3 size
  }

  /** (0.99.19) Whether a page can be drawn in the app's frame here: laid under its picture, its
   *  pixels copied from the window (Android 8 and later). */
  static boolean canFrame(Activity a) {
    return Build.VERSION.SDK_INT >= 26 && RetroUnder.canPlace(a);
  }

  /** (0.99.21) The page's buffers made for its size: an ImageReader of HardwareBuffers the GPU
   *  samples and draws into, made again for another size. On the UI thread. */
  static void hbReader(Web wb, int w, int h) {
    if (Build.VERSION.SDK_INT < 29 || w <= 0 || h <= 0) return;
    synchronized (wb) {
      if (wb.reader != null && wb.rw == w && wb.rh == h) return;
      hbLetGo(wb);
      wb.reader = android.media.ImageReader.newInstance(w, h, PixelFormat.RGBA_8888, 4,
          android.hardware.HardwareBuffer.USAGE_GPU_SAMPLED_IMAGE |
          android.hardware.HardwareBuffer.USAGE_GPU_COLOR_OUTPUT);
      wb.surface = wb.reader.getSurface();
      wb.rw = w;
      wb.rh = h;
    }
  }

  static void hbLetGo(Web wb) {
    synchronized (wb) {
      for (android.media.Image i : wb.held) i.close();
      for (Object b : wb.heldBufs) ((android.hardware.HardwareBuffer) b).close();
      wb.held.clear();
      wb.heldBufs.clear();
      wb.now = null;
      if (wb.reader != null) wb.reader.close();
      wb.reader = null;
      wb.surface = null;
      wb.rw = 0;
      wb.rh = 0;
    }
  }

  /** (the buffers' Surface the root draws into now, made for its size; null: the window's) */
  static android.view.Surface hbSurface(View root, Web wb) {
    if (!wb.hb || !wb.framed || Build.VERSION.SDK_INT < 29) return null;
    int w = root.getWidth(), h = root.getHeight();
    if (w <= 0 || h <= 0) return null;
    hbReader(wb, w, h);
    synchronized (wb) {
      return wb.surface != null && wb.surface.isValid() ? wb.surface : null;
    }
  }

  /** (a drawing of the page went into the buffers: its number, the app woken) */
  static void hbDrew(Web wb) {
    synchronized (wb) { wb.hbVer++; }
    long now = SystemClock.uptimeMillis();
    if (now - wb.postedAt > 500) {
      wb.postedAt = now;
      RetroActivity.posted();
    }
  }

  /** (0.99.21) "web.hbTake": key -- the newest buffer of the page taken: "1", its width, height
   *  and number; "0" when none came. From the native thread. */
  static String hbTake(String key) {
    Web wb;
    synchronized (webs) { wb = webs.get(key); }
    if (wb == null) return "0";
    synchronized (wb) {
      android.media.Image img = null;
      try { if (wb.reader != null) img = wb.reader.acquireLatestImage(); } catch (Throwable e) { }
      if (img == null) return wb.now == null ? "0" : "1\t" + wb.rw + "\t" + wb.rh + "\t" + wb.hbVer + "\tsame";
      if (Build.VERSION.SDK_INT >= 33) {
        // (the page's drawing done before the GPU reads it)
        try {
          android.hardware.SyncFence f = img.getFence();
          if (f.isValid()) f.awaitForever();
          f.close();
        } catch (Throwable e) { }
      }
      android.hardware.HardwareBuffer b = img.getHardwareBuffer();
      if (b == null) { img.close(); return "0"; }
      wb.held.add(img);
      wb.heldBufs.add(b);
      wb.now = b;
      // (three kept: a frame in flight may read the two before the newest)
      while (wb.held.size() > 3) {
        wb.held.remove(0).close();
        ((android.hardware.HardwareBuffer) wb.heldBufs.remove(0)).close();
      }
      return "1\t" + b.getWidth() + "\t" + b.getHeight() + "\t" + wb.hbVer;
    }
  }

  /** (0.99.21, RetroActivity.uirelaysObject, "web.buffer"): the page's newest buffer taken. */
  static Object hbBuffer(String key) {
    Web wb;
    synchronized (webs) { wb = webs.get(key); }
    if (wb == null) return null;
    synchronized (wb) { return wb.now; }
  }

  /** (0.99.19) The page's copies on or off. On the UI thread. */
  static void frameOn(final Activity act, final Web wb, boolean on) {
    wb.framed = on;
    if (!on || !wb.hb) hbLetGo(wb);
    if (wb.hb && on) {
      // (0.99.21: its drawing goes into the buffers; no copies of the window)
      wb.root.invalidate();
      return;
    }
    if (on && wb.onDraw == null) {
      wb.onDraw = new ViewTreeObserver.OnDrawListener() {
        public void onDraw() { frameSoon(act, wb); }
      };
      wb.root.getViewTreeObserver().addOnDrawListener(wb.onDraw);
    }
    if (on) frameSoon(act, wb);
  }

  /** (the page drew: copied once that frame is on the window -- one copy at a time, the next
   *  when it drew again meanwhile) */
  static void frameSoon(final Activity act, final Web wb) {
    if (!wb.framed) return;
    if (wb.copying) { wb.drawnAgain = true; return; }
    wb.copying = true;
    Choreographer.getInstance().postFrameCallback(new Choreographer.FrameCallback() {
      public void doFrame(long nanos) { copyFrame(act, wb); }
    });
  }

  static void copyFrame(final Activity act, final Web wb) {
    View r = wb.root;
    int w = r.getWidth(), h = r.getHeight();
    if (!wb.framed || w <= 0 || h <= 0 || r.getVisibility() != View.VISIBLE || r.getWindowToken() == null) {
      wb.copying = false;
      return;
    }
    int[] at = new int[2];
    r.getLocationInWindow(at);
    View decor = act.getWindow().getDecorView();
    final Rect src = new Rect(at[0], at[1], at[0] + w, at[1] + h);
    // (the part of the page on the window: the rest is not drawn there)
    if (!src.intersect(0, 0, decor.getWidth(), decor.getHeight())) { wb.copying = false; return; }
    Bitmap b = wb.spare;
    if (b == null || b.getWidth() != src.width() || b.getHeight() != src.height())
      b = Bitmap.createBitmap(src.width(), src.height(), Bitmap.Config.ARGB_8888);
    final Bitmap into = b;
    final int ox = src.left - at[0], oy = src.top - at[1];
    try {
      PixelCopy.request(act.getWindow(), src, into, new PixelCopy.OnPixelCopyFinishedListener() {
        public void onPixelCopyFinished(int result) {
          if (result == PixelCopy.SUCCESS) {
            synchronized (wb) {
              wb.spare = wb.frame;
              wb.frame = into;
              wb.frameX = ox;
              wb.frameY = oy;
              wb.frameVer++;
            }
            // (the app woken for it at most twice a second: it looks often itself while it changes)
            long now = SystemClock.uptimeMillis();
            if (now - wb.postedAt > 500) {
              wb.postedAt = now;
              RetroActivity.posted();
            }
          } else wb.spare = into;
          wb.copying = false;
          if (wb.drawnAgain) {
            wb.drawnAgain = false;
            frameSoon(act, wb);
          }
        }
      }, new Handler(Looper.getMainLooper()));
    } catch (Throwable t) { wb.copying = false; }
  }

  /** (0.99.19) "web.picture": key, the copy the app has -- the newest when it is newer: its width,
   *  height, number, and where it starts in the page (four bytes each, little-endian), then its
   *  pixels as the app's (0xAARRGGBB); nothing when none is newer. From the native thread. */
  static byte[] pictureBytes(String arg) {
    String[] p = arg.split("\t", -1);
    Web wb;
    synchronized (webs) { wb = webs.get(p[0]); }
    if (wb == null) return new byte[0];
    int seen = 0;
    try { seen = p.length > 1 ? Integer.parseInt(p[1]) : 0; } catch (Throwable t) { }
    synchronized (wb) {
      Bitmap b = wb.frame;
      if (b == null || wb.frameVer == seen) return new byte[0];
      int w = b.getWidth(), h = b.getHeight();
      if (wb.pixels == null || wb.pixels.length != w * h) wb.pixels = new int[w * h];
      b.getPixels(wb.pixels, 0, w, 0, 0, w, h);
      if (wb.sent == null || wb.sent.length != 20 + w * h * 4) wb.sent = new byte[20 + w * h * 4];
      ByteBuffer bb = ByteBuffer.wrap(wb.sent).order(ByteOrder.LITTLE_ENDIAN);
      bb.putInt(w).putInt(h).putInt(wb.frameVer).putInt(wb.frameX).putInt(wb.frameY);
      bb.asIntBuffer().put(wb.pixels);
      return wb.sent;
    }
  }

  /** The app's own pages (web.appFolder): served at
   *  https://appassets.androidplatform.net/app/PATH, an address of their own. */
  static volatile String appFolder = "";
  static final String APP_PREFIX = "https://appassets.androidplatform.net/app/";

  static WebResourceResponse appFile(String url) {
    if (appFolder.length() == 0 || !url.startsWith(APP_PREFIX)) return null;
    String p = Uri.parse(url).getPath();
    if (p == null) return null;
    p = p.substring("/app/".length() - 1);
    while (p.startsWith("/")) p = p.substring(1);
    if (p.length() == 0) p = "index.html";
    if (p.contains("..")) return null;
    File f = new File(appFolder, p);
    if (f.isDirectory()) f = new File(f, "index.html");
    if (!f.isFile()) return new WebResourceResponse("text/plain", "utf-8", 404, "Not found",
        null, new java.io.ByteArrayInputStream(new byte[0]));
    String ext = MimeTypeMap.getFileExtensionFromUrl(f.getName());
    String mime = ext == null ? null : MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext.toLowerCase());
    if (mime == null) mime = f.getName().endsWith(".js") ? "text/javascript" : "application/octet-stream";
    try {
      return new WebResourceResponse(mime, "utf-8", new FileInputStream(f));
    } catch (Throwable t) { return null; }
  }

  /** What every page is kept from fetching (web.block): the sites of these
   *  hosts and those under them, and the addresses the patterns match. */
  static volatile java.util.HashSet<String> blockHosts = new java.util.HashSet<String>();
  static volatile java.util.regex.Pattern[] blockPatterns = new java.util.regex.Pattern[0];
  static volatile java.util.HashSet<String> blockSpared = new java.util.HashSet<String>();

  static boolean under(String h, java.util.HashSet<String> sites) {
    if (h == null || sites.isEmpty()) return false;
    h = h.toLowerCase();
    while (true) {                     // (the host, then each site it is under)
      if (sites.contains(h)) return true;
      int dot = h.indexOf('.');
      if (dot < 0) return false;
      h = h.substring(dot + 1);
    }
  }

  static boolean blocked(Uri u, String page) {
    if (!blockSpared.isEmpty() && under(Uri.parse(page).getHost(), blockSpared)) return false;
    if (under(u.getHost(), blockHosts)) return true;
    if (blockPatterns.length > 0) {
      String s = u.toString();
      for (java.util.regex.Pattern p : blockPatterns) if (p.matcher(s).find()) return true;
    }
    return false;
  }

  /** A page's video (or other element) in full screen: its view over the
   *  whole screen, in a window of its own, until the page or Back ends it. */
  static FrameLayout fullBox;
  static WebChromeClient.CustomViewCallback fullDone;
  static Web fullWeb;

  static void endFull(Activity a) {
    if (fullWeb != null) fullWeb.full = false;
    fullWeb = null;
    if (fullBox == null) return;
    try { a.getWindowManager().removeView(fullBox); } catch (Throwable t) { }
    fullBox = null;
    WebChromeClient.CustomViewCallback cb = fullDone;
    fullDone = null;
    if (cb != null) try { cb.onCustomViewHidden(); } catch (Throwable t) { }
  }

  @SuppressWarnings("deprecation")
  static void showFull(final Activity a, Web w, android.view.View view,
                       WebChromeClient.CustomViewCallback cb) {
    endFull(a);
    fullWeb = w;
    w.full = true;
    FrameLayout box = new FrameLayout(a) {
      @Override
      public boolean dispatchKeyEvent(KeyEvent e) {
        if (e.getKeyCode() == KeyEvent.KEYCODE_BACK) {
          if (e.getAction() == KeyEvent.ACTION_UP) endFull(a);
          return true;
        }
        return super.dispatchKeyEvent(e);
      }
    };
    // (Back as Android 16 says it: RetroActivity.onBack)
    RetroActivity.onBackOfView(box, new Runnable() { public void run() { endFull(a); } });
    box.setBackgroundColor(0xFF000000);
    box.addView(view, new FrameLayout.LayoutParams(-1, -1));
    WindowManager.LayoutParams lp = new WindowManager.LayoutParams(
        WindowManager.LayoutParams.TYPE_APPLICATION_PANEL,
        WindowManager.LayoutParams.FLAG_FULLSCREEN | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
        PixelFormat.OPAQUE);
    lp.token = a.getWindow().getDecorView().getWindowToken();
    if (lp.token == null) { try { cb.onCustomViewHidden(); } catch (Throwable t) { } return; }
    box.setSystemUiVisibility(android.view.View.SYSTEM_UI_FLAG_FULLSCREEN
        | android.view.View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
        | android.view.View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY);
    box.setFocusable(true);
    box.setFocusableInTouchMode(true);
    try {
      a.getWindowManager().addView(box, lp);
      fullBox = box;
      fullDone = cb;
      box.requestFocus();
    } catch (Throwable t) { try { cb.onCustomViewHidden(); } catch (Throwable u) { } }
  }

  static boolean permitted(Web w, String what) {
    for (String p : w.permit.split(",")) if (p.trim().equals(what)) return true;
    return false;
  }

  static void refused(Web w, String what) {
    synchronized (w.notes) { w.notes.add("p" + what); }
    told();
  }

  /** (0.99.33) The app told a page changed: it takes the page then, not every second. */
  static void told() {
    try { RetroActivity.nativeWebChanged(); } catch (Throwable t) { }
  }

  /** <input type=file>: the system's picker, its answer from the activity. */
  static ValueCallback<Uri[]> pickCallback;
  static final int PICK_FILES = 4245;

  public static boolean onResult(int request, int result, Intent data) {
    if (request != PICK_FILES || pickCallback == null) return false;
    Uri[] uris = null;
    if (result == Activity.RESULT_OK && data != null) {
      if (data.getClipData() != null) {
        int n = data.getClipData().getItemCount();
        uris = new Uri[n];
        for (int i = 0; i < n; i++) uris[i] = data.getClipData().getItemAt(i).getUri();
      } else if (data.getData() != null) uris = new Uri[] { data.getData() };
    }
    pickCallback.onReceiveValue(uris);
    pickCallback = null;
    return true;
  }

  /** retro.post(text) in the page's scripts. */
  static final class Bridge {
    final Web web;
    Bridge(Web w) { web = w; }
    @JavascriptInterface
    public void post(String m) {
      synchronized (web.notes) { web.notes.add("m" + (m == null ? "" : m)); }
      told();
    }
  }

  /** May the page open `url` (its host one of the allowed, or under one)? */
  static boolean allowed(Web w, String url) {
    String[] hs = w.hosts;
    if (hs.length == 0) return true;
    String host;
    try { host = Uri.parse(url).getHost(); } catch (Throwable t) { host = null; }
    if (host == null) return true;
    host = host.toLowerCase();
    for (String h : hs) {
      String x = h.trim().toLowerCase();
      if (x.length() > 0 && (host.equals(x) || host.endsWith("." + x))) return true;
    }
    return false;
  }

  static final HashMap<String, Web> webs = new HashMap<String, Web>();
  /** The app's script for every page of a view, run as each page starts ("web.script"). */
  static final HashMap<String, String> starts = new HashMap<String, String>();
  /** (0.99.44) Each page's corners, rounded this many pixels ("web.round"): kept for when it is made. */
  static final HashMap<String, Integer> rounds = new HashMap<String, Integer>();

  /** (0.99.44) The page's corners rounded `px` pixels, its view clipped to them (0: square) -- a
   *  trailer in a rounded card. */
  static void roundOf(Web w, final int px) {
    if (Build.VERSION.SDK_INT < 21 || w.root == null) return;
    if (px <= 0) {
      w.root.setClipToOutline(false);
      return;
    }
    w.root.setOutlineProvider(new android.view.ViewOutlineProvider() {
      @Override
      public void getOutline(View v, android.graphics.Outline o) {
        o.setRoundRect(0, 0, v.getWidth(), v.getHeight(), px);
      }
    });
    w.root.setClipToOutline(true);
  }
  // (0.99.32) each page's own settings ("web.set": ua, desktop, dark), kept to be put on it each
  // time it is made; a page let go of (asleep): its history and place ("web.suspend")
  static final HashMap<String, HashMap<String, String>> settings = new HashMap<String, HashMap<String, String>>();
  static final HashMap<String, Bundle> asleep = new HashMap<String, Bundle>();
  // (0.99.42) the address each page asleep had: woken for another, that one is loaded
  static final HashMap<String, String> asleepAt = new HashMap<String, String>();
  // (0.99.32) the rules of each request ("web.rules": pattern, allow / block / redirect, to) and the
  // scripts and styles of each site's pages ("web.inject": site, at its start, script, style)
  static volatile String[][] rules = new String[0][];
  /** (0.99.33) The app's shortcuts kept from its pages ("web.keys"): Android's key code and its
   *  Ctrl (1), Alt (2), Shift (4), Meta (8) -- the page never sees them, the app is told ("K"). */
  static volatile int[][] appKeys = new int[0][];

  static int metaOf(KeyEvent e) {
    return (e.isCtrlPressed() ? 1 : 0) | (e.isAltPressed() ? 2 : 0) | (e.isShiftPressed() ? 4 : 0) |
           (e.isMetaPressed() ? 8 : 0);
  }

  /** (0.99.33) The index of the app's shortcut this key is, -1 none. */
  static int appKey(int code, KeyEvent e) {
    int[][] ks = appKeys;
    int m = metaOf(e);
    for (int i = 0; i < ks.length; i++) if (ks[i][0] == code && ks[i][1] == m) return i;
    return -1;
  }
  static volatile String[][] injections = new String[0][];

  /** (0.99.32) A rule's or an injection's pattern matches `url`: "" any; with "*" the whole address
   *  ("*://*.site.com/ads/*"); else the site and those under it. */
  static boolean matches(String pattern, String url) {
    if (pattern.length() == 0) return true;
    if (url == null) return false;
    if (pattern.indexOf('*') >= 0) {
      StringBuilder rx = new StringBuilder();
      for (char c : pattern.toCharArray()) {
        if (c == '*') rx.append(".*");
        else if ("\\.[]{}()+-?^$|".indexOf(c) >= 0) rx.append('\\').append(c);
        else rx.append(c);
      }
      try { return java.util.regex.Pattern.compile(rx.toString(), java.util.regex.Pattern.CASE_INSENSITIVE).matcher(url).matches(); }
      catch (Throwable t) { return false; }
    }
    String host = "";
    try { host = Uri.parse(url).getHost(); } catch (Throwable t) { }
    if (host == null) return false;
    host = host.toLowerCase();
    String p = pattern.toLowerCase();
    return host.equals(p) || host.endsWith("." + p);
  }

  /** (0.99.32) The first rule for `url`: its action ("allow", "block", "redirect") and where to,
   *  null none. */
  static String[] ruleFor(String url) {
    for (String[] r : rules) if (r.length >= 2 && matches(r[0], url)) return r;
    return null;
  }

  /** (0.99.32) The scripts and styles of the site of `url`, at its start or at its end: one script. */
  static String injectFor(String url, boolean atStart) {
    StringBuilder j = new StringBuilder();
    for (String[] it : injections) {
      if (it.length < 4 || !matches(it[0], url) || it[1].equals("1") != atStart) continue;
      if (it[3].length() > 0) {
        j.append("(function(){var s=document.createElement('style');s.textContent=")
         .append(org.json.JSONObject.quote(it[3]))
         .append(";(document.head||document.documentElement).appendChild(s);})();");
      }
      if (it[2].length() > 0) j.append(it[2]).append(';');
    }
    return j.toString();
  }

  /** (0.99.32) A page's own settings put on its view: what it calls itself, a computer's pages,
   *  dark. */
  static void applySettings(Web w) {
    HashMap<String, String> m;
    synchronized (settings) { m = settings.get(w.key); }
    if (m == null) return;
    WebSettings s = w.view.getSettings();
    String ua = m.get("ua");
    boolean desktop = "1".equals(m.get("desktop"));
    try {
      String agent = ua != null && ua.length() > 0 ? ua
          : desktop ? RetroWebName.desktop(WebSettings.getDefaultUserAgent(w.act)) : null;
      RetroWebName.put(w.act, s, agent, w.ownName);
      s.setUseWideViewPort(true);
      s.setLoadWithOverviewMode(true);
    } catch (Throwable t) { }
    boolean dark = "1".equals(m.get("dark"));
    try {
      if (Build.VERSION.SDK_INT >= 33) s.setAlgorithmicDarkeningAllowed(dark);
      else if (Build.VERSION.SDK_INT >= 29) s.setForceDark(dark ? WebSettings.FORCE_DARK_ON : WebSettings.FORCE_DARK_OFF);
    } catch (Throwable t) { }
  }

  /** (0.99.32) A long press or a right click on the page: what is under it told ("C"). */
  static boolean menuAt(Web w) {
    WebView.HitTestResult h = w.view.getHitTestResult();
    if (h == null) return false;
    int t = h.getType();
    String extra = h.getExtra() == null ? "" : h.getExtra();
    String link = "", image = "";
    if (t == WebView.HitTestResult.SRC_ANCHOR_TYPE) link = extra;
    else if (t == WebView.HitTestResult.IMAGE_TYPE) image = extra;
    else if (t == WebView.HitTestResult.SRC_IMAGE_ANCHOR_TYPE) {
      image = extra;
      // (the link round the picture: asked of the page)
      android.os.Message msg = new Handler(Looper.getMainLooper()).obtainMessage();
      w.view.requestFocusNodeHref(msg);
      String href = msg.getData().getString("url");
      if (href != null) link = href;
    } else return false;           // (text: the system's own selection and its menu)
    synchronized (w.notes) {
      w.notes.add("C" + (int) w.touchX + "\u0003" + (int) w.touchY + "\u0003" + link + "\u0003" + image + "\u0003");
    }
    told();
    return true;
  }
  static boolean watching;

  static final class Root extends FrameLayout {
    final Web web;
    Root(Activity a, Web w) { super(a); web = w; }

    /** (0.99.21) Drawn into the HardwareBuffers' Surface while the page is framed so -- not into
     *  the window's, under the app's picture where it was not seen --, then the app woken. */
    @Override
    public void draw(Canvas c) {
      android.view.Surface sf = hbSurface(this, web);
      if (sf == null) {
        super.draw(c);
        return;
      }
      try {
        Canvas hc = sf.lockHardwareCanvas();
        try {
          hc.drawColor(0, android.graphics.PorterDuff.Mode.CLEAR);
          super.draw(hc);
        } finally {
          sf.unlockCanvasAndPost(hc);
        }
        hbDrew(web);
      } catch (Throwable t) {
        super.draw(c);
      }
    }

    @Override
    public void onDescendantInvalidated(View child, View target) {
      super.onDescendantInvalidated(child, target);
      // (the page drew again: this root's own drawing asked for, which takes it into the buffers)
      if (web.hb && web.framed) invalidate();
    }

    @Override
    public boolean dispatchTouchEvent(MotionEvent e) {
      if (e.getActionMasked() == MotionEvent.ACTION_OUTSIDE) {
        focusable(web, false);
        return false;
      }
      if (e.getActionMasked() == MotionEvent.ACTION_DOWN) focusable(web, true);
      return super.dispatchTouchEvent(e);
    }

    @Override
    public boolean dispatchKeyEvent(KeyEvent e) {
      if (e.getKeyCode() == KeyEvent.KEYCODE_BACK) {
        if (e.getAction() == KeyEvent.ACTION_UP) back();
        return true;
      }
      return super.dispatchKeyEvent(e);
    }

    /** (Back in the page: its page before, or, at its first, back out to the app) */
    void back() {
      if (web.view.canGoBack()) web.view.goBack();
      else {
        web.backOut = true;
        focusable(web, false);
      }
    }
  }

  static void focusable(Web w, boolean on) {
    if (w.lp == null) return;
    int f = w.lp.flags;
    int nf = on ? (f & ~WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE)
                : (f | WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE);
    if (nf == f) return;
    w.lp.flags = nf;
    if (w.added) {
      try { w.act.getWindowManager().updateViewLayout(w.root, w.lp); } catch (Throwable t) { }
    }
  }

  /** Pages pause with the activity and go with it. */
  static void watch(final Activity a) {
    if (watching) return;
    watching = true;
    a.getApplication().registerActivityLifecycleCallbacks(
        new Application.ActivityLifecycleCallbacks() {
          public void onActivityPaused(Activity x) {
            for (Web w : all(x)) {
              try { w.view.onPause(); } catch (Throwable t) { }
            }
          }
          public void onActivityResumed(Activity x) {
            for (Web w : all(x)) {
              try { if (w.added && !w.hidden) w.view.onResume(); } catch (Throwable t) { }
            }
          }
          public void onActivityDestroyed(Activity x) {
            for (Web w : all(x)) {
              try {
                remove(w);
                w.view.destroy();
              } catch (Throwable t) { }
            }
            synchronized (webs) { webs.values().removeAll(all(x)); }
          }
          public void onActivityCreated(Activity x, Bundle b) { }
          public void onActivityStarted(Activity x) { }
          public void onActivityStopped(Activity x) { }
          public void onActivitySaveInstanceState(Activity x, Bundle b) { }
        });
  }

  static java.util.ArrayList<Web> all(Activity a) {
    java.util.ArrayList<Web> r = new java.util.ArrayList<Web>();
    synchronized (webs) {
      for (Web w : webs.values()) if (w.act == a) r.add(w);
    }
    return r;
  }

  /** The pages asked under the app's picture ("web.under", 0.99). */
  static final java.util.HashSet<String> underKeys = new java.util.HashSet<String>();
  static final java.util.HashSet<String> autoplayKeys = new java.util.HashSet<String>();
    // (0.99: the pages whose media play without a tap -- `webAutoplay`)

  /** The page with `key`, made the first time (on the UI thread). */
  static Web webOf(final Activity a, String key) {
    Web w;
    synchronized (webs) { w = webs.get(key); }
    if (w != null && !w.gone) return w;
    watch(a);
    final Web nw = new Web();
    nw.act = a;
    nw.key = key;
    if (w != null) nw.notes.add("g");  // (made afresh: the app told, should it not be yet)
    synchronized (starts) { String st = starts.get(key); if (st != null) nw.start = st; }
    WebView v = new WebView(a);
    WebSettings s = v.getSettings();
    s.setJavaScriptEnabled(true);
    s.setDomStorageEnabled(true);
    s.setBuiltInZoomControls(true);
    s.setDisplayZoomControls(false);
    s.setUseWideViewPort(true);
    s.setLoadWithOverviewMode(true);
    s.setAllowFileAccess(false);
    s.setAllowFileAccessFromFileURLs(false);
    s.setAllowUniversalAccessFromFileURLs(false);
    s.setSupportMultipleWindows(true);     // (0.99.32: a new window told the app, not opened)
    v.setWebViewClient(new WebViewClient() {
      @Override
      public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest r) {
        WebResourceResponse f = appFile(r.getUrl().toString());
        if (f != null) return f;
        // (0.99.32: the app's rules first -- allowed past the block list, blocked, or fetched from
        // another address)
        String[] rule = ruleFor(r.getUrl().toString());
        if (rule != null && rule[1].equals("allow")) return null;
        if (rule != null && rule[1].equals("block")) {
          nw.kept++;
          return new WebResourceResponse("text/plain", "utf-8", 403, "Blocked", null,
              new java.io.ByteArrayInputStream(new byte[0]));
        }
        if (rule != null && rule[1].equals("redirect") && rule.length > 2 && !r.isForMainFrame()) {
          try {
            java.net.HttpURLConnection c = (java.net.HttpURLConnection) new java.net.URL(rule[2]).openConnection();
            String type = c.getContentType() == null ? "application/octet-stream" : c.getContentType();
            String mime = type.split(";")[0].trim();
            return new WebResourceResponse(mime, c.getContentEncoding() == null ? "utf-8" : c.getContentEncoding(),
                                           c.getInputStream());
          } catch (Throwable t) { return null; }
        }
        if (blocked(r.getUrl(), nw.url)) {        // (the block list: refused, never fetched)
          nw.kept++;
          return new WebResourceResponse("text/plain", "utf-8", 403, "Blocked", null,
              new java.io.ByteArrayInputStream(new byte[0]));
        }
        return null;
      }
      @Override
      public boolean shouldOverrideUrlLoading(WebView view, String url) {
        String l = url.toLowerCase();
        if (url.startsWith(APP_PREFIX)) return false;
        String[] rule = ruleFor(url);           // (0.99.32: a page's own address sent elsewhere)
        if (rule != null && rule[1].equals("redirect") && rule.length > 2 && !rule[2].equals(url)) {
          RetroWebName.load(view, rule[2]);
          return true;
        }
        if (rule != null && rule[1].equals("block")) {
          nw.kept++;
          return true;
        }
        if (l.startsWith("http:") || l.startsWith("https:")) {
          if (allowed(nw, url)) return false;
          synchronized (nw.notes) { nw.notes.add("b" + url); }   // the app is told
          told();
          return true;
        }
        if (l.startsWith("file:") || l.startsWith("about:") || l.startsWith("data:")) return false;
        try {                       // mail, phone, maps, stores: their apps
          Intent i = new Intent(Intent.ACTION_VIEW, Uri.parse(url));
          i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
          a.startActivity(i);
        } catch (Throwable t) { }
        return true;
      }
      @Override
      public void onPageStarted(WebView view, String url, Bitmap icon) {
        nw.url = url == null ? "" : url;
        nw.progress = 0;
        String low = nw.url.toLowerCase();
        nw.security = low.startsWith("https:") ? 1 : low.startsWith("http:") ? 2 : 0;
        if (nw.start.length() > 0) view.evaluateJavascript(nw.start, null);
        String inj = injectFor(nw.url, true);
        if (inj.length() > 0) view.evaluateJavascript(inj, null);
        told();
      }
      @Override
      public void onPageFinished(WebView view, String url) {
        nw.url = url == null ? "" : url;
        nw.progress = 100;
        nw.canBack = view.canGoBack();
        nw.canForward = view.canGoForward();
        String inj = injectFor(nw.url, false);
        if (inj.length() > 0) view.evaluateJavascript(inj, null);
        told();
      }
      @Override
      public void onReceivedSslError(WebView view, android.webkit.SslErrorHandler h, android.net.http.SslError e) {
        nw.security = 3;                    // (0.99.32: told, and not gone on with)
        h.cancel();
        told();
      }
      @Override
      public boolean onRenderProcessGone(WebView view, android.webkit.RenderProcessGoneDetail d) {
        // (0.99.19) its engine gone -- crashed, or let go for memory: this page goes and the app
        // stays (not handled, Android stops the app with it); the app is told ("g") and shows the
        // page afresh
        try { frameOn(a, nw, false); } catch (Throwable t) { }
        try { remove(nw); view.destroy(); } catch (Throwable t) { }
        nw.gone = true;
        synchronized (nw.notes) { nw.notes.add("g"); }
        told();
        return true;
      }
      @Override
      public void doUpdateVisitedHistory(WebView view, String url, boolean reload) {
        nw.url = url == null ? "" : url;
        nw.canBack = view.canGoBack();
        nw.canForward = view.canGoForward();
        told();
      }
    });
    v.setWebChromeClient(new WebChromeClient() {
      @Override
      public void onProgressChanged(WebView view, int p) { nw.progress = p; told(); }
      @Override
      public void onShowCustomView(android.view.View view, CustomViewCallback cb) { showFull(a, nw, view, cb); }
      @Override
      public void onHideCustomView() { endFull(a); }
      @Override
      public void onReceivedTitle(WebView view, String t) { nw.title = t == null ? "" : t; told(); }
      @Override
      public void onReceivedIcon(WebView view, Bitmap icon) {
        // (0.99.32: its icon, a PNG in the app's cache -- one a site)
        if (icon == null) return;
        try {
          File dir = new File(a.getCacheDir(), "retro-web-icons");
          dir.mkdirs();
          String host = Uri.parse(view.getUrl() == null ? "" : view.getUrl()).getHost();
          File f = new File(dir, (host == null ? "page" : host.replaceAll("[^A-Za-z0-9.-]", "_")) + ".png");
          FileOutputStream o = new FileOutputStream(f);
          icon.compress(Bitmap.CompressFormat.PNG, 100, o);
          o.close();
          nw.favicon = f.getAbsolutePath();
          nw.iconTold = false;
          told();
        } catch (Throwable t) { }
      }
      @Override
      public boolean onCreateWindow(WebView view, boolean dialog, boolean gesture, android.os.Message result) {
        // (0.99.32: a new window -- a link to _blank, window.open -- told the app with its address:
        // a page of its own takes it to see where it goes, and is let go)
        final WebView peek = new WebView(a);
        peek.setWebViewClient(new WebViewClient() {
          boolean told;
          @Override
          public boolean shouldOverrideUrlLoading(WebView v2, String url) {
            if (!told) {
              told = true;
              synchronized (nw.notes) { nw.notes.add("N" + url); }
              told();
            }
            v2.post(new Runnable() { public void run() { try { peek.destroy(); } catch (Throwable t) { } } });
            return true;
          }
        });
        WebView.WebViewTransport tr = (WebView.WebViewTransport) result.obj;
        tr.setWebView(peek);
        result.sendToTarget();
        return true;
      }
      @Override
      public void onPermissionRequest(final PermissionRequest r) {
        // only what the app allowed (webPermit) -- and has itself
        ArrayList<String> grant = new ArrayList<String>();
        for (String res : r.getResources()) {
          String what = res.equals(PermissionRequest.RESOURCE_VIDEO_CAPTURE) ? "camera"
                      : res.equals(PermissionRequest.RESOURCE_AUDIO_CAPTURE) ? "microphone" : "";
          String sys = what.equals("camera") ? android.Manifest.permission.CAMERA
                     : what.equals("microphone") ? android.Manifest.permission.RECORD_AUDIO : null;
          if (what.length() > 0 && permitted(nw, what)) {
            if (a.checkSelfPermission(sys) == android.content.pm.PackageManager.PERMISSION_GRANTED)
              grant.add(res);
            else a.requestPermissions(new String[] { sys }, 4246);
          } else if (what.length() > 0) refused(nw, what);
        }
        if (grant.isEmpty()) r.deny();
        else r.grant(grant.toArray(new String[0]));
      }
      @Override
      public void onGeolocationPermissionsShowPrompt(String origin, GeolocationPermissions.Callback cb) {
        boolean ok = permitted(nw, "location");
        if (!ok) refused(nw, "location");
        cb.invoke(origin, ok, false);
      }
      @Override
      public boolean onShowFileChooser(WebView view, ValueCallback<Uri[]> cb, FileChooserParams p) {
        if (pickCallback != null) pickCallback.onReceiveValue(null);
        pickCallback = cb;
        try {
          a.startActivityForResult(p.createIntent(), PICK_FILES);
          return true;
        } catch (Throwable t) {
          pickCallback = null;
          return false;
        }
      }
    });
    // downloads: the system's download manager, into Downloads (the app told)
    v.setDownloadListener(new android.webkit.DownloadListener() {
      public void onDownloadStart(String url, String agent, String disposition, String mime, long length) {
        try {
          String name = URLUtil.guessFileName(url, disposition, mime);
          final String info = name + "\u0003" + (mime == null ? "" : mime) + "\u0003" + length;
          DownloadManager.Request r = new DownloadManager.Request(Uri.parse(url));
          r.setMimeType(mime);
          r.addRequestHeader("User-Agent", agent);
          r.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED);
          r.setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, name);
          DownloadManager dm = (DownloadManager) a.getSystemService(Context.DOWNLOAD_SERVICE);
          long id = dm.enqueue(r);
          synchronized (nw.notes) {
            nw.downloads.add(new long[] { id });
            nw.downloadUrls.add(url);
            nw.downloadInfo.add(info);
          }
        } catch (Throwable t) {
          synchronized (nw.notes) { nw.notes.add("d" + url + "\u0003\u00030\u0003-1"); }
        }
        told();
      }
    });
    v.addJavascriptInterface(new Bridge(nw), "retro");
    // (0.99.32: find in page's count; a long press or a right click told; where the finger is)
    v.setFindListener(new WebView.FindListener() {
      public void onFindResultReceived(int at, int count, boolean done) {
        if (!done) return;
        synchronized (nw.notes) { nw.notes.add("F" + (count > 0 ? at + 1 : 0) + "\u0003" + count); }
        told();
      }
    });
    // (0.99.33: the app's shortcuts -- its Ctrl+L, its F9 -- kept from the page and told)
    v.setOnKeyListener(new View.OnKeyListener() {
      public boolean onKey(View vv, int code, KeyEvent e) {
        int k = appKey(code, e);
        if (k < 0) return false;
        if (e.getAction() == KeyEvent.ACTION_DOWN && e.getRepeatCount() == 0) {
          synchronized (nw.notes) { nw.notes.add("K" + k); }
          told();
        }
        return true;
      }
    });
    v.setOnTouchListener(new View.OnTouchListener() {
      public boolean onTouch(View vv, MotionEvent e) {
        nw.touchX = e.getX();
        nw.touchY = e.getY();
        return false;
      }
    });
    v.setOnLongClickListener(new View.OnLongClickListener() {
      public boolean onLongClick(View vv) { return menuAt(nw); }
    });
    if (Build.VERSION.SDK_INT >= 23) {
      v.setOnContextClickListener(new View.OnContextClickListener() {
        public boolean onContextClick(View vv) { return menuAt(nw); }
      });
    }
    nw.view = v;
    applySettings(nw);
    nw.root = new Root(a, nw);
    // (Back as Android 16 says it, while the page has the keys: RetroActivity.onBack)
    final Root root = nw.root;
    RetroActivity.onBackOfView(root, new Runnable() { public void run() { root.back(); } });
    nw.root.addView(v, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,
                                                    ViewGroup.LayoutParams.MATCH_PARENT));
    Integer round;
    synchronized (rounds) { round = rounds.get(key); }
    if (round != null && round > 0) roundOf(nw, round);
    WindowManager.LayoutParams lp = new WindowManager.LayoutParams(
        WindowManager.LayoutParams.TYPE_APPLICATION_PANEL,
        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
            | WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL
            | WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH,
        PixelFormat.OPAQUE);
    lp.gravity = Gravity.TOP | Gravity.LEFT;
    nw.lp = lp;
    synchronized (webs) { webs.put(key, nw); }
    return nw;
  }

  static void load(Web w, String url) {
    w.loaded = url;
    w.view.getSettings().setAllowFileAccess(url.startsWith("file:") || url.startsWith("/"));
    // (the app's own page plays when the app says so -- YouTube's player started by Retro Music's
    // Play and Next, not a tap on the page; a website still waits for a tap before it plays sound)
    boolean auto;
    synchronized (autoplayKeys) { auto = autoplayKeys.contains(w.key); }
    w.view.getSettings().setMediaPlaybackRequiresUserGesture(!url.startsWith("html:") && !auto);
    if (url.startsWith("html:")) {
      // (from the app's address -- https:// and its package --: the Referer YouTube's player asks
      // for, else it says "Watch on YouTube" and plays nothing)
      String base = "https://" + w.act.getPackageName() + "/";
      w.view.loadDataWithBaseURL(base, url.substring(5), "text/html", "utf-8", null);
    }
    else if (url.startsWith("/")) w.view.loadUrl("file://" + url);
    else RetroWebName.load(w.view, url);
  }

  /** (0.99.32) The page shown: brought back as it was when it was let go of asleep ("web.suspend"),
   *  else loaded. */
  static void loadOrWake(Web w, String url) {
    Bundle b;
    String at;
    synchronized (asleep) { b = asleep.remove(w.key); at = asleepAt.remove(w.key); }
    // (0.99.42: brought back only for the address it slept on -- an address asked while it slept
    // had the old page brought back and was never loaded)
    if (b != null && url.equals(at) && w.view.restoreState(b) != null) {
      w.loaded = url;
      return;
    }
    load(w, url);
  }

  static void remove(Web w) {
    if (w.placedUnder) {
      RetroUnder.remove("web:" + w.key);
      w.placedUnder = false;
      w.hidden = false;
    }
    if (!w.added) return;
    try { w.act.getWindowManager().removeViewImmediate(w.root); } catch (Throwable t) { }
    w.added = false;
    w.hidden = false;
    // (as it was, for when it is shown again)
    try {
      w.root.setVisibility(View.VISIBLE);
      w.lp.flags &= ~WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE;
    } catch (Throwable t) { }
  }

  /** Out of sight, its window kept: the engine's own little windows over the
   *  page -- the handles of text selected, the caret's -- go with the page
   *  being hidden. (A window taken away under them stopped the app: the
   *  engine moved them after their window was gone.) No touch or key goes
   *  to it meanwhile. */
  static void hide(Web w) {
    if (w.placedUnder) {
      if (w.hidden) return;
      w.hidden = true;
      try {
        w.view.clearFocus();
        w.root.setVisibility(View.INVISIBLE);
      } catch (Throwable t) { }
      return;
    }
    if (!w.added || w.hidden) return;
    w.hidden = true;
    try {
      w.view.clearFocus();
      w.root.setVisibility(View.INVISIBLE);
      w.lp.flags |= WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE
          | WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE;
      w.act.getWindowManager().updateViewLayout(w.root, w.lp);
    } catch (Throwable t) { }
  }

  /** show (key, x, y, w, h, url), hide, close, back, forward, reload, stop
   *  (key), run (key, script), allow (key, hosts...), zoom (key, percent) and
   *  info (key: url, title, progress, can go back, Back pressed with no page
   *  before, can go forward, then the notes: "m" text or "b" address, each
   *  ending with \2) -- from the native thread. */
  public static String call(final Activity act, String what, String[] a) {
    final String key = a.length > 0 ? a[0] : "";
    if (what.equals("script")) {
      StringBuilder j = new StringBuilder(a.length > 1 ? a[1] : "");
      for (int i = 2; i < a.length; i++) j.append('\t').append(a[i]);
      synchronized (starts) { starts.put(key, j.toString()); }
      return "";
    }
    if (what.equals("round")) {
      int px = 0;
      try { px = a.length > 1 ? Math.max(0, Integer.parseInt(a[1].trim())) : 0; } catch (Throwable t) { }
      final int r = px;
      synchronized (rounds) { rounds.put(key, r); }
      act.runOnUiThread(new Runnable() {
        public void run() {
          Web w;
          synchronized (webs) { w = webs.get(key); }
          if (w != null && !w.gone) roundOf(w, r);
        }
      });
      return "";
    }
    if (what.equals("block")) {
      // (hosts, a line each; a tab, the patterns as Java's regular expressions;
      // a tab, the sites spared)
      StringBuilder j = new StringBuilder(a.length > 0 ? a[0] : "");
      for (int i = 1; i < a.length; i++) j.append('\t').append(a[i]);
      String[] part = j.toString().split("\t", -1);
      java.util.HashSet<String> hs = new java.util.HashSet<String>();
      for (String h : part[0].split("\n"))
        if (h.trim().length() > 0) hs.add(h.trim().toLowerCase());
      ArrayList<java.util.regex.Pattern> ps = new ArrayList<java.util.regex.Pattern>();
      if (part.length > 1)
        for (String p : part[1].split("\n")) {
          if (p.length() == 0) continue;
          try { ps.add(java.util.regex.Pattern.compile(p, java.util.regex.Pattern.CASE_INSENSITIVE)); }
          catch (Throwable t) { }
        }
      java.util.HashSet<String> sp = new java.util.HashSet<String>();
      if (part.length > 2)
        for (String h : part[2].split("\n"))
          if (h.trim().length() > 0) sp.add(h.trim().toLowerCase());
      blockHosts = hs;
      blockPatterns = ps.toArray(new java.util.regex.Pattern[0]);
      blockSpared = sp;
      return "";
    }
    if (what.equals("clear")) {
      act.runOnUiThread(new Runnable() {
        public void run() {
          try {
            CookieManager.getInstance().removeAllCookies(null);
            WebStorage.getInstance().deleteAllData();
            synchronized (webs) { for (Web w : webs.values()) w.view.clearCache(true); }
          } catch (Throwable t) { }
        }
      });
      return "";
    }
    if (what.equals("autoplay")) {
      // key, 1 or 0: its pages' media play without a tap from the next page loaded (0.99)
      synchronized (autoplayKeys) {
        if (a.length > 1 && a[1].equals("1")) autoplayKeys.add(key); else autoplayKeys.remove(key);
      }
      return "";
    }
    if (what.equals("focus")) {
      // (0.99.1) the keyboard to the page -- its keys come to it past the app (keysAway)
      final Web w;
      synchronized (webs) { w = webs.get(key); }
      if (w == null) return "0";
      act.runOnUiThread(new Runnable() {
        public void run() {
          w.view.setFocusable(true);
          w.view.setFocusableInTouchMode(true);
          w.view.requestFocus();
        }
      });
      return "1";
    }
    if (what.equals("frames")) return canFrame(act) ? "1" : "0";
    if (what.equals("hbTake")) return hbTake(key);              // (0.99.21)
    if (what.equals("frame")) {
      // (0.99.19) key, 1 or 0: the page's copies for the app's frame on or off
      final Web w;
      synchronized (webs) { w = webs.get(key); }
      if (w == null) return "0";
      final boolean on = a.length > 1 && a[1].equals("1");
      // (0.99.21: "hb" -- the app draws with Vulkan, which reads HardwareBuffers: the page drawn
      // into them, Android 10 and later; "2" says so)
      final boolean hb = on && a.length > 2 && a[2].equals("hb") && Build.VERSION.SDK_INT >= 29;
      act.runOnUiThread(new Runnable() { public void run() { w.hb = hb; frameOn(act, w, on); } });
      return hb ? "2" : "1";
    }
    if (what.equals("under")) {
      // key, 1 or 0: its page under the app's picture from its next show (0.99)
      synchronized (underKeys) {
        if (a.length > 1 && a[1].equals("1")) underKeys.add(key); else underKeys.remove(key);
      }
      return "";
    }
    if (what.equals("show")) {
      if (a.length < 6) return null;
      final int x = Integer.parseInt(a[1]), y = Integer.parseInt(a[2]);
      final int w = Math.max(1, Integer.parseInt(a[3])), h = Math.max(1, Integer.parseInt(a[4]));
      StringBuilder u = new StringBuilder(a[5]);
      for (int i = 6; i < a.length; i++) u.append('\t').append(a[i]);
      final String url = u.toString();
      act.runOnUiThread(new Runnable() {
        public void run() {
          try {
            Web wb = webOf(act, key);
            boolean under;
            synchronized (underKeys) { under = underKeys.contains(key); }
            if (RetroUnder.canPlace(act)) {
              // (in the window's views, behind the app's picture, for its whole life: under it the
              // app draws on the page, over it the app leaves its place clear -- and the presses no
              // control of the app takes are handed to it, 0.99, 0.99.3. No surface this moment: the
              // next frame)
              boolean first = !wb.placedUnder;
              if (RetroUnder.place(act, "web:" + key, wb.root, x, y, w, h, under)) {
                wb.placedUnder = true;
                if (first || wb.hidden) {
                  wb.hidden = false;
                  wb.root.setVisibility(View.VISIBLE);
                  wb.view.onResume();
                }
                if (!url.equals(wb.loaded)) loadOrWake(wb, url);
              }
              return;
            }
            wb.lp.x = x + RetroActivity.surfaceX;     // (the app's picture's place in the window)
            wb.lp.y = y + RetroActivity.surfaceY;
            wb.lp.width = w;
            wb.lp.height = h;
            if (wb.lp.token == null) wb.lp.token = act.getWindow().getDecorView().getWindowToken();
            if (wb.lp.token == null) return;       // not on screen yet: the next show
            if (!wb.added) {
              act.getWindowManager().addView(wb.root, wb.lp);
              wb.added = true;
              wb.view.onResume();
            } else {
              if (wb.hidden) {
                // (back in sight: touches reach it again)
                wb.hidden = false;
                wb.lp.flags &= ~WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE;
                wb.root.setVisibility(View.VISIBLE);
                wb.view.onResume();
              }
              act.getWindowManager().updateViewLayout(wb.root, wb.lp);
            }
            if (!url.equals(wb.loaded)) loadOrWake(wb, url);
          } catch (Throwable t) { }
        }
      });
      return "";
    }
    if (what.equals("set")) {
      // (0.99.32) key, name, value: a page's own setting, kept and put on it now
      if (a.length < 3) return "";
      final String name = a[1], value = a[2];
      synchronized (settings) {
        HashMap<String, String> m = settings.get(key);
        if (m == null) { m = new HashMap<String, String>(); settings.put(key, m); }
        m.put(name, value);
      }
      final Web sw;
      synchronized (webs) { sw = webs.get(key); }
      if (sw != null && !sw.gone) act.runOnUiThread(new Runnable() {
        public void run() {
          try {
            applySettings(sw);
            if (name.equals("desktop") || name.equals("ua")) {     // (the page again, asked for under its new name)
              String at = sw.view.getUrl();
              if (at == null || at.length() == 0) sw.view.reload(); else RetroWebName.load(sw.view, at);
            }
          } catch (Throwable t) { }
        }
      });
      return "1";
    }
    if (what.equals("keys")) {
      ArrayList<int[]> l = new ArrayList<int[]>();
      for (String s : a) {
        String[] p = s.split(",");
        if (p.length == 2) try { l.add(new int[] { Integer.parseInt(p[0]), Integer.parseInt(p[1]) }); } catch (Throwable t) { }
      }
      appKeys = l.toArray(new int[0][]);
      return "1";
    }
    if (what.equals("rules")) {
      // (0.99.32) the rules, \2 between them: pattern \3 allow/block/redirect \3 to
      StringBuilder j = new StringBuilder(a.length > 0 ? a[0] : "");
      for (int i = 1; i < a.length; i++) j.append('\t').append(a[i]);
      ArrayList<String[]> l = new ArrayList<String[]>();
      for (String r : j.toString().split("\u0002")) if (r.length() > 0) l.add(r.split("\u0003", -1));
      rules = l.toArray(new String[0][]);
      return "1";
    }
    if (what.equals("inject")) {
      // (0.99.32) site \3 at start (1/0) \3 script \3 style, \2 between them
      StringBuilder j = new StringBuilder(a.length > 0 ? a[0] : "");
      for (int i = 1; i < a.length; i++) j.append('\t').append(a[i]);
      ArrayList<String[]> l = new ArrayList<String[]>();
      for (String r : j.toString().split("\u0002")) if (r.length() > 0) l.add(r.split("\u0003", -1));
      injections = l.toArray(new String[0][]);
      return "1";
    }
    if (what.equals("agent")) {
      // (0.99.61) the web view's own name, no page opened for it
      try { return WebSettings.getDefaultUserAgent(act); } catch (Throwable t) { return ""; }
    }
    if (what.equals("caps")) {
      // (0.99.32) what Android's WebView does here (no cookies apart: they are the app's)
      String c = "sessions,suspend,snapshot,find,contextmenu,newwindow,intercept,redirect,inject,useragent,desktopmode,zoom,filechooser";
      if (Build.VERSION.SDK_INT >= 29) c += ",forcedark";
      if (canFrame(act)) c += ",inframe";
      return c;
    }
    final Web wb;
    synchronized (webs) { wb = webs.get(key); }
    if (what.equals("info")) {
      if (wb == null) return null;
      boolean out = wb.backOut;
      wb.backOut = false;
      StringBuilder notes = new StringBuilder();
      int kept = wb.kept;
      wb.kept -= kept;
      if (kept > 0) notes.append('k').append(kept).append('\u0002');
      notes.append(wb.full ? "f1" : "f0").append('\u0002');
      notes.append('S').append(wb.security).append('\u0002');                 // (0.99.32)
      if (!wb.iconTold) {
        wb.iconTold = true;
        notes.append('I').append(wb.favicon).append('\u0002');
      }
      synchronized (wb.notes) {
        for (String n : wb.notes) notes.append(n).append('\u0002');
        wb.notes.clear();
        // the downloads: url, file, progress, done (1) or failed (-1)
        if (!wb.downloads.isEmpty()) {
          DownloadManager dm = (DownloadManager) act.getSystemService(Context.DOWNLOAD_SERVICE);
          for (int i = wb.downloads.size() - 1; i >= 0; i--) {
            long id = wb.downloads.get(i)[0];
            android.database.Cursor c = null;
            try {
              c = dm.query(new DownloadManager.Query().setFilterById(id));
              if (c != null && c.moveToFirst()) {
                int st = c.getInt(c.getColumnIndex(DownloadManager.COLUMN_STATUS));
                long got = c.getLong(c.getColumnIndex(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR));
                long all = c.getLong(c.getColumnIndex(DownloadManager.COLUMN_TOTAL_SIZE_BYTES));
                String file = c.getString(c.getColumnIndex(DownloadManager.COLUMN_LOCAL_URI));
                if (file != null && file.startsWith("file://")) file = Uri.parse(file).getPath();
                String end = st == DownloadManager.STATUS_SUCCESSFUL ? "1"
                           : st == DownloadManager.STATUS_FAILED ? "-1" : "0";
                int pct = all > 0 ? (int) (got * 100 / all) : 0;
                notes.append("d").append(wb.downloadUrls.get(i)).append('\u0003')
                     .append(file == null ? "" : file).append('\u0003').append(pct).append('\u0003')
                     .append(end).append('\u0003')
                     .append(i < wb.downloadInfo.size() ? wb.downloadInfo.get(i) : "").append('\u0002');
                if (!end.equals("0")) {
                  wb.downloads.remove(i);
                  wb.downloadUrls.remove(i);
                  if (i < wb.downloadInfo.size()) wb.downloadInfo.remove(i);
                }
              }
            } catch (Throwable t) {
            } finally { if (c != null) c.close(); }
          }
        }
      }
      if (wb.gone) synchronized (webs) { if (webs.get(key) == wb) webs.remove(key); }
      return wb.url + "\t" + wb.title.replace('\t', ' ') + "\t" + wb.progress + "\t"
          + (wb.canBack ? "1" : "0") + "\t" + (out ? "1" : "0") + "\t"
          + (wb.canForward ? "1" : "0") + "\t" + notes;
    }
    if (what.equals("appFolder")) {
      appFolder = key;
      return "1";
    }
    if (what.equals("rest")) {
      // (0.99.51: no page left -- the last closed or asleep --: the engine told as the system tells an app in
      // the background that is about to go, and it lets go of its caches, its GPU's memory with them. Told
      // to the application's own listeners alone: the engine's is one of them, the activity is not)
      act.runOnUiThread(new Runnable() {
        public void run() {
          synchronized (webs) {
            for (Web w : webs.values()) if (!w.gone) return;
          }
          try { act.getApplication().onTrimMemory(80); } catch (Throwable t) { }     // TRIM_MEMORY_COMPLETE
          Runtime.getRuntime().gc();
        }
      });
      return "1";
    }
    if (wb == null) return what.equals("back") ? "0" : "";
    if (what.equals("suspend")) {
      // (0.99.32) asleep: its history and place kept, its view let go -- the memory given back;
      // shown again, made afresh from them ("g": the app shows it again)
      act.runOnUiThread(new Runnable() {
        public void run() {
          try {
            Bundle b = new Bundle();
            wb.view.saveState(b);
            synchronized (asleep) { asleep.put(key, b); asleepAt.put(key, wb.loaded); }
            frameOn(act, wb, false);
            remove(wb);
            wb.view.destroy();
          } catch (Throwable t) { }
          wb.gone = true;
          synchronized (wb.notes) { wb.notes.add("g"); }
        }
      });
      return "1";
    }
    if (what.equals("find")) {
      // (0.99.32) key, forward (1/0), text: found and marked; the same text again: the next
      final boolean fwd = a.length > 1 && a[1].equals("1");
      StringBuilder j = new StringBuilder(a.length > 2 ? a[2] : "");
      for (int i = 3; i < a.length; i++) j.append('\t').append(a[i]);
      final String text = j.toString();
      act.runOnUiThread(new Runnable() {
        public void run() {
          try {
            if (text.length() == 0) { wb.view.clearMatches(); wb.findText = ""; }
            else if (text.equals(wb.findText)) wb.view.findNext(fwd);
            else { wb.findText = text; wb.view.findAllAsync(text); }
          } catch (Throwable t) { }
        }
      });
      return "1";
    }
    if (what.equals("permit")) {
      wb.permit = a.length > 1 ? a[1] : "";
      return "1";
    }
    if (what.equals("snap")) {
      // a picture of the page as it is now, into a PNG (the UI thread draws it)
      if (a.length < 2 || !wb.added) return "0";
      final String path = a[1];
      final boolean[] ok = new boolean[1];
      final CountDownLatch done = new CountDownLatch(1);
      act.runOnUiThread(new Runnable() {
        public void run() {
          try {
            int w = wb.view.getWidth(), h = wb.view.getHeight();
            if (w > 0 && h > 0) {
              Bitmap b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
              wb.view.draw(new Canvas(b));
              FileOutputStream o = new FileOutputStream(path);
              b.compress(Bitmap.CompressFormat.PNG, 100, o);
              o.close();
              b.recycle();
              ok[0] = true;
            }
          } catch (Throwable t) {
          } finally { done.countDown(); }
        }
      });
      try { done.await(2, TimeUnit.SECONDS); } catch (Throwable t) { }
      return ok[0] ? "1" : "0";
    }
    if (what.equals("print")) {
      act.runOnUiThread(new Runnable() {
        public void run() {
          try {
            PrintManager pm = (PrintManager) act.getSystemService(Context.PRINT_SERVICE);
            String name = wb.title.length() > 0 ? wb.title : "Page";
            pm.print(name, wb.view.createPrintDocumentAdapter(name), null);
          } catch (Throwable t) { }
        }
      });
      return "1";
    }
    if (what.equals("back")) {
      if (!wb.canBack) return "0";
      act.runOnUiThread(new Runnable() {
        public void run() { if (wb.view.canGoBack()) wb.view.goBack(); }
      });
      return "1";
    }
    if (what.equals("forward")) {
      if (!wb.canForward) return "0";
      act.runOnUiThread(new Runnable() {
        public void run() { if (wb.view.canGoForward()) wb.view.goForward(); }
      });
      return "1";
    }
    if (what.equals("allow")) {
      String[] hs = new String[Math.max(0, a.length - 1)];
      for (int i = 1; i < a.length; i++) hs[i - 1] = a[i];
      wb.hosts = hs;
      return "";
    }
    if (what.equals("run") || what.equals("zoom") || what.equals("stop")) {
      StringBuilder j = new StringBuilder(a.length > 1 ? a[1] : "");
      for (int i = 2; i < a.length; i++) j.append('\t').append(a[i]);
      final String arg = j.toString();
      final String op = what;
      act.runOnUiThread(new Runnable() {
        public void run() {
          try {
            if (op.equals("run")) wb.view.evaluateJavascript(arg, null);
            else if (op.equals("stop")) wb.view.stopLoading();
            else wb.view.getSettings().setTextZoom(Math.max(50, Math.min(300, Integer.parseInt(arg.trim()))));
          } catch (Throwable t) { }
        }
      });
      return "";
    }
    if (what.equals("hide") || what.equals("close") || what.equals("reload")) {
      final boolean close = what.equals("close");
      final boolean reload = what.equals("reload");
      act.runOnUiThread(new Runnable() {
        public void run() {
          try {
            if (reload) { wb.view.reload(); return; }
            hide(wb);
            if (!close && wb.added) {
              // (hidden for a while -- a tab behind, not a menu over it: its
              //  window let go, the memory with it; its little windows long gone)
              wb.root.postDelayed(new Runnable() {
                public void run() {
                  try { if (wb.hidden) remove(wb); } catch (Throwable t) { }
                }
              }, 3000);
            }
            if (close) {
              synchronized (webs) { webs.remove(key); }
              // (taken away a frame later, its little windows gone first)
              Runnable gone = new Runnable() {
                public void run() {
                  try {
                    remove(wb);
                    wb.view.destroy();
                  } catch (Throwable t) { }
                }
              };
              if (!wb.added || !wb.root.post(gone)) gone.run();
            } else wb.view.onPause();
          } catch (Throwable t) { }
        }
      });
      return "";
    }
    return null;
  }
}
