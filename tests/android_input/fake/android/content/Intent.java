package android.content;
public class Intent {
  public static final int FLAG_ACTIVITY_NEW_TASK = 1;
  final String action;
  String text;
  public Intent(String a) { action = a; }
  public Intent setPackage(String p) { return this; }
  public Intent addFlags(int f) { return this; }
  public Intent putExtra(String k, String v) { text = v; return this; }
  public String getStringExtra(String k) { return text; }
}
