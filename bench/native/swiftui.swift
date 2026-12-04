// SwiftUI on macOS: a List of 100,000 rows in three columns (a Table), scrolled as bench.nim's
// "list" scene (common.h): 8 points a frame for 600 frames after a second at rest -- SwiftUI has
// no scroll by points, so its scroll view's NSScrollView is moved, as a hand would.
// swiftc -O -parse-as-library swiftui.swift -o swiftui
import SwiftUI
import AppKit

let started = DispatchTime.now()
func ms(_ a: DispatchTime, _ b: DispatchTime) -> Double { Double(b.uptimeNanoseconds - a.uptimeNanoseconds) / 1e6 }
func cpuMs() -> Double {
  var u = rusage()
  getrusage(RUSAGE_SELF, &u)
  return Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) * 1000 + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1000
}
func peakKb() -> Int {
  var u = rusage()
  getrusage(RUSAGE_SELF, &u)
  return Int(u.ru_maxrss) / 1024
}

struct Row: Identifiable {
  let id: Int
  var time: String { String(format: "12:%02d:%02d", id / 60 % 60, id % 60) }
  var level: String { id % 7 == 0 ? "WARN" : "INFO" }
  var message: String { "Request \(id) served in \(id % 97) ms" }
}
let rows = (0 ..< 100_000).map { Row(id: $0) }

final class Bench {
  var phase = 0, n = 0, firstMs = 0.0, cpu0 = 0.0
  var restUntil = DispatchTime.now()
  func frame() {
    let now = DispatchTime.now()
    switch phase {
    case 0:
      firstMs = ms(started, now)
      restUntil = DispatchTime(uptimeNanoseconds: now.uptimeNanoseconds + 1_000_000_000)
      phase = 1
    case 1:
      if now >= restUntil { phase = 2; n = 0; cpu0 = cpuMs() }
    case 2:
      if let sv = Bench.scrollView() {
        var o = sv.contentView.bounds.origin
        o.y += 8
        sv.contentView.scroll(to: o)
        sv.reflectScrolledClipView(sv.contentView)
        sv.displayIfNeeded()
      }
      n += 1
      if n >= 600 {
        print("{\"kit\":\"SwiftUI\",\"scene\":\"list\",\"startupMs\":\(Int(firstMs)),\"cpuMsPerFrame\":\(String(format: "%.3f", (cpuMs() - cpu0) / 600)),\"peakKb\":\(peakKb())}")
        fflush(stdout)
        exit(0)
      }
    default: break
    }
  }
  static func scrollView() -> NSScrollView? {
    func find(_ v: NSView) -> NSScrollView? {
      if let s = v as? NSScrollView { return s }
      for c in v.subviews { if let s = find(c) { return s } }
      return nil
    }
    return NSApp.windows.first.flatMap { $0.contentView.flatMap(find) }
  }
}
let bench = Bench()

@main
struct ListApp: App {
  var body: some Scene {
    WindowGroup {
      Table(rows) {
        TableColumn("Time", value: \.time).width(90)
        TableColumn("Level", value: \.level).width(60)
        TableColumn("Message", value: \.message)
      }
      .frame(width: 800, height: 600)
      .onAppear {
        // (each of the display's frames: one step)
        Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { _ in bench.frame() }
        NSApp.activate(ignoringOtherApps: true)
      }
    }
  }
}
