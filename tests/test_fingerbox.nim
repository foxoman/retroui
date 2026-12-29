## 0.99.57, from Qaws: a finger on a box of several lines. It moves the lines, with the keys in the box or not; a tap puts
## the caret; what is only read asks for no keyboard. And the page after a crash: the newest entry first, all of it in the
## window, moved by a finger.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, importutils]
import retroui
import retroui/core {.all.}
import retroui/desktop {.all.}
import retroui/widgets {.all.}
import harness

privateAccess(typeof(ui))
putEnv("RETRO_TOUCH", "1")
fakeDriver()
var home = getTempDir() / "retro-test-fingerbox"
removeDir(home)
createDir(home)
putEnv("XDG_DATA_HOME", home)
appIdent = "fingerbox-test"
startApp("Finger", W, H)
doAssert ui.touch

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

proc step(n = 1; ms = 16) =
  for _ in 0 ..< n:
    ticks += ms
    run()

proc drag(x, y0, y1: int) =
  down(x, y0)
  step()
  for k in 1 .. 12:
    move(x, y0 + (y1 - y0) * k div 12)
    step()
  up(x, y1)
  step(60)                          # (and what it rolls on)

proc tap(x, y: int) =
  down(x, y)
  step(2)
  up(x, y)
  step(30, 20)

# ---- a box written in ------------------------------------------------------------------------------
var words = ""
for i in 1 .. 60: words.add "line " & $i & "\n"
var box: Rect
var id: Id
var readOnly = false
view = proc () =
  editArea(words, lines = 10, readOnly = readOnly)
  box = ui.lastRect
  id = ui.lastId
step(3)
template st: untyped = ui.states[id]
let (mx, my) = (box.x + 60, box.y + box.h div 2)
drag(mx, my + 60, my - 60)
check ui.focus != id and st.scrollY >= 80, "a finger moves the lines of a box with no keys in it (" & $st.scrollY & ")"
check not ui.takesText, "... and asks for no keyboard"
tap(mx, my)
let caret = st.caret
check ui.focus == id and caret > 0 and ui.takesText, "a tap: the caret there, the keyboard"
let at = st.scrollY
drag(mx, my + 60, my - 60)
check st.scrollY >= at + 80, "the keys in it, a finger moves the lines all the same (" & $at & ", then " & $st.scrollY & ")"
check st.caret == caret and st.anchor == caret, "... the caret where it was, nothing selected"
tap(mx, my)
check st.caret > caret, "... and a tap puts it there"
down(mx, my)
step(1)
up(mx, my)
step(1)
down(mx, my, 2)
step(1)
up(mx, my)
step(3)
check st.caret != st.anchor, "two taps take a word"

# ---- one only read ---------------------------------------------------------------------------------
ui.focus = 0
readOnly = true
step(3)
tap(mx, my)
check not ui.takesText, "a tap in what is only read: no keyboard"
let was = st.scrollY
drag(mx, my - 60, my + 60)
check st.scrollY <= was - 80, "... a finger moves it (" & $was & ", then " & $st.scrollY & ")"

# ---- the page after a crash ------------------------------------------------------------------------
ui.focus = 0
var report = "started\n"
for i in 1 .. 40: report.add "--- the app did not answer (" & $i & ")\nfor " & $i & " seconds\n\n"
report.add "--- the app stopped\nSIGSEGV (signal 11)\n  #00 0x7f00001234 libmain.so+0x1234\n"
showStoppedScreen(report)
view = proc () =
  discard stoppedScreen()
step(4)
check stopped.text.startsWith("--- the app stopped\nSIGSEGV (signal 11)\n  #00"), "the crash itself first"
check stopped.text.find("answer (40)") < stopped.text.find("answer (39)") and stopped.text.strip.endsWith("started"),
      "... then what went before it, the newest first"
check "  #00 0x7f00001234" in stopped.text and "\n\n\n" notin stopped.text, "... each as it was written"
for k, s in ui.states.pairs:
  if s.held != 0 or s.caret == stopped.text.len: id = k
let before = pixels
drag(200, H div 2 + 60, H div 2 - 60)
check pixels != before and st.scrollY >= 80 and ui.focus == 0 and not ui.takesText, "a finger moves it (" & $st.scrollY & "), no keyboard comes"
tap(200, H div 2)
check not ui.takesText, "... nor with a tap"
check ui.pageMax == 0, "all of the page in the window: the box takes the room there is"
echo passed, " passed"
