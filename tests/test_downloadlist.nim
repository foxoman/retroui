## The downloads an app keeps (retroui/downloads, 0.99.1): a queue two at a time, paused and
## resumed from where it was, kept across the app being closed and opened again, removed with
## its file -- against tests/dlmock.py.

import std/[os, osproc, streams, strutils, exitprocs]
import retroui/[downloads, fetch]

let python = if findExe("python3").len > 0: "python3" else: "python"
let server = startProcess(python, args = [currentSourcePath().parentDir / "dlmock.py"], options = {poUsePath})
proc stopAtExit(p: Process) =
  # (0.99.18: the closure's own reference -- the global `server` is freed before the exit procs
  # run: ASan's use after free)
  addExitProc(proc () = p.terminate())
stopAtExit(server)
let base = "http://127.0.0.1:" & server.outputStream.readLine.strip
let home = getTempDir() / "retro-downloadlist"
removeDir(home)
createDir(home)
putEnv("XDG_DATA_HOME", home)

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

var want = newString(3 * 1024 * 1024)
for i in 0 ..< want.len: want[i] = char((i * 7 + (i shr 8)) and 255)

proc until(d: Downloads; cond: proc (): bool; tenths = 150): bool =
  for _ in 0 ..< tenths:
    d.tick()
    if cond(): return true
    sleep(100)
  false

var d = openDownloads("test", showProgress = false)
d.add(base & "/file.bin", home / "a.bin", "A", id = "a")
d.add(base & "/file.bin", home / "b.bin", "B", id = "b")
d.add(base & "/slow", home / "s.bin", "Slow", id = "s")
d.add(base & "/file.bin", home / "a.bin", "A again", id = "a")
check d.items.len == 3 and d.items[0].title == "A", "three in the list (the same id once)"
d.tick()
var running = 0
for it in d.items:
  if it.state == dsRunning: inc running
check running == 2, "two at a time"
check d.until(proc (): bool = d.items[0].state == dsDone and d.items[1].state == dsDone),
      "the first two whole"
check readFile(home / "a.bin") == want and readFile(home / "b.bin") == want and d.items[0].progressOf == 1.0,
      "their bytes, all of them"
check d.until(proc (): bool = downloadedSoFar(home / "s.bin") > 0 and d.items[2].state == dsRunning),
      "the third started when one ended"
d.pause("s")
check d.items[2].state == dsPaused, "paused"
sleep(600)
d.tick()
let kept = downloadedSoFar(home / "s.bin")
check kept > 0 and fileExists(home / "s.bin.part"), "what came kept (" & $kept & " bytes)"

# (the app closed and opened again: the list as it was)
d = openDownloads("test", showProgress = false)
check d.items.len == 3 and d.items[0].state == dsDone and d.items[2].state == dsPaused and
      d.items[2].title == "Slow", "opened again: the list as it was left"
d.resume("s")
check d.until(proc (): bool = downloadedSoFar(home / "s.bin") > kept, 50),
      "resumed: it goes on (from its start again: /slow takes no range)"
d.remove("s", deleteFile = true)
d.tick()
sleep(300)
check d.items.len == 2 and not fileExists(home / "s.bin.part") and not fileExists(home / "s.bin"),
      "removed, with what came of it"
d.add(base & "/missing", home / "m.bin", id = "m")
check d.until(proc (): bool = d.items[2].state == dsFailed) and d.items[2].error.len > 0,
      "a failed one says why (" & d.items[2].error & ")"
removeDir(home)
echo "downloadlist: ", passed, " checks passed"
