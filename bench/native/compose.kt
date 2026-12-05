// Jetpack Compose: a LazyColumn of 100,000 rows in three columns, scrolled as bench.nim's "list"
// scene (common.h): 8 dp a frame for 600 frames after a second at rest, a step on each of the
// display's frames (withFrameNanos). Its line of JSON goes to the log:
//
//   adb logcat -s RetroBench
//
// Android Studio's "Empty Activity" (Compose) with this file as its activity
// (android:name=".ComposeBench" in the manifest); a release build, as an app ships. Android 7
// (API 24) or later.
package net.foxoman.retrobench

import android.os.Bundle
import android.os.Process
import android.os.SystemClock
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import java.io.File
import java.util.Locale
import kotlinx.coroutines.delay

const val ROWS = 100_000
const val FRAMES = 600

fun peakKb(): Long =
  // (the most memory the process held: VmHWM)
  File("/proc/self/status").readLines().firstOrNull { it.startsWith("VmHWM:") }
    ?.filter { it.isDigit() }?.toLongOrNull() ?: 0

class ComposeBench : ComponentActivity() {
  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    setContent { Bench { finish() } }
  }
}

@Composable
fun Bench(done: () -> Unit) {
  val state = rememberLazyListState()
  val step = with(LocalDensity.current) { 8.dp.toPx() }
  LaunchedEffect(Unit) {
    withFrameNanos { }                                     // (the first frame drawn)
    val firstMs = SystemClock.elapsedRealtime() - Process.getStartElapsedRealtime()
    delay(1000)
    val cpu0 = Process.getElapsedCpuTime()
    repeat(FRAMES) {
      withFrameNanos { }
      state.scrollBy(step)
    }
    val perFrame = (Process.getElapsedCpuTime() - cpu0) / FRAMES.toDouble()
    Log.i("RetroBench", String.format(Locale.ROOT,
      "{\"kit\":\"Compose\",\"scene\":\"list\",\"startupMs\":%d,\"cpuMsPerFrame\":%.3f,\"peakKb\":%d}",
      firstMs, perFrame, peakKb()))
    done()
  }
  LazyColumn(state = state) {
    items(ROWS) { i ->
      Row {
        Text(String.format(Locale.ROOT, "12:%02d:%02d", i / 60 % 60, i % 60), Modifier.width(90.dp))
        Text(if (i % 7 == 0) "WARN" else "INFO", Modifier.width(60.dp))
        Text("Request $i served in ${i % 97} ms")
      }
    }
  }
}
