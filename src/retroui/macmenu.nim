## A Mac app's menus in the system's menu bar at the top of the screen, as Mac apps have them:
## the app's `menubar` is walked each frame (not drawn: the window has no bar of its own) and
## the system's built from it -- its menus and submenus, lines, check marks, grayed items, key
## equivalents (Ctrl+S as Command-S) -- between the app's own menu and Window. Choosing one is
## as a click on it in the window. `macMenuBar = false` keeps the bar in the window. Nothing on
## other systems.
##
## Where a Mac app has them (0.95): the app's About item (Help's "About Retro Report") first in
## the app's own menu, and its Options, Settings or Preferences under it as "Settings…" with
## Command-comma; File's Exit left out -- the app's menu has Quit, Command-Q --, with the line
## that came before it. `macRoleOf` says which items move.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/strutils

var macMenuBar* = true
  ## On a Mac, the menu bar's menus in the system's menu bar (false: in the window, as elsewhere).

type MacRole* = enum
  ## Where a menu's item goes on a Mac (`macRoleOf`).
  mrNone      ## where the app put it
  mrAbout     ## first in the app's own menu
  mrSettings  ## the app's menu, "Settings…", Command-comma
  mrQuit      ## left out: the app's menu has Quit

proc macRoleOf*(label: string): MacRole =
  ## A menu item's place on a Mac by its words -- "&About Retro Report", "&Options...",
  ## "Settings", "Preferences", "E&xit", "Quit" -- as the app wrote them, whatever the system
  ## (0.95).
  var s = ""
  var i = 0
  while i < label.len:
    if label[i] == '&' and i + 1 < label.len and label[i + 1] notin {'&', ' '}: inc i; continue
    s.add label[i]
    inc i
  while s.len > 0 and s[^1] in {'.', ' '}: s.setLen(s.len - 1)
  if s.endsWith("…"): s.setLen(s.len - "…".len)
  let low = s.toLowerAscii
  if low == "exit" or low == "quit" or low.startsWith("quit "): mrQuit
  elif low == "about" or low.startsWith("about "): mrAbout
  elif low in ["options", "settings", "preferences"]: mrSettings
  else: mrNone

when defined(macosx) and not defined(ios):
  import std/hashes
  import core, widgets, commandhud, native

  var
    built: Hash = Hash(-1)
    paths: seq[seq[string]]         # (each item's path, by its tag)
    inserted: seq[ObjcId]           # (the menu bar's items made: taken out before the next)
    insertedApp: seq[ObjcId]        # (... and the app menu's: About, Settings, their line)
    target: ObjcId

  proc onPick(self: ObjcId; cmd: ObjcSel; sender: ObjcId) {.cdecl.} =
    let tag = objcSend(int, sender, "tag")
    if tag >= 0 and tag < paths.len: pickMenuCommand(paths[tag])

  proc objc_allocateClassPair(super: pointer; name: cstring; extra: int): pointer {.importc, cdecl.}
  proc objc_registerClassPair(cls: pointer) {.importc, cdecl.}
  proc class_addMethod(cls, name, imp: pointer; types: cstring): bool {.importc, cdecl.}

  proc app(): ObjcId = objcSend(ObjcId, objcClass("NSApplication"), "sharedApplication")

  proc keyOf(keys: string): tuple[key: string; mods: uint] =
    ## ("Ctrl+Shift+S": "s" with Command and Shift; keys a menu can't show: none)
    if keys.len == 0: return
    let parts = keys.split('+')
    let k = parts[^1].strip
    for p in parts[0 ..< parts.high]:
      case p.strip.toLowerAscii
      of "ctrl", "cmd", "command": result.mods = result.mods or (1'u shl 20)
      of "shift": result.mods = result.mods or (1'u shl 17)
      of "alt", "option": result.mods = result.mods or (1'u shl 19)
      else: discard
    if k.len == 1: result.key = k.toLowerAscii
    if result.key.len == 0: result.mods = 0     # (Del, F5...: not shown on the menu)

  proc nsMenu(title: string): ObjcId =
    result = objcSend(ObjcId, objcSend(ObjcId, objcClass("NSMenu"), "alloc"), "initWithTitle:", nsString(title))
    objcSend(void, result, "setAutoenablesItems:", false)

  proc nsTitle(label: string): string =
    ## (Windows' "&" before the access key left out; "..." as the one character)
    var s = splitMnemonic(label).text
    if s.endsWith("..."): s = s[0 ..< s.len - 3] & "…"
    s

  proc build() =
    var h: Hash = 0
    for c in menuWalked:
      h = h !& hash(c.path) !& hash(c.keys) !& hash(c.enabled) !& hash(c.checked)
    h = !$h
    if h == built: return
    built = h
    autoreleasePool:
      let main = objcSend(ObjcId, app(), "mainMenu")
      if main == nil: return
      if target == nil:
        var cls = cast[pointer](objcClass("RetroMenuTarget"))
        if cls == nil:
          cls = objc_allocateClassPair(cast[pointer](objcClass("NSObject")), "RetroMenuTarget", 0)
          discard class_addMethod(cls, cast[pointer](sel("pick:")), cast[pointer](onPick), "v@:@")
          objc_registerClassPair(cls)
        target = objcSend(ObjcId, objcSend(ObjcId, cast[ObjcId](cls), "alloc"), "init")
      for it in inserted: objcSend(void, main, "removeItem:", it)
      inserted.setLen(0)
      let appMenu = objcSend(ObjcId, objcSend(ObjcId, main, "itemAtIndex:", 0), "submenu")
      if appMenu != nil:
        for it in insertedApp: objcSend(void, appMenu, "removeItem:", it)
      insertedApp.setLen(0)
      var appAt = 0                   # (where the next of the app menu's own goes)
      paths.setLen(0)
      proc tidy(m: ObjcId) =
        # (a menu's lines at its ends, or two together, left out: an item moved took its place)
        if m == nil: return
        var i = objcSend(int, m, "numberOfItems") - 1
        var prevSep = true
        var k = 0
        while k <= i:
          let it = objcSend(ObjcId, m, "itemAtIndex:", k)
          let sep = objcSend(bool, it, "isSeparatorItem")
          if sep and prevSep:
            objcSend(void, m, "removeItemAtIndex:", k)
            dec i
            continue
          prevSep = sep
          inc k
        let n = objcSend(int, m, "numberOfItems")
        if n > 0 and objcSend(bool, objcSend(ObjcId, m, "itemAtIndex:", n - 1), "isSeparatorItem"):
          objcSend(void, m, "removeItemAtIndex:", n - 1)
      var stack: seq[ObjcId]          # (the menu open at each depth)
      var at = 1                      # (after the app's own menu)
      for c in menuWalked:
        if c.path.len == 0: continue
        let last = c.path[^1]
        if last == "\x01":
          # (a menu or a submenu starts: its title, at depth path.len - 1)
          let depth = c.path.len - 1
          for m in stack[max(0, depth - 1) .. ^1]: tidy(m)
          stack.setLen(max(0, depth - 1))
          let m = nsMenu(nsTitle(c.path[^2]))
          let item = objcSend(ObjcId, objcSend(ObjcId, objcClass("NSMenuItem"), "alloc"),
                              "initWithTitle:action:keyEquivalent:", nsString(nsTitle(c.path[^2])), nil, nsString(""))
          objcSend(void, item, "setSubmenu:", m)
          if depth == 1:
            objcSend(void, main, "insertItem:atIndex:", item, at)
            inc at
            inserted.add item
          elif stack.len > 0:
            objcSend(void, stack[^1], "addItem:", item)
          stack.add m
        elif last == "-":
          let depth = c.path.len - 1
          if depth >= 1 and depth <= stack.len:
            objcSend(void, stack[depth - 1], "addItem:", objcSend(ObjcId, objcClass("NSMenuItem"), "separatorItem"))
        else:
          let depth = c.path.len - 1
          if depth < 1 or depth > stack.len: continue
          let role = if depth == 1 and appMenu != nil: macRoleOf(last) else: mrNone
          if role == mrQuit: continue           # (the app menu's Quit is it)
          var (key, mods) = keyOf(c.keys)
          var title = nsTitle(last)
          if role == mrSettings:
            (key, mods) = (",", 1'u shl 20)     # (Command-comma, every Mac app's)
            title = "Settings…"
          let item = objcSend(ObjcId, objcSend(ObjcId, objcClass("NSMenuItem"), "alloc"),
                              "initWithTitle:action:keyEquivalent:", nsString(title), sel("pick:"),
                              nsString(key))
          if key.len > 0: objcSend(void, item, "setKeyEquivalentModifierMask:", mods)
          objcSend(void, item, "setTarget:", target)
          objcSend(void, item, "setTag:", paths.len)
          objcSend(void, item, "setEnabled:", c.enabled)
          if c.checked: objcSend(void, item, "setState:", 1)
          if role in {mrAbout, mrSettings}:
            # (in the app's own menu, before Hide: About first, Settings after it, one line under
            # them)
            objcSend(void, appMenu, "insertItem:atIndex:", item, if role == mrAbout: 0 else: appAt)
            insertedApp.add item
            if appAt == 0:
              let sep = objcSend(ObjcId, objcClass("NSMenuItem"), "separatorItem")
              objcSend(void, appMenu, "insertItem:atIndex:", sep, 1)
              insertedApp.add sep
            inc appAt
          else:
            objcSend(void, stack[depth - 1], "addItem:", item)
          paths.add c.path
      for m in stack: tidy(m)

  proc systemBarUp(): bool {.nimcall.} =
    macMenuBar and (try: objcSend(ObjcId, app(), "mainMenu") != nil except CatchableError: false)

  menuBarElsewhere = systemBarUp
  menuMirror = build
