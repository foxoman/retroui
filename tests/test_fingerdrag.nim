## A control of your own dragged by a finger (0.99.31, from Reel): `interact(id, r)` alone loses a
## finger's drag a few pixels on -- the page under it pans, `dragging` goes false -- where the mouse
## drags fine; `interact(id, r, drags = true)` keeps it. A script's drag on a touch screen
## (RETRO_TOUCH=1, `drag:@X,Y>@X,Y`) is a finger's now, so a headless run sees what a phone does:
## this program is the app too, started by itself with the script.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, osproc, strutils, strtabs, streams]
import retroui

if getEnv("RETRO_SCRIPT").len > 0:
  # ---- the app the script drives: a strip of its own, the drag kept or not ----
  let keep = getEnv("FINGERDRAG_KEEP") == "1"
  var most, lost = 0
  var held = false
  app "Finger Drag", 360, 240:
    let r = rect(20, 80, 320, 80)
    let hit = interact(idOf("strip"), r, drags = keep)
    fill(r, color(40, 40, 60))
    if hit.dragging:
      held = true
      most = max(most, abs(hit.x - hit.startX))
    elif held and not ui.released:
      inc lost                                 # (held a frame ago, not now, the finger still down)
      held = false
    if ui.released:
      # (said as the finger comes up: the script's quit ends the program where it is)
      held = false
      echo "moved ", most, " lost ", lost
      stdout.flushFile()
  quit 0

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

# ---- a script's drag on a touch screen: a finger's ----------------------------------------------------

proc runWith(keep: bool): string =
  var env = newStringTable(modeCaseSensitive)
  for k, v in envPairs(): env[k] = v
  env["RETRO_SCRIPT"] = "drag:@40,120>@300,120;wait:0.2;quit"
  env["RETRO_SNAPSHOT"] = getTempDir() / "retro-fingerdrag.png"
  env["RETRO_SIZE"] = "360x240"
  env["RETRO_TOUCH"] = "1"
  env["FINGERDRAG_KEEP"] = if keep: "1" else: "0"
  let p = startProcess(getAppFilename(), env = env, options = {poStdErrToStdOut})
  result = p.outputStream.readAll()
  discard p.waitForExit()
  p.close()

let lostOut = runWith(false)
check "lost 1" in lostOut or "lost 2" in lostOut,
      "a finger's drag on `interact(id, r)`: lost a few pixels on, the page panned (" & lostOut.strip & ")"
let keptOut = runWith(true)
check "lost 0" in keptOut and "moved 26" in keptOut,
      "... with `drags = true`: kept to the end, 260 pixels (" & keptOut.strip & ")"

echo "test_fingerdrag: ", passed, " checks passed"
