# Android backend driver. Sets all hooks from core/input and core/screen.
# android_glue.c runs the app on its own thread under a NativeActivity,
# queues its input and puts its pixels in the window; surface_driver turns
# that into relays.
#
# Build with `--os:android --cpu:arm64 --app:lib --noMain` into libmain.so
# and pack it into an APK whose activity is android.app.NativeActivity (or
# android/UiRelaysActivity.java); see README.md.

import ../input, ../screen, ../services, ../access, ../coords
import surface_driver

{.compile: "android_glue.c".}
when defined(retroIme):
  {.compile: "android_ime.c".}   # (0.99.50, `retroapk --ime`: the app is a keyboard)
{.passL: "-landroid -llog -ldl".}

proc uirelaysMainEnded() {.exportc: "uirelays_main_ended", cdecl.} =
  ## (android_glue.c, when NimMain has returned on this thread) The cycle
  ## collector's roots of this thread let go: a start run again in this
  ## process, on another thread, finds no object still counted as a root of
  ## this one (whose last reference let go there would read a list that is
  ## not its thread's). Again while freeing made new roots.
  for i in 0 .. 3: GC_fullCollect()

proc androidKey(code: int32): KeyCode =
  ## AKEYCODE_* to ours.
  case code
  of 29..54: KeyCode(ord(KeyA) + code - 29)       # A..Z
  of 7..16: KeyCode(ord(Key0) + code - 7)         # 0..9
  of 131..142: KeyCode(ord(KeyF1) + code - 131)   # F1..F12
  of 66, 160, 23: KeyEnter                        # ENTER, NUMPAD_ENTER, DPAD_CENTER
  of 62: KeySpace
  of 111, 4: KeyEsc                               # ESCAPE, BACK
  of 61: KeyTab
  of 67: KeyBackspace                             # DEL
  of 112: KeyDelete                               # FORWARD_DEL
  of 124: KeyInsert
  of 21: KeyLeft
  of 22: KeyRight
  of 19: KeyUp
  of 20: KeyDown
  of 92: KeyPageUp
  of 93: KeyPageDown
  of 122: KeyHome
  of 123: KeyEnd
  of 115: KeyCapslock
  of 55: KeyComma
  of 56: KeyPeriod
  of 76: KeySlash
  of 69: KeyMinus
  of 71: KeyLeftBracket
  of 72: KeyRightBracket
  of 73: KeyBackslash
  of 74: KeySemicolon
  of 75: KeyQuote
  of 68: KeyBackquote
  of 70: KeyEqual
  of 81, 157: KeyPlus                             # PLUS, NUMPAD_ADD
  of 82: KeyMenu                                  # MENU
  of 144..153: KeyCode(ord(Key0) + code - 144)    # NUMPAD_0..9
  of 154: KeySlash                                # NUMPAD_DIVIDE
  of 156: KeyMinus                                # NUMPAD_SUBTRACT
  of 158: KeyPeriod                               # NUMPAD_DOT
  of 159: KeyComma                                # NUMPAD_COMMA
  of 161: KeyEqual                                # NUMPAD_EQUALS
  else: KeyNone

proc urHeat(): cint {.importc: "uirelays_heat", cdecl.}
proc urJavaPosted(): cint {.importc: "uirelays_java_posted", cdecl, gcsafe.}
proc urConfigured(night: ptr cint): cint {.importc: "uirelays_configured", cdecl, gcsafe.}
proc urWebChanged(): cint {.importc: "uirelays_web_changed", cdecl, gcsafe.}
proc urMemoryWarning(): cint {.importc: "uirelays_memory_warning", cdecl.}
proc urFreshWindow(): cint {.importc: "uirelays_fresh_window", cdecl.}
proc urGlStart(): cint {.importc: "uirelays_gl_start", cdecl.}
proc urGlStop() {.importc: "uirelays_gl_stop", cdecl.}
proc urGlSwap(): cint {.importc: "uirelays_gl_swap", cdecl.}
proc urGlAge(): cint {.importc: "uirelays_gl_age", cdecl.}
proc urGlSwapDamage(rects: ptr cint; n: cint): cint {.importc: "uirelays_gl_swap_damage", cdecl.}
proc urGlReady(): cint {.importc: "uirelays_gl_ready", cdecl.}
proc urGlGen(): cint {.importc: "uirelays_gl_gen", cdecl.}
proc urGlProc(name: cstring): pointer {.importc: "uirelays_gl_proc", cdecl.}
proc urSetAlpha(on: cint): cint {.importc: "uirelays_set_alpha", cdecl.}
proc urPointer(kind: cint) {.importc: "uirelays_pointer", cdecl.}
proc urFullScreen(on: cint) {.importc: "uirelays_full_screen", cdecl.}
proc urKeysAway(on: cint) {.importc: "uirelays_keys_away", cdecl.}
proc urPassZones(zones: ptr cint; n: cint; holes: ptr cint; m: cint): cint {.importc: "uirelays_pass_zones", cdecl.}
proc urPassPressed(): cint {.importc: "uirelays_pass_pressed", cdecl.}
proc urNativeWindow(): pointer {.importc: "uirelays_native_window", cdecl.}
proc urFingers(xy: ptr float32): cint {.importc: "uirelays_fingers", cdecl.}
proc urLockSurface(w, h: cint): ptr UncheckedArray[uint32] {.importc: "uirelays_lock_surface", cdecl.}
proc urPresentSurface(x, y, w, h: cint) {.importc: "uirelays_present_surface", cdecl.}

proc urAccessTake(action: ptr cint; id: ptr uint32; num: ptr float64; text: ptr cstring): cint
  {.importc: "uirelays_access_take", cdecl.}
proc cFree(p: pointer) {.importc: "free", header: "<stdlib.h>".}
proc urComposeTake(caret: ptr cint): cstring {.importc: "uirelays_compose_take", cdecl.}

proc takeAccessAsks() =
  ## (what TalkBack asked, from the UI thread, into `accessRequests`)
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

proc flat(s: string): string =
  ## (a field of the tree as RetroAccess.java reads it: no tab, no separators)
  result = newStringOfCap(s.len)
  for c in s:
    result.add(if c in {'\t', '\x1e', '\x1f'}: ' ' else: c)

var basePoll: proc (e: var Event; flags: set[InputFlag]): bool {.nimcall.}
var baseWait: proc (e: var Event; t: int; flags: set[InputFlag]): bool {.nimcall.}

proc androidAccessUpdate(nodes: openArray[AccessNode]; focus: int) =
  ## The tree to RetroAccess.java (TalkBack's node provider): a node a
  ## record, its fields apart.
  var s = newStringOfCap(nodes.len * 64)
  for n in nodes:
    for f in [$n.id, $n.parent, $ord(n.role), $cast[uint16](n.states), $n.x, $n.y, $n.w, $n.h,
              $n.lo, $n.hi, $n.now, $n.step, $n.pos, $n.count, $n.caret,
              flat(n.name), flat(n.value), flat(n.help)]:
      s.add f
      s.add '\x1f'
    # (its own actions, apart by 0x1D; what tests find it by)
    for k, a in n.actions:
      if k > 0: s.add '\x1d'
      for c in a: s.add(if c in {'\t', '\x1d', '\x1e', '\x1f'}: ' ' else: c)
    s.add '\x1f'
    s.add flat(n.testId)
    s.add '\x1f'
    # (0.99.61: what is chosen in a text)
    s.add $n.selA
    s.add '\x1f'
    s.add $n.selB
    s.add '\x1f'
    s.add '\x1e'
  discard systemRelays.call("access.update", s & "\t" & $focus)

proc initAndroidDriver*() =
  ## Points the relays at Android: the surface driver's, and OpenGL ES on
  ## the window.
  initSurfaceDriver(androidKey)
  # what the keyboard composes (RetroInput)
  composeTake = proc (caret: var int): string =
    var c: cint
    let p = urComposeTake(addr c)
    caret = int(c)
    if p != nil:
      result = $p
      cFree(p)
  # screen readers (TalkBack): what it asks taken with every event
  basePoll = inputRelays.pollEvent
  baseWait = inputRelays.waitEvent
  inputRelays.pollEvent = proc (e: var Event; flags: set[InputFlag]): bool =
    result = basePoll(e, flags)
    takeAccessAsks()
  inputRelays.waitEvent = proc (e: var Event; t: int; flags: set[InputFlag]): bool =
    result = baseWait(e, t, flags)
    takeAccessAsks()
  accessRelays = AccessRelays(
    start: proc (): bool =
      # (on now: TalkBack runs)
      if systemRelays.call("access.enabled", "") == "1": accessListening = true
      true,
    update: androidAccessUpdate)
  # how hot the device is (Android 11 on: its thermal status, asked every 5 s)
  systemRelays.heatLevel = proc (): int = int(urHeat())
  systemRelays.javaPosted = proc (): int {.gcsafe.} = int(urJavaPosted())
  systemRelays.configured = proc (): tuple[count, night: int] {.gcsafe.} =
    var night: cint
    result.count = int(urConfigured(addr night))
    result.night = int(night)
  systemRelays.webChanged = proc (): int {.gcsafe.} = int(urWebChanged())
  systemRelays.nativeKeyOf = proc (key: int): int {.gcsafe.} =
    # (0.99.33: AKEYCODE_ of ours -- the first that maps to it)
    for code in 0'i32 .. 320'i32:
      if ord(androidKey(code)) == key: return int(code)
    -1
  systemRelays.memoryWarning = proc (): int = int(urMemoryWarning())
  # a window that shows what is behind it: its buffers and the GPU's context with alpha
  windowRelays.setTransparent = proc (on: bool): bool = urSetAlpha(cint(ord(on))) != 0
  windowRelays.keysAway = proc (on: bool) = urKeysAway(cint(ord(on)))
  windowRelays.passZones = proc (zones, holes: openArray[Rect]): bool =
    const Zones = 8
    const Holes = 64
    var z: array[Zones * 4, cint]
    var h: array[Holes * 4, cint]
    if zones.len > Zones or holes.len > Holes:
      discard urPassZones(nil, 0, nil, 0)
      return false
    template put(a: var openArray[cint]; i: int; r: Rect) =
      a[i * 4] = cint(r.x)
      a[i * 4 + 1] = cint(r.y)
      a[i * 4 + 2] = cint(r.w)
      a[i * 4 + 3] = cint(r.h)
    for i, r in zones: z.put(i, r)
    for i, r in holes: h.put(i, r)
    urPassZones(addr z[0], cint(zones.len), addr h[0], cint(holes.len)) == cint(zones.len)
  windowRelays.passPressed = proc (): int = int(urPassPressed())
  windowRelays.fingers = proc (xy: var array[4, float32]): int = int(urFingers(addr xy[0]))
  # (0.99.2) the window, for Vulkan (none while the app is in the background)
  windowRelays.nativeWindow = proc (): tuple[kind: string; a, b: pointer] =
    let w = urNativeWindow()
    if w == nil: ("", nil, nil) else: ("android", w, nil)
  windowRelays.freshWindow = proc (): bool = urFreshWindow() != 0
  # the mouse's pointer (a mouse or a touchpad on a tablet, DeX, a desktop window): the
  # activity's `pointer`, Android 7 on
  windowRelays.setCursor = proc (c: CursorKind) = urPointer(cint(ord(c)))
  # the system's bars away, and back (`fullScreenWindow`)
  frameRelays.setFullScreen = proc (on: bool) = urFullScreen(cint(ord(on)))
  # (0.99.1) the frame drawn on the CPU straight in the driver's buffer: one copy to the screen
  surfaceRelays = SurfaceRelays(
    lockSurface: proc (w, h: int): ptr UncheckedArray[uint32] = urLockSurface(cint(w), cint(h)),
    presentSurface: proc (r: Rect) = urPresentSurface(cint(r.x), cint(r.y), cint(r.w), cint(r.h)))
  # OpenGL ES on the window (android_glue.c: EGL, opened at run time)
  gpuRelays = GpuRelays(
    startGpu: proc (): bool = urGlStart() != 0,
    stopGpu: proc () = urGlStop(),
    swapGpu: proc (): bool = urGlSwap() != 0,
    gpuProc: proc (name: cstring): pointer = urGlProc(name),
    gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = int(urGlGen()),
    gpuReady: proc (): bool = urGlReady() != 0,
    # (0.99.24: the window's buffer's age -- the frame drawn into it only where it changed, no
    # kept frame copied over all of it each time --, and what changed told to the system)
    gpuBufferAge: proc (): int = int(urGlAge()),
    swapGpuDamage: proc (rects: openArray[Rect]): bool =
      var r: array[256, cint]
      let n = if rects.len <= 64: rects.len else: 0      # (more: all of it shown)
      for i in 0 ..< n:
        r[4 * i] = cint(rects[i].x)
        r[4 * i + 1] = cint(rects[i].y)
        r[4 * i + 2] = cint(rects[i].w)
        r[4 * i + 3] = cint(rects[i].h)
      urGlSwapDamage(addr r[0], cint(n)) != 0)
