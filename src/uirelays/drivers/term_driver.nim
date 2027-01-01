## The app in a terminal (0.99.34): its window is the terminal's whole screen -- an app over SSH, in a
## tmux pane, on a machine with no display. The app draws into memory (`PixBuf`) and what changed
## goes to the terminal:
##
## - **Pictures** where the terminal draws them -- kitty's graphics protocol (kitty, WezTerm,
##   Ghostty, Konsole): the screen's own pixels, the frame sent in the stream -- through a file of
##   its own to kitty itself on this computer (the two frames before it taken away if unread).
##   (0.99.35) To kitty over a line (SSH): the frame once, then only the part that changed -- the
##   picture's frame edited in place --, each compressed (zlib, where the system has it).
## - **Cells** everywhere else: two pixels a cell, the upper and lower half (▀) in 24-bit colour --
##   the app drawn at a few pixels a cell (`RETRO_TERM_SCALE`, 4 by default) and each cell its two
##   halves' average: its layout and colours, its text too small to read. Only the cells that
##   changed are written.
##
## Input: the keys as the terminal sends them (arrows, Home, End, Page Up and Down, F1..F12,
## Ctrl, Alt) -- each a press and its release at once, the terminal tells no release --, its text
## as typed (UTF-8); the mouse by xterm's SGR reports (presses, releases, drags, moves, the wheel)
## -- in pixels where the terminal gives them (1016), else a cell's middle. The terminal's size
## followed (SIGWINCH). On the way out the terminal as it was: its screen, its cursor, its modes.
##
## `RETRO_DRIVER=term` takes it (Linux, the BSDs, Termux); `RETRO_TERM=kitty` or `cells` chooses
## the way, else the terminal says (KITTY_WINDOW_ID, TERM, TERM_PROGRAM).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[posix, os, strutils, base64, exitprocs, termios, dynlib]
import ../[coords, input, screen, waitinterrupt, exits]
import pixbuf, ftfonts, wakepipe

type
  WinSize {.importc: "struct winsize", header: "<sys/ioctl.h>".} = object
    ws_row, ws_col, ws_xpixel, ws_ypixel: cushort

proc c_ioctl(fd: cint; req: culong): cint {.importc: "ioctl", header: "<sys/ioctl.h>", varargs.}
var TIOCGWINSZ {.importc, header: "<sys/ioctl.h>".}: culong
var SIGWINCH {.importc, header: "<signal.h>".}: cint

var
  pb: PixBuf
  shadow: seq[uint32]
  scrW, scrH = 0               # (the app's pixels)
  cols, rows = 0               # (the terminal's cells)
  cellW, cellH = 1             # (the app's pixels a cell)
  kitty = false                # (pictures, not cells)
  localTerm = true             # (kitty itself on this computer: a frame through a file)
  frameFilesKept = create(seq[string])   # (the frames' files not yet known read: the oldest taken away;
                               # 0.99.47: behind a pointer -- the hook at exit reads them after the
                               # program's globals are let go of)
  scale = 4                    # (cells: the app's pixels a cell's width)
  cells: seq[uint64]           # (cells: what each shows, its two colours)
  queue: seq[input.Event]
  started = false
  saved: Termios
  resized = false
  ptrX, ptrY = 0
  buttonsDown: set[MouseButton]
  pending = ""                 # (bytes read and not yet made events: a sequence cut in two)
  uiPercent = 100
  frameNo = 0                  # (pictures through a file: each frame a file of its own)
  kittyEdits = false           # (0.99.35: kitty itself -- its picture's frame edited in place, compressed)
  sentW, sentH = 0             # (the picture the terminal has: its size, 0 none yet)
  clipboardText = ""
  capture = false              # (tests: what would go to the terminal kept in `captured`)
  captured = ""

proc ticks(): int =
  var t: Timespec
  discard clock_gettime(CLOCK_MONOTONIC, t)
  int(t.tv_sec) * 1000 + int(t.tv_nsec) div 1_000_000

proc put(s: string) =
  ## (to the terminal, all of it)
  if capture:
    captured.add s
    return
  var i = 0
  while i < s.len:
    let n = write(1, unsafeAddr s[i], s.len - i)
    if n <= 0:
      if errno == EINTR or errno == EAGAIN: continue
      return
    i += n

proc termSize() =
  var ws: WinSize
  if c_ioctl(1, TIOCGWINSZ, addr ws) == 0 and ws.ws_col > 0:
    cols = int(ws.ws_col)
    rows = int(ws.ws_row)
    if kitty:
      # (the window's pixels, when the terminal says them; a cell of 8 x 16 else)
      scrW = if ws.ws_xpixel > 0: int(ws.ws_xpixel) else: cols * 8
      scrH = if ws.ws_ypixel > 0: int(ws.ws_ypixel) else: rows * 16
      cellW = max(1, scrW div cols)
      cellH = max(1, scrH div rows)
    else:
      cellW = scale
      cellH = scale * 2
      scrW = cols * cellW
      scrH = rows * cellH
  else:
    cols = 80
    rows = 24
    cellW = scale
    cellH = scale * 2
    scrW = cols * cellW
    scrH = rows * cellH
  shadow = newSeq[uint32](scrW * scrH)
  pb.attach(cast[ptr UncheckedArray[uint32]](addr shadow[0]), scrW, scrH, scrW)
  cells = newSeq[uint64](cols * rows)
  for c in cells.mitems: c = high(uint64)       # (none shown yet: all written)

template frameFiles: untyped = frameFilesKept[]

proc onWinch(sig: cint) {.noconv.} = resized = true

proc cleanUp() =
  if not started: return
  started = false
  # (the mouse's reports off, the cursor back, the screen as it was, the pictures gone)
  put("\e[?1004l\e[?1016l\e[?1006l\e[?1003l\e[?1002l\e[?1000l\e[?2004l\e[0m\e[?25h\e[?1049l")
  if kitty: put("\e_Ga=d,d=A,q=2\e\\")
  discard tcSetAttr(0, TCSAFLUSH, addr saved)
  for f in frameFiles: discard tryRemoveFile(f)
  frameFiles.setLen(0)

proc cleanUpAtExit() {.noconv.} = cleanUp()
proc onStop(sig: cint) {.noconv.} =
  cleanUp()
  quit(128 + int(sig))

proc rawMode() =
  discard tcGetAttr(0, addr saved)
  var t = saved
  t.c_iflag = t.c_iflag and not Cflag(BRKINT or ICRNL or INPCK or ISTRIP or IXON)
  t.c_oflag = t.c_oflag and not Cflag(OPOST)
  t.c_cflag = t.c_cflag or Cflag(CS8)
  t.c_lflag = t.c_lflag and not Cflag(ECHO or ICANON or IEXTEN or ISIG)
  t.c_cc[VMIN] = 0.char
  t.c_cc[VTIME] = 0.char
  discard tcSetAttr(0, TCSAFLUSH, addr t)

proc termAvailable*(): bool =
  ## A terminal on the program's input and output.
  isatty(0) != 0 and isatty(1) != 0

proc wantsKitty(): bool =
  case getEnv("RETRO_TERM").toLowerAscii
  of "kitty", "pictures": true
  of "cells", "blocks": false
  else:
    getEnv("KITTY_WINDOW_ID").len > 0 or "kitty" in getEnv("TERM") or
      getEnv("TERM_PROGRAM") in ["WezTerm", "ghostty"] or getEnv("KONSOLE_VERSION").len > 0

proc termCreateWindow(layout: var ScreenLayout; icon: pointer; iconLen: int) =
  if not termAvailable():
    stderr.writeLine "terminal: the program's input and output are not a terminal"
    quit 1
  kitty = wantsKitty()
  # (a frame through a file: kitty's own, on this computer -- the others take it in the stream)
  localTerm = getEnv("SSH_CONNECTION").len == 0 and getEnv("SSH_TTY").len == 0 and
              (getEnv("KITTY_WINDOW_ID").len > 0 or "kitty" in getEnv("TERM"))
  # (0.99.35: kitty itself edits a picture's frame in place and takes zlib -- the others get whole
  # frames; RETRO_TERM_EDITS=0 sends kitty whole frames too)
  kittyEdits = kitty and getEnv("RETRO_TERM_EDITS") != "0" and
               (getEnv("KITTY_WINDOW_ID").len > 0 or "kitty" in getEnv("TERM"))
  sentW = 0
  scale = max(1, min(16, (try: parseInt(getEnv("RETRO_TERM_SCALE", "4")) except ValueError: 4)))
  rawMode()
  started = true
  addExitProc(cleanUpAtExit)
  signal(SIGINT, onStop)
  signal(SIGTERM, onStop)
  signal(SIGHUP, onStop)
  signal(SIGWINCH, onWinch)
  # (the screen of its own, no cursor, the mouse's every move in SGR -- in pixels where told --,
  # pastes bracketed)
  put("\e[?1049h\e[?25l\e[2J\e[?1000h\e[?1002h\e[?1003h\e[?1006h\e[?2004h\e[?1004h")
  if kitty: put("\e[?1016h")
  termSize()
  layout = ScreenLayout(width: scrW, height: scrH, scaleX: 1, scaleY: 1, uiScale: uiPercent, fullScreen: true)
  queue.add input.Event(kind: WindowFocusGainedEvent)

proc layoutNow(): ScreenLayout =
  ScreenLayout(width: scrW, height: scrH, scaleX: 1, scaleY: 1, uiScale: uiPercent, fullScreen: true)

# ---- what is shown ------------------------------------------------------------------------------

proc avg(x0, y0, w, h: int): uint32 =
  ## (a block's average colour, 0xRRGGBB)
  var r, g, b, n = 0
  for y in y0 ..< min(scrH, y0 + h):
    for x in x0 ..< min(scrW, x0 + w):
      let c = shadow[y * scrW + x]
      r += int((c shr 16) and 255)
      g += int((c shr 8) and 255)
      b += int(c and 255)
      inc n
  if n == 0: return 0
  (uint32(r div n) shl 16) or (uint32(g div n) shl 8) or uint32(b div n)

proc showCells(d: Rect) =
  ## (each cell the damage touches: its upper and lower half, written when they changed)
  var o = newStringOfCap(4096)
  let c0 = max(0, d.x div cellW)
  let c1 = min(cols - 1, (d.x + d.w - 1) div cellW)
  let r0 = max(0, d.y div cellH)
  let r1 = min(rows - 1, (d.y + d.h - 1) div cellH)
  var lastFg, lastBg = high(uint32)
  for r in r0 .. r1:
    var at = -1
    for c in c0 .. c1:
      let top = avg(c * cellW, r * cellH, cellW, cellH div 2)
      let foot = avg(c * cellW, r * cellH + cellH div 2, cellW, cellH - cellH div 2)
      let v = (uint64(top) shl 32) or uint64(foot)
      if cells[r * cols + c] == v:
        at = -1
        continue
      cells[r * cols + c] = v
      if at != c: o.add "\e[" & $(r + 1) & ";" & $(c + 1) & "H"
      if top != lastFg:
        o.add "\e[38;2;" & $((top shr 16) and 255) & ";" & $((top shr 8) and 255) & ";" & $(top and 255) & "m"
        lastFg = top
      if foot != lastBg:
        o.add "\e[48;2;" & $((foot shr 16) and 255) & ";" & $((foot shr 8) and 255) & ";" & $(foot and 255) & "m"
        lastBg = foot
      o.add "\xE2\x96\x80"          # ▀
      at = c + 1
    if o.len > 3000:
      put(o)
      o.setLen(0)
  if o.len > 0: put(o)

# (0.99.35: zlib where the system has it -- loaded as the program runs, nothing linked)
var
  zTried = false
  zCompress: proc (dst: pointer; dlen: ptr culong; src: pointer; slen: culong; level: cint): cint {.cdecl, gcsafe.}
  zBound: proc (slen: culong): culong {.cdecl, gcsafe.}

proc deflated(raw: string; into: var string): bool =
  ## (`raw` as zlib's stream in `into`; false where there is no zlib)
  if not zTried:
    zTried = true
    for name in ["libz.so.1", "libz.so", "libz.dylib", "libz.1.dylib"]:
      let lib = loadLib(name)
      if lib != nil:
        zCompress = cast[typeof(zCompress)](lib.symAddr("compress2"))
        zBound = cast[typeof(zBound)](lib.symAddr("compressBound"))
        if zCompress != nil and zBound != nil: break
        zCompress = nil
  if zCompress == nil or zBound == nil or raw.len == 0: return false
  var n = zBound(culong(raw.len))
  into.setLen(int(n))
  if zCompress(addr into[0], addr n, unsafeAddr raw[0], culong(raw.len), 1) != 0: return false
  into.setLen(int(n))
  true

proc sendPicture(head: string; raw: string) =
  ## (a picture's command and its pixels in the stream: compressed where kitty edits, in chunks)
  var z = ""
  let packed = kittyEdits and deflated(raw, z)
  let data = encode(if packed: z else: raw)
  var i = 0
  while true:
    let n = min(4096, data.len - i)
    let more = if i + n < data.len: 1 else: 0
    if i == 0: put("\e_G" & head & (if packed: ",o=z" else: "") & ",m=" & $more & ";" & data[i ..< i + n] & "\e\\")
    else: put("\e_Gm=" & $more & ";" & data[i ..< i + n] & "\e\\")
    i += n
    if i >= data.len: break

proc showPicture(d = Rect()) =
  ## (kitty's protocol: the frame as one picture, put at the top left -- the same id replaces it;
  ## 0.99.35: to kitty itself in the stream, then its changed part `d` alone, the frame edited)
  if kittyEdits and not localTerm and sentW == scrW and sentH == scrH and d.w > 0 and d.h > 0:
    let x0 = clamp(d.x, 0, scrW)
    let y0 = clamp(d.y, 0, scrH)
    let x1 = clamp(d.x + d.w, x0, scrW)
    let y1 = clamp(d.y + d.h, y0, scrH)
    if x1 > x0 and y1 > y0 and (x1 - x0) * (y1 - y0) < scrW * scrH:
      var part = newString((x1 - x0) * (y1 - y0) * 3)
      var k = 0
      for y in y0 ..< y1:
        for x in x0 ..< x1:
          let c = shadow[y * scrW + x]
          part[k] = char((c shr 16) and 255)
          part[k + 1] = char((c shr 8) and 255)
          part[k + 2] = char(c and 255)
          k += 3
      sendPicture("a=f,r=1,i=1,x=" & $x0 & ",y=" & $y0 & ",s=" & $(x1 - x0) & ",v=" & $(y1 - y0) &
                  ",f=24,q=2", part)
      return
  var raw = newString(scrW * scrH * 3)
  var k = 0
  for c in shadow:
    raw[k] = char((c shr 16) and 255)
    raw[k + 1] = char((c shr 8) and 255)
    raw[k + 2] = char(c and 255)
    k += 3
  sentW = scrW
  sentH = scrH
  if localTerm:
    # (through a file the terminal reads and removes: the stream carries its name alone)
    inc frameNo
    let path = getTempDir() / ("retro-term-" & $getpid() & "-" & $frameNo & ".rgb")
    try:
      writeFile(path, raw)
      put("\e[H\e_Ga=T,f=24,s=" & $scrW & ",v=" & $scrH & ",i=1,p=1,t=t,q=2,C=1;" & encode(path) & "\e\\")
      # (the terminal takes each file away once read; one it never read -- a terminal that took
      # the escape for another's -- is taken away two frames on, never piled up)
      frameFiles.add path
      if frameFiles.len > 2:
        discard tryRemoveFile(frameFiles[0])
        frameFiles.delete(0)
      return
    except IOError, OSError: discard
  # (0.99.35: the whole frame -- the first, a new size, a terminal that edits none --, compressed
  # to kitty itself)
  put("\e[H")
  sendPicture("a=T,f=24,s=" & $scrW & ",v=" & $scrH & ",i=1,p=1,q=2,C=1", raw)

proc termRefresh() =
  let d = pb.takeDamage()
  if d.w <= 0 or d.h <= 0: return
  if kitty: showPicture(d) else: showCells(d)

# ---- what comes in ----------------------------------------------------------------------------------

proc keyPress(k: KeyCode; mods: set[Modifier] = {}) =
  queue.add input.Event(kind: KeyDownEvent, key: k, mods: mods, hasMods: true)
  queue.add input.Event(kind: KeyUpEvent, key: k, mods: mods, hasMods: true)

proc textOf(s: string) =
  var i = 0
  while i < s.len:
    var te = input.Event(kind: TextInputEvent)
    var k = 0
    while true:
      if k < te.text.len: te.text[k] = s[i]
      inc k
      inc i
      if i >= s.len or (s[i].uint8 and 0xC0) != 0x80: break
    queue.add te

proc keyOfChar(c: char): KeyCode =
  case c
  of 'a' .. 'z': KeyCode(ord(KeyA) + ord(c) - ord('a'))
  of 'A' .. 'Z': KeyCode(ord(KeyA) + ord(c) - ord('A'))
  of '0' .. '9': KeyCode(ord(Key0) + ord(c) - ord('0'))
  of ' ': KeySpace
  of ',': KeyComma
  of '.': KeyPeriod
  of '/': KeySlash
  of '-': KeyMinus
  of '=': KeyEqual
  of '+': KeyPlus
  of '[': KeyLeftBracket
  of ']': KeyRightBracket
  of ';': KeySemicolon
  of '\'': KeyQuote
  of '\\': KeyBackslash
  of '`': KeyBackquote
  else: KeyNone

proc modsOf(n: int): set[Modifier] =
  ## (xterm's modifier number in a key's sequence: 1 + shift 1, alt 2, ctrl 4)
  let m = max(0, n - 1)
  if (m and 1) != 0: result.incl ShiftPressed
  if (m and 2) != 0: result.incl AltPressed
  if (m and 4) != 0: result.incl CtrlPressed

proc mouse(b, x, y: int; release: bool) =
  ## (an SGR report: its button's bits -- 0 left, 1 middle, 2 right, 32 a move, 64 the wheel --, its
  ## place in pixels or a cell)
  let px = if kitty: clamp(x, 0, scrW - 1) else: clamp((x - 1) * cellW + cellW div 2, 0, scrW - 1)
  let py = if kitty: clamp(y, 0, scrH - 1) else: clamp((y - 1) * cellH + cellH div 2, 0, scrH - 1)
  var mods: set[Modifier]
  if (b and 4) != 0: mods.incl ShiftPressed
  if (b and 8) != 0: mods.incl AltPressed
  if (b and 16) != 0: mods.incl CtrlPressed
  if px != ptrX or py != ptrY:
    ptrX = px
    ptrY = py
    queue.add input.Event(kind: MouseMoveEvent, x: px, y: py, mods: mods, hasMods: true, fromMouse: true)
  if (b and 64) != 0:
    let n = b and 3
    queue.add input.Event(kind: MouseWheelEvent, x: (if n == 2: 1 elif n == 3: -1 else: 0),
                          y: (if n == 0: 1 elif n == 1: -1 else: 0), mods: mods, hasMods: true)
    return
  if (b and 32) != 0: return                      # (a move: said above)
  let btn = case b and 3
            of 0: LeftButton
            of 1: MiddleButton
            else: RightButton
  if release:
    if btn in buttonsDown:
      buttonsDown.excl btn
      queue.add input.Event(kind: MouseUpEvent, x: px, y: py, button: btn, mods: mods, hasMods: true,
                            fromMouse: true)
  else:
    buttonsDown.incl btn
    queue.add input.Event(kind: MouseDownEvent, x: px, y: py, button: btn, clicks: 1, mods: mods,
                          hasMods: true, fromMouse: true)

proc parse*(s: string): int =
  ## (the events in `s` -- bytes from the terminal -- queued; how many bytes were taken: a sequence
  ## cut short at the end left for the next read)
  var i = 0
  while i < s.len:
    let c = s[i]
    if c == '\e':
      if i + 1 >= s.len:
        return i                                   # (Esc alone, or the start of a sequence: wait)
      let n = s[i + 1]
      if n == '[':
        # CSI: parameters, then a final letter
        var j = i + 2
        while j < s.len and s[j] in {'0'..'9', ';', '<', '?'}: inc j
        if j >= s.len: return i
        let params = s[i + 2 ..< j]
        let fin = s[j]
        let ps = params.strip(chars = {'<', '?'}).split(';')
        proc p(k: int; d = 1): int = (if k < ps.len and ps[k].len > 0: (try: parseInt(ps[k]) except ValueError: d) else: d)
        if params.startsWith("<") and fin in {'M', 'm'}:
          mouse(p(0, 0), p(1), p(2), fin == 'm')
        elif fin == '~':
          let mods = modsOf(p(1))
          case p(0, 0)
          of 1, 7: keyPress(KeyHome, mods)
          of 2: keyPress(KeyInsert, mods)
          of 3: keyPress(KeyDelete, mods)
          of 4, 8: keyPress(KeyEnd, mods)
          of 5: keyPress(KeyPageUp, mods)
          of 6: keyPress(KeyPageDown, mods)
          of 15: keyPress(KeyF5, mods)
          of 17: keyPress(KeyF6, mods)
          of 18: keyPress(KeyF7, mods)
          of 19: keyPress(KeyF8, mods)
          of 20: keyPress(KeyF9, mods)
          of 21: keyPress(KeyF10, mods)
          of 23: keyPress(KeyF11, mods)
          of 24: keyPress(KeyF12, mods)
          of 200, 201: discard                       # (a paste's start and end: its text comes as typed)
          else: discard
        else:
          let mods = modsOf(p(1))
          case fin
          of 'A': keyPress(KeyUp, mods)
          of 'B': keyPress(KeyDown, mods)
          of 'C': keyPress(KeyRight, mods)
          of 'D': keyPress(KeyLeft, mods)
          of 'H': keyPress(KeyHome, mods)
          of 'F': keyPress(KeyEnd, mods)
          of 'Z': keyPress(KeyTab, {ShiftPressed})
          of 'I': queue.add input.Event(kind: WindowFocusGainedEvent)
          of 'O': queue.add input.Event(kind: WindowFocusLostEvent)
          of 'P': keyPress(KeyF1, mods)
          of 'Q': keyPress(KeyF2, mods)
          of 'R': keyPress(KeyF3, mods)
          of 'S': keyPress(KeyF4, mods)
          else: discard
        i = j + 1
      elif n == 'O':
        if i + 2 >= s.len: return i
        case s[i + 2]
        of 'P': keyPress(KeyF1)
        of 'Q': keyPress(KeyF2)
        of 'R': keyPress(KeyF3)
        of 'S': keyPress(KeyF4)
        of 'A': keyPress(KeyUp)
        of 'B': keyPress(KeyDown)
        of 'C': keyPress(KeyRight)
        of 'D': keyPress(KeyLeft)
        of 'H': keyPress(KeyHome)
        of 'F': keyPress(KeyEnd)
        else: discard
        i += 3
      elif n == '\e':
        keyPress(KeyEsc)
        i += 1
      else:
        # Alt and a key
        let k = keyOfChar(n)
        if k != KeyNone: keyPress(k, {AltPressed})
        i += 2
      continue
    case c
    of '\r', '\n': keyPress(KeyEnter)
    of '\t': keyPress(KeyTab)
    of '\x7f', '\x08': keyPress(KeyBackspace)
    of '\x01' .. '\x07', '\x0b', '\x0c', '\x0e' .. '\x1a':
      keyPress(KeyCode(ord(KeyA) + ord(c) - 1), {CtrlPressed})
    of '\0': keyPress(KeySpace, {CtrlPressed})
    else:
      if c.uint8 >= 0x20:
        # (a character, whole: its UTF-8 bytes)
        var j = i + 1
        while j < s.len and (s[j].uint8 and 0xC0) == 0x80: inc j
        let k = keyOfChar(c)
        let mods = if c in {'A'..'Z'}: {ShiftPressed} else: {}
        if k != KeyNone: queue.add input.Event(kind: KeyDownEvent, key: k, mods: mods, hasMods: true)
        textOf(s[i ..< j])
        if k != KeyNone: queue.add input.Event(kind: KeyUpEvent, key: k, mods: mods, hasMods: true)
        i = j
        continue
    inc i
  s.len

proc readInput() =
  var buf: array[4096, char]
  while true:
    let n = read(0, addr buf[0], buf.len)
    if n <= 0: break
    for k in 0 ..< n: pending.add buf[k]
  if pending.len > 0:
    let taken = parse(pending)
    pending = pending[taken .. ^1]

proc takeEvent(e: var input.Event): bool =
  if resized:
    resized = false
    termSize()
    put("\e[2J")
    queue.add input.Event(kind: WindowResizeEvent, x: scrW, y: scrH)
  if queue.len == 0: return false
  e = queue[0]
  queue.delete(0)
  true

proc termPollEvent(e: var input.Event; flags: set[InputFlag]): bool =
  if takeEvent(e): return true
  readInput()
  takeEvent(e)

proc termWaitEvent(e: var input.Event; timeoutMs: int; flags: set[InputFlag]): bool =
  if termPollEvent(e, flags): return true
  if takeInterrupt():
    drainWakePipe()
    return false
  let t0 = ticks()
  while true:
    var wait = if timeoutMs < 0: 1000 else: max(0, timeoutMs - (ticks() - t0))
    if pending.len > 0: wait = min(wait, 40)      # (Esc alone, or a sequence cut: told soon)
    var fds = @[TPollfd(fd: 0, events: POLLIN)]
    if wakeRead >= 0: fds.add TPollfd(fd: wakeRead, events: POLLIN)
    discard poll(addr fds[0], Tnfds(fds.len), cint(wait))
    drainWakePipe()
    if pending == "\e" and (fds[0].revents and POLLIN) == 0:
      # (Esc alone: nothing came after it)
      pending = ""
      keyPress(KeyEsc)
    if termPollEvent(e, flags): return true
    if takeInterrupt(): return false
    if timeoutMs >= 0 and ticks() - t0 >= timeoutMs: return false

proc termInterruptWaitEvent() {.gcsafe.} =
  if raiseInterrupt(): pokeWakePipe()

proc initTermDriver*() =
  ftTarget = proc (): ptr PixBuf = addr pb
  windowRelays = WindowRelays(
    createWindow: termCreateWindow, getWindowLayout: layoutNow, refresh: termRefresh,
    saveState: proc () = discard, restoreState: proc () = pb.noClip(),
    setClipRect: proc (r: Rect) = pb.setClip(r), setCursor: proc (c: CursorKind) = discard,
    setWindowTitle: proc (t: string) = put("\e]2;" & t & "\a"))
  fontRelays = ftFontRelays()
  drawRelays = DrawRelays(
    fillRect: proc (r: Rect; c: Color) = pb.fill(r, c),
    drawLine: proc (x1, y1, x2, y2: int; c: Color) = pb.line(x1, y1, x2, y2, c),
    drawPoint: proc (x, y: int; c: Color) = pb.point(x, y, c),
    blitRGBA: proc (p: ptr UncheckedArray[uint32]; w, h: int; dst: Rect; f: RGBAFormat): bool =
      pb.blit(p, w, h, dst, f),
    drawRGBA: proc (p: ptr UncheckedArray[uint32]; w, h: int; dst: Rect; f: RGBAFormat): bool =
      pb.draw(p, w, h, dst, f))
  inputRelays = InputRelays(pollEvent: termPollEvent, waitEvent: termWaitEvent,
                            interruptWaitEvent: termInterruptWaitEvent, getTicks: ticks,
                            sleep: proc (ms: int) = os.sleep(ms), shutdown: cleanUp)
  openWakePipe()
  # (copying: the terminal's clipboard told by OSC 52; pasting: the app's own copy, the terminal's
  # paste as typed text)
  clipboardRelays = ClipboardRelays(
    getText: proc (): string = clipboardText,
    putText: proc (t: string) =
      clipboardText = t
      put("\e]52;c;" & encode(t) & "\a"))
