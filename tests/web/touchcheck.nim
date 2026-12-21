## A tablet's browser that says it has no touch screen -- no touch points, a fine pointer, as one
## asking for desktop sites does --, driven by a finger (tests/web/touch.js): its first finger
## tells the app, a drag scrolls a page, a tap on a text box brings up the keyboard (the hidden
## box's inputmode), a tap beside it takes it away (0.99.43).
##
##   sh tests/web/run.sh
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import retroui

var
  name = ""
  saidReady = false
  scrolled = -1
  touchSaid = false
  focusSaid = -1

app "touchcheck", 640, 480:
  wakeIn(30)
  let k = zoomLevel()
  edit name
  let box = ui.lastRect
  beginPanel(-1, "rows", plain = true)
  for i in 0 ..< 120: label("Row " & $i & " of a page a finger scrolls")
  endPanel()
  if not saidReady and ui.frameNo > 3:
    saidReady = true
    echo "AT box ", (box.x + box.w div 2) * k, " ", (box.y + box.h div 2) * k
    echo "TOUCH ", ord(ui.touch)
    echo "READY"
  let s = panelScrollOf("rows")
  if s != scrolled:
    scrolled = s
    echo "SCROLL ", s
  if ui.touch and not touchSaid:
    touchSaid = true
    echo "TOUCH 1"
  let f = ord(keyboardWanted())
  if f != focusSaid:
    focusSaid = f
    echo "KEYS ", f
