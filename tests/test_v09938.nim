## 0.99.38: Jamra's findings -- a page shown by the system without the app going white, htmlBlock
## right to left and its spaces, a report that says the app was away; the APIs Jamra had to work
## round (`webAvailable`, `setTitleBar`, `swipeActions`, a tool button's set state, the chosen
## setting, a quiet split bar, `entered` and `typing`, a heading that wraps) -- and what 0.99.37's
## CI and benchmarks found.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/os
import retroui
import retroui/[htmlview, mobile, business]
import retroui/uirelays/input
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

putEnv("RETRO_CAPTION", "1")           # (a phone's title bar, drawn by the app: `setTitleBar`)
fakeDriver()
startApp("v0.99.38", W, H)

# ---- a web page can be shown here (Jamra's 5) ------------------------------------------------------

block:
  let was = useSystemWebView
  useSystemWebView = true               # (Android's: the system's WebView, by another way)
  check webAvailable(), "Android's system WebView: a page can be shown (webEngineNames has no \"system\" there)"
  useSystemWebView = was

# ---- a phone's title bar of the kit's, or none (Jamra's 6) ----------------------------------------

block:
  var top = 0
  view = proc () =
    captionBar()
    label "Under the bar"
    top = ui.lastRect.y
  run(3)
  let withBar = top
  setTitleBar(false)
  run(3)
  check titleBarShown() == false and top < withBar,
        "setTitleBar(false): no title bar, the content from the top (" & $withBar & " -> " & $top & ")"
  setTitleBar(true)
  run(3)
  check top == withBar, "setTitleBar(true): the bar again"

# ---- actions behind any row, at its start and its end (Jamra's 7) ---------------------------------

block:
  var area: SwipeArea
  var leadPicked, endPicked = -1
  var rowR: Rect
  view = proc () =
    let r = place(0, 60, fill = true)
    rowR = r
    area = swipeActions(r, "story-1", ["Hide"], ["Save"])
    pushClip(r)
    fill(area.face, ui.theme.window)
    label "a story's row"
    popClip()
    if area.lead >= 0: leadPicked = area.lead
    if area.action >= 0: endPicked = area.action
  run(2)
  let y = rowR.y + 30
  # (dragged toward its end: what is behind its start shows)
  down(rowR.x + 20, y); run()
  move(rowR.x + 60, y); run()
  move(rowR.x + 160, y); run()
  up(rowR.x + 160, y); run(30)
  check area.face.x > rowR.x, "dragged toward its end: the row slid aside (" & $(area.face.x - rowR.x) & " px)"
  click(rect(rowR.x + 5, rowR.y, 20, rowR.h), dx = 0); run(2)
  check leadPicked == 0, "a tap on the action at its start: picked (`lead`)"
  run(30)
  # (toward its start: its end's)
  down(rowR.x + rowR.w - 20, y); run()
  move(rowR.x + rowR.w - 60, y); run()
  move(rowR.x + rowR.w - 180, y); run()
  up(rowR.x + rowR.w - 180, y); run(30)
  check area.face.x < rowR.x, "dragged toward its start: its end's actions show"
  click(rect(rowR.x + rowR.w - 30, rowR.y, 20, rowR.h), dx = 0); run(2)
  check endPicked == 0, "a tap on the action at its end: picked (`action`)"

# ---- a tool button's set state; the chosen setting; a quiet split bar (Jamra's 8, 9, 10) ----------

block:
  var saved = false
  view = proc () =
    if toolButton("S", "Save", checked = saved, checkedGlyph = "B"): saved = not saved
  run(2)
  let r = ui.lastRect
  let before = px(r.x + r.w div 2, r.y + r.h div 2)
  var inkBefore = 0
  for yy in r.y ..< r.y + r.h:
    for xx in r.x ..< r.x + r.w:
      if px(xx, yy) == 0: inc inkBefore
  click(r, dx = r.w div 2); run(2)
  # (0.99.47: on 3.1's dithered face of what is on, its glyph black on it -- the accent's color alone
  # was not seen without color, Jamra)
  var ink, light = 0
  for yy in r.y ..< r.y + r.h:
    for xx in r.x ..< r.x + r.w:
      if px(xx, yy) == 0: inc ink
      elif px(xx, yy) == 0xFFFFFF: inc light
  check saved and ink > 0 and light > r.w * r.h div 4, "a tool button checked: its other glyph on the face of what is on (" &
        $ink & " black, " & $light & " light of " & $(r.w * r.h) & "; " & $inkBefore & " black before)"
  discard before

block:
  var face = Color()
  view = proc () =
    discard settingButtons("Text", ["Small", "Normal", "Large"], chosen = 2)
  run(2)
  let row = ui.lastRect
  let a = accentColor()
  let ac = (uint32(a.r) shl 16) or (uint32(a.g) shl 8) or uint32(a.b)
  var lit = 0
  for yy in row.y ..< row.y + row.h:
    for xx in row.x ..< row.x + row.w:
      if px(xx, yy) == ac: inc lit
  check lit > 100, "settingButtons(chosen = 2): the chosen one in the accent's colours (" & $lit & " pixels)"
  discard face

block:
  var at = 200
  view = proc () =
    split(at, 200):
      label "left"
    do:
      label "right"
  setSplitLook(slQuiet)
  run(2)
  let bx = ui.lastRect.x            # (unused: the bar is found by its colour)
  discard bx
  var face, window = 0
  let f = ui.theme.face
  let fc = (uint32(f.r) shl 16) or (uint32(f.g) shl 8) or uint32(f.b)
  for yy in 60 ..< 200:
    for xx in 150 ..< 260:
      if px(xx, yy) == fc: inc face
  check splitLook() == slQuiet and face == 0, "setSplitLook(slQuiet): no raised bar in the face's colour (" & $face & ")"
  setSplitLook(slRaised)
  run(2)
  for yy in 60 ..< 200:
    for xx in 150 ..< 260:
      if px(xx, yy) == fc: inc window
  check window > 0, "slRaised: 3.1's bar again"

# ---- Enter in a text box, and whether a box has the keys (Jamra's 11) -----------------------------

block:
  var q = ""
  var searched = 0
  var r: Rect
  view = proc () =
    searchBox(q)
    r = ui.lastRect
    if entered(): inc searched
  run(2)
  click(r, dx = 40); run(2)
  check typing(), "a text box with the focus: typing() (one-letter shortcuts left alone)"
  typeText("nim"); run(2)
  key(KeyEnter); run(2)
  check searched == 1 and q == "nim", "searchBox then entered(): Enter in it said once (" & $searched & ")"
  key(KeyEsc); run(2)

# ---- a heading wider than its room wraps (Jamra's 12) ---------------------------------------------

block:
  var r: Rect
  view = proc () =
    col(200):
      heading "A long title of a story that does not fit in two hundred pixels"
      r = ui.lastRect
  run(2)
  check r.w <= dp(200) and r.h > 2 * lineHeight(style(bold = true, size = 1.6)) - 2,
        "a heading wider than its room: wrapped (" & $r.w & " x " & $r.h & ")"

# ---- Mermaid diagrams, drawn by the kit (Rune's idea 8) -------------------------------------------

block:
  check mermaidKind("graph TD\n  A --> B") == mkFlowchart and
        mermaidKind("%% a note\nflowchart LR\n  A --> B") == mkFlowchart and
        mermaidKind("sequenceDiagram\n  A->>B: hi") == mkSequence and
        mermaidKind("pie\n  \"A\" : 1") == mkPie and mermaidKind("gantt\n  t :2026-01-01, 1d") == mkGantt and
        mermaidKind("mindmap\n  root") == mkNone,
        "mermaidKind: a flowchart, a sequence, a pie, a Gantt chart; a mind map none of them (0.99.39: " &
        "a class diagram is drawn now)"
  let lr = layoutMermaid("graph LR\n  A[One] --> B{Two}\n  B -->|yes| C((Three))\n  B -.-> A")
  let td = layoutMermaid("flowchart TD\n  A --> B --> C\n  A & B --> D")
  check lr.kind == mkFlowchart and lr.w > lr.h and td.h > td.w,
        "a flowchart left to right is wide (" & $lr.w & " x " & $lr.h & "), top down tall (" & $td.w & " x " &
        $td.h & ")"
  var long = "graph LR\n"
  for i in 0 ..< 10: long.add "  N" & $i & "[A long name of step " & $i & "] --> N" & $(i + 1) & "\n"
  let wide = layoutMermaid(long)
  let fitted = layoutMermaid(long, 600)
  check fitted.w < wide.w and fitted.h < wide.h, "a flowchart too wide drawn smaller (" & $wide.w & " -> " &
        $fitted.w & ")"
  let sq = layoutMermaid("sequenceDiagram\n  participant A as Alice\n  actor B as Bob\n  A->>B: Hello\n" &
                         "  loop daily\n    B-->>A: Hi\n  end\n  Note over A,B: friends")
  let pie = layoutMermaid("pie title Pets\n  \"Dogs\" : 386\n  \"Cats\" : 85", 500)
  let gantt = layoutMermaid("gantt\n  dateFormat YYYY-MM-DD\n  section A\n  One :a1, 2026-01-01, 3d\n" &
                            "  Two :after a1, 1w", 500)
  check sq.kind == mkSequence and sq.h > 150 and pie.kind == mkPie and gantt.kind == mkGantt and
        gantt.w <= 500, "a sequence diagram, a pie and a Gantt chart laid out (Gantt " & $gantt.w & " wide)"
  check layoutMermaid("gantt\n  dateFormat DD.MM.YYYY\n  t :01.01.2026, 1d").kind == mkNone and
        layoutMermaid("pie\n  nothing here").kind == mkNone,
        "a date format not read, a pie with no slices: nothing drawn (Markdown shows the code)"
  # (in a Markdown text: the pie's first slice in its colour; not a diagram: none of it)
  var md = "Pets:\n\n```mermaid\npie\n  \"Dogs\" : 3\n  \"Cats\" : 1\n```\n"
  view = proc () = discard markdown(md)
  run(2)
  var blue = 0
  for p in pixels:
    if (p and 0xFFFFFF'u32) == 0x4C72B0'u32: inc blue
  md = "Pets:\n\n```mermaid\nmindmap\n  root\n```\n"
  run(2)
  var blueAfter = 0
  for p in pixels:
    if (p and 0xFFFFFF'u32) == 0x4C72B0'u32: inc blueAfter
  check blue > 2000 and blueAfter == 0, "a ```mermaid block drawn as its picture (" & $blue &
        " pixels of the first slice); one it cannot draw shown as code"

echo "v0.99.38: ", passed, " checks passed"
