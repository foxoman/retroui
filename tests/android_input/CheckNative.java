package org.retro;

/** (0.99.56, from Qaws) RetroNative finds a method once: the same one as ever is called, and a class of hundreds is not
 *  gone through again. (0.99.60) What Java calls back: a listener made of its interfaces, a broadcast. */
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

  /** (a listener of the system's: something given, a yes or no asked, a number asked) */
  public interface Ear { void heard(String text, int n, Object what, Object none); boolean ask(float f); int count(); }
  public interface Other { void more(); }

  static String next() { return RetroGlue.posted.isEmpty() ? "nothing" : RetroGlue.posted.remove(0); }

  static void listeners() throws Exception {
    String h = ask("static", "org.retro.RetroNative", "listener", "h", "sorg.retro.CheckNative$Ear, org.retro.CheckNative$Other", "b1").substring(1);
    Object l = RetroNative.get(Integer.parseInt(h));
    check(l instanceof Ear && l instanceof Other, "a listener has the interfaces asked for");
    check(ask("static", "org.retro.RetroNative", "idOf", "", "o" + h).equals("s" + h), "the number it is kept under");
    int kept = RetroNative.count();
    Many m = new Many();
    ((Ear) l).heard("a\tb\nc\u0001", -7, m, null);
    String got = next();
    check(got.startsWith("retro.java|l" + h + "|heard\tsa\\tb\\nc\\1\ts-7\th") && got.endsWith("\tn"), "what it was given: " + got);
    String obj = got.substring(got.indexOf("\th") + 2, got.indexOf(':'));
    check(RetroNative.get(Integer.parseInt(obj)) == m && RetroNative.count() == kept + 1, "an object, kept for the app");
    check(((Ear) l).ask(0.5f) && next().endsWith("|ask\ts0.5"), "a yes where one is asked");
    check(((Ear) l).count() == 0 && next().endsWith("|count"), "a number where one is asked");
    ((Other) l).more();
    check(next().endsWith("|more"), "the other interface's");
    check(l.equals(l) && !l.equals("x") && l.hashCode() == l.hashCode() && l.toString().startsWith("RetroListener@") &&
          next().equals("nothing"), "equals, hashCode, toString answered here");
    ask("release", h);
    ((Other) l).more();
    check(next().equals("nothing"), "let go of: nobody told");
    String why = RetroNative.call(null, "static", new String[] {"org.retro.RetroNative", "listener", "h", "sorg.retro.CheckNative$Many", "b0"});
    check(why.startsWith("e") && why.contains("not an interface"), "a class is no interface, and it says so");
    android.app.Activity a = new android.app.Activity();
    RetroNative.receive(a, "org.retro.SAID");
    check(android.content.Context.lastFlags == 4, "a broadcast's receiver, not for other apps to reach");
    android.content.Intent i = new android.content.Intent("org.retro.SAID");
    i.extras = new android.os.Bundle().with("state", 1).with("name", "x").with("part", 0.5f).with("bad", Float.NaN).with("obj", m).with("none", null);
    android.content.Context.last.onReceive(a, i);
    got = next();
    check(got.startsWith("retro.java|rorg.retro.SAID|{\"state\":1,\"name\":\"x\",\"part\":0.5,\"obj\":\"org.retro.CheckNative$Many@"), "its extras: " + got);
    i.extras = null;
    android.content.Context.last.onReceive(a, i);
    check(next().endsWith("|{}"), "none of them");
  }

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
    listeners();
    System.out.println("android_input: " + passed + " checks of Java's calls passed");
  }
}
