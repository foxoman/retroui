package android.view;
import android.graphics.Rect;
import java.util.*;
public class DisplayCutout {
  final List<Rect> r;
  public DisplayCutout(Rect... r) { this.r = Arrays.asList(r); }
  public List<Rect> getBoundingRects() { return r; }
}
