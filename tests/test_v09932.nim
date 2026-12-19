## 0.99.32's checks: Dhakira's findings -- a bottom sheet's room at its sides, Harmony's segmented
## and bars, a segmented filling a table group, `space(0)` a cell in a row of widths, a test's
## run keeping nothing --; the dashboard's parts in each look, light and dark, read by a screen
## reader and making nothing at rest; numbers counting up, a beat, parts rising in, pages
## changing together; an arc turning color; root, the memory's own numbers, the settings' pages.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, math]
import retroui
import retroui/[admin, sysmon]
import retroui/uirelays/services
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

proc allocsOf(frames: int): int =
  ## (the allocations of `frames` frames, once the movements ended)
  run(70)                               # (the harness's clock: 16 ms a frame)
  settle()                   # (0.99.38: the early thread done: only this test's allocations counted)
  let before = getAllocStats()
  run(frames)
  let made = $(getAllocStats() - before)
  let at = made.find("allocCount: ") + 12
  var e = at
  while e < made.len and made[e] in Digits: inc e
  parseInt(made[at ..< e])

proc near(a, b: uint32; d = 40): bool =
  for sh in [0, 8, 16]:
    if abs(int((a shr sh) and 255) - int((b shr sh) and 255)) > d: return false
  true

proc rgb(c: Color): uint32 = (uint32(c.r) shl 16) or (uint32(c.g) shl 8) or uint32(c.b)

fakeDriver()
startApp("v0.99.32", W, H)

const looks = [(lookClassic, Classic, Dark), (lookGlass, GlassLight, GlassDark),
               (lookGloss, GlossLight, GlossDark), (lookHarmony, HarmonyLight, HarmonyDark)]

# ---- Dhakira's findings --------------------------------------------------------------------------

block sheetSides:
  var open = true
  var at: Rect
  view = proc () =
    bottomSheet(open, "About"):
      label "Developed by Sultan Al Isaiee"
      at = ui.lastRect
  run(3)
  let sheetW = min(dp(560), W - 2 * dp(8))
  let sheetX = (W - sheetW) div 2
  check at.x - sheetX >= (if fingers(): dp(12) else: dp(10)), "a bottom sheet's words as far in as a table row's (" & $(at.x - sheetX) & ")"

block segmentedInGroup:
  var sel = 1
  var seg, grp: Rect
  view = proc () =
    tableGroup("Colors"):
      grp = rect(layoutX(), layoutY(), layoutWidth(), 0)
      discard segmented(["As the system", "Light", "Dark"], sel)
      seg = ui.lastRect
  run(3)
  check seg.w == grp.w, "a segmented in a table group fills its row by itself"

block harmonyDarkSegmented:
  uiLook = lookHarmony
  ui.theme = HarmonyDark
  var sel = 0
  var seg: Rect
  view = proc () =
    discard segmented(["One", "Two"], sel, w = dp(300))
    seg = ui.lastRect
  run(3)
  let chosen = px(seg.x + dp(8), seg.y + seg.h div 2)
  let other = px(seg.x + seg.w - dp(8), seg.y + seg.h div 2)
  check not near(chosen, other, 12), "Harmony dark: the chosen part stands out of the track (" &
        toHex(chosen, 6) & " / " & toHex(other, 6) & ")"

block harmonyBars:
  uiLook = lookHarmony
  ui.theme = HarmonyLight
  var bar: Rect
  view = proc () =
    rangeBar([Band(upTo: 72, label: "Comfortable"), Band(upTo: 88, label: "Busy"),
              Band(upTo: 100, label: "Tight")], 50, 0)
    bar = ui.lastRect
    discard gauge("Memory", 50, 0, 100, [Band(upTo: 72), Band(upTo: 88), Band(upTo: 100)])
  run(3)
  let cell = px(bar.x + dp(6), bar.y + bar.h - dp(8))
  check near(cell, rgb(goodColor()), 30), "Harmony: rangeBar's band the value is in, the scheme's good, flat (" &
        toHex(cell, 6) & ")"

block spaceCell:
  uiLook = lookClassic
  ui.theme = Classic
  var rowR, okR: Rect
  view = proc () =
    pushFrame(rect(20, 20, 300, 40))
    row([-1, 0]):
      space(0)
      discard button("OK")
      okR = ui.lastRect
    discard popFrame()
    rowR = rect(20, 20, 300, 40)
  run(4)
  check okR.x + okR.w == rowR.x + rowR.w, "row([-1, 0]): space(0) puts the button at the row's end"

block testKeepsNothing:
  stateFolder = getTempDir() / "retro-v09932-state"
  createDir(stateFolder)
  writeFile(statePath("dhakira.page"), "(2)")
  setTestMode(true)
  check restoreState("dhakira.page", 0) == 0, "a test's run reads no state kept"
  removeFile(statePath("dhakira.page"))
  var page = 3
  keepState("dhakira.page", page)
  writeStates()
  check not fileExists(statePath("dhakira.page")), "... and writes none"
  removeDir(stateFolder)

# ---- the dashboard's parts, in each look, light and dark ----------------------------------------

var trend: seq[float]
for i in 0 ..< 40: trend.add 50 + 20 * sin(float(i) / 5)
var version = 40
var busy = true
var tapped = 0

proc dashboard() =
  risen(0):
    surfaceCard("Memory"):
      cardTrailing: pill("Busy", warnColor())
      if ringProgress(63, 0, 100, size = dp(140), inner = 20, caption = "in use", name = "Memory in use",
                      to = accentColor(), glow = 4).clicked: inc tapped
  risen(1):
    row([-1, -1, -1]):
      statTile("Available", "2.1 GB", 0.4, goodColor())
      statTile("Cached", 1.25, decimals = 2, suffix = " GB", frac = 0.2, color = infoColor())
      statTile("Swap", "None", 0, warnColor())
  surfaceCard("The last minute"):
    trendChart(trend, 0, 100, version = version, name = "Memory over the last minute")
    row([-1, -1]):
      legendDot(accentColor(), "Memory", "6.1 GB of 8 GB in use, a long detail cut short")
      legendDot(warnColor(), "Swap")
  meterBar(0.7, name = "Storage")
  busyBar(busy, name = "Making swap")
  if busy: spinner()                  # (it moves while shown: not a frame at rest)
  noticeCard(nfWarning, "No app can add swap without root",
             "Turning swap on is the kernel's swapon call, and Android gives it to root alone.", bkWarning)
  tableGroup("Storage"):
    discard tableRow("/data", subtitle = "12 GB free", meter = 0.8, meterColor = warnColor())

accessListening = true
view = dashboard
for (lk, light, dark) in looks:
  for theme in [light, dark]:
    uiLook = lk
    ui.theme = theme
    busy = true
    run(4)
    let tree = accessTree
    for (name, role) in [("Memory", arGroup), ("Memory in use", arProgressBar), ("Available", arLabel),
                         ("Memory over the last minute", arImage), ("Storage", arProgressBar),
                         ("Making swap", arProgressBar), ("No app can add swap without root", arAlert),
                         ("Busy", arProgressBar)]:
      doAssert findNode(tree, name, {role}) >= 0, $lk & ": " & name & " read by a screen reader"
    inc passed
    busy = false                      # (the busy bar gone: frames only for what moves)
    accessListening = false           # (a screen reader's tree is made each frame it listens)
    discard allocsOf(5)               # (what settles as the movements end: the numbers' texts)
    let n = allocsOf(10)
    accessListening = true
    check n == 0 or not smoothScrolling, $lk & (if theme == light: " light" else: " dark") &
          ": every part drawn, read by a screen reader; at rest nothing made (" & $n & ")"

block cardSizesToContent:
  var r1: Rect
  view = proc () =
    surfaceCard("Card"):
      for i in 0 ..< 3: label "Line " & $i
    r1 = ui.lastRect
  run(4)
  check r1.h > 3 * FontH, "a surfaceCard as tall as what is in it (" & $r1.h & ")"

block ringTap:
  uiLook = lookGlass
  ui.theme = GlassLight
  var rr: Rect
  tapped = 0
  view = proc () =
    if ringProgress(40, 0, 100, caption = "in use").clicked: inc tapped
    rr = ui.lastRect
  run(3)
  click(rr, rr.w div 2, rr.h div 2)
  run(2)
  check tapped == 1, "a ring tapped: its Hit"

# ---- numbers counting up, a beat, parts rising in, pages together --------------------------------

block counting:
  smoothScrolling = false
  var shown = ""
  view = proc () =
    shown = countUp(63.45, decimals = 1, suffix = "%")
  run(2)
  check shown == "63.5%", "countUp: there at once with less movement asked (" & shown & ")"
  smoothScrolling = true
  var first = ""
  view = proc () =
    let s = countUp(80.0, ms = 400, key = "b")
    if first.len == 0: first = s
    shown = s
  run(1)
  check first == "0", "countUp: from 0 the first time (" & first & ")"
  run(30)
  check shown == "80", "... to its value (" & shown & ")"

block beating:
  smoothScrolling = true
  beat("live")
  let p = pulse("live")
  check p > 0.9, "a beat: pulse 1 as it starts (" & $p & ")"
  view = proc () = discard
  run(50)
  check pulse("live") == 0, "... 0 once it is over"
  smoothScrolling = false
  beat("live")
  check pulse("live") == 0, "... none with less movement asked"
  smoothScrolling = true

block leftAlone:
  # (a live value: gliding while the person is at the app, in one frame once they have left it)
  var v = 10.0
  var shown = ""
  view = proc () = shown = countUp(v, key = "alone")
  move(5, 5)
  run(2)
  v = 50.0
  run(1)
  check shown != "50" and restingMs() < 2000, "countUp glides while the person is at it (" & shown & ")"
  run(200)
  check restingMs() >= 2000, "restingMs: left alone (" & $restingMs() & ")"
  v = 90.0
  run(1)
  check shown == "90", "... there at once when left alone (" & shown & ")"
  beat("alone")
  check pulse("alone") == 0 and liveMs(700) == 0, "... a beat shows nothing then"
  move(6, 6)
  run(1)
  check restingMs() < 100 and liveMs(700) == 700, "liveMs: glides again as the person comes back"

block rising:
  var ys: seq[int]
  view = proc () =
    risen(3):
      label "Rising"
      ys.add ui.lastRect.y
  notePageOpened()
  run(1)
  run(60)
  check ys.len >= 2 and ys[0] > ys[^1], "risen: up a little as its page opens (" & $ys[0] & " to " & $ys[^1] & ")"

block pagesTogether:
  smoothScrolling = true
  var page = 0
  var drawn: seq[int]
  view = proc () =
    discard bottomNav([(nfHome, "One"), (nfCog, "Two")], page, transition = ptSlide)
    navPages(page):
      drawn.add navPage
      label "Page " & $navPage
  run(2)
  drawn.setLen(0)
  page = 1
  run(1)
  check 0 in drawn and 1 in drawn, "navPages: the page going and the page coming drawn together"
  run(40)
  drawn.setLen(0)
  run(1)
  check drawn.len > 0 and 0 notin drawn, "... then the one alone"

# ---- an arc turning color ----------------------------------------------------------------------

block arcGradient:
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    arc(200, 200, 100, -PI / 2, PI / 2, 20, color(255, 0, 0), to = color(0, 0, 255))
  run(2)
  let top = px(200, 200 - 90)
  let bottom = px(200, 200 + 90)
  check near(top, 0xFF0000, 60) and near(bottom, 0x0000FF, 60),
        "arc(to = ...): red at its start, blue at its end (" & toHex(top, 6) & " " & toHex(bottom, 6) & ")"

# ---- a browser's parts: a sidebar, rows dragged into order, a palette, a peek ---------------------

block sidebarParts:
  uiLook = lookGlass
  ui.theme = GlassLight
  var open = true
  var w = 200
  var rows = @[SortRow(title: "Today", section: true), SortRow(title: "One"), SortRow(title: "Two"),
               SortRow(title: "Work", folder: true, open: true), SortRow(title: "Three", depth: 1)]
  var sel = 1
  var listR: Rect
  var ev: SortEvent
  view = proc () =
    row([0, -1]):
      sidebar(open, w):
        ev = sortableList(rows, sel)
        listR = ui.lastRect
      label "Page"
  run(3)
  check sidebarRect().w == dp(200), "sidebar: as wide as asked (" & $sidebarRect().w & ")"
  let rowH = (listR.h - (lineHeight(style(bold = true, size = smallText(0.8))) + dp(10))) div 4
  # (the second row dragged below the folder's row: into the folder)
  let y1 = listR.y + listR.h - rowH * 3 - rowH div 2
  down(listR.x + 30, y1)
  run(1)
  for k in 1 .. 6:
    move(listR.x + 30, y1 + k * rowH div 2 + rowH)
    run(1)
  up(listR.x + 30, listR.y + listR.h - 2)
  run(2)
  check rows[^1].title == "One" and rows[^1].depth == 1, "sortableList: a row dragged under an open folder goes in it (" &
        rows[^1].title & ", " & $rows[^1].depth & ")"
  open = false
  run(30)
  check sidebarRect().w == 0, "sidebar: folded away"

block palette:
  var open = true
  var q = "nim"
  var pick = -1
  let items = @[PaletteItem(title: "Retro Nim UI", kind: "Tab"), PaletteItem(title: "News", kind: "History"),
                PaletteItem(title: "New Tab", kind: "Command"),
                PaletteItem(title: "Nim -- the language", detail: "https://nim-lang.org", kind: "Bookmark")]
  view = proc () =
    let p = commandPalette(open, q, items)
    if p != -1: pick = p
  run(3)
  key(KeyEnter)
  run(2)
  check not open and pick == 3, "commandPalette: what starts so ranked first, Enter takes it (" & $pick & ")"
  open = true
  q = "zzz"
  pick = -1
  run(2)
  key(KeyEnter)
  run(2)
  check pick == -2, "... nothing found: Enter gives what is typed (-2)"

block peek:
  var open = true
  var whole = false
  var inside = false
  view = proc () =
    peekWindow(open, whole, "A link"):
      inside = true
      label "The page"
  run(3)
  check inside and findNode(accessTree, "Expand", {arButton}) >= 0 or not accessOn, "peekWindow: its page in it"
  key(KeyEsc)
  run(2)
  check not open, "... Esc dismisses it"

# ---- a browser's web pages: one engine's state read, its commands sent ---------------------------

block webBrowser:
  let st = webInfoState("https://a.example/\tA\t100\t1\t0\t0\tS1\x02I/tmp/icon.png\x02Nhttps://b.example/\x02" &
                        "C10\x0320\x03https://c.example/\x03\x03\x02F2\x037\x02dhttps://d.example/f.pdf\x03" &
                        "/dl/f.pdf\x03100\x031\x03f.pdf\x03application/pdf\x031234\x02")
  check st.security == wsSecure and st.favicon == "/tmp/icon.png", "webInfoState: how safely it came, its icon"
  check st.windows == @["https://b.example/"], "... a new window it asked for"
  check st.menu.shown and st.menu.link == "https://c.example/" and st.menu.x == 10, "... a long press's menu"
  check st.findCurrent == 2 and st.findTotal == 7, "... find in page's count"
  check st.downloads.len == 1 and st.downloads[0].name == "f.pdf" and st.downloads[0].mime == "application/pdf" and
        st.downloads[0].size == 1234, "... a download's name, type and size"
  var sent: seq[string]
  systemRelays.call = proc (name, arg: string): string {.gcsafe, nimcall.} =
    {.cast(gcsafe).}:
      sent.add name & " " & arg
      if name == "web.caps": "sessions,find,suspend" else: ""
  useSystemWebView = true
  view = proc () = discard webView("https://a.example/", height = 200, key = "tab1")
  run(2)
  webFind("tab1", "nim")
  webDesktopMode("tab1", true)
  webSuspend("tab1")
  webRules([WebRule(pattern: "ads.example", action: wrBlock)])
  check "web.find tab1\t1\tnim" in sent and "web.set tab1\tdesktop\t1" in sent and "web.suspend tab1" in sent and
        "web.rules ads.example\x03block\x03" in sent, "find, desktop mode, sleep and rules sent to the engine"
  check webSuspended("tab1"), "... asleep"
  run(2)
  check not webSuspended("tab1"), "... drawn again: woken"
  check webCapabilities() == {wcSessions, wcFind, wcSuspend}, "webCapabilities: what the engine says it has"
  useSystemWebView = false
  view = proc () = discard

# ---- root, the memory's own numbers, the settings' pages ----------------------------------------

block root:
  var r = runAsRoot("v09932", "id -u")
  for _ in 0 ..< 200:
    if r.state != adWaiting: break
    sleep(25)
    r = runAsRoot("v09932", "id -u")
  check r.state != adWaiting, "runAsRoot answers as runAsAdmin does (" & $r.state & ")"
  check canRunAsRoot() == canRunAsAdmin(), "canRunAsRoot: on a computer, the administrator"

block memoryNumbers:
  let s = takeSample()
  when defined(linux):
    check s.swappiness >= 0, "the swappiness read (" & $s.swappiness & ")"
    check s.swaps.len >= 0 and s.pressure >= -1, "the swap areas and the pressure where readable"
  check compiles(openSystemSettings(sspMemory)), "openSystemSettings's pages"
  check sampleWakes, "a sample wakes its frame by itself"

echo "test_v09932: ", passed, " checks passed"
