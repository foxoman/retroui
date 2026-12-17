## 0.99.33's checks: texts kept for one call each in a place of their own (two in one call, the
## second growing the store); a web engine that says when its page changed taken then, not every
## second; the app's shortcuts kept from a page; a page's file input and the engine's new
## capabilities read; pages hidden let go when memory runs short; a sortable row moved with
## Alt+Up and Alt+Down; the palette keeping its choice as results come; what the fuzzers and the
## nightly found (a mail date's zone, NIF's depth).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, hashes, monotimes, times]
import retroui
import retroui/[mime, nif, memwatch, webnative, cff]
import retroui/uirelays/services
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("v0.99.33", W, H)

# ---- texts kept: each in a place of its own ------------------------------------------------------

block keptTexts:
  # (a call with two kept texts, the second new -- the store grown under the first: before 0.99.33
  # the first was read from memory let go of, AddressSanitizer's on RetroBoard)
  proc both(a, b: string): string = a & "|" & b
  var all: seq[string]
  for i in 0 ..< 300:
    all.add both(keptText(i, "first " & $i), keptText(i * 7919, "second " & $i))
  check all[0] == "first 0|second 0" and all[299] == "first 299|second 299",
        "keptText: two in one call, the store growing between them, both right"
  var counted: seq[string]
  view = proc () =
    counted.setLen(0)
    for i in 0 ..< 40:
      counted.add both(countUp(float(i), key = "a" & $i), countUp(float(i * 2), key = "b" & $i))
  run(70)
  check counted.len == 40 and counted[39] == "39|78", "countUp: two in one call, new ones made between them (" &
        counted[^1] & ")"

# ---- a web engine that says when a page changed -------------------------------------------------

var takes = 0
var toldCount = 0
var engKeys: seq[string]
proc eAvail(): bool = true
proc eShow(key: string; r: Rect; url: string; zoom: float) = discard
proc eHide(key: string) = discard
proc eClose(key: string) = discard
proc eNav(key: string; what: WebNav) = discard
proc eRun(key, js: string) = discard
proc eAllow(key: string; hosts: seq[string]) = discard
proc eTake(key: string): WebNativeState =
  inc takes
  result.progress = 100
  for k in engKeys:
    if k == key: result.appKeys.add 0
  engKeys.setLen(0)
proc eSnap(key: string) = discard
proc ePermit(key: string; allowed: set[WebPermission]) = discard
proc eTold(): int = toldCount
var slept: seq[string]
proc eSleep(key: string) = slept.add key

registerWebEngine("told", WebEngineProcs(available: eAvail, show: eShow, hide: eHide, close: eClose,
  nav: eNav, run: eRun, allow: eAllow, take: eTake, snap: eSnap, permit: ePermit, told: eTold,
  sleep: eSleep))

block engineTells:
  var shown = true
  var gotL = false
  view = proc () =
    if shown: discard webView("https://a.example/", height = 200, key = "told1", engineName = "told")
    if hotkeyPressed("Ctrl+L"): gotL = true
  run(20)
  let before = takes
  run(120)                                    # (two seconds of frames, nothing said)
  check takes - before <= 1, "an engine that tells: not asked while it says nothing (" & $(takes - before) & ")"
  inc toldCount
  run(2)
  check takes - before >= 1, "... asked the frame after it said a page changed"
  check wcSuspend in webCapabilities("told") and wcZoom in webCapabilities("told"),
        "webCapabilities: sleep and zoom of an engine that has them"
  # (the app's shortcut, pressed in the page: the app has it as if it had the keys)
  webAppKeys(["Ctrl+L", "F9", "Ctrl+\\"])
  engKeys.add "told1"
  inc toldCount
  run(4)
  check gotL, "webAppKeys: Ctrl+L pressed in the page is the app's"
  # (memory short: a page hidden goes to sleep, its engine asked)
  shown = false
  run(80)
  pretendMemoryPressure(mpCritical)
  run(3)
  pretendMemoryPressure(mpCritical, on = false)
  check "told1" in slept and webSuspended("told1"), "short of memory: a page hidden is put to sleep (" &
        slept.join(",") & ")"
  shown = true
  run(3)
  check not webSuspended("told1"), "... shown again: woken"
  view = proc () = discard
  run(2)

block webState:
  let st = webInfoState("https://a.example/\tA\t100\t1\t0\t0\tK2\x02U1\x03image/*,.pdf\x02")
  check st.appKeys == @[2], "webInfoState: the app's shortcut kept from the page"
  check st.fileAsked and st.fileMultiple and st.fileAccept == "image/*,.pdf", "... a file input pressed"
  var sent: seq[string]
  systemRelays.call = proc (name, arg: string): string {.gcsafe, nimcall.} =
    {.cast(gcsafe).}:
      sent.add name & " " & arg
      ""
  systemRelays.nativeKeyOf = proc (key: int): int {.gcsafe, nimcall.} =
    if key == ord(KeyL): 40 elif key == ord(KeyF9): 139 else: -1
  useSystemWebView = true
  webAppKeys(["Ctrl+L", "Shift+F9", "Ctrl+Q"])
  check "web.keys 40,1\t139,4" in sent, "webAppKeys: Android told each key's code and its Ctrl, Shift (" &
        sent.join(" / ") & ")"
  useSystemWebView = false
  systemRelays.nativeKeyOf = nil

# ---- a sortable row moved by the keys; the palette keeping its choice ----------------------------

block sortKeys:
  var rows = @[SortRow(title: "One"), SortRow(title: "Two"), SortRow(title: "Three")]
  var sel = 0
  var ev: SortEvent
  var r: Rect
  view = proc () =
    ev = sortableList(rows, sel)
    r = ui.lastRect
  run(3)
  click(rect(r.x, r.y, r.w, dp(20)), dx = 30)   # (the first row: chosen, the list has the keys)
  run(2)
  key(KeyDown, {AltPressed})
  run(1)
  check rows[1].title == "One" and sel == 1, "sortableList: Alt+Down moves the chosen row down (" &
        rows[0].title & ", " & rows[1].title & ")"
  key(KeyUp, {AltPressed})
  run(1)
  check rows[0].title == "One" and sel == 0, "... Alt+Up back"

block paletteMore:
  var open = true
  var q = "a"
  var items = @[PaletteItem(title: "Alpha"), PaletteItem(title: "Apple"), PaletteItem(title: "Avocado")]
  var busy = true
  view = proc () = discard commandPalette(open, q, items, busy = busy)
  run(3)
  key(KeyDown)
  run(1)
  key(KeyDown)
  run(1)
  items.add PaletteItem(title: "Almond", weight: 10)   # (a result come late, ranked first)
  busy = false
  run(2)
  var pick = -1
  view = proc () =
    let p = commandPalette(open, q, items)
    if p >= 0: pick = p
  key(KeyEnter)
  run(2)
  check pick == 2, "commandPalette: a result come late does not move the choice (" & $pick & ")"

# ---- what the fuzzers and the nightly found ----------------------------------------------------

block found:
  check parseMailDate("Mon, 3 Nov 2025 14:05:09 +9999999999999999999") > 0,
        "parseMailDate: a zone of 19 digits is no zone, not an overflow"
  check parseMailDate("Mon, 3 Nov 2025 14:05:09 +0400") > 0, "... a zone as it is written still read"
  var deep = ""
  for i in 0 ..< 5000: deep.add "(a "
  var refused = false
  try: discard parseNif(deep)
  except NifError: refused = true
  check refused, "parseNif: trees 5000 deep refused, not the stack run out"
  # a CID font of 65535 glyphs whose FDSelect has 65535 ranges, every other one all of them: 2
  # billion steps before, the fuzzer's 14 seconds
  proc int5(v: int): string = "\x1d" & char((v shr 24) and 255) & char((v shr 16) and 255) &
                                  char((v shr 8) and 255) & char(v and 255)
  const dictLen = 3 * 5 + 2 + 5 + 1 + 5 + 2 + 5 + 2
  let csOff = 4 + 6 + (5 + dictLen) + 2 + 2
  let fdaOff = csOff + 3 + 65536
  let fdsOff = fdaOff + 5
  let dict = int5(1) & int5(2) & int5(0) & "\x0c\x1e" & int5(csOff) & "\x11" & int5(fdaOff) & "\x0c\x24" &
             int5(fdsOff) & "\x0c\x25"
  doAssert dict.len == dictLen
  var font = "\x01\x00\x04\x01" & "\x00\x01\x01\x01\x02A" & "\x00\x01\x01\x01" & char(1 + dictLen) & dict &
             "\x00\x00" & "\x00\x00"
  doAssert font.len == csOff
  font.add "\xff\xff\x01" & repeat('\x01', 65536)            # (65535 glyphs, each empty)
  font.add "\x00\x01\x01\x01\x01"                            # (one font dict, empty)
  font.add "\x03\xff\xff"
  for r in 0 ..< 65535:
    let first = if r mod 2 == 0: 0 else: 65535
    font.add char(first shr 8) & char(first and 255) & "\x00"
  font.add "\x00\x00"
  let t0 = getMonoTime()
  let f = parseCff(font)
  let took = (getMonoTime() - t0).inMilliseconds
  check f != nil and f.fdSelect.len == 65535, "parseCff: the font read (" & $(f != nil) & ")"
  check took < 1000, "parseCff: FDSelect's ranges over each other read once (" & $took & " ms)"

echo "test_v09933: ", passed, " checks passed"
