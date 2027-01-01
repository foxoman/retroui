package org.retro.check;

import android.accessibilityservice.AccessibilityServiceInfo;
import android.app.UiAutomation;
import android.graphics.Rect;
import android.os.HandlerThread;
import android.os.Looper;
import android.view.accessibility.AccessibilityEvent;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityWindowInfo;
import java.lang.reflect.Constructor;

/** (0.99.58) A small screen reader for the checks in an emulator: started from adb's shell, nothing installed.
 *
 *    adb push build/reader.dex /data/local/tmp/
 *    adb shell CLASSPATH=/data/local/tmp/reader.dex app_process / org.retro.check.Reader SECONDS [all | keys]
 *
 *  It asks Android for touch exploration, as TalkBack does -- a finger over the screen then only looks --, and writes
 *  what it hears: SAY what is under the finger, TYPE a keyboard's key pressed as the finger is lifted (TalkBack's "lift
 *  to type"), TYPED what came into a text and what went, CARET where it is written now, STATE what a control
 *  holds and, as TalkBack would say it, what is said of it, CLICKED a control pressed and whether it is ticked, WINDOW the words of each window every two seconds, KEY a keyboard's key and its middle on the screen. The finger is the emulator's own (`adb emu event
 *  mouse`): what `input tap` and UiAutomation put in goes past the exploring. A name written to
 *  /data/local/tmp/reader-press is pressed as a reader's double tap does it: PRESSED it, and whether Android took it.
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net */
public final class Reader {
  static UiAutomation ui;
  static AccessibilityNodeInfo under;            // (what the finger is on)
  static boolean all;                            // (`all` on the line: each event said)
  static boolean keyboard;                       // (`keys`: a keyboard's window is waited for)

  static void say(String s) { System.out.println(s); System.out.flush(); }

  static String words(AccessibilityNodeInfo n) {
    CharSequence t = n.getText() != null && n.getText().length() > 0 ? n.getText() : n.getContentDescription();
    return t == null ? "" : t.toString().replace('\n', ' ');
  }

  /** As TalkBack's library reads it: Android 10's own, AndroidX's before that. */
  static boolean key(AccessibilityNodeInfo n) {
    if (android.os.Build.VERSION.SDK_INT >= 29) return n.isTextEntryKey();
    return (n.getExtras().getInt("androidx.view.accessibility.AccessibilityNodeInfoCompat.BOOLEAN_PROPERTY_KEY") & 8) != 0;
  }

  /** (0.99.61) What a control says it holds ("On"): Android 11's own, AndroidX's before. */
  static String state(AccessibilityNodeInfo n) {
    CharSequence s = android.os.Build.VERSION.SDK_INT >= 30 ? n.getStateDescription()
        : n.getExtras().getCharSequence("androidx.view.accessibility.AccessibilityNodeInfoCompat.STATE_DESCRIPTION_KEY");
    return s == null ? "" : s.toString();
  }

  static int walk(AccessibilityNodeInfo n, StringBuilder b, StringBuilder keys, int deep) {
    if (n == null || deep > 40) return 0;
    int k = 1;
    String w = words(n);
    if (w.length() > 0 && b.length() < 1500) b.append(w).append(key(n) ? " (key)" : "").append(" | ");
    if (w.length() > 0 && key(n)) {
      Rect r = new Rect();
      n.getBoundsInScreen(r);
      keys.append("KEY ").append(w).append(' ').append(r.centerX()).append(' ').append(r.centerY()).append('\n');
    }
    for (int i = 0; i < n.getChildCount(); i++) k += walk(n.getChild(i), b, keys, deep + 1);
    return k;
  }

  static synchronized void heard(AccessibilityEvent e) {
    if (all) say("EVENT " + AccessibilityEvent.eventTypeToString(e.getEventType()) + " " + e.getPackageName() + " " + e.getText()
        + " source " + (e.getSource() == null ? "none" : e.getSource().getClassName()));
    switch (e.getEventType()) {
      case AccessibilityEvent.TYPE_VIEW_HOVER_ENTER: {
        AccessibilityNodeInfo n = e.getSource();
        if (n == null || n.equals(under)) return;
        under = n;
        say("SAY " + words(n) + " [" + n.getClassName() + (key(n) ? ", a key" : "") + "]");
        n.performAction(AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS);
        break;
      }
      case AccessibilityEvent.TYPE_TOUCH_INTERACTION_START: under = null; break;
      case AccessibilityEvent.TYPE_TOUCH_INTERACTION_END:
        if (under != null && key(under))
          say("TYPE " + words(under) + (under.performAction(AccessibilityNodeInfo.ACTION_CLICK) ? "" : " refused"));
        under = null;
        break;
      case AccessibilityEvent.TYPE_VIEW_TEXT_CHANGED:
        say("TEXT " + e.getText());
        // (0.99.61: what TalkBack says of it -- the letters that came, those that went)
        String now = e.getText().size() > 0 ? String.valueOf(e.getText().get(0)) : "", was = String.valueOf(e.getBeforeText());
        int f = e.getFromIndex(), in = e.getAddedCount(), out = e.getRemovedCount();
        say("TYPED +[" + (f >= 0 && in >= 0 && f + in <= now.length() ? now.substring(f, f + in) : "?") + "] -["
            + (f >= 0 && out >= 0 && f + out <= was.length() ? was.substring(f, f + out) : "?") + "] at " + f + " in " + e.getClassName());
        break;
      case AccessibilityEvent.TYPE_VIEW_TEXT_SELECTION_CHANGED:
        say("CARET " + e.getFromIndex() + " " + e.getToIndex() + " of " + e.getItemCount());
        break;
      case AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED: {
        AccessibilityNodeInfo n = e.getSource();
        String s = n == null ? "" : state(n);
        // (0.99.62, from Naqra: TalkBack reads the event's own text first, the state only when that is empty -- the node's
        // state alone was read here, and a button heard as its name passed)
        String own = e.getText().size() > 0 ? String.valueOf(e.getText().get(0)) : "";
        if (s.length() > 0) say("STATE " + words(n) + " = " + s + " (" + e.getContentChangeTypes() + ") says [" + (own.length() > 0 ? own : s) + "]");
        break;
      }
      case AccessibilityEvent.TYPE_VIEW_CLICKED: {
        AccessibilityNodeInfo n = e.getSource();
        if (n != null) say("CLICKED " + words(n) + (n.isCheckable() ? n.isChecked() ? ", checked" : ", not checked" : ""));
      }
    }
  }

  static AccessibilityNodeInfo named(AccessibilityNodeInfo n, String name, int deep) {
    if (n == null || deep > 40) return null;
    if (words(n).equals(name) && (n.isClickable() || n.isCheckable())) return n;
    for (int i = 0; i < n.getChildCount(); i++) {
      AccessibilityNodeInfo f = named(n.getChild(i), name, deep + 1);
      if (f != null) return f;
    }
    return null;
  }

  /** (0.99.62) The control whose name is in the file pressed, as the double tap of who cannot see it. */
  static void pressAsked() {
    java.io.File f = new java.io.File("/data/local/tmp/reader-press");
    if (!f.exists()) return;
    String name;
    try (java.io.BufferedReader r = new java.io.BufferedReader(new java.io.FileReader(f))) { name = r.readLine(); }
    catch (java.io.IOException x) { return; }
    f.delete();
    if (name == null || name.isEmpty()) return;
    AccessibilityNodeInfo n = named(ui.getRootInActiveWindow(), name, 0);
    if (n == null) { say("PRESSED " + name + ": not there"); return; }
    n.performAction(AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS);
    say("PRESSED " + name + ": " + n.performAction(AccessibilityNodeInfo.ACTION_CLICK));
  }

  public static void main(String[] a) throws Exception {
    long until = System.currentTimeMillis() + 1000L * (a.length > 0 ? Integer.parseInt(a[0]) : 30);
    all = a.length > 1 && a[1].equals("all");
    keyboard = a.length > 1 && a[1].equals("keys");
    Looper.prepareMainLooper();
    HandlerThread t = new HandlerThread("reader");
    t.start();
    // (as the system's own `uiautomator` begins)
    Class<?> own = Class.forName("android.app.UiAutomationConnection"), say = Class.forName("android.app.IUiAutomationConnection");
    Constructor<?> made = UiAutomation.class.getDeclaredConstructor(Looper.class, say);
    made.setAccessible(true);
    Constructor<?> link = own.getDeclaredConstructor();
    link.setAccessible(true);
    ui = (UiAutomation) made.newInstance(t.getLooper(), link.newInstance());
    // (1: the services that are on are left on. Android 14 and later let the finger explore only while one of them is
    // bound -- reader.sh turns the system's own accessibility menu on for that --; Android 8 tells a reader beside
    // others of no windows: there it is alone)
    java.lang.reflect.Method m = UiAutomation.class.getDeclaredMethod("connect", int.class);
    m.setAccessible(true);
    m.invoke(ui, android.os.Build.VERSION.SDK_INT >= 34 ? 1 : 0);
    AccessibilityServiceInfo i = ui.getServiceInfo();
    i.eventTypes = AccessibilityEvent.TYPES_ALL_MASK;
    i.flags |= AccessibilityServiceInfo.FLAG_REQUEST_TOUCH_EXPLORATION_MODE
        | AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS | AccessibilityServiceInfo.FLAG_REPORT_VIEW_IDS;
    ui.setOnAccessibilityEventListener(new UiAutomation.OnAccessibilityEventListener() {
      @Override public void onAccessibilityEvent(AccessibilityEvent e) {
        try { heard(e); } catch (Throwable x) { say("INFO " + x); }
      }
    });
    ui.setServiceInfo(i);
    say("READING");
    String was = "";
    int none = 0;
    while (System.currentTimeMillis() < until) {
      for (int k = 0; k < 10; k++) {
        Thread.sleep(200);
        try { pressAsked(); } catch (Throwable x) { say("INFO " + x); }
      }
      StringBuilder all = new StringBuilder();
      try {
        for (AccessibilityWindowInfo w : ui.getWindows()) {
          StringBuilder b = new StringBuilder(), keys = new StringBuilder();
          int n = walk(w.getRoot(), b, keys, 0);
          all.append("WINDOW ").append(w.getType() == AccessibilityWindowInfo.TYPE_INPUT_METHOD ? "keyboard" :
              w.getType() == AccessibilityWindowInfo.TYPE_APPLICATION ? "app" : "system").append(' ')
              .append(n).append(": ").append(b).append('\n').append(keys);
        }
      } catch (Throwable x) { all.append("INFO ").append(x).append('\n'); }
      // (Android 8 at times tells of no window at all, or of all but the keyboard, its own too, from the reader's start to
      // its end: asked for anew)
      if (all.indexOf("WINDOW keyboard") >= 0) keyboard = false;
      if (all.length() > 0 && !keyboard) none = 0;
      else if (++none % 3 == 0) {
        say("INFO " + (all.length() > 0 ? "no keyboard's window" : "no windows") + " told: asked for again");
        i.flags &= ~AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS;
        ui.setServiceInfo(i);
        Thread.sleep(500);
        i.flags |= AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS;
        ui.setServiceInfo(i);
      }
      if (!all.toString().equals(was)) {
        was = all.toString();
        System.out.print(was);
        System.out.flush();
      }
    }
    say("DONE");
    System.exit(0);
  }
}
