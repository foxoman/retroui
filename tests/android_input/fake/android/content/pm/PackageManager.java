package android.content.pm;
public class PackageManager {
  public static String has = "";
  public android.content.Intent getLaunchIntentForPackage(String p) { return new android.content.Intent("launch"); }
  public boolean hasSystemFeature(String f) { return has.equals(f); }
}
