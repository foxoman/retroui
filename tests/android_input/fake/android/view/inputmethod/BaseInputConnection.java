package android.view.inputmethod;
import android.view.*;
public class BaseInputConnection implements InputConnection {
  public BaseInputConnection(View v, boolean full) { }
  public boolean commitText(CharSequence t, int c) { return false; }
  public boolean setComposingText(CharSequence t, int c) { return false; }
  public boolean setComposingRegion(int a, int b) { return false; }
  public boolean finishComposingText() { return false; }
  public boolean deleteSurroundingText(int b, int a) { return false; }
  public boolean deleteSurroundingTextInCodePoints(int b, int a) { return false; }
  public boolean sendKeyEvent(KeyEvent e) { return false; }
  public boolean performEditorAction(int a) { return false; }
  public boolean beginBatchEdit() { return true; }
  public boolean endBatchEdit() { return true; }
  public boolean setSelection(int a, int b) { return false; }
  public CharSequence getTextBeforeCursor(int n, int f) { return null; }
  public CharSequence getTextAfterCursor(int n, int f) { return null; }
  public CharSequence getSelectedText(int f) { return null; }
  public int getCursorCapsMode(int m) { return 0; }
  public ExtractedText getExtractedText(ExtractedTextRequest r, int f) { return null; }
}
