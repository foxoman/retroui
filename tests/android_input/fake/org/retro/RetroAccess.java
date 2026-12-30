package org.retro;
import android.view.MotionEvent;
import android.view.View;
/** (0.99.58) What RetroIme says to the screen reader's side, written down: the real one is tried in an emulator, with a
 *  reader (tests/android/keyscheck.sh). */
class RetroAccess {
  static RetroIme keys;
  static Object[] nodes = new Object[0];
  static View at;
  static String asked = "";
  static int hovers;
  static String ofKeys(RetroIme s, String what, String arg) { keys = s; asked += what + "[" + arg + "] "; return "1"; }
  static void attach(View v) { at = v; }
  static boolean hover(MotionEvent e) { hovers++; return true; }
}
