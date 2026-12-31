package android.content;
public class Intent {
  public static final int FLAG_ACTIVITY_NEW_TASK = 1;
  public static final int FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY = 0x00100000;
  public int flags;
  public static final String ACTION_MAIN = "android.intent.action.MAIN";
  public static final String ACTION_VIEW = "android.intent.action.VIEW";
  public static final String ACTION_SEND = "android.intent.action.SEND";
  String action;
  public String dataString;
  String text;
  public android.os.Bundle extras;
  public android.os.Bundle getExtras() { return extras; }
  public Intent(String a) { action = a; }
  public String getAction() { return action; }
  public Intent setAction(String a) { action = a; return this; }
  public int getFlags() { return flags; }
  public String getDataString() { return dataString; }
  public Intent setPackage(String p) { return this; }
  public Intent addFlags(int f) { return this; }
  public Intent putExtra(String k, String v) { text = v; return this; }
  public String getStringExtra(String k) { return text; }
}
