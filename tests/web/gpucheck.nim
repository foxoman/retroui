## The kit's GPU renderer in a web page, checked in a real browser (tests/web/gpu.js): asked
## for (`?gpu=1`), the canvas's WebGL 2 drawn on as OpenGL ES 2 -- the frames the same as the
## CPU draws them --; not asked for, the CPU's frames as before. The app says which drew
## ("GPU yes ..." / "GPU no ...") once its frames have settled, then "READY".
##
##   sh tests/web/run.sh

import retroui

var
  frames = 0
  text = "Typed on the GPU"
  ticked = true
  level = 40
  picked = 1
  rows = @["Alpha", "Beta", "Gamma", "Delta"]

# (0.99.53) a picture of the window made by the GPU where it draws, by the processor where that does: its red red, its
# blue blue, its top on top, either way
var kept: Bitmap
proc page() =
  fill(rect(0, 0, ui.w, ui.h), color(240, 150, 30))
  fill(rect(40, 40, 160, 80), color(20, 40, 200))
  fill(rect(280, 200, 120, 80), color(200, 20, 20))

app "gpucheck", 480, 320:
  inc frames
  if frames == 1: ui.focus = Id(0)      # (no caret blinking: two pages compared)
  label "Retro Nim UI, drawn on the GPU"
  row:
    discard button("&OK", w = dp(80))
    discard button("Cancel", w = dp(80))
  edit text
  checkbox("A box ticked", ticked)
  discard slider(level, 0, 100)
  discard listbox(rows, picked, rows = 3)
  progress(0.6)
  if kept == nil or (drawnWithGpu() and not gpuHolds(kept)):
    kept = pictureOnGpu(page)
    if kept == nil: kept = pictureOf(rect(0, 0, ui.w, ui.h), page)
  drawBitmap(rect(ui.w - 128, 8, 120, 80), kept)
  if frames == 20:
    echo "GPU ", (if drawnWithGpu(): "yes " else: "no "), gpuDescription()
    echo "PICTURE ", (if gpuHolds(kept) and kept.px.len == 0: "gpu" else: "cpu")
    echo "READY"
  if frames < 25: wakeIn(16)
