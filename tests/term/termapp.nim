## The app the terminal check runs (tests/term/kittycheck.sh, 0.99.35): a magenta window, a
## green box in it after a second and a half -- the part that changed --, then it ends.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import retroui

var t0 = -1
app "Term check", 640, 400:
  if t0 < 0: t0 = ui.now
  let r = rect(0, 0, ui.w, ui.h)
  fill(r, color(255, 0, 255))
  if ui.now - t0 > 4000: fill(rect(ui.w div 4, ui.h div 4, ui.w div 4, ui.h div 4), color(0, 255, 0))
  if ui.now - t0 > 9000: quitApp()
  wakeIn(100)
