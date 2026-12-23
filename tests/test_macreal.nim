## A Mac's own menu bar and appearance, on a Mac (0.99.34, docs/apple-audit.md's "not tried here"):
## the app's window opened by the Cocoa driver, its menus put in the system's menu bar -- About first
## in the app's menu, the app's Options there as "Settings…" with Command-comma, File's Exit left out
## -- and the app turning dark and light again as the Mac does (`defaults write -g
## AppleInterfaceStyle Dark`). Elsewhere it says so and passes.
##
##   nim c -r tests/test_macreal.nim        (macOS, in a session with a screen: CI's macOS runner)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

when not (defined(macosx) and not defined(ios)):
  echo "macreal: a Mac's alone -- not checked here"
else:
  import retroui
  import std/[os, osproc, strutils, times]
  import retroui/[native, imaging]
  import retroui/uirelays/screen

  var passed = 0
  template check(cond: bool; what: string) =
    doAssert cond, what
    inc passed
    echo "  ok   ", what

  proc titleOf(item: ObjcId): string = toNim(objcSend(ObjcId, item, "title"))

  proc menuTitles(menu: ObjcId): seq[string] =
    for i in 0 ..< objcSend(int, menu, "numberOfItems"):
      result.add titleOf(objcSend(ObjcId, menu, "itemAtIndex:", i))

  var stayed = false
  proc frames(secs: float) =
    let until = epochTime() + secs
    while epochTime() < until:
      if not beginFrame(): break
      menubar:
        menu "&File":
          discard menuItem("&New")
          menuSeparator()
          discard menuItem("E&xit")
        menu "&Tools":
          discard menuItem("&Options...")
        menu "&Help":
          discard menuItem("&About Mac Check")
      label "The Mac's menu bar and its appearance"
      discard checkbox("Stayed", stayed)
      # (0.99.37: frames all along -- an app at rest waits for input, and the one frame after a
      # minute's wait read the dark Mac but the loop ended before it was drawn so: CI's failure since
      # 0.99.35. `defaults write` tells no running app; the kit reads the appearance at most every 5 s)
      wakeIn(100)
      endFrame()
      # (0.99.38: what `app` does after each frame -- the colors following the system's light or
      # dark. The loop of its own never asked: the Mac made dark stayed light, CI's failure since
      # this test came, 0.99.34)
      appFrameDone()

  discard execCmd("defaults delete -g AppleInterfaceStyle > /dev/null 2>&1")
  startApp("Mac Check", 360, 200)
  frames(3)
  let bar = objcSend(ObjcId, objcSend(ObjcId, objcClass("NSApplication"), "sharedApplication"), "mainMenu")
  check bar != nil, "the app's menus in the system's menu bar"
  let appMenu = objcSend(ObjcId, objcSend(ObjcId, bar, "itemAtIndex:", 0), "submenu")
  let appItems = menuTitles(appMenu)
  echo "  (the app's menu: ", appItems.join(" | "), ")"
  check appItems.len > 0 and appItems[0].startsWith("About"), "About first in the app's menu"
  var settings = -1
  for i, t in appItems:
    if t.startsWith("Settings"): settings = i
  check settings > 0, "the app's Options in the app's menu as Settings"
  if settings > 0:
    let key = toNim(objcSend(ObjcId, objcSend(ObjcId, appMenu, "itemAtIndex:", settings), "keyEquivalent"))
    check key == ",", "... with Command-comma"
  var fileItems: seq[string]
  for i in 1 ..< objcSend(int, bar, "numberOfItems"):
    let it = objcSend(ObjcId, bar, "itemAtIndex:", i)
    if titleOf(it) == "File": fileItems = menuTitles(objcSend(ObjcId, it, "submenu"))
  echo "  (File: ", fileItems.join(" | "), ")"
  check fileItems.len > 0 and "Exit" notin fileItems.join(" "), "File's Exit left out: the app's menu has Quit"
  # (the Mac's appearance changed while the app runs: it follows within the 5 seconds it asks in)
  let light = lookSchemes(uiLook).light
  let dark = lookSchemes(uiLook).dark
  check ui.theme == light, "the Mac light: the look's light scheme"
  # (0.99.35: the Mac put back light whatever happens -- left dark, the next steps' pictures were all
  # drawn dark: "The same pixels as the reference" 99 % off)
  try:
    discard execCmd("defaults write -g AppleInterfaceStyle Dark")
    frames(7)
    check ui.theme == dark, "the Mac made dark while the app runs: the look's dark scheme"
  finally:
    discard execCmd("defaults delete -g AppleInterfaceStyle > /dev/null 2>&1")
  frames(7)
  check ui.theme == light, "... and light again"
  # (0.99.37) what the screen shows of the window is the frame drawn, the right way up and in its
  # colors -- by drawRect:, or with RETRO_MAC_IOSURFACE=1 by the IOSurfaces' layer. The picture of
  # the window is the system's (screencapture): checked where it showed drawRect:'s frame right
  # (the run without the IOSurfaces leaves a mark), else said only.
  block:
    let until = epochTime() + 1.5
    while epochTime() < until:
      if not beginFrame(): break
      fill(rect(0, 0, 180, 100), color(220, 0, 0))
      fill(rect(180, 0, 180, 100), color(0, 200, 0))
      fill(rect(0, 100, 180, 100), color(0, 0, 220))
      fill(rect(180, 100, 180, 100), color(240, 240, 240))
      wakeIn(50)
      endFrame()
    let surfaces = getEnv("RETRO_MAC_IOSURFACE") == "1"
    let how = if surfaces: "the IOSurfaces' layer" else: "drawRect:"
    let mark = getTempDir() / "retro-macreal-screen-ok"
    let png = getTempDir() / "retro-macreal-window.png"
    removeFile(png)
    let win = objcSend(ObjcId, cast[ObjcId](windowRelays.nativeWindow().a), "window")
    let num = objcSend(int, win, "windowNumber")
    if execCmd("screencapture -x -o -l" & $num & " " & quoteShell(png)) != 0 or not fileExists(png):
      echo "  (what the screen shows not checked: no picture of the window here)"
    else:
      let shot = decodePng(readFile(png))
      let sc = shot.w / 360
      let top = float(shot.h) - 200 * sc        # (the content at the bottom: the title bar above it)
      proc at(x, y: int): (int, int, int) =
        let p = shot.px[clamp(int(top + float(y) * sc), 0, shot.h - 1) * shot.w + clamp(int(float(x) * sc), 0, shot.w - 1)]
        (int((p shr 16) and 255), int((p shr 8) and 255), int(p and 255))
      let (r1, g1, b1) = at(90, 50)
      let (r2, g2, b2) = at(270, 50)
      let (r3, g3, b3) = at(90, 150)
      let (r4, g4, b4) = at(270, 150)
      let right = r1 > 150 and g1 < 90 and b1 < 90 and g2 > 140 and r2 < 90 and b2 < 90 and
                  b3 > 150 and r3 < 90 and g3 < 90 and min([r4, g4, b4]) > 180
      let said = "the window on the screen shows the frame drawn by " & how & ", the right way up in its colors (" &
                 $[(r1, g1, b1), (r2, g2, b2), (r3, g3, b3), (r4, g4, b4)] & ")"
      if not surfaces and right: writeFile(mark, "")
      if not surfaces and not right:
        echo "::warning::not as drawn on the screen with drawRect: -- the picture of the window not trusted here: ", said
      elif surfaces and not fileExists(mark):
        echo "  (", said, ": not checked -- drawRect:'s was not seen right first)"
      else:
        check right, said
  # (0.99.47) the app's own bar as the title bar: the content as high as the window, its three
  # buttons the Mac's own, over it, in the bar's middle; and the title bar back
  block:
    let win = objcSend(ObjcId, cast[ObjcId](windowRelays.nativeWindow().a), "window")
    let hWas = ui.h
    setUnifiedTitleBar(true)
    frames(1.5)
    check unifiedTitleBar() and ui.h > hWas, "a unified title bar: the content up to the window's top (" &
      $hWas & " to " & $ui.h & ")"
    check ui.titleL >= 60 and ui.titleR == 0, "room on the bar for the Mac's own buttons (" & $ui.titleL & ")"
    check objcSend(bool, win, "titlebarAppearsTransparent"), "the title bar clear"
    check objcSend(ObjcId, win, "standardWindowButton:", 0) != nil, "its close button there"
    setUnifiedTitleBar(false)
    frames(1.5)
    check ui.h == hWas and not objcSend(bool, win, "titlebarAppearsTransparent"), "and the title bar back"
  stopApp()
  echo "macreal: ", passed, " checks passed"
