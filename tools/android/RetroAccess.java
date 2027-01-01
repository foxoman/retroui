package org.retro;

import android.app.Activity;
import android.content.Context;
import android.graphics.Rect;
import android.os.Build;
import android.os.Bundle;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.ViewParent;
import android.view.accessibility.AccessibilityEvent;
import android.view.accessibility.AccessibilityManager;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityNodeProvider;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;

/** Screen readers (TalkBack): the app's tree of controls, drawn by the app
 *  itself, as virtual views of the window. The native side sends the tree
 *  after each frame that changed it ("access.update"); what TalkBack asks
 *  (click, focus, set text, a step up or down) goes back through
 *  RetroActivity.nativeAccess. */
public class RetroAccess {
  static final class Node {
    int id, parent, role, states, x, y, w, h, pos, count, caret;
    int selA, selB;                     // (0.99.61) what is chosen; as the caret, in the chars Java counts in
    double lo, hi, now, step;
    String name, value, help;
    String[] actions = new String[0];   // (0.99.43) its own actions, by name
    String testId = "";                 // (0.99.43) what tests find it by
  }

  // (roles and states as the native side numbers them: uirelays/access.nim)
  static final int R_WINDOW = 0, R_PANE = 1, R_GROUP = 2, R_LABEL = 3, R_BUTTON = 4,
      R_TOGGLE = 5, R_CHECK = 6, R_RADIO = 7, R_FIELD = 8, R_AREA = 9, R_PASSWORD = 10,
      R_COMBO = 11, R_LIST = 12, R_LISTITEM = 13, R_SLIDER = 14, R_SPIN = 15,
      R_PROGRESS = 16, R_SCROLLBAR = 17, R_MENUBAR = 18, R_MENU = 19, R_MENUITEM = 20,
      R_TOOLBAR = 21, R_STATUS = 22, R_TABLIST = 23, R_TAB = 24, R_LINK = 32,
      R_IMAGE = 33, R_HEADING = 34;
  static final int S_FOCUSABLE = 1, S_FOCUSED = 2, S_DISABLED = 4, S_CHECKED = 8,
      S_SELECTED = 32, S_EXPANDABLE = 64, S_EXPANDED = 128, S_READONLY = 256,
      S_PRESSED = 1024, S_MULTILINE = 2048, S_PROTECTED = 4096, S_MODAL = 8192;
  static final int A_PRESS = 0, A_FOCUS = 1, A_SET = 2, A_UP = 3, A_DOWN = 4, A_CUSTOM = 10;
  /** (0.99.43) a node's own actions: these ids and the next ones (none of Android's standard
   *  actions is so high) */
  static final int CUSTOM_BASE = 0x7f0f0000;

  static volatile Node[] nodes = new Node[0];
  static volatile int focus = -1;
  static int accessFocus = Integer.MIN_VALUE;   // the node TalkBack reads (its virtual id)
  static View host;
  static Provider provider;
  static boolean watching;
  static RetroIme keys;                         // (0.99.58: this process is a keyboard, its keys the nodes)

  public static String call(final Activity a, String what, String[] args) throws Exception {
    if (what.equals("enabled")) return enabled(a);
    if (what.equals("update")) {
      final Node[] ns = parse(args[0]);
      final int f = args.length > 1 ? Integer.parseInt(args[1]) : -1;
      a.runOnUiThread(new Runnable() {
        public void run() { update(answering(a), ns, f); }
      });
      return "1";
    }
    return null;
  }

  /** What answers for the app's window: its outermost view, which has the views laid into it as children. Before Android 10
   *  a view in one that answers for itself was never found by a reader that goes from one to the next (0.99.58: a web page there
   *  was heard under the finger alone): an empty view over the others answers there, and they are beside it. */
  static View answering(Activity a) {
    ViewGroup d = (ViewGroup) a.getWindow().getDecorView();
    if (Build.VERSION.SDK_INT >= 29) return d;
    if (over == null || over.getParent() != d) {
      over = new View(a);
      d.addView(over, new ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
    }
    return over;
  }

  static View over;

  /** (0.99.58, from Naqra) The same of a keyboard: its keys, in the window over the app that is written in. */
  static String ofKeys(final RetroIme s, String what, String arg) {
    keys = s;
    if (what.equals("enabled")) return enabled(s);
    if (what.equals("update")) {
      int at = arg.lastIndexOf('\t');
      final Node[] ns = parse(at < 0 ? arg : arg.substring(0, at));
      s.main.post(new Runnable() {
        public void run() { if (s.pane != null) update(s.pane, ns, -1); }
      });
      return "1";
    }
    return null;
  }

  static String enabled(Context c) {
    AccessibilityManager am = (AccessibilityManager) c.getSystemService(Context.ACCESSIBILITY_SERVICE);
    watch(am);
    return am != null && am.isEnabled() && am.isTouchExplorationEnabled() ? "1" : "0";
  }

  /** What a screen reader did or asked, to the program. */
  static void tell(int action, int id, String text, double num) {
    if (keys != null) RetroIme.nativeAccess(action, id, text, num);
    else RetroActivity.nativeAccess(action, id, text, num);
  }

  static void watch(AccessibilityManager am) {
    if (watching || am == null) return;
    watching = true;
    // (TalkBack turned on or off later: the native side builds the tree or not)
    am.addAccessibilityStateChangeListener(new AccessibilityManager.AccessibilityStateChangeListener() {
      public void onAccessibilityStateChanged(boolean on) {
        try { tell(on ? -1 : -2, 0, null, 0); } catch (Throwable t) { }
      }
    });
  }

  static Node[] parse(String s) {
    ArrayList<Node> out = new ArrayList<Node>();
    for (String rec : s.split("\u001e")) {
      if (rec.length() == 0) continue;
      String[] f = rec.split("\u001f", -1);
      if (f.length < 18) continue;
      Node n = new Node();
      n.id = (int) Long.parseLong(f[0]);
      n.parent = Integer.parseInt(f[1]);
      n.role = Integer.parseInt(f[2]);
      n.states = Integer.parseInt(f[3]);
      n.x = Integer.parseInt(f[4]);
      n.y = Integer.parseInt(f[5]);
      n.w = Integer.parseInt(f[6]);
      n.h = Integer.parseInt(f[7]);
      n.lo = Double.parseDouble(f[8]);
      n.hi = Double.parseDouble(f[9]);
      n.now = Double.parseDouble(f[10]);
      n.step = Double.parseDouble(f[11]);
      n.pos = Integer.parseInt(f[12]);
      n.count = Integer.parseInt(f[13]);
      n.caret = Integer.parseInt(f[14]);
      n.name = f[15];
      n.value = f[16];
      n.help = f[17];
      if (f.length > 19) {
        if (f[18].length() > 0) n.actions = f[18].split("\u001d", -1);
        n.testId = f[19];
      }
      // (told in characters: a smile is one of them, two of Java's)
      n.caret = charsOf(n.value, n.caret);
      n.selA = n.selB = n.caret;
      if (f.length > 21) {
        n.selA = charsOf(n.value, Integer.parseInt(f[20]));
        n.selB = charsOf(n.value, Integer.parseInt(f[21]));
      }
      out.add(n);
    }
    return out.toArray(new Node[0]);
  }

  private static int charsOf(String s, int characters) {
    if (characters <= 0) return 0;
    if (characters >= s.length()) return s.length();
    int at = 0;
    for (int k = 0; k < characters && at < s.length(); k++) at += Character.charCount(s.codePointAt(at));
    return at;
  }

  static int indexOf(int vid) {
    Node[] ns = nodes;
    for (int i = 0; i < ns.length; i++) if (ns[i].id == vid) return i;
    return -1;
  }

  /** The view whose window is read; another one when a keyboard's was made again. */
  static void attach(View v) {
    if (host == v) return;
    host = v;
    provider = new Provider();
    host.setAccessibilityDelegate(new View.AccessibilityDelegate() {
      public AccessibilityNodeProvider getAccessibilityNodeProvider(View v) { return provider; }
    });
    host.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_YES);
  }

  static void update(View v, Node[] ns, int f) {
    attach(v);
    Node[] old = nodes;
    int oldFocus = focus >= 0 && focus < old.length ? old[focus].id : 0;
    nodes = ns;
    focus = f;
    if (over != null) {
      // (a dialog of the app's own waits: what is under it is not read)
      boolean modal = false;
      for (Node n : ns) if ((n.states & S_MODAL) != 0) modal = true;
      View under = ((ViewGroup) over.getParent()).findViewById(android.R.id.content);
      if (under != null) under.setImportantForAccessibility(modal ? View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
                                                                  : View.IMPORTANT_FOR_ACCESSIBILITY_AUTO);
    }
    // what changed, told
    boolean shape = old.length != ns.length;
    for (int i = 0; !shape && i < ns.length; i++)
      if (old[i].id != ns[i].id || old[i].parent != ns[i].parent) shape = true;
    if (shape) send(AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED, View.NO_ID);
    HashMap<Integer, Node> was = new HashMap<Integer, Node>();
    for (Node n : old) was.put(n.id, n);
    for (Node n : ns) {
      Node o = was.get(n.id);
      if (o == null) continue;
      // (0.99.61, from Naqra: a text box alone was written in -- a button's or a slider's new value was heard as
      // text typed --, and what was typed or taken out is said; a password's changes are nobody's to hear)
      boolean text = n.role == R_FIELD || n.role == R_AREA, other = !o.value.equals(n.value);
      if (text && other) sendTyped(o, n);
      if (text && (o.selA != n.selA || o.selB != n.selB || o.caret != n.caret)) sendCaret(n);
      if (n.role == R_PASSWORD) other = false;
      int states = (o.states ^ n.states) & ~S_FOCUSED;             // (the focus has an event of its own)
      boolean state = !text && other || o.now != n.now || states != 0, name = !o.name.equals(n.name);
      if (state || name) sendChanged(n, state, name || other && n.role == R_COMBO);
      // (ticked, switched: TalkBack says which at a click, in its own words)
      if ((states & (S_CHECKED | S_PRESSED)) != 0 && checkable(n) && n.id == accessFocus)
        send(AccessibilityEvent.TYPE_VIEW_CLICKED, n.id);
    }
    int nowFocus = f >= 0 && f < ns.length ? ns[f].id : 0;
    if (nowFocus != oldFocus && nowFocus != 0) send(AccessibilityEvent.TYPE_VIEW_FOCUSED, nowFocus);
  }

  static void send(int type, int vid) { post(event(type, vid)); }

  static boolean checkable(Node n) { return n.role == R_CHECK || n.role == R_RADIO || n.role == R_TOGGLE; }

  /** (0.99.61) What in a control changed: its state (on, 50 %) or its name. A reader on it says that alone. */
  static void sendChanged(Node n, boolean state, boolean name) {
    AccessibilityEvent e = event(AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED, n.id);
    if (e == null) return;
    if (state && !name) {             // (TalkBack reads an event's own text before the state: the state, then)
      e.getText().clear();
      if (n.value.length() > 0) e.getText().add(n.value);
    }
    int what = 0;
    if (state && Build.VERSION.SDK_INT >= 30) what |= AccessibilityEvent.CONTENT_CHANGE_TYPE_STATE_DESCRIPTION;
    if (name) what |= AccessibilityEvent.CONTENT_CHANGE_TYPE_TEXT;
    if (what != 0) e.setContentChangeTypes(what);
    post(e);
  }

  /** (0.99.61) From `a` to `b`: where they part, how many chars went there and how many came. One of several like it --
   *  the third l of "llll" -- is the one the caret is behind. No letter of two chars is cut. */
  static int[] change(String a, String b, int caret) {
    int la = a.length(), lb = b.length(), most = Math.min(la, lb), p = 0, s = 0;
    while (p < most && a.charAt(p) == b.charAt(p)) p++;
    if (p > 0 && Character.isHighSurrogate(a.charAt(p - 1))) p--;
    while (s < most && a.charAt(la - 1 - s) == b.charAt(lb - 1 - s)) s++;
    if (s > 0 && Character.isLowSurrogate(a.charAt(la - s))) s--;
    if (p + s >= most) {
      int came = Math.max(0, lb - la);
      return new int[]{Math.max(most - s, Math.min(p, caret - came)), Math.max(0, la - lb), came};
    }
    return new int[]{p, la - p - s, lb - p - s};
  }

  // (an event goes to the reader whole: of a long text what is round the place is enough)
  private static final int ROUND = 2000;
  private static String part(String s, int from, int to) {
    return s.substring(Math.min(from, s.length()), Math.min(to, s.length()));
  }

  static void sendTyped(Node o, Node n) {
    AccessibilityEvent e = event(AccessibilityEvent.TYPE_VIEW_TEXT_CHANGED, n.id);
    if (e == null) return;
    int[] c = change(o.value, n.value, n.caret);
    int first = Math.max(0, c[0] - ROUND);
    e.getText().clear();
    e.getText().add(part(n.value, first, c[0] + c[2] + ROUND));
    e.setBeforeText(part(o.value, first, c[0] + c[1] + ROUND));
    e.setFromIndex(c[0] - first);
    e.setRemovedCount(c[1]);
    e.setAddedCount(c[2]);
    post(e);
  }

  static void sendCaret(Node n) {
    AccessibilityEvent e = event(AccessibilityEvent.TYPE_VIEW_TEXT_SELECTION_CHANGED, n.id);
    if (e == null) return;
    int first = Math.max(0, n.selA - ROUND);
    String t = part(n.value, first, n.selB + ROUND);
    e.getText().clear();
    e.getText().add(t);
    e.setFromIndex(n.selA - first);
    e.setToIndex(n.selB - first);
    e.setItemCount(t.length());
    post(e);
  }

  static AccessibilityEvent event(int type, int vid) {
    if (host == null) return null;
    // (0.99.19) accessibility off by now -- a reader of the window (uiautomator) done with it:
    // Android throws, and the app stopped with it
    AccessibilityManager am =
        (AccessibilityManager) host.getContext().getSystemService(Context.ACCESSIBILITY_SERVICE);
    if (host.getParent() == null || am == null || !am.isEnabled()) return null;
    AccessibilityEvent e = AccessibilityEvent.obtain(type);
    e.setPackageName(host.getContext().getPackageName());
    if (vid == View.NO_ID) e.setSource(host);
    else {
      e.setSource(host, vid);
      int i = indexOf(vid);
      if (i >= 0) {
        Node n = nodes[i];
        e.setClassName(className(n.role));
        e.getText().add(textOf(n));
        if (n.role == R_PASSWORD) e.setPassword(true);
        if (type == AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED && Build.VERSION.SDK_INT >= 19)
          e.setContentChangeTypes(AccessibilityEvent.CONTENT_CHANGE_TYPE_SUBTREE);
      }
    }
    return e;
  }

  static void post(AccessibilityEvent e) {
    ViewParent p = host == null ? null : host.getParent();
    if (e == null || p == null) return;
    try { p.requestSendAccessibilityEvent(host, e); } catch (IllegalStateException x) { }   // (off meanwhile)
  }

  static String className(int role) {
    switch (role) {
      case R_BUTTON: case R_MENUITEM: case R_MENU: return "android.widget.Button";
      case R_TOGGLE: return "android.widget.ToggleButton";
      case R_CHECK: return "android.widget.CheckBox";
      case R_RADIO: case R_TAB: return "android.widget.RadioButton";
      case R_FIELD: case R_AREA: case R_PASSWORD: return "android.widget.EditText";
      case R_COMBO: return "android.widget.Spinner";
      case R_LIST: return "android.widget.ListView";
      case R_SLIDER: return "android.widget.SeekBar";
      case R_SPIN: return "android.widget.NumberPicker";
      case R_PROGRESS: return "android.widget.ProgressBar";
      case R_IMAGE: return "android.widget.ImageView";
      case R_TOOLBAR: case R_MENUBAR: case R_GROUP: case R_PANE: case R_TABLIST:
        return "android.view.ViewGroup";
      default: return "android.widget.TextView";
    }
  }

  static String textOf(Node n) {
    switch (n.role) {
      case R_FIELD: case R_AREA: return n.value;
      case R_PASSWORD: return "";
      case R_COMBO: return n.value.length() > 0 ? n.value : n.name;
      default: return n.name;
    }
  }

  /** (0.99.57, from Qaws) The views laid under the app's picture that a reader reads itself -- a web page, a map, a
   *  view of the app's own (glueView) --: each that says something, or what in it does. None while a dialog waits. */
  static ArrayList<View> ownViews() {
    ArrayList<View> out = new ArrayList<View>();
    for (Node n : nodes) if ((n.states & S_MODAL) != 0) return out;
    if (Build.VERSION.SDK_INT < 21 || over != null) return out;       // (over: they are beside it)
    for (View v : RetroUnder.views.values()) {
      if (!v.isShown()) continue;
      if (v.isImportantForAccessibility()) out.add(v);
      else v.addChildrenForAccessibility(out);
    }
    return out;
  }

  /** One of them came, went or moved: what is in the window is told again. On the UI thread. */
  static void viewsChanged() {
    send(AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED, View.NO_ID);
  }

  static int hovered = Integer.MIN_VALUE;       // (the control under the finger that explores)
  static View hoveredView;                      // (... or the view of its own: a page's)

  /** (0.99.57) A finger that explores the screen (TalkBack): the control it is on is said, the one it left; over a
   *  view of its own the view is given the finger, and says what in it that is on. `e` in the picture's own pixels.
   *  Always true once a reader reads: the picture itself is nothing to say. */
  static boolean hover(MotionEvent e) {
    if (host == null) return false;
    int now = Integer.MIN_VALUE;
    View view = null;
    int[] in = null;
    if (e.getActionMasked() != MotionEvent.ACTION_HOVER_EXIT) {
      Node[] ns = nodes;
      float x = e.getX(), y = e.getY();
      boolean modal = false;
      for (Node n : ns) if ((n.states & S_MODAL) != 0) modal = true;
      if (!modal)
        for (java.util.Map.Entry<String, View> v : RetroUnder.views.entrySet()) {
          int[] p = RetroUnder.places.get(v.getKey());
          if (p == null || !v.getValue().isShown() || x < p[0] || y < p[1] || x >= p[0] + p[2] || y >= p[1] + p[3]) continue;
          in = p;
          view = v.getValue();
        }
      // (the last of the list: what is in another, or over it, comes after it. Over a view its own, the controls
      // drawn on it: those it is not whole in)
      for (int i = ns.length - 1; i > 0 && now == Integer.MIN_VALUE; i--) {
        Node n = ns[i];
        if (x < n.x || y < n.y || x >= n.x + n.w || y >= n.y + n.h) continue;
        if (in != null && n.x <= in[0] && n.y <= in[1] && n.x + n.w >= in[0] + in[2] && n.y + n.h >= in[1] + in[3]) continue;
        now = n.id;
      }
      if (now != Integer.MIN_VALUE) view = null;
    }
    if (hoveredView != null && hoveredView != view) {
      MotionEvent out = MotionEvent.obtain(e);
      out.setAction(MotionEvent.ACTION_HOVER_EXIT);
      hoveredView.dispatchGenericMotionEvent(out);
      out.recycle();
    }
    if (now != hovered) {
      int was = hovered;
      hovered = now;
      if (now != Integer.MIN_VALUE) send(AccessibilityEvent.TYPE_VIEW_HOVER_ENTER, now);
      if (was != Integer.MIN_VALUE) send(AccessibilityEvent.TYPE_VIEW_HOVER_EXIT, was);
    }
    if (view != null) {
      MotionEvent to = MotionEvent.obtain(e);
      to.offsetLocation(-in[0], -in[1]);
      if (hoveredView != view) to.setAction(MotionEvent.ACTION_HOVER_ENTER);
      else if (to.getActionMasked() == MotionEvent.ACTION_HOVER_ENTER) to.setAction(MotionEvent.ACTION_HOVER_MOVE);
      view.dispatchGenericMotionEvent(to);
      to.recycle();
    }
    hoveredView = view;
    return true;
  }

  /** (0.99.58) A keyboard's key, as Android names one: the reader says it as a finger comes over it and types it as
   *  the finger is lifted, or at a double tap, as its user has set it. One that has more behind it -- letters with
   *  their marks, `asExpandable` -- is held too. */
  static void asKey(AccessibilityNodeInfo info, Node n) {
    if (Build.VERSION.SDK_INT >= 29) info.setTextEntryKey(true);
    else if (Build.VERSION.SDK_INT >= 19)       // (as AndroidX says it before Android 10, and TalkBack reads it)
      info.getExtras().putInt("androidx.view.accessibility.AccessibilityNodeInfoCompat.BOOLEAN_PROPERTY_KEY", 8);
    if ((n.states & S_EXPANDABLE) != 0) {
      info.setLongClickable(true);
      info.addAction(AccessibilityNodeInfo.ACTION_LONG_CLICK);
    }
    // (a name of its own: TalkBack keeps the speech of keys that have one)
    if (n.testId.length() == 0)
      info.setViewIdResourceName(host.getContext().getPackageName() + ":id/key_" + Integer.toHexString(n.id));
  }

  static final class Provider extends AccessibilityNodeProvider {
    @Override
    public AccessibilityNodeInfo createAccessibilityNodeInfo(int vid) {
      Node[] ns = nodes;
      if (vid == View.NO_ID) {
        AccessibilityNodeInfo info = AccessibilityNodeInfo.obtain(host);
        host.onInitializeAccessibilityNodeInfo(info);
        for (int k = 1; k < ns.length; k++)
          if (ns[k].parent <= 0) info.addChild(host, ns[k].id);
        for (View v : ownViews()) info.addChild(v);
        return info;
      }
      int i = indexOf(vid);
      if (i < 0) return null;
      Node n = ns[i];
      AccessibilityNodeInfo info = AccessibilityNodeInfo.obtain(host, vid);
      info.setPackageName(host.getContext().getPackageName());
      info.setClassName(className(n.role));
      if (n.parent > 0 && n.parent < ns.length) info.setParent(host, ns[n.parent].id);
      else info.setParent(host);
      for (int k = 1; k < ns.length; k++)
        if (ns[k].parent == i && k != i) info.addChild(host, ns[k].id);
      String t = textOf(n);
      if (n.role == R_FIELD || n.role == R_AREA || n.role == R_PASSWORD) {
        info.setText(t);
        info.setEditable((n.states & S_READONLY) == 0);
        info.setContentDescription(n.name);
        info.setPassword(n.role == R_PASSWORD);
        info.setMultiLine((n.states & S_MULTILINE) != 0);
        if (Build.VERSION.SDK_INT >= 21 && (n.states & S_READONLY) == 0)
          info.addAction(AccessibilityNodeInfo.ACTION_SET_TEXT);
        if (n.role != R_PASSWORD) info.setTextSelection(n.selA, n.selB);     // (0.99.61: where one writes)
      } else if (n.role == R_COMBO) {
        info.setText(t);
        info.setContentDescription(n.name.length() > 0 ? n.name + ", " + n.value : n.value);
      } else {
        info.setText(t);
        // (0.99.61, from Naqra: what it holds -- a button's "On", a slider's "50 %" -- said after its name; before
        // Android 11 as AndroidX says it, and TalkBack reads it)
        if (n.value.length() > 0 && !n.value.equals(n.name)) {
          if (Build.VERSION.SDK_INT >= 30) info.setStateDescription(n.value);
          else info.getExtras().putCharSequence(
              "androidx.view.accessibility.AccessibilityNodeInfoCompat.STATE_DESCRIPTION_KEY", n.value);
        }
      }
      int[] loc = new int[2];
      host.getLocationOnScreen(loc);
      Rect r = new Rect(n.x, n.y, n.x + n.w, n.y + n.h);
      r.offset(RetroActivity.surfaceX, RetroActivity.surfaceY);   // (the picture's place in the window)
      info.setBoundsInParent(r);
      Rect sr = new Rect(r);
      sr.offset(loc[0], loc[1]);
      info.setBoundsInScreen(sr);
      info.setVisibleToUser(true);
      info.setEnabled((n.states & S_DISABLED) == 0);
      info.setFocusable((n.states & S_FOCUSABLE) != 0);
      info.setFocused((n.states & S_FOCUSED) != 0);
      info.setSelected((n.states & S_SELECTED) != 0);
      boolean checkable = checkable(n);
      info.setCheckable(checkable);
      info.setChecked((n.states & (S_CHECKED | S_PRESSED)) != 0);
      boolean clickable = n.role == R_BUTTON || n.role == R_TOGGLE || checkable || n.role == R_COMBO ||
          n.role == R_LISTITEM || n.role == R_MENUITEM || n.role == R_MENU || n.role == R_TAB || n.role == R_LINK;
      info.setClickable(clickable);
      if (clickable) info.addAction(AccessibilityNodeInfo.ACTION_CLICK);
      if (keys != null && clickable) asKey(info, n);
      if ((n.states & S_FOCUSABLE) != 0) info.addAction(AccessibilityNodeInfo.ACTION_FOCUS);
      // (0.99.43) its own actions -- a row's Archive and Delete, Move up and down --, and what tests
      // find it by (UI Automator's By.res)
      if (Build.VERSION.SDK_INT >= 21)
        for (int k = 0; k < n.actions.length; k++)
          info.addAction(new AccessibilityNodeInfo.AccessibilityAction(CUSTOM_BASE + k, n.actions[k]));
      if (n.testId.length() > 0)
        info.setViewIdResourceName(host.getContext().getPackageName() + ":id/" + n.testId);
      info.setAccessibilityFocused(vid == accessFocus);
      info.addAction(vid == accessFocus ? AccessibilityNodeInfo.ACTION_CLEAR_ACCESSIBILITY_FOCUS
                                        : AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS);
      if (n.role == R_SLIDER || n.role == R_SPIN || n.role == R_PROGRESS) {
        if (Build.VERSION.SDK_INT >= 19)
          info.setRangeInfo(AccessibilityNodeInfo.RangeInfo.obtain(
              AccessibilityNodeInfo.RangeInfo.RANGE_TYPE_FLOAT, (float) n.lo, (float) n.hi, (float) n.now));
        if (n.role != R_PROGRESS) {
          info.addAction(AccessibilityNodeInfo.ACTION_SCROLL_FORWARD);
          info.addAction(AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD);
        }
      }
      return info;
    }

    @Override
    public boolean performAction(int vid, int action, Bundle args) {
      if (vid == View.NO_ID) return host.performAccessibilityAction(action, args);
      int at = indexOf(vid);
      if (at < 0) return false;
      if (keys != null && (action == AccessibilityNodeInfo.ACTION_CLICK || action == AccessibilityNodeInfo.ACTION_LONG_CLICK)) {
        // (a key: pressed as a finger does, for keys that follow the fingers themselves -- `imeFingers` -- too)
        Node k = nodes[at];
        keys.tap(k.x + k.w / 2, k.y + k.h / 2, action == AccessibilityNodeInfo.ACTION_LONG_CLICK);
        send(action == AccessibilityNodeInfo.ACTION_CLICK ? AccessibilityEvent.TYPE_VIEW_CLICKED
                                                          : AccessibilityEvent.TYPE_VIEW_LONG_CLICKED, vid);
        return true;
      }
      if (action == AccessibilityNodeInfo.ACTION_CLICK && (nodes[at].states & S_DISABLED) != 0) return false;
      int ask = -1;
      String text = null;
      double num = 0;
      if (action >= CUSTOM_BASE && action < CUSTOM_BASE + nodes[at].actions.length) {
        ask = A_CUSTOM;
        num = action - CUSTOM_BASE;
      } else switch (action) {
        case AccessibilityNodeInfo.ACTION_CLICK: ask = A_PRESS; break;
        case AccessibilityNodeInfo.ACTION_FOCUS: ask = A_FOCUS; break;
        case AccessibilityNodeInfo.ACTION_SCROLL_FORWARD: ask = A_UP; break;
        case AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD: ask = A_DOWN; break;
        case AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS:
          // (0.99.62: on it already: said so, and no event -- Android lets go of the one it has as another is told, and the
          // one told was it: the reader was nowhere, and what it did there was not heard)
          if (accessFocus == vid) return false;
          accessFocus = vid;
          send(AccessibilityEvent.TYPE_VIEW_ACCESSIBILITY_FOCUSED, vid);
          return true;
        case AccessibilityNodeInfo.ACTION_CLEAR_ACCESSIBILITY_FOCUS:
          if (accessFocus == vid) accessFocus = Integer.MIN_VALUE;
          send(AccessibilityEvent.TYPE_VIEW_ACCESSIBILITY_FOCUS_CLEARED, vid);
          return true;
        default:
          if (Build.VERSION.SDK_INT >= 21 && action == AccessibilityNodeInfo.ACTION_SET_TEXT && args != null) {
            CharSequence cs = args.getCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE);
            text = cs == null ? "" : cs.toString();
            ask = A_SET;
          }
      }
      if (ask < 0) return false;
      try { tell(ask, vid, text, num); } catch (Throwable t) { return false; }
      if (ask == A_PRESS && !checkable(nodes[at])) send(AccessibilityEvent.TYPE_VIEW_CLICKED, vid);   // (its click, heard and felt)
      return true;
    }

    @Override
    public AccessibilityNodeInfo findFocus(int kind) {
      if (kind == AccessibilityNodeInfo.FOCUS_ACCESSIBILITY)
        return accessFocus == Integer.MIN_VALUE ? null : createAccessibilityNodeInfo(accessFocus);
      Node[] ns = nodes;
      int f = focus;
      return f > 0 && f < ns.length ? createAccessibilityNodeInfo(ns[f].id) : null;
    }
  }
}
