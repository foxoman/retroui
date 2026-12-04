## Tests of retroui/flowkit: the kit's waits as steps of a flow, on Linux with no screen lock, no
## store and the desktop's own data -- the screen lock not asked, nothing bought, the contacts
## and the music let, a download that fails told, the question of a document's changes: Esc
## keeps it open, No (Alt+N) closes it, Yes (Enter, the first) saves it.

import std/[os, strutils]
import retroui, retroui/[headless, flowkit, oauth]
import retroui/uirelays/input

useHeadless(500, 400)
startApp("Flowkit", 500, 400)
var clock = 1000
inputRelays.getTicks = proc (): int = clock
proc frame(ms = 16) =
  clock += ms
  discard beginFrame()
  label "flowkit"
  endFrame()
proc until(cond: proc (): bool) =
  for i in 0 ..< 3000:
    frame()
    if cond(): return
    os.sleep(2)

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

var log: seq[string]

block systemSheets:
  discard flow("sheets"):
    log.add "unlocked " & $unlocked("To show the passwords")
    log.add "bought " & $bought("pro").kind
    log.add "contacts " & $allowed(acContacts)
    log.add "music " & $allowed(acMusic)
  until(proc (): bool = log.len == 4)
  check log == @["unlocked false", "bought seNone", "contacts true", "music true"],
        "no screen lock, no store here; the desktop's own contacts and music: " & $log

block downloadFailed:
  log.setLen(0)
  discard flow("download"):
    let err = downloaded("http://127.0.0.1:1/nothing", getTempDir() / "flowkit-nothing.bin", timeoutSec = 5)
    log.add (if err.len > 0: "failed" else: "came")
  until(proc (): bool = log.len == 1)
  check log == @["failed"], "a download that could not come: what went wrong told"

block pickedBesideAnother:
  # (a flow's Save As while the app's own Save As -- the same mode and title -- is drawn closed
  # every frame: the flow's keeps what is typed, 0.98)
  log.setLen(0)
  var appSaveAs = false
  var appPicked = ""
  let dir = getTempDir() / "flowkit-pick"
  createDir(dir)
  discard flow("save as"):
    log.add pickFile(fmSave, ["*.txt"], "Save As", dir / "start.txt")
  proc frameWithPicker() =
    clock += 16
    discard beginFrame()
    label "flowkit"
    discard filePicker(appSaveAs, appPicked, fmSave, ["*.txt"], "Save As")
    endFrame()
  for i in 0 ..< 3: frameWithPicker()
  for c in "kept":
    var e = Event(kind: TextInputEvent)
    e.text[0] = c
    headlessInput(Event(kind: KeyDownEvent, key: KeyNone))
    headlessInput(e)
    frameWithPicker()
  headlessInput(Event(kind: KeyDownEvent, key: KeyEnter))
  for i in 0 ..< 200:
    frameWithPicker()
    if log.len == 1: break
  check log.len == 1 and log[0].extractFilename.startsWith("start.txtkept") or
        log.len == 1 and log[0].endsWith("kept"),
        "a flow's Save As beside the app's own, closed: what was typed kept (" & $log & ")"

block builtOnly:
  # (signing in, an update found and fetched: built here, not run -- no network in a test)
  log.setLen(0)
  discard flow("built"):
    if log.len > 999:
      let f = signedIn(googleProvider("id", "", ["email"]))
      let u = updateFound("https://example.com/update.json", "key", "1.0")
      let got = fetchedUpdate(u)
      log.add $f.state & u.version & got.path & got.error
    log.add "built"
  until(proc (): bool = log.len == 1)
  check log == @["built"], "signedIn, updateFound, fetchedUpdate built into a flow"

var saved = 0
proc saveDoc(): bool =
  inc saved
  true

for (key, mods, want, wantSaved) in [(KeyEsc, {}, "open", 0), (KeyN, {AltPressed}, "closed", 0),
                                     (KeyEnter, {}, "closed", 1)]:
  log.setLen(0)
  saved = 0
  discard flow("close"):
    log.add (if keepChanges("Report", saveDoc()): "closed" else: "open")
  frame()
  frame()
  headlessInput(Event(kind: KeyDownEvent, key: key, mods: mods))
  until(proc (): bool = log.len == 1)
  check log == @[want] and saved == wantSaved,
        "the question of the changes, " & $key & ": the document " & want & ", saved " & $saved

stopApp()
echo "flowkit: ", passed, " checks passed"
