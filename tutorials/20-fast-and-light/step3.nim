#> build-only
import std/strutils
import retroui, retroui/switches

setLowLatency(true)                  # one frame queued at most; a finger's frames begun late
setLateStart(true)                   # (Android: on with setLowLatency; here to say so)

var ink: seq[(float, float)]
var shown = ""

app "Ink", 420, 360:
  let r = canvas(400, 260)
  let id = idOf(ink, "ink")
  let hit = interact(id, r)
  if hit.down:                       # pressed and dragged: the finger's way, drawn
    ink.add (float(ui.mx), float(ui.my))
  for i in 1 ..< ink.len:
    thickLine(ink[i - 1][0], ink[i - 1][1], ink[i][0], ink[i][1], 3, ui.theme.text)
  row([0, 0, -1]):
    if button("&Clear"):
      ink.setLen(0)
      lagStatsReset()                # counted again from now: try it one way, then the other
    if button("&Measure"):
      let s = inputToScreenStats()
      let g = inputToGlassStats()
      shown = "to the screen " & formatFloat(s.median, ffDecimal, 1) & " ms" &
              (if g.n > 0: ", to the glass " & formatFloat(g.median, ffDecimal, 1) & " ms" else: "")
    label shown
