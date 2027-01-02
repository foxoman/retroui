## The app woken at a time with no window, and work held from there (0.99.63, retroui/notifyat's `wakeAppAt`, `onAppWoken`;
## retroui/workservice), in the emulator or on a device. Opened it sets an alarm and is put away and ended by the script;
## woken, it holds a work of ten seconds -- the processor and the Wi-Fi kept awake meanwhile -- and writes what it saw.
##
##   retroapk tests/android/wakecheck.nim --debuggable -o:build/wakecheck.apk
##   sh tests/android/wakecheck.sh build/wakecheck.apk live/wake
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/[os, strutils, times]
import retroui, retroui/[jobs, native, notifyat, workservice]

let outDir = dataDir("wakecheck")
createDir(outDir)

proc line(s: string) =
  let f = open(outDir / "results.txt", fmAppend)
  f.writeLine s
  f.close()
  echo "wakecheck: ", s

proc say(ok: bool; what: string) = line((if ok: "PASS " else: "FAIL ") & what)

proc woken(tag: string) {.nimcall, gcsafe.} =
  {.cast(gcsafe).}:
    let due = (try: parseFloat(readFile(outDir / "due.txt").strip) except CatchableError: 0.0)
    say tag == "rec", "woken, its tag: " & tag
    say not appRunning(), "... with no window"
    line "INFO " & formatFloat(epochTime() - due, ffDecimal, 1) & " s after its time, alarms on time allowed: " & $exactAllowed()
    let dest = outDir / "rec.ts"
    let j = job(proc (c: JobCtl): string =
      for i in 1 .. 20:
        writeFile(dest & ".part", "x".repeat(i * 1024))
        os.sleep(500)
      "done")
    say j.keepRunning("Recording", dest) and workHeld(), "work held from there"
    os.sleep(3000)
    say javaStatic("org.retro.RetroWork", "awakeNow", jactivity()) == "true", "... the processor and the Wi-Fi kept awake"
    writeFile(outDir / "phase.txt", "held")
    for i in 1 .. 60:
      if not workHeld(): break
      os.sleep(500)
    say j.ended and not workHeld(), "the work over: nothing held any more"
    say javaStatic("org.retro.RetroWork", "awakeNow", jactivity()) != "true", "... and nothing kept awake"
    line "DONE"

onAppWoken(woken)
var asked = false
app "wakecheck", 400, 300:
  label "The app woken at a time"
  if not asked:
    asked = true
    if not fileExists(outDir / "results.txt"):
      let at = getTime() + initDuration(seconds = 45)
      writeFile(outDir / "due.txt", $(at.toUnixFloat))
      discard wakeAppAt(at, "rec")
      writeFile(outDir / "phase.txt", "set")
