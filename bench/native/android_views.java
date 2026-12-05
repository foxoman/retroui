// Android's own Views: a ListView of 100,000 rows in three columns, scrolled as bench.nim's "list"
// scene (common.h): 8 dp a frame for 600 frames after a second at rest, a step on each of the
// display's frames (Choreographer). Its line of JSON goes to the log:
//
//   adb logcat -s RetroBench
//
// One activity and no libraries: Android Studio's "Empty Views Activity" with this file as its
// activity (android:name=".ViewsBench" in the manifest), or javac against android.jar, d8 and
// aapt2 by hand. Android 7 (API 24) or later.
package net.foxoman.retrobench;

import android.app.Activity;
import android.os.Bundle;
import android.os.Process;
import android.os.SystemClock;
import android.util.Log;
import android.view.Choreographer;
import android.view.View;
import android.view.ViewGroup;
import android.widget.BaseAdapter;
import android.widget.LinearLayout;
import android.widget.ListView;
import android.widget.TextView;
import java.io.BufferedReader;
import java.io.FileReader;
import java.util.Locale;

public class ViewsBench extends Activity implements Choreographer.FrameCallback {
  static final int ROWS = 100000, FRAMES = 600;
  ListView list;
  int phase = 0, n = 0, step;
  long firstMs, restUntil, cpu0;

  static long peakKb() {
    // (the most memory the process held: VmHWM)
    try (BufferedReader r = new BufferedReader(new FileReader("/proc/self/status"))) {
      for (String l; (l = r.readLine()) != null; )
        if (l.startsWith("VmHWM:")) return Long.parseLong(l.replaceAll("[^0-9]", ""));
    } catch (Exception e) { }
    return 0;
  }

  static class Holder { TextView time, level, message; }

  @Override protected void onCreate(Bundle b) {
    super.onCreate(b);
    final float dp = getResources().getDisplayMetrics().density;
    step = Math.round(8 * dp);
    list = new ListView(this);
    list.setAdapter(new BaseAdapter() {
      public int getCount() { return ROWS; }
      public Object getItem(int i) { return i; }
      public long getItemId(int i) { return i; }
      public View getView(int i, View v, ViewGroup parent) {
        Holder h;
        if (v == null) {
          LinearLayout row = new LinearLayout(ViewsBench.this);
          h = new Holder();
          h.time = new TextView(ViewsBench.this);
          h.level = new TextView(ViewsBench.this);
          h.message = new TextView(ViewsBench.this);
          row.addView(h.time, new LinearLayout.LayoutParams(Math.round(90 * dp), -2));
          row.addView(h.level, new LinearLayout.LayoutParams(Math.round(60 * dp), -2));
          row.addView(h.message, new LinearLayout.LayoutParams(0, -2, 1));
          row.setTag(h);
          v = row;
        } else h = (Holder) v.getTag();
        h.time.setText(String.format(Locale.ROOT, "12:%02d:%02d", i / 60 % 60, i % 60));
        h.level.setText(i % 7 == 0 ? "WARN" : "INFO");
        h.message.setText("Request " + i + " served in " + (i % 97) + " ms");
        return v;
      }
    });
    setContentView(list);
    Choreographer.getInstance().postFrameCallback(this);
  }

  @Override public void doFrame(long frameNanos) {
    long now = SystemClock.elapsedRealtime();
    if (phase == 0) {
      firstMs = now - Process.getStartElapsedRealtime();
      restUntil = now + 1000;
      phase = 1;
    } else if (phase == 1) {
      if (now >= restUntil) { phase = 2; n = 0; cpu0 = Process.getElapsedCpuTime(); }
    } else {
      list.scrollListBy(step);
      if (++n >= FRAMES) {
        double perFrame = (Process.getElapsedCpuTime() - cpu0) / (double) FRAMES;
        Log.i("RetroBench", String.format(Locale.ROOT,
            "{\"kit\":\"Android Views\",\"scene\":\"list\",\"startupMs\":%d,\"cpuMsPerFrame\":%.3f,\"peakKb\":%d}",
            firstMs, perFrame, peakKb()));
        finish();
        return;
      }
    }
    Choreographer.getInstance().postFrameCallback(this);
  }
}
