## Windows that float and windows you see through: the app's window kept over the other apps',
## without a frame, clear where it draws nothing -- a player in a pill, a clock, a note that
## stays in sight.
##
## - `setTransparentWindow`: the window clear where the app draws nothing, see-through as much
##   as what it draws has alpha (the GPU keeps the frame's alpha; the CPU makes it).
## - `setFloatingWindow`: the window floats over the other apps -- on Android a window over
##   them ("Display over other apps", `canFloat`, `askToFloat`; `retroapk --overlay`), its
##   activity behind; on a desktop kept above the others, without a frame. A press beside the
##   app's controls drags it.
## - `setFloatingSize`: the floating window's size changed without its picture's: no stretched
##   frame while the app draws the new size (the picture is `room` big from the start).
## - `setFloatOnly`: the app floats only -- opened from its icon it floats again
##   (`retroapk --float-only` makes its activity unseen from the start).
## - `setFloatingBlur`: Android 12 and later, Windows 10 and 11, macOS and KDE on X11: what is
##   behind the floating window blurred by the system, within a rounded rectangle: glass over the
##   other apps (elsewhere they show through the clear window tinted).
## - `hideFloating`, `showFloating`: the floating window away for now, the app running on.
## - `floatingPlace`: where it is on the screen, and the screen's size -- a picture of the screen
##   drawn under it where it is (`retroui/wallpaper`: frosted glass where the system blurs
##   nothing).
##
## A clear floating window is drawn by the GPU where there is one, by the CPU in one pass
## otherwise, only what changed and only the part the window shows (`frameShown`).
##
## .. code-block:: nim
##   import retroui, retroui/floating
##   app "Clock", 240, 96:
##     setBareWindow(true)
##     if not floatingWindow() and canFloat(): discard setFloatingWindow(true, 240, 96)
##     glassMaterial(rect(0, 0, ui.w, ui.h), show = gsSolid)
##     materialValue(now().format("HH:mm"))
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import uirelays/[target, screen, services]
when androidApp:
  import std/[strutils, locks, atomics]
  import offframe     # (0.99.15: the window's place read off the frame)
when androidApp: from uirelays/input import getTicks
import core, gfx
when defined(windows):
  import std/dynlib
  import uirelays/drivers/winimport
elif defined(macosx):
  import native
elif not (androidApp or defined(ios) or defined(js) or defined(wasm)):
  import std/dynlib

# ---- a desktop's window: where it is, the system's blur behind it (0.99.11) ---------------------

when defined(windows):
  type
    WinBox = object
      left, top, right, bottom: int32
    MonitorInfo = object
      size: uint32
      monitor, work: WinBox
      flags: uint32
    Accent = object
      state, flags, color, animation: int32
    Composition = object
      attribute: int32
      data: pointer
      size: uint
  proc ClientToScreen(h: pointer; p: ptr array[2, int32]): int32 {.stdcall, winapi: "user32", importc.}
  proc GetClientRect(h: pointer; r: ptr WinBox): int32 {.stdcall, winapi: "user32", importc.}
  proc MonitorFromWindow(h: pointer; flags: uint32): pointer {.stdcall, winapi: "user32", importc.}
  proc GetMonitorInfoW(m: pointer; i: ptr MonitorInfo): int32 {.stdcall, winapi: "user32", importc.}
  proc SetWindowRgn(h, rgn: pointer; redraw: int32): int32 {.stdcall, winapi: "user32", importc.}
  proc CreateRoundRectRgn(x1, y1, x2, y2, w, h: int32): pointer {.stdcall, winapi: "gdi32", importc.}
  var setComposition: proc (h: pointer; d: ptr Composition): int32 {.stdcall.}
elif defined(macosx):
  type NsBox = object
    x, y, w, h: float
  var fxView: ObjcId
elif not (androidApp or defined(ios) or defined(js) or defined(wasm)):
  var xlib: LibHandle
  template xcall(name: static string; T: typedesc): untyped =
    (if xlib == nil: xlib = loadLib("libX11.so.6"))
    cast[T](if xlib == nil: nil else: xlib.symAddr(name))

proc desktopPlace(): tuple[x, y, screenW, screenH: int] =
  ## (a desktop: the window's top left on its screen and the screen's size, device pixels;
  ## all 0 where the system tells none -- Wayland)
  when androidApp or defined(ios) or defined(js) or defined(wasm): discard
  else:
    if windowRelays.nativeWindow == nil: return
    let (kind, a, b) = windowRelays.nativeWindow()
    when defined(windows):
      var p: array[2, int32]
      var m = MonitorInfo(size: uint32(sizeof(MonitorInfo)))
      if kind == "win32" and ClientToScreen(b, addr p) != 0 and
         GetMonitorInfoW(MonitorFromWindow(b, 2), addr m) != 0:
        result = (int(p[0] - m.monitor.left), int(p[1] - m.monitor.top),
                  int(m.monitor.right - m.monitor.left), int(m.monitor.bottom - m.monitor.top))
    elif defined(macosx):
      if kind != "cocoa" or a == nil: return
      let view = cast[ObjcId](a)
      let win = objcSend(ObjcId, view, "window")
      let scr = if win == nil: nil else: objcSend(ObjcId, win, "screen")
      if scr == nil: return
      # (the screen's origin at its bottom left, in points: turned to pixels from the top)
      let f = objcSend(NsBox, win, "convertRectToScreen:", objcSend(NsBox, view, "frame"))
      let s = objcSend(NsBox, scr, "frame")
      let k = objcSend(float, win, "backingScaleFactor")
      result = (int((f.x - s.x) * k), int((s.y + s.h - f.y - f.h) * k), int(s.w * k), int(s.h * k))
    else:
      if kind != "x11": return
      let root = xcall("XDefaultRootWindow", proc (d: pointer): culong {.cdecl.})
      let move = xcall("XTranslateCoordinates", proc (d: pointer; w, to: culong; x, y: cint;
                         rx, ry: ptr cint; child: ptr culong): cint {.cdecl.})
      let screen = xcall("XDefaultScreen", proc (d: pointer): cint {.cdecl.})
      let wide = xcall("XDisplayWidth", proc (d: pointer; s: cint): cint {.cdecl.})
      let high = xcall("XDisplayHeight", proc (d: pointer; s: cint): cint {.cdecl.})
      if root == nil or move == nil or screen == nil or wide == nil or high == nil: return
      var x, y: cint
      var child: culong
      if move(a, cast[culong](b), root(a), 0, 0, addr x, addr y, addr child) != 0:
        result = (int(x), int(y), int(wide(a, screen(a))), int(high(a, screen(a))))

when defined(windows):
  proc SetWindowPos(h, after: pointer; x, y, w, hh: int32; flags: uint32): int32
    {.stdcall, winapi: "user32", importc.}
  proc GetWindowRect(h: pointer; r: ptr WinBox): int32 {.stdcall, winapi: "user32", importc.}

proc desktopFrame(): tuple[x, y, w, h: int] =
  ## (a desktop: the window as `desktopMove` takes it -- Windows its outer rectangle, macOS its
  ## frame, X11 its frame's top left and the window's own size --, to put it back exactly as it was;
  ## all 0 where the system tells none)
  when androidApp or defined(ios) or defined(js) or defined(wasm): discard
  else:
    if windowRelays.nativeWindow == nil: return
    let (kind, a, b) = windowRelays.nativeWindow()
    when defined(windows):
      var r: WinBox
      var m = MonitorInfo(size: uint32(sizeof(MonitorInfo)))
      if kind == "win32" and GetWindowRect(b, addr r) != 0 and
         GetMonitorInfoW(MonitorFromWindow(b, 2), addr m) != 0:
        result = (int(r.left - m.monitor.left), int(r.top - m.monitor.top),
                  int(r.right - r.left), int(r.bottom - r.top))
    elif defined(macosx):
      if kind != "cocoa" or a == nil: return
      let win = objcSend(ObjcId, cast[ObjcId](a), "window")
      let scr = if win == nil: nil else: objcSend(ObjcId, win, "screen")
      if scr == nil: return
      let f = objcSend(NsBox, win, "frame")
      let s = objcSend(NsBox, scr, "frame")
      let k = objcSend(float, win, "backingScaleFactor")
      result = (int((f.x - s.x) * k), int((s.y + s.h - f.y - f.h) * k), int(f.w * k), int(f.h * k))
    else:
      if kind != "x11": return
      let p = desktopPlace()
      let geometry = xcall("XGetGeometry", proc (d: pointer; w: culong; root: ptr culong; x, y: ptr cint;
                             ww, hh, border, depth: ptr cuint): cint {.cdecl.})
      let intern = xcall("XInternAtom", proc (d: pointer; n: cstring; only: cint): culong {.cdecl.})
      let prop = xcall("XGetWindowProperty", proc (d: pointer; w, p: culong; off, len: clong; delete: cint;
                         kind: culong; got: ptr culong; format: ptr cint; n, after: ptr culong;
                         data: ptr ptr UncheckedArray[clong]): cint {.cdecl.})
      let free = xcall("XFree", proc (p: pointer): cint {.cdecl.})
      if geometry == nil or intern == nil or prop == nil or free == nil: return
      var root: culong
      var gx, gy: cint
      var w, h, border, depth: cuint
      if geometry(a, cast[culong](b), addr root, addr gx, addr gy, addr w, addr h, addr border, addr depth) == 0:
        return
      # (_NET_FRAME_EXTENTS: the window manager's frame round the window -- left, right, top,
      # bottom --; a move puts the frame's top left where it is asked)
      var left, top = 0
      let atom = intern(a, "_NET_FRAME_EXTENTS", 1)
      if atom != 0:
        var got: culong
        var format: cint
        var n, after: culong
        var data: ptr UncheckedArray[clong]
        if prop(a, cast[culong](b), atom, 0, 4, 0, 6, addr got, addr format, addr n, addr after,
                addr data) == 0 and data != nil:
          if n == 4 and format == 32:
            left = int(data[0])
            top = int(data[2])
          discard free(data)
      result = (p.x - left, p.y - top, int(w), int(h))

proc desktopMove(x, y, w, h: int): bool =
  ## (a desktop: the window to `x`, `y` on its screen -- its top left, device pixels -- and `w` x `h`
  ## device pixels; -1: as it is)
  when androidApp or defined(ios) or defined(js) or defined(wasm): discard (x, y, w, h)
  else:
    if windowRelays.nativeWindow == nil: return false
    let (kind, a, b) = windowRelays.nativeWindow()
    when defined(windows):
      if kind != "win32": return false
      # (SWP_NOZORDER 4, SWP_NOACTIVATE 0x10; SWP_NOMOVE 2, SWP_NOSIZE 1)
      var m = MonitorInfo(size: uint32(sizeof(MonitorInfo)))
      discard GetMonitorInfoW(MonitorFromWindow(b, 2), addr m)
      let flags = 0x14'u32 or (if x < 0: 2'u32 else: 0) or (if w < 0: 1'u32 else: 0)
      SetWindowPos(b, nil, int32(x) + m.monitor.left, int32(y) + m.monitor.top, int32(w), int32(h), flags) != 0
    elif defined(macosx):
      if kind != "cocoa" or a == nil: return false
      let win = objcSend(ObjcId, cast[ObjcId](a), "window")
      let scr = if win == nil: nil else: objcSend(ObjcId, win, "screen")
      if scr == nil: return false
      let k = max(1.0, objcSend(float, win, "backingScaleFactor"))
      let s = objcSend(NsBox, scr, "frame")
      var f = objcSend(NsBox, win, "frame")
      let top = f.y + f.h                                  # (its top kept as it grows)
      if w >= 0:
        f.w = w.float / k
        f.h = h.float / k
        f.y = top - f.h
      if x >= 0:
        f.x = s.x + x.float / k
        f.y = s.y + s.h - y.float / k - f.h
      objcSend(void, win, "setFrame:display:", f, true)
      true
    else:
      if kind != "x11": return false
      let move = xcall("XMoveWindow", proc (d: pointer; w: culong; x, y: cint): cint {.cdecl.})
      let size = xcall("XResizeWindow", proc (d: pointer; w: culong; ww, hh: cuint): cint {.cdecl.})
      let flush = xcall("XFlush", proc (d: pointer): cint {.cdecl.})
      if move == nil or size == nil or flush == nil: return false
      if w >= 0: discard size(a, cast[culong](b), cuint(max(1, w)), cuint(max(1, h)))
      if x >= 0: discard move(a, cast[culong](b), cint(x), cint(y))
      discard flush(a)
      true

proc desktopBlur(on: bool; corner: int): bool =
  ## (a desktop: the system blurs what is behind the window -- Windows 10 and 11, macOS, KDE's
  ## KWin on X11; 0.99.12: Wayland, through the driver -- ext-background-effect-v1, KWin's own
  ## protocol --; false elsewhere)
  when androidApp or defined(ios) or defined(js) or defined(wasm): discard (on, corner)
  else:
    if windowRelays.setBlurBehind != nil:
      # shortcut: the blur is all of the window, its corners not cut (a region is rectangles); upgrade
      # if a compositor blurs past the app's rounded corners
      return windowRelays.setBlurBehind(on)
    if windowRelays.nativeWindow == nil: return false
    let (kind, a, b) = windowRelays.nativeWindow()
    when defined(windows):
      if kind != "win32": return false
      if setComposition == nil:
        let user = loadLib("user32.dll")
        if user != nil: setComposition = cast[typeof(setComposition)](user.symAddr("SetWindowCompositionAttribute"))
      if setComposition == nil: return false
      # (the accent the system's own glass asks: 3 blurs behind; acrylic, 4, lags behind a
      # layered window as it is moved)
      var accent = Accent(state: if on: 3 else: 0)
      var data = Composition(attribute: 19, data: addr accent, size: uint(sizeof(accent)))
      if setComposition(b, addr data) == 0: return false
      var r: WinBox
      discard GetClientRect(b, addr r)
      let c = int32(corner * pxScale * 2)
      # shortcut: the window cut to a rounded rectangle, its edge not smoothed (a layered window has
      # no DWM rounding); upgrade if a hard edge shows round the app's own smooth one
      discard SetWindowRgn(b, if on and c > 0: CreateRoundRectRgn(0, 0, r.right + 1, r.bottom + 1, c, c)
                              else: nil, 1)
      true
    elif defined(macosx):
      if kind != "cocoa" or a == nil: return false
      let view = cast[ObjcId](a)
      if fxView != nil:
        objcSend(void, fxView, "removeFromSuperview")
        objcSend(void, fxView, "release")
        fxView = nil
      if not on: return true
      let cls = objcClass("NSVisualEffectView")
      let frame = objcSend(ObjcId, view, "superview")
      let win = objcSend(ObjcId, view, "window")
      if cls == nil or frame == nil or win == nil: return false
      fxView = objcSend(ObjcId, objcSend(ObjcId, cls, "alloc"), "initWithFrame:",
                        objcSend(NsBox, view, "frame"))
      objcSend(void, fxView, "setAutoresizingMask:", 18)  # (its width and height the window's)
      objcSend(void, fxView, "setBlendingMode:", 0)       # (what is behind the window)
      objcSend(void, fxView, "setMaterial:", 6)           # (a popover's: light or dark as the system)
      objcSend(void, fxView, "setState:", 1)              # (blurred whether the app is in front or not)
      if corner > 0:
        objcSend(void, fxView, "setWantsLayer:", true)
        let layer = objcSend(ObjcId, fxView, "layer")
        objcSend(void, layer, "setCornerRadius:",
                 float(corner * pxScale) / max(1.0, objcSend(float, win, "backingScaleFactor")))
        objcSend(void, layer, "setMasksToBounds:", true)
      # (under the app's view, in the window's frame: the app's clear pixels show it)
      objcSend(void, frame, "addSubview:positioned:relativeTo:", fxView, -1, view)
      true
    else:
      if kind != "x11": return false
      let intern = xcall("XInternAtom", proc (d: pointer; n: cstring; only: cint): culong {.cdecl.})
      let root = xcall("XDefaultRootWindow", proc (d: pointer): culong {.cdecl.})
      let props = xcall("XListProperties", proc (d: pointer; w: culong; n: ptr cint):
                          ptr UncheckedArray[culong] {.cdecl.})
      let free = xcall("XFree", proc (p: pointer): cint {.cdecl.})
      let change = xcall("XChangeProperty", proc (d: pointer; w, prop, kind: culong; format, mode: cint;
                           data: pointer; n: cint): cint {.cdecl.})
      let delete = xcall("XDeleteProperty", proc (d: pointer; w, prop: culong): cint {.cdecl.})
      let flush = xcall("XFlush", proc (d: pointer): cint {.cdecl.})
      if intern == nil or root == nil or props == nil or free == nil or change == nil or
         delete == nil or flush == nil: return false
      let atom = intern(a, "_KDE_NET_WM_BLUR_BEHIND_REGION", 1)
      if atom == 0: return false
      # (KWin's blur tells it is there by the property on the root window)
      var n: cint
      let list = props(a, root(a), addr n)
      var there = false
      for i in 0 ..< int(n):
        if list[i] == atom: there = true
      if list != nil: discard free(list)
      if not there: return false
      # (CARDINAL, no rectangle in it: all of the window)
      if on: discard change(a, cast[culong](b), atom, 6, 32, 0, nil, 0)
      else: discard delete(a, cast[culong](b), atom)
      discard flush(a)
      true

proc shownPart(w, h: int) =
  ## (Android: the floating window shows the top left `w` x `h` design pixels of its picture --
  ## the system's pixels asked of it --: only that part drawn, `frameShown`)
  when androidApp:
    let s = systemCall("float.px", $w & "\t" & $h).split('\t')
    frameShown = Rect()
    if s.len == 2:
      try: frameShown = rect(0, 0, parseInt(s[0]), parseInt(s[1]))
      except ValueError: discard
  else: discard (w, h)

var
  gpuBefore = gmAuto            ## (how frames were drawn before the window was made clear)
  clearOn = false
  floatOn = false
  floatAsked: tuple[w, h, roomW, roomH: int]
  floatClear = true               # (it floated clear: `showFloating` the same)
  zonesSent = ""
  dragFrom = -1                 ## (a desktop's floating window: the press that moves it)

proc setTransparentWindow*(on = true): bool =
  ## The window clear where the app draws nothing -- what is behind it (the desktop, the apps
  ## under a floating window) shows through --, and see-through as much as what it draws has
  ## alpha: a pane of frosted glass over the desktop, a clock in a ring. What the app paints
  ## is solid as painted; the window's color is not drawn behind it. True when the system can:
  ## Android, Wayland, Windows and macOS at any time; on Linux X11 a compositor must run, and
  ## the window is asked for so as it opens (call it before `openApp`). A frosted surface in it
  ## blurs only the app's own pixels: the glass material shows what is behind tinted, not
  ## blurred (Android 12 and later, Windows, macOS and KDE can blur it: `setFloatingBlur`).
  if on == clearOn: return true
  when not androidApp and not defined(ios):
    # (a desktop's clear window is drawn by the CPU, its alpha kept as it draws: a desktop's GL
    # surface has none)
    if on:
      gpuBefore = gpuMode()
      setGpuMode(gmCpu)
  var ok = windowRelays.setTransparent != nil and windowRelays.setTransparent(on)
  when not androidApp and not defined(ios):
    if not on or not ok: setGpuMode(gpuBefore)
  when androidApp:
    if ok and not floatOn: discard systemCall("float.clear", if on: "1" else: "0")
  if not ok and on: return false
  clearOn = on
  transparentFrame = on
  clearGround = on
  invalidate()
  true

proc transparentWindow*(): bool = clearOn
  ## The window is clear where the app draws nothing (`setTransparentWindow`).

proc setWindowAbove*(on = true): bool =
  ## The window kept above the other apps' windows (true), or among them again. False where the
  ## system does not let a window ask (Wayland).
  windowRelays.setAbove != nil and windowRelays.setAbove(on)

proc canFloat*(): bool =
  ## The app may float its window over the other apps: on Android the user allowed it ("Display
  ## over other apps": `askToFloat`); elsewhere when the system keeps a window above others.
  when androidApp: systemCall("float.can", "") == "1"
  else: windowRelays.setAbove != nil

proc askToFloat*() =
  ## Android: opens the system's page where the user lets the app display over other apps.
  when androidApp: discard systemCall("float.ask", "")

proc setFloatingWindow*(on: bool; w = 0; h = 0; roomW = 0; roomH = 0; clear = true;
                        toFront = true): bool =
  ## The app's window floats over the other apps (true), or is the usual one again (false):
  ## kept above them, without the system's frame and the kit's (`setBareWindow`), and clear
  ## where the app draws nothing (`clear`, `setTransparentWindow`). A press beside the app's
  ## controls drags it (where it is is kept); a tap there is the app's. On Android a window
  ## over the other apps, `w` x `h` design pixels, its picture `roomW` x `roomH` (the most it
  ## will grow to: `setFloatingSize`), the app's activity behind the others; the user allows it
  ## once (`canFloat`, `askToFloat`). On a desktop the window keeps its size (open it at the
  ## size you want). True when it floats. Turned off, `toFront` brings the app's own window
  ## forward; false leaves it behind the others, the app running on (`hideFloating`).
  if on == floatOn: return true
  when androidApp:
    if on:
      if systemCall("float.can", "") != "1": return false
      let s = systemCall("float.show", [$w, $h, $max(roomW, w), $max(roomH, h),
                                        if clear: "1" else: "0", "-1", "-1"].join("\t"))
      if s != "1": return false
      floatAsked = (w, h, max(roomW, w), max(roomH, h))
      floatClear = clear
      # (floating first: the clear window is the floating one's own surface -- the activity's
      # is left as it is, not made anew under a frame on the GPU)
      floatOn = true
      setBareWindow(true)
      if clear: discard setTransparentWindow(true)
      shownPart(w, h)
    else:
      discard systemCall("float.hide", if toFront: "1" else: "0")
      if clearOn: discard setTransparentWindow(false)
      setBareWindow(false)
      zonesSent = ""
      frameShown = Rect()
    floatOn = on
    invalidate()
    true
  else:
    if on:
      if clear: discard setTransparentWindow(true)
      setClassicFrame(true)            # (no system frame...)
      setBareWindow(true)              # (... and none of the kit's)
      discard setWindowAbove(true)
    else:
      discard setWindowAbove(false)
      setBareWindow(false)
      setClassicFrame(false)
      if clearOn: discard setTransparentWindow(false)
      if not toFront: minimizeApp()
    floatOn = on
    invalidate()
    true

proc floatingWindow*(): bool = floatOn
  ## The app's window floats over the other apps now (`setFloatingWindow`).

var floatHidden: bool

proc hideFloating*() =
  ## The floating window gone for now, the app running on behind the other apps -- its sound,
  ## its service, what it keeps --, none of its windows brought forward: a widget's close box
  ## (`showFloating` brings it back as it was). 0.87.
  if not floatOn: return
  floatHidden = true
  discard setFloatingWindow(false, toFront = false)

proc showFloating*(): bool {.discardable.} =
  ## The floating window back as `hideFloating` left it, its size and its place. True when it
  ## floats.
  if floatOn: return true
  floatHidden = false
  when androidApp:
    setFloatingWindow(true, floatAsked.w, floatAsked.h, floatAsked.roomW, floatAsked.roomH,
                      clear = floatClear)
  else:
    setFloatingWindow(true)

proc floatingHidden*(): bool = floatHidden and not floatOn
  ## The floating window is hidden for now (`hideFloating`): nothing of the app is on screen.

type FloatingClose* = enum
  ## (0.99.15) What the floating window's close box does (`floatingClose`).
  fcQuit   ## the app ends, as any window's close does
  fcHide   ## the window goes for now (`hideFloating`), the app runs on: a widget's

var floatingClose* = fcQuit
  ## (0.99.15) What the close box of the floating window does: `fcHide` hides it and the app runs
  ## on (its sound, its service) -- `showFloating` brings it back; `fcQuit` (the default) ends the
  ## app. The phone's Back is the app's to take, as ever (`backPressed`).

endFrameHooks.add proc () {.nimcall.} =
  if floatOn and floatingClose == fcHide and closeRequested() and not backPressed():
    cancelClose()
    hideFloating()

var screenAsked: tuple[at: int; on: bool] = (-100_000, true)

proc floatSeen(): bool =
  ## (nothing of a floating app can be seen: its window hidden, or -- Android -- the screen dark;
  ## asked of the system once a second at most)
  if floatHidden and not floatOn: return false
  when androidApp:
    if floatOn:
      let now = getTicks()
      if now - screenAsked.at >= 1000:
        screenAsked = (now, systemCall("hardware.screenOn", "") != "0")
      return screenAsked.on
  true

holdFrameHooks.add proc (): bool {.nimcall.} = not floatSeen()

proc setFloatingSize*(w, h: int) =
  ## Android: the floating window `w` x `h` design pixels now (at most its picture's
  ## `roomW` x `roomH`): only the window changes -- its picture keeps its size, so nothing is
  ## shown stretched while the app draws the new size (a drawer opening under a pill). The app
  ## draws in all of its picture; the window shows its top left. Windows, macOS and X11
  ## (0.99.11): the app's window that size, floating or not, its top left kept.
  when androidApp:
    if floatOn:
      discard systemCall("float.size", $w & "\t" & $h)
      shownPart(w, h)
  else:
    discard desktopMove(-1, -1, w * max(1, pxScale), h * max(1, pxScale))

var blurOn = false

proc setFloatingBlur*(radius: int; corner = 0): bool {.discardable.} =
  ## What is behind the floating window blurred by the system, within the window's rectangle
  ## rounded `corner` design pixels -- glass over the other apps, where the clear window shows
  ## them tinted, not blurred. Android 12 and later: `radius` design pixels; ask it before
  ## `setFloatingWindow` (the window is then made as one the system blurs behind), and once it
  ## floats so a new radius and corner apply at once. Windows 10 and 11, macOS and KDE on X11
  ## (0.99.11): the system's own blur, at once, on the app's window (clear: `setTransparentWindow`);
  ## `radius` only turns it on, the system picks how much (KDE: no `corner`). Wayland (0.99.12):
  ## the compositor's, through ext-background-effect-v1 -- newer KWin, Mutter, niri -- or KWin's
  ## own protocol, all of the window (no `corner`). 0: no blur. True where the system blurs it
  ## (Android: the user or a battery saver may have turned it off: `floatingBlurred`); false
  ## elsewhere (GNOME on X11, a Wayland compositor with neither, iOS, the web). 0.87.
  when androidApp: systemCall("float.blur", $radius & "\t" & $corner) == "1"
  else:
    result = desktopBlur(radius > 0, corner)
    blurOn = result and radius > 0

proc floatingBlurred*(): bool =
  ## The system blurs what is behind the floating window now (`setFloatingBlur`).
  when androidApp: floatOn and systemCall("float.blurs", "") == "1"
  else: blurOn

proc setFloatOnly*(on = true) =
  ## Android: the app floats only (true) -- opened again from its icon, it stays a floating
  ## window and its activity goes behind again. An APK made with `retroapk --float-only` has an
  ## activity no one sees from the start.
  when androidApp: discard systemCall("float.pin", if on: "1" else: "0")

proc moveFloatingWindow*(x, y: int) =
  ## Android: the floating window to `x`, `y` (the screen's pixels, its top left corner).
  ## Windows, macOS and X11 (0.99.11): the app's window, floating or not, on its screen
  ## (`floatingPlace` tells where it is).
  when androidApp:
    if floatOn: discard systemCall("float.moveTo", $x & "\t" & $y)
  else:
    discard desktopMove(x, y, -1, -1)

when androidApp:
  var
    placeLock: Lock
    placeNow: tuple[x, y, screenW, screenH: int]    # (guarded by placeLock)
    placeKnown, placeAsking, placeMoved: Atomic[bool]
  initLock(placeLock)

  proc readPlace(): tuple[x, y, screenW, screenH: int] =
    let s = systemCall("float.place", "").split('\t')
    if s.len == 4:
      try: result = (parseInt(s[0]), parseInt(s[1]), parseInt(s[2]), parseInt(s[3]))
      except ValueError: discard

  proc askPlace() =
    ## (the place asked of the system on the kit's thread for such calls -- a frame that moves it
    ## had a frame woken by it, `placePoll`)
    if placeAsking.exchange(true): return
    offFrame("system: floatingPlace", proc () {.gcsafe.} =
      {.cast(gcsafe).}:
        let p = readPlace()
        withLock placeLock:
          if p != placeNow:
            placeNow = p
            placeMoved.store(true)
        placeAsking.store(false))

  proc placePoll(): bool {.nimcall.} = placeMoved.exchange(false)
    ## (the window was dragged: a frame for the app to see where -- asked while it floats)

proc floatingPlace*(): tuple[x, y, screenW, screenH: int] =
  ## (0.99.10) Android: where the floating window is on the screen -- its top left, the screen's
  ## pixels -- and the screen's size, its pixels, all of it (the system's bars too): a picture of
  ## the screen drawn under the window where it is, `wallpaperPicture` frosted under a pane. All 0
  ## while it does not float. Windows, macOS and X11 (0.99.11): the app's window, floating or
  ## not, on its screen (the top left of what the app draws); all 0 on Wayland.
  ##
  ## (0.99.15, Android) A read: the place the kit knows, asked again of the system off the frame
  ## (`retroui/offframe`) -- a window dragged wakes a frame with its new place --; only the first
  ## call waits for the answer. Cheap to call each frame.
  when androidApp:
    if not floatOn:
      placeKnown.store(false)
      return
    if not placeKnown.load:
      let p = readPlace()
      withLock placeLock: placeNow = p
      placeKnown.store(true)
      return p
    askPlace()
    withLock placeLock: result = placeNow
  else: desktopPlace()

proc floatingEnd() =
  ## (a frame ends: Android -- where the app's controls are, for the floating window's own
  ## touches to tell a control from a drag; a desktop -- a press beside them moves the window)
  when androidApp:
    # (0.99.15: while it floats and its place is read, a drag of it wakes a frame)
    let want = floatOn and placeKnown.load
    let i = idlePollers.find(placePoll)
    if want and i < 0: idlePollers.add placePoll
    elif not want and i >= 0: idlePollers.delete(i)
  if not floatOn: return
  when androidApp:
    var z = ""
    let s = max(1, pxScale)
    for r in controlPlaces():
      if z.len > 0: z.add ';'
      z.add $(r.x * s) & "," & $(r.y * s) & "," & $(r.w * s) & "," & $(r.h * s)
    if z != zonesSent:
      zonesSent = z
      discard systemCall("float.zones", z)
  else:
    if ui.pressed and not finger():
      var onControl = false
      for r in controlPlaces():
        if r.contains(point(ui.mx, ui.my)):
          onControl = true
          break
      if not onControl and ui.active == 0: discard startWindowMove()

endFrameHooks.add floatingEnd

# ---- (0.99.29) a tap beside the controls -----------------------------------------------------------

var
  tapArmed = false              # (a press beside the controls while it floats: a tap, or a drag)
  tapFrom: tuple[x, y: int]     # (... where the window was then: a desktop's)
  tapAt = point(-1, -1)         # (the last tap's place, and its frame)
  tapFrame = -1

proc floatingTapPress() {.nimcall.} =
  ## (a frame ends: a press no control took -- beside them -- while it floats: a tap, or a drag)
  if floatOn and ui.pressed and ui.active == 0:
    tapArmed = true
    when not androidApp:
      let p = desktopPlace()
      tapFrom = (p.x, p.y)

proc floatingTapRelease() {.nimcall.} =
  ## (a frame begins: the armed press let go with the window where it was -- on Android a drag
  ## never comes to the app, only a tap --: a tap, for the app's code of this frame)
  if not ui.released: return
  if tapArmed and floatOn:
    var still = true
    when not androidApp:
      let p = desktopPlace()
      still = abs(p.x - tapFrom.x) + abs(p.y - tapFrom.y) < 6
    if still:
      tapAt = point(ui.mx, ui.my)
      tapFrame = ui.frameNo
  tapArmed = false

endFrameHooks.add floatingTapPress
beginFrameHooks.add floatingTapRelease

proc floatingTap*(r: Rect): bool =
  ## (0.99.29) A tap in `r` beside the app's controls while the window floats -- told from a
  ## drag, which moves the window and is no tap --: the player's cover or body pressed. True in
  ## the frame of the release.
  tapFrame == ui.frameNo and r.contains(tapAt)
