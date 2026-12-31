## 0.99.51's: a card over a pane that takes Back from its first frame, says when it was closed and has a place from
## side to side; a table's cut name where the others are, its arrangement kept as text; a settings choice as
## wide as its segments; a table's row in the interface's language and on several lines; wide emoji in color;
## what a keyboard is told; the screen's verdicts kept, trials that end; letters learnt with their ages, made
## between a gliding page's frames; background callbacks spread over them; a web engine's memory given back; a
## slider and a switch in a style's colors that the look goes on drawing; `control` with a face; a button with a glyph
## that is off, its words drawn once.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, sequtils, math, unicode, monotimes, times]
import retroui
import retroui/typeset {.all.}
import retroui/gfx {.all.}
import retroui/[business, extras, mobile, ime, tableview, pacing, frameprof, background, imaging, htmlview, webnative, nerdicons, glue, appicon, codec]
import retroui/uirelays/input
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
putEnv("RETRO_GPU", "cpu")
let home = getTempDir() / "retro-v09951"
removeDir(home)
createDir(home)
putEnv("XDG_DATA_HOME", home)
themeFade = 0
setLook(lookClassic)
view = proc () = label "Page"
startApp("v09951", W, H)
run(3)

proc back() =
  ## (the phone's Back)
  ui.touch = true
  key(KeyEsc)
  run(3)
  ui.touch = false

# ---- a page in a card over a pane: Back from its first frame, closed, from side to side (Jamra) --------------

block:
  setLook(lookHarmony)
  var open, tapped = false
  var closed = 0
  var wide, inner: Rect
  view = proc () =
    if paneSheetClosed("web"): inc closed
    paneSheet(open, "web"):
      if button("Under"): tapped = true
    do:
      label "A page"
      inner = ui.lastRect
      paneSheetWide:
        wide = rect(layoutX(), layoutY(), layoutWidth(), remainingH())
  run(2)
  open = true
  run(1)
  check paneSheetClosed("web") == false and closed == 0, "a card coming up: not closed"
  key(KeyEsc)
  run(2)
  check not open and closed == 1, "Esc as it comes up: closed, said once (" & $closed & ")"
  run(30)
  check closed == 1, "... and not again"
  open = true
  run(1)
  back()
  check not open and closed == 2 and ui.running, "the phone's Back as it comes up closes it, not the app"
  run(30)
  open = true
  run(30)
  check wide.x < inner.x and wide.w > inner.w and wide.y >= inner.y + inner.h, "a place from side to side of it"
  check wide.x == 0 and wide.w == W and wide.y + wide.h == H, "... to the pane's own edges (" & $wide & ")"
  open = false
  run(30)
  check closed == 2, "closed by the app: not said"

# ---- a table: a name cut short starts where the others do (Rate Monitor) --------------------------------------

proc firstInk(r: Rect): int =
  ## (the first column in `r` with a pixel as dark as a letter's stem: the lines between rows are pale)
  proc luma(c: uint32): int = (int((c shr 16) and 255) * 3 + int((c shr 8) and 255) * 6 + int(c and 255)) div 10
  for x in r.x ..< r.x + r.w:
    for y in r.y ..< r.y + r.h:
      if luma(px(x, y)) < 100: return x
  -1

block:
  for look in [lookGlass, lookHarmony, lookLumen, lookClassic]:
    setLook(look)
    var cols = @[column("Name", 110), column("City", 140)]
    var sel = -1
    let names = ["Hilton", "Hilton of the very long name indeed", "Hilton Sohar 12", "Hilton Beach Hot"]
    var r: Rect
    view = proc () =
      grid(cols, names.len, proc (row, c: int): string = (if c == 0: names[row] else: "Hilton of the very long city of all"),
           sel, height = 6, w = 262)
      r = ui.lastRect
    run(3)
    # (each line's words: where the first letter begins; a line without any ends it)
    var at: seq[int]
    var y = r.y + (if look == lookLumen: dp(46) else: dp(27))
    var line = -1
    while y < min(H, r.y + r.h) - dp(4) and at.len < 4:
      let k = firstInk(rect(r.x + dp(3), y, 100, 1))
      if k >= 0:
        if line < 0: line = k
        else: line = min(line, k)
      elif line >= 0:
        if line < r.x + dp(60): at.add line
        line = -1
      inc y
    check at.len >= 3, $look & ": the lines found"
    check at.deduplicate.len <= 1 or max(at) - min(at) <= 1, $look & ": every name begins at one place " & $at

# ---- a table's arrangement as a line of text ------------------------------------------------------------------

block:
  var cols = @[column("Order", 90), column("Store, or shop", 120), numberColumn("Amount"), checkColumn("Paid"), column("", 40)]
  var v: TableView
  v.sorts = @[(2, true), (0, false)]
  v.groups = @[1]
  v.hidden = @[3]
  v.order = @[1, 0, 2, 4, 3]
  v.find = "north"
  v.leaveOut(1, "50% off; new")
  v.leaveOut(1, "")
  cols[0].width = 133
  let text = v.toText(cols)
  check '\n' notin text and "north" notin text, "one line, without what is searched for: " & text
  var w: TableView
  var cols2 = @[column("Order", 90), column("Store, or shop", 120), numberColumn("Amount"), checkColumn("Paid"), column("", 40)]
  check w.fromText(text, cols2), "read back"
  check w.sorts == v.sorts and w.groups == v.groups and w.hidden == v.hidden and w.order == v.order and
        cols2[0].width == 133, "... the order, the groups, what is hidden, the widths"
  check w.filtered(1) and w.toText(cols2) == text, "... the values left out: the same text again"
  # (a later version of the app: a column gone, one more, others moved)
  var cols3 = @[column("Amount", 70), column("Tax", 50), column("Order", 60)]
  var z: TableView
  check z.fromText(text, cols3) and z.sorts == @[(0, true), (2, false)] and z.groups.len == 0 and z.order == @[2, 0] and
        cols3[2].width == 133 and cols3[1].width == 50, "columns found by their titles when they moved"
  var same = w
  check not same.fromText("", cols2) and not same.fromText("hello", cols2) and not same.fromText("a=b;c", cols2) and
        same.toText(cols2) == text, "a text that is none: false, nothing changed"
  check not z.fromText("width=5", cols3), "... nor half of one"

# ---- a settings choice as wide as its segments ----------------------------------------------------------------

block:
  let options = ["In the app", "In the browser"]
  for look in UiLook:
    setLook(look)
    var pick = 0
    var alone, inRow: int
    var asked = 0
    view = proc () =
      asked = segmentedWidth(options)
      row:
        discard segmented(options, pick)
        alone = ui.lastRect.w
      settingChoice("Open links", options, pick)
    run(2)
    check asked == alone, $look & ": segmented is as wide as it says (" & $asked & ")"
    check asked >= labelWidth(options[0]) + labelWidth(options[1]) + 2 * dp(20), $look & ": ... each label with its room"
    discard inRow

# ---- a table's row: in the interface's language, on several lines ---------------------------------------------

block:
  setLook(lookHarmony)
  var said: seq[string]
  var h1, h3: int
  let long = "A title that goes on and on, much longer than the row it is in has room for, so it is cut or goes on in a second line, and in a third one"
  view = proc () =
    tableGroup "":
      discard tableRow("Sync", "Never", subtitle = "The last time")
      discard tableRow(long)
      h1 = ui.lastRect.h
      discard tableRow(long & " ", lines = 3, subtitle = long)
      h3 = ui.lastRect.h
  let was = accessKeep
  accessKeep = true
  run(3)
  proc names(): seq[string] =
    for n in accessTree: result.add n.name & "|" & n.value
  check names().anyIt("Sync|Never" in it), "a row says its title and its detail"
  setUiLanguage("de", @[("Sync", "Abgleich"), ("Never", "Nie"), ("The last time", "Zuletzt")])
  run(3)
  check names().anyIt("Abgleich|Nie" in it), "... in the interface's language " & $names()
  setUiLanguage("en")
  accessKeep = was
  run(3)
  check h3 >= h1 + 2 * FontH, "a long title goes on in lines, the row higher (" & $h1 & ", " & $h3 & ")"

# ---- emoji: one low and wide is one, two the system has not joined are not (Naqra's 1) -------------------------

block:
  let was = emojiDrawn
  proc fake(cluster: string; size: int): EmojiPixels {.nimcall.} =
    # (a system lays each out 38 wide; the car and the bed cover a low part of it)
    let n = if cluster == "\u{1F9D1}\u200D\u{1F680}": 2 else: 1
    let low = cluster in ["\u{1F697}", "\u{1F6CF}\uFE0F"]
    let w = 38 * n
    var px = newSeq[uint32](w * 48)
    for y in (if low: 24 else: 6) ..< 42:
      for x in 1 ..< w - 1: px[y * w + x] = 0xFFFFCC00'u32
    result = emojiCut(w, 48, px)
  emojiDrawn = fake
  setColorEmoji(false)
  setColorEmoji(true)
  check emojiOf("\u{1F600}") > 0, "a face: in color"
  check emojiOf("\u{1F697}") > 0 and emojiOf("\u{1F6CF}\uFE0F") > 0, "a car, a bed, low and wide: in color"
  check emojiOf("\u{1F9D1}\u200D\u{1F680}") == 0, "two pictures the system has not joined: not one"
  emojiDrawn = was
  setColorEmoji(false)
  setColorEmoji(true)

# ---- a keyboard: from one field to the next, put away, unlocked (Naqra's 3 and 5) ------------------------------

block:
  imeHear("field\t0\t1\t2\t1\t3\t3\tcom.example\tName")
  check imeChanged() and not imeField().again and imeField().lines, "a field: another one"
  imeHear("field\t0\t1\t2\t17\t3\t3\tcom.example\tName")
  check imeField().again and imeField().lines, "... the same one told again"
  imeHear("hidden\x01finger\t3\t-1\t0\t0\t5")
  var kinds: seq[ImeTouch]
  for f in imeFingers(): kinds.add f.kind
  check kinds == @[itGone, itCancel], "put away is itGone, a system gesture itCancel " & $kinds
  check imeUnlocked() and not imeUnlockedNow(), "unlocked"
  imeHear("unlocked")
  check imeUnlockedNow(), "... just now, told"
  imeTried = "Sohar\u{1F600}"
  imeTriedAt = imeTried.len
  var t = "x"
  check imeAfter(1, t) and t == "" and imeAfter() == "", "nothing after the end of the text"
  check imeBefore(2, t) and t == "r\u{1F600}" and imeBefore(100) == imeTried, "the letters before the caret"
  imeTriedAt = 0
  check imeBefore(5, t) and t == "" and imeAfter(3, t) and t == "Soh", "... none before the start, three after it"
  imeTried = ""
  check imeBefore() == "" and imeAfter() == "", "an empty box"
  let d = imeFilesDir()
  check dirExists(d) and d.startsWith(home), "a folder both runs read: " & d.replace(home, "")

# ---- a slider and a switch in the app's colors, drawn by the look (Now Playing's 3); control()'s face (its 4) ---

block:
  let pink = color(230, 40, 120)
  let mine = ControlStyle(keepLook: true, face: paint(color(250, 210, 226)), selected: paint(pink), knob: paint(color(255, 225, 238)))
  var level = 50
  var on = true
  var off = false
  var tinted = false
  var sr, tr0, tr1: Rect
  view = proc () =
    fill(rect(0, 0, W, H), ui.theme.window)
    styled(sliderStyle, if tinted: mine else: ControlStyle()):
      styled(switchStyle, if tinted: mine else: ControlStyle()):
        slider(level, 0, 100, w = 200)
        sr = ui.lastRect
        toggle("On", on)
        tr0 = ui.lastRect
        toggle("Off", off)
        tr1 = ui.lastRect
    label "After"
  proc close(a: uint32; c: Color; by = 70): bool =
    abs(int((a shr 16) and 255) - int(c.r)) < by and abs(int((a shr 8) and 255) - int(c.g)) < by and
      abs(int(a and 255) - int(c.b)) < by
  proc some(r: Rect; c: Color; by = 40): int =
    for y in r.y ..< r.y + r.h:
      for x in r.x ..< r.x + r.w:
        if close(px(x, y), c, by): inc result
  for look in UiLook:
    setLook(look)
    glassEffect = true
    tinted = false
    run(40)
    let (own, places) = (pixels, (sr, tr0, tr1))
    let accent = ui.theme.accent
    tinted = true
    run(40)
    check (sr, tr0, tr1) == places and ui.theme.accent == accent, $look & ": kept, a slider and a switch where they were"
    let left = rect(sr.x + 20, sr.y, 40, sr.h)
    if look != lookClassic:                  # (3.1's track is not filled)
      # (Gloss shades it: darker at its top, lighter at its foot)
      let n = some(left, pink, if look == lookGloss: 110 else: 40)
      check n >= 60, $look & ": the slider's filled part in the style's color (" & $n & ")"
    check some(rect(tr0.x, tr0.y, 40, tr0.h), pink) >= 60, $look & ": the switch that is on too"
    # (drawn by the look: every pixel that is the window's in one is in the other)
    var apart = 0
    for y in sr.y ..< tr1.y + tr1.h:
      for x in 0 ..< 220:
        let i = y * W + x
        if (own[i] and 0xFFFFFF'u32) != px(W - 5, y) and px(x, y) == px(W - 5, y) or
           (own[i] and 0xFFFFFF'u32) == px(W - 5, y) and px(x, y) != px(W - 5, y): inc apart
    # (3.1's switch, the Web look's knobs are the window's white: colored now)
    check apart < 40 or look in {lookClassic, lookWeb}, $look & ": the look's own shapes (" & $apart & " pixels of another)"
  # (Liquid Glass: its knob swells into glass while it is held, as without the style)
  setLook(lookGlass)
  var swollen: array[2, int]
  for k in 0 .. 1:
    tinted = k == 1
    level = 50
    run(30)
    let rest = pixels
    let cx = sr.x + sr.w div 2
    down(cx, sr.y + sr.h div 2)
    run(6)
    for y in max(0, sr.y - 12) ..< sr.y + sr.h + 12:
      for x in cx - 40 .. cx + 40:
        if pixels[y * W + x] != rest[y * W + x]: inc swollen[k]
    up(cx, sr.y + sr.h div 2)
    run(4)
  check glassFx() and swollen[0] > 300 and abs(swollen[0] - swollen[1]) < swollen[0] div 3,
        "held, its knob swells into glass with the style too " & $swollen

block:
  setLook(lookClassic)
  var hit: Hit
  var liked = false
  var pressed = 0
  let face = ControlStyle(face: paint(color(200, 220, 255)), hover: paint(color(150, 190, 255)),
                          pressed: paint(color(60, 90, 200)), selected: paint(color(220, 30, 90)), radius: 999)
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    hit = control(idOf("like"), rect(100, 100, 40, 40), label = "Like", checked = liked, style = face)
    if hit.clicked:
      liked = not liked
      inc pressed
  move(300, 300)
  run(3)
  let rest = px(120, 120)
  move(120, 120)
  run(3)
  let over = px(120, 120)
  down(120, 120)
  run(2)
  let held = px(120, 120)
  up(120, 120)
  run(3)
  check pressed == 1 and rest == 0xC8DCFF and over == 0x96BEFF and held == 0x3C5AC8 and px(120, 120) == 0xDC1E5A,
        "control(style =): its face at rest, under the pointer, held, checked"
  check px(101, 101) == 0xFFFFFF and px(300, 300) == 0xFFFFFF, "... round"

# ---- a button with a glyph that is off: its words once, as one of words alone has them (Rate Monitor's 36) ------

block:
  var plain, glyphed, at: Rect
  view = proc () =
    fill(rect(0, 0, W, H), ui.theme.window)
    button("Refresh rates", accent = true, enabled = false)
    plain = ui.lastRect
    button("Refresh rates", glyphPic(nfRefresh), accent = true, enabled = false)
    glyphed = ui.lastRect
    at = rect(20, 200, 200, 40)
    buttonAt("off", at, "Refresh rates", enabled = false)
  for look in [lookGlass, lookGloss, lookHarmony, lookLumen]:
    for dark in [false, true]:
      setLook(look)
      ui.theme = if dark: lookSchemes(look).dark else: lookSchemes(look).light
      run(20)
      let tw = textWidth("Refresh rates")
      # (the words in the button of words alone; the same ones, somewhere in the other)
      let x0 = plain.x + (plain.w - tw) div 2
      proc apart(dx, dy: int): int =
        for y in plain.y + plain.h div 2 - 6 .. plain.y + plain.h div 2 + 6:
          for x in x0 ..< x0 + tw:
            let (a, b) = (px(x, y), px(x + dx, y + dy))
            for k in 0 .. 2:
              if abs(int((a shr (8 * k)) and 255) - int((b shr (8 * k)) and 255)) > 24:
                inc result
                break
      var least = high(int)
      for dy in glyphed.y - plain.y - 1 .. glyphed.y - plain.y + 2:
        for dx in glyphed.x - x0 .. glyphed.x + glyphed.w - tw - x0: least = min(least, apart(dx, dy))
      check least <= 6, $look & (if dark: ", dark" else: "") & ": the words of a glyph's button drawn once (" & $least & " pixels apart)"

# ---- a phone's menu: a row that opens another as the others (Qaws' 7) ------------------------------------------

block:
  setTouchScreen(true)
  view = proc () =
    fill(rect(0, 0, W, H), ui.theme.window)
    popupMenu "rows":
      discard menuItem "Move to space"
      submenu "Move to space":
        discard menuItem "Work"
      discard menuItem "Move to space"
  for look in [lookHarmony, lookGlass, lookGloss]:
    setLook(look)
    run(4)
    openPopupMenu("rows", 40, 40)
    run(30)
    # (where the words of each row begin; the hairlines over the second and the third)
    var starts: seq[int]
    var lines = 0
    let ink = ui.theme.text
    for i in 0 .. 2:
      var first = W
      for y in 40 + 44 * i + 10 .. 40 + 44 * i + 38:
        for x in 44 ..< 200:
          let p = px(x, y)
          if abs(int(p and 255) - int(ink.b)) < 60 and abs(int((p shr 8) and 255) - int(ink.g)) < 60:
            first = min(first, x)
      starts.add first
    check starts[0] < W and starts[1] == starts[0] and starts[2] == starts[0], $look &
          ": a row that opens a menu begins where the others do " & $starts
    key KeyEsc
    run(4)
  setTouchScreen(false)
  setLook(lookGlass)

# ---- away: the rest's work done once, nothing due after it (Qaws' 2) --------------------------------------------

var rested = 0
block:
  onRest(proc () {.nimcall.} = inc rested)
  for how in ["paused", "hidden"]:
    view = proc () = label "Playing"
    run(3)
    invalidate()
    run(2)
    rested = 0
    queue.add Event(kind: if how == "paused": AppPauseEvent else: WindowHiddenEvent)
    run(2)
    harness.ticks += 1100                          # (a second away: the processor's frame let go of)
    run(3)
    let due = frameWaitMs()
    harness.ticks += restTrimMs
    run(2)
    let after = frameWaitMs()
    harness.ticks += restDeepMs
    run(2)
    check due > 100 and rested == 1 and after > 1000 and frameWaitMs() == -1, how &
          ": at rest once, then nothing is due (" & $due & ", " & $after & ", " & $frameWaitMs() & ")"
    queue.add Event(kind: if how == "paused": AppResumeEvent else: WindowShownEvent)
    run(3)

proc gluePost(channel, event, data: cstring) {.importc: "retro_glue_post", cdecl.}

# ---- a wake at the end of a slice of the wait (Qaws' 3); a package's posts wake, none is looked for --------------

block:
  view = proc () = label "Waiting"
  run(4)
  harness.ticks += restTrimMs + 100
  run(2)
  harness.ticks += restDeepMs + 100
  run(2)
  doAssert frameWaitMs() == -1, $frameWaitMs()
  var slices {.global.}, polls {.global.} = 0
  let poll = proc (): bool {.nimcall.} =
    inc polls
    false
  idlePollers.add poll
  let (wait0, stop0) = (inputRelays.waitEvent, inputRelays.interruptWaitEvent)
  inputRelays.interruptWaitEvent = proc () {.gcsafe.} = discard
  inputRelays.waitEvent = proc (e: var Event; t: int; fl: set[InputFlag]): bool =
    # (a driver that waits: the third slice woken from another thread near its end)
    inc slices
    if slices > 20: return false
    os.sleep(max(1, min(t, 50) - 5))
    if slices == 3: interruptWaitEvent()
    harness.ticks += max(1, min(t, 50))
    false
  slices = 0
  doAssert beginFrame()
  view()
  endFrame()
  (inputRelays.waitEvent, inputRelays.interruptWaitEvent) = (wait0, stop0)
  idlePollers.delete(idlePollers.find(poll))
  check slices in 3 .. 4 and polls >= 2, "woken near the end of a slice of the wait: a frame then (" & $slices & " slices)"

block:
  let before = idlePollers.len
  var got: seq[string]
  onGlue("v09951", proc (event, data: string) = got.add event & ":" & data)
  check idlePollers.len == before, "a package's events: nobody looks for them 20 times a second"
  gluePost("v09951", "key", "next")
  run(1)
  check got == @["key:next"], "... one comes with the frame its post wakes"

# ---- a status bar's icon (Qaws' 5) ------------------------------------------------------------------------------

block:
  proc bytesText(b: seq[byte]): string =
    for x in b: result.add char(x)
  # (a bell of an icon's front layer: red, in the middle of a clear square; its shape in white, as large as fits)
  let b = newBitmap(108, 108)
  for y in 0 ..< 108:
    for x in 0 ..< 108:
      if (x - 54) * (x - 54) + (y - 54) * (y - 54) < 400: b.px[y * 108 + x] = 0xFFD02020'u32
  let icon = decodePng(bytesText(statusIconPng(b.encodePng.toBytes)))
  var wide = 0
  var white = true
  for x in 0 ..< 96:
    if icon.px[48 * 96 + x] shr 24 > 128: inc wide
  for p in icon.px:
    if (p and 0xFFFFFF) != 0xFFFFFF: white = false
  check icon.w == 96 and wide in 84 .. 90 and white and icon.px[0] shr 24 == 0, "an icon's front layer as a shape in white, " &
        $wide & " of 96 wide"
  for p in b.px.mitems: p = 0xFF204080'u32
  check statusIconPng(b.encodePng.toBytes).len == 0, "a square of a picture: none"

# ---- the screen's verdicts kept between starts, trials that end (Ramsa TV's 1) ---------------------------------

proc finger(s: var LateStart; hz: float; n: int; toGlass, span: float) =
  ## (a finger of `n` inputs: each frame on the glass so long after its input, after its refresh)
  s.pressed(true, 1000 / hz)
  for i in 0 ..< n + 3: s.onGlass(toGlass + (if s.now: -4.0 else: 0.0), span + (if s.now: -4.0 else: 0.0), 1000 / hz, s.now)

block:
  var s = LateStart()
  var g = GlassPace()
  for i in 0 ..< 3: s.finger(120, 30, 25, 20)
  check s.verdict == pvKept, "a screen it helps on: kept"
  check verdictsText(s, g).startsWith("late 8.333 kept "), "its verdict as text: " & verdictsText(s, g).strip
  var n = LateStart()
  check verdictsFrom(n, g, verdictsText(s, g)) == 1, "read back by the next start"
  n.pressed(true, 1000 / 120)
  check n.verdict == pvKept and n.lateWhy == lwSooner and abs(n.times.without - 25) < 0.2, "... kept from its first finger, its times known"
  n.pressed(true, 1000 / 60)
  check n.verdict == pvTrying, "... at that rate alone"
  for bad in ["", "late", "late x kept 1 2", "late 8.33 maybe 1 2", "late 8.33 kept 1", "glass 0.1 kept 1", "late nan kept 1 2"]:
    var x = LateStart()
    doAssert verdictsFrom(x, g, bad) == 0, bad
  check true, "a damaged file: nothing taken"
  # (a queue's verdicts, both rates)
  var q = GlassPace()
  check verdictsFrom(s, q, "glass 8.333 given 17.0\nglass 16.667 kept 30.0\n") == 2, "the queue's verdicts read"
  discard q.due(1000 / 120)
  check q.verdict == pvGivenUp, "... taken out as the screen has that rate"
  discard q.due(1000 / 60)
  check q.verdict == pvKept and "glass 8.333 given" in verdictsText(LateStart(), q), "... and the other"

block:
  # (every frame begun late a refresh too late: three of them are enough)
  var s = LateStart()
  var fingers = 0
  while s.verdict == pvTrying and fingers < 50:
    inc fingers
    s.pressed(true, 1000 / 120)
    for i in 0 ..< 33: s.onGlass(25 + (if s.now: 8.4 else: 0.0), 20 + (if s.now: 8.4 else: 0.0), 1000 / 120, s.now)
  check s.verdict == pvGivenUp and fingers <= 5 and s.missed == 3, "a screen it is late on: given up after " & $s.missed &
        " frames, " & $fingers & " fingers"
  # (taps: a few inputs each)
  var t = LateStart()
  fingers = 0
  while t.verdict == pvTrying and fingers < 50:
    inc fingers
    t.finger(120, 2, 25, 20)
  check t.verdict != pvTrying and fingers <= 14, "short fingers: judged after " & $fingers

# ---- letters learnt: how long since each was drawn (Ramsa TV's 6) -----------------------------------------------

block:
  setLook(lookGlass)
  let was = learnLetters
  setLearnLetters(true)
  letters.setLen(0); letterAges.setLen(0); letterSlots.setLen(0)
  lettersOld = 0; lettersAt = 0; lettersNew = 0
  var page = 0
  view = proc () =
    if page == 1: label "Quick zebras jump", 1.35
    if page == 2: label "0123456789", 1.6
  dropDrawingCaches()
  run(2)
  let had = letters.len
  page = 1
  run(2)
  page = 2
  run(2)
  let both = letters.len - had
  check both > 15 and lettersLearnt().new == letters.len, "two pages' letters learnt: " & $both
  let first = lettersText()
  # (the next run: made ahead, one page of the two opened)
  proc nextRun(data: string; open: int): string =
    page = 0
    letters.setLen(0); letterAges.setLen(0); letterSlots.setLen(0)
    lettersNew = 0
    dropDrawingCaches()
    run(2)
    lettersFrom(data)
    while lettersWaiting() > 0: discard prepareLetters(50)
    page = open
    run(3)
    lettersText()
  let second = nextRun(first, 1)
  check second.len == first.len, "none lost"
  proc ages(data: string): seq[int] =
    var at = 6 + 5 * ord(data[5])
    while at + 8 <= data.len:
      result.add ord(data[at + 7])
      at += 8
  check ages(second)[0] == 0 and ages(second)[^1] == 1 and ages(second).countIt(it == 1) >= 8,
        "the page opened first, the other a run older"
  var d = second
  for i in 0 ..< 12: d = nextRun(d, 1)
  check ages(d).max == 0 and d.len < second.len, "one not opened for twelve runs: its letters gone (" &
        $(second.len div 8) & " to " & $(d.len div 8) & ")"
  # (a full list gives the longest unused up for a new one)
  var full = "RNLT2" & second[5 .. 5 + 5 * ord(second[5])]
  for i in 0 ..< LettersMost:
    let k = uint64(i mod 60000) or (uint64(200 + i div 60000) shl 27) or (uint64(if i < 100: 9 else: 0) shl 56)
    for b in 0 .. 7: full.add char((k shr (8 * b)) and 0xFF)
  letters.setLen(0); letterAges.setLen(0); letterSlots.setLen(0)
  lettersNew = 0
  lettersFrom(full)
  let filled = letters.len
  learnLetter(12345'u64 or (999'u64 shl 27))
  check filled == LettersMost and letters.len == LettersMost and letters[^1] == (12345'u64 or (999'u64 shl 27)) and
        lettersLearnt().new >= 1, "a full list of " & $filled & " learns still"
  letters.setLen(0); letterAges.setLen(0); letterSlots.setLen(0)
  lettersOld = 0; lettersAt = 0; lettersNew = 0
  setLearnLetters(was)

# ---- letters ready as a page glides (Ramsa TV's 5) -----------------------------------------------------------

block:
  startFrameReport()
  setLook(lookGlass)
  var top = 0
  view = proc () =
    # (a page that moves 14 a frame: its lines a view ahead are noted as it draws)
    noteMotion()
    pushClip(rect(0, 0, W, H))
    for i in 0 ..< 400:
      let y = i * 26 - top
      if y > -H and y < 2 * H:
        text(10, y, "Line " & $i & " " & chr(ord('A') + i mod 26) & chr(ord('a') + i * 7 mod 26) & " " & $(i * 7919),
             ui.theme.text, style(size = 1.0 + float(i mod 7) * 0.15))
    popClip()
    ui.redraw = true
  run(3)
  proc madeNow(): int =
    # (`run(1)`: the frame that moved and one after it)
    for f in lastFrames()[^2 .. ^1]:
      for c in f.counters:
        if c.name == "CPU glyphs rendered": result += int(c.value)
  proc glide(ahead: bool): float =
    setTextAhead(ahead)
    dropDrawingCaches()
    top = 0
    run(4)
    var n = 0
    for f in 0 ..< 60:
      top += 14
      run(1)
      n += madeNow()
    n / 60
  let without = glide(false)
  let with0 = glide(true)
  setTextAhead(true)
  # (a slow computer makes fewer ahead: GitHub's in 32 bits 2.9 of 5.0)
  check without > 4 and with0 < without * 0.7, "letters a frame of a gliding page makes: " & without.formatFloat(ffDecimal, 1) &
        " before, " & with0.formatFloat(ffDecimal, 1) & " made ahead between its frames"

# ---- background callbacks spread over the frames of a page that moves (Ramsa TV's 5) ---------------------------

block:
  let dir = home / "pictures"
  createDir(dir)
  for i in 0 ..< 6:
    let b = newBitmap(8, 8, 0xFF000000'u32 or uint32(i * 40))
    savePng(b, dir / ($i & ".png"))
  for moving in [true, false]:
    var ran = 0
    var order: seq[int]
    view = proc () =
      label "Page"
      if moving: noteMotion()
    proc ask(i: int) =
      discard pictureAsync(dir / ($i & ".png"), 8, 8, onDone = proc (r: var TaskResult) =
        order.add i
        inc ran
        let t0 = getMonoTime()
        while (getMonoTime() - t0).inMicroseconds < 3000: discard)
    harness.ticks += 1000                   # (what the block before moved is still)
    run(4)
    for i in 0 ..< 6: ask(i)
    os.sleep(300)                            # (all six done meanwhile)
    var each: seq[int]
    var last = 0
    for f in 0 ..< 12:
      run(1)
      each.add ran - last
      last = ran
    check ran == 6 and order.len == 6, (if moving: "a page moving: " else: "still: ") & "all six callbacks run"
    if moving: check each.max <= 4 and each.countIt(it > 0) >= 2, "six callbacks of 3 ms, a page moving: over frames " & $each
    else: check each.countIt(it > 0) == 1, "... still: at once " & $each
  var named = 0
  for f in lastFrames():
    for s in f.spans:
      if s.name == "background work done: a picture's callback": inc named
  check named > 0, "... each named in the report"

# ---- the web engine's memory given back once no page is held (Ramsa TV's 2) -------------------------------------

when not defined(retroNoHtml):
  var webDid: seq[string]
  proc wShow(key: string; r: Rect; url: string; zoom: float) {.nimcall.} = webDid.add "show " & key
  proc wKey(key: string) {.nimcall.} = webDid.add "key " & key
  proc wNav(key: string; what: WebNav) {.nimcall.} = discard
  proc wRun(key, js: string) {.nimcall.} = discard
  proc wAllow(key: string; hosts: seq[string]) {.nimcall.} = discard
  proc wTake(key: string): WebNativeState {.nimcall.} = WebNativeState(url: "https://a.test/", progress: 100)
  proc wPermit(key: string; allowed: set[WebPermission]) {.nimcall.} = discard
  block:
    registerWebEngine("resting", WebEngineProcs(show: wShow, hide: wKey, close: wKey, suspend: wKey, nav: wNav,
                                                run: wRun, allow: wAllow, take: wTake, snap: wKey, permit: wPermit))
    var shown = true
    view = proc () =
      label "Page"
      if shown: discard webView("https://a.test/", 200, key = "a", engineName = "resting")
    run(3)
    check webPagesHeld() == 1, "one page held"
    shown = false
    run(3)
    check webPagesHeld() == 1 and not webSuspended("a"), "... behind: held still"
    webLetGo()
    check webPagesHeld() == 0 and webSuspended("a"), "webLetGo: put to sleep, none held"
    shown = true
    run(3)
    check webPagesHeld() == 1 and not webSuspended("a"), "shown again: back"
    shown = false
    run(2)
    webClose("a")
    proc told(): int =
      for f in lastFrames():
        for s in f.spans:
          if s.name == "system: the web engine told to give its memory back": inc result
    let before = told()
    run(3)
    check webPagesHeld() == 0 and told() == before, "closed: not at once"
    harness.ticks += 5100
    run(3)
    check told() == before + 1, "... but five seconds later, once"
    harness.ticks += 5100
    run(3)
    check told() == before + 1, "... and no more"

removeDir(home)
echo "test_v09951: ", passed, " checks passed"
