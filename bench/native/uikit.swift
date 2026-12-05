// UIKit on iOS: a UITableView of 100,000 rows in three columns, scrolled as bench.nim's "list"
// scene (common.h): 8 points a frame for 600 frames after a second at rest, a step on each of
// the display's frames (CADisplayLink). Its line of JSON on the standard output:
//
//   xcrun simctl launch --console booted net.foxoman.retrobench     (a simulator)
//
// Xcode's "App" template (UIKit, no storyboard: its scene's delegate removed) with this file as
// its only source; a release build, on a phone for a phone's figures. iOS 13 or later.
import UIKit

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
  return Int(u.ru_maxrss) / 1024            // (bytes on Apple's systems)
}

final class RowCell: UITableViewCell {
  let time = UILabel(), level = UILabel(), message = UILabel()
  override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
    super.init(style: style, reuseIdentifier: reuseIdentifier)
    for l in [time, level, message] { contentView.addSubview(l) }
  }
  required init?(coder: NSCoder) { fatalError() }
  override func layoutSubviews() {
    super.layoutSubviews()
    let b = contentView.bounds
    time.frame = CGRect(x: 8, y: 0, width: 90, height: b.height)
    level.frame = CGRect(x: 98, y: 0, width: 60, height: b.height)
    message.frame = CGRect(x: 158, y: 0, width: b.width - 166, height: b.height)
  }
}

final class ListController: UITableViewController {
  var phase = 0, n = 0, firstMs = 0.0, cpu0 = 0.0
  var restUntil = DispatchTime.now()

  override func viewDidLoad() {
    super.viewDidLoad()
    tableView.register(RowCell.self, forCellReuseIdentifier: "row")
    tableView.rowHeight = 20
    CADisplayLink(target: self, selector: #selector(frame)).add(to: .main, forMode: .common)
  }
  override func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { 100_000 }
  override func tableView(_ t: UITableView, cellForRowAt p: IndexPath) -> UITableViewCell {
    let c = t.dequeueReusableCell(withIdentifier: "row", for: p) as! RowCell
    let i = p.row
    c.time.text = String(format: "12:%02d:%02d", i / 60 % 60, i % 60)
    c.level.text = i % 7 == 0 ? "WARN" : "INFO"
    c.message.text = "Request \(i) served in \(i % 97) ms"
    return c
  }

  @objc func frame(_ link: CADisplayLink) {
    let now = DispatchTime.now()
    switch phase {
    case 0:
      firstMs = ms(started, now)
      restUntil = DispatchTime(uptimeNanoseconds: now.uptimeNanoseconds + 1_000_000_000)
      phase = 1
    case 1:
      if now >= restUntil { phase = 2; n = 0; cpu0 = cpuMs() }
    default:
      tableView.contentOffset.y += 8
      n += 1
      if n >= 600 {
        print("{\"kit\":\"UIKit\",\"scene\":\"list\",\"startupMs\":\(Int(firstMs)),\"cpuMsPerFrame\":\(String(format: "%.3f", (cpuMs() - cpu0) / 600)),\"peakKb\":\(peakKb())}")
        fflush(stdout)
        exit(0)
      }
    }
  }
}

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
  var window: UIWindow?
  func application(_ app: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
    window = UIWindow(frame: UIScreen.main.bounds)
    window?.rootViewController = ListController(style: .plain)
    window?.makeKeyAndVisible()
    return true
  }
}
