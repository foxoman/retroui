package android.provider;
public class Settings {
  public static final String ACTION_INPUT_METHOD_SETTINGS = "list of keyboards";
  public static class Secure {
    public static final String DEFAULT_INPUT_METHOD = "default";
    public static String now = "com.other/.Keys";
    public static String getString(Object r, String k) { return now; }
  }
}
