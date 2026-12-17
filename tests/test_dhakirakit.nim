## What Dhakira's second brief asked of the kit (0.99.34): a page in a column of a reading width
## (`scrollPage`), a scheme from three colors with every color readable (`harmonyScheme`), the light
## and dark pair followed by the kit (`schemePair`), a root or administrator's answer that wakes the
## frame by itself, the work with no window -- at the boot (`onBoot`), a tile (`onTile`), a service
## started again --, a service's ticks, Android's calls against a fake Java side (the service, the
## boot's switch, a tile's state), the processes an app reads through root (`parseOthers`), a home
## screen widget's picture.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/[os, strutils, atomics]
import retroui {.all.}   # (widgetPictureNow: the picture drawn here, as Android's side would be given it)
import retroui/[bgcheck {.all.}, service {.all.}, sysmon, admin, imaging, dashboard]
import retroui/uirelays/services
from retroui/uirelays/input import inputRelays
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

setTestMode(true)            # (the user's log-on items left alone: runAtBoot changes nothing)
fakeDriver()
startApp("Dhakira's kit", W, H)

# ---- a page in a column of a reading width -------------------------------------------------------

block scrollPageColumn:
  var at, wide: Rect
  var narrow: Rect
  view = proc () =
    scrollPage("p1"):
      label "In the column"
      at = ui.lastRect
    scrollPage("p2", 300, -1, 16):
      label "A narrower one"
      narrow = ui.lastRect
  run(3)
  wide = at
  check wide.x > 0 and wide.x + wide.w <= W, "a page's parts within the window, margins at the sides (" & $wide & ")"
  check abs(narrow.x - (W - dp(300)) div 2) <= dp(16) and narrow.x > wide.x + dp(100),
        "maxW: a column of 300 in the middle (" & $narrow & ")"
  view = proc () = label "Dhakira"

# ---- a scheme from three colors ---------------------------------------------------------------------

block schemes:
  for (accent, paper, ink, dark) in [(color(0, 128, 114), color(244, 241, 234), color(22, 34, 36), false),
                                     (color(52, 211, 178), color(9, 14, 15), color(226, 236, 233), true),
                                     (color(255, 214, 0), color(255, 255, 255), color(20, 20, 20), false)]:
    let t = harmonyScheme(accent, paper, ink, dark)
    let what = (if dark: "dark " else: "light ") & $accent
    check t.window == paper and t.text == ink and t.select == accent, what & ": its three colors where they go"
    check contrastOf(t.text, t.window) >= 4.5 and contrastOf(t.fieldText, t.field) >= 4.5,
          what & ": its text readable on the window and in a field"
    check contrastOf(t.link, t.window) >= 4.5, what & ": a link readable (" &
          formatFloat(contrastOf(t.link, t.window), ffDecimal, 1) & ")"
    check contrastOf(t.gray, t.window) >= 3 and contrastOf(t.good, t.window) >= 3 and
          contrastOf(t.warn, t.window) >= 3 and contrastOf(t.bad, t.window) >= 3,
          what & ": gray and the states readable as large text and icons"
    check contrastOf(t.selectText, t.select) >= 3, what & ": a chosen row's text on the accent"

block pair:
  let l = harmonyScheme(color(0, 128, 114), color(244, 241, 234), color(22, 34, 36), false)
  let d = harmonyScheme(color(52, 211, 178), color(9, 14, 15), color(226, 236, 233), true)
  putEnv("RETRO_SYSTEM_DARK", "1")
  schemePair(l, d)
  run(2)
  check ui.theme == d, "the system dark: the pair's dark one, the app comparing nothing"
  schemePair(l, d, followSystem = false, useDark = false)
  run(2)
  check ui.theme == l, "the user's choice over the system's: light"
  putEnv("RETRO_SYSTEM_DARK", "0")
  schemePair(l, d)
  run(2)
  check ui.theme == l, "following the system again"
  delEnv("RETRO_SYSTEM_DARK")

# ---- a root or administrator's answer brings the frame ------------------------------------------------

block adminWakes:
  var wakes = 0
  let before = inputRelays.interruptWaitEvent
  inputRelays.interruptWaitEvent = proc () {.gcsafe.} =
    {.cast(gcsafe).}: inc wakes
  var r = runAsAdmin("wake", "/no/such/program")
  check r.state == adWaiting, "asked: waiting"
  for i in 0 ..< 200:
    if wakes > 0: break
    sleep(10)
  check wakes > 0, "its answer woke the window -- no wakeIn of the app's to poll it"
  r = runAsAdmin("wake", "/no/such/program")
  check r.state != adWaiting, "... and the frame it brought has it (" & $r.state & ")"
  inputRelays.interruptWaitEvent = before

# ---- work with no window: the boot, a tile, a service started again ------------------------------------

var booted, tiled: Atomic[int]
var lastTile = ""
proc atBoot() {.nimcall, gcsafe.} = booted.atomicInc
proc atTile(a: string) {.nimcall, gcsafe.} =
  {.cast(gcsafe).}: lastTile = a
  tiled.atomicInc

block headless:
  check retroHeadlessCall("boot", "") == 0, "no boot work registered: nothing runs"
  onBoot(atBoot)
  onTile(atTile)
  check retroHeadlessCall("boot", "") == 1 and booted.load == 1, "the boot's work run as the system's side asks"
  check retroHeadlessCall("tile", "swap") == 1 and tiled.load == 1 and lastTile == "swap",
        "a tile's press: its work with the tile's action"
  check retroHeadlessCall("nothing", "") == 0, "what is no one's: nothing"
  check canRunAtBoot() and not runAtBoot(true), "a computer can run it at log-on; a test's run changes nothing of the user's"

var tickCount: Atomic[int]
proc tick() {.nimcall, gcsafe.} = tickCount.atomicInc

block serviceTicks:
  check not canRunService() and not startService("Watching", "..."), "a computer: no service (not here)"
  onServiceTick(100, tick)
  check retroHeadlessCall("service", "") == 1 and serviceRunning(), "a service started again by the system: it runs"
  sleep(450)
  check tickCount.load >= 2, "its ticks run on their own thread, the window or not (" & $tickCount.load & ")"
  stopService()
  let n = tickCount.load
  sleep(300)
  check not serviceRunning() and tickCount.load <= n + 1, "stopped: no more ticks"

# ---- Android's side, through a fake Java answering as tools/android/*.java do -------------------------

var calls: seq[seq[string]]
systemRelays.call = proc (name, arg: string): string {.gcsafe, nimcall.} =
  {.cast(gcsafe).}:
    var f = @[name]
    for x in arg.split('\t'): f.add x
    calls.add f
    if name == "native.static" and f.len > 2:
      case f[2]
      of "start", "update", "stop", "enable", "state", "present": "strue"
      else: "n"
    else: "n"

proc lastStatic(cls, member: string): seq[string] =
  for i in countdown(calls.high, 0):
    if calls[i].len > 2 and calls[i][0] == "native.static" and calls[i][1] == cls and calls[i][2] == member:
      return calls[i]

block androidGlue:
  check androidStart("Dhakira", "Memory 62 %", "", "Stop"), "the service started: RetroService.start"
  let s = lastStatic("org.retro.RetroService", "start")
  check s.len > 0 and "Dhakira" in s.join(" ") and "Memory 62 %" in s.join(" "), "... with its words"
  check androidUpdate("Dhakira", "Memory 70 %", 40) and "70 %" in lastStatic("org.retro.RetroService", "update").join(" "),
        "its words now: RetroService.update"
  check androidStop(), "stopped: RetroService.stop"
  check androidBoot(true) and lastStatic("org.retro.RetroBoot", "enable").len > 0, "the boot's switch: RetroBoot.enable"
  check androidTile("swap", true, "On") and "swap" in lastStatic("org.retro.RetroTile", "state").join(" "),
        "a tile's state: RetroTile.state"
  systemRelays.call = nil

# ---- the processes an app reads through root --------------------------------------------------------

block processes:
  let text = "  PID  PPID   RSS NAME\n  1     0  9216 init\n 4021  612 183040 com.android.chrome\n" &
             " 5120  612 51200 net.foxoman.dhakira:watch\n---\n/proc/4021/status:VmSwap:\t   20480 kB\n" &
             "/proc/1/status:VmSwap:\t       0 kB\n---\nFilename\tType\tSize\tUsed\tPriority\n" &
             "/data/local/dhakira.swap file 2097148 1024 -2\n---\nsome avg10=1.25 avg60=0.80 avg300=0.40 total=1\n"
  let s = Sample(pressure: -1)
  let ps = parseOthers(text, s)
  check ps.len == 3 and ps[1].pid == 4021 and ps[1].memory == 183040 * 1024 and ps[1].swapped == 20480 * 1024,
        "each process with its memory and its swap"
  check ps[0].package == "" and ps[1].package == "com.android.chrome" and ps[2].package == "net.foxoman.dhakira",
        "an app's package by its name (a program of the system's none)"
  check s.swaps.len == 1 and s.swaps[0].name == "/data/local/dhakira.swap" and abs(s.pressure - 1.25) < 1e-9,
        "what Android hides of the swap areas and the pressure, read with them"
  check canListProcesses(), "a computer lists every process"

# ---- a home screen widget's picture -----------------------------------------------------------------

block widgetPicture:
  discard widgetPictureNow("test", 120, 120, proc () =
    discard ringProgress(62, 0, 100, size = 100, caption = "in use", name = "Memory"))
  let path = dataDir("widget") / "retro-widget-test.png"
  check fileExists(path), "the widget's picture drawn off the screen and written"
  let b = decodePng(readFile(path))
  var colored = 0
  for p in b.px:
    if (p shr 24) > 0 and ((p shr 16) and 255) != ((p shr 8) and 255): inc colored
  check b.w == 120 * pxScale and colored > 100, "... the ring in it (" & $colored & " colored pixels)"
  removeFile(path)

# ---- the Java and the manifest retroapk writes for them, as the sources have them ------------------

block sources:
  let root = currentSourcePath().parentDir.parentDir
  let apk = readFile(root / "src" / "retroapk.nim")
  let svc = readFile(root / "tools" / "android" / "RetroService.java")
  let tile = readFile(root / "tools" / "android" / "RetroTile.java")
  let boot = readFile(root / "tools" / "android" / "RetroBoot.java")
  let glue = readFile(root / "src" / "retroui" / "uirelays" / "drivers" / "android_glue.c")
  check "0x40000000" in svc and "org.retro.RetroService" in apk and "PROPERTY_SPECIAL_USE_FGS_SUBTYPE" in apk and
        "FOREGROUND_SERVICE_SPECIAL_USE" in apk, "the service: of the special use kind on Android 14, its reason said"
  check "\"org.retro.tileAction\"" in tile and "\"org.retro.tileAction\"" in apk and "BIND_QUICK_SETTINGS_TILE" in apk and
        "RetroTile$T" in apk, "a tile: its action in its manifest entry, read by RetroTile"
  check "BOOT_COMPLETED" in boot and "org.retro.RetroBoot" in apk and "RECEIVE_BOOT_COMPLETED" in apk,
        "the boot: its receiver, its permission"
  check "uirelays_headless_call" in glue and "keepWithoutActivity(a, 0)" in glue,
        "the glue: work with no window; the activity going while a service runs leaves the app"

echo "dhakirakit: ", passed, " checks passed"
