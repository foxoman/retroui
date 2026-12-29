package androidx.window.extensions.area;
import android.app.Activity;
import androidx.window.extensions.core.util.function.Consumer;
public interface WindowAreaComponent {
  void addRearDisplayStatusListener(Consumer<Integer> c);
  void removeRearDisplayStatusListener(Consumer<Integer> c);
  void startRearDisplaySession(Activity a, Consumer<Integer> c);
  void endRearDisplaySession();
}
