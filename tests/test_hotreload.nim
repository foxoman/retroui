## Hot reload in the running window (0.99.8, `retrokit run --hot`; Linux): an app built for it
## (`retroui/hotbuild`), started on an X screen of its own; its code changed and its own module
## built again into a library, which the window loads between two frames -- the new code draws,
## in the same process, the kit's frames counted on from where they were (its state kept). A
## library that cannot load says why. Skipped without Xvfb, and off Linux.

import std/[os, osproc, strutils, times]
import retroui/hotbuild

when not defined(linux):
  echo "test_hotreload: skipped (Linux's)"
  quit 0
else:
  if findExe("Xvfb").len == 0:
    echo "test_hotreload: skipped (no Xvfb)"
    quit 0

  var passed = 0
  template check(cond: bool; what: string) =
    doAssert cond, what
    inc passed
    echo "  ok   ", what

  let root = currentSourcePath().parentDir.parentDir
  let work = getTempDir() / ("retro-hot-" & $getCurrentProcessId())
  removeDir(work)
  createDir(work)
  let app = work / "hotapp.nim"
  copyFile(root / "tests" / "hot" / "hotapp.nim", app)
  let outFile = work / "out.txt"

  var screen = 90 + getCurrentProcessId() mod 60          # (a display no other X server holds)
  while fileExists("/tmp/.X11-unix/X" & $screen) or fileExists("/tmp/.X" & $screen & "-lock"): inc screen
  let xvfb = startProcess(findExe("Xvfb"), args = [":" & $screen, "-screen", "0", "800x600x24"], options = {})
  sleep(800)
  putEnv("DISPLAY", ":" & $screen)
  putEnv("RETRO_GPU", "cpu")
  putEnv("HOT_OUT", outFile)
  putEnv("RETRO_HOT_DIR", work)

  let built = hotBuild(app, work, work / "hotapp", ["--path:" & root / "src"])
  check built.ok, "the app built for hot reload" & (if built.ok: "" else: ":\n" & built.log)

  proc line(): seq[string] =
    try: readFile(outFile).split(' ') except IOError: @[]

  proc waitFor(what: string; ms = 30000): seq[string] =
    let t0 = epochTime()
    while (epochTime() - t0) * 1000 < float(ms):
      let l = line()
      if l.len >= 4 and (l[0] & " " & l[1]) == what: return l
      sleep(50)
    line()

  let p = startProcess(work / "hotapp", workingDir = work, options = {})
  let first = waitFor("version 1")
  check first.len >= 4 and first[0 .. 1] == @["version", "1"], "its first code draws: " & first.join(" ")

  # (the code changed; built again; its module a library; the window told)
  writeFile(app, readFile(app).replace("version 1", "version 2"))
  let t0 = getTime()
  let again = hotBuild(app, work, work / "hotapp-next", ["--path:" & root / "src"])
  check again.ok, "built again" & (if again.ok: "" else: ":\n" & again.log)
  let lib = hotLib(app, work, 1, t0)
  check lib.why.len == 0 and fileExists(lib.lib), "the app's own module a library: " &
        (if lib.why.len > 0: lib.why else: lib.lib.extractFilename)
  hotSignal(work, lib.lib, lib.inits)
  let said = hotWait(lib.lib)
  check said.loaded, "the window loaded it" & (if said.why.len > 0: ": " & said.why else: "")
  let second = waitFor("version 2")
  check second.len >= 4 and second[0 .. 1] == @["version", "2"], "the new code draws: " & second.join(" ")
  check second.len >= 4 and first.len >= 4 and second[2] == first[2],
        "...in the same process (" & (if first.len >= 4: first[2] else: "?") & ")"
  check second.len >= 4 and first.len >= 4 and parseInt(second[3]) > parseInt(first[3]),
        "...the kit's frames counted on, not from the start: " & first[3] & " -> " & second[3]

  # (a library that cannot load: said why, the window as it was)
  writeFile(work / "broken.so", "not a library")
  hotSignal(work, work / "broken.so", [])
  let bad = hotWait(work / "broken.so")
  check not bad.loaded and bad.why.len > 0, "a library that cannot load: said why (" & bad.why.strip & ")"

  p.terminate()
  discard p.waitForExit()
  p.close()
  xvfb.terminate()
  discard xvfb.waitForExit()
  xvfb.close()
  removeDir(work)
  echo "test_hotreload: ", passed, " checks passed"
