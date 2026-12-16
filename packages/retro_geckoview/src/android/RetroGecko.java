package org.retro.gecko;

import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.graphics.Bitmap;
import android.net.Uri;
import android.os.Environment;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.SurfaceHolder;
import android.view.SurfaceView;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import org.json.JSONArray;
import org.json.JSONObject;
import org.mozilla.geckoview.AllowOrDeny;
import org.mozilla.geckoview.ContentBlocking;
import org.mozilla.geckoview.GeckoDisplay;
import org.mozilla.geckoview.GeckoResult;
import org.mozilla.geckoview.GeckoRuntime;
import org.mozilla.geckoview.GeckoRuntimeSettings;
import org.mozilla.geckoview.GeckoSession;
import org.mozilla.geckoview.GeckoSessionSettings;
import org.mozilla.geckoview.WebExtension;
import org.mozilla.geckoview.WebResponse;
import org.retro.RetroGlue;

/** retro_geckoview's Java: Mozilla's GeckoView as an engine of Retro Nim UI's webView (Android,
 *  arm64). One GeckoRuntime for the app, a GeckoSession for each page (a tab), its picture drawn
 *  by GeckoDisplay into a SurfaceView the kit lays out where the app draws the page (glueView) --
 *  not GeckoView's own View. What each session's delegates say is kept as notes and told to the
 *  kit the way Android's WebView glue tells it ("info": the same fields, the same codes), so the
 *  kit reads both alike. A built-in web extension (assets/retro-gecko) runs the app's scripts in
 *  pages, puts its scripts and styles in, finds the pages' icons and keeps requests to its rules.
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net */
public final class RetroGecko {
  private RetroGecko() { }

  static final String EXT_ID = "{a7c3e9f1-52d4-4c6b-8e0f-3b9d7a1c5e24}";
  static GeckoRuntime runtime;
  static WebExtension ext;                       // (the built-in extension, once it is in)
  static WebExtension.Port bgPort;               // (its background page: the rules go there)
  static String rulesJson = "[]", injectJson = "[]", blockJson = "{}";
  static final HashMap<String, Tab> tabs = new HashMap<String, Tab>();
  static final HashMap<String, HashMap<String, String>> settings = new HashMap<String, HashMap<String, String>>();

  /** A page: its session, the surface it is drawn on, what it said since the kit last asked. */
  static final class Tab {
    String key = "";
    Activity act;
    GeckoSession session;
    GeckoDisplay display;
    Surface view;
    WebExtension.Port port;                      // (its content script's, for the app's scripts)
    GeckoSession.SessionState state;             // (its history and place: kept, for when it sleeps)
    volatile String url = "", title = "", favicon = "", loaded = "";
    volatile int progress = 100, security, kept;
    volatile boolean canBack, canForward, backOut, full, iconTold = true, asleep;
    volatile String permit = "";
    volatile String[] hosts = new String[0];
    String findText = "";
    final ArrayList<String> notes = new ArrayList<String>();
    final ArrayList<String> pending = new ArrayList<String>();   // (scripts before its port came)
  }

  /** The surface a page is drawn on: GeckoDisplay into it, the touches, the wheel, the keys and
   *  the on-screen keyboard to its session -- the kit lays it out (glueView), over or under its
   *  drawing. */
  static final class Surface extends SurfaceView implements SurfaceHolder.Callback {
    final Tab tab;
    Surface(Context c, Tab t) {
      super(c);
      tab = t;
      getHolder().addCallback(this);
      setFocusable(true);
      setFocusableInTouchMode(true);
    }
    public void surfaceCreated(SurfaceHolder h) { }
    public void surfaceChanged(SurfaceHolder h, int format, int w, int hh) {
      if (tab.display != null)
        tab.display.surfaceChanged(new GeckoDisplay.SurfaceInfo.Builder(h.getSurface()).size(w, hh).build());
    }
    public void surfaceDestroyed(SurfaceHolder h) {
      if (tab.display != null) tab.display.surfaceDestroyed();
    }
    @Override public boolean onTouchEvent(MotionEvent e) {
      if (e.getActionMasked() == MotionEvent.ACTION_DOWN) requestFocus();
      if (tab.session != null) tab.session.getPanZoomController().onTouchEvent(e);
      return true;
    }
    @Override public boolean onGenericMotionEvent(MotionEvent e) {
      if (tab.session == null) return false;
      tab.session.getPanZoomController().onMotionEvent(e);
      return true;
    }
    @Override public boolean onKeyDown(int code, KeyEvent e) {
      return tab.session != null && tab.session.getTextInput().onKeyDown(code, e);
    }
    @Override public boolean onKeyUp(int code, KeyEvent e) {
      return tab.session != null && tab.session.getTextInput().onKeyUp(code, e);
    }
    @Override public boolean onCheckIsTextEditor() { return true; }
    @Override public InputConnection onCreateInputConnection(EditorInfo out) {
      return tab.session == null ? null : tab.session.getTextInput().onCreateInputConnection(out);
    }
  }

  static void note(Tab t, String n) {
    synchronized (t.notes) { t.notes.add(n); }
    wake();
  }

  static void wake() {
    try { RetroGlue.post("gecko", "note", ""); } catch (Throwable x) { }
  }

  static String set(String key, String name) {
    synchronized (settings) {
      HashMap<String, String> m = settings.get(key);
      return m == null || m.get(name) == null ? "" : m.get(name);
    }
  }

  /** The rule of `url` (the app's: pattern, allow / block / redirect, to), null none. */
  static String[] ruleFor(String url) {
    try {
      JSONArray a = new JSONArray(rulesJson);
      for (int i = 0; i < a.length(); i++) {
        JSONArray r = a.getJSONArray(i);
        if (matches(r.getString(0), url)) return new String[] { r.getString(0), r.getString(1), r.optString(2) };
      }
    } catch (Throwable x) { }
    return null;
  }

  static boolean matches(String pattern, String url) {
    if (pattern.length() == 0) return true;
    if (pattern.indexOf('*') >= 0) {
      StringBuilder rx = new StringBuilder();
      for (char c : pattern.toCharArray()) {
        if (c == '*') rx.append(".*");
        else if ("\\.[]{}()+-?^$|".indexOf(c) >= 0) rx.append('\\').append(c);
        else rx.append(c);
      }
      return url.matches("(?i)" + rx);
    }
    String host = "";
    try { host = Uri.parse(url).getHost(); } catch (Throwable x) { }
    if (host == null) return false;
    host = host.toLowerCase();
    String p = pattern.toLowerCase();
    return host.equals(p) || host.endsWith("." + p);
  }

  static boolean allowed(Tab t, String url) {
    if (t.hosts.length == 0) return true;
    String host = "";
    try { host = Uri.parse(url).getHost(); } catch (Throwable x) { }
    if (host == null) return false;
    for (String h : t.hosts) if (host.equals(h) || host.endsWith("." + h)) return true;
    return false;
  }

  /** The runtime, made once: tracking protection on, the built-in extension put in. */
  static GeckoRuntime runtime(Activity a) {
    if (runtime != null) return runtime;
    GeckoRuntimeSettings.Builder b = new GeckoRuntimeSettings.Builder()
        .contentBlocking(new ContentBlocking.Settings.Builder()
            .antiTracking(ContentBlocking.AntiTracking.DEFAULT).build());
    runtime = GeckoRuntime.create(a.getApplicationContext(), b.build());
    runtime.getWebExtensionController()
        .ensureBuiltIn("resource://android/assets/retro-gecko/", EXT_ID)
        .accept(e -> {
          ext = e;
          e.setMessageDelegate(new WebExtension.MessageDelegate() {
            @Override public void onConnect(WebExtension.Port port) {
              bgPort = port;
              port.setDelegate(new WebExtension.PortDelegate() {
                @Override public void onPortMessage(Object m, WebExtension.Port p) { fromBackground(m); }
                @Override public void onDisconnect(WebExtension.Port p) { if (bgPort == p) bgPort = null; }
              });
              sendRules();
            }
          }, "retroBg");
          synchronized (tabs) { for (Tab t : tabs.values()) attach(t); }
        }, err -> { });
    return runtime;
  }

  static void sendRules() {
    if (bgPort == null) return;
    try {
      JSONObject m = new JSONObject();
      m.put("t", "rules");
      m.put("rules", new JSONArray(rulesJson));
      m.put("block", new JSONObject(blockJson));
      bgPort.postMessage(m);
    } catch (Throwable x) { }
  }

  /** (the background page: a request refused -- counted for the page it was for) */
  static void fromBackground(Object m) {
    try {
      JSONObject o = (JSONObject) m;
      if (!"kept".equals(o.optString("t"))) return;
      String host = Uri.parse(o.optString("doc")).getHost();
      synchronized (tabs) {
        for (Tab t : tabs.values()) {
          String h = Uri.parse(t.url).getHost();
          if (h != null && h.equals(host)) { t.kept++; break; }
        }
      }
    } catch (Throwable x) { }
  }

  /** The page's content script's messages: its icon, what it posted, a script's answer; and the
   *  scripts and styles of its site, asked as it begins. */
  static void attach(final Tab t) {
    if (ext == null || t.session == null) return;
    t.session.getWebExtensionController().setMessageDelegate(ext, new WebExtension.MessageDelegate() {
      @Override public GeckoResult<Object> onMessage(String app, Object m, WebExtension.MessageSender s) {
        try {
          JSONObject o = (JSONObject) m;
          if ("inject".equals(o.optString("t"))) {
            JSONArray out = new JSONArray();
            JSONArray all = new JSONArray(injectJson);
            String url = o.optString("url");
            for (int i = 0; i < all.length(); i++) {
              JSONObject it = all.getJSONObject(i);
              if (matches(it.optString("site"), url)) out.put(it);
            }
            return GeckoResult.fromValue(out);
          }
        } catch (Throwable x) { }
        return null;
      }
      @Override public void onConnect(WebExtension.Port port) {
        t.port = port;
        port.setDelegate(new WebExtension.PortDelegate() {
          @Override public void onPortMessage(Object m, WebExtension.Port p) {
            try {
              JSONObject o = (JSONObject) m;
              String k = o.optString("t");
              if (k.equals("icon")) {
                t.favicon = o.optString("href");
                t.iconTold = false;
                wake();
              } else if (k.equals("post")) note(t, "m" + o.optString("m"));
            } catch (Throwable x) { }
          }
          @Override public void onDisconnect(WebExtension.Port p) { if (t.port == p) t.port = null; }
        });
        synchronized (t.pending) {
          for (String js : t.pending) runIn(t, js);
          t.pending.clear();
        }
      }
    }, "retro");
  }

  static void runIn(Tab t, String js) {
    if (t.port == null) {
      synchronized (t.pending) { t.pending.add(js); }
      return;
    }
    try {
      JSONObject m = new JSONObject();
      m.put("t", "run");
      m.put("js", js);
      t.port.postMessage(m);
    } catch (Throwable x) { }
  }

  /** A page's session: its settings (its profile and privacy fixed as it is made), its delegates. */
  static void open(final Activity a, final Tab t) {
    GeckoSessionSettings.Builder sb = new GeckoSessionSettings.Builder()
        .usePrivateMode(set(t.key, "private").equals("1"))
        .useTrackingProtection(true);
    String profile = set(t.key, "profile");
    if (profile.length() > 0) sb.contextId(profile);
    if (set(t.key, "desktop").equals("1"))
      sb.userAgentMode(GeckoSessionSettings.USER_AGENT_MODE_DESKTOP)
        .viewportMode(GeckoSessionSettings.VIEWPORT_MODE_DESKTOP);
    if (set(t.key, "ua").length() > 0) sb.userAgentOverride(set(t.key, "ua"));
    final GeckoSession s = new GeckoSession(sb.build());
    t.session = s;
    s.setNavigationDelegate(new GeckoSession.NavigationDelegate() {
      @Override public void onLocationChange(GeckoSession g, String url,
          List<GeckoSession.PermissionDelegate.ContentPermission> perms, Boolean gesture) {
        t.url = url == null ? "" : url;
      }
      @Override public void onCanGoBack(GeckoSession g, boolean can) { t.canBack = can; }
      @Override public void onCanGoForward(GeckoSession g, boolean can) { t.canForward = can; }
      @Override public GeckoResult<AllowOrDeny> onLoadRequest(GeckoSession g,
          GeckoSession.NavigationDelegate.LoadRequest r) {
        String url = r.uri;
        String l = url.toLowerCase();
        String[] rule = ruleFor(url);
        if (rule != null && rule[1].equals("block")) {
          t.kept++;
          return GeckoResult.fromValue(AllowOrDeny.DENY);
        }
        if (rule != null && rule[1].equals("redirect") && rule[2].length() > 0 && !rule[2].equals(url)) {
          g.loadUri(rule[2]);
          return GeckoResult.fromValue(AllowOrDeny.DENY);
        }
        if (l.startsWith("http:") || l.startsWith("https:")) {
          if (allowed(t, url)) return GeckoResult.fromValue(AllowOrDeny.ALLOW);
          note(t, "b" + url);
          return GeckoResult.fromValue(AllowOrDeny.DENY);
        }
        if (l.startsWith("about:") || l.startsWith("data:") || l.startsWith("file:") || l.startsWith("resource:") ||
            l.startsWith("blob:") || l.startsWith("moz-extension:"))
          return GeckoResult.fromValue(AllowOrDeny.ALLOW);
        try {                                    // (mail, phone, maps, stores: their apps)
          Intent i = new Intent(Intent.ACTION_VIEW, Uri.parse(url));
          i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
          a.startActivity(i);
        } catch (Throwable x) { }
        return GeckoResult.fromValue(AllowOrDeny.DENY);
      }
      @Override public GeckoResult<GeckoSession> onNewSession(GeckoSession g, String uri) {
        note(t, "N" + uri);                      // (the app decides: a new tab, or nothing)
        return null;
      }
    });
    s.setProgressDelegate(new GeckoSession.ProgressDelegate() {
      @Override public void onPageStart(GeckoSession g, String url) {
        t.url = url == null ? "" : url;
        t.progress = 0;
        String l = t.url.toLowerCase();
        t.security = l.startsWith("https:") ? 1 : l.startsWith("http:") ? 2 : 0;
        wake();
      }
      @Override public void onPageStop(GeckoSession g, boolean ok) {
        t.progress = 100;
        wake();
      }
      @Override public void onProgressChange(GeckoSession g, int p) { t.progress = p; }
      @Override public void onSecurityChange(GeckoSession g, GeckoSession.ProgressDelegate.SecurityInformation si) {
        if (si.isSecure) t.security = 1;
        else if (t.url.toLowerCase().startsWith("https:")) t.security = 3;
      }
      @Override public void onSessionStateChange(GeckoSession g, GeckoSession.SessionState st) { t.state = st; }
    });
    s.setContentDelegate(new GeckoSession.ContentDelegate() {
      @Override public void onTitleChange(GeckoSession g, String title) {
        t.title = title == null ? "" : title;
        wake();
      }
      @Override public void onFullScreen(GeckoSession g, boolean full) {
        t.full = full;
        wake();
      }
      @Override public void onContextMenu(GeckoSession g, int x, int y, GeckoSession.ContentDelegate.ContextElement e) {
        String image = e.type == GeckoSession.ContentDelegate.ContextElement.TYPE_IMAGE && e.srcUri != null ? e.srcUri : "";
        note(t, "C" + x + "\u0003" + y + "\u0003" + (e.linkUri == null ? "" : e.linkUri) + "\u0003" + image +
                "\u0003" + (e.textContent == null ? "" : e.textContent));
      }
      @Override public void onExternalResponse(GeckoSession g, WebResponse r) { download(a, t, r); }
      @Override public void onCrash(GeckoSession g) { gone(t); }
      @Override public void onKill(GeckoSession g) { gone(t); }
    });
    s.setPermissionDelegate(new GeckoSession.PermissionDelegate() {
      @Override public GeckoResult<Integer> onContentPermissionRequest(GeckoSession g,
          GeckoSession.PermissionDelegate.ContentPermission p) {
        String what = p.permission == GeckoSession.PermissionDelegate.PERMISSION_GEOLOCATION ? "location"
                    : p.permission == GeckoSession.PermissionDelegate.PERMISSION_DESKTOP_NOTIFICATION ? "notifications" : "";
        boolean ok = what.length() > 0 && permitted(t, what);
        if (!ok && what.length() > 0) note(t, "p" + what);
        return GeckoResult.fromValue(ok ? GeckoSession.PermissionDelegate.ContentPermission.VALUE_ALLOW
                                        : GeckoSession.PermissionDelegate.ContentPermission.VALUE_DENY);
      }
      @Override public void onMediaPermissionRequest(GeckoSession g, String uri,
          GeckoSession.PermissionDelegate.MediaSource[] video, GeckoSession.PermissionDelegate.MediaSource[] audio,
          GeckoSession.PermissionDelegate.MediaCallback cb) {
        boolean cam = video != null && video.length > 0 && permitted(t, "camera");
        boolean mic = audio != null && audio.length > 0 && permitted(t, "microphone");
        if (video != null && video.length > 0 && !cam) note(t, "pcamera");
        if (audio != null && audio.length > 0 && !mic) note(t, "pmicrophone");
        if (!cam && !mic) cb.reject();
        else cb.grant(cam ? video[0] : null, mic ? audio[0] : null);
      }
      @Override public void onAndroidPermissionsRequest(GeckoSession g, String[] perms,
          GeckoSession.PermissionDelegate.Callback cb) {
        boolean all = true;
        if (perms != null)
          for (String p : perms)
            if (a.checkSelfPermission(p) != android.content.pm.PackageManager.PERMISSION_GRANTED) all = false;
        if (all) cb.grant();
        else {
          try { a.requestPermissions(perms, 4247); } catch (Throwable x) { }
          cb.reject();
        }
      }
    });
    s.open(runtime(a));
    t.display = s.acquireDisplay();
    attach(t);
  }

  static boolean permitted(Tab t, String what) {
    for (String p : t.permit.split(",")) if (p.trim().equals(what)) return true;
    return false;
  }

  /** (its engine gone: the kit told, the page made afresh when shown again) */
  static void gone(Tab t) {
    try { if (t.session != null) t.session.close(); } catch (Throwable x) { }
    t.session = null;
    t.display = null;
    note(t, "g");
  }

  /** A download: into the app's Downloads folder, told as it goes ("d" url, file, percent, done,
   *  its name, type and size). */
  static void download(final Activity a, final Tab t, final WebResponse r) {
    final String url = r.uri;
    String type = r.headers.get("Content-Type");
    String disp = r.headers.get("Content-Disposition");
    String len = r.headers.get("Content-Length");
    final String mime = type == null ? "" : type.split(";")[0].trim();
    long sz = -1;
    try { if (len != null) sz = Long.parseLong(len.trim()); } catch (Throwable x) { }
    final long size = sz;
    String name = android.webkit.URLUtil.guessFileName(url, disp, mime);
    final File dir = a.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS);
    final File file = new File(dir, name);
    final String info = name + "\u0003" + mime + "\u0003" + size;
    final InputStream in = r.body;
    if (in == null) {
      note(t, "d" + url + "\u0003\u00030\u0003-1\u0003" + info);
      return;
    }
    new Thread(new Runnable() { public void run() {
      long got = 0;
      int last = -1;
      try {
        dir.mkdirs();
        FileOutputStream o = new FileOutputStream(file);
        byte[] b = new byte[65536];
        int n;
        while ((n = in.read(b)) > 0) {
          o.write(b, 0, n);
          got += n;
          int pct = size > 0 ? (int) (got * 100 / size) : 0;
          if (pct != last) {
            last = pct;
            note(t, "d" + url + "\u0003" + file.getAbsolutePath() + "\u0003" + pct + "\u00030\u0003" + info);
          }
        }
        o.close();
        note(t, "d" + url + "\u0003" + file.getAbsolutePath() + "\u0003100\u00031\u0003" + info);
      } catch (Throwable x) {
        note(t, "d" + url + "\u0003" + file.getAbsolutePath() + "\u00030\u0003-1\u0003" + info);
      } finally {
        try { in.close(); } catch (Throwable x) { }
      }
    }}).start();
  }

  static Tab tab(Activity a, String key) {
    synchronized (tabs) {
      Tab t = tabs.get(key);
      if (t == null) {
        t = new Tab();
        t.key = key;
        t.act = a;
        tabs.put(key, t);
      }
      return t;
    }
  }

  /** The kit's commands: show (key, url), hide, close, back, forward, reload, stop, sleep (key),
   *  run (key, script), allow (key, hosts...), permit (key, what), find (key, forward, text), set
   *  (key, name, value), rules, inject, block (their JSON), snap (key, path), caps, and info (key) --
   *  what Android's WebView glue answers, the same way. */
  public static String call(final Activity a, final String what, final String[] args) {
    final String key = args.length > 0 ? args[0] : "";
    final String arg = args.length > 1 ? args[1] : "";
    if (what.equals("available")) return "1";
    if (what.equals("caps")) {
      return "sessions,suspend,snapshot,find,contextmenu,newwindow,intercept,redirect,inject,useragent," +
             "desktopmode,forcedark,profiles,private,extensions,trackingprotection";
    }
    if (what.equals("rules") || what.equals("inject") || what.equals("block")) {
      if (what.equals("rules")) rulesJson = key;
      else if (what.equals("inject")) injectJson = key;
      else blockJson = key;
      a.runOnUiThread(new Runnable() { public void run() { sendRules(); } });
      return "1";
    }
    if (what.equals("set")) {
      final String value = args.length > 2 ? args[2] : "";
      synchronized (settings) {
        HashMap<String, String> m = settings.get(key);
        if (m == null) {
          m = new HashMap<String, String>();
          settings.put(key, m);
        }
        m.put(arg, value);
      }
      a.runOnUiThread(new Runnable() { public void run() {
        Tab t;
        synchronized (tabs) { t = tabs.get(key); }
        // (dark: the pages' preferred scheme, every page's -- GeckoView has no page made dark alone)
        if (arg.equals("dark") && runtime != null)
          runtime.getSettings().setPreferredColorScheme(value.equals("1") ? GeckoRuntimeSettings.COLOR_SCHEME_DARK
                                                                          : GeckoRuntimeSettings.COLOR_SCHEME_SYSTEM);
        if (t == null || t.session == null) return;
        GeckoSessionSettings s = t.session.getSettings();
        if (arg.equals("desktop")) {
          boolean on = value.equals("1");
          s.setUserAgentMode(on ? GeckoSessionSettings.USER_AGENT_MODE_DESKTOP : GeckoSessionSettings.USER_AGENT_MODE_MOBILE);
          s.setViewportMode(on ? GeckoSessionSettings.VIEWPORT_MODE_DESKTOP : GeckoSessionSettings.VIEWPORT_MODE_MOBILE);
          t.session.reload();
        } else if (arg.equals("ua")) {
          s.setUserAgentOverride(value.length() > 0 ? value : null);
          t.session.reload();
        } else if (arg.equals("sleep")) sleep(t);
      }});
      return "1";
    }
    if (what.equals("show")) {
      a.runOnUiThread(new Runnable() { public void run() {
        Tab t = tab(a, key);
        if (t.view == null) {
          t.view = new Surface(a, t);
          RetroGlue.view(a, "gecko:" + key, t.view);
        }
        if (t.session == null) {
          open(a, t);
          if (t.asleep && t.state != null) {
            t.session.restoreState(t.state);     // (asleep: back with its history and its place)
            t.asleep = false;
            t.loaded = arg;
            return;
          }
          t.asleep = false;
          t.loaded = "";
        }
        t.session.setActive(true);
        if (!arg.equals(t.loaded)) {
          t.loaded = arg;
          t.session.loadUri(arg);
        }
      }});
      return "1";
    }
    final Tab t;
    synchronized (tabs) { t = tabs.get(key); }
    if (t == null) return "";
    if (what.equals("info")) {
      boolean out = t.backOut;
      t.backOut = false;
      StringBuilder n = new StringBuilder();
      int kept = t.kept;
      t.kept -= kept;
      if (kept > 0) n.append('k').append(kept).append('\u0002');
      n.append(t.full ? "f1" : "f0").append('\u0002');
      n.append('S').append(t.security).append('\u0002');
      if (!t.iconTold) {
        t.iconTold = true;
        n.append('I').append(t.favicon).append('\u0002');
      }
      synchronized (t.notes) {
        for (String x : t.notes) n.append(x).append('\u0002');
        t.notes.clear();
      }
      return t.url + "\t" + t.title.replace('\t', ' ') + "\t" + t.progress + "\t" + (t.canBack ? "1" : "0") +
             "\t" + (out ? "1" : "0") + "\t" + (t.canForward ? "1" : "0") + "\t" + n;
    }
    if (what.equals("permit")) {
      t.permit = arg;
      return "1";
    }
    if (what.equals("allow")) {
      String[] hs = new String[Math.max(0, args.length - 1)];
      for (int i = 1; i < args.length; i++) hs[i - 1] = args[i];
      t.hosts = hs;
      return "1";
    }
    a.runOnUiThread(new Runnable() { public void run() {
      try {
        GeckoSession s = t.session;
        if (what.equals("close")) {
          synchronized (tabs) { tabs.remove(key); }
          if (s != null) {
            if (t.display != null) s.releaseDisplay(t.display);
            s.close();
          }
          RetroGlue.forget(a, "gecko:" + key);
          return;
        }
        if (s == null) return;
        if (what.equals("hide")) s.setActive(false);           // (out of sight: it uses less)
        else if (what.equals("back")) s.goBack();
        else if (what.equals("forward")) s.goForward();
        else if (what.equals("reload")) s.reload();
        else if (what.equals("stop")) s.stop();
        else if (what.equals("run")) runIn(t, arg);
        else if (what.equals("sleep")) sleep(t);
        else if (what.equals("find")) {
          String text = args.length > 2 ? args[2] : "";
          if (text.length() == 0) {
            s.getFinder().clear();
            t.findText = "";
            return;
          }
          int flags = arg.equals("1") ? 0 : GeckoSession.FINDER_FIND_BACKWARDS;
          s.getFinder().find(text.equals(t.findText) ? null : text, flags).accept(r -> {
            if (r != null) note(t, "F" + (r.found ? r.current : 0) + "\u0003" + r.total);
          }, err -> { });
          t.findText = text;
        } else if (what.equals("snap")) {
          final String path = arg;
          if (t.display == null) return;
          t.display.capturePixels().accept(b -> {
            try {
              FileOutputStream o = new FileOutputStream(path);
              b.compress(Bitmap.CompressFormat.PNG, 90, o);
              o.close();
              note(t, "P" + path);
            } catch (Throwable x) { }
          }, err -> { });
        }
      } catch (Throwable x) { }
    }});
    return "1";
  }

  /** Asleep: its history and place kept (its last SessionState), its session let go of -- the
   *  memory given back; shown again, made afresh from them. */
  static void sleep(Tab t) {
    if (t.session == null) return;
    try {
      t.session.flushSessionState();
      if (t.display != null) t.session.releaseDisplay(t.display);
      t.session.close();
    } catch (Throwable x) { }
    t.display = null;
    t.session = null;
    t.port = null;
    t.asleep = true;
  }
}
