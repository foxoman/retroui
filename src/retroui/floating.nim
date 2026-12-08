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
## - `setFloatingBlur`: Android 12 and later, what is behind the floating window blurred by the
##   system, within a rounded rectangle: glass over the other apps (elsewhere they show through
##   the clear window tinted).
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
when androidApp: import std/strutils
when androidApp: from uirelays/input import getTicks
import core, gfx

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
  ## blurred (on Android 12 and later a floating window can ask the system to blur it:
  ## `setFloatingBlur`).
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
  ## draws in all of its picture; the window shows its top left.
  when androidApp:
    if floatOn:
      discard systemCall("float.size", $w & "\t" & $h)
      shownPart(w, h)

proc setFloatingBlur*(radius: int; corner = 0): bool {.discardable.} =
  ## Android 12 and later: what is behind the floating window blurred by the system, `radius`
  ## design pixels, within the window's rectangle rounded `corner` -- glass over the other
  ## apps, where the clear window shows them tinted, not blurred. True where the system blurs
  ## windows (the user or a battery saver may have turned it off: `floatingBlurred`). Ask it
  ## before `setFloatingWindow`: the window is then made as one the system blurs behind; once
  ## it floats so, a new radius and corner apply at once (0: no blur). Elsewhere false. 0.87.
  when androidApp: systemCall("float.blur", $radius & "\t" & $corner) == "1"
  else:
    discard (radius, corner)
    false

proc floatingBlurred*(): bool =
  ## The system blurs what is behind the floating window now (`setFloatingBlur`).
  when androidApp: floatOn and systemCall("float.blurs", "") == "1"
  else: false

proc setFloatOnly*(on = true) =
  ## Android: the app floats only (true) -- opened again from its icon, it stays a floating
  ## window and its activity goes behind again. An APK made with `retroapk --float-only` has an
  ## activity no one sees from the start.
  when androidApp: discard systemCall("float.pin", if on: "1" else: "0")

proc moveFloatingWindow*(x, y: int) =
  ## Android: the floating window to `x`, `y` (the screen's pixels, its top left corner).
  when androidApp:
    if floatOn: discard systemCall("float.moveTo", $x & "\t" & $y)

proc floatingPlace*(): tuple[x, y, screenW, screenH: int] =
  ## (0.99.10) Android: where the floating window is on the screen -- its top left, the screen's
  ## pixels -- and the screen's size, its pixels, all of it (the system's bars too): a picture of
  ## the screen drawn under the window where it is, `wallpaperPicture` frosted under a pane. All 0
  ## while it does not float, and on a desktop.
  when androidApp:
    if floatOn:
      let s = systemCall("float.place", "").split('\t')
      if s.len == 4:
        try: return (parseInt(s[0]), parseInt(s[1]), parseInt(s[2]), parseInt(s[3]))
        except ValueError: discard

proc floatingEnd() =
  ## (a frame ends: Android -- where the app's controls are, for the floating window's own
  ## touches to tell a control from a drag; a desktop -- a press beside them moves the window)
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
