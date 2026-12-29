package androidx.window.extensions.layout;
import android.app.Activity;
import android.content.Context;
public interface WindowLayoutComponent {
  void addWindowLayoutInfoListener(Activity a, java.util.function.Consumer<WindowLayoutInfo> c);
  void removeWindowLayoutInfoListener(java.util.function.Consumer<WindowLayoutInfo> c);
  void addWindowLayoutInfoListener(Context a, androidx.window.extensions.core.util.function.Consumer<WindowLayoutInfo> c);
  void removeWindowLayoutInfoListener(androidx.window.extensions.core.util.function.Consumer<WindowLayoutInfo> c);
  SupportedWindowFeatures getSupportedWindowFeatures();
}
