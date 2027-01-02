## 0.99.63: how far two fingers turned (Daftar), a touch pad's pinch, a snack bar's edge, the app woken at a time,
## a word the keyboard holds, exceptions left behind, what moves at the screen's own rate and its even clock.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/[math, sequtils, strutils, times, atomics, os]
import retroui
import retroui/[notifyat, richedit, codeedit]
import retroui/uirelays/[input, screen, exits]
import harness
from std/monotimes import getMonoTime, MonoTime

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("0.99.63", W, H)

template frames(n: int; body: untyped) =
  for _ in 1 .. n:
    doAssert beginFrame()
    body
    endFrame()
    ticks += 16

# ---- two fingers turned ------------------------------------------------------------------------------------------
proc fingers(ph: GesturePhase; angle: float; far = 100.0; scale = 1.0; cx = 300.0; cy = 200.0) =
  ## (two fingers `far` from their middle, the line between them at `angle`, clockwise)
  let (x, y) = (cos(angle) * far, sin(angle) * far)
  queue.add Event(kind: GestureEvent, phase: ph, x: int(cx), y: int(cy), scale: scale.float32,
                  fingers: [float32(cx - x), float32(cy - y), float32(cx + x), float32(cy + y)])

proc near(a, b: float): bool = abs(a - b) < 0.003

block turned:
  var seen: seq[float]
  template go(ph: GesturePhase; angle: float; far = 100.0; scale = 1.0) =
    fingers(ph, angle, far, scale)
    frames 1: seen.add ui.turn
  go(gsBegin, 0.5)
  check ui.turn == 0 and ui.gesturing, "two fingers down: nothing turned"
  # (a pinch that trembles)
  for i in 1 .. 10: go(gsChange, 0.5 + (if i mod 2 == 0: 0.08 else: -0.08), 100 + float(i) * 10, 1.05)
  check seen.allIt(it == 0), "a plain pinch turns nothing"
  frames 1: check ui.pinch == 1, "... and the frame after it has no pinch left"
  seen.setLen(0)
  # (turned on purpose: from the slack on, with no jump)
  for i in 0 .. 20: go(gsChange, 0.5 + float(i) * 0.05)
  check near(seen[^1], 1.0 - TurnSlack), "turned by one radian, less the slack: " & $seen[^1]
  var most = 0.0
  for i in 1 .. seen.high: most = max(most, abs(seen[i] - seen[i - 1]))
  check most < 0.06, "... with no jump as it begins (" & $most & " a step at most)"
  # (back through the beginning: no slack again)
  for i in countdown(20, -20): go(gsChange, 0.5 + float(i) * 0.05)
  check near(seen[^1], -1.0 - TurnSlack), "... and back the other way, the same hold kept"
  go(gsEnd, 0.5 - 1.0)
  check near(seen[^1], -1.0 - TurnSlack) and not ui.gesturing, "lifted: the frame that says so has the whole turn"
  frames 1: discard
  check ui.turn == 0, "... the next has none"

block around:
  # (past half a turn: the angle between them goes from pi to -pi)
  fingers(gsBegin, 3.0)
  frames 1: discard
  for i in 1 .. 100: fingers(gsChange, 3.0 + float(i) * 0.1)
  frames 1: discard
  var t = 0.0
  frames 1:
    t = ui.turn
  check near(t, 10.0 - TurnSlack), "a turn and a half more: counted on (" & $t & ")"
  fingers(gsEnd, 13.0)
  frames 2: discard
  fingers(gsBegin, 1.0)
  frames 1: discard
  fingers(gsChange, 1.05)
  frames 1: check ui.turn == 0, "the next two fingers begin again"
  fingers(gsEnd, 1.05)
  frames 2: discard

block mirrored:
  # (an interface right to left: a picture turns the way the fingers do all the same)
  ui.rtl = true
  fingers(gsBegin, 0.0)
  frames 1: discard
  fingers(gsChange, 0.5)
  frames 1: check near(ui.turn, 0.5 - TurnSlack), "right to left: clockwise is clockwise"
  check ui.fingers[0].x > ui.fingers[1].x, "... the fingers' places mirrored with the interface"
  fingers(gsEnd, 0.5)
  frames 2: discard
  ui.rtl = false

block whose:
  let card = rect(200, 100, 200, 200)
  var angle = 0.3
  var at = 0.0
  template page() =
    frames 1:
      if pinchIn(card): at = angle + ui.turn
  fingers(gsBegin, 0.0)
  page()
  fingers(gsChange, 0.4)
  page()
  check near(at, 0.3 + 0.4 - TurnSlack), "a card turned by the fingers that came down on it"
  fingers(gsEnd, 0.4)
  page()
  frames 1: discard

block touchPad:
  var p: PadPinch
  queue.add p.padPinch(gsBegin, 300, 200)
  frames 1: discard
  check p.on and ui.gesturing and ui.pinchFrom == point(300, 200), "a touch pad's pinch: about the pointer"
  for i in 1 .. 10: queue.add p.padPinch(gsChange, 0, 0, scale = 1.05, turn = 0.04)
  var (scale, turn) = (0.0, 0.0)
  frames 1: (scale = ui.pinch; turn = ui.turn)
  check near(scale, pow(1.05, 10)) and near(turn, 0.4 - TurnSlack), "... spread and turned: " & $scale & ", " & $turn
  let d = hypot(ui.fingers[1].x - ui.fingers[0].x, ui.fingers[1].y - ui.fingers[0].y)
  check near(d / 200, pow(1.05, 10)), "... its two fingers made round it, for what follows them"
  queue.add p.padPinch(gsChange, 0, 0, dx = 30, dy = -10)
  frames 1: check near(ui.panDX, 30) and near(ui.panDY, -10) and ui.pinchX == 330, "... and moved"
  queue.add p.padPinch(gsEnd, 0, 0)
  frames 1: discard
  check not p.on and not ui.gesturing, "... lifted"

# ---- a snack bar over a dark side bar (Jamra) -----------------------------------------------------------------------
block:
  for look in [lookGloss, lookGlass, lookLumen]:
    for dark in [false, true]:
      setLook(look, dark)
      showSnackbar("Moved to the trash")
      frames 3:
        fill(rect(0, 0, ui.w, ui.h), color(40, 40, 42))
        discard snackbar()
      let r = ui.overlayNow
      let (edge, card) = (px(r.x + r.w div 2, r.y), px(r.x + r.w - 6, r.y + r.h div 2))
      check (edge and 255) > (card and 255) + 20, $look & (if dark: ", dark" else: "") & ": its edge is seen on the dark (" &
            $(edge and 255) & " round " & $(card and 255) & ")"
      hideSnackbar()
      frames 2: discard
  setLook(lookClassic)

# ---- the app woken at a time (Ramsa TV) ---------------------------------------------------------------------------
var woken {.global.}: Atomic[int]
var whose {.global.}: array[8, char]
block:
  onAppWoken(proc (tag: string) {.nimcall, gcsafe.} =
    for i, c in tag: whose[i] = c
    discard woken.fetchAdd(1))
  wakeAppAt(getTime() + initDuration(hours = 1), "later")
  check "later" in notifyAtTags(), "set for later"
  frames 2: discard
  check woken.load == 0, "... and not done now"
  wakeAppAt(getTime() - initDuration(seconds = 1), "rec9")
  frames 2: discard
  for i in 1 .. 200:
    if woken.load > 0: break
    os.sleep(10)
  check woken.load == 1 and whose[0] == 'r' and whose[3] == '9', "its time came: the work done, with its tag"
  frames 2: discard
  check "rec9" notin notifyAtTags() and woken.load == 1, "... once"
  cancelWakeApp("later")
  check "later" notin notifyAtTags(), "one taken away"

# ---- a word a phone's keyboard still holds, as a screen reader hears it --------------------------------------------
# (Android 8's Gboard: every letter typed was held as a word being written, and TalkBack was told of it at the space)
block:
  let (word, sees) = (accessWordToo, keyboardSees)
  accessKeep = true
  var one = "say "
  var rich = richDoc("one\ntwo")
  var code = "let x = 1"
  var which = 0
  template all(n: int) =
    frames n:
      case which
      of 0: edit one
      of 1: discard richEdit(rich, 120)
      else: discard codeEdit(code, 5)
      if ui.focus == 0: ui.focus = ui.lastId
  proc told(): tuple[text: string; caret, a, b: int] =
    for n in accessTree:
      if n.role in {arTextField, arTextArea}: return (n.value, n.caret, n.selA, n.selB)
  proc holds(s: string) = queue.add Event(kind: TextEditingEvent, composing: s, x: s.len)
  proc types(s: string) =
    for c in s:
      var e = Event(kind: TextInputEvent)
      e.text[0] = c
      queue.add e
  for box in 0 .. 2:
    which = box
    ui.focus = 0
    accessWordToo = true
    all 4
    let was = told()
    let name = ["a text box", "a rich text", "code"][box]
    holds "ab"
    all 1
    let now = told()
    check now.text == was.text[0 ..< was.a] & "ab" & was.text[was.b .. ^1], name & ": the word held is in what is told: " & now.text
    check now.caret == was.a + 2 and now.a == now.caret and now.b == now.caret, "... the caret behind it"
    types "ab"
    all 1
    check told() == now, "... and settled nothing changes: no letter is said twice"
    holds "q"
    all 1
    accessWordToo = false
    all 1
    check told() == now, "... a computer's input method says its own"
    holds ""
    all 1
  # (a tablet's keyboard: a key pressed while a word is held -- the word stayed at the caret and went with it)
  keyboardSees = true
  proc press(k: KeyCode; mods: set[Modifier] = {}) =
    queue.add Event(kind: KeyDownEvent, key: k, mods: mods)
    queue.add Event(kind: KeyUpEvent, key: k)
  for (k, mods, text, at) in [(KeyLeft, {}, "say hello", 8), (KeyHome, {}, "say hello", 0), (KeyBackspace, {}, "say hell", 8),
                              (KeyA, {CtrlPressed}, "say hello", 9)]:
    for box in 0 .. 2:
      which = box
      (one, rich, code) = ("say ", richDoc("say "), "say ")
      ui.focus = 0
      all 3
      press KeyEnd
      all 2
      holds "hello"
      all 2
      press k, mods
      all 3
      let now = told()
      check now.text == text and now.caret == at, ["a text box", "a rich text", "code"][box] & ", " & $k & ": \"" & now.text & "\", at " & $now.caret
      check ui.composing.len == 0, "... and nothing held any more"
  one = "ab"
  code = "ab"
  keyboardSees = sees
  check one == "ab" and code.startsWith("ab"), "the texts themselves as they were typed"
  accessWordToo = word
  accessKeep = false
  frames 1: discard

# ---- what moves, at the screen's own rate ---------------------------------------------------------------------------
block:
  var hz = 60
  var asked = 0
  windowRelays.refreshRate = proc (): int = (inc asked; hz)
  proc turnAt(rate: int): int =
    ## (how long a frame that asks for the next one waits, on a screen of `rate` a second)
    hz = rate
    ticks += 3000                  # (the screen asked about again)
    frames 40: wakeIn(16)          # (light frames: the kit sees it has the time)
    result = ui.wakeAt - ui.now
  if getEnv("RETRO_SCREEN_HZ") == "" and getEnv("RETRO_WAKE_FLOOR") == "":
    check turnAt(60) == 16, "a screen of 60 Hz: a frame each 16 ms"
    check turnAt(0) == 16, "... and one whose rate is not known"
    let quick = turnAt(144)
    if frameWork() < 3.5:
      check quick == 6, "a screen of 144 Hz: each 6 ms, not 16 (" & $quick & ")"
      check turnAt(240) in [4, 16], "one of 240 Hz: each 4 while the frames are that light"
      hz = 144
      ticks += 3000
      frames 3: wakeIn(16)
      frames 1: wakeIn(100)
      check ui.wakeAt - ui.now == 100, "... a clock that ticks slower is left alone"
      asked = 0
      frames 60: wakeIn(16)
      check asked <= 1, "... and the system is asked about its screen now and then, not each frame (" & $asked & ")"
    check turnAt(60) == 16, "the window dragged to a 60 Hz screen: 16 again"
    frames 20: discard
    asked = 0
    ticks += 9000
    frames 5: discard
    check asked == 0, "nothing moves: nothing asked"
  windowRelays.refreshRate = nil

proc monoMs(): int = int(monotimes.ticks(getMonoTime()) div 1_000_000)

block:
  # (a test's own clock: exactly as it says)
  frames 5: check ui.nowFine == float(ui.now), "the even clock is the app's where time is made up"
  # (the system's: frames 7 ms apart, each begun a little early or late)
  let kept = inputRelays.getTicks
  inputRelays.getTicks = proc (): int = int(monoMs())
  var last = 0.0
  var (back, off) = (0, 0.0)
  for i in 1 .. 60:
    os.sleep(5 + i mod 3)
    doAssert beginFrame()
    if i > 3:
      if ui.nowFine < last: inc back
      off = max(off, abs(ui.nowFine - float(ui.now)))
    last = ui.nowFine
    endFrame()
  check back == 0, "time never goes back on it"
  check off < 30, "... nor away from the app's (" & $off & " ms at most)"
  inputRelays.getTicks = kept

# ---- exceptions Nim leaves behind -----------------------------------------------------------------------------------
# (an `except` branch that calls a proc that raises never lets go of the one it caught: docs/nim-bugs.md, 17)
block:
  proc refuse(s: string) = raise newException(IOError, s)
  proc read(): int =
    try: result = parseInt("no number")
    except ValueError as e: refuse("refused: " & e.msg)
  proc many(n: int) =
    for _ in 1 .. n:
      try: discard read()
      except IOError: discard
  letGoOfCaught()
  let before = getOccupiedMem()
  many(200_000)
  letGoOfCaught()
  check getCurrentException() == nil and getOccupiedMem() - before < 200_000, "200,000 files refused: nothing of them held (" &
        $((getOccupiedMem() - before) div 1024) & " KB)"
  let mine = newException(ValueError, "the one an error's window shows")
  setCurrentException(mine)
  many(3)
  letGoOfCaught(mine)
  check getCurrentExceptionMsg() == "the one an error's window shows", "... and one being shown is kept"
  setCurrentException(nil)

echo "test_v09963: ", passed, " ok"
