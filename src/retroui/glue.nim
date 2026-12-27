## Retro packages' glue (0.96, docs/packages.md): a package's own code for a system -- Android's
## Java, a page's JavaScript, any system's C, C++ or Objective-C -- put in every app that
## imports the package, called from Nim and calling back.
##
## .. code-block:: nim
##   # in the package's module: its folders, beside it
##   retroGlue(android = "android", web = "web")
##
##   # Nim to the package's code: Android, a static
##   #   public static String call(Activity a, String what, String[] args)
##   # of its class; a page, what it gave Retro.glue.register(name, { what(...args) {} })
##   let id = glueCall("org.foxoman.exo.Player", "open", url)
##
##   # the package's code to Nim, from any thread: RetroGlue.post(channel, event, data) (Java),
##   # Retro.glue.post(channel, event, data) (a page), retro_glue_post(channel, event, data) (C)
##   onGlue("exo", proc (event, data: string) =
##     if event == "ended": playing = false)
##
##   # a view of the package's own over the app's window, where the app lays it out (Android:
##   # RetroGlue.view(activity, key, view); a page: Retro.glue.view(key, element)) -- hidden
##   # under the app's menus and dialogs, as `videoView`'s video is
##   glueView("exo-1", rect(x, y, w, h))
##
## On the other systems a package calls its own C straight from Nim (`{.compile.}`, `importc`,
## `nativeProc`): `glueCall` is for the code that is not C -- Java, JavaScript -- and answers ""
## where there is none.

import std/[macros, os, locks, tables]
import core, gfx, gluemarks
when defined(android) or defined(wasm): import std/[strutils, monotimes], frameprof
import uirelays/[services, input]

macro retroGlue*(folders: varargs[untyped]): untyped =
  ## The package's folders for each system, beside its module: `android` (its classes.dex and
  ## manifest.txt, as `retroapk --java` takes them), `web` (its .js files, put in the page before
  ## the app starts). Written into the C of the apps that import the package, where
  ## `retroapk` and `retroweb` find them -- nothing for the app to give.
  result = newStmtList()
  for f in folders:
    f.expectKind nnkExprEqExpr
    let kind = $f[0]
    if kind notin ["android", "web"]:
      error("retroGlue: android or web (not " & kind & ")", f)
    let dir = f.lineInfoObj.filename.parentDir / f[1].strVal
    result.add nnkPragma.newTree(nnkExprColonExpr.newTree(ident"emit", newLit(glueMarkOf(kind, dir))))

# ---- what the package's code posts ---------------------------------------------------------------

var
  postLock: Lock
  posted: seq[tuple[channel, event, data: string]]
  handlers: Table[string, seq[proc (event, data: string) {.closure.}]]
  hooked: bool
initLock(postLock)

proc retroGluePost(channel, event, data: cstring) {.exportc: "retro_glue_post", cdecl, gcsafe.} =
  ## (C's way in, from any thread: kept, the app woken for it)
  withLock postLock:
    {.cast(gcsafe).}:
      posted.add ($channel, $event, if data == nil: "" else: $data)
  interruptWaitEvent()

proc gluePostAddress*(): pointer = cast[pointer](retroGluePost)
  ## `retro_glue_post` for a library loaded while the app runs (`nativeLib`): hand it this, it
  ## calls it -- void (*)(const char *channel, const char *event, const char *data).

proc drain(): bool =
  ## (what was posted -- here, and from Java and a page through the system -- to its handlers)
  var got: seq[tuple[channel, event, data: string]]
  withLock postLock:
    got = move posted
  when defined(android) or defined(wasm):
    # (0.99.16: Java asked only when it said it posted -- not every frame and every wait)
    var asked {.global.}: JavaAsked
    let s = if askJava(asked): systemCall("glue.take", "") else: ""
    if s.len > 0 and s != "\0":
      for e in s.split('\1'):
        let p = e.split('\2', 2)
        if p.len == 3: got.add (p[0], p[1], p[2])
  for (c, ev, d) in got:
    for h in handlers.getOrDefault(c): h(ev, d)
  got.len > 0

proc onGlue*(channel: string; handler: proc (event, data: string) {.closure.}) =
  ## `handler` called, between frames, with each event the package's own code posts on
  ## `channel`.
  handlers.mgetOrPut(channel, @[]).add handler
  if not hooked:
    hooked = true
    when defined(wasm):
      # (a page's post wakes no frame by itself: looked at)
      idlePollers.add proc (): bool = drain()
      endFrameHooks.add proc () =
        if drain(): wakeIn(0)
    else:
      # (0.99.51, Qaws': every post wakes the loop -- C's and Java's --: taken as the frame it brings begins. It was
      # looked for 20 times a second, for as long as the app ran)
      beginFrameHooks.add proc () {.nimcall.} = discard drain()

proc glueCall*(target, what: string; args: varargs[string]): string =
  ## The package's code `target` asked `what` with `args`: its answer ("" none, or no such code
  ## here). Android: the static `call(Activity, String what, String[] args)` of the class
  ## `target`; a page: `what` of what was registered as `target` (`Retro.glue.register`).
  when defined(android) or defined(wasm):
    var a = target & "\t" & what
    for x in args: a.add "\t" & x
    let t0 = profBegin("system")        # (0.99.15: a span of the frame report's)
    result = systemCall("glue.call", a)
    if t0 != MonoTime(): profEnd("system: " & what, t0)
    if result == "\0": result = ""
  else:
    discard (target, what, args.len)   # (no code of the system's to call here)
    ""

# ---- a view of the package's own, where the app lays it out ----------------------------------------

type ViewState = object
  shown: bool
  under, over: bool
  at: Rect
  drawn, tries: int
  dialog: Id

var views: Table[string, ViewState]
var viewHook: bool

proc hideCoveredViews() =
  ## (after a frame: a view not drawn this frame, or under a menu or a dialog, hidden -- it sits
  ## above the kit's drawing)
  let dlg = if ui.dialogTopNow != 0: ui.dialogTopNow else: ui.dialogTop
  for key, v in views.mpairs:
    # (0.99.3: laid under the app's picture, over or under it -- Android --: a menu or a dialog is
    # drawn over it, it stays)
    let covered = not v.under and not viewsInPicture() and
                  (ui.popup != 0 or (dlg != Id(0) and v.dialog != dlg))
    if v.shown and (v.drawn != ui.frameNo or covered):
      v.shown = false
      discard systemCall("glue.hide", key)

type LaidView = tuple[key: string; r: Rect; frame: int; over: bool]
var laid: seq[LaidView]             # (the views drawn this frame, in the order they were: 0.99.52)

proc liesOver*(key: string): bool =
  ## (0.99.52) The view `key` was drawn on another in the last frame it was drawn in: its picture is put over that
  ## one's.
  for l in laid:
    if l.key == key: return l.over

proc noteLaid(key: string; r: Rect): bool =
  ## (true: one drawn before it this frame lies under it)
  for l in laid:
    if l.frame == ui.frameNo and l.key != key:
      let m = intersect(l.r, r)
      if m.w > 0 and m.h > 0: result = true
  for i in countdown(laid.high, 0):
    if laid[i].key == key or laid[i].frame < ui.frameNo - 1: laid.delete(i)
  laid.add (key, r, ui.frameNo, result)

proc glueView*(key: string; r: Rect; under = false; keys = false) =
  ## The view the package's code gave as `key` shown over the window at `r` (this frame's
  ## layout), hidden when it is not drawn or a menu is over it. Android and a page; elsewhere a
  ## package draws its pictures itself (`drawBitmap`).
  ##
  ## `under` (0.99, Android; goes in 1.0, every view then as with it -- 0.99.9): the view goes
  ## under the app's drawing instead -- what the app draws
  ## after it (a player's controls, subtitles, a card) is drawn on it, a menu or a dialog over
  ## it leaves it shown, and a press no control takes there goes to the view (`underView`). A
  ## surface view of the package's own keeps its default order (not `setZOrderMediaOverlay`).
  ## (0.99.3) Over it, on Android, the view is laid under the app's picture too, the app leaving
  ## its place clear (`overView`): a menu or a dialog is drawn over it, as under it; going from
  ## over to under, it stays where it is -- the same view, its player playing on.
  ##
  ## `keys` (0.99.52, Android): a press in it gives it the keyboard, as a web page's does
  ## (`underFocus`): what is typed goes to it until the app's own controls are pressed, or Back.
  ##
  ## (0.99.52) One drawn on another in the same frame -- a peek on a page, a small video on a large one -- lies
  ## over it: on Android two surfaces of one window have no order of their own, and the card's page could come
  ## out behind the page. A `SurfaceView` in the package's view is told (`setZOrderMediaOverlay`), nothing to
  ## do for it; two levels, no more.
  let over = noteLaid(key, r)
  when defined(android) or defined(wasm):
    if not viewHook:
      viewHook = true
      endFrameHooks.add hideCoveredViews
    var v = views.getOrDefault(key)
    v.drawn = ui.frameNo
    v.dialog = ui.curDialog
    let sr = if (under or viewsInPicture()) and defined(android): onScreenRect(r) else: r
    let dr = rect(sr.x * pxScale, sr.y * pxScale, sr.w * pxScale, sr.h * pxScale)
    let covered = not under and not viewsInPicture() and
                  (ui.popup != 0 or ((ui.dialogTopNow != 0 or ui.dialogTop != 0) and ui.curDialog == 0))
    if under != v.under: v.shown = false            # (moved under the drawing, or back over it)
    v.under = under
    when defined(android):
      if under: underView("glue:" & key, r, keys)
      elif viewsInPicture(): overView("glue:" & key, r, keys)   # (0.99.3: its place left clear)
      else: viewNode("glue:" & key, r)
    else: viewNode("glue:" & key, r)
    if over != v.over: v.shown = false              # (its place among the others is another: told)
    v.over = over
    if not covered and (not v.shown or dr != v.at):
      v.shown = systemCall("glue.show", key & "\t" & $dr.x & "\t" & $dr.y & "\t" & $dr.w & "\t" &
                           $dr.h & (if under and over: "\tuo" elif under: "\tu" elif over: "\to" else: "")) != "\0"
      v.at = dr
      # (its code gives the view a moment after it is asked for -- Java on its main thread --:
      # asked again for some seconds)
      if v.shown: v.tries = 0
      elif v.tries < 50:
        inc v.tries
        wakeIn(100)
    views[key] = v
  else:
    discard (key, r)

proc closeGlueView*(key: string) =
  ## The view `key` let go of (its window taken away).
  for i in countdown(laid.high, 0):
    if laid[i].key == key: laid.delete(i)
  if views.hasKey(key):
    views.del key
    discard systemCall("glue.hide", key)
