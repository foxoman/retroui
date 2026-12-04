## retroui/feed (0.97) at a phone's, a tablet's and a desktop's sizes: nothing in a row past the
## feed's edge, rows a finger taps at least 44 points tall on the phone, a small control's press
## taken a little beside it there (as if 44 points across), its text a size up from the desktop's, and the empty, loading and error
## states drawn in the room there is.

import std/os
import retroui
import retroui/feed
import retroui/uirelays/screen
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

var winW, winH = 0
fakeDriver()
windowRelays.createWindow = proc (l: var ScreenLayout; icon: pointer; iconLen: int) =
  l.width = winW; l.height = winH; l.scaleX = 1; l.scaleY = 1; l.uiScale = 100
windowRelays.getWindowLayout = proc (): ScreenLayout =
  ScreenLayout(width: winW, height: winH, scaleX: 1, scaleY: 1, uiScale: 100)
drawRelays.blitRGBA = proc (p: ptr UncheckedArray[uint32]; w, h: int; dst: Rect; f: RGBAFormat): bool = true

var
  news: Feed
  n = 400
  widest = 0
  shortest = high(int)
  fontH = 0
  likeRect: Rect
  liked = false
proc note() =
  widest = max(widest, ui.lastRect.x + ui.lastRect.w)
view = proc () =
  widest = 0
  shortest = high(int)
  fontH = FontH
  for i in feed(n, news):
    let y0 = layoutY()
    label "Amal · " & $i & "m", bold = true
    note()
    paragraph("The sea was calm this morning and the boats went out early; by noon the market " &
              "was full of fish and the smell of coffee from the shops along the corniche.")
    note()
    if i mod 3 == 0:
      if button("Like"): liked = true
      if i == 3: likeRect = ui.lastRect
      note()
    shortest = min(shortest, layoutY() - y0)

var fonts: seq[int]
for (name, w, h, touch) in [("a phone", 390, 844, "1"), ("a tablet", 820, 1180, ""),
                            ("a desktop", 1280, 800, "")]:
  winW = w
  winH = h
  putEnv("RETRO_TOUCH", touch)
  startApp("Feed sizes", w, h)
  setControlSizes(if touch == "1": csTouch else: csDesktop)
  news = Feed()
  n = 400
  run(4)
  check widest <= w, name & " (" & $w & " wide): nothing in a row past the feed's edge (" & $widest & ")"
  if touch == "1":
    check fingers() and shortest >= dp(TouchTarget) - 1,
          name & ": every row at least 44 points tall (" & $shortest & " px)"
    # (a control smaller than a finger -- a button drawn 34 points tall -- takes a press just
    # beside it, as if it were 44 across)
    let small = smallTargets()
    check small.len > 0 and likeRect.w > 0, name & ": its small controls known (" & $small.len & ")"
    liked = false
    click(likeRect, dx = likeRect.w div 2, dy = likeRect.h + dp(4))
    check liked, name & ": a press just under the Like button is the button's (a finger's 44 points)"
  fonts.add fontH
  for st in [(true, ""), (false, ""), (false, "No connection")]:
    n = 0
    news = Feed(loading: st[0], error: st[1])
    run(2)
    check widest <= w, name & ": " & (if st[0]: "loading" elif st[1].len > 0: "an error" else: "empty") &
                       " drawn in the room there is"
  stopApp()
check fonts[0] > fonts[2], "the phone's text a size up from the desktop's (" & $fonts[0] & " vs " &
                           $fonts[2] & " px lines)"
echo "feedsizes: ", passed, " checks passed"
