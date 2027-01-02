## The app's menus in the desktop's global menu on Linux and the BSDs, as Qt, GTK 3 and Electron
## apps give theirs: where a panel shows the menus of the window in front -- KDE's, Xfce's and
## MATE's appmenu, Budgie's, a Wayland panel through a registrar -- the menu bar is walked each
## frame (not drawn: the window has no bar of its own) and served over the session bus as
## `com.canonical.dbusmenu` at /MenuBar, handed to the panel with
## `com.canonical.AppMenu.Registrar`'s `RegisterWindow`. Its menus and submenus, lines, check
## marks, grayed items and shortcuts go with it; choosing one is as a click on it in the window.
##
## Nothing changes where no registrar runs: the registration fails and the bar stays in the
## window. When the registrar goes (the panel quit), the bar comes back; when one starts, the
## menus go to it. The registrar is never started for the app (no auto-start). `globalMenuBar =
## false` keeps the bar in the window.
##
## The window the menus belong to: the X11 window on X11; the program's process id on Wayland,
## which has no window ids to give -- a Wayland panel pairs the registration with the window by
## the process that made both.
##
## The D-Bus is the kit's own (`uirelays/dbus`): nothing to link, nothing to load.

import std/[strutils, os]

var globalMenuBar* = true
  ## On Linux and the BSDs, the menu bar's menus in the desktop's global menu where it has one
  ## (false: always in the window).

type GlobalMenuNode* = object
  ## A menu item as the panel sees it (`globalMenuNodes`): its id is its index.
  label*: string          ## without the '&' (a '_' before the access key, dbusmenu's way)
  shortcut*: seq[string]  ## dbusmenu's parts: "Control", "Shift", "Alt", "Super", then the key
  separator*, submenu*, enabled*, checked*: bool
  path*: seq[string]      ## the item's menus and label, as `menuWalked` has it
  kids*: seq[int32]

proc shortcutParts*(keys: string): seq[string] =
  ## A menu item's shortcut as the kit writes it ("Ctrl+Shift+S", "F5", "Del") as dbusmenu's
  ## parts (["Control", "Shift", "s"]); none for what a menu can't show.
  if keys.len == 0: return
  let parts = keys.split('+')
  for p in parts[0 ..< parts.high]:
    case p.strip.toLowerAscii
    of "ctrl", "control", "cmd", "command": result.add "Control"
    of "shift": result.add "Shift"
    of "alt", "option": result.add "Alt"
    of "win", "super", "meta": result.add "Super"
    else: return @[]
  let k = parts[^1].strip
  let key =
    if k.len == 1: (if k[0] in Letters: $k[0].toLowerAscii else: k)
    else:
      case k.toLowerAscii
      of "del", "delete": "Delete"
      of "ins", "insert": "Insert"
      of "enter", "return": "Return"
      of "esc", "escape": "Escape"
      of "tab": "Tab"
      of "space": "space"
      of "backspace": "BackSpace"
      of "home": "Home"
      of "end": "End"
      of "pgup", "pageup": "Page_Up"
      of "pgdn", "pagedown": "Page_Down"
      of "up": "Up"
      of "down": "Down"
      of "left": "Left"
      of "right": "Right"
      else:
        if k.len in 2..3 and k[0] in {'F', 'f'} and k[1 .. ^1].allCharsInSet(Digits): "F" & k[1 .. ^1]
        else: ""
  if key.len == 0: return @[]
  result.add case key
    of "+": "plus"
    of "-": "minus"
    of "=": "equal"
    of ",": "comma"
    of ".": "period"
    of "/": "slash"
    else: key

proc globalMenuNodes*(walked: openArray[tuple[path: seq[string]; keys: string;
                                              enabled, checked: bool]]): seq[GlobalMenuNode] =
  ## The menus the walk found (`menuWalked`) as the panel's items: the root first (id 0), then
  ## each menu, line and item, depth first. The lines at a menu's ends, or two together, are left
  ## out (an item the app hid took its place).
  result.add GlobalMenuNode(submenu: true, enabled: true)
  var stack = @[0'i32]                   # (the menu open at each depth: the root at 0)
  proc add(nodes: var seq[GlobalMenuNode]; parent: int32; n: GlobalMenuNode): int32 =
    result = int32(nodes.len)
    nodes.add n
    nodes[parent].kids.add result
  for c in walked:
    if c.path.len < 2: continue         # (a top-level item with no menu: not a menu bar's)
    let last = c.path[^1]
    let depth = c.path.len - 1          # (1: in a top menu)
    if last == "\x01":
      # (a menu starts: its title at path[^2], at depth path.len - 2)
      let at = depth - 1
      if at >= stack.len: continue
      stack.setLen(at + 1)
      let label = c.path[^2].replace("_", "__")
      stack.add result.add(stack[at], GlobalMenuNode(label: label, submenu: true, enabled: true,
                                                     path: c.path[0 ..< c.path.high]))
    elif depth < stack.len:
      stack.setLen(depth + 1)
      let parent = stack[depth]
      if last == "-":
        let kids = result[parent].kids
        if kids.len > 0 and not result[kids[^1]].separator:
          discard result.add(parent, GlobalMenuNode(separator: true, enabled: true))
      else:
        discard result.add(parent, GlobalMenuNode(label: last.replace("_", "__"),
          shortcut: shortcutParts(c.keys), enabled: c.enabled, checked: c.checked, path: c.path))
  for n in result.mitems:
    while n.kids.len > 0 and result[n.kids[^1]].separator: n.kids.setLen(n.kids.len - 1)

when (defined(linux) or defined(bsd)) and not defined(android) and not defined(wasm) and
     not defined(retroTiny):
  import core, widgets, commandhud
  import uirelays/[dbus, input]
  when not defined(wayland):
    import uirelays/drivers/x11_driver

  const
    MenuPath = "/MenuBar"
    MenuIface = "com.canonical.dbusmenu"
    RegName = "com.canonical.AppMenu.Registrar"
    RegPath = "/com/canonical/AppMenu/Registrar"
    PropsIface = "org.freedesktop.DBus.Properties"
    BusName = "org.freedesktop.DBus"

  var
    bus: DBusConn
    tried = false                   # (the session bus looked for: once)
    active = false                  # (a registrar holds the menus)
    regSerial = 0'u32               # (RegisterWindow's call, its answer awaited)
    regWindow = 0'u32
    nodes = @[GlobalMenuNode(submenu: true, enabled: true)]
    revision = 1'u32

  proc globalMenuActive*(): bool =
    ## A registrar holds the menus: the desktop's global menu shows them, the window no bar.
    active and globalMenuBar

  proc windowId(): uint32 =
    when not defined(wayland):
      let x = x11Window()
      if x != 0: return uint32(x)
    uint32(getCurrentProcessId())

  proc registerWindow() =
    ## (the menus handed to the registrar, if one runs: never started for us)
    if bus == nil: return
    regWindow = windowId()
    var w: DBusWriter
    w.u32(regWindow)
    w.str(MenuPath)                 # (an object path: written as a string is)
    var m = DBusMsg(kind: dkMethodCall, dest: RegName, path: RegPath, iface: RegName,
                    member: "RegisterWindow", sig: "uo", body: w.buf, flags: 0x2'u8)  # (no auto-start)
    regSerial = bus.send(m)

  proc props(w: var DBusWriter; n: GlobalMenuNode; id: int) =
    let a = w.beginArray(8)
    if id == 0 or n.submenu:
      w.struct(); w.str("children-display"); w.variantStr("submenu")
    if n.separator:
      w.struct(); w.str("type"); w.variantStr("separator")
    elif id != 0:
      w.struct(); w.str("label"); w.variantStr(n.label)
      if not n.enabled: (w.struct(); w.str("enabled"); w.variantBool(false))
      if n.checked:
        w.struct(); w.str("toggle-type"); w.variantStr("checkmark")
        w.struct(); w.str("toggle-state"); w.variantInt(1)
      if n.shortcut.len > 0:
        w.struct(); w.str("shortcut"); w.sig("aas")
        let outer = w.beginArray(4)
        let inner = w.beginArray(4)
        for p in n.shortcut: w.str(p)
        w.endArray(inner)
        w.endArray(outer)
    w.endArray(a)

  proc item(w: var DBusWriter; id: int; depth: int) =
    ## (a (ia{sv}av): the item, its properties, its children to `depth`, -1 all)
    w.struct()
    w.i32(int32(id))
    w.props(nodes[id], id)
    let kids = w.beginArray(1)
    if depth != 0:
      for k in nodes[id].kids:
        w.sig("(ia{sv}av)")
        w.item(int(k), depth - 1)
    w.endArray(kids)

  proc clicked(id: int32): bool =
    ## (a click on item `id`: chosen in the next frame, as a click in the window)
    if id > 0 and id < nodes.len and not nodes[id].submenu and not nodes[id].separator and
       nodes[id].enabled:
      pickMenuCommand(nodes[id].path)
      result = true

  proc handle(m: DBusMsg): bool =
    ## (a message answered; true: the app wants a frame)
    case m.kind
    of dkMethodReturn, dkError:
      if regSerial != 0 and m.replySerial == regSerial:
        regSerial = 0
        let was = active
        active = m.kind == dkMethodReturn
        result = active != was
    of dkSignal:
      if m.iface == BusName and m.member == "NameOwnerChanged":
        var r = m.reader()
        let name = r.str()
        discard r.str()
        let owner = r.str()
        if name == RegName:
          if owner.len > 0: registerWindow()           # (a registrar came: the menus to it)
          elif active: (active = false; result = true)  # (it went: the bar back in the window)
    of dkMethodCall:
      if m.path != MenuPath:
        if m.member == "Introspect":
          var w: DBusWriter
          w.str("<node><node name=\"MenuBar\"/></node>")
          bus.reply(m, "s", w.buf)
        else: bus.replyError(m, "org.freedesktop.DBus.Error.UnknownObject", m.path)
        return
      var r = m.reader()
      var w: DBusWriter
      case m.member
      of "GetLayout":
        var parent = r.i32()
        let depth = r.i32()
        if parent < 0 or parent >= nodes.len: parent = 0
        w.u32(revision)
        w.item(int(parent), int(depth))
        bus.reply(m, "u(ia{sv}av)", w.buf)
      of "GetGroupProperties":
        var ids: seq[int32]
        let n = r.length()
        let stop = r.pos + n
        while r.pos < stop and not r.bad: ids.add r.i32()
        if ids.len == 0:
          for i in 0 ..< nodes.len: ids.add int32(i)
        let a = w.beginArray(8)
        for id in ids:
          if id >= 0 and id < nodes.len:
            w.struct()
            w.i32(id)
            w.props(nodes[id], int(id))
        w.endArray(a)
        bus.reply(m, "a(ia{sv})", w.buf)
      of "GetProperty":
        let id = r.i32()
        let name = r.str()
        if id >= 0 and id < nodes.len and name == "label" and id > 0:
          w.variantStr(nodes[id].label)
          bus.reply(m, "v", w.buf)
        else: bus.replyError(m, "org.freedesktop.DBus.Error.InvalidArgs", name)
      of "Event":
        let id = r.i32()
        let ev = r.str()
        bus.reply(m)
        if ev == "clicked": result = clicked(id)
      of "EventGroup":
        let n = r.length()
        r.align(8)
        let stop = r.pos + n
        while r.pos < stop and not r.bad:
          r.align(8)
          let id = r.i32()
          let ev = r.str()
          r.skip("v")
          discard r.u32()
          if ev == "clicked" and clicked(id): result = true
        let a = w.beginArray(4)
        w.endArray(a)
        bus.reply(m, "ai", w.buf)
      of "AboutToShow":
        w.boolean(false)
        bus.reply(m, "b", w.buf)
      of "AboutToShowGroup":
        var a = w.beginArray(4)
        w.endArray(a)
        a = w.beginArray(4)
        w.endArray(a)
        bus.reply(m, "aiai", w.buf)
      of "Get", "GetAll":
        let iface = r.str()
        let name = if m.member == "Get": r.str() else: ""
        if iface != MenuIface and iface.len > 0:
          bus.replyError(m, "org.freedesktop.DBus.Error.UnknownInterface", iface)
        elif m.member == "Get":
          case name
          of "Version": (w.variantU32(3); bus.reply(m, "v", w.buf))
          of "Status": (w.variantStr("normal"); bus.reply(m, "v", w.buf))
          of "TextDirection": (w.variantStr("ltr"); bus.reply(m, "v", w.buf))
          else: bus.replyError(m, "org.freedesktop.DBus.Error.UnknownProperty", name)
        else:
          let a = w.beginArray(8)
          w.struct(); w.str("Version"); w.variantU32(3)
          w.struct(); w.str("Status"); w.variantStr("normal")
          w.struct(); w.str("TextDirection"); w.variantStr("ltr")
          w.endArray(a)
          bus.reply(m, "a{sv}", w.buf)
      of "Introspect":
        w.str("<node><interface name=\"" & MenuIface & "\"/><interface name=\"" & PropsIface &
              "\"/></node>")
        bus.reply(m, "s", w.buf)
      else:
        bus.replyError(m, "org.freedesktop.DBus.Error.UnknownMethod", m.member)
    else: discard

  proc busFds(): seq[cint] {.nimcall, gcsafe.} =
    {.cast(gcsafe).}:
      if bus != nil and bus.fd >= 0: result.add bus.fd

  proc busReady(): bool {.nimcall, gcsafe.} =
    {.cast(gcsafe).}:
      if bus == nil: return false
      for m in bus.receive():
        if handle(m): result = true
      if bus.fd < 0:                # (the bus went: the bar back in the window)
        bus = nil
        if active: (active = false; result = true)
      if result: ui.redraw = true

  proc start() =
    ## (the session bus joined, the registrar's comings and goings watched, the menus handed to
    ## it: once, at the first menu bar)
    tried = true
    if getEnv("DBUS_SESSION_BUS_ADDRESS").len == 0 and getEnv("XDG_RUNTIME_DIR").len == 0: return
    bus = sessionBus()
    if bus == nil: return
    var w: DBusWriter
    w.str("type='signal',sender='" & BusName & "',interface='" & BusName &
          "',member='NameOwnerChanged',arg0='" & RegName & "'")
    bus.call(BusName, "/org/freedesktop/DBus", BusName, "AddMatch", "s", w.buf, noReply = true)
    addWaitSource(busFds, busReady)
    registerWindow()

  proc systemBarUp(): bool {.nimcall.} =
    if not globalMenuBar or headlessFrames: return false    # (a picture with no window: its own bar)
    if not tried: start()
    discard busReady()              # (the panel's clicks taken before this frame's menus)
    active

  proc mirror() {.nimcall.} =
    ## (the menus walked this frame as the panel's items: the panel told when they changed)
    let fresh = globalMenuNodes(menuWalked)
    if fresh == nodes: return
    nodes = fresh
    inc revision
    if bus != nil:
      var w: DBusWriter
      w.u32(revision)
      w.i32(0)
      bus.signal(MenuPath, MenuIface, "LayoutUpdated", "ui", w.buf)

  menuBarElsewhere = systemBarUp
  menuMirror = mirror
