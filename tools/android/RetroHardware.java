package org.retro;

import android.app.Activity;
import android.app.KeyguardManager;
import android.bluetooth.BluetoothAdapter;
import android.content.Context;
import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import android.hardware.camera2.CameraCharacteristics;
import android.hardware.camera2.CameraManager;
import android.media.AudioManager;
import android.nfc.NfcAdapter;
import android.os.PowerManager;
import android.provider.Settings;
import android.view.WindowManager;

/** The device's hardware for retroui/hardware: the torch, the screen's brightness, the sound's
 *  volume, NFC, Bluetooth, the sensors, the screen on and locked. Each returns text: "" or "0"
 *  when it can't. Nim calls it through RetroNative (javaStatic "org.retro.RetroHardware"). */
public final class RetroHardware {
  private RetroHardware() { }

  /** "hardware.what" from the native side (RetroActivity's call): what the kit itself asks. */
  public static String call(Activity a, String what, String[] args) {
    if (what.equals("screenOn")) return screenOn(a);
    if (what.equals("screenLocked")) return screenLocked(a);
    return null;
  }

  // ---- the torch ----
  private static volatile boolean torchOn;

  private static String torchCamera(Activity a) throws Exception {
    CameraManager cm = (CameraManager) a.getSystemService(Context.CAMERA_SERVICE);
    for (String id : cm.getCameraIdList()) {
      Boolean f = cm.getCameraCharacteristics(id).get(CameraCharacteristics.FLASH_INFO_AVAILABLE);
      if (f != null && f) return id;
    }
    return null;
  }

  public static String torchCan(Activity a) {
    try { return torchCamera(a) != null ? "1" : "0"; } catch (Throwable t) { return "0"; }
  }

  public static String torch(Activity a, boolean on) {
    try {
      String id = torchCamera(a);
      if (id == null) return "0";
      CameraManager cm = (CameraManager) a.getSystemService(Context.CAMERA_SERVICE);
      cm.setTorchMode(id, on);
      torchOn = on;
      return "1";
    } catch (Throwable t) { return "0"; }
  }

  public static String torchState() { return torchOn ? "1" : "0"; }

  // ---- the screen's brightness (the app's window: no permission) ----
  public static String brightness(Activity a) {
    try {
      float w = a.getWindow().getAttributes().screenBrightness;
      if (w >= 0) return String.valueOf(w);
      int v = Settings.System.getInt(a.getContentResolver(), Settings.System.SCREEN_BRIGHTNESS);
      return String.valueOf(v / 255.0);
    } catch (Throwable t) { return "-1"; }
  }

  public static String setBrightness(final Activity a, final double v) {
    a.runOnUiThread(new Runnable() { public void run() {
      try {
        WindowManager.LayoutParams lp = a.getWindow().getAttributes();
        lp.screenBrightness = v < 0 ? WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                                    : (float) Math.max(0.01, Math.min(1.0, v));
        a.getWindow().setAttributes(lp);
      } catch (Throwable t) { }
    }});
    return "1";
  }

  // ---- the volume of music ----
  public static String volume(Activity a) {
    try {
      AudioManager am = (AudioManager) a.getSystemService(Context.AUDIO_SERVICE);
      return am.getStreamVolume(AudioManager.STREAM_MUSIC) + " " +
             am.getStreamMaxVolume(AudioManager.STREAM_MUSIC);
    } catch (Throwable t) { return ""; }
  }

  public static String setVolume(Activity a, int v, boolean show) {
    try {
      AudioManager am = (AudioManager) a.getSystemService(Context.AUDIO_SERVICE);
      int max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC);
      am.setStreamVolume(AudioManager.STREAM_MUSIC, Math.max(0, Math.min(max, v)),
                         show ? AudioManager.FLAG_SHOW_UI : 0);
      return "1";
    } catch (Throwable t) { return "0"; }
  }

  // ---- NFC and Bluetooth: none, off or on ----
  public static String nfc(Activity a) {
    try {
      NfcAdapter n = NfcAdapter.getDefaultAdapter(a);
      return n == null ? "none" : n.isEnabled() ? "on" : "off";
    } catch (Throwable t) { return "none"; }
  }

  public static String bluetooth(Activity a) {
    try {
      BluetoothAdapter b = BluetoothAdapter.getDefaultAdapter();
      return b == null ? "none" : b.isEnabled() ? "on" : "off";
    } catch (Throwable t) { return "unknown"; }
  }

  // ---- sensors: the latest value of each kind turned on ----
  private static SensorManager sm;
  private static final float[][] values = new float[6][];
  private static final SensorEventListener[] listeners = new SensorEventListener[6];
  private static final int[] TYPES = { Sensor.TYPE_LIGHT, Sensor.TYPE_PROXIMITY, Sensor.TYPE_PRESSURE,
      Sensor.TYPE_MAGNETIC_FIELD, 19 /* STEP_COUNTER */, Sensor.TYPE_AMBIENT_TEMPERATURE };
  private static final float[] accel = new float[3];
  private static SensorEventListener accelListener;

  public static String sensorCan(Activity a, int kind) {
    try {
      if (sm == null) sm = (SensorManager) a.getSystemService(Context.SENSOR_SERVICE);
      return sm.getDefaultSensor(TYPES[kind]) != null ? "1" : "0";
    } catch (Throwable t) { return "0"; }
  }

  public static String sensorStart(Activity a, final int kind) {
    try {
      if (sm == null) sm = (SensorManager) a.getSystemService(Context.SENSOR_SERVICE);
      Sensor s = sm.getDefaultSensor(TYPES[kind]);
      if (s == null) return "0";
      if (listeners[kind] != null) return "1";
      listeners[kind] = new SensorEventListener() {
        public void onSensorChanged(SensorEvent e) { values[kind] = e.values.clone(); }
        public void onAccuracyChanged(Sensor s, int acc) { }
      };
      sm.registerListener(listeners[kind], s, SensorManager.SENSOR_DELAY_UI);
      if (kind == 3 && accelListener == null) {
        // (a compass needs which way is down too)
        accelListener = new SensorEventListener() {
          public void onSensorChanged(SensorEvent e) { System.arraycopy(e.values, 0, accel, 0, 3); }
          public void onAccuracyChanged(Sensor s, int acc) { }
        };
        Sensor g = sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER);
        if (g != null) sm.registerListener(accelListener, g, SensorManager.SENSOR_DELAY_UI);
      }
      return "1";
    } catch (Throwable t) { return "0"; }
  }

  public static String sensorStop(int kind) {
    try {
      if (sm != null && listeners[kind] != null) sm.unregisterListener(listeners[kind]);
      listeners[kind] = null;
      values[kind] = null;
      if (kind == 3 && accelListener != null) {
        sm.unregisterListener(accelListener);
        accelListener = null;
      }
    } catch (Throwable t) { }
    return "1";
  }

  public static String sensor(int kind) {
    float[] v = values[kind];
    if (v == null || v.length == 0) return "";
    if (kind == 3) {
      // (the compass: degrees from north, clockwise)
      float[] r = new float[9], o = new float[3];
      if (!SensorManager.getRotationMatrix(r, null, accel, v)) return "";
      SensorManager.getOrientation(r, o);
      double deg = Math.toDegrees(o[0]);
      return String.valueOf((deg + 360) % 360);
    }
    return String.valueOf(v[0]);
  }

  // ---- the screen ----
  public static String screenOn(Activity a) {
    try {
      PowerManager pm = (PowerManager) a.getSystemService(Context.POWER_SERVICE);
      return pm.isInteractive() ? "1" : "0";
    } catch (Throwable t) { return "1"; }
  }

  public static String screenLocked(Activity a) {
    try {
      KeyguardManager km = (KeyguardManager) a.getSystemService(Context.KEYGUARD_SERVICE);
      return km.isKeyguardLocked() ? "1" : "0";
    } catch (Throwable t) { return "0"; }
  }

  /** (0.99.56) The battery's charge in percent, -1 not told, and "1" when it charges: "83 1". */
  public static String battery(Activity a) {
    try {
      android.os.BatteryManager b = (android.os.BatteryManager) a.getSystemService(Context.BATTERY_SERVICE);
      int level = b.getIntProperty(android.os.BatteryManager.BATTERY_PROPERTY_CAPACITY);
      return (level < 0 || level > 100 ? -1 : level) + (b.isCharging() ? " 1" : " 0");
    } catch (Throwable t) { return "-1 0"; }
  }

  public static String powerSaving(Activity a) {
    try {
      PowerManager pm = (PowerManager) a.getSystemService(Context.POWER_SERVICE);
      return pm.isPowerSaveMode() ? "1" : "0";
    } catch (Throwable t) { return "0"; }
  }
}
