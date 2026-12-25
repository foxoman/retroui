package android.view;
public class SurfaceHolder {
  public interface Callback2 {
    void surfaceCreated(SurfaceHolder h);
    void surfaceDestroyed(SurfaceHolder h);
    void surfaceChanged(SurfaceHolder h, int f, int w, int hh);
    void surfaceRedrawNeeded(SurfaceHolder h);
    void surfaceRedrawNeededAsync(SurfaceHolder h, Runnable done);
  }
  final String name;
  public SurfaceHolder(String n) { name = n; }
  public void setFormat(int f) { }
  public void addCallback(Object c) { }
  public Object getSurface() { return name; }
}
