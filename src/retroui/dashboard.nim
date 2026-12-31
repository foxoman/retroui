## A dashboard's parts (0.99.32): cards as tall as what is in them, a ring of progress, a tile of
## one number, a legend's dot, a thin meter, a trend on a fixed scale, a busy bar, a notice -- and
## the movements a dashboard's page makes: its parts rising in as it opens, numbers counting up to
## their value, a beat as a value comes. Each drawn in every look (Classic, Glass, Gloss,
## Harmony), light and dark, by the GPU's shapes or the CPU's, nothing made in a frame at rest;
## each a node a screen reader reads, and a name `RETRO_SCRIPT` finds it by.
##
## .. code-block:: nim
##   import retroui
##   var used = 63.0
##   app "Memory", 400, 700:
##     risen(0):
##       surfaceCard("Memory"):
##         ringProgress(used, 0, 100, caption = "in use")
##     row([-1, -1, -1]):
##       statTile("Available", "2.1 GB", 0.4, goodColor())
##       statTile("Cached", "1.2 GB", 0.2, infoColor())
##       statTile("Swap", "None", 0, warnColor())
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[math, tables]
import gfx, core, widgets, extras, mobile, motion

proc onDarkNow(): bool {.inline.} = lumaOfColor(ui.theme.window) < 128

# ---- numbers counting up, a beat, parts rising in --------------------------------------------------

type CountText = object
  n: int64            # (the number shown, times ten to its decimals)
  s: string           # (its text: written in place when it changes)
  suffix: uint32      # (the suffix it was written with, hashed)

var counts: Table[Id, int]
var countTexts: seq[ref CountText]   # (0.99.33: each in a place of its own -- one given while
                                     # a second, new, grew the list: a use after free)

proc addFixed(s: var string; n: int64; decimals: int) =
  ## (`n` over ten to `decimals`, written with that many decimals)
  var n = n
  if n < 0:
    s.add '-'
    n = -n
  var p = 1'i64
  for _ in 0 ..< decimals: p *= 10
  s.addInt n div p
  if decimals > 0:
    s.add '.'
    var f = n mod p
    var digits: array[18, char]
    for k in countdown(decimals - 1, 0):
      digits[k] = char(ord('0') + int(f mod 10))
      f = f div 10
    for k in 0 ..< decimals: s.add digits[k]

proc countUpAt*(id: Id; value: float; ms = 700; decimals = 0; suffix = ""): lent string =
  ## `countUp` for a number of your own id (`idOf`).
  let shown = animatedAt(id, value, liveMs(ms), start = 0.0)
  let d = clamp(decimals, 0, 6)
  let n = if shown != shown: 0'i64 else: int64(round(shown * pow(10.0, float(d))))
  var k = counts.getOrDefault(id, -1)
  if k < 0:
    k = countTexts.len
    counts[id] = k
    let r = new CountText
    r.n = n + 1
    countTexts.add r
  template c: untyped = countTexts[k][]
  let sh = fnv(suffix)
  if c.n != n or c.suffix != sh or c.s.len == 0:
    c.n = n
    c.suffix = sh
    c.s.setLen(0)                       # (written in its own room: nothing made while it counts)
    c.s.addFixed(n, d)
    c.s.add suffix
  result = countTexts[k].s

template countUp*(value: float; ms = 700; decimals = 0; suffix = ""; key = ""): untyped =
  ## (0.99.32) The text of `value` gliding to it -- from 0 the first time, then from the number
  ## shown to the new one -- with `decimals` and `suffix` ("%", " GB"): for `text` or
  ## `drawTabular` (its digits keep their places as they change). The text is kept, written only
  ## as the number shown changes: a frame at rest makes none. At once with less movement asked,
  ## and with the app left alone (`liveMs`).
  ## Each call is its own number by where it is in the code (and `key`, for one in a loop).
  ##
  ## .. code-block:: nim
  ##   drawTabular(x, y, countUp(usedPct, suffix = "%"), ui.theme.text, style(size = 2.4))
  countUpAt(makeId(fnv(key, static(fnv(instantiationInfo(-1, true).filename & ":" &
                                         $instantiationInfo(-1, true).line & ":countup")))),
            value, ms, decimals, suffix)

var beats: Table[Id, int]

proc beat*(key: string) =
  ## (0.99.32) One beat of `key` starts now: `pulse(key)` goes from 1 to 0 -- a dot that beats as a
  ## value comes, a tile that flashes when its number changes.
  beats[Id(fnv(key, static(fnv("beat:"))))] = ui.now   # (not `makeId`: the same key, the same beat)
  ui.redraw = true

proc pulse*(key: string; ms = 700; steps = 0): float =
  ## (0.99.32) The beat of `key` (`beat`) now: 1 as it starts, eased to 0 over `ms` -- frames asked
  ## only on its way; 0 before the first, with less movement asked and with the app left alone
  ## (`liveMs`). `steps`: in so many frames, not smoothly -- a monitor's beat each second that
  ## leaves it near rest (2: on, then half, then off).
  let at = beats.getOrDefault(Id(fnv(key, static(fnv("beat:")))), -1)
  if at < 0 or not smoothScrolling or liveMs(ms) == 0: return 0.0
  let el = ui.now - at
  if el >= ms: return 0.0
  if steps > 0:
    let each = max(1, ms div steps)
    let k = el div each
    wakeIn(each * (k + 1) - el)
    return 1 - float(k) / float(steps)
  wakeIn(16)
  1 - easeOut(el / max(1, ms))

type RiseFrom* = enum
  ## Where a part comes from as its page opens (`risen`).
  rfBelow,      ## up a little, from clear
  rfRight,      ## in from the right a little (the left in a right-to-left interface), from clear
  rfOpen        ## opening from its middle, from clear

var risers: seq[tuple[cell: Rect; fade, mask: bool; id: Id]]

proc beginRisen*(i: int; ms = 420; step = 70; dy = 22; comesFrom = rfBelow) =
  ## Starts a part that rises in (see `risen`): `ms` its movement, `step` the delay of each one
  ## after the one before (`i`'s), `dy` how far it comes from, design pixels.
  let t = if pageLeaving: 1.0 else: easedSince(pageOpened(), ms, delay = min(i * step, 600))
  let cell = beginCell(0, fill = true)
  let off = int((1 - t) * float(dp(dy)))
  var r = rect(cell.x, cell.y, cell.w, 0)
  case comesFrom
  of rfBelow: r.y += off
  of rfRight: r.x += off               # (turned over with the window, right to left: 0.99.60)
  of rfOpen: discard
  let fade = t < 1
  let mask = fade and comesFrom == rfOpen
  let id = makeId(fnv(i, static(fnv("risen:"))))
  if mask:
    # (its last height: the room it opens in)
    let h = max(1, state(id).aux)
    let k = 0.86 + 0.14 * t
    let m = rect(cell.x + int(float(cell.w) * (1 - k) / 2), cell.y + int(float(h) * (1 - k) / 2),
                 int(float(cell.w) * k), int(float(h) * k))
    beginMask(m, float(dp(18)) * (1 - t))
  if fade: beginFade(int(255 * t))
  risers.add (cell, fade, mask, id)
  pushFrame(r, inPage = true)

proc endRisen*(i = 0) =
  ## Ends a `beginRisen` (`i`: the same).
  if risers.len == 0: return
  let used = popFrame()
  let (cell, fade, mask, id) = risers.pop()
  if fade: endFade()
  if mask: endMask()
  if state(id).aux != used: state(id).aux = used
  endCell(rect(cell.x, cell.y, cell.w, used), used)

template risen*(i: int; body: untyped) =
  ## (0.99.32) `body` comes in as its page opens -- up a little, from clear --, the `i`-th part
  ## after the ones before it (staggered): timed from the page's opening by itself
  ## (`pageOpened`: a `bottomNav`'s place, a page pushed), no time of the app's to keep. It
  ## stands where it is at once with less movement asked, and while its page goes (`navPages`).
  ## `beginRisen` takes the rest: its time, its stagger, how far, from where (`RiseFrom`).
  beginRisen(i)
  body
  endRisen(i)

template risen*(i: int; comesFrom: RiseFrom; body: untyped) =
  ## `risen` from another side: `rfRight`, `rfOpen`.
  beginRisen(i, comesFrom = comesFrom)
  body
  endRisen(i)

# ---- a card as tall as what is in it ---------------------------------------------------------------

proc cardPad(): int = (if glassLook(): dp(16) else: dp(10))

proc cardFace*(r: Rect; radius = -1.0; tint = Color(); elevation = 0; pressed = false;
               border = Color(); borderWidth = 1.0) =
  ## (0.99.32) A card's face in `r` in the look now -- 3.1: white, a line round it, a shadow under
  ## it when it stands off; Gloss: off-white, a gray line round it; Glass: a card over the
  ## window, its soft shadow; Harmony: one flat color, its shadow only with an `elevation` (1 a
  ## card's, 2 floating). `tint` another face; `pressed` darker, as under a finger; `border` a
  ## line round it of that color, `borderWidth` design pixels wide (0.99.42), in place of the
  ## look's.
  if r.w <= 0 or r.h <= 0: return
  if cardStyle.styleOn:
    # (the app's `cardStyle`, 0.99.43: its face -- `tint` over it --, corners, shadow and line)
    let cs = cardStyle
    let rad = if radius >= 0: radius else: styleRadius(cs, r)
    let sh = if cs.shadow > 0: dp(cs.shadow) elif elevation > 0: dp(2 + 2 * elevation) else: 0
    if sh > 0 and not pressed: softShadow(r, rad, sh)
    fillPaint(r, rad, if tint.a != 0: paint(tint) else: cs.face)
    let bc = if border.a != 0: border else: cs.border
    let bw = if border.a != 0: borderWidth elif cs.borderWidth > 0: cs.borderWidth else: 1.0
    if bc.a != 0: roundFrame(r, rad, max(1.0, dpf(max(0.0, bw))), bc)
    if pressed: roundRect(r, rad, withAlpha(ui.theme.text, if onDarkNow(): 26 else: 16))
    return
  let rad = if radius >= 0: radius else: tableRadius()
  let dark = onDarkNow()
  if not glassLook():
    let back = if tint.a != 0: tint else: ui.theme.field
    if elevation > 0: fill(rect(r.x + 3, r.y + 3, r.w, r.h), withAlpha(color(0, 0, 0), 70))
    fill(r, back)
    if border.a == 0: box(r, ui.theme.frame)
  elif glossLook():
    let back = if tint.a != 0: tint elif dark: ui.theme.field else: color(247, 247, 247)
    if elevation > 0: softShadow(r, rad, 2 + 2 * elevation)
    roundRect(r, rad, back)
    if border.a == 0: roundFrame(r, rad, 1, if dark: withAlpha(color(0, 0, 0), 160) else: color(171, 171, 171))
  elif flatLook():
    if elevation > 0: elevation(r, rad, if elevation >= 2: elFloat else: elCard)
    glassPlate(r, rad, if tint.a != 0: tint else: ui.theme.field)
  else:
    glassPlate(r, rad, if tint.a != 0: tint else: ui.theme.field, lift = if elevation >= 2: 6 else: 3)
  if border.a != 0:
    roundFrame(r, if glassLook(): rad else: 0.0, max(1.0, dpf(max(0.0, borderWidth))), border)
  if pressed: roundRect(r, if glassLook(): rad else: 0.0, withAlpha(ui.theme.text, if dark: 26 else: 16))

type CardOpen = object
  id: Id
  cell, r, title: Rect
  hit: Hit
  pad: int
  access: bool

var cards: seq[CardOpen]

proc beginSurfaceCard*(title = ""; pad = -1; corner = -1.0; tint = Color(); onTap = false;
                       elevation = 0; key = ""; border = Color(); borderWidth = 1.0) =
  ## Starts a card (see `surfaceCard`): `pad` the room round what is in it and `corner` its
  ## corner, design pixels (-1: the look's); `tint` its face (`cardFace`); `onTap` a card to tap,
  ## pressed in under a finger (`endSurfaceCard` gives its `Hit`); `elevation` a shadow under it
  ## (Harmony's cards have none without one). `key`: two cards of one title apart. `border` a
  ## line round it, `borderWidth` design pixels wide (0.99.42).
  let id = idOfLabel("surfacecard:", title, key)
  let p = if pad >= 0: dp(pad) else: cardPad()
  let titleSt = if cardStyle.styleOn and cardStyle.text != TextStyle(): cardStyle.text else: style(bold = true)
  let titleH = if title.len > 0: lineHeight(titleSt) + dp(8) else: 0
  let cell = beginCell(0, fill = true)
  let h = 2 * p + titleH + max(0, state(id).aux)
  let r = rect(cell.x, cell.y, cell.w, h)
  var hit: Hit
  if onTap: hit = interact(id, r)
  cardFace(r, if corner >= 0: float(dp(int(corner))) else: -1.0, tint, elevation,
           pressed = hit.down, border = border, borderWidth = borderWidth)
  if onTap and hit.focused: focusDots(inset(r, 3))
  let tr = rect(r.x + p, r.y + p, r.w - 2 * p, lineHeight(titleSt))
  if title.len > 0:
    drawLabel(tr.x, tr.y, title, if cardStyle.styleOn and cardStyle.ink.a != 0: cardStyle.ink else: ui.theme.text,
              titleSt)
  let access = accessOn
  if access: accessBegin(if onTap: arButton else: arGroup, title, r, id)
  # (0.99.47: what is in it stands on the card, not on the bar or the chosen row the card is on)
  if tint.a >= 128 and contrastOf(ui.theme.text, tint) < 3.5: beginInk(isControl, inkOver(tint), tint)
  else: beginInk(isWindow)
  cards.add CardOpen(id: id, cell: cell, r: r, title: tr, hit: hit, pad: p, access: access)
  pushFrame(rect(r.x + p, r.y + p + titleH, r.w - 2 * p, 0), inPage = true)

proc endSurfaceCard*(): Hit {.discardable.} =
  ## Ends a `beginSurfaceCard`: what happened to it, a card to tap (`onTap`).
  if cards.len == 0: return
  let used = popFrame()
  let c = cards.pop()
  endInk()
  if c.access: accessEnd()
  var st = state(c.id)
  if st.aux != used:
    st.aux = used
    ui.redraw = true                    # (its height follows what is in it: a frame more)
  state(c.id) = st
  endCell(c.r, c.r.h)
  ui.lastId = c.id
  ui.lastRect = c.r
  c.hit

template surfaceCard*(body: untyped) =
  ## (0.99.32) A card as tall as what is in it (a frame later, as a dialog's), in the look's face
  ## (`cardFace`): `body` laid out inside it, the look's room round it. As an expression, its
  ## `Hit`. `beginSurfaceCard` takes the rest: its room, corner, tint, a tap, a shadow.
  beginSurfaceCard()
  body
  endSurfaceCard()

template surfaceCard*(title: string; body: untyped) =
  ## A card with `title` at its top (a screen reader's name for it, and RETRO_SCRIPT's);
  ## `cardTrailing` puts a control at the title's end.
  ##
  ## .. code-block:: nim
  ##   surfaceCard("The last minute"):
  ##     cardTrailing: pill("Busy", warnColor())
  ##     trendChart(trend, 0, 100, version = sampleNo)
  beginSurfaceCard(title)
  body
  endSurfaceCard()

proc cardTitleRow*(): Rect =
  ## (0.99.32) The line of the `surfaceCard` being drawn's title (`cardTrailing`'s room).
  if cards.len == 0: return Rect()
  let t = cards[^1].title
  rect(t.x, t.y - (CtrlH - t.h) div 2, t.w, 0)

template cardTrailing*(body: untyped) =
  ## (0.99.32) In a `surfaceCard` with a title: `body` at the end of the title's line (a pill, a
  ## button, a switch).
  block:
    pushFrame(cardTitleRow())
    row:
      spring()
      body
    discard popFrame()

# ---- a card that floats over the page, the page in use (0.99.42) ----------------------------------

var floatCardAccess = false

proc floatInside(r: Rect; key: string) =
  ## (a floating card's face taken, its room laid out)
  let id = idOfLabel("floatcard:", key)
  discard interact(id, r, focusable = false)       # (a press on its face is its own)
  floatCardAccess = accessOn
  if floatCardAccess: accessBegin(arGroup, key, r, id)
  let p = cardPad()
  pushFrame(rect(r.x + p, r.y + p, r.w - 2 * p, max(0, r.h - 2 * p)))

proc beginFloatCardAt*(r: Rect; key = "") =
  ## (0.99.42) A card at `r` floating over the page while the page stays in use (`beginFloating`):
  ## nothing dimmed, nothing closes it but the app -- Esc and Back are the page's --, a press or a
  ## finger's drag on it its own, not the page's under it. Its face `cardFace`'s, standing off;
  ## what is in it laid out inside its room; `endFloatCard` ends it.
  beginFloating(r)
  cardFace(r, elevation = 2)
  floatInside(r, key)

proc beginFloatCard*(open: bool; h: int; key = ""; within = Rect()): bool =
  ## (0.99.42) A card that rises from the window's foot as `sheetCard`'s does, `h` pixels tall,
  ## and floats over the page while the page stays in use (`beginFloatCardAt`) -- a chat beside
  ## the app's work, a player's queue. True while it shows (as it rises and as it goes): what is
  ## in it, then `endFloatCard`. Its face `sheetFace`'s; `within`: a column's foot, as
  ## `sheetCard`'s.
  let (r, t) = sheetCard(open, h, key, within = within)
  if t <= 0: return false
  beginFloating(r)
  sheetFace(r)
  floatInside(r, key)
  true

proc endFloatCard*() =
  ## Ends a `beginFloatCard` or a `beginFloatCardAt`.
  discard popFrame()
  if floatCardAccess: accessEnd()
  floatCardAccess = false
  endFloating()

template floatCard*(open: bool; h: int; key: string; body: untyped) =
  ## (0.99.42) A card rising from the window's foot over the page, the page in use:
  ##
  ## .. code-block:: nim
  ##   floatCard(chatOpen, dp(520), "chat"):
  ##     assistantPanel(chat, bubbles = true)
  if beginFloatCard(open, h, key):
    body
    endFloatCard()

template floatCard*(open: bool; r: Rect; key: string; body: untyped) =
  ## (0.99.42) A card at `r` over the page while `open`, the page in use (`beginFloatCardAt`).
  if open:
    beginFloatCardAt(r, key)
    body
    endFloatCard()

# ---- a thin meter ---------------------------------------------------------------------------------

proc meterBar*(frac: float; color = Color(); h = 0; name = ""; key = "") =
  ## (0.99.32) A thin rounded bar `frac` (0..1) full, in `color` (the accent's), gliding to it
  ## when it changes: a tile's, a storage row's. `h`: its height (6 design pixels; 3.1's 8).
  ## `name`: a screen reader's (and RETRO_SCRIPT's).
  let r = place(0, if h > 0: h elif glassLook(): dp(6) else: dp(8), fill = true)
  let id = makeId(fnv(key, fnv(name, static(fnv("meterbar:")))))
  drawMeter(r, frac, color, id)
  ui.lastId = id
  ui.lastRect = r
  if accessOn:
    let k = accessNode(arProgressBar, name, id = id, r = r)
    accessRange(k, 0, 1, (if frac != frac: 0.0 else: clamp(frac, 0.0, 1.0)), 0.01)

# ---- a ring of progress -----------------------------------------------------------------------------

proc ringProgress*(value: float; lo = 0.0; hi = 1.0; size = 0; width = 0; color = Color();
                   inner = NaN; innerColor = Color(); label = ""; caption = ""; name = "";
                   countUp = true; roundEnds = true; to = Color(); glow = 0;
                   key = ""): Hit {.discardable.} =
  ## (0.99.32) A ring filled from the top as `value` goes from `lo` to `hi`, gliding to it; in its
  ## middle `label` (else the value's percent, counting up from 0 the first time: `countUp`)
  ## and `caption` under it ("in use"). `inner`: a second value, a thinner ring inside (swap
  ## beside memory), in `innerColor`. `size`: across, pixels (0: 160 design pixels); `width`:
  ## the ring's (0: a tenth of it). `to` and `glow`: the arc turning to another color, a light
  ## round it (`arc`); `roundEnds` false: cut square (3.1's always). Tap it: its `Hit` (it
  ## springs in under a finger). A screen reader reads it as a progress bar named `name` (else
  ## the caption), with its value.
  let d = if size > 0: size else: dp(160)
  let r = place(d, d)
  let id = makeId(fnv(key, fnv(name, fnv(caption, static(fnv("ringprogress:"))))))
  result = interact(id, r)
  let span = if hi > lo: hi - lo else: 1.0
  let frac = if value != value: 0.0 else: clamp((value - lo) / span, 0.0, 1.0)
  let frac2 = if inner != inner: NaN else: clamp((inner - lo) / span, 0.0, 1.0)
  let press = if glassLook(): sprungAt(id + 1, if result.down: 0.94 else: 1.0) else: 1.0
  let cx = float(r.x) + float(d) / 2
  let cy = float(r.y) + float(d) / 2
  let w = (if width > 0: float(width) else: float(d) / 10) * press
  let rad = float(d) / 2 * press
  let c = if color.a != 0: color elif glassLook(): accentColor() else: ui.theme.select
  let classic = not glassLook()
  let track = if classic: ui.theme.field elif flatLook(): flatVeil()
              else: withAlpha(ui.theme.text, if onDarkNow(): 40 else: 22)
  let shown = animatedAt(id + 2, frac, liveMs(700), start = if countUp: 0.0 else: NaN)
  ring(cx, cy, rad, w, track)
  if classic:
    ring(cx, cy, rad, 1, ui.theme.frame)
    ring(cx, cy, rad - w + 1, 1, ui.theme.frame)
  let top = -PI / 2
  let ends = roundEnds and not classic
  let shade = if to.a != 0: to elif glossLook(): mixColor(c, color(0, 0, 0), 0.25) else: Color()
  if shown > 0.002:
    arc(cx, cy, rad - (if classic: 1.0 else: 0.0), top, top + 2 * PI * shown, w - (if classic: 2.0 else: 0.0),
        c, ends, shade, float(dp(glow)))
  if frac2 == frac2:
    let c2 = if innerColor.a != 0: innerColor else: mixColor(c, ui.theme.field, 0.45)
    let r2 = rad - w - float(dp(6))
    let w2 = max(float(dp(3)), w * 0.4)
    let shown2 = animatedAt(id + 3, frac2, liveMs(700), start = if countUp: 0.0 else: NaN)
    ring(cx, cy, r2, w2, track)
    if shown2 > 0.002: arc(cx, cy, r2, top, top + 2 * PI * shown2, w2, c2, ends)
  # (the number in its middle: light numerals in the phone looks, bold in 3.1's)
  let big = if classic: style(bold = true, size = max(1.0, float(d) / float(FontH) / 4.2))
            else: style(light = true, size = max(1.0, float(d) / float(FontH) / 3.6))
  let small = style(size = smallText(0.85))
  let capH = if caption.len > 0: lineHeight(small) else: 0
  let ty = int(cy) - (lineHeight(big) + capH) div 2
  if label.len > 0: drawTabular(int(cx), ty, label, ui.theme.text, big, alCenter)
  else:
    let cid = id + 4                    # (a place: the text borrowed from it is passed by address)
    drawTabular(int(cx), ty, countUpAt(cid, frac * 100, 700, suffix = "%"), ui.theme.text, big, alCenter)
  if caption.len > 0:
    let cw = labelWidth(caption, small)
    drawLabel(int(cx) - cw div 2, ty + lineHeight(big), caption, secondaryText(), small)
  if result.focused: focusDots(inset(r, 2))
  ui.lastId = id
  ui.lastRect = r
  if accessOn:
    let k = accessNode(arProgressBar, if name.len > 0: name else: caption,
                       if label.len > 0: label else: countTexts[counts[id + 4]].s,
                       states = (if result.focused: {asFocusable, asFocused} else: {asFocusable}),
                       id = id, r = r)
    accessRange(k, lo, hi, (if value != value: lo else: value), 0)

# ---- a tile of one number ---------------------------------------------------------------------------

proc statTile*(label, value: string; frac = NaN; color = Color(); glyph = ""; key = "") =
  ## (0.99.32) A tile of one number: `label` small at its top, `value` large under it (its digits
  ## in their places as it changes), a `meterBar` `frac` full at its foot (NaN: none) in `color`.
  ## As wide as its cell: three in a `row([-1, -1, -1])`, folding in an `adaptive` row.
  let id = makeId(fnv(key, fnv(label, static(fnv("stattile:")))))
  let small = style(size = smallText(0.8))
  let big = style(bold = true, size = 1.15)
  let p = if glassLook() or cardStyle.styleOn: dp(14) else: dp(8)
  let meterH = if frac == frac: dp(6) + dp(12) else: 0
  let h = p + lineHeight(small) + dp(6) + lineHeight(big) + meterH + p
  let r = place(0, h, fill = true)
  cardFace(r, if cardStyle.styleOn: -1.0 elif glassLook(): min(tableRadius(), float(dp(20))) else: 0.0)
  var x = r.x + p
  if glyph.len > 0:
    text(x, r.y + p, glyph, if color.a != 0: color else: accentColor(), small)
    x += textWidth(glyph, small) + dp(5)
  pushClip(rect(r.x, r.y, r.w - p div 2, r.h))
  drawLabel(x, r.y + p, label, secondaryText(), small)
  drawTabular(r.x + p, r.y + p + lineHeight(small) + dp(6), value, ui.theme.text, big)
  popClip()
  if frac == frac:
    drawMeter(rect(r.x + p, r.y + r.h - p - dp(6), r.w - 2 * p, dp(6)), frac, color, id + 1)
  ui.lastId = id
  ui.lastRect = r
  if accessOn: accessNode(arLabel, label, value, id = id, r = r)

proc statTile*(label: string; value: float; decimals = 0; suffix = ""; frac = NaN;
               color = Color(); glyph = ""; key = "") =
  ## A tile of a number that glides to `value` as it changes (`countUp`), with `decimals` and
  ## `suffix`.
  let id = makeId(fnv(key, fnv(label, static(fnv("stattile:n")))))
  statTile(label, countUpAt(id, value, 700, decimals, suffix), frac, color, glyph, key)

# ---- a legend's dot -------------------------------------------------------------------------------

proc legendDot*(color: Color; title: string; detail = ""; key = "") =
  ## (0.99.32) What a color of a chart is: a dot of `color`, `title` beside it, `detail` small
  ## under it -- each cut with "..." to its cell's width.
  let st = style(bold = true, size = smallText(0.9))
  let sm = style(size = smallText(0.8))
  let dotR = dp(5)
  let h = lineHeight(st) + (if detail.len > 0: lineHeight(sm) + dp(2) else: 0)
  let tw = max(labelWidth(title, st), if detail.len > 0: textWidth(detail, sm) else: 0)
  let r = place(2 * dotR + dp(8) + tw, h)
  let x = r.x + 2 * dotR + dp(8)
  let room = max(dp(12), r.x + r.w - x)
  if not glassLook():
    fill(rect(r.x, r.y + lineHeight(st) div 2 - dotR, 2 * dotR, 2 * dotR), color)
    box(rect(r.x, r.y + lineHeight(st) div 2 - dotR, 2 * dotR, 2 * dotR), ui.theme.frame)
  else:
    disc(float(r.x + dotR), float(r.y + lineHeight(st) div 2), float(dotR), color)
  if translating():
    let t = tr(title)
    text(x, r.y, ellipsizeKept(t, room, st)[], ui.theme.text, st)
  else: text(x, r.y, ellipsizeKept(title, room, st)[], ui.theme.text, st)
  if detail.len > 0:
    text(x, r.y + lineHeight(st) + dp(2), ellipsizeKept(detail, room, sm)[], secondaryText(), sm)
  let id = makeId(fnv(key, fnv(title, static(fnv("legenddot:")))))
  ui.lastId = id
  ui.lastRect = r
  if accessOn: accessNode(arLabel, title, detail, id = id, r = r)

# ---- a trend on a fixed scale -----------------------------------------------------------------------

var trendPts: seq[(float, float)]       # (the points of the line: kept, written in place)
var trendArea: seq[(float, float)]
var trendSaid: string

proc trendChart*(values: openArray[float]; lo = 0.0; hi = 100.0; version = -1; h = 0;
                 color = Color(); smooth = true; fill = true; grid = 3; points = 60;
                 name = ""; key = "") =
  ## (0.99.32) The last `values` (the newest at the right) on a fixed scale, `lo` to `hi` -- a
  ## small change stays small --: a line in `color` (the accent's), `smooth` through its
  ## points, a soft fill under it fading down (`fill`), `grid` light lines across, a dot on the
  ## newest. `version` grows by one with each value (a sample's number): the line glides left a
  ## step as it comes, as `liveGraph`'s; -1 none. `points`: how many fit across. Drawn by the
  ## GPU's shapes, no picture kept. `name`: a screen reader's.
  let r = place(0, if h > 0: h else: dp(80), fill = true)
  let id = makeId(fnv(key, fnv(name, static(fnv("trendchart:")))))
  ui.lastId = id
  ui.lastRect = r
  if r.w <= 0 or r.h <= 0: return
  let c = if color.a != 0: color elif glassLook(): accentColor() else: ui.theme.select
  let line = if glassLook(): withAlpha(ui.theme.text, if onDarkNow(): 30 else: 22) else: ui.theme.shadow
  for k in 0 ..< max(0, grid):
    let y = if grid <= 1: r.y + r.h - 1 else: r.y + (r.h - 1) * k div (grid - 1)
    hline(r.x, y, r.w, line)
  let n = min(values.len, max(2, points))
  if n < 2: return
  let step = float(r.w) / float(max(2, points) - 1)
  # (a new value: the line glides left from a step to the right of where it ends)
  var st = state(id)
  var shift = 0.0
  if version >= 0:
    if version == st.aux + 1: st.aux2 = ui.now - (300 - liveMs(300))   # (left alone: no glide)
    st.aux = version
    state(id) = st
    let t = if smoothScrolling: (ui.now - st.aux2) / 300 else: 1.0
    if t < 1:
      shift = step * (1 - easeOut(t))
      wakeInShown(r, 16, "a trend gliding")
  let span = if hi > lo: hi - lo else: 1.0
  template yOf(v: float): float =
    float(r.y + r.h - 1) - float(r.h - 2) * clamp(((if v != v: lo else: v) - lo) / span, 0.0, 1.0)
  let first = values.len - n
  let x0 = float(r.x + r.w - 1) + shift - step * float(n - 1)
  trendPts.setLen(0)
  if smooth and glassLook():
    # (through its points: Catmull-Rom's curve, four steps between two, kept in its rows)
    for i in 0 ..< n - 1:
      let p0 = yOf(values[first + max(0, i - 1)])
      let p1 = yOf(values[first + i])
      let p2 = yOf(values[first + i + 1])
      let p3 = yOf(values[first + min(n - 1, i + 2)])
      for s in 0 ..< 4:
        let t = float(s) / 4
        let t2 = t * t
        let y = 0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 +
                       (3 * p1 - p0 - 3 * p2 + p3) * t2 * t)
        trendPts.add (x0 + step * (float(i) + t), clamp(y, float(r.y), float(r.y + r.h - 1)))
    trendPts.add (x0 + step * float(n - 1), yOf(values[^1]))
  else:
    for i in 0 ..< n: trendPts.add (x0 + step * float(i), yOf(values[first + i]))
  pushClip(r)
  if fill:
    trendArea.setLen(0)
    for p in trendPts: trendArea.add p
    trendArea.add (trendPts[^1][0], float(r.y + r.h))
    trendArea.add (trendPts[0][0], float(r.y + r.h))
    if glassLook():
      # (fading down: the shape in bands, each fainter -- shapes alone, no picture)
      let bands = 10
      for k in 0 ..< bands:
        let by = r.y + r.h * k div bands
        pushClip(rect(r.x, by, r.w, r.y + r.h * (k + 1) div bands - by))
        polygon(trendArea, withAlpha(c, 60 * (bands - k) div bands))
        popClip()
    else: polygon(trendArea, mixColor(ui.theme.field, c, 0.25))
  let lw = if glassLook(): float(dp(2)) else: max(1.0, float(dp(1)))
  for i in 1 ..< trendPts.len:
    thickLine(trendPts[i - 1][0], trendPts[i - 1][1], trendPts[i][0], trendPts[i][1], lw, c)
  let (lx, ly) = trendPts[^1]
  if glassLook():
    disc(lx, ly, float(dp(6)), withAlpha(c, 60))
    disc(lx, ly, float(dp(4)), c)
  else: fill(rect(int(lx) - dp(3), int(ly) - dp(3), dp(6), dp(6)), c)
  popClip()
  if accessOn:
    trendSaid.setLen(0)                  # (the newest value, written in place)
    let v = values[^1]
    if v == v: trendSaid.addFixed(int64(round(v * 10)), 1)
    accessNode(arImage, name, trendSaid, id = id, r = r)

# ---- busy: a bar, a spinner -------------------------------------------------------------------------

proc busyBar*(shown = true; h = 0; color = Color(); name = "Busy"; key = "") =
  ## (0.99.32) An indeterminate bar while `shown`: a light crossing it, over and over, fading in
  ## and out as it comes and goes (it takes its room only then). 3.1: blocks crossing a sunk
  ## box; the phone looks: a capsule. Frames only while it can be seen; with less movement
  ## asked, a still part of it. `name`: a screen reader's.
  let id = makeId(fnv(key, static(fnv("busybar:"))))
  let p = presenceAt(id, shown, 220)
  if not p.present: return
  let r = place(0, if h > 0: h elif glassLook(): dp(4) else: dp(10), fill = true)
  ui.lastId = id
  ui.lastRect = r
  let c = if color.a != 0: color elif glassLook(): accentColor() else: ui.theme.select
  let a = int(p.t * 255)
  let moving = smoothScrolling
  let at = if moving: float(ui.now mod 1100) / 1100 else: 0.35
  if not glassLook():
    fill(r, ui.theme.field)
    box(r, ui.theme.shadow)
    # (3.1's blocks, three of them crossing)
    let bw = max(dp(6), r.h - 4)
    let x0 = r.x + 2 + int(float(r.w + 3 * (bw + 2)) * at) - 3 * (bw + 2)
    pushClip(inset(r, 1))
    for k in 0 ..< 3:
      fill(rect(x0 + k * (bw + 2), r.y + 2, bw, r.h - 4), withAlpha(c, a))
    popClip()
  else:
    let rad = float(r.h) / 2
    roundRect(r, rad, withAlpha(c, a * 40 div 255))
    let w = max(r.h, r.w div 3)
    let e = if moving: at * at * (3 - 2 * at) else: at      # (eased in and out)
    let x = r.x - w + int(float(r.w + w) * e)
    pushClip(r)
    roundRect(rect(x, r.y, w, r.h), rad, withAlpha(c, a))
    popClip()
  if moving or p.t < 1: wakeInShown(r, 16, "a busy bar")
  if accessOn: accessNode(arProgressBar, name, id = id, r = r)

# ---- a notice ------------------------------------------------------------------------------------

proc noticeColor(kind: BannerKind): Color =
  case kind
  of bkInfo: infoColor()
  of bkSuccess: goodColor()
  of bkWarning: warnColor()
  of bkError: badColor()

proc noticeCard*(glyph, title, text: string; kind = bkInfo; key = "") =
  ## (0.99.32) A card that says something worth knowing: `glyph` in the color of its `kind`
  ## (info, success, warning, error), `title` bold beside it, `text` under it wrapped -- as tall
  ## as the text. Its face tinted faintly with the kind's color.
  let c = noticeColor(kind)
  let tint = if glassLook(): mixColor(ui.theme.field, c, if onDarkNow(): 0.16 else: 0.1)
             else: mixColor(ui.theme.field, c, 0.12)
  beginSurfaceCard("", tint = tint, key = if key.len > 0: key else: title)
  let gw = if glyph.len > 0: textWidth(glyph, style(size = 1.2)) + dp(10) else: 0
  let (x, y) = (layoutX(), layoutY())
  if glyph.len > 0: text(x, y, glyph, readsOn(c, tint), style(size = 1.2))
  pushFrame(rect(x + gw, y, layoutWidth() - gw, 0))
  if title.len > 0: label title, bold = true
  if text.len > 0: paragraph(text, color = secondaryText())
  let used = popFrame()
  discard place(0, max(used, lineHeight(style(size = 1.2))), fill = true)
  endSurfaceCard()
  if accessOn: accessNode(arAlert, title, text, r = ui.lastRect)
