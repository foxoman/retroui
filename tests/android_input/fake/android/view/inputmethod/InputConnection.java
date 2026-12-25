package android.view.inputmethod;
import android.view.KeyEvent;
public interface InputConnection {
  boolean commitText(CharSequence t, int c);
  boolean setComposingText(CharSequence t, int c);
  boolean finishComposingText();
  boolean deleteSurroundingText(int b, int a);
  boolean performEditorAction(int a);
  boolean beginBatchEdit();
  boolean endBatchEdit();
  boolean setSelection(int a, int b);
  CharSequence getTextBeforeCursor(int n, int f);
  CharSequence getTextAfterCursor(int n, int f);
  CharSequence getSelectedText(int f);
  int getCursorCapsMode(int m);
}
