## The app the terminal check runs (tests/term/kittycheck.sh, 0.99.35): a magenta window, a
## green box in it once the check has seen the first frame (0.99.36: the file `go` beside the
## program -- a runner's kitty took more than two seconds to show it) -- the part that changed --,
## ended by the file `stop`, or after a minute.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/os
import retroui

let here = getAppDir()
var t0 = -1
var green = false
app "Term check", 640, 400:
  if t0 < 0: t0 = ui.now
  let r = rect(0, 0, ui.w, ui.h)
  fill(r, color(255, 0, 255))
  if not green and fileExists(here / "go"): green = true
  if green: fill(rect(ui.w div 4, ui.h div 4, ui.w div 4, ui.h div 4), color(0, 255, 0))
  if fileExists(here / "stop") or ui.now - t0 > 60_000: quitApp()
  wakeIn(100)
