package org.retro.gecko;

import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.graphics.Bitmap;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.util.Base64;
import android.view.KeyEvent;
import android.view.accessibility.AccessibilityManager;
import java.io.File;
import java.io.FileOutputStream;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.Iterator;
import java.util.List;
import org.json.JSONArray;
import org.json.JSONObject;
import org.mozilla.geckoview.AllowOrDeny;
import org.mozilla.geckoview.BasicSelectionActionDelegate;
import org.mozilla.geckoview.ContentBlocking;
import org.mozilla.geckoview.GeckoPreferenceController;
import org.mozilla.geckoview.GeckoResult;
import org.mozilla.geckoview.GeckoRuntime;
import org.mozilla.geckoview.GeckoRuntimeSettings;
import org.mozilla.geckoview.GeckoSession;
import org.mozilla.geckoview.GeckoSessionSettings;
import org.mozilla.geckoview.StorageController;
import org.mozilla.geckoview.TranslationsController;
import org.mozilla.geckoview.WebExtension;
import org.mozilla.geckoview.WebNotification;
import org.mozilla.geckoview.WebNotificationDelegate;
import org.mozilla.geckoview.WebRequestError;
import org.mozilla.geckoview.WebResponse;
import org.retro.RetroGlue;

/** retro_geckoview's Java: Mozilla's GeckoView as an engine of Retro Nim UI's webView (Android).
 *  One GeckoRuntime for the app, a GeckoSession for each page (a tab), its picture drawn by
 *  GeckoDisplay into a surface the kit lays out where the app draws the page (GeckoPage, glueView) --
 *  not GeckoView's own View. What each session's delegates say is kept as notes and told to the kit
 *  the way Android's WebView glue tells it ("info": the same fields, the same codes), so the kit
 *  reads both alike; what only this engine has (0.99.52) -- a page's questions, what it plays, the
 *  add-ons' buttons, translation -- as events of its own, small JSON texts (`post`). A built-in web
 *  extension (assets/retro-gecko) runs the app's scripts in pages, puts its scripts and styles in,
 *  finds the pages' icons and keeps requests to its rules.
 *
 *  Most of 0.99.52's came from Qaws, a browser (github.com/foxoman/qaws).
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net */
public final class RetroGecko {
  private RetroGecko() { }

  static final String EXT_ID = "{a7c3e9f1-52d4-4c6b-8e0f-3b9d7a1c5e24}";
  static final Handler ui = new Handler(Looper.getMainLooper());
  static Activity act;
  static Context app;                            // (the app's own, there before any window)
  static GeckoRuntime runtime;
  static WebExtension ext;                       // (the built-in extension, once it is in)
  static WebExtension.Port bgPort;               // (its background page: the rules go there)
  static String rulesJson = "[]", injectJson = "[]", blockJson = "{}";
  static volatile JSONObject config = new JSONObject();       // (`geckoSettings`)
  static final HashMap<String, Tab> tabs = new HashMap<String, Tab>();
  static final HashMap<String, HashMap<String, String>> settings = new HashMap<String, HashMap<String, String>>();
  static volatile Tab front;                     // (the page shown last)
  private static int windows;

  /** A page: its session, the surface it is drawn on, what it said since the kit last asked. */
  static final class Tab {
    String key = "";
    GeckoSession session;
    GeckoPage page;
    WebExtension.Port port;                      // (its content script's, for the app's scripts)
    GeckoSession.SessionState state;             // (its history and place: kept, for when it sleeps)
    org.mozilla.geckoview.MediaSession media;
    volatile String url = "", title = "", favicon = "", loaded = "", error = "";
    volatile int progress = 100, security, kept, holds, arts;
    volatile boolean canBack, canForward, backOut, full, iconTold = true, asleep, shown, priv, popup;
    volatile String permit = "";
    volatile String[] hosts = new String[0];
    String findText = "";
    File art;
    boolean read;                                // (0.99.57: a screen reader's tree of it was made)
    volatile float zoom = 1f;                    // (0.99.33: its pages' zoom, the content script's)
    final ArrayList<String> notes = new ArrayList<String>();
    final ArrayList<JSONObject> pending = new ArrayList<JSONObject>();   // (told before its port came)
  }

  // ---- told to the app ------------------------------------------------------------------------------

  static JSONObject j(Object... kv) {
    JSONObject o = new JSONObject();
    try { for (int i = 0; i + 1 < kv.length; i += 2) o.put((String) kv[i], kv[i + 1]); } catch (Throwable x) { }
    return o;
  }

  static void post(String event, JSONObject o) {
    try { RetroGlue.post("gecko", event, o.toString()); } catch (Throwable x) { }
  }

  static void trouble(String where, Throwable x) {
    android.util.Log.w("RetroGecko", where, x);
    post("trouble", j("where", where, "what", String.valueOf(x)));
  }

  static void note(Tab t, String n) {
    synchronized (t.notes) { t.notes.add(n); }
    wake();
  }

  /** (one that is no page's own -- an add-on's new tab --: told by the page in front) */
  static void noteFront(String n) {
    Tab t = front;
    if (t != null) note(t, n);
  }

  static void wake() {
    try { RetroGlue.post("gecko", "note", ""); } catch (Throwable x) { }
  }

  static boolean cfg(String name, boolean or) { return config.optBoolean(name, or); }

  static String set(String key, String name) {
    synchronized (settings) {
      HashMap<String, String> m = settings.get(key);
      return m == null || m.get(name) == null ? "" : m.get(name);
    }
  }

  // ---- addresses --------------------------------------------------------------------------------------

  /** The rule of `url` (the app's: pattern, allow / block / redirect, to), null none. */
  static String[] ruleFor(String url) {
    if (rulesJson.length() < 3) return null;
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
    return under(host(url), pattern.toLowerCase());
  }

  static String host(String url) {
    try {
      String h = Uri.parse(url).getHost();
      return h == null ? "" : h.toLowerCase();
    } catch (Throwable x) { return ""; }
  }

  static boolean under(String h, String site) { return h.length() > 0 && (h.equals(site) || h.endsWith("." + site)); }

  static boolean allowed(Tab t, String url) {
    if (t.hosts.length == 0) return true;
    String h = host(url);
    for (String s : t.hosts) if (under(h, s)) return true;
    return false;
  }

  static boolean permitted(Tab t, String what) {
    if (what.length() == 0) return false;
    for (String p : t.permit.split(",")) if (p.trim().equals(what)) return true;
    return false;
  }

  // ---- the runtime ------------------------------------------------------------------------------------

  static int etp() {
    int l = config.optInt("tracking", 1);
    return l == 0 ? ContentBlocking.EtpLevel.NONE : l == 1 ? ContentBlocking.EtpLevel.DEFAULT : ContentBlocking.EtpLevel.STRICT;
  }

  static int httpsMode() {
    int m = config.optInt("https", 0);
    return m == 0 ? GeckoRuntimeSettings.ALLOW_ALL : m == 1 ? GeckoRuntimeSettings.HTTPS_ONLY_PRIVATE : GeckoRuntimeSettings.HTTPS_ONLY;
  }

  static int scheme() {
    int s = config.optInt("scheme", 0);
    return s == 1 ? GeckoRuntimeSettings.COLOR_SCHEME_LIGHT : s == 2 ? GeckoRuntimeSettings.COLOR_SCHEME_DARK
                  : GeckoRuntimeSettings.COLOR_SCHEME_SYSTEM;
  }

  /** How much memory the engine may take: 0 little, 1 some, 2 plenty -- the device's, or as the app asks
   *  (`GeckoSettings.memory`). */
  static int room(Context c) {
    int m = config.optInt("memory", 0);
    if (m > 0) return m == 1 ? 0 : 2;
    try {
      android.app.ActivityManager a = (android.app.ActivityManager) c.getSystemService(Context.ACTIVITY_SERVICE);
      android.app.ActivityManager.MemoryInfo i = new android.app.ActivityManager.MemoryInfo();
      a.getMemoryInfo(i);
      return a.isLowRamDevice() || i.totalMem < (3500L << 20) ? 0 : i.totalMem < (7000L << 20) ? 1 : 2;
    } catch (Throwable x) { return 1; }
  }

  /** The engine's own preferences: the app's, and no tree for helpers with no screen reader on. */
  static JSONObject prefs(Context c) {
    JSONObject p = new JSONObject();
    try {
      JSONObject own = config.optJSONObject("prefs");
      if (own != null) p = new JSONObject(own.toString());
      if (!p.has("accessibility.force_disabled")) p.put("accessibility.force_disabled", GeckoMore.reader(c) ? 0 : 1);
      // (0.99.52, Qaws': the graphics card's work in a process of its own is some 20 MB, one more to start before
      // the first picture; one kept ready for the next site 35 MB. Both where memory is there for them)
      if (!p.has("layers.gpu-process.enabled")) p.put("layers.gpu-process.enabled", room(c) == 2);
      if (!p.has("dom.ipc.processPrelaunch.enabled")) p.put("dom.ipc.processPrelaunch.enabled", room(c) > 0);
    } catch (Throwable x) { }
    return p;
  }

  /** (given to the engine before it starts: its configuration file) */
  static String startFile(Context c) {
    try {
      JSONObject prefs = prefs(c);
      StringBuilder b = new StringBuilder("env:\n  MOZ_CRASHREPORTER_DISABLE: \"1\"\nprefs:\n");     // (manifest.txt)
      Iterator<String> it = prefs.keys();
      while (it.hasNext()) {
        String k = it.next();
        Object v = prefs.get(k);
        b.append("  ").append(k).append(": ");
        if (v instanceof String) b.append('"').append(((String) v).replace("\\", "\\\\").replace("\"", "\\\"")).append('"');
        else b.append(v);
        b.append('\n');
      }
      File f = new File(c.getFilesDir(), "retro-gecko.yaml");
      FileOutputStream o = new FileOutputStream(f);
      o.write(b.toString().getBytes("UTF-8"));
      o.close();
      return f.getAbsolutePath();
    } catch (Throwable x) { trouble("settings file", x); return null; }
  }

  // ---- begun with the app's process (GeckoStart) ----
  // What the engine was told last is kept, with whether a page came in the first moments of that run: the next
  // one then begins the engine before its window. That it did is written down before anything else, and taken
  // back by the page that comes: a run that shows none, or that ends in its start, is the last one begun so.

  static final long SOON = 10000;                // (ms after the process began)
  private static boolean met;                    // (the app's window has come for the engine)
  private static String begunWith = "";          // (the settings it was made with, as text)
  static boolean addonsIn = true;                // (there is an add-on besides the kit's own part: not known, yes)

  static android.content.SharedPreferences kept(Context c) { return c.getSharedPreferences("retro-gecko", Context.MODE_PRIVATE); }

  static void early(Context c) {
    if (runtime != null) return;
    android.content.SharedPreferences k = kept(c);
    if (!k.getBoolean("soon", false)) return;
    k.edit().putBoolean("soon", false).commit();
    try {
      config = new JSONObject(k.getString("config", "{}"));
      make(c);
      android.util.Log.i("RetroGecko", "the engine begun with the app's process");
    } catch (Throwable x) { trouble("early start", x); }
  }

  /** The runtime, made once, the built-in extension put in; the app's window is there. */
  static GeckoRuntime runtime(final Activity a) {
    act = a;
    if (met) return runtime;
    met = true;
    final Context c = a.getApplicationContext();
    final String now = config.toString();
    if (runtime == null) make(c);
    else if (!now.equals(begunWith)) apply(c);
    boolean soon = android.os.Build.VERSION.SDK_INT >= 24 &&
        android.os.SystemClock.elapsedRealtime() - android.os.Process.getStartElapsedRealtime() < SOON;
    kept(c).edit().putBoolean("soon", soon).putString("config", now).apply();
    // (a folding phone shut or unfolded, "Display size" in the settings: the engine asks how fine the screen is once)
    c.registerComponentCallbacks(new android.content.ComponentCallbacks() {
      final int first = c.getResources().getConfiguration().densityDpi;
      int dpi = first;
      @Override public void onConfigurationChanged(android.content.res.Configuration g) {
        if (g.densityDpi == dpi || g.densityDpi <= 0) return;
        dpi = g.densityDpi;
        GeckoPreferenceController.setGeckoPref("layout.css.devPixelsPerPx", dpi == first ? "-1.0" : String.valueOf(dpi / 160f),
            GeckoPreferenceController.PREF_BRANCH_DEFAULT).accept(v -> { }, x -> trouble("screen", x));
      }
      @Override public void onLowMemory() { }
    });
    return runtime;
  }

  private static void make(final Context c) {
    app = c;
    begunWith = config.toString();
    addonsIn = kept(c).getBoolean("addons", true);
    GeckoRuntimeSettings.Builder b = new GeckoRuntimeSettings.Builder()
        .extensionsWebAPIEnabled(true)            // (addons.mozilla.org's own Install button works)
        // (a process of its own for the add-ons, some 45 MB, once there is one: the kit's own part needs none)
        .extensionsProcessEnabled(addonsIn)
        .javaScriptEnabled(cfg("js", true))
        .webFontsEnabled(cfg("webfonts", true))
        .remoteDebuggingEnabled(cfg("debug", false))
        .consoleOutput(false)
        .globalPrivacyControlEnabled(cfg("gpc", false))
        .loginAutofillEnabled(true)
        .lowMemoryDetection(true)
        // (as Firefox for Android itself: the sites one signs in to have a process of their own, the
        // rest share a few -- an ad's frame does not start one while its page loads)
        .isolatedProcessEnabled(true)
        .preferredColorScheme(scheme())
        .allowInsecureConnections(httpsMode())
        .fontSizeFactor((float) config.optDouble("fontsize", 1.0))
        .automaticFontSizeAdjustment(false)
        .contentBlocking(new ContentBlocking.Settings.Builder()
            .enhancedTrackingProtectionLevel(etp())
            .strictSocialTrackingProtection(etp() == ContentBlocking.EtpLevel.STRICT)
            .cookieBehavior(ContentBlocking.CookieBehavior.ACCEPT_FIRST_PARTY_AND_ISOLATE_OTHERS)
            .cookiePurging(true)
            .queryParameterStrippingEnabled(cfg("stripparams", false))
            .safeBrowsing(cfg("safebrowsing", true) ? ContentBlocking.SafeBrowsing.DEFAULT : ContentBlocking.SafeBrowsing.NONE)
            .build());
    String dns = config.optString("dns", "");
    if (dns.length() > 0) b.trustedRecursiveResolverMode(GeckoRuntimeSettings.TRR_MODE_FIRST).trustedRecursiveResolverUri(dns);
    String file = startFile(c);
    if (file != null) b.configFilePath(file);
    GeckoRuntimeSettings s = b.build();
    s.setWebContentIsolationStrategy(GeckoRuntimeSettings.STRATEGY_ISOLATE_HIGH_VALUE);
    runtime = GeckoRuntime.create(c, s);
    runtime.setAutocompleteStorageDelegate(GeckoLogins.delegate(c));
    runtime.setWebNotificationDelegate(new WebNotificationDelegate() {
      @Override public void onShowNotification(final WebNotification n) {
        int id = GeckoAsks.wait(x -> { if (x.optBoolean("ok")) n.click(); else n.dismiss(); });
        post("notify", j("id", id, "title", GeckoAsks.s(n.title), "text", GeckoAsks.s(n.text), "from", GeckoAsks.s(n.source)));
        n.show();
      }
    });
    runtime.setServiceWorkerDelegate(new GeckoRuntime.ServiceWorkerDelegate() {
      @Override public GeckoResult<GeckoSession> onOpenWindow(String url) {
        Tab t = window(null, url, "window");
        noteFront("N" + url + "\u0003" + t.key);
        return GeckoResult.fromValue(t.session);
      }
    });
    GeckoAddons.start(runtime);
    runtime.getWebExtensionController().ensureBuiltIn("resource://android/assets/retro-gecko/", EXT_ID).accept(e -> {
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
    }, err -> trouble("built-in extension", err));
    try {
      AccessibilityManager m = (AccessibilityManager) c.getSystemService(Context.ACCESSIBILITY_SERVICE);
      if (m != null) {                             // (a reader turned on later)
        m.addTouchExplorationStateChangeListener(on -> applyPrefs(c));
        m.addAccessibilityStateChangeListener(on -> applyPrefs(c));
      }
    } catch (Throwable x) { }
    runtime.warmUp();
  }

  /** The settings told again while it runs. */
  static void apply(Context c) {
    if (runtime == null) return;
    GeckoRuntimeSettings s = runtime.getSettings();
    s.setPreferredColorScheme(scheme());
    s.setAllowInsecureConnections(httpsMode());
    s.setJavaScriptEnabled(cfg("js", true));
    s.setWebFontsEnabled(cfg("webfonts", true));
    s.setGlobalPrivacyControl(cfg("gpc", false));
    s.setFontSizeFactor((float) config.optDouble("fontsize", 1.0));
    String dns = config.optString("dns", "");
    s.setTrustedRecursiveResolverMode(dns.length() == 0 ? GeckoRuntimeSettings.TRR_MODE_OFF : GeckoRuntimeSettings.TRR_MODE_FIRST);
    if (dns.length() > 0) s.setTrustedRecursiveResolverUri(dns);
    ContentBlocking.Settings k = s.getContentBlocking();
    k.setEnhancedTrackingProtectionLevel(etp());
    k.setStrictSocialTrackingProtection(etp() == ContentBlocking.EtpLevel.STRICT);
    k.setQueryParameterStrippingEnabled(cfg("stripparams", false));
    k.setSafeBrowsing(cfg("safebrowsing", true) ? ContentBlocking.SafeBrowsing.DEFAULT : ContentBlocking.SafeBrowsing.NONE);
    applyPrefs(c);
  }

  private static String prefsTold = "";
  static void applyPrefs(Context c) {
    if (runtime == null) return;
    JSONObject p = prefs(c);
    String mark = p.toString();
    if (mark.equals(prefsTold)) return;
    prefsTold = mark;
    ArrayList<GeckoPreferenceController.SetGeckoPreference<?>> l = new ArrayList<GeckoPreferenceController.SetGeckoPreference<?>>();
    Iterator<String> it = p.keys();
    int at = GeckoPreferenceController.PREF_BRANCH_USER;
    while (it.hasNext()) {
      String k = it.next();
      Object v = p.opt(k);
      if (v instanceof Boolean) l.add(GeckoPreferenceController.SetGeckoPreference.setBoolPref(k, (Boolean) v, at));
      else if (v instanceof Integer) l.add(GeckoPreferenceController.SetGeckoPreference.setIntPref(k, (Integer) v, at));
      else if (v instanceof String) l.add(GeckoPreferenceController.SetGeckoPreference.setStringPref(k, (String) v, at));
    }
    if (l.size() > 0) GeckoPreferenceController.setGeckoPrefs(l).accept(r -> {
      if (GeckoMore.reader(c)) readers(c);
      else runtime.getSettings().setForceEnableAccessibility(false);
    }, x -> trouble("preferences", x));
  }

  static void sendRules() {
    if (bgPort == null) return;
    try {
      bgPort.postMessage(j("t", "rules", "rules", new JSONArray(rulesJson), "block", new JSONObject(blockJson),
                           "inject", new JSONArray(injectJson)));
    } catch (Throwable x) { trouble("rules", x); }
  }

  /** (the background page: requests kept out, counted for the pages they were for) */
  static void fromBackground(Object m) {
    try {
      JSONObject o = (JSONObject) m;
      if (o.optString("t").equals("bad")) { trouble("rules", new Exception(o.optString("why"))); return; }
      if (!"kept".equals(o.optString("t"))) return;
      JSONArray l = o.optJSONArray("list");
      for (int i = 0; l != null && i < l.length(); i++) {
        JSONObject x = l.optJSONObject(i);
        String h = x.optString("host");
        synchronized (tabs) {
          for (Tab t : tabs.values()) if (host(t.url).equals(h)) { t.kept += x.optInt("n"); break; }
        }
      }
      wake();
    } catch (Throwable x) { }
  }

  // ---- a page's own script ------------------------------------------------------------------------------

  static void attach(final Tab t) {
    if (ext == null || t.session == null) return;
    t.session.getWebExtensionController().setMessageDelegate(ext, new WebExtension.MessageDelegate() {
      @Override public GeckoResult<Object> onMessage(String app, Object m, WebExtension.MessageSender s) {
        try {
          JSONObject o = (JSONObject) m;
          if ("inject".equals(o.optString("t"))) {
            JSONArray out = new JSONArray(), all = new JSONArray(injectJson);
            String url = o.optString("url");
            for (int i = 0; i < all.length(); i++) {
              JSONObject it = all.getJSONObject(i);
              if (matches(it.optString("site"), url)) out.put(it);
            }
            return GeckoResult.<Object>fromValue(out.toString());   // (as words: JSON itself is refused on its way back)
          }
        } catch (Throwable x) { }
        return null;
      }
      @Override public void onConnect(WebExtension.Port port) {
        t.port = port;
        port.setDelegate(new WebExtension.PortDelegate() {
          @Override public void onPortMessage(Object m, WebExtension.Port p) {
            if (!(m instanceof JSONObject)) return;
            JSONObject o = (JSONObject) m;
            String k = o.optString("t");
            if (k.equals("icon")) {
              t.favicon = o.optString("href");
              t.iconTold = false;
              wake();
            } else if (k.equals("post")) note(t, "m" + o.optString("m"));
            else if (k.equals("alone")) note(t, "A" + o.optInt("w") + "\u0003" + o.optInt("h"));
          }
          @Override public void onDisconnect(WebExtension.Port p) { if (t.port == p) t.port = null; }
        });
        if (t.zoom != 1f) tell(t, j("t", "zoom", "z", (double) t.zoom));       // (a new page at the tab's zoom)
        ArrayList<JSONObject> w;
        synchronized (t.pending) {
          w = new ArrayList<JSONObject>(t.pending);
          t.pending.clear();
        }
        for (JSONObject o : w) tell(t, o);
      }
    }, "retro");
  }

  /** `o` to the page's script; one not there yet has it as it comes (the last 64). */
  static void tell(Tab t, JSONObject o) {
    WebExtension.Port p = t.port;
    if (p == null) {
      synchronized (t.pending) {
        if (t.pending.size() >= 64) t.pending.remove(0);
        t.pending.add(o);
      }
      return;
    }
    try { p.postMessage(o); } catch (Throwable x) { trouble("page script", x); }
  }

  /** (0.99.33) The app's shortcuts kept from the pages ("keys"): Android's key code and its Ctrl
   *  (1), Alt (2), Shift (4), Meta (8). */
  static volatile int[][] appKeys = new int[0][];

  static int appKey(int code, KeyEvent e) {
    int m = (e.isCtrlPressed() ? 1 : 0) | (e.isAltPressed() ? 2 : 0) | (e.isShiftPressed() ? 4 : 0) |
            (e.isMetaPressed() ? 8 : 0);
    int[][] ks = appKeys;
    for (int i = 0; i < ks.length; i++) if (ks[i][0] == code && ks[i][1] == m) return i;
    return -1;
  }

  // ---- a page --------------------------------------------------------------------------------------------

  /** Its session, not open yet: its settings (its profile and privacy fixed as it is made), its delegates. */
  static GeckoSession build(final Tab t) {
    boolean desktop = set(t.key, "desktop").equals("1");
    GeckoSessionSettings.Builder b = new GeckoSessionSettings.Builder()
        .usePrivateMode(t.priv = set(t.key, "private").equals("1"))
        .useTrackingProtection(true)
        .suspendMediaWhenInactive(false)
        .fullAccessibilityTree(false)
        .userAgentMode(desktop ? GeckoSessionSettings.USER_AGENT_MODE_DESKTOP : GeckoSessionSettings.USER_AGENT_MODE_MOBILE)
        .viewportMode(desktop ? GeckoSessionSettings.VIEWPORT_MODE_DESKTOP : GeckoSessionSettings.VIEWPORT_MODE_MOBILE);
    String profile = set(t.key, "profile"), ua = set(t.key, "ua");
    if (profile.length() > 0) b.contextId(profile);
    if (ua.length() > 0) b.userAgentOverride(ua);
    GeckoSession s = new GeckoSession(b.build());
    t.session = s;
    t.port = null;
    delegates(t, s);
    return s;
  }

  /** Its view made and given to the kit's layout. */
  static void lay(Activity a, Tab t) {
    t.page = new GeckoPage(a, t);
    t.session.getTextInput().setView(t.page);        // (the keyboard on the screen types into this view)
    t.page.take(t.session.acquireDisplay());
    RetroGlue.view(a, "gecko:" + t.key, t.page);
    readers(a);
  }

  /** (0.99.57, from Qaws) The pages' trees for a screen reader, made only once one is on: the engine's side of a
   *  tree holds the page's view and all its delegates for good. Asked for as a page is laid, as a reader comes on
   *  -- after the preference that forbids them is gone -- and as each page has come: the engine takes the word
   *  as it begins, too early, and forgets it. */
  static void readers(Context c) {
    if (runtime == null || !GeckoMore.reader(c)) return;
    ArrayList<Tab> l;
    synchronized (tabs) { l = new ArrayList<Tab>(tabs.values()); }
    try {
      for (Tab t : l)
        if (!t.read && t.page != null && t.session != null) {
          t.session.getAccessibility().setView(t.page);
          t.read = true;
        }
      runtime.getSettings().setForceEnableAccessibility(true);
    } catch (Throwable x) { trouble("screen reader", x); }
  }

  /** (0.99.57) A closed session let go of what it was given: the engine's Java side outlives it a while. */
  static void quiet(GeckoSession s, boolean read) {
    try {
      s.setNavigationDelegate(null);
      s.setProgressDelegate(null);
      s.setScrollDelegate(null);
      s.setContentDelegate(null);
      s.setSelectionActionDelegate(null);
      s.setPromptDelegate(null);
      s.setPermissionDelegate(null);
      s.setMediaSessionDelegate(null);
      s.setTranslationsSessionDelegate(null);
      s.getTextInput().setView(null);
      if (read) s.getAccessibility().setView(null);
      if (ext != null) s.getWebExtensionController().setMessageDelegate(ext, null, "retro");
    } catch (Throwable x) { trouble("quiet", x); }
  }

  /** A window the engine asks for -- a page's, an add-on's popup --: a page of the same profile, its
   *  session given back not open (the engine opens it, `window.opener` kept). One the app does not show
   *  in a minute is let go of. */
  static Tab window(Tab from, String url, String why) {
    final Tab t = new Tab();
    t.key = "gecko-" + why.charAt(0) + Long.toString(System.currentTimeMillis(), 36) + "-" + (++windows);
    t.popup = why.equals("popup");
    if (from != null) synchronized (settings) {
      HashMap<String, String> m = settings.get(from.key);
      if (m != null) settings.put(t.key, new HashMap<String, String>(m));
    }
    t.loaded = url == null ? "" : url;
    t.url = t.loaded;
    t.progress = 0;
    build(t);
    synchronized (tabs) { tabs.put(t.key, t); }
    ui.postDelayed(new Runnable() { public void run() {
      if (!t.shown) close(t);
    }}, 60000);
    return t;
  }

  static void close(Tab t) {
    synchronized (tabs) { tabs.remove(t.key); }
    synchronized (settings) { settings.remove(t.key); }
    letGo(t);
    if (t.art != null) t.art.delete();
    if (front == t) front = null;
  }

  /** Its session and its view let go of. */
  static void letGo(Tab t) {
    GeckoSession s = t.session;
    GeckoPage p = t.page;
    t.session = null;
    t.page = null;
    t.port = null;
    if (t.media != null) post("media", j("k", t.key, "off", true));
    t.media = null;
    t.holds = 0;
    try {
      if (p != null) {
        if (s != null && p.display != null) s.releaseDisplay(p.let());
        RetroGlue.forget(act, "gecko:" + t.key);
      }
      if (s != null) {
        s.close();
        quiet(s, t.read);
      }
    } catch (Throwable x) { trouble("let go", x); }
    t.read = false;
  }

  /** Asleep: its history and place kept (its last SessionState), the memory given back; shown again,
   *  made afresh from them. */
  static void sleep(Tab t) {
    if (t.session == null) return;
    letGo(t);
    t.asleep = true;
    t.progress = 100;
  }

  /** (its engine gone: the kit told, the page made afresh, where it was, when shown again) */
  static void gone(Tab t) {
    letGo(t);
    t.asleep = true;
    note(t, "g");
  }

  static void load(Tab t, String url) {
    t.loaded = url;
    String l = url.toLowerCase();
    GeckoSession.Loader g = new GeckoSession.Loader();
    if (l.startsWith("html:")) g.data(url.substring(5), "text/html");
    else if (l.startsWith("file:") || l.startsWith("content:")) g.uri(url);
    else g.uri(url);
    t.session.load(g);
  }

  static String esc(String s) {
    return s.replace("&", "&amp;").replace("<", "&lt;").replace("\"", "&quot;").replace("'", "&#39;");
  }

  static String why(int code) {
    switch (code) {
      case WebRequestError.ERROR_OFFLINE: return "offline";
      case WebRequestError.ERROR_UNKNOWN_HOST: return "host";
      case WebRequestError.ERROR_CONNECTION_REFUSED: return "refused";
      case WebRequestError.ERROR_NET_TIMEOUT: return "timeout";
      case WebRequestError.ERROR_NET_RESET: case WebRequestError.ERROR_NET_INTERRUPT: return "reset";
      case WebRequestError.ERROR_REDIRECT_LOOP: return "loop";
      case WebRequestError.ERROR_SECURITY_BAD_CERT: case WebRequestError.ERROR_SECURITY_SSL: return "cert";
      case WebRequestError.ERROR_BAD_HSTS_CERT: return "hsts";
      case WebRequestError.ERROR_HTTPS_ONLY: return "https";
      case WebRequestError.ERROR_SAFEBROWSING_MALWARE_URI: case WebRequestError.ERROR_SAFEBROWSING_PHISHING_URI:
      case WebRequestError.ERROR_SAFEBROWSING_UNWANTED_URI: case WebRequestError.ERROR_SAFEBROWSING_HARMFUL_URI: return "unsafe";
      default: return "other";
    }
  }

  /** The page shown for one that could not be: the app's words for why ("words"), Try again, and -- a
   *  certificate that cannot be trusted, a site with no https -- going on all the same. */
  static String errorPage(String url, String code) {
    JSONObject words = config.optJSONObject("words");
    if (words == null) words = new JSONObject();
    JSONArray w = words.optJSONArray(code);
    String title = w == null ? "This page did not open" : w.optString(0), text = w == null ? "" : w.optString(1);
    String go = "location.replace(" + JSONObject.quote(url).replace("<", "\\u003c") + ")", more = "";
    String on = esc(words.optString("anyway", "Continue anyway"));
    if (code.equals("cert"))
      more = "<button class=q onclick='document.addCertException(true).then(()=>{" + esc(go) + "})'>" + on + "</button>";
    else if (code.equals("https"))
      more = "<button class=q onclick='document.reloadWithHttpsOnlyException()'>" + on + "</button>";
    String html = "<!doctype html><html dir=" + words.optString("dir", "ltr") + "><meta charset=utf-8>" +
        "<meta name=viewport content='width=device-width,initial-scale=1'><title>" + esc(title) + "</title><style>" +
        ":root{color-scheme:light dark}body{font:17px/1.5 system-ui,sans-serif;margin:0;min-height:100vh;display:grid;" +
        "place-items:center;background:Canvas;color:CanvasText}main{max-width:460px;padding:32px}h1{font-size:26px;" +
        "line-height:1.25;margin:0 0 10px}p{margin:0 0 8px;opacity:.75}small{opacity:.5;word-break:break-all}" +
        "div{margin-top:26px;display:flex;gap:10px;flex-wrap:wrap}button{font:600 16px system-ui,sans-serif;border:0;" +
        "border-radius:99px;padding:12px 22px;background:" + words.optString("accent", "#0a59f7") + ";color:" +
        words.optString("ink", "#fff") + "}.q{background:#8883;color:inherit}</style>" +
        "<main><h1>" + esc(title) + "</h1><p>" + esc(text) + "</p><small>" + esc(url) + "</small><div>" +
        "<button onclick='" + esc(go) + "'>" + esc(words.optString("again", "Try again")) + "</button>" + more + "</div></main></html>";
    try {
      return "data:text/html;charset=utf-8;base64," + Base64.encodeToString(html.getBytes("UTF-8"), Base64.NO_WRAP);
    } catch (Throwable x) { return "about:blank"; }
  }

  static void delegates(final Tab t, final GeckoSession s) {
    s.setNavigationDelegate(new GeckoSession.NavigationDelegate() {
      @Override public void onLocationChange(GeckoSession g, String url,
          List<GeckoSession.PermissionDelegate.ContentPermission> perms, Boolean gesture) {
        t.url = url == null ? "" : url;
        wake();                                  // (0.99.33: the app told at each change, not asking)
      }
      @Override public void onCanGoBack(GeckoSession g, boolean can) { t.canBack = can; wake(); }
      @Override public void onCanGoForward(GeckoSession g, boolean can) { t.canForward = can; wake(); }
      @Override public GeckoResult<AllowOrDeny> onLoadRequest(GeckoSession g, LoadRequest r) {
        String url = r.uri, l = url.toLowerCase();
        String[] rule = ruleFor(url);
        if (rule != null && rule[1].equals("block")) {
          t.kept++;
          wake();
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
            l.startsWith("blob:") || l.startsWith("moz-extension:") || l.startsWith("content:") || l.startsWith("view-source:"))
          return GeckoResult.fromValue(AllowOrDeny.ALLOW);
        if (r.hasUserGesture || r.isDirectNavigation) openApp(url);   // (mail, phone, maps, stores: their apps)
        return GeckoResult.fromValue(AllowOrDeny.DENY);
      }
      @Override public GeckoResult<GeckoSession> onNewSession(GeckoSession g, String url) {
        // (0.99.52: made here, so its `opener` is this page -- a sign-in's window tells it --; the app shows it)
        Tab n = window(t, url, "window");
        note(t, "N" + (url == null ? "" : url) + "\u0003" + n.key);
        return GeckoResult.fromValue(n.session);
      }
      @Override public GeckoResult<String> onLoadError(GeckoSession g, String url, WebRequestError e) {
        t.error = why(e.code);
        post("error", j("k", t.key, "url", url == null ? "" : url, "why", t.error));
        return GeckoResult.fromValue(errorPage(url == null ? "" : url, t.error));
      }
    });
    s.setProgressDelegate(new GeckoSession.ProgressDelegate() {
      @Override public void onPageStart(GeckoSession g, String url) {
        if (t.page != null) t.page.top();
        t.url = url == null ? "" : url;
        t.progress = 0;
        t.port = null;                           // (the page before's)
        if (t.error.length() > 0 && !t.url.startsWith("data:")) {
          t.error = "";
          post("error", j("k", t.key, "url", t.url, "why", ""));
        }
        String l = t.url.toLowerCase();
        t.security = l.startsWith("https:") ? 1 : l.startsWith("http:") ? 2 : 0;
        wake();
      }
      @Override public void onPageStop(GeckoSession g, boolean ok) {
        t.progress = 100;
        if (t.page != null) readers(t.page.getContext());
        wake();
      }
      @Override public void onProgressChange(GeckoSession g, int p) { t.progress = p; wake(); }
      @Override public void onSecurityChange(GeckoSession g, SecurityInformation si) {
        if (si.isException) t.security = 3;
        else if (si.isSecure) t.security = 1;
        else if (t.url.toLowerCase().startsWith("https:")) t.security = 3;
        wake();
      }
      @Override public void onSessionStateChange(GeckoSession g, GeckoSession.SessionState st) { t.state = st; }
    });
    s.setScrollDelegate(new GeckoSession.ScrollDelegate() {
      @Override public void onScrollChanged(GeckoSession g, int x, int y) { if (t.page != null) t.page.scrolled(y); }
    });
    s.setContentDelegate(new GeckoSession.ContentDelegate() {
      @Override public void onTitleChange(GeckoSession g, String title) { t.title = title == null ? "" : title; wake(); }
      @Override public void onFullScreen(GeckoSession g, boolean full) { t.full = full; wake(); }
      @Override public void onCloseRequest(GeckoSession g) { post("close", j("k", t.key)); }
      @Override public void onPointerIconChange(GeckoSession g, android.view.PointerIcon i) { if (t.page != null) t.page.icon(i); }
      @Override public void onContextMenu(GeckoSession g, int x, int y, ContextElement e) {
        // (Gecko says where in the page's own points: the press itself is known in the screen's)
        if (t.page != null && SystemClock.uptimeMillis() - t.page.atTime < 5000) { x = (int) t.page.atX; y = (int) t.page.atY; }
        String image = e.type == ContextElement.TYPE_IMAGE && e.srcUri != null ? e.srcUri : "";
        String text = e.linkText != null ? e.linkText : e.altText != null ? e.altText : "";
        note(t, "C" + x + "\u0003" + y + "\u0003" + (e.linkUri == null ? "" : e.linkUri) + "\u0003" + image + "\u0003" + text);
      }
      @Override public void onExternalResponse(GeckoSession g, WebResponse r) { GeckoMore.download(act, t, r); }
      @Override public void onCrash(GeckoSession g) { gone(t); }
      @Override public void onKill(GeckoSession g) { gone(t); }
    });
    // (Android's own bar over what is selected -- Cut, Copy, Paste, what other apps offer --, in its language)
    s.setSelectionActionDelegate(new BasicSelectionActionDelegate(act, true));
    s.setPromptDelegate(GeckoAsks.of(t));
    s.setPermissionDelegate(GeckoAsks.permissions(t));
    s.setMediaSessionDelegate(GeckoMore.media(t));
    s.setTranslationsSessionDelegate(new TranslationsController.SessionTranslation.Delegate() {
      @Override public void onOfferTranslate(GeckoSession g) { post("offer", j("k", t.key)); }
      @Override public void onTranslationStateChange(GeckoSession g, TranslationsController.SessionTranslation.TranslationState st) {
        String from = "", want = "", now = "";
        if (st != null && st.detectedLanguages != null) {
          from = GeckoAsks.s(st.detectedLanguages.docLangTag);
          want = GeckoAsks.s(st.detectedLanguages.userLangTag);
        }
        if (st != null && st.requestedTranslationPair != null) now = GeckoAsks.s(st.requestedTranslationPair.toLanguage);
        post("lang", j("k", t.key, "from", from, "to", want, "now", now, "error", st == null || st.error == null ? "" : st.error));
      }
    });
  }

  /** A link that is another app's (mail:, tel:, market:, intent:): that app, or the page the link names
   *  for when it is not here. Never one that names a part of an app by itself. */
  static void openApp(String url) {
    try {
      Intent i = url.startsWith("intent:") ? Intent.parseUri(url, Intent.URI_INTENT_SCHEME) : new Intent(Intent.ACTION_VIEW, Uri.parse(url));
      i.addCategory(Intent.CATEGORY_BROWSABLE);
      i.setComponent(null);
      i.setSelector(null);
      i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
      try { act.startActivity(i); }
      catch (Throwable x) {
        String other = i.getStringExtra("browser_fallback_url");
        if (other != null && (other.startsWith("https:") || other.startsWith("http:"))) noteFront("N" + other);
      }
    } catch (Throwable x) { }
  }

  static Tab tab(String key) {
    synchronized (tabs) {
      Tab t = tabs.get(key);
      if (t == null) {
        t = new Tab();
        t.key = key;
        tabs.put(key, t);
      }
      return t;
    }
  }

  static String arg(String[] a, int i) { return a.length > i ? a[i] : ""; }

  // ---- the kit's commands -----------------------------------------------------------------------------------

  /** What the kit asks: an answer at once is what is already known, the rest is done on the main
   *  thread. "info" (key) and the first commands answer as Android's WebView glue does. */
  public static String call(final Activity a, final String what, final String[] args) {
    final String key = arg(args, 0), arg = arg(args, 1), arg2 = arg(args, 2);
    switch (what) {
      case "available": return "1";
      case "caps":
        return "sessions,suspend,snapshot,find,contextmenu,newwindow,intercept,redirect,inject,useragent," +
               "desktopmode,forcedark,profiles,private,extensions,trackingprotection,zoom,filechooser";
      case "keys": {
        // (0.99.33: the app's shortcuts)
        ArrayList<int[]> l = new ArrayList<int[]>();
        for (String s : args) {
          String[] p = s.split(",");
          if (p.length == 2) try { l.add(new int[] { Integer.parseInt(p[0]), Integer.parseInt(p[1]) }); } catch (Throwable x) { }
        }
        appKeys = l.toArray(new int[0][]);
        return "1";
      }
      case "ext":
        if (runtime == null) ui.post(new Runnable() { public void run() { runtime(a); } });
        return GeckoAddons.list;
      case "rules": rulesJson = key; break;
      case "inject": injectJson = key; break;
      case "block": blockJson = key; break;
      case "config": try { config = new JSONObject(key); } catch (Throwable x) { trouble("settings", x); } break;
      case "set":
        synchronized (settings) {
          HashMap<String, String> m = settings.get(key);
          if (m == null) settings.put(key, m = new HashMap<String, String>());
          m.put(arg, arg2);
        }
        break;
      case "logins": GeckoLogins.on = key.equals("1"); return "1";
      case "logins.list": return GeckoLogins.list(a.getApplicationContext());
      case "state": {
        Tab t;
        synchronized (tabs) { t = tabs.get(key); }
        GeckoSession.SessionState st = t == null ? null : t.state;
        return st == null ? "" : st.toString();
      }
      case "info": {
        Tab t;
        synchronized (tabs) { t = tabs.get(key); }
        return t == null ? "" : info(t);
      }
      case "permit": tab(key).permit = arg; return "1";
      case "allow": {
        String[] hs = new String[Math.max(0, args.length - 1)];
        for (int i = 1; i < args.length; i++) hs[i - 1] = args[i];
        tab(key).hosts = hs;
        return "1";
      }
      default: break;
    }
    ui.post(new Runnable() { public void run() {
      act = a;
      try { command(a, what, key, arg, arg2); } catch (Throwable x) { trouble(what, x); }
    }});
    return "1";
  }

  static String info(Tab t) {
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

  private static org.mozilla.geckoview.GeckoWebExecutor warmer;

  static void command(final Activity a, String what, final String key, final String arg, final String arg2) throws Exception {
    switch (what) {
      case "rules": case "inject": case "block": sendRules(); return;
      case "config":
        if (met) {
          apply(a.getApplicationContext());
          kept(a.getApplicationContext()).edit().putString("config", config.toString()).apply();
        }
        return;
      case "answer": GeckoAsks.answer(Integer.parseInt(key), new JSONObject(arg.length() == 0 ? "{}" : arg)); return;
      case "logins.remove": GeckoLogins.remove(a.getApplicationContext(), key); return;
      case "warm":
        // (the way to a site opened -- its name looked up, its handshake done -- before it is gone to)
        if (warmer == null) warmer = new org.mozilla.geckoview.GeckoWebExecutor(runtime(a));
        warmer.speculativeConnect(key);
        return;
      case "clear": runtime(a).getStorageController().clearData(StorageController.ClearFlags.ALL); return;
      case "clear.site": runtime(a).getStorageController().clearDataFromBaseDomain(key, StorageController.ClearFlags.ALL); return;
      case "clear.profile": runtime(a).getStorageController().clearDataForSessionContext(key); return;
      case "langs":
        runtime(a);
        TranslationsController.RuntimeTranslation.listSupportedLanguages().accept(l -> {
          JSONArray to = new JSONArray();
          if (l != null && l.toLanguages != null)
            for (TranslationsController.Language x : l.toLanguages) to.put(j("code", x.code, "name", x.localizedDisplayName));
          post("langs", j("to", to));
        }, x -> trouble("languages", x));
        return;
      case "state.set": {
        Tab t = tab(key);
        if (t.session == null && arg.length() > 2) {
          t.state = GeckoSession.SessionState.fromString(arg);
          t.asleep = t.state != null && t.state.size() > 0;
        }
        return;
      }
      case "show": show(a, tab(key), arg, arg2.length() > 0 ? Float.parseFloat(arg2) : 1f); return;
      default: break;
    }
    if (what.startsWith("ext.")) { runtime(a); GeckoAddons.command(what, key, arg); return; }
    final Tab t;
    synchronized (tabs) { t = tabs.get(key); }
    if (what.equals("set") && arg.equals("dark") && runtime != null) {
      // (dark: the pages' preferred scheme, every page's -- GeckoView has no page made dark alone)
      config.put("scheme", arg2.equals("1") ? 2 : 0);
      runtime.getSettings().setPreferredColorScheme(scheme());
    }
    if (t == null) return;
    if (what.equals("close")) { close(t); return; }
    final GeckoSession s = t.session;
    if (s == null) return;
    switch (what) {
      case "set": {
        GeckoSessionSettings g = s.getSettings();
        if (arg.equals("desktop")) {
          boolean on = arg2.equals("1");
          g.setUserAgentMode(on ? GeckoSessionSettings.USER_AGENT_MODE_DESKTOP : GeckoSessionSettings.USER_AGENT_MODE_MOBILE);
          g.setViewportMode(on ? GeckoSessionSettings.VIEWPORT_MODE_DESKTOP : GeckoSessionSettings.VIEWPORT_MODE_MOBILE);
          s.reload();
        } else if (arg.equals("ua")) {
          g.setUserAgentOverride(arg2.length() > 0 ? arg2 : null);
          s.reload();
        } else if (arg.equals("sleep")) sleep(t);
        return;
      }
      case "hide":                               // (out of sight: it uses less; what it plays goes on)
        s.setActive(false);
        s.setPriorityHint(GeckoSession.PRIORITY_DEFAULT);
        return;
      case "back": s.goBack(); return;
      case "forward": s.goForward(); return;
      case "reload": s.reload(); return;
      case "stop": s.stop(); return;
      case "sleep": sleep(t); return;
      case "run": tell(t, j("t", "run", "js", arg)); return;
      case "alone": tell(t, j("t", "alone", "on", arg.equals("1"))); return;
      case "foot": if (t.page != null) t.page.foot(Integer.parseInt(arg), Integer.parseInt(arg2)); return;
      case "exitfull": s.exitFullScreen(); return;
      case "media": GeckoMore.play(t, arg, arg2); return;
      case "translate":
        s.getSessionTranslation().translate(arg, arg2,
            new TranslationsController.SessionTranslation.TranslationOptions.Builder().downloadModel(true).build())
          .accept(v -> { }, x -> trouble("translate", x));
        return;
      case "untranslate": s.getSessionTranslation().restoreOriginalPage().accept(v -> { }, x -> trouble("translate", x)); return;
      case "print": s.saveAsPdf().accept(in -> GeckoMore.print(a, in, t.title.length() > 0 ? t.title : "Page"), x -> trouble("print", x)); return;
      case "pdf": s.saveAsPdf().accept(in -> GeckoMore.pdf(t, in, arg), x -> trouble("pdf", x)); return;
      case "find": {
        if (arg2.length() == 0) {
          s.getFinder().clear();
          t.findText = "";
          return;
        }
        s.getFinder().setDisplayFlags(GeckoSession.FINDER_DISPLAY_HIGHLIGHT_ALL);
        int flags = arg.equals("1") ? GeckoSession.FINDER_FIND_FORWARD : GeckoSession.FINDER_FIND_BACKWARDS;
        s.getFinder().find(arg2.equals(t.findText) ? null : arg2, flags).accept(r -> {
          if (r != null) note(t, "F" + (r.found ? r.current : 0) + "\u0003" + r.total);
        }, err -> { });
        t.findText = arg2;
        return;
      }
      case "snap": {
        if (t.page == null || t.page.display == null || !t.page.drawn) return;
        t.page.display.capturePixels().accept(b -> { if (GeckoMore.png(b, arg)) note(t, "P" + arg); }, err -> { });
        return;
      }
      default: trouble("command", new Exception("unknown: " + what));
    }
  }

  static void show(Activity a, Tab t, String url, float zoom) {
    t.shown = true;
    front = t;
    if (zoom > 0 && zoom != t.zoom) {              // (0.99.33: the tab's zoom, its page told)
      t.zoom = zoom;
      tell(t, j("t", "zoom", "z", (double) zoom));
    }
    if (t.session == null) {
      GeckoRuntime r = runtime(a);
      build(t);
      t.session.open(r);
      lay(a, t);
      attach(t);
      for (WebExtension e : GeckoAddons.all) GeckoAddons.attach(t, e);
      if (t.asleep && t.state != null) {
        t.session.restoreState(t.state);           // (asleep: back with its history and its place)
        t.loaded = url;
      } else t.loaded = null;
      t.asleep = false;
    } else if (t.page == null) {                   // (a window the engine made: its first time on the screen)
      lay(a, t);
      attach(t);
      for (WebExtension e : GeckoAddons.all) GeckoAddons.attach(t, e);
    }
    t.session.setActive(true);
    t.session.setPriorityHint(GeckoSession.PRIORITY_HIGH);
    if (runtime != null) runtime.getWebExtensionController().setTabActive(t.session, true);
    if (!url.equals(t.loaded)) load(t, url);
  }
}
