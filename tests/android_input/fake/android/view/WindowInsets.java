package android.view;
public class WindowInsets {
  public DisplayCutout cutout;
  public int getSystemWindowInsetBottom() { return 0; }
  public DisplayCutout getDisplayCutout() { return cutout; }
  public static class Type { public static int ime() { return 8; } }
  public boolean keyboard;                      // (the keyboard is on the screen)
  public boolean isVisible(int types) { return (types & 8) != 0 && keyboard; }
}
