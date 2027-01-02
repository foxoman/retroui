## 0.99.61: a thread asked for by a frame or a key -- the system refusing it is an answer at once, not 50 ms later --, ...
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, monotimes, times, exitprocs, strutils, locks]
import retroui, retroui/[threadstart, htmlview, webnative, downloads]
from retroui/uirelays/services import dataDir, ownDataDir
import harness

# ---- this program again, ending by an exception nobody catches (below) ----
if paramCount() > 0 and paramStr(1) == "ends":
  var words = @["one", "two"]
  proc may(n: int): string =
    if n > 5: raise newException(IOError, "no room")
    words[n]
  addExitProc(proc () = writeFile(paramStr(2), may(0) & " " & may(1)))
  addExitProc(proc () {.noconv.} = discard may(1))
  keepState("words", words)
  words.add "three"
  discard may(9)

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

# ---- a system that refuses threads (Linux: no room left for their stacks) -----------------------------------
when defined(linux) and not defined(android) and sizeof(int) == 8:      # (32 bits: a stack is smaller than what the program itself asks for)
  import std/posix
  var limitAs {.importc: "RLIMIT_AS", header: "<sys/resource.h>".}: cint
  proc ms(body: proc ()): float =
    let t0 = getMonoTime()
    body()
    float((getMonoTime() - t0).inNanoseconds) / 1e6
  proc nothing() {.thread.} = discard
  proc pagesNow(): int =
    let f = open("/proc/self/statm")
    defer: f.close()
    let l = f.readLine()
    for c in l:
      if c == ' ': break
      result = result * 10 + ord(c) - ord('0')
  # (0.99.63: the C library keeps the stacks of threads that ended, and a new one has such a stack with no room asked for:
  # they are all taken first, and it is tried again when one ended meanwhile)
  var gate: Lock
  initLock(gate)
  proc held() {.thread.} =
    {.cast(gcsafe).}: withLock gate: discard
  var holders: array[40, Thread[void]]
  acquire(gate)
  block:
    var was, tight: RLimit
    discard getrlimit(limitAs, was)
    tight = was
    var t, u: Thread[void]
    var once, again, waited = 0.0
    var a, b, c = true
    for attempt in 0 .. 3:
      for h in 0 ..< 10: createThread(holders[attempt * 10 + h], held)
      # (room for the program's own small needs, none for a thread's stack of megabytes)
      tight.rlim_cur = pagesNow() * 4096 + 1500 * 1024
      doAssert setrlimit(limitAs, tight) == 0
      once = ms(proc () = a = startThread(t, nothing, wait = false))
      again = ms(proc () = b = startThread(t, nothing, wait = false))
      waited = ms(proc () = c = startThread(u, nothing))
      discard setrlimit(limitAs, was)
      if not (a or b or c) or attempt == 3:
        break
      if a or b: joinThread(t)
      if c: joinThread(u)
      sleep(1050)
    check not a and not b and not c, "no room for a thread: refused"
    check once < 5 and again < 5, "asked for once: answered in " & $int(max(once, again) * 1000) & " us"
    check waited >= 48, "... waited for where nothing draws: " & $int(waited) & " ms"
    sleep(1050)
    check startThread(t, nothing, wait = false), "... and there again once there is room"
    joinThread(t)
  release(gate)
  for h in holders.mitems:
    if h.running: joinThread(h)

# ---- a web view (from Rate Monitor): scrolled away, and settings made before it is first shown ----------------
when not defined(retroNoHtml):
  import std/[strutils, tables, sequtils]
  var
    did: seq[string]
    at: Rect
    kept: Table[string, string]
  proc wShow(key: string; r: Rect; url: string; zoom: float) {.nimcall.} =
    did.add "show"
    at = r
  proc wHide(key: string) {.nimcall.} = did.add "hide"
  proc wKey(key: string) {.nimcall.} = discard
  proc wNav(key: string; what: WebNav) {.nimcall.} = discard
  proc wRun(key, js: string) {.nimcall.} = did.add "run"
  proc wAllow(key: string; hosts: seq[string]) {.nimcall.} = discard
  proc wTake(key: string): WebNativeState {.nimcall.} = WebNativeState(url: "https://a.test/", progress: 100)
  proc wPermit(key: string; allowed: set[WebPermission]) {.nimcall.} = discard
  proc wSet(key, name, value: string) {.nimcall.} =
    did.add "set " & name
    kept[name] = value
  registerWebEngine("made", WebEngineProcs(show: wShow, hide: wHide, close: wKey, suspend: wKey, nav: wNav,
    run: wRun, allow: wAllow, take: wTake, snap: wKey, permit: wPermit, setting: wSet))
  block:
    fakeDriver()
    startApp("v09961", W, H)
    var down = 0            # (how far the page is scrolled)
    var hidden = false
    view = proc () =
      pushFrame(rect(0, -down, 300, 4000))
      block:
        let ev {.cursor.} = webView("https://a.test/", height = 100, key = "card", engineName = "made")
        hidden = ev.hidden
      discard popFrame()
    proc frames() = run(3)
    webUserAgent("card", "Rates/1.0")
    webDesktopMode("card", true)
    check did.len == 0, "settings before the first view: kept"
    down = 3000
    frames()
    check hidden and "show" notin did and kept.getOrDefault("ua") == "Rates/1.0" and kept.getOrDefault("desktop") == "1",
          "... and sent as the view gets its engine; scrolled away it says it is hidden, and is not made"
    did.setLen(0)
    webUserAgent("card", "Rates/1.0")
    check did.len == 0, "the same setting again: not sent, no page loaded again"
    webRun("card", "1 + 1")
    frames()
    check hidden and did.count("show") == 1 and did.count("run") == 1 and at.x + at.w <= 0,
          "a script run in it: made beside the window, and run"
    did.setLen(0)
    frames()
    check "hide" notin did, "... kept so while scripts are run in it"
    harness.ticks += 16_000
    frames()
    check did == @["hide"], "15 seconds after the last it waits again"
    down = 0
    did.setLen(0)
    frames()
    check not hidden and "show" in did and at.x >= 0 and at.y >= 0, "scrolled back: shown where it is"
    webClose("card")
    stopApp()

# ---- an on-screen keyboard tried on a computer (from Daftar) -------------------------------------------------
block:
  fakeDriver()
  var first, last = ""
  var done: Rect
  var boxes: array[2, Rect]
  view = proc () =
    discard button("Done")
    done = ui.lastRect
    scrollPage "keyboard":
      edit first
      boxes[0] = ui.lastRect
      space(H - 160)
      edit last
      boxes[1] = ui.lastRect
  startApp("keyboard", W, H)
  run(3)
  click(done)
  simulateKeyboard(200)
  run(3)
  check not keyboardUp() and ui.bottom == H, "a keyboard tried: none while no box has the focus"
  click(boxes[1])
  run(6)
  check keyboardUp() and keyboardRect() == rect(0, H - 200, W, 200) and popupFoot() == H - 200,
        "a box pressed: it takes the window's foot"
  check boxes[1].y + boxes[1].h <= H - 200, "... and the box is above it (" & $boxes[1].y & ")"
  let was = ui.focus
  click(rect(40, H - 60, 30, 30))
  run(2)
  check ui.focus == was and keyboardUp(), "a press on its keys is not the app's"
  typeText("a")
  run(1)
  check last == "a" and first == "", "... what is typed is the box's"
  click(done)
  run(4)
  check not keyboardUp() and ui.bottom == H, "the focus elsewhere: it goes"
  simulateKeyboard(0)
  stopApp()

# ---- an app ended by an exception (the nightly run's faults: androidapis on a full disk) --------------------
when not defined(wasm) and not defined(android) and not defined(ios):
  import std/osproc
  block:
    let home = getTempDir() / "retro-v09961-ends"
    removeDir(home)
    createDir(home)
    for v in ["XDG_DATA_HOME", "APPDATA", "HOME"]: putEnv(v, home)
    delEnv("RETRO_TEST")
    let (said, code) = execCmdEx(quoteShellCommand([getAppFilename(), "ends", home / "ends.txt"]))
    check code == 1 and "no room" in said and "SIG" notin said, "an exception nobody caught: said, and no crash after it (" & $code & ": " & said & ")"
    check fileExists(home / "ends.txt") and readFile(home / "ends.txt") == "one two", "... every exit proc of the app's run"
    # (its state: kept as at any end, in a folder of this program's own)
    let own = ownDataDir() / "state" / "words.nif"
    check ownDataDir() != dataDir("") and fileExists(own), "... its state kept, in its own folder"
    let was = stateFolder
    check statePath("words") == own, "statePath says so"
    setTestMode(false)
    check restoreState("words", @["none"]) == @["one", "two", "three"], "... and read back"
    # (a state kept by a release before this one, in the folder all apps have theirs in)
    removeFile(own)
    createDir(dataDir("") / "state")
    writeFile(dataDir("") / "state" / "words.nif", toNif(@["old"]))
    check restoreState("words", @["none"]) == @["old"], "one kept by an older release is read until there is a new one"
    createDir(dataDir("") / ".downloads")
    writeFile(dataDir("") / ".downloads" / "films.list", "a\thttp://127.0.0.1:1/a\t/tmp/a\tA\t2\t5\t\n")
    let d = openDownloads("films")
    check d.items.len == 1 and d.items[0].title == "A", "a list of downloads too"
    setTestMode()
    stateFolder = was
    removeDir(home)

echo "test_v09961: ", passed, " checks"
