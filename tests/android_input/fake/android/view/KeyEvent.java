package android.view;
public class KeyEvent {
  public static final int ACTION_DOWN = 0, ACTION_UP = 1, KEYCODE_ENTER = 66, KEYCODE_TAB = 61;
  public static final int KEYCODE_DEL = 67, KEYCODE_FORWARD_DEL = 112, KEYCODE_5 = 12;
  final int action, code;
  public KeyEvent(int a, int c) { action = a; code = c; }
  public int getAction() { return action; }
  public int getKeyCode() { return code; }
  public int getUnicodeChar() { return code >= 7 && code <= 16 ? '0' + code - 7 : 0; }
}
