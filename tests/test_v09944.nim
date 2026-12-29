## 0.99.44: the Web look -- every kind of control drawn as today's web apps draw theirs, from
## shadcn/ui's tokens or from one color (`useWebAccent`, $RETRO_ACCENT), an app's own style still
## winning --; Harmony's main button the words' color; the parts of today's web apps (a button
## group, a text box with parts, a one-time code, a phone number, several chosen as chips, a
## state's pill, the steps of a task, slides); foldables (a fold across the window: split views
## and dialogs keep to its sides); the system's font and settings kept between starts.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils]
import retroui
import retroui/[parts, business, extras, designmd]
import retroui/uirelays/input
import harness

var passed = 0
proc check(ok: bool; what: string) =
  if not ok:
    echo "FAILED: ", what
    quit 1
  inc passed

fakeDriver()
startApp("v0.99.44", 640, 400)
themeFade = 0

proc luma(c: Color): int = (int(c.r) * 299 + int(c.g) * 587 + int(c.b) * 114) div 1000

# the Web look puts a style of its own on every kind of control; an app's own stays
block:
  let classicH = CtrlH
  uiLook = lookWeb
  ui.theme = webSchemes.light
  view = proc () =
    discard button("OK", isDefault = true)
  run(2)
  check webLook() and flatLook() and not phoneLook(), "the Web look: flat, not a phone's"
  check buttonStyle.styleOn and chipStyle.styleOn and cardStyle.styleOn and fieldStyle.styleOn and
        scrollStyle.styleOn, "the Web look styles every kind"
  check buttonStyle.radius == webRadius and cardStyle.radius == webRadius + 6, "its corners: webRadius"
  check buttonStyle.selected.color == webSchemes.light.accent, "the default button: what matters most"
  check CtrlH > classicH, "the Web look's controls roomier than 3.1's"
  let mine = ControlStyle(face: paint(color(10, 20, 30)), radius: 3)
  buttonStyle = mine
  run(2)
  check buttonStyle == mine, "a style the app set itself stays"
  uiLook = lookClassic
  ui.theme = Classic
  run(2)
  check not chipStyle.styleOn and not cardStyle.styleOn, "the look off: its styles gone"
  check buttonStyle == mine, "... and the app's own still there"
  buttonStyle = ControlStyle()

# one color makes the whole look
block:
  let amber = color(232, 155, 60)
  let light = webAccent(amber)
  let dark = webAccent(amber, dark = true)
  check light.primary == amber and dark.primary == amber and dark.ring == amber, "the color on what matters most"
  check luma(light.primaryForeground) < 80 and luma(dark.primaryForeground) < 80,
        "a bright color's words dark"
  check luma(webAccent(color(124, 58, 237)).primaryForeground) > 200, "a deep color's words light"
  check dark.foreground.r > dark.foreground.b and dark.background.r >= dark.background.b,
        "amber's grays warm"
  check luma(dark.background) < luma(dark.card) and luma(dark.card) < luma(dark.muted),
        "in the dark: the page, a card on it, a raised part on that"
  let gray = webAccent(color(128, 128, 128), dark = true)
  check gray.background.r == gray.background.g and gray.background.g == gray.background.b,
        "a gray: the grays neutral"
  useWebAccent(amber)
  check webSchemes.light.accent == amber and webSchemes.dark.accent == amber, "useWebAccent: both schemes"
  useWebTokens(webTokens(), webTokens(dark = true), 10)
  check webSchemes.light.accent != amber, "useWebTokens: the tokens' again"
  let blue = webTokens(wbSlate, wcBlue)
  check blue.primary == color(37, 99, 235) and webTokens(wbSlate, wcBlue, dark = true).primary ==
        color(59, 130, 246), "the presets: shadcn/ui's blue, 600 light and 500 dark"
  putEnv("RETRO_ACCENT", "#e89b3c")
  themeFromEnv()
  delEnv("RETRO_ACCENT")
  check webSchemes.light.accent == amber, "RETRO_ACCENT: the Web look in that color"
  useWebTokens(webTokens(), webTokens(dark = true), 10)

# a design from a DESIGN.md (awesome-design-md's format): its tokens, its corners, its scheme
block:
  const sample = """---
version: alpha
name: Sample-design
description: "A made-up design for the test."

colors:
  primary: "#5e6ad2"
  on-primary: "#ffffff"
  ink: "#f7f8f8"
  ink-muted: "#8a8f98"
  canvas: "#010102"
  surface-1: "#0f1011"
  hairline: "#23252a"
  error: "#eb5757"

rounded:
  sm: 6px
  md: 8px
---

# Sample
Prose for a person.
"""
  let d = readDesignMd(sample)
  check d.name == "Sample-design" and d.colors.len == 8 and d.radius == 8.0 and d.dark,
        "a DESIGN.md read: its name, colors, corners, a dark page"
  check d.tokens.background == color(1, 1, 2) and d.tokens.primary == color(0x5e, 0x6a, 0xd2) and
        d.tokens.card == color(0x0f, 0x10, 0x11) and d.tokens.mutedForeground == color(0x8a, 0x8f, 0x98) and
        d.tokens.border == color(0x23, 0x25, 0x2a) and d.tokens.destructive == color(0xeb, 0x57, 0x57),
        "its tokens: the page, what matters most, a card, quieter words, lines, what failed"
  useDesignMd(sample)
  check uiLook == lookWeb and ui.theme == webSchemes.dark and webSchemes.dark.window == color(1, 1, 2) and
        webRadius == 8.0 and webSchemes.light.accent == color(0x5e, 0x6a, 0xd2),
        "useDesignMd: the Web look in its dark scheme, the light one made from its primary"
  check readDesignMd("# No tokens here\nJust prose.").colors.len == 0, "a DESIGN.md with no tokens: nothing"
  useWebTokens(webTokens(), webTokens(dark = true), 10)
  uiLook = lookClassic
  ui.theme = Classic

# Liquid Glass: the Glass look's switch green when on, its knob oblong
block:
  uiLook = lookGlass
  ui.theme = GlassLight
  var on = true
  var r: Rect
  view = proc () =
    toggle("Wi-Fi", on)
    r = ui.lastRect
  run(3)
  check liquidLook() and px(r.x + dp(6), r.y + r.h div 2) == ((uint32(liquidOn().r) shl 16) or
        (uint32(liquidOn().g) shl 8) or uint32(liquidOn().b)), "Liquid Glass: a switch on, green"
  uiLook = lookClassic
  ui.theme = Classic

# Harmony's main button: the words' color, its label the window's
block:
  uiLook = lookHarmony
  ui.theme = HarmonyLight
  check mainFace() == ui.theme.text and mainInk() == ui.theme.window, "Harmony: a black main button"
  uiLook = lookGlass
  ui.theme = GlassLight
  check mainFace() == accentColor(), "Glass: the accent's"
  uiLook = lookClassic
  ui.theme = Classic

# the parts of web apps
block:
  var got = -1
  var r: Rect
  view = proc () =
    let g = buttonGroup(["Copy", "Paste", "Cut"])
    if g >= 0: got = g
    r = ui.lastRect
  run(2)
  check got == -1, "a button group: none clicked"
  click(r, dx = r.w div 6)
  check got == 0, "a button group: the first clicked"
  click(r, dx = r.w - r.w div 6)
  check got == 2, "... the last"

block:
  var code = ""
  var done = false
  var r: Rect
  view = proc () =
    if otpEdit(code, 6): done = true
    r = ui.lastRect
  run(2)
  click(r, dx = 6)
  run(1)
  typeText("482913")
  run(3)
  check code == "482913", "a one-time code typed: " & code
  check done, "... and whole"

block:
  var site = "foxoman"
  var acted = false
  var r: Rect
  view = proc () =
    let ev = inputGroup(site, lead = "https://", trail = ".net", action = "Go")
    if ev.acted: acted = true
    r = ui.lastRect
  run(2)
  click(r, dx = r.w div 2)
  run(1)
  key(KeyEnter)
  run(2)
  check acted, "a text box's group: Enter is its action"

block:
  var chosen = @[0, 2]
  var r: Rect
  view = proc () =
    discard multiSelect(["Breakfast", "Parking", "Pool"], chosen)
    statusPill("Step 2/5", stInfo)
    statusDot("Online", stGood)
    discard stepTrack(["Install", "Build", "Test"], [ssDone, ssFailed, ssWaiting], ["15.0s", "", ""])
    r = ui.lastRect
  run(2)
  check chosen == @[0, 2], "several chosen: kept as they were"
  check r.h > 0 and r.w > 0, "the steps of a task drawn"
  check phoneNumber(0, "9123 4567").startsWith("+") and "91234567" in phoneNumber(0, "9123 4567"),
        "a phone number: its country's code and its digits"

# a fold down the window: the split's divider on it, a dialog kept to one side
block:
  simulateFold("book:320:20")
  let f = foldState()
  check f.posture == fpBook and f.separating and f.hinge.x == 310 and f.hinge.w == 20, "a book's fold"
  let (a, b) = foldHalves()
  check a.w == 310 and b.x == 330, "its halves"
  check foldCrosses(rect(200, 50, 240, 100)) and not foldCrosses(rect(10, 10, 100, 100)),
        "what it crosses"
  let moved = clearOfFold(rect(220, 100, 200, 120))
  check moved.x + moved.w <= 310 or moved.x >= 330, "a dialog moved off it"
  var pos = 200
  var second: Rect
  view = proc () =
    beginSplit(pos, 200)
    label "left"
    splitNext()
    label "right"
    second = ui.lastRect
    endSplit()
  run(2)
  check second.x >= 330 and second.x < 350 and pos == 200,
        "a split's divider on the fold (its second pane at " & $second.x & "), its place kept as it was"
  simulateFold("tabletop:200")
  check foldState().posture == fpTabletop and foldHalves().a.h == 200, "a laptop's fold"
  simulateFold("")
  check foldState().posture == fpNone, "no fold"

# a deck that snaps, in a memo (Ramsa TV's 1): let go between its stops, it glides on to one --
# the memo's code runs on while it moves, not drawn as kept the frame after
block:
  let deckId = makeId(0x0D3C4'u32)
  var deckX = 0
  let wasTouch = ui.touch
  ui.touch = true
  view = proc () =
    wakeIn(16)              # (something before it asks for frames as soon: the memo's own goes unseen)
    memo("deck", 0):
      let area = place(W, 120)
      scrollSnap(deckId, 300)
      scrollPan(deckId, deckX, 1200, area, sideways = true)
      scrollTick(deckId, deckX, 1200)
      for i in 0 .. 5:
        fill(rect(area.x + i * 300 - deckX, area.y, 290, area.h), if i mod 2 == 0: color(40, 80, 160)
                                                                   else: color(160, 80, 40))
  run(3)
  down(400, 60)
  run(1)
  for x in countdown(380, 220, 20):
    move(x, 60)
    run(1)
  up(220, 60)
  run(1)
  for i in 0 ..< 90: run(1)
  ui.touch = wasTouch
  check deckX mod 300 == 0 and not scrolling(deckId),
        "a deck let go in a memo glides on to its stop: " & $deckX

# a search bar asked whether it has the keys (Ramsa TV's 8); a word set from outside while it has
# them taken by the box, what the keyboard composed dropped (Ramsa TV's 9)
block:
  var words = ""
  var keys = false
  var pick = ""
  var barR: Rect
  view = proc () =
    searchBar(words, "Channels")
    keys = hasKeys() and ui.focus == firstIdOf(words, "search")
    barR = ui.lastRect
    if pick.len > 0:
      words = pick
      pick = ""
  ui.focus = 0
  ui.textFocusWanted = false
  let touchWas = ui.touch
  ui.touch = true                 # (a phone's: nothing takes the keys by itself)
  run(2)
  check not keys, "a search bar without the keys: hasKeys false"
  click(barR, dx = barR.w div 3)
  run(2)
  check keys, "...tapped: hasKeys true"
  var e = Event(kind: TextEditingEvent, composing: "foo", x: 3)
  queue.add e
  run(1)
  check ui.composing == "foo" and words == "", "the keyboard composing a word, the box's text unchanged"
  pick = "football"
  run(3)
  check words == "football" and ui.composing == "", "a word set from outside taken, the composed one dropped"
  typeText("s")
  run(2)
  check words == "footballs", "typing goes on at its end: " & words
  ui.touch = touchWas

# a bottom sheet dragged down by a finger (Ramsa TV's 7): it goes with it, what is behind lighter;
# let go a little way it springs back, past a third it slides away and closes
block:
  var open = true
  var sr: Rect
  let touchWas = ui.touch
  ui.touch = true
  view = proc () =
    fill(rect(0, 0, W, H), color(240, 240, 240))
    bottomSheet(open, "Options"):
      label "Sort by name"
      label "Sort by date"
      label "Hide watched"
    sr = sheetPlace()
  for i in 0 ..< 30: run(1)
  let top0 = sr.y
  let behind0 = px(10, 10)
  down(sr.x + sr.w div 2, sr.y + 8)
  run(1)
  for k in 1 .. 4:
    move(sr.x + sr.w div 2, top0 + 8 + k * 6)
    run(1)
  check sr.y >= top0 + 18 and px(10, 10) > behind0, "dragged by its top: it goes with the finger, " &
        "what is behind lighter (" & $(sr.y - top0) & " px down, a third of it " & $(sr.h div 3) & ")"
  run(8)                          # (the finger rests: no flick)
  up(sr.x + sr.w div 2, top0 + 32)
  for i in 0 ..< 30: run(1)
  check open and sr.y == top0, "let go a little way down: it springs back (" & $open & " " & $(sr.y - top0) & ")"
  down(sr.x + sr.w div 2, sr.y + 8)
  run(1)
  for k in 1 .. 8:
    move(sr.x + sr.w div 2, top0 + 8 + k * sr.h div 12)
    run(1)
  up(sr.x + sr.w div 2, top0 + 8 + 8 * sr.h div 12)
  for i in 0 ..< 30: run(1)
  check not open, "let go past a third of its height: it slides away, closed"
  open = true
  for i in 0 ..< 30: run(1)
  down(sr.x + sr.w div 2, sr.y + 8)
  run(1)
  for k in 1 .. 2:
    move(sr.x + sr.w div 2, top0 + 8 + k * 30)
    run(1)
  up(sr.x + sr.w div 2, top0 + 68)
  for i in 0 ..< 30: run(1)
  check not open, "flicked down a little way: closed"
  ui.touch = touchWas

# a web view's corners rounded (Ramsa TV's 10): a trailer in a rounded card
block:
  var round = 24.0
  view = proc () =
    fill(rect(0, 0, W, H), color(30, 40, 60))
    pushFrame(rect(40, 40, 400, 0))
    discard webView("html:<body style='margin:0;background:#e04040'><h1>Trailer</h1></body>",
                    height = 240, key = "card", radius = round)
    discard popFrame()
  run(3)
  check px(42, 42) == 0x1E283C'u32 and px(200, 200) == 0xE04040'u32,
        "rounded: its corner shows what is behind it, its middle the page"
  round = 0
  run(3)
  check px(42, 42) != 0x1E283C'u32, "square: its corner is the page's"

echo "test_v09944: ", passed, " checks passed"
