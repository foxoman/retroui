package android.os;
public class Handler {
  static final java.util.ArrayList<Runnable> later = new java.util.ArrayList<Runnable>();
  static final java.util.ArrayList<Long> when = new java.util.ArrayList<Long>();
  static long now;
  public Handler(Looper l) { }
  public boolean post(Runnable r) { r.run(); return true; }
  public boolean postDelayed(Runnable r, long ms) { later.add(r); when.add(now + ms); return true; }
  public void removeCallbacks(Runnable r) {
    for (int i = later.size() - 1; i >= 0; i--) if (later.get(i) == r) { later.remove(i); when.remove(i); }
  }
  /** `ms` go by: what waited for its moment runs, the soonest first. */
  public static void moment(long ms) {
    long end = now + ms;
    while (true) {
      int k = -1;
      for (int i = 0; i < later.size(); i++) if (when.get(i) <= end && (k < 0 || when.get(i) < when.get(k))) k = i;
      if (k < 0) break;
      now = when.remove(k);
      later.remove(k).run();
    }
    now = end;
  }
}
