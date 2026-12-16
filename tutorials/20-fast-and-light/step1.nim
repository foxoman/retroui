#> build-only
import std/strutils
import retroui, retroui/frameprof

startFrameReport()                   # the slowest frames kept, with their parts

var sel = 0
var shown = ""

app "Orders", 420, 360:
  var rows: seq[string]              # made again each frame: we will see what it costs
  for i in 1 .. 500:
    rows.add "Order " & $i & " -- " & $(i * 3) & " OMR"
  discard listbox(rows, sel, rows = 8)
  if button("&Measure"):
    let s = inputToScreenStats()
    shown = "first frame " & $firstFrameMs() & " ms; input to the screen " &
            formatFloat(s.median, ffDecimal, 1) & " ms (" & $s.n & " inputs)"
    echo frameReportText()           # the slowest frames, part by part, in the terminal
  label shown
