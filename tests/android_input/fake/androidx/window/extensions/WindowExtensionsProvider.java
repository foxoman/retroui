package androidx.window.extensions;
/** (a phone's window extensions, as androidx.window's own interfaces name them: `one` null -- a phone with none) */
public class WindowExtensionsProvider {
  public static Phone one = new Phone();
  public static WindowExtensions getWindowExtensions() { return one; }
}
