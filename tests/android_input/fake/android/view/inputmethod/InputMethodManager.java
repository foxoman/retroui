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
  public boolean loses;                          // (says yes, and nothing comes: 0.99.61)
  public int answers = -1;                       // (what the keyboard answers the ask with; -1: nothing)
  public boolean showSoftInput(View v, int f) { return showSoftInput(v, f, null); }
  public boolean showSoftInput(View v, int f, android.os.ResultReceiver to) {
    if (refuses || !v.hasWindowFocus()) return false;
    shows++;
    if (!loses) View.insets.keyboard = true;
    if (answers >= 0 && to != null) to.send(answers, null);
    return true;
  }
  public boolean hideSoftInputFromWindow(Object t, int f) { View.insets.keyboard = false; return true; }
  public void updateSelection(View v, int a, int b, int c, int d) { selStart = a; selEnd = b; from = c; to = d; }
}
