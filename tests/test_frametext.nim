## frameText and matchesFrameText (0.99.34): a frame as text -- a line a control, indented under
## what holds it, its states, where it is -- and kept text it is checked against (written the first
## time; when it differs, the new one beside it and false).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils]
import retroui
import harness

fakeDriver()
startApp("Text", W, H)
accessKeep = true

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

var name = "World"
var agree = true
var off = false
var secret = "hunter2"

view = proc () =
  row([60, -1]):
    label "&Name:"
    edit name
  row([60, -1]):
    label "&Password:"
    edit(secret, password = true)
  checkbox("&Agree", agree)
  discard button("&Send", isDefault = true, enabled = not off)

run(3)
let t = frameText()
let lines = t.strip.splitLines
check lines.len >= 4 and lines[0].startsWith("Window"), "the window first:\n" & t
check "  Text field \"Name:\" = World [focused]" in t, "a text box: its name, its value, focused, under the window"
check "Check box \"Agree\" [checked]" in t, "a check box checked"
check "Button \"Send\"" in t and "[disabled]" notin t, "a button"
check "focusable" notin t, "no \"focusable\""
check "hunter2" notin t and "Password field \"Password:\" [protected]" in t, "a password's text never written"
check matchesFrameText("tests/frames/form.txt"), "the frame as kept in tests/frames/form.txt"
let withPlaces = frameText(places = true)
check " @ " in withPlaces and " x " in withPlaces, "with places: where each is"

let dir = getTempDir() / "retro-frametext"
removeDir(dir)
let kept = dir / "form.txt"
check matchesFrameText(kept) and fileExists(kept), "the first time: written, true"
check matchesFrameText(kept), "the same frame: true"
off = true
name = "Sultan"
run(3)
check not matchesFrameText(kept), "changed: false"
let fresh = readFile(kept & ".new")
check "= Sultan" in fresh and "Button \"Send\" [disabled, default]" in fresh, "...the new text beside it"
putEnv("RETRO_TEXT_WRITE", "1")
check matchesFrameText(kept) and readFile(kept) == fresh, "RETRO_TEXT_WRITE=1: written again"
delEnv("RETRO_TEXT_WRITE")
removeDir(dir)

echo "test_frametext: ", passed, " passed"
