## How `retrokit run --hot` builds an app for hot reload (0.99.8, Linux and the BSDs; see
## `retroui/hotreload`): the program built with every function's name seen from outside it
## (`-rdynamic`, a nimbase.h of its own that hides none) and its code position-independent; on a
## save the app built again in the same cache, and the app's own modules' objects (`@m...`)
## linked into a library whose other names are the running program's; the order its modules
## start in read from the program's own start (`PreMain`); the window told (`next`). For
## retrokit and the tests.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, osproc, strutils, times, algorithm]

from std/sequtils import mapIt

proc hotHeaderDir(work: string): string =
  ## (Nim's nimbase.h with N_LIB_PRIVATE hiding nothing: the kit's functions the running program's
  ## names, for the library to find)
  let dir = work / "inc"
  createDir(dir)
  let nim = findExe("nim")
  var src = ""
  for d in [nim.parentDir.parentDir / "lib", nim.parentDir.parentDir / "lib" / "nim",
            "/usr/lib/nim", "/usr/lib/nim/lib"]:
    if fileExists(d / "nimbase.h"):
      src = d / "nimbase.h"
      break
  if src.len == 0: return ""
  let h = readFile(src).replace("#  define N_LIB_PRIVATE __attribute__((visibility(\"hidden\")))",
                                "#  define N_LIB_PRIVATE")
  writeFile(dir / "nimbase.h", h)
  dir

proc hotFlags*(work: string): seq[string] =
  ## The flags a program built for hot reload takes (its cache `work`/nc).
  let inc = hotHeaderDir(work)
  result = @["-d:retroHot", "--nimcache:" & work / "nc", "--passC:-fPIC", "--passL:-rdynamic"]
  if inc.len > 0: result.add "--passC:-I" & inc

proc hotBuild*(app, work, exe: string; extra: openArray[string] = []): tuple[ok: bool; log: string] =
  ## The app built (again) for hot reload into `exe`.
  var args = @["c", "-d:release", "-d:useMalloc", "--hints:off", "-o:" & exe]
  args.add hotFlags(work)
  for e in extra: args.add e
  args.add app
  let (o, code) = execCmdEx(quoteShell(findExe("nim")) & " " & args.mapIt(quoteShell(it)).join(" "))
  (code == 0, o)

proc hotInits(nc, mainC: string): seq[string] =
  ## (the app's own modules' starts, in the order the program's start calls them -- the main
  ## module's code itself is NimMainModule, called after them)
  if not fileExists(mainC): return
  let c = readFile(mainC)
  let at = c.find("PreMain")
  if at < 0: return
  let body = c.find('{', c.find("PreMain(void)", at))
  if body < 0: return
  let stop = c.find("\n}", body)
  for line in c[body ..< (if stop < 0: c.len else: stop)].splitLines:
    let l = line.strip
    if not l.startsWith("atm"): continue                 # (the app's modules: @m)
    let name = l.split('(')[0].strip
    if name.endsWith("Init000"): result.add name

proc hotLib*(app, work: string; n: int; builtAt: Time): tuple[lib: string; inits: seq[string]; why: string] =
  ## After `hotBuild`: the library of the app's own modules, the `n`th; `why` says why there is
  ## none (the kit's code built again too: the app is started again then).
  let nc = work / "nc"
  var objs: seq[string]
  for kind, f in walkDir(nc):
    let name = f.extractFilename
    if kind != pcFile or not name.endsWith(".o"): continue
    if name.startsWith("@m"): objs.add f
    elif getLastModificationTime(f) >= builtAt:
      return ("", @[], "the kit's own code changed (" & name & ")")
  if objs.len == 0: return ("", @[], "no module of the app's in " & nc)
  objs.sort()
  let lib = work / ("hot" & $n & ".so")
  let cc = if findExe("gcc").len > 0: "gcc" else: "cc"
  var cmd = cc & " -shared -fPIC -Wl,-Bsymbolic -o " & quoteShell(lib)
  for o in objs: cmd.add " " & quoteShell(o)
  let (o, code) = execCmdEx(cmd)
  if code != 0: return ("", @[], "the library not linked: " & o.strip)
  (lib, hotInits(nc, nc / ("@m" & app.splitFile.name & ".nim.c")), "")

proc hotSignal*(work, lib: string; inits: openArray[string]) =
  ## The running window told: load `lib`, start `inits` first.
  let tmp = work / "next.tmp"
  writeFile(tmp, lib & "\n" & inits.join("\n") & "\n")
  moveFile(tmp, work / "next")

proc hotWait*(lib: string; timeoutMs = 5000): tuple[loaded: bool; why: string] =
  ## What the window said of `lib`: loaded, or why not (and "" when it said nothing in time).
  let t0 = epochTime()
  while (epochTime() - t0) * 1000 < float(timeoutMs):
    if fileExists(lib & ".ok"): return (true, "")
    if fileExists(lib & ".fail"): return (false, readFile(lib & ".fail"))
    sleep(20)
  (false, "")
