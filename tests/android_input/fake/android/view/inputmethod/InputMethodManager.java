package android.view.inputmethod;
import android.view.View;
public class InputMethodManager {
  public static final InputMethodManager one = new InputMethodManager();
  public int restarts, selStart = -1, selEnd = -1, from = -1, to = -1;
  public void restartInput(View v) { restarts++; }
  public int asked;
  public void showInputMethodPicker() { asked++; }
  public java.util.List<InputMethodInfo> enabled = new java.util.ArrayList<InputMethodInfo>();
  public java.util.List<InputMethodInfo> getEnabledInputMethodList() { return enabled; }
  public int shows;                              // (... the keyboard asked for, and come)
  public boolean refuses;
  public boolean showSoftInput(View v, int f) {
    if (refuses || !v.hasWindowFocus()) return false;
    shows++;
    return true;
  }
  public boolean hideSoftInputFromWindow(Object t, int f) { return true; }
  public void updateSelection(View v, int a, int b, int c, int d) { selStart = a; selEnd = b; from = c; to = d; }
}
