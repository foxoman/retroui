package android.app;
import android.view.*;
public class Activity extends android.content.Context {
  /** (the real one's queue of its thread: here at once) */
  public void runOnUiThread(Runnable r) { r.run(); }
  public void addContentView(View v, ViewGroup.LayoutParams p) { }
}
