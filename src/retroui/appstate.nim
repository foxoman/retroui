## An app's state kept across its ends: what the user was doing -- the page open, the list's
## place, a half-written message -- written as NIF (`retroui/nif`) when the app goes to the
## background and when it ends, and read back when it starts, so a phone that ended it meanwhile
## to free memory brings the user back where they were, as the guides ask.
##
## ```nim
## type Ui = object
##   page: int
##   scroll: int
##   draft: string
## var st = restoreState("main", Ui())     # (at start: as it was left, or this)
## ...
## keepState("main", st)                    # (in the frame: written only when it has to be)
## ```
##
## The kit's own -- its scrolls, the caret, a half-typed field, the focus -- with
## `keepKitState()` (0.99.43): back only when the system ended the app in the background.
##
## The value is read only when it is written -- as the app is paused or ends -- so a big state
## costs nothing a frame; with the persistent collections (`retroui/persist`) keeping one is
## free. A state that can't be read back (the app's types changed) gives the default.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[tables, os, exitprocs]
import wholefile
import uirelays/services
import core, nif

type GlobalsGone = object
  ## (destroyed as the program's variables are: after that the states can't be read)

var globalsGone: bool

proc `=destroy`(g: GlobalsGone) = globalsGone = true

var
  sentinel: GlobalsGone                                      # (first: destroyed with the rest)
  kept: OrderedTable[string, proc (): string {.closure.}]   # (each state: makes its NIF)
  written: Table[string, string]                              # (... the NIF written last)
  stateFolder* = ""
    ## Where the states are written ("": the app's own data folder, its `state` folder -- `ownDataDir`).
  hooked: bool
  ending: bool       # (0.99.43: the states written as the app ends -- not as it is paused)

proc stateDir(): string =
  # (0.99.61: on a computer `dataDir("")` is the folder of all apps: two with a state of one name had one file for both)
  if stateFolder.len > 0: stateFolder else: ownDataDir() / "state"

proc statePath*(name: string): string = stateDir() / (name & ".nif")
  ## The file the state `name` is kept in.

proc stateAsKept(name: string): string =
  ## (the file to read: the one before 0.99.61 where there is none yet)
  result = statePath(name)
  if stateFolder.len == 0 and not fileExists(result):
    let before = dataDir("") / "state" / (name & ".nif")
    if fileExists(before): return before

proc writeStates*() =
  ## Writes every kept state that changed since it was written last (the kit does it as the app
  ## is paused and as it ends; call it after a change that must not be lost).
  if globalsGone: return       # (the program's variables already freed: nothing to read)
  if testMode(): return        # (0.99.32: a test's run keeps nothing -- `setTestMode`)
  for name, make in kept:
    let t = try: make() except CatchableError: ""
    if t.len == 0 or written.getOrDefault(name) == t: continue
    try:
      createDir(stateDir())
      let p = statePath(name)
      writeWhole(p, t, sync = false)
      written[name] = t
    except CatchableError: discard

proc hookStates() =
  if hooked: return
  hooked = true
  pauseHooks.add writeStates
  endHooks.add proc () {.nimcall.} =        # (the frame loop's end: everything still there)
    ending = true
    writeStates()
  addExitProc(proc () =                     # (`quit()` on the way: nothing freed yet)
    ending = true
    writeStates())

proc keepStateWith*(name: string; make: proc (): string {.closure.}) =
  ## Keeps the state `name` made by `make` (its NIF): written as the app is paused or ends.
  hookStates()
  kept[name] = make

template keepState*(name: string; v: untyped) =
  ## Keeps `v` as the state `name`: written as NIF as the app is paused or ends, when it changed
  ## (`restoreState` reads it back). Call it every frame or once: `v` is read only then.
  bind kept
  if name notin kept: keepStateWith(name, proc (): string = toNif(v))

proc restoreState*[T](name: string; default: T): T =
  ## The state `name` as it was kept (`keepState`) when the app was paused or ended last;
  ## `default` the first time, or when it can't be read -- and in a test's run (`setTestMode`,
  ## `RETRO_TEST=1`: 0.99.32), which neither reads nor writes one.
  if testMode(): return default
  let file = stateAsKept(name)
  result = loadNif(file, T, default)
  try:
    if file == statePath(name) and fileExists(file): written[name] = readFile(file)
  except CatchableError: discard

type
  KitWidget = object
    ## (a widget's memory, as `state` keeps it)
    id: uint32
    scrollX, scrollY, caret, anchor, aux, aux2: int
    buf: string
  KitState = object
    ## (0.99.43: the kit's own -- what `keepKitState` writes)
    paused: bool              # (written as the app was paused: the system may end it meanwhile)
    focus: uint32
    pageX, pageY: int
    widgets: seq[KitWidget]

var kitKept: bool

proc keepKitState*(name = "retroui.kit") =
  ## (0.99.43) The kit's own state kept with the app's: every list's, page's and panel's scroll,
  ## the tabs and panes, the caret and what was half typed in a field, the focus. Called once at
  ## the start -- before the app's first frame -- it puts them back as they were when the system
  ## ended the app in the background (Android does to free memory; iOS too), so the user comes
  ## back where they were; an app the user ended, or one that ended itself, starts as new. The
  ## app's own values: `keepState`.
  if kitKept: return
  kitKept = true
  let back = restoreState(name, KitState())
  if back.paused:
    for w in back.widgets:
      var st = state(Id(w.id))
      st.scrollX = w.scrollX
      st.scrollY = w.scrollY
      st.caret = w.caret
      st.anchor = w.anchor
      st.aux = w.aux
      st.aux2 = w.aux2
      st.buf = w.buf
      state(Id(w.id)) = st
    ui.pageX = back.pageX
    ui.pageY = back.pageY
    if back.focus != 0: ui.focus = Id(back.focus)
  keepStateWith(name, proc (): string =
    var k = KitState(paused: not ending, focus: uint32(ui.focus), pageX: ui.pageX, pageY: ui.pageY)
    if not ending:
      for id, st in widgetStates():
        if st.scrollX == 0 and st.scrollY == 0 and st.caret == 0 and st.anchor == 0 and
           st.aux == 0 and st.aux2 == 0 and st.buf.len == 0: continue
        k.widgets.add KitWidget(id: uint32(id), scrollX: st.scrollX, scrollY: st.scrollY, caret: st.caret,
                                anchor: st.anchor, aux: st.aux, aux2: st.aux2, buf: st.buf)
    toNif(k))

proc forgetState*(name: string) =
  ## The state `name` no longer kept, its file removed (signed out, a fresh start).
  kept.del name
  written.del name
  try: removeFile(statePath(name))
  except CatchableError: discard
