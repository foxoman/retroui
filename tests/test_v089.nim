## What 0.89 adds and fixes: links opened only for the schemes that are safe (or the app's own),
## an archive's link that points out of the folder left out, temporary folders of the user's
## alone; the driver -- a modal dialog's control found before the one behind it, Ctrl let go
## after a shortcut, a drag, a control scrolled out of view scrolled to first --; a tooltip that
## names a hand-drawn control for screen readers, a label that no longer names a tab strip, the
## question of `inputBox` naming its box; the navigation rail; smooth (squircle) corners; and a
## connection's error told from IPv4, not from IPv6's "address family not supported".

import std/[os, json, strutils, posix]
import retroui
import retroui/[driveclient, zip, netconn]
import retroui/uirelays/[input, services, coords]
import harness

fakeDriver()
startApp("v089", W, H)

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

# ---- links: only the safe schemes, and the app's own -----------------------------------------------

block:
  check linkIsSafe("https://example.com/a?b=c") and linkIsSafe("http://x.test") and
        linkIsSafe("mailto:a@b.test") and linkIsSafe("tel:+968123") and linkIsSafe("geo:23.5,58.4"),
        "web, mail, phone and map links are safe"
  check not linkIsSafe("javascript:alert(1)") and not linkIsSafe("  JaVa\tscript:x") and
        not linkIsSafe("file:///etc/passwd") and not linkIsSafe("ms-msdt:/id x") and
        not linkIsSafe("\\\\server\\share") and not linkIsSafe("//evil.test/x") and
        not linkIsSafe("vbscript:x") and not linkIsSafe("data:text/html,<b>"),
        "script, file, a share, a protocol handler of the system's: refused"
  check not linkIsSafe("") and not linkIsSafe("no scheme here"), "no scheme: refused"
  check not openLink("javascript:alert(1)"), "openLink refuses what is not safe"
  trustedSchemes.add "retromail"
  check linkIsSafe("retromail:compose?to=a@b.test"), "an app's own scheme, once trusted"
  trustedSchemes.setLen(0)

# ---- an archive's link out of the folder is left out --------------------------------------------------

let root = getTempDir() / ("retro-v089-" & $getCurrentProcessId())
removeDir(root)
createDir(root / "dest" / "inside")
createDir(root / "outside")
block:
  check staysInside(root / "dest", root / "dest" / "a" / "b.txt"), "a file in the folder stays inside"
  check not staysInside(root / "dest", root / "dest" / ".." / "outside" / "x.txt"),
        "a path out of it with .. does not"
  when defined(posix):
    createSymlink(root / "outside", root / "dest" / "link")
    check not staysInside(root / "dest", root / "dest" / "link" / "x.txt"),
          "a path through a link to outside does not"
    check not staysInside(root / "dest", root / "dest" / "link"), "nor the link itself"
    check staysInside(root / "dest", root / "dest" / "inside" / "y.txt"), "a real folder inside does"

# ---- temporary folders of the user's alone ----------------------------------------------------------

when defined(posix):
  block:
    let d = privateTempDir("retro-v089-tmp")
    var st: Stat
    check lstat(cstring(d), st) == 0 and S_ISDIR(st.st_mode) and (int(st.st_mode) and 0o077) == 0 and
          st.st_uid == getuid(), "a private temporary folder: the user's, 0700"
    check privateTempDir("retro-v089-tmp") == d, "the same one asked again"
    # (one made by someone else first -- here a link in its place -- is not used)
    let name = "retro-v089-link"
    let want = getTempDir() / (name & "-" & $getuid())
    removeFile(want)
    removeDir(want)
    createSymlink(root / "outside", want)
    let other = privateTempDir(name)
    check other != want and dirExists(other), "a link where it would be: another folder taken"
    removeFile(want)
    removeDir(other)
    removeDir(d)

# ---- a connection's error from IPv4 ------------------------------------------------------------------

block:
  var why = ""
  try: discard netOpen("127.0.0.1", 1, false, 3)
  except CatchableError as e: why = e.msg
  check "refused" in why.toLowerAscii and "family" notin why.toLowerAscii,
        "nothing on the port: \"" & why & "\""

# ---- the driver ---------------------------------------------------------------------------------------

var dialogOpen = false
var dialogNext, backNext = 0
var ctrlClicks, plainClicks = 0
var dragFrom, dragTo = point(-1, -1)
var tipClicks = 0
var tall = 0
var railSel = 0
var askOpen = false
var answer = "first"
view = proc () =
  row:
    if button("Next >"): inc backNext
    if button("Open"): dialogOpen = true
    if button("Ask"): askOpen = true
  # (a plain click, and one with Ctrl: Ctrl let go after a shortcut makes the next click plain)
  let pr = place(120, 30)
  fill(pr, ui.theme.face)
  let h = interact(idOf("clickme"), pr)
  tooltip("Click me (K)\nA control of the app's own, drawn by hand")
  if h.clicked:
    if CtrlPressed in ui.mods: inc ctrlClicks else: inc plainClicks
  # (a canvas: where a drag began and ended)
  let cr = place(300, 100)
  fill(cr, color(240, 240, 240))
  let cid = idOf("canvas")
  let ch = interact(cid, cr, focusable = false)
  if ch.down and ui.pressed: dragFrom = point(ui.mx, ui.my)
  if ui.active == cid and ui.mouseDown: dragTo = point(ui.mx, ui.my)
  # (a tall list in a pane: its last button scrolled out of view)
  row([260, 100]):
    beginScroll(120, "tall")
    for i in 0 ..< 40:
      if button("Row " & $i): tall = i
    endScroll()
    col:
      label "Places:"
      navRail(["Home", "Search", "Settings"], railSel, [nfHome, nfSearch, nfCog], badges = ["", "2", ""])
  if dialogOpen:
    if beginDialog(dialogOpen, "Wizard", 300):
      if button("Next >"): inc dialogNext
      endDialog()
  if askOpen and inputBox(askOpen, "Rename", "New name:", answer) != 0: discard

run(2)
let port = startDriver(0)
run(2)
let app = driveConnect(port)
proc ask(words: varargs[string]): JsonNode =
  result = app.ask(request(@words), timeoutMs = 10000, idle = proc () = run())

block:
  discard ask("click", "Open", "--role", "button")
  discard ask("click", "Next >", "--role", "button")
  check dialogNext == 1 and backNext == 0, "a modal dialog's \"Next >\" found before the one behind it"
  discard ask("key", "escape")
  run(2)

block:
  discard ask("key", "ctrl+a")
  discard ask("click", "Click me", "--role", "button")
  check plainClicks == 1 and ctrlClicks == 0, "after Ctrl+A, a click is a plain click (Ctrl let go)"

block:
  let r = ask("find", "Click me")
  check r{"ok"}.getBool and r{"node"}{"role"}.getStr == "button" and
        "drawn by hand" in r{"node"}{"help"}.getStr,
        "a hand-drawn control named by its tooltip's first line, the tooltip its help"
  let b = ask("find", "Open", "--role", "button")
  check b{"ok"}.getBool and b{"node"}{"help"}.getStr == "", "a button without a tooltip: no help"

block:
  let c = ask("find", "Click me")
  let x0 = c{"node"}{"x"}.getInt
  let y0 = c{"node"}{"y"}.getInt + 60        # (the canvas under it)
  discard app.ask(%*{"cmd": "drag", "x": x0 + 20, "y": y0, "toX": x0 + 200, "toY": y0 + 40, "steps": 8},
                  timeoutMs = 10000, idle = proc () = run())
  check dragFrom.x >= 0 and dragTo.x - dragFrom.x >= 150 and dragTo.y - dragFrom.y >= 30,
        "a drag: pressed, moved a frame at a time, let go (" & $dragFrom & " to " & $dragTo & ")"

block:
  let r = ask("click", "Row 39", "--role", "button")
  check r{"ok"}.getBool and tall == 39, "a button scrolled out of view: scrolled to, then clicked"

block:
  let r = ask("find", "", "--role", "tabList")
  check r{"ok"}.getBool and r{"node"}{"name"}.getStr == "",
        "a tab strip is not named by the label before it"
  discard ask("click", "Settings", "--role", "tab")
  check railSel == 2, "the rail's item chosen by its name"
  let s = ask("find", "Search", "--role", "tab")
  check s{"node"}{"value"}.getStr == "2", "its badge read as the item's value"

block:
  discard ask("click", "Ask", "--role", "button")
  let r = ask("find", "New name:", "--role", "textField")
  check r{"ok"}.getBool and r{"node"}{"value"}.getStr == "first", "inputBox's box named by its question"
  discard ask("key", "escape")

app.close()

# ---- smooth corners --------------------------------------------------------------------------------

block:
  var shots: array[2, seq[uint32]]
  for k, smooth in [false, true]:
    let sm = smooth
    view = proc () =
      fill(rect(0, 0, 200, 200), color(255, 255, 255))
      roundRect(rect(20, 20, 160, 120), 40, color(0, 0, 0), smooth = sm)
    ui.redraw = true
    run(3)
    shots[k] = pixels
  proc at(b: seq[uint32]; x, y: int): uint32 = b[y * W + x] and 0xFFFFFF'u32
  # (near a corner, inside a circle's arc of 40 but outside a squircle's: the squircle fuller there)
  var diff = 0
  for y in 20 ..< 60:
    for x in 20 ..< 60:
      if shots[0].at(x, y) != shots[1].at(x, y): inc diff
  check diff > 20, "a squircle's corner is not a circle's (" & $diff & " pixels)"
  check shots[0].at(100, 80) == shots[1].at(100, 80) and shots[0].at(100, 80) == 0,
        "... the middle the same"

removeDir(root)
echo "v089 ok (", passed, " checks)"
