package org.retro;

import android.app.Activity;
import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import android.webkit.ValueCallback;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;

/** (0.99.43) A page read with no window (retroui/webread's `webRead`): a web view made on the main
 *  thread with the application's Context -- in a background check too, where there is no
 *  activity --, the page loaded, `ready` (a script) asked every half second until it says true,
 *  then `script` run and its value given back as JSON; the view destroyed after. The caller's
 *  thread waits (never the main thread's own).
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net */
public class RetroWebRead {
  public static String call(Activity a, String what, String[] args) {
    if (!what.equals("read") || args.length < 5) return null;
    Context c = a != null ? a.getApplicationContext() : RetroBackground.app;
    if (c == null) return "eno Context to make a web view with";
    if (Looper.myLooper() == Looper.getMainLooper()) return "easked on the main thread, which it needs";
    return read(c, args[0], args[1], args[2], Long.parseLong(args[3]), args[4].equals("1"), args.length > 5 ? args[5] : "");
  }

  static String read(final Context c, final String url, final String script, final String ready,
                     final long timeoutMs, final boolean wide, final String agent) {
    final CountDownLatch done = new CountDownLatch(1);
    final String[] out = {null};
    final WebView[] view = {null};
    final Handler main = new Handler(Looper.getMainLooper());
    final long until = System.currentTimeMillis() + timeoutMs;
    main.post(new Runnable() {
      public void run() {
        try {
          final WebView w = new WebView(c);
          view[0] = w;
          WebSettings s = w.getSettings();
          s.setJavaScriptEnabled(true);
          s.setDomStorageEnabled(true);
          s.setLoadsImagesAutomatically(false);       // (read, not looked at: no pictures)
          s.setBlockNetworkImage(true);
          if (wide) {
            // (a computer's layout: its width, and its system in the web view's own name, which stays a web
            // view's -- "Version/4.0" in it --: a page shown to a person, `webView`, has a browser's "Desktop
            // site" name, RetroWebName; a reader says what it is, or the app's `agent`)
            s.setUserAgentString(WebSettings.getDefaultUserAgent(c).replace(" Mobile", "")
                .replaceAll("\\(Linux; Android [^)]*\\)", "(X11; Linux x86_64)"));
            s.setUseWideViewPort(true);
            s.setLoadWithOverviewMode(true);
          }
          if (agent.length() > 0) s.setUserAgentString(agent);       // (0.99.61: the app's own name for itself)
          w.layout(0, 0, wide ? 1280 : 412, wide ? 900 : 860);   // (a size, so the page lays out)
          w.setWebViewClient(new WebViewClient() {
            boolean started;
            @Override
            public void onPageFinished(WebView v, String u) {
              if (started) return;
              started = true;
              askReady(v);
            }
            void askReady(final WebView v) {
              if (out[0] != null) return;
              if (ready.length() == 0) { runScript(v); return; }
              v.evaluateJavascript("(function(){try{return !!(" + ready + ");}catch(e){return false;}})()",
                  new ValueCallback<String>() {
                    public void onReceiveValue(String r) {
                      if ("true".equals(r)) runScript(v);
                      else if (System.currentTimeMillis() > until) finish("enot ready in time");
                      else main.postDelayed(new Runnable() { public void run() { askReady(v); } }, 500);
                    }
                  });
            }
            void runScript(WebView v) {
              v.evaluateJavascript("(function(){try{return JSON.stringify({ok:(0,eval)(" + quote(script) +
                  ")});}catch(e){return JSON.stringify({error:String(e)});}})()",
                  new ValueCallback<String>() {
                    public void onReceiveValue(String r) { finish("v" + (r == null ? "null" : r)); }
                  });
            }
            void finish(String r) {
              if (out[0] != null) return;
              out[0] = r;
              done.countDown();
            }
            @Override
            public void onReceivedError(WebView v, int code, String why, String failing) {
              if (failing != null && failing.equals(url)) finish("e" + why);
            }
          });
          w.loadUrl(url);
        } catch (Throwable t) {
          out[0] = "e" + t;
          done.countDown();
        }
      }
    });
    try { done.await(timeoutMs + 2000, TimeUnit.MILLISECONDS); } catch (InterruptedException e) { }
    main.post(new Runnable() {
      public void run() {
        WebView w = view[0];
        if (w != null) {
          try { w.stopLoading(); w.destroy(); } catch (Throwable t) { }
        }
      }
    });
    return out[0] != null ? out[0] : "etook longer than " + (timeoutMs / 1000) + " s";
  }

  /** (a script as a JavaScript string) */
  static String quote(String s) {
    StringBuilder b = new StringBuilder("\"");
    for (int i = 0; i < s.length(); i++) {
      char ch = s.charAt(i);
      if (ch == '"' || ch == '\\') b.append('\\').append(ch);
      else if (ch == '\n') b.append("\\n");
      else if (ch == '\r') b.append("\\r");
      else if (ch == '<') b.append("\\x3c");
      else if (ch < 0x20) b.append(String.format("\\u%04x", (int) ch));
      else b.append(ch);
    }
    return b.append('"').toString();
  }
}
