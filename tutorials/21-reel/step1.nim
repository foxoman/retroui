#> key(KeyRight)
#> frames(40)
#> shot("21-reel--step1")
import retroui, retroui/motion

var sel = 0                                   # the card shown: the app's, the strip springs to it

app "Strip", 390, 520:
  setBareWindow()                             # no title bar of the kit's, no padding
  let whole = canvas(0, remainingH())         # all of the window, to draw in
  fill(whole, color(16, 16, 20))
  let hit = interact(idOf("strip"), whole, focusable = false, drags = true)
  if keyHit(KeyLeft): sel = max(0, sel - 1)
  if keyHit(KeyRight): sel = min(11, sel + 1)
  let pitch = float(dp(172))
  let f = flung(hit, sel, pitch, 0 .. 11)     # dragged, thrown, sprung to a card
  let cx = float(whole.x + whole.w div 2)
  for i in 0 .. 11:
    let x = cx + float(i) * pitch - f.pos
    let r = rect(int(x) - dp(80), whole.y + dp(60), dp(160), dp(220))
    roundRect(r, float(dp(12)), color(60 + i * 15, 90, 200 - i * 10))
