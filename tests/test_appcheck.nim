## `retrokit check` (0.99.48): an app's source read for what the compiler does not say -- widths
## scaled twice and not at all, names that went, a button that is a picture alone, what is asked of
## the user --, its words and comments never taken for code, what has one answer put right; and a
## frame looked at: a control with no name, one too small for a finger.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[sequtils, strutils]
import retroui, retroui/[appcheck, checkrun, applewhy]
import harness

var passed = 0
proc check(ok: bool; what: string) =
  if not ok:
    echo "FAILED: ", what
    quit 1
  inc passed
  echo "  ok   ", what

proc kinds(s: string): seq[CheckKind] = checkSource("a.nim", s).mapIt(it.kind)
proc one(s: string): CheckFound =
  let f = checkSource("a.nim", s)
  if f.len != 1: echo f
  check f.len == 1, "one thing in: " & s.splitLines[0]
  f[0]

# ---- widths ----------------------------------------------------------------------------------------

for bad in ["row([dp(80), -1]):", "row [dp(80), -1]:", "row(@[-1, dpf(2.0)]):", "dialog(open, \"Find\", dp(520)):",
            "dialog open, \"Find\", dp(520):", "form dp(110):", "form(if big: dp(110) else: dp(90)):",
            "row([80,\n     dp(60)]):"]:
  check kinds(bad) == @[ckScaledTwice] or kinds(bad) == @[ckScaledTwice, ckScaledTwice], "scaled twice: " & bad.replace("\n", " ")
for good in ["row([80, -1]):", "dialog open, \"Find\", 520:", "form 110:", "rowPx([dp(80), -1]):", "let row = dp(80)",
             "x.row(dp(4))", "proc row(w: int) = discard dp(w)\nrow([dp(8)])", "label \"row([dp(80), -1])\"",
             "# row([dp(80), -1]):", "#[ row([dp(80)]) ]#", "row([80, -1]): discard dp(4)"]:
  check kinds(good).len == 0, "as it should be: " & good.replace("\n", " ")
let w = one("if button(\"Clear\", w = 60): discard")
check w.kind == ckNotScaled and w.write == "dp(60)" and w.line == 1 and w.col == 24, "not scaled: its place (" & $w.col & ")"
for bad in ["avatar(name, 22)", "avatar(name, size = 22)", "avatarGroup(names, 4, 28)", "avatarGroup(names, size = 28)"]:
  check kinds(bad) == @[ckNotScaled], "an avatar's size: " & bad
for good in ["avatar(name, dp(22))", "avatar(name)", "avatar(name, 0)", "avatarGroup(names, 12)", "avatar(name, size = size)"]:
  check kinds(good).len == 0, "... scaled, or none given: " & good
check kinds("button(\"Clear\", w = dp(60), h = 0)").len == 0 and kinds("button(\"w = 60\")").len == 0, "scaled, and in words"
check kinds("mine.button(\"Clear\", w = 60)").len == 0, "another's button"
check kinds("chart(a,\n  h = 220,\n  w = 300)") == @[ckNotScaled, ckNotScaled], "over a few lines"

# ---- names that went ---------------------------------------------------------------------------------

let o = one("setLook(lookMatte)")
check o.kind == ckOldName and o.write == "lookGlass", "a name that went, and what to write"
check one("useVulkan_Video(true)").write == "setVulkanVideo", "however it is spelled"
check one("vulkanFramesOff()").write == "setVulkanFrames(false)", "one that is another call"
check kinds("proc setPixelFont(on: bool) = discard\nsetPixelFont(true)").len == 0, "the app's own of that name"
for old, new in oldNames:
  let plain = new.split('(')[0]
  check old != plain, old & " is not its own answer"

# ---- parameters and calls with another name (0.99.55) ------------------------------------------------------

check one("if toolButton(caption = \"Save\", down = true): discard").write == "label =", "toolButton's caption"
check kinds("toolButton(\"Save\", \"Keeps it\")\nlink(\"More\")\nringProgress(3, 0, 9, caption = \"in use\")\n" &
            "inputField(\"Name\", s, caption = \"as written\")\nif caption == x: label caption\nbook.link(caption = 2)").len == 0,
      "... not another's caption, not a call with none named"
check kinds("app \"A\", 300, 200: discard\nopenApp(\"A\", 300, 200)\nopenApp(Title, W, H)\nopenApp(\"A\")").len == 0, "openApp of a window"
block:
  const old = """
if msgBox(ask, dismissToast(), msg = "Sure?",
          buttons = ["Yes", "No"]) == 1: discard
field(caption = "&Name:"):
  if link(caption = uiLanguageCode(), url = home): openApp(apps[i])
videoView(url, key = "tv", under = true, headers = @[("a", "b")])
let s = streamView(url, r, key = "tv", under = wide and
  high)
glueView(k, r, under = true)
"""
  const new = """
if msgBox(ask, hideToast(), message = "Sure?",
          buttons = ["Yes", "No"]) == 1: discard
field(label = "&Name:"):
  if link(label = uiLanguage(), url = home): launchApp(apps[i])
videoView(url, key = "tv", headers = @[("a", "b")])
let s = streamView(url, r, key = "tv")
glueView(k, r)
"""
  let found = checkSource("a.nim", old)
  let (got, count) = mended(old, found)
  check got == new and count == 9 and found.len == 9, "all put right, one in another's brackets too (" & $count & ")"
  check checkSource("a.nim", got).len == 0, "... and nothing left to say"

# ---- pictures alone ------------------------------------------------------------------------------------

check one("if toolButton(nfTrash): discard").kind == ckNoName, "a tool button that is a picture alone"
check one("if button(nfPlay, enabled = on): discard").kind == ckNoName, "a button too"
for good in ["toolButton(nfTrash, \"Delete\")", "toolButton(nfTrash, tipOf(x), down = on)", "button(nfTrash & \" Delete\")",
             "toolButton(nfTrash, (if on: \"Stop\" else: \"Go\"), down = on == 1)",
             "accessName \"Delete\"\nif button(nfTrash): discard", "if button(nfTrash): discard\ntooltip \"Delete\""]:
  check kinds(good).len == 0, "named: " & good.replace("\n", " / ")

# ---- code, words, comments ------------------------------------------------------------------------------

const odd = "let a = \"\"\"lookMatte \"quoted\" \"\"\"; let b = r\"\\\"; let c = '\"'; let d = 1'f32 # lookMatte\nlookMatte"
check code(odd).len == odd.len and code(odd).splitLines.len == 2, "as long as it was, its lines where they were"
check one(odd).line == 2, "words, raw words, a quote alone, a number's suffix: only the code's found"

# ---- put right -------------------------------------------------------------------------------------------

const app = "row([dp(80), -1]):\n  if button(\"Go\", w = 60): setLook(lookMatte)\nif toolButton(nfTrash): discard\n"
let (better, n) = mended(app, checkSource("a.nim", app))
check n == 3 and better == "row([80, -1]):\n  if button(\"Go\", w = dp(60)): setLook(lookGlass)\nif toolButton(nfTrash): discard\n",
      "what has one answer put right (" & $n & ")"
check checkSource("a.nim", better).len == 1, "the rest still told"

# ---- what is asked of the user, and what Apple's systems are told --------------------------------------------

check asksOf("cameraView(c)\nlet p = location(true)\naskSystem(spContacts)") == @["camera", "place", "contacts"], "asked for"
check asksOf("# location()\nlet s = \"cameraView(c)\"\nproc photos() = discard\nphotos()").len == 0, "not in words, not the app's own"
let (why, wrong) = appleWhy("camera=Reads the code on your ticket; place = Shows the gate & more")
check wrong == "" and why == @[("camera", "Reads the code on your ticket"), ("place", "Shows the gate & more")], "--usage read"
check appleWhy("radar=x").wrong == "radar", "a thing it does not know"
let keys = appleWhyKeys("Gate", why)
check "<key>NSLocationWhenInUseUsageDescription</key>\n  <string>Shows the gate &amp; more</string>" in keys and
      "<string>Gate uses" notin keys and "<string>Gate records sound when you ask it to.</string>" in keys,
      "the app's words, the kit's for the rest"

# ---- a frame looked at --------------------------------------------------------------------------------------

fakeDriver()
setAccessTree(true)
var words = ""
startApp("Check", 400, 300)
view = proc () =
  discard button("Save")
  discard edit(words, w = 120)
run(3)
var seen = checkShown(accessTree, nil)
check seen.len == 1 and seen[0].kind == "no name" and "text box" in seen[0].what, "a box with no label before it (" & $seen.len & ")"
view = proc () =
  label "Name:"
  discard edit(words, w = 120)
  discard button("Save")
run(3)
check checkShown(accessTree, nil).len == 0, "... and with one"

# a button narrower than its words: cut inside it, not over what is beside it
view = proc () = discard button("Clear the whole list now", w = 60)
run(2)
check "Clear the whole list now" in accessTree.mapIt(it.name), "a narrow button is read whole"

echo passed, " checks passed"
