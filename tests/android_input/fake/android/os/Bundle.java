package android.os;
public class Bundle {
  final java.util.LinkedHashMap<String, Object> all = new java.util.LinkedHashMap<String, Object>();
  public Bundle with(String k, Object v) { all.put(k, v); return this; }
  public java.util.Set<String> keySet() { return all.keySet(); }
  public Object get(String k) { return all.get(k); }
}
