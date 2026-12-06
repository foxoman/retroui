## The inspector: F12 over any app (in a debug build, or with
## RETRO_INSPECT=1 in any build: then it is shown from the start). A panel
## at the side shows
##
## - the frame: how long it took to build, how many ran in the last second;
## - where the time of the last frames went (`retroui/frameprof`, on while
##   the panel is shown): the app's code, finishing, putting it on the
##   screen, the CPU's drawing, the GPU's -- each one's average and longest
##   -- and the counters (glyphs drawn, draw calls, bytes sent);
## - why it ran -- the input it took, or the line of the program that asked
##   for it (`ui.redraw = true`, `wakeIn`) -- and what the next one waits
##   for: an app at rest waits for input;
## - the control under the mouse, outlined (its kind, name, value, id,
##   place, states) and the one with the focus;
## - the tree of the frame's controls, as a screen reader gets it.
##
## Shift+F12 moves the panel to the other side. It takes no click and no
## key but those: what is under it still gets them.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, monotimes, times, math]
import core, gfx, frameprof
import uirelays/[input, access]

var
  inspectorOn = false                  # shown now
  inspectorKey = false                 # F12 shows and hides it
  inspectorLeft = false                # at the left (Shift+F12)
  frameStart: MonoTime
  frameMs: float                       # the last frame's build time
  recent: seq[MonoTime]                # the frames of the last second
  profByUs = false                     # the profiler on because the panel is shown
  timesShown = false                   # the frames' times shown (`showFrameTimes`)
  pressesShown = false                 # the last press shown (`showPresses`)

proc profileFollows() =
  ## (the frame profiler on while the panel is shown -- off again when it is hidden, unless the
  ## app or RETRO_TRACE had it on)
  if inspectorOn and not profOn:
    startTrace()
    profByUs = true
  elif not inspectorOn and profByUs:
    stopTrace()
    profByUs = false

proc inspectorShown*(): bool = inspectorOn
  ## The inspector is shown.

proc showInspector*(on = true) =
  ## Show (or hide) the inspector, as F12 does; it also lets F12 work.
  inspectorOn = on
  inspectorKey = true
  frameTimesOn = on or timesShown
  whyFrames = on
  accessKeep = on or accessKeep
  profileFollows()
  ui.redraw = true

proc kindText(r: AccessRole): string =
  ## (a control's kind as people say it: "Button", "Text field", "List item")
  let raw = ($r)[2 .. ^1]
  for i, c in raw:
    if c.isUpperAscii and i > 0: result.add ' ' & c.toLowerAscii else: result.add c

proc stateNames*(s: set[AccessState]): string =
  ## A node's states: "focusable, focused, default".
  var parts: seq[string]
  for st in s:
    var n = ($st)[2 .. ^1]
    n[0] = n[0].toLowerAscii
    parts.add n
  parts.join(", ")

proc nodeLine*(n: AccessNode): string =
  ## One line for a node: its kind, its name, its value.
  result = kindText(n.role)
  if n.name.len > 0: result.add " \"" & n.name & "\""
  if n.value.len > 0: result.add " = " & n.value

proc logical(n: AccessNode): Rect =
  ## (a node's place in the window's logical pixels, as it is drawn)
  let z = max(1, zoom)
  var x = n.x div z
  let w = n.w div z
  if ui.rtl: x = ui.w - x - w
  rect(x, n.y div z, w, n.h div z)

proc nodeAt*(tree: openArray[AccessNode]; x, y: int): int =
  ## The control at `x`, `y` (logical pixels): the smallest one there, the
  ## window itself when none; -1 for an empty tree.
  result = if tree.len > 0: 0 else: -1
  var best = high(int)
  for i in 1 ..< tree.len:
    let r = logical(tree[i])
    if r.w > 0 and r.h > 0 and x >= r.x and y >= r.y and x < r.x + r.w and y < r.y + r.h:
      let area = r.w * r.h
      if area <= best:
        best = area
        result = i

proc depth(tree: openArray[AccessNode]; i: int): int =
  var p = tree[i].parent
  while p >= 0 and p < tree.len and result < 40:
    inc result
    p = tree[p].parent

# ---- the frames' times over the app (0.99.3: RETRO_FPS=1, `showFrameTimes`) ---------------------

var
  timesRecent: seq[float]               # (the last frames' times, the app's code: ms)
  timesPut: seq[float]                  # (... putting them on the screen)

proc showFrameTimes*(on = true) =
  ## (0.99.3) A small box at the window's top right with the frames' times -- frames in the last
  ## second, the app's code and putting the frame on the screen (the last one, and the slowest of
  ## the last 60), what draws them (GPU or CPU) and the parts of the frame that took longest --,
  ## on any device: `RETRO_FPS=1` shows it from the start (an Android app: as an extra of its
  ## start, `adb shell am start --es RETRO_FPS 1 ...`). It asks for no frame itself: an app at rest
  ## keeps its last numbers.
  timesShown = on
  frameTimesOn = on or inspectorOn
  ui.redraw = true

proc frameTimesShown*(): bool = timesShown
  ## The frames' times are shown (`showFrameTimes`).

proc drawFrameTimes() =
  let fps = recent.len
  timesRecent.add frameMs
  timesPut.add lastPresentMs
  if timesRecent.len > 60:
    timesRecent.delete 0
    timesPut.delete 0
  var worstApp, worstPut = 0.0
  for v in timesRecent: worstApp = max(worstApp, v)
  for v in timesPut: worstPut = max(worstPut, v)
  var lines = @[$fps & " fps  " & (if drawnWithGpu(): "GPU" else: "CPU"),
                "app " & formatFloat(frameMs, ffDecimal, 1) & "  max " & formatFloat(worstApp, ffDecimal, 1) & " ms",
                "put " & formatFloat(lastPresentMs, ffDecimal, 1) & "  max " & formatFloat(worstPut, ffDecimal, 1) & " ms"]
  for (name, ms) in slowestNodes(3):
    lines.add name & " " & formatFloat(ms, ffDecimal, 1)
  var w = 0
  for l in lines: w = max(w, textWidth(l) + 12)
  let box = rect(ui.w - w - 6 - ui.safe.right, 6 + ui.safe.top, w, lines.len * (FontH + 2) + 8)
  pushLayer(LayerTip)
  pushClip(rect(0, 0, ui.w, ui.h))
  fill(box, Color(r: 16, g: 16, b: 16, a: 210))
  var y = box.y + 4
  for i, l in lines:
    text(box.x + 6, y, l, if i == 0 and fps < 50 and fps > 0: Color(r: 255, g: 190, b: 90, a: 255)
                          else: Color(r: 240, g: 240, b: 240, a: 255))
    y += FontH + 2
  popClip()
  popLayer()

# ---- the last press over the app (0.99.4: RETRO_PRESSES=1, `showPresses`) -----------------------

proc showPresses*(on = true) =
  ## (0.99.4) Over the app, the control that took the last press: its place framed in red, a dot
  ## where the press went down, and a line saying what it was -- the line of yours that asked it
  ## (a debug build), or its id -- and how many others that take presses were under it there
  ## (each of them lost it: the one drawn last takes the press). `RETRO_PRESSES=1` shows it from
  ## the start (Android: `--es RETRO_PRESSES 1`). See `lastPress` and `pressWarnings`.
  pressesShown = on
  ui.redraw = true

proc pressesAreShown*(): bool = pressesShown
  ## The last press is shown (`showPresses`).

proc drawPresses() =
  if lastPress.frame == 0: return
  let red = Color(r: 230, g: 40, b: 40, a: 255)
  pushLayer(LayerTip)
  pushClip(rect(0, 0, ui.w, ui.h))
  let r = lastPress.r
  box(r, red, 2)
  fill(rect(lastPress.at.x - 3, lastPress.at.y - 3, 7, 7), red)
  let what = (if lastPress.site.len > 0: lastPress.site
              elif lastPress.id == 0: "one of your own (takePressIn)"
              else: "control " & toHex(uint32(lastPress.id))) &
             (if lastPress.under > 0: " -- over " & $lastPress.under & " more" else: "")
  let w = textWidth(what) + 12
  let y = if r.y >= FontH + 10: r.y - FontH - 8 else: min(ui.h - FontH - 8, r.y + r.h + 2)
  let box = rect(clamp(r.x, 0, max(0, ui.w - w)), y, w, FontH + 6)
  fill(box, Color(r: 16, g: 16, b: 16, a: 220))
  text(box.x + 6, box.y + 3, what, Color(r: 255, g: 255, b: 255, a: 255))
  popClip()
  popLayer()

proc inspectBegin() =
  if inspectorKey and ui.key == KeyF12 and not ui.keyUsed:
    ui.keyUsed = true
    if ShiftPressed in ui.mods: inspectorLeft = not inspectorLeft
    else:
      inspectorOn = not inspectorOn
      whyFrames = inspectorOn
      accessKeep = inspectorOn or accessKeep
      profileFollows()
    ui.redraw = true
  frameTimesOn = timesShown or inspectorOn
  if frameTimesOn: frameStart = getMonoTime()

proc inspectDraw() =
  if pressesShown: drawPresses()
  if not inspectorOn and not timesShown: return
  let now = getMonoTime()
  frameMs = float((now - frameStart).inMicroseconds) / 1000
  recent.add now
  while recent.len > 0 and (now - recent[0]).inMilliseconds > 1000: recent.delete 0
  if timesShown: drawFrameTimes()
  if not inspectorOn: return
  let th = ui.theme
  let tree = accessTree
  pushLayer(LayerTip)
  pushClip(rect(0, 0, ui.w, ui.h))
  # what is under the mouse, and the focus, outlined in the app
  let hot = nodeAt(tree, ui.mx, ui.my)
  var focusAt = -1
  for i, n in tree:
    if asFocused in n.states: focusAt = i
  if focusAt > 0: box(inset(logical(tree[focusAt]), -1), Color(r: 0, g: 96, b: 224, a: 255), 2)
  if hot > 0: box(logical(tree[hot]), Color(r: 224, g: 32, b: 32, a: 255), 2)
  # the panel
  let pw = min(380, max(200, ui.w div 2))
  let px = if inspectorLeft: 4 else: ui.w - pw - 4
  let panel = rect(px, 4, pw, ui.h - 8)
  fill(rect(panel.x + 3, panel.y + 3, panel.w, panel.h), th.shadow)
  fill(panel, th.window)
  box(panel, th.frame)
  fill(rect(panel.x + 1, panel.y + 1, panel.w - 2, FontH + 6), th.select)
  pushClip(inset(panel, 1))
  text(panel.x + 6, panel.y + 4, "Inspector (F12)", th.selectText, bold = true)
  var y = panel.y + FontH + 12
  let x = panel.x + 8
  template line(s: string; c = th.text; bold = false) =
    text(x, y, s, c, bold)
    y += FontH + 2
  line("Frame: " & formatFloat(frameMs, ffDecimal, 1) & " ms, " & $recent.len &
       " in the last second")
  line("Why: " & (if frameCause.len > 0: frameCause else: "the first"), th.gray)
  let next =
    if ui.redraw: "Next: right away -- ui.redraw = true at " & redrawSite.file & ":" &
                  $redrawSite.line
    elif ui.wakeAt > 0 and wakeWhat.len > 0:
      "Next: in " & $max(0, ui.wakeAt - ui.now) & " ms -- " & wakeWhat & " (" & wakeSite.file & ":" &
        $wakeSite.line & ")"
    elif ui.wakeAt > 0: "Next: in " & $max(0, ui.wakeAt - ui.now) & " ms -- wakeIn at " &
                        wakeSite.file & ":" & $wakeSite.line
    else: "Next: when something happens (at rest)"
  line(next, if ui.redraw or ui.wakeAt > 0: th.text else: th.gray)
  # where the time of the last frames went (the frame profiler)
  let fs = lastFrames()
  if fs.len > 0:
    y += 4
    hline(x, y, pw - 16, th.shadow)
    y += 6
    let sm = summary(fs)
    line("Time, the last " & $fs.len & " frames (average, longest):", bold = true)
    var shown = 0
    for sp in sm.spans:
      if shown >= 7: break
      let name = if sp.name == "frame": "The frame" else: sp.name
      line("  " & name & ": " & formatFloat(sp.avgMs, ffDecimal, 2) & " ms, " &
           formatFloat(sp.maxMs, ffDecimal, 1) & " ms", if sp.name == "frame": th.text else: th.gray)
      inc shown
    var counts: seq[string]
    for c in sm.counters:
      if c.avg >= 0.05:
        counts.add c.name & " " & (if c.avg < 10: formatFloat(c.avg, ffDecimal, 1) else: $int(round(c.avg)))
    if counts.len > 0:
      var cur = "  "
      for k, c in counts:
        if k >= 6: break
        if cur.len > 2 and textWidth(cur & c) > pw - 24:
          line(cur, th.gray)
          cur = "  "
        cur.add (if cur.len > 2: ", " else: "") & c
      if cur.len > 2: line(cur, th.gray)
  y += 4
  hline(x, y, pw - 16, th.shadow)
  y += 6
  if hot >= 0:
    let n = tree[hot]
    let r = logical(n)
    line("Under the mouse:", bold = true)
    line(nodeLine(n))
    line("id " & toHex(n.id, 8) & ", at " & $r.x & "," & $r.y & ", " & $r.w & " x " & $r.h,
         th.gray)
    if n.states.len > 0: line(stateNames(n.states), th.gray)
    if n.help.len > 0: line(n.help, th.gray)
  if focusAt >= 0:
    line("Focused: " & nodeLine(tree[focusAt]))
  # (0.99.3: the frame tree -- the containers under the mouse, each with its time -- and the
  # slowest of the frame)
  block:
    let ft = frameTree()
    var under: seq[int]
    for i, n in ft:
      if n.kind != nkControl and n.r.contains(point(ui.mx, ui.my)): under.add i
    y += 4
    hline(x, y, pw - 16, th.shadow)
    y += 6
    line("The frame tree (" & $ft.len & " nodes" & (if frameTreeSame(): ", as the frame before" else: "") &
         "):", bold = true)
    for i in under:
      var d = 0
      var p = ft[i].parent
      while p >= 0:
        inc d
        p = ft[p].parent
      let n = ft[i]
      line(repeat("  ", d + 1) & $n.kind & (if n.label.len > 0: " " & n.label else: "") & ", " &
           formatFloat(n.ms, ffDecimal, 2) & " ms" & (if n.scroll != 0: ", scrolled " & $n.scroll else: ""),
           th.gray)
    let slow = slowestNodes(3)
    if slow.len > 0:
      var t = "  Slowest:"
      for (name, ms) in slow: t.add " " & name & " " & formatFloat(ms, ffDecimal, 2)
      line(t, th.gray)
  y += 4
  hline(x, y, pw - 16, th.shadow)
  y += 6
  line("The frame's controls (" & $tree.len & "):", bold = true)
  # the tree, from a little before the one under the mouse
  let rows = max(1, (panel.y + panel.h - y - 4) div (FontH + 1))
  var first = max(0, (if hot >= 0: hot else: 0) - rows div 3)
  first = max(0, min(first, tree.len - rows))
  for i in first ..< min(tree.len, first + rows):
    let ind = depth(tree, i) * 10
    if i == hot: fill(rect(x - 2, y - 1, pw - 12, FontH + 1), th.select)
    text(x + ind, y, nodeLine(tree[i]), if i == hot: th.selectText else: th.text)
    y += FontH + 1
  popClip()
  popClip()
  popLayer()

beginFrameHooks.add inspectBegin
endFrameHooks.add inspectDraw

block:
  let v = getEnv("RETRO_INSPECT")
  inspectorKey = not defined(release) or v.len > 0
  if v == "1": showInspector(true)
  if getEnv("RETRO_FPS") == "1": showFrameTimes(true)
  if getEnv("RETRO_PRESSES") == "1": showPresses(true)

proc findNode*(tree: openArray[AccessNode]; name: string; roles: set[AccessRole] = {};
               nth = 0): int =
  ## The control called `name` (its name as a screen reader reads it, any
  ## case; failing that, one whose name has it in it), of one of `roles`
  ## (empty: any), the `nth` of them; -1 when there is none. An empty
  ## `name`: any name (the third text box: `findNode(t, "", {arTextField},
  ## 2)`). For tests and the driver: `findNode(accessLast, "OK", {arButton})`.
  let want = name.toLowerAscii
  for pass in 0 .. 1:
    var k = 0
    for i, n in tree:
      if roles.len > 0 and n.role notin roles: continue
      let have = n.name.toLowerAscii
      if (pass == 0 and (want.len == 0 or have == want)) or
         (pass == 1 and want.len > 0 and want in have):
        if k == nth: return i
        inc k
  -1

proc nodeRect*(n: AccessNode): Rect = logical(n)
  ## A node's place in the window's logical pixels (where a click goes).
