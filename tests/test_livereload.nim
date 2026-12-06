## `retrokit run --live` (0.99.4): the app built and started again on every save comes back where
## it was -- a panel's scroll, what was typed in a field, the focus -- with nothing named by the
## app (the kit's own state, retroui/keep), and what `keep` names. Two runs of this program, as
## `--live` makes them: the first scrolls, types and ends; the second finds them as they were.

import std/[os, osproc, strutils]
import retroui
import retroui/keep
import retroui/uirelays/input
import harness

if paramCount() == 0:
  # (the test: this program run twice with a state file of its own, as retrokit runs an app)
  let file = getTempDir() / "retro-livereload-" & $getCurrentProcessId() & ".json"
  removeFile(file)
  putEnv("RETRO_KEEP_STATE", file)
  let me = getAppFilename()
  let (o1, c1) = execCmdEx(quoteShell(me) & " first")
  doAssert c1 == 0, "the first run: " & o1
  doAssert fileExists(file), "its state written as it ended"
  let (o2, c2) = execCmdEx(quoteShell(me) & " second")
  doAssert c2 == 0, "the second run: " & o2
  echo o2.strip
  removeFile(file)
  echo "livereload: ok"
  quit 0

fakeDriver()
startApp("livereload", W, H)
var name = ""
var count = 0
keep count
var scrolled = -1
view = proc () =
  edit(name, w = 200)
  beginPanel(300, "long")
  for i in 0 ..< 60: label "Row " & $i
  scrolled = panelScrollOf("long")
  endPanel()

if paramStr(1) == "first":
  run(3)
  click(rect(20, 10, 100, 10))
  typeText("Sultan")
  run(2)
  count = 7
  move(100, 200)
  for i in 0 .. 4:
    queue.add Event(kind: MouseWheelEvent, y: -3)
    run(3)
  run(30)
  doAssert scrolled > 0, "scrolled: " & $scrolled
  writeFile(getEnv("RETRO_KEEP_STATE") & ".scrolled", $scrolled)
  saveKept()
  quit 0
else:
  run(2)
  let was = parseInt(readFile(getEnv("RETRO_KEEP_STATE") & ".scrolled"))
  removeFile(getEnv("RETRO_KEEP_STATE") & ".scrolled")
  doAssert count == 7, "what `keep` names: as the run before left it (" & $count & ")"
  doAssert scrolled == was, "the panel's scroll: as it was (" & $scrolled & " / " & $was & ")"
  typeText("!")
  run(2)
  doAssert name == "!", "the focus: in the field it was in, what is typed goes there (" & name & ")"
  echo "  ok   the kit's own: the scroll ", scrolled, " and the focus; what `keep` names"
  quit 0
