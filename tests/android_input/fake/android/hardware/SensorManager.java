package android.hardware;
/** (a phone with a hinge's sensor, or none: `hinge`) */
public class SensorManager {
  public static final int SENSOR_DELAY_UI = 2;
  public static final SensorManager one = new SensorManager();
  public static boolean hinge;
  public static float at = 90;
  public static SensorEventListener on;
  public Sensor getDefaultSensor(int type) { return hinge && type == 36 ? new Sensor() : null; }
  public boolean registerListener(SensorEventListener l, Sensor s, int rate) { on = l; turn(at); return true; }
  public void unregisterListener(SensorEventListener l) { if (on == l) on = null; }
  public static void turn(float a) { at = a; if (on != null) on.onSensorChanged(new SensorEvent(a)); }
}
