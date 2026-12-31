package android.content;
import java.io.File;
public class Context {
  public static final String INPUT_METHOD_SERVICE = "input_method";
  public static final String USER_SERVICE = "user";
  public static final String SENSOR_SERVICE = "sensor";
  public static final int MODE_PRIVATE = 0;
  public static final java.util.ArrayList<String> started = new java.util.ArrayList<String>();
  SharedPreferences kept = new SharedPreferences();
  static Context safe;                                    // (the storage read before the phone is unlocked)
  static final File safeDir = new File(System.getProperty("java.io.tmpdir"), "retro-android-input/safe");
  public Object getSystemService(String n) {
    if (n.equals(SENSOR_SERVICE)) return android.hardware.SensorManager.one;
    return n.equals(USER_SERVICE) ? android.os.UserManager.one : android.view.inputmethod.InputMethodManager.one;
  }
  public Context createDeviceProtectedStorageContext() {
    if (safe == null) safe = new Context() { @Override public File getFilesDir() { return safeDir; } };
    return safe;
  }
  public boolean moveSharedPreferencesFrom(Context c, String n) {
    if (!android.os.UserManager.one.open) throw new IllegalStateException("not unlocked");
    if (c.kept.had()) kept = c.kept;
    c.kept = new SharedPreferences();
    return true;
  }
  public Context getApplicationContext() { return this; }
  public Object getAssets() { return "assets"; }
  public File getFilesDir() { return new File("/data/keys"); }
  public String getPackageName() { return "org.retro.keys"; }
  public Object getContentResolver() { return null; }
  public android.content.res.Resources getResources() { return android.content.res.Resources.one; }
  public SharedPreferences getSharedPreferences(String n, int mode) {
    if (this != safe && !android.os.UserManager.one.open) throw new IllegalStateException("not unlocked");
    return kept;
  }
  public android.content.pm.PackageManager getPackageManager() { return new android.content.pm.PackageManager(); }
  public static int listening;                            // (receivers registered and not taken back)
  public Intent registerReceiver(BroadcastReceiver r, IntentFilter f) { listening++; return null; }
  public static BroadcastReceiver last;                   // (the last one, and how it was registered)
  public static int lastFlags;
  public Intent registerReceiver(BroadcastReceiver r, IntentFilter f, int flags) { last = r; lastFlags = flags; return null; }
  public void unregisterReceiver(BroadcastReceiver r) { }
  public void startActivity(Intent i) { started.add(i.action); }
  public void sendBroadcast(Intent i) { started.add(i.action + " " + i.getStringExtra("text")); }
}
