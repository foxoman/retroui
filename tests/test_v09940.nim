## 0.99.40: what 0.99.39's CI and its list left -- a memo drawn from what it kept while the
## pointer rests on it, a Smart Object's shared picture counted once -- and Kaff's list: a launcher's
## calls (off Android, and Java's answers read), a smoke run's own data folder, a picture in a
## colour, text cut and wrapped as a box wraps it, the focus to a box, letters typed while it is
## inert, a list scrolled to a row, swipes, a long press, a sheet in a column.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, osproc, strutils, strtabs]
import retroui
import retroui/[photo, photowarp, mobile, sysmon, mediasession]
import retroui/system {.all.}
import retroui/widgets {.all.}
import harness
import retroui/uirelays/input

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("v0.99.40", W, H)

# ---- a memo with the pointer resting on it ---------------------------------------------------------

block:
  # (0.99.40: its code ran every frame the mouse lay on it -- ten allocations a frame in the
  # benchmark on Windows, where the pointer rests over the window)
  var useMemo = true
  var runs = 0
  var likeAt: Rect
  proc part() =
    inc runs
    discard button("Like")
    tooltip("Say you like it")
    likeAt = ui.lastRect
    for i in 0 ..< 20: label "A line that does not change"
  var after: Id
  view = proc () =
    if useMemo:
      memo("rest", 1):
        part()
    else: part()
    discard button("After")
    after = ui.lastId
    spinner()                      # (frames keep coming)
  run(3)
  ui.focus = after
  move(likeAt.x + likeAt.w div 2, likeAt.y + likeAt.h div 2)
  run(4)                           # (its hover drawn, its fade over)
  let runs0 = runs
  let (rep0, _) = memosReplayed()
  run(10)
  check runs == runs0 and memosReplayed().replayed >= rep0 + 9,
        "the pointer resting on a button in a memo: drawn from what it kept (" & $(runs - runs0) &
        " runs in 10 frames)"
  check ui.tip == "Say you like it", "... its tooltip still asked for (" & ui.tip & ")"
  let kept = pixels
  useMemo = false
  run(2)
  check pixels == kept, "... the same pixels as its code draws, the button lit"
  useMemo = true
  run(2)
  let runs1 = runs
  move(likeAt.x + likeAt.w div 2 + 3, likeAt.y + likeAt.h div 2)
  run(1)
  check runs > runs1, "the pointer moved: its code runs again"
  move(W - 2, H - 2)
  run(2)
  let runs2 = runs
  run(5)
  check runs == runs2, "the pointer gone: drawn from what it kept again"
  view = proc () = discard
  run(2)

# ---- a Smart Object's shared picture counted once ---------------------------------------------------

block:
  let s0 = SmartData(src: smartPx(newSeq[uint32](300 * 200)), w: 300, h: 200,
                     quad: quadOf(rect(0, 0, 300, 200)))
  let a = Layer(name: "a", smart: s0)
  let b = Layer(name: "b", smart: s0.withQuad(quadOf(rect(10, 10, 300, 200))))
  var seen: seq[pointer]
  let both = layerBytes(a, seen) + layerBytes(b, seen)
  check layerBytes(a) == 300 * 200 * 4 and both == 300 * 200 * 4,
        "two Smart Objects of one picture: held once (" & $both & " bytes, each alone " & $layerBytes(a) & ")"

# ---- Kaff's list: a launcher's calls (off Android: none, and what Java answers read) ---------------

block:
  check installedApps().len == 0 and not launchApp(InstalledApp()) and not removeApp(InstalledApp()) and
        not appDetails(InstalledApp()) and not packagesChanged() and appShortcuts(InstalledApp()).len == 0 and
        not openShortcut(InstalledApp(), "x") and not newIntent() and not homePressed() and
        not openNotifications() and themedIcon("com.android.chrome") == nil and notifiedPackages().len == 0,
        "a launcher's calls off Android: none, false, nil"
  let apps = appsOf("Chrome\tcom.android.chrome\tcom.google.Main\t0\t0\x01Slack\tcom.slack\tcom.slack.A\t10\t1")
  check apps.len == 2 and apps[1].label == "Slack" and apps[1].profile == 10 and apps[1].work and
        not apps[0].work and apps[0].activity == "com.google.Main",
        "installedApps read from Java's one answer: its work profile's app too"
  let sc = shortcutsOf("new\tNew tab\x01incog\tIncognito")
  check sc.len == 2 and sc[1].id == "incog" and sc[1].label == "Incognito", "appShortcuts read"

# ---- a smoke run's own data folder ------------------------------------------------------------------

block:
  if getEnv("V09940_SMOKE") == "1":
    echo dataDir("Kaff")
    quit 0
  let home = getTempDir() / "v09940-home"
  createDir(home)
  putEnv("XDG_DATA_HOME", home)
  writeFile(dataDir("Kaff") / "notes.txt", "mine")
  let (o, code) = execCmdEx(quoteShellCommand([getAppFilename()]),
                            env = newStringTable({"V09940_SMOKE": "1", "RETRO_SMOKE": "5",
                                                  "XDG_DATA_HOME": home, "HOME": home, "PATH": getEnv("PATH")}))
  let smokeDir = o.strip.splitLines[^1]
  check code == 0 and smokeDir != dataDir("Kaff") and "smoke run" in smokeDir and dirExists(smokeDir) and
        readFile(dataDir("Kaff") / "notes.txt") == "mine",
        "a smoke run's data folder its own (" & smokeDir.extractFilename & "), the user's not touched"
  removeDir(home)

# ---- a picture in a colour; a mask faded -----------------------------------------------------------

block:
  let mask = Bitmap(w: 20, h: 20, format: bfAlpha8, packed: newSeq[byte](400), ink: 0x000000)
  for i in 0 ..< 400: mask.packed[i] = 255
  changed(mask)
  let white = newBitmap(20, 20)
  for i in 0 ..< 400: white.px[i] = 0xFFFFFFFF'u32
  changed(white)
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    drawBitmap(rect(10, 10, 20, 20), mask, color(255, 0, 0))
    drawBitmap(rect(40, 10, 20, 20), white, color(0, 0, 255))
    drawBitmapFaded(rect(70, 10, 20, 20), mask, 128)
  run(2)
  check px(20, 20) == 0xFF0000'u32 and mask.ink == 0x000000, "a mask drawn in a colour, its ink not changed"
  check px(50, 20) == 0x0000FF'u32, "a white picture drawn in a colour"
  let f = px(80, 20)
  check (f and 0xFF) in 120'u32 .. 135'u32 and ((f shr 16) and 0xFF) in 120'u32 .. 135'u32,
        "a mask faded: half of it over the white (" & f.toHex(6) & ")"
  view = proc () = discard
  run(1)

# ---- text: cut to a width, wrapped as a text box wraps, its box's height ---------------------------

block:
  let long = "A very long title that will not fit in a narrow column at all"
  check elided("Short", 300) == "Short" and elided(long, 120).endsWith("\u2026") and
        elided(long, 120) == ellipsize(long, 120) and textWidth(elided(long, 120)) <= 120,
        "elided: as it is when it fits, cut with ... when not"
  let note = "Buy milk and bread and eggs on the way home tonight\nCall the bank"
  let w = 220
  let lines = wrappedLines(note, editTextWidth(w))
  check lines.len == visualLines(note, editTextWidth(w)).len and lines.len >= 3,
        "wrappedLines: the text box's own lines (" & $lines.len & ")"
  check editHeight(note, w) == lines.len * FontH + 4 and editHeight(note, w, wrap = false) == 2 * FontH + 4,
        "editHeight: its lines and its frame"

# ---- the focus to a text box, its caret at the end --------------------------------------------------

block:
  var q = "ab"
  var qid: Id
  view = proc () =
    discard edit(q, 200)
    qid = ui.lastId
  run(2)
  focusEdit(qid)
  run(1)
  typeText("c")
  run(2)
  check q == "abc", "focusEdit: typing goes on after its text, not over it (" & q & ")"

# ---- typed while the box is drawn inert -------------------------------------------------------------

block:
  var q = ""
  var qid: Id
  var still = true
  view = proc () =
    if still:
      inert:
        discard edit(q, 200)
        qid = ui.lastId
    else:
      discard edit(q, 200)
      qid = ui.lastId
  run(2)
  focusEdit(qid)
  typeText("k")
  run(1)
  still = false
  run(2)
  check q == "k", "a letter typed while its focused box slid in, inert: in it after (" & q & ")"
  view = proc () = discard
  run(1)

# ---- a list scrolled to a row -----------------------------------------------------------------------

block:
  var go = -1
  var y0 = -1
  view = proc () =
    panel(300):
      if go >= 0:
        scrollToRow(go, "list")
        go = -1
      for i in visibleRows(200, key = "list"):
        withId(i): label("Row " & $i)
      y0 = panelScrollY()
  run(3)
  go = 50
  run(3)
  check y0 >= 50 * FontH and y0 mod 50 == 0, "scrollToRow: row 50 at the top (" & $y0 & ", 50 rows)"
  view = proc () = discard
  run(1)

# ---- a press swiped; a row dragged across; held ----------------------------------------------------

block:
  var got = sdNone
  var hit: Hit
  var gotHit: Hit
  let rowR = rect(50, 200, 400, 40)
  view = proc () =
    let s = swiped()
    if s != sdNone: got = s
    hit = interact(makeId(fnv("row")), rowR, sideways = true)
    if hit.sideways or hit.swiped != sdNone or hit.held: gotHit = hit
  run(1)
  down(100, 100)
  run(1)
  move(200, 104)
  run(1)
  move(300, 106)
  run(1)
  up(300, 106)
  run(1)
  check got == sdRight, "swiped: a press let go far to the right"
  gotHit = Hit()
  down(100, 220)
  run(1)
  move(160, 222)
  run(1)
  check gotHit.sideways and gotHit.dx == 60, "a row dragged across: its own, how far (" & $gotHit.dx & ")"
  move(30, 222)
  run(1)
  up(30, 222)
  run(1)
  check gotHit.swiped == sdLeft and not gotHit.clicked, "... let go far left: swiped away, no tap"
  gotHit = Hit()
  queue.add Event(kind: MouseMoveEvent, x: 120, y: 220)
  queue.add Event(kind: MouseDownEvent, x: 120, y: 220, button: RightButton)
  run(1)
  queue.add Event(kind: MouseUpEvent, x: 120, y: 220, button: RightButton)
  run(1)
  check gotHit.held, "held: a right click (a long press) on it"
  view = proc () = discard
  run(1)

# ---- a sheet in a column ----------------------------------------------------------------------------

block:
  let col = rect(0, 0, 240, H)
  var sr: Rect
  view = proc () =
    sr = sheetCard(true, 200, "col", within = col).r
  run(30)
  check sr.x >= col.x and sr.x + sr.w <= col.x + col.w and sr.y + sr.h <= col.y + col.h and sr.h == 200,
        "sheetCard within a column: along its foot, as wide as it (" & $sr & ")"
  view = proc () = discard
  run(1)

echo "v0.99.40: ", passed, " checks passed"
