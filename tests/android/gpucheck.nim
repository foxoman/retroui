## The GPU lost and back in an Android window (0.99.63, from Qaws), in the emulator or on a device. Android gives a window to one
## drawer alone: the processor's one frame after a loss shut the GPU out of it for good, and an app was slow from then on. Here
## it is lost in front, lost in the background -- where OpenGL's start ended the app --, and chosen after the processor drew.
##
##   retroapk tests/android/gpucheck.nim --debuggable -o:build/gpucheck.apk
##   sh tests/android/gpucheck.sh build/gpucheck.apk live/gpuback
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/os
import retroui
from retroui/gfx import loseGpuNow

let outDir = dataDir("gpucheck")
createDir(outDir)

proc line(s: string) =
  let f = open(outDir / "results.txt", fmAppend)
  f.writeLine s
  f.close()
  echo "gpucheck: ", s

proc say(ok: bool; what: string) = line((if ok: "PASS " else: "FAIL ") & what)
proc phase(s: string) = writeFile(outDir / "phase.txt", s)

var
  step = 0
  since = 0                      # (the step's first frame, by the app's clock)
  slow = 0                       # (frames the processor drew since it was lost)
  back = 0                       # (when the app was here again)

pauseHooks.add proc () {.nimcall.} =
  if step == 4:
    # (let go of and wanted again as the window goes: what is drawn next has none to start it on)
    setGpuMode(gmCpu)
    setGpuMode(gmGpu)
    step = 5

proc go(n: int) =
  step = n
  since = ui.now
  slow = 0

app "gpucheck", 400, 300:
  label "The GPU lost and back"
  label "Step " & $step & ", " & gpuDescription()
  progress float((ui.now div 20) mod 100) / 100
  if since == 0: since = ui.now
  let past = ui.now - since
  case step
  of 0:
    if past > 2500:
      line "INFO " & gpuDescription()
      say drawnWithGpu(), "the GPU draws"
      if not drawnWithGpu():
        line "DONE"
        phase "done"
        go 9
      else:
        discard loseGpuNow()
        go 1
  of 1:
    if past > 3000:
      say drawnWithGpu(), "lost in front: the GPU draws again"
      setGpuMode(gmCpu)
      go 2
  of 2:
    if past > 1500:
      say not drawnWithGpu(), "the processor asked for, and drawing"
      setGpuMode(gmGpu)
      go 3
  of 3:
    if past > 4000:
      say drawnWithGpu(), "the GPU asked for after it: it has the window, a new one"
      line "INFO " & gpuDescription()
      phase "away"
      go 4
  of 5:
    # (here again: lost as the app went away)
    if ui.paused: back = 0
    elif back == 0: back = ui.now
    elif ui.now - back > 4000:
      say drawnWithGpu(), "lost in the background: the GPU draws in the window that came"
      line "DONE"
      phase "done"
      go 9
  else: discard
  if step < 9: wakeIn(16)
