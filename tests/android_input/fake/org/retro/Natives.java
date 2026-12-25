package org.retro;
/** What RetroIme calls in the program's library: written down (run.sh puts these in place of its natives). */
class Natives {
  static final StringBuilder said = new StringBuilder();
  static void say(String what, Object... a) {
    said.append(what);
    for (Object o : a) said.append(' ').append(o);
    said.append('\n');
  }
  static String take() {
    String s = said.toString();
    said.setLength(0);
    return s;
  }
}
