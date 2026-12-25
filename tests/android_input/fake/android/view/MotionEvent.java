package android.view;
/** (an action, the finger it is of, then each finger's number and place) */
public class MotionEvent {
  public static final int ACTION_DOWN = 0, ACTION_UP = 1, ACTION_MOVE = 2, ACTION_CANCEL = 3;
  public static final int ACTION_POINTER_DOWN = 5, ACTION_POINTER_UP = 6;
  final int action, index;
  final int[] f;
  public MotionEvent(int a, int i, int... f) { action = a; index = i; this.f = f; }
  public int getActionMasked() { return action; }
  public int getActionIndex() { return index; }
  public int getPointerCount() { return f.length / 3; }
  public int getPointerId(int i) { return f[3 * i]; }
  public float getX(int i) { return f[3 * i + 1]; }
  public float getY(int i) { return f[3 * i + 2]; }
  public int findPointerIndex(int id) {
    for (int i = 0; i < getPointerCount(); i++) if (f[3 * i] == id) return i;
    return -1;
  }
  public long getEventTime() { return 77; }
}
