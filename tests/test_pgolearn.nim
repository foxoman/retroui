## 0.99.49: the kit's own profile fits the build it is given to: its names are the functions' of a
## program that lies beside the kit, somewhere else, or uses it as a nimble package; Clang takes it
## and finds its counts. Skipped where there is no Clang with its llvm-profdata.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, osproc, strutils, sets]
include retroui/pgolearn

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let clang = findExe("clang", followSymlinks = false)
if clang.len == 0 or merger(clang).len == 0:
  echo "test_pgolearn: skipped (no Clang with llvm-profdata)"
  quit 0
let dir = getTempDir() / "retro-test-pgolearn"
removeDir(dir)
createDir(dir / "app")
let app = dir / "app" / "hello.nim"
writeFile(app, """
import retroui
var n = 0
app "Hello", 320, 120:
  if button("&Press"): inc n
  label $n
""")

let (file, why) = kitProfile(clang, app, dir / "work")
check file.len > 0 and fileExists(file), "a profile for this Clang " & why
check kitProfile(clang, app, dir / "work").file == file, "... the same one next time, not made again"
let src = currentSourcePath().parentDir.parentDir / "src"
let cache = dir / "cache"
let (said, code) = execCmdEx(quoteShellCommand(["nim", "c", "--compileOnly", "--hints:off", "--warnings:off", "-d:release",
  "--os:android", "--cpu:arm64", "--path:" & src, "--nimcache:" & cache, "-o:" & dir / "x", app]))
check code == 0, "its C, a phone's " & said
let names = execProcess(merger(clang), args = ["show", "--all-functions", file], options = {poUsePath})
var known: HashSet[string]
for l in names.splitLines:
  if l.startsWith("  ") and l.endsWith(":") and not l.startsWith("   "): known.incl l.strip(chars = {' ', ':'})
check known.len > 3000, "thousands of functions in it (" & $known.len & ")"
var core, found = 0
let c = readFile(cache / "@pretroui@score.nim.c")
for k in known:
  if ':' notin k and k.endsWith("Zretroui" & "Zcore"):
    inc core
    if (k & ")(") in c: inc found
# (what a small app never calls is not in it)
check core > 100 and found * 100 > core * 60, "the kit's core: " & $found & " of its " & $core & " functions are the phone build's"
check kitPaths("/home/me/apps/hello.nim", "/home/me/.nimble/pkgs2/retroui-0.99.49-0a1b/retroui") ==
      @["OOZOnimbleZpkgs2Zretroui450O99O49450a1bZretrouiZ", "pkgZretrouiZ"],
      "the kit as a nimble package: its folder's name, and the name Nim gives a package it knows"
removeDir(dir)
echo "test_pgolearn: ", passed, " checks passed"
