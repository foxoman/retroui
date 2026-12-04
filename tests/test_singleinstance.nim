## `singleInstance` (retroui/device): a first copy that takes nothing handed to it -- being
## killed, hung -- is not waited for past two seconds: this copy runs, what it handed taken back
## (0.99).

import std/[os, osproc, strutils, times]
import retroui/device {.all.}

if paramCount() >= 1 and paramStr(1) == "hang":
  sleep(20_000)                 # (a first copy that never reads what is handed to it)
  quit 0

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

when defined(linux):
  let id = "retro-single-test-" & $getCurrentProcessId()
  let dir = instanceDir(id)
  createDir(dir)
  let hung = startProcess(getAppFilename(), args = ["hang"])
  sleep(200)
  writeFile(dir / "pid", $hung.processID)
  let t0 = epochTime()
  let first = singleInstance(id)
  let took = epochTime() - t0
  check first and took >= 1.5 and took < 6, "a first copy that takes nothing: this one runs (" &
        formatFloat(took, ffDecimal, 1) & " s)"
  var links = 0
  for k, f in walkDir(dir):
    if f.endsWith(".link"): inc links
  check links == 0 and readFile(dir / "pid").strip == $getCurrentProcessId(),
        "what it handed taken back; its number in the pid file"
  hung.terminate()
  discard hung.waitForExit()
  hung.close()
  removeDir(dir)
echo "singleinstance: ", passed, " checks passed"
