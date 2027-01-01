package android.view;
import android.content.Context;
import android.view.inputmethod.*;
public class View {
  final Context c;
  boolean focus;
  public View(Context c) { this.c = c; }
  public Context getContext() { return c; }
  public void setFocusable(boolean b) { }
  public void setFocusableInTouchMode(boolean b) { }
  public boolean requestFocus() { focus = true; return true; }
  public void clearFocus() { focus = false; }
  public boolean hasFocus() { return focus; }
  public Object getWindowToken() { return null; }
  public static final int SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR = 16;
  public int w, h, x, y;                        // (its size, its place on the screen)
  public int getWidth() { return w; }
  public int getHeight() { return h; }
  public void getLocationOnScreen(int[] at) { at[0] = x; at[1] = y; }
  public static class MeasureSpec { public static int getSize(int s) { return s; } }
  protected void onMeasure(int a, int b) { }
  public void measure(int a, int b) { onMeasure(a, b); }
  protected void setMeasuredDimension(int a, int b) { w = a; h = b; }
  public int laid;                              // (how often it asked to be laid out)
  public void requestLayout() { laid++; }
  public void setBackgroundColor(int c) { }
  public void setBackground(Object o) { }
  public void setHapticFeedbackEnabled(boolean b) { }
  public boolean performHapticFeedback(int k) { return true; }
  public WindowInsets onApplyWindowInsets(WindowInsets i) { return i; }
  public boolean onTouchEvent(MotionEvent e) { return false; }
  protected boolean dispatchHoverEvent(MotionEvent e) { return false; }
  public boolean explored(MotionEvent e) { return dispatchHoverEvent(e); }
  public int getSystemUiVisibility() { return 0; }
  public void setSystemUiVisibility(int f) { }
  public static boolean windowFocus = true;     // (the window has the focus: what a test says)
  public boolean hasWindowFocus() { return windowFocus; }
  public void onWindowFocusChanged(boolean has) { }
  public static final WindowInsets insets = new WindowInsets();
  public WindowInsets getRootWindowInsets() { return insets; }
  public static java.util.ArrayDeque<Runnable> later = new java.util.ArrayDeque<Runnable>();
  public boolean postDelayed(Runnable r, long ms) { later.add(r); return true; }
  public boolean onCheckIsTextEditor() { return false; }
  public InputConnection onCreateInputConnection(EditorInfo o) { return null; }
}
