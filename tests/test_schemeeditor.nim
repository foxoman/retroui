## schemeEditor (0.99.34): a scheme from three colours -- the ready ones read well, light and
## dark; a swatch picks one, Dark makes the other, Copy as code gives the line that makes it;
## the preview in its colours.
##
## SCHEME_SHOT=file.png saves a picture of it.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils]
import retroui
import retroui/uirelays/[input, access]
import harness

fakeDriver()
startApp("Scheme", W, H)
accessKeep = true

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

check schemeCode(SchemeStarts[0].light) ==
      "harmonyScheme(color(0, 128, 114), color(244, 241, 234), color(22, 34, 36), false)", "the line of Nim"
for st in SchemeStarts:
  for s in [st.light, st.dark]:
    doAssert contrastOf(s.ink, s.paper) >= 4.5, st.name & ": its text reads"
    doAssert contrastOf(s.accent, s.paper) >= 3.0, st.name & ": its highlight shows " &
      $contrastOf(s.accent, s.paper)
    let t = schemeOf(s)
    doAssert contrastOf(t.selectText, s.accent) >= 4.5, st.name & ": text on its highlight reads " &
      $contrastOf(t.selectText, s.accent)
check true, "the ready schemes read well, light and dark (text 4.5:1, the highlight 3:1)"
for st in SchemeStarts:
  let d = darkOf(st.light)
  doAssert d.dark and contrastOf(d.ink, d.paper) >= 4.5 and contrastOf(d.accent, d.paper) >= 4.5, st.name
  doAssert not darkOf(d).dark
check true, "darkOf: a dark one from each light one that reads, and back"

var mine = SchemeStarts[0].light
var changes = 0
view = proc () =
  if schemeEditor(mine, "colors"): inc changes

run(3)
let indigo = findNode(accessLast, "Indigo", {arButton})
check indigo > 0, "the ready schemes' swatches"
click(nodeRect(accessLast[indigo]), dx = 6)
run(3)
check mine == SchemeStarts[1].light and changes == 1, "a swatch picks its scheme"
let dark = findNode(accessLast, "Dark", {arCheckBox})
click(nodeRect(accessLast[dark]), dx = 6)
run(3)
check mine.dark and contrastOf(mine.ink, mine.paper) >= 4.5, "Dark: a dark one made from it"
let indigoDark = findNode(accessLast, "Indigo", {arButton})
click(nodeRect(accessLast[indigoDark]), dx = 6)
run(3)
check mine == SchemeStarts[1].dark, "dark: the swatches give their dark ones"
let copy = findNode(accessLast, "Copy as code", {arButton})
click(nodeRect(accessLast[copy]))
run(3)
check getClipboardText() == schemeCode(mine), "Copy as code: " & getClipboardText()
check findNode(accessLast, "Cancel", {arButton}) > 0 and findNode(accessLast, "Two", {arRadioButton}) > 0, "the preview"

if getEnv("SCHEME_SHOT").len > 0:
  mine = SchemeStarts[0].light
  run(3)
  var b = newBitmap(W, H)
  for i in 0 ..< W * H: b.px[i] = pixels[i] or 0xFF000000'u32
  b.changed()
  discard savePng(b, getEnv("SCHEME_SHOT"))

echo "test_schemeeditor: ", passed, " passed"
