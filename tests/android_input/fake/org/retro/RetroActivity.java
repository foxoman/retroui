package org.retro;
import java.util.ArrayList;

/** In place of the app: a text box that takes what the keyboard's side sends it, in order, when it
 *  gets round to it (`frame`), and tells what is round its caret after, as core.nim does. */
public class RetroActivity extends android.app.Activity {
  static int posts, surfaceX, surfaceY;
  static void posted() { posts++; }
  static final StringBuilder box = new StringBuilder();
  static int caret, anchor, said;
  static String composing = "";
  static final ArrayList<Object[]> queue = new ArrayList<Object[]>();

  static void nativeText(String s) { said++; queue.add(new Object[]{"text", s}); }
  static void nativeCompose(String s, int c) { said++; queue.add(new Object[]{"compose", s}); }
  static void nativeKey(int code, boolean down) { said++; if (down) queue.add(new Object[]{"key", code}); }
  static int nativeSaid() { return said; }

  static void put(String s) {
    int a = Math.min(caret, anchor), b = Math.max(caret, anchor);
    box.replace(a, b, s);
    caret = anchor = a + s.length();
  }

  static void frame(RetroActivity a) {
    int read = said;
    for (Object[] q : queue) {
      if (q[0].equals("text")) { put((String) q[1]); composing = ""; }
      else if (q[0].equals("compose")) composing = (String) q[1];
      else if (caret != anchor) put("");
      else if ((Integer) q[1] == 67 && caret > 0) { anchor = box.offsetByCodePoints(caret, -1); put(""); }
      else if ((Integer) q[1] == 112 && caret < box.length()) { anchor = box.offsetByCodePoints(caret, 1); put(""); }
    }
    queue.clear();
    tell(a, read);
  }

  static void tell(RetroActivity a, int read) {
    int lo = Math.min(caret, anchor), hi = Math.max(caret, anchor);
    RetroInput.call(a, "around", (read + "\t" + lo + "\t" + box.substring(0, lo).replace('\t', '\u0001') + "\t"
                    + box.substring(lo, hi) + "\t" + box.substring(hi)).split("\t", -1));
  }
}
