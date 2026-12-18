## A Mac's own menu bar and appearance, on a Mac (0.99.34, docs/apple-audit.md's "not tried here"):
## the app's window opened by the Cocoa driver, its menus put in the system's menu bar -- About first
## in the app's menu, the app's Options there as "Settings…" with Command-comma, File's Exit left out
## -- and the app turning dark and light again as the Mac does (`defaults write -g
## AppleInterfaceStyle Dark`). Elsewhere it says so and passes.
##
##   nim c -r tests/test_macreal.nim        (macOS, in a session with a screen: CI's macOS runner)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import retroui

when not (defined(macosx) and not defined(ios)):
  echo "macreal: a Mac's alone -- not checked here"
else:
  import std/[os, osproc, strutils, times]
  import retroui/native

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
      endFrame()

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
  stopApp()
  echo "macreal: ", passed, " checks passed"
