package org.retro;

import android.app.Activity;
import android.text.InputType;
import android.view.MotionEvent;
import android.view.SurfaceHolder;
import android.view.View;
import android.view.inputmethod.BaseInputConnection;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodInfo;
import android.view.inputmethod.InputMethodManager;

/** (0.99.50) tools/android/RetroIme.java -- an app that is a keyboard -- against a made-up Android: the field
 *  it is given, its fingers, what it does to the field. Run with run.sh.
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net */
public class CheckIme {
  static int passed;
  static void check(boolean ok, String what, Object was) {
    if (!ok) {
      System.out.println("FAIL: " + what + "  [" + was + "]");
      System.exit(1);
    }
    passed++;
    System.out.println("ok  : " + what);
  }

  /** A field, and what was done to it. */
  static class Field extends BaseInputConnection {
    final StringBuilder did = new StringBuilder();
    Field() { super(null, false); }
    @Override public boolean commitText(CharSequence t, int c) { did.append("commit[" + t + "] "); return true; }
    @Override public boolean setComposingText(CharSequence t, int c) { did.append("compose[" + t + "] "); return true; }
    @Override public boolean deleteSurroundingText(int b, int a) { did.append("delete " + b + "," + a + " "); return true; }
    @Override public boolean performEditorAction(int a) { did.append("action " + a + " "); return true; }
    @Override public CharSequence getTextBeforeCursor(int n, int f) { return "before " + n; }
    @Override public int getCursorCapsMode(int m) { return m & 0x4000; }
    String take() { String s = did.toString(); did.setLength(0); return s; }
  }

  static String ask(RetroIme k, String what, String arg) {
    byte[] b = k.uirelaysCall("ime." + what, arg);
    try { return b == null ? null : new String(b, "UTF-8"); } catch (Exception e) { return null; }
  }

  public static void main(String[] args) {
    RetroIme.loaded = true;                              // (no library here: Natives in its place)
    RetroIme k = new RetroIme();
    k.onCreate();
    String s = Natives.take();
    check(s.contains("start") && s.contains("/data/keys 34"), "the service starts the program", s);
    RetroIme.Pane v = (RetroIme.Pane) k.onCreateInputView();
    v.measure(720, 0);
    check(v.w == 720 && v.h == 576, "a third of the screen high", v.h);
    ask(k, "height", "200\t100");
    v.measure(720, 0);
    check(v.h == 400, "... or as high as the program asks", v.h);
    SurfaceHolder h = v.getHolder();
    k.surfaceCreated(h);
    RetroIme.Pane v2 = (RetroIme.Pane) k.onCreateInputView();      // (the phone turned: a view again, the old one gone after)
    k.surfaceCreated(v2.getHolder());
    k.surfaceDestroyed(h);
    s = Natives.take();
    check(!s.contains("window null") && s.trim().endsWith("window " + v2.getHolder().getSurface()), "a turned phone's new window stays", s);
    k.surfaceDestroyed(v2.getHolder());
    check(Natives.take().contains("window null"), "... and goes when it goes", "");

    // the field
    Field f = new Field();
    k.in = f;
    EditorInfo e = new EditorInfo();
    e.inputType = InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_MULTI_LINE | InputType.TYPE_TEXT_FLAG_CAP_SENTENCES;
    e.imeOptions = EditorInfo.IME_ACTION_SEND;
    e.hintText = "Say\tsomething";
    e.initialSelStart = 3;
    e.initialSelEnd = 5;
    ask(k, "heard", "");
    k.onStartInputView(e, false);
    k.onUpdateSelection(0, 0, 4, 4, -1, -1);
    s = ask(k, "heard", "");
    check(s.equals("field\t0\t5\t2\t33\t3\t5\torg.chat\tSay something\u0001caret\t4\t4"), "the field and the caret told", s);
    check(ask(k, "heard", "").equals(""), "... once", "");
    ask(k, "enter", "");
    check(f.take().equals("action " + EditorInfo.IME_ACTION_SEND + " "), "Enter sends where the field says Send", "");
    e.imeOptions |= EditorInfo.IME_FLAG_NO_ENTER_ACTION;
    ask(k, "enter", "");
    check(f.take().equals("") && k.keys.toString().equals("66 "), "... and is a new line where it says so", k.keys);
    ask(k, "commit", "a\tb");
    ask(k, "replace", "3\t0\tthe");
    ask(k, "compose", "wor");
    check(f.take().equals("commit[a\tb] delete 3,0 commit[the] compose[wor] "), "text written, a word replaced, one composed", "");
    k.keys.setLength(0);
    ask(k, "key", "67\t3");
    check(k.keys.toString().equals("67 67 67 "), "three Backspaces", k.keys);
    check(ask(k, "before", "20").equals("before 20") && ask(k, "caps", "").equals("1"), "the text before the caret, a capital next", "");
    e.inputType = InputType.TYPE_CLASS_NUMBER | InputType.TYPE_NUMBER_VARIATION_PASSWORD;
    e.imeOptions = 0x1000000;
    k.onStartInputView(e, true);
    s = ask(k, "heard", "");
    check(s.startsWith("field\t1\t0\t1\t54\t"), "a PIN: digits, secret, nothing learned, the same field again", s);
    check(RetroIme.kindOf(0) == 7 && RetroIme.kindOf(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_URI) == 5
          && RetroIme.kindOf(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_WEB_EMAIL_ADDRESS) == 4
          && RetroIme.kindOf(InputType.TYPE_CLASS_PHONE) == 3, "a terminal, an address, a mail address, a phone number", "");

    // two thumbs: the second one down lets the first key go, before it
    ask(k, "heard", "");
    Natives.take();
    v.onTouchEvent(new MotionEvent(MotionEvent.ACTION_DOWN, 0, 0, 10, 20));
    v.onTouchEvent(new MotionEvent(MotionEvent.ACTION_POINTER_DOWN, 1, 0, 11, 20, 1, 200, 30));
    for (int i = 0; i < 40; i++) v.onTouchEvent(new MotionEvent(MotionEvent.ACTION_MOVE, 0, 0, 12, 20, 1, 200 + i, 30));
    v.onTouchEvent(new MotionEvent(MotionEvent.ACTION_POINTER_UP, 0, 0, 12, 20, 1, 239, 30));
    v.onTouchEvent(new MotionEvent(MotionEvent.ACTION_UP, 0, 1, 239, 30));
    s = Natives.take().replaceAll("nativeWake\n", "").replaceAll("nativeTouch 1 [0-9]+ 30\n", "");
    check(s.equals("nativeTouch 0 10 20\nnativeTouch 2 11 20\nnativeTouch 0 200 30\nnativeTouch 2 239 30\n"),
          "the pointer: one key let go as the next is pressed", s);
    s = ask(k, "heard", "").replace('\u0001', '|').replace('\t', ' ');
    check(s.equals("finger 0 0 10 20 77|finger 0 1 200 30 77|finger 1 0 12 20 77|finger 1 1 239 30 77|finger 2 0 12 20 77|finger 2 1 239 30 77"),
          "each finger, its moves the last place alone", s);
    v.onTouchEvent(new MotionEvent(MotionEvent.ACTION_DOWN, 0, 0, 10, 20));
    v.onTouchEvent(new MotionEvent(MotionEvent.ACTION_CANCEL, 0, 0, 10, 20));
    check(Natives.take().contains("nativeTouch 3 0 0"), "a system gesture lets all go", "");

    // the rest, and the app's own side
    ask(k, "hide", "");
    ask(k, "app", "");
    check(k.hidden == 2 && k.started.contains("launch"), "put away; the app opened from it", k.hidden);
    check(new String(k.uirelaysCall("native.x", "")).equals("background native.x"), "what is not a keyboard's goes to the kit's own", "");
    Activity a = new Activity();
    InputMethodManager imm = InputMethodManager.one;
    check(RetroIme.call(a, "state", new String[]{""}).equals("0") && RetroIme.call(a, "is", new String[]{""}).equals("0"), "not turned on yet", "");
    imm.enabled.add(new InputMethodInfo("org.retro.keys"));
    check(RetroIme.call(a, "state", new String[]{""}).equals("1"), "turned on", "");
    android.provider.Settings.Secure.now = "org.retro.keys/org.retro.RetroIme";
    check(RetroIme.call(a, "state", new String[]{""}).equals("2"), "in use", "");
    RetroIme.call(a, "list", new String[]{""});
    RetroIme.call(a, "choose", new String[]{""});
    RetroIme.call(a, "tell", new String[]{"settings"});
    check(a.started.contains("list of keyboards") && imm.asked == 1 && a.started.contains("org.retro.keys.RETRO_IME_TOLD settings"),
          "the system's list, its question, words for the keyboard", a.started);
    k.told.onReceive(k, new android.content.Intent("x").putExtra("text", "settings"));
    s = ask(k, "heard", "");
    check(s.endsWith("told\tsettings"), "... which it hears", s);

    // (0.99.54) a box for a person's name: nothing there to correct
    e.inputType = InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PERSON_NAME;
    k.onStartInputView(e, false);
    s = ask(k, "heard", "");
    check(s.startsWith("field\t0\t") && (Integer.parseInt(s.split("\t")[4]) & 64) != 0, "a person's name, said", s);

    // (0.99.51) from one field to the next, and put away
    e.inputType = InputType.TYPE_CLASS_TEXT;
    e.imeOptions = 0;
    k.onStartInputView(e, false);
    ask(k, "heard", "");
    k.onFinishInputView(false);
    k.onStartInputView(e, false);
    android.os.Handler.moment(1000);
    s = ask(k, "heard", "");
    check(s.startsWith("field") && !s.contains("hidden"), "from one box to the next: not put away", s);
    k.onFinishInputView(true);
    check(ask(k, "heard", "").equals(""), "put away: not said at once", "");
    android.os.Handler.moment(100);
    check(ask(k, "heard", "").equals("hidden"), "... but a moment later, once", "");
    android.os.Handler.moment(1000);
    check(ask(k, "heard", "").equals(""), "... and no more", "");

    // the screen changes: the view left as it is (Android 12 on), one without a surface made again
    k.up = true;
    k.view = null;
    k.onStartInputView(e, false);
    ask(k, "heard", "");
    RetroIme.Pane p = (RetroIme.Pane) k.onCreateInputView();
    k.surfaceCreated(p.getHolder());
    int laid = p.laid;
    k.onConfigurationChanged(k.getResources().getConfiguration());
    check(p.laid > laid && ask(k, "heard", "").equals(""), "the screen's density changed: laid out again, the field not told", p.laid);
    android.os.Handler.moment(5000);
    check(k.view == null, "... with its surface there, no other view", "");
    check(k.madeAgain == 0, "... the system not asked to make it again (Android 16 does, whatever `configChanges` says)", k.madeAgain);
    android.os.Build.VERSION.SDK_INT = 30;
    k.onConfigurationChanged(k.getResources().getConfiguration());
    check(k.madeAgain == 1, "Android 11, which leaves none as it is: asked, as ever", k.madeAgain);
    android.os.Build.VERSION.SDK_INT = 34;
    android.os.Handler.moment(5000);
    ask(k, "heard", "");
    k.getResources().getConfiguration().uiMode = 16;
    k.onConfigurationChanged(k.getResources().getConfiguration());
    s = ask(k, "heard", "");
    check(s.startsWith("field\t0\t0\t1\t16\t"), "the phone's light colors: the same field told again", s);
    k.getResources().getConfiguration().uiMode = 32;
    k.onConfigurationChanged(k.getResources().getConfiguration());
    k.surfaceDestroyed(p.getHolder());
    k.onConfigurationChanged(k.getResources().getConfiguration());
    android.os.Handler.moment(650);
    check(k.view != null && k.view != p, "no surface came: the view made again", "");
    k.surfaceCreated(((RetroIme.Pane) k.view).getHolder());
    View again = k.view;
    android.os.Handler.moment(5000);
    check(k.view == again, "... once, when one came with it", "");
    k.surfaceDestroyed(((RetroIme.Pane) again).getHolder());
    int made = 0;
    for (int i = 0; i < 20; i++) {
      android.os.Handler.moment(700);
      if (k.view != again) { made++; again = k.view; }
    }
    check(made <= 3, "... and never more than three times", made);

    // before the phone's first unlock after a restart
    check(ask(k, "open", "").equals("1") && ask(k, "files", "").equals(RetroIme.call(a, "files", new String[]{""})),
          "one folder for the keyboard and its settings page", ask(k, "files", ""));
    int listening = android.content.Context.listening;
    k.onDestroy();
    android.os.UserManager.one.open = false;
    RetroIme q = new RetroIme();
    Natives.take();
    q.onCreate();
    s = Natives.take();
    check(!s.contains("/data/keys") && s.contains("/safe 34") && ask(q, "open", "").equals("0"), "locked: a folder that can be read", s);
    check(ask(q, "files", "").equals(ask(k, "files", "")), "... the common folder the same", "");
    RetroIme.Pane w = (RetroIme.Pane) q.onCreateInputView();
    w.measure(720, 0);
    check(w.h == 400, "its height kept and read there", w.h);
    android.os.UserManager.one.open = true;
    q.opened.onReceive(q, new android.content.Intent("unlocked"));
    s = Natives.take();
    check(s.contains("moved /data/keys") && ask(q, "heard", "").equals("unlocked") && ask(q, "open", "").equals("1"),
          "unlocked: its own folder from now on, the program told", s);
    q.opened.onReceive(q, new android.content.Intent("unlocked"));
    check(!Natives.take().contains("moved"), "... once", "");
    // (0.99.56) a foldable: the fold across the keys, held as a book; over them, held as a laptop
    androidx.window.extensions.Phone phone = androidx.window.extensions.WindowExtensionsProvider.one;
    check(phone.told.containsValue(q), "its window's fold watched", phone.told.size());
    w.w = 1840;
    w.h = 700;
    w.y = 1508;
    Natives.take();
    phone.fold(new androidx.window.extensions.layout.FoldingFeature(new android.graphics.Rect(910, 0, 930, 2208), 2, 2));
    check(Natives.take().contains("nativeWake"), "folded: the keyboard's program woken", "");
    String fold = new String(q.uirelaysCall("fold.info", ""));
    check(fold.equals("2\t2\t910\t0\t20\t700"), "held as a book: the hinge down the keys", fold);
    phone.fold(new androidx.window.extensions.layout.FoldingFeature(new android.graphics.Rect(0, 1104, 1840, 1104), 1, 2));
    fold = new String(q.uirelaysCall("fold.info", ""));
    check(fold.equals(""), "held as a laptop: the fold is over the keys, not across them", fold);
    q.onDestroy();
    check(!phone.told.containsValue(q), "the keyboard gone: watched no more", phone.told.size());
    phone.fold();
    RetroFold.seen = false;
    // (0.99.58) a screen reader: the keys are asked for, a finger that explores them handed on, one pressed is a
    // finger's press -- told to keys that follow the fingers themselves too --, held where it is asked
    RetroIme r = new RetroIme();
    r.pane = r.new Pane(r);
    check(!r.pane.explored(new MotionEvent(9, 0, 0, 5, 5)) && RetroAccess.hovers == 0, "no reader: a hover is nobody's", RetroAccess.hovers);
    check(new String(r.uirelaysCall("access.enabled", "")).equals("1") && RetroAccess.keys == r, "a reader asked for", RetroAccess.asked);
    r.uirelaysCall("access.update", "keys\t-1");
    check(RetroAccess.asked.equals("enabled[] update[keys\t-1] "), "its keys told", RetroAccess.asked);
    RetroAccess.nodes = new Object[2];
    check(r.pane.explored(new MotionEvent(9, 0, 0, 5, 5)) && RetroAccess.hovers == 1, "a finger over the keys handed on", RetroAccess.hovers);
    r.onCreateInputView();
    check(RetroAccess.at == r.pane, "the window made again: its keys read there", RetroAccess.at);
    ask(r, "heard", "");
    Natives.take();
    r.tap(40, 30, false);
    android.os.Handler.moment(20);
    String n = Natives.take();
    check(n.contains("nativeTouch 0 40 30") && n.contains("nativeTouch 2 40 30"), "a key pressed: a finger down and up", n);
    String told = ask(r, "heard", "");
    check(told.startsWith("finger\t0\t31\t40\t30\t") && told.contains("finger\t2\t31\t40\t30\t"), "... told as a finger's", told);
    r.tap(40, 30, true);
    android.os.Handler.moment(600);
    check(!ask(r, "heard", "").contains("finger\t2"), "a key held: still down after 0.6 s", "");
    android.os.Handler.moment(100);
    check(ask(r, "heard", "").contains("finger\t2"), "... and lifted", "");
    RetroAccess.keys = null;
    RetroAccess.nodes = new Object[0];
    System.out.println("android keyboard tests passed (" + passed + ")");
  }
}
