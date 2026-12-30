## retroui/ime -- (0.99.50) an app that is a keyboard: Android's input method, its keys drawn by the kit.
##
## `retroapk --ime` builds it. The one program runs in two places, each a process of its own: in the
## keyboard's window, over whatever app the user writes in (`isIme()` true), and as an ordinary app opened
## from its icon -- its settings, how to turn it on. An ordinary page of buttons is a keyboard already: a
## finger down before the last one is up lets that one go, so letters come as fast as two thumbs type.
##
## .. code-block:: nim
##   import retroui, retroui/ime
##
##   app "My Keys", 400, 260:
##     if not isIme():
##       if imeState() == isOff: label "Turn My Keys on:"
##       if button("Keyboards..."): openImeSettings()
##       if button("Choose"): chooseIme()
##     else:
##       row:
##         for k in ["q", "w", "e", "r", "t", "y"]:
##           if button(if imeCapital(): k.toUpperAscii else: k): imeCommit(k)
##       row:
##         if button("Space"): imeCommit(" ")
##         if button("Delete"): imeBackspace()
##         if button("Enter"): imeEnter()
##
## A keyboard that follows each finger itself -- holds, flicks, two keys at once -- reads `imeFingers`.
## `imeField` says what is being written in (a number, an address, a password: then nothing is to be
## learned) and what Enter does there. Settings: kept in `imeFilesDir` (both processes read it, and before the
## phone is unlocked too), then `tellIme`; the keyboard reads them again when `imeTold` has something.
##
## After a restart the keyboard types the phone's password (0.99.51): `imeUnlocked` is false until then, and the
## app's own files -- `dataDir`, learned words -- cannot be read; `imeUnlockedNow` says when they can.
##
## A screen reader (0.99.58) is told of the keys as TalkBack wants them: the finger that explores hears each key, the
## one it is lifted from is typed, or typed by a double tap, as its user chose. Buttons are told by themselves; a key you
## draw is told by `accessNode(arButton, "a", id, r)`, one that does more when held with the state `asExpandable`. The
## press comes as any finger's, in `imeFingers` too. In a password box the keys keep their names: Android has the
## reader decide what is said aloud there.
##
## On a computer the same page runs in a window and writes in a field of its own (`imeTried`): a keyboard is
## made and tried there, then built for the phone. `RETRO_IME=1` starts it as the keyboard.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/strutils
import std/unicode except strip
import core, gfx
import uirelays/[input, services, target]

when androidApp or defined(retroAndroidMock): from std/os import createDir
else: from std/os import getEnv, createDir, `/`

const service = (androidApp or defined(retroAndroidMock)) and defined(retroIme)   # (the mock: tests/android_mock)

type
  ImeField* = object
    ## The box the keyboard writes in (`imeField`).
    kind*: KeyboardKind        ## the keys it asks for: letters, digits, a mail address...
    enter*: KeyboardEnter      ## what Enter does there: a new line, Next, Search, Send...
    caps*: KeyboardCaps        ## when it asks for capitals (`imeCapital`: whether one is next)
    lines*: bool               ## it takes several lines
    secret*: bool              ## a password: nothing of it kept, shown or suggested
    private*: bool             ## nothing typed there is to be learned (a private browser window)
    plain*: bool               ## no suggestions wanted
    dark*: bool                ## the phone is in its dark colors
    again*: bool               ## (0.99.51) the same box told again -- its kind, the colors or the screen changed --, not
                               ## another one
    name*: bool                ## (0.99.54) it is for a person's name: nothing there to correct
    app*: string               ## the app it is in (its package)
    hint*: string              ## the box's gray words
    caret*, anchor*: int       ## where the caret is, and the other end of what is chosen (UTF-16's count)

  ImeTouch* = enum
    itDown, itMove, itUp, itCancel,   ## a finger comes down, moves, is lifted; all let go of (a system gesture)
    itGone                            ## (0.99.51) the keyboard was put away: none is down any more

  ImeFinger* = object
    ## What one finger did (`imeFingers`).
    kind*: ImeTouch
    id*: int                   ## which finger: the same from down to up
    x*, y*: int                ## where, in the page's pixels
    at*: int                   ## when, ms

  ImeState* = enum
    isOff,      ## not turned on in the phone's list of keyboards
    isOn,       ## turned on, another one in use
    isChosen    ## the keyboard in use

when service:
  var uirelays_service {.importc, nodecl.}: cint
  {.emit: "extern int uirelays_service;".}

let asIme = when service: uirelays_service != 0
            elif androidApp or defined(retroAndroidMock): false
            else: getEnv("RETRO_IME") == "1"

proc isIme*(): bool = asIme
  ## This run of the program is the keyboard (its window over another app); false: the app opened from
  ## its icon. On a computer `RETRO_IME=1` makes it the keyboard, its field `imeTried`.

var
  field = ImeField(kind: kbText, lines: true, caps: kcSentences)
  fresh = false                    # (a new field this frame)
  fingers: seq[ImeFinger]
  words: seq[string]               # (what the app's other process told)
  asked: JavaAsked
  locked = false                   # (the phone not unlocked yet since it started)
  opened = false                   # (unlocked, this frame)
  toShow = 0                       # (2: its window waits for a picture; 1: this frame draws it)
  imeTried*: string                ## The field on a computer: what the keyboard has written.
  imeTriedAt*: int                 ## ... and its caret (bytes)

proc call(what: string; arg = ""): string {.discardable.} =
  when service:
    if asIme: return systemCall("ime." & what, arg)
  ""

proc units(s: string): int =
  ## (as Android counts letters: an emoji two)
  for r in s.runes: inc result, (if int(r) > 0xFFFF: 2 else: 1)

# ---- what the service heard ----

proc num(s: string): int = (try: parseInt(s) except ValueError: 0)

proc take(s: string) =
  let p = s.split('\t')
  template flag(f, bit: int): bool = (f and bit) != 0
  case p[0]
  of "field":
    if p.len < 9: return
    let f = num(p[4])
    field = ImeField(kind: KeyboardKind(clamp(num(p[1]), 0, ord(high(KeyboardKind)))),
                     enter: KeyboardEnter(clamp(num(p[2]), 0, ord(high(KeyboardEnter)))),
                     caps: KeyboardCaps(clamp(num(p[3]), 0, ord(high(KeyboardCaps)))),
                     lines: flag(f, 1), secret: flag(f, 2), private: flag(f, 4), plain: flag(f, 8), dark: flag(f, 32),
                     again: flag(f, 16), name: flag(f, 64), caret: num(p[6]), anchor: num(p[5]), app: p[7], hint: p[8])
    fresh = true
    ui.redraw = true
  of "caret":
    if p.len < 3: return
    field.anchor = num(p[1])
    field.caret = num(p[2])
    ui.redraw = true
  of "finger":
    if p.len < 6: return
    var x = num(p[3]) div zoom
    if ui.rtl: x = ui.w - 1 - x
    fingers.add ImeFinger(kind: ImeTouch(clamp(num(p[1]), 0, 3)), id: num(p[2]), x: x, y: num(p[4]) div zoom, at: num(p[5]))
  of "told": words.add p[^1]
  of "draw": toShow = 2
  of "hidden":
    # (0.99.51: said once no other field follows; before, at each change of field, and as `itCancel`)
    fingers.add ImeFinger(kind: itGone, id: -1)
    ui.redraw = true
  of "unlocked":
    locked = false
    opened = true
    ui.redraw = true
  else: discard

proc imeHear*(said: string) =
  ## (what Android's service says, as RetroIme.java writes it; the tests' too)
  for s in said.split('\x01'):
    if s.len > 0: take(s)

if asIme:
  setBareWindow(true)                   # (its window is the keys alone: no title bar)
  beginFrameHooks.add proc () {.nimcall.} =
    fresh = false
    opened = false
    fingers.setLen(0)
    when service:
      if toShow == 1:
        toShow = 0
        call("drawn")                   # (the frame before is on the screen: the window may show)
      if askJava(asked): imeHear(call("heard"))
      if toShow == 2:
        toShow = 1
        ui.redraw = true
when service:
  if asIme:
    setGpuApis([gaGl])                  # (Android's own views have OpenGL in the process: no second driver)
    locked = call("open") == "0"

# ---- the keyboard's side ----

proc imeField*(): ImeField = field
  ## What the keyboard writes in now.

proc imeChanged*(): bool = fresh
  ## Another field, this frame: a page of digits left, a word begun forgotten. (`imeField().again`: the same
  ## one told again.)

proc imeUnlocked*(): bool = not locked
  ## (0.99.51) The phone was unlocked since it started. False: the keyboard is typing its password or PIN after a
  ## restart, and only `imeFilesDir` can be read -- `dataDir` is an empty folder until then.

proc imeUnlockedNow*(): bool = opened
  ## (0.99.51) ... it was just now, this frame: what is in `dataDir` (learned words) can be read.

iterator imeFingers*(): ImeFinger =
  ## What each finger did since the last frame, in order -- for keys of one's own; the kit's buttons
  ## need none of it. (On a computer: none; the mouse is `ui.mouseDown`.)
  for f in fingers: yield f

proc imeText(before, after: int; text: string) =
  ## (on a computer: the field of its own)
  let a = max(0, imeTriedAt - before)
  let b = min(imeTried.len, imeTriedAt + after)
  imeTried = imeTried[0 ..< a] & text & imeTried[b .. ^1]
  imeTriedAt = a + text.len
  ui.redraw = true

proc imeCommit*(text: string) =
  ## `text` written at the caret, in place of what is chosen and of what was being composed.
  if text.len == 0: return
  when service: call("commit", text)
  else: imeText(0, 0, text)

proc imeCompose*(text: string) =
  ## A word not settled yet, underlined in the box: said again as it grows, `imeCommit` puts the last one
  ## in its place, `imeSettle` leaves it as it is. (On a computer: nothing.)
  when service: call("compose", text)

proc imeSettle*() =
  ## What was being composed stays as it is.
  when service: call("settle")

proc imeReplace*(old, by: string) =
  ## `old`, the text just before the caret, taken back and `by` put in its place, in one step: a
  ## correction, a suggestion picked.
  when service: call("replace", $units(old) & "\t0\t" & by)
  else: imeText((if imeTried[0 ..< imeTriedAt].endsWith(old): old.len else: 0), 0, by)

proc imeKey*(key: KeyCode; times = 1) =
  ## A key of a real keyboard: the arrows, Home, End, Tab, Delete, Escape...
  let code = case key
    of KeyBackspace: 67
    of KeyDelete: 112
    of KeyEnter: 66
    of KeyTab: 61
    of KeySpace: 62
    of KeyEsc: 111
    of KeyUp: 19
    of KeyDown: 20
    of KeyLeft: 21
    of KeyRight: 22
    of KeyHome: 122
    of KeyEnd: 123
    of KeyPageUp: 92
    of KeyPageDown: 93
    of KeyA .. KeyZ: 29 + ord(key) - ord(KeyA)
    of Key0 .. Key9: 7 + ord(key) - ord(Key0)
    else: 0
  if code == 0 or times <= 0: return
  when service: call("key", $code & "\t" & $min(times, 200))
  else:
    for _ in 1 .. times:
      case key
      of KeyBackspace: imeText((if imeTriedAt > 0: imeTried[0 ..< imeTriedAt].toRunes[^1].size else: 0), 0, "")
      of KeyDelete: imeText(0, (if imeTriedAt < imeTried.len: imeTried.runeLenAt(imeTriedAt) else: 0), "")
      of KeyEnter: imeText(0, 0, "\n")
      of KeyLeft: imeTriedAt -= (if imeTriedAt > 0: imeTried[0 ..< imeTriedAt].toRunes[^1].size else: 0)
      of KeyRight: imeTriedAt += (if imeTriedAt < imeTried.len: imeTried.runeLenAt(imeTriedAt) else: 0)
      of KeyHome: imeTriedAt = 0
      of KeyEnd: imeTriedAt = imeTried.len
      else: discard

proc imeBackspace*(times = 1) = imeKey(KeyBackspace, times)
  ## The letter before the caret -- or what is chosen -- taken back.

proc imeEnter*() =
  ## Enter as the field means it: its Next, Search or Send done, else a new line.
  when service: call("enter")
  else: imeText(0, 0, "\n")

proc imeBefore*(letters: int; text: var string): bool =
  ## (0.99.51) The text before the caret, at most so many letters of it, in `text`; false when the app gave no
  ## answer -- `text` is empty then, and says nothing of the box. Asked of the app, which may take its time:
  ## when a word begins or the caret was moved, not at each key.
  result = true
  when service:
    text = call("before", $letters)
    if text == "\0":
      text = ""
      result = false
  else:
    text = imeTried[0 ..< imeTriedAt]
    let n = text.runeLen
    if n > letters: text = text[text.runeOffset(n - max(0, letters)) .. ^1]

proc imeAfter*(letters: int; text: var string): bool =
  ## (0.99.51) ... and after it.
  result = true
  when service:
    text = call("after", $letters)
    if text == "\0":
      text = ""
      result = false
  else:
    text = imeTried[imeTriedAt .. ^1]
    if text.runeLen > letters: text.setLen(text.runeOffset(max(0, letters)))

proc imeBefore*(letters = 100): string =
  ## The text before the caret, at most so many letters of it; "" too when the app gives no answer.
  discard imeBefore(letters, result)

proc imeAfter*(letters = 100): string =
  ## ... and after it.
  discard imeAfter(letters, result)

proc imeCapital*(): bool =
  ## A capital comes next, as the field asks (`ImeField.caps`): a sentence's start, a name's word.
  when service: field.caps != kcNone and call("caps") == "1"
  else:
    let s = imeTried[0 ..< imeTriedAt].strip(leading = false, chars = {' '})
    s.len == 0 or s[^1] in {'\n', '.', '?', '!'} and (s[^1] == '\n' or s.len < imeTriedAt)

proc imeHide*() =
  ## The keyboard put away.
  when service: call("hide")

proc imeNext*() =
  ## The user's next keyboard (a globe key).
  when service: call("next")

proc imeTap*(long = false) =
  ## The tap in the hand a key gives, as the phone is set; `long`: a held key's.
  when service: call("tap", if long: "long" else: "")

proc setImeHeight*(tall: int; wide = 0) =
  ## The keyboard's height in dp, the phone upright and (`wide`) on its side; 0 as the kit has it: a
  ## third of the screen, half of it. Kept.
  when service: call("height", $max(0, tall) & "\t" & $max(0, wide))

proc setImeGround*(c: Color) =
  ## The color round the keys: the phone's bar under them takes it, and the window before its first picture.
  when service: call("ground", toHex((int(c.r) shl 16) or (int(c.g) shl 8) or int(c.b), 6))

proc openImeApp*() =
  ## The app itself opened from its keyboard: its settings.
  when service: call("app")

proc imeTold*(): seq[string] =
  ## What the app told its keyboard since the last look (`tellIme`).
  result = words
  words.setLen(0)

proc imeFilesDir*(): string =
  ## (0.99.51) A folder both runs of the app read and write -- the keyboard's and its settings page's --, before the
  ## phone is unlocked too: the look of the keys, the languages. Never what the user wrote: it is not under
  ## the phone's lock. (On a computer a folder in the app's own.)
  when androidApp or defined(retroAndroidMock): result = systemCall("ime.files", "")
  else: result = dataDir(appIdent) / "ime"
  if result == "\0": result = ""
  if result.len > 0:
    try: createDir(result)
    except OSError, IOError: discard

# ---- the app's side ----

proc imeState*(): ImeState =
  ## Whether the user turned this keyboard on, and uses it. (On a computer: on.)
  when androidApp: ImeState(clamp(num(systemCall("ime.state", "")), 0, 2))
  else: isOn

proc openImeSettings*() =
  ## The phone's list of keyboards, where the user turns it on.
  when androidApp: discard systemCall("ime.list", "")

proc chooseIme*() =
  ## The phone's own question: which keyboard to use.
  when androidApp: discard systemCall("ime.choose", "")

proc tellIme*(text: string) =
  ## Words for the keyboard, running in its own process: "the settings changed". It reads them with
  ## `imeTold`; when it is not running, nobody does -- it reads the settings as it starts.
  when androidApp: discard systemCall("ime.tell", text.replace('\t', ' '))
  else: words.add text
