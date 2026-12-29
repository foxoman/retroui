package androidx.window.extensions.layout;
import android.graphics.Rect;
public class FoldingFeature {
  final Rect b; final int type, state;
  public FoldingFeature(Rect b, int type, int state) { this.b = b; this.type = type; this.state = state; }
  public Rect getBounds() { return b; }
  public int getType() { return type; }
  public int getState() { return state; }
}
