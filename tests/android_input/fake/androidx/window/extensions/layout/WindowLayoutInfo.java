package androidx.window.extensions.layout;
import java.util.*;
public class WindowLayoutInfo {
  final List<Object> f = new ArrayList<Object>();
  public WindowLayoutInfo(Object... all) { f.addAll(Arrays.asList(all)); }
  public List<Object> getDisplayFeatures() { return f; }
}
