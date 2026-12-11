## Hot reload in the running window (0.99.8: Linux and the BSDs): `retrokit run --hot APP.nim`
## builds the app so that its own modules can be built again into a library, and on every save
## the window loads that library between two frames -- the window stays where it is, as it is,
## with all the kit holds: the scrolls, what is typed, the focus, the pictures loaded, the GPU's
## textures. The app's own variables start again as its new code makes them (`keep` brings back
## what it names, as with `--live`). A change the library cannot carry -- the kit's own code, a
## module of the kit's new to the app -- starts the app again, as `--watch` does.
##
## An app does nothing for it: `app`'s block is the frame `hotFrame` runs -- `app` at the main
## module's top, under a `when` too, as every example has it (inside a proc it does not build with
## --hot). Built without -d:retroHot (`retrokit run --hot` gives it) none of this is in the app.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, times]
import core

when defined(posix):
  const RtldNow = 2
  proc c_dlopen(path: cstring; mode: cint): pointer {.importc: "dlopen", header: "<dlfcn.h>".}
  proc c_dlsym(h: pointer; name: cstring): pointer {.importc: "dlsym", header: "<dlfcn.h>".}
  proc c_dlerror(): cstring {.importc: "dlerror", header: "<dlfcn.h>".}
  # (jmp_buf is an array in C: passed as it is, never its address -- gcc 14 refuses that)
  type JmpBuf {.importc: "jmp_buf", header: "<setjmp.h>", bycopy.} = object
  proc c_setjmp(b: JmpBuf): cint {.importc: "setjmp", header: "<setjmp.h>".}
  proc c_longjmp(b: JmpBuf; v: cint) {.importc: "longjmp", header: "<setjmp.h>", noreturn.}
  var startJmp: JmpBuf

type HotView* = proc () {.cdecl.}

var
  loading = false
  current: HotView
  hotDir = getEnv("RETRO_HOT_DIR")
  signalAt = 0.0             # (when the last signal file was written: its time)
  hotLoads* = 0
    ## The libraries loaded into the running window since it opened (for tests).
  hotError* = ""
    ## Why the last library was not loaded ("" it was).

proc hotLoading*(): bool = loading
  ## (a library's own start running: its `app` opens no second window)

proc hotStop*() =
  ## (`app` in a library being loaded: its start ends here, back in `load` -- a jump, as an
  ## exception would be reported there as not caught, and the start's end lets go of every
  ## module's variables, the kit's too, the running program's)
  when defined(posix): c_longjmp(startJmp, 1)

proc signalTime(): float =
  try: getLastModificationTime(hotDir / "next").toUnixFloat except OSError: 0.0

proc hotPoll(): bool {.nimcall.} =
  ## (asked while the app waits: a new library said, a frame to load it)
  signalTime() != signalAt

proc load(lib: string; inits: openArray[string]): string =
  ## (the library opened, its modules started in order -- its `app` skipped --, its frame taken)
  when defined(posix):
    let h = c_dlopen(lib, RtldNow)       # (RTLD_LOCAL: its names its own)
    if h == nil: return $c_dlerror()
    loading = true
    when compileOption("stacktrace"):
      let frames = getFrameState()     # (the frames the jump leaves behind: back as they were)
    if c_setjmp(startJmp) == 0:
      try:
        for name in inits:
          let p = c_dlsym(h, cstring(name))
          if p != nil: cast[proc () {.nimcall.}](p)()
        let main = c_dlsym(h, "NimMainModule")
        if main != nil: cast[proc () {.nimcall.}](main)()   # (its `app` jumps back to here)
      except CatchableError as e:
        loading = false
        return "its start failed: " & e.msg
    when compileOption("stacktrace"): setFrameState(frames)
    loading = false
    let v = c_dlsym(h, "retroHotView")
    if v == nil: return "no frame in it (retroHotView)"
    current = cast[HotView](v)
    # (never let go of: what the old code registered with the kit -- a closure, a hook -- may
    # still be called)
    ""
  else:
    "hot reload is Linux's and the BSDs' (restarted)"

proc hotFrame*(own: HotView) =
  ## The app's frame: its own block, or the newest library's once one was loaded.
  if current == nil:
    current = own
    if hotDir.len > 0:
      signalAt = signalTime()
      idlePollers.add hotPoll
  if hotDir.len > 0:
    let t = signalTime()
    if t != signalAt:
      signalAt = t
      var lines: seq[string]
      try: lines = readFile(hotDir / "next").strip.splitLines
      except IOError: discard
      if lines.len > 0:
        let why = load(lines[0], lines[1 .. ^1])
        hotError = why
        if why.len == 0: inc hotLoads
        try: writeFile(lines[0] & (if why.len == 0: ".ok" else: ".fail"), why)
        except IOError: discard
        ui.redraw = true
  current()
