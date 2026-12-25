package android.content.res;
public class Resources {
  public static final Resources one = new Resources();
  final Configuration c = new Configuration();
  final android.util.DisplayMetrics m = new android.util.DisplayMetrics();
  public Configuration getConfiguration() { return c; }
  public android.util.DisplayMetrics getDisplayMetrics() { return m; }
}
