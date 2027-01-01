package org.retro;

import java.util.Random;

/** (0.99.61, from Naqra) tools/android/RetroAccess.java: what a screen reader is told was typed -- where, how much came,
 *  how much went -- and a caret in the chars Java counts in. The events themselves are heard in an emulator
 *  (tests/android/accesscheck.sh).
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net */
public class CheckAccess {
  static int passed;
  static void check(boolean ok, String what) {
    if (!ok) { System.out.println("FAIL: " + what); System.exit(1); }
    passed++;
    System.out.println("  ok   " + what);
  }
  static boolean is(String a, String b, int caret, int from, int went, int came) {
    int[] c = RetroAccess.change(a, b, caret);
    if (c[0] == from && c[1] == went && c[2] == came) return true;
    System.out.println("   [" + a + "] to [" + b + "]: " + c[0] + " -" + c[1] + " +" + c[2]);
    return false;
  }
  static boolean right(String a, String b, int caret) {
    int[] c = RetroAccess.change(a, b, caret);
    return c[0] >= 0 && c[1] >= 0 && c[2] >= 0 && c[0] + c[1] <= a.length() && c[0] + c[2] <= b.length()
        && (a.substring(0, c[0]) + b.substring(c[0], c[0] + c[2]) + a.substring(c[0] + c[1])).equals(b);
  }

  public static void main(String[] args) {
    check(is("", "a", 1, 0, 0, 1) && is("ab", "abc", 3, 2, 0, 1), "a letter typed");
    check(is("abc", "ab", 2, 2, 1, 0) && is("abc", "", 0, 0, 3, 0), "a letter taken back; all of them");
    check(is("helo", "hello", 4, 3, 0, 1) && is("helo", "hello", 3, 2, 0, 1), "an l by an l: the one the caret is behind");
    check(is("hello", "helo", 3, 3, 1, 0) && is("hello", "helo", 2, 2, 1, 0), "... and taken out");
    check(is("teh cat", "the cat", 7, 1, 2, 2), "a word put right");
    check(is("say \uD83D\uDE00", "say \uD83D\uDE00\uD83D\uDE01", 8, 6, 0, 2) && is("\uD83D\uDE00", "\uD83D\uDE01", 2, 0, 2, 2),
          "a smile typed after a smile, one for another: whole");
    check(is("\u0645\u0631\u062D\u0628", "\u0645\u0631\u062D\u0628\u0627", 5, 4, 0, 1), "an Arabic letter");
    Random r = new Random(61);
    String letters = "aab \uD83D\uDE00\u0645";
    boolean all = true, whole = true;
    for (int k = 0; k < 200000 && all && whole; k++) {
      StringBuilder a = new StringBuilder(), b = new StringBuilder();
      for (int i = r.nextInt(7); i > 0; i--) a.appendCodePoint(letters.codePointAt(new int[]{0, 1, 2, 3, 4, 6}[r.nextInt(6)]));
      if (r.nextBoolean()) for (int i = r.nextInt(7); i > 0; i--) b.appendCodePoint(letters.codePointAt(new int[]{0, 1, 2, 3, 4, 6}[r.nextInt(6)]));
      else {
        b.append(a);
        int at = b.length() == 0 ? 0 : b.offsetByCodePoints(0, r.nextInt(b.codePointCount(0, b.length()) + 1));
        b.insert(at, r.nextBoolean() ? "a" : "\uD83D\uDE00");
      }
      if (a.toString().equals(b.toString())) continue;
      int caret = r.nextInt(b.length() + 1);
      all = right(a.toString(), b.toString(), caret);
      int[] c = RetroAccess.change(a.toString(), b.toString(), caret);
      String came = b.substring(c[0], c[0] + c[2]);
      if (caret < b.length() && Character.isLowSurrogate(b.charAt(caret))) continue;       // (no caret stands in a letter)
      whole = came.length() == 0 || !Character.isLowSurrogate(came.charAt(0)) && !Character.isHighSurrogate(came.charAt(came.length() - 1));
      if (!all || !whole) System.out.println("   [" + a + "] to [" + b + "] caret " + caret + ": " + c[0] + " -" + c[1] + " +" + c[2]);
    }
    check(all, "200,000 changes: what is told, done to the old text, makes the new one");
    check(whole, "... and no letter is cut in two");

    String u = "\u001f";
    RetroAccess.Node[] n = RetroAccess.parse("7" + u + "0" + u + "8" + u + "3" + u + "1" + u + "2" + u + "30" + u + "10" + u + "0.0" + u
        + "0.0" + u + "0.0" + u + "0.0" + u + "0" + u + "0" + u + "3" + u + "Name" + u + "a\uD83D\uDE00bc" + u + "" + u + "" + u + "" + u
        + "2" + u + "3" + u + "\u001e");
    check(n.length == 1 && n[0].caret == 4 && n[0].selA == 3 && n[0].selB == 4 && n[0].value.length() == 5,
          "a caret told in characters, in Java's chars: a smile is two of them");
    System.out.println("android_input: " + passed + " checks of what a reader is told passed");
  }
}
