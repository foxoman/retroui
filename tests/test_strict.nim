## RETRO_STRICT=1 (0.97): a picture decoded on the window's thread during a frame is said, where;
## so is a frame longer than 8 ms, with how much of it was the app's code. Without it, nothing.

import std/[os, osproc, strutils]

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let root = currentSourcePath().parentDir.parentDir
let exe = getTempDir() / "retro-strict-app"
let (o, code) = execCmdEx("nim c --hints:off --warnings:off -d:release --path:" & quoteShell(root / "src") &
                          " -o:" & quoteShell(exe) & " " & quoteShell(root / "tests" / "strict" / "slowapp.nim"))
doAssert code == 0, o
putEnv("RETRO_STRICT", "1")
let (said, c1) = execCmdEx(quoteShell(exe))
check c1 == 0 and "RETRO_STRICT: a picture decoded on the window's thread during a frame" in said,
      "a picture decoded on the window's thread in a frame: said" & (if c1 != 0: said else: "")
check "RETRO_STRICT: a frame of " in said and "the app's code 1" in said,
      "a frame of 15 ms: said, with the app's code's share"
putEnv("RETRO_STRICT", "")
let (quiet, _) = execCmdEx(quoteShell(exe))
check "RETRO_STRICT" notin quiet, "without RETRO_STRICT: nothing said"
removeFile(exe)
echo "strict: ", passed, " checks passed"
