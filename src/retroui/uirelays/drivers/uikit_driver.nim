# iOS backend driver. Sets all hooks from core/input and core/screen.
# uikit_backend.m starts UIKit, shows the app's pixels and queues touches
# and keys; surface_driver turns that into relays.
#
# Build on a Mac: compile the app with `--os:macosx -d:ios` and the iOS
# SDK's clang, and put it in an .app bundle (see README.md).

import ../input
import ../services
import ../screen
import surface_driver

{.compile("uikit_backend.m", "-fobjc-arc").}
{.passL: "-framework UIKit -framework Foundation -framework CoreGraphics " &
         "-framework CoreText -framework QuartzCore -framework OpenGLES".}

proc hidKey(code: int32): KeyCode =
  ## USB HID keyboard usages (UIKeyboardHIDUsage) to ours.
  case code
  of 4..29: KeyCode(ord(KeyA) + code - 4)         # a..z
  of 30..38: KeyCode(ord(Key1) + code - 30)       # 1..9
  of 39: Key0
  of 58..69: KeyCode(ord(KeyF1) + code - 58)      # F1..F12
  of 40, 88: KeyEnter                             # Return, keypad Enter
  of 41: KeyEsc
  of 42: KeyBackspace
  of 43: KeyTab
  of 44: KeySpace
  of 45: KeyMinus
  of 47: KeyLeftBracket
  of 48: KeyRightBracket
  of 49: KeyBackslash
  of 51: KeySemicolon
  of 52: KeyQuote
  of 53: KeyBackquote
  of 46: KeyEqual
  of 54: KeyComma
  of 55: KeyPeriod
  of 56: KeySlash
  of 57: KeyCapslock
  of 73: KeyInsert
  of 74: KeyHome
  of 75: KeyPageUp
  of 76: KeyDelete
  of 77: KeyEnd
  of 78: KeyPageDown
  of 79: KeyRight
  of 80: KeyLeft
  of 81: KeyDown
  of 82: KeyUp
  of 84: KeySlash                                 # keypad /
  of 86: KeyMinus                                 # keypad -
  of 87: KeyPlus                                  # keypad +
  of 89..97: KeyCode(ord(Key1) + code - 89)       # keypad 1..9
  of 98: Key0                                     # keypad 0
  of 99: KeyPeriod                                # keypad .
  of 103: KeyEqual                                # keypad =
  of 133: KeyComma                                # keypad ,
  else: KeyNone

proc initUIKitAccess*()

proc urComposeTake(caret: ptr cint): cstring {.importc: "uirelays_compose_take", cdecl.}
proc urTextCaret(x, y, w, h: cint) {.importc: "uirelays_text_caret", cdecl.}
proc urMemoryWarning(): cint {.importc: "uirelays_memory_warning", cdecl.}
proc cFreeText(p: pointer) {.importc: "free", header: "<stdlib.h>".}
proc urGlStart(): cint {.importc: "uirelays_gl_start", cdecl.}
proc urGlStop() {.importc: "uirelays_gl_stop", cdecl.}
proc urGlReady(): cint {.importc: "uirelays_gl_ready", cdecl.}
proc urGlSwap(): cint {.importc: "uirelays_gl_swap", cdecl.}
proc urGlProc(name: cstring): pointer {.importc: "uirelays_gl_proc", cdecl.}
proc urMainView(): pointer {.importc: "uirelays_main_view", cdecl.}
proc urPointer(kind: cint) {.importc: "uirelays_pointer", cdecl.}
proc urFullScreen(on: cint) {.importc: "uirelays_full_screen", cdecl.}

proc initUIKitDriver*() =
  ## Points the relays at iOS (the surface driver's, with its keys).
  initSurfaceDriver(hidKey)
  initUIKitAccess()
  systemRelays.memoryWarning = proc (): int = int(urMemoryWarning())
  # what an input method composes (UITextInput), and where the box's caret
  # is for its suggestions
  composeTake = proc (caret: var int): string =
    var c: cint
    let p = urComposeTake(addr c)
    caret = int(c)
    if p != nil:
      result = $p
      cFreeText(p)
  textCaretRelay = proc (x, y, w, h: int) = urTextCaret(x.cint, y.cint, w.cint, h.cint)
  # (0.99.34: an iPad's pointer takes the app's cursor -- a beam over text)
  windowRelays.setCursor = proc (c: CursorKind) = urPointer(cint(ord(c)))
  # the status bar away, and back (`fullScreenWindow`)
  frameRelays.setFullScreen = proc (on: bool) = urFullScreen(cint(ord(on)))
  # (0.99.5: the app's view, for a GPU's API that draws on it itself -- Metal)
  windowRelays.nativeWindow = proc (): tuple[kind: string; a, b: pointer] =
    let v = urMainView()
    if v == nil: ("", nil, nil) else: ("uikit", v, nil)
  # (0.99.3: the GPU renderer -- OpenGL ES in a view of its own over the app's, uikit_backend.m)
  gpuRelays = GpuRelays(
    startGpu: proc (): bool = urGlStart() != 0,
    stopGpu: proc () = urGlStop(),
    swapGpu: proc (): bool = urGlSwap() != 0,
    gpuProc: proc (name: cstring): pointer = urGlProc(name),
    gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = 0,
    gpuReady: proc (): bool = urGlReady() != 0)

# ---- screen readers (VoiceOver) ----

import ../access

type
  UrAccessNode {.bycopy.} = object
    ## (uikit_backend.m's, field for field)
    nodeId: uint32
    parent, role: cint
    states: uint32
    x, y, w, h: cint
    lo, hi, now, step: float64
    caret, selA, selB, pos, count, level: cint
    name, value, help, key: cstring
    actions, testId: cstring   # (0.99.43: its own actions, a line each; what tests find it by)

proc urAccessUpdate(nodes: ptr UrAccessNode; n, focus: cint) {.importc: "uirelays_access_update", cdecl.}
proc urAccessTake(action: ptr cint; id: ptr uint32; num: ptr float64; text: ptr cstring): cint
  {.importc: "uirelays_access_take", cdecl.}
proc cFree(p: pointer) {.importc: "free", header: "<stdlib.h>".}

proc uikitAccessUpdate(nodes: openArray[AccessNode]; focus: int) =
  var arr = newSeq[UrAccessNode](nodes.len)
  var acts = newSeq[string](nodes.len)      # (kept alive through the call)
  for i, n in nodes:
    for k, a in n.actions:
      if k > 0: acts[i].add '\n'
      acts[i].add a
    arr[i] = UrAccessNode(nodeId: n.id, parent: n.parent.cint, role: ord(n.role).cint,
                          states: uint32(cast[uint16](n.states)),
                          x: n.x.cint, y: n.y.cint, w: n.w.cint, h: n.h.cint,
                          lo: n.lo, hi: n.hi, now: n.now, step: n.step,
                          name: cstring(n.name), value: cstring(n.value),
                          help: cstring(n.help), key: cstring(n.key),
                          actions: cstring(acts[i]), testId: cstring(n.testId))
  urAccessUpdate(if arr.len > 0: addr arr[0] else: nil, arr.len.cint, focus.cint)

proc takeAccessAsks() =
  var action: cint
  var id: uint32
  var num: float64
  var text: cstring
  while urAccessTake(addr action, addr id, addr num, addr text) != 0:
    let t = if text != nil: $text else: ""
    if text != nil: cFree(text)
    if action == -1: accessListening = true
    elif action == -2: accessListening = false
    elif action >= 0 and action <= ord(high(AccessAction)):
      accessRequests.add AccessRequest(action: AccessAction(action), id: id, text: t, num: num)

var basePoll: proc (e: var Event; flags: set[InputFlag]): bool {.nimcall.}
var baseWait: proc (e: var Event; t: int; flags: set[InputFlag]): bool {.nimcall.}

proc initUIKitAccess*() =
  ## Screen readers (VoiceOver): the tree given to the view, what it asks
  ## taken with every event.
  basePoll = inputRelays.pollEvent
  baseWait = inputRelays.waitEvent
  inputRelays.pollEvent = proc (e: var Event; flags: set[InputFlag]): bool =
    result = basePoll(e, flags)
    takeAccessAsks()
  inputRelays.waitEvent = proc (e: var Event; t: int; flags: set[InputFlag]): bool =
    result = baseWait(e, t, flags)
    takeAccessAsks()
  accessRelays = AccessRelays(start: proc (): bool = true, update: uikitAccessUpdate)
