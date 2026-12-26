package android.content;
public class SharedPreferences {
  final java.util.HashMap<String, Integer> m = new java.util.HashMap<String, Integer>();
  public int getInt(String k, int d) { return m.containsKey(k) ? m.get(k) : d; }
  public boolean had() { return !m.isEmpty(); }
  public Editor edit() { return new Editor(); }
  public class Editor {
    public Editor putInt(String k, int v) { m.put(k, v); return this; }
    public void apply() { }
  }
}
