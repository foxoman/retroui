package org.retro.gecko;

import java.io.File;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import org.json.JSONArray;
import org.mozilla.geckoview.AllowOrDeny;
import org.mozilla.geckoview.GeckoResult;
import org.mozilla.geckoview.GeckoRuntime;
import org.mozilla.geckoview.GeckoSession;
import org.mozilla.geckoview.Image;
import org.mozilla.geckoview.WebExtension;
import org.mozilla.geckoview.WebExtensionController;

/** The web extensions put in: listed, turned on and off, taken out; (0.99.52) what they ask for asked
 *  of the person first, their buttons with their pictures and counts, their popups, the tabs they open
 *  and close.
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net */
final class GeckoAddons {
  private GeckoAddons() { }

  static volatile List<WebExtension> all = new ArrayList<WebExtension>();
  static final HashMap<String, WebExtension.Action> buttons = new HashMap<String, WebExtension.Action>();
  static final HashMap<String, WebExtension.Action> here = new HashMap<String, WebExtension.Action>();   // (id + tab)
  static volatile String list = "";            // (as the kit reads it: id, name, version, on -- \u0003 --, \u0002 after each)
  static boolean trust;                        // (the next one put in by the app itself: asked of the person already)

  static WebExtensionController ctl() { return RetroGecko.runtime.getWebExtensionController(); }
  static String s(String x) { return x == null ? "" : x; }
  static String name(WebExtension e) { return e.metaData == null || e.metaData.name == null ? e.id : e.metaData.name; }
  static JSONArray arr(String[] l) {
    JSONArray a = new JSONArray();
    if (l != null) for (String x : l) a.put(x);
    return a;
  }

  static void start(GeckoRuntime r) {
    final WebExtensionController c = r.getWebExtensionController();
    c.setPromptDelegate(new WebExtensionController.PromptDelegate() {
      @Override public GeckoResult<WebExtension.PermissionPromptResponse> onInstallPromptRequest(WebExtension e, String[] perms, String[] origins, String[] data) {
        if (trust) {
          trust = false;
          return GeckoResult.fromValue(new WebExtension.PermissionPromptResponse(true, false, false));
        }
        final GeckoResult<WebExtension.PermissionPromptResponse> g = new GeckoResult<WebExtension.PermissionPromptResponse>();
        int id = GeckoAsks.wait(a -> g.complete(new WebExtension.PermissionPromptResponse(a.optBoolean("ok"), a.optBoolean("private"), false)));
        RetroGecko.post("ask", RetroGecko.j("id", id, "k", "", "kind", "addon", "title", name(e), "perms", arr(perms), "sites", arr(origins)));
        return g;
      }
      @Override public GeckoResult<AllowOrDeny> onUpdatePrompt(WebExtension e, String[] perms, String[] origins, String[] data) {
        return more(e, "addonupdate", perms, origins);
      }
      @Override public GeckoResult<AllowOrDeny> onOptionalPrompt(WebExtension e, String[] perms, String[] origins, String[] data) {
        return more(e, "addonmore", perms, origins);
      }
    });
    c.setAddonManagerDelegate(new WebExtensionController.AddonManagerDelegate() {
      @Override public void onReady(WebExtension e) { look(); }
      @Override public void onEnabled(WebExtension e) { look(); }
      @Override public void onDisabled(WebExtension e) { look(); }
      @Override public void onInstalled(WebExtension e) { look(); }
      @Override public void onUninstalled(WebExtension e) {
        buttons.remove(e.id);
        RetroGecko.post("unbutton", RetroGecko.j("id", e.id));
        look();
      }
      @Override public void onInstallationFailed(WebExtension e, WebExtension.InstallException x) { trust = false; }
    });
    look();
  }

  static GeckoResult<AllowOrDeny> more(WebExtension e, String kind, String[] perms, String[] origins) {
    final GeckoResult<AllowOrDeny> g = new GeckoResult<AllowOrDeny>();
    int id = GeckoAsks.wait(a -> g.complete(a.optBoolean("ok") ? AllowOrDeny.ALLOW : AllowOrDeny.DENY));
    RetroGecko.post("ask", RetroGecko.j("id", id, "k", "", "kind", kind, "title", name(e), "perms", arr(perms), "sites", arr(origins)));
    return g;
  }

  /** The list made again, each one's calls taken. */
  static void look() {
    ctl().list().accept(l -> {
      ArrayList<WebExtension> out = new ArrayList<WebExtension>();
      StringBuilder b = new StringBuilder();
      if (l != null) for (WebExtension e : l) {
        if (RetroGecko.EXT_ID.equals(e.id) || e.isBuiltIn) continue;
        out.add(e);
        b.append(e.id).append('\u0003').append(name(e)).append('\u0003').append(s(e.metaData.version)).append('\u0003')
         .append(e.metaData.enabled ? "1" : "0").append('\u0003').append(s(e.metaData.description)).append('\u0003')
         .append(s(e.metaData.optionsPageUrl)).append('\u0002');
        attach(e);
      }
      all = out;
      list = b.toString();
      // (an add-on, or none any more: a process of theirs at the next start, or none)
      if (RetroGecko.addonsIn != !out.isEmpty()) {
        RetroGecko.addonsIn = !out.isEmpty();
        RetroGecko.kept(RetroGecko.app).edit().putBoolean("addons", RetroGecko.addonsIn).apply();
      }
      synchronized (RetroGecko.tabs) { for (RetroGecko.Tab t : RetroGecko.tabs.values()) for (WebExtension e : out) attach(t, e); }
      RetroGecko.wake();
    }, x -> RetroGecko.trouble("add-ons", x));
  }

  static WebExtension find(String id) {
    for (WebExtension e : all) if (e.id.equals(id)) return e;
    return null;
  }

  static final WebExtension.ActionDelegate actions = new WebExtension.ActionDelegate() {
    @Override public void onBrowserAction(WebExtension e, GeckoSession g, WebExtension.Action a) { button(e, g, a); }
    @Override public void onPageAction(WebExtension e, GeckoSession g, WebExtension.Action a) { }
    @Override public GeckoResult<GeckoSession> onTogglePopup(WebExtension e, WebExtension.Action a) { return popup(e); }
    @Override public GeckoResult<GeckoSession> onOpenPopup(WebExtension e, WebExtension.Action a) { return popup(e); }
  };

  static GeckoResult<GeckoSession> popup(WebExtension e) {
    RetroGecko.Tab t = RetroGecko.window(null, "", "popup");
    RetroGecko.post("popup", RetroGecko.j("k", t.key, "id", e.id, "title", name(e)));
    return GeckoResult.fromValue(t.session);
  }

  static String tabOf(GeckoSession g) {
    if (g == null) return "";
    synchronized (RetroGecko.tabs) { for (RetroGecko.Tab t : RetroGecko.tabs.values()) if (t.session == g) return t.key; }
    return "";
  }

  static void button(WebExtension e, GeckoSession g, WebExtension.Action a) {
    String tab = tabOf(g);
    if (g == null) buttons.put(e.id, a); else here.put(e.id + "\n" + tab, a);
    WebExtension.Action d = buttons.get(e.id);
    WebExtension.Action x = g == null || d == null ? a : a.withDefault(d);
    RetroGecko.post("button", RetroGecko.j("id", e.id, "k", tab, "title", s(x.title), "badge", s(x.badgeText),
        "back", x.badgeBackgroundColor == null ? 0 : x.badgeBackgroundColor, "on", x.enabled == null || x.enabled));
    if (x.icon != null) {
      final String path = new File(RetroGecko.app.getCacheDir(), "gecko-button-" + Integer.toHexString(e.id.hashCode()) + ".png").getAbsolutePath();
      final String id = e.id;
      x.icon.getBitmap(96).accept(b -> {
        if (GeckoMore.png(b, path)) RetroGecko.post("buttonicon", RetroGecko.j("id", id, "path", path));
      }, z -> { });
    }
  }

  static void attach(final WebExtension e) {
    e.setActionDelegate(actions);
    e.setTabDelegate(new WebExtension.TabDelegate() {
      @Override public GeckoResult<GeckoSession> onNewTab(WebExtension x, WebExtension.CreateTabDetails d) {
        RetroGecko.Tab t = RetroGecko.window(null, s(d.url), "window");
        RetroGecko.noteFront("N" + s(d.url) + "\u0003" + t.key);
        return GeckoResult.fromValue(t.session);
      }
      @Override public void onOpenOptionsPage(WebExtension x) {
        if (x.metaData.optionsPageUrl != null) RetroGecko.noteFront("N" + x.metaData.optionsPageUrl);
      }
    });
  }

  static void attach(final RetroGecko.Tab t, WebExtension e) {
    if (t.session == null) return;
    WebExtension.SessionController c = t.session.getWebExtensionController();
    c.setActionDelegate(e, actions);
    c.setTabDelegate(e, new WebExtension.SessionTabDelegate() {
      @Override public GeckoResult<AllowOrDeny> onCloseTab(WebExtension x, GeckoSession g) {
        RetroGecko.post("close", RetroGecko.j("k", t.key));
        return GeckoResult.fromValue(AllowOrDeny.ALLOW);
      }
      @Override public GeckoResult<AllowOrDeny> onUpdateTab(WebExtension x, GeckoSession g, WebExtension.UpdateTabDetails d) {
        return GeckoResult.fromValue(AllowOrDeny.ALLOW);
      }
    });
  }

  static void command(String what, final String id, String arg) {
    if (what.equals("ext.install")) {
      trust = arg.equals("1");                 // (the app asked the person itself)
      ctl().install(id, WebExtensionController.INSTALLATION_METHOD_MANAGER).accept(e -> look(), x -> {
        trust = false;
        list = list + "!" + id + "\u0002";     // (told: it could not be put in)
        RetroGecko.wake();
      });
      return;
    }
    final WebExtension e = find(id);
    if (e == null) return;
    int by = WebExtensionController.EnableSource.USER;
    if (what.equals("ext.click")) {
      WebExtension.Action a = here.get(id + "\n" + arg);
      if (a == null) a = buttons.get(id);
      if (a != null) a.click();
    } else if (what.equals("ext.enable"))
      (arg.equals("1") ? ctl().enable(e, by) : ctl().disable(e, by)).accept(x -> look(), x -> RetroGecko.trouble("add-on", x));
    else if (what.equals("ext.private")) ctl().setAllowedInPrivateBrowsing(e, arg.equals("1")).accept(x -> look(), x -> RetroGecko.trouble("add-on", x));
    else if (what.equals("ext.remove")) ctl().uninstall(e).accept(x -> look(), x -> RetroGecko.trouble("add-on", x));
    else if (what.equals("ext.update")) ctl().update(e).accept(x -> look(), x -> RetroGecko.trouble("add-on", x));
  }
}
