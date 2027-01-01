# The relays both phone drivers (Android, iOS) share. Each platform's C or
# Objective-C side owns the window, a frame of pixels and the input, and
# offers the same small `uirelays_*` C API; this module turns it into
# relays. The app draws into pixels (`blitRGBA`); text outside the built-in
# font is drawn by the platform's own text stack, which shapes Arabic and
# other scripts.

import std/os
import ../[coords, screen, input, services, waitinterrupt]

type
  UrEvent {.bycopy.} = object
    kind, x, y, button, clicks, key, meta: int32
    text: array[8, char]
    pressure, tilt, azimuth, twist: float32   # a pen's (pressure < 0: not a pen)
    time: int64                               # (0.99.25) when it happened, ms of CLOCK_MONOTONIC; 0 not known
    moveUs: int64                             # (0.99.26) a move: when its place was, us; 0 not known

const
  evMove = 1'i32
  evDown = 2'i32
  evUp = 3'i32
  evWheel = 4'i32
  evKeyDown = 5'i32
  evKeyUp = 6'i32
  evText = 7'i32
  evResize = 8'i32
  evMetrics = 9'i32
  evFocus = 10'i32
  evUnfocus = 11'i32
  evPause = 12'i32
  evResume = 13'i32
  evQuit = 14'i32
  evGesture = 15'i32     # two fingers (Android): x, y their middle; button the phase;
                         # pressure the scale, tilt and azimuth the move
  evCompose = 16'i32     # what the keyboard composes changed (Android): uirelays_compose_take

proc urWait(e: ptr UrEvent; timeoutMs: cint): cint {.importc: "uirelays_wait", cdecl.}
proc urWaitWindow() {.importc: "uirelays_wait_window", cdecl.}
proc urWake() {.importc: "uirelays_wake", cdecl, gcsafe.}
  ## (any thread: ends `uirelays_wait` -- Android's looper woken, iOS's run loop stopped)
proc urLayout(w, h, density, top, left, bottom, right: ptr cint)
  {.importc: "uirelays_layout", cdecl.}
proc urBlit(p: ptr UncheckedArray[uint32]; w, h, dx, dy: cint): cint
  {.importc: "uirelays_blit", cdecl.}
proc urRefresh() {.importc: "uirelays_refresh", cdecl.}
proc urClip(x, y, w, h: cint) {.importc: "uirelays_clip", cdecl.}
proc urSave() {.importc: "uirelays_save", cdecl.}
proc urRestore() {.importc: "uirelays_restore", cdecl.}
proc urTextWidth(s: cstring; n, size: cint): cint {.importc: "uirelays_text_width", cdecl.}
proc urTextDraw(s: cstring; n, size, x, y: cint; fg, bg: uint32): cint
  {.importc: "uirelays_text_draw", cdecl.}
when defined(android):
  proc urTextRender(s: cstring; n, size: cint; fg: uint32; outp: ptr ptr UncheckedArray[uint32];
                       h: ptr cint): cint {.importc: "uirelays_text_render", cdecl.}
proc urClipboardGet(len: ptr cint): cstring {.importc: "uirelays_clipboard_get", cdecl.}
proc urClipboardPut(s: cstring; n: cint) {.importc: "uirelays_clipboard_put", cdecl.}
proc urClipboardGetHtml(len: ptr cint): cstring {.importc: "uirelays_clipboard_get_html", cdecl.}
proc urClipboardPutHtml(h: cstring; hn: cint; s: cstring; n: cint): cint {.importc: "uirelays_clipboard_put_html", cdecl.}
proc urOpenUrl(s: cstring; n: cint): cint {.importc: "uirelays_open_url", cdecl.}
proc urDataDir(): cstring {.importc: "uirelays_data_dir", cdecl.}
proc urKeyboard(show: cint) {.importc: "uirelays_keyboard", cdecl.}
proc urKeyboardKind(kind, enter: cint) {.importc: "uirelays_keyboard_kind", cdecl.}
  ## (the keyboard a field wants: 0 letters, 1 digits, 2 a decimal number, 3 a phone number,
  ## 4 an email, 5 a web address, 6 a password; its Enter: 0 Return, 1 Next, 2 Done, 3 Search,
  ## 4 Go)
proc urFinish() {.importc: "uirelays_finish", cdecl.}
proc urTicks(): int64 {.importc: "uirelays_ticks", cdecl.}
proc urMinimize(): cint {.importc: "uirelays_minimize", cdecl.}
proc urHasStorage(): cint {.importc: "uirelays_has_storage", cdecl.}
proc urAskStorage() {.importc: "uirelays_ask_storage", cdecl.}
proc urOpenFile(s: cstring; n, mode: cint): cint {.importc: "uirelays_open_file", cdecl.}
proc urDecodeImage(s: cstring; n, maxW, maxH: cint; w, h: ptr cint):
  ptr UncheckedArray[uint32] {.importc: "uirelays_decode_image", cdecl.}
proc urFill(x, y, w, h: cint; c: uint32) {.importc: "uirelays_fill", cdecl.}
proc c_free(p: pointer) {.importc: "free", header: "<stdlib.h>".}
when defined(android) or defined(retroAndroidMock):       # (tests/android_mock's fake Android)
  proc urCall(name: cstring; nn: cint; arg: cstring; na: cint; len: ptr cint): cstring
    {.importc: "uirelays_call", cdecl.}

var mapKey: proc (code: int32): KeyCode {.nimcall.}
when defined(ios):
  # (USB's: Shift, Control, Option; Cmd, which is the Ctrl here too, below)
  const ModCodes = [225'i32, 229, 224, 228, 226, 230, 227, 231]
else:
  const ModCodes = [59'i32, 60, 113, 114, 57, 58, 117, 118]       # (AKEYCODE_SHIFT_LEFT ...)

proc mapModKey(code: int32): ModKey =
  ## (0.99.62: the modifier's own key it is, left or right)
  for i, c in ModCodes:
    if c == code: return (when defined(ios): (if i >= 6: ModKey(i - 3) else: ModKey(i + 1)) else: ModKey(i + 1))
  ## the platform's key codes to ours

proc layoutNow(): ScreenLayout =
  ## `density` is in dots per inch, 160 being 100%.
  var w, h, d, t, l, b, r: cint
  urLayout(addr w, addr h, addr d, addr t, addr l, addr b, addr r)
  ScreenLayout(width: w, height: h, scaleX: 1, scaleY: 1,
               uiScale: max(100, d.int * 100 div 160), fullScreen: true,
               safeTop: t, safeLeft: l, safeBottom: b, safeRight: r,
               touch: true)

proc mapMods(meta: int32): set[Modifier] =
  ## Android's meta bits; the iOS side sends the same ones.
  if (meta and 0x1) != 0: result.incl ShiftPressed       # AMETA_SHIFT_ON
  if (meta and 0x2) != 0: result.incl AltPressed         # AMETA_ALT_ON
  if (meta and 0x1000) != 0: result.incl CtrlPressed     # AMETA_CTRL_ON
  if (meta and 0x10000) != 0: result.incl GuiPressed     # AMETA_META_ON

var composeTake*: proc (caret: var int): string {.nimcall.}
  ## What the system's keyboard composes now and its caret (characters):
  ## set by a driver whose keyboard composes (Android's).

proc next(e: var Event; timeoutMs: int; flags: set[InputFlag]): bool =
  if WantTextInput in flags:
    let kind = if WantNumbers in flags: 1 elif WantDecimal in flags: 2 elif WantPhone in flags: 3
               elif WantEmail in flags: 4 elif WantUrl in flags: 5 elif WantSecret in flags: 6
               elif WantLetters in flags: 7 else: 0
    let enter = if EnterNext in flags: 1 elif EnterDone in flags: 2 elif EnterSearch in flags: 3
                elif EnterGo in flags: 4 elif EnterSend in flags: 5 else: 0
    let caps = if CapSentences in flags: 1 elif CapWords in flags: 2 elif CapAll in flags: 3 else: 0
    urKeyboardKind(cint(kind or (caps shl 4)), cint(enter))
  urKeyboard(cint(WantTextInput in flags))
  var r: UrEvent
  if urWait(addr r, cint(timeoutMs)) == 0: return false
  e = Event()
  case r.kind
  # (every event says which modifiers are held -- the pointer's too, so a
  # Ctrl let go while nothing was typed is let go for the wheel and the
  # clicks; 0x100 of a pointer's `meta`: a mouse or a pen, not a finger)
  of evMove:
    e = Event(kind: MouseMoveEvent, x: r.x, y: r.y,
              mods: mapMods(r.meta), hasMods: true,
              fromMouse: (r.meta and 0x100) != 0)
    if r.pressure >= 0:
      e.pen = true
      e.penButton = if (r.meta and 0x200) != 0: 1 elif (r.meta and 0x400) != 0: 2 else: 0
      e.pressure = r.pressure
      e.tilt = r.tilt
      e.azimuth = r.azimuth
      e.twist = r.twist
  of evDown, evUp:
    e = Event(kind: if r.kind == evDown: MouseDownEvent else: MouseUpEvent,
              x: r.x, y: r.y, clicks: max(1, r.clicks.int),
              button: if r.button == 1: RightButton else: LeftButton,
              mods: mapMods(r.meta), hasMods: true,
              fromMouse: (r.meta and 0x100) != 0)
    if r.pressure >= 0:
      e.pen = true
      e.penButton = if (r.meta and 0x200) != 0: 1 elif (r.meta and 0x400) != 0: 2 else: 0
      e.pressure = r.pressure
      e.tilt = r.tilt
      e.azimuth = r.azimuth
      e.twist = r.twist
  of evWheel:
    # (`tilt`, `azimuth`: a touch pad's pixels, right and up; `button` 1: its fingers left it)
    e = Event(kind: MouseWheelEvent, x: r.x, y: r.y, mods: mapMods(r.meta), hasMods: true,
              dx: r.tilt, dy: r.azimuth, phase: if r.button == 1: gsEnd else: gsBegin)
  of evKeyDown, evKeyUp:
    e = Event(kind: if r.kind == evKeyDown: KeyDownEvent else: KeyUpEvent,
              key: mapKey(r.key), modKey: mapModKey(r.key), mods: mapMods(r.meta), hasMods: true)
  of evText:
    e = Event(kind: TextInputEvent)
    for i in 0 .. 3: e.text[i] = r.text[i]
  of evCompose:
    e = Event(kind: TextEditingEvent)
    if composeTake != nil:
      var caret = 0
      e.composing = composeTake(caret)
      # (its caret, characters into it, made bytes)
      var b = 0
      var k = 0
      while b < e.composing.len and k < caret:
        let c = uint8(e.composing[b])
        b += (if c < 0x80: 1 elif c < 0xE0: 2 elif c < 0xF0: 3 else: 4)
        inc k
      e.x = min(b, e.composing.len)
  of evResize: e = Event(kind: WindowResizeEvent, x: r.x, y: r.y)
  of evMetrics:
    let l = layoutNow()
    e = Event(kind: WindowMetricsEvent, x: l.width, y: l.height, scaleX: 1,
              scaleY: 1, uiScale: l.uiScale)
  of evFocus: e = Event(kind: WindowFocusGainedEvent)
  of evUnfocus: e = Event(kind: WindowFocusLostEvent)
  of evPause: e = Event(kind: AppPauseEvent)
  of evResume: e = Event(kind: AppResumeEvent)
  of evQuit: e = Event(kind: QuitEvent)
  of evGesture:
    e = Event(kind: GestureEvent, x: r.x, y: r.y, scale: r.pressure, dx: r.tilt, dy: r.azimuth,
              phase: GesturePhase(clamp(r.button, 0, 2)),
              fingers: [float32(r.x + r.clicks), float32(r.y + r.key), float32(r.x - r.clicks), float32(r.y - r.key)])
  else: return false
  if r.kind in evMove .. evText: e.time = r.time     # (0.99.25: when the system says it happened)
  if r.kind == evMove: e.moveUs = r.moveUs           # (0.99.26: when its place was)
  true

proc pack(c: Color): uint32 =
  (c.r.uint32 shl 16) or (c.g.uint32 shl 8) or c.b.uint32

proc argb(c: Color): uint32 = (c.a.uint32 shl 24) or pack(c)

proc surfaceLine(x1, y1, x2, y2: int; color: Color) =
  # Bresenham, each run of pixels on one row filled at once.
  let c = argb(color)
  var x = x1
  var y = y1
  let dx = abs(x2 - x1)
  let dy = -abs(y2 - y1)
  let sx = if x1 < x2: 1 else: -1
  let sy = if y1 < y2: 1 else: -1
  var err = dx + dy
  var runX = x
  while true:
    let last = x == x2 and y == y2
    let e2 = 2 * err
    var nx = x
    var ny = y
    if e2 >= dy:
      err += dy
      nx += sx
    if e2 <= dx:
      err += dx
      ny += sy
    if last or ny != y:
      urFill(cint min(runX, x), cint y, cint(abs(x - runX) + 1), 1, c)
      if last: break
      runX = nx
    x = nx
    y = ny

# (a font is its size, and above it how it looks: 1 shl 16 bold, 1 shl 17 italic -- what `uirelays_text_*` take)
proc fontOf(size: int; style: FontStyles): Font =
  Font(clamp(size, 1, 0xFFFF) or (if FontStyle.bold in style: 1 shl 16 else: 0) or
       (if FontStyle.italics in style: 1 shl 17 else: 0))

proc sizeOf(f: Font): int = int(f) and 0xFFFF

proc metricsOf(size: int): FontMetrics =
  FontMetrics(ascent: size * 11 div 13, descent: size - size * 11 div 13,
              lineHeight: size)

proc initSurfaceDriver*(keys: proc (code: int32): KeyCode {.nimcall.}) =
  ## Points the relays at the platform's `uirelays_*` side; `keys` turns its
  ## key codes into `KeyCode`s.
  mapKey = keys
  windowRelays = WindowRelays(
    createWindow: proc (layout: var ScreenLayout; icon: pointer; n: int) =
      urWaitWindow()
      layout = layoutNow(),
    getWindowLayout: proc (): ScreenLayout = layoutNow(),
    refresh: proc () = urRefresh(),
    saveState: proc () = urSave(),
    restoreState: proc () = urRestore(),
    setClipRect: proc (r: Rect) = urClip(cint r.x, cint r.y, cint r.w, cint r.h),
    setCursor: proc (c: CursorKind) = discard,
    setWindowTitle: proc (title: string) = discard)
  drawRelays.fillRect = proc (r: Rect; c: Color) =
    urFill(cint r.x, cint r.y, cint r.w, cint r.h, argb(c))
  drawRelays.drawLine = surfaceLine
  drawRelays.drawPoint = proc (x, y: int; c: Color) =
    urFill(cint x, cint y, 1, 1, argb(c))
  drawRelays.blitRGBA = proc (p: ptr UncheckedArray[uint32]; w, h: int;
                              dst: Rect; f: RGBAFormat): bool =
    urBlit(p, cint w, cint h, cint dst.x, cint dst.y) != 0
  fontRelays = FontRelays(
    openFont: proc (path: string; size: int; style: FontStyles;
                    m: var FontMetrics): Font =
      result = fontOf(size, style)
      m = metricsOf(sizeOf(result)),
    closeFont: proc (f: Font) = discard,
    getFontMetrics: proc (f: Font): FontMetrics = metricsOf(sizeOf(f)),
    measureText: proc (f: Font; text: string): TextExtent =
      TextExtent(w: urTextWidth(text.cstring, cint text.len, cint f), h: sizeOf(f)),
    drawText: proc (f: Font; x, y: int; text: string; fg, bg: Color): TextExtent =
      TextExtent(w: urTextDraw(text.cstring, cint text.len, cint f, cint x,
                                cint y, pack(fg), pack(bg)), h: sizeOf(f)))
  when defined(android):
    # The run as pixels, for the app to blend in (not on iOS yet).
    fontRelays.renderText = proc (f: Font; text: string; fg: Color;
                                  pixels: var seq[uint32]): TextExtent =
      var p: ptr UncheckedArray[uint32]
      var h: cint
      let w = urTextRender(text.cstring, cint text.len, cint f, pack(fg), addr p, addr h)
      if w <= 0 or p == nil:
        pixels.setLen 0
        return
      pixels.setLen(int(w) * int(h))
      copyMem(addr pixels[0], p, pixels.len * 4)
      c_free(p)
      TextExtent(w: int(w), h: int(h))
  inputRelays = InputRelays(
    pollEvent: proc (e: var Event; flags: set[InputFlag]): bool =
      next(e, 0, flags),
    waitEvent: proc (e: var Event; t: int; flags: set[InputFlag]): bool =
      if next(e, 0, flags): return true
      if takeInterrupt(): return false
      result = next(e, t, flags)   # (woken: no event, the flag taken; an event: it stays set)
      if not result: discard takeInterrupt(),
    interruptWaitEvent: proc () {.gcsafe.} =
      if raiseInterrupt(): urWake(),
    getTicks: proc (): int = int(urTicks()),
    sleep: proc (ms: int) = os.sleep(ms),
    shutdown: proc () = urFinish())
  clipboardRelays = ClipboardRelays(
    getText: proc (): string =
      var n: cint
      let p = urClipboardGet(addr n)
      if p != nil:
        result = newString(n)
        if n > 0: copyMem(addr result[0], p, n)
        c_free(p),
    putText: proc (t: string) = urClipboardPut(t.cstring, cint t.len),
    getHtml: proc (): string =
      var n: cint
      let p = urClipboardGetHtml(addr n)
      if p != nil:
        result = newString(n)
        if n > 0: copyMem(addr result[0], p, n)
        c_free(p),
    putHtml: proc (h, t: string): bool = urClipboardPutHtml(h.cstring, cint h.len, t.cstring, cint t.len) != 0)
  systemRelays.dataDir = proc (app: string): string =
    result = $urDataDir()
    try: createDir(result) except OSError: discard
  # a folder for temporary files: iOS gives one ($TMPDIR), Android none
  # (getTempDir's /tmp is not there): the app's cache folder
  if getEnv("TMPDIR").len == 0:
    let files = $urDataDir()
    if files.len > 0:
      let tmp = files.parentDir / "cache"
      try:
        createDir(tmp)
        putEnv("TMPDIR", tmp)
      except OSError: discard
  systemRelays.openUrl = proc (url: string): bool =
    urOpenUrl(url.cstring, cint url.len) != 0
  systemRelays.openFile = proc (path: string; share: bool): bool =
    urOpenFile(path.cstring, cint path.len, cint(if share: 2 else: 0)) != 0
  systemRelays.storageAccess = proc (): bool = urHasStorage() != 0
  systemRelays.requestStorageAccess = proc () = urAskStorage()
  systemRelays.minimize = proc (): bool = urMinimize() != 0
  when defined(android) or defined(retroAndroidMock):
    systemRelays.call = proc (name, arg: string): string =
      var n: cint
      let r = urCall(cstring(name), cint(name.len), cstring(arg), cint(arg.len), addr n)
      if r == nil: return "\0"                    # failed
      result = newString(n)
      if n > 0: copyMem(addr result[0], r, n)
      c_free(r)
  systemRelays.decodeImage = proc (path: string; maxW, maxH: int):
                                  tuple[w, h: int; px: seq[uint32]] =
    var w, h: cint
    let p = urDecodeImage(path.cstring, cint path.len, cint maxW, cint maxH,
                           addr w, addr h)
    if p != nil:
      result.w = w
      result.h = h
      result.px = newSeq[uint32](w.int * h.int)
      if w > 0 and h > 0: copyMem(addr result.px[0], p, w.int * h.int * 4)
      c_free(p)
