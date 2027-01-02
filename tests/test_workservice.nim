## Work that goes on with the app away (retroui/workservice, 0.99.62, from Ramsa TV): what the system is told and when, several
## works in one notification, a job followed to its end, a downloads' queue kept, the window closed while there is any --
## against a fake Java side, as tools/android/RetroWork.java answers.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/[os, osproc, streams, strutils]
import retroui
import retroui/[jobs, downloads, workservice]
import retroui/native {.all.}
import retroui/uirelays/services
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("Work", W, H)
view = proc () = label "Films"
run()
check not holdWork("sync", "Sending photos", "12 of 40", 0.3) and not workHeld(),
      "a computer's program goes on by itself: no service, and it says so"

# ---- Android's side ----------------------------------------------------------------------------------------------
var calls: seq[seq[string]]           # (show: its title, its words, how far; stop)
var allowed = true                    # (Android lets it begin: not with the app away)
var away = false                      # (the app was put away: `minimizeApp`)
systemRelays.call = proc (name, arg: string): string {.gcsafe, nimcall.} =
  {.cast(gcsafe).}:
    if name.endsWith("ping"): return "s1"
    let f = arg.split('\t')
    if name == "native.static" and f.len > 1 and f[0] == "org.retro.RetroWork":
      calls.add f[1 .. ^1]
      return if f[1] == "show" and not allowed: "sfalse" else: "strue"
    "n"
systemRelays.minimize = proc (): bool {.nimcall.} =
  away = true
  true
bridgeState = 0                       # (asked again: there is a Java side now)

proc last(): string = (if calls.len > 0: calls[^1].join(" ") else: "")

block asked:
  check holdWork("sync", "Sending photos", "12 of 40", 0.3) and workHeld("sync") and "Sending photos" in last() and
        "12 of 40" in last() and last().endsWith("30"), "held: its title, its words, how far (" & last() & ")"
  let n = calls.len
  check holdWork("sync", "Sending photos", "12 of 40", 0.3) and calls.len == n, "the same words again: nothing asked"
  check holdWork("rec", "Recording", "4.0 MB") and "Sending photos, Recording" in last() and "4.0 MB" in last(),
        "two works: one notification (" & last() & ")"
  dropWork("sync")
  check workHeld() and not workHeld("sync") and "Sending" notin last() and last().endsWith("-1"), "one over: the other's alone"
  requestClose()
  run()
  check away, "the window closed while there is work: the app is put away, not ended"
  dropWork("rec")
  check not workHeld() and calls[^1][0] == "stop", "the last over: the service ends"
  let m = calls.len
  dropWork("rec")
  check calls.len == m, "... once"
  allowed = false
  check not holdWork("late", "Sending", "") and not workHeld(), "Android does not let it begin: false, and nothing is held"
  allowed = true

block followed:
  # (a job until its end; its words from the file it writes)
  let dest = getTempDir() / "retro-work.ts"
  writeFile(dest & ".part", "x".repeat(2048))
  let j = job(proc (c: JobCtl): string =
    while not c.cancelled: os.sleep(20)
    "done")
  check j.keepRunning("Recording", dest) and "2.0 KB" in last(), "a job kept until it ends: how much so far (" & last() & ")"
  let poll = idlePollers[^1]
  writeFile(dest & ".part", "x".repeat(4096))
  ticks += 1100
  discard poll()
  check "4.0 KB" in last(), "... its words brought up to date each second"
  ui.paused = true
  ticks += 1100
  check poll(), "the app away: a frame of it is run, its own code goes on"
  ui.paused = false
  j.cancel()
  for _ in 0 ..< 200:
    if j.ended: break
    os.sleep(10)
  ticks += 1100
  discard poll()
  check not workHeld() and calls[^1][0] == "stop", "the job over: the service ends"
  check not j.keepRunning("Recording", dest), "an ended one is not kept"
  removeFile(dest & ".part")

block noWindow:
  # (0.99.63: begun with no window -- an alarm woke the app --: no frame looks at it, a thread does)
  let dest = getTempDir() / "retro-work2.ts"
  writeFile(dest & ".part", "x".repeat(1024))
  ui.running = false
  let j = job(proc (c: JobCtl): string =
    while not c.cancelled: os.sleep(20)
    "done")
  check j.keepRunning("Recording", dest) and workHeld(), "work begun with no window is held"
  writeFile(dest & ".part", "x".repeat(5120))
  for _ in 0 ..< 400:
    if "5.0 KB" in last(): break
    os.sleep(10)
  check "5.0 KB" in last(), "... its words brought up to date (" & last() & ")"
  j.cancel()
  for _ in 0 ..< 400:
    if not workHeld(): break
    os.sleep(10)
  check not workHeld() and calls[^1][0] == "stop", "... and the service ends with it"
  ui.running = true
  removeFile(dest & ".part")

block queue:
  let python = if findExe("python3").len > 0: "python3" else: "python"
  let server = startProcess(python, args = [currentSourcePath().parentDir / "dlmock.py"], options = {poUsePath})
  let base = "http://127.0.0.1:" & server.outputStream.readLine.strip
  let home = getTempDir() / "retro-work"
  removeDir(home)
  createDir(home)
  putEnv("XDG_DATA_HOME", home)
  let d = openDownloads("films", showProgress = false)
  d.keepRunning()
  d.add(base & "/slow", home / "s.bin", "Slow", id = "s")
  for _ in 0 ..< 100:
    d.tick()
    if workHeld(): break
    os.sleep(50)
  check workHeld() and "Downloading 1 file" in last(), "a queue that runs is kept (" & last() & ")"
  d.pause("s")
  d.tick()
  check not workHeld() and calls[^1][0] == "stop", "nothing of it runs: the service ends"
  server.terminate()
  server.close()
  removeDir(home)

echo "test_workservice ok (", passed, " checks)"
