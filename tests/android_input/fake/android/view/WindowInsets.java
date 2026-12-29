package android.view;
public class WindowInsets {
  public DisplayCutout cutout;
  public int getSystemWindowInsetBottom() { return 0; }
  public DisplayCutout getDisplayCutout() { return cutout; }
}
