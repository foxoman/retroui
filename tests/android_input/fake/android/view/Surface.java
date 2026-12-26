package android.view;
public class Surface {
  final String name;
  public boolean valid = true;
  public Surface(String n) { name = n; }
  public boolean isValid() { return valid; }
  @Override public String toString() { return name; }
}
