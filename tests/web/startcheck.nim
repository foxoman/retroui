## A page's start (0.99.49, tests/web/start.js), what a website made with the kit asked for: the
## program from its packed copy, none of the kit's fonts for an app with its own until a letter wants
## one, a headline of the page's own until the app's first frame that stands, the words over the canvas
## where they are drawn from the first -- a bare window --, words an input method puts in.
##
##   sh tests/web/run.sh
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import retroui, retroui/markdown

const own = staticRead("../../src/retroui/fonts/FreeSerif.ttf")
setUiFontFile(own)

var
  name = ""
  dots, apl, mono = false
  began = 0
  told = ""

app "startcheck", 700, 500:
  setBareWindow()
  # (0.99.51: something moves for most of a second, as a website's first page does: the page is not kept waiting)
  if began == 0: began = max(1, ui.now)
  if ui.now - began < 900: wakeIn(16)
  label "The first line of words"
  let first = ui.lastRect
  edit name
  let box = ui.lastRect
  row([90, 90, 90]):
    if button("Dots"): dots = true
    if button("Signs"): apl = true
    if button("Mono"): mono = true
  # (the serif font has none of these: FreeSans has the dots, FreeMono alone the signs)
  if dots: label "\u2506\u2506\u2506\u2506"
  if apl: label "\u2337\u2338\u2339"
  if mono: markdown("`iiiiiiiiii`")
  let k = zoomLevel()
  let now = "FIRST " & $(first.x * k) & " " & $(first.y * k) & " BOX " & $(box.x * k) & " " & $(box.y * k) &
            " NAME " & name & " WIDE " & (if dots: $textWidth("\u2506\u2506\u2506\u2506") else: "0")
  if now != told:
    told = now
    echo now
