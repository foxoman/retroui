package org.retro;

/** (0.99.56, from Qaws) RetroNative finds a method once: the same one as ever is called, and a class of hundreds is not
 *  gone through again. */
public final class CheckNative {
  static int passed;

  static void check(boolean ok, String what) {
    if (!ok) throw new AssertionError(what);
    passed++;
    System.out.println("  ok   " + what);
  }

  public static class Many {
    public static int field = 3;
    public int seen;
    public static String say(int n) { return "int " + n; }
    public static String say(long n) { return "long " + n; }
    public static String say(String s) { return "text " + s; }
    public static String say(String s, int n) { return s + n; }
    public String mine() { return "mine"; }
    public void see(int n) { seen = n; }
    public String mine(Object o) { return "with " + o; }
  }
  /** (as a system's: its class private, its interface public) */
  public interface Open { String name(); }
  private static class Hidden implements Open { public String name() { return "hidden"; } }
  public static Open hidden() { return new Hidden(); }

  static String ask(String what, String... raw) throws Exception { return RetroNative.dispatch(null, what, raw); }

  public static void main(String[] args) throws Exception {
    String c = "org.retro.CheckNative$Many";
    for (int again = 0; again < 2; again++) {
      String w = again == 0 ? "" : " (again)";
      int looked = RetroNative.looked;
      check(ask("static", c, "say", "", "i5").equals("sint 5") && ask("static", c, "say", "", "l5").equals("slong 5"), "an int's, a long's" + w);
      check(ask("static", c, "say", "", "sx").equals("stext x") && ask("static", c, "say", "", "sx", "i2").equals("sx2"), "a text's, with two things" + w);
      String o = ask("new", c, "h").substring(1);
      check(ask("method", "o" + o, "mine", "").equals("smine") && ask("method", "o" + o, "mine", "", "sy").equals("swith y"), "an object's own" + w);
      check(ask("method", "o" + o, "see", "", "i7").equals("n") && ask("method", "o" + o, "seen", "").equals("s7"), "one that answers nothing, a field" + w);
      check(ask("static", c, "field", "").equals("s3"), "a class's field" + w);
      boolean no = false;
      try { ask("static", c, "mine", ""); } catch (NoSuchMethodException e) { no = true; }
      check(no, "an object's method asked of its class: none" + w);
      String h = ask("static", "org.retro.CheckNative", "hidden", "h").substring(1);
      check(ask("method", "o" + h, "name", "").equals("shidden"), "a class of the system's own, by its interface" + w);
      check(again == 0 ? RetroNative.looked > looked : RetroNative.looked == looked, again == 0 ? "each looked for" : "... once");
    }
    System.out.println("android_input: " + passed + " checks of Java's calls passed");
  }
}
