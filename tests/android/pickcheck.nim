## The phone's own file picker with nothing asked for it, and its answer (0.99.63, retroui/systemfiles), in the emulator or on a
## device: an app that does not name the right to all files opens a `filePicker`; beside it is a second one, of the same kind and as
## nameless, shut. The script picks a file as a user does. The app asks for no frames meanwhile: the file that comes wakes it.
##
##   retroapk tests/android/pickcheck.nim --debuggable -o:build/pickcheck.apk
##   sh tests/android/pickcheck.sh build/pickcheck.apk live/pick
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/[os, strutils]
import retroui, retroui/systemfiles

let outDir = dataDir("pickcheck")
createDir(outDir)

proc line(s: string) =
  let f = open(outDir / "results.txt", fmAppend)
  f.writeLine s
  f.close()
  echo "pickcheck: ", s

proc say(ok: bool; what: string) = line((if ok: "PASS " else: "FAIL ") & what)

var
  started, done = false
  first, second = false
  firstPath, secondPath = ""
  frames, before = 0

app "pickcheck", 400, 300:
  inc frames
  label "A file picked"
  if not started and frames > 3:
    started = true
    say not canAskStorage(), "the app may not ask for all the user's files"
    say systemFilesOn(), "... and has the phone's own picker by itself"
    second = true
  if filePicker(first, firstPath): say false, "the shut one took the file: " & firstPath
  if filePicker(second, secondPath):
    let text = (try: readFile(secondPath) except CatchableError: "")
    say text.strip == "the sea at Sohar", "the file picked, for the one that was open: " & secondPath.extractFilename & ", " & $text.len & " bytes"
    say not second and not first, "... and both are shut"
    line "INFO " & $frames & " frames"
    line "DONE"
    done = true
  if second and frames - before > 40:
    before = frames
    line "INFO still open, " & $frames & " frames"
  if not started: wakeIn(50)
