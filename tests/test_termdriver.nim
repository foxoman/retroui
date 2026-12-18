## The terminal driver (0.99.34): the terminal's keys and mouse made events, the screen as
## half-block cells (only the changed ones written) and as kitty pictures. No terminal needed:
## the bytes go in by hand, what would go out is kept.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/[strutils]
import retroui/uirelays/[input, coords, screen]
import retroui/uirelays/drivers/pixbuf
import retroui/uirelays/drivers/term_driver {.all.}

var failed = 0
proc check(ok: bool; what: string) =
  if ok: echo "  ok  ", what
  else:
    echo "  FAIL ", what
    inc failed

proc events(s: string): seq[input.Event] =
  queue.setLen(0)
  discard parse(s)
  result = queue
  queue.setLen(0)

proc textOf(e: input.Event): string =
  for c in e.text:
    if c == '\0': break
    result.add c

capture = true
scale = 4
termSize()                  # (no terminal: 80 x 24 cells, 4 x 8 pixels each)
check(cols == 80 and rows == 24 and scrW == 320 and scrH == 192, "cells: 80 x 24, the app 320 x 192")

block keys:
  var e = events("\e[A")
  check(e.len == 2 and e[0].kind == KeyDownEvent and e[0].key == KeyUp and e[1].kind == KeyUpEvent,
        "an arrow: its press and release")
  e = events("\e[1;5C")
  check(e.len == 2 and e[0].key == KeyRight and CtrlPressed in e[0].mods, "Ctrl+Right")
  e = events("\e[1;2D")
  check(e[0].key == KeyLeft and ShiftPressed in e[0].mods, "Shift+Left")
  e = events("\e[15~\e[24~\eOP\e[5~\e[3~")
  check(e.len == 10 and e[0].key == KeyF5 and e[2].key == KeyF12 and e[4].key == KeyF1 and
        e[6].key == KeyPageUp and e[8].key == KeyDelete, "F5, F12, F1, Page Up, Delete")
  e = events("a")
  check(e.len == 3 and e[0].key == KeyA and e[1].kind == TextInputEvent and textOf(e[1]) == "a" and
        e[2].kind == KeyUpEvent, "a letter: its key and its text")
  e = events("B")
  check(e[0].key == KeyB and ShiftPressed in e[0].mods and textOf(e[1]) == "B", "a capital: Shift")
  e = events("\xC3\xA9\xD8\xB3")
  check(e.len == 2 and textOf(e[0]) == "\xC3\xA9" and textOf(e[1]) == "\xD8\xB3", "UTF-8: each character whole")
  e = events("\x03")
  check(e.len == 2 and e[0].key == KeyC and CtrlPressed in e[0].mods, "Ctrl+C a key (the terminal raw)")
  e = events("\ex")
  check(e[0].key == KeyX and AltPressed in e[0].mods, "Alt+X")
  e = events("\r\t\x7f")
  check(e.len == 6 and e[0].key == KeyEnter and e[2].key == KeyTab and e[4].key == KeyBackspace,
        "Enter, Tab, Backspace")
  e = events("\e[Z")
  check(e[0].key == KeyTab and ShiftPressed in e[0].mods, "Shift+Tab")
  e = events("\e[200~hi\e[201~")
  check(e.len == 6 and textOf(e[1]) == "h" and textOf(e[4]) == "i", "a paste: its text as typed")
  e = events("\e[I\e[O")
  check(e.len == 2 and e[0].kind == WindowFocusGainedEvent and e[1].kind == WindowFocusLostEvent,
        "focus in and out")
  queue.setLen(0)
  check(parse("\e[1;5") == 0 and queue.len == 0, "a sequence cut short: left for the next read")
  check(parse("\e") == 0, "Esc alone: waited for")

block mouse:
  ptrX = -1
  var e = events("\e[<0;10;5M")
  check(e.len == 2 and e[0].kind == MouseMoveEvent and e[1].kind == MouseDownEvent and
        e[1].button == LeftButton and e[1].x == 9 * 4 + 2 and e[1].y == 4 * 8 + 4,
        "a press: the cell's middle")
  e = events("\e[<32;12;5M")
  check(e.len == 1 and e[0].kind == MouseMoveEvent and e[0].x == 11 * 4 + 2, "a drag: a move")
  e = events("\e[<0;12;5m")
  check(e.len == 1 and e[0].kind == MouseUpEvent and e[0].button == LeftButton, "the release")
  e = events("\e[<0;12;5m")
  check(e.len == 0, "a release with no press: nothing")
  e = events("\e[<2;12;5M\e[<2;12;5m")
  check(e.len == 2 and e[0].button == RightButton and e[1].kind == MouseUpEvent, "the right button")
  e = events("\e[<64;12;5M\e[<65;12;5M")
  check(e.len == 2 and e[0].kind == MouseWheelEvent and e[0].y == 1 and e[1].y == -1, "the wheel")
  e = events("\e[<16;12;5M")
  check(e[0].kind == MouseDownEvent and CtrlPressed in e[0].mods, "Ctrl and a click")

block cells:
  captured = ""
  pb.fill(Rect(x: 0, y: 0, w: scrW, h: scrH), Color(r: 0, g: 0, b: 255, a: 255))
  termRefresh()
  check(captured.count("\xE2\x96\x80") == 80 * 24, "the first frame: every cell")
  check("48;2;0;0;255m" in captured and "38;2;0;0;255m" in captured, "24-bit colour, both halves")
  check(captured.count("38;2;") == 1, "a colour said once while it stays")
  captured = ""
  termRefresh()
  check(captured.len == 0, "nothing drawn: nothing written")
  captured = ""
  pb.fill(Rect(x: 0, y: 0, w: scrW, h: scrH), Color(r: 0, g: 0, b: 255, a: 255))
  termRefresh()
  check(captured.len == 0, "drawn the same: nothing written")
  captured = ""
  pb.fill(Rect(x: 8, y: 0, w: 4, h: 4), Color(r: 255, g: 0, b: 0, a: 255))
  termRefresh()
  check(captured.count("\xE2\x96\x80") == 1 and "\e[1;3H" in captured and "38;2;255;0;0m" in captured,
        "one cell's top half changed: that cell alone")

block pictures:
  kitty = true
  localTerm = false
  captured = ""
  pb.fill(Rect(x: 0, y: 0, w: scrW, h: scrH), Color(r: 10, g: 20, b: 30, a: 255))
  termRefresh()
  check(captured.startsWith("\e[H\e_Ga=T,f=24,s=320,v=192,i=1,p=1,q=2,C=1,m=1;"),
        "kitty: the frame a picture, in chunks")
  check(captured.endsWith("\e\\") and "\e_Gm=0;" in captured, "its last chunk")
  check(captured.count("\e_G") == (320 * 192 * 3 * 4 div 3 + 4095) div 4096, "chunks of 4096")
  # (0.99.35: kitty itself over a line -- the frame once, then the changed part alone, its frame
  # edited in place, compressed where the system has zlib)
  kittyEdits = true
  sentW = 0
  captured = ""
  pb.fill(Rect(x: 0, y: 0, w: scrW, h: scrH), Color(r: 10, g: 20, b: 30, a: 255))
  pb.fill(Rect(x: 0, y: 0, w: 2, h: 2), Color(r: 11, g: 20, b: 30, a: 255))
  termRefresh()
  let zipped = ",o=z," in captured
  check(captured.startsWith("\e[H\e_Ga=T,f=24,s=320,v=192,i=1,p=1,q=2,C=1"),
        "kitty itself: the first frame whole" & (if zipped: ", compressed" else: " (no zlib here)"))
  if zipped:
    check(captured.len < 4000, "...a flat frame compressed to little (" & $captured.len & " bytes)")
  captured = ""
  pb.fill(Rect(x: 100, y: 50, w: 20, h: 10), Color(r: 200, g: 0, b: 0, a: 255))
  termRefresh()
  check(captured.startsWith("\e_Ga=f,r=1,i=1,x=100,y=50,s=20,v=10,f=24,q=2"),
        "then the changed part alone, the picture's frame edited: " & captured[0 ..< min(60, captured.len)].escape)
  check(captured.len < 1500, "...a small part sent (" & $captured.len & " bytes)")
  kittyEdits = false
  kitty = false

if failed > 0:
  echo "test_termdriver: ", failed, " failed"
  quit 1
echo "test_termdriver: all passed"
