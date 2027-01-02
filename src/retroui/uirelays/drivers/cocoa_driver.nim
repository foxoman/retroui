# Cocoa/AppKit backend driver for macOS.
# Sets all hooks from core/input and core/screen.
#
# Build:  nim c -d:cocoa app/nimedit.nim
# Requires macOS 10.15+ (Catalina). No external dependencies.

{.compile("cocoa_backend.m", "-fobjc-arc").}
{.passL: "-framework Cocoa -framework CoreText -framework CoreGraphics -framework QuartzCore -framework Carbon -framework CoreVideo -framework OpenGL -framework IOSurface".}

import ../coords, ../input, ../screen, ../services, ../access, ../waitinterrupt
import penaxes

when defined(nimony):
  {.feature: "lenientnils".}
  {.feature: "assumeSync".}

# Nim 2 / Nimony shims: `cstr`.
include ../private/compat

proc prepareSiwinSurface*(width, height: cint; scale: cdouble): cint
  {.importc: "cocoa_prepareSiwinSurface", cdecl.}
proc presentSiwinSurface*(pixels: pointer; width, height: cint): cint
  {.importc: "cocoa_presentSiwinSurface", cdecl.}
proc detachSiwinSurface*() {.importc: "cocoa_detachSurface", cdecl.}
proc cLockSurface(pw, ph: cint): ptr UncheckedArray[uint32] {.importc: "cocoa_lockSurface", cdecl.}
proc cGlStart(): cint {.importc: "cocoa_glStart", cdecl.}
proc cGlStop() {.importc: "cocoa_glStop", cdecl.}
proc cGlReady(): cint {.importc: "cocoa_glReady", cdecl.}
proc cGlSwap(): cint {.importc: "cocoa_glSwap", cdecl.}
proc cGlProc(name: cstring): pointer {.importc: "cocoa_glProc", cdecl.}
proc cPresentSurface(x, y, w, h: cint) {.importc: "cocoa_presentSurface", cdecl.}
proc cWaitVblank(): cint {.importc: "cocoa_waitVblank", cdecl.}
proc cRefreshRate(): cint {.importc: "cocoa_refreshRate", cdecl.}

# --- C bindings to cocoa_backend.m ---
# All procs use {.importc.} with explicit C names to avoid Nim's
# identifier normalisation colliding with the Nim wrapper procs.

type
  NEEvent {.bycopy.} = object
    ## cocoa_backend.m's struct of the same name, field by field (its size is checked on both sides)
    kind: cint
    key: cint
    mods: cint
    text: array[4, char]
    x, y: cint
    xrel, yrel: cint
    button: cint
    buttons: cint
    clicks: cint
    pen: cint                 ## 0 a mouse, 1 a tablet's pen, 2 its eraser end; + 4 or 8: its side's button
    pressure: cfloat
    tiltX, tiltY: cfloat
    rotation: cfloat
    window: cint              ## 0 the app's window, else cocoa_openWindow's
    wheelX, wheelY: cfloat    ## a touch pad's points (0: a wheel)

static: doAssert sizeof(NEEvent) == 76

# Event kinds (must match cocoa_backend.m)
const
  neNone = 0.cint
  neKeyDown = 1.cint
  neKeyUp = 2.cint
  neTextInput = 3.cint
  neMouseDown = 4.cint
  neMouseUp = 5.cint
  neMouseMove = 6.cint
  neMouseWheel = 7.cint
  neWindowResize = 8.cint
  neWindowClose = 9.cint
  neWindowFocusGained = 10.cint
  neWindowFocusLost = 11.cint
  neQuit = 12.cint
  neFileDrop = 13.cint
  neTextEdit = 14.cint
  neWindowHidden = 15.cint
  neWindowShown = 16.cint
  neGlobalKey = 17.cint
  nePinch = 18.cint

  neModShift = 1.cint
  neModCtrl = 2.cint
  neModAlt = 4.cint
  neModGui = 8.cint

proc cCreateWindow(w, h: cint; outW, outH, outScaleX, outScaleY: ptr cint)
  {.importc: "cocoa_createWindow", cdecl.}
proc cGetWindowLayout(outW, outH, outScaleX, outScaleY: ptr cint)
  {.importc: "cocoa_getWindowLayout", cdecl.}
proc cRefresh() {.importc: "cocoa_refresh", cdecl.}
proc cMainView(): pointer {.importc: "cocoa_mainView", cdecl.}
proc cSetWindowSize(w, h: cint): cint {.importc: "cocoa_setWindowSize", cdecl.}
proc cSetClear(on: cint): cint {.importc: "cocoa_setClear", cdecl.}
proc cSetAbove(on: cint): cint {.importc: "cocoa_setAbove", cdecl.}
proc cPollEvent(ev: ptr NEEvent): cint {.importc: "cocoa_pollEvent", cdecl.}
proc cWaitEvent(ev: ptr NEEvent; timeoutMs: cint): cint {.importc: "cocoa_waitEvent", cdecl.}
proc cPostWake() {.importc: "cocoa_postWake", cdecl, gcsafe.}

proc cOpenFont(path: cstring; size, bold, italic: cint;
               outAsc, outDesc, outLH: ptr cint): cint {.importc: "cocoa_openFont", cdecl.}
proc cCloseFont(handle: cint) {.importc: "cocoa_closeFont", cdecl.}
proc cGetFontMetrics(handle: cint; asc, desc, lh: ptr cint) {.importc: "cocoa_getFontMetrics", cdecl.}
proc cMeasureText(handle: cint; text: cstring;
                  outW, outH: ptr cint) {.importc: "cocoa_measureText", cdecl.}
proc cRenderText(handle: cint; text: cstring; w, h: cint;
                 r, g, b, a: cint; pixels: ptr uint32)
  {.importc: "cocoa_renderText", cdecl.}
proc cDrawText(handle: cint; x, y: cint; text: cstring;
               fgR, fgG, fgB, fgA: cint;
               bgR, bgG, bgB, bgA: cint;
               outW, outH: ptr cint) {.importc: "cocoa_drawText", cdecl.}

proc cFillRect(x, y, w, h: cint; r, g, b, a: cint) {.importc: "cocoa_fillRect", cdecl.}
proc cDrawLine(x1, y1, x2, y2: cint; r, g, b, a: cint) {.importc: "cocoa_drawLine", cdecl.}
proc cDrawPoint(x, y: cint; r, g, b, a: cint) {.importc: "cocoa_drawPoint", cdecl.}

proc cLoadImage(path: cstring): cint {.importc: "cocoa_loadImage", cdecl.}
proc cDrawImage(handle, srcX, srcY, srcW, srcH, dstX, dstY, dstW, dstH: cint)
  {.importc: "cocoa_drawImage", cdecl.}
proc cFreeImage(handle: cint) {.importc: "cocoa_freeImage", cdecl.}
proc cImageSize(handle: cint; outW, outH: ptr cint)
  {.importc: "cocoa_imageSize", cdecl.}
proc cBlitRGBA(pixels: pointer; w, h, dstX, dstY, dstW, dstH, format: cint): cint
  {.importc: "cocoa_blitRGBA", cdecl.}
proc cDrawRGBA(pixels: pointer; w, h, dstX, dstY, dstW, dstH, format: cint): cint
  {.importc: "cocoa_drawRGBA", cdecl.}

proc cSetClipRect(x, y, w, h: cint) {.importc: "cocoa_setClipRect", cdecl.}
proc cSaveState() {.importc: "cocoa_saveState", cdecl.}
proc cRestoreState() {.importc: "cocoa_restoreState", cdecl.}

proc cGetClipboardText(): cstring {.importc: "cocoa_getClipboardText", cdecl.}
proc cPutClipboardText(text: cstring) {.importc: "cocoa_putClipboardText", cdecl.}
proc cGetClipboardHtml(): cstring {.importc: "cocoa_getClipboardHtml", cdecl.}
proc cPutClipboardHtml(html, text: cstring): cint {.importc: "cocoa_putClipboardHtml", cdecl.}
proc cPutClipboardPng(png: cstring; len: clong): cint {.importc: "cocoa_putClipboardPng", cdecl.}
proc cGetClipboardPng(len: var clong): cstring {.importc: "cocoa_getClipboardPng", cdecl.}

proc cGetModState(): cint {.importc: "cocoa_getModState", cdecl.}
proc cGetTicks(): uint32 {.importc: "cocoa_getTicks", cdecl.}
proc cDelay(ms: uint32) {.importc: "cocoa_delay", cdecl.}

proc cSetCursor(kind: cint) {.importc: "cocoa_setCursor", cdecl.}
proc cSetWindowTitle(title: cstring) {.importc: "cocoa_setWindowTitle", cdecl.}
proc cStartTextInput() {.importc: "cocoa_startTextInput", cdecl.}
proc cShutdown() {.importc: "cocoa_shutdown", cdecl.}
proc cSetSystemFrame(on: cint): cint {.importc: "cocoa_setSystemFrame", cdecl.}
proc cSetUnified(on: cint): cint {.importc: "cocoa_setUnified", cdecl.}
proc cTitleRoom(barH: cint; left, right: ptr cint) {.importc: "cocoa_titleRoom", cdecl.}
proc cSetResizable(on: cint): cint {.importc: "cocoa_setResizable", cdecl.}
proc cDragWindow(part, keyboard: cint): cint {.importc: "cocoa_dragWindow", cdecl.}
proc cSetMaximized(on: cint) {.importc: "cocoa_setMaximized", cdecl.}
proc cIsMaximized(): cint {.importc: "cocoa_isMaximized", cdecl.}
proc cSetFullScreen(on: cint) {.importc: "cocoa_setFullScreen", cdecl.}
proc cRegisterHotKey(id, key, mods: cint): cint {.importc: "cocoa_registerHotKey", cdecl.}
proc cUnregisterHotKey(id: cint) {.importc: "cocoa_unregisterHotKey", cdecl.}
proc cIsActive(): cint {.importc: "cocoa_isActive", cdecl.}
proc cSetMenuItem(label: cstring; checked: cint) {.importc: "cocoa_setMenuItem", cdecl.}
proc cMenuItemChosen(): cint {.importc: "cocoa_menuItemChosen", cdecl.}
proc cMinimize(): cint {.importc: "cocoa_minimize", cdecl.}
proc cDragFilesOut(paths: ptr cstring; n, move: cint): cint
  {.importc: "cocoa_dragFilesOut", cdecl.}
proc cDropCount(): cint {.importc: "cocoa_dropCount", cdecl.}
proc cDropPath(i: cint): cstring {.importc: "cocoa_dropPath", cdecl.}
proc cDropDone() {.importc: "cocoa_dropDone", cdecl.}
proc cSetTextCaret(x, y, w, h: cint) {.importc: "cocoa_setTextCaret", cdecl.}

# --- Relay implementations ---

proc cocoaCreateWindow(layout: var ScreenLayout; icon: pointer; iconLen: int) =
  var w, h, sx, sy = 0.cint
  cCreateWindow(layout.width.cint, layout.height.cint,
                addr w, addr h, addr sx, addr sy)
  layout.width = w
  layout.height = h
  layout.scaleX = sx
  layout.scaleY = sy
  # Cocoa coordinates are points and AppKit renders into a backing store of
  # `scale` pixels per point, so text is already crisp and physically right at
  # whatever size the app asked for: nothing for the app to enlarge.
  layout.uiScale = 100

proc cocoaGetWindowLayout(): ScreenLayout =
  var w, h, sx, sy = 0.cint
  cGetWindowLayout(addr w, addr h, addr sx, addr sy)
  ScreenLayout(width: w, height: h,
               scaleX: max(1, sx.int), scaleY: max(1, sy.int), uiScale: 100)

proc cocoaRefresh() = cRefresh()
proc cocoaSaveState() = cSaveState()
proc cocoaRestoreState() = cRestoreState()

proc cocoaSetClipRect(r: Rect) =
  cSetClipRect(r.x.cint, r.y.cint, r.w.cint, r.h.cint)

proc cocoaLoadImage(path: string): Image =
  var p = path
  let handle = cLoadImage(cstr(p))
  result = Image(handle)

proc cocoaDrawImage(img: Image; src, dst: Rect) =
  cDrawImage(img.int.cint,
             src.x.cint, src.y.cint, src.w.cint, src.h.cint,
             dst.x.cint, dst.y.cint, dst.w.cint, dst.h.cint)

proc cocoaFreeImage(img: Image) =
  ## The relay this driver was missing. The three image relays go together --
  ## a caller checks for all of them before it asks for any -- so a driver
  ## that loads and draws but cannot free was a driver that never got asked,
  ## and every picture on macOS came out as the caller's placeholder.
  cFreeImage(img.int.cint)

proc cocoaImageSize(img: Image): tuple[w, h: int] =
  var w, h = 0.cint
  cImageSize(img.int.cint, addr w, addr h)
  (w.int, h.int)

proc cocoaBlitRGBA(pixels: ptr UncheckedArray[uint32]; w, h: int;
                   dst: Rect; format: RGBAFormat): bool =
  if pixels == nil: return false
  cBlitRGBA(cast[pointer](pixels), w.cint, h.cint,
            dst.x.cint, dst.y.cint, dst.w.cint, dst.h.cint, format.ord.cint) != 0

proc cocoaDrawRGBA(pixels: ptr UncheckedArray[uint32]; w, h: int;
                   dst: Rect; format: RGBAFormat): bool =
  if pixels == nil: return false
  cDrawRGBA(cast[pointer](pixels), w.cint, h.cint,
            dst.x.cint, dst.y.cint, dst.w.cint, dst.h.cint, format.ord.cint) != 0

proc cocoaOpenFont(path: string; size: int; style: FontStyles;
                   metrics: var FontMetrics): Font =
  var asc, desc, lh = 0.cint
  var p = path
  let handle = cOpenFont(cstr(p), size.cint,
                         cint(FontStyle.bold in style),
                         cint(FontStyle.italics in style),
                         addr asc, addr desc, addr lh)
  if handle == 0: return Font(0)
  metrics.ascent = asc
  metrics.descent = desc
  metrics.lineHeight = lh
  result = Font(handle)

proc cocoaCloseFont(f: Font) =
  cCloseFont(f.int.cint)

proc cocoaMeasureText(f: Font; text: string): TextExtent =
  if text == "": return TextExtent()
  var w, h = 0.cint
  var t = text
  cMeasureText(f.int.cint, cstr(t), addr w, addr h)
  result = TextExtent(w: w, h: h)

proc cocoaDrawText(f: Font; x, y: int; text: string;
                   fg, bg: Color): TextExtent =
  if text == "": return TextExtent()
  var w, h = 0.cint
  var t = text
  cDrawText(f.int.cint, x.cint, y.cint, cstr(t),
            fg.r.cint, fg.g.cint, fg.b.cint, fg.a.cint,
            bg.r.cint, bg.g.cint, bg.b.cint, bg.a.cint,
            addr w, addr h)
  result = TextExtent(w: w, h: h)

proc cocoaRenderText(f: Font; text: string; fg: Color;
                     pixels: var seq[uint32]): TextExtent =
  pixels.setLen 0
  if text == "": return TextExtent()
  let size = cocoaMeasureText(f, text)
  if size.w <= 0 or size.h <= 0: return TextExtent()
  pixels.setLen size.w * size.h  # zeroed: transparent until drawn on
  var t = text
  cRenderText(f.int.cint, cstr(t), size.w.cint, size.h.cint,
              fg.r.cint, fg.g.cint, fg.b.cint, fg.a.cint, addr pixels[0])
  result = size

proc cocoaGetFontMetrics(f: Font): FontMetrics =
  var asc, desc, lh = 0.cint
  cGetFontMetrics(f.int.cint, addr asc, addr desc, addr lh)
  result = FontMetrics(ascent: asc, descent: desc, lineHeight: lh)

proc cocoaFillRect(r: Rect; color: Color) =
  cFillRect(r.x.cint, r.y.cint, r.w.cint, r.h.cint,
            color.r.cint, color.g.cint, color.b.cint, color.a.cint)

proc cocoaDrawLine(x1, y1, x2, y2: int; color: Color) =
  cDrawLine(x1.cint, y1.cint, x2.cint, y2.cint,
            color.r.cint, color.g.cint, color.b.cint, color.a.cint)

proc cocoaDrawPoint(x, y: int; color: Color) =
  cDrawPoint(x.cint, y.cint,
             color.r.cint, color.g.cint, color.b.cint, color.a.cint)

proc cocoaSetCursor(c: CursorKind) =
  cSetCursor(ord(c).cint)

proc cocoaSetWindowTitle(title: string) =
  var t = title
  cSetWindowTitle(cstr(t))

# --- Event translation ---

proc modsOf(m: cint): set[Modifier] =
  ## Command is the key a Mac makes its shortcuts with, where the others
  ## have Ctrl: it is reported as Ctrl, so that an app's Ctrl+C, Ctrl+wheel,
  ## Ctrl+drag are Cmd's here and nothing in the app has to know. The
  ## Control key is the one left over: the Gui key.
  if (m and neModShift) != 0: result.incl ShiftPressed
  if (m and neModGui) != 0: result.incl CtrlPressed
  if (m and neModAlt) != 0: result.incl AltPressed
  if (m and neModCtrl) != 0: result.incl GuiPressed

proc cMarkedText(caret: ptr cint): cstring {.importc: "cocoa_markedText", cdecl.}

var gPad: PadPinch

proc translateNEEvent(ne: NEEvent; e: var input.Event) =
  e = input.Event(kind: NoEvent, hasMods: true)
  e.mods = modsOf(ne.mods)

  case ne.kind
  of neQuit:
    e.kind = QuitEvent
  of neWindowResize:
    # A resize is also how a move between a Retina and a non-Retina display
    # surfaces, so re-read the backing scale rather than trusting the last one.
    let layout = cocoaGetWindowLayout()
    e.kind = WindowMetricsEvent
    e.x = ne.x
    e.y = ne.y
    e.scaleX = layout.scaleX
    e.scaleY = layout.scaleY
    e.uiScale = layout.uiScale
  of neWindowClose:
    e.kind = WindowCloseEvent
  of neWindowFocusGained:
    e.kind = WindowFocusGainedEvent
  of neWindowFocusLost:
    e.kind = WindowFocusLostEvent
  of neWindowHidden:
    e.kind = WindowHiddenEvent
  of neWindowShown:
    e.kind = WindowShownEvent
  of neGlobalKey:
    e.kind = GlobalKeyEvent
    e.x = ne.x
  of neKeyDown:
    e.kind = KeyDownEvent
    if ne.key > 200: e.modKey = ModKey(ne.key - 200)   # (a modifier's own key)
    else: e.key = KeyCode(ne.key)
  of neKeyUp:
    e.kind = KeyUpEvent
    if ne.key > 200: e.modKey = ModKey(ne.key - 200)   # (a modifier's own key)
    else: e.key = KeyCode(ne.key)
  of neTextInput:
    e.kind = TextInputEvent
    for i in 0..3:
      e.text[i] = ne.text[i]
  of neMouseDown:
    e.kind = MouseDownEvent
    e.x = ne.x
    e.y = ne.y
    e.clicks = ne.clicks
    case ne.button
    of 0: e.button = LeftButton
    of 1: e.button = RightButton
    of 2: e.button = MiddleButton
    of 3: e.button = BackButton
    of 4: e.button = ForwardButton
    else: e.button = LeftButton
  of neMouseUp:
    e.kind = MouseUpEvent
    e.x = ne.x
    e.y = ne.y
    case ne.button
    of 0: e.button = LeftButton
    of 1: e.button = RightButton
    of 2: e.button = MiddleButton
    of 3: e.button = BackButton
    of 4: e.button = ForwardButton
    else: e.button = LeftButton
  of neMouseMove:
    e.kind = MouseMoveEvent
    e.x = ne.x
    e.y = ne.y
  of neMouseWheel:
    e.kind = MouseWheelEvent
    e.x = ne.x
    e.y = ne.y
    e.dx = ne.wheelX
    e.dy = ne.wheelY
  of nePinch:
    # (0.99.63: two fingers on the touch pad)
    let held = e.mods
    e = gPad.padPinch((case ne.button
                       of 0: gsBegin
                       of 2: gsEnd
                       else: gsChange), ne.x, ne.y, 1 + ne.wheelX.float, ne.wheelY.float)
    e.hasMods = true
    e.mods = held
  of neTextEdit:
    var caret: cint
    let t = cMarkedText(addr caret)
    e.kind = TextEditingEvent
    e.composing = if t != nil: $t else: ""
    e.x = clamp(int(caret), 0, e.composing.len)
  of neFileDrop:
    # (files from the Finder: their paths, read once)
    e.kind = FileDropEvent
    e.x = ne.x
    e.y = ne.y
    for i in 0 ..< cDropCount().int: e.files.add $cDropPath(i.cint)
    cDropDone()
  else: discard
  if ne.pen != 0 and e.kind in {MouseDownEvent, MouseUpEvent, MouseMoveEvent}:
    # a tablet's pen: how it is held
    penFromCocoa(e, ne.pressure, ne.tiltX, ne.tiltY, ne.rotation, (ne.pen and 3) == 2, ne.pen.int shr 2)
  e.window = ne.window.int

proc cocoaPollEvent(e: var input.Event; flags: set[InputFlag]): bool =
  var ne {.noinit.}: NEEvent
  if cPollEvent(addr ne) == 0:
    return false
  translateNEEvent(ne, e)
  result = true

proc cocoaWaitEvent(e: var input.Event; timeoutMs: int;
                    flags: set[InputFlag]): bool =
  var ne {.noinit.}: NEEvent
  # Do not pump the native event queue here when our own queue already has
  # events: doing so fills the queue with every intermediate mouse-move event
  # instead of letting AppKit coalesce them, causing input/hover lag.
  # ``cWaitEvent`` returns immediately when the queue is non-empty.
  if takeInterrupt(): return false
  if cWaitEvent(addr ne, timeoutMs.cint) == 0:
    discard takeInterrupt()  # woken by cocoa_postWake, or timed out
    return false
  translateNEEvent(ne, e)
  result = true

proc cocoaGetClipboardText(): string =
  let t = cGetClipboardText()
  if t != nil: result = $t
  else: result = ""

proc cocoaPutClipboardText(text: string) =
  var t = text
  cPutClipboardText(cstr(t))

proc cocoaPutClipboardImage(png: string; w, h: int; px: seq[uint32]): bool =
  png.len > 0 and cPutClipboardPng(cstring(png), clong(png.len)) != 0

proc cocoaGetClipboardImage(): ClipImage =
  var n: clong
  let p = cGetClipboardPng(n)
  if p != nil and n > 0:
    result.png = newString(n.int)
    copyMem(addr result.png[0], p, n.int)

proc cocoaInterruptWaitEvent() {.gcsafe.} =
  if raiseInterrupt(): cPostWake()

proc cocoaGetTicks(): int = cGetTicks().int
proc cocoaDelay(ms: int) = cDelay(ms.uint32)
proc cocoaShutdown() = cShutdown()

proc cocoaSetSystemFrame(on: bool): bool = cSetSystemFrame(on.cint) != 0
proc cocoaSetUnified(on: bool): bool = cSetUnified(on.cint) != 0
proc cocoaTitleRoom(barH: int): tuple[left, right: int] =
  var l, r: cint
  cTitleRoom(barH.cint, addr l, addr r)
  (l.int, r.int)
proc cocoaDragWindow(part: WindowPart; keyboard: bool): bool =
  cDragWindow(ord(part).cint, keyboard.cint) != 0
proc cocoaSetMaximized(on: bool) = cSetMaximized(on.cint)
proc cocoaMaximized(): bool = cIsMaximized() != 0
proc cocoaSetFullScreen(on: bool) = cSetFullScreen(on.cint)
proc cocoaRegisterGlobalKey(id: int; key: input.KeyCode; mods: set[Modifier]): bool =
  var m = 0
  if ShiftPressed in mods: m = m or 1
  if CtrlPressed in mods: m = m or 2               # (Command)
  if AltPressed in mods: m = m or 4
  if GuiPressed in mods: m = m or 8                # (Control)
  cRegisterHotKey(cint(id), cint(ord(key)), cint(m)) != 0
proc cocoaUnregisterGlobalKey(id: int) = cUnregisterHotKey(cint(id))
proc cocoaActive(): bool = cIsActive() != 0
proc cocoaMinimize(): bool = cMinimize() != 0
proc cocoaMenuItem(label: string; checked: bool) =
  # (in the menu bar's Window menu: there with either frame)
  cSetMenuItem(cstring(label), checked.cint)
proc cocoaMenuItemChosen(): bool = cMenuItemChosen() != 0

proc cocoaDragFilesOut(paths: seq[string]; move, backInside: bool): DragOutResult =
  # (`backInside` cannot be had: a dragging session goes on to its end)
  if paths.len == 0: return drNone
  var cs = newSeq[cstring](paths.len)
  for i in 0 ..< paths.len: cs[i] = cstring(paths[i])
  case cDragFilesOut(addr cs[0], paths.len.cint, move.cint)
  of 1: drCancelled
  of 2: drCopied
  of 3: drMoved
  else: drNone

# --- More windows ---

proc cOpenWindow(title: cstring; w, h: cint): cint {.importc: "cocoa_openWindow", cdecl.}
proc cCloseWindow(id: cint) {.importc: "cocoa_closeWindow", cdecl.}
proc cWindowTitle(id: cint; title: cstring) {.importc: "cocoa_windowTitle", cdecl.}
proc cWindowLayout(id: cint; w, h, scale: ptr cint) {.importc: "cocoa_windowLayout", cdecl.}
proc cRaiseWindow(id: cint) {.importc: "cocoa_raiseWindow", cdecl.}
proc cTarget(id: cint) {.importc: "cocoa_target", cdecl.}

proc cocoaWindowLayout(id: int): ScreenLayout =
  var w, h, scale: cint
  cWindowLayout(id.cint, addr w, addr h, addr scale)
  ScreenLayout(width: w.int, height: h.int, scaleX: max(1, scale.int), scaleY: max(1, scale.int),
               uiScale: 100)

proc initCocoaWindows() =
  windowsRelays = WindowsRelays(
    openWindow: proc (title: string; w, h: int): int = cOpenWindow(cstring(title), w.cint, h.cint).int,
    closeWindow: proc (id: int) = cCloseWindow(id.cint),
    setTitle: proc (id: int; title: string) = cWindowTitle(id.cint, cstring(title)),
    layout: cocoaWindowLayout,
    target: proc (id: int) = cTarget(id.cint),
    toFront: proc (id: int) = cRaiseWindow(id.cint))

# --- Init ---

# ---- screen readers (VoiceOver) ----

type
  NEAccessNode {.bycopy.} = object
    ## (cocoa_backend.m's, field for field)
    nodeId: uint32
    parent, role: cint
    states: uint32
    x, y, w, h: cint
    lo, hi, now, step: float64
    caret, selA, selB, pos, count, level: cint
    name, value, help, key: cstring
    actions, testId: cstring   # (0.99.43: its own actions, a line each; what tests find it by)

proc cAccessUpdate(nodes: ptr NEAccessNode; n, focus: cint) {.importc: "cocoa_accessUpdate", cdecl.}

proc cocoaAccessUpdate(nodes: openArray[AccessNode]; focus: int) =
  var arr = newSeq[NEAccessNode](nodes.len)
  var acts = newSeq[string](nodes.len)      # (kept alive through the call)
  for i, n in nodes:
    for k, a in n.actions:
      if k > 0: acts[i].add '\n'
      acts[i].add a
    arr[i] = NEAccessNode(nodeId: n.id, parent: n.parent.cint, role: ord(n.role).cint,
                          states: uint32(cast[uint16](n.states)),
                          x: n.x.cint, y: n.y.cint, w: n.w.cint, h: n.h.cint,
                          lo: n.lo, hi: n.hi, now: n.now, step: n.step,
                          caret: n.caret.cint, selA: n.selA.cint, selB: n.selB.cint,
                          pos: n.pos.cint, count: n.count.cint, level: n.level.cint,
                          name: cstring(n.name), value: cstring(n.value),
                          help: cstring(n.help), key: cstring(n.key),
                          actions: cstring(acts[i]), testId: cstring(n.testId))
  cAccessUpdate(if arr.len > 0: addr arr[0] else: nil, arr.len.cint, focus.cint)

proc cocoa_accessRequest(action: cint; nodeId: uint32; text: cstring; num: float64) {.exportc, cdecl.} =
  ## (called by cocoa_backend.m: what VoiceOver asked)
  if action < 0 or action > ord(high(AccessAction)): return
  accessRequests.add AccessRequest(action: AccessAction(action), id: nodeId,
                                   text: if text != nil: $text else: "", num: num)

proc cocoa_accessListen() {.exportc, cdecl.} =
  ## (called by cocoa_backend.m: someone reads the window)
  accessListening = true

proc initCocoaDriver*() =
  initCocoaWindows()
  # (0.99.3: the GPU renderer -- OpenGL 2.1 on the main view, cocoa_backend.m)
  gpuRelays = GpuRelays(
    startGpu: proc (): bool = cGlStart() != 0,
    stopGpu: proc () = cGlStop(),
    swapGpu: proc (): bool = cGlSwap() != 0,
    gpuProc: proc (name: cstring): pointer = cGlProc(name),
    gpuIsEs: proc (): bool = false,
    gpuGeneration: proc (): int = 0,
    gpuReady: proc (): bool = cGlReady() != 0)
  accessRelays = AccessRelays(start: proc (): bool = true, update: cocoaAccessUpdate)
  windowRelays = WindowRelays(
    createWindow: cocoaCreateWindow, getWindowLayout: cocoaGetWindowLayout,
    refresh: cocoaRefresh,
    saveState: cocoaSaveState, restoreState: cocoaRestoreState,
    setClipRect: cocoaSetClipRect, setCursor: cocoaSetCursor,
    setWindowTitle: cocoaSetWindowTitle,
    setTransparent: proc (on: bool): bool = cSetClear(cint(ord(on))) != 0,
    setWindowSize: proc (w, h: int): bool {.nimcall.} = cSetWindowSize(cint(w), cint(h)) != 0,
    setAbove: proc (on: bool): bool = cSetAbove(cint(ord(on))) != 0,
    refreshRate: proc (): int = int(cRefreshRate()),
    waitVblank: proc (): bool = cWaitVblank() != 0,        # (0.99.1: CVDisplayLink)
    nativeWindow: proc (): tuple[kind: string; a, b: pointer] =
      let v = cMainView()
      if v == nil: ("", nil, nil) else: ("cocoa", v, nil))
  # (0.99.1) the frame drawn on the CPU straight in the window's bitmap
  surfaceRelays = SurfaceRelays(
    lockSurface: proc (w, h: int): ptr UncheckedArray[uint32] = cLockSurface(cint(w), cint(h)),
    presentSurface: proc (r: Rect) = cPresentSurface(cint(r.x), cint(r.y), cint(r.w), cint(r.h)))
  fontRelays = FontRelays(
    openFont: cocoaOpenFont, closeFont: cocoaCloseFont,
    getFontMetrics: cocoaGetFontMetrics, measureText: cocoaMeasureText,
    drawText: cocoaDrawText, renderText: cocoaRenderText)
  drawRelays = DrawRelays(
    fillRect: cocoaFillRect, drawLine: cocoaDrawLine,
    drawPoint: cocoaDrawPoint,
    loadImage: cocoaLoadImage, freeImage: cocoaFreeImage,
    drawImage: cocoaDrawImage,
    imageSize: cocoaImageSize, blitRGBA: cocoaBlitRGBA, drawRGBA: cocoaDrawRGBA)
  inputRelays = InputRelays(
    pollEvent: cocoaPollEvent, waitEvent: cocoaWaitEvent,
    interruptWaitEvent: cocoaInterruptWaitEvent,
    getTicks: cocoaGetTicks, sleep: cocoaDelay,
    shutdown: cocoaShutdown)
  clipboardRelays = ClipboardRelays(
    getText: cocoaGetClipboardText, putText: cocoaPutClipboardText,
    getImage: cocoaGetClipboardImage, putImage: cocoaPutClipboardImage,
    getHtml: proc (): string {.nimcall.} = $cGetClipboardHtml(),
    putHtml: proc (html, text: string): bool {.nimcall.} = cPutClipboardHtml(cstring(html), cstring(text)) != 0)
  globalKeyRelays = GlobalKeyRelays(register: cocoaRegisterGlobalKey,
                                    unregister: cocoaUnregisterGlobalKey)
  frameRelays = FrameRelays(
    setSystemFrame: cocoaSetSystemFrame, dragWindow: cocoaDragWindow,
    setMaximized: cocoaSetMaximized, maximized: cocoaMaximized,
    setFullScreen: cocoaSetFullScreen,
    active: cocoaActive,
    menuItem: cocoaMenuItem, menuItemChosen: cocoaMenuItemChosen,
    setUnified: cocoaSetUnified, titleRoom: cocoaTitleRoom,
    setResizable: proc (on: bool) = discard cSetResizable(on.cint))
  systemRelays.minimize = cocoaMinimize
  textCaretRelay = proc (x, y, w, h: int) = cSetTextCaret(x.cint, y.cint, w.cint, h.cint)
  fileDragRelays = FileDragRelays(dragOut: cocoaDragFilesOut)
