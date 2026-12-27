package android.inputmethodservice;
import android.content.res.Configuration;
import android.view.*;
import android.view.inputmethod.*;
public class InputMethodService extends android.content.Context {
  public static final int TRIM_MEMORY_BACKGROUND = 40;
  public InputConnection in;                    // (the field written in: the test's)
  public final StringBuilder keys = new StringBuilder();
  public int hidden;
  public View view;                             // (the view the window has: `setInputView`)
  public boolean up;                            // (the keyboard on the screen)
  public void onCreate() { }
  public void onDestroy() { }
  public View onCreateInputView() { return null; }
  public void setInputView(View v) { view = v; }
  public boolean isInputViewShown() { return up; }
  public boolean onEvaluateFullscreenMode() { return true; }
  public int madeAgain;                            // (what the system's own does on a change: the view made again)
  public void onConfigurationChanged(Configuration c) { madeAgain++; }
  public void onTrimMemory(int l) { }
  public void onStartInputView(EditorInfo i, boolean r) { }
  public void onFinishInputView(boolean f) { }
  public void onUpdateSelection(int a, int b, int c, int d, int e, int f) { }
  public InputConnection getCurrentInputConnection() { return in; }
  public void sendDownUpKeyEvents(int k) { keys.append(k).append(' '); }
  public void requestHideSelf(int f) { hidden++; }
  public boolean switchToNextInputMethod(boolean same) { return true; }
  public android.app.Dialog getWindow() { return new android.app.Dialog(); }
}
