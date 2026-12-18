## Values tuned while the app runs (0.99.37, an idea of Rune's): a corner's radius, a gap, a speed, a
## shade -- what is set by eye. `knob("corner", 14.0, 0, 40)` is 14 until it is turned; F11 shows a
## panel of the app's knobs, a slider each, turned while the app runs, each frame drawn with the
## knob's value then. What is turned is kept for the next run (knobs.txt in the app's data folder),
## and the panel's Copy puts the knobs on the clipboard as Nim constants, to write into the code.
## A release build has no panel and no file: each knob is its value (`RETRO_KNOBS=1` gives the
## panel there too).
##
## .. code-block:: nim
##   import retroui, retroui/knobs
##   app "Cards", 600, 400:
##     let r = place(200, 120)
##     roundRect(r, knob("corner", 14.0, 0, 40), ui.theme.accent)
##     space(knobInt("gap", 8, 0, 32))
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, math]
import core, gfx
import uirelays/[input, services]

type Knob = object
  name: string
  value, start, lo, hi, step: float
  seen: int

var
  knobsOn = not defined(release) or getEnv("RETRO_KNOBS") == "1"
  panelShown = false
  knobList: seq[Knob]
  knobsRead = false
  knobsSaved = ""
  knobsChanged = false

proc knobFile*(): string =
  ## Where the knobs turned are kept: knobs.txt in the app's data folder -- a name and its value a
  ## line.
  dataDir(if appIdent.len > 0: appIdent else: getAppFilename().extractFilename.changeFileExt("")) /
    "knobs.txt"

proc readKnobs() =
  knobsRead = true
  try:
    for line in readFile(knobFile()).splitLines:
      let p = line.split('=', 1)
      if p.len == 2:
        let name = p[0].strip
        let v = parseFloat(p[1].strip)
        knobList.add Knob(name: name, value: v, start: NaN, lo: NaN, hi: NaN)
  except CatchableError: discard

proc knobsText*(): string =
  ## The knobs as Nim constants -- `corner = 14.0` a line --, as the panel's Copy puts them on the
  ## clipboard: to write into the code once they look right.
  for k in knobList:
    if k.start.isNaN: continue
    result.add k.name & " = " & (if k.step >= 1: $int(round(k.value)) else: formatFloat(k.value, ffDecimal, 2)) & "\n"

proc saveKnobs() =
  ## (what was turned, kept for the next run)
  var t = ""
  for k in knobList: t.add k.name & " = " & $k.value & "\n"
  if t == knobsSaved: return
  try:
    createDir(knobFile().parentDir)
    writeFile(knobFile(), t)
    knobsSaved = t
  except CatchableError: discard

proc knob*(name: string; value, lo, hi: float; step = 0.0): float =
  ## The value of the knob `name`: `value` until it is turned in the panel (F11), between `lo` and
  ## `hi` (`step`: a value a step, 0 any). In a release build, `value` -- nothing shown, nothing
  ## kept (`RETRO_KNOBS=1`: as in a debug build).
  if not knobsOn: return value
  if not knobsRead: readKnobs()
  for k in knobList.mitems:
    if k.name == name:
      if k.start.isNaN or k.start != value:
        # (asked the first time, or the code's value changed since it was kept: the code's wins
        # when it changed -- the knob was written into the code)
        if not k.start.isNaN and k.start != value: k.value = value
        k.start = value
        k.lo = lo
        k.hi = hi
        k.step = step
      k.seen = ui.frameNo
      return clamp(k.value, min(lo, hi), max(lo, hi))
  knobList.add Knob(name: name, value: value, start: value, lo: lo, hi: hi, step: step, seen: ui.frameNo)
  value

proc knobInt*(name: string; value, lo, hi: int): int =
  ## A knob of whole numbers: `knobInt("gap", 8, 0, 32)`.
  int(round(knob(name, float(value), float(lo), float(hi), 1.0)))

proc setKnobs*(on = true) =
  ## Knobs turned on (the panel, the kept values) in a release build too -- a build made to tune
  ## the look on a phone --, or off in a debug one: each knob its value. `RETRO_KNOBS=1` as well.
  knobsOn = on

proc showKnobs*(on = true) =
  ## The knobs' panel shown, or hidden (F11 in a debug build).
  panelShown = on
  ui.redraw = true

proc knobsShown*(): bool = panelShown
  ## The knobs' panel is shown.

proc knobsBegin() {.nimcall.} =
  if knobsOn and ui.key == KeyF11 and not ui.keyUsed:
    ui.keyUsed = true
    panelShown = not panelShown
    ui.redraw = true

proc knobsDraw() {.nimcall.} =
  if not knobsOn: return
  if knobsChanged and not ui.mouseDown:
    knobsChanged = false
    saveKnobs()
  if not panelShown: return
  let th = ui.theme
  var shown: seq[int]
  for i, k in knobList:
    if not k.start.isNaN and ui.frameNo - k.seen <= 1: shown.add i
  let rowH = FontH * 2 + 10
  let pw = min(300, max(180, ui.w div 3))
  let panel = rect(4, 4, pw, FontH + 12 + max(1, shown.len) * rowH + FontH + 14)
  pushLayer(LayerTip)
  pushClip(rect(0, 0, ui.w, ui.h))
  fill(rect(panel.x + 3, panel.y + 3, panel.w, panel.h), th.shadow)
  fill(panel, th.window)
  box(panel, th.frame)
  fill(rect(panel.x + 1, panel.y + 1, panel.w - 2, FontH + 6), th.select)
  text(panel.x + 6, panel.y + 4, "Knobs (F11)", th.selectText, bold = true)
  var y = panel.y + FontH + 12
  if shown.len == 0:
    text(panel.x + 8, y, "None asked this frame (knob(...))", th.gray)
    y += rowH
  for i in shown:
    template k: untyped = knobList[i]
    let val = if k.step >= 1: $int(round(k.value)) else: formatFloat(k.value, ffDecimal, 2)
    text(panel.x + 8, y, k.name, th.text)
    text(panel.x + pw - 8 - textWidth(val), y, val, th.gray)
    let track = rect(panel.x + 12, y + FontH + 2, pw - 24, FontH)
    let id = makeId(fnv("knob:" & k.name))
    discard interact(id, track)
    let span = k.hi - k.lo
    if ui.active == id and ui.mouseDown and span != 0:
      var v = k.lo + clamp(float(ui.mx - track.x) / float(max(1, track.w)), 0, 1) * span
      if k.step > 0: v = k.lo + round((v - k.lo) / k.step) * k.step
      if v != k.value:
        k.value = v
        knobsChanged = true
        ui.redraw = true
    let mid = track.y + track.h div 2
    fill(rect(track.x, mid - 1, track.w, 3), th.shadow)
    let at = if span == 0: 0.0 else: clamp((k.value - k.lo) / span, 0, 1)
    let cx = track.x + int(at * float(track.w))
    fill(rect(track.x, mid - 1, cx - track.x, 3), th.select)
    fill(rect(cx - 5, track.y, 10, track.h), th.face)
    box(rect(cx - 5, track.y, 10, track.h), th.frame)
    y += rowH
  let copy = rect(panel.x + 8, y, 70, FontH + 6)
  let hit = interact(makeId(fnv("knobs:copy")), copy)
  fill(copy, if hit.down: th.shadow else: th.face)
  box(copy, th.frame)
  text(copy.x + (copy.w - textWidth("Copy")) div 2, copy.y + 3, "Copy", th.text)
  if hit.clicked: putClipboardText(knobsText())
  let reset = rect(copy.x + copy.w + 8, y, 70, FontH + 6)
  let rh = interact(makeId(fnv("knobs:reset")), reset)
  fill(reset, if rh.down: th.shadow else: th.face)
  box(reset, th.frame)
  text(reset.x + (reset.w - textWidth("Reset")) div 2, reset.y + 3, "Reset", th.text)
  if rh.clicked:
    for k in knobList.mitems:
      if not k.start.isNaN: k.value = k.start
    knobsChanged = true
    ui.redraw = true
  popClip()
  popLayer()

beginFrameHooks.add knobsBegin
nameFrameHook(knobsBegin, "knobs")
endFrameHooks.add knobsDraw
endHooks.add proc () {.nimcall.} =
  if knobsOn and knobList.len > 0: saveKnobs()
