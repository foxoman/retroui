package android.content;
import java.io.File;
public class Context {
  public static final String INPUT_METHOD_SERVICE = "input_method";
  public static final int MODE_PRIVATE = 0;
  public static final java.util.ArrayList<String> started = new java.util.ArrayList<String>();
  final SharedPreferences kept = new SharedPreferences();
  public Object getSystemService(String n) { return android.view.inputmethod.InputMethodManager.one; }
  public Context getApplicationContext() { return this; }
  public Object getAssets() { return "assets"; }
  public File getFilesDir() { return new File("/data/keys"); }
  public String getPackageName() { return "org.retro.keys"; }
  public Object getContentResolver() { return null; }
  public android.content.res.Resources getResources() { return android.content.res.Resources.one; }
  public SharedPreferences getSharedPreferences(String n, int mode) { return kept; }
  public android.content.pm.PackageManager getPackageManager() { return new android.content.pm.PackageManager(); }
  public Intent registerReceiver(BroadcastReceiver r, IntentFilter f) { return null; }
  public Intent registerReceiver(BroadcastReceiver r, IntentFilter f, int flags) { return null; }
  public void unregisterReceiver(BroadcastReceiver r) { }
  public void startActivity(Intent i) { started.add(i.action); }
  public void sendBroadcast(Intent i) { started.add(i.action + " " + i.getStringExtra("text")); }
}
