## What is done as the program ends is done whole, after an exception too.
##
## An exception nobody caught ends a program in Nim's "error mode": each proc it then calls comes back at its first
## step that could fail, with nothing in its hands. The procs given to `addExitProc` run in it, and after the first
## the others are not run at all (docs/nim-bugs.md, 16). So an app's state was not kept -- or read through a nil --, a
## terminal was left as the app had it, and a helper program went on by itself (0.99.61). The mode is ended here before the
## first of them: nothing to call, an app's own are put right with the kit's. Nothing is freed yet then: Nim's `main`
## leaves the program's variables where they are.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

{.used.}

when not defined(js):
  import std/exitprocs

  proc atEnd(work: proc () {.noconv.}): cint {.importc: "atexit", header: "<stdlib.h>", discardable.}

  proc mayFail() {.noinline, raises: [CatchableError].} = discard

  proc endErrorMode() {.noconv, raises: [CatchableError].} =
    # (an exception caught ends the mode: one put there by hand -- raised, in the mode, it ends the program in Nim's own
    # code --, and a call that could fail is where it is looked for. The `raises`: from a proc that raises nothing Nim
    # 2.4.4 gives the mode back as it returns)
    setCurrentException(newException(CatchableError, ""))
    try: mayFail()
    except CatchableError: discard
    setCurrentException(nil)

  # (C runs the last one given first: this before Nim's own, which runs all that `addExitProc` was ever given)
  addExitProc(proc () {.noconv.} = discard)
  atEnd(endErrorMode)
