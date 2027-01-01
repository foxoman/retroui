## A frame that only draws allocates nothing (0.97): after a few frames to warm the caches up, a
## window of controls, a dashboard of cells, a feed scrolling a few pixels every frame, a spinner
## turning and a game's sprites moving each make no allocation at all -- counted by Nim's own
## allocator (-d:nimAllocStats) over 30 frames each. 0.99.5: so do a grid of 100,000 rows
## scrolled (its text made with `cell(row, col, into)`), paragraphs wrapped to a new width every
## frame, a phone's settings page in Gloss (its rows' titles made anew), text in another size
## every frame and 500 springs in a loop. 0.99.8: avatars beside their names (their initials and ids
## made with no text), and 12 Lottie animations each drawn anew every frame -- not none there, a
## canvas's shapes are made again, but under 400 a frame (0.99.7's: 2,400). 0.99.15: a form with a
## text box (hello's: three a frame before); an icon button, a segmented choice, a pill, an empty
## state (one to four a frame before); a report's pages (each page's drawing copied a frame before). A widget's id of a kind and a label: no string made for it.
## 0.99.16: an alert and an action sheet, labels on a glass pane, a line chart's axis, a label of
## two lines and a wrapped one, a grid of a table's rows, a form a screen reader reads (none a
## frame); the Open dialog (81 a frame before, none now); Retro Tasks' pages, a phone's and a
## tablet's (16 to 166 a frame before, none now). 0.99.17: number fields, a list of a table's
## headers, charts with a legend and a title of the app's, a phone's rows and buttons with words made
## at run time (invoice's, charts', none a frame now).

import std/strutils
import retroui
import std/os
import retroui/[feed, game, motion, lottie, report, mobile, charts, filewidgets, business, dashboard]
import ../examples/tasks/[model, screens]
import harness

when not defined(nimAllocStats):
  {.error: "build with -d:nimAllocStats".}

# (0.99.15: `idOfLabel(kind, label)` is `idOf(kind & label)` -- the same id, no string made)
static: doAssert fnv("ab:" & "cd") == fnv("cd", fnv("ab:"))

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("No allocations", W, H)

const Names = ["Settings", "Network", "Display", "Sound", "Battery", "Storage"]
const Values = ["On", "Off", "42 %", "Wi-Fi", "Automatic", "12.4 GB"]
var news: Feed
var scene = 0
const mermaidPage = "# Plan\n\n```mermaid\ngraph LR\n  A[Read] --> B{Fix?}\n  B -->|yes| C([Ship])\n" &
  "  B -.->|no| A\n```\n\n```mermaid\nsequenceDiagram\n  autonumber\n  App->>Server: ask\n" &
  "  Server-->>App: answer\n```\n\n```mermaid\npie\n  \"A\" : 3\n  \"B\" : 1\n```\n"
var tick = 0
var sprites: seq[Sprite]
let ball = newBitmap(16, 16, 0xFF3070E0'u32)
for i in 0 ..< 200: sprites.add Sprite(x: float(i * 3 mod W), y: float(i * 7 mod H), w: 16, h: 16)
var cols = @[Column(title: "Time", width: 80), Column(title: "Message", width: 300)]
var sel, tab = 0
var on = false
var buf: string
var buf2 = "World"
var paras: seq[string]
var on2, on3, on4 = true
var day26 = Date(year: 2026, month: 12, day: 20)
var day26b = Date(year: 2027, month: 1, day: 2)
let series = @[@[3.0, 5.0, 4.0, 8.0, 6.0], @[1.0, 2.0, 6.0, 3.0, 2.0]]
var cols3 = @[column("Month", 80), column("Sales", 80), column("Costs", 80)]
var table: seq[seq[string]]
for i in 0 ..< 20: table.add @["Month " & $i, $(i * 3), $(i * 2)]
let pickDir = getTempDir() / "retro-noalloc-picker"
createDir(pickDir)
for i in 0 ..< 6: writeFile(pickDir / ("file" & $i & ".txt"), "hello " & $i)
var pickPath = pickDir / "file0.txt"
# (0.99.17: words made at run time -- a table's headers, a record's name --, not the program's own
# literals: copying a literal makes nothing, copying these does)
var made: seq[string]
for w in ["Month", "Sales", "Costs", "Profit", "North", "South", "Reminders", "3 due today",
          "Synced a minute ago", "Sales by month, the whole year"]:
  made.add w & ""
var qty = 12.0
var price = 1234.5
var combo1 = 1
var on5 = false
let pieVals = @[series(made[1], [30.0, 20.0, 50.0])]
let barVals = @[series(made[1], [3.0, 5.0, 4.0]), series(made[2], [2.0, 1.0, 3.0])]
let heads = made[0 .. 3]
let pieLabels = made[0 .. 2]
let barLabels = made[3 .. 5]
for i in 0 ..< 12:
  var p = "Paragraph " & $i & ". "
  while p.len < 400: p.add "The quick brown fox jumps over the lazy dog while the slow green turtle "
  paras.add p

# (a shape of each kind a Lottie has: a filled star turning, a stroked circle growing, a gradient)
const LottieDoc = """{"v":"5.7.0","fr":30,"ip":0,"op":60,"w":120,"h":120,"layers":[
{"ty":4,"ip":0,"op":60,"st":0,"ks":{"o":{"a":0,"k":100},"r":{"a":1,"k":[{"t":0,"s":[0]},{"t":60,"s":[360]}]},
 "p":{"a":0,"k":[60,60]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]}},
 "shapes":[{"ty":"sr","sy":1,"pt":{"a":0,"k":5},"p":{"a":0,"k":[0,0]},"r":{"a":0,"k":0},
   "ir":{"a":0,"k":15},"or":{"a":0,"k":40},"is":{"a":0,"k":0},"os":{"a":0,"k":0}},
  {"ty":"gf","t":1,"s":{"a":0,"k":[-40,0]},"e":{"a":0,"k":[40,0]},"o":{"a":0,"k":100},
   "g":{"p":2,"k":{"a":0,"k":[0,1,0.5,0,1,0,0.5,1]}}}]},
{"ty":4,"ip":0,"op":60,"st":0,"ks":{"o":{"a":0,"k":100},"p":{"a":0,"k":[60,60]},"a":{"a":0,"k":[0,0]},
 "s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0}},
 "shapes":[{"ty":"el","p":{"a":0,"k":[0,0]},"s":{"a":1,"k":[{"t":0,"s":[20,20]},{"t":60,"s":[100,100]}]}},
  {"ty":"st","c":{"a":0,"k":[0.1,0.4,0.9,1]},"o":{"a":0,"k":100},"w":{"a":0,"k":4}}]}]}"""
var anim: Lottie
var doc: Report

template numbered(what: string; i: int): string =
  buf.setLen(0)
  buf.add what
  buf.addInt i
  buf

proc logCell(row, col: int; into: var string) =
  if col == 0: (into.add "12:"; into.addInt row mod 60)
  else: (into.add "Request "; into.addInt row; into.add " served")

view = proc () =
  inc tick
  case scene
  of 0:
    for i in 0 ..< 18:
      row:
        label Names[i mod Names.len]
        label Values[(i + tick div 10) mod Values.len]
        discard button("Change")
  of 1:
    let area = place(0, remainingH(), fill = true)
    for i in 0 ..< 300:
      let r = rect(area.x + (i mod 20) * 30, area.y + (i div 20) * 30, 29, 29)
      fill(r, color(uint8(i * 7 + tick), 80, 160))
      text(r.x + 2, r.y + 2, Values[(i + tick) mod Values.len], ui.theme.text)
  of 2:
    scrollBy(news, 3)
    for i in feed(2000, news):
      label Names[i mod Names.len], bold = true
      paragraph("A post that does not change, its lines kept: nothing made anew to draw it.")
  of 3:
    spinner()
  of 5:
    if tick > 1: state(idOf(sel, "grid")).scrollY += 8
    discard grid(cols, 100_000, logCell, sel, height = -1)
  of 6:
    for p in paras: paragraph(p, w = 150 + (tick * 7) mod 300)
  of 7:
    discard bottomNav([(nfHome, "Home"), (nfCog, "Settings")], tab)
    discard navBar("Settings", back = "Home", action = "Edit")
    space(tick mod 20)
    tableGroup "Network":
      discard tableSwitch("Airplane Mode", on, glyph = nfWifi)
      for i in 0 ..< 5: discard tableRow(numbered("Row ", i), "Detail", taChevron, glyph = nfCog)
  of 8:
    for i in 0 ..< 6:
      let k = (tick + i * 5) mod 96
      text(4, i * 40, "Sphinx of black quartz, judge my vow 0123456789", ui.theme.text,
           TextStyle(size: 0.6 + float32(k mod 48) * 0.1, bold: k >= 48))
  of 10:
    for i in 0 ..< 30:
      row:
        avatar(Names[i mod Names.len], size = 28)
        label Names[i mod Names.len], bold = true
  of 11:
    if anim == nil: anim = loadLottie(LottieDoc)
    for i in 0 ..< 12:
      lottieAt(Id(9000 + i), anim, 120, 120, playing = false, still = float((tick + i * 7) mod 60))
  of 12:
    # (0.99.15: hello's form -- a text box drew three new strings a frame, measuring its caret)
    row([50, -1]):
      label "&Name:"
      discard edit(buf2)
    row:
      discard button("&Greet", isDefault = true)
      discard button("E&xit")
  of 13:
    # (0.99.15: a button with an icon -- its id made from a new string --, a segmented choice, a
    # pill with an icon, an empty state: each made one to four a frame)
    discard button("Settings", nfCog)
    discard segmented(["One", "Two", "Three"], sel)
    pill("Healthy", color(40, 160, 80), nfCheck)
    emptyState(nfCog, "Nothing here yet", h = 120, detail = "Add one with the button above")
  of 14:
    # (0.99.15: a report's pages on their desk -- every page's drawing copied each frame before)
    if doc == nil:
      doc = newReport("Invoice")
      doc.heading("Invoice 42")
      for i in 0 ..< 30: doc.paragraph("Line " & $i & ": the quick brown fox jumps over the lazy dog.")
    reportView(doc, height = 360)
  of 15:
    # (0.99.16: an alert -- its message wrapped anew, its id glued from its words, each frame --,
    # an action sheet, labels on a glass pane in capitals)
    discard alertBox(on2, "Delete?", "This cannot be undone, and the long message wraps.",
                     ["Cancel", "Delete"])
    discard actionSheet(on3, "Share", ["Copy", "Mail", "Delete"], destructive = 2)
    materialLabel("Avg. speed:", "30 km/h")
  of 16:
    # (0.99.16: a line chart -- its axis's numbers written twice each frame, its series copied)
    lineChart(series, h = 200)
  of 17:
    # (0.99.16: a label of two lines, and one wrapped in its room -- split and wrapped each frame)
    label "First line\nSecond line"
    label("A long line that has to wrap because it is wider than the window is, then wraps " &
          "again and again until it is done with its words, and then some more words of it")
  of 18:
    # (0.99.16: a grid of a table's rows -- each cell copied, its closure made, each frame)
    discard grid(cols3, table, sel)
  of 19:
    # (0.99.16: a form as a screen reader reads it -- each node's name made anew each frame)
    accessKeep = true
    row([60, -1]):
      label "&Name:"
      discard edit(buf2)
    discard button("OK")
  of 20:
    # (0.99.16: the Open dialog -- its preview's facts, its path's parts, its rows' sizes and
    # dates written anew each frame: 81 allocations a frame before)
    discard filePicker(on4, pickPath)
  of 21:
    # (0.99.17: invoice's number fields -- each number made text again every frame, the field's
    # state copied twice --, a list of a table's headers to choose from -- each copied to be
    # measured, the chosen one to be drawn --, a grid's column titles)
    row:
      discard numberEdit(qty, decimals = 0, w = 60)
      discard numberEdit(price, decimals = 2, w = 100)
    discard combo(heads, combo1)
  of 22:
    # (0.99.17: charts with a legend and a title of the app's -- the legend made anew, its names
    # copied, the options copied to set the title, the labels copied each frame)
    discard chart(made[9], chPie, pieLabels, pieVals, height = 160)
    discard chart(made[9], chBar, barLabels, barVals, height = 160)
  of 24:
    # (0.99.38: Mermaid diagrams in a Markdown text -- laid out once, drawn from what was kept)
    discard markdown(mermaidPage)
  of 25:
    # (0.99.39: labels in a size -- Jamra's list of fifty: 534 allocations a frame, each split and
    # measured again; kept as the plain label's lines)
    for i in 0 ..< 50:
      label(if i mod 2 == 0: "The reading list, kept for the night: the long line wraps in the room it has" else: "Chapter",
            size = (if i mod 3 == 0: 1.2 else: 0.85), bold = i mod 5 == 0)
  of 26:
    # (0.99.42: Rate Monitor's -- a date field wrote its date afresh and copied its memory each
    # frame, a menu button and a split button made their menu's key; the app's own field style, a
    # card with a line of its own, a choice with "&" in its words)
    styleAll(color(102, 53, 174), face = color(255, 255, 255))   # (0.99.43: each frame, nothing made)
    datePicker(day26)
    discard menuButton("More", ["Today", "-", "Clear"])
    discard splitButton("Send", ["Later", "Now"])
    styled(fieldStyle, ControlStyle(face: paint(color(250, 248, 243)), border: color(0, 128, 114), radius: 8)):
      edit(buf)
      datePicker(day26b)
      discard combo(Names, sel)
    beginSurfaceCard("Card", border = color(0, 0, 255), borderWidth = 2)
    label "In a card"
    discard endSurfaceCard()
    discard segmented(["Hotels & resorts", "Cafés", "Parks"], tab)
    discard checkbox("Breakfast", on2)
    discard chips(["Base", "All"], [true, false])
    progress(0.4)
    styleNone()
  of 23:
    # (0.99.17: a phone's rows, cards and bars with the app's words, cut to fit -- copied each frame
    # through ellipsize when they fit)
    tableGroup made[6]:
      discard tableRow(made[6], made[7], taChevron, subtitle = made[8])
      discard tableSwitch("Sync", on5, subtitle = made[8])
    discard swipeRow(made[6], ["Delete"], detail = made[7])
    discard bigButton(made[3])
    discard sideMenuItem("Inbox", detail = made[7])
  of 9:
    for i in 0 ..< 500:
      var x: float
      withId(i): x = sprung(if ((tick div 20) + i) mod 2 == 0: 0.0 else: 300.0)
      fill(rect(int(x), (i mod 100) * 4, 20, 3), color(uint8(i mod 256), 120, 200))
  else:
    for s in sprites.mitems:
      s.x = float((int(s.x) + 2) mod W)
    drawSprites(ball, sprites)

for (s, name) in [(0, "a window of controls"), (1, "a dashboard of 300 cells changing"),
                  (2, "a feed scrolling"), (3, "a spinner turning"), (4, "200 sprites moving"),
                  (5, "a grid of 100,000 rows scrolled, its text made in a kept buffer"),
                  (6, "paragraphs wrapped to a new width every frame"),
                  (7, "a phone's settings page in Gloss, its rows' titles made anew"),
                  (8, "text in another size every frame"), (9, "500 springs in a loop"),
                  (10, "avatars beside their names"), (12, "a form with a text box (hello's)"),
                  (13, "an icon button, a segmented choice, a pill, an empty state"),
                  (14, "a report's pages on their desk (invoice's)"),
                  (15, "an alert, an action sheet, labels on a glass pane"),
                  (16, "a line chart, its axis's numbers"), (17, "a label of two lines, a wrapped one"),
                  (18, "a grid of a table's rows"), (21, "number fields, a list of a table's headers"),
                  (22, "charts with a legend and a title of the app's"),
                  (23, "a phone's rows, cards and bars with the app's words"),
                  (24, "Mermaid diagrams in a Markdown text"),
                  (25, "fifty labels in sizes, some wrapped"),
                  (26, "date fields, menu buttons, the app's field style, a card's line"),
                  (19, "a form a screen reader reads")]:
  scene = s
  if s == 7:
    uiLook = lookGloss
    ui.theme = GlossLight
  # (warm: a spinner's every picture loaded once, the caches filled -- the wrapped lines' and the
  # glyphs' too, each kept buffer as long as what is written into it)
  run(if s in [6, 8]: 300 else: 90)
  var d = ""
  var c0 = 0
  # (0.99.54: three goes at most -- what a frame allocates is there in each; with four of these tests at once
  # on a runner a kept table grew once, 4 allocations, in the middle of a count: the nightly's "flaky")
  for go in 1 .. 3:
    settle()                 # (0.99.38: the early thread done: only this test's allocations counted)
    let a = getAllocStats()
    when defined(nimOrcStats) and declared(GC_orcStats): c0 = GC_orcStats().freedCyclicObjects
    run(30)
    d = $(getAllocStats() - a)
    if d.startsWith("(allocCount: 0,"): break
  check d.startsWith("(allocCount: 0,"), name & ": no allocation in 30 frames " & d
  when defined(nimOrcStats) and declared(GC_orcStats):
    # (0.99.15: nor cycles for ORC's collector to find -- Nim 3 has none)
    let cyc = GC_orcStats().freedCyclicObjects - c0
    check cyc == 0, name & ": ...no cycle freed (" & $cyc & ")"
accessKeep = false
# (0.99.16: the Open dialog -- 81 a frame before; none now: its list's closures made only for
# icons and groups, not for every list, and its kinds of file read in place -- with Nim 2.2 they
# were copied)
scene = 20
for i in 0 ..< 200:
  run()
  sleep(5)                       # (its folder listed on a worker meanwhile)
block:
  settle()                   # (0.99.38: the early thread done: only this test's allocations counted)
  let a = getAllocStats()
  run(30)
  let d = getAllocStats() - a
  let n = parseInt(($d).split(':')[1].split(',')[0].strip)
  check n == 0, "the Open dialog at rest: " & $n & " allocations in 30 frames (0.99.15's: 81 a frame)"
removeDir(pickDir)
# (0.99.8: a canvas's shapes are made again each frame -- the strokes' outlines, a gradient's
# colors --, its paths' points and polygons kept from frame to frame)
scene = 11
run(90)
block:
  settle()                   # (0.99.38: the early thread done: only this test's allocations counted)
  let a = getAllocStats()
  run(30)
  let d = getAllocStats() - a
  let per = parseInt(($d).split(':')[1].split(',')[0].strip) div 30
  check per < 400, "12 Lottie animations each drawn anew: " & $per & " allocations a frame (0.99.7's: 2,400)"

# ---- (0.99.16) a whole app's pages: Retro Tasks (examples/tasks), each page at rest -------------
# (its words kept: the page read where it is kept, the rows' keys and the bars' words written in
# strings kept from frame to frame, a task's day and a note's title made when they change; and the
# kit's under it: a row's detail and title cut short, the date and time wheels, a group's header,
# the settings rows, Appearance's lists -- 16 to 166 allocations a frame on its pages before)
let tasksHome = getTempDir() / "retro-noalloc-tasks"
createDir(tasksHome)
putEnv("HOME", tasksHome)                  # (its file kept here, nowhere of the user's)
putEnv("XDG_DATA_HOME", tasksHome)
putEnv("APPDATA", tasksHome)
loadStore()
block:
  let a = newTask("Call the bank", "Reminders")
  let b = newTask("Book the hall", "Reminders")
  let c = newTask("Send the plan", "Reminders")
  discard newTask("Dates", "Shopping")
  store.tasks[find(a)].due = today()
  store.tasks[find(a)].dueTime = 9 * 60 + 5
  store.tasks[find(b)].due = today().addDays(3)
  store.tasks[find(c)].due = today().addDays(-1)
  store.tasks[find(b)].flagged = true
  setDone(c, true)
  let n1 = newNote("Drill plan\n\nThe third floor at ten.\nTell the desk.")
  discard newNote("Second\nmore")
  store.notes[findNote(n1)].pinned = true
  store.showDone = true
  saveStore()                     # (written now: not two seconds on, in the frames counted)
  uiLook = lookGloss
  ui.theme = GlossLight
  view = proc () = tasksView()
  proc atRest(what: string) =
    run(90)
    settle()                   # (0.99.38: the early thread done: only this test's allocations counted)
    var n = 0
    for _ in 1 .. 3:             # (a note's time told anew as the minute turns over: once, not in the next 30)
      let s0 = getAllocStats()
      run(30)
      n = parseInt(($(getAllocStats() - s0)).split(':')[1].split(',')[0].strip)
      if n == 0: break
    check n == 0, "Retro Tasks at rest, " & what & ": " & $n & " allocations in 30 frames"
  for wide in [false, true]:
    splitAt = if wide: 300 else: 100_000      # (a tablet's: the tab's first page down the left)
    let lay = if wide: "a tablet's " else: "a phone's "
    for t in 0 .. 3:
      tab = t
      stacks[t] = @[stacks[t][0]]
      atRest(lay & ["lists", "notes", "search", "settings"][t])
    tab = 0
    for p in ["list:Reminders", "smart:Today", "smart:Upcoming", "smart:Completed", "task:" & $a]:
      stacks[0] = @["home", p]
      atRest(lay & p)
    editing = true
    stacks[0] = @["home", "list:Reminders"]
    atRest(lay & "a list in Edit")
    editing = false
    tab = 1
    stacks[1] = @["notes", "note:" & $n1]
    atRest(lay & "a note")
    tab = 2
    query = "plan"
    atRest(lay & "a search")
    query = ""
    tab = 3
    stacks[3] = @["settings", "appearance"]
    atRest(lay & "Appearance")
removeDir(tasksHome)

# (0.99.45: the system's settings, as `app` asks them each frame -- 0.99.44's keeper of their
# answers was a closure over a local, its room made at every call: 1 allocation a frame in every
# scene of the bench)
block:
  discard systemPrefs()
  settle()
  let a = getAllocStats()
  for i in 0 ..< 100: discard systemPrefs()
  let d = getAllocStats() - a
  let n = parseInt(($d).split(':')[1].split(',')[0].strip)
  check n == 0, "the system's settings asked 100 times: " & $n & " allocations (0.99.44's: one each)"
echo "noalloc: ", passed, " checks passed"
