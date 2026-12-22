package org.retro;

import android.app.Activity;
import android.content.Context;
import android.text.InputType;
import android.view.KeyEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.inputmethod.BaseInputConnection;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import android.view.inputmethod.InputMethodManager;

/** The keyboard's way in: a view of no size that takes the keyboard's input
 *  connection, so a keyboard works as with any text box -- suggestions,
 *  swipe typing, voice typing, what it composes (shown by the app in its
 *  text box, RetroActivity.nativeCompose) and what it settles on
 *  (RetroActivity.nativeText). Its keys (delete, Enter) go to the app as
 *  keys (RetroActivity.nativeKey). */
public class RetroInput extends View {
  String composing = "";
  static int kind, enter;     // the keyboard the field wants, its Enter key (setKind)

  RetroInput(Context c) {
    super(c);
    setFocusable(true);
    setFocusableInTouchMode(true);
  }

  @Override
  public boolean onCheckIsTextEditor() { return true; }

  @Override
  public InputConnection onCreateInputConnection(EditorInfo out) {
    switch (kind) {
      case 1: out.inputType = InputType.TYPE_CLASS_NUMBER; break;
      case 2: out.inputType = InputType.TYPE_CLASS_NUMBER | InputType.TYPE_NUMBER_FLAG_DECIMAL
                              | InputType.TYPE_NUMBER_FLAG_SIGNED; break;
      case 3: out.inputType = InputType.TYPE_CLASS_PHONE; break;
      case 4: out.inputType = InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS; break;
      case 5: out.inputType = InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_URI; break;
      case 6: out.inputType = InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD; break;
      default: out.inputType = InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_AUTO_CORRECT;
    }
    int action;
    switch (enter) {
      case 1: action = EditorInfo.IME_ACTION_NEXT; break;
      case 2: action = EditorInfo.IME_ACTION_DONE; break;
      case 3: action = EditorInfo.IME_ACTION_SEARCH; break;
      case 4: action = EditorInfo.IME_ACTION_GO; break;
      case 5: action = EditorInfo.IME_ACTION_SEND; break;   // (0.99.43)
      default: action = EditorInfo.IME_ACTION_NONE;
    }
    out.imeOptions = EditorInfo.IME_FLAG_NO_FULLSCREEN | EditorInfo.IME_FLAG_NO_EXTRACT_UI | action;
    if (kind == 6) out.imeOptions |= 0x1000000;   // IME_FLAG_NO_PERSONALIZED_LEARNING
    last = new Connection(this);
    return last;
  }

  /** (the connection the keyboard took last: null while none has) */
  static Connection last;

  /** "input.sendKey" (0.99.3): the key `args[0]` (a key code) pressed and let go through the
   *  connection the keyboard has, as a soft keyboard that sends keys does -- tests/android's
   *  device check types a digit so. "1" sent, "0" no keyboard connected. */
  public static String call(Activity a, String what, String[] args) {
    if (what.equals("reset")) {
      // (0.99.44) The box's text was set by the app: what the keyboard composed is dropped, not
      // settled into it as the keys go, and the keyboard starts again on it
      final Activity act = a;
      a.runOnUiThread(new Runnable() {
        public void run() {
          if (view == null) return;
          view.composing = "";
          if (!view.hasFocus()) return;
          InputMethodManager imm = (InputMethodManager) act.getSystemService(Context.INPUT_METHOD_SERVICE);
          if (imm != null) imm.restartInput(view);
        }
      });
      return "1";
    }
    if (what.equals("sendKey") && args.length > 0) {
      Connection c = last;
      if (c == null) return "0";
      int code = Integer.parseInt(args[0]);
      c.sendKeyEvent(new KeyEvent(KeyEvent.ACTION_DOWN, code));
      c.sendKeyEvent(new KeyEvent(KeyEvent.ACTION_UP, code));
      return "1";
    }
    return null;
  }

  /** The keyboard the field wants now: shown so from now on (on the UI thread). */
  static void setKind(Activity a, int k, int e) {
    if (k == kind && e == enter) return;
    kind = k;
    enter = e;
    if (view == null || !view.hasFocus()) return;
    InputMethodManager imm = (InputMethodManager) a.getSystemService(Context.INPUT_METHOD_SERVICE);
    if (imm != null) imm.restartInput(view);
  }

  final class Connection extends BaseInputConnection {
    Connection(View v) { super(v, false); }

    @Override
    public boolean commitText(CharSequence text, int cursor) {
      composing = "";
      try {
        RetroActivity.nativeCompose("", 0);
        if (text != null && text.length() > 0) typeText(text.toString());
      } catch (Throwable t) { return false; }
      return true;
    }

    /** (0.99.42) Text typed, its new lines as the Enter key -- Next's field as Tab --, as iOS's
     *  return key: a keyboard that commits "\n" for Enter (Huawei's, others) had it dropped by a
     *  one-line box, and an address typed in Retro Navigator was never gone to. */
    void typeText(String s) {
      int from = 0;
      for (int i = 0; i < s.length(); i++) {
        char c = s.charAt(i);
        if (c != '\n' && c != '\r') continue;
        if (i > from) RetroActivity.nativeText(s.substring(from, i));
        from = i + 1;
        if (c == '\r' && i + 1 < s.length() && s.charAt(i + 1) == '\n') { i++; from = i + 1; }
        int code = enter == 1 ? KeyEvent.KEYCODE_TAB : KeyEvent.KEYCODE_ENTER;
        RetroActivity.nativeKey(code, true);
        RetroActivity.nativeKey(code, false);
      }
      if (from < s.length()) RetroActivity.nativeText(s.substring(from));
    }

    @Override
    public boolean setComposingText(CharSequence text, int cursor) {
      composing = text == null ? "" : text.toString();
      try { RetroActivity.nativeCompose(composing, composing.length()); } catch (Throwable t) { return false; }
      return true;
    }

    @Override
    public boolean finishComposingText() {
      // (what it composed is settled as it is)
      String s = composing;
      composing = "";
      try {
        RetroActivity.nativeCompose("", 0);
        if (s.length() > 0) typeText(s);
      } catch (Throwable t) { return false; }
      return true;
    }

    @Override
    public boolean deleteSurroundingText(int before, int after) {
      try {
        for (int i = 0; i < before; i++) {
          RetroActivity.nativeKey(KeyEvent.KEYCODE_DEL, true);
          RetroActivity.nativeKey(KeyEvent.KEYCODE_DEL, false);
        }
        for (int i = 0; i < after; i++) {
          RetroActivity.nativeKey(KeyEvent.KEYCODE_FORWARD_DEL, true);
          RetroActivity.nativeKey(KeyEvent.KEYCODE_FORWARD_DEL, false);
        }
      } catch (Throwable t) { return false; }
      return true;
    }

    @Override
    public boolean sendKeyEvent(KeyEvent e) {
      if (e.getAction() != KeyEvent.ACTION_DOWN && e.getAction() != KeyEvent.ACTION_UP) return false;
      try {
        RetroActivity.nativeKey(e.getKeyCode(), e.getAction() == KeyEvent.ACTION_DOWN);
        // (0.99.3: a keyboard that sends a digit -- or any character -- as a key: its character
        // typed too, as the keyboards that commit it as text do; Enter, Tab and the like stay keys)
        if (e.getAction() == KeyEvent.ACTION_DOWN) {
          int c = e.getUnicodeChar();
          if (c >= 32 && c != 127) RetroActivity.nativeText(new String(Character.toChars(c)));
        }
      } catch (Throwable t) { return false; }
      return true;
    }

    /** The keyboard's action key (Next, Done, Search, Go): Next as Tab -- the next field --,
     *  the others as Enter. */
    @Override
    public boolean performEditorAction(int action) {
      int code = action == EditorInfo.IME_ACTION_NEXT ? KeyEvent.KEYCODE_TAB : KeyEvent.KEYCODE_ENTER;
      // (0.99.42: what is still composed settled first -- a keyboard that sends Go without it
      // went to the address without its last word)
      if (composing.length() > 0) finishComposingText();
      try {
        RetroActivity.nativeKey(code, true);
        RetroActivity.nativeKey(code, false);
      } catch (Throwable t) { return false; }
      return true;
    }

    @Override
    public CharSequence getTextBeforeCursor(int n, int flags) { return ""; }

    @Override
    public CharSequence getTextAfterCursor(int n, int flags) { return ""; }
  }

  static RetroInput view;

  /** Show or hide the keyboard (on the UI thread). */
  static void show(Activity a, boolean on) {
    InputMethodManager imm = (InputMethodManager) a.getSystemService(Context.INPUT_METHOD_SERVICE);
    if (imm == null) return;
    if (view == null) {
      view = new RetroInput(a);
      a.addContentView(view, new ViewGroup.LayoutParams(1, 1));
    }
    if (on) {
      view.requestFocus();
      imm.restartInput(view);
      imm.showSoftInput(view, 0);
    } else {
      if (view.composing.length() > 0) {
        // (what was being composed stays: settled)
        String s = view.composing;
        view.composing = "";
        try {
          RetroActivity.nativeCompose("", 0);
          RetroActivity.nativeText(s);
        } catch (Throwable t) { }
      }
      imm.hideSoftInputFromWindow(view.getWindowToken(), 0);
      view.clearFocus();
    }
  }
}
