package org.retro;

import android.app.Activity;
import android.content.Context;
import android.os.Build;
import android.os.Bundle;
import android.os.ResultReceiver;
import android.text.InputType;
import android.text.TextUtils;
import android.view.KeyEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.view.inputmethod.BaseInputConnection;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.ExtractedText;
import android.view.inputmethod.ExtractedTextRequest;
import android.view.inputmethod.InputConnection;
import android.view.inputmethod.InputMethodManager;

/** The keyboard's way in: a view of no size that takes the keyboard's input
 *  connection, so a keyboard works as with any text box -- suggestions,
 *  swipe typing, voice typing, what it composes (shown by the app in its
 *  text box, RetroActivity.nativeCompose) and what it settles on
 *  (RetroActivity.nativeText). Its keys (delete, Enter) go to the app as
 *  keys (RetroActivity.nativeKey).
 *
 *  (0.99.50) And it sees the text round the caret, as in any text box: what the
 *  app last told ("input.around", core.nim's `noteTextAround`), and what the
 *  keyboard did to it since -- so it can put a capital at a sentence's start,
 *  correct the word a tap went to, and offer the next one. */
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
    switch (kind & 15) {
      case 1: out.inputType = InputType.TYPE_CLASS_NUMBER; break;
      case 2: out.inputType = InputType.TYPE_CLASS_NUMBER | InputType.TYPE_NUMBER_FLAG_DECIMAL
                              | InputType.TYPE_NUMBER_FLAG_SIGNED; break;
      case 3: out.inputType = InputType.TYPE_CLASS_PHONE; break;
      case 4: out.inputType = InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS; break;
      case 5: out.inputType = InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_URI; break;
      case 6: out.inputType = InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD; break;
      case 7:
        // (code, a terminal: each letter as it is typed -- what every keyboard does for a password that
        // is shown)
        out.inputType = InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD
                        | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS;
        break;
      default:
        out.inputType = InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_AUTO_CORRECT;
        switch (kind >> 4) {
          case 1: out.inputType |= InputType.TYPE_TEXT_FLAG_CAP_SENTENCES; break;
          case 2: out.inputType |= InputType.TYPE_TEXT_FLAG_CAP_WORDS; break;
          case 3: out.inputType |= InputType.TYPE_TEXT_FLAG_CAP_CHARACTERS; break;
        }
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
    if ((kind & 15) == 6) out.imeOptions |= 0x1000000;   // IME_FLAG_NO_PERSONALIZED_LEARNING
    last = new Connection(this);
    out.initialSelStart = start + composing.length();
    out.initialSelEnd = out.initialSelStart + chosen.length();
    out.initialCapsMode = last.getCursorCapsMode(out.inputType);
    return last;
  }

  // ---- the text round the caret (0.99.50) ------------------------------------------------------

  static String before = "", chosen = "", after = "";   // (as much as the app told: 1,000 letters each way)
  static int start;                                      // (letters before the chosen ones, in the whole text)
  static final int KEEP = 2000;

  /** Told by the app, on its thread: `said` how many of the keyboard's words it had read by then. */
  static void around(final Activity a, final int said, final int from, final String b, final String c,
                     final String e) {
    a.runOnUiThread(new Runnable() {
      public void run() {
        try {
          // (the keyboard said more meanwhile: what is kept here is newer, the app tells again)
          if (said != RetroActivity.nativeSaid()) return;
        } catch (Throwable t) { return; }
        boolean moved = from != start || !b.equals(before);
        before = b;
        chosen = c;
        after = e;
        start = from;
        if (moved && last != null) last.regionBefore = last.regionAfter = 0;
        tell(a);
      }
    });
  }

  /** The keyboard told where the caret is, and the word it composes or took up. */
  static void tell(Context a) {
    if (view == null || !view.hasFocus()) return;
    InputMethodManager imm = (InputMethodManager) a.getSystemService(Context.INPUT_METHOD_SERVICE);
    if (imm == null) return;
    int at = start + view.composing.length();
    int from = -1, to = -1;
    if (view.composing.length() > 0) { from = start; to = at; }
    else if (last != null && last.regionBefore + last.regionAfter > 0) {
      from = start - last.regionBefore;
      to = start + last.regionAfter;
    }
    imm.updateSelection(view, at, at + chosen.length(), from, to);
  }

  /** `n` letters of `s` from its end (or its start), no pair cut in two. */
  static String cut(String s, int n, boolean fromEnd) {
    if (n <= 0) return "";
    if (n >= s.length()) return s;
    if (fromEnd) {
      int i = s.length() - n;
      if (Character.isLowSurrogate(s.charAt(i))) i++;
      return s.substring(i);
    }
    if (Character.isHighSurrogate(s.charAt(n - 1))) n--;
    return s.substring(0, n);
  }

  /** (the connection the keyboard took last: null while none has) */
  static Connection last;

  /** "input.sendKey" (0.99.3): the key `args[0]` (a key code) pressed and let go through the
   *  connection the keyboard has, as a soft keyboard that sends keys does -- tests/android's
   *  device check types a digit so. "1" sent, "0" no keyboard connected. */
  public static String call(Activity a, String what, String[] args) {
    if (what.equals("around") && args.length > 4) {
      around(a, Integer.parseInt(args[0]), Integer.parseInt(args[1]), args[2].replace('\u0001', '\t'),
             args[3].replace('\u0001', '\t'), args[4].replace('\u0001', '\t'));
      return "1";
    }
    if (what.equals("drop")) {
      // (0.99.59) What the keyboard composed is not settled into the box any more, whatever comes: its text was set by
      // the app. "reset" follows, once the keyboard was told what is there now
      a.runOnUiThread(new Runnable() {
        public void run() {
          if (view == null) return;
          view.composing = "";
          if (last != null) last.regionBefore = last.regionAfter = 0;
        }
      });
      return "1";
    }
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

  /** (0.99.53, Qaws') The app goes away -- the home screen, another app, the system may end it there --: the word the
   *  keyboard still composes is settled into its box now, or it is lost with the app (on the UI thread). */
  static void settle(Activity a) {
    if (view == null || last == null || view.composing.length() == 0) return;
    last.finishComposingText();
    InputMethodManager imm = (InputMethodManager) a.getSystemService(Context.INPUT_METHOD_SERVICE);
    if (imm != null) imm.restartInput(view);       // (it no longer composes that word when one comes back)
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

    // (0.99.50: the letters round the caret the keyboard took up to correct -- `setComposingRegion`: a
    // word a tap went to --; they stay in the app's text until it puts others in their place)
    int regionBefore, regionAfter;

    /** `s` put in at the caret, as far as this side knows. */
    void typed(String s) {
      before = cut(before + s, KEEP, true);
      chosen = "";
      start += s.length();
    }

    /** The word taken up goes: others come in its place. */
    void dropRegion() {
      int b = regionBefore, e = regionAfter;
      regionBefore = regionAfter = 0;
      if (b + e > 0) deleteSurroundingText(b, e);
    }

    @Override
    public boolean commitText(CharSequence text, int cursor) {
      settled = true;
      dropRegion();
      composing = "";
      try {
        RetroActivity.nativeCompose("", 0);
        if (text != null && text.length() > 0) typeText(text.toString());
      } catch (Throwable t) { return false; }
      if (text != null) typed(text.toString());
      tell(getContext());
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
      settled = true;
      dropRegion();
      composing = text == null ? "" : text.toString();
      try { RetroActivity.nativeCompose(composing, composing.length()); } catch (Throwable t) { return false; }
      tell(getContext());
      return true;
    }

    @Override
    public boolean setComposingRegion(int from, int to) {
      if (composing.length() > 0) finishComposingText();
      int lo = Math.min(from, to), hi = Math.max(from, to);
      regionBefore = regionAfter = 0;
      if (chosen.length() > 0 || lo > start || hi < start || start - lo > before.length() || hi - start > after.length())
        return lo == hi;
      regionBefore = start - lo;
      regionAfter = hi - start;
      tell(getContext());
      return true;
    }

    @Override
    public boolean finishComposingText() {
      // (what it composed is settled as it is; a word it took up stays as it was)
      regionBefore = regionAfter = 0;
      String s = composing;
      composing = "";
      try {
        RetroActivity.nativeCompose("", 0);
        if (s.length() > 0) typeText(s);
      } catch (Throwable t) { return false; }
      if (s.length() > 0) typed(s);
      return true;
    }

    @Override
    public boolean deleteSurroundingText(int nBefore, int nAfter) {
      // (0.99.50: as many Backspaces as there are characters in those letters -- an emoji is two of the
      // keyboard's letters, and one Backspace: the one before it went too)
      String gone = cut(before, nBefore, true), next = cut(after, nAfter, false);
      int keysBack = nBefore <= before.length() ? gone.codePointCount(0, gone.length()) : nBefore;
      int keysOn = nAfter <= after.length() ? marksIn(next) : nAfter;
      try {
        for (int i = 0; i < Math.min(keysBack, 200); i++) {
          RetroActivity.nativeKey(KeyEvent.KEYCODE_DEL, true);
          RetroActivity.nativeKey(KeyEvent.KEYCODE_DEL, false);
        }
        for (int i = 0; i < Math.min(keysOn, 200); i++) {
          RetroActivity.nativeKey(KeyEvent.KEYCODE_FORWARD_DEL, true);
          RetroActivity.nativeKey(KeyEvent.KEYCODE_FORWARD_DEL, false);
        }
      } catch (Throwable t) { return false; }
      before = before.substring(0, before.length() - gone.length());
      start = Math.max(0, start - gone.length());
      after = after.substring(next.length());
      return true;
    }

    @Override
    public boolean deleteSurroundingTextInCodePoints(int nBefore, int nAfter) {
      int b = before.length(), e = 0;
      for (int i = 0; i < nBefore && b > 0; i++) b = before.offsetByCodePoints(b, -1);
      for (int i = 0; i < nAfter && e < after.length(); i++) e = after.offsetByCodePoints(e, 1);
      return deleteSurroundingText(before.length() - b, e);
    }

    /** The characters in `s` as the Delete key takes them: a letter with its marks one. */
    int marksIn(String s) {
      int n = 0;
      for (int i = 0; i < s.length(); ) {
        int c = s.codePointAt(i);
        int t = Character.getType(c);
        if (n == 0 || t != Character.NON_SPACING_MARK && t != Character.ENCLOSING_MARK
            && t != Character.COMBINING_SPACING_MARK) n++;
        i += Character.charCount(c);
      }
      return n;
    }

    @Override
    public boolean sendKeyEvent(KeyEvent e) {
      if (e.getAction() != KeyEvent.ACTION_DOWN && e.getAction() != KeyEvent.ACTION_UP) return false;
      try {
        RetroActivity.nativeKey(e.getKeyCode(), e.getAction() == KeyEvent.ACTION_DOWN);
        if (e.getAction() == KeyEvent.ACTION_DOWN && e.getKeyCode() == KeyEvent.KEYCODE_DEL) {
          // (as far as this side knows, until the app tells)
          if (chosen.length() > 0) chosen = "";
          else if (before.length() > 0) {
            int i = before.offsetByCodePoints(before.length(), -1);
            start = Math.max(0, start - (before.length() - i));
            before = before.substring(0, i);
          }
        }
        // (0.99.3: a keyboard that sends a digit -- or any character -- as a key: its character
        // typed too, as the keyboards that commit it as text do; Enter, Tab and the like stay keys)
        if (e.getAction() == KeyEvent.ACTION_DOWN) {
          int c = e.getUnicodeChar();
          if (c >= 32 && c != 127) {
            String s = new String(Character.toChars(c));
            RetroActivity.nativeText(s);
            typed(s);
          }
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

    // (0.99.50, Naqra's 4: these said "" -- no keyboard could see the text of an app of the kit's)

    @Override
    public CharSequence getTextBeforeCursor(int n, int flags) { return cut(before + composing, n, true); }

    @Override
    public CharSequence getTextAfterCursor(int n, int flags) { return cut(after, n, false); }

    @Override
    public CharSequence getSelectedText(int flags) { return chosen.length() > 0 ? chosen : null; }

    @Override
    public int getCursorCapsMode(int modes) {
      String s = before + composing;
      return TextUtils.getCapsMode(s, s.length(), modes);
    }

    @Override
    public ExtractedText getExtractedText(ExtractedTextRequest request, int flags) {
      ExtractedText t = new ExtractedText();
      t.text = before + composing + chosen + after;
      t.startOffset = Math.max(0, start - before.length());
      t.partialStartOffset = -1;
      t.partialEndOffset = -1;
      t.selectionStart = before.length() + composing.length();
      t.selectionEnd = t.selectionStart + chosen.length();
      return t;
    }
  }

  static RetroInput view;

  // (0.99.59) The keyboard asked for and not up yet: Android passes over an ask made before the window has the
  // focus -- a field focused as the app starts --, or before the view is the one written in. Asked again
  // as the focus comes, and a few times after; once up, or hidden again, no more: what the user puts
  // away stays away.
  private static boolean pending;

  private static void bring(final int left) {
    if (!pending || view == null) return;
    final RetroInput v = view;
    InputMethodManager imm = (InputMethodManager) v.getContext().getSystemService(Context.INPUT_METHOD_SERVICE);
    if (imm == null) return;
    if (imm.showSoftInput(v, 0, new Answer(asked)) && v.hasWindowFocus()) {
      pending = false;
      look(asked, 3);
      return;
    }
    if (left > 0) v.postDelayed(new Runnable() { public void run() { bring(left - 1); } }, 80);
  }

  // (0.99.61) A yes is not yet a keyboard: Android loses an ask while the keyboard's own service is only
  // coming -- it was just chosen, or ended meanwhile: "Ignoring onBind" --, says yes all the same, and the field had
  // none until it was left and opened again. So it is looked, a few times after a yes, whether one is on
  // the screen (or has written, or said it stays away: a computer's keys are there); where none is, it is asked
  // for anew. Seen once, no more: what the user puts away stays away.
  private static int asked;                    // (which ask: an older one's look is nothing)
  private static volatile boolean settled;     // (it came, or will not)

  /** What the keyboard says to an ask. Before Android 11 that alone tells whether it is on the screen. */
  private static final class Answer extends ResultReceiver {
    private final int to;
    Answer(int to) { super(null); this.to = to; }
    @Override
    protected void onReceiveResult(int code, Bundle more) {
      if (Build.VERSION.SDK_INT < 30 && to == asked) settled = true;
    }
  }

  private static boolean onScreen(View v) {
    if (Build.VERSION.SDK_INT < 30) return false;
    WindowInsets in = v.getRootWindowInsets();
    return in != null && in.isVisible(WindowInsets.Type.ime());
  }

  /** The window's insets changed: is the keyboard among them. */
  static void insetsCame(View v) {
    if (!settled && view != null && !pending && onScreen(v)) settled = true;
  }

  private static void look(final int ask, final int times) {
    view.postDelayed(new Runnable() {
      public void run() {
        RetroInput v = view;
        if (ask != asked || settled || v == null) return;
        if (onScreen(v)) { settled = true; return; }
        if (!v.hasWindowFocus()) { pending = true; return; }       // (asked again as the focus comes back)
        InputMethodManager imm = (InputMethodManager) v.getContext().getSystemService(Context.INPUT_METHOD_SERVICE);
        if (imm == null) return;
        if (v.composing.length() == 0) imm.restartInput(v);
        imm.showSoftInput(v, 0, new Answer(ask));
        if (times > 1) look(ask, times - 1);
      }
    }, 700);
  }

  @Override
  public void onWindowFocusChanged(boolean has) {
    super.onWindowFocusChanged(has);
    if (has && pending) bring(12);
  }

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
      pending = true;
      asked++;
      settled = false;
      bring(12);
    } else {
      pending = false;
      asked++;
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
