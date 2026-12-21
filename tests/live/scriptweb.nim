## (0.99.43) Rate Monitor's 25: a page read in a run with no window of its own -- RETRO_SNAPSHOT's,
## driven by RETRO_SCRIPT -- and no X server either: the kit starts an Xvfb of its own for
## WebKitGTK (installed). A `webView` in a card, the app asking a frame every 250 ms, its `webRun`
## answered during the script's wait; the run ends by itself. 0.99.42 drew the page with the kit's
## own engine there, and the answer never came. Says PASS or FAIL; 1 when it failed.
##
##   nim c -d:release -o:build/scriptweb tests/live/scriptweb.nim
##   env -u DISPLAY RETRO_SNAPSHOT=build/scriptweb.png RETRO_SCRIPT="wait:40;quit" build/scriptweb
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/os
import retroui

var
  asked = -1
  got = ""
let page = getTempDir() / "retro-scriptweb.html"
writeFile(page, "<html><body><p class=\"rate\">41.000</p></body></html>")

app "scriptweb", 480, 360:
  wakeIn(250)
  surfaceCard("Rates"):
    let ev = webView("file://" & page, height = 160, key = "rates", engine = weSystem)
    if ev.ready and asked < 0:
      asked = webRun("rates", "document.querySelector('.rate').textContent")
    for r in ev.results:
      if r.id == asked and got.len == 0:
        got = if r.error.len > 0: "error: " & r.error else: r.value
        quitApp()

if got == "\"41.000\"":
  echo "PASS a page read in a scripted run with no window and no X server: ", got
else:
  echo "FAIL a page read in a scripted run with no window and no X server: ",
       (if got.len > 0: got else: "no answer")
  quit 1
