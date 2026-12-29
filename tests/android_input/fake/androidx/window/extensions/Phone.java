package androidx.window.extensions;
import android.app.Activity;
import android.content.Context;
import androidx.window.extensions.area.WindowAreaComponent;
import androidx.window.extensions.core.util.function.Consumer;
import androidx.window.extensions.layout.*;
import java.util.*;
/** A foldable the test folds: the classes behind the interfaces its own, not public, as a real phone's are. */
public class Phone implements WindowExtensions {
  public final Map<Object, Object> told = new LinkedHashMap<Object, Object>();       // (listener -> its window)
  public boolean onlyActivities;                                                      // (an older phone's: no Context)
  public Consumer<Integer> status, session;
  public int area = 2, stopped;

  public void fold(Object... features) {
    WindowLayoutInfo i = new WindowLayoutInfo(features);
    for (Object l : new ArrayList<Object>(told.keySet())) say(l, i);
  }
  @SuppressWarnings("unchecked") static void say(Object l, WindowLayoutInfo i) {
    if (l instanceof Consumer) ((Consumer<WindowLayoutInfo>) l).accept(i);
    else ((java.util.function.Consumer<WindowLayoutInfo>) l).accept(i);
  }

  private class Layout implements WindowLayoutComponent {
    public void addWindowLayoutInfoListener(Activity a, java.util.function.Consumer<WindowLayoutInfo> c) { told.put(c, a); }
    public void removeWindowLayoutInfoListener(java.util.function.Consumer<WindowLayoutInfo> c) { told.remove(c); }
    public void addWindowLayoutInfoListener(Context a, Consumer<WindowLayoutInfo> c) {
      if (onlyActivities) throw new UnsupportedOperationException();
      told.put(c, a);
    }
    public void removeWindowLayoutInfoListener(Consumer<WindowLayoutInfo> c) { told.remove(c); }
    public SupportedWindowFeatures getSupportedWindowFeatures() { return new SupportedWindowFeatures(); }
  }
  private class Area implements WindowAreaComponent {
    public void addRearDisplayStatusListener(Consumer<Integer> c) { status = c; c.accept(area); }
    public void removeRearDisplayStatusListener(Consumer<Integer> c) { status = null; }
    public void startRearDisplaySession(Activity a, Consumer<Integer> c) { session = c; c.accept(1); }
    public void endRearDisplaySession() { stopped++; session.accept(0); }
  }
  private final Layout layout = new Layout();
  private final Area areas = new Area();
  public WindowLayoutComponent getWindowLayoutComponent() { return layout; }
  public WindowAreaComponent getWindowAreaComponent() { return areas; }
}
