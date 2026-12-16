#> build-only
import std/strutils
import retroui, retroui/frameprof

startFrameReport()

var rows: seq[string]                # made once: a frame only reads them
for i in 1 .. 500:
  rows.add "Order " & $i & " -- " & $(i * 3) & " OMR"
var sel = 0
var shown = ""

app "Orders", 420, 360:
  discard listbox(rows, sel, rows = 8)
  if button("&Measure"):             # a string made on a press, not in every frame
    let s = inputToScreenStats()
    shown = "first frame " & $firstFrameMs() & " ms; input to the screen " &
            formatFloat(s.median, ffDecimal, 1) & " ms (" & $s.n & " inputs)"
    echo frameReportText()
  label shown
