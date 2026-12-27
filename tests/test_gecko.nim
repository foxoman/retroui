## retro_geckoview's own side (0.99.52), on any system: the engine's part faked (`geckoSay`) -- what a page asks
## shown with the kit's dialogs and answered, a new window with its opener's key, what a page plays, the add-ons'
## buttons and popup, passwords, the page laid out by the kit and what is over it. What GeckoView does itself is
## tried on an emulator (tests/android/gecko.sh).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, json, tables]
import retroui, retroui/[webnative, glue]
import ../packages/retro_geckoview/src/retro_geckoview
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

var said: seq[tuple[what: string; args: seq[string]]]
var infos: Table[string, string]
geckoSay = proc (what: string; args: seq[string]): string =
  if what == "info":
    result = infos.getOrDefault(args[0], "")
    let t = result.rfind('\t')               # (its notes taken once, as the engine's side gives them)
    if t > 0: infos[args[0]] = result[0 .. t]
    return
  if what == "available": return "1"
  if what == "caps": return "sessions,suspend,newwindow,extensions"
  if what == "logins.list": return """[{"guid":"a1","origin":"https://nim-lang.org","user":"foxoman"}]"""
  if what == "ext": return "ub\x03Blocker\x031.2\x031\x03Keeps ads out\x03moz-extension://x/o.html\x02!https://x/y.xpi\x02"
  if what == "state": return """{"history":[1]}"""
  said.add (what, args)
  "1"
proc post(channel, event, data: cstring) {.importc: "retro_glue_post", cdecl.}
proc hear(event: string; j: JsonNode) = post("gecko", event.cstring, ($j).cstring)
proc saidOf(what: string): seq[string] =
  for s in said:
    if s.what == what: result = s.args
proc answered(): JsonNode =
  let a = saidOf("answer")
  if a.len == 2: parseJson(a[1]) else: newJNull()

fakeDriver()
startApp("Gecko", W, H)
useWebEngine("gecko")
check "gecko" in webEngineNames() and wcNewWindow in webCapabilities("gecko"), "the engine is there, and says what it has"

var ev: WebEvent
var shown = "a"
var wins, winKeys: seq[string]           # (all told: one `run` is more than one frame)
view = proc () =
  ev = webView("https://nim-lang.org/", height = 300, key = shown)
  wins.add ev.windows
  winKeys.add ev.windowKeys
infos["a"] = "https://nim-lang.org/\tNim\t100\t0\t0\t0\tf0\x02S1\x02"
run(2)
hear("note", newJObject())
run(2)
check saidOf("show")[0 .. 1] == @["a", "https://nim-lang.org/"], "the page shown"
check ev.title == "Nim" and ev.native, "its title read"
check saidOf("config").len == 1 and "Try again" in saidOf("config")[0], "the engine told the words of a page that does not open"

# ---- a new window: its page is made already, its opener this one ------------------------------------------
infos["a"] = "https://nim-lang.org/\tNim\t100\t0\t0\t0\tNhttps://sign.in/\x03gecko-w1\x02"
hear("note", newJObject())
run(2)
check wins == @["https://sign.in/"] and winKeys == @["gecko-w1"],
      "a new window told once, with the key of its page (" & $wins & " " & $winKeys & ")"

# ---- a page behind, not drawn ------------------------------------------------------------------------------
infos["b"] = "https://b.org/\tB\t100\t0\t0\t0\t"
shown = "b"
run(2)
hear("note", newJObject())
run(2)
var behind = ""
var behindWindows: seq[string]
view = proc () =
  ev = webView("https://b.org/", height = 300, key = "b")
  let e {.cursor.} = webEvents("a")
  behind = e.title
  behindWindows.add e.windows
infos["a"] = "https://nim-lang.org/\tNim, changed\t100\t0\t0\t0\tNhttps://pop.org/\x03gecko-w2\x02"
hear("note", newJObject())
run(2)
check behind == "Nim, changed" and behindWindows == @["https://pop.org/"], "what a page not drawn says is read, once (" & behind & ")"
check ev.title == "B", "... beside the one drawn"

# ---- what a page asks ---------------------------------------------------------------------------------------
proc ask(j: JsonNode) =
  said.setLen 0
  hear("ask", j)
  run(3)
ask(%*{"id": 7, "k": "b", "kind": "confirm", "text": "Sure?"})
check geckoPrompts().len == 1 and ui.dialogTop != 0, "a page's question: the kit's dialog"
key(KeyEnter)
run(2)
check answered(){"ok"}.getBool and answered(){"yes"}.getBool and geckoPrompts().len == 0, "OK answers it"
run(2)
check ui.dialogTop == 0, "... and it is gone"
ask(%*{"id": 8, "k": "b", "kind": "text", "text": "Name?", "value": "fox"})
typeText("oman")
run(2)
key(KeyEnter)
run(2)
check answered(){"value"}.getStr.contains("oman"), "a text typed (" & answered(){"value"}.getStr & ")"
ask(%*{"id": 9, "k": "b", "kind": "choice", "items": [{"id": "1", "label": "One", "on": true}, {"id": "2", "label": "Two"}]})
check geckoPrompts()[0].choices.len == 2 and geckoPrompts()[0].choices[0].chosen, "a list's lines, the picked one said"
key(KeyEsc)
run(2)
check not answered(){"ok"}.getBool, "Esc leaves it as it was"
ask(%*{"id": 10, "k": "b", "kind": "date", "value": "2026-12-25"})
key(KeyEnter)
run(2)
geckoAnswer(10, value = "2026-12-25")
check answered(){"value"}.getStr == "2026-12-25", "a date as the page writes it"
run(2)
ask(%*{"id": 11, "k": "b", "kind": "confirm", "text": "Gone?"})
hear("unask", %*{"id": 11})
run(2)
check geckoPrompts().len == 0 and ui.dialogTop == 0 and saidOf("answer").len == 0, "one the page took back: gone, no answer"
geckoOwnPrompts = true
ask(%*{"id": 12, "k": "b", "kind": "color", "value": "#ff0000"})
check ui.dialogTop == 0 and geckoPrompts()[0].kind == gpColor, "the app's own way with them: no dialog"
geckoAnswer(12, value = "#00ff00")
check geckoPrompts().len == 0 and answered(){"value"}.getStr == "#00ff00", "... answered by it"
geckoOwnPrompts = false

# ---- an add-on -------------------------------------------------------------------------------------------------
let a = GeckoPrompt(kind: gpAddon, permissions: @["tabs", "storage"], sites: @["<all_urls>"])
check geckoPermissionWords(a) == @["Read and change every page you open", "See your tabs and their addresses"],
      "what an add-on wants, in words (" & $geckoPermissionWords(a) & ")"
hear("button", %*{"id": "ub", "k": "", "title": "Blocker", "badge": "", "back": 0, "on": true})
hear("button", %*{"id": "ub", "k": "b", "title": "Blocker", "badge": "12", "back": 0xFF0000, "on": true})
hear("buttonicon", %*{"id": "ub", "path": "/tmp/ub.png"})
run()
check geckoButtons("b").len == 1 and geckoButtons("b")[0].badge == "12" and geckoButtons("b")[0].icon == "/tmp/ub.png",
      "its button as it is for this page"
check geckoButtons("a")[0].badge == "", "... and for another"
let exts = geckoExtensions()
check exts.len == 2 and exts[0].about == "Keeps ads out" and exts[0].options.startsWith("moz-extension:") and exts[1].failed,
      "the add-ons, one that could not be put in"
said.setLen 0
hear("popup", %*{"k": "gecko-p1", "id": "ub", "title": "Blocker"})
run(3)
check ui.dialogTop != 0 and saidOf("show")[0] == "gecko-p1", "its popup in a dialog"
key(KeyEsc)
run(2)
check saidOf("close") == @["gecko-p1"] and geckoPopup().key == "", "... closed with it"

# ---- what it plays, why it did not open, its language ---------------------------------------------------------------
hear("media", %*{"k": "b", "title": "Song", "artist": "A", "album": ""})
hear("media", %*{"k": "b", "on": true})
hear("media", %*{"k": "b", "at": 10.0, "of": 60.0})
hear("media", %*{"k": "b", "next": true, "prev": false, "seek": true})
hear("error", %*{"k": "b", "url": "https://b.org/", "why": "cert"})
hear("lang", %*{"k": "b", "from": "de", "to": "en", "now": ""})
run()
let m = geckoPage("b").media
check m.here and m.playing and m.title == "Song" and m.canNext and not m.canPrevious and m.duration == 60 and position(m) >= 10,
      "what it plays"
check geckoPage("b").error == "cert" and geckoPage("b").language == "de", "why it did not open, its language"
said.setLen 0
geckoTranslate("b")
check saidOf("translate") == @["b", "de", "en"], "put in the person's language"
geckoPlay("b", gmPause)
check saidOf("media")[0 .. 1] == @["b", "pause"], "paused"
hear("close", %*{"k": "b"})
run()
check geckoPage("b").closing, "it asked to be closed"
check geckoPasswords() == @[GeckoPassword(id: "a1", site: "https://nim-lang.org", user: "foxoman")], "whose passwords are kept"

# ---- a page on a page, let go of -----------------------------------------------------------------------------------
said.setLen 0
view = proc () =
  discard webView("https://b.org/", height = 300, key = "b")
  pushFrame(rect(100, 60, 200, 100))
  discard webView("https://nim-lang.org/", height = 100, key = "a")
  discard popFrame()
run(2)
check liesOver("gecko:a") and not liesOver("gecko:b"), "one drawn on another lies over it"
said.setLen 0
webClose("a")
check saidOf("close") == @["a"], "closed"
webVideoAlone("b")
check saidOf("alone") == @["b", "1"], "a video alone: the engine's own way"
infos["b"] = "https://b.org/\tB\t100\t0\t0\t0\tA640\x03360\x02"
hear("note", newJObject())
view = proc () = ev = webView("https://b.org/", height = 300, key = "b")
run(2)
check ev.alone == (640, 360), "... its size"
# ---- a bar over a page's foot ------------------------------------------------------------------------------------------
smoothScrolling = false                          # (its way at once)
var down = -1
view = proc () =
  discard webView("https://b.org/", height = 300, key = "b")
  down = geckoFootBar("b", 56)
said.setLen 0
run(2)
check down == 0 and saidOf("foot") == @["b", "56", "0"], "a bar over the page's foot: the engine told how high"
said.setLen 0
run(2)
check saidOf("foot").len == 0, "... once"
hear("foot", %*{"k": "b", "on": false})
run(2)
check down == 56 and saidOf("foot") == @["b", "56", "56"], "... down as one reads on (" & $down & ")"
hear("foot", %*{"k": "b", "on": true})
run(2)
check down == 0, "... and back"
said.setLen 0
webGoBack("b")
view = proc () =
  discard webView("https://b.org/other", height = 300, key = "b")
  down = geckoFootBar("b", 56)
run(2)
check saidOf("foot") == @["b", "56", "0"], "... told again to a page shown anew"
view = proc () =
  discard webView("https://b.org/other", height = 300, key = "b")
  down = geckoFootBar("b", 0)
said.setLen 0
run(2)
check down == 0 and saidOf("foot") == @["b", "0", "0"], "... taken away"
var gs = defaultGeckoSettings()
gs.memory = gmLittle
said.setLen 0
geckoSettings(gs)
check parseJson(saidOf("config")[0]){"memory"}.getInt == 1, "how much memory the engine may take"

webSuspend("b")
check saidOf("sleep") == @["b"], "asleep: its session let go of"

echo "gecko: ", passed, " checks passed"
