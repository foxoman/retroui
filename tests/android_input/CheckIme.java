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
    System.out.println("android keyboard tests passed (" + passed + ")");
  }
}
