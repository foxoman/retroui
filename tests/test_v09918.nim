## 0.99.18, from Dial 2.15 and Ramsa TV 2.9.2 on Maleoon tablets, Now Playing 2.7.1 and the kit's
## CI: a call into the system counted once though the call round it ends in a later frame; the
## screen's change of rate said once; a page's glyphs said by the size `warmText` takes; the
## pictures that failed counted by kind and server; a late frame's stretch named by the memos it
## lies between; an engine of the web view's own, registered; a chart's numbers on a 32-bit system.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, monotimes, times]
import retroui
import retroui/[picture, frameprof, speedlog, htmlview, webnative, symbolize, psd, ttf]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("v0.99.18", W, H)

proc pageOf(text, page: string): string =
  ## (the report's lines for `page`)
  let a = text.find("page " & page & " (first shown at ")   # (0.99.23: its time beside it)
  if a < 0: return ""
  let b = text.find("\npage ", a + 1)
  if b < 0: text[a .. ^1] else: text[a ..< b]

# ---- a call inside another of the system's: counted once, the outer ending a frame later (Dial 2.15) --

block:
  var t0: MonoTime
  var step = 0
  view = proc () =
    inc step
    if step == 2:
      t0 = profBegin("system: notify")
      profiled("system: Java.setSmallIcon"): sleep(4)
    elif step == 3:
      profEnd("system: notify", t0)
    label "calls"
  startSpeedLog()
  run(5)
  stopSpeedLog()
  let log = speedLogText()
  if "  system: notify: " notin log or "  system: Java.setSmallIcon: " in log: echo log
  check "  system: notify: " in log and "  system: Java.setSmallIcon: " notin log,
        "a call inside another of the system's counted under it, the outer ending a frame later"

# ---- the screen's rate changed while counting: said once (Dial 2.15: 144 Hz on one page, 120 on the others) --

var toldHz = 0          # (0.99.23: a change only as the system says it -- here, as the tablet's would)
block:
  view = proc () = discard
  systemRefreshHz = proc (): int {.nimcall, gcsafe.} = {.cast(gcsafe).}: toldHz
  startFrameReport()
  for hz in [144, 144, 120, 120]:
    toldHz = hz
    profFrameBegin()
    profScreen(0, hz)
    profFrameEnd()
  let rates = refreshChangesText()
  check rates.startsWith("144 Hz, 120 Hz from ") and rates.endsWith(" s"),
        "refreshChangesText: the rates and when they changed (" & rates & ")"
  check "the screen changed its rate while counting: 144 Hz, 120 Hz from " in frameReportText(),
        "...a line of the frame report"
  stopFrameReport()
  startFrameReport()
  for i in 0 ..< 3:
    profFrameBegin()
    profScreen(0, 60)
    profFrameEnd()
  check refreshChangesText() == "", "...nothing while it kept one rate"
  stopFrameReport()
  systemRefreshHz = nil

# ---- a page's first frame: its glyphs by the size `warmText` takes (Dial: "size 0.7" for 0.75) ---------

block:
  startFrameReport()
  profPage = "Quarter"
  view = proc () =
    text(20, 20, "Jackdaws love my big sphinx 9", ui.theme.text, style(size = 0.75))
  run(3)
  let page = pageOf(frameReportText(), "Quarter")
  if "size 0.75, " notin page: echo page
  check "size 0.75, " in page and " px: " in page,
        "a page's first frame: its glyphs by the size as style() takes it, and their pixels"
  stopFrameReport()
  profPage = ""

# ---- the pictures that failed: by kind and server (Ramsa TV: five timeouts, five lines) ------------------

check failKind("failed to connect to ktv.im/185.53.179.128 (port 8080) from /192.168.43.174 (port 41434) after 8000ms",
               "http://ktv.im:8080/logo/a.png") == "timed out, ktv.im",
      "failKind: a timeout by its server, no port or address"
check failKind("HTTP 404", "https://img.example.org/p.jpg") == "HTTP 404, img.example.org" and
      failKind("Unable to resolve host \"x.example\": No address associated with hostname",
               "https://x.example/p.png") == "no such host, x.example" and
      failKind("SSL handshake aborted", "https://user@tls.example:443/p") == "TLS, tls.example" and
      failKind("Connection refused", "http://10.0.0.1/p") == "refused, 10.0.0.1" and
      failKind("not a picture it can read", "/tmp/a.png") == "not a picture",
      "...HTTP N, no such host, TLS, refused, not a picture"

# ---- a late frame's stretch named by the memos it lies between (Ramsa TV: Home's memos, 54.7 ms) ---------

block:
  startFrameReport()
  var slow = 0
  view = proc () =
    group "Home":
      memo("home:places", 1):
        label "Places"
      if slow > 0: sleep(40)
      memo("prow:new", 1):
        label "New"
    if slow > 0: dec slow
  run(4)                     # (the memos kept)
  slow = 2
  run(3)                     # (... drawn as kept, the slow code between them)
  let text = frameReportText()
  stopFrameReport()
  let said = "after memo home:places, before memo prow:new" in text
  if not said: echo text
  check said, "a late frame's stretch: after one memo drawn as kept, before the next"

# ---- an engine of the web view's own, registered (0.99.18: the first step to CEF and WPE WebKit) -------

var fakeShown, fakeHidden: int
var fakeUrl: string
proc fakeShow(key: string; r: Rect; url: string; zoom: float) =
  inc fakeShown
  fakeUrl = url
proc fakeHide(key: string) = inc fakeHidden
proc fakeKey(key: string) = discard
proc fakeNav(key: string; what: WebNav) = discard
proc fakeRun(key, js: string) = discard
proc fakeAllow(key: string; hosts: seq[string]) = discard
proc fakeTake(key: string): WebNativeState = WebNativeState(progress: 100, url: "https://example.org/")
proc fakePermit(key: string; allowed: set[WebPermission]) = discard

block:
  registerWebEngine("fake", WebEngineProcs(show: fakeShow, hide: fakeHide, close: fakeKey, nav: fakeNav,
                                           run: fakeRun, allow: fakeAllow, take: fakeTake, snap: fakeKey,
                                           permit: fakePermit))
  check "fake" in webEngineNames(), "registerWebEngine: the engine named among them"
  var draw = true
  view = proc () =
    if draw: discard webView("https://example.org/", 200, key = "w", engineName = "fake")
  run(3)
  check fakeShown >= 1 and fakeUrl == "https://example.org/", "webView(engineName =): the page shown by it"
  draw = false
  run(3)
  check fakeHidden >= 1, "...and hidden by it when no longer drawn"
  webClose("w")

# ---- a 32-bit program's functions named (CI's 32-bit run: apkinfo said none) -----------------------------

when not (defined(windows) or defined(macosx)):     # (a program of ELF's: not Windows' PE, not Mach-O)
  block:
    let me = readElfSymbols(readFile(getAppFilename()))
    var found = false
    for s in me.syms:
      if s.name == "NimMain": found = true
    check me.ok and found, "readElfSymbols: this program's functions, " & $me.syms.len & " (" &
                           $(sizeof(int) * 8) & " bits)"

# ---- what the fuzzers found (CI's nightly, and here) --------------------------------------------------

block:
  let seeds = currentSourcePath().parentDir / "fuzz" / "seeds"
  proc refused(file: string): bool =
    try:
      discard readPsd(readFile(seeds / file))
      false
    except CatchableError: true
  let t0 = getMonoTime()
  discard refused("psd-cmyk-short.psd")     # (an IndexDefect before: read past a plane's end)
  check refused("psd-layer-huge.psd"),
        "readPsd: a CMYK plane cut short read without going past its end; a layer its bytes cannot hold refused"
  # (0.99.33: the sanitizers some 7 times slower -- 200 ms not enough there, the nightly's)
  check (getMonoTime() - t0).inMilliseconds < (when defined(retroSanitized): 1500 else: 200),
        "...at once (a layer of a gigabyte was made first)"
  # (charMap tries no more characters than Unicode has -- a font whose ranges overlap took minutes;
  # a font made right still gives all it asks for)
  let f = parseFace(readFile(currentSourcePath().parentDir.parentDir / "src" / "retroui" / "fonts" / "FreeMono.ttf"))
  check f.charMap(most = 64).len == 64 and f.charMap().len > 1000,
        "charMap: a font made right still gives every character it has"

echo "v0.99.18: ", passed, " checks passed"
