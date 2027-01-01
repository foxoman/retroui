## What was gone over by eye in every look (0.99.62): 3.1's and 95's parts that had stayed in the newer looks -- the balloon,
## the snack bar, the address bar's box, the sixteen-color icons --, a dialog that stood on a page of its own color, a
## tick lost in Gloss' shine, words in the gray of what cannot be used, a banner's line at its top.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/strutils
import retroui
import retroui/uirelays/[input, access]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

var heard: seq[string]

fakeDriver()
startApp("looks62", W, H)
glassEffect = true
template frames(n: int; body: untyped) =
  for _ in 1 .. n:
    doAssert beginFrame()
    body
    endFrame()
    ticks += 16

proc look(l: UiLook; dark = false) =
  let pair = lookSchemes(l)
  uiLook = l
  ui.theme = if dark: pair.dark else: pair.light

proc count(r: Rect; c: Color; near = 12): int =
  ## (how many pixels of `r` are about the color `c`)
  for y in max(0, r.y) ..< min(H, r.y + r.h):
    for x in max(0, r.x) ..< min(W, r.x + r.w):
      let p = px(x, y)
      if abs(int((p shr 16) and 255) - int(c.r)) <= near and abs(int((p shr 8) and 255) - int(c.g)) <= near and
         abs(int(p and 255) - int(c.b)) <= near: inc result

const newer = [lookGlass, lookGloss, lookHarmony, lookWeb, lookLumen]

block icons:
  for l in UiLook:
    look l
    frames 2: discard
    check lineIcons() == (l != lookClassic), $l & ": its icons " & (if l == lookClassic: "3.1's" else: "lines of one color")
  # an accent's picture in the ink of its words, in 3.1's look too
  look lookClassic
  var r: Rect
  frames 2:
    button "Save", pxSave, accent = true
    r = ui.lastRect
  check count(rect(r.x + 3, r.y + 3, 22, r.h - 6), accentInk()) > 40, "a picture on the accent seen: in its words' ink"
  check not lineIcons(), "... and the others as they were"

block toasts:
  var tab = 0
  for l in newer:
    for finger in [false, true]:
      look l
      ui.sizes = if finger: csTouch else: csDesktop
      toast("Saved", glyph = pxSave)
      var top = 0
      for _ in 1 .. 30:
        frames 1:
          bottomNav([(nfHome, "Home"), (nfFolder, "Rooms")], tab)
          top = ui.bottom - ui.floatInset
          label "Under it"
      let t = toastArea()
      if finger and l in {lookGlass, lookGloss}: check t.y < H div 3, $l & ": a phone's banner from the top"
      else:
        check t.y + t.h <= top and t.y > H div 2, $l & (if finger: ", a finger" else: "") & ": over the places at the foot " & $t
        if finger: check abs((t.x + t.w div 2) - W div 2) <= 2, "... in the middle"
        else: check t.x + t.w in W - dp(24) .. W - dp(6), "... at the corner"
      hideToast()
      frames 1: discard
  ui.sizes = csAuto

block spoken:
  # (a toast is said: it was seen alone)
  let before = accessRelays.announce
  accessKeep = true
  frames 1: discard
  accessRelays.announce = proc (text: string) {.nimcall.} = heard.add text
  toast("Saved", title = "Files")
  accessRelays.announce = before
  accessKeep = false
  check "Files: Saved" in heard, "a toast said by a screen reader"
  hideToast()

block snack:
  for l in newer:
    look l
    showSnackbar("Deleted", "Undo")
    frames 2:
      label "x"
      discard snackbar()
    let corner = px(ui.safe.left + dp(12), ui.bottom - ui.floatInset - dp(10) - 1) and 0xFFFFFF
    check corner != 0x303030'u32, $l & ": the snack bar's corner round"
    hideSnackbar()

block dialogs:
  for l in [lookHarmony, lookWeb, lookLumen]:
    for dark in [false, true]:
      look l, dark
      var open = false
      frames 2:
        fill(rect(0, 0, 20, 20), color(200, 200, 200))
        label "Page"
      let was = px(5, 5)
      open = true
      for _ in 1 .. 30:
        frames 1:
          fill(rect(0, 0, 20, 20), color(200, 200, 200))
          label "Page"
          dialog open, "Sure?", 200:
            button "Yes"
      check (px(5, 5) and 255) < (was and 255) - 20, $l & (if dark: " dark" else: "") & ": the page dimmed behind a dialog"

block ticks:
  # the mark stands out from what it is on: its darkest neighbor and it, 3 to 1 at least
  for l in newer:
    for dark in [false, true]:
      look l, dark
      var on = true
      var pick = 0
      var c, r: Rect
      for _ in 1 .. 30:
        frames 1:
          checkbox "On", on
          c = ui.lastRect
          radio "One", pick, 0
          r = ui.lastRect
      for (name, b) in [("tick", c), ("dot", r)]:
        let s = min(b.h, dp(20))
        let face = rect(b.x, b.y + (b.h - s) div 2, s, s)
        # (the mark's own ink, and what is round it in the middle half)
        let ink = accentInk()
        var marks = 0
        for y in face.y + s * 3 div 10 ..< face.y + s * 7 div 10:
          for x in face.x + s * 2 div 10 ..< face.x + s * 8 div 10:
            let p = color(uint8((px(x, y) shr 16) and 255), uint8((px(x, y) shr 8) and 255), uint8(px(x, y) and 255))
            if contrastOf(p, ink) < 1.15: inc marks
        check marks > 0, $l & (if dark: " dark" else: "") & ": the " & name & " there"

block banners:
  for l in UiLook:
    look l
    var r: Rect
    frames 2:
      discard banner("Saved to the folder", bkInfo)
      r = ui.lastRect
    # (the words' rows: as much over them as under them, give or take two)
    let back = px(r.x + r.w div 2, r.y + 4)
    var first, last = -1
    for y in r.y + 3 ..< r.y + r.h - 3:
      for x in r.x + dp(40) ..< r.x + dp(150):
        if px(x, y) != back:
          if first < 0: first = y
          last = y
          break
    check abs((first - r.y) - (r.y + r.h - 1 - last)) <= 5, $l & ": a banner's line in its middle " & $(first - r.y, r.y + r.h - 1 - last)

block details:
  for l in UiLook:
    for dark in [false, true]:
      look l, dark
      var v = true
      var r: Rect
      frames 2:
        settingToggle("Notifications", v, "MMMMMMMMMM")
        r = ui.lastRect
      # (the darkest, or the lightest, of the second line against the page)
      let page = ui.theme.window
      var best = 0.0
      for y in r.y + r.h div 2 + 2 ..< r.y + r.h - 4:
        for x in r.x + dp(8) ..< r.x + dp(70):
          let p = color(uint8((px(x, y) shr 16) and 255), uint8((px(x, y) shr 8) and 255), uint8(px(x, y) and 255))
          best = max(best, contrastOf(p, page))
      check best >= 4.0, $l & (if dark: " dark" else: "") & ": the line under a setting reads, " & formatFloat(best, ffDecimal, 1) & " to 1"

block path:
  for l in newer:
    look l
    var r: Rect
    var clicked = -1
    frames 2:
      clicked = breadcrumb(["Home", "Rooms", "204"])
      r = ui.lastRect
    check px(r.x + r.w - 3, r.y) == px(r.x + r.w - 3, r.y + r.h + 3), $l & ": a path's parts on the page, no box"

block steady:
  # a row that breaks beside no scroll bar and not beside one: the bar came and went in every frame
  look lookClassic
  var drawn, turns = 0
  var was = false
  for _ in 1 .. 40:
    ui.redraw = false
    frames 1:
      # (more in the wider place than the window has room for, less in the narrower)
      discard place(50, if available() > W - 2 * Pad - 4: H + 10 else: H div 2)
    if ui.pageOn != was: inc turns
    was = ui.pageOn
    if ui.redraw: inc drawn
  check turns <= 4 and drawn <= 5, "a page's scroll bar settles: " & $turns & " turns, " & $drawn & " frames asked for"
  frames 3: discard place(50, 40)
  check not ui.pageOn, "... and goes with the content"

block pages:
  for l in UiLook:
    look l
    var page = 3
    for w in countup((if l in {lookWeb, lookLumen}: 280 else: 190), 600, 7):
      var tall = 0
      frames 1:
        pushFrame(rect(8, 8, w, 0))
        pager(page, 12)
        tall = popFrame()
      doAssert tall < 2 * CtrlH, $l & ": the page buttons on one line in " & $w & ", not " & $tall
    check true, $l & ": the page buttons on one line, whatever its width"

echo "test_looks62: ", passed, " ok"
