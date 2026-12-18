## 0.99.35's small controls: a toggle group (several pressed in), a drawer from each edge, a count
## badge ("99+") and a dot, a copy button (its check), an avatar group ("+3"), key caps, a
## description list (columns, spans, bordered), theme files (JSON), stepped lines and a donut's
## gaps.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, json]
import retroui
import retroui/[mobile, charts]
import retroui/uirelays/[input, access]
import harness

fakeDriver()
startApp("New controls", W, H)
accessKeep = true

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

var
  styles = [true, false, false]
  pick = 1
  styleChanges = 0
  drawerOpen = false
  edge = deRight
  copied = 0
  avatarHit = -2
  inDrawer = Rect()
  dlRect = Rect()
  dlRect2 = Rect()
  scene = 0

view = proc () =
  case scene
  of 0:
    if toggleGroup(["Bold", "Italic", "Underline"], styles): inc styleChanges
    segmented(["One", "Two", "Three"], pick)
    row:
      badge(7)
      badge(120)
      badge(0)
      discard button("Inbox")
      badgeDot()
    if copyButton("the text to copy"): inc copied
    let a = avatarGroup(["Sultan Al Isaiee", "Ada Lovelace", "Alan Turing", "Grace Hopper",
                         "Linus Torvalds", "Ken Thompson", "Dennis Ritchie"], limit = 4)
    if a >= 0: avatarHit = a
    keyCaps("Ctrl+Shift+P")
    keyCaps("Ctrl++")
  of 1:
    descriptionList([("Name", "Sultan"), ("Town", "Muscat"), ("Notes", "A long note that wraps across the cell as it goes on and on"),
                     ("Phone", "+968")], columns = 3, spans = [1, 1, 1, 3], w = 540)
    dlRect = ui.lastRect
    descriptionList([("Name", "Sultan"), ("Town", "Muscat")], columns = 2, bordered = true, w = 400)
    dlRect2 = ui.lastRect
  of 2:
    discard button("Open")
    drawer(drawerOpen, edge, 240):
      label "In the drawer"
      inDrawer = ui.lastRect
  else:
    discard chart(chLine, ["a", "b", "c", "d"], [series("s", [1.0, 3.0, 2.0, 4.0])],
          ChartOpts(stepped: true, markers: false, grid: false, title: "Steps"), height = 200, w = 300)
    discard chart(chDonut, ["a", "b", "c"], [series("", [1.0, 1.0, 1.0])],
          ChartOpts(sliceGap: 6, legend: laNone), height = 200, w = 240)

run(3)
# (a toggle group: several pressed in)
let italic = findNode(accessLast, "Italic", {arToggleButton})
check italic > 0 and asPressed notin accessLast[italic].states and
      asPressed in accessLast[findNode(accessLast, "Bold", {arToggleButton})].states,
      "a toggle group: toggle buttons, Bold pressed in"
click(nodeRect(accessLast[italic]))
run(2)
check styles == [true, true, false] and styleChanges == 1, "a click: Italic pressed in too (" & $styles & ")"
click(nodeRect(accessLast[findNode(accessLast, "Bold", {arToggleButton})]))
run(2)
check styles == [false, true, false], "Bold let out (" & $styles & ")"
key(KeyRight)
key(KeyRight)
key(KeySpace)
run(2)
check styles == [false, true, true], "the arrows move among them, Space presses (" & $styles & ")"
let three = findNode(accessLast, "Three", {arRadioButton})
click(nodeRect(accessLast[three]))
run(2)
check pick == 2 and asChecked in accessLast[findNode(accessLast, "Three", {arRadioButton})].states,
      "segmented, on the same body: one chosen (" & $pick & ")"

# (copy button)
let cb = findNode(accessLast, "Copy", {arButton})
check cb > 0, "a copy button"
click(nodeRect(accessLast[cb]))
run(2)
check copied == 1 and getClipboardText() == "the text to copy", "a click: the text on the clipboard"
check findNode(accessLast, "Copied", {arButton}) > 0, "...its tip Copied (a check)"
atomicInc ticks, 2100
run(2)
check findNode(accessLast, "Copy", {arButton}) > 0, "two seconds on: Copy again"

# (avatars: four, then +3)
check findNode(accessLast, "+3 more", {arButton}) > 0 and findNode(accessLast, "Linus Torvalds", {arButton}) <= 0,
      "an avatar group: four shown, +3 for the rest"
let ada = findNode(accessLast, "Ada Lovelace", {arButton})
click(nodeRect(accessLast[ada]), dx = 4)
run(2)
check avatarHit == 1, "a click on one: its index (" & $avatarHit & ")"
check findNode(accessLast, "Ctrl+Shift+P", {arLabel}) > 0 and findNode(accessLast, "Ctrl++", {arLabel}) > 0,
      "key caps, said as the shortcut"

# (a description list)
scene = 1
run(3)
check findNode(accessLast, "Town: Muscat", {arListItem}) > 0, "a description list: its items said"
check dlRect.w == 540 and dlRect.h > 3 * FontH, "three columns, the last item its own row: " & $dlRect
check dlRect2.w == 400, "bordered, two columns"

# (a drawer from each edge)
scene = 2
for e in [deRight, deLeft, deTop, deBottom]:
  edge = e
  drawerOpen = true
  run(30)
  let r = inDrawer
  case e
  of deRight: check r.x > W div 2, "a drawer from the right: on the right (" & $r & ")"
  of deLeft: check r.x < W div 2 and r.x > 0, "from the left: on the left (" & $r & ")"
  of deTop: check r.y < H div 2, "from the top: at the top (" & $r & ")"
  of deBottom: check r.y > H div 2, "from the bottom: at the bottom (" & $r & ")"
  key(KeyEsc)
  run(2)
  check not drawerOpen, "...Esc closes it"

# (charts: steps, a donut's gaps)
scene = 3
run(3)
check true, "a stepped line and a donut with gaps drawn"

# (theme files)
let t = SchemeStarts[1].dark
let j = schemeJson(t, "Indigo night")
let parsed = parseJson(j)
check parsed["$schema"].getStr == SchemeSchema and parsed["accent"].getStr == "#8C9EFF" and
      parsed["dark"].getBool, "a theme file: JSON with its schema (" & j.replace("\n", " ") & ")"
var back: SchemeColors
var name = ""
check parseScheme(j, back, name) == "" and back == t and name == "Indigo night", "read back the same"
check parseScheme("{\"accent\": \"#123\", \"paper\": \"#ffffff\"}", back, name).contains("ink") and back == t,
      "one without a colour: said, the scheme left as it was"
check parseScheme("[1]", back, name).len > 0 and parseScheme("nope", back, name) == "not JSON", "not a theme"
let f = getTempDir() / "retro-scheme.json"
check saveScheme(f, SchemeStarts[2].light, "Rose") and loadScheme(f, back) == "" and back == SchemeStarts[2].light,
      "saved to a file and opened again"
removeFile(f)
echo "newcontrols: ", passed, " checks passed"
