## What 0.87 adds and fixes: the state written as the app ends (not after), pictures on styled
## buttons, `onMaterial` with any color, a floating window hidden and back, frames held while
## nothing is seen, `ui.dt`, round and faster turned pictures, a marquee, the glass material over
## a flat color without a blur, the light material white, the Matte look gone (its names Glass's),
## schemes kept by name, three new schemes, the tree and the grid in the newer looks, a phone's menus, the curve of a
## path dragged by itself, and the system's new parts: the hardware, the desktop's shell, the
## user's own data (on Linux: GNOME's and Thunderbird's contacts and calendars); a width point that
## leans, gradients in layer effects and on letters; a clear window drawn by the CPU in one pass,
## its alpha as two passes over black and white make it.

import std/[os, math, times, strutils, tables]
import retroui
import retroui/[floating, mediasession, hardware, shell, personal, photo, photopaint, photoshapes, photostyles,
                textengine, canvas2d, inspect, db, textfold, digest, files, filewidgets]
import retroui/uirelays/[screen, input, coords]
import harness

fakeDriver()
openApp("v087", W, H)

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

proc luma(p: uint32): int =
  (int((p shr 16) and 255) * 3 + int((p shr 8) and 255) * 6 + int(p and 255)) div 10

# ---- seconds since the last frame ----------------------------------------------------------------

block:
  view = proc () = label "x"
  run(3)
  check ui.dt >= 0 and ui.dt <= 0.25, "ui.dt: seconds since the last frame, at most a quarter: " & $ui.dt

# ---- a picture on a styled button takes the style's ink ------------------------------------------

block:
  var r: Rect
  let st = ControlStyle(face: paint(color(20, 160, 60)), ink: color(250, 250, 250), radius: 999)
  view = proc () =
    styled(buttonStyle, st):
      r = rect(20, 20, 60, 40)
      discard buttonAt("pic", r, "Play", glyphPic(nfPlay, 1.4), look = blIconOnly)
  run(3)
  var green, white = 0
  for y in r.y ..< r.y + r.h:
    for x in r.x ..< r.x + r.w:
      let p = px(x, y)
      let (rr, g, b) = (int((p shr 16) and 255), int((p shr 8) and 255), int(p and 255))
      if g > 140 and rr < 60 and b < 90: inc green
      if rr > 220 and g > 220 and b > 220: inc white
  check green > r.w * r.h div 3, "buttonAt with a picture: the style's face (" & $green & ")"
  check white > 10, "and its picture in the style's ink (" & $white & " white pixels)"

# ---- onMaterial with any color, not only a variable named accent ---------------------------------

block:
  type Pl = object
    tint: Color
  let pl = Pl(tint: color(255, 90, 30))
  var seen: Color
  view = proc () =
    onMaterial(pl.tint):
      seen = ui.theme.accent
  run(2)
  check seen == pl.tint, "onMaterial(pl.tint): the controls' accent, any expression"

# ---- a floating window hidden for now, and back; no timed frames meanwhile ---------------------

block:
  windowRelays.setAbove = proc (on: bool): bool = true
  check setFloatingWindow(true, clear = false) and floatingWindow(), "floating"
  hideFloating()
  check not floatingWindow() and floatingHidden(), "hidden: the app runs on, nothing shown"
  check framesHeld(), "and the kit runs no timed frames while nothing can be seen"
  check showFloating() and floatingWindow() and not floatingHidden(), "shown again as it was"
  check not framesHeld(), "frames again"
  discard setFloatingWindow(false)

# ---- a round picture, turned; turned pictures not smooth ------------------------------------------

block:
  var pic = newBitmap(64, 64)
  for i in 0 ..< pic.px.len: pic.px[i] = 0xFFD02020'u32
  changed(pic)
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    drawBitmapRound(pic, 100.0, 100.0, 40.0, angle = 0.3)
    drawBitmapTurned(pic, 300.0, 100.0, 80.0, 80.0, 0.5, smooth = false)
  run(2)
  check luma(px(100, 100)) < 120 and luma(px(100, 57)) > 240 and luma(px(132, 132)) > 240,
        "drawBitmapRound: a disc -- red in its middle, the square's corners not drawn"
  check luma(px(300, 100)) < 120, "a turned picture, nearest pixels: drawn"

# ---- a marquee: still when it fits, gliding when it doesn't ---------------------------------------

block:
  var r1, r2: Rect
  view = proc () =
    r1 = rect(10, 10, 300, 20)
    marqueeText(r1, "Short", key = "a")
    r2 = rect(10, 40, 60, 20)
    marqueeText(r2, "A title much too long for its place", key = "b", pause = 0)
  ui.wakeAt = 0
  run(2)
  check ui.wakeAt > 0, "a marquee that doesn't fit asks for its next frame"

# ---- the glass material over one flat color: no blur, the same pane ------------------------------

block:
  uiLook = lookGlass
  ui.theme = GlassLight
  var a, b: seq[uint32]
  view = proc () =
    fill(rect(0, 0, W, H), ui.theme.window)
    glassMaterial(rect(40, 40, 200, 120))
  run(3)
  a = pixels[0 ..< W * H]
  glassSolid = true                       # (solid: the body whole -- not the same, a check it changes)
  run(3)
  b = pixels[0 ..< W * H]
  glassSolid = false
  check a != b, "a frosted pane over a plain page is see-through (its body over the page's color)"
  let mid = px(140, 100)
  check luma(mid) > 225, "the light material is white, not gray: " & $luma(mid)
  let rgb = (int((mid shr 16) and 255), int((mid shr 8) and 255), int(mid and 255))
  check rgb[2] >= rgb[0], "... cool, not the warm gray of 0.86: " & $rgb

# ---- the Matte look gone: its names Glass's, kept schemes by name -------------------------------

block:
  # (0.99.20: the deprecated names are gone; a look kept by name still loads as Glass)
  check not compiles(lookMatte) and not compiles(MatteLight) and not compiles(matteLook()),
        "lookMatte and its schemes: gone (0.99.20)"
  var names: seq[string]
  for t in builtinThemes: names.add t.name
  check "Matte Light" notin names and builtinThemes.len >= 37, "no Matte schemes among the 37 (more since)"
  check names[33 .. 35] == @["Cheddar", "Twilight", "Tangerine"] and
        keptScheme(35, "Tangerine") == 35 and keptScheme(34) == names.find("Gloss Onyx"),
        "the new schemes at the end: 0.86's numbers still the same schemes"
  check keptScheme(30) == names.find("Glass Light") and keptScheme(32) == names.find("Gloss Light"),
        "a scheme's number kept before 0.87 still means the same scheme"
  check keptScheme(5, "Gloss Dark") == names.find("Gloss Dark"), "kept by name from 0.87"
  putEnv("RETRO_LOOK", "matte")
  themeFromEnv()
  check uiLook == lookGlass, "RETRO_LOOK=matte: Glass"
  delEnv("RETRO_LOOK")
  var s: Settings
  s["look.look"] = "matte"
  restoreAppearance(s)
  check uiLook == lookGlass, "a look kept as Matte: Glass"

# ---- the tree and the grid in the newer looks ----------------------------------------------------

block:
  uiLook = lookGlass
  ui.theme = GlassLight
  var pick = "Inbox/Work"
  var open = true
  view = proc () =
    tree(pick, 6):
      branch("Inbox", open):
        leaf("Work")
      leaf("Sent")
  run(3)
  # (no dotted lines: no pixel of the classic gray dots down the tree's left)
  var dots = 0
  for y in 20 ..< 80:
    if px(Pad + 8, y) == 0x808080'u32 or px(Pad + 9, y) == 0x808080'u32: inc dots
  check dots == 0, "the tree in Glass: no dotted lines"
  var accentPix = 0
  for y in 0 ..< 120:
    for x in 0 ..< W:
      let p = px(x, y)
      if (p and 0xFF) > 180 and ((p shr 16) and 255) < 90: inc accentPix
  check accentPix > 40, "the chosen row a pill of the highlight (" & $accentPix & ")"
  uiLook = lookClassic
  ui.theme = Classic

# ---- a phone's menus: rows a thumb hits ---------------------------------------------------------

block:
  uiLook = lookGlass
  ui.theme = GlassLight
  setControlSizes(csTouch)
  accessKeep = true
  var opened = false
  view = proc () =
    if not opened:
      opened = true
      openPopupMenu("m", 20, 20)
    popupMenu("m"):
      discard menuItem("Copy")
      discard menuItem("Delete")
  run(4)
  let k = findNode(accessLast, "Copy", {arMenuItem})
  let h = if k >= 0: nodeRect(accessLast[k]).h else: 0
  # (0.99.46: iOS 27's own, 42 -- 44 before)
  check h >= dp(42), "a phone's menu row: 42 at least (" & $h & ")"
  accessKeep = false
  setControlSizes(csAuto)
  uiLook = lookClassic
  ui.theme = Classic

# ---- a path's curve dragged by itself; a smooth point's handles --------------------------------

block:
  var p = Path(subs: @[SubPath(pts: @[PathPoint(p: (0.0, 0.0), inH: (0.0, 0.0), outH: (30.0, 0.0)),
                                      PathPoint(p: (100.0, 0.0), inH: (70.0, 0.0), outH: (100.0, 0.0))])])
  let before = bezierAt(p.subs[0].pts[0], p.subs[0].pts[1], 0.5)
  p.bendSegment(0, 0, 0.5, 0.0, 20.0)
  let after = bezierAt(p.subs[0].pts[0], p.subs[0].pts[1], 0.5)
  check abs(after[1] - before[1] - 20) < 0.5 and abs(after[0] - before[0]) < 0.5,
        "the curve dragged by its middle: that place follows the pointer (" & $after & ")"
  check p.subs[0].pts[0].p == (0.0, 0.0) and p.subs[0].pts[1].p == (100.0, 0.0), "its ends stay"
  var q = PathPoint(p: (50.0, 50.0), inH: (30.0, 50.0), outH: (90.0, 50.0))
  q.moveHandle(1, 50.0, 30.0)
  check abs(q.outH[0] - 50) < 0.01 and abs(q.outH[1] - 90) < 0.01,
        "a smooth point: the other handle on the line, at its own length (" & $q.outH & ")"
  q.moveHandle(1, 20.0, 50.0, breakSmooth = true)
  check abs(q.outH[1] - 90) < 0.01, "Alt: a corner, the other handle left as it is"

# ---- a width point that leans to one side (the Width tool's Alt-drag) -----------------------------

block:
  var sp = SubPath()
  sp.pts.add PathPoint(p: (20.0, 100.0), inH: (20.0, 100.0), outH: (20.0, 100.0))
  sp.pts.add PathPoint(p: (180.0, 100.0), inH: (180.0, 100.0), outH: (180.0, 100.0))
  var s = ShapeData(path: Path(subs: @[sp]), stroke: solidPaint(0xFF000000'u32), strokeWidth: 10,
                    fill: ShapePaint(kind: spNone))
  s.widths = @[WidthPoint(t: 0, w: 3, bias: 1), WidthPoint(t: 1, w: 3, bias: 1)]
  var px = newSeq[uint32](200 * 200)
  discard renderShape(s, px, 200, 200)
  proc inked(y: int): bool = (px[y * 200 + 100] shr 24) > 127
  # (side 1: going right, as the image shows it -- y down --, the side below)
  check inked(110) and inked(125) and not inked(90) and not inked(95),
        "a lean of 1: all 30 pixels of the stroke on side 1, none on side 2"
  s.widths[0].bias = -1
  s.widths[1].bias = -1
  px = newSeq[uint32](200 * 200)
  discard renderShape(s, px, 200, 200)
  check inked(90) and inked(75) and not inked(110), "a lean of -1: on side 2"
  s.widths = @[WidthPoint(t: 0, w: 1), WidthPoint(t: 0.5, w: 4, bias: 0.5), WidthPoint(t: 1, w: 1)]
  let back = shapeFrom(s.toJson)
  check back.widths == s.widths and biasAt(back.widths, 0.25) == 0.25,
        "the lean kept in the document's file, in between its points"
  check varStrokeOutline(s).subs.len > 0, "and given as an outline to a file (SVG, PDF)"

# ---- gradients where a color is picked: layer effects, letters --------------------------------------

block:
  var d = newDoc(120, 120, 0xFFFFFFFF'u32)
  let L = d.addLayer("Square")
  for y in 40 ..< 80:
    for x in 40 ..< 80: L.px[y * 120 + x] = 0xFF2040C0'u32
  # the stroke, Fill Type: Gradient -- red to blue, left to right
  L.fx.fx[fxStroke] = defaultEffect(fxStroke)
  L.fx.fx[fxStroke].size = 4
  L.fx.fx[fxStroke].angle = 0
  L.fx.fx[fxStroke].stops = @[GradientStop(at: 0, color: 0xFFFF0000'u32), GradientStop(at: 1, color: 0xFF0000FF'u32)]
  d.markAll()
  d.updateComposite()
  let lft = d.compCopy[60 * 120 + 38]
  let rgt = d.compCopy[60 * 120 + 81]
  check rOf(lft) > 200 and bOf(lft) < 60 and bOf(rgt) > 200 and rOf(rgt) < 60,
        "Stroke, Fill Type Gradient: red at the left, blue at the right"
  L.fx.fx[fxStroke].on = false
  # Gradient Overlay with stops of their own opacity: the right half clear -- the layer shows
  L.fx.fx[fxGradientOverlay] = defaultEffect(fxGradientOverlay)
  L.fx.fx[fxGradientOverlay].angle = 0
  L.fx.fx[fxGradientOverlay].stops = @[GradientStop(at: 0, color: 0xFF00FF00'u32),
                                       GradientStop(at: 0.5, color: 0x0000FF00'u32),
                                       GradientStop(at: 1, color: 0x0000FF00'u32)]
  d.markAll()
  d.updateComposite()
  check gOf(d.compCopy[60 * 120 + 41]) > 200 and d.compCopy[60 * 120 + 78] == 0xFF2040C0'u32,
        "Gradient Overlay: its stops' opacity (a clear end shows the layer)"
  L.fx.fx[fxGradientOverlay].on = false
  # an outer glow in a gradient: from its start at the edge
  L.fx.fx[fxOuterGlow] = defaultEffect(fxOuterGlow)
  L.fx.fx[fxOuterGlow].mode = bmNormal
  L.fx.fx[fxOuterGlow].opacity = 100
  L.fx.fx[fxOuterGlow].size = 10
  L.fx.fx[fxOuterGlow].stops = @[GradientStop(at: 0, color: 0xFFFF0000'u32), GradientStop(at: 1, color: 0xFFFF0000'u32)]
  d.markAll()
  d.updateComposite()
  check rOf(d.compCopy[60 * 120 + 38]) > 200 and gOf(d.compCopy[60 * 120 + 38]) < 120,
        "Outer Glow, Fill Type Gradient: in its colors"
  let back = layerFxFrom(L.fx.toJson)
  check back.fx[fxOuterGlow].stops == L.fx.fx[fxOuterGlow].stops, "kept in the document's file"

block:
  # the letters in a gradient: red at the start, blue at the end
  var st = defaultStyle()
  st.size = 40
  st.color = 0xFF000000'u32
  st.fill = @[(0'f32, 0xFFFF0000'u32), (1'f32, 0xFF0000FF'u32)]
  let t = newText("MMMMMMMM", st, 4, 50)
  let px = renderText(t, 400, 70)
  var x0 = 400
  var x1 = 0
  for y in 0 ..< 70:
    for x in 0 ..< 400:
      if (px[y * 400 + x] shr 24) > 200:
        x0 = min(x0, x)
        x1 = max(x1, x)
  let span = max(1, x1 - x0)
  var redL, blueR = 0
  for y in 0 ..< 70:
    for x in x0 .. x0 + span div 8:
      let p = px[y * 400 + x]
      if (p shr 24) > 200 and rOf(p) > 150 and bOf(p) < 100: inc redL
    for x in x1 - span div 8 .. x1:
      let p = px[y * 400 + x]
      if (p shr 24) > 200 and bOf(p) > 150 and rOf(p) < 100: inc blueR
  check redL > 50 and blueR > 50, "letters painted with a gradient: red at the left, blue at the right (" &
                                  $redL & ", " & $blueR & ")"
  check charStyleFrom(st.toJson).fill == st.fill, "the gradient kept with the style"

# ---- the canvas: what Qt's Canvas Painter has that it lacked -------------------------------------

block:
  let c = newCanvas2D(200, 200)
  proc alphaAt(x, y: int): int =
    let b = c.toBitmap()
    int(b.px[y * b.w + x] shr 24)
  c.fillStyle = "red"
  c.fill(newPath2D("M10 10 h 80 v 80 h -80 Z"))
  check alphaAt(50, 50) == 255 and alphaAt(5, 5) == 0 and alphaAt(95, 50) == 0,
        "newPath2D(svg): SVG path data, relative steps and Z"
  c.clearRect(0, 0, 200, 200)
  c.strokeStyle = "black"
  c.lineWidth = 4
  c.stroke(newPath2D("M 20 150 A 50 50 0 0 1 120 150"))
  check alphaAt(70, 100) > 200 and alphaAt(70, 150) == 0, "and its arcs: half a circle over its two ends"
  c.clearRect(0, 0, 200, 200)
  c.beginPath()
  c.circle(60, 60, 20)
  c.ellipseRect(100, 100, 80, 40)
  c.fill()
  check alphaAt(60, 60) == 255 and alphaAt(85, 60) == 0 and alphaAt(140, 120) == 255 and
        alphaAt(102, 102) == 0, "circle and ellipseRect"
  c.clearRect(0, 0, 200, 200)
  let g = c.createBoxGradient(50, 50, 100, 100, 12, 30)
  g.addColorStop(0, "blue")
  g.addColorStop(1, "rgba(0,0,255,0)")
  c.fillStyle = g
  c.fillRect(0, 0, 200, 200)
  let edge = alphaAt(50, 100)
  check alphaAt(100, 100) == 255 and alphaAt(5, 5) == 0 and edge > 80 and edge < 180,
        "createBoxGradient: whole inside, gone outside, half at its edge (" & $edge & ")"
  c.clearRect(0, 0, 200, 200)
  c.drawBoxShadow(60, 60, 80, 80, 10, 16, "black", offsetY = 8)
  check alphaAt(100, 100) > 240 and alphaAt(100, 160) > 10 and alphaAt(100, 40) < alphaAt(100, 160) and
        alphaAt(10, 10) == 0, "drawBoxShadow: under the box whole, soft past it, lower down than up"

# ---- the system's new parts: answers, never a hang ------------------------------------------------

block:
  let t0 = epochTime()
  discard canTorch()
  discard screenBrightness()
  discard volume()
  discard nfcState()
  discard bluetoothState()
  discard screenLocked()
  check screenOn() or true, "screenOn answers"
  discard powerSaving()
  discard onBattery()
  check epochTime() - t0 < 10, "the hardware's calls answer without hanging"
  check sensor(skLight) != sensor(skLight), "a sensor not turned on: no value (NaN)"

block:
  # (the desktop's shell: the app's recent files, its own list)
  let tmp = getTempDir() / "retro-v087"
  createDir(tmp)
  let f1 = tmp / "a.rdoc"
  let f2 = tmp / "b.rdoc"
  writeFile(f1, "a")
  writeFile(f2, "b")
  putEnv("XDG_DATA_HOME", tmp / "data")
  clearRecentFiles()
  addRecentFile(f1)
  addRecentFile(f2)
  addRecentFile(f1)
  check recentFiles() == @[f1, f2], "recent files: the latest first, each once (" & $recentFiles() & ")"
  when defined(linux):
    check fileExists(tmp / "data" / "recently-used.xbel") and
          readFile(tmp / "data" / "recently-used.xbel").count("a.rdoc") == 1,
          "and in the system's recently used files, once"
    discard registerFileTypes(["rdoc"], "Retro document")
    check fileExists(tmp / "data" / "mime" / "packages" / "retro-test_v087.xml"),
          "registerFileTypes: a type of the app's own"
    check setDockMenu(["New Window", "New Note"]) and
          readFile(tmp / "data" / "applications" / "retro-test_v087.desktop").contains("--dock-menu=1"),
          "setDockMenu: the launcher's actions"
  check dockMenuPicked() == -1, "nothing picked from the icon's menu"
  clearRecentFiles()

block:
  # (the user's photos on a desktop: the Pictures folder, the newest first)
  let pics = getTempDir() / "retro-v087" / "Pictures"
  createDir(pics)
  var b = newBitmap(8, 8)
  for i in 0 ..< b.px.len: b.px[i] = 0xFF2080C0'u32
  discard b.savePng(pics / "old.png")
  setLastModificationTime(pics / "old.png", getTime() - initDuration(hours = 2))
  discard b.savePng(pics / "new.png")
  putEnv("XDG_PICTURES_DIR", pics)
  when defined(linux):
    let ps = photos(10)
    check ps.len == 2 and ps[0].name == "new.png", "photos: the Pictures folder, the newest first"
    let pp = photoPicture(ps[0], 4)
    check pp != nil and pp.w <= 4, "photoPicture: at most the size asked"

when defined(linux):
  block:
    # (the contacts and the events the desktop's own apps keep: GNOME's -- Evolution's address
    # book, a vCard in a database, and its calendar.ics --, Thunderbird's)
    let home = getTempDir() / "retro-v087-home"
    removeDir(home)
    let data = home / ".local" / "share"
    putEnv("HOME", home)
    putEnv("XDG_DATA_HOME", data)
    createDir(data / "evolution" / "addressbook" / "system")
    block:
      let db = openDb(data / "evolution" / "addressbook" / "system" / "contacts.db")
      db.execScript "CREATE TABLE folder_id(uid TEXT, vcard TEXT);"
      db.exec("INSERT INTO folder_id VALUES(?, ?)", "1",
              "BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Sami Al Harthy\r\nN:Al Harthy;Sami;;;\r\n" &
              "TEL;TYPE=CELL:+968 9123 4567\r\nitem1.EMAIL;TYPE=INTERNET:sami@example.com\r\nEND:VCARD\r\n")
      db.exec("INSERT INTO folder_id VALUES(?, ?)", "2",
              "BEGIN:VCARD\r\nVERSION:4.0\r\nN:Rawahi;Laila;;;\r\nTEL;VALUE=uri:tel:+968-2400\r\nEND:VCARD\r\n")
      db.close()
    let prof = home / ".thunderbird" / "abc.default-release"
    createDir(prof / "calendar-data")
    block:
      let db = openDb(prof / "abook.sqlite")
      db.execScript "CREATE TABLE properties(card TEXT, name TEXT, value TEXT);"
      for (c, n, v) in [("a", "DisplayName", "Zahra"), ("a", "PrimaryEmail", "zahra@example.com"),
                        ("b", "_vCard", "BEGIN:VCARD\nVERSION:4.0\nFN:Badr\nEMAIL:badr@example.com\nEND:VCARD"),
                        ("c", "DisplayName", "Sami Al Harthy"), ("c", "PrimaryEmail", "sami@example.com")]:
        db.exec("INSERT INTO properties VALUES(?, ?, ?)", c, n, v)
      db.close()
    let today = now()
    let day0 = dateTime(today.year, today.month, today.monthday, 0, 0, 0, zone = local())
    block:
      let db = openDb(prof / "calendar-data" / "local.sqlite")
      db.execScript """CREATE TABLE cal_events(cal_id TEXT, id TEXT, title TEXT, event_start INTEGER,
                         event_end INTEGER, event_start_tz TEXT, recurrence_id INTEGER);
                       CREATE TABLE cal_properties(item_id TEXT, key TEXT, value TEXT);
                       CREATE TABLE cal_recurrence(item_id TEXT, icalString TEXT);"""
      let st = (day0 + initDuration(hours = 15)).toTime.toUnix * 1_000_000
      db.exec("INSERT INTO cal_events VALUES('c', 'e1', 'Dentist', ?, ?, 'Asia/Muscat', NULL)", st,
              st + 3600'i64 * 1_000_000)
      db.exec("INSERT INTO cal_properties VALUES('e1', 'LOCATION', 'Ruwi')")
      db.close()
    createDir(data / "evolution" / "calendar" / "system")
    let monday = day0 - initDuration(days = ord(day0.weekday) + 14)
    let dt = proc (t: DateTime): string = t.format("yyyyMMdd'T'HHmmss")
    writeFile(data / "evolution" / "calendar" / "system" / "calendar.ics",
      "BEGIN:VCALENDAR\r\nVERSION:2.0\r\n" &
      "BEGIN:VEVENT\r\nSUMMARY:Stand-up\r\nDTSTART:" & dt(monday + initDuration(hours = 9)) &
      "\r\nDTEND:" & dt(monday + initDuration(hours = 9, minutes = 15)) &
      "\r\nRRULE:FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR,SA,SU\r\nBEGIN:VALARM\r\nSUMMARY:not this\r\nEND:VALARM\r\nEND:VEVENT\r\n" &
      "BEGIN:VEVENT\r\nSUMMARY:National Day\r\nDTSTART;VALUE=DATE:" & day0.format("yyyyMMdd") &
      "\r\nLOCATION:Muscat\\, Oman\r\nEND:VEVENT\r\n" &
      "BEGIN:VEVENT\r\nSUMMARY:Long ago\r\nDTSTART:20010101T100000Z\r\nDURATION:PT1H\r\nEND:VEVENT\r\n" &
      "END:VCALENDAR\r\n")
    check canContacts() and contactsAllowed() == paYes, "contacts on a Linux desktop: nothing to ask"
    let cs = contacts()
    var names: seq[string]
    for c in cs: names.add c.name
    check names == @["Badr", "Laila Rawahi", "Sami Al Harthy", "Zahra"],
          "contacts: GNOME's and Thunderbird's, by name, each once (" & $names & ")"
    check cs[2].phones == @["+968 9123 4567"] and cs[2].emails == @["sami@example.com"] and
          cs[1].phones == @["+968-2400"], "their phones and e-mail addresses"
    let evs = calendarEvents(day0, day0 + initDuration(days = 1))
    var titles: seq[string]
    for e in evs: titles.add e.title
    check titles == @["National Day", "Stand-up", "Dentist"],
          "today's events: GNOME's (a repeating one, a whole day) and Thunderbird's, in order (" &
          $titles & ")"
    check evs[0].allDay and evs[0].place == "Muscat, Oman" and evs[2].place == "Ruwi" and
          evs[1].start.hour == 9 and evs[1].start.monthday == today.monthday and
          (evs[1].finish - evs[1].start).inMinutes == 15, "their times, places and whole days"
    check calendarEvents(day0 + initDuration(days = 400), day0 + initDuration(days = 401)).len == 1,
          "a year on: only the one that repeats"

# ---- a session's place between reads --------------------------------------------------------------

block:
  var s = MediaSession(positionMs: 10_000, durationMs: 60_000, speed: 1.0, readAt: epochTime() - 2.0)
  let p = sessionPositionNow(s)
  check p >= 11_900 and p <= 12_200, "sessionPositionNow: on at its speed since it was read (" & $p & ")"
  s.speed = 0
  check sessionPositionNow(s) == 10_000, "paused: where it was"

# ---- a floating window shows part of its picture: only that part drawn ----------------------------

block:
  view = proc () = fill(rect(0, 0, W, H), color(10, 20, 30))
  run(2)
  frameShown = rect(0, 0, 100, 80)
  view = proc () = fill(rect(0, 0, W, H), color(200, 30, 30))
  run(2)
  check px(50, 40) == 0xC81E1E'u32 and px(300, 300) == 0x0A141E'u32,
        "frameShown: the part shown drawn, the rest of the picture not touched"
  frameShown = Rect()
  run(2)
  check px(300, 300) == 0xC81E1E'u32, "the whole shown again: all of it drawn"

# ---- a clear window drawn by the CPU in one pass, its alpha real -----------------------------------

block:
  # (the frame drawn once over clear, premultiplied -- against the same drawing over black and
  # over white, where how much the two differ is how clear each pixel is)
  windowRelays.setTransparent = proc (on: bool): bool = true
  var pic = newBitmap(24, 24)
  for y in 0 ..< 24:
    for x in 0 ..< 24:
      let a = uint32(x * 255 div 23)
      pic.px[y * 24 + x] = (a shl 24) or (uint32(y * 10) shl 16) or 0x40A0'u32
  pic.changed()
  proc scene() =
    fill(rect(20, 20, 120, 60), color(30, 90, 200))
    roundRect(rect(60, 50, 140, 80), 18, color(250, 120, 40, 140))
    disc(250, 70, 30, color(20, 200, 120, 200))
    thickLine(20, 150, 300, 120, 3, color(240, 240, 240))
    text(30, 100, "Clear glass", color(255, 255, 255))
    text(30, 120, "Say what you see", color(10, 10, 10, 160))
    drawBitmap(rect(330, 20, 48, 48), pic)
    drawBitmapTurned(pic, 400, 60, 40, 40, angle = 0.6)
    checker(rect(330, 100, 40, 20), color(200, 200, 200))
    backdropBlur(rect(40, 40, 120, 60), radius = 12, tint = color(255, 255, 255, 60), corner = 10)
    beginMask(rect(200, 140, 100, 60), 20)
    fill(rect(200, 140, 100, 60), color(120, 40, 160))
    text(210, 160, "masked", color(255, 255, 0))
    endMask()
  view = proc () =
    fill(rect(0, 0, W, H), color(0, 0, 0))
    scene()
  run(3)
  let onBlack = pixels
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    scene()
  run(3)
  let onWhite = pixels
  check setTransparentWindow(true), "a clear window"
  view = scene
  run(3)
  let clear = pixels
  discard setTransparentWindow(false)
  var worst, seen = 0
  for i in 0 ..< W * H:
    let k = onBlack[i]
    let w = onWhite[i]
    var diff = 0
    for sh in [16, 8, 0]: diff += int((w shr sh) and 255) - int((k shr sh) and 255)
    let a = clamp(255 - (diff + 1) div 3, 0, 255)
    let c = clear[i]
    if a > 0: inc seen
    var d = abs(int(c shr 24) - a)
    for sh in [16, 8, 0]:
      d = max(d, abs(int((c shr sh) and 255) - min(a, int((k shr sh) and 255))))
    worst = max(worst, d)
  check seen > 10_000, "something drawn (" & $seen & " pixels)"
  check worst <= 3, "one pass over clear: the alpha and the colors of the two passes (worst " &
                    $worst & ")"

# ---- Retro Files, from rustyfiles: names found as typed, checksums, checked copies, colour tags,
# Quick Look --------------------------------------------------------------------------------------

proc waitFor(cond: proc (): bool; what: string; seconds = 10.0) =
  let until = epochTime() + seconds
  while not cond():
    doAssert epochTime() < until, "timed out: " & what
    run()
    os.sleep(2)

block:
  let q = foldedText("sarki")
  check foldedHas("Şarkı.mp3", q) and foldedHas("SARKI.txt", q) and not foldedHas("park", q),
        "a name found as typed: \"sarki\" finds \"Şarkı\" (the Turkish letters without their marks)"
  check foldedHas("Cafe\u0301 Noir.md", foldedText("café")) and foldedHas("Straße", foldedText("strasse")) and
        foldedHas("Łódź", foldedText("lodz")),
        "an accent apart from its letter (macOS' names), ß, Ł"
  check foldedHas("مَدْرَسَة.pdf", foldedText("مدرسه")) and foldedHas("أحمد", foldedText("احمد")),
        "Arabic with or without its harakat, hamza's seats, ة as ه"

block:
  check hashHex(hkCrc32, "abc") == "352441c2" and hashHex(hkMd5, "abc") == "900150983cd24fb0d6963f7d28e17f72" and
        hashHex(hkSha1, "abc") == "a9993e364706816aba3e25717850c26c9cd0d89d" and
        hashHex(hkSha256, "abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad" and
        hashHex(hkSha512, "abc").startsWith("ddaf35a193617aba") and hashHex(hkSha512, "abc").endsWith("a54ca49f"),
        "checksums: CRC-32, MD5, SHA-1, SHA-256, SHA-512 (the standards' test vectors)"
  let dir = getTempDir() / "retro-v087-files"
  removeDir(dir)
  createDir(dir)
  let big = dir / "big.bin"
  var data = newString(3 * 1048576 + 12345)
  for i in 0 ..< data.len: data[i] = char((i * 7 + i div 1000) and 255)
  writeFile(big, data)
  var j = newFileHashJob(big, {hkMd5, hkSha256, hkSha512})
  let until = epochTime() + 20
  while not j.finished and epochTime() < until:
    j.update()
    os.sleep(1)
  check j.finished and j.error.len == 0 and j.results[hkMd5] == hashHex(hkMd5, data) and
        j.results[hkSha256] == hashHex(hkSha256, data) and j.results[hkSha512] == hashHex(hkSha512, data) and
        j.results[hkSha1] == "",
        "a file's checksums on a thread, several in one reading (" & $j.size & " bytes)"
  check fileHash(big, hkSha1) == hashHex(hkSha1, data) and hashKindsOf(j.results[hkSha256].toUpperAscii) == {hkSha256} and
        sameHash(j.results[hkMd5].toUpperAscii, j.results[hkMd5]) and not sameHash("", ""),
        "a checksum pasted in capitals is the same; its kind by its length"
  # a copy read back
  createDir(dir / "to")
  let cj = newJob(jkCopy, [big, dir / "notes.txt"], dir / "to")
  writeFile(dir / "notes.txt", "hello")
  cj.verify = true
  while cj.state == jsRunning: cj.run(50)
  check cj.errors.len == 0 and cj.verified == 2 and readFile(dir / "to" / "big.bin") == data,
        "a copy with `verify`: each file read back the same (" & $cj.verified & ")"
  # colour tags: with the file where the system keeps them, else in the kit's list
  let f = dir / "notes.txt"
  let (kept, _) = systemTags(f)
  discard setFileTags(f, {ftRed, ftBlue})
  check fileTags(f) == {ftRed, ftBlue} and f in taggedFiles(ftRed) and f notin taggedFiles(ftGreen),
        "colour tags put on a file (kept with it by the system: " & $kept & ")"
  check infoOf(f).tags == (if kept: {ftRed, ftBlue} else: {}) and listedTags(f) == {ftRed, ftBlue},
        "a listing reads them (the system's), the kit's list has them too"
  check bplistStrings(bplistOf(["Red\n6", "Work", "Café ☕ 𝄞"])) == @["Red\n6", "Work", "Café ☕ 𝄞"],
        "the Finder's tags: a binary property list written and read"
  let m = newFolderModel(dir)
  view = proc () = discard fileList(m)
  waitFor(proc (): bool = m.dir == dir and not m.loading, "the folder listed")
  var tagged = FileItem()
  for it in m.items:
    if it.name == "notes.txt": tagged = it
  check tagged.tags == {ftRed, ftBlue}, "the file list's item has its tags"
  run(2)
  var red = 0
  for y in 0 ..< H:
    for x in 0 ..< W:
      if px(x, y) == (uint32(tagColor(ftRed).r) shl 16 or uint32(tagColor(ftRed).g) shl 8 or uint32(tagColor(ftRed).b)):
        inc red
  check red > 10, "its tags drawn as dots after its name (" & $red & " red pixels)"
  doAssert m.rename(f, "renamed.txt") == ""
  check listedTags(dir / "renamed.txt") == {ftRed, ftBlue} and listedTags(f) == {},
        "renamed, the kit's list follows it"
  m.tagItems([dir / "renamed.txt"], ftRed, false)
  check fileTags(dir / "renamed.txt") == {ftBlue}, "a tag taken off (`tagItems`)"
  # Quick Look: Space, Right, Space
  waitFor(proc (): bool = m.dir == dir and not m.loading and m.items.len == 3, "the folder again")
  var ql = false
  m.sel = 0
  for i in 0 ..< m.marked.len: m.marked[i] = i == 0
  view = proc () =
    discard fileList(m)
    if quickLookKey(): ql = not ql
    discard quickLook(m, ql)
  run(2)
  key(KeySpace)
  run(2)
  check ql, "Space: Quick Look"
  key(KeyRight)
  run(2)
  check ql and m.sel == 1 and m.marked[1] and not m.marked[0], "Right: the next item, the selection with it"
  key(KeySpace)
  run(2)
  check not ql, "Space again: closed"
  removeDir(dir)

echo "test_v087: ", passed, " checks passed"
