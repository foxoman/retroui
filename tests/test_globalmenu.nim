## The global menu on Linux: the app's menu bar served as `com.canonical.dbusmenu` on a session
## bus of the test's own and handed to a stand-in for the desktop's registrar (on a thread); the
## menus as a panel reads them, the bar gone from the window while the registrar holds them, a
## click from the panel run as a click in the window, the menus' changes told, and the bar back
## in the window when the registrar goes. Skipped without dbus-daemon.

import std/[os, strutils, atomics]
import retroui
import retroui/globalmenu
import retroui/uirelays/dbus
import harness

when not defined(linux):
  echo "test_globalmenu: Linux only"
  quit 0

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

block nodes:
  check shortcutParts("Ctrl+Shift+S") == @["Control", "Shift", "s"], "a shortcut: dbusmenu's parts"
  check shortcutParts("F5") == @["F5"] and shortcutParts("Del") == @["Delete"],
        "...a key by its name"
  check shortcutParts("Ctrl++") == @[] or shortcutParts("Ctrl+=") == @["Control", "equal"],
        "...a sign by its key's name"
  check shortcutParts("Hyper+Q").len == 0, "...one a menu can't show: none"
  let n = globalMenuNodes([(@["File", "\x01"], "", true, false),
                           (@["File", "-"], "", false, false),
                           (@["File", "New"], "Ctrl+N", true, false),
                           (@["File", "-"], "", false, false),
                           (@["File", "-"], "", false, false),
                           (@["File", "Recent", "\x01"], "", true, false),
                           (@["File", "Recent", "a_b.txt"], "", true, false),
                           (@["File", "Exit"], "", false, true),
                           (@["File", "-"], "", false, false),
                           (@["View", "\x01"], "", true, false)])
  check n[0].kids.len == 2 and n[n[0].kids[0]].label == "File" and n[n[0].kids[1]].label == "View",
        "the menus under the root"
  let file = n[n[0].kids[0]]
  check file.kids.len == 4 and not n[file.kids[0]].separator and n[file.kids[1]].separator and
        n[file.kids[2]].submenu and n[file.kids[3]].label == "Exit",
        "a menu's lines: none at its ends, one for two together (" & $file.kids.len & ")"
  check n[n[file.kids[2]].kids[0]].label == "a__b.txt", "an underscore doubled (dbusmenu's '_')"
  check n[file.kids[3]].checked and not n[file.kids[3]].enabled, "checked and grayed items"

if findExe("dbus-daemon").len == 0:
  echo "test_globalmenu: skipped the bus (no dbus-daemon)"
  quit 0

let addrFile = getTempDir() / "retro-gmenu-bus-" & $getCurrentProcessId()
doAssert execShellCmd("dbus-daemon --session --fork --print-pid=4 --print-address=3 3>" &
                      quoteShell(addrFile) & " 4>" & quoteShell(addrFile & ".pid") &
                      " >/dev/null 2>&1 </dev/null") == 0
putEnv("DBUS_SESSION_BUS_ADDRESS", readFile(addrFile).strip.splitLines[0])

# the desktop's registrar: the menus register with it
var regUp, stop, gone: Atomic[bool]
var regSender: array[64, char]
proc registrar() {.thread.} =
  let bus = sessionBus()
  var w: DBusWriter
  w.str("com.canonical.AppMenu.Registrar")
  w.u32(4)
  discard bus.callWait("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                       "RequestName", "su", w.buf)
  regUp.store(true)
  while not stop.load and not gone.load:
    for m in bus.receive():
      if m.kind == dkMethodCall and m.member == "RegisterWindow":
        var r = m.reader()
        discard r.u32()
        if r.str() == "/MenuBar":
          for i, c in m.sender:
            if i < regSender.high: regSender[i] = c
        bus.reply(m)
    sleep(5)
  bus.close()                  # (the registrar goes: its name with it)
var th: Thread[void]
createThread(th, registrar)
while not regUp.load: sleep(5)

proc registeredBy(): string =
  for c in regSender:
    if c == '\0': break
    result.add c

fakeDriver()
globalMenuBar = true           # (the harness keeps the bar in the window: not here)
var news = 0
var bigger = false
var more = false
view = proc () =
  menubar:
    menu "&File":
      if menuItem("&New", "Ctrl+N"): inc news
      menuSeparator()
      if menuItem("E&xit"): discard
    menu "&View":
      if menuItem("&Bigger", checked = bigger): bigger = not bigger
      if more:
        if menuItem("&Smaller"): discard
startApp("globalmenu", W, H)
for _ in 0 ..< 500:
  run(1)
  if globalMenuActive() and registeredBy().len > 0: break
  sleep(10)
check globalMenuActive() and registeredBy().len > 0, "the menus handed to the registrar"
run(2)

let panel = sessionBus()
let app = registeredBy()
var told = 0                   # (LayoutUpdated signals the panel had)
block watch:
  var w: DBusWriter
  w.str("type='signal',interface='com.canonical.dbusmenu',member='LayoutUpdated'")
  discard panel.callWait("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                         "AddMatch", "s", w.buf)

proc takeSignals(ms: seq[DBusMsg]; serial: uint32): DBusMsg =
  for m in ms:
    if m.kind == dkSignal and m.member == "LayoutUpdated": inc told
    elif serial != 0 and m.replySerial == serial: result = m

proc ask(member, sig: string; body = ""): DBusMsg =
  ## (a call to the app's menus, answered in its next frames)
  let serial = panel.call(app, "/MenuBar", "com.canonical.dbusmenu", member, sig, body)
  for _ in 0 ..< 100:
    run(1)
    result = takeSignals(panel.receive(), serial)
    if result.kind != dkInvalid: return
    sleep(5)

proc layout(): DBusMsg =
  var w: DBusWriter
  w.i32(0)
  w.i32(-1)
  let a = w.beginArray(4)
  w.endArray(a)
  ask("GetLayout", "iias", w.buf)

proc items(r: var DBusReader; into: var seq[(int32, string)]) =
  ## (a (ia{sv}av) read: each item's id and label, depth first)
  r.align(8)
  let id = r.i32()
  var label = ""
  let n = r.length()
  r.align(8)
  let stop = r.pos + n
  while r.pos < stop and not r.bad:
    r.align(8)
    let key = r.str()
    let v = r.variant()
    if key == "label": label = v.text
  into.add (id, label)
  let k = r.length()
  let kidsEnd = r.pos + k
  while r.pos < kidsEnd and not r.bad:
    doAssert r.sig() == "(ia{sv}av)"
    r.items(into)

proc idOf(body, label: string): int32 =
  ## (the id of the item labelled `label` in a layout's body)
  var r = DBusReader(data: body)
  discard r.u32()
  var all: seq[(int32, string)]
  r.items(all)
  doAssert not r.bad
  for (id, l) in all:
    if l == label: return id
  doAssert false, label & " not in " & $all

block served:
  let r = layout()
  check r.kind == dkMethodReturn, "the layout served (" & r.errorName & ")"
  check "File" in r.body and "View" in r.body and "New" in r.body and "Exit" in r.body,
        "...the menus and their items"
  check "separator" in r.body and "Control" in r.body and "checkmark" notin r.body,
        "...a line, a shortcut, no check mark unchecked"

block click:
  var e: DBusWriter
  e.i32(idOf(layout().body, "New"))
  e.str("clicked")
  e.variantInt(0)
  e.u32(0)
  discard ask("Event", "isvu", e.buf)
  run(2)
  check news == 1, "a click from the panel: the item chosen, as in the window (" & $news & ")"

block changes:
  var e: DBusWriter
  e.i32(idOf(layout().body, "Bigger"))
  let before = told
  e.str("clicked")
  e.variantInt(0)
  e.u32(0)
  discard ask("Event", "isvu", e.buf)
  for _ in 0 ..< 50:
    run(1)
    discard takeSignals(panel.receive(), 0)
    if told > before: break
    sleep(5)
  check bigger and told > before, "a change in the menus: the panel told"
  check "checkmark" in layout().body, "...the item checked now"
  more = true
  run(3)
  check "Smaller" in layout().body, "...an item added"

block registrarGone:
  gone.store(true)
  joinThread(th)
  for _ in 0 ..< 200:
    run(1)
    if not globalMenuActive(): break
    sleep(10)
  check not globalMenuActive(), "the registrar gone: the bar back in the window"

block off:
  globalMenuBar = false
  run(2)
  check not globalMenuActive(), "globalMenuBar = false: the bar in the window"

panel.close()
discard execShellCmd("kill " & readFile(addrFile & ".pid").strip & " 2>/dev/null")
removeFile(addrFile)
removeFile(addrFile & ".pid")
echo "test_globalmenu: ", passed, " passed"
