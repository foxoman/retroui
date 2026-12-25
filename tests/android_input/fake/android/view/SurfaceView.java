package android.view;
public class SurfaceView extends View {
  static int made;
  final SurfaceHolder held = new SurfaceHolder("surface " + ++made);
  public SurfaceView(android.content.Context c) { super(c); }
  public SurfaceHolder getHolder() { return held; }
}
