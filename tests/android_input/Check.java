package org.retro;

import android.text.InputType;
import android.view.KeyEvent;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.ExtractedText;
import android.view.inputmethod.InputMethodManager;

/** (0.99.50) tools/android/RetroInput.java against a made-up Android (fake/): what a keyboard sees of a
 *  box's text, and what it does to it. Run with run.sh.
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net */
public class Check {
  static int passed;
  static void check(boolean ok, String what) {
    if (!ok) {
      System.out.println("FAIL: " + what + "  [" + RetroActivity.box + "] caret " + RetroActivity.caret + " composing ["
                         + RetroActivity.composing + "]");
      System.exit(1);
    }
    passed++;
    System.out.println("ok  : " + what);
  }

  public static void main(String[] args) {
    RetroActivity app = new RetroActivity();
    InputMethodManager imm = InputMethodManager.one;
    StringBuilder box = RetroActivity.box;
    RetroInput.show(app, true);
    RetroInput.setKind(app, 0 | 1 << 4, 0);
    box.append("Hello.");
    RetroActivity.caret = RetroActivity.anchor = 6;
    RetroActivity.tell(app, 0);
    EditorInfo out = new EditorInfo();
    RetroInput.Connection c = (RetroInput.Connection) RetroInput.view.onCreateInputConnection(out);
    check((out.inputType & InputType.TYPE_TEXT_FLAG_CAP_SENTENCES) != 0 && out.initialSelStart == 6 && out.initialCapsMode == 0,
          "a box for writing: capitals at a sentence's start asked for, its caret told");
    check(c.getTextBeforeCursor(50, 0).equals("Hello.") && c.getTextAfterCursor(50, 0).equals("")
          && c.getTextBeforeCursor(3, 0).equals("lo."), "the text before the caret and after it seen");

    // typed a word at a time, each composed first
    c.commitText(" ", 1);
    check(c.getTextBeforeCursor(50, 0).equals("Hello. ")
          && c.getCursorCapsMode(InputType.TYPE_TEXT_FLAG_CAP_SENTENCES) != 0,
          "a space after a full stop: a capital next, before the app has even read it");
    for (String s : new String[]{"H", "Ho", "How"}) c.setComposingText(s, 1);
    check(c.getTextBeforeCursor(50, 0).equals("Hello. How") && imm.selStart == 10 && imm.from == 7 && imm.to == 10,
          "the word being composed seen, its place told");
    RetroActivity.frame(app);
    check(box.toString().equals("Hello. ") && RetroActivity.composing.equals("How") && c.getTextBeforeCursor(50, 0).equals("Hello. How")
          && imm.selStart == 10, "... after the app's frame too");
    c.commitText("How", 1);
    c.commitText(" ", 1);
    c.setComposingText("aer", 1);
    c.commitText("are", 1);                           // (put right)
    RetroActivity.frame(app);
    check(box.toString().equals("Hello. How are") && c.getTextBeforeCursor(99, 0).equals("Hello. How are") && imm.selStart == 14,
          "a word put right as it is typed");

    // what the app had not read yet is not lost to what it tells late
    int read = RetroActivity.said;
    c.commitText(" you", 1);
    RetroActivity.tell(app, read);
    check(c.getTextBeforeCursor(99, 0).equals("Hello. How are you"), "what the app tells late does not undo what was typed since");
    RetroActivity.frame(app);

    // a tap in a word: the keyboard takes it up and puts another in its place
    RetroActivity.caret = RetroActivity.anchor = 12;                  // (How a|re)
    RetroActivity.frame(app);
    check(c.getTextBeforeCursor(99, 0).equals("Hello. How a") && c.getTextAfterCursor(99, 0).equals("re you") && imm.selStart == 12,
          "a tap elsewhere told of");
    c.setComposingRegion(11, 14);
    check(imm.from == 11 && imm.to == 14, "the word tapped taken up");
    RetroActivity.frame(app);
    check(box.toString().equals("Hello. How are you"), "... it stays in the text meanwhile");
    c.setComposingText("were", 1);
    c.commitText("were", 1);
    RetroActivity.frame(app);
    check(box.toString().equals("Hello. How were you") && RetroActivity.caret == 15, "... and another comes in its place");
    c.setComposingRegion(11, 15);
    c.finishComposingText();
    RetroActivity.frame(app);
    check(box.toString().equals("Hello. How were you"), "a word taken up and let go: the text as it was");

    // taken back: an emoji is two letters to the keyboard and one Backspace to the box
    RetroActivity.caret = RetroActivity.anchor = box.length();
    RetroActivity.frame(app);
    c.commitText(" \uD83D\uDE00\uD83D\uDE00", 1);
    c.deleteSurroundingText(2, 0);
    RetroActivity.frame(app);
    check(box.toString().equals("Hello. How were you \uD83D\uDE00"), "one emoji taken back, not two");
    c.deleteSurroundingTextInCodePoints(2, 0);
    RetroActivity.frame(app);
    check(box.toString().equals("Hello. How were you"), "an emoji and a space taken back, counted in characters");

    // chosen words, a tab in the text, a key that is a digit
    RetroActivity.anchor = 0;
    RetroActivity.caret = 5;
    RetroActivity.frame(app);
    check("Hello".equals(c.getSelectedText(0).toString()) && imm.selStart == 0 && imm.selEnd == 5, "what is chosen seen");
    ExtractedText e = c.getExtractedText(null, 0);
    check(e.text.toString().equals("Hello. How were you") && e.selectionStart == 0 && e.selectionEnd == 5, "all of it asked for");
    c.commitText("a\tb", 1);
    RetroActivity.frame(app);
    c.sendKeyEvent(new KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_5));
    c.sendKeyEvent(new KeyEvent(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_5));
    check(c.getSelectedText(0) == null && c.getTextBeforeCursor(9, 0).toString().endsWith("b5"), "a digit sent as a key seen at once");
    RetroActivity.frame(app);

    // the app sets the box: what was being composed is dropped
    c.setComposingText("xyz", 1);
    RetroInput.call(app, "reset", new String[]{""});
    check(c.getTextBeforeCursor(9, 0).toString().endsWith("5"), "the app settled the word itself: the keyboard's part of it dropped");

    // (0.99.53) the app goes away with a word composed: it is settled into the box, and not composed any more
    int had = box.length();
    c.setComposingText("soon", 1);
    RetroInput.settle(app);
    RetroActivity.frame(app);
    check(box.toString().contains("soon") && box.length() == had + 4 && RetroActivity.composing.length() == 0,
          "sent away with a word composed: it stays in the box");
    RetroInput.settle(app);
    RetroActivity.frame(app);
    check(box.length() == had + 4, "... once");

    // the kinds
    RetroInput.setKind(app, 6, 0);
    RetroInput.view.onCreateInputConnection(out = new EditorInfo());
    check((out.inputType & 0xF0) == InputType.TYPE_TEXT_VARIATION_PASSWORD && (out.imeOptions & 0x1000000) != 0, "a password's");
    RetroInput.setKind(app, 7, 0);
    RetroInput.view.onCreateInputConnection(out = new EditorInfo());
    check((out.inputType & InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS) != 0, "code's: letters as typed");
    RetroInput.setKind(app, 0 | 2 << 4, 1);
    RetroInput.view.onCreateInputConnection(out = new EditorInfo());
    check((out.inputType & InputType.TYPE_TEXT_FLAG_CAP_WORDS) != 0, "a name's: a capital at each word");

    // (0.99.59) the keyboard asked for before the window has the focus: it comes with the focus; put away, it stays away
    RetroInput.show(app, false);
    android.view.View.later.clear();
    android.view.View.windowFocus = false;
    int came = imm.shows;
    RetroInput.show(app, true);
    check(imm.shows == came, "asked for too early: Android passes over it");
    while (android.view.View.later.size() > 0) android.view.View.later.poll().run();
    check(imm.shows == came, "... however often");
    android.view.View.windowFocus = true;
    RetroInput.view.onWindowFocusChanged(true);
    check(imm.shows == came + 1, "the window has the focus: it comes");
    RetroInput.view.onWindowFocusChanged(true);
    while (android.view.View.later.size() > 0) android.view.View.later.poll().run();
    check(imm.shows == came + 1, "... once");
    RetroInput.show(app, false);
    imm.refuses = true;
    RetroInput.show(app, true);
    imm.refuses = false;
    android.view.View.later.poll().run();
    check(imm.shows == came + 2, "refused for a moment, asked again a moment later");
    imm.refuses = true;
    RetroInput.show(app, true);
    RetroInput.show(app, false);
    imm.refuses = false;
    while (android.view.View.later.size() > 0) android.view.View.later.poll().run();
    RetroInput.view.onWindowFocusChanged(true);
    check(imm.shows == came + 2, "hidden meanwhile: not asked again");

    // (0.99.61) Android says yes and loses the ask -- the keyboard was just chosen --: asked again until it is seen
    imm.loses = true;
    RetroInput.show(app, true);
    came = imm.shows;
    int began = imm.restarts;
    android.view.View.later.poll().run();
    check(imm.shows == came + 1 && imm.restarts == began + 1, "a yes, and no keyboard on the screen: asked for anew");
    imm.loses = false;
    android.view.View.later.poll().run();
    check(imm.shows == came + 2 && android.view.View.insets.keyboard, "... until it is there");
    RetroInput.insetsCame(RetroInput.view);
    android.view.View.insets.keyboard = false;                  // (put away by the user, by Back)
    while (android.view.View.later.size() > 0) android.view.View.later.poll().run();
    check(imm.shows == came + 2, "... and put away then, it stays away");
    RetroInput.show(app, false);
    imm.loses = true;
    RetroInput.show(app, true);
    came = imm.shows;
    while (android.view.View.later.size() > 0) android.view.View.later.poll().run();
    check(imm.shows == came + 3, "never seen: asked for three times more, then left");
    RetroInput.show(app, false);
    RetroInput.show(app, true);
    came = imm.shows;
    ((RetroInput.Connection) RetroInput.view.onCreateInputConnection(new EditorInfo())).commitText("a", 1);
    while (android.view.View.later.size() > 0) android.view.View.later.poll().run();
    check(imm.shows == came, "one that writes is there, wherever it is drawn");
    RetroInput.show(app, false);
    android.os.Build.VERSION.SDK_INT = 26;
    RetroInput.show(app, true);
    came = imm.shows;
    imm.answers = 2;
    android.view.View.later.poll().run();
    while (android.view.View.later.size() > 0) android.view.View.later.poll().run();
    check(imm.shows == came + 1, "before Android 11 the keyboard's own answer says that it came");
    imm.answers = -1;
    imm.loses = false;
    android.os.Build.VERSION.SDK_INT = 34;
    RetroInput.show(app, false);
    System.out.println("android input tests passed (" + passed + ")");
  }
}
