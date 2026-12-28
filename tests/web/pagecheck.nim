## A page that acts as a page (0.99.48, tests/web/page.js): words chosen with the mouse and copied,
## a right click where the program has a menu and where it has none, a text box's right click, a link,
## the browser's keys left to it, a touch pad's fingers followed, a page in the app alive under a list
## that opens over it, the whole screen and back.
##
##   sh tests/web/run.sh
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import retroui, retroui/[business, markdown, htmlview]

var
  name = "Sultan"
  saidReady = false
  scrolled = -1
  menuChosen = 0
  f5 = 0
  picked = 0
  full = (false, 0)
  penPlaces = 0
  rows: seq[tuple[what: string; r: Rect]]

app "pagecheck", 700, 660:
  let k = zoomLevel()
  rows.setLen(0)
  label "The first line of words"
  rows.add ("first", ui.lastRect)
  label "The second line, a little longer"
  rows.add ("second", ui.lastRect)
  if button("A button"): echo "PRESSED ", name
  rows.add ("button", ui.lastRect)
  edit name
  rows.add ("box", ui.lastRect)
  link("The kit's page", url = "https://www.foxoman.net/")
  rows.add ("link", ui.lastRect)
  discard button("With a menu")
  rows.add ("menu", ui.lastRect)
  contextMenu:
    if menuItem("Chosen"): inc menuChosen
  if ui.key == KeyF11: ui.keyUsed = true        # (the program's own: not the browser's)
  if ui.key == KeyF5: inc f5
  if ui.pen and ui.mouseMoved and ui.mouseDown:
    penPlaces += pointerPath().len
    echo "PEN ", penPlaces, " ", int(ui.pressure * 100 + 0.5), " ", int(ui.tilt * 90 + 0.5), " ", ui.penButton
  if ui.key == KeyF8: fullScreenWindow(not windowFullScreen())
  if (windowFullScreen(), ui.w) != full:
    full = (windowFullScreen(), ui.w)
    echo "FULL ", full[0], " ", full[1]
  markdown("Read [the manual](https://github.com/foxoman/retroui) *first*.")
  discard combo(["One", "Two", "Three", "Four"], picked, w = 120)
  rows.add ("combo", ui.lastRect)
  webView(webAppUrl("page.html"), height = 90, key = "page", engine = weSystem)
  rows.add ("web", ui.lastRect)
  beginPanel(-1, "rows", plain = true)
  for i in 0 ..< 200: label("Row " & $i & " of a page two fingers scroll")
  endPanel()
  if not saidReady: wakeIn(30)
  if not saidReady and ui.frameNo > 3:
    saidReady = true
    for (what, r) in rows:
      echo "AT ", what, " ", r.x * k, " ", r.y * k, " ", r.w * k, " ", r.h * k
    echo "READY"
  let s = panelScrollOf("rows")
  if s != scrolled:
    scrolled = s
    echo "SCROLL ", s
  if name != "Sultan": echo "NAME ", name
