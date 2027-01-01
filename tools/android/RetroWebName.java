package org.retro;

import android.content.Context;
import android.os.Build;
import android.webkit.WebSettings;
import android.webkit.WebView;
import java.lang.reflect.InvocationHandler;
import java.lang.reflect.Method;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** (0.99.61, from Rate Monitor) What a page's requests say of who asks: a browser's "Desktop site" (`webDesktopMode`)
 *  and a name of the app's (`webUserAgent`), whole -- the name; no name of the app's package beside it
 *  (X-Requested-With); what Chromium says of itself (Sec-CH-UA) as the name has it, its engine told as what it is,
 *  Chromium. The last two are the web view's own calls for AndroidX's library, asked here without that library: by
 *  their names, where the web view on the phone lists them (Android 9 on).
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net */
final class RetroWebName {
  static final String AT = "org.chromium.support_lib_boundary.";

  /** The version in a name: "143.0.7499.12" ("" none). */
  static String version(String agent) {
    Matcher m = Pattern.compile("Chrome/([0-9][0-9.]*)").matcher(agent);
    return m.find() ? m.group(1) : "";
  }

  static String major(String version) {
    int dot = version.indexOf('.');
    return dot < 0 ? version : version.substring(0, dot);
  }

  /** The name a Chromium browser on Linux has, of the engine that is here: `own` is the web view's. */
  static String desktop(String own) {
    String v = major(version(own));
    if (v.length() == 0)
      return own.replace("; wv", "").replace(" Mobile", "").replaceAll("\\(Linux; Android [^)]*\\)", "(X11; Linux x86_64)");
    return "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/" + v + ".0.0.0 Safari/537.36";
  }

  static String platform(String agent) {
    return agent.contains("Android") ? "Android" : agent.contains("Windows") ? "Windows"
        : agent.contains("Macintosh") ? "macOS" : "Linux";
  }

  /** What Chromium says beside the name, made of it: put over what the web view had (`was`). */
  static Map<String, Object> hints(String agent, String own, Map<String, Object> was) {
    Map<String, Object> m = new HashMap<String, Object>();
    if (was != null) m.putAll(was);
    String full = version(own), v = major(version(agent));
    if (!major(full).equals(v)) full = version(agent);
    m.put("BRAND_VERSION_LIST", new String[][] { { "Chromium", v, full } });
    m.put("FULL_VERSION", full);
    m.put("PLATFORM", platform(agent));
    m.put("PLATFORM_VERSION", "");
    m.put("MODEL", "");
    m.put("MOBILE", agent.contains("Mobile"));
    return m;
  }

  /** (0.99.62) A page asked for. Under a name that is not the web view's, its request has an X-Requested-With of its own, an
   *  empty one: the web view puts the app's package there only where there is none. (The call above says it for every
   *  request; most web views have it and, for now, do nothing for it -- Google keeps it switched off --: a link in
   *  the page then tells the package again.) */
  static void load(WebView v, String url) {
    String name = v.getSettings().getUserAgentString();
    if (url.startsWith("http") && name != null && !name.equals(WebSettings.getDefaultUserAgent(v.getContext()))) {
      Map<String, String> more = new HashMap<String, String>();
      more.put("X-Requested-With", "");
      v.loadUrl(url, more);
    } else v.loadUrl(url);
  }

  private static Object ask(Object of, String face, String name, Object... args) throws Throwable {
    for (Method m : Class.forName(AT + face, false, WebView.getWebViewClassLoader()).getDeclaredMethods())
      if (m.getName().equals(name)) return ((InvocationHandler) of).invoke(null, m, args);
    throw new NoSuchMethodException(name);
  }

  /** `agent` null: the web view's own name again. `kept`: what it had, for then (two places, the view's own). */
  @SuppressWarnings("unchecked")
  static void put(Context c, WebSettings s, String agent, Object[] kept) {
    s.setUserAgentString(agent);
    if (Build.VERSION.SDK_INT < 28) return;
    if (agent == null && kept[0] == null && kept[1] == null) return;         // (never another)
    try {
      Object there = Class.forName("org.chromium.support_lib_glue.SupportLibReflectionUtil", false,
          WebView.getWebViewClassLoader()).getDeclaredMethod("createWebViewProviderFactory").invoke(null);
      String factory = "WebViewProviderFactoryBoundaryInterface", settings = "WebSettingsBoundaryInterface";
      Set<String> can = new HashSet<String>();
      for (String f : (String[]) ask(there, factory, "getSupportedFeatures")) can.add(f);
      Object to = ask(ask(there, factory, "getWebkitToCompatConverter"),
          "WebkitToCompatConverterBoundaryInterface", "convertSettings", s);
      if (can.contains("REQUESTED_WITH_HEADER_ALLOW_LIST")) {
        if (kept[0] == null) kept[0] = ask(to, settings, "getRequestedWithHeaderOriginAllowList");
        ask(to, settings, "setRequestedWithHeaderOriginAllowList", agent == null ? kept[0] : new HashSet<String>());
      }
      if (can.contains("USER_AGENT_METADATA")) {
        if (kept[1] == null) kept[1] = ask(to, settings, "getUserAgentMetadataMap");
        if (agent == null) ask(to, settings, "setUserAgentMetadataFromMap", kept[1]);
        else if (version(agent).length() > 0)
          ask(to, settings, "setUserAgentMetadataFromMap",
              hints(agent, WebSettings.getDefaultUserAgent(c), (Map<String, Object>) kept[1]));
      }
    } catch (Throwable t) { }                        // (an older web view: its name alone)
  }
}
