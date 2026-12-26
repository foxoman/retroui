package android.view;
public class SurfaceHolder {
  public interface Callback2 {
    void surfaceCreated(SurfaceHolder h);
    void surfaceDestroyed(SurfaceHolder h);
    void surfaceChanged(SurfaceHolder h, int f, int w, int hh);
    void surfaceRedrawNeeded(SurfaceHolder h);
    void surfaceRedrawNeededAsync(SurfaceHolder h, Runnable done);
  }
  final Surface held;
  public SurfaceHolder(String n) { held = new Surface(n); }
  public void setFormat(int f) { }
  public void addCallback(Object c) { }
  public Surface getSurface() { return held; }
}
