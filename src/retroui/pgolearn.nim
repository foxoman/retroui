## How an app runs, told to the compiler (0.99.49): Clang makes fast what runs often and puts it side
## by side when it has a profile to go by.
##
## The kit carries one of its own, `kit.profile.z`, learned from its examples in every look by
## `tools/kitprofile.py`: `retroapk` gives it to each release build (`kitProfile`). `retroapk --pgo`
## learns the app's (`learnProfile`): built with Clang's counters, run a few seconds on this computer as
## people use it (`RETRO_SMOKE`: its window shown, clicked, typed at). Nim's C names a function the same
## on every system, so nearly all of them find their counts in a phone's build. A function that never
## ran is left out of a profile: compiled as without one, not taken for one that does not matter.
##
## .. code-block:: nim
##   let p = learnProfile("nim", "app.nim", ["-d:myFlag"], secs = 12, work = "build/pgo")
##   if p.file.len > 0: flags.add profileFlags(p.file)
##   else: echo "no profile: ", p.why
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, osproc, strutils, strtabs, hashes]

import codec

proc merger(clang: string): string =
  ## (Clang's own llvm-profdata: beside it, or by its version's name)
  result = (try: clang.expandFilename except OSError: clang).parentDir / "llvm-profdata".addFileExt(ExeExt)
  if fileExists(result): return
  # (0.99.57: a script round it, as retroapk's: the Clang behind it says where its own tools are)
  let (told, ok) = execCmdEx(quoteShellCommand([clang, "-print-prog-name=llvm-profdata"]))
  if ok == 0 and fileExists(told.strip): return told.strip
  if defined(macosx):
    let (path, code) = execCmdEx("xcrun -f llvm-profdata")
    if code == 0 and fileExists(path.strip): return path.strip
  let v = execProcess(clang, args = ["-dumpversion"], options = {poUsePath}).strip.split('.')[0]
  result = findExe("llvm-profdata-" & v)
  if result.len == 0: result = findExe("llvm-profdata")

proc profileFlags*(file: string): seq[string] =
  ## Nim's flags of a build that uses the profile `file` (with Clang).
  @["--passC:-fprofile-instr-use=" & file, "--passC:-Wno-profile-instr-unprofiled",
    "--passC:-Wno-profile-instr-out-of-date", "--passC:-Wno-profile-instr-missing",
    "--passC:-Wno-backend-plugin"]

proc readsProfile*(cc, file: string): bool =
  ## The compiler `cc` takes the profile `file` (an older Clang does not read a newer one's).
  let dir = getTempDir() / ("retro-pgo-try-" & $getCurrentProcessId())
  createDir(dir)
  defer: removeDir(dir)
  writeFile(dir / "a.c", "int a(int x) { return x + 1; }\n")
  let (_, code) = execCmdEx(quoteShellCommand([cc, "-c", "-fprofile-instr-use=" & file, "-o", dir / "a.o", dir / "a.c"]))
  code == 0

proc profileFor*(cc, file, work: string; readers: openArray[string] = []): tuple[file, why: string] =
  ## (0.99.50) The profile `file` as the compiler `cc` reads it: itself, or -- an NDK's Clang older than
  ## this computer's, whose profiles it refuses -- the same counts written out by the newer
  ## `llvm-profdata` (`readers`, else this computer's) and packed again, in `work`, by the one beside `cc`.
  ## "" where it cannot be: `why`.
  if readsProfile(cc, file): return (file, "")
  let theirs = merger(cc)
  if theirs.len == 0: return ("", cc & " does not read it, and has no llvm-profdata beside it")
  createDir(work)
  let plain = work / "app.proftext"
  defer: removeFile(plain)
  var said = "no llvm-profdata here reads it"
  let mine = findExe("clang", followSymlinks = false)
  for reader in @readers & @[(if mine.len > 0: merger(mine) else: ""), findExe("llvm-profdata")]:
    if reader.len == 0: continue
    let (words, code) = execCmdEx(quoteShellCommand([reader, "merge", "-text", "-sparse", "-o", plain, file]))
    if code != 0:
      said = "llvm-profdata: " & words.strip
      continue
    let made = work / ("app-" & toHex(hash(readFile(plain)) !& hash(theirs), 8) & "-cc.profdata")
    let (why, packed) = execCmdEx(quoteShellCommand([theirs, "merge", "-sparse", "-o", made, plain]))
    if packed == 0 and readsProfile(cc, made): return (made, "")
    said = "llvm-profdata: " & why.strip
  ("", said)

proc learnProfile*(nim, app: string; flags: openArray[string]; secs = 12; work: string;
                   phone = true): tuple[file, why: string] =
  ## Builds `app` with counters in it (`flags`: Nim's, those the real build has), runs it `secs`
  ## seconds -- `phone`: in a phone's window, with a finger -- and merges what it counted. `file`:
  ## the profile, in `work`, named after what is in it; "" when there is none, `why` saying it.
  ## The app runs with a home of its own, an empty one: nothing of yours is read or changed.
  # (as it is named: ccache's `clang` is a link to ccache, which is told what to be by the name)
  let clang = findExe("clang", followSymlinks = false)
  if clang.len == 0: return ("", "it takes Clang on this computer to learn how the app runs (none found)")
  let merge = merger(clang)
  if merge.len == 0: return ("", "no llvm-profdata beside Clang (Debian's package llvm)")
  let wantsScreen = defined(linux) or defined(bsd)
  let xvfb = findExe("xvfb-run")
  let onScreen = not wantsScreen or getEnv("DISPLAY").len > 0 or getEnv("WAYLAND_DISPLAY").len > 0
  if not onScreen and xvfb.len == 0:
    return ("", "the app is run to learn, and there is no screen here (xvfb would do)")
  createDir(work)
  let learner = work / "learner".addFileExt(ExeExt)
  var args = @[nim, "c", "-d:release", "-d:useMalloc", "--cc:clang", "--hints:off", "--warnings:off",
               "--passC:-fprofile-instr-generate", "--passL:-fprofile-instr-generate",
               "--nimcache:" & work / "nimcache", "-o:" & learner]
  args.add flags
  args.add app
  if execCmd(quoteShellCommand(args)) != 0: return ("", "the app did not build with Clang's counters in it")
  let home = work / "home"
  removeDir(home)
  createDir(home)
  for f in walkDir(work):
    if f.path.endsWith(".profraw"): removeFile(f.path)
  var env = newStringTable(modeCaseSensitive)
  for k, v in envPairs(): env[k] = v
  if getEnv("XAUTHORITY").len == 0 and fileExists(getHomeDir() / ".Xauthority"):
    env["XAUTHORITY"] = getHomeDir() / ".Xauthority"
  for k in ["HOME", "USERPROFILE", "APPDATA", "LOCALAPPDATA"]: env[k] = home
  for k in ["XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_STATE_HOME"]: env[k] = home / k.toLowerAscii
  env["RETRO_SMOKE"] = $secs
  env["RETRO_SMOKE_STAY"] = "1"
  env["LLVM_PROFILE_FILE"] = work / "app-%p.profraw"
  if phone:
    env["RETRO_SIZE"] = "412x892"
    env["RETRO_TOUCH"] = "1"
  let cmd = if onScreen: @[learner] else: @[xvfb, "-a", "-s", "-screen 0 1280x1024x24", learner]
  let p = startProcess(cmd[0], workingDir = home, args = cmd[1 .. ^1], env = env, options = {poParentStreams})
  if p.waitForExit(max(90, secs * 5) * 1000) == -1: p.kill()
  p.close()
  var raws: seq[string]
  for f in walkDir(work):
    if f.path.endsWith(".profraw") and getFileSize(f.path) > 0: raws.add f.path
  if raws.len == 0: return ("", "the app ended without saying how it ran (it was stopped, or it crashed)")
  let merged = work / "app.profdata"
  let (said, code) = execCmdEx(quoteShellCommand(@[merge, "merge", "-sparse", "-o", merged] & raws))
  for f in raws: removeFile(f)
  if code != 0 or not fileExists(merged): return ("", "llvm-profdata: " & said.strip)
  # (named after what it says: Nim compiles a file again when its command changes, not when a
  # file the command names does)
  result.file = work / ("app-" & toHex(hash(readFile(merged)), 8) & ".profdata")
  for f in walkDir(work):
    if f.path.endsWith(".profdata") and f.path != merged and f.path != result.file: removeFile(f.path)
  moveFile(merged, result.file)

proc kitPaths(app: string; kit = currentSourcePath().parentDir): seq[string] =
  ## (the kit's folder as Nim writes it into the C names of an app's build: its way there from the
  ## app's folder, "/" a Z, "." an O, what is no small letter or digit its number -- and a nimble
  ## package's from its name on, which Nim takes when it knows it for one: both given then)
  let rel = relativePath(kit, app.absolutePath.parentDir).replace('\\', '/') & "/"
  proc written(rel: string): string =
    for c in rel:
      case c
      of 'a' .. 'z', '0' .. '9': result.add c
      of '/': result.add 'Z'
      of '.': result.add 'O'
      else: result.addInt ord(c)
  result.add written(rel)
  let at = rel.find("pkgs2/")
  let rest = if at >= 0: rel.find('/', at + 6) else: -1
  if rest >= 0: result.add written("pkg/" & rel[rest + 1 .. ^1])

proc kitProfile*(cc, app, work: string): tuple[file, why: string] =
  ## The kit's own profile (`kit.profile.z`) for a build of `app` with the Clang `cc`, made in `work`
  ## with that Clang's llvm-profdata: 3 to 10 % less of the processor's time a frame (measured on
  ## tools/bench.nim with a profile learned from another program). "" where it cannot be: `why`.
  let packed = currentSourcePath().parentDir / "kit.profile.z"
  if not fileExists(packed): return ("", "the kit's profile is not there")
  let merge = merger(cc)
  if merge.len == 0: return ("", "no llvm-profdata beside " & cc)
  let data = readFile(packed)
  var text = newStringOfCap(1_000_000)
  for b in zlibDecompress(data.toOpenArrayByte(0, data.high)): text.add char(b)
  let paths = kitPaths(app)
  let marked = text
  text = marked.replace("{K}", paths[0])
  if paths.len > 1:
    # (the kit's own functions a second time, by their other names)
    for b in marked.split("\n\n"):
      if "{K}" in b: text.add "\n" & b.strip(chars = {'\n'}).replace(":fe\n", "").replace("{K}", paths[1]) & "\n"
  createDir(work)
  result.file = work / ("kit-" & toHex(hash(text) !& hash(merge), 8) & ".profdata")
  if not fileExists(result.file):
    let plain = work / "kit.proftext"
    writeFile(plain, text)
    let (said, code) = execCmdEx(quoteShellCommand([merge, "merge", "-sparse", "-o", result.file, plain]))
    removeFile(plain)
    if code != 0: return ("", "llvm-profdata: " & said.strip)
  if not readsProfile(cc, result.file): return ("", cc & " does not read profiles")
