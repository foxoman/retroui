## 0.99.55: the calls that have another name, or a parameter with one -- the old ones still build, and say what to
## write --; a video and a package's view with no `under`.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, os]
import retroui, retroui/[system, glue, media, appcheck]
import harness

var passed = 0
proc check(ok: bool; what: string) =
  if not ok:
    echo "FAILED: ", what
    quit 1
  inc passed
  echo "  ok   ", what

fakeDriver()
setAccessTree(true)
startApp("Names", 640, 480)

proc said(name: string): bool =
  for n in accessTree:
    if name in n.name: return true

proc shown(what: proc ()): bool =
  view = proc () = what()
  run(3)
  true

# ---- the new names, by place and by name -----------------------------------------------------------------------

proc lentText(): lent string =
  var kept {.global.} = "Kept text"
  kept

discard shown(proc () =
  toolbar:
    toolButton("Save", "Keeps it")
    toolButton(label = "Print", down = true)
    toolButton(lentText())
    toolButton("Bo" & "ld", bold = true)
  field("Street"): label("A label in it")
  field(label = "Town"): label("Sohar")
  field "Country": label "Oman"
  link("More")
  link(label = "Less", url = ""))
for w in ["Save", "Print", "Kept text", "Bold", "More", "Less"]: check said(w), "by its place, by its name: " & w

var ask = true
var got = -1
discard shown(proc () = got = max(got, msgBox(ask, "Question", message = "Keep it?", buttons = ["Yes", "No"], icon = miQuestion)))
check said("Yes") and said("No"), "msgBox's message"
ask = false
run(3)

# ---- the old ones ------------------------------------------------------------------------------------------------

{.push warning[Deprecated]: off.}
discard shown(proc () =
  toolbar: toolButton(caption = "Old one", tip = "Still here", checked = true)
  field(caption = "Old field"): label "In it"
  link(caption = "Old link", enabled = false))
check said("Old one") and said("Old link"), "a call with the old parameter still builds, and draws the same"
var old = true
discard shown(proc () = discard msgBox(old, "Question", msg = "Asked the old way", buttons = ["Aye", "Nay"]))
check said("Aye") and said("Nay"), "msgBox's msg too"
var never = true
var old2 = true
check msgBox(old2, "Question", msg = "x", ["First"], miInfo, dontAsk = never) == 1 and not old2, "... with its check box"
old = false
run(3)
setUiLanguage("ar")
check uiLanguage() == "ar" and uiLanguageCode() == "ar", "uiLanguage, uiLanguageCode"
setUiLanguage("")
check uiLanguage() == "", "... English"
toast "Here"
check toastShown(), "a balloon"
hideToast()
check not toastShown(), "hideToast"
toast "Again"
dismissToast()
check not toastShown(), "dismissToast"
check not launchApp(InstalledApp()) and not openApp(InstalledApp()), "launchApp, and openApp of an app"
discard shown(proc () =
  discard videoView("/no/such/film.mp4", height = 100, key = "v", under = true)
  glueView("g", rect(0, 0, 10, 10), under = true)
  glueView("g", rect(0, 0, 10, 10), keys = true)
  discard videoView("/no/such/film.mp4", height = 100, key = "w", headers = @[("a", "b")]))
check true, "videoView and glueView with an `under` build"
{.pop.}

# ---- each old one is told as it is compiled --------------------------------------------------------------------------

const said1 = staticExec("cd " & quoteShell(currentSourcePath().parentDir.parentDir) & " && nim check --hints:off --path:src tests/data/oldnames.nim 2>&1")
for w in ["write `label =`", "write `message =`", "write `uiLanguage`", "write `hideToast`", "write `launchApp`", "leave `under` out"]:
  check w in said1, "the compiler says: " & w
check "Error" notin said1, "... and builds them"
let found = checkSource("oldnames.nim", readFile(currentSourcePath().parentDir / "data" / "oldnames.nim"))
check found.len == 9, "retrokit check finds the same (" & $found.len & ")"

echo "0.99.55: ", passed, " checks passed"
