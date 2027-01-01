## Tests of an app run from the command line by a script (retroui/drive): RETRO_SCRIPT's steps
## (a click -- on a control, or at a point --, typing, a key, a wait for a control) done in order, RETRO_SNAPSHOT's picture of the
## window kept in memory written once they are done and the app ended; a step that fails says
## which and ends the app with 1; a script that is not one, with 2. This program is the app
## too: started with the variables, it is the app; without, it starts itself with them.
## (0.99.9: a drag step; `wait:SECONDS` the seconds as they pass; no steps: the first frame shown,
## not a black picture. 0.99.62: a window sized while it runs, the device short of memory, the app sent away and back, the
## GPU lost: each step done once the app has drawn again.)

import std/[os, osproc, strutils, strtabs, streams, times]
import retroui, retroui/[imaging, frameprof, memwatch]

if getEnv("RETRO_SCRIPT").len > 0 or getEnv("RETRO_SNAPSHOT").len > 0:
  # ---- the app the script drives ----
  var name = ""
  var count = 0
  var saved = false
  var taps = 0
  var dragged = (0, 0)
  let t0 = epochTime()
  frameReportNotes = proc (): string = "notes from the app"
  profPage = "Script"
  # (0.99.62: what Android does to an app -- told of it, each said in a label)
  var short, away, back = 0
  onMemoryPressure(proc (level: MemoryPressure) = (if level == mpCritical: inc short))
  pauseHooks.add proc () {.nimcall.} = putEnv("RETRO_TEST_AWAY", "yes")
  backHooks.add proc () {.nimcall.} = putEnv("RETRO_TEST_BACK", "yes")
  app "Script Test", 360, 240:
    label "Window " & $ui.w & " by " & $ui.h & (if short > 0: ", short " & $short else: "") &
      (if getEnv("RETRO_TEST_AWAY").len > 0: ", away" else: "") & (if getEnv("RETRO_TEST_BACK").len > 0: ", back" else: "")
    # (a stroke on a canvas: where the button was let go)
    if ui.released and ui.my > 150 and ui.mx < 290: dragged = (ui.mx, ui.my)
    if dragged != (0, 0): label("Dragged to " & $dragged[0] & "," & $dragged[1])
    # (what comes only as the seconds pass -- a thread's answer, the network's)
    if epochTime() - t0 > 0.6: label("Late")
    # (a place with no name -- a canvas's: a click at a point lands there)
    if ui.pressed and rect(300, 200, 50, 30).contains(point(ui.mx, ui.my)): inc taps
    if taps > 0: label("Tapped " & $taps)
    row:
      label "&Name:"
      edit(name, w = dp(160))
    if button("&Add"): inc count
    label("Added " & $count)
    if CtrlPressed in ui.mods and keyHit(KeyS): saved = true
    if saved: label("Saved " & name)
    if name.startsWith(' ') and name.endsWith("  "): label("Spaces kept")
    # (a button named as the window is: clicked, not the window -- 0.99.9)
    if button("Script Test", w = dp(80)): inc count, 10
  quit 0

let me = getAppFilename()
let dir = getTempDir() / "retro-script-test"
removeDir(dir)
createDir(dir)

proc runWith(script, shot: string; keyboard = 0): tuple[output: string; code: int] =
  var env = newStringTable(modeCaseSensitive)
  for k, v in envPairs(): env[k] = v
  env["RETRO_SCRIPT"] = script
  env["RETRO_SNAPSHOT"] = shot
  env["RETRO_SIZE"] = "360x240"
  if keyboard > 0: env["RETRO_KEYBOARD"] = $keyboard
  let p = startProcess(me, env = env, options = {poStdErrToStdOut})
  result.output = p.outputStream.readAll()
  result.code = p.waitForExit()
  p.close()

block stepsAndPicture:
  let r = runWith("click:Add;click:Add;click:Name;type:Retro;key:ctrl+s;wait:Saved Retro;wait:0.2",
                  dir / "app.png")
  doAssert r.code == 0, r.output
  doAssert fileExists(dir / "app.png") and readFile(dir / "app.png").startsWith("\x89PNG")

block spacesThatStay:
  # (0.99.61: a backslash and a space, one that stays at a step's ends)
  let r = runWith("click:Name;type:\\ two words\\ \\ ;wait:Spaces kept", dir / "spaces.png")
  doAssert r.code == 0, r.output

block underTheKeyboard:
  # (0.99.61: an on-screen keyboard tried: a button under it is brought above it, then clicked)
  let r = runWith("click:Name;type:a;click:Script Test;wait:Added 10", dir / "keys.png", keyboard = 130)
  doAssert r.code == 0, r.output

block aClickAtAPoint:
  let r = runWith("click:@320,210;wait:Tapped 1;click:@10,10;click:@320,215;wait:Tapped 2", dir / "point.png")
  doAssert r.code == 0, r.output

block theControlBeforeTheWindow:
  let r = runWith("click:Script Test;wait:Added 10", dir / "title.png")
  doAssert r.code == 0, r.output

block aPictureOnly:
  let r = runWith("", dir / "first.png")
  doAssert r.code == 0 and fileExists(dir / "first.png"), r.output
  let b = decodePng(readFile(dir / "first.png"))
  var colors = 0
  var seen: seq[uint32]
  for p in b.px:
    if p notin seen:
      seen.add p
      inc colors
      if colors > 8: break
  doAssert colors > 8, "no steps: the first frame shown, not a black picture (" & $colors & " colors)"

block aDrag:
  let r = runWith("drag:@40,170>@200,190;wait:Dragged to 200,190", dir / "drag.png")
  doAssert r.code == 0, r.output

block aSelfTest:
  # (0.99.9: swipes for a second, then the frame report written with the app's notes)
  let t = epochTime()
  let r = runWith("scroll:1;report:" & dir / "self.txt", dir / "self.png")
  doAssert r.code == 0, r.output
  doAssert epochTime() - t >= 1.0, "scroll:1 swiped for a second"
  let rep = readFile(dir / "self.txt")
  # (0.99.25: the kit's facts first -- "input to the screen" --, then the app's notes, then pages)
  let notesAt = ("\n" & rep).find("\nnotes from the app\n")
  doAssert notesAt >= 0 and notesAt < rep.find("page Script") and "finger down:" in rep, rep
  doAssert "input to the screen: " in rep, rep

block secondsAsTheyPass:
  let t = epochTime()
  let r = runWith("wait:0.8;wait:Late", dir / "late.png")
  doAssert r.code == 0, r.output
  doAssert epochTime() - t >= 0.8, "wait:0.8 waited " & $(epochTime() - t) & " s"

block whatAndroidDoes:
  let t = epochTime()
  let r = runWith("size:600x300;wait:Window 600 by 300;size:300X520;wait:Window 300 by 520;lowmemory:critical;wait:short 1;" &
                  "background:0.4;wait:away, back;gpulost;click:Add;wait:Added 1", dir / "android.png")
  doAssert r.code == 0, r.output
  doAssert epochTime() - t >= 0.4 and "nothing to lose" in r.output, r.output
  let b = decodePng(readFile(dir / "android.png"))
  doAssert b.w == 300 and b.h == 520, "the picture of the window as it is now: " & $(b.w, b.h)
  let bad = runWith("lowmemory:sometimes", dir / "x.png")
  doAssert bad.code == 1 and "no level" in bad.output, bad.output
  let none = runWith("size:wide", dir / "x.png")
  doAssert none.code == 1 and "W x H" in none.output, none.output

block aStepThatFails:
  let r = runWith("click:Add;click:Nothing Here;click:Add", dir / "no.png")
  doAssert r.code == 1, $r.code
  doAssert "step 2 (click:Nothing Here) failed" in r.output, r.output
  doAssert not fileExists(dir / "no.png")

block notAScript:
  let r = runWith("jump:high", dir / "x.png")
  doAssert r.code == 2 and "no step \"jump\"" in r.output, r.output

removeDir(dir)
echo "test_script: ok"
