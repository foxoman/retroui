## 0.99.19: a page drawn in the app's frame (`webView(..., inFrame = true)`): the engine's
## pictures drawn as the kit's own, the presses, the wheel and the typing over it given to it --
## checked with an engine of the test's own; and what the nightly workflow lost in 0.99.18.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils]
import retroui
import retroui/[htmlview, webnative]
import retroui/uirelays/[input, services]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("v0.99.19", W, H)

# ---- an engine that draws its pages in the app's frame ---------------------------------------------

var framedW, framedH, pictures, shownWindows: int
var framedUrl: string
var said: seq[WebInput]
proc ffShow(key: string; r: Rect; url: string; zoom: float) = inc shownWindows
proc ffKey(key: string) = discard
proc ffNav(key: string; what: WebNav) = discard
proc ffRun(key, js: string) = discard
proc ffAllow(key: string; hosts: seq[string]) = discard
proc ffTake(key: string): WebNativeState = WebNativeState(progress: 100, url: framedUrl)
proc ffPermit(key: string; allowed: set[WebPermission]) = discard
proc ffFrames(): bool = true
proc ffFrame(key: string; w, h: int; url: string; zoom: float) =
  framedW = w
  framedH = h
  framedUrl = url
proc ffPicture(key: string; into: var Bitmap): bool =
  ## (a red page, once, at the size asked)
  if pictures > 0 or framedW == 0: return false
  inc pictures
  into = newBitmap(framedW, framedH)
  for p in into.px.mitems: p = 0xFFCC2020'u32
  into.opaque = true
  changed(into)
  true
proc ffInput(key: string; e: WebInput) = said.add e

proc kinds(): seq[WebInputKind] =
  for e in said: result.add e.kind

block:
  registerWebEngine("framer", WebEngineProcs(show: ffShow, hide: ffKey, close: ffKey, nav: ffNav,
                                             run: ffRun, allow: ffAllow, take: ffTake, snap: ffKey,
                                             permit: ffPermit, frames: ffFrames, frame: ffFrame,
                                             picture: ffPicture, input: ffInput))
  var page: Rect
  view = proc () =
    label "A page in the frame"
    discard webView("https://example.org/", 120, key = "f", engineName = "framer", inFrame = true)
    page = ui.lastRect
  run(3)
  check framedW == page.w and framedH == page.h and framedUrl == "https://example.org/",
        "inFrame: the engine renders the page off the screen at its place's size (" & $framedW & "x" &
        $framedH & ")"
  check shownWindows == 0, "...no window of the system's shown for it"
  check pictures == 1 and px(page.x + page.w div 2, page.y + page.h div 2) == 0xCC2020'u32,
        "...its picture drawn by the kit in the page's place"
  click(page, dx = 30, dy = 40)
  let k = kinds()
  check wiFocus in k and wiDown in k and wiUp in k,
        "a press on it: down and up given to it, the page told it has the keyboard (it is the one control)"
  var at: WebInput
  for e in said:
    if e.kind == wiDown: at = e
  check at.x == 30 and at.y == 40 and at.button == 1, "...where, in the page's pixels: " & $at.x & "," & $at.y
  said.setLen(0)
  typeText("ab")
  run(2)
  var typed = ""
  for e in said:
    if e.kind == wiText: typed.add e.text
  check typed == "ab", "typing with the keyboard there: given to the page (" & typed & ")"
  said.setLen(0)
  key(KeyBackspace)
  run(2)
  var keyed = false
  for e in said:
    if e.kind == wiKey and e.key == KeyBackspace: keyed = true
  check keyed, "...and the keys that type nothing (Backspace)"
  said.setLen(0)
  queue.add Event(kind: MouseWheelEvent, y: -2)
  run(2)
  var dy = 0.0
  for e in said:
    if e.kind == wiWheel: dy += e.dy
  check dy == 2.0, "a wheel's two notches down: the page's content down two (" & $dy & ")"
  webClose("f")

block:
  # (an engine that cannot: the system's view as before)
  registerWebEngine("windowed", WebEngineProcs(show: ffShow, hide: ffKey, close: ffKey, nav: ffNav,
                                               run: ffRun, allow: ffAllow, take: ffTake, snap: ffKey,
                                               permit: ffPermit))
  shownWindows = 0
  view = proc () = discard webView("https://example.org/", 120, key = "g", engineName = "windowed",
                                   inFrame = true)
  run(3)
  check shownWindows >= 1, "inFrame where the engine cannot: its own view, shown as before"
  webClose("g")

# ---- Android's page in the frame: laid under the app's picture, its copies drawn (the WebView faked) --

var relayCalls: seq[string]
var copyVer = 0
var goneLeft = 4                       # (the engine's process went: said by "web.info" 4 times)
proc relayAnswer(name, arg: string): string {.gcsafe, nimcall.} =
  {.cast(gcsafe).}:
    if name notin ["web.info", "web.picture"]: relayCalls.add name & " " & arg
    case name
    of "web.frames", "web.frame": "1"
    of "web.info":
      if goneLeft == 0: return "https://b.example/\tB\t100\t0\t0"
      dec goneLeft
      "https://b.example/\tB\t100\t0\t0\t0\tg\2"
    of "web.picture":
      # (a copy of 4 x 2 pixels, blue, once: its width, height, number, where it starts, then them)
      if copyVer > 0 or arg.endsWith("\t1"): return ""
      copyVer = 1
      var b = newString(20 + 4 * 2 * 4)
      for i, v in [4'i32, 2, 1, 0, 0]: copyMem(addr b[4 * i], unsafeAddr v, 4)
      for i in 0 ..< 8:
        let px = 0xFF2040C0'u32
        copyMem(addr b[20 + 4 * i], unsafeAddr px, 4)
      b
    else: ""

block:
  systemRelays.call = relayAnswer
  useSystemWebView = true
  var page: Rect
  view = proc () =
    discard webView("https://b.example/", 120, key = "a", inFrame = true)
    page = ui.lastRect
  run(4)
  var under, shown, framed = false
  for c in relayCalls:
    if c.startsWith("web.under a\t1"): under = true
    if c.startsWith("web.show a\t"): shown = true
    if c.startsWith("web.frame a\t1"): framed = true
  if not (under and shown and framed): echo relayCalls
  check under and shown and framed,
        "inFrame on Android: the page laid under the app's picture, shown, its copies asked for"
  check copyVer == 1 and px(page.x + 1, page.y + 1) == 0x2040C0'u32,
        "...the copy drawn over its place by the kit"
  # (its engine's process went -- "g", four times within a minute: the app stayed; the page shown,
  # framed again three times, then let be)
  run(200)
  var shows, frames = 0
  for c in relayCalls:
    if c.startsWith("web.show a\t"): inc shows
    if c.startsWith("web.frame a\t1"): inc frames
  if not (goneLeft == 0 and shows == 4 and frames == 4): echo goneLeft, " ", relayCalls
  check goneLeft == 0 and shows == 4 and frames == 4,
        "a page whose engine went (Android's renderer crashed) is shown and framed afresh -- three times a minute at most"
  useSystemWebView = false

# ---- every workflow reads as YAML (0.99.18's nightly ran no job) ----------------------------------

block:
  let dir = currentSourcePath().parentDir.parentDir / ".github" / "workflows"
  var bad: seq[string]
  for f in walkFiles(dir / "*.yml"):
    for line in readFile(f).splitLines:
      let t = line.strip
      if t.startsWith("- name: ") or t.startsWith("name: "):
        let v = t.split("name: ", 1)[1]
        if ": " in v and not (v.startsWith("\"") or v.startsWith("'")): bad.add f.extractFilename & ": " & t
  if bad.len > 0: echo bad
  check bad.len == 0, "no step's name in a workflow with \": \" unquoted (the file would be no YAML)"

echo "v0.99.19: ", passed, " checks passed"
