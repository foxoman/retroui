package org.retro.gecko;

import android.app.Activity;
import android.content.Context;
import android.net.Uri;
import java.util.ArrayList;
import java.util.HashMap;
import org.json.JSONArray;
import org.json.JSONObject;
import org.mozilla.geckoview.AllowOrDeny;
import org.mozilla.geckoview.Autocomplete;
import org.mozilla.geckoview.GeckoResult;
import org.mozilla.geckoview.GeckoSession;
import org.mozilla.geckoview.GeckoSession.PromptDelegate;
import org.mozilla.geckoview.GeckoSession.PromptDelegate.PromptResponse;

/** What a page asks the person (0.99.52) -- an alert, one of a list, a name and a password, a date, a
 *  color, a file --, told to the app as "ask" (its number, its kind, what it needs), which shows it
 *  with the kit's own dialogs and answers with that number.
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net */
final class GeckoAsks {
  private GeckoAsks() { }

  /** Something the engine waits for the app to answer. */
  interface Asked { void answer(JSONObject a) throws Exception; }
  interface Reply { PromptResponse to(JSONObject a) throws Exception; }

  static final HashMap<Integer, Asked> asked = new HashMap<Integer, Asked>();
  private static int next = 1;

  static String s(String x) { return x == null ? "" : x; }

  static int wait(Asked a) {
    synchronized (asked) {
      int id = next++;
      asked.put(id, a);
      return id;
    }
  }

  static void answer(int id, JSONObject a) throws Exception {
    Asked q;
    synchronized (asked) { q = asked.remove(id); }
    if (q != null) q.answer(a);
  }

  /** `p` asked of the app; what it answers, through `r` ("ok" false, or anything wrong: dismissed). */
  static GeckoResult<PromptResponse> ask(final RetroGecko.Tab t, final PromptDelegate.BasePrompt p, String kind,
                                         JSONObject o, final Reply r) {
    // (a list, a date, a color, a file: the engine takes these away when the page loses the keys)
    final boolean holds = "choice date month week time datetime color file".contains(kind);
    final GeckoResult<PromptResponse> res = new GeckoResult<PromptResponse>();
    if (holds) t.holds++;
    final int id = wait(a -> {
      if (holds) t.holds--;
      if (!p.isComplete()) {
        PromptResponse x = null;
        try { if (a.optBoolean("ok")) x = r.to(a); } catch (Throwable e) { RetroGecko.trouble("answer", e); }
        res.complete(x == null ? p.dismiss() : x);
      }
      if (holds && t.holds == 0 && t.page != null) t.page.focus(t.page.isFocused());
    });
    p.setDelegate(new PromptDelegate.PromptInstanceDelegate() {
      @Override public void onPromptDismiss(PromptDelegate.BasePrompt q) {
        Asked was;
        synchronized (asked) { was = asked.remove(id); }
        if (was != null && holds) t.holds--;
        RetroGecko.post("unask", RetroGecko.j("id", id));
      }
    });
    try {
      o.put("id", id);
      o.put("k", t.key);
      o.put("kind", kind);
      o.put("title", s(p.title));
    } catch (Throwable e) { }
    RetroGecko.post("ask", o);
    return res;
  }

  static JSONArray choices(PromptDelegate.ChoicePrompt.Choice[] cs) {
    JSONArray l = new JSONArray();
    if (cs == null) return l;
    for (PromptDelegate.ChoicePrompt.Choice c : cs) {
      JSONObject o = RetroGecko.j("id", c.id, "label", s(c.label), "on", c.selected, "off", c.disabled, "line", c.separator);
      if (c.items != null) try { o.put("items", choices(c.items)); } catch (Throwable x) { }
      l.put(o);
    }
    return l;
  }

  static AllowOrDeny may(JSONObject a) { return a.optBoolean("yes") ? AllowOrDeny.ALLOW : AllowOrDeny.DENY; }

  static PromptDelegate of(final RetroGecko.Tab t) {
    return new PromptDelegate() {
      @Override public GeckoResult<PromptResponse> onAlertPrompt(GeckoSession g, AlertPrompt p) {
        return ask(t, p, "alert", RetroGecko.j("text", s(p.message)), a -> null);
      }
      @Override public GeckoResult<PromptResponse> onButtonPrompt(GeckoSession g, ButtonPrompt p) {
        return ask(t, p, "confirm", RetroGecko.j("text", s(p.message)),
                   a -> p.confirm(a.optBoolean("yes") ? ButtonPrompt.Type.POSITIVE : ButtonPrompt.Type.NEGATIVE));
      }
      @Override public GeckoResult<PromptResponse> onTextPrompt(GeckoSession g, TextPrompt p) {
        return ask(t, p, "text", RetroGecko.j("text", s(p.message), "value", s(p.defaultValue)),
                   a -> p.confirm(a.optString("value")));
      }
      @Override public GeckoResult<PromptResponse> onAuthPrompt(GeckoSession g, AuthPrompt p) {
        final boolean only = (p.authOptions.flags & AuthPrompt.AuthOptions.Flags.ONLY_PASSWORD) != 0;
        boolean wrong = (p.authOptions.flags & AuthPrompt.AuthOptions.Flags.PREVIOUS_FAILED) != 0;
        return ask(t, p, "signin", RetroGecko.j("text", s(p.message), "from", s(p.authOptions.uri),
                   "value", s(p.authOptions.username), "only", only, "wrong", wrong),
                   a -> only ? p.confirm(a.optString("pass")) : p.confirm(a.optString("value"), a.optString("pass")));
      }
      @Override public GeckoResult<PromptResponse> onChoicePrompt(GeckoSession g, ChoicePrompt p) {
        return ask(t, p, "choice", RetroGecko.j("text", s(p.message), "many", p.type == ChoicePrompt.Type.MULTIPLE,
                   "items", choices(p.choices)), a -> {
          JSONArray l = a.optJSONArray("ids");
          String[] ids = new String[l == null ? 0 : l.length()];
          for (int i = 0; i < ids.length; i++) ids[i] = l.optString(i);
          return p.type == ChoicePrompt.Type.MULTIPLE ? p.confirm(ids) : ids.length == 0 ? null : p.confirm(ids[0]);
        });
      }
      @Override public GeckoResult<PromptResponse> onColorPrompt(GeckoSession g, ColorPrompt p) {
        return ask(t, p, "color", RetroGecko.j("value", s(p.defaultValue)), a -> p.confirm(a.optString("value")));
      }
      @Override public GeckoResult<PromptResponse> onDateTimePrompt(GeckoSession g, DateTimePrompt p) {
        String kind = p.type == DateTimePrompt.Type.DATE ? "date" : p.type == DateTimePrompt.Type.MONTH ? "month"
                    : p.type == DateTimePrompt.Type.WEEK ? "week" : p.type == DateTimePrompt.Type.TIME ? "time" : "datetime";
        return ask(t, p, kind, RetroGecko.j("value", s(p.defaultValue), "min", s(p.minValue), "max", s(p.maxValue)),
                   a -> p.confirm(a.optString("value")));
      }
      @Override public GeckoResult<PromptResponse> onFilePrompt(GeckoSession g, FilePrompt p) {
        JSONArray kinds = new JSONArray();
        if (p.mimeTypes != null) for (String m : p.mimeTypes) kinds.put(m);
        return ask(t, p, "file", RetroGecko.j("many", p.type == FilePrompt.Type.MULTIPLE, "types", kinds), a -> {
          JSONArray l = a.optJSONArray("files");
          ArrayList<Uri> us = new ArrayList<Uri>();
          for (int i = 0; l != null && i < l.length(); i++) us.add(Uri.parse(l.optString(i)));
          Context c = RetroGecko.app;
          return us.isEmpty() ? null : us.size() == 1 ? p.confirm(c, us.get(0)) : p.confirm(c, us.toArray(new Uri[0]));
        });
      }
      @Override public GeckoResult<PromptResponse> onPopupPrompt(GeckoSession g, PopupPrompt p) {
        return ask(t, p, "popup", RetroGecko.j("from", s(p.targetUri)), a -> p.confirm(may(a)));
      }
      @Override public GeckoResult<PromptResponse> onRedirectPrompt(GeckoSession g, RedirectPrompt p) {
        return ask(t, p, "redirect", RetroGecko.j("from", s(p.targetUri)), a -> p.confirm(may(a)));
      }
      @Override public GeckoResult<PromptResponse> onBeforeUnloadPrompt(GeckoSession g, BeforeUnloadPrompt p) {
        return ask(t, p, "leave", RetroGecko.j(), a -> p.confirm(may(a)));
      }
      @Override public GeckoResult<PromptResponse> onRepostConfirmPrompt(GeckoSession g, RepostConfirmPrompt p) {
        return ask(t, p, "repost", RetroGecko.j(), a -> p.confirm(may(a)));
      }
      @Override public GeckoResult<PromptResponse> onSharePrompt(GeckoSession g, SharePrompt p) {
        return ask(t, p, "share", RetroGecko.j("text", s(p.text), "from", s(p.uri)),
                   a -> p.confirm(a.optBoolean("yes") ? SharePrompt.Result.SUCCESS : SharePrompt.Result.ABORT));
      }
      @Override public GeckoResult<PromptResponse> onLoginSave(GeckoSession g, AutocompleteRequest<Autocomplete.LoginSaveOption> p) {
        if (!GeckoLogins.on || t.priv || p.options.length == 0) return GeckoResult.fromValue(p.dismiss());
        Autocomplete.LoginEntry e = p.options[0].value;
        return ask(t, p, "savelogin", RetroGecko.j("from", s(e.origin), "value", s(e.username)), a -> p.confirm(p.options[0]));
      }
      @Override public GeckoResult<PromptResponse> onLoginSelect(GeckoSession g, AutocompleteRequest<Autocomplete.LoginSelectOption> p) {
        JSONArray l = new JSONArray();
        for (Autocomplete.LoginSelectOption o : p.options) l.put(s(o.value.username));
        return ask(t, p, "picklogin", RetroGecko.j("users", l), a -> p.confirm(p.options[a.optInt("at")]));
      }
      @Override public GeckoResult<PromptResponse> onSelectIdentityCredentialProvider(GeckoSession g, IdentityCredential.ProviderSelectorPrompt p) {
        JSONArray l = new JSONArray();
        for (IdentityCredential.ProviderSelectorPrompt.Provider x : p.providers) l.put(s(x.name));
        return ask(t, p, "account", RetroGecko.j("users", l), a -> p.confirm(p.providers[a.optInt("at")].id));
      }
      @Override public GeckoResult<PromptResponse> onSelectIdentityCredentialAccount(GeckoSession g, IdentityCredential.AccountSelectorPrompt p) {
        JSONArray l = new JSONArray();
        for (IdentityCredential.AccountSelectorPrompt.Account x : p.accounts) l.put(s(x.name) + " -- " + s(x.email));
        return ask(t, p, "account", RetroGecko.j("from", s(p.provider.name), "users", l), a -> p.confirm(p.accounts[a.optInt("at")].id));
      }
      @Override public GeckoResult<PromptResponse> onShowPrivacyPolicyIdentityCredential(GeckoSession g, IdentityCredential.PrivacyPolicyPrompt p) {
        return ask(t, p, "policy", RetroGecko.j("from", s(p.providerDomain), "text", s(p.host)), a -> p.confirm(a.optBoolean("yes")));
      }
    };
  }

  /** What a page may use: the app's word (`webPermit`), told when it asked and was not allowed. */
  static GeckoSession.PermissionDelegate permissions(final RetroGecko.Tab t) {
    return new GeckoSession.PermissionDelegate() {
      @Override public GeckoResult<Integer> onContentPermissionRequest(GeckoSession g, ContentPermission p) {
        String what = "";
        switch (p.permission) {
          case PERMISSION_GEOLOCATION: what = "location"; break;
          case PERMISSION_DESKTOP_NOTIFICATION: what = "notifications"; break;
          case PERMISSION_PERSISTENT_STORAGE: return GeckoResult.fromValue(ContentPermission.VALUE_ALLOW);
          case PERMISSION_AUTOPLAY_INAUDIBLE: return GeckoResult.fromValue(ContentPermission.VALUE_ALLOW);
          case PERMISSION_AUTOPLAY_AUDIBLE: return GeckoResult.fromValue(
              RetroGecko.cfg("autoplay", false) ? ContentPermission.VALUE_ALLOW : ContentPermission.VALUE_DENY);
          case PERMISSION_MEDIA_KEY_SYSTEM_ACCESS: return GeckoResult.fromValue(
              RetroGecko.cfg("drm", true) ? ContentPermission.VALUE_ALLOW : ContentPermission.VALUE_DENY);
          default: return GeckoResult.fromValue(ContentPermission.VALUE_DENY);
        }
        boolean ok = RetroGecko.permitted(t, what);
        if (!ok) RetroGecko.note(t, "p" + what);
        return GeckoResult.fromValue(ok ? ContentPermission.VALUE_ALLOW : ContentPermission.VALUE_DENY);
      }
      @Override public void onMediaPermissionRequest(GeckoSession g, String uri, MediaSource[] video, MediaSource[] audio, MediaCallback cb) {
        boolean cam = video != null && video.length > 0 && RetroGecko.permitted(t, "camera");
        boolean mic = audio != null && audio.length > 0 && RetroGecko.permitted(t, "microphone");
        if (video != null && video.length > 0 && !cam) RetroGecko.note(t, "pcamera");
        if (audio != null && audio.length > 0 && !mic) RetroGecko.note(t, "pmicrophone");
        if (!cam && !mic) { cb.reject(); return; }
        MediaSource v = cam ? video[0] : null;
        if (cam) for (MediaSource x : video) if (x.name != null && x.name.toLowerCase().contains("front")) v = x;
        cb.grant(v, mic ? audio[0] : null);
      }
      @Override public void onAndroidPermissionsRequest(GeckoSession g, String[] want, final Callback cb) {
        final Activity a = RetroGecko.act;
        final ArrayList<String> need = new ArrayList<String>();
        if (want != null) for (String p : want)
          if (a.checkSelfPermission(p) != android.content.pm.PackageManager.PERMISSION_GRANTED) need.add(p);
        if (need.isEmpty()) { cb.grant(); return; }
        a.requestPermissions(need.toArray(new String[0]), 4247);
        // (the activity is the kit's: its answer is read here, once the system's question has gone)
        final int[] turns = {0};
        final boolean[] left = {false};
        RetroGecko.ui.postDelayed(new Runnable() { public void run() {
          boolean all = true;
          for (String p : need) if (a.checkSelfPermission(p) != android.content.pm.PackageManager.PERMISSION_GRANTED) all = false;
          if (all) { cb.grant(); return; }
          if (!a.hasWindowFocus()) left[0] = true;
          turns[0]++;
          if ((left[0] && a.hasWindowFocus() && turns[0] > 3) || turns[0] > 300) { cb.reject(); return; }
          RetroGecko.ui.postDelayed(this, 250);
        }}, 250);
      }
    };
  }
}
