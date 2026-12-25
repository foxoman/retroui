package android.inputmethodservice;
import android.content.res.Configuration;
import android.view.*;
import android.view.inputmethod.*;
public class InputMethodService extends android.content.Context {
  public static final int TRIM_MEMORY_BACKGROUND = 40;
  public InputConnection in;                    // (the field written in: the test's)
  public final StringBuilder keys = new StringBuilder();
  public int hidden;
  public void onCreate() { }
  public void onDestroy() { }
  public View onCreateInputView() { return null; }
  public boolean onEvaluateFullscreenMode() { return true; }
  public void onConfigurationChanged(Configuration c) { }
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
