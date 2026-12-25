## 0.99.50's: a font unpacked while the busy box would draw its words (Naqra's 1), a picture's part and a
## turned picture where they belong in a mirrored window (its 2).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, math]
import retroui
import retroui/typeset {.all.}
import retroui/[busy, richedit, codeedit]
import retroui/uirelays/input
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
putEnv("RETRO_GPU", "cpu")
themeFade = 0
setLook(lookClassic)

# ---- a font unpacked while the busy box would draw (Naqra's 1) ---------------------------------------------
# (the unpacking tells the busy box now and then that it goes on; the box's words ask for a font, whose lock
# the unpacking holds: neither ever ended. What the hook does here is count: held, it is not called)

var view1 = proc () = label "Page"
view = view1
startApp("v09950", W, H)
run(3)
block:
  let was = busyHook
  var ticks {.global.} = 0
  busyHook = proc () {.nimcall.} = inc ticks
  fontFiles[fIcons] = nil                 # (as when its thread has not begun: a service's first emoji)
  soon[fIcons] = -1
  for id in [fSerif, fMono, fIcons]:
    check faceBytes(id).len > 1000, "a face unpacked (" & $id & ")"
  check ticks == 0, "no word of the busy box while the fonts' lock is held (" & $ticks & ")"
  busyHook = was

# ---- a picture's part and a turned one in a mirrored window (Naqra's 2) -------------------------------------

block:
  let pic = newBitmap(20, 20)
  for i in 0 ..< pic.px.len: pic.px[i] = (if i mod 20 < 10: 0xFFFF0000'u32 else: 0xFF0000FF'u32)   # red, then blue
  pic.opaque = true
  changed(pic)
  var how = 0
  view = proc () =
    case how
    of 0: drawBitmapPart(pic, rect(0, 0, 20, 20), 100, 60, 40, 40, smooth = false)
    of 1: drawBitmapTurned(pic, 100, 60, 40, 40, angle = PI, smooth = false)
    of 2: drawBitmapMesh(pic, 1, 1, [(80.0, 40.0), (120.0, 40.0), (80.0, 80.0), (120.0, 80.0)], smooth = false)
    else:
      unmirrored(rect(80, 40, 40, 40)):
        drawBitmapPart(pic, rect(0, 0, 20, 20), 100, 60, 40, 40, smooth = false)
  proc seen(): tuple[first, last, w: int; left: uint32] =
    ## (where the picture is on the screen, along the line through its middle, and its left half's color)
    result.first = -1
    for x in 0 ..< W:
      let c = px(x, 60)
      if c == 0xFF0000 or c == 0x0000FF:
        if result.first < 0:
          result.first = x
          result.left = c
        result.last = x
        inc result.w
  for (dir, rtl) in [("left to right", false), ("right to left", true)]:
    setRightToLeft(rtl)
    for k, what in ["a part of a picture", "a turned one", "a mesh's", "one drawn unmirrored"]:
      how = k
      invalidate()
      run(3)
      let s = seen()
      let at = if rtl: W - 120 else: 80
      check s.w in 38 .. 41 and abs(s.first - at) <= 1 and s.left == (if k == 1: 0x0000FF'u32 else: 0xFF0000'u32),
            dir & ": " & what & " is where its box is, not turned round " & $s
  setRightToLeft(false)
  view = view1
  run(2)

# ---- what a phone's keyboard sees of the text it types in (Naqra's 4) ----------------------------------------

block:
  let t = textAround("One. 😀 two", 9, 9)
  check t.before == "One. 😀" and t.after == " two" and t.start == 7 and t.chosen == "",
        "the text before the caret and after it, counted as Android counts (an emoji two): " & $t
  let c = textAround("سلام عليكم", 8, 0)
  check c.chosen == "سلام" and c.before == "" and c.start == 0 and c.after == " عليكم", "what is chosen: " & $c
  var long = ""
  for i in 0 ..< 3000: long.add "é"
  let m = textAround(long, 3000, 3000, start = 5)
  check m.start == 5 + 1500, "a long text: how far into it the caret is: " & $m.start
  check m.before.len <= 1202 and m.after.len <= 1202 and m.after.len > 1100 and (ord(m.before[0]) and 0xC0) != 0x80,
        "... and no letter cut in two at its start"

const
  white = color(255, 255, 255)
  black = color(0, 0, 0)
let caretInk = 0x000000'u32
block:
  keyboardSees = true
  ui.touch = true                 # (a phone's: nothing takes the keys by itself)
  var note = "Hello there. how are you"
  var name = "Ali"
  var pin = "1234"
  var letter: RichDoc
  letter = richDoc("First line\nSecond one")
  var code = "echo 1"
  var rs: array[5, Rect]
  let form = proc () =
    editArea note, 4
    rs[0] = ui.lastRect
    textKeyboard(kbText, caps = kcWords)
    edit name
    rs[1] = ui.lastRect
    edit pin, password = true
    rs[2] = ui.lastRect
    richEdit letter, height = 60
    rs[3] = ui.lastRect
    codeEdit code, lines = 3
    rs[4] = ui.lastRect
  view = form
  ui.focus = 0
  ui.textFocusWanted = false
  run(2)
  click(rs[0], dx = 30)
  run(2)
  key(KeyEnd, {CtrlPressed})
  run(2)
  check aroundTold.before == note and aroundTold.after == "", "a box of several lines: the keyboard sees its text: " & $aroundTold
  check CapSentences in keyboardFlagsNow(), "... and puts a capital at a sentence's start"
  typeText("?")
  run(2)
  check aroundTold.before == "Hello there. how are you?" and aroundTold.start == 25, "typed in: seen too"
  key(KeyA, {CtrlPressed})
  run(2)
  check aroundTold.chosen == note and aroundTold.start == 0, "all of it chosen: seen as chosen"
  click(rs[1], dx = 30)
  run(2)
  check aroundTold.before & aroundTold.after == "Ali" and CapWords in keyboardFlagsNow() and
        CapSentences notin keyboardFlagsNow(), "a name's box: its own text, a capital at each word as it asked"
  click(rs[2], dx = 30)
  run(2)
  check aroundTold == TextAround() and WantSecret in keyboardFlagsNow(), "a password: nothing told"
  click(rs[3], dx = 30, dy = 8)
  run(2)
  key(KeyEnd, {CtrlPressed})
  run(2)
  check aroundTold.before == "First line\nSecond one" and aroundTold.start == 21 and CapSentences in keyboardFlagsNow(),
        "formatted text: the paragraphs round the caret: " & $aroundTold
  click(rs[4], dx = 60, dy = 8)
  run(2)
  check keyboardWanted() and WantLetters in keyboardFlagsNow() and CapSentences notin keyboardFlagsNow() and
        aroundTold.before & aroundTold.after == code, "a code editor: a phone's keyboard comes up, letters as typed"
  key(KeyEnd, {CtrlPressed})
  run(2)

  # what it composes, drawn in the text: the words after it are not covered
  proc compose(s: string) =
    queue.add Event(kind: TextEditingEvent, composing: s, x: s.len)
    run(2)
  proc inkIn(r: Rect): int =
    for y in r.y ..< r.y + r.h:
      for x in r.x ..< r.x + r.w:
        if px(x, y) == caretInk: inc result
  note = "ab wwwwww"
  click(rs[0], dx = 30)
  run(2)
  key(KeyHome, {CtrlPressed})
  run(2)
  let before = inkIn(inset(rs[0], 3))
  compose("mmmm")
  let during = inkIn(inset(rs[0], 3))
  check note == "ab wwwwww" and during > before + 20, "a word being composed is laid in the text, which goes on after it: " &
        $(before, during)
  check aroundTold.before == "" and aroundTold.after == note, "... and is not told of as the text's"
  compose("")
  check abs(inkIn(inset(rs[0], 3)) - before) <= 16, "... taken back: the text as it was"      # (its caret blinks)
  # at a line's end: the line breaks as it will
  note = ""
  while textWidth(note & "word ") < rs[0].w - 30: note.add "word "
  run(2)
  key(KeyEnd, {CtrlPressed})
  run(2)
  let second = rect(rs[0].x + 3, rs[0].y + 3 + lineHeight(), rs[0].w div 2, lineHeight())
  let none = inkIn(second)
  compose("composed")
  check none == 0 and inkIn(second) > 20, "... at a line's end it goes to the next line, whole: " & $(none, inkIn(second))
  typeText("composed")
  run(2)
  check note.endsWith("word composed"), "... and is the text once settled"
  for (k, what) in [(3, "formatted text"), (4, "a code editor")]:
    click(rs[k], dx = 60, dy = 8)
    run(2)
    key(KeyEnd, {CtrlPressed})
    run(2)
    let a = inkIn(inset(rs[k], 3))
    compose("mmmm")
    check inkIn(inset(rs[k], 3)) > a + 20, what & ": a word being composed is seen: " & $(a, inkIn(inset(rs[k], 3)))
    compose("")
  keyboardSees = false
  ui.touch = false
  view = view1
  run(2)

# ---- a key and a press after letters that came with them ---------------------------------------------------
# (a barcode reader sends its digits and Enter at once: the box took Enter first, then the digits)

block:
  var code = ""
  var sent: seq[string]
  var boxR, sendR: Rect
  view = proc () =
    edit code
    boxR = ui.lastRect
    if entered(): sent.add code
    if button("Send"): sent.add "pressed " & code
    sendR = ui.lastRect
  run(2)
  click(boxR, dx = 30)
  run(2)
  proc letters(s: string) =
    ## (as a system's queue has them: one key told of, then all of them)
    queue.add Event(kind: KeyDownEvent, key: KeyNone)
    for c in s:
      var e = Event(kind: TextInputEvent)
      e.text[0] = c
      queue.add e
  letters("4006381")
  key(KeyEnter)
  run(3)
  check sent == @["4006381"], "letters and Enter that came together: the letters first: " & $sent
  letters("22")
  key(KeyBackspace)
  letters("3")
  run(3)
  check code == "400638123", "... and Backspace after them takes the last of them: " & code
  letters("9")
  click(sendR)
  run(3)
  check sent[^1] == "pressed 4006381239", "... a press after them too: " & sent[^1]
  view = view1
  run(2)

# ---- text in a color that shows a part of itself (Naqra's 5) ------------------------------------------------

block:
  proc darkest(r: Rect): int =
    result = 255
    for y in r.y ..< r.y + r.h:
      for x in r.x ..< r.x + r.w: result = min(result, int(px(x, y) and 255))
  var a = 255
  view = proc () =
    fill(rect(0, 0, W, H), white)
    text(40, 40, "HIT", withAlpha(black, a), style(bold = true, size = 3))
    text(40, 120, "HIT", withAlpha(black, a), style(size = 2, underline = true))
    textCells(40, 180, "HIT", withAlpha(black, a), style(mono = true, bold = true, size = 3), 40)
    textOutlined(40, 240, "HIT", withAlpha(white, 0), withAlpha(black, a), style(bold = true, size = 3), 3)
  for (alpha, want) in [(255, 0), (128, 127), (60, 195)]:
    a = alpha
    invalidate()
    run(3)
    for (what, r) in [("bold", rect(40, 40, 200, 60)), ("underlined", rect(40, 120, 200, 40)),
                      ("in cells", rect(40, 180, 200, 60)), ("outlined", rect(40, 240, 200, 60))]:
      check abs(darkest(r) - want) <= 2, "text " & what & " at " & $alpha & " of 255: " & $darkest(r)
  # (joined letters lie on each other where they join: laid down once, no darker there)
  let was = view
  view = proc () =
    fill(rect(0, 0, W, H), white)
    text(40, 40, "\u0633\u0644\u0627\u0645\u0651 \u0645\u0633\u0642\u0637", withAlpha(black, a), style(size = 4))
  a = 100
  invalidate()
  run(3)
  check abs(darkest(rect(20, 30, 500, 120)) - 155) <= 2, "Arabic words, faint: as faint where their letters join: " &
        $darkest(rect(20, 30, 500, 120))
  view = was
  # (an engraved copy, 0: nothing at all)
  a = 0
  invalidate()
  run(3)
  check darkest(rect(30, 30, 300, 300)) == 255, "at 0: nothing"

# ---- Enter after typing in a box with a list ------------------------------------------------------------------
# (a whole path typed in the path bar and Enter: the list of its folders opened, the folder did not. It was
# hidden from the tests, which typed and pressed in one frame, as no hand does)

block:
  let root = getEnv("TMPDIR", getTempDir()) / "retro-v09950"
  createDir(root / "box")
  createDir(root / "other")
  var path = root
  var bar: Rect
  var editNow = false
  view = proc () =
    let ev = pathBar(path, key = "v09950", editNow = editNow)
    editNow = false
    bar = ui.lastRect
    if ev.go.len > 0: path = ev.go
  invalidate()
  run(2)
  for (words, there) in [(root / "box", root / "box"), (root / "other", root / "other")]:
    down(bar.x + bar.w - 8, bar.y + 5)
    run()
    up(bar.x + bar.w - 8, bar.y + 5)
    run()
    typeText(words)
    run(3)
    key(KeyEnter)
    run(2)
    check path == there, "a path typed, then Enter: gone to: " & path
  editNow = true
  run(2)
  key(KeyEnter)
  run(2)
  check not ui.overlayOwner and ui.overlay.w == 0 and path == root / "other", "Enter with nothing typed: the path as it was, no list"
  removeDir(root)

  var city = ""
  var saved, listed = 0
  view = proc () =
    comboEdit(city, ["Muscat", "Sohar"], w = 160)
    bar = ui.lastRect
    if ui.overlay.w > 0: inc listed
    if button("Save", isDefault = true): inc saved
  invalidate()
  run(2)
  down(bar.x + 10, bar.y + 5)
  run()
  up(bar.x + 10, bar.y + 5)
  run(2)
  listed = 0
  key(KeyEnter)
  run(2)
  check listed > 0 and saved == 0, "Enter in an empty one: its whole list"
  key(KeyEsc)
  run(2)
  typeText("Nizwa")
  run(3)
  key(KeyEnter)
  run(2)
  check city == "Nizwa" and saved == 1, "Enter after a name typed: the default button's: " & city & " " & $saved

# ---- emoji in their own colors (Naqra's 6) ------------------------------------------------------------------

block:
  const face = "\u{1F600}"
  const couple = "\u{1F468}\u200D\u{1F469}"
  check emojiEnd([0x1F468, 0x200D, 0x1F469, 65], 0) == 3 and emojiEnd([0x1F1F4, 0x1F1F2, 0x1F1F4], 0) == 2 and
        emojiEnd([0x31, 0xFE0F, 0x20E3], 0) == 3 and emojiEnd([0x31, 0x32], 0) == 0 and
        emojiEnd([0x2764], 0) == 0 and emojiEnd([0x2764, 0xFE0F], 0) == 2 and emojiEnd([0x1F600, 0xFE0E], 0) == 0 and
        emojiEnd([0x1F44D, 0x1F3FD, 0x41], 0) == 2 and emojiEnd([0x623], 0) == 0,
        "where an emoji ends: people joined, a flag, a key's cap, a tone of skin; a letter's look left a letter"
  check useEmojiFont(currentSourcePath().parentDir / "data" / "fonts" / "EmojiTest.ttf"), "a font of emoji read"
  forgetPictures()
  var words = "Aa " & face & " b"
  var a = 255
  var big = 2.0
  view = proc () =
    fill(rect(0, 0, W, H), white)
    text(100, 60, words, withAlpha(black, a), style(size = big))
  proc seen(): tuple[red, blue, green: int; box: Rect; ink: Rect] =
    ## (how much of each color there is, where the colors are, where the letters are)
    var (x0, y0, x1, y1) = (W, H, -1, -1)
    var (i0, i1) = (W, -1)
    for y in 0 ..< H:
      for x in 0 ..< W:
        let p = px(x, y)
        let (r, g, b) = (int(p shr 16) and 255, int(p shr 8) and 255, int(p) and 255)
        if max([r, g, b]) - min([r, g, b]) > 100:
          if r > 200 and g < 100: inc result.red
          elif b > 200 and r < 100: inc result.blue
          elif g > 150: inc result.green
          x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
        elif r < 100:
          i0 = min(i0, x); i1 = max(i1, x)
    result.box = rect(x0, y0, x1 - x0 + 1, y1 - y0 + 1)
    result.ink = rect(i0, 0, i1 - i0 + 1, 1)
  template shown(): untyped =
    invalidate()
    run(3)
    seen()
  let st = style(size = 2.0)
  let em = float(textWidth("b" & face & "b", st) - 2 * textWidth("b", st)) / 1.25
  let one = shown()
  check one.red > 100 and one.blue > 40, "a face in its colors: " & $one
  check abs(float(one.box.w) - 1.17 * em) <= 1.5 and one.box.w == one.box.h, "... as big as an emoji is: " & $one.box.w &
        " of an em of " & $em
  let before = 100 + textWidth("Aa ", st)
  check abs(one.box.x - before) <= 3 and one.ink.x < one.box.x and one.ink.x + one.ink.w > one.box.x + one.box.w,
        "... in its place between the letters: " & $one.box.x & " " & $before
  a = 100
  let faint = shown()
  check faint.red == 0 and px(one.box.x + 2, one.box.y + 2) == 0xFF9B9B'u32, "... faint in faint text: " &
        toHex(px(one.box.x + 2, one.box.y + 2))
  a = 255
  words = couple & "|"
  let two = shown()
  check two.green > 100 and two.red == 0 and two.blue == 0 and two.box.w == one.box.w, "people joined: one picture: " & $two
  words = "\u{1F468}\u200D\u{1F468}|"                  # (the font has no such couple)
  let apart = shown()
  check apart.red > 200 and apart.box.w > 2 * one.box.w, "... two the font has not joined: each its own: " & $apart
  words = "\u{1F1F4}\u{1F1F2}\u{1F44D}\u{1F3FD}"
  let flag = shown()
  check flag.green > 100 and flag.blue > 100 and flag.red == 0, "a flag, a thumb with its tone of skin: " & $flag
  words = "\u0633\u0644\u0627\u0645 " & face
  let ar = shown()
  check ar.red > 100 and ar.box.x + ar.box.w < ar.ink.x, "after Arabic words: at their left: " & $ar
  check textWidth("abc" & face, style(mono = true)) > textWidth("abc", style(mono = true)), "in every style"
  big = 1.0
  words = face
  let small = shown()
  check small.box.w in 13 .. 18 and small.red > 20, "small, in the interface's own text: " & $small.box.w
  setColorEmoji(false)
  let plain = shown()
  check plain.red + plain.blue + plain.green == 0 and not colorEmoji(), "setColorEmoji(false): in the text's ink"
  setColorEmoji(true)
  check emojiEnd([0x2B50], 0) == 0, "a star asks for no picture where a font has one"
  # (a letter no font has, on a system whose text has one font: the line is the kit's, not lost)
  words = "Ab \u{10FFFD}"
  if not systemLays:
    let lost = shown()
    check lost.ink.w > 10, "a line with a letter no font has is drawn, but for that letter"
  view = view1
  run(2)

echo "test_v09950: ", passed, " checks passed"
