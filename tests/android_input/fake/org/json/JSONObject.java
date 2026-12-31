package org.json;
/** (enough of it: names and plain values) */
public class JSONObject {
  final StringBuilder b = new StringBuilder();
  public JSONObject put(String k, Object v) {
    b.append(b.length() > 0 ? "," : "").append('"').append(k).append("\":");
    if (v instanceof String) b.append('"').append(v).append('"'); else b.append(v);
    return this;
  }
  public JSONObject put(String k, double v) { return put(k, (Object) Double.valueOf(v)); }
  public String toString() { return "{" + b + "}"; }
}
