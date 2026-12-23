## 0.99.42: a widget bound to a copy made in the frame is said in a debug build (`localIds`), and
## `keptCopy` gives the copy a place kept for what it stands for -- the kit's own forms with it;
## what Rate Monitor found: a scheme changed mid-frame, a picture taller than the window, a copy
## put where the user finds it, the fields in the app's style, "&" before a space, the picture
## of the next frame drawn.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, json, strutils]
import retroui
import retroui/[typeforms, dashboard, morecontrols, mobile, assistant]
import harness

var passed = 0
proc check(ok: bool; what: string) =
  if not ok:
    echo "FAILED: ", what
    quit 1
  inc passed

type
  Pick = enum pOne, pTwo, pThree
  Row = object
    count: int8
    ratio: float32
    pick: Pick

var
  keep = false
  row = Row(count: 3, ratio: 0.5, pick: pTwo)
  small: int8 = 7

fakeDriver()
startApp("v0.99.42", 420, 300)

# a check box bound to a copy made in the frame: said (a debug build looks; a release build not)
view = proc () =
  var copy = keep
  if checkbox("Copy", copy): keep = copy
run(2)
when defined(release): check localIds() == 0, "a release build does not look"
elif not defined(retroSanitized):    # (AddressSanitizer keeps it off the stack: not seen there)
  check localIds() > 0, "a copy made in the frame said"
# clicked, it still works -- under AddressSanitizer too (`-d:retroSanitized`: such a variable is
# somewhere else each frame, and its box is known by its place among the others)
click(ui.lastRect)
run(2)
check keep, "a check box bound to a copy made in the frame, clicked: on"

# the same through keptCopy: its place kept, not said, and it edits
let before = localIds()
view = proc () =
  let n = addr keptCopy(small, int(small))
  if intEdit(n[], w = 80): small = int8(n[])
run(2)
when not defined(retroSanitized): check localIds() == before, "a kept copy not said"
discard keptCopy(small, 5)
check keptCopy(small, 6) == 6, "the copy takes the value given each time"
check addr(keptCopy(small, 1)) == addr(keptCopy(small, 2)), "one place for one owner"
check addr(keptCopy(small, 1, "a")) != addr(keptCopy(small, 1, "b")), "`extra` tells copies apart"

# typed into: the field it stands for changed
view = proc () =
  let n = addr keptCopy(small, int(small))
  if intEdit(n[], w = 80): small = int8(n[])
run(1)
click(ui.lastRect)
run(1)
key(KeyEnd)
for _ in 0 ..< 3: key(KeyBackspace)
typeText("42")
key(KeyEnter)
run(3)
check small == 42, "typed into the kept copy: the int8 it stands for is 42 (" & $small & ")"

# formOf's numbers and lists: no copy said
let atForm = localIds()
view = proc () =
  discard formOf(row)
run(3)
check localIds() == atForm, "formOf's fields bound to kept copies (" & $(localIds() - atForm) & " said)"

# a scheme changed in the middle of a frame (`schemePair` at each frame's start, the choice made
# by a control later in it): the whole window takes it, and the fade ends (Rate Monitor: part of
# the window and Android's bars kept the old colors until the next input)
let lightS = harmonyScheme(color(0, 128, 114), color(244, 241, 234), color(22, 34, 36), false)
let darkS = harmonyScheme(color(0, 128, 114), color(244, 241, 234), color(22, 34, 36), true)
var useDarkNow = false
var flipAt = 3
themeFade = 220                  # (a test's run has none: the fade is what is looked at)
var frameN = 0
view = proc () =
  schemePair(lightS, darkS, followSystem = false, useDark = useDarkNow)
  label "Top"
  inc frameN
  if frameN == flipAt: useDarkNow = true      # (as a segmented in a sheet would, late in the frame)
  label "Bottom"
for _ in 0 ..< 6: run(1)
for _ in 0 ..< 60:
  sleep(20)
  run(1)
  if not themeFading(): break
check not themeFading(), "the fade to the scheme chosen ended"
check ui.theme == darkS, "the dark scheme is the window's"
let ground = px(W - 3, H - 3)
let want = (uint32(darkS.window.r) shl 16) or (uint32(darkS.window.g) shl 8) or uint32(darkS.window.b)
check ground == want, "the window's ground in the dark scheme's color (" & $ground & ", " & $want & ")"

themeFade = 0
ui.theme = lightS

proc inkRows(pic: Bitmap; y0, y1: int): int =
  ## (the pixels drawn -- not clear -- in rows y0 ..< y1, logical pixels)
  let s = max(1, pxScale)
  for y in y0 * s ..< min(pic.h, y1 * s):
    for x in 0 ..< pic.w:
      if (pic.px[y * pic.w + x] shr 24) > 0: inc result

# a picture taller than the window: laid out from its top left, a card's height settled in it
block:
  var pic: Bitmap
  view = proc () =
    pic = offscreen(200, 3 * H):
      beginSurfaceCard("Tall", key = "pic")
      for i in 0 .. 60: label "Row " & $i
      discard endSurfaceCard()
      fill(rect(10, 3 * H - 40, 40, 30), color(0, 0, 255))
  run(1)
  let s = max(1, pxScale)
  check pic != nil and pic.h == 3 * H * s, "a picture three windows tall"
  check inkRows(pic, 2 * H, 2 * H + 200) > 0, "drawn past the window's foot (the card's rows)"
  check pic.px[(3 * H - 25) * s * pic.w + 20 * s] == 0xFF0000FF'u32, "... to the picture's foot"
  # right to left: mirrored in the picture, not across the window (before: drawn outside it)
  setRightToLeft(true)
  view = proc () =
    pic = offscreen(200, 100):
      label "يمين"
  run(1)
  setRightToLeft(false)
  check inkRows(pic, 0, 100) > 0, "right to left: what it lays out is in the picture"

# a copy put where the user finds it (a desktop: the user's Pictures, a number when one is there)
block:
  let home = getTempDir() / "retro-v09942-home"
  removeDir(home)
  createDir(home / ".config")
  let (wasHome, wasXdg) = (getEnv("HOME"), getEnv("XDG_CONFIG_HOME"))
  putEnv("HOME", home)
  putEnv("XDG_CONFIG_HOME", home / ".config")
  let file = getTempDir() / "retro-v09942-card.png"
  writeFile(file, "picture")
  let first = copyToShared(file, sfPictures)
  let second = copyToShared(file, sfPictures, "card.png")
  let third = copyToShared(file, sfPictures, "card.png")
  putEnv("HOME", wasHome)
  putEnv("XDG_CONFIG_HOME", wasXdg)
  check first == home / "Pictures" / "retro-v09942-card.png" and readFile(first) == "picture",
        "copied into the user's Pictures (" & first & ")"
  check second == home / "Pictures" / "card.png", "named as asked"
  check third == home / "Pictures" / "card (2).png", "one of that name there: numbered"
  check copyToShared(getTempDir() / "retro-v09942-none.png").len == 0, "a file that is not there: none"
  removeDir(home)
  removeFile(file)

# the app's field style: a text box, a combo, a date field drawn in it; a menu button in buttonStyle;
# a card's own line
block:
  var t = "text"
  var c = 0
  var day = Date(year: 2026, month: 12, day: 20)
  var rs: array[4, Rect]
  let line = color(200, 30, 60)
  let face = color(20, 180, 90)
  view = proc () =
    styled(fieldStyle, ControlStyle(face: paint(color(250, 248, 243)), border: line, borderWidth: 2,
                                    selected: paint(line))):   # (the ring of one with the keys: the line's color)
      edit(t, w = 200)
      rs[0] = ui.lastRect
      discard combo(["One", "Two"], c, w = 200)
      rs[1] = ui.lastRect
      datePicker(day)
      rs[2] = ui.lastRect
    styled(buttonStyle, ControlStyle(face: paint(face))):
      discard menuButton("More", ["A", "B"])
      rs[3] = ui.lastRect
    beginSurfaceCard("Card", border = line, borderWidth = 2)
    label "In it"
    discard endSurfaceCard()
  run(2)
  let lineRgb = (uint32(line.r) shl 16) or (uint32(line.g) shl 8) or uint32(line.b)
  for i, what in ["a text box", "a combo box", "a date field"]:
    let r = rs[i]
    check px(r.x + r.w div 2, r.y) == lineRgb, what & " drawn in the field style: its line"
  let mr = rs[3]
  check px(mr.x + 3, mr.y + mr.h div 2) == ((uint32(face.r) shl 16) or (uint32(face.g) shl 8) or uint32(face.b)),
        "a menu button in buttonStyle"
  check px(ui.lastRect.x, ui.lastRect.y + ui.lastRect.h div 2) == lineRgb, "a card with a line of its own"

# "&" before a space is the word: no letter marked, nothing left out
check mnemonicOf("Hotels & resorts") == '\0', "no mnemonic in \"Hotels & resorts\""
check labelWidth("Hotels & resorts") == textWidth("Hotels & resorts"), "drawn with its \"&\""
check mnemonicOf("&Save & close") == 's', "\"&Save & close\": S marked"
check plainName("&Save & close") == "Save & close", "... read as \"Save & close\""

# text with both its alignment and its style named: one is meant (it compiles)
view = proc () =
  text(W div 2, 10, "Middle", color(0, 0, 0), align = alCenter, st = style(bold = true))
  text(W div 2, 30, "Middle", color(0, 0, 0), st = style(bold = true), align = alCenter)
run(1)

# the picture of the next frame drawn, even one that asks to be drawn again
block:
  var n = 0
  view = proc () =
    inc n
    fill(rect(0, 0, W, H), color(255, 0, uint8(n mod 200)))
    ui.redraw = true
  run(2)
  readFramePicture()
  var got: tuple[done: bool; picture: Bitmap]
  for _ in 0 ..< 6:
    run(1)
    got = framePictureRead()
    if got.done: break
  check got.done and got.picture != nil, "the next frame's picture read"
  let s = max(1, pxScale)
  check got.picture != nil and ((got.picture.px[(H div 2) * s * got.picture.w + (W div 2) * s] shr 16) and 255) == 255,
        "... what that frame drew"
  check not framePictureWanted(), "nothing more asked"

# a card floating over the page, the page in use (Rate Monitor's chat): a press on the card is the
# card's, the page under it takes none, the page beside it works as ever
block:
  var pageHits, cardHits, besideHits = 0
  var under, onCard, beside: Rect
  view = proc () =
    if button("Under the card", w = 300, h = 60): inc pageHits
    under = ui.lastRect
    if button("Beside", w = 120): inc besideHits
    beside = ui.lastRect
    floatCard(true, rect(20, 0, 240, 140), "float"):
      if button("On the card", w = 200): inc cardHits
      onCard = ui.lastRect
  run(3)
  click(onCard)
  run(2)
  check cardHits == 1 and pageHits == 0, "a press on the card's button is the card's (" & $cardHits & ", " &
        $pageHits & ")"
  click(rect(under.x + 200, under.y, 40, under.h), dx = 20)   # (the card's face over the page's button)
  run(2)
  check pageHits == 0, "the page's button under the card's face takes no press"
  click(beside)
  run(2)
  check besideHits == 1, "the page beside the card is in use"
  # closed: the page under where it was takes presses again
  view = proc () =
    if button("Under the card", w = 300, h = 60): inc pageHits
    under = ui.lastRect
  run(3)
  click(rect(under.x + 200, under.y, 40, under.h), dx = 20)
  run(2)
  check pageHits == 1, "the card gone, the page takes its presses there"

# a finger's drag that starts on the floating card scrolls what is in it, not the page under it
block:
  var pageY = 0
  var marker: Rect
  view = proc () =
    panel:
      label "Top of the page"
      marker = ui.lastRect
      for i in 0 ..< 60: label "Page line " & $i
    floatCard(true, rect(40, 60, 300, 200), "floatpan"):
      for i in 0 ..< 3: label "On the card " & $i
  ui.touch = true
  run(3)
  let y0 = marker.y
  proc swipeAt(x, ya, yb: int) =
    down(x, ya)
    run(1)
    for i in 1 .. 8:
      move(x, ya + (yb - ya) * i div 8)
      run(1)
    up(x, yb)
    run(3)
  swipeAt(120, 220, 90)                 # (on the card)
  check marker.y == y0, "a drag on the card does not scroll the page under it (" & $(y0 - marker.y) & ")"
  swipeAt(500, 400, 200)                # (beside it)
  check marker.y < y0, "a drag beside it scrolls the page"
  ui.touch = false
  discard pageY

# a box after a conversation is named by its hint, not by the label over the conversation
block:
  accessKeep = true
  var t = ""
  var named = ""
  view = proc () =
    label("Ask the assistant", bold = true)
    messageBubble("Hello", bkTheirs)
    messageBubble("Hi", bkMine)
    typingBubble("Thinking...")
    edit(t, hint = "Ask about your rates")
    for n in accessTree:
      if n.role == arTextField: named = n.name
  run(2)
  accessKeep = false
  check named == "Ask about your rates", "the box after the bubbles named by its hint (" & named & ")"

# a tool's line: its label and what it said, cut to one line
block:
  let rates = aiTool("get_rates", "The rates", [], proc (a: JsonNode): string = "x", label = "Read the rates")
  let c = newAiChat(AiSettings(), "", [rates])
  let long = "night 1: 120\nnight 2: 130\n" & repeat("more ", 400)
  check c.toolLine(AiCall(name: "get_rates", state: acDone, result: long)) == "Read the rates: night 1: 120...",
        "a long result: the label and its first line (" & c.toolLine(AiCall(name: "get_rates", state: acDone, result: long)) & ")"
  check c.toolLine(AiCall(name: "show_night", state: acRunning)) == "show night...", "no label: its name in words"
  check c.toolLine(AiCall(name: "get_rates", state: acDone, result: repeat("a", 200))).len < 100, "cut at 80 letters"
  c.close()

# Anthropic's answer as a stream: its events put together as the answer whole
block:
  let s = AiSettings(kind: akAnthropic, url: "http://x/v1/messages", model: "m", key: "k")
  check parseJson(chatRequest(s, "", [], [AiMessage(role: arUser, text: "hi")], stream = true).body){"stream"}.getBool,
        "asked as a stream"
  let sse = "event: message_start\ndata: {\"type\":\"message_start\",\"message\":{\"id\":\"m1\"}}\n\n" &
    "event: content_block_start\ndata: {\"type\":\"content_block_start\",\"index\":0,\"content_block\":{\"type\":\"text\",\"text\":\"\"}}\n\n" &
    "data: {\"type\":\"content_block_delta\",\"index\":0,\"delta\":{\"type\":\"text_delta\",\"text\":\"Your rate \"}}\n\n" &
    "data: {\"type\":\"content_block_delta\",\"index\":0,\"delta\":{\"type\":\"text_delta\",\"text\":\"is third.\"}}\n\n" &
    "data: {\"type\":\"content_block_start\",\"index\":1,\"content_block\":{\"type\":\"tool_use\",\"id\":\"t1\",\"name\":\"show_night\",\"input\":{}}}\n\n" &
    "data: {\"type\":\"content_block_delta\",\"index\":1,\"delta\":{\"type\":\"input_json_delta\",\"partial_json\":\"{\\\"night\\\": \"}}\n\n" &
    "data: {\"type\":\"content_block_delta\",\"index\":1,\"delta\":{\"type\":\"input_json_delta\",\"partial_json\":\"\\\"2026-12-24\\\"}\"}}\n\n" &
    "data: {\"type\":\"message_delta\",\"delta\":{\"stop_reason\":\"tool_use\"}}\n\n" &
    "data: {\"type\":\"message_stop\"}\n\n"
  let (m, err) = chatReply(akAnthropic, anthropicStreamed(sse))
  check err.len == 0 and m.text == "Your rate is third.", "its words put together (" & m.text & err & ")"
  check m.calls.len == 1 and m.calls[0].name == "show_night" and m.calls[0].args{"night"}.getStr == "2026-12-24",
        "its tool and the tool's arguments put together"
  let (_, err2) = chatReply(akAnthropic, anthropicStreamed(
    "data: {\"type\":\"error\",\"error\":{\"type\":\"overloaded_error\",\"message\":\"Overloaded\"}}\n\n"))
  check err2 == "Overloaded", "an error in the stream is the service's error (" & err2 & ")"

echo "test_v09942: ", passed, " checks passed"
