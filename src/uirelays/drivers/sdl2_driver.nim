# SDL2 backend driver. Sets all hooks from core/input and core/screen.
# This is the ONLY file that should import sdl2.

import sdl2 except Rect, Point
import sdl2/ttf
import std/[os, strutils]
import ../coords, ../input, ../screen, ../services, ../waitinterrupt

# --- Font handle management ---

type
  FontSlot = object
    sdlFont: FontPtr
    metrics: FontMetrics

var fonts: seq[FontSlot]

proc toSdlColor(c: screen.Color): sdl2.Color =
  result.r = c.r
  result.g = c.g
  result.b = c.b
  result.a = c.a

proc toSdlRect(r: coords.Rect): sdl2.Rect {.inline.} =
  # `sdl2.Rect` is a tuple of `cint`, and a tuple does not convert a field at
  # a time the way an assignment would.
  (r.x.cint, r.y.cint, r.w.cint, r.h.cint)

proc getFontPtr(f: Font): FontPtr {.inline.} =
  let idx = f.int - 1
  if idx >= 0 and idx < fonts.len: fonts[idx].sdlFont
  else: nil

# --- SDL driver state ---

var
  window: WindowPtr
  renderer: RendererPtr

# --- Screen hook implementations ---

# SDL2 has no dependable way to learn a display's density: `SDL_GetDisplayDPI`
# derives it from the physical size the server advertises, which is exactly the
# number that is wrong under Xwayland, and on Windows SDL2 is not DPI aware at
# all. So this driver reports `uiScale = 100` and text stays small on a HiDPI
# display -- use the SDL3 driver there.

# --- The window's frame ---
#
# As in the SDL3 driver: without the system's frame the window is
# borderless, and SDL's hit test (SDL 2.0.4 and later) asks where the app's
# own frame is (`windowPartAt`), the system then moving or sizing the window
# from a press on its title bar or border. No `dragWindow`, no arrow keys.

type SdlPoint = object
  x, y: cint             ## SDL_Point

proc sdlSetWindowHitTest(window: WindowPtr;
                         callback: proc (window: WindowPtr; area: ptr SdlPoint;
                                         data: pointer): cint {.cdecl.};
                         data: pointer): cint
  {.importc: "SDL_SetWindowHitTest", cdecl, dynlib: sdl2.LibName.}

var systemFrame = true   ## the system draws the frame (else the app does)
var resizable = true     ## the user may size the window
var asked: tuple[w, h: int]  ## the size the app asked for

proc notePlace() =
  ## (where the window is and its size, for the next run: `keepWindowPlace`)
  if window == nil or not keepsWindowPlace() or
     (window.getFlags() and (SDL_WINDOW_MAXIMIZED or SDL_WINDOW_MINIMIZED)) != 0: return
  var x, y, w, h: cint
  window.getPosition(x, y)
  window.getSize(w, h)
  keepWindowPlace(x.int, y.int, w.int, h.int, asked.w, asked.h)

proc sdlSetWindowResizable(window: WindowPtr; on: Bool32)
  {.importc: "SDL_SetWindowResizable", cdecl, dynlib: sdl2.LibName.}

proc hitTest(window: WindowPtr; area: ptr SdlPoint; data: pointer): cint {.cdecl.} =
  ## (SDL_HitTestResult: 0 the app's, 1 the title bar, 2..9 the border from
  ## the top left corner round to the left edge)
  if area == nil or windowPartAt == nil: return 0
  case windowPartAt(area.x.int, area.y.int)
  of wpClient, wpMaxButton: 0
  of wpCaption: 1
  of wpTopLeft: 2
  of wpTop: 3
  of wpTopRight: 4
  of wpRight: 5
  of wpBottomRight: 6
  of wpBottom: 7
  of wpBottomLeft: 8
  of wpLeft: 9

proc sdlSetSystemFrame(on: bool): bool =
  systemFrame = on
  if window == nil: return true       # (the window is made so)
  window.setBordered(if on: True32 else: False32)
  if on: discard sdlSetWindowHitTest(window, nil, nil)
  else: discard sdlSetWindowHitTest(window, hitTest, nil)
  true

proc sdlSetResizable(on: bool) =
  resizable = on
  if window != nil: sdlSetWindowResizable(window, if on: True32 else: False32)

proc sdlSetMaximized(on: bool) =
  if window != nil:
    if on: window.maximize() else: window.restore()

proc sdlMaximized(): bool =
  window != nil and (window.getFlags() and SDL_WINDOW_MAXIMIZED) != 0

proc sdlSetFullScreen(on: bool) =
  if window != nil:
    discard window.setFullscreen(if on: SDL_WINDOW_FULLSCREEN_DESKTOP else: 0'u32)

proc sdlActive(): bool =
  window == nil or (window.getFlags() and SDL_WINDOW_INPUT_FOCUS) != 0

# ---- the GPU renderer's OpenGL (0.99.3) -----------------------------------------------------------
# The window made for OpenGL; as the GPU renderer starts, the software renderer is let go of and a
# context of the kit's own made on the window: the kit draws every frame with it, SDL shows it
# (`SDL_GL_SwapWindow`). Back on the CPU: the software renderer again.

const
  SdlWindowOpengl = 0x2'u32           ## SDL_WINDOW_OPENGL
  SdlGlContextProfileMask = 21.cint   ## SDL_GL_CONTEXT_PROFILE_MASK
  SdlGlProfileEs = 0x4.cint           ## SDL_GL_CONTEXT_PROFILE_ES

proc sdlGlCreateContext(w: WindowPtr): pointer
  {.importc: "SDL_GL_CreateContext", cdecl, dynlib: sdl2.LibName.}
proc sdlGlMakeCurrent(w: WindowPtr; c: pointer): cint
  {.importc: "SDL_GL_MakeCurrent", cdecl, dynlib: sdl2.LibName.}
proc sdlGlSwapWindow(w: WindowPtr)
  {.importc: "SDL_GL_SwapWindow", cdecl, dynlib: sdl2.LibName.}
proc sdlGlGetProcAddress(name: cstring): pointer
  {.importc: "SDL_GL_GetProcAddress", cdecl, dynlib: sdl2.LibName.}
proc sdlGlDeleteContext(c: pointer)
  {.importc: "SDL_GL_DeleteContext", cdecl, dynlib: sdl2.LibName.}
proc sdlGlSetSwapInterval(i: cint): cint
  {.importc: "SDL_GL_SetSwapInterval", cdecl, dynlib: sdl2.LibName.}
proc sdlGlGetAttribute(a: cint; v: var cint): cint
  {.importc: "SDL_GL_GetAttribute", cdecl, dynlib: sdl2.LibName.}
proc sdlDestroyRenderer(r: RendererPtr)
  {.importc: "SDL_DestroyRenderer", cdecl, dynlib: sdl2.LibName.}
proc sdlGetWindowFlagsRaw(w: WindowPtr): uint32
  {.importc: "SDL_GetWindowFlags", cdecl, dynlib: sdl2.LibName.}

var glCtx: pointer
var dropBlitTex: proc () {.nimcall.}   # (the blitted frame's texture let go of: set below)

proc sdlStartGpu(): bool =
  if window == nil or (sdlGetWindowFlagsRaw(window) and SdlWindowOpengl) == 0: return false
  if dropBlitTex != nil: dropBlitTex()
  if renderer != nil:
    sdlDestroyRenderer(renderer)
    renderer = nil
  glCtx = sdlGlCreateContext(window)
  if glCtx == nil or sdlGlMakeCurrent(window, glCtx) != 0:
    if glCtx != nil: sdlGlDeleteContext(glCtx)
    glCtx = nil
    renderer = createRenderer(window, -1, Renderer_Software)   # (the CPU's frames, as before)
    return false
  discard sdlGlSetSwapInterval(1)
  true

proc sdlStopGpu() =
  if glCtx != nil: sdlGlDeleteContext(glCtx)
  glCtx = nil
  if renderer == nil and window != nil: renderer = createRenderer(window, -1, Renderer_Software)

proc sdlGlIsEs(): bool =
  var mask: cint
  sdlGlGetAttribute(SdlGlContextProfileMask, mask) == 0 and (mask and SdlGlProfileEs) != 0

proc sdlCreateWindow(layout: var ScreenLayout; icon: pointer; iconLen: int) =
  # A negative dimension is MaxWindowWidth/MaxWindowHeight; the window
  # manager's maximize keeps taskbars visible, unlike FULLSCREEN_DESKTOP. The
  # positive size is what the window returns to when it is unmaximized.
  let maximized = layout.width < 0 or layout.height < 0
  let reqW = if layout.width < 0: 1024 else: layout.width
  let reqH = if layout.height < 0: 768 else: layout.height
  var flags =
    if layout.fullScreen:
      SDL_WINDOW_FULLSCREEN_DESKTOP or SDL_WINDOW_SHOWN
    elif resizable:
      SDL_WINDOW_RESIZABLE or SDL_WINDOW_SHOWN
    else: SDL_WINDOW_SHOWN
  if maximized: flags = flags or SDL_WINDOW_MAXIMIZED
  if not systemFrame: flags = flags or SDL_WINDOW_BORDERLESS
  # (0.99.3: a window OpenGL can draw on, unless the CPU is asked for: `sdlStartGpu`)
  if getEnv("RETRO_GPU").toLowerAscii() notin ["cpu", "0"]: flags = flags or SdlWindowOpengl
  # (where the last run left it, $RETRO_WINDOW_STATE: `keptWindowPlace`)
  asked = (reqW, reqH)
  let kept = if layout.fullScreen or maximized: KeptPlace() else: keptWindowPlace(reqW, reqH)
  let (startW, startH) = if kept.w > 0 and resizable: (kept.w, kept.h) else: (reqW, reqH)
  window = createWindow("NimEdit",
    (if kept.found: kept.x.cint else: SDL_WINDOWPOS_CENTERED),
    (if kept.found: kept.y.cint else: SDL_WINDOWPOS_CENTERED),
    startW.cint, startH.cint, flags)
  if not systemFrame and window != nil: discard sdlSetWindowHitTest(window, hitTest, nil)
  renderer = createRenderer(window, -1, Renderer_Software)
  var w, h: cint
  window.getSize(w, h)
  layout.width = w
  layout.height = h
  layout.scaleX = 1
  layout.scaleY = 1
  layout.uiScale = 100
  sdl2.startTextInput()

proc sdlGetWindowLayout(): ScreenLayout =
  result = ScreenLayout(scaleX: 1, scaleY: 1, uiScale: 100)
  if window != nil:
    var w, h: cint
    window.getSize(w, h)
    result.width = w
    result.height = h

proc sdlRefresh() =
  if renderer != nil: renderer.present()      # (none while the GPU renderer draws)

proc sdlSaveState() =
  discard # TODO: push clip rect stack

proc sdlRestoreState() =
  discard # TODO: pop clip rect stack

proc sdlSetClipRect(r: coords.Rect) =
  var sdlRect = toSdlRect(r)
  discard renderer.setClipRect(addr sdlRect)

const
  TtfStyleBold = 0x01'i32
  TtfStyleItalic = 0x02'i32

proc ttfSetFontStyle(font: FontPtr; style: cint)
  {.importc: "TTF_SetFontStyle", cdecl.}
  ## Declared here rather than taken from the wrapper: the C name is the one
  ## thing about SDL_ttf that cannot drift.

proc sdlOpenFont(path: string; size: int; style: FontStyles;
                 metrics: var FontMetrics): Font =
  let f = openFont(cstring(path), size.cint)
  if f == nil: return Font(0)
  # SDL_ttf has no notion of a font family, so it emboldens and shears the
  # face it was given. Cruder than a real bold or italic cut, but it is what
  # this backend can do, and the metrics below are read afterwards so the
  # widened glyphs are accounted for.
  var flags = 0'i32
  if FontStyle.bold in style: flags = flags or TtfStyleBold
  if FontStyle.italics in style: flags = flags or TtfStyleItalic
  if flags != 0: ttfSetFontStyle(f, flags.cint)
  metrics.ascent = fontAscent(f)
  metrics.descent = fontDescent(f)
  metrics.lineHeight = fontLineSkip(f)
  fonts.add FontSlot(sdlFont: f, metrics: metrics)
  result = Font(fonts.len)  # 1-based

proc sdlCloseFont(f: Font) =
  let idx = f.int - 1
  if idx >= 0 and idx < fonts.len and fonts[idx].sdlFont != nil:
    close(fonts[idx].sdlFont)
    fonts[idx].sdlFont = nil

proc sdlMeasureText(f: Font; text: string): TextExtent =
  let fp = getFontPtr(f)
  if fp != nil and text.len > 0:
    var w, h: cint
    discard sizeUtf8(fp, text.cstring, addr w, addr h)
    result = TextExtent(w: w, h: h)

proc sdlDrawTextShaded(f: Font; x, y: int; text: string;
                       fg, bg: screen.Color): TextExtent =
  let fp = getFontPtr(f)
  if fp == nil or text.len == 0: return
  let surf = renderUtf8Shaded(fp, text.cstring, toSdlColor(fg), toSdlColor(bg))
  if surf == nil: return
  let tex = renderer.createTextureFromSurface(surf)
  if tex == nil:
    freeSurface(surf)
    return
  var src: sdl2.Rect = (0.cint, 0.cint, surf.w, surf.h)
  var dst: sdl2.Rect = (x.cint, y.cint, surf.w, surf.h)
  renderer.copy(tex, addr src, addr dst)
  result = TextExtent(w: surf.w, h: surf.h)
  freeSurface(surf)
  destroy(tex)

proc sdlRenderText(f: Font; text: string; fg: screen.Color;
                   pixels: var seq[uint32]): TextExtent =
  ## SDL_ttf blends the run onto transparency in straight alpha; the pixels
  ## handed out are premultiplied.
  pixels.setLen 0
  let fp = getFontPtr(f)
  if fp == nil or text.len == 0: return
  let blended = renderUtf8Blended(fp, text.cstring, toSdlColor(fg))
  if blended == nil: return
  let surf = convertSurfaceFormat(blended, SDL_PIXELFORMAT_ARGB8888, 0)
  freeSurface(blended)
  if surf == nil: return
  let w = surf.w.int
  let h = surf.h.int
  let src = cast[ptr UncheckedArray[uint8]](surf.pixels)
  pixels.setLen w * h
  for y in 0 ..< h:
    let row = cast[ptr UncheckedArray[uint32]](addr src[y * surf.pitch.int])
    for x in 0 ..< w:
      let p = row[x]
      let a = p shr 24
      pixels[y * w + x] = (a shl 24) or
        ((((p shr 16) and 0xFF) * a div 255) shl 16) or
        ((((p shr 8) and 0xFF) * a div 255) shl 8) or
        ((p and 0xFF) * a div 255)
  freeSurface(surf)
  result = TextExtent(w: w, h: h)

proc sdlGetFontMetrics(f: Font): FontMetrics =
  let idx = f.int - 1
  if idx >= 0 and idx < fonts.len: fonts[idx].metrics
  else: FontMetrics()

proc sdlFillRect(r: coords.Rect; color: screen.Color) =
  renderer.setDrawColor(color.r, color.g, color.b, color.a)
  var sdlRect = toSdlRect(r)
  discard renderer.fillRect(sdlRect)

proc sdlDrawLine(x1, y1, x2, y2: int; color: screen.Color) =
  renderer.setDrawColor(color.r, color.g, color.b, color.a)
  renderer.drawLine(x1.cint, y1.cint, x2.cint, y2.cint)

proc sdlDrawPoint(x, y: int; color: screen.Color) =
  renderer.setDrawColor(color.r, color.g, color.b, color.a)
  renderer.drawPoint(x.cint, y.cint)

# One texture, kept between calls and remade only when the size changes.
# A caller blits its picture every frame, because everything here is redrawn
# every frame, and asking the GPU for a new texture that often is the one
# cost worth avoiding.
var
  blitTex: TexturePtr
  blitTexW, blitTexH: cint

dropBlitTex = proc () =
  if blitTex != nil:
    destroyTexture(blitTex)
    blitTex = nil

proc sdlBlitRGBA(pixels: ptr UncheckedArray[uint32]; w, h: int;
                 dst: coords.Rect; format: RGBAFormat): bool =
  if format != RGBAFormat.rgbOpaque: return false
  ## This driver decodes no pictures, so it fills in none of the image
  ## relays. What it can do is take finished pixels from whoever does, and
  ## that is all `blitRGBA` is.
  if renderer == nil or pixels == nil or w <= 0 or h <= 0 or
      dst.w <= 0 or dst.h <= 0:
    return false
  if blitTex == nil or blitTexW != w.cint or blitTexH != h.cint:
    if blitTex != nil:
      destroyTexture(blitTex)
      blitTex = nil
    # `RGB888` is SDL2's name for 32 bits a pixel with the top one ignored,
    # which is the word `blitRGBA` hands over. Its alpha-carrying cousin
    # would read that ignored byte as "fully transparent" and draw nothing.
    blitTex = renderer.createTexture(uint32(SDL_PIXELFORMAT_RGB888),
                                     cint(SDL_TEXTUREACCESS_STATIC),
                                     w.cint, h.cint)
    if blitTex == nil:
      return false
    blitTexW = w.cint
    blitTexH = h.cint
  discard blitTex.updateTexture(nil, cast[pointer](pixels), cint(w * 4))
  # `dst` clips and does not scale, so the source rectangle shrinks with it
  # rather than the destination stretching to fit.
  let cw = min(w, dst.w)
  let ch = min(h, dst.h)
  var srcRect = toSdlRect(coords.rect(0, 0, cw, ch))
  var dstRect = toSdlRect(coords.rect(dst.x, dst.y, cw, ch))
  discard renderer.copy(blitTex, addr srcRect, addr dstRect)
  result = true

proc sdlSetCursor(c: CursorKind) =
  let sdlCursor = case c
    of curDefault, curArrow: SDL_SYSTEM_CURSOR_ARROW
    of curIbeam: SDL_SYSTEM_CURSOR_IBEAM
    of curWait: SDL_SYSTEM_CURSOR_WAIT
    of curCrosshair: SDL_SYSTEM_CURSOR_CROSSHAIR
    of curHand: SDL_SYSTEM_CURSOR_HAND
    of curSizeNS: SDL_SYSTEM_CURSOR_SIZENS
    of curSizeWE: SDL_SYSTEM_CURSOR_SIZEWE
    of curSizeNWSE: SDL_SYSTEM_CURSOR_SIZENWSE
    of curSizeNESW: SDL_SYSTEM_CURSOR_SIZENESW
    of curMove: SDL_SYSTEM_CURSOR_SIZEALL
  let cur = createSystemCursor(sdlCursor)
  setCursor(cur)

proc sdlSetWindowTitle(title: string) =
  if window != nil:
    window.setTitle(cstring(title))

# --- Input hook implementations ---

proc sdlGetClipboardText(): string =
  let t = sdl2.getClipboardText()
  result = $t
  freeClipboardText(t)

proc sdlPutClipboardText(text: string) =
  discard sdl2.setClipboardText(cstring(text))

proc modKeyOf(sc: Scancode): ModKey =
  ## (0.99.62) A modifier's own key (SDL's scan codes are USB's).
  case ord(sc)
  of 224: modCtrl
  of 225: modShift
  of 226: modAlt
  of 227: modGui
  of 228: modCtrlRight
  of 229: modShiftRight
  of 230: modAltRight
  of 231: modGuiRight
  else: modNone

proc translateScancode(sc: Scancode): KeyCode =
  case sc
  of SDL_SCANCODE_A: KeyA
  of SDL_SCANCODE_B: KeyB
  of SDL_SCANCODE_C: KeyC
  of SDL_SCANCODE_D: KeyD
  of SDL_SCANCODE_E: KeyE
  of SDL_SCANCODE_F: KeyF
  of SDL_SCANCODE_G: KeyG
  of SDL_SCANCODE_H: KeyH
  of SDL_SCANCODE_I: KeyI
  of SDL_SCANCODE_J: KeyJ
  of SDL_SCANCODE_K: KeyK
  of SDL_SCANCODE_L: KeyL
  of SDL_SCANCODE_M: KeyM
  of SDL_SCANCODE_N: KeyN
  of SDL_SCANCODE_O: KeyO
  of SDL_SCANCODE_P: KeyP
  of SDL_SCANCODE_Q: KeyQ
  of SDL_SCANCODE_R: KeyR
  of SDL_SCANCODE_S: KeyS
  of SDL_SCANCODE_T: KeyT
  of SDL_SCANCODE_U: KeyU
  of SDL_SCANCODE_V: KeyV
  of SDL_SCANCODE_W: KeyW
  of SDL_SCANCODE_X: KeyX
  of SDL_SCANCODE_Y: KeyY
  of SDL_SCANCODE_Z: KeyZ
  of SDL_SCANCODE_1: Key1
  of SDL_SCANCODE_2: Key2
  of SDL_SCANCODE_3: Key3
  of SDL_SCANCODE_4: Key4
  of SDL_SCANCODE_5: Key5
  of SDL_SCANCODE_6: Key6
  of SDL_SCANCODE_7: Key7
  of SDL_SCANCODE_8: Key8
  of SDL_SCANCODE_9: Key9
  of SDL_SCANCODE_0: Key0
  of SDL_SCANCODE_F1: KeyF1
  of SDL_SCANCODE_F2: KeyF2
  of SDL_SCANCODE_F3: KeyF3
  of SDL_SCANCODE_F4: KeyF4
  of SDL_SCANCODE_F5: KeyF5
  of SDL_SCANCODE_F6: KeyF6
  of SDL_SCANCODE_F7: KeyF7
  of SDL_SCANCODE_F8: KeyF8
  of SDL_SCANCODE_F9: KeyF9
  of SDL_SCANCODE_F10: KeyF10
  of SDL_SCANCODE_F11: KeyF11
  of SDL_SCANCODE_F12: KeyF12
  of SDL_SCANCODE_RETURN: KeyEnter
  of SDL_SCANCODE_SPACE: KeySpace
  of SDL_SCANCODE_ESCAPE: KeyEsc
  of SDL_SCANCODE_TAB: KeyTab
  of SDL_SCANCODE_BACKSPACE: KeyBackspace
  of SDL_SCANCODE_DELETE: KeyDelete
  of SDL_SCANCODE_INSERT: KeyInsert
  of SDL_SCANCODE_LEFT: KeyLeft
  of SDL_SCANCODE_RIGHT: KeyRight
  of SDL_SCANCODE_UP: KeyUp
  of SDL_SCANCODE_DOWN: KeyDown
  of SDL_SCANCODE_PAGEUP: KeyPageUp
  of SDL_SCANCODE_PAGEDOWN: KeyPageDown
  of SDL_SCANCODE_HOME: KeyHome
  of SDL_SCANCODE_END: KeyEnd
  of SDL_SCANCODE_CAPSLOCK: KeyCapslock
  of SDL_SCANCODE_COMMA: KeyComma
  of SDL_SCANCODE_PERIOD: KeyPeriod
  of SDL_SCANCODE_SLASH: KeySlash
  of SDL_SCANCODE_MINUS: KeyMinus
  of SDL_SCANCODE_EQUALS: KeyEqual
  else:
    case ord(sc)
    of 47: KeyLeftBracket
    of 48: KeyRightBracket
    of 49: KeyBackslash
    of 51: KeySemicolon
    of 52: KeyQuote
    of 53: KeyBackquote
    else: KeyNone

proc translateMods(m: int16): set[Modifier] =
  let m = m.int32
  if (m and KMOD_SHIFT) != 0: result.incl ShiftPressed
  if (m and KMOD_CTRL) != 0: result.incl CtrlPressed
  if (m and KMOD_ALT) != 0: result.incl AltPressed
  if (m and KMOD_GUI) != 0: result.incl GuiPressed

proc sdlTranslate(sdlEvent: var sdl2.Event; e: var input.Event)

var lettersLeft: seq[input.Event]
  # (the rest of a text event of several letters -- an input method's word
  # -- one event a letter, given before SDL is asked again)

proc lettersOf(s: cstring; e: var input.Event) =
  ## (text `s` as TextInputEvents: the first into `e`, the others kept)
  var i = 0
  var first = true
  while s[i] != '\0':
    var te = input.Event(kind: TextInputEvent)
    var k = 0
    while true:
      if k < te.text.len: te.text[k] = s[i]
      inc k
      inc i
      if s[i] == '\0' or (uint8(s[i]) and 0xC0) != 0x80: break
    if first:
      e = te
      first = false
    else: lettersLeft.add te

# A user event registered at init: interruptWaitEvent pushes one to end a
# blocked wait (0: none registered -- then a wait is not cut short).
var wakeEventType: uint32 = 0

proc isWake(ev: sdl2.Event): bool {.inline.} =
  wakeEventType != 0 and uint32(ev.kind) == wakeEventType

proc sdlPollEvent(e: var input.Event; flags: set[InputFlag]): bool =
  if lettersLeft.len > 0:
    e = lettersLeft[0]
    lettersLeft.delete(0)
    return true
  var sdlEvent: sdl2.Event
  if not sdl2.pollEvent(sdlEvent):
    return false
  result = true
  sdlTranslate(sdlEvent, e)

proc sdlTextCaret(x, y, w, h: int) =
  # (where the box's caret is: the input method's candidates go under it)
  var r = sdl2.rect(cint(x), cint(y), cint(max(w, 1)), cint(max(h, 1)))
  sdl2.setTextInputRect(addr r)

proc sdlTranslate(sdlEvent: var sdl2.Event; e: var input.Event) =
  ## (an SDL event as the toolkit's; NoEvent when it is none of its)
  e = input.Event(kind: NoEvent)
  case sdlEvent.kind
  of QuitEvent:
    e.kind = input.QuitEvent
  of WindowEvent:
    let wev = sdlEvent.window
    case wev.event
    of WindowEvent_Moved:
      notePlace()
      e.kind = NoEvent
    of WindowEvent_Resized, WindowEvent_SizeChanged:
      notePlace()
      e.kind = WindowMetricsEvent
      e.x = wev.data1
      e.y = wev.data2
      e.scaleX = 1
      e.scaleY = 1
      e.uiScale = 100
    of WindowEvent_Close:
      e.kind = WindowCloseEvent
    of WindowEvent_FocusGained:
      e.kind = WindowFocusGainedEvent
    of WindowEvent_FocusLost:
      e.kind = WindowFocusLostEvent
    else:
      e.kind = NoEvent
  of KeyDown:
    e.kind = KeyDownEvent
    e.key = translateScancode(sdlEvent.key.keysym.scancode)
    e.modKey = modKeyOf(sdlEvent.key.keysym.scancode)
    e.mods = translateMods(sdlEvent.key.keysym.modstate)
  of KeyUp:
    e.kind = KeyUpEvent
    e.key = translateScancode(sdlEvent.key.keysym.scancode)
    e.modKey = modKeyOf(sdlEvent.key.keysym.scancode)
    e.mods = translateMods(sdlEvent.key.keysym.modstate)
  of TextInput:
    # (all of it: an input method gives a word at once)
    lettersOf(cast[cstring](addr sdlEvent.text.text[0]), e)
  of TextEditing:
    # what the input method is composing, drawn in the box; its caret
    # (`start`, in letters) as a byte offset
    let ed = cast[TextEditingEventPtr](addr sdlEvent)
    e = input.Event(kind: TextEditingEvent)
    e.composing = $cast[cstring](addr ed.text[0])
    var at = 0
    var n = 0
    while at < e.composing.len and n < int(ed.start):
      inc at
      while at < e.composing.len and (uint8(e.composing[at]) and 0xC0) == 0x80: inc at
      inc n
    e.x = at
  of MouseButtonDown:
    e.kind = MouseDownEvent
    e.x = sdlEvent.button.x
    e.y = sdlEvent.button.y
    e.clicks = sdlEvent.button.clicks.int
    case sdlEvent.button.button
    of BUTTON_LEFT: e.button = LeftButton
    of BUTTON_RIGHT: e.button = RightButton
    of BUTTON_MIDDLE: e.button = MiddleButton
    else: e.button = LeftButton
  of MouseButtonUp:
    e.kind = MouseUpEvent
    e.x = sdlEvent.button.x
    e.y = sdlEvent.button.y
    case sdlEvent.button.button
    of BUTTON_LEFT: e.button = LeftButton
    of BUTTON_RIGHT: e.button = RightButton
    of BUTTON_MIDDLE: e.button = MiddleButton
    else: e.button = LeftButton
  of MouseMotion:
    e.kind = MouseMoveEvent
    e.x = sdlEvent.motion.x
    e.y = sdlEvent.motion.y
  of MouseWheel:
    e.kind = MouseWheelEvent
    e.x = sdlEvent.wheel.x
    e.y = sdlEvent.wheel.y
  else:
    e.kind = NoEvent

proc sdlWaitEvent(e: var input.Event; timeoutMs: int;
                  flags: set[InputFlag]): bool =
  # SDL's own wait (no waking every few milliseconds to look): until an
  # event that is one of the toolkit's, the time asked for, or
  # interruptWaitEvent's event (`wakeEventType`)
  if sdlPollEvent(e, flags) and e.kind != NoEvent: return true
  if takeInterrupt(): return false
  if timeoutMs == 0: return false
  let start = sdl2.getTicks()
  while true:
    var sdlEvent: sdl2.Event
    var got: bool
    if timeoutMs < 0:
      got = sdl2.waitEvent(sdlEvent)
    else:
      let left = timeoutMs - int(sdl2.getTicks() - start)
      if left <= 0: return false
      got = sdl2.waitEventTimeout(sdlEvent, left.cint)
    if got:
      if isWake(sdlEvent):
        discard takeInterrupt()
        return false
      sdlTranslate(sdlEvent, e)
      if e.kind != NoEvent: return true
      if takeInterrupt(): return false
    elif timeoutMs >= 0 and int(sdl2.getTicks() - start) >= timeoutMs:
      return false

proc sdlInterruptWaitEvent() {.gcsafe.} =
  # (SDL_PushEvent may be called from any thread: the event ends SDL's own wait)
  if raiseInterrupt() and wakeEventType != 0:
    var ev: sdl2.Event
    ev.kind = cast[EventType](wakeEventType)
    {.cast(gcsafe).}:
      discard pushEvent(addr ev)

proc sdlGetTicks(): int = sdl2.getTicks().int

proc sdlDelay(ms: int) = sdl2.delay(ms.uint32)

proc sdlQuitRequest() = sdl2.quit()

# --- Init ---

proc initSdl2Driver*() =
  # (an input method's composing comes as TEXTEDITING, drawn in the box;
  # its list of candidates shown by the system)
  discard setHint("SDL_IME_SHOW_UI", "1")
  if sdl2.init(INIT_VIDEO or INIT_EVENTS) != SdlSuccess:
    quit("SDL init failed")
  if ttfInit() != SdlSuccess:
    quit("TTF init failed")
  if wakeEventType == 0:
    let t = registerEvents(1)
    if t != high(uint32): wakeEventType = t
  windowRelays = WindowRelays(
    createWindow: sdlCreateWindow, getWindowLayout: sdlGetWindowLayout,
    refresh: sdlRefresh,
    saveState: sdlSaveState, restoreState: sdlRestoreState,
    setClipRect: sdlSetClipRect, setCursor: sdlSetCursor,
    setWindowTitle: sdlSetWindowTitle)
  fontRelays = FontRelays(
    openFont: sdlOpenFont, closeFont: sdlCloseFont,
    getFontMetrics: sdlGetFontMetrics, measureText: sdlMeasureText,
    drawText: sdlDrawTextShaded, renderText: sdlRenderText)
  drawRelays = DrawRelays(
    fillRect: sdlFillRect, drawLine: sdlDrawLine, drawPoint: sdlDrawPoint,
    blitRGBA: sdlBlitRGBA)
  textCaretRelay = sdlTextCaret
  gpuRelays = GpuRelays(
    startGpu: sdlStartGpu, stopGpu: sdlStopGpu,
    swapGpu: proc (): bool =
      if window == nil: return false
      sdlGlSwapWindow(window)
      true,
    gpuProc: proc (name: cstring): pointer = sdlGlGetProcAddress(name),
    gpuIsEs: sdlGlIsEs,
    gpuGeneration: proc (): int = 0,
    gpuReady: proc (): bool = glCtx != nil)
  inputRelays = InputRelays(
    pollEvent: sdlPollEvent, waitEvent: sdlWaitEvent,
    interruptWaitEvent: sdlInterruptWaitEvent,
    getTicks: sdlGetTicks, sleep: sdlDelay,
    shutdown: sdlQuitRequest)
  clipboardRelays = ClipboardRelays(
    getText: sdlGetClipboardText, putText: sdlPutClipboardText)
  when not (defined(android) or defined(ios)):
    frameRelays = FrameRelays(
      setSystemFrame: sdlSetSystemFrame, setMaximized: sdlSetMaximized,
      maximized: sdlMaximized, setFullScreen: sdlSetFullScreen,
      active: sdlActive, setResizable: sdlSetResizable)
    systemRelays.minimize = proc (): bool =
      if window == nil: return false
      window.minimizeWindow()
      true
