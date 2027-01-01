## Controls from phones, for phones and desktops alike: a navigation bar, wheel pickers (a
## day, a time), a number with - and + on either side, page dots, rows with actions behind
## them, an action sheet, a bottom sheet and a popover. Drawn in every look (Classic, Glass,
## Gloss); a mouse, the keyboard, fingers and screen readers work them all.
##
## .. code-block:: nim
##   case navBar("Settings", back = "Home", action = "Edit")
##   of npBack: nav.pop()
##   of npAction: editing = true
##   of npNone: discard
##   wheelPicker(["Small", "Medium", "Large"], size)
##   dateWheels(birthday)
##   quantity(cups, 1, 12)
##   pageDots(page, 5)
##   let hit = swipeRow("Invoice 1042", ["Archive", "Delete"], detail = "Al Noor Trading")
##   if hit.action == 1: deleteInvoice()
##   let pick = actionSheet(shareOpen, "Share", ["Mail", "Messages", "Delete"], destructive = 2)
##   bottomSheet(filtersOpen, "Filters"):
##     checkbox "Paid only", paidOnly
##   popover(infoOpen, infoAt, 240):
##     label "Saved two minutes ago"
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/[tables, math, unicode, algorithm, hashes, macros]
from std/strutils import nil
import uirelays/target   # (androidApp: an APK, not a program in Termux)
import gfx, core, widgets, business, desktop, extras, platform, nerdicons, modern
from pixelicons import inWay
import uirelays/input
from typeset import textIsRtl

template th: untyped = ui.theme

const white = color(255, 255, 255)
const black = color(0, 0, 0)

proc onDarkWindow(): bool {.inline.} = lumaOfColor(th.window) < 128

proc accentText(): Color =
  ## (the highlight as the color of text: lighter on a dark window, where it reads dim -- and
  ## moved on toward white, or black on a light one, until it reads on both the window and the
  ## fields, 4.5 to 1: a navigation bar's Back, a chosen tab's label, 0.95)
  let dark = onDarkWindow()
  let start = if dark: mixColor(accentColor(), white, 0.4) else: accentColor()
  let toward = if dark: white else: color(0, 0, 0)
  result = start
  var k = 0.0
  while (contrastOf(result, th.window) < 4.5 or contrastOf(result, th.field) < 4.5) and k < 0.8:
    k += 0.05
    result = mixColor(start, toward, k)

proc offIf(enabled: bool): set[AccessState] {.inline.} =
  if enabled: {} else: {asDisabled}

proc chevron(cx, cy, size: int; left: bool; c: Color; weight: float) =
  ## (a chevron `size` tall, its point to the left or the right: drawn, not a letter, so a
  ## right-to-left interface turns it round with the rest)
  let h = float(size) / 2
  let w = h * 0.62
  let x = float(cx)
  let y = float(cy)
  let tip = if left: x - w / 2 else: x + w / 2
  let back = if left: x + w / 2 else: x - w / 2
  thickLine(back, y - h, tip, y, weight, c)
  thickLine(tip, y, back, y + h, weight, c)

proc fade(r: Rect; c: Color; aTop, aFoot: int) =
  ## (`c` over `r`, from `aTop` opaque at its top to `aFoot` at its foot: a line at a time)
  if r.h <= 0: return
  for k in 0 ..< r.h:
    let a = aTop + (aFoot - aTop) * k div max(1, r.h - 1)
    if a > 0: hline(r.x, r.y + k, r.w, withAlpha(c, a))

proc sign(cx, cy, size: int; plus: bool; c: Color) =
  ## (a minus or a plus, `size` wide, in rectangles: sharp at every size)
  let t = max(1, dp(2))
  fill(rect(cx - size div 2, cy - t div 2, size, t), c)
  if plus: fill(rect(cx - t div 2, cy - size div 2, t, size), c)

# ---- the navigation bar -----------------------------------------------------------------------

type NavPick* = enum
  ## What was pressed in a `navBar`.
  npNone,      ## nothing
  npBack,      ## its Back button (or Alt+Left)
  npAction     ## its button at the end

proc bleed*(cell: Rect): Rect =
  ## A bar placed at the content's own edges, drawn from one side of the window to the other, up
  ## to the bars over it or to the cell before it -- as a phone's bars are, `navBar`'s and
  ## `appBar`'s (0.99.45: the app's own bands sized as theirs). (0.99.46) In a pane -- a column of a
  ## `row`, a side of a `split`, a panel -- to the pane's own edges, each side by itself: a reader's
  ## bar beside a list had a gap at each end. `cell` as it is where neither side is an edge (a card's).
  result = cell
  let clip = clipRect()
  let beside = besideColumns()
  let near = Pad + Gap
  let winL = ui.winX
  let winR = ui.winX + ui.w
  let r0 = cell.x + cell.w
  var left = cell.x
  var right = r0
  var (atL, atR) = (true, true)            # (0.99.47: each end an edge, though the bar is at it already)
  if cell.x <= winL + ui.safe.left + Pad + 1: left = winL
  elif clip.x > winL and cell.x >= clip.x and cell.x - clip.x <= near: left = clip.x
  elif beside.before: left = cell.x - Gap
  else: atL = false
  if r0 >= winR - ui.safe.right - Pad - 1: right = winR
  elif clip.x + clip.w < winR and r0 <= clip.x + clip.w and clip.x + clip.w - r0 <= near: right = clip.x + clip.w
  elif beside.after: right = r0 + Gap
  else: atR = false
  # (a card, a dialog: neither end an edge -- as it is)
  if not (atL and atR): return
  result.x = left
  result.w = right - left
  let top = if cell.y - Pad <= ui.barY + 1: ui.barY
            elif clip.y > ui.barY and cell.y >= clip.y and cell.y - clip.y <= near: clip.y
            else: cell.y - Gap
  result.h += cell.y - top
  result.y = top

proc topBarGap() =
  ## (0.99.46: iOS's bar begins at the status bar's foot, not the page's margin of 16 under it)
  if inTitlePlace(0): barToTop(0, inPanes = true)              # (0.99.47: the title bar itself, `wfUnified`)
  elif modernGlass() and fingers(): barToTop(if ui.safe.top > 0: 0 else: dp(4))

proc barGlass(r: Rect; radius: float; down: bool) =
  ## (0.99.46: a bar's button of glass -- on a dark page a little lighter than it, as iOS's)
  let tint = if onDarkWindow(): (if down: color(90, 90, 96) else: color(52, 52, 56))
             elif down: mixColor(th.field, th.text, 0.06) else: th.field
  if glassFx(): glassSurface(r, radius, tint, lift = 2) else: glassPlate(r, radius, tint, lift = 2)

proc navButton(id: Id; r: Rect; label: string; back, primary: bool; bg: Color; enabled: bool): bool =
  ## (a bar's button: 3.1's raised one; Glass its label alone in the highlight;
  ## Gloss a bordered one darker than the bar, Back with a
  ## point, its label white)
  var hit = interact(id, r, enabled = enabled, holdToo = true)
  if enabled:
    spaceKey(id, hit)
    if hit.focused:
      ui.takesEnter = true
      if keyHit(KeyEnter): hit.clicked = true
  var ink: Color
  if glossLook():
    glossBarButton(r, hit.down, back = back, done = primary)
    let st = glossButtonStyle()
    let tw = labelWidth(label, st)
    let p = min(r.h div 2, dp(13))
    let x0 = if back: r.x + p + (r.w - p - dp(8) - tw) div 2
             else: r.x + (r.w - tw) div 2
    let ty = r.y + (r.h - lineHeight(st)) div 2
    drawLabel(x0, ty - 1, label, withAlpha(black, 102), st)
    drawLabel(x0, ty, label, if enabled: white else: mixColor(white, bg, 0.5), st)
    if hit.focused: focusDots(inset(r, 3))
    if accessOn: accessNode(arButton, label, id = id, r = r, states = offIf(enabled))
    return hit.clicked
  elif modernGlass():
    # (Glass, as iOS's bars -- 0.99.46: a capsule of glass, its label or Back's chevron in the text's
    # color; the one that finishes the page one plain blue, its label white; held, it swells)
    let g = if hit.down: liquidSwell(r) else: r
    let pr = float(g.h) / 2
    if primary:
      liquidFace(g, pr, hit.down, tint = if enabled: accentColor() else: mixColor(accentColor(), bg, 0.5))
      ink = white
    else:
      barGlass(g, pr, hit.down)
      ink = th.text
  elif flatLook() and back:
    # (Harmony: Back an arrow alone, in the text's color, on a veil while pressed)
    if hit.down or hit.showsHover:
      roundRect(r, float(min(r.w, r.h)) / 2, flatVeil(hit.down))
    let ink = if enabled: th.text else: mixColor(th.text, bg, 0.55)
    let k = float(min(r.w, r.h)) * 0.22
    let cx = float(r.x) + float(r.w) / 2
    let cy = float(r.y) + float(r.h) / 2
    let t = max(1.6, float(dp(2)))
    thickLine(cx - k, cy, cx + k, cy, t, ink)
    thickLine(cx - k, cy, cx - k * 0.2, cy - k * 0.8, t, ink)
    thickLine(cx - k, cy, cx - k * 0.2, cy + k * 0.8, t, ink)
    if hit.focused: focusDots(inset(r, 2))
    if accessOn: accessNode(arButton, label, id = id, r = r, states = offIf(enabled))
    return hit.clicked
  elif glassLook():
    if hit.down or hit.showsHover:
      roundRect(r, glassRadius(r), withAlpha(th.text, if hit.down: 40 else: 18))
    ink = accentText()
  else:
    buttonFace(r, hit.down, 1, hot = enabled and hit.hover)
    ink = th.text
  # (a label straight on a bar of the app's own color: in its words' color, `MobileStyle`)
  if mobileStyle.bar.a != 0 and glassLook() and (back or not modernGlass()):
    ink = titleColors(true).fg
  if not enabled: ink = mixColor(ink, bg, 0.55)
  if modernGlass() and back:
    # (0.99.46: the chevron alone, as iOS 26's -- its label said by a screen reader)
    chevron(r.x + r.w div 2 - dp(1), r.y + r.h div 2, if fingers(): dp(18) else: max(dp(10), FontH * 3 div 4), true, ink,
            max(1.6, dpf(if fingers(): 2.4 else: 1.8)))
    if hit.focused: focusDots(inset(r, 2))
    if accessOn: accessNode(arButton, label, id = id, r = r, states = offIf(enabled))
    return hit.clicked
  let cw = if back: dp(11) else: 0
  let bold = false
  let tw = labelWidth(label, bold)
  let x0 = r.x + (r.w - tw - cw) div 2
  if back:
    chevron(x0 + dp(3), r.y + r.h div 2, max(dp(9), FontH * 2 div 3), true, ink,
            max(1.5, float(dp(2))))
  drawLabel(x0 + cw, r.y + (r.h - FontH) div 2, label, ink, bold)
  if hit.focused: focusDots(inset(r, 2))
  if accessOn: accessNode(arButton, label, id = id, r = r, states = offIf(enabled))
  hit.clicked

proc navBar*(title: string; back = ""; action = ""; enabled = true; done = false;
             menu = false; cancel = ""; actionEnabled = true): NavPick =
  ## A phone's navigation bar, the width of the row: the page's `title` in the middle, bold;
  ## a Back button before it (`back`: its label, a chevron before it; "" for none) and a
  ## button after it (`action`). Returns what was pressed. Alt+Left is Back too. Classic: a
  ## raised bar; Glass: the title bar's, its buttons' labels in the highlight; Gloss:
  ## the glossy blue-gray bar, white title, bordered buttons, Back with a point. `done`: the
  ## action is the one that finishes the page (Done, Save): blue in Gloss.
  ## `menu` (with no `back`): the button at its start is three lines -- the app's `sideMenu` --
  ## and returns `npBack`. (With a `PageStack`, `pageHeader` says Back by itself.) `cancel` (with
  ## no `back`): a plain button at its start -- Cancel on a sheet that asks for something, with
  ## Done or Save as `action` -- returning `npBack`. `actionEnabled` false: the button at its end
  ## grayed (Done until the form is filled).
  let h = if fingers(): dp(if modernGlass(): 52 else: 44) else: max(dp(32), CtrlH + dp(8))   # (0.99.46: iOS's buttons of 44)
  topBarGap()
  let cell = place(0, h, fill = true)
  let full = bleed(cell)
  let own = mobileStyle.bar.a != 0        # (the app's color for its bars: `MobileStyle`)
  let bg = if glassLook() or own: titleColors(true).bg else: th.face
  let fg = if mobileStyle.barText.a != 0: mobileStyle.barText
           elif glassLook() or own: titleColors(true).fg else: th.text
  let ends = titleBarRoom(full, fg)       # (0.99.47: the window's buttons on it, `wfUnified`)
  # (its buttons and title: in the cell's height)
  let r = rect(full.x + ends.left, cell.y, full.w - ends.left - ends.right, h)
  # (the modern glass effect: the bar is glass -- the window's face while nothing is under it,
  # what scrolls up under it showing through it blurred, as through a menu; its buttons glass
  # floating on it. Drawn over the content, on the dialogs' layer before any dialog, its buttons
  # taking input with the window's; the content under it takes none there. At the window's top
  # the glass goes on up under the status bar.)
  let fxBar = glassFx() and not own and layer() == LayerBase
  var band = full
  if fxBar:
    # (up to the window's top -- under the kit's own title bar when it draws one)
    let top = if ui.winY == 0: ui.captionH else: ui.winY
    if full.y <= ui.barY + 1: band = rect(full.x, top, full.w, full.y + full.h - top)
    setLayer(LayerDialog)
    inputAs = LayerBase
    glassBandFace(band)
  elif glassFx() and not own: fill(full, th.window)
  elif glassLook():
    titleBar(full, true)
    # (a soft shadow under it on the page, as the bar stood over it; Glass: a hairline)
    if glossLook(): glossBarShadow(full)
    elif modernGlass(): hline(full.x, full.y + full.h - 1, full.w, glassHair())
  else:
    fill(full, bg)
    hline(full.x, full.y, full.w, th.light)
    hline(full.x, full.y + full.h - 2, full.w, th.shadow)
    hline(full.x, full.y + full.h - 1, full.w, th.frame)
  # (Gloss: iOS 6's buttons -- 29 high on a 44 bar, 10 either side of their label, at least
  # 32 for it; Back's point 13 wide, 8 after its label)
  let bh = if glossLook(): min(h - dp(10), if fingers(): dp(29) else: CtrlH)
           elif modernGlass(): (if fingers(): dp(44) else: CtrlH)
           else: h - (if fingers(): dp(12) else: dp(8))
  let by = r.y + (h - bh) div 2
  let gloss = glossLook()
  let bst = glossButtonStyle()
  let glassPill = if fingers(): dp(44) else: CtrlH        # (Glass: its round buttons)
  let leftW = if back.len == 0 and cancel.len > 0:
                (if gloss: max(dp(32), labelWidth(cancel, bst)) + dp(20)
                 elif modernGlass(): max(glassPill, labelWidth(cancel) + dp(28))
                 else: labelWidth(cancel) + dp(18))
              elif back.len == 0: (if menu: (if gloss: dp(40) elif modernGlass(): glassPill else: dp(36)) else: 0)
              elif gloss: min(bh div 2, dp(13)) + max(dp(24), labelWidth(back, bst)) + dp(10)
              elif flatLook(): h - (if fingers(): dp(8) else: dp(4))     # (Harmony: the arrow alone)
              elif modernGlass(): glassPill             # (0.99.46: iOS 26's, a circle)
              else: labelWidth(back) + dp(11) + dp(18)
  let rightW = if action.len == 0: 0
               elif gloss: max(dp(32), labelWidth(action, bst)) + dp(20)
               elif modernGlass(): max(glassPill, labelWidth(action) + dp(28))
               else: labelWidth(action) + dp(18)
  let edge = if gloss: dp(5) elif modernGlass(): dp(if fingers(): GlassMargin else: 8) else: dp(6)
  let backH = if modernGlass(): glassPill else: bh
  if back.len > 0 and navButton(idOfLabel("navbar:", title, ":back"), rect(r.x + edge, r.y + (h - backH) div 2, leftW, backH),
                                back, true, false, bg, enabled):
    result = npBack
  if back.len == 0 and cancel.len > 0 and
     navButton(idOfLabel("navbar:", title, ":cancel"), rect(r.x + edge, by, leftW, bh), cancel, false, false, bg, enabled):
    result = npBack
  if back.len == 0 and cancel.len == 0 and menu:
    # (the side menu's button: three lines on a bar button)
    let mr = if modernGlass(): rect(r.x + edge, r.y + (h - glassPill) div 2, glassPill, glassPill)
             else: rect(r.x + edge, by, leftW, bh)
    let mid = idOfLabel("navbar:", title, ":menu")
    var mh = interact(mid, mr, enabled = enabled, holdToo = true)
    if enabled: spaceKey(mid, mh)
    var ink = fg
    if gloss: glossBarButton(mr, mh.down)
    elif modernGlass():
      # (a round button of glass, its lines in the text's color -- 0.99.46, as iOS's bars)
      let mg = if mh.down: liquidSwell(mr) else: mr
      barGlass(mg, float(mg.h) / 2, mh.down)
      ink = th.text
    elif glassLook():
      if mh.down or mh.showsHover: roundRect(mr, glassRadius(mr), withAlpha(th.text, if mh.down: 40 else: 18))
      ink = accentText()
    else: buttonFace(mr, mh.down, 1, hot = enabled and mh.hover)
    if gloss: ink = white
    let lw = if modernGlass(): mr.w * 7 div 16 else: min(mr.w - dp(16), dp(18))
    let t = max(1, dp(2))
    let gap = max(t + 2, dp(5))
    for k in -1 .. 1:
      let ly = mr.y + mr.h div 2 + k * gap - t div 2
      if gloss: fill(rect(mr.x + (mr.w - lw) div 2, ly - 1, lw, t), withAlpha(black, 102))
      fill(rect(mr.x + (mr.w - lw) div 2, ly, lw, t), ink)
    if mh.focused: focusDots(inset(mr, 2))
    if accessOn: accessNode(arButton, "Menu", id = mid, r = mr)
    if mh.clicked: result = npBack
  if action.len > 0 and navButton(idOfLabel("navbar:", title, ":action"), rect(r.x + r.w - edge - rightW, by, rightW, bh),
                                  action, false, done, bg, enabled and actionEnabled):
    result = npAction
  # the title in the middle of the bar, short of the buttons
  let flat = flatLook()
  let st = if glossLook(): style(bold = true, size = if fingers(): 1.333 else: 1.2)
           elif modernGlass(): style(bold = true, size = if fingers(): 1.0 else: 1.1)     # (0.99.46: iOS's 17)
           elif flat: style(bold = true, size = if fingers(): 1.3 else: 1.15)
           else: style(bold = true)
  # (a large title of the page's on the screen says it: the bar's own left out, `largeTitle`;
  # Harmony's at its start, after Back)
  let room = if flat: r.w - 2 * edge - leftW - rightW - dp(16)
             else: r.w - 2 * (max(leftW, rightW) + dp(12))
  template barTitle(t: string) =
    let tw = textWidth(t, st)
    let tx = if flat: r.x + edge + (if leftW > 0: leftW + dp(6) else: dp(10)) else: r.x + (r.w - tw) div 2
    let ty = r.y + (h - lineHeight(st)) div 2
    if glossLook(): text(tx, ty - 1, t, withAlpha(black, 102), st)    # (pressed in, as Gloss writes on bars)
    text(tx, ty, t, fg, st)
  # (0.99.16: a title that fits, untranslated, drawn as it is -- it was copied twice a frame)
  if not glassLook():
    if barSays.title != title: barSays.title = title
    barSays.frame = ui.frameNo
  if largeTitleShown(title) and glassLook(): discard
  elif translating() or textWidth(title, st) > max(dp(24), room):
    let t = ellipsizeKept(tr(title), max(dp(24), room), st)
    barTitle(t[])
  else: barTitle(title)
  if back.len > 0 and enabled and result == npNone and canInput() and not ui.keyUsed and
     ui.popup == 0 and hotkeyPressed("Alt+Left"):
    ui.keyUsed = true
    result = npBack
  # (a tap on its title: the page back to its top, as a tap on the status bar)
  let titleArea = rect(r.x + edge + leftW, r.y, max(0, r.w - 2 * edge - leftW - rightW), h)
  if tapIn(titleArea): askScrollTop()
  if accessOn: accessNode(arHeading, title, r = r)
  if fxBar:
    inputAs = -1
    setLayer(LayerBase)
    ui.blockers.add band
    glassBand.r = band
    glassBand.frame = ui.frameNo
  barFoot = (full.y + full.h, ui.frameNo)
  ui.lastId = 0
  ui.lastRect = cell

# ---- a bar of the app's own controls (0.99.45) --------------------------------------------------

var
  appBars: Table[Id, int]          # (each bar's height, as its controls took it last frame)
  appBarStack: seq[tuple[id: Id; y0: int; ends: tuple[left, right: int]]]
  appBarsSeen: tuple[frame, n: int]     # (0.99.46: which of the frame's bars this is: two with no
                                        # key had kept one height between them)

proc barInk*(): Color =
  ## (0.99.45) The color of words on the bar being drawn (`appBar`): white on Gloss's dark one, the
  ## page's text in the flat looks; the text's outside one. (0.99.46: `hereInk`, by its name on
  ## a bar.)
  hereInk()

proc beginAppBar*(key = ""; tools = false) =
  ## (0.99.45) Starts an `appBar`.
  if appBarsSeen.frame != ui.frameNo: appBarsSeen = (ui.frameNo, 0)
  inc appBarsSeen.n
  let id = makeId(fnv(if key.len > 0: 0 else: appBarsSeen.n, fnv(key, static(fnv("appbar")))))
  let h = appBars.getOrDefault(id, if fingers(): dp(44) else: max(dp(32), CtrlH + dp(8)))
  topBarGap()
  # (0.99.46: a few pixels over its controls where the bar would start at them, under another bar)
  let over = layoutY() - bleed(rect(layoutX(), layoutY(), layoutWidth(), 1)).y
  if over < dp(6): skipDown(dp(6) - over)
  let y0 = layoutY()
  var full = bleed(rect(layoutX(), y0, layoutWidth(), h))
  if over < dp(6) and full.y == y0:
    full.y -= dp(6) - over
    full.h += dp(6) - over
  let own = mobileStyle.bar.a != 0
  var ink: Color
  if tools:
    # (a pane's tools: a tool bar's face)
    barFace(full)
    ink = th.text
    if not flatLook(): hline(full.x, full.y + full.h - 1, full.w, mixColor(th.window, th.text, 0.18))
  elif glassFx() and not own:
    fill(full, th.window)
    hline(full.x, full.y + full.h - 1, full.w, glassHair())
    ink = titleColors(true).fg
  elif glassLook():
    titleBar(full, true)
    if glossLook(): glossBarShadow(full)
    elif modernGlass(): hline(full.x, full.y + full.h - 1, full.w, glassHair())
    ink = titleColors(true).fg
  else:
    fill(full, th.face)
    hline(full.x, full.y, full.w, th.light)
    hline(full.x, full.y + full.h - 2, full.w, th.shadow)
    hline(full.x, full.y + full.h - 1, full.w, th.frame)
    ink = th.text
  if mobileStyle.barText.a != 0 and not tools: ink = mobileStyle.barText
  # (what stands right on it in its words' color: a label, a glyph alone, a two-line title. 0.99.46:
  # not the scheme's text changed -- a button, a tool button and a search box on it have faces of
  # their own, and wrote white on their white, Jamra)
  # (0.99.47: the window's buttons on it, `wfUnified`: its controls between them)
  let ends = titleBarRoom(full, ink)
  if ends.left + ends.right > 0: narrowColumn(ends.left, ends.right)
  appBarStack.add (id, y0, ends)
  let face = if own and not tools: mobileStyle.bar
             elif tools or not glassLook(): th.face
             else: titleColors(true).bg
  # (Gloss's softer words as its others: the bar's top is too light for less)
  beginInk(isBar, ink, face, muted = if glossLook() and not tools: ink else: Color())

proc endAppBar*() =
  ## (0.99.45) Ends a `beginAppBar`: its height kept for the next frame's face.
  if appBarStack.len == 0: return
  let b = appBarStack.pop()
  endInk()
  if b.ends.left + b.ends.right > 0: narrowColumn(-b.ends.left, -b.ends.right)
  let used = layoutY() - b.y0
  if used > 0 and appBars.getOrDefault(b.id, -1) != used:
    appBars[b.id] = used
    ui.redraw = true
  barFoot = (layoutY(), ui.frameNo)
  # (0.99.47, Jamra: room between the bar and the page's first control, as under `navBar` -- where
  # the bar has a face of its own: the flat looks' is the page's)
  if not flatLook() or mobileStyle.bar.a != 0: skipDown(dp(if fingers(): 6 else: 4))

template appBar*(body: untyped) =
  ## (0.99.45) The look's bar with the app's own controls on it -- a reader's five tool buttons and
  ## a title of two lines, a search box, a menu --: laid out as the body says (a `row`), on the
  ## bar's face from one side of the pane to the other and up to the bars over it (`bleed`), its
  ## height the controls' own. Words on it are in its ink (`barInk()`; the kit's labels and tool
  ## buttons take it by themselves). `navBar` is the bar of a title, Back and one action.
  ##
  ## .. code-block:: nim
  ##   appBar:
  ##     row([0, -1, 0, 0]):
  ##       if toolButton(nfChevronLeft, "Back"): back()
  ##       label(story.title)
  ##       if toolButton(nfShare, "Share"): share()
  ##       if toolButton(nfBookmark, "Save", checked = saved): save()
  beginAppBar()
  try:
    body
  finally:
    endAppBar()

template appBar*(key: string; tools: bool; body: untyped) =
  ## (0.99.45) An `appBar` of its own `key` (two on a page); `tools`: a pane's tools, on a tool
  ## bar's face.
  beginAppBar(key, tools)
  try:
    body
  finally:
    endAppBar()

# ---- wheel pickers -----------------------------------------------------------------------------

type WheelTurn = object
  pos: float              # the row at the band: between two while it turns
  vel: float              # rows a second, flung
  target: int             # the row it comes to rest on
  fromY, lastY, lastT, t: int
  fromPos: float
  dragging, moved: bool
  sel: int                # (`sel` as it was: the app may change it)

var
  turns: Table[Id, WheelTurn]
  wheelGroupOn: bool                                 # (wheels drawn now go in one frame)
  wheelRects: seq[tuple[r: Rect; focused: bool]]     # (... these, so far)

proc drumColor(): Color =
  ## (a wheel's face: white, as phones had it; the field's in a dark scheme)
  if glossLook() and not onDarkWindow(): color(252, 252, 252) else: th.field

proc drumFrame(): int =
  ## (how thick a wheel's frame is: Gloss's a dark band round it)
  if glossLook(): dp(6) else: 2

proc wheelStyle(): TextStyle =
  ## (a wheel's rows: Gloss's bold, iOS 6's 25 points on a phone)
  if glossLook(): style(bold = true, size = if fingers(): 1.67 else: 1.15) else: TextStyle()

proc drumSide(x, y, h: int; left: bool) =
  ## (Gloss: a drum's side at `x` -- a black line, then a band of lavender gray fading into the
  ## drum, to its right (`left`: the drum's left side) or to its left)
  let edge = if onDarkWindow(): mixColor(drumColor(), black, 0.5) else: glossTint(color(200, 202, 220))
  let n = max(4, dp(4))
  for k in 1 .. n:
    vline(if left: x + k else: x - k, y, h, mixColor(edge, drumColor(), float(k - 1) / float(n)))
  vline(x, y, h, black)

proc drumColumn(c: Rect) =
  ## (Gloss: a wheel's white drum, its sides shaded as it turns away)
  fill(c, drumColor())
  if c.w < 12: return
  drumSide(c.x, c.y, c.h, true)
  drumSide(c.x + c.w - 1, c.y, c.h, false)

proc glossDrumFrame(o, u: Rect) =
  ## (Gloss: the picker's dark glass round its wheels -- `o` its outside, `u` the wheels --, lit
  ## as glass at its top, a black line round the wheels and a faint light one under them)
  let bg = glossTint(color(32, 33, 47))
  let rad = float(dp(6))
  for strip in [rect(o.x, o.y, o.w, u.y - o.y), rect(o.x, u.y + u.h, o.w, o.y + o.h - u.y - u.h),
                rect(o.x, u.y, u.x - o.x, u.h), rect(u.x + u.w, u.y, o.x + o.w - u.x - u.w, u.h)]:
    if strip.w <= 0 or strip.h <= 0: continue
    pushClip(strip)
    glossTwoTone(o, rad, mixColor(bg, white, 0.35), mixColor(bg, white, 0.1), bg, mixColor(bg, white, 0.05))
    hline(o.x + int(rad), o.y, o.w - 2 * int(rad), withAlpha(black, 153))
    hline(o.x + int(rad), o.y + 1, o.w - 2 * int(rad), withAlpha(white, 102))
    roundFrame(rect(u.x - 1, u.y - 1, u.w + 2, u.h + 3), float(dp(4)), 1, withAlpha(white, 51))
    roundFrame(rect(u.x - 1, u.y - 1, u.w + 2, u.h + 2), float(dp(4)), 1, black)
    popClip()

proc drumFace(r: Rect; enabled, focused: bool) =
  ## (a wheel's frame and face: Gloss's dark glass round a white drum)
  if glossLook():
    let u = inset(r, drumFrame())
    glossDrumFrame(r, u)
    drumColumn(u)
  elif modernGlass():
    # (0.99.46, iOS's: no box round it, its rows on the page itself)
    if focused: focusHalo(r, float(dp(12)))
  elif glassLook(): fieldFace(r, th.field, enabled, focused)
  else: fieldFace(r, th.field, enabled)

proc glossWheelBand(band: Rect) =
  ## (Gloss: the band across the wheels, under its rows -- iOS 6's pane of lavender glass, its
  ## top half lighter with a hard edge at its middle)
  let base = if onDarkWindow(): mixColor(drumColor(), glossTint(color(85, 92, 153)), 0.5)
             else: glossTint(color(170, 173, 204))
  glossTwoTone(band, 0, mixColor(base, white, 0.8), mixColor(base, white, 0.2), base, mixColor(base, white, 0.2))

proc drumOverlay(inner, band: Rect; enabled, focused: bool) =
  ## (over the rows: the drum darker or fading toward its top and foot; the band across it)
  pushClip(inner)
  let third = inner.h div 3
  let dark = onDarkWindow()
  if glossLook():
    # (a drum: darker toward its top and its foot, darkest at its very ends; the band's lines,
    # and its shadow on the rows under it -- its glass is under the rows, `glossWheelBand`)
    let edge = max(4, inner.h div 14)
    fade(rect(inner.x, inner.y, inner.w, edge), black, if dark: 190 else: 150, 0)
    fade(rect(inner.x, inner.y + inner.h - edge, inner.w, edge), black, 0, if dark: 190 else: 150)
    fade(rect(inner.x, inner.y, inner.w, third), black, if dark: 140 else: 102, 0)
    fade(rect(inner.x, inner.y + inner.h - third, inner.w, third), black, 0, if dark: 140 else: 102)
    fade(rect(band.x, band.y + band.h, band.w, max(3, dp(5))), black, 77, 0)
    hline(band.x, band.y, band.w, withAlpha(black, 166))
    hline(band.x, band.y + 1, band.w, withAlpha(white, 26))
    hline(band.x, band.y + band.h - 1, band.w, withAlpha(black, 100))
  elif modernGlass():
    # (0.99.46: iOS's round gray band; the rows fade by their ink)
    roundRect(band, float(min(band.h div 2, dp(17))), withAlpha(color(118, 118, 128), if dark: 61 else: 31))
  elif glassLook():
    # (the rows fading into the field toward its top and its foot)
    fade(rect(inner.x, inner.y, inner.w, third), th.field, 210, 0)
    fade(rect(inner.x, inner.y + inner.h - third, inner.w, third), th.field, 0, 210)
    roundRect(rect(band.x + dp(3), band.y, band.w - dp(6), band.h), float(dp(6)),
              withAlpha(th.fieldText, if dark: 30 else: 16))
  else:
    hline(band.x, band.y, band.w, th.frame)
    hline(band.x, band.y + band.h - 1, band.w, th.frame)
    if focused: focusDots(inset(band, 2))
  popClip()

proc wheelRowH*(): int =
  ## The height of a wheel picker's row (taller for fingers; Gloss's iOS 6's 44 there).
  if fingers(): (if glossLook(): dp(44) else: dp(34)) else: ItemH + dp(7)

proc wheelImpl(items: openArray[string]; gen: proc (i: int): string; count: int; sel: var int;
               rows, w: int; enabled: bool; key, label: string): bool =
  template itemAt(i: int): string = (if gen != nil: gen(i) else: items[i])
  let n = max(0, count)
  let rows = max(3, rows or 1)                 # (odd: a row in the middle)
  let rh = wheelRowH()
  var ww = w
  if ww <= 0:
    if gen == nil:
      for s in items: ww = max(ww, textWidth(s, wheelStyle()))
    elif n > 0:
      for i in [0, n - 1, clamp(sel, 0, n - 1)]: ww = max(ww, textWidth(itemAt(i), wheelStyle()))
    ww += dp(30)
  let r = place(ww, rh * rows + 4)
  let id = if key.len > 0: idOfLabel("wheel:", key) else: idOf(sel, "wheel")
  let hit = interact(id, r, enabled = enabled and n > 0)
  # (in a group: its face alone, the group's frame and band round them all at its end)
  let grouped = wheelGroupOn and glassLook()
  if grouped:
    if not modernGlass(): fill(r, drumColor())             # (Gloss: its sides drawn with the group's, `endWheelGroup`)
    wheelRects.add (r, hit.focused)
  else: drumFace(r, enabled, hit.focused)
  if n == 0: return
  sel = clamp(sel, 0, n - 1)
  var t = turns.getOrDefault(id, WheelTurn(pos: float(sel), target: sel, sel: sel, t: ui.now))
  if not t.dragging and sel != t.sel:             # (the app set it: there at once)
    t.target = sel
    t.pos = float(sel)
    t.vel = 0
  let dt = clamp(float(ui.now - t.t) / 1000, 0.0, 0.1)
  t.t = ui.now
  let cy = r.y + r.h div 2
  var picked = -1
  if enabled:
    if hit.down and ui.pressed:
      t.dragging = true
      t.moved = false
      t.fromY = ui.my
      t.fromPos = t.pos
      t.vel = 0
      t.lastY = ui.my
      t.lastT = ui.now
    if t.dragging:
      if ui.active == id and ui.mouseDown:
        ui.dragsActive = true
        if abs(ui.my - t.fromY) > dp(4): t.moved = true
        if t.moved:
          var p = t.fromPos - float(ui.my - t.fromY) / float(rh)
          # (past either end: held back, as by a rubber band)
          if p < 0: p = p / 3
          elif p > float(n - 1): p = float(n - 1) + (p - float(n - 1)) / 3
          t.pos = p
          let ms = ui.now - t.lastT
          if ms > 0 and ui.my != t.lastY:
            let v = -float(ui.my - t.lastY) / float(rh) / (float(ms) / 1000)
            t.vel = if ms > 80: v else: t.vel * 0.3 + v * 0.7
            t.lastY = ui.my
            t.lastT = ui.now
      else:
        # let go: a click brings the row under it to the band; a drag flings it on
        t.dragging = false
        if not t.moved:
          picked = clamp(int(round(t.pos + float(ui.my - cy) / float(rh))), 0, n - 1)
          t.vel = 0
        elif not smoothScrolling or ui.now - t.lastT > 100 or abs(t.vel) < 2.0:
          t.vel = 0
          picked = clamp(int(round(t.pos)), 0, n - 1)
        else:
          t.vel = clamp(t.vel, -40.0, 40.0)
    if hit.hover and canInput() and ui.wheel != 0 and not ui.wheelUsed:
      ui.wheelUsed = true
      picked = clamp(t.target - ui.wheel, 0, n - 1)
      t.vel = 0
    if hit.focused and canInput() and not ui.keyUsed:
      var k = int.low
      case ui.key
      of KeyUp: k = t.target - 1
      of KeyDown: k = t.target + 1
      of KeyPageUp: k = t.target - (rows - 1)
      of KeyPageDown: k = t.target + (rows - 1)
      of KeyHome: k = 0
      of KeyEnd: k = n - 1
      else: discard
      if k != int.low:
        ui.keyUsed = true
        picked = clamp(k, 0, n - 1)
        t.vel = 0
      elif ui.typed.len > 0 and ui.typed[0] > ' ':
        # (a letter typed: the next row that starts with it)
        let want = ui.typed.runeAt(0).toLower
        for j in 1 .. n:
          let i = (t.target + j) mod n
          let s = itemAt(i)
          if s.len > 0 and s.runeAt(0).toLower == want:
            picked = i
            t.vel = 0
            break
  if accessOn and enabled and accessValueFor(id): picked = clamp(int(round(accessSet.num)), 0, n - 1)
  if picked >= 0:
    t.target = picked
    if not smoothScrolling: t.pos = float(picked)
  # turning by itself: flung, slowing, then settling on a row
  if not t.dragging:
    if t.vel != 0:
      t.pos += t.vel * dt
      t.vel *= pow(0.03, dt)
      if t.pos < -0.4 or t.pos > float(n) - 0.6 or abs(t.vel) < 2.0:
        t.vel = 0
        t.target = clamp(int(round(t.pos)), 0, n - 1)
        picked = t.target
    if t.vel == 0:
      let d = float(t.target) - t.pos
      if abs(d) < 0.01: t.pos = float(t.target)
      else: t.pos += d * min(1.0, dt * 14)
    if t.vel != 0 or t.pos != float(t.target): wakeIn(16)
  if picked >= 0 and picked != sel:
    sel = picked
    result = true
  t.sel = sel
  turns[id] = t
  # the rows, round the wheel: those away from the band closer together and fainter
  let inner = if grouped: r else: inset(r, drumFrame())
  let band = rect(inner.x, cy - rh div 2, inner.w, rh)
  let classic = not glassLook()
  if classic: fill(band, if enabled: th.select else: mixColor(th.field, th.gray, 0.4))
  elif glossLook():
    pushClip(rect(inner.x + 1, inner.y, inner.w - 2, inner.h))
    glossWheelBand(band)
    popClip()
  let rad = float(inner.h) / 2              # (the drum's radius: its edge a quarter turn from the band)
  let fieldInk = if enabled: th.fieldText else: th.gray
  let bandInk = if not enabled: th.gray
                elif classic: th.selectText
                else: th.fieldText
  for pass in 0 .. 2:
    # (above the band, under it, in it: a row half in the band in two colors)
    let clip = case pass
               of 0: rect(inner.x, inner.y, inner.w, band.y - inner.y)
               of 1: rect(inner.x, band.y + band.h, inner.w, inner.y + inner.h - band.y - band.h)
               else: band
    pushClip(clip)
    let reach = rad * PI / 2 / float(rh) + 1
    for i in max(0, int(floor(t.pos - reach))) .. min(n - 1, int(ceil(t.pos + reach))):
      let ang = (float(i) - t.pos) * float(rh) / rad
      if abs(ang) >= (if modernGlass(): 1.22 else: PI / 2): continue
      let y = float(cy) + rad * sin(ang)
      # (Gloss: black, as iOS 6's -- the drum's shading darkens the rows toward its ends)
      let c = if pass == 2: bandInk
              elif glossLook(): mixColor(fieldInk, drumColor(), min(0.4, (1 - cos(ang)) * 0.45))
              elif modernGlass(): mixColor(fieldInk, th.window, min(0.95, 0.24 + (1 - cos(ang)) * 1.08))
              else: mixColor(fieldInk, drumColor(), min(0.82, 0.3 + (1 - cos(ang)) * 0.9))
      let st = wheelStyle()
      template row(s: string) =
        text(inner.x + (inner.w - textWidth(s, st)) div 2, int(round(y)) - lineHeight(st) div 2, s, c, st)
      # (0.99.16: an item read where it is, not copied -- a seq's items, a wheel's three passes)
      if gen != nil:
        let g = gen(i)
        row(g)
      else: row(items[i])
    popClip()
  if not grouped: drumOverlay(inner, band, enabled, hit.focused)
  if accessOn:
    let k = accessNode(arSpinButton, label, value = itemAt(sel), id = id, r = r, states = offIf(enabled))
    accessRange(k, 0, float(n - 1), float(sel))

proc wheelPicker*(items: openArray[string]; sel: var int; rows = 5; w = 0; enabled = true;
                  key = ""; label = ""): bool {.discardable.} =
  ## A phone's picker wheel: `items` round a drum, `sel` in the band across its middle, `rows`
  ## of them showing (odd). Drag it -- let go fast and it spins on, slowing, and stops on a row
  ## --, click a row to bring it to the band, turn the mouse wheel; the keys: Up and Down, Page
  ## Up and Down, Home and End, a letter (the next item that starts with it). `w`: its width
  ## (0: the widest item's). `key`: its own id (wheels made in a loop); `label`: the name a
  ## screen reader says. True when `sel` changed (when it comes to rest on another row).
  wheelImpl(items, nil, items.len, sel, rows, w, enabled, key, label)

proc wheelPicker*(count: int; item: proc (i: int): string; sel: var int; rows = 5; w = 0;
                  enabled = true; key = ""; label = ""): bool {.discardable.} =
  ## A wheel of `count` items made as they show (`item(i)`): a long list (years, numbers)
  ## needs no seq of them. As the other `wheelPicker`; give `w` (else it is measured from the
  ## first, the last and the chosen item).
  wheelImpl([], item, count, sel, rows, w, enabled, key, label)

proc beginWheelGroup*() =
  ## Starts a group of wheels (see `wheelGroup`).
  wheelGroupOn = true
  wheelRects.setLen(0)

proc endWheelGroup*() =
  ## Ends a `beginWheelGroup`: the frame round its wheels, the band across them.
  wheelGroupOn = false
  if wheelRects.len == 0: return
  var u = wheelRects[0].r
  for (r, _) in wheelRects:
    let x1 = max(u.x + u.w, r.x + r.w)
    let y1 = max(u.y + u.h, r.y + r.h)
    u = rect(min(u.x, r.x), min(u.y, r.y), x1 - min(u.x, r.x), y1 - min(u.y, r.y))
  let rh = wheelRowH()
  let band = rect(u.x, u.y + u.h div 2 - rh div 2, u.w, rh)
  # (between the wheels: the drum's color -- Gloss: the band across too, a dark line in the
  # middle with each drum's side shaded either side of it, and at the group's ends)
  for i in 1 ..< wheelRects.len:
    let a = wheelRects[i - 1].r
    let b = wheelRects[i].r
    if b.x > a.x + a.w:
      let gap = rect(a.x + a.w, u.y, b.x - a.x - a.w, u.h)
      if not modernGlass(): fill(gap, drumColor())
      if glossLook():
        pushClip(gap)
        glossWheelBand(band)
        popClip()
    if glossLook():
      let mid = (a.x + a.w + b.x) div 2
      let lw = max(2, dp(2))
      drumSide(mid - lw div 2 - 1, u.y, u.h, false)
      drumSide(mid + lw - lw div 2, u.y, u.h, true)
      fill(rect(mid - lw div 2, u.y, lw, u.h), black)
  if glossLook():
    drumSide(u.x, u.y, u.h, true)
    drumSide(u.x + u.w - 1, u.y, u.h, false)
  drumOverlay(u, band, true, false)
  if glossLook():
    let f = drumFrame()
    glossDrumFrame(rect(u.x - f, u.y - f, u.w + 2 * f, u.h + 2 * f), u)
  elif not modernGlass():
    roundFrame(rect(u.x - 1, u.y - 1, u.w + 2, u.h + 2), float(dp(6)), 1,
               mixColor(th.field, th.fieldText, if onDarkWindow(): 0.34 else: 0.28))
  for (r, focused) in wheelRects:
    # (the wheel with the keys: the ring every control has -- 0.94: an accent ring of its own;
    # Gloss's too, 0.95)
    if focused:
      if glassLook(): focusHalo(r, float(dp(6)), gap = dp(1))
      else: roundFrame(rect(r.x - 1, r.y - 1, r.w + 2, r.h + 2), float(dp(4)), 2,
                       withAlpha(accentColor(), 190))
  wheelRects.setLen(0)

template wheelGroup*(body: untyped) =
  ## Wheels side by side as one picker, the way phones show a day or a time: one frame round
  ## them, one band across them (Classic: each in its own box).
  ##
  ## .. code-block:: nim
  ##   wheelGroup:
  ##     wheelPicker(sizes, size, w = dp(110))
  ##     wheelPicker(colors, color, w = dp(90))
  beginWheelGroup()
  try:
    row:
      keepOneLine()          # (0.99.9: never the hour over the minute in a cell too narrow)
      body
  finally:
    endWheelGroup()

const
  DayTexts = block:
    var a: array[31, string]
    for i in 0 ..< 31: a[i] = $(i + 1)
    a
  TwoDigitTexts = block:
    var a: array[60, string]
    for i in 0 ..< 60: a[i] = (if i < 10: "0" else: "") & $i
    a
  Hour12Texts = block:
    var a: array[12, string]
    for i in 0 ..< 12: a[i] = (if i == 0: "12" else: $i)
    a
  # (0.99.16: the wheels' days, hours and minutes written once, when the kit is built -- each
  # row drawn copied nothing: 84 strings a frame for a day's wheels)

var
  wheelKey: string                       ## (a wheel's key, written in the same string each frame)
  yearTexts: seq[string]                 ## (the year wheel's years, made for its range once)
  yearsMade = 0 .. -1
  minuteTexts: seq[seq[string]]          ## (the minutes by a step's, made once for each step)

proc keyOf(kind: string; at: pointer; part: char): lent string =
  wheelKey.setLen(0)
  wheelKey.add kind
  wheelKey.addInt cast[int](at)
  wheelKey.add part
  wheelKey

proc yearsOf(years: Slice[int]): lent seq[string] =
  if years != yearsMade:
    yearsMade = years
    yearTexts.setLen(0)
    for y in years: yearTexts.add $y
  yearTexts

proc minutesOf(step: int): lent seq[string] =
  if minuteTexts.len <= step: minuteTexts.setLen(step + 1)
  if minuteTexts[step].len == 0:
    for i in 0 ..< 60 div step: minuteTexts[step].add TwoDigitTexts[i * step]
  minuteTexts[step]

proc dateWheels*(d: var Date; years = 1900 .. 2100; enabled = true): bool {.discardable.} =
  ## A day as a phone picks one: wheels for the day, the month and the year side by side, in
  ## the order `dateStyle` writes them. True when `d` changed. (A day the month has not --
  ## 31 with April -- becomes its last.)
  if not valid(d): d = today()
  var day = d.day - 1
  var mon = d.month - 1
  var yr = clamp(d.year, years.a, years.b) - years.a
  var monthW = 0
  for m in monthNames: monthW = max(monthW, textWidth(tr(m), wheelStyle()))
  let order = case dateStyle
              of dsDMY: [0, 1, 2]
              of dsMDY: [1, 0, 2]
              of dsISO: [2, 1, 0]
  var changed = false
  wheelGroup:
    for part in order:
      case part
      of 0:
        accessName(tr("Day"))
        if wheelPicker(DayTexts.toOpenArray(0, daysInMonth(d.year, d.month) - 1), day,
                       w = textWidth("30", wheelStyle()) + dp(30), enabled = enabled,
                       key = keyOf("datewheels:", addr d, 'd'), label = tr("Day")): changed = true
      of 1:
        accessName(tr("Month"))
        if wheelPicker(12, proc (i: int): string = tr(monthNames[i]), mon, w = monthW + dp(30),
                       enabled = enabled, key = keyOf("datewheels:", addr d, 'm'), label = tr("Month")):
          changed = true
      else:
        accessName(tr("Year"))
        if wheelPicker(yearsOf(years), yr, w = textWidth("2000", wheelStyle()) + dp(30), enabled = enabled,
                       key = keyOf("datewheels:", addr d, 'y'), label = tr("Year")): changed = true
  if changed:
    let y = years.a + yr
    let m = mon + 1
    let nd = date(y, m, min(day + 1, daysInMonth(y, m)))
    if nd != d:
      d = nd
      result = true

proc timeWheels*(h, m: var int; minuteStep = 1; hours12 = false; enabled = true): bool {.discardable.} =
  ## A time as a phone picks one: wheels for the hour (0 to 23; or 1 to 12 and AM/PM with
  ## `hours12`) and the minute (by `minuteStep`). True when it changed.
  let step = clamp(minuteStep, 1, 30)
  var hi = if hours12: h mod 12 else: clamp(h, 0, 23)
  var half = if h >= 12: 1 else: 0
  var mi = clamp(m, 0, 59) div step
  var changed = false
  let hw = textWidth(if hours12: "12" else: "00", wheelStyle()) + dp(30)
  let mw = textWidth("00", wheelStyle()) + dp(30)
  wheelGroup:
    # (0.99.59: a time is read from its left in a right-to-left interface too: `timePicker`)
    let turned = mirrorsNow()
    if turned: space(mw + Gap)
    accessName(tr("Hours"))
    if hours12:
      if wheelPicker(Hour12Texts, hi, w = hw, enabled = enabled,
                     key = keyOf("timewheels:", addr h, 'h'), label = tr("Hours")): changed = true
    elif wheelPicker(TwoDigitTexts.toOpenArray(0, 23), hi, w = hw,
                     enabled = enabled, key = keyOf("timewheels:", addr h, 'h'), label = tr("Hours")):
      changed = true
    if turned: space(-hw - mw - 2 * Gap)
    accessName(tr("Minutes"))
    if wheelPicker(minutesOf(step), mi, w = mw, enabled = enabled,
                   key = keyOf("timewheels:", addr h, 'm'), label = tr("Minutes")): changed = true
    if turned:
      space(hw + Gap)
      if wheelRects.len == 2: swap(wheelRects[0], wheelRects[1])     # (side by side, for what is drawn between)
    if hours12:
      if wheelPicker(["AM", "PM"], half, w = max(textWidth("AM", wheelStyle()), textWidth("PM", wheelStyle())) + dp(30),
                     enabled = enabled, key = keyOf("timewheels:", addr h, 'p'), label = "AM/PM"):
        changed = true
  if changed:
    let nh = if hours12: hi + 12 * half else: hi
    let nm = mi * step
    if nh != h or nm != m:
      h = nh
      m = nm
      result = true

# ---- a number with - and + ---------------------------------------------------------------------

proc quantity*(v: var int; lo, hi: int; step = 1; w = 0; enabled = true; label = ""): bool {.discardable.} =
  ## A number between a - and a + (a phone's stepper: how many in a basket, a text's size).
  ## Click or tap either -- held, it goes on --; the keys: Up and Down (Right and Left too),
  ## + and -, Page Up and Down (ten steps), Home and End; the mouse wheel over it. `lo` and
  ## `hi` bound it; `label`: the name a screen reader says. True when `v` changed.
  let gloss = glossLook()
  let liquid = liquidLook()
  let piece = gloss or liquid        # (- and + in one piece after the number)
  let bh = if gloss and fingers(): dp(29) else: CtrlH
  let bw = if piece: max(bh * 3 div 2, dp(40)) else: max(bh, dp(30))
  let vw = max(textWidth($lo), textWidth($hi)) + dp(18)
  let r = place(if w > 0: w else: 2 * bw + vw, bh)
  let id = if label.len > 0: idOfLabel("quantity:", label) else: idOf(v, "quantity")
  # (Gloss: the number, then the stepper of its time -- - and + in one piece; 0.99.44, Liquid
  # Glass: a capsule of the quiet gray, a short line between its halves)
  let minus = if piece: rect(r.x + r.w - 2 * bw, r.y, bw, r.h) else: rect(r.x, r.y, bw, r.h)
  let plus = rect(r.x + r.w - bw, r.y, bw, r.h)
  let mid = if piece: rect(r.x, r.y, r.w - 2 * bw, r.h) else: rect(minus.x + minus.w, r.y, r.w - 2 * bw, r.h)
  let hm = interact(id + 1, minus, focusable = false, enabled = enabled and v > lo)
  let hp = interact(id + 2, plus, focusable = false, enabled = enabled and v < hi)
  let hit = interact(id, r, enabled = enabled, whole = true)
  var st = state(id)
  var nv = v
  if enabled:
    if (hm.down or hp.down) and ui.pressed:
      ui.focus = id
      st.aux2 = ui.now
      nv += (if hp.down: step else: -step)
    elif hm.down or hp.down:
      # (held: on, a step every 80 ms after the first 400)
      if heldFor() > 400 and ui.now - st.aux2 >= 80:
        st.aux2 = ui.now
        nv += (if hp.down: step else: -step)
      wakeIn(40)
    if hit.hover and canInput() and ui.wheel != 0 and not ui.wheelUsed:
      ui.wheelUsed = true
      nv += ui.wheel * step
    if hit.focused and canInput() and not ui.keyUsed:
      let fwd = if ui.rtl: KeyLeft else: KeyRight
      let bwd = if ui.rtl: KeyRight else: KeyLeft
      if ui.key == KeyUp or ui.key == fwd: nv += step; ui.keyUsed = true
      elif ui.key == KeyDown or ui.key == bwd: nv -= step; ui.keyUsed = true
      elif ui.key == KeyPageUp: nv += 10 * step; ui.keyUsed = true
      elif ui.key == KeyPageDown: nv -= 10 * step; ui.keyUsed = true
      elif ui.key == KeyHome: nv = lo; ui.keyUsed = true
      elif ui.key == KeyEnd: nv = hi; ui.keyUsed = true
      elif ui.typed == "+" or ui.typed == "=": nv += step
      elif ui.typed == "-": nv -= step
    if accessOn and accessValueFor(id): nv = int(round(accessSet.num))
  state(id) = st
  nv = clamp(nv, lo, hi)
  if nv != v:
    v = nv
    result = true
  # (3.1: two raised buttons, the number sunk between them; the newer looks: two faces, the
  # number between them on the window)
  let size = max(dp(8), FontH * 3 div 5)
  if gloss:
    # (one rounded piece, light gray lit from above, a line between its halves; a half pressed
    # darker)
    let s = rect(minus.x, r.y, 2 * bw, r.h)
    let rad = float(min(dp(6), r.h div 2))
    let dark = onDarkWindow()
    if not dark: roundRect(rect(s.x, s.y + 1, s.w, s.h), rad, withAlpha(white, 150))
    roundRect(s, rad, if dark: black else: color(140, 142, 148))
    for (b, hh) in [(minus, hm), (plus, hp)]:
      pushClip(b)
      let f = inset(s, 1)
      if dark:
        glossTwoTone(f, rad - 1, color(96, 98, 104), color(66, 68, 74), color(52, 54, 58),
                     color(36, 38, 42))
      elif hh.down:
        glossTwoTone(f, rad - 1, color(206, 206, 210), color(186, 186, 192), color(172, 172, 178),
                     color(160, 160, 166))
      else:
        glossTwoTone(f, rad - 1, white, color(242, 242, 244), color(229, 229, 233), color(212, 212, 218))
      popClip()
    vline(plus.x, s.y + 1, s.h - 2, if dark: black else: color(140, 142, 148))
    for (b, plusSign, on) in [(minus, false, v > lo), (plus, true, v < hi)]:
      let ink = if not (enabled and on): (if dark: color(110, 110, 116) else: color(170, 170, 176))
                elif dark: white else: color(70, 72, 78)
      if not dark: sign(b.x + b.w div 2, b.y + b.h div 2 + 1, size + dp(2), plusSign, withAlpha(white, 200))
      sign(b.x + b.w div 2, b.y + b.h div 2, size + dp(2), plusSign, ink)
  elif liquid:
    let s = rect(minus.x, r.y, 2 * bw, r.h)
    let rad = float(s.h) / 2
    roundRect(s, rad, liquidFill(th.window))
    if moreContrast: roundFrame(s, rad, float(max(1, dp(1))), withAlpha(th.text, 120))
    for (b, hh) in [(minus, hm), (plus, hp)]:
      if hh.down:
        pushClip(b)
        roundRect(s, rad, withAlpha(th.text, 20))
        popClip()
    fill(rect(plus.x, s.y + dp(4) + s.h div 5, max(1, dp(1)), max(1, s.h - 2 * (dp(4) + s.h div 5))),
         mixColor(th.window, th.text, 0.3))
    for (b, plusSign, on) in [(minus, false, v > lo), (plus, true, v < hi)]:
      sign(b.x + b.w div 2, b.y + b.h div 2, size + dp(2), plusSign,
           if enabled and on: th.text else: mixColor(th.text, th.window, 0.7))
  else:
    for (b, hh, plusSign, on) in [(minus, hm, false, v > lo), (plus, hp, true, v < hi)]:
      buttonFace(b, hh.down, 1, hot = enabled and on and hh.hover)
      let d = if hh.down and not glassLook(): 1 else: 0
      sign(b.x + b.w div 2 + d, b.y + b.h div 2 + d, size, plusSign,
           if enabled and on: th.text else: th.gray)
  let s = $v
  if not glassLook(): fieldFace(rect(mid.x - 1, mid.y, mid.w + 2, mid.h), th.field, enabled)
  let ink = if not glassLook(): (if enabled: th.fieldText else: th.gray) else: bareInk(Color(), enabled)
  # (its digits all as wide: counting up or down, the number does not shift -- 0.94)
  let bst = style(bold = true)
  let sw = tabularWidth(s, bst)
  let tx = mid.x + (mid.w - sw) div 2
  let ty = mid.y + (mid.h - FontH) div 2
  drawTabular(tx, ty, s, ink, bst)
  if hit.focused:
    # (the newer looks' ring outside it, apart, as every control's -- 0.94: its own accent ring)
    if glassLook():
      if ui.focusCues: focusHalo(r, glassRadius(r))
    else: focusDots(rect(tx - 3, ty - 1, sw + 6, FontH + 2))
  if accessOn:
    let k = accessNode(arSpinButton, label, value = s, id = id, r = r, states = offIf(enabled))
    accessRange(k, float(lo), float(hi), float(v), float(step))
  ui.lastId = id
  ui.lastRect = r

# ---- page dots ---------------------------------------------------------------------------------

proc pageDots*(page: var int; pages: int; enabled = true; label = "Page"): bool {.discardable.} =
  ## A phone's page dots, in the middle of the row: one a page, the one shown filled. Click a
  ## dot for its page, either side of them for the page before or after; the keys: Left and
  ## Right, Home and End. `page` from 0. True when it changed.
  if pages <= 0: return
  page = clamp(page, 0, pages - 1)
  let d = if fingers(): dp(8) else: dp(7)
  let gap = if fingers(): dp(18) else: dp(14)
  let h = if fingers(): dp(30) else: dp(20)
  let r = place(gap * pages + dp(16), h, fill = true)
  let id = idOf(page, "pagedots")
  let hit = interact(id, r, enabled = enabled)
  let x0 = r.x + (r.w - gap * pages) div 2
  var np = page
  if enabled:
    if hit.clicked:
      if ui.mx >= x0 and ui.mx < x0 + gap * pages: np = (ui.mx - x0) div gap
      elif ui.mx < x0: np = page - 1
      else: np = page + 1
    if hit.focused and canInput() and not ui.keyUsed:
      let fwd = if ui.rtl: KeyLeft else: KeyRight
      let bwd = if ui.rtl: KeyRight else: KeyLeft
      if ui.key == fwd: inc np; ui.keyUsed = true
      elif ui.key == bwd: dec np; ui.keyUsed = true
      elif ui.key == KeyHome: np = 0; ui.keyUsed = true
      elif ui.key == KeyEnd: np = pages - 1; ui.keyUsed = true
    if accessOn and accessValueFor(id): np = int(round(accessSet.num)) - 1
  np = clamp(np, 0, pages - 1)
  if np != page:
    page = np
    result = true
  let cur = if not enabled: th.gray
            elif liquidLook(): th.text
            elif glassLook() and not glossLook(): accentText()
            else: th.text
  let other = mixColor(th.text, th.window, if enabled: 0.72 else: 0.82)
  let cy = float(r.y + h div 2)
  if liquidLook():
    # (0.99.44, Liquid Glass: the dots on a capsule of glass, the one shown the text's color)
    let ph = min(h, d + dp(14))
    let plat = rect(x0 - dp(6), r.y + (h - ph) div 2, gap * pages + dp(12), ph)
    liquidFace(plat, float(ph) / 2)
  for i in 0 ..< pages:
    let cx = float(x0 + gap * i + gap div 2)
    if glossLook():
      # (iOS 6's: white dots in a dark halo, a shadow under them, the others half as strong)
      let k = if i == page: 1.0 else: 0.5
      let rd = float(d) / 2 - 0.5
      disc(cx, cy + 1.5, rd, withAlpha(black, int(51 * k)))
      disc(cx, cy, rd + 1.5, withAlpha(black, int(110 * k)))
      disc(cx, cy, rd, if enabled: withAlpha(white, int(235 * k)) else: withAlpha(th.gray, int(235 * k)))
      continue
    if i == page:
      disc(cx, cy, float(d) / 2, cur)
    elif not glassLook():
      # (3.1: the others hollow)
      disc(cx, cy, float(d) / 2, th.text)
      disc(cx, cy, float(d) / 2 - 1.2, th.window)
    else:
      disc(cx, cy, float(d) / 2, other)
  if hit.focused: focusDots(rect(x0 - dp(3), r.y + 1, gap * pages + dp(6), h - 2))
  if accessOn:
    let k = accessNode(arSlider, label, value = $(page + 1) & " / " & $pages, id = id, r = r,
                       states = offIf(enabled))
    accessRange(k, 1, float(pages), float(page + 1))

# ---- rows with actions behind them -------------------------------------------------------------

type SwipeHit* = object
  ## What happened to a `swipeRow`.
  clicked*: bool     ## the row was clicked or tapped (or Enter on it)
  action*: int       ## the action picked behind it (-1: none)
  deleted*: bool     ## in edit mode (`editTableGroup`): its Delete was tapped -- remove it

converter pressed*(h: SwipeHit): bool = h.clicked
  ## (0.99.47) The row's own press, in an `if`: `if swipeRow("Note", ["Delete"]): open("note")`.

proc swipeEdited(title, detail, glyph, key: string; hit: var SwipeHit): bool
  ## (a swipe row in a list being edited: as `tableRow`'s, its minus, Delete and grip)

var
  swipeOpen: Id                                        # (the row whose actions show: one at a time)
  swipeDrag: tuple[id: Id; x, y, off, mode: int]       # (the row being dragged; mode 1 across, 2 up or down)

type SwipeArea* = object
  ## (0.99.38) What `swipeActions` made of a row this frame.
  face*: Rect        ## where the row's content is drawn now -- slid aside while its actions show
  action*: int       ## the action behind its end picked (`trailing`'s; -1: none)
  lead*: int         ## the one behind its start picked (`leading`'s; -1: none)
  clicked*: bool     ## the row tapped or clicked (or Enter on it) while no action showed
  down*: bool        ## pressed now (not being slid): shade its face
  hover*: bool       ## the pointer over it (a mouse's)
  focused*: bool     ## it has the keyboard's focus, no action keyed

converter pressed*(h: SwipeArea): bool = h.clicked
  ## (0.99.47) A row with actions behind it: its own press, in an `if`, as a button's.

proc swipeActions*(r: Rect; key: string; trailing: openArray[string]; leading: openArray[string] = [];
                   colors: openArray[Color] = []; leadColors: openArray[Color] = [];
                   label = ""): SwipeArea =
  ## (0.99.38) Actions behind any row at `r` -- a card, a story's row, what the app draws --, as
  ## `swipeRow`'s: swiped toward its start (dragged with the mouse) the row slides aside and shows
  ## `trailing` at its end, toward its end `leading` at its start; a tap on one picks it (`action`,
  ## `lead`), a tap on the row hides them. The keys and a right click (a long press, the actions as
  ## a menu) as `swipeRow`'s. Draw the row's content after it, at `face`, over a fill of its own
  ## (what shows behind it is the actions'); `pushClip(r)` keeps what slides out of `r` cut off.
  ## `key`: the row's own id; `label`: what a screen reader says of it. One row's actions show at
  ## a time.
  ##
  ## .. code-block:: nim
  ##   let r = place(0, dp(72), fill = true)
  ##   let s = swipeActions(r, "story" & $story.id, ["Hide"], ["Save"])
  ##   pushClip(r)
  ##   fill(s.face, ui.theme.window)
  ##   drawStory(s.face, story)
  ##   popClip()
  ##   if s.lead == 0: save(story)
  ##   if s.action == 0: hide(story)
  result.action = -1
  result.lead = -1
  let id = makeId(fnv(key, static(fnv("swiperow:"))))
  var st = state(id)   # aux: how far it is slid now; aux2: where it goes; caret: the action keyed (+1 trailing, -1 leading)
  let pad = dp(14)
  var total, ltotal = 0
  for a in trailing: total += max(dp(64), labelWidth(a) + 2 * pad)
  for a in leading: ltotal += max(dp(64), labelWidth(a) + 2 * pad)
  if swipeOpen != id and st.aux2 != 0:
    st.aux2 = 0                                  # (another row's shown: this one's go)
    st.caret = 0
  let open = st.aux2 != 0 and st.aux == st.aux2
  # the actions behind it: `trailing` at its end, `leading` at its start
  # (a template, not a proc: a proc in it that used its names would be a closure, made each frame)
  template behind(acts: openArray[string]; cols: openArray[Color]; x0: int; idBase: int; shown: bool;
                  keyed: int; picked: var int) =
    var ax = x0
    for i, a in acts:
      let aw = max(dp(64), labelWidth(a) + 2 * pad)
      let ar = rect(ax, r.y, aw, r.h)
      let aid = id + Id(idBase + i)
      let ah = interact(aid, if open and shown: ar else: rect(ar.x, ar.y, 0, 0), focusable = false)
      if ah.clicked:
        picked = i
        st.aux2 = 0
        st.caret = 0
      if shown:
        let c = if i < cols.len and cols[i].a != 0: cols[i]
                elif idBase == 10 and i == acts.high: badColor()
                else: mixColor(th.gray, th.text, 0.25)
        if glossLook(): tintedFace(inset(ar, dp(5)), c, ah.down)
        else: fill(ar, if ah.down: mixColor(c, black, 0.2) else: c)
        drawLabel(ar.x + (aw - labelWidth(a)) div 2, ar.y + (ar.h - FontH) div 2, a, white)
        if keyed == i + 1: focusDots(inset(ar, dp(4)))
      if accessOn: accessNode(arButton, a, id = aid, r = ar)
      ax += aw
  behind(trailing, colors, r.x + r.w - total, 10, st.aux < 0, (if st.caret > 0: st.caret else: 0),
         result.action)
  behind(leading, leadColors, r.x, 60, st.aux > 0, (if st.caret < 0: -st.caret else: 0), result.lead)
  # the row over them, slid aside by its offset
  result.face = rect(r.x + st.aux, r.y, r.w, r.h)
  let covered = if st.aux < 0: rect(r.x, r.y, max(0, r.w + st.aux), r.h)
                else: rect(r.x + st.aux, r.y, max(0, r.w - st.aux), r.h)
  var hit = interact(id, covered)
  if hit.down and ui.pressed: swipeDrag = (id, ui.mx, ui.my, st.aux, 0)
  if swipeDrag.id == id:
    if ui.mouseDown:
      let dx = ui.mx - swipeDrag.x
      let dy = ui.my - swipeDrag.y
      if swipeDrag.mode == 0 and max(abs(dx), abs(dy)) > dp(8):
        swipeDrag.mode = if abs(dx) > abs(dy) and (trailing.len > 0 or leading.len > 0): 1 else: 2
      if swipeDrag.mode == 1:
        ui.dragsActive = true
        st.aux = clamp(swipeDrag.off + dx, (if total > 0: -total - dp(24) else: 0),
                       (if ltotal > 0: ltotal + dp(24) else: 0))
    else:
      # let go: open past half way, else closed
      if swipeDrag.mode == 1:
        st.aux2 = if st.aux < -total div 2 and total > 0: -total
                  elif st.aux > ltotal div 2 and ltotal > 0: ltotal
                  else: 0
        if st.aux2 != 0: swipeOpen = id
        hit.clicked = false
      elif swipeDrag.mode == 2:
        hit.clicked = false
      swipeDrag.id = 0
  if hit.clicked:
    if st.aux2 != 0:
      st.aux2 = 0                    # (a tap on a row whose actions show: they go)
      st.caret = 0
    else:
      result.clicked = true
  # the keys: toward the start (Left; Right in a right-to-left interface) the end's actions, back
  # along them; toward the end the start's
  if hit.focused and canInput() and not ui.keyUsed and (trailing.len > 0 or leading.len > 0):
    ui.takesEnter = true              # (Enter is the row's: its click, or the action picked)
    let toStart = if ui.rtl: KeyRight else: KeyLeft
    let toEnd = if ui.rtl: KeyLeft else: KeyRight
    if ui.key == toStart:
      if st.caret < 0:                             # (along the start's, toward the row: hidden past the last)
        ui.keyUsed = true
        if -st.caret < leading.len: dec st.caret
        else:
          st.aux2 = 0
          st.caret = 0
      elif trailing.len > 0:
        ui.keyUsed = true
        if st.aux2 == 0:
          st.aux2 = -total
          swipeOpen = id
          st.caret = 1
        else: st.caret = max(1, st.caret - 1)
    elif ui.key == toEnd:
      if st.caret > 0:
        ui.keyUsed = true
        if st.caret < trailing.len: inc st.caret
        else:
          st.aux2 = 0
          st.caret = 0
      elif leading.len > 0:
        ui.keyUsed = true
        if st.aux2 == 0:
          st.aux2 = ltotal
          swipeOpen = id
          st.caret = -leading.len
        else: st.caret = min(-1, st.caret + 1)
    elif ui.key == KeyEsc and st.aux2 != 0:
      ui.keyUsed = true
      st.aux2 = 0
      st.caret = 0
    elif (ui.key == KeyEnter or ui.key == KeySpace) and st.caret != 0:   # (Enter claimed above)
      ui.keyUsed = true
      if st.caret > 0: result.action = st.caret - 1
      else: result.lead = -st.caret - 1
      st.aux2 = 0
      st.caret = 0
    elif ui.key == KeyEnter:          # (Enter claimed above)
      ui.keyUsed = true
      result.clicked = true
  # sliding to where it goes
  if swipeDrag.id != id or swipeDrag.mode != 1:
    if not smoothScrolling: st.aux = st.aux2
    elif st.aux != st.aux2:
      let d = st.aux2 - st.aux
      st.aux += (if abs(d) <= 2: d else: d div 3 + (if d > 0: 1 else: -1))
      wakeIn(16)
  state(id) = st
  result.face = rect(r.x + st.aux, r.y, r.w, r.h)
  result.down = hit.down and swipeDrag.mode == 0
  result.hover = hit.showsHover
  result.focused = hit.focused and st.caret == 0 and st.aux == 0
  if accessOn and label.len > 0: accessNode(arListItem, label, id = id, r = r)
  # a right click: the actions as a menu
  ui.lastId = id
  ui.lastRect = r
  if trailing.len > 0 or leading.len > 0:
    # (0.99.43: a screen reader offers them as the row's own actions -- no swipe needed)
    let k = accessActions(leading, trailing)
    if k >= leading.len: result.action = k - leading.len
    elif k >= 0: result.lead = k
    contextMenu:
      for i, a in leading:
        if menuItem(a): result.lead = i
      for i, a in trailing:
        if menuItem(a): result.action = i

# ---- swiped to do it (0.99.45) ----------------------------------------------------------------------

type SwipeCommit* = object
  ## (0.99.45) What `swipeCommit` made of a row this frame.
  face*: Rect          ## where the row's content is drawn now: with the finger
  done*: SwipeDir      ## let go past the line: `sdLeft` (toward its start) `trailing` done, `sdRight`
                       ## `leading`; `sdNone` meanwhile
  armed*: bool         ## held past the line now: let go, and it is done
  clicked*: bool       ## tapped or clicked, not swiped
  down*: bool          ## pressed, not being swiped: shade its face

converter pressed*(h: SwipeCommit): bool = h.clicked
  ## (0.99.47) Its press, not a swipe, in an `if`, as a button's.

var commitDrag: tuple[id: Id; x, y, mode: int; armed: bool]

proc swipeLine*(w: int): int =
  ## (0.99.46) How far a row `w` wide is swiped before letting go does it: two fifths of it, 140
  ## design pixels at the most -- on a tablet's wide list two fifths was a drag across half the
  ## screen (Jamra).
  clamp(w * 2 div 5, dp(72), dp(140))

proc swipeStep(id: Id; r: Rect; hit: var Hit; trailing, leading: string;
               trailColor, leadColor: Color): SwipeCommit =
  ## (a row's swipe this frame: how far it is, the band it leaves behind drawn, done or gliding back)
  var st = state(id)              # (aux: how far it is slid now -- gliding back once let go)
  let line = swipeLine(r.w)
  if hit.down and ui.pressed: commitDrag = (id, ui.mx, ui.my, 0, false)
  if commitDrag.id == id:
    if ui.mouseDown:
      let dx = ui.mx - commitDrag.x
      let dy = ui.my - commitDrag.y
      if commitDrag.mode == 0 and max(abs(dx), abs(dy)) > dp(8):
        let way = (dx < 0 and trailing.len > 0) or (dx > 0 and leading.len > 0)
        commitDrag.mode = if abs(dx) > abs(dy) and way and not longPressed(): 1 else: 2
      if commitDrag.mode == 1:
        keepPress()                      # (0.99.46: across: the row's, the page stays where it is)
        st.aux = clamp(dx, (if trailing.len > 0: -r.w else: 0), (if leading.len > 0: r.w else: 0))
        let armed = abs(st.aux) >= line
        if armed != commitDrag.armed:
          commitDrag.armed = armed
          if touchFeel != nil: touchFeel(1)       # (felt as it crosses the line, either way)
    else:
      if commitDrag.mode == 1:
        if st.aux <= -line: result.done = sdLeft
        elif st.aux >= line: result.done = sdRight
        hit.clicked = false
      elif commitDrag.mode == 2: hit.clicked = false
      commitDrag.id = 0
      ui.redraw = true
  elif st.aux != 0:
    st.aux = if smoothScrolling: st.aux * 3 div 5 else: 0     # (back to its place, gliding)
    if abs(st.aux) < dp(2): st.aux = 0
    wakeIn(16)
  state(id) = st
  if st.aux != 0:
    # (the band it left behind, its action named at the content's edge, with the finger)
    let start = st.aux > 0
    let act = if start: leading else: trailing
    let armedNow = abs(st.aux) >= line
    let own = if start: (if leadColor.a != 0: leadColor else: goodColor())
              else: (if trailColor.a != 0: trailColor else: badColor())
    let c = if armedNow: own else: mixColor(th.gray, th.text, 0.25)
    let band = if start: rect(r.x, r.y, st.aux, r.h) else: rect(r.x + r.w + st.aux, r.y, -st.aux, r.h)
    fill(band, c)
    let lw = labelWidth(act)
    let lx = if start: max(r.x + dp(16), band.x + band.w - lw - dp(16))
             else: min(r.x + r.w - lw - dp(16), band.x + dp(16))
    pushClip(band)
    drawLabel(lx, r.y + (r.h - FontH) div 2, act, contrastInk(c, white, black))
    popClip()
  result.face = rect(r.x + st.aux, r.y, r.w, r.h)
  result.armed = commitDrag.id == id and abs(st.aux) >= line
  result.clicked = hit.clicked
  result.down = hit.down and not (commitDrag.id == id and commitDrag.mode == 1)

proc swipeCommit*(r: Rect; key: string; trailing = ""; leading = ""; trailColor = Color();
                  leadColor = Color(); label = ""): SwipeCommit =
  ## (0.99.45) A row swiped to do something at once -- archive, mark read, save --, as a phone's
  ## mail has it: dragged across (with the mouse too), its content goes with the finger and a band
  ## behind it names the action, gray until the finger is past the line (two fifths of the row, 140
  ## design pixels at most: `swipeLine`),
  ## then in its color (`trailColor`: red, `leadColor`: green by default), felt once; let go past
  ## it, it is done (`done`), else it glides back. `trailing`: swiped toward its start; `leading`:
  ## toward its end; "" none that way. Draw the row's content after it, at `face`, over a fill of
  ## its own, inside `pushClip(r)`. `swipeActions` shows buttons instead; offer the same actions
  ## in the row's menu, for the keys and screen readers.
  ##
  ## .. code-block:: nim
  ##   let r = place(0, dp(72), fill = true)
  ##   let s = swipeCommit(r, $story.id, trailing = "Hide", leading = "Save")
  ##   pushClip(r)
  ##   fill(s.face, ui.theme.window)
  ##   drawStory(s.face, story)
  ##   popClip()
  ##   if s.done == sdLeft: hide(story)
  ##   elif s.done == sdRight: save(story)
  let id = makeId(fnv(key, static(fnv("swipecommit:"))))
  var hit = interact(id, r)
  result = swipeStep(id, r, hit, trailing, leading, trailColor, leadColor)
  if accessOn: accessNode(arButton, (if label.len > 0: label else: key), id = id, r = r)

proc swipeRow*(title: string; actions: openArray[string]; detail = ""; glyph = "";
               colors: openArray[Color] = []; back = Color(); key = ""): SwipeHit =
  ## A list's row with actions behind it, as phones have them (Archive, Delete): swiped
  ## left -- or dragged with the mouse --, the row slides aside and shows them; a tap on one
  ## picks it, a tap on the row closes them. With the keyboard: Left shows them (Right in a
  ## right-to-left interface), Left and Right go along them, Enter picks, Esc hides them; a
  ## right click (a long press) opens them as a menu too. `detail`: a second, gray line;
  ## `glyph`: an icon before it (an icon font's); `colors`: the actions' (the last red when
  ## none is given); `back`: the row's color (the window's). One row's actions show at a
  ## time. `key`: its own id (rows of the same title). In edit mode (`editTableGroup`) it is
  ## edited as `tableRow`'s are: its minus, its Delete (`deleted`), its grip (`tableMoved`),
  ## no actions behind it meanwhile. (0.99.38) Any row of the app's own with actions behind it,
  ## at its start too: `swipeActions`.
  result.action = -1
  if swipeEdited(title, detail, glyph, key, result): return
  let two = detail.len > 0
  let h = (if two: FontH * 2 + dp(12) else: FontH + dp(14)) + (if fingers(): dp(12) else: 0)
  let r = place(0, h, fill = true)
  # (each its own call: `if key.len > 0: key else: title` as the argument copies the text, each frame)
  let s = if key.len > 0: swipeActions(r, key, actions, colors = colors, label = title)
          else: swipeActions(r, title, actions, colors = colors, label = title)
  result.action = s.action
  result.clicked = s.clicked
  let face = s.face
  # the row's face (slid aside: what goes past the row's start is cut off)
  pushClip(r)
  let bg = if back.a != 0: back else: th.window
  fill(face, bg)
  if s.down: fill(face, withAlpha(th.select, 40))
  elif s.hover: fill(face, hoverColor())
  var tx = face.x + Pad
  if glyph.len > 0:
    let gs = style(size = 1.3)
    text(tx, face.y + (face.h - lineHeight(gs)) div 2, glyph, readsHere(accentColor()), gs)
    tx += textWidth(glyph, gs) + dp(10)
  let room = face.x + face.w - Pad - tx
  if two:
    let y0 = face.y + (face.h - 2 * FontH - dp(2)) div 2
    text(tx, y0, ellipsizeKept(title, room)[], th.text, true)
    text(tx, y0 + FontH + dp(2), ellipsizeKept(detail, room)[], secondaryText())
  else:
    text(tx, face.y + (face.h - FontH) div 2, ellipsizeKept(title, room)[], th.text)
  hline(tx, r.y + r.h - 1, r.x + r.w - tx, mixColor(th.window, th.text, 0.14))
  popClip()
  if s.focused: focusDots(inset(r, 2))
  if accessOn:
    accessNode(arListItem, title, value = detail, id = ui.lastId, r = r)
  ui.lastRect = r

# ---- sheets: an action sheet, a bottom sheet, a popover ----------------------------------------

type
  SheetKind = enum skBottom, skMiddle, skPopover, skSide, skForm, skDrawer
  DrawerEdge* = enum
    ## (0.99.35) The edge a `drawer` slides in from.
    deLeft, deRight, deTop, deBottom

var
  drawerAt: DrawerEdge                                 # (the edge of the drawer begun now)
  sheetSeen: Table[Id, int]                            # (the frame each was drawn last: one just opened slides in)
  sheetMotion: Table[Id, tuple[lastY, lastT: int; vel: float; fromY, t0: int; closing: bool]]
    # (0.99.44: a bottom sheet dragged by a finger -- its speed as it goes; let go, it springs back
    # or slides away from `fromY`, since `t0`)
  sheetFrom: Table[Id, tuple[x, y: int]]               # (0.99.56: where the press was that opened each: its half of a foldable)
  sheets: seq[tuple[id: Id; was: Id; r: Rect; round: float]]   # (those being drawn, one in another)
  sheetRect: Rect                                      # (where the one begun last is: its caller draws its face)

proc sheetGlass(): Color =
  ## (Glass: the face of a sheet, an alert, an action sheet's cards -- white glass on a light
  ## window, smoked glass on a dark one, so its words in the scheme's ink read on it)
  if onDarkWindow(): mixColor(th.field, th.face, 0.35) else: th.field

proc ownCharcoal(): bool {.inline.} =
  ## (Gloss's side menu in iOS 6's charcoal: a scheme of its own, no colors of the app's)
  glossOwnScheme() and mobileStyle.bar.a == 0 and mobileStyle.sideMenu.a == 0

proc sideMenuFace(): Color =
  ## (a side menu's face: Gloss's charcoal, as the menus that slid out from under a page had it --
  ## in another scheme the bars' color, darker --; the window's in the other looks;
  ## `MobileStyle.sideMenu`)
  if mobileStyle.sideMenu.a != 0: mobileStyle.sideMenu
  elif glossLook():
    # (0.99.45: the charcoal, neutral, unless the app gave its bars a color -- an accent alone
    # made it brown under an orange one on black, Jamra)
    if ownCharcoal() or mobileStyle.bar.a == 0: color(44, 45, 48) else: glossBarColors().foot
  else: th.window

proc sideGlass(r: Rect): Rect =
  ## (Glass: the side menu's card in its sheet `r`: under the status bar, over the gesture bar,
  ## in from the screen's edge)
  let m = dp(10)
  rect(r.x + m, r.y + ui.safe.top + m, r.w - m, r.h - ui.safe.top - ui.safe.bottom - 2 * m)

proc tableRowPad(): int {.inline.} =
  ## How far a table row's words are in from its sides. (0.99.47: 12 past the face of a chosen or a
  ## pressed one, drawn 4 in from the row's ends in the flat looks -- 6 from it with a mouse.)
  if flatLook(): dp(16) elif fingers(): dp(if modernGlass(): 16 else: 12) else: dp(12)

proc beginSheet(open: var bool; id: Id; title: string; kind: SheetKind; width: int;
                anchor = Rect(); handle = false; drawFace = true; tapCloses = true;
                escCloses = true; side = -1): bool =
  if not open: return false
  var st = state(id)          # aux: its content's height last frame; aux2: when it opened; scrollY: dragged down by
  if sheetSeen.getOrDefault(id, -10) < ui.frameNo - 1:
    st.aux2 = ui.now
    st.scrollY = 0
    sheetMotion.del id
    sheetFrom[id] = (ui.mx, ui.my)
  sheetSeen[id] = ui.frameNo
  let was = ui.curDialog
  ui.curDialog = id
  ui.dialogTopNow = id
  pushLayer(LayerDialog)
  let top0 = if ui.winY == 0: ui.captionH else: ui.winY     # (under the kit's own title bar)
  var room = rect(ui.winX, top0, ui.w, ui.h - top0)
  # (0.99.56: a foldable half open: a sheet from below, an alert and a popover in the half that asked for it --
  # held as a laptop, a sheet from below in the lower one)
  let whole = room
  if kind in {skBottom, skMiddle, skPopover}:
    let half = if kind == skPopover: foldHalf(anchor.x + anchor.w div 2, anchor.y + anchor.h div 2)
               elif kind == skBottom and foldState().posture == fpTabletop: foldHalves().b
               else: (let at = sheetFrom.getOrDefault(id); foldHalf(at.x, at.y))
    if half.w < ui.w or half.h < ui.h: room = intersect(room, half)
  let atFoot = room.y + room.h >= whole.y + whole.h
  let handleH = if handle: dp(18) else: 0
  let titleH = if title.len > 0: FontH + dp(12) else: 0
  let below = if kind == skBottom and atFoot: ui.safe.bottom else: 0
  # (Gloss's popover: a dark frame round its white inside, as tablets had it then)
  let edge = if glossLook() and kind == skPopover and drawFace: dp(7) else: 0
  let fullForm = kind == skForm and (sizeClass() == scCompact or room.w < dp(width) + 2 * dp(24))
  # (the glass effect's bottom sheet: in from the screen's edges, the page showing round it)
  let floatSheet = kind == skBottom and glassFx() and not glassSolid
  let across = kind == skDrawer and drawerAt in {deTop, deBottom}    # (a drawer from the top or bottom)
  let w = if kind == skDrawer: (if across: room.w else: min(dp(width), room.w - dp(56)))
          elif floatSheet and sizeClass() == scCompact: room.w - 2 * dp(8)
          elif kind == skBottom and sizeClass() == scCompact: room.w
          elif fullForm: room.w
          elif kind == skForm: min(dp(width), room.w - 2 * dp(24))
          elif kind == skSide: min(dp(width), room.w - dp(56))
          else: min(dp(width), room.w - 2 * dp(8))
  let h = if kind == skDrawer: (if across: min(dp(width), room.h - dp(56)) else: room.h)
          elif kind == skSide or fullForm: room.h
          elif kind == skForm: min(st.aux + CardPad, room.h - dp(48))
          else: min(handleH + titleH + st.aux + 2 * CardPad + below + 2 * edge, room.h - dp(24))
  var x = room.x + (room.w - w) div 2
  var y = room.y + (room.h - h) div 2
  var arrowUp = true
  var ax = 0
  case kind
  of skBottom:
    y = room.y + room.h - h + st.scrollY - (if floatSheet: dp(8) else: 0)
    if smoothScrolling and ui.now - st.aux2 < 240:
      # (sliding up from below)
      let t = 1.0 - (ui.now - st.aux2) / 240
      y += int(float(h) * t * t * t)
      wakeIn(16)
  of skMiddle: discard
  of skForm:
    # (a phone's: the whole screen; a tablet's and a desktop's: a sheet in the middle -- both
    # sliding up from below; 0.99.44: a foldable's fold across it, in the half it is most in)
    if fullForm: y = room.y
    elif foldCrosses(rect(x, y, w, h)):
      let off = clearOfFold(rect(x, y, w, h))
      (x, y) = (off.x, off.y)
    if smoothScrolling and ui.now - st.aux2 < 260:
      let t = 1.0 - (ui.now - st.aux2) / 260
      y += int(float(room.y + room.h - y) * t * t * t)
      wakeIn(16)
  of skSide:
    # (from the left edge -- a right-to-left window turned over has it at the right -- sliding in. 0.99.60: turned
    # here too, it came from the left there)
    y = room.y
    x = room.x
    if smoothScrolling and ui.now - st.aux2 < 220:
      let t = 1.0 - (ui.now - st.aux2) / 220
      let off = int(float(w) * t * t * t)
      x -= off
      wakeIn(16)
  of skDrawer:
    # (0.99.35: from its edge, sliding in)
    case drawerAt
    of deLeft: x = room.x; y = room.y
    of deRight: x = room.x + room.w - w; y = room.y
    of deTop: x = room.x; y = room.y
    of deBottom: x = room.x; y = room.y + room.h - h
    if smoothScrolling and ui.now - st.aux2 < 220:
      let t = 1.0 - (ui.now - st.aux2) / 220
      let k = t * t * t
      case drawerAt
      of deLeft: x -= int(float(w) * k)
      of deRight: x += int(float(w) * k)
      of deTop: y -= int(float(h) * k)
      of deBottom: y += int(float(h) * k)
      wakeIn(16)
  of skPopover:
    let gap = dp(10)
    let under = anchor.y + anchor.h + gap
    if under + h <= room.y + room.h - dp(4) or anchor.y - gap - h < room.y: y = under
    else:
      y = anchor.y - gap - h
      arrowUp = false
    x = clamp(anchor.x + anchor.w div 2 - w div 2, room.x + dp(6), max(room.x + dp(6), room.x + room.w - w - dp(6)))
    ax = clamp(anchor.x + anchor.w div 2, x + dp(18), x + w - dp(18))
  # (0.99.43: Android's Back gesture on its way -- the sheet Back closes follows it, toward where
  # it goes: down, or back to its edge)
  if escCloses and kind != skPopover:
    let bg = backGesture()
    if bg.on:
      let p = bg.progress
      case kind
      of skSide: x -= int(float(w) * p * 0.35)
      of skDrawer:
        case drawerAt
        of deLeft: x -= int(float(w) * p * 0.35)
        of deRight: x += int(float(w) * p * 0.35)
        of deTop: y -= int(float(h) * p * 0.35)
        of deBottom: y += int(float(h) * p * 0.35)
      of skBottom: y += int(float(h) * p * 0.35)
      else:
        y += int(float(dp(64)) * p)
        x += (if bg.fromRight: -1 else: 1) * int(float(dp(24)) * p)
  let r = rect(x, y, w, h)
  if kind != skPopover:
    # (what is behind it, dimmed: Gloss as iOS 6 dimmed it, by half; 0.99.44: a bottom sheet
    # dragged down lightens it in step)
    # (0.99.46, Glass: iOS's: 17 % under a sheet, 21 under an alert; 43 and 47 in the dark)
    let dim = if glossLook(): 128
              elif modernGlass(): (if onDarkWindow(): (if kind == skMiddle: 119 else: 109) elif kind == skMiddle: 53 else: 43)
              elif onDarkWindow(): 120 else: 80
    let k = if kind == skBottom and st.scrollY > 0: max(0.0, 1 - st.scrollY / max(1, h)) else: 1.0
    fill(room, withAlpha(black, max(1, int(float(dim) * k))))
  notePlaced(r)
  # Esc, Back, a press outside close it; a bottom one's top drags it down
  if canInput():
    if escCloses and keyHit(KeyEsc): open = false
    elif escCloses and backPressed():
      cancelClose()
      open = false
    elif ui.pressed and not mouseIn(r) and takeAnyPress():
      if tapCloses: open = false
    elif kind == skBottom:
      # (0.99.44, Ramsa TV's 7: dragged down by its handle or its top it goes with the finger, the
      # page behind lightening in step; let go past a third of its height or flicked down it slides
      # away and closes, else it springs back -- an action sheet's top as a bottom sheet's)
      let grab = rect(r.x, r.y, r.w, max(handleH + titleH, dp(28)))
      var mo = sheetMotion.getOrDefault(id)
      if takePressIn(grab):
        ui.active = id
        ui.dragsActive = true
        st.anchor = ui.my - st.scrollY
        mo = (ui.my, ui.now, 0.0, 0, 0, false)
      if ui.active == id:
        if ui.mouseDown:
          st.scrollY = max(0, ui.my - st.anchor)
          let dt = ui.now - mo.lastT
          if dt > 0:
            mo.vel = mo.vel * 0.4 + 0.6 * float(ui.my - mo.lastY) / float(dt)
            mo.lastY = ui.my
            mo.lastT = ui.now
        else:
          ui.active = 0
          # (a flick: faster than a thousand design pixels a second as it was let go)
          let flicked = mo.vel > dpf(1.0) and ui.now - mo.lastT < 120 and st.scrollY > dp(8)
          let away = st.scrollY > h div 3 or flicked
          if not smoothScrolling:
            if away: open = false
            st.scrollY = 0
          elif st.scrollY > 0 or away:
            mo.fromY = st.scrollY
            mo.t0 = max(1, ui.now)
            mo.closing = away
      if mo.t0 != 0 and ui.active != id:
        let dur = if mo.closing: 180 else: 240
        let t = clamp(float(ui.now - mo.t0) / float(dur), 0.0, 1.0)
        let e = 1 - (1 - t) * (1 - t) * (1 - t)
        st.scrollY = if mo.closing: mo.fromY + int(float(h + dp(24) - mo.fromY) * e)
                     else: int(float(mo.fromY) * (1 - e))
        if t >= 1:
          if mo.closing: open = false
          st.scrollY = 0
          mo.t0 = 0
        else: wakeIn(16)
      if mo.t0 != 0 or ui.active == id: sheetMotion[id] = mo
      else: sheetMotion.del id
  if not open:
    popLayer()
    ui.curDialog = was
    ui.redraw = true
    state(id) = st
    return false
  # its face: 3.1's frame with a shadow; the newer looks' rounded, a soft shadow under it (a
  # bottom one's corners rounded at its top only)
  let rad = if kind == skSide or fullForm: 0.0
            elif floatSheet: float(dp(38))            # (0.99.46: iOS's)
            elif glassLook(): float(if kind == skPopover: dp(10) else: dp(14)) else: 0.0
  let fr = if kind == skBottom and not floatSheet: rect(r.x, r.y, r.w, r.h + int(rad)) else: r
  sheetRect = r
  let navy = (glossTone(0.385, 0.41), glossTone(0.65, 0.13))
  if not drawFace: discard
  elif kind == skDrawer:
    # (its shadow on the page beside it, on its open side; its face the window's, a line along it)
    let sh = dp(6)
    for k in 0 ..< sh:
      let a = 70 * (sh - k) div sh
      case drawerAt
      of deLeft: fill(rect(fr.x + fr.w + k, fr.y, 1, fr.h), withAlpha(black, a))
      of deRight: fill(rect(fr.x - 1 - k, fr.y, 1, fr.h), withAlpha(black, a))
      of deTop: fill(rect(fr.x, fr.y + fr.h + k, fr.w, 1), withAlpha(black, a))
      of deBottom: fill(rect(fr.x, fr.y - 1 - k, fr.w, 1), withAlpha(black, a))
    if not (glassLook() and frostedFace(fr, th.window, 0)): fill(fr, th.window)
    let line = if glassLook(): glassHair() else: th.frame
    case drawerAt
    of deLeft: vline(fr.x + fr.w - 1, fr.y, fr.h, line)
    of deRight: vline(fr.x, fr.y, fr.h, line)
    of deTop: hline(fr.x, fr.y + fr.h - 1, fr.w, line)
    of deBottom: hline(fr.x, fr.y, fr.w, line)
  elif kind == skSide and modernGlass():
    # (Glass: a card of frosted glass over the page, in from the screen's edges, its corners round)
    let g = sideGlass(fr)
    softShadow(g, float(dp(22)), 8)
    if not frostedFace(g, sheetGlass(), float(dp(22))): roundRect(g, float(dp(22)), withAlpha(sheetGlass(), 246))
    roundFrame(g, float(dp(22)), 1, if onDarkWindow(): withAlpha(white, 30) else: withAlpha(white, 200))
  elif kind == skSide:
    # (its shadow on the page beside it; its face the menu's: Gloss's charcoal, the others' window)
    let sx = fr.x + fr.w
    for k in 0 ..< dp(6):
      let a = 70 * (dp(6) - k) div dp(6)
      fill(rect(sx + k, fr.y, 1, fr.h), withAlpha(black, a))
    fill(fr, sideMenuFace())
  elif edge > 0:
    softShadow(fr, rad, 6)
    roundRect(fr, rad, glossTone(0.7, 0.08))
    roundRectShaded(inset(fr, 1), rad - 1, navy[0], navy[1])
    hline(fr.x + int(rad), fr.y + 1, fr.w - 2 * int(rad), withAlpha(white, 70))
    let inner = inset(fr, edge)
    roundRect(inner, max(0.0, rad - float(edge) + 2), th.field)
  elif fullForm:
    fill(fr, th.window)                 # (the whole screen: the page's own face, no frame)
  elif glassLook():
    softShadow(fr, rad, 6)
    # (a form's sheet holds content: solid; the others glass)
    if kind == skForm or not frostedFace(fr, th.window, rad): roundRect(fr, rad, th.window)
    roundFrame(fr, rad, 1, glassHair())
  else:
    fill(rect(fr.x + 3, fr.y + 3, fr.w, fr.h), withAlpha(black, 70))
    fill(fr, th.window)
    box(fr, th.frame)
  if kind == skPopover:
    # (its arrow, to the middle of what it is for)
    let s = dp(9)
    let at = if arrowUp: r.y else: r.y + r.h - 1
    let line = if edge > 0: glossTone(0.7, 0.08) elif glassLook(): glassHair() else: th.frame
    let inside = if edge > 0: (if arrowUp: navy[0] else: navy[1]) else: th.window
    for k in 0 .. s:
      let yy = if arrowUp: at - k else: at + k
      let half = s - k
      hline(ax - half, yy, 2 * half + 1, inside)
      fill(rect(ax - half - 1, yy, 1, 1), line)
      fill(rect(ax + half + 1, yy, 1, 1), line)
  if handle:
    roundRect(rect(r.x + r.w div 2 - dp(18), r.y + dp(if modernGlass(): 5 else: 7), dp(36), dp(5)), float(dp(5)) / 2,
              mixColor(th.window, th.text, 0.3))
  # (a drawer along a side, or from the top: under the status bar)
  let topIn = if kind == skDrawer and drawerAt != deBottom: max(0, ui.safe.top - (r.y - ui.winY)) else: 0
  if titleH > 0:
    let t = ellipsizeKept(tr(title), r.w - 2 * CardPad, style(bold = true))
    text(r.x + (r.w - textWidth(t[], true)) div 2, r.y + handleH + dp(6) + topIn, t[], th.text, true)
  if accessOn: accessBegin(arDialog, title, r, id, {asModal})
  state(id) = st
  # (0.99.43: a form's sheet with round corners keeps what is in it inside them -- its bar's face
  # was square over the sheet's rounded top)
  let round = if kind == skForm and rad > 0 and drawFace and edge == 0 and glassLook(): rad else: 0.0
  sheets.add (id, was, r, round)
  pushClip(inset(r, edge))
  if round > 0: beginMask(fr, round)
  nodeBegin(nkSheet, id, r, title)
  if kind == skSide and modernGlass():
    # (in the card, below its rounded top)
    let g = sideGlass(r)
    pushFrame(rect(g.x + dp(4), g.y + dp(10), g.w - dp(8), g.h - dp(20)))
  elif kind == skSide:
    # (its items from one side to the other, under the status bar: the whole height, for a panel)
    pushFrame(rect(r.x, r.y + ui.safe.top, r.w, r.h - ui.safe.top - ui.safe.bottom))
  elif kind == skDrawer:
    let below = if drawerAt != deTop: ui.safe.bottom else: 0
    pushFrame(rect(r.x + CardPad, r.y + topIn + titleH + CardPad, r.w - 2 * CardPad,
                   max(0, r.h - topIn - titleH - 2 * CardPad - below)))
  elif kind == skForm:
    # (its bar from one side to the other, under the status bar on a phone's whole screen)
    pushFrame(rect(r.x, r.y + (if fullForm: max(0, ui.safe.top - r.y) else: 0), r.w, 0))
  else:
    let sp = if side >= 0: side else: CardPad
    pushFrame(rect(r.x + sp + edge, r.y + handleH + titleH + CardPad + edge, r.w - 2 * sp - 2 * edge, 0))
  true

proc endSheet() =
  let s = sheets.pop()
  let used = popFrame()
  nodeEnd()
  if s.round > 0:
    endMask()
    roundFrame(s.r, s.round, 1, glassHair())     # (its edge over its bar)
  popClip()
  if accessOn: accessEnd()
  var st = state(s.id)
  if used != st.aux:
    st.aux = used
    ui.redraw = true
  state(s.id) = st
  popLayer()
  ui.curDialog = s.was

proc liquidPlatter(open: var bool; sid: Id; title, message: string; labels: openArray[string]; last: string;
                   primary, destructive, cancel: int; stacked: bool; anchor = Rect()): int =
  ## (0.99.46: iOS's alert and its action sheet, one platter of glass: 320 wide, corners of 34, its
  ## title and message at the start -- 30 in --, its buttons capsules 48 high, 16 in and 8 apart --
  ## two side by side where they fit, else one under another. `last`: a label more (Cancel's);
  ## `primary`: the one in the accent; `cancel`: what Esc says, -1 nothing. The one pressed, -1.)
  result = -1
  let n = labels.len + ord(last.len > 0)
  template labelAt(i: int): string = (if i < labels.len: labels[i] else: last)
  let pop = anchor.w > 0 and anchor.h > 0
  let was = open
  if not beginSheet(open, sid, "", if pop: skPopover else: skMiddle, if pop: 260 else: 320, anchor = anchor,
                    drawFace = false, tapCloses = pop or stacked, escCloses = cancel >= 0 or stacked):
    if was and not open: result = cancel
    return
  defer: endSheet()
  let r = sheetRect
  let rad = float(dp(34))
  if not frostedFace(r, sheetGlass(), rad):
    softShadow(r, rad, 6)
    roundRect(r, rad, sheetGlass())
  let inX = dp(14)                         # (its words: 30 from its side, 14 past the buttons')
  space(dp(6))
  for which in 0 .. 1:
    let tp = if which == 0: unsafeAddr title else: unsafeAddr message
    template txt: string = tp[]
    if txt.len == 0: continue
    let bold = which == 0
    let st = style(bold = bold, size = if bold or not fingers(): 1.0 else: 0.94)
    let lh = lineHeight(st) + dp(2)
    let room = cellRoom() - 2 * inX
    let lines = if uiLanguage() in ["", "en"]: wrapLinesKept(txt, room, bold) else: wrapLinesKept(tr(txt), room, bold)
    let br = place(0, lines[].len * lh, fill = true)
    for i in 0 ..< lines[].len:
      template ln: string = lines[][i]
      let tx = if textIsRtl(ln): br.x + br.w - inX - textWidth(ln, st) else: br.x + inX
      text(tx, br.y + i * lh, ln, if bold: th.text else: secondaryText(), st)
  space(dp(4))
  let bh = if fingers(): dp(48) else: CtrlH + dp(8)
  let bst = style(bold = true)
  var side = n == 2 and not stacked and not pop
  if side:
    # (side by side only where both fit)
    for i in 0 ..< n:
      if labelWidth(labelAt(i)) + dp(28) > (cellRoom() - dp(8)) div 2: side = false
  let pair = if side: place(0, bh, fill = true) else: Rect()
  if canInput() and ui.focus == 0 and n > 0: ui.focus = sid + Id(1 + (if primary >= 0: primary else: 0))
  var focusedAt = -1
  for i in 0 ..< n:
    let br = if side: rect(pair.x + i * ((pair.w - dp(8)) div 2 + dp(8)), pair.y, (pair.w - dp(8)) div 2, bh)
             else: place(0, bh, fill = true)
    let bid = sid + Id(1 + i)
    var hit = interact(bid, br, holdToo = true)
    spaceKey(bid, hit)
    if hit.focused:
      focusedAt = i
      ui.takesEnter = true
      if keyHit(KeyEnter): hit.clicked = true
    template lab: string = labelAt(i)
    if mnemonicHit(lab): hit.clicked = true
    let rr = float(br.h) / 2
    if i == primary:
      roundRect(br, rr, withAlpha(if i == destructive: badColor() else: accentColor(), if hit.down: 102 else: 255))
    else:
      roundRect(br, rr, withAlpha(color(120, 120, 128), (if onDarkWindow(): 82 else: 41) + (if hit.down: 40 elif hit.showsHover: 14 else: 0)))
    let ink = if i == primary: white elif i == destructive: badColor() else: th.text
    let st = if i == primary: bst else: style()
    drawLabel(br.x + (br.w - labelWidth(lab, st)) div 2, br.y + (br.h - lineHeight(st)) div 2, lab, ink, st)
    if hit.focused and ui.focusCues: focusDots(inset(br, 3))
    if accessOn: accessNode(arButton, lab, id = bid, r = br)
    if hit.clicked:
      result = i
      open = false
  if focusedAt >= 0 and canInput() and not ui.keyUsed:
    let to = if wayKey() in {KeyDown, KeyRight}: focusedAt + 1 elif wayKey() in {KeyUp, KeyLeft}: focusedAt - 1 else: -1
    if to >= 0 and to < n:
      ui.keyUsed = true
      ui.focus = sid + Id(1 + to)

proc actionSheet*(open: var bool; title: string; actions: openArray[string]; destructive = -1;
                  cancel = "Cancel"; message = ""; anchor = Rect()): int =
  ## A phone's action sheet, shown while `open`: what can be done to something, a button each
  ## -- the `destructive` one (Delete) in red --, Cancel apart under them. On a phone it comes
  ## up from the bottom, elsewhere in the middle of the window; what is behind it dims. Returns
  ## the action picked (and closes); -1 meanwhile, or when it was cancelled -- Cancel, Esc,
  ## the phone's Back, a tap beside it. Up and Down go along its buttons. Gloss: white glossy
  ## buttons on a dark sheet; Glass: its actions in a rounded card, Cancel in its own.
  ## `anchor`: the control that opened it (its `ui.lastRect`) -- it comes out of it,
  ## in a popover pointing at it, with no Cancel (a tap beside it is Cancel) and nothing behind
  ## it dimmed, as a tablet's did and the glass effect's do everywhere.
  result = -1
  let pop = anchor.w > 0 and anchor.h > 0
  let compact = sizeClass() == scCompact or ui.touch
  let sid = makeId(fnv(actions.len, fnv(title, fnv("actionsheet:"))))   # (idOf of them glued, not glued)
  if modernGlass() and not onMaterialNow():
    # (0.99.46: iOS 26's -- the alert's platter, its actions capsules one under another, Cancel the
    # last; from its button, a narrower one with no Cancel)
    let k = liquidPlatter(open, sid, title, message, actions, if pop: "" else: cancel, -1, destructive, -1, true, anchor)
    return if k >= actions.len: -1 else: k
  let gloss = glossLook() and not pop
  let cards = glassLook() and not glossLook() and not pop
  if not beginSheet(open, sid, "", (if pop: skPopover elif compact: skBottom else: skMiddle),
                    (if pop: 260 else: 320), anchor = anchor,
                    drawFace = pop or not (gloss or cards)): return
  defer: endSheet()
  let sr = sheetRect
  if gloss:
    # (iOS 6's: a gray sheet, see-through -- black on a dark window --, a shadow over what is
    # behind it, the light along its top fading out)
    let dark = onDarkWindow()
    let rad = float(if compact: 0 else: dp(10))
    if compact:
      hline(sr.x, sr.y - 1, sr.w, withAlpha(black, 102))
      hline(sr.x, sr.y - 2, sr.w, withAlpha(black, 40))
    else: softShadow(sr, rad, 5)
    roundRect(sr, rad, if dark: withAlpha(black, 153) else: withAlpha(glossTint(color(93, 98, 109)), 204))
    let fade = dp(30)
    var light {.global.}: seq[int]           # (0.99.16: its room kept, not made each frame)
    light.setLen(fade)
    for k in 0 ..< fade: light[k] = int(float(if dark: 89 else: 102) * (1 - k / fade))
    light[0] = max(light[0], 178)
    if fade > 1: light[1] += 50
    glossTopShade(sr, rad, light, white)
  let bh = if fingers(): dp(44) else: CtrlH + dp(10)
  let titleInk = if gloss: color(235, 236, 240) else: th.gray
  # (the title's and the message's places first: Glass draws its card under them too)
  var titleR, messageR: Rect
  if title.len > 0: titleR = place(0, FontH + dp(if cards: 12 else: 2), fill = true)
  # (0.99.59: a little room under the message in a card: it stood on the line)
  if message.len > 0: messageR = place(0, FontH + dp(if cards: 10 else: 2), fill = true)
  if title.len > 0 or message.len > 0:
    if cards: space(-Gap)
    else: space(dp(4))
  # (Glass: the actions one block, a line between them; Cancel apart)
  let joined = cards or pop
  let blockR = if joined and actions.len > 0: place(0, bh * actions.len, fill = true) else: Rect()
  let cardRad = if lumenLook(): lumenRadius(rect(0, 0, 100, 100), true) else: float(dp(14))
  if cards and actions.len > 0:
    let top = if title.len > 0: titleR.y - dp(6) elif message.len > 0: messageR.y - dp(6) else: blockR.y
    let card = rect(blockR.x, top, blockR.w, blockR.y + blockR.h - top)
    if not frostedFace(card, sheetGlass(), cardRad): roundRect(card, cardRad, withAlpha(sheetGlass(), 245))
    if top < blockR.y: hline(blockR.x, blockR.y, blockR.w, glassHair())
  if title.len > 0:
    # (Gloss: iOS 6's small title, not bold)
    let st = if gloss: style(size = if fingers(): 0.93 else: 1.0) else: style(bold = true)
    let t = ellipsizeKept(tr(title), titleR.w, st)
    let tx = titleR.x + (titleR.w - textWidth(t[], st)) div 2
    if gloss: text(tx, titleR.y - 1, t[], withAlpha(black, 110), st)
    text(tx, titleR.y + (if cards: dp(4) else: 0), t[], titleInk, st)
  if message.len > 0:
    let t = ellipsizeKept(tr(message), messageR.w)
    text(messageR.x + (messageR.w - textWidth(t[])) div 2, messageR.y, t[], titleInk)
  var focusedAt = -1
  for i in 0 .. (if pop: actions.len - 1 else: actions.len):
    let isCancel = i == actions.len
    if isCancel: space(if gloss: dp(14) else: dp(8))
    let a = if isCancel: cancel else: actions[i]
    let r0 = if joined and not isCancel: rect(blockR.x, blockR.y + i * bh, blockR.w, bh)
             else: place(0, bh, fill = true)
    # (Gloss: iOS 6's buttons 20 in from the sheet's sides)
    let r = if gloss and r0.w > dp(120): rect(r0.x + dp(12), r0.y, r0.w - dp(24), r0.h) else: r0
    let aid = sid + Id(1 + i)
    var hit = interact(aid, r, holdToo = true)
    spaceKey(aid, hit)
    if hit.focused:
      focusedAt = i
      ui.takesEnter = true
      if keyHit(KeyEnter): hit.clicked = true
    if mnemonicHit(a): hit.clicked = true
    var ink = th.text
    var bold = isCancel
    if gloss:
      bold = true
      glossSheetButton(r, hit.down, if i == destructive: 1 elif isCancel: 2 else: 0)
      ink = if i == destructive or isCancel or hit.down: white else: color(0, 0, 0)
    elif cards:
      if isCancel:
        if not frostedFace(r, sheetGlass(), cardRad): roundRect(r, cardRad, withAlpha(sheetGlass(), 245))
        if hit.down: roundRect(r, cardRad, withAlpha(th.text, 24))
      else:
        if i > 0: hline(r.x, r.y, r.w, glassHair())
        if hit.down:
          pushClip(r)
          roundRect(blockR, cardRad, withAlpha(th.text, 24))
          popClip()
      ink = if i == destructive: badColor() elif lumenLook(): th.text else: accentText()
    elif pop:
      # (in a popover: rows, a line between them, the destructive one in red)
      if hit.down: fill(r, mixColor(th.window, accentColor(), 0.25))
      elif hit.showsHover: fill(r, hoverColor())
      if i > 0: hline(r.x, r.y, r.w, if glassLook(): glassHair() else: th.shadow)
      ink = if i == destructive: badColor() elif glassLook(): accentText() else: th.text
    elif i == destructive:
      tintedFace(r, badColor(), hit.down)
      ink = white
    else:
      buttonFace(r, hit.down, 1, hot = hovered(r))
    let lst = if gloss: style(bold = true, size = if fingers(): 1.33 else: 1.1)
              elif cards and fingers(): style(bold = bold, size = 1.15)
              else: style(bold = bold)
    let lw = labelWidth(a, lst)
    let ly = r.y + (r.h - lineHeight(lst)) div 2
    if gloss:
      if ink == white: drawLabel(r.x + (r.w - lw) div 2, ly - 1, a, withAlpha(black, 102), lst)
      else: drawLabel(r.x + (r.w - lw) div 2, ly + 1, a, withAlpha(white, 102), lst)
    drawLabel(r.x + (r.w - lw) div 2, ly, a, ink, lst)
    if hit.focused: focusDots(inset(r, 3))
    if accessOn: accessNode(arButton, a, id = aid, r = r)
    if hit.clicked:
      result = if isCancel: -1 else: i
      open = false
  if focusedAt >= 0 and canInput() and not ui.keyUsed:
    if ui.key == KeyDown and focusedAt < actions.len:
      ui.keyUsed = true
      ui.focus = sid + Id(2 + focusedAt)
    elif ui.key == KeyUp and focusedAt > 0:
      ui.keyUsed = true
      ui.focus = sid + Id(focusedAt)

proc sheetCard*(open: bool; h: int; key = ""; aboveKeyboard = true; within = Rect()): tuple[r: Rect; t: float] =
  ## (0.99.9) A sheet of your own, placed and moved as the kit's bottom sheet is: `h` logical
  ## pixels tall along the window's foot (the system's bar under it in it; in from the edges in
  ## the glass look, as wide as `beginBottomSheet`'s on a tablet), sliding up as `open` turns true
  ## and down as it turns false. `r` is where it is now, `t` how far it is open (0 .. 1: dim what
  ## is behind by it). Nothing to draw while `t` is 0; draw its face with `sheetFace(r)`, then
  ## what is in it, on the dialogs' layer (`pushLayer(LayerDialog)`) when it is over the page.
  ## `key`: one of several. `aboveKeyboard` (0.99.15): moved up over the on-screen keyboard while
  ## it is up (`keyboardRect`). The page behind dimmed, a tap beside it, Esc and Back: `sheetScrim`.
  ## `within` (0.99.40, Kaff): a column's place -- a tablet's list beside its page --: the sheet
  ## along that column's foot and as wide as it (in from its edges in the glass look), not the
  ## window's.
  let t = animated(if open: 1.0 else: 0.0, 240, key)
  let top0 = if ui.winY == 0: ui.captionH else: ui.winY
  let whole = rect(ui.winX, top0, ui.w, ui.h - top0)
  let room = if within.w > 0 and within.h > 0: intersect(within, whole) else: whole
  let floatSheet = glassFx() and not glassSolid
  let w = if room != whole: (if floatSheet: room.w - 2 * dp(8) else: room.w)
          elif floatSheet and sizeClass() == scCompact: room.w - 2 * dp(8)
          elif sizeClass() == scCompact: room.w
          else: min(dp(560), room.w - 2 * dp(8))
  let atFoot = room.y + room.h >= whole.y + whole.h       # (the system's bar under it: its room in it)
  let hh = min(h + (if floatSheet or not atFoot: 0 else: ui.safe.bottom), room.h - dp(24))
  let y = room.y + room.h - hh - (if floatSheet: dp(8) else: 0)
  let off = int(float(room.y + room.h - y) * (1 - t))
  var lift = 0
  if aboveKeyboard:
    let kb = keyboardRect()
    if kb.h > 0: lift = max(0, y + hh - kb.y)
  (rect(room.x + (room.w - w) div 2, y + off - lift, w, hh), t)

var scrims: seq[tuple[depth: int; was: Id]]
  ## (0.99.16: the sheets of `sheetScrim` open in this frame -- the dialog before each, given back
  ## when its layer is popped: what is drawn after it is not in it)

proc scrimLayerPopped(depth: int) {.nimcall.} =
  while scrims.len > 0 and depth < scrims[^1].depth:
    ui.curDialog = scrims.pop().was

beginFrameHooks.add proc () {.nimcall.} = scrims.setLen(0)

proc sheetScrim*(t: float; sheet: Rect; key = ""; within = Rect()): bool =
  ## (0.99.15) What a sheet of your own (`sheetCard`) has round it, as the kit's sheets have it:
  ## the page behind dimmed by `t` (its `t`: as far as it is open), and true -- close it -- for a
  ## tap beside `sheet` (taken: the page under it gets none), Esc, or the phone's Back (taken
  ## from the app's close). The sheet is the dialog on top while it shows: what is in it takes
  ## the input, the page under it none -- until the layer it was called on is popped (0.99.16:
  ## what is drawn after is not in it). `key`: `sheetCard`'s; `within` (0.99.40): its column's,
  ## that column dimmed alone. Call it before the sheet's face, on the dialogs' layer:
  ##
  ## .. code-block:: nim
  ##   let (r, t) = sheetCard(open, dp(320))
  ##   if t > 0:
  ##     pushLayer(LayerDialog)
  ##     if sheetScrim(t, r): open = false
  ##     sheetFace(r)
  ##     ...                                 # what is in it
  ##     popLayer()
  if t <= 0: return false
  let id = idOfLabel("sheetscrim:", key)
  # (0.99.16: the dialog on top until its layer is popped -- left set to the frame's end before)
  layerPopped = scrimLayerPopped
  scrims.add (layerDepth(), ui.curDialog)
  ui.curDialog = id
  ui.dialogTopNow = id
  let top0 = if ui.winY == 0: ui.captionH else: ui.winY
  let whole = rect(ui.winX, top0, ui.w, ui.h - top0)
  let room = if within.w > 0 and within.h > 0: intersect(within, whole) else: whole
  let most = if glossLook(): 128.0 elif onDarkWindow(): 120.0 else: 80.0
  fill(room, withAlpha(black, int(most * clamp(t, 0.0, 1.0))))
  if t < 0.5 or not canInput(): return false        # (closing: nothing more asked of it)
  if keyHit(KeyEsc): return true
  if backPressed():
    cancelClose()
    return true
  if ui.pressed and not mouseIn(sheet) and takeAnyPress(): return true

proc sheetFace*(r: Rect) =
  ## (0.99.9) The face the kit's bottom sheet has in the look now, drawn at `r` (`sheetCard`): the
  ## glass look's rounded card with its soft shadow -- frosted where it floats --, 3.1's frame.
  let floatSheet = glassFx() and not glassSolid
  if sheetStyle.styleOn:
    # (the app's `sheetStyle`, 0.99.43: its face, its top corners, its line, a shadow over the page)
    let ss = sheetStyle
    let rad = min(styleRadius(ss, r), float(dp(40)))
    let fr = rect(r.x, r.y, r.w, r.h + int(rad))
    softShadow(fr, rad, if ss.shadow > 0: dp(ss.shadow) else: 6)
    fillPaint(fr, rad, ss.face)
    if ss.border.a != 0: roundFrame(fr, rad, max(1.0, dpf(if ss.borderWidth > 0: ss.borderWidth else: 1.0)), ss.border)
    return
  let rad = if floatSheet: float(dp(38)) elif glassLook(): float(dp(14)) else: 0.0
  let fr = if not floatSheet: rect(r.x, r.y, r.w, r.h + int(rad)) else: r
  if glassLook():
    softShadow(fr, rad, 6)
    if not frostedFace(fr, th.window, rad): roundRect(fr, rad, th.window)
    roundFrame(fr, rad, 1, glassHair())
  else:
    fill(rect(fr.x + 3, fr.y + 3, fr.w, fr.h), withAlpha(black, 70))
    fill(fr, th.window)
    box(fr, th.frame)

proc sheetPlace*(): Rect = sheetRect
  ## (0.99.44) Where the sheet drawn last is in the window -- as a finger drags it, where it is
  ## now: something of the app's kept above it (a toast, a mini player).

# ---- a page in a card over a pane (0.99.47) ---------------------------------------------------------

type PaneSheet = object
  drag, relFrom, relAt: int     # (how far a finger has it down; let go short of the end: when, from where)
  views: int                    # (the system's views in it last frame: a web page, a map)
  area: Rect
  t: float
  views0: int
  wasSolid: bool
  card: Rect                    # (0.99.51: where it is, this frame: `paneSheetWide`'s place)

var
  paneSheets: Table[Id, PaneSheet]
  paneClosed: Table[Id, int]    # (closed by the user: the frame that was asked for in; 0: not yet)
  paneSheetStack: seq[Id]

proc paneSheetAt*(): float = (if paneSheetStack.len > 0: paneSheets.getOrDefault(paneSheetStack[^1]).t else: 0.0)
  ## (0.99.47) Inside a `paneSheet`'s card: how far it has come up, 0 to 1. A system's view (a web
  ## page, a video) is laid in it once it is 1: moved with the card every frame it would trail it.

proc paneSheetUnder*(open: bool; key: string): bool =
  ## (0.99.47, `paneSheet`'s) The pane's place noted for its card: true while the card shows, the
  ## page under it then drawn without input.
  let id = Id(fnv(key, static(fnv("panesheet:"))))      # (the same for both calls: `makeId` numbers a label asked twice)
  let t = animatedAt(id, if open: 1.0 else: 0.0, 260)      # (0.99.49: by its number, no string made a frame)
  if t <= 0.001 and not open:
    if paneSheets.len > 0: paneSheets.del(id)
    return false
  let clip = clipRect()
  let y = layoutY()
  let top = if y - clip.y <= Pad + Gap: clip.y else: y
  var s = paneSheets.getOrDefault(id)
  s.area = rect(clip.x, top, clip.w, clip.y + clip.h - top)
  s.t = t
  paneSheets[id] = s
  true

proc paneSheetClosed*(key: string): bool =
  ## (0.99.51) The card of the `paneSheet` of this key was just closed by the user -- Back, Esc, a tap above it,
  ## its top drawn down --, not by the app's own `open = false`: true for one frame, asked before the
  ## `paneSheet` or after it. What was in it is stopped there: a page let go, a video.
  let id = Id(fnv(key, static(fnv("panesheet:"))))
  if paneClosed.len == 0 or id notin paneClosed: return false
  let at = paneClosed[id]
  if at == 0 or at == ui.frameNo:
    paneClosed[id] = ui.frameNo
    return true
  paneClosed.del(id)

proc beginPaneSheet*(open: var bool; key: string; gap = 28; solid = false): bool =
  ## (0.99.47) Starts a `paneSheet`'s card: true while it shows.
  let id = Id(fnv(key, static(fnv("panesheet:"))))      # (the same for both calls: `makeId` numbers a label asked twice)
  if id notin paneSheets: return false
  var s = paneSheets[id]
  let wasOpen = open
  let area = s.area
  let above = min(dp(gap), area.h div 3)
  let tall = area.h - above
  # (let go before it was far enough: back up, eased)
  var drag = s.drag
  if s.relAt > 0:
    let k = clamp(float(ui.now - s.relAt) / 180.0, 0.0, 1.0)
    drag = int(float(s.relFrom) * (1 - k) * (1 - k))
    if k >= 1: s.relAt = 0
    wakeIn(1)
  let e = 1 - (1 - s.t) * (1 - s.t) * (1 - s.t)
  let y = area.y + above + int(float(tall) * (1 - e)) + drag
  let card = rect(area.x, y, area.w, area.y + area.h - y)
  s.card = card
  let most = if glossLook(): 128.0 elif onDarkWindow(): 120.0 else: 80.0
  paneCovered = (area, ui.frameNo)
  pushClip(area)
  fill(area, withAlpha(black, int(most * e * (1 - clamp(float(drag) / float(max(1, tall)), 0.0, 1.0)))))
  # (what shows above it, a tap on it; Esc and the phone's Back)
  if open:
    if interact(id + 1, rect(area.x, area.y, area.w, max(0, y - area.y)), focusable = false).clicked: open = false
    # (0.99.51: from its first frame: a Back pressed as it came up closed the page under it, or the app)
    if canInput():
      if not ui.keyUsed and keyHit(KeyEsc):
        ui.keyUsed = true
        open = false
      elif backPressed():
        cancelClose()
        open = false
  # (its face: solid where a system's view was in it -- one laid under glass is seen through it)
  s.wasSolid = glassSolid
  if solid or s.views > 0: glassSolid = true
  sheetFace(card)
  # its top, held and drawn down: what the app puts there takes its own presses
  let grab = interact(id, rect(card.x, card.y, card.w, min(card.h, dp(62))), focusable = false, drags = true,
                      backdrop = true)
  if accessOn: accessNode(arButton, tr("Close"), id = id, r = rect(card.x, card.y, card.w, dp(18)))
  if grab.dragging and open:
    s.drag = max(0, grab.y - grab.startY)
    s.relAt = 0
    ui.redraw = true
  elif s.drag > 0:
    if s.drag > min(dp(160), tall div 4):
      if touchFeel != nil: touchFeel(5)
      open = false
    s.relFrom = s.drag
    s.relAt = max(1, ui.now)
    s.drag = 0
  if wasOpen and not open:
    paneClosed[id] = 0
    ui.redraw = true
  elif open and paneClosed.len > 0: paneClosed.del(id)
  let live = grab.dragging or (grab.hover and canHover())
  let gw = dp(36)
  let gh = dp(if modernGlass(): 5 else: 4)
  roundRect(rect(card.x + (card.w - gw) div 2, card.y + dp(6), gw, gh), float(gh) / 2,
            if live: accentColor() else: mixColor(th.window, th.text, 0.28))
  s.views0 = viewsLaid()
  paneSheets[id] = s
  paneSheetStack.add id
  let side = if fingers(): dp(16) else: dp(12)
  pushFrame(rect(card.x + side, card.y + dp(18), card.w - 2 * side, max(dp(40), area.y + area.h - card.y - dp(18))),
            filled = true)
  true

proc endPaneSheet*() =
  ## (0.99.47) Ends a `beginPaneSheet`.
  if paneSheetStack.len == 0: return
  discard popFrame()
  popClip()
  let id = paneSheetStack.pop()
  if id in paneSheets:
    template s: untyped = paneSheets[id]
    s.views = viewsLaid() - s.views0
    glassSolid = s.wasSolid

proc beginPaneSheetWide*(h = 0) =
  ## (0.99.51) Starts a place from one side of a `paneSheet`'s card to the other, `h` high (0: all there is under
  ## what is in it so far): see `paneSheetWide`. Outside of a card the column's own width.
  let r = place(0, (if h > 0: h else: max(dp(40), remainingH())), fill = true)
  if paneSheetStack.len == 0: pushFrame(r)
  else:
    let card = paneSheets.getOrDefault(paneSheetStack[^1]).card
    pushFrame(rect(card.x, r.y, card.w, if h > 0: r.h else: max(dp(40), card.y + card.h - r.y)))

proc endPaneSheetWide*() =
  ## Ends a `beginPaneSheetWide`.
  discard popFrame()

template paneSheetWide*(body: untyped) =
  ## (0.99.51) In a `paneSheet`'s card: what goes from side to side and down to the end of it, without the card's
  ## margins -- a web page, a picture, a map.
  ##
  ## .. code-block:: nim
  ##   paneSheetWide:
  ##     if paneSheetAt() >= 1: discard webView(url)
  beginPaneSheetWide()
  try: body
  finally: endPaneSheetWide()

template paneSheet*(open: var bool; key: string; page, sheet: untyped) =
  ## (0.99.47) A page in a card that rises over the pane it is called in -- a web page over a
  ## reader's story, a film's details over its list --: `page` is what the pane shows, `sheet` what
  ## is in the card. While it is `open` the page stays seen behind it, dimmed, taking no input; the
  ## pane beside it goes on as it was (a `bottomSheet` has the whole window). The card's top drawn
  ## down, a tap above it, Esc and the phone's Back close it. Its face is solid while a system's view
  ## (a web page, a video) is in it; lay that in once `paneSheetAt()` is 1.
  ##
  ## .. code-block:: nim
  ##   split(listW, -1, 240, 400):
  ##     stories()
  ##   do:
  ##     paneSheet(webOpen, "web"):
  ##       story()
  ##     do:
  ##       row([-1, 0]):
  ##         label(site, bold = true)
  ##         if toolButton(nfTimes, "Close"): webOpen = false
  ##       if paneSheetAt() >= 1: discard webView(url)
  ##
  ## (0.99.49) Back and Esc in the page first, then the card: `if backFirst(webCanGoBack()): webGoBack()`
  ## in the `sheet`. (0.99.51) `paneSheetClosed(key)`: the user just closed it. `paneSheetWide`: from side to side.
  if paneSheetUnder(open, key):
    inert: page
    if beginPaneSheet(open, key):
      try: sheet
      finally: endPaneSheet()
  else: page

proc beginBottomSheet*(open: var bool; title: string; width = 560): bool =
  ## Starts a bottom sheet (see `bottomSheet`): true while it is `open`.
  # (0.99.32: its content in from its sides as far as a table row's words are in from the row's)
  beginSheet(open, idOfLabel("bottomsheet:", title), title, skBottom, width, handle = true,
             side = max(CardPad, tableRowPad()))

proc endBottomSheet*() =
  ## Ends a `beginBottomSheet`.
  endSheet()

type SheetAnswer* = enum
  ## How a `modalSheet` was left this frame.
  shNone,      ## it wasn't (still open, or not open)
  shDone,      ## Done (or the `done` button's own word: Save, Add, Send): take what is in it
  shCancel     ## Cancel, Esc, the phone's Back: throw it away

var modalAnswer: SheetAnswer

proc beginModalSheet*(open: var bool; title: string; cancel = "Cancel"; done = "Done";
                      doneEnabled = true; width = 540): bool =
  ## Starts a modal sheet (see `modalSheet`): true while it is `open`.
  modalAnswer = shNone
  if not beginSheet(open, idOfLabel("modalsheet:", title), "", skForm, width, tapCloses = false):
    return false
  case navBar(title, action = done, done = true, cancel = cancel, actionEnabled = doneEnabled)
  of npBack: modalAnswer = shCancel
  of npAction:
    if doneEnabled: modalAnswer = shDone
  of npNone:
    # (Done is the sheet's default button -- isDefault's rule: a control that took Enter keeps it)
    if doneEnabled and not ui.prevTakesEnter and canInput() and keyHit(KeyEnter): modalAnswer = shDone  # isDefault
  let f = sheetRect
  pushFrame(rect(f.x + CardPad, layoutY() + CardPad, f.w - 2 * CardPad, 0))
  true

proc endModalSheet*(open: var bool): SheetAnswer =
  ## Ends a `beginModalSheet`: how it was left this frame (`open` false once it was).
  let used = popFrame()
  discard place(0, used + CardPad, fill = true)
  endSheet()
  result = modalAnswer
  if result != shNone:
    open = false
    ui.redraw = true

template modalSheet*(open: var bool; title: string; body: untyped): SheetAnswer =
  ## A sheet for a task of its own -- a new event, a message to write, an account to add --
  ## with Cancel and Done on a bar at its top, as the guide has it: the whole screen on a phone,
  ## sliding up from below; on a tablet or a desktop a sheet in the middle of the window, what is
  ## behind it dimmed. A tap beside it doesn't close it (the work in it would be lost); Esc and
  ## the phone's Back are Cancel, Enter is Done. Returns `shDone` (take what is in it) or
  ## `shCancel` once, as it closes. (`beginModalSheet` names the buttons -- "Save", "Add" -- and
  ## grays Done until the form is filled.)
  block:
    var ans = shNone
    let was = open
    if beginModalSheet(open, title):
      try:
        body
      finally:
        ans = endModalSheet(open)
    elif was and not open: ans = shCancel
    ans

template bottomSheet*(open: var bool; title: string; body: untyped) =
  ## A sheet that comes up from the bottom of the window while `open`, over the rest (dimmed),
  ## with a handle and its `title` at its top: filters, options, a short form. The full width
  ## on a phone, 560 pixels at most elsewhere. Esc, the phone's Back, a tap beside it or a
  ## drag of its top downward close it.
  if beginBottomSheet(open, title):
    try:
      body
    finally:
      endBottomSheet()

proc beginPopover*(open: var bool; anchor: Rect; width = 280): bool =
  ## Starts a popover (see `popover`): true while it is `open`.
  beginSheet(open, idOf(open, "popover"), "", skPopover, width, anchor)

proc endPopover*() =
  ## Ends a `beginPopover`.
  endSheet()

template popover*(open: var bool; anchor: Rect; width: int; body: untyped) =
  ## A bubble with an arrow to `anchor` -- the button that opened it (`ui.lastRect` right after
  ## it) --, under it or over it as there is room, `width` pixels wide, while `open`: a few
  ## controls or a note about it. Esc or a click outside it closes it.
  if beginPopover(open, anchor, width):
    try:
      body
    finally:
      endPopover()

# ---- a drawer: a panel from any edge (0.99.35) -----------------------------------------------------

proc beginDrawer*(open: var bool; edge = deRight; size = 320; title = ""): bool =
  ## Starts a drawer (see `drawer`): true while it is `open`.
  drawerAt = edge
  beginSheet(open, idOf(open, "drawer"), title, skDrawer, size)

proc endDrawer*() =
  ## Ends a `beginDrawer`.
  endSheet()

template drawer*(open: var bool; edge: DrawerEdge; size: int; body: untyped) =
  ## A panel that slides in from `edge` while `open` -- `deLeft`, `deRight`, `deTop`,
  ## `deBottom` --, over the window, dimmed beside it: `size` pixels wide (from a side) or tall
  ## (from the top or the bottom), as tall or as wide as the window. Filters, details, settings
  ## beside the page. Esc, the phone's Back, a click or a tap beside it close it. `beginDrawer`
  ## also takes a title.
  if beginDrawer(open, edge, size):
    try:
      body
    finally:
      endDrawer()

# ---- a side menu: the app's places, sliding out from the left ---------------------------------------

var
  sideMenuIn = 0                   # (0.99.45: inside a side menu's sheet -- its items on its face)
  sideBackAt: tuple[r: Rect; frame: int] = (rect(0, 0, 0, 0), -1)
    # (... and the last `sideMenuBack` this frame: the items over it on its face too)

proc beginSideMenu*(open: var bool; width = 280): bool =
  ## Starts a side menu (see `sideMenu`): true while it is `open`.
  result = beginSheet(open, idOf(open, "sidemenu"), "", skSide, width)
  if result: inc sideMenuIn

proc endSideMenu*() =
  ## Ends a `beginSideMenu`.
  if sideMenuIn > 0: dec sideMenuIn
  endSheet()

template sideMenu*(open: var bool; width: int; body: untyped) =
  ## The app's places in a menu that slides out from the left edge while `open` (the right one
  ## in a right-to-left interface), over the page -- dimmed beside it --, as tall as the window,
  ## `width` pixels wide at most: its `sideMenuItem`s and `sideMenuHeader`s, a search box, a
  ## panel when they are many. Esc, the phone's Back, a tap beside it close it. On a tablet the
  ## same items sit down the left of the window, always there (`sideMenuItem` outside a
  ## `sideMenu`). Gloss: the charcoal menu that slid out from under a page, its headers in
  ## lighter bars.
  if beginSideMenu(open, width):
    try:
      body
    finally:
      endSideMenu()

proc sideMenuBack*(r: Rect) =
  ## The face of a side menu's items drawn outside a `sideMenu` -- a tablet's column of them
  ## down the left: Gloss's charcoal, the window in the other looks. (0.99.45) Without it Gloss's
  ## items take the window's ink, as a list's rows do.
  fill(r, sideMenuFace())
  sideBackAt = (r, ui.frameNo)

proc onSideFace(r: Rect): bool =
  ## (0.99.45, Gloss: an item on the side menu's charcoal -- in a side menu, or over the
  ## `sideMenuBack` drawn this frame --, or on the window: Jamra's column of its own had white
  ## words on the light window)
  if sideMenuIn > 0 or mobileStyle.sideMenu.a != 0: return true
  let b = sideBackAt.r
  sideBackAt.frame == ui.frameNo and r.x >= b.x - 1 and r.x < b.x + b.w and r.y >= b.y - 1 and
    r.y < b.y + b.h

proc drawSideHeader(r: Rect; title: string; st: TextStyle): tuple[x, w: int; ink: Color] =
  ## (a side menu's section header in `r`: where its words went, and their color)
  let h = r.h
  if glossLook():
    let f = sideMenuFace()
    if ownCharcoal():
      roundRectShaded(r, 0, color(84, 86, 90), color(68, 70, 74))
      hline(r.x, r.y, r.w, color(104, 106, 110))
      hline(r.x, r.y + r.h - 1, r.w, color(36, 37, 40))
    else:
      roundRectShaded(r, 0, mixColor(f, white, 0.25), mixColor(f, white, 0.15))
      hline(r.x, r.y, r.w, mixColor(f, white, 0.38))
      hline(r.x, r.y + r.h - 1, r.w, mixColor(f, black, 0.2))
    text(r.x + dp(12), r.y + (h - lineHeight(st)) div 2 + 1, tr(title), withAlpha(black, 120), st)
    text(r.x + dp(12), r.y + (h - lineHeight(st)) div 2, tr(title), color(196, 198, 202), st)
    (r.x + dp(12), textWidth(tr(title), st), color(196, 198, 202))
  elif lumenLook():
    # (0.99.46: WinUI's: the title as it is, strong, at the items' start)
    let words = tr(title)
    let ls = style(bold = true)
    text(r.x + dp(16), r.y + (h - FontH) div 2, words, th.text, ls)
    (r.x + dp(16), textWidth(words, ls), th.text)
  else:
    let words = tr(title).toUpper
    text(r.x + dp(12), r.y + h - lineHeight(st) - dp(2), words, secondaryText(), st)
    (r.x + dp(12), textWidth(words, st), secondaryText())

proc sideMenuHeader*(title: string) =
  ## A section's header in a side menu (or a column of its items): Gloss a lighter bar, its
  ## title gray; the other looks the title small, gray.
  let st = style(bold = true, size = 0.85)
  let h = if lumenLook(): dp(40) - (if fingers(): 0 else: Gap) else: lineHeight(st) + dp(8)
  let r = place(0, h, fill = true)
  discard drawSideHeader(r, title, st)
  if accessOn: accessNode(arHeading, title, r = r)

proc sideMenuSection*(title: string; open: var bool; key = ""): bool {.discardable.} =
  ## (0.99.45) A section's header that folds what is under it -- "Recents ⌄" in a side menu or a
  ## column of the app's own --: its title, a chevron after it (down open, right folded); a
  ## click, a tap, Enter or Space turns `open`. True while open: draw its items then.
  ##
  ## .. code-block:: nim
  ##   if sideMenuSection("Recents", showRecents):
  ##     for c in recents: discard sideMenuItem(c.title, detail = c.ago)
  let st = style(bold = true, size = 0.85)
  let h = max(lineHeight(st) + dp(8), if fingers(): dp(36) elif lumenLook(): dp(40) - Gap else: 0)
  let r = place(0, h, fill = true)
  let id = makeId(fnv(if key.len > 0: key else: title, static(fnv("sidemenusection:"))))
  var hit = interact(id, r)
  spaceKey(id, hit)
  if hit.focused:
    ui.takesEnter = true
    if keyHit(KeyEnter): hit.clicked = true
  if hit.clicked:
    open = not open
    ui.redraw = true
  # (drawn as `sideMenuHeader` is, the chevron after its words; lit under the pointer)
  let t = drawSideHeader(r, title, st)
  if (showsHover(hit) or hit.down) and not glossLook():
    roundRect(rect(r.x + dp(4), r.y + dp(1), r.w - dp(8), r.h - dp(2)), float(dp(6)),
              withAlpha(th.text, if hit.down: 26 else: 12))
  let cy = if glossLook() or lumenLook(): r.y + h div 2 else: r.y + h - lineHeight(st) div 2 - dp(2)
  dropArrow(t.x + t.w + dp(9), cy, t.ink, if open: dDown else: dRight)
  if hit.focused: focusDots(inset(r, 2))
  if accessOn:
    accessNode(arButton, title, id = id, r = r, states = {asExpandable} + (if open: {asExpanded} else: {}))
  ui.lastId = id
  ui.lastRect = r
  open

proc sideMenuItem*(title: string; glyph = ""; detail = ""; selected = false; enabled = true;
                   key = ""): bool =
  ## An item of a side menu (or of a tablet's column of them): its icon, its title, a gray
  ## `detail` at its end (a count); `selected`: the place shown now, drawn chosen. True when
  ## clicked or tapped (Enter, Space with the focus). Gloss: white on the charcoal, a light line
  ## along its top and a dark one under it, the chosen one darker with the highlight's bar at
  ## its edge -- in a `sideMenu` or over a `sideMenuBack`; (0.99.45) elsewhere, a column of the
  ## app's own on the window, the window's ink as a list's rows, the chosen one in the highlight.
  let h = if lumenLook(): dp(40) - (if fingers(): 0 else: Gap) elif fingers(): dp(44) else: FontH + dp(16)
  let r = place(0, h, fill = true)
  let id = makeId(if key.len > 0: fnv(key, static(fnv("sidemenuitem:"))) else: fnv(title, static(fnv("sidemenuitem:"))))
  var hit = interact(id, r, enabled = enabled, holdToo = true)
  if enabled:
    spaceKey(id, hit)
    if hit.focused:
      ui.takesEnter = true
      if keyHit(KeyEnter): hit.clicked = true
  let gloss = glossLook() and onSideFace(r)
  let on = selected or hit.down
  var ink, sub: Color
  if glossLook() and not gloss:
    # (0.99.45: Gloss on the window -- a list's row: the scheme's ink, the chosen one in the
    # highlight's glossy band)
    if on: roundRectShaded(r, 0, mixColor(th.select, white, 0.22), th.select)
    hline(r.x, r.y + r.h - 1, r.w, th.line)
    ink = if on: th.selectText elif enabled: th.text else: th.gray
    sub = if on: th.selectText else: th.gray
  elif gloss:
    let f = sideMenuFace()
    if on:
      if ownCharcoal(): roundRectShaded(r, 0, color(28, 29, 31), color(36, 37, 40))
      else: roundRectShaded(r, 0, mixColor(f, black, 0.36), mixColor(f, black, 0.18))
      fill(rect(r.x, r.y, dp(4), r.h), glossTint(color(36, 112, 216)))
    else:
      hline(r.x, r.y, r.w, withAlpha(white, 16))
    hline(r.x, r.y + r.h - 1, r.w, if ownCharcoal(): color(26, 27, 29) else: mixColor(f, black, 0.4))
    ink = if enabled: white else: color(120, 120, 124)
    sub = color(150, 152, 158)
  elif modernGlass():
    let p = rect(r.x + dp(6), r.y + dp(3), r.w - dp(12), r.h - dp(6))
    # (0.99.46: as iOS 26's sidebar -- the chosen place a quiet gray capsule, its words the text's, its
    # icon the accent's)
    if selected or hit.down:
      roundRect(p, float(p.h) / 2, withAlpha(color(120, 120, 128), if onDarkWindow(): 82 else: 46))
    ink = if enabled: th.text else: th.gray
    sub = if selected and enabled: mixColor(th.text, th.window, 0.3) else: secondaryText()
  elif lumenLook():
    # (its veil 36 of the 40 a row and the room under it take, as WinUI's)
    lumenRow(rect(r.x, r.y + (r.h - dp(40)) div 2, r.w, dp(40)), selected, enabled and hit.showsHover, hit.down)
    ink = if enabled: th.text else: th.gray
    sub = secondaryText()
  elif glassLook():
    if on: roundRect(inset(r, dp(4)), float(dp(8)), withAlpha(accentColor(), if hit.down: 70 else: 46))
    ink = if enabled: th.text else: th.gray
    sub = if on and enabled: mixColor(th.text, th.window, 0.3) else: secondaryText()
  else:
    if on: fill(r, th.select)
    ink = if on: th.selectText elif enabled: th.text else: th.gray
    sub = if on: th.selectText else: th.gray
  if mobileStyle.sideMenuText.a != 0 and enabled:
    ink = mobileStyle.sideMenuText
    sub = mixColor(ink, sideMenuFace(), 0.35)
  var x = r.x + dp(if lumenLook(): (if glyph.len > 0: 12 else: 16) else: 14)
  if glyph.len > 0:
    let gs = style(size = if lumenLook(): 1.0 else: 1.15)
    let gw = max(dp(24), textWidth(glyph, gs))
    let gc = if gloss: (if on: white else: color(186, 188, 194))
             elif lumenLook(): ink
             elif glassLook() and not on: accentText()
             elif modernGlass(): accentText()
             else: ink
    text(x + (gw - textWidth(glyph, gs)) div 2, r.y + (h - lineHeight(gs)) div 2, glyph, gc, gs)
    x += gw + dp(12)
  var endX = r.x + r.w - dp(14)
  if detail.len > 0:
    let dt = ellipsizeKept(detail, max(dp(30), (endX - x) div 3))
    text(endX - textWidth(dt[]), r.y + (h - FontH) div 2, dt[], sub)
    endX -= textWidth(dt[]) + dp(8)
  let bold = gloss
  if gloss: text(x, r.y + (h - FontH) div 2 - 1, ellipsizeKept(tr(title), endX - x, style(bold = bold))[], withAlpha(black, 140), bold)
  text(x, r.y + (h - FontH) div 2, ellipsizeKept(tr(title), endX - x, style(bold = bold))[], ink, bold)
  if hit.focused: focusDots(inset(r, 2))
  if accessOn:
    accessNode(arButton, title, value = detail, id = id, r = r,
               states = offIf(enabled) + (if selected: {asSelected} else: {}))
  ui.lastId = id
  ui.lastRect = r
  hit.clicked

# ---- a navigation rail ---------------------------------------------------------------------------

proc navRail*(labels: openArray[string]; sel: var int; glyphs: openArray[string];
              w = 0; badges: openArray[string] = []; key = "navrail";
              transition = ptNone): bool {.discardable.} =
  ## A tablet's places down its side: a column of icons, each with its name under it, the one
  ## shown on a capsule of the highlight (Harmony: in the highlight's color) -- what a phone's
  ## tab bar is at its foot, on a screen
  ## wide enough to keep its height for the content (Android's navigation rail, a tablet's
  ## sidebar in the newer looks). `w`: its width (80 design pixels; never under 64 of them); it
  ## takes the height left.
  ## `badges`: a count or a dot ("•") on an icon ("" none). Up and Down move between them with
  ## the focus, Enter or Space chooses. True when `sel` changed. `transition` (0.99.32): how
  ## `navPages` changes the pages it draws.
  navTransition = transition
  let rw = if w > 0: max(w, dp(64)) else: dp(80)     # (0.99.47: its capsule is 56 wide)
  let full = place(rw, max(dp(80), fillH()))
  let th = ui.theme
  if glossLook(): fill(full, sideMenuFace())
  elif not (glassLook() or modernGlass()): fill(full, th.face)
  let railId = idOf(key)
  if accessOn: accessBegin(arTabList, "", full, railId)
  let itemH = if fingers(): dp(72) else: dp(62)
  var y = full.y + dp(8)
  for i, lab in labels:
    let ir = rect(full.x, y, rw, itemH)
    let id = accessSubId(railId, i)
    var hit = interact(id, ir, holdToo = true)
    spaceKey(id, hit)
    if hit.focused:
      ui.takesEnter = true
      if keyHit(KeyEnter): hit.clicked = true
      if keyHit(KeyDown) and i + 1 < labels.len:
        ui.focus = accessSubId(railId, i + 1)
        ui.keyUsed = true
      elif keyHit(KeyUp) and i > 0:
        ui.focus = accessSubId(railId, i - 1)
        ui.keyUsed = true
    let on = i == sel
    # (the icon on a capsule of the highlight when chosen; the name under it)
    let pill = rect(ir.x + (rw - dp(56)) div 2, ir.y + dp(6), dp(56), dp(30))
    let accent = if glossLook(): glossTint(color(36, 112, 216)) else: accentColor()
    let flat = flatLook()
    if lumenLook(): lumenRow(rect(ir.x, ir.y, ir.w, ir.h - dp(2)), on, hit.hover and canHover(), hit.down)   # (0.99.46)
    elif on and not flat: roundRect(pill, float(pill.h div 2), withAlpha(accent, if glossLook(): 255 else: 52))
    elif on: roundRect(pill, float(pill.h div 2),
                       withAlpha(accent, if lumaOfColor(th.window) < 128: 46 else: 30))
    elif hit.down or (hit.hover and canHover()):
      roundRect(pill, float(pill.h div 2), withAlpha(th.text, 20))
    # (Harmony: the chosen place's icon and name in the accent, darker so it reads, on a soft
    # capsule of it; the others gray -- as its tab bar, `flatChosen`)
    let ink = if glossLook(): (if on: white else: color(190, 192, 198))
              elif lumenLook(): (if on: th.text else: secondaryText())
              elif flat: (if on: flatChosen() else: th.gray)
              elif on: accentText() else: th.text
    if i < glyphs.len and glyphs[i].len > 0:
      let gs = style(size = 1.2)
      text(pill.x + (pill.w - textWidth(glyphs[i], gs)) div 2, pill.y + (pill.h - lineHeight(gs)) div 2,
           glyphs[i], ink, gs)
    if i < badges.len and badges[i].len > 0:
      let b = badges[i]
      let bs = style(bold = true, size = smallText(0.72))
      let bw = if b == "•": dp(8) else: max(dp(16), textWidth(b, bs) + dp(8))
      let bh = if b == "•": dp(8) else: dp(16)
      let br = rect(pill.x + pill.w - bw div 2 - dp(8), pill.y - dp(2), bw, bh)
      roundRect(br, float(bh div 2), badgeColor(), smooth = false)
      if b != "•": text(br.x + (bw - textWidth(b, bs)) div 2, br.y + (bh - lineHeight(bs)) div 2, b, badgeInk(), bs)
    let st = style(bold = on, size = smallText(0.82))
    let t = ellipsizeKept(tr(lab), rw - dp(6), st)
    text(ir.x + (rw - textWidth(t[], st)) div 2, pill.y + pill.h + dp(4), t[],
         if glossLook() or flat: ink elif on: th.text else: th.gray, st)
    if hit.focused: focusDots(inset(ir, 2))
    if accessOn:
      accessNode(arTab, lab, id = id, r = ir,
                 value = (if i < badges.len: badges[i] else: ""),
                 states = (if on: {asSelected} else: {}))
    if hit.clicked and sel != i:
      sel = i
      result = true
    y += itemH
  if accessOn: accessEnd()
  ui.lastId = railId
  ui.lastRect = full

# ---- an alert ------------------------------------------------------------------------------------

proc lumenAlert(open: var bool; title, message: string; buttons: openArray[string]; cancel: int): int =
  ## (0.99.46: an alert in the Lumen look: its dialog -- the title, the message, the buttons on their
  ## strip, the one that matters first and in the accent, as Windows 11 puts it)
  result = -1
  let was = open
  if cancel < 0: noCloseButton()
  dialogAsAlert()
  if beginDialog(open, title, 380):
    if message.len > 0: label(message)
    beginRow([-1, -1, -1].toOpenArray(0, clamp(buttons.len, 1, 3) - 1))
    for i in countdown(buttons.high, 0):
      if button(buttons[i], isDefault = i == buttons.high):
        result = i
        open = false
    endRow()
    endDialog()
  if was and not open and result < 0: result = cancel

proc alertBox*(open: var bool; title: string; message = ""; buttons: openArray[string] = ["OK"];
               cancel = -1): int =
  ## A phone's alert while `open`: a title, a message, its buttons -- two side by side, more one
  ## under another. Returns the button pressed (and closes); -1 meanwhile. Enter presses the
  ## last one (it has the keys first); Esc and the phone's Back press `cancel` (-1: they do
  ## nothing); a tap beside it does nothing -- it waits for an answer. Gloss: the dark blue
  ## glossy box of its time; Glass: frosted, its buttons in the highlight;
  ## Classic: a 3.1 message box.
  result = -1
  if lumenLook(): return lumenAlert(open, title, message, buttons, cancel)
  let sid = makeId(fnv(message, fnv("\x1F", fnv(title, fnv("alert:")))))   # (idOf of the three glued, not glued)
  if modernGlass() and not onMaterialNow():
    return liquidPlatter(open, sid, title, message, buttons, "", if buttons.len > 0: buttons.high else: -1, -1,
                         cancel, buttons.len > 2)
  let wasOpen = open
  if not beginSheet(open, sid, "", skMiddle, if glossLook(): 276 else: 284, drawFace = false, tapCloses = false,
                    escCloses = cancel >= 0):
    if wasOpen and not open: result = cancel
    return
  defer: endSheet()
  let r = sheetRect
  let gloss = glossLook()
  let glass = glassLook() and not gloss
  var ink, sub: Color
  if gloss:
    # (iOS 6's: dark blue, see-through, a white line round it, the shine across its top curved
    # at its foot)
    let rad = float(dp(10))
    softShadow(r, rad, 5)
    let e = max(2, dp(2))
    roundFrame(r, rad, float(e), withAlpha(white, 178))
    let f = inset(r, e)
    roundRect(f, rad - float(e), withAlpha(glossTint(color(8, 26, 80)), 214))
    pushClip(rect(f.x, f.y, f.w, dp(29)))
    disc(float(f.x + f.w div 2), float(f.y + dp(29)) - float(f.w) * 1.4, float(f.w) * 1.4, withAlpha(white, 46))
    popClip()
    ink = white
    sub = glossTone(0.05, 0.96)
  elif glass:
    let rad = float(dp(14))
    if not frostedFace(r, sheetGlass(), rad): roundRect(r, rad, withAlpha(sheetGlass(), 245))
    ink = th.text
    sub = th.text
  else:
    fill(r, th.window)
    box(r, th.frame)
    box(inset(r, 1), th.face)
    box(inset(r, 2), th.frame)
    ink = th.text
    sub = th.text
  let room = cellRoom()
  let centered = gloss or glass
  for which in 0 .. 1:
    let tp = if which == 0: unsafeAddr title else: unsafeAddr message
    template txt: string = tp[]                                       # (not copied: 0.99.16)
    let bold = which == 0
    let c = if bold: ink else: sub
    if txt.len == 0: continue
    # (Gloss: iOS 6's sizes -- the title 18, the message 16 -- wrapped as wide as they are)
    let k = if not gloss: 1.0 elif bold: (if fingers(): 1.2 else: 1.1) else: (if fingers(): 1.07 else: 1.0)
    let st = style(bold = bold, size = k)
    let lh = (if gloss: lineHeight(st) else: FontH) + dp(2)
    # (0.99.16: its lines as kept -- nothing copied each frame)
    let wide = if k > 1.0: int(float(room) / k) - 1 else: room
    let lines = if uiLanguage() in ["", "en"]: wrapLinesKept(txt, wide, bold)
                else: wrapLinesKept(tr(txt), wide, bold)
    let br = place(0, lines[].len * lh, fill = true)     # (its lines close together)
    for i in 0 ..< lines[].len:
      template ln: string = lines[][i]
      let lr = rect(br.x, br.y + i * lh, br.w, lh)
      let tw = textWidth(ln, st)
      let tx = if centered: lr.x + (lr.w - tw) div 2 else: lr.x
      if gloss: text(tx, lr.y - 1, ln, withAlpha(black, 204), st)
      text(tx, lr.y, ln, c, st)
  space(dp(8))
  let bh = if gloss and fingers(): dp(40) elif fingers(): dp(44) else: CtrlH + dp(8)
  let side = buttons.len == 2
  let pairR = if side: place(0, bh, fill = true) else: Rect()
  let between = if gloss: dp(10) else: dp(6)
  if glass:
    # (its buttons across its foot, a hairline over them and between them)
    let top = if side: pairR.y else: frameBottom()
    hline(r.x, top - dp(2), r.w, glassHair())
  if canInput() and ui.focus == 0 and buttons.len > 0: ui.focus = sid + Id(buttons.len)
  for i, b in buttons:
    let br = if side: rect(pairR.x + (if i == 0: 0 else: pairR.w - (pairR.w - between) div 2), pairR.y,
                           (pairR.w - between) div 2, bh)
             else: place(0, bh, fill = true)
    let bid = sid + Id(1 + i)
    var hit = interact(bid, br, holdToo = true)
    spaceKey(bid, hit)
    if hit.focused:
      ui.takesEnter = true
      if keyHit(KeyEnter): hit.clicked = true
    if mnemonicHit(b): hit.clicked = true
    var lc = th.text
    var bold = i == buttons.high and buttons.len > 1
    if gloss:
      glossAlertButton(br, hit.down, primary = i == buttons.high and buttons.len > 1)
      lc = white
      bold = true
    elif glass:
      if side and i == 1: vline(br.x - dp(3), br.y - dp(2), br.h + dp(2), glassHair())
      elif not side and i > 0: hline(r.x, br.y - dp(1), r.w, glassHair())
      if hit.down: fill(br, withAlpha(th.text, 20))
      lc = accentText()
    else:
      buttonFace(br, hit.down, if i == buttons.high: 2 else: 1, hot = hovered(br))
    let bst = if gloss: style(bold = true, size = if fingers(): 1.2 else: 1.0) else: style(bold = bold)
    let lw = labelWidth(b, bst)
    let ly = br.y + (br.h - lineHeight(bst)) div 2
    if gloss: drawLabel(br.x + (br.w - lw) div 2, ly - 1, b, withAlpha(black, 160), bst)
    drawLabel(br.x + (br.w - lw) div 2, ly, b, lc, bst)
    if hit.focused: focusDots(inset(br, 3))
    if accessOn: accessNode(arButton, b, id = bid, r = br)
    if hit.clicked:
      result = i
      open = false

# ---- grouped tables: rows in groups, as a phone's settings ----------------------------------------

type
  TableAccessory* = enum
    ## What a `tableRow` shows at its end.
    taNone,      ## nothing
    taChevron,   ## a chevron: it leads to another page
    taCheck,     ## a check mark: the one chosen
    taInfo       ## a round info button, clicked apart from the row (`TableHit.info`)
  TableHit* = object
    ## What happened to a `tableRow`.
    clicked*: bool   ## it was clicked or tapped (or Enter, Space)
    info*: bool      ## its info button was
    toggled*: bool   ## `checkRow`: its check was tapped (Space): ticked or not
    menu*: bool      ## `tableRow`: a right click on it or a finger held on it: the app's menu
                     ## for it (an `actionSheet`)
    deleted*: bool   ## in edit mode (`editTableGroup`): its Delete was tapped -- remove it

converter pressed*(h: TableHit): bool = h.clicked
  ## (0.99.47) A row in an `if`, as a button is: `if tableRow("Account"): nav.push("account")`.

var
  tableGroups: seq[tuple[id: Id; r: Rect; rows, rowsBefore, gap: int; footer: string;
                         editing, reorder: bool]]
  tableNo: tuple[frame, n: int]
  tableDrag: tuple[group: Id; row, rowH, top: int]   # (a row's grip held: its group, its row)
  tableMoves: tuple[frame: int; group: Id; a, b: int]  # (a row let go of in its new place)

proc tableRadius*(): float =
  ## (0.99.32) The corner of a card or a group of rows in the look now (`tableGroup`, `surfaceCard`).
  if mobileStyle.groupCorner < 0: 0.0
  elif mobileStyle.groupCorner > 0: float(dp(1)) * mobileStyle.groupCorner
  elif mobileStyle.cardCorner < 0: 0.0
  elif mobileStyle.cardCorner > 0: dpf(mobileStyle.cardCorner)   # (the cards' own, 0.93)
  elif glossLook(): float(dp(9))
  elif modernGlass(): float(dp(if fingers(): 26 else: 14))   # (0.99.46: iOS's 26)
  elif lumenLook(): lumenRadius(rect(0, 0, 100, 100), true)
  elif flatLook(): float(dp(18))            # (Harmony's cards: rounder too)
  elif glassLook(): float(dp(14)) else: 0.0

proc tableRowH(two: bool): int =
  let base = if mobileStyle.rowHeight > 0: dp(mobileStyle.rowHeight)
             elif fingers(): dp(if modernGlass(): 52 else: 44)     # (0.99.46: iOS's 52)
             else: max(dp(if glassFx(): 34 else: 30), FontH + dp(14))
  if two: max(base + dp(10), 2 * FontH + dp(14)) else: base

proc groupRadius(): float =
  ## (a group's corners: the cards' style's -- 20 at most -- while it is on, else the look's)
  if mobileStyle.group.a == 0 and cardStyle.styleOn: min(dpf(cardStyle.radius), float(dp(20)))
  else: tableRadius()

proc tableHeader*(header: string) =
  ## (0.99.45) A header in a table group's style alone -- over a section of cards, not of rows
  ## (Jamra drew an empty group for it): as `tableGroup`'s header, in the look's.
  if header.len > 0:
    let gloss = glossLook()
    let st = if gloss: style(bold = true, size = 1.05)
             elif modernGlass() and fingers(): style(bold = true)      # (0.99.46: iOS's headers, its Body in bold)
             elif glassLook(): style(bold = true, size = smallText(0.8))
             else: style(bold = true, size = 0.9)
    let hr = place(0, lineHeight(st) + dp(if fingers(): 10 else: 4), fill = true)
    let tx = hr.x + (if modernGlass(): dp(16) elif glassLook(): dp(12) else: 0)
    let ty = hr.y + hr.h - lineHeight(st) - dp(2)
    template headerText(t: string) =
      if gloss:
        if not onDarkWindow(): text(tx, ty + 1, t, withAlpha(white, 204), st)
        text(tx, ty, t, if onDarkWindow(): color(196, 200, 210) else: glossTint(color(76, 86, 108)), st)
      else: text(tx, ty, t, if glassLook(): secondaryText() else: th.text, st)
    # (the earlier Glass's headers in capitals; the glass effect's, as written: title case.
    # 0.99.16: one with no translation drawn as it is -- a day's header was copied every frame)
    if glassLook() and not gloss and not glassFx():
      # (0.99.32: the capitals kept -- made each frame before, Harmony's headers too)
      headerText(keptText(hash(header) !& hash(uiLanguage()) !& ord(lumenLook()), (if lumenLook(): tr(header) else: tr(header).toUpper)))
    elif translating():
      let t = tr(header)
      headerText(t)
    else: headerText(header)
    if accessOn: accessNode(arHeading, header, r = hr)

proc beginTableGroup*(header = ""; footer = ""; editing = false; reorder = false) =
  ## Starts a group of table rows (see `tableGroup`). `editing`: its rows in edit mode, as a
  ## list's Edit button puts them -- a red minus before each (`TableHit.deleted` once its Delete
  ## is tapped), with `reorder` a grip at each one's end to drag it to another place
  ## (`tableMoved`).
  if tableNo.frame != ui.frameNo: tableNo = (ui.frameNo, 0)
  inc tableNo.n
  tableHeader(header)
  let id = makeId(fnv(header, fnv(":", fnv(tableNo.n, static(fnv("tablegroup:"))))))   # (makeId(fnv(header, fnv(":", fnv(tableNo.n, static(fnv("tablegroup:")))))))
  let st = state(id)
  let cell = place(0, max(1, st.aux), fill = true)
  # its face: Gloss's white, a gray line round it; Glass's a rounded card; 3.1's a sunk field
  # (0.99.43: `cardStyle` on, a card of it -- as the app's cards)
  let rad = groupRadius()
  if mobileStyle.group.a == 0 and cardStyle.styleOn: fillPaint(cell, rad, cardStyle.face)
  elif mobileStyle.group.a != 0:
    if glassLook() and not glossLook(): glassPlate(cell, rad, mobileStyle.group)
    else: roundRect(cell, rad, mobileStyle.group)
  elif glossLook(): roundRect(cell, rad, if onDarkWindow(): th.field else: color(247, 247, 247))   # (an off-white, as then)
  elif modernGlass(): roundRect(cell, rad, glassCard())     # (0.99.46: content: a plain card, as iOS's lists)
  elif glassLook(): glassPlate(cell, rad, th.field)
  else: fill(cell, th.field)
  tableGroups.add (id, cell, 0, st.aux2, ui.m.gap, footer, editing, reorder and editing)
  ui.m.gap = 0
  pushFrame(rect(cell.x, cell.y, cell.w, 0), filled = true)

proc floatingRow(gid: Id; g: Rect)

proc endTableGroup*() =
  ## Ends a `beginTableGroup`: its outline, and its footer under it.
  let g = tableGroups.pop()
  let used = popFrame()
  ui.m.gap = g.gap
  var st = state(g.id)
  if used != st.aux or g.rows != st.aux2:
    st.aux = used
    st.aux2 = g.rows
    ui.redraw = true
  state(g.id) = st
  let r = g.r
  let rad = groupRadius()
  if mobileStyle.group.a == 0 and cardStyle.styleOn:
    if cardStyle.border.a != 0: roundFrame(r, rad, 1, cardStyle.border)
  elif glossLook():
    # (iOS 6's: a faint dark line round it, a shadow inside along its top, a light line under it)
    roundFrame(r, rad, 1, if onDarkWindow(): black else: withAlpha(black, 46))
    if not onDarkWindow():
      glossTopShade(inset(r, 1), rad - 1, [26])
      hline(r.x + int(rad), r.y + r.h, r.w - 2 * int(rad), withAlpha(white, 204))
  elif glassLook(): discard
  else: fieldFrame(r)
  floatingRow(g.id, r)
  if g.footer.len > 0:
    let gloss = glossLook()
    let room = cellRoom() - (if glassLook(): 2 * dp(12) else: 0)
    let note = tr(g.footer)
    let lines = wrapLinesKept(note, room)   # (0.99.16: read where they are kept, not copied)
    let lh = FontH + dp(1)
    let rtl = textIsRtl(note)       # (Arabic: from the right where it is not in the middle)
    # (one place for its lines: close together, not a row's gap apart)
    let fr = place(0, lines[].len * lh, fill = true)
    for i in 0 ..< lines[].len:
      template ln: string = lines[][i]
      let lr = rect(fr.x, fr.y + i * lh, fr.w, lh)
      let tw = textWidth(ln)
      let inner = if glassLook() and not gloss: rect(lr.x + dp(12), lr.y, lr.w - 2 * dp(12), lh) else: lr
      let tx = if gloss: lr.x + (lr.w - tw) div 2 else: lineStart(inner, tw, rtl)
      if gloss:
        if not onDarkWindow(): text(tx, lr.y + 1, ln, withAlpha(white, 204))
        text(tx, lr.y, ln, if onDarkWindow(): color(176, 180, 190) else: glossTint(color(76, 86, 108)))
      else: text(tx, lr.y, ln, secondaryText())

template tableGroup*(header, footer: string; body: untyped) =
  ## Rows (`tableRow`, `tableSwitch`, `tableButton`) in a group, as a phone's settings show
  ## them: `header` over it, `footer` (a note) under it. Gloss: a white rounded group with a gray
  ## line round it on the window, a line between its rows; Glass: a rounded card;
  ## Classic: a sunk white field.
  beginTableGroup(header, footer)
  try:
    body
  finally:
    endTableGroup()

template tableGroup*(header: string; body: untyped) =
  ## A group of rows with a header and no footer (see the other `tableGroup`).
  tableGroup(header, "", body)

template editTableGroup*(header: string; editing: bool; body: untyped) =
  ## A group of rows that an Edit button puts in edit mode (`editing`): a red minus before each
  ## row -- tapped, a Delete button at its end; tapped, the row's `deleted` -- and a grip at
  ## each one's end to drag it to another place (`tableMoved` says where to). Out of edit mode
  ## it is a plain `tableGroup`. The navigation bar's Edit becomes Done while editing
  ## (`navBar(..., action = if editing: "Done" else: "Edit")`). Its rows: `tableRow`,
  ## `checkRow` and `swipeRow` (their checks and actions wait while it is edited).
  beginTableGroup(header, "", editing, reorder = true)
  try:
    body
  finally:
    endTableGroup()

proc tableMoved*(): tuple[moved: bool; a, b: int] =
  ## The row dragged by its grip and let go of this frame in an `editTableGroup` ended before
  ## this: from row `a` to row `b` (0 the first) -- move the item in the app's list so.
  if tableMoves.frame == ui.frameNo: (true, tableMoves.a, tableMoves.b) else: (false, -1, -1)

proc rowFaceColor(pressed: bool): Color
proc rowMuted(ink, sub, face: Color): Color

proc rowFrame(r: Rect; pressed: bool): tuple[first, last: bool; ink, sub, link: Color] =
  ## (a row's line over it, its pressed face; the colors of its text)
  let inGroup = tableGroups.len > 0
  let idx = if inGroup: tableGroups[^1].rows else: 0
  let first = idx == 0
  let last = not inGroup or idx >= tableGroups[^1].rowsBefore - 1
  if inGroup: inc tableGroups[^1].rows
  let g = if inGroup: tableGroups[^1].r else: r
  let rad = tableRadius()
  let gloss = glossLook()
  if not first:
    let lc = if mobileStyle.groupLine.a != 0: mobileStyle.groupLine
             elif gloss: (if onDarkWindow(): mixColor(th.field, white, 0.08) else: color(217, 217, 217))
             elif glassLook(): glassHair()
             else: mixColor(th.field, th.fieldText, 0.14)
    let lx = if modernGlass() and fingers(): r.x + dp(16) elif glassLook() and not gloss: r.x + dp(14) else: r.x + 1
    # (0.99.46, Glass: from the words to as far in at its end, as iOS 26's)
    let rx = if modernGlass(): r.x + r.w - (lx - r.x) else: r.x + r.w - 1
    hline(lx, r.y, rx - lx, lc)
    # (Gloss: a white line under it, as iOS 6's rows)
    if gloss and not onDarkWindow() and not pressed: hline(lx, r.y + 1, r.x + r.w - 1 - lx, withAlpha(white, 204))
  if pressed:
    pushClip(r)
    if gloss: glossBlue(g, rad)
    elif lumenLook():
      roundRect(rect(r.x + dp(4), r.y + dp(2), r.w - dp(8), r.h - dp(4)), lumenRadius(r), lumenColor(liSubtleHot))
    elif flatLook():
      # (Harmony: a pale wash of the highlight, rounded inside the card; its text as it was)
      let pr = rect(r.x + dp(4), r.y + dp(2), r.w - dp(8), r.h - dp(4))
      roundRect(pr, float(min(dp(12), pr.h div 2)), withAlpha(accentColor(), if onDarkWindow(): 70 else: 44))
    elif modernGlass():
      # (0.99.46: iOS's -- the row gray from side to side while it is held, its words as they were)
      roundRect(g, rad, if onDarkWindow(): color(58, 58, 60) else: color(209, 209, 214))
    elif glassLook():
      popClip()
      let pr = rect(r.x + dp(5), r.y + dp(3), r.w - dp(10), r.h - dp(6))
      glassBlue(pr, float(min(dp(11), pr.h div 2)))
      pushClip(r)
    else: fill(r, th.select)
    popClip()
  let classicPressed = pressed and not glassLook()
  let lit = pressed and gloss                  # (0.99.46: Glass's as iOS's, gray)
  result.first = first
  result.last = last
  result.ink = if lit or classicPressed: (if lit: white else: th.selectText)
               else: th.fieldText
  result.sub = if lit: (if gloss: white else: withAlpha(white, 210)) elif classicPressed: th.selectText else: th.gray
  result.link = if lit: white
                elif classicPressed: th.selectText
                elif mobileStyle.rowDetail.a != 0: mobileStyle.rowDetail
                elif gloss: glossDetail()
                elif glassLook(): th.gray
                else: th.gray
  if mobileStyle.rowText.a != 0 and not lit and not classicPressed: result.ink = mobileStyle.rowText
  # (0.99.47: the value at a row's end, the line under its title: the look's gray where it reads)
  let face = rowFaceColor(pressed)
  result.sub = rowMuted(result.ink, result.sub, face)
  if mobileStyle.rowDetail.a == 0: result.link = rowMuted(result.ink, result.link, face)
  if (not inGroup or inkSurface() == isRow) and not pressed:
    # (a row on its own, no card under it, or in another row: the words of what it lies on)
    if mobileStyle.rowText.a == 0: result.ink = hereInk()
    result.sub = hereMuted()
    if mobileStyle.rowDetail.a == 0: result.link = hereMuted()

proc rowFaceColor(pressed: bool): Color =
  ## (a row's face, about: the highlight held or chosen where the look fills it, the card's)
  if not pressed or lumenLook(): th.field
  elif flatLook(): mixColor(th.field, accentColor(), if onDarkWindow(): 0.27 else: 0.17)
  elif modernGlass(): (if onDarkWindow(): color(58, 58, 60) else: color(209, 209, 214))
  else: th.select

proc rowMuted(ink, sub, face: Color): Color =
  ## (0.99.46: a row's softer words as they read on its face: the look's own where that is 4 to 1)
  if sub.a == 255 and contrastOf(sub, face) >= 4: return sub
  var k = 0.45
  result = mixColor(ink, face, k)
  while contrastOf(result, face) < 4 and k > 0:
    k -= 0.05
    result = mixColor(ink, face, max(0.0, k))

proc rowChevron(cx, cy: int; c: Color) =
  # (Gloss's bolder, as phones drew it then)
  if glossLook(): chevron(cx, cy, max(dp(12), FontH * 4 div 5), false, c, max(2.2, float(dp(3)) - 0.4))
  else: chevron(cx, cy, max(dp(9), FontH * 3 div 5), false, c, max(1.6, float(dp(2))))

proc rowCheck(cx, cy: int; c: Color) =
  let k = float(max(dp(5), FontH div 3))
  let w = max(1.8, float(dp(2)) + 0.4)
  checkStroke(float(cx), float(cy), k, w, c)

proc rowGlyph(r: Rect; x: var int; glyph: string; tint: Color; pressed: bool; ink: Color) =
  ## (a row's icon: Gloss's on a glossy rounded tile -- gray, or `tint` --, white; Glass's on a
  ## flat tile of `tint` or the highlight; Classic's the glyph alone, Harmony's in `tint`)
  var blank = true
  for ch in glyph:
    if ch notin {' ', '\t'}: blank = false
  if blank:
    if glyph.len > 0: x += max(dp(26), dp(10))       # (" ": room kept, the rows' titles in line)
    return
  let gloss = glossLook()
  if gloss or (glassLook() and not flatLook()):
    let d = min(r.h - dp(12), dp(29))
    let t = rect(x, r.y + (r.h - d) div 2, d, d)
    let rad = float(dp(6))
    if gloss:
      let c = if tint.a != 0: tint else: color(124, 124, 130)
      roundRect(rect(t.x, t.y + 1, t.w, t.h), rad, withAlpha(black, 60))
      roundRect(t, rad, mixColor(c, black, 0.45))
      roundRectShaded(inset(t, 1), rad - 1, mixColor(c, white, 0.3), mixColor(c, black, 0.12))
      pushClip(rect(t.x, t.y, t.w, t.h div 2))
      roundRect(inset(t, 1), rad - 1, withAlpha(white, 50))
      popClip()
    else:
      let c = if tint.a != 0: tint else: accentColor()
      if pressed and modernGlass(): roundRect(inset(t, -1), rad + 1, withAlpha(white, 120))
      roundRectShaded(t, rad, mixColor(c, white, 0.2), mixColor(c, black, 0.08))
    let gs = style(size = 1.05)
    let gw = textWidth(glyph, gs)
    let gy = t.y + (d - lineHeight(gs)) div 2
    if gloss: text(t.x + (d - gw) div 2, gy - 1, glyph, withAlpha(black, 100), gs)
    text(t.x + (d - gw) div 2, gy, glyph, white, gs)
    x += d + dp(12)
  else:
    # (Classic: the glyph alone; Harmony too, in `tint` when it has one)
    let gs = style(size = 1.25)
    text(x, r.y + (r.h - lineHeight(gs)) div 2, glyph,
         if flatLook() and tint.a != 0: tint else: ink, gs)
    x += max(dp(26), textWidth(glyph, gs) + dp(10))

proc textAtEnd(endX, y: int; s: string; maxW: int; c: Color): int =
  ## (a row's detail drawn ending at `endX`, cut short with "..." to `maxW`; its width. 0.99.16:
  ## one that fits drawn as it is -- `ellipsize` copied it every frame)
  result = textWidth(s)
  if result <= maxW:
    text(endX - result, y, s, c)
  else:
    let cut = ellipsizeKept(s, maxW)
    result = textWidth(cut[])
    text(endX - result, y, cut[], c)

# ---- a row of the app's own content (0.99.45) -----------------------------------------------------

var itemStack: seq[tuple[id: Id; r: Rect; y0, vpad: int; hit: Hit; enabled: bool;
                         label: string]]

proc beginTableItem*(key: string; selected = false; read = false; enabled = true; label = "") =
  ## (0.99.45) Starts a `tableItem`.
  let gid = if tableGroups.len > 0: tableGroups[^1].id else: Id(0)
  let id = Id(mixId(uint32(gid), fnv(key, static(fnv("tableitem:")))))
  let st = state(id)
  let vpad = if fingers(): dp(10) else: dp(8)
  let h = if st.aux > 0: st.aux else: tableRowH(true)
  let r = place(0, h, fill = true)
  var hit = interact(id, r, enabled = enabled, whole = true)
  if enabled:
    spaceKey(id, hit)
    if hit.focused:
      ui.takesEnter = true
      if keyHit(KeyEnter): hit.clicked = true
  let pressed = hit.down or (selected and enabled)
  let (_, _, ink0, sub, _) = rowFrame(r, pressed)
  # (its words in the row's ink: on the highlight white, a story read softer, a grayed one gray)
  let ink = if not enabled: th.gray elif read and not pressed: mixColor(ink0, sub, 0.55) else: ink0
  itemStack.add (id, r, layoutY(), vpad, hit, enabled, label)
  beginInk(isRow, ink, rowFaceColor(pressed), muted = rowMuted(ink, sub, rowFaceColor(pressed)))      # (0.99.46: its own ink, the scheme's kept)
  pushClip(r)
  let pad = tableRowPad()
  pushFrame(rect(r.x + pad, r.y + vpad, r.w - 2 * pad, 0), filled = true)

proc endTableItem*(): TableHit =
  ## (0.99.45) Ends a `beginTableItem`: what happened to the row.
  if itemStack.len == 0: return
  let it = itemStack.pop()
  let used = popFrame()
  popClip()
  endInk()
  var st = state(it.id)
  let h = max(tableRowH(false), used + 2 * it.vpad)
  if h != st.aux:
    st.aux = h
    state(it.id) = st
    ui.redraw = true
  result.clicked = it.hit.clicked
  if it.enabled and ui.rpressed and canInput() and mouseIn(it.r):
    result.menu = true
    result.clicked = false
  if it.hit.focused: focusDots(inset(it.r, 2))
  if accessOn and it.label.len > 0:
    accessNode(arButton, it.label, id = it.id, r = it.r, states = offIf(it.enabled))
  ui.lastId = it.id
  ui.lastRect = it.r

template tableItem*(key: string; selected, read: bool; body: untyped): TableHit =
  ## (0.99.45) A row of a `tableGroup` (or a list of the app's own) whose content is the body --
  ## a story's source line, its headline, its points and comments; a message with its sender --
  ## laid out as the body says, the row as tall as it: pressed, `selected` (the page shown beside
  ## the list) and the line between rows the look's, as `tableRow`'s. `read`: its words softer, a
  ## story already read. The kit's labels in it take the row's ink (white on the highlight).
  ## `key`: the row's own id. A click, a tap, Enter or Space: `clicked`; a right click or a finger
  ## held: `menu`. Controls in it take their own presses. What a screen reader says of it, or a
  ## row grayed: `beginTableItem(key, selected, read, enabled, label)` ... `endTableItem()`.
  ##
  ## .. code-block:: nim
  ##   tableGroup(""):
  ##     for s in stories:
  ##       let h = tableItem($s.id, s.id == open, s.id in seen):
  ##         label(s.site)
  ##         paragraph(s.title)
  ##         label($s.points & " points · " & $s.comments & " comments")
  ##       if h.clicked: openStory(s)
  beginTableItem(key, selected, read)
  body
  endTableItem()

template tableItem*(key: string; selected: bool; body: untyped): TableHit =
  ## (0.99.45) A `tableItem` not read.
  tableItem(key, selected, false, body)

template tableItem*(key: string; body: untyped): TableHit =
  ## (0.99.45) A `tableItem` neither chosen nor read.
  tableItem(key, false, false, body)

# ---- a feed's row (0.99.46) -------------------------------------------------------------------------

type FeedRowHit* = object
  ## (0.99.46) What happened to a `feedRow` this frame.
  clicked*: bool       ## tapped, clicked, Enter or Space on it: open it
  done*: SwipeDir      ## swiped and let go past the line: `sdLeft` its `trailing` done, `sdRight` its
                       ## `leading`; `sdNone` meanwhile
  action*: int         ## which of its `menu` was picked, -1 none
  down*: bool          ## held now, neither swiped nor a page being scrolled
  r*: Rect             ## where it is, its whole width

converter pressed*(h: FeedRowHit): bool = h.clicked
  ## (0.99.47) A feed's row: its own press, in an `if`, as a button's.

var feedRows: seq[tuple[id: Id; key: string; r: Rect; y0, x, w, mark, vpad: int; hit: Hit;
                        swipe: SwipeCommit; slid: int; selected, enabled, plain, unread: bool;
                        trailing, leading, label: string; menu: seq[string]; destructive: int;
                        dotX, dotR, dotLine: int; dotInk: Color]]
var feedRowsN = 0          # (how many are open: their strings' room kept)

proc feedFace(r: Rect; selected, down, hot: bool) =
  ## (a feed row's face in the look: chosen -- the page beside shows it --, held, under the pointer)
  if glossLook():
    if selected or down: glossBlue(r, 0)
  elif lumenLook():
    if selected or down or hot: lumenRow(inset(r, dp(2)), selected, hot, down)
  elif not glassLook():
    if selected: fill(r, th.select)
    elif down or hot: fill(r, if down: mixColor(th.window, th.select, 0.18) else: hoverColor())
  else:
    let pr = rect(r.x + dp(4), r.y + dp(1), r.w - dp(8), r.h - dp(3))
    let rad = float(min(dp(if fingers(): 14 else: 10), pr.h div 2))
    if selected:
      roundRect(pr, rad, if modernGlass(): withAlpha(color(118, 118, 128), if onDarkWindow(): 82 else: 46)
                         else: withAlpha(accentColor(), if onDarkWindow(): 70 else: 40))
      if down: roundRect(pr, rad, withAlpha(th.text, 14))
    elif down: roundRect(pr, rad, withAlpha(th.text, if onDarkWindow(): 30 else: 20))
    elif hot: roundRect(pr, rad, withAlpha(th.text, if onDarkWindow(): 16 else: 9))

proc beginFeedRow*(key: string; selected = false; read = false; trailing = ""; leading = "";
                   menu: openArray[string] = []; destructive = -1; enabled = true; label = "";
                   plain = false; trailColor = Color(); leadColor = Color(); unread = false; unreadLine = 0) =
  ## (0.99.46) Starts a `feedRow`.
  let id = makeId(fnv(key, static(fnv("feedrow:"))))
  var st = state(id)                       # (aux: how far it is slid; aux2: its height last frame)
  let y0 = layoutY()
  # (from side to side of the page it is in, its words where the page's are; in a card or a narrow
  # column as wide as that, its words in from its sides)
  let (cx, cw) = (layoutX(), layoutWidth())
  let clip = clipRect()
  let near = Pad + Gap
  # (0.99.47, Jamra: at least 12 from the edge of a face drawn in from the row's ends, and room for
  # `unread`'s dot before the words in every look)
  let faceIn = if plain or glossLook() or not glassLook(): 0 elif lumenLook(): dp(6) else: dp(4)
  let pad = max(tableRowPad(), max(dp(14), faceIn + dp(12)))
  let wide = cx - clip.x in 0 .. near and clip.x + clip.w - cx - cw in 0 .. near + SbW
  let face = if wide: rect(clip.x, y0, clip.w - (if clip.x + clip.w - cx - cw >= SbW: SbW else: 0), max(0, st.aux2))
             else: rect(cx, y0, cw, max(0, st.aux2))
  let inX = if wide: max(cx, face.x + pad) else: cx + pad
  let endR = face.x + face.w - (if wide: max(min(pad, cx - clip.x), if plain: 0 else: faceIn + dp(12)) else: pad)
  let inW = max(dp(20), min((if wide: cx + cw else: cx + cw - pad), endR) - inX)
  var hit = Hit()
  var sw = SwipeCommit(face: face)
  if st.aux2 > 0:
    # (0.99.46: asked before what is on it, as wide and as tall as it was: its controls take their
    # own presses, `whole`)
    hit = interact(id, face, enabled = enabled, whole = true)
    if enabled:
      spaceKey(id, hit)
      if hit.focused:
        ui.takesEnter = true
        if keyHit(KeyEnter): hit.clicked = true
      sw = swipeStep(id, face, hit, trailing, leading, trailColor, leadColor)
      hit.clicked = sw.clicked
      st = state(id)
  let slid = st.aux
  let down = sw.down
  if slid != 0: fill(sw.face, th.window)       # (its own ground, over the band it leaves behind)
  if not plain: feedFace(sw.face, selected, down and enabled, hit.hover and canHover() and slid == 0)
  # (its words in the ink of the face it has: chosen, on the highlight in some looks)
  let lit = not plain and ((selected and (glossLook() or not glassLook())) or (down and glossLook()))
  let ink0 = if lit: (if glossLook(): white else: th.selectText) else: th.text
  let ground = if lit: th.select
               elif selected and not plain and modernGlass(): mixColor(th.window, color(118, 118, 128), if onDarkWindow(): 0.32 else: 0.18)
               elif selected and not plain and flatLook() and not lumenLook(): mixColor(th.window, accentColor(), if onDarkWindow(): 0.27 else: 0.16)
               else: th.window
  let sub = rowMuted(ink0, if lit: withAlpha(ink0, 254) else: secondaryText(), ground)
  let ink = if not enabled: th.gray elif read and not lit: mixColor(ink0, sub, 0.7) else: ink0
  beginInk(isRow, ink, ground, muted = sub)
  let vpad = if fingers(): dp(10) else: dp(8)
  if feedRowsN == feedRows.len: feedRows.setLen(feedRowsN + 1)
  template f: untyped = feedRows[feedRowsN]
  if unread:
    # (0.99.47: its dot in the margin before its first line, in the accent -- white on a face of it.
    # 0.99.49: drawn at the row's end, once that line's place is known)
    let d = if fingers(): dp(8) else: dp(7)
    f.dotX = inX + slid - max(d div 2 + dp(4), (inX - face.x - faceIn) div 2)
    f.dotInk = if lit: ink0 elif glassLook(): readsOn(accentColor(), ground) else: th.select
    f.dotLine = max(0, unreadLine)
    f.dotR = d
  f.id = id
  f.key.setLen(0); f.key.add key
  f.r = face
  (f.y0, f.x, f.w, f.mark, f.vpad) = (y0, inX, inW, cmdMark(), vpad)
  f.hit = hit
  f.swipe = sw
  f.slid = slid
  (f.selected, f.enabled, f.plain, f.unread) = (selected, enabled, plain, unread)
  f.trailing.setLen(0); f.trailing.add trailing
  f.leading.setLen(0); f.leading.add leading
  f.label.setLen(0); f.label.add label
  f.destructive = destructive
  f.menu.setLen(menu.len)
  for i, m in menu:
    if f.menu[i] != m: f.menu[i] = m
  inc feedRowsN
  pushFrame(rect(inX + slid, y0 + vpad, inW, 0), filled = true)
  if unread and feedRowsN == 1: watchLines()

proc endFeedRow*(): FeedRowHit {.discardable.} =
  ## (0.99.46) Ends a `beginFeedRow`: what happened to the row.
  result.action = -1
  if feedRowsN == 0: return
  dec feedRowsN
  template f: untyped = feedRows[feedRowsN]
  let used = popFrame()
  endInk()
  if f.unread:
    # (0.99.49, Jamra: the middle of its line as laid out -- a row of small words, a headline of two
    # lines beside its first)
    var mid = f.y0 + f.vpad + FontH div 2
    if feedRowsN == 0 and lineWatch.n > 0:
      let l = lineWatch.at[min(f.dotLine, lineWatch.n - 1)]
      let lines = if l.leaf: max(1, (l.h + FontH div 2) div (FontH * 5 div 4)) else: 1
      mid = l.y + l.h div (2 * lines)
    watchLines(false)
    let d = f.dotR
    if glassLook(): disc(float(f.dotX), float(mid), float(d) / 2, f.dotInk)
    else: fill(rect(f.dotX - d div 2, mid - d div 2, d - 1, d - 1), f.dotInk)
  let h = max(dp(if fingers(): TouchTarget else: 28), used + 2 * f.vpad)
  let id = f.id
  var st = state(id)
  if h != st.aux2:
    st.aux2 = h
    state(id) = st
    ui.redraw = true                       # (its face, as tall as it: next frame)
  let r = rect(f.r.x, f.y0, f.r.w, h)
  result.r = r
  if f.slid != 0: clipSpan(f.mark, cmdMark(), r)
  # (the line between it and the next, from its words to its end)
  if not f.plain and not f.selected:
    let c = if glossLook(): (if onDarkWindow(): mixColor(th.window, white, 0.12) else: color(217, 217, 217))
            elif glassLook(): glassHair()
            else: th.line
    let lx = if glossLook() or not glassLook(): r.x else: f.x
    hline(lx, r.y + r.h - 1, r.x + r.w - lx, c)
  skipDown(h)
  result.clicked = f.hit.clicked and f.enabled
  result.done = f.swipe.done
  result.down = f.swipe.down
  if f.hit.focused and f.slid == 0: focusDots(inset(r, 2))
  ui.lastId = id
  ui.lastRect = r
  if accessOn:
    accessNode(arButton, (if f.label.len > 0: f.label else: f.key), value = (if f.unread: tr("Unread") else: ""),
               id = id, r = r, states = offIf(f.enabled))
    # (what a swipe or a hold does, for who can do neither)
    let (t, l) = (f.trailing.len > 0, f.leading.len > 0)
    var k = if t and l: accessActions([f.trailing, f.leading], f.menu)
            elif t: accessActions([f.trailing], f.menu)
            elif l: accessActions([f.leading], f.menu)
            else: accessActions(f.menu)
    if k >= 0:
      if t:
        if k == 0: result.done = sdLeft
        dec k
      if l and result.done == sdNone:
        if k == 0: result.done = sdRight
        dec k
      if result.done == sdNone: result.action = k
    ui.lastId = id
  if f.menu.len > 0 and f.enabled and f.slid == 0:
    let a = liftMenu(r, f.key, f.menu, f.destructive)
    if a >= 0: result.action = a
    ui.lastId = id
    ui.lastRect = r

macro feedRow*(args: varargs[untyped]): untyped =
  ## (0.99.46) A row of a feed -- a story, a message, a post -- whose content is the body, the row as
  ## tall as it, in the look's own states: held, under the pointer, `selected` (the page beside the
  ## list shows it), `read` (its words softer), `unread` (0.99.47: a dot in its margin, level with the
  ## first thing laid in it; 0.99.49 `unreadLine = 1` the one after: a headline under its small
  ## words), the line between rows. One call owns the press on it:
  ## a tap opens it (`clicked`; Enter and Space too), a swipe does something at once (`trailing`
  ## toward its start, `leading` toward its end: `done`), a hold -- or a right click -- lifts it with
  ## its `menu` (`action`, `destructive` in red), and a scroll is the page's; who wins when is in
  ## docs/hig.md, "One press, one owner". A button, a link, selectable text on it take their own
  ## presses. A screen reader offers the swipes and the menu as actions. The first argument, its
  ## `key`, tells the rows apart: the item's own (a story's id).
  ##
  ## All its options, by name: `selected`, `read`, `unread`, `unreadLine`, `trailing`, `leading`, `menu`, `destructive`,
  ## `enabled`, `label` (what a screen reader says), `plain` (no face and no line: a card of the
  ## app's own), `trailColor`, `leadColor` -- `beginFeedRow`'s, `endFeedRow` for a body in pieces.
  ##
  ## .. code-block:: nim
  ##   for i in feed(stories.len, news):
  ##     let s = stories[i]
  ##     let h = feedRow($s.id, selected = s.id == open, read = s.id in seen, trailing = "Save",
  ##                     leading = "Hide", menu = ["Save", "Copy link", "Share"]):
  ##       label(s.site, color = hereMuted())
  ##       paragraph(s.title)
  ##     if h.clicked: openStory(s)
  ##     if h.done == sdLeft or h.action == 0: save(s)
  ##     elif h.done == sdRight: hide(s)
  if args.len < 2: error("feedRow needs its key and a body: feedRow($story.id): ...", args)
  let begin = newCall(bindSym"beginFeedRow")
  for i in 0 ..< args.len - 1: begin.add args[i]
  result = newStmtList(begin, args[^1], newCall(bindSym"endFeedRow"))

proc rowOf(named, title, detail, subtitle, glyph, key, count: string; accessory: TableAccessory; enabled: bool;
           picture: Bitmap; tint: Color; selected: bool; meter: float; meterColor: Color; lines: int): TableHit =
  ## (a `tableRow` with its words as they are; `named`: the title its id is from, in any language the same)
  let two = subtitle.len > 0
  let gid = if tableGroups.len > 0: tableGroups[^1].id else: Id(0)
  let id = Id(mixId(uint32(gid), (if key.len > 0: fnv(key, static(fnv("tablerow:"))) else: fnv(named, static(fnv("tablerow:"))))))
  let pad = tableRowPad()
  var h = tableRowH(two)
  var said, saidUnder = 1                 # (the lines each takes)
  if lines > 1:
    # (as wide as the last frame had it; the first one: about)
    let kept = state(id + 6).aux
    let wide = if kept > 0: kept
               else: layoutWidth() - 2 * pad - (if glyph.len > 0 or picture != nil: dp(42) else: 0) -
                     (if accessory != taNone: dp(24) else: 0) -
                     (if detail.len > 0: textWidth(detail) + dp(10) else: 0)
    said = clamp(wrapLinesKept(title, max(dp(40), wide), glossLook())[].len, 1, lines)
    if two: saidUnder = clamp(wrapLinesKept(subtitle, max(dp(40), wide))[].len, 1, lines)
    h = max(h, (said + (if two: saidUnder else: 0)) * FontH + (if two: dp(2) else: 0) + dp(14))
  let r = place(0, h, fill = true)
  # (edit mode -- `editTableGroup` --: the red minus, its Delete, the grip; first, they take
  # their own presses)
  let editing = tableGroups.len > 0 and tableGroups[^1].editing
  let reorder = tableGroups.len > 0 and tableGroups[^1].reorder
  let rowIx = if tableGroups.len > 0: tableGroups[^1].rows else: 0
  var est = state(id + 5)                 # (aux 1: its Delete shown)
  let dd = max(dp(22), FontH + dp(5))
  let minusR = rect(r.x + pad, r.y + (r.h - dd) div 2, dd, dd)
  let delSt = style(bold = true)
  let delW = max(dp(72), textWidth(tr("Delete"), delSt) + dp(24))
  let delR = rect(r.x + r.w - delW - dp(6), r.y + dp(5), delW, r.h - dp(10))
  let gripR = rect(r.x + r.w - dp(44), r.y, dp(44), r.h)
  if editing and enabled:
    if interact(id + 3, minusR, focusable = false).clicked:
      est.aux = 1 - est.aux
      ui.redraw = true
    if est.aux == 1 and interact(id + 4, delR, focusable = false).clicked:
      result.deleted = true
      est.aux = 0
    if reorder and est.aux == 0:
      if tableDrag.group == gid and tableDrag.row == rowIx and ui.active == id + 2 and ui.released:
        # (let go: the row's new place, by where the finger is in the group)
        let g = tableGroups[^1].r
        let n = max(1, tableGroups[^1].rowsBefore)
        let b = clamp((ui.my - g.y) div max(1, r.h), 0, n - 1)
        if b != rowIx: tableMoves = (ui.frameNo, gid, rowIx, b)
        tableDrag = (Id(0), -1, 0, 0)
        ui.redraw = true
      let gh = interact(id + 2, gripR, focusable = false)
      if gh.down and ui.pressed: tableDrag = (gid, rowIx, r.h, r.y)
  elif not editing: est.aux = 0
  state(id + 5) = est
  # (the info button first: it takes its own press)
  let d = max(dp(22), FontH + dp(5))
  let ir = rect(r.x + r.w - pad - d, r.y + (r.h - d) div 2, d, d)
  var ih: Hit
  if accessory == taInfo and not editing:
    ih = interact(id + 1, ir, focusable = false, enabled = enabled)
    if ih.clicked: result.info = true
  var hit = interact(id, r, enabled = enabled, whole = true)
  if enabled:
    spaceKey(id, hit)
    if hit.focused:
      ui.takesEnter = true
      if keyHit(KeyEnter): hit.clicked = true
  result.clicked = hit.clicked and not editing
  if editing and hit.clicked and est.aux == 1:
    # (a tap on the row with its Delete shown: Delete goes)
    est.aux = 0
    state(id + 5) = est
  if enabled and ui.rpressed and canInput() and mouseIn(r) and not mouseIn(ir) and not editing:
    result.menu = true
    result.clicked = false
  let pressed = (hit.down and not ih.down) or (selected and enabled)
  let (_, _, ink0, sub, link) = rowFrame(r, pressed)
  let gloss = glossLook()
  let lit = pressed and gloss     # (on the blue: white; 0.99.46: Glass's rows are gray while held)
  var ink = if not enabled: th.gray else: ink0
  if accessory == taCheck and gloss and not pressed: ink = link
  var x = r.x + pad
  if editing:
    # (the red minus: a white bar across a red disc -- upright while its Delete shows)
    let cx = float(minusR.x) + float(dd) / 2
    let cy = float(minusR.y) + float(dd) / 2
    let red = if gloss: color(214, 38, 38) else: schemeOr(th.bad, color(235, 60, 50))
    if gloss: discShaded(cx, cy, float(dd) / 2 - 1, mixColor(red, white, 0.35), red)
    else: disc(cx, cy, float(dd) / 2 - 1, red)
    let k = float(dd) * 0.28
    let t = max(2.0, float(dp(2)))
    if est.aux == 1: thickLine(cx, cy - k, cx, cy + k, t, badgeInk(red))
    else: thickLine(cx - k, cy, cx + k, cy, t, badgeInk(red))
    x += dd + dp(10)
  if glyph.len > 0: rowGlyph(r, x, glyph, tint, pressed, ink)
  if picture != nil and picture.w > 0:
    let d = r.h - dp(10)
    let pr = rect(x, r.y + dp(5), d, d)
    masked(pr, float(if glassLook(): dp(5) else: 0)):
      drawBitmap(pr, picture)
    x += d + dp(10)
  # the end: the accessory, then the detail before it
  var endX = r.x + r.w - pad
  if editing:
    if est.aux == 1:
      # (Delete: a red button at the row's end)
      let red = if gloss: color(204, 30, 30) else: schemeOr(th.bad, color(235, 60, 50))
      if gloss:
        roundRect(delR, float(dp(5)), red)
        glossTopShade(delR, float(dp(5)), [60])
      else: roundRect(delR, float(delR.h) / 2, red)
      text(delR.x + (delR.w - textWidth(tr("Delete"), delSt)) div 2, delR.y + (delR.h - lineHeight(delSt)) div 2,
           tr("Delete"), badgeInk(red), delSt)
      endX = delR.x - dp(8)
    elif reorder:
      # (the grip: three lines to hold the row by)
      let gw = dp(18)
      let gx = gripR.x + (gripR.w - gw) div 2
      for k in -1 .. 1:
        fill(rect(gx, r.y + r.h div 2 + k * dp(5) - dp(1) div 2, gw, max(1, dp(1) + dp(1) div 2)), th.gray)
      endX = gripR.x - dp(4)
  if not editing:
   case accessory
   of taChevron:
     rowChevron(endX - dp(4), r.y + r.h div 2,
                if lit: white elif gloss: color(123, 123, 123) else: th.gray)
     endX -= dp(if gloss: 20 else: 18)
   of taCheck:
     rowCheck(endX - dp(7), r.y + r.h div 2,
              if lit: white elif gloss: link elif glassLook(): accentText() else: ink)
     endX -= dp(24)
   of taInfo:
     let cx = float(ir.x) + float(d) / 2
     let cy = float(ir.y) + float(d) / 2
     if gloss:
       disc(cx, cy, float(d) / 2, if onDarkWindow(): black else: color(255, 255, 255))
       let blue = glossTint(color(36, 112, 216))
       discShaded(cx, cy, float(d) / 2 - 1.5, mixColor(blue, if ih.down: black else: white, 0.3),
                  if ih.down: mixColor(blue, black, 0.25) else: blue)
       chevron(int(cx) + 1, int(cy), d * 2 div 5, false, white, max(1.6, float(dp(2))))
     else:
       let ic = if lit: white else: accentText()
       ring(cx, cy, float(d) / 2, max(1.3, float(dp(1)) + 0.3), ic)
       let it = "i"
       text(int(cx) - textWidth(it, true) div 2, int(cy) - FontH div 2, it, ic, true)
     endX = ir.x - dp(8)
   of taNone: discard
  if count.len > 0:
    let cst = style(bold = true, size = if gloss and fingers(): 1.13 else: 1.0)
    let ch = lineHeight(cst) + dp(2)
    let cw = max(ch * 3 div 2, textWidth(count, cst) + dp(14))
    let cr = rect(endX - cw, r.y + (r.h - ch) div 2, cw, ch)
    let cbg = if lit and gloss: white
              elif lit: withAlpha(white, 230)
              elif gloss: (if onDarkWindow(): color(90, 96, 110) else: glossTint(color(135, 149, 175)))
              elif modernGlass(): mixColor(th.field, accentColor(), if onDarkWindow(): 0.3 else: 0.14)
              elif glassLook(): mixColor(th.window, th.text, 0.15)
              else: th.shadow
    roundRect(cr, float(ch) / 2, cbg)
    if gloss and not pressed: glossTopShade(cr, float(ch) / 2, [51])
    let cink = if lit and gloss: glossTint(color(135, 149, 175))
               elif lit or modernGlass(): accentText()
               elif gloss: white elif glassLook(): th.text else: th.light
    text(cr.x + (cw - textWidth(count, cst)) div 2, cr.y + (ch - lineHeight(cst)) div 2, count, cink, cst)
    endX -= cw + dp(8)
  if meter == meter:
    let mw = dp(76)
    drawMeter(rect(endX - mw, r.y + r.h div 2 - dp(3), mw, dp(6)), meter, meterColor, id + 9)
    endX -= mw + dp(10)
  let room = endX - x
  if detail.len > 0:
    let dw = textAtEnd(endX, r.y + (r.h - FontH) div 2, detail, max(dp(30), room div 2),
                       if enabled: link else: th.gray)
    endX -= dw + dp(10)
  let bold = gloss
  if lines > 1:
    if state(id + 6).aux != endX - x:
      var kept = state(id + 6)
      kept.aux = endX - x
      state(id + 6) = kept
      ui.redraw = true
    proc wrapped(s: string; x, y0, w, n: int; c: Color; bold: bool) =
      let l = wrapLinesKept(s, w, bold)
      for k in 0 ..< min(n, l[].len):
        # (more than there is room for: the last line cut short)
        if k == n - 1 and k < l[].high: textEllipsized(x, y0 + k * FontH, l[][k] & " " & l[][k + 1], w, c, bold)
        else: textEllipsized(x, y0 + k * FontH, l[][k], w, c, bold)
    let all = (said + (if two: saidUnder else: 0)) * FontH + (if two: dp(2) else: 0)
    let y0 = r.y + (r.h - all) div 2
    wrapped(title, x, y0, max(dp(40), endX - x), said, ink, bold)
    if two: wrapped(subtitle, x, y0 + said * FontH + dp(2), max(dp(40), endX - x), saidUnder, sub, false)
  elif two:
    let y0 = r.y + (r.h - 2 * FontH - dp(2)) div 2
    textEllipsized(x, y0, title, endX - x, ink, bold)
    textEllipsized(x, y0 + FontH + dp(2), subtitle, endX - x, sub)
  else:
    textEllipsized(x, r.y + (r.h - FontH) div 2, title, endX - x, ink, bold)
  if hit.focused: focusDots(inset(r, 2))
  if editing and reorder and tableDrag.group == gid and tableDrag.row == rowIx and ui.mouseDown:
    # (held by its grip: dimmed where it was, a line where it will go, itself by the finger)
    fill(r, withAlpha(th.window, 150))
    let g = tableGroups[^1].r
    let n = max(1, tableGroups[^1].rowsBefore)
    let b = clamp((ui.my - g.y) div max(1, r.h), 0, n - 1)
    let ly = g.y + (if b > rowIx: b + 1 else: b) * r.h
    dropLine(g.x + dp(8), ly, g.w - dp(16))
    noteEdgeDrag()
    let was = layer()
    setLayer(LayerPopup)
    let lr = rect(r.x, clamp(ui.my - r.h div 2, g.y - r.h div 2, g.y + g.h - r.h div 2), r.w, r.h)
    if glassFx(): glassSurface(lr, tableRadius(), th.field, 8, material = true)
    else:
      softShadow(lr, tableRadius(), 6)
      roundRect(lr, tableRadius(), th.field)
    text(lr.x + pad + dd + dp(10), lr.y + (lr.h - FontH) div 2, ellipsizeKept(title, lr.w - 2 * pad - dd - dp(54))[],
         th.fieldText, gloss)
    setLayer(was)
    wakeIn(16)
  if accessOn:
    if editing and enabled:
      accessNode(arButton, (if est.aux == 1: "Delete " else: "Remove ") & title, id = id + (if est.aux == 1: 4 else: 3),
                 r = if est.aux == 1: delR else: minusR)
    accessNode(if accessory == taChevron: arButton else: arListItem, title,
               value = (if count.len > 0 and detail.len > 0: detail & ", " & count else: detail & count), id = id,
               r = r, states = offIf(enabled) + (if accessory == taCheck or selected: {asSelected} else: {}))
    if accessory == taInfo: accessNode(arButton, "More about " & title, id = id + 1, r = ir)
  ui.lastId = id
  ui.lastRect = r
  if editing and enabled:
    # (0.99.43: a screen reader offers Delete, and Move up and Move down where the rows are moved
    # -- no grip dragged)
    let k = if reorder: accessActions(["Delete", "Move up", "Move down"]) else: accessActions(["Delete"])
    let n = if tableGroups.len > 0: max(1, tableGroups[^1].rowsBefore) else: 1
    case k
    of 0: result.deleted = true
    of 1: (if rowIx > 0: tableMoves = (ui.frameNo, gid, rowIx, rowIx - 1))
    of 2: (if rowIx < n - 1: tableMoves = (ui.frameNo, gid, rowIx, rowIx + 1))
    else: discard

proc tableRow*(title: string; detail = ""; accessory = taNone; glyph = ""; subtitle = "";
               enabled = true; key = ""; picture: Bitmap = nil; tint = Color();
               selected = false; count = ""; meter = NaN; meterColor = Color(); lines = 1): TableHit =
  ## A row of a `tableGroup`: an icon (`glyph`, an icon font's -- Gloss and Glass draw it white
  ## on a rounded tile, gray or `tint`) or a `picture` (a cover, a face: square, its corners
  ## rounded), its `title`, a gray
  ## `subtitle` under it, a `detail` at its end (Gloss: in its blue-gray, as values were
  ## written), and an `accessory` -- a chevron (it leads to another page), a check mark (the
  ## one chosen) or an info button. A click, a tap, Enter or Space: `clicked`; the info
  ## button: `info`. `key`: its own id (rows of the same title). `selected`: the row whose
  ## page is shown beside the list (a tablet's): drawn chosen -- Gloss's blue. `count`: a
  ## number in a capsule before the end ("3" unread; Gloss: iOS 6's slate gray, white on it).
  ## A right click or a finger held on it: `menu` -- the app shows what can be done to it (an
  ## `actionSheet`). `meter` (0.99.32): a thin bar that full (0..1) before its end, gliding to it
  ## (`meterBar`), in `meterColor` -- a drive's room used. (0.99.51) `lines`: the title and the subtitle go on
  ## in as many lines at most, the row as tall as they need (1: cut short with "..."). All three texts come in
  ## the interface's language where the app's words have them (`setUiLanguage`, `tr`), as a `tableButton`'s:
  ## what your app has no words for -- a name, a date -- stays as it is.
  # (each given on as it is without a language: a word copied a frame is an allocation a frame)
  if translating():
    rowOf(title, tr(title), tr(detail), tr(subtitle), glyph, key, count, accessory, enabled, picture, tint, selected,
          meter, meterColor, lines)
  else:
    rowOf(title, title, detail, subtitle, glyph, key, count, accessory, enabled, picture, tint, selected, meter,
          meterColor, lines)

proc swipeEdited(title, detail, glyph, key: string; hit: var SwipeHit): bool =
  if tableGroups.len == 0 or not tableGroups[^1].editing: return false
  let t = rowOf(title, title, "", detail, glyph, "swipe:" & (if key.len > 0: key else: title), "", taNone, true,
                nil, Color(), false, NaN, Color(), 1)
  hit.clicked = t.clicked
  hit.deleted = t.deleted
  true

proc checkRow*(title: string; v: var bool; detail = ""; subtitle = ""; accessory = taNone;
               flagged = false; detailColor = Color(); enabled = true; key = ""): TableHit =
  ## A row of a `tableGroup` with a round check at its start -- a to-do, a reminder: a tap on the
  ## check ticks it or not (`toggled`; Space with the focus), a tap on the rest of the row is
  ## `clicked` (Enter) -- its page. Ticked, its title is gray. `detail` at its end (a due date;
  ## `detailColor`: red when it is late), `subtitle` under the title, `flagged`: an orange flag
  ## before the end, `accessory` as `tableRow`'s. Gloss: the check a shining blue disc with a
  ## white tick, an empty ring before; Glass in the highlight; Classic 3.1's round
  ## check. In edit mode (`editTableGroup`) the row is edited as `tableRow`'s are: its minus in
  ## place of the check, its grip at its end (`deleted`, `tableMoved`). What it says is the user's own: it is
  ## not translated.
  if tableGroups.len > 0 and tableGroups[^1].editing:
    return rowOf(title, title, detail, subtitle, "", "check:" & (if key.len > 0: key else: title), "", taNone, enabled,
                 nil, Color(), false, NaN, Color(), 1)
  let two = subtitle.len > 0
  let r = place(0, tableRowH(two), fill = true)
  let gid = if tableGroups.len > 0: tableGroups[^1].id else: Id(0)
  let id = Id(mixId(uint32(gid), (if key.len > 0: fnv(key, static(fnv("checkrow:"))) else: fnv(title, static(fnv("checkrow:"))))))
  let pad = tableRowPad()
  let d = if fingers(): dp(24) else: max(dp(18), FontH + dp(2))
  let cr = rect(r.x + pad, r.y + (r.h - d) div 2, d, d)
  let ch = interact(id + 1, inset(cr, -dp(8)), focusable = false, enabled = enabled)
  var hit = interact(id, r, enabled = enabled, whole = true)
  if enabled:
    if hit.focused and canInput():
      ui.takesEnter = true
      if keyHit(KeyEnter): hit.clicked = true
      if keyHit(KeySpace): result.toggled = true
    if ch.clicked: result.toggled = true
  if result.toggled: v = not v
  result.clicked = hit.clicked and not ch.clicked
  let (_, _, ink0, sub, link) = rowFrame(r, hit.down and not ch.down)
  let gloss = glossLook()
  let pressed = hit.down and not ch.down and gloss
  let cx = float(cr.x) + float(d) / 2
  let cy = float(cr.y) + float(d) / 2
  let rad = float(d) / 2
  if v:
    let base = if gloss: glossTint(color(36, 112, 216)) else: accentColor()
    if gloss:
      disc(cx, cy + 1, rad, withAlpha(black, 50))
      discShaded(cx, cy, rad, mixColor(base, white, 0.35), mixColor(base, black, 0.1))
    elif glassLook(): disc(cx, cy, rad, base)
    else:
      disc(cx, cy, rad, th.edge)
      disc(cx, cy, rad - 1, th.field)
    let k = float(d) * 0.22
    let w = max(1.8, float(dp(2)) + 0.2)
    let c = if gloss or glassLook(): white else: th.fieldText
    unmirrored(rect(int(cx - rad), int(cy - rad), d, d)):
      thickLine(cx - k * 1.1, cy, cx - k * 0.25, cy + k * 0.9, w, c)
      thickLine(cx - k * 0.25, cy + k * 0.9, cx + k * 1.2, cy - k * 0.9, w, c)
  else:
    let ring0 = if gloss: color(170, 170, 170) elif glassLook(): mixColor(th.field, th.fieldText, 0.35)
                else: th.edge                    # (0.99.47: `frame` is black in a dark scheme too)
    ring(cx, cy, rad - 0.75, max(1.2, float(dp(1)) + 0.3), if ch.down: accentColor() else: ring0)
    if gloss: glossTopShade(cr, rad, [30])
  var x = cr.x + d + dp(10)
  var endX = r.x + r.w - pad
  if accessory == taChevron:
    rowChevron(endX - dp(4), r.y + r.h div 2, if pressed: white elif gloss: color(123, 123, 123) else: th.gray)
    endX -= dp(if gloss: 20 else: 18)
  if flagged:
    let fw = dp(10)
    let fh = dp(12)
    let fx = endX - fw
    let fy = r.y + (r.h - fh) div 2
    let fc = color(255, 149, 0)
    fill(rect(fx, fy, max(1, dp(1)), fh), fc)
    polygon([(float(fx + 1), float(fy)), (float(fx + fw), float(fy) + float(fh) * 0.25),
             (float(fx + 1), float(fy) + float(fh) * 0.55)], fc)
    endX -= fw + dp(8)
  if detail.len > 0:
    let dw = textAtEnd(endX, r.y + (r.h - FontH) div 2, detail, max(dp(30), (endX - x) div 2),
                       if pressed: white elif detailColor.a != 0: detailColor else: link)
    endX -= dw + dp(10)
  let ink = if not enabled or v: th.gray elif pressed: white else: ink0
  let bold = gloss and not v
  if two:
    let y0 = r.y + (r.h - 2 * FontH - dp(2)) div 2
    textEllipsized(x, y0, title, endX - x, ink, bold)
    textEllipsized(x, y0 + FontH + dp(2), subtitle, endX - x, if pressed: white else: sub)
  else:
    textEllipsized(x, r.y + (r.h - FontH) div 2, title, endX - x, ink, bold)
  if hit.focused: focusDots(inset(r, 2))
  if accessOn:
    accessNode(arCheckBox, title, value = detail, id = id, r = r,
               states = offIf(enabled) + (if v: {asChecked} else: {}),
               help = "Space ticks it; Enter opens it")
  ui.lastId = id
  ui.lastRect = r

proc tableSwitch*(title: string; v: var bool; glyph = ""; subtitle = ""; enabled = true;
                  tint = Color()): bool {.discardable.} =
  ## A row of a `tableGroup` with a switch at its end (Wi-Fi, Airplane Mode): a click or a tap
  ## on the row or the switch flips it, Space too. True when `v` changed. (0.99.59) Words too long for
  ## the row go on in a second line and a third, the row as tall as they need: none under the switch.
  let two = subtitle.len > 0
  let pad = tableRowPad()
  let gid = if tableGroups.len > 0: tableGroups[^1].id else: Id(0)
  let id = Id(mixId(uint32(gid), fnv(title, static(fnv("tableswitch:")))))
  let bold = glossLook()
  # (the words' room is known once the row is drawn, its icon's too: last frame's, the first about)
  const most = 3
  let wide = (let kept = state(id + 6).aux;
              if kept > 0: kept else: available() - 2 * pad - switchSize()[0] - dp(10) - (if glyph.len > 0: dp(42) else: 0))
  let fits = labelWidth(title, bold) <= wide
  var said = 1
  if not fits: said = clamp(wrapLinesKept(splitMnemonic(title).text, max(dp(40), wide), bold)[].len, 1, most)
  let underFits = not two or textWidth(subtitle) <= wide
  let under = if not two: 0 elif underFits: 1 else: clamp(wrapLinesKept(subtitle, max(dp(40), wide))[].len, 1, most)
  var h = tableRowH(two)
  if said + under > 1 + ord(two): h = max(h, (said + under) * FontH + (if two: dp(2) else: 0) + dp(14))
  let r = place(0, h, fill = true)
  var hit = interact(id, r, enabled = enabled, holdToo = true)
  if enabled:
    spaceKey(id, hit)
    if mnemonicHit(title): hit.clicked = true
  let (_, _, ink0, sub, link) = rowFrame(r, false)
  let ink = if enabled: ink0 else: th.gray
  let (sw, sh) = switchSize()
  let track = rect(r.x + r.w - pad - sw, r.y + (r.h - sh) div 2, sw, sh)
  result = switchAt(id, track, v, hit, enabled)
  var x = r.x + pad
  if glyph.len > 0: rowGlyph(r, x, glyph, tint, false, ink)
  discard link
  let room = track.x - dp(10) - x
  if state(id + 6).aux != room:
    var kept = state(id + 6)
    kept.aux = room
    state(id + 6) = kept
    ui.redraw = true
  template wrapped(s: string; top, n: int; c: Color; bold: bool) =
    let l = wrapLinesKept(s, max(dp(40), room), bold)
    for k in 0 ..< min(n, l[].len):
      # (more than there is room for: the last line cut short)
      if k == n - 1 and k < l[].high: textEllipsized(x, top + k * FontH, l[][k] & " " & l[][k + 1], room, c, bold)
      else: textEllipsized(x, top + k * FontH, l[][k], room, c, bold)
  let y0 = r.y + (r.h - (said + under) * FontH - (if two: dp(2) else: 0)) div 2
  if fits: drawLabel(x, y0, title, ink, bold)
  else: wrapped(splitMnemonic(title).text, y0, said, ink, bold)
  if two and underFits: textEllipsized(x, y0 + said * FontH + dp(2), subtitle, room, sub)
  elif two: wrapped(subtitle, y0 + said * FontH + dp(2), under, sub, false)
  if hit.focused: focusDots(inset(r, 2))
  if accessOn:
    accessNode(arCheckBox, title, id = id, r = r, states = offIf(enabled) + (if v: {asChecked} else: {}))
  ui.lastId = id
  ui.lastRect = r

proc tableButton*(title: string; destructive = false; enabled = true): bool =
  ## A row of a `tableGroup` that does something at once (Sign Out, Reset): its title in the
  ## middle -- red when `destructive`. True when clicked.
  let r = place(0, tableRowH(false), fill = true)
  let gid = if tableGroups.len > 0: tableGroups[^1].id else: Id(0)
  let id = Id(mixId(uint32(gid), fnv(title, static(fnv("tablebutton:")))))
  var hit = interact(id, r, enabled = enabled, holdToo = true)
  if enabled:
    spaceKey(id, hit)
    if hit.focused:
      ui.takesEnter = true
      if keyHit(KeyEnter): hit.clicked = true
    if mnemonicHit(title): hit.clicked = true
  let (_, _, ink0, _, _) = rowFrame(r, hit.down)
  let gloss = glossLook()
  let ink = if not enabled: th.gray
            elif hit.down and (gloss or modernGlass() or not glassLook()): ink0
            elif destructive: badColor()
            elif gloss: ink0
            elif glassLook(): accentText()
            else: ink0
  let lw = labelWidth(title, gloss)
  drawLabel(r.x + (r.w - lw) div 2, r.y + (r.h - FontH) div 2, title, ink, gloss)
  if hit.focused: focusDots(inset(r, 2))
  if accessOn: accessNode(arButton, title, id = id, r = r, states = offIf(enabled))
  ui.lastId = id
  ui.lastRect = r
  hit.clicked

# ---- settings rows ------------------------------------------------------------------------------

type SettingCell = tuple[r, ctl: Rect; textW: int; hit: Hit; link: Color; lit: bool]

proc settingRow(title, detail: string; controlW: int; stack: var bool; ctlH = -1;
                pid = Id(0); enabled = true): SettingCell =
  ## The cell of a settings row: the title and its detail at the left, the
  ## control at the right (or under them, when the row is narrow). In a `tableGroup`: a row of
  ## it, as a phone's settings are -- the title bold in Gloss, the line between the rows, its
  ## detail gray under the title; `pid`: the row is pressed as one (it leads somewhere), its
  ## face lit while it is down.
  let inGroup = tableGroups.len > 0
  let ch = if ctlH < 0: CtrlH else: ctlH
  let pad = if not inGroup: dp(8) elif fingers(): dp(if modernGlass(): 16 else: 12) else: dp(10)
  let w = available()
  stack = controlW > w * 11 div 20
  let textW = if stack: w - 2 * pad else: w - controlW - 3 * pad
  let st = style(size = 0.9)
  # (0.99.16: its detail's lines read where they are kept -- copied every frame before)
  template linesOf(): ptr seq[string] =
    if translating(): wrapLinesKept(tr(detail), textW) else: wrapLinesKept(detail, textW)
  let nLines = if detail.len > 0: linesOf()[].len else: 0
  let textH = FontH + nLines * lineHeight(st) + (if inGroup and nLines > 0: dp(2) else: 0)
  let minH = if inGroup: tableRowH(nLines > 0) elif fingers(): dp(52) else: dp(36)
  let airy = stack and inGroup and modernGlass() and fingers()     # (0.99.46: iOS's rows, more air in them)
  let h = if airy: textH + ch + dp(34) elif stack: textH + ch + dp(20) else: max(minH, max(textH, ch) + dp(14))
  let r = place(0, h, fill = true)
  ui.lastRect = r
  if pid != Id(0):
    result.hit = interact(pid, r, enabled = enabled)
    if enabled:
      spaceKey(pid, result.hit)
      if result.hit.focused:
        ui.takesEnter = true
        if keyHit(KeyEnter): result.hit.clicked = true
      if mnemonicHit(title): result.hit.clicked = true
  var ink = th.text
  var sub = th.gray
  result.link = th.gray
  if inGroup:
    let pressed = pid != Id(0) and result.hit.down
    let f = rowFrame(r, pressed)
    ink = f.ink
    sub = f.sub
    result.link = f.link
    result.lit = pressed and glossLook()
  else:
    # (0.99.62: the line under a title read where the scheme's gray, which is for what cannot be used, was 2.5 to 1)
    sub = rowMuted(ink, sub, th.window)
    result.link = rowMuted(ink, result.link, th.window)
  if not enabled:
    ink = th.gray
    sub = th.gray
  var y = if airy: r.y + dp(14) elif stack: r.y + dp(6) else: r.y + (r.h - textH) div 2
  drawLabel(r.x + pad, y, title, ink, inGroup and glossLook())
  if accessOn:
    accessLabelFor(title)
    if detail.len > 0: accessNode(arLabel, tr(detail), id = 0, r = rect(r.x, y + FontH, textW, h - FontH))
  y += FontH + (if inGroup: dp(2) else: 0)
  if nLines > 0:
    let lines = linesOf()          # (asked again: a text wrapped meanwhile may have taken its room)
    for line in lines[]:
      text(r.x + pad, y, line, sub, st)
      y += lineHeight(st)
  result.r = r
  result.textW = textW
  result.ctl = if stack: rect(r.x + pad, r.y + r.h - ch - dp(8), r.w - 2 * pad, ch)
               else: rect(r.x + r.w - controlW - pad, r.y + (r.h - ch) div 2, controlW, ch)

proc settingCopy(kind, title: string; v: int): ptr int =
  ## (0.99.42) The number a setting row's control is bound to, kept for its title from frame to
  ## frame: a row's caller most often hands a copy made in the frame (`var lk = ord(uiLook)`),
  ## and its place gave the control its id -- not the same each frame in a sanitizer's build.
  var kept {.global.}: Table[Hash, ref int]
  let k = hash(kind) !& hash(title) !& Hash(idScope())
  var r = kept.getOrDefault(k)
  if r == nil:
    r = new int
    kept[k] = r
  r[] = v
  addr r[]

proc settingToggle*(title: string; v: var bool; detail = "";
                    enabled = true): bool {.discardable.} =
  ## A settings row: a title, a line or two of detail, and a switch at the
  ## right; a click anywhere on the row flips it. True when it changed. In a `tableGroup`: a
  ## row of it, as a phone's settings have them (`tableSwitch`, with the detail under the
  ## title). The row is known by its title, so `v` may be a local filled from the app's settings
  ## every frame.
  var stack = false
  let (sw, sh) = switchSize()
  let c = settingRow(title, detail, sw, stack, ctlH = sh, enabled = enabled)
  let r = c.r
  # (known by its title, as `settingCombo`: the same row from frame to frame when `v` is a local
  # filled from the app's settings each frame)
  let id = idOfLabel("settingtoggle:", title)
  var hit = interact(id, r, enabled = enabled, holdToo = true)
  if enabled:
    spaceKey(id, hit)
    if mnemonicHit(title): hit.clicked = true
  let track = rect(c.ctl.x + c.ctl.w - sw, r.y + (r.h - sh) div 2, sw, sh)
  result = switchAt(id, track, v, hit, enabled)
  if hit.focused: focusDots(inset(r, 2))
  if accessOn:
    accessNode(arCheckBox, title, id = id, r = r,
               states = accessStates(enabled) + (if v: {asChecked} else: {}), help = tr(detail))
  ui.lastId = id
  ui.lastRect = r

proc settingChoice*(title: string; options: openArray[string]; v: var int;
                    detail = ""; enabled = true): bool {.discardable.} =
  ## A settings row with a choice of a few (segmented buttons), under the
  ## title when the row is narrow.
  # (0.99.51: as wide as `segmented` is by itself: with a sum of its own, less, the longest choice touched both
  # ends of its segment in the Lumen look -- "In the browser" in Jamra)
  let widths = segmentedWidth(options)
  var stack = false
  let c = settingRow(title, detail, widths, stack, enabled = enabled)
  pushFrame(rect(c.ctl.x, c.ctl.y, c.ctl.w, 0))
  let n = settingCopy("choice", title, v)
  result = segmented(options, n[], w = (if stack: c.ctl.w else: widths), enabled = enabled)
  if result: v = n[]
  discard popFrame()
  ui.lastRect = c.r

proc choiceParts(s: string): tuple[name, more: string] =
  ## ("Classic (Windows 3.1)": "Classic" and "Windows 3.1" -- a choice's name, and what it is)
  let t = tr(s)
  let k = strutils.find(t, " (")
  if k > 0 and strutils.endsWith(t, ")") and k + 2 < t.len - 1:
    (t[0 ..< k], capitalize(t[k + 2 .. ^2]))
  else: (t, "")

proc choiceNameInto(into: var string; s: string) =
  ## (`choiceParts(s).name` written into `into`: nothing made for a choice with no translation,
  ## 0.99.16 -- a settings row's chosen one, every frame)
  if translating():
    into = choiceParts(s).name
    return
  into.setLen(0)
  let k = strutils.find(s, " (")
  if k > 0 and strutils.endsWith(s, ")") and k + 2 < s.len - 1:
    for i in 0 ..< k: into.add s[i]
  else: into.add s

var
  choiceFor: Id     # (the settings row whose choices are open: a page of them)
  choiceSince: int  # (the frame it opened in)
  choiceDrawn: int  # (... the frame it was drawn in last: a row gone, its page closed)
  choicePicked: tuple[id: Id; v: int] = (Id(0), -1)
    # (one chosen on a page drawn after its dialog: taken by its row the next frame)

proc choicePage(id: Id; title, detail: string; options: openArray[string]; v: var int;
                enabled: bool): bool =
  ## (a row's choices, as a phone's settings showed them: a page -- or a dialog -- of rows, a
  ## check by the chosen one; a tap chooses, Close goes back)
  var open = true
  choiceDrawn = ui.frameNo
  if beginDialog(open, title, 380):
    try:
      tableGroup("", detail):
        for i, o in options:
          let (name, more) = choiceParts(o)
          let hit = tableRow(name, subtitle = more, accessory = (if i == v: taCheck else: taNone),
                             key = $i & ":" & o, enabled = enabled)
          # (the chosen one brought into sight as the page opens: a long list's)
          if i == v and ui.frameNo - choiceSince <= 2: bringIntoSight(ui.lastRect)
          if hit.clicked and i != v:
            v = i
            result = true
    finally:
      endDialog()
  if not open: choiceFor = Id(0)

proc choiceLater(id: Id; title, detail: string; options: openArray[string]; v: int; enabled: bool) =
  ## (a row in a dialog -- an app's Appearance --: its page drawn as that dialog ends, over it,
  ## not under the rows after this one. Apart from `settingCombo`: the closure's room was made
  ## at every row's start, 0.99.16)
  let opts = @options
  afterDialog(proc () =
    var w = v
    if choicePage(id, title, detail, opts, w, enabled):
      choicePicked = (id, w)
      ui.redraw = true)

proc settingCombo*(title: string; options: openArray[string]; v: var int;
                   detail = ""; enabled = true): bool {.discardable.} =
  ## A settings row with a drop-down list at the right (a choice of many). In a `tableGroup`: a
  ## row of it with the chosen one at its end and a chevron, as a phone's settings have them --
  ## a tap shows the choices on a page of their own (a dialog where dialogs are windows), a check
  ## by the chosen one; "Name (what it is)" is shown as the name, what it is under it.
  if tableGroups.len > 0:
    let id = idOfLabel("settingcombo:", title)
    var value {.global.}: string
    if v >= 0 and v < options.len: choiceNameInto(value, options[v]) else: value.setLen(0)
    let chevW = dp(if glossLook(): 20 else: 18)
    let vw = min(textWidth(value) + dp(8), available() * 2 div 5)
    var stack = false
    let c = settingRow(title, detail, chevW + vw, stack, ctlH = FontH, pid = id, enabled = enabled)
    let r = c.r
    let pad = tableRowPad()
    let endX = r.x + r.w - pad
    rowChevron(endX - dp(4), r.y + r.h div 2,
               if c.lit: white elif glossLook(): color(123, 123, 123) else: th.gray)
    discard textAtEnd(endX - chevW, r.y + (r.h - FontH) div 2, value, vw - dp(4),
                      if not enabled: th.gray else: c.link)
    # (its page left open while the row was not drawn -- another look, another page --: closed)
    if choiceFor == id and ui.frameNo - choiceDrawn > 1: choiceFor = Id(0)
    if enabled and choiceFor != id and (c.hit.clicked or accessPressed == id):
      choiceFor = id
      choiceSince = ui.frameNo
    if c.hit.focused: focusDots(inset(r, 2))
    if accessOn:
      accessNode(arComboBox, title, value = (if v >= 0 and v < options.len: tr(options[v]) else: ""),
                 id = id, r = r, states = accessStates(enabled) + {asExpandable} +
                                         (if choiceFor == id: {asExpanded} else: {}))
    if choicePicked.id == id:
      if choicePicked.v != v and choicePicked.v >= 0 and choicePicked.v < options.len:
        v = choicePicked.v
        result = true
      choicePicked = (Id(0), -1)
    if choiceFor == id:
      if ui.curDialog == 0: result = choicePage(id, title, detail, options, v, enabled) or result
      else: choiceLater(id, title, detail, options, v, enabled)
    ui.lastId = id
    ui.lastRect = r
    return
  var widest = 0
  for o in options: widest = max(widest, labelWidth(o))
  # (0.99.46: in Lumen its words are 12 in and its chevron takes 38)
  let cw = widest + (if lumenLook(): dp(54) else: SbW + dp(20))
  var stack = false
  let c = settingRow(title, detail, cw, stack, enabled = enabled)
  pushFrame(rect(c.ctl.x, c.ctl.y, c.ctl.w, 0))
  let n = settingCopy("combo", title, v)
  result = combo(options, n[], w = (if stack: c.ctl.w else: cw), enabled = enabled)
  if result: v = n[]
  discard popFrame()
  ui.lastRect = c.r

var rowTyped: tuple[id: Id; was, frame: int; begun: bool]   # (the slider row whose value is being typed)

proc rowValueTyped(id: Id; v: var int; lo, hi: int; r: Rect; enabled: bool): bool =
  ## (0.99.52: a slider row's value, drawn at `r` -- a press on it: typed. While it is, a number field there:
  ## true when it changed `v`)
  if rowTyped.id != id or rowTyped.frame < ui.frameNo - 1:
    let hit = interact(id, r, enabled = enabled, focusable = false)
    if hit.hover: ui.cursor = curIBeam
    if hit.clicked:
      rowTyped = (id, v, ui.frameNo, false)
      ui.redraw = true
    return
  rowTyped.frame = ui.frameNo
  let h = max(r.h, EditH)
  pushFrame(rect(r.x, r.y + (r.h - h) div 2, r.w, 0))
  result = typeNumber(id + 1, v, r.w, lo, hi, start = not rowTyped.begun)
  let done = entered()
  discard popFrame()
  rowTyped.begun = true
  let mine = ui.focus == id + 32
  if mine and ui.key == KeyEsc and not ui.keyUsed:
    result = result or v != rowTyped.was
    v = rowTyped.was
  elif mine and not done: return
  # (over: Enter took the number -- not a default button's --, Esc left it, or a press went elsewhere)
  if mine:
    ui.keyUsed = true
    ui.focus = 0
  rowTyped.id = 0
  ui.redraw = true

proc typesRowValue(id: Id): bool = rowTyped.id == id and rowTyped.frame >= ui.frameNo - 1

proc settingSlider*(title: string; v: var int; lo, hi: int; detail = "";
                    suffix = ""; enabled = true; usual = low(int)): bool {.discardable.} =
  ## A settings row with a slider and its value ("120%"). (0.99.52) A press on the value types it -- Enter
  ## or a press elsewhere takes it, Esc leaves it as it was --; `usual`: what two quick presses on the
  ## slider bring back.
  var stack = false
  let vid = idOfLabel("slidervalue:", title)
  let vw = textWidth($hi & suffix) + dp(8)
  if modernGlass() and fingers() and tableGroups.len > 0:
    # (0.99.46, as iOS's: the title and its value, gray, in one line, the bar under them from side to
    # side)
    let c = settingRow(title, detail, layoutWidth(), stack, ctlH = dp(28), enabled = enabled)
    let n = settingCopy("slider", title, v)
    pushFrame(rect(c.ctl.x, c.ctl.y, c.ctl.w, 0))
    result = slider(n[], lo, hi, w = c.ctl.w, ticks = 0, enabled = enabled, usual = usual)
    discard popFrame()
    if result: v = n[]
    let t = keptText(makeId(fnv(v, fnv(suffix, fnv(title, static(fnv("settingvalue:")))))), $v & suffix)
    let ty = c.r.y + dp(14)
    let tw = max(textWidth(t), textWidth($hi & suffix))
    if not typesRowValue(vid): text(c.ctl.x + c.ctl.w - textWidth(t), ty, t, secondaryText())
    if rowValueTyped(vid, v, lo, hi, rect(c.ctl.x + c.ctl.w - tw, ty, tw, FontH), enabled): result = true
    ui.lastRect = c.r
    return
  let c = settingRow(title, detail, dp(200) + vw, stack, enabled = enabled)
  pushFrame(rect(c.ctl.x, c.ctl.y, c.ctl.w, 0))
  row:
    let n = settingCopy("slider", title, v)
    result = slider(n[], lo, hi, w = c.ctl.w - vw - Gap, ticks = 0, enabled = enabled, usual = usual)
    if result: v = n[]
    var at: Rect
    if typesRowValue(vid): at = place(vw, EditH)
    else:
      label $v & suffix
      at = ui.lastRect
    if rowValueTyped(vid, v, lo, hi, rect(at.x, at.y, vw, at.h), enabled): result = true
  discard popFrame()
  ui.lastRect = c.r

proc settingButtons*(title: string; buttons: openArray[string]; detail = "";
                     enabled = true; chosen = 0): int =
  ## A settings row with buttons (`["Smaller", "Normal", "Larger"]`);
  ## which was clicked (1-based), 0 if none. (0.99.38) `chosen`: the one in force (1-based; 0:
  ## none), in the accent's colours -- a preset of text sizes shows which is on (Jamra's).
  var widths = 0
  for b in buttons: widths += max(dp(56), labelWidth(b) + dp(20)) + Gap
  var stack = false
  let c = settingRow(title, detail, widths, stack, enabled = enabled)
  pushFrame(rect(c.ctl.x, c.ctl.y, c.ctl.w, 0))
  row:
    if not stack: spring()
    for i, b in buttons:
      if button(b, enabled = enabled, w = max(dp(56), labelWidth(b) + dp(20)), accent = i + 1 == chosen):
        result = i + 1
  discard popFrame()
  ui.lastRect = c.r

proc settingLink*(title: string; detail = ""; glyph = nfChevronRight;
                  enabled = true): bool =
  ## A settings row that leads somewhere (another page, a dialog): true
  ## when clicked. In a `tableGroup`: a row of it with a chevron, lit while it is pressed.
  var stack = false
  let gw = textWidth(glyph) + dp(8)
  let id = idOfLabel("settinglink:", title)
  let c = settingRow(title, detail, gw, stack, ctlH = FontH, pid = id, enabled = enabled)
  let r = c.r
  if tableGroups.len > 0 and glyph == nfChevronRight:
    let pad = tableRowPad()
    rowChevron(r.x + r.w - pad - dp(4), r.y + r.h div 2,
               if c.lit: white elif glossLook(): color(123, 123, 123) else: th.gray)
  else:
    text(c.ctl.x + c.ctl.w - gw, r.y + (r.h - FontH) div 2, (if glyph == nfChevronRight: inWay(glyph) else: glyph), if c.lit: white else: secondaryText())
  if c.hit.focused: focusDots(inset(r, 2))
  if accessOn:
    accessNode(arButton, title, id = id, r = r, states = accessStates(enabled), help = tr(detail))
  ui.lastId = id
  ui.lastRect = r
  c.hit.clicked

var stepKeep: Table[string, int]   # (the steppers' segments: none chosen)

proc stepRow(title, value: string; enabled = true): int =
  ## (a settings row with its value and a stepper at its end, - and +, as a phone's: -1 or 1
  ## when one is pressed)
  let sw = if fingers(): dp(94) else: dp(64)
  let sh = if fingers(): min(CtrlH, dp(30)) else: CtrlH
  let vw = textWidth(value) + dp(12)
  var stack = false
  let c = settingRow(title, "", sw + vw, stack, ctlH = sh, enabled = enabled)
  discard stepKeep.hasKeyOrPut(title, -1)
  stepKeep[title] = -1
  text(c.ctl.x + c.ctl.w - sw - vw + dp(4), c.r.y + (c.r.h - FontH) div 2, value,
       if enabled: c.link else: th.gray)
  let was = ui.m.ctrlH
  ui.m.ctrlH = sh
  pushFrame(rect(c.ctl.x + c.ctl.w - sw, c.ctl.y, sw, 0))
  if segmented(["−", "+"], stepKeep[title], w = sw, enabled = enabled):
    result = if stepKeep[title] == 0: -1 else: 1
  discard popFrame()
  ui.m.ctrlH = was
  stepKeep[title] = -1
  ui.lastRect = c.r

var
  fontFileOpen = false
  fontFilePath = ""
  fontFileError = ""
  fontListOpen = false                  # (the fonts installed on the system, to choose one)
  fontListFilter = ""
  fontListSel = 0

proc extractFilenameOf(p: string): string =
  var i = p.len - 1
  while i >= 0 and p[i] notin {'/', '\\'}: dec i
  p[i + 1 .. ^1]

proc fontLabelOf(path: string): string =
  ## (a font the user chose, as the settings name it: its family when it is one installed, else
  ## its file's name)
  for f in installedFonts():
    if f.path == path: return f.family
  path.extractFilenameOf

proc appearanceRows(): bool

proc appearanceSettings*(): bool {.discardable.} =
  ## Settings rows for how every app looks: the color scheme, the look of the controls
  ## (`uiLook`: Classic, Glass or Gloss), the size of
  ## everything, the size of the text, the size of controls (for a mouse
  ## or fingers), the window's frame (on desktops: the system's or Windows
  ## 3.1's), the title bars' buttons (`captionButtons`) and the font. In an
  ## Android or iOS app only the look, its colors, the sizes and the font. With touch sizes in
  ## Glass or Gloss: in groups, as a phone's settings are -- a choice a row with a
  ## chevron and a page of its own, the sizes with - and +. True
  ## when something changed (store them with
  ## `storeAppearance`; `app`'s `look` keeps them by itself).
  result = appearanceRows()
  if result: noteLookChanged()

const phoneSystem = androidApp or defined(ios)
  ## (an Android or iOS app: Appearance has what matters on a phone or a tablet -- the look, its
  ## colors, the sizes, the font --, not a desktop's frame, title bar buttons, drawing, icons)

proc appearanceRows(): bool =
  # (with touch sizes in Glass or Gloss: the rows in groups, as a phone's settings --
  # not when the app has put them in a group of its own)
  let framed = fingers() and glassLook() and tableGroups.len == 0
  template framedGroup(header, footer: string; body: untyped) =
    if framed: beginTableGroup(header, footer)
    try:
      body
    finally:
      if framed: endTableGroup()
  var t = max(0, themeIndex())
  # (0.99.16: the page's lists and numbers made again only when they change -- it made 66 strings
  # a frame)
  var names {.global.}: seq[string]
  if names.len != builtinThemes.len:
    names.setLen(0)
    for th in builtinThemes: names.add th.name
  framedGroup("", if framed: "With Light or dark as the system, the look's own colors are dark when the system's are."
            else: ""):
    # (the controls' look, in whatever scheme: Windows 3.1's, or frosted glass)
    var lk = ord(uiLook)
    if settingCombo("Look", ["Classic (Windows 3.1)", "Glass", "Gloss", "Harmony (flat)", "Web", "Lumen (Windows 11)"], lk):
      let was = uiLook
      uiLook = UiLook(lk)
      # (a look picked with a scheme of before, or with another look's own: its own colors with
      # it, light or dark as the scheme was)
      let (wl, wd) = lookSchemes(was)
      if uiLook != lookClassic and (t in [0, 1, 2, 3] or (was != lookClassic and ui.theme in [wl, wd])):
        let dark = t in [2, 3] or ui.theme == wd
        let (l, d) = lookSchemes(uiLook)
        fadeToTheme(if dark: d else: l)
        t = max(0, themeIndex())
      invalidate()
      result = true
    if settingCombo("Color scheme", names, t):
      fadeToTheme(builtinThemes[t].theme)        # (its colors cross-fading in, 0.93)
      systemColors = false
      invalidate()
      result = true
    # (the look's own colors, light or dark as the system is: a phone's way -- a scheme picked
    # turns it off)
    if settingToggle("Light or dark as the system", systemColors,
                     if framed: "" else: "The look's own colors, dark when the system is"):
      invalidate()
      result = true
    if uiLook == lookGlass:
      if settingToggle("Glass effect", glassEffect,
                       if framed: "" else: "The tab bar floating over the page, the buttons and menus of glass"):
        invalidate()
        result = true
      if settingToggle("See-through menus and dialogs", frostedGlass,
                       if framed: "" else: "What is under them shows blurred, as through frosted glass"):
        invalidate()
        result = true
      if glassEffect:
        var tint = int(round(glassTint * 100))
        if settingSlider("Glass: clear to tinted", tint, 0, 100,
                         if framed: "" else: "Clear shows the most of what is under the glass; tinted is easiest to read",
                         suffix = "%"):
          glassTint = tint.float / 100
          invalidate()
          result = true
        if settingToggle("Reduce transparency", glassSolid,
                         if framed: "" else: "The glass solid: nothing shows through bars, menus and buttons"):
          invalidate()
          result = true
  # (the text's size: the system's to begin with -- "System", as iOS shows no number --, then
  # larger or smaller by the user's steps, in percent, 0.95)
  var textNow {.global.}: string
  var scaleNow {.global.}: string
  textNow.setLen(0)
  if textScale() == systemText: textNow.add tr("System")
  else:
    textNow.addInt textScale()
    textNow.add '%'
  scaleNow.setLen(0)
  scaleNow.addInt uiScale()
  scaleNow.add '%' 
  framedGroup("Sizes", ""):
    if framed:
      case stepRow("Size of everything", scaleNow)
      of -1: setUiScale(scaleStep(-1)); result = true
      of 1: setUiScale(scaleStep(1)); result = true
      else: discard
      case stepRow("Size of the text", textNow)
      of -1: setTextScale(textScale() - 10); result = true
      of 1: setTextScale(textScale() + 10); result = true
      else: discard
    else:
      case settingButtons("Size of everything", ["Smaller", "Normal", "Larger"], scaleNow)
      of 1: setUiScale(scaleStep(-1)); result = true
      of 2: setUiScale(100); result = true
      of 3: setUiScale(scaleStep(1)); result = true
      else: discard
    var cs = ord(controlSizes())
    # (on a phone or a tablet too: Glass and Gloss have touch sizes there, and a tablet's user may
    # want the desktop's back)
    if settingCombo("Controls", [if phoneSystem: "Automatic (touch sizes in Glass and Gloss)"
                                 else: "Automatic (touch sizes on phones)",
                                 "Desktop sizes (mouse, pen)", "Touch sizes (fingers)"], cs):
      setControlSizes(ControlSizes(cs))
      result = true
    if framed and (uiScale() != 100 or textScale() != systemText):
      if tableButton("Normal Sizes"):
        setUiScale(100)
        setTextScale(systemText)        # (the system's text size, 0.95)
        result = true
    if not framed:
      case settingButtons("Size of the text", ["A-", "A", "A+"], textNow)
      of 1: setTextScale(textScale() - 10); result = true
      of 2: setTextScale(systemText); result = true       # (as the system's, 0.95)
      of 3: setTextScale(textScale() + 10); result = true
      else: discard
  framedGroup(if framed: "Text" else: "", ""):
    # (the system's own -- the default --, the kit's own in their menu order, then another:
    # one installed on the system, or one from a file)
    var fonts {.global.}: seq[UiFont]
    var fontNames {.global.}: seq[string]
    var fontsFor {.global.}: Hash
    let fk = !$(hash(systemFontName()) !& hash(uiFontPath))
    if fk != fontsFor or fonts.len == 0 or translating():
      fontsFor = fk
      fonts = @[ufSystem]
      fontNames = @[if systemFontName().len > 0: tr("System") & " (" & systemFontName() & ")"
                    else: tr("System")]
      for u in builtinUiFonts:
        fonts.add u
        fontNames.add $u
      fonts.add ufFile
      fontNames.add(if uiFontPath.len > 0: fontLabelOf(uiFontPath) else: "Another Font...")
    var f = max(0, fonts.find(uiFont()))
    if settingCombo("Font", fontNames, f):
      if fonts[f] == ufFile and uiFontPath.len == 0:
        fontListOpen = true                 # (which font: asked first)
      elif fonts[f] == ufFile:
        try:
          loadUiFontFile(uiFontPath)
          result = true
        except CatchableError: fontListOpen = true
      else:
        setUiFont(fonts[f])
        result = true
    if uiFont() == ufSystem and not systemFontRead() and not systemFontOff:
      # (where the system gives no font to read -- a web page --: said, not hidden)
      label("This system's font can't be read here: FreeSans is used.", color = secondaryText())
    case settingButtons("Another font", ["Installed...", "From a File..."],
                        if uiFont() == ufFile: fontLabelOf(uiFontPath) else: "")
    of 1:
      fontListFilter = ""
      fontListOpen = true
    of 2: fontFileOpen = true
    else: discard
    when not androidApp and not defined(ios):
      if pxScale == 1:
        var sharp = if subpixelText(): 0 else: 1
        if settingCombo("Text edges", ["Sharp", "Smooth"], sharp):
          setSubpixelText(sharp == 0)
          result = true
  if not phoneSystem:
    framedGroup(if framed: "This Computer" else: "", ""):
      if canClassicFrame() and userFrameChoice:
        # (the window's frame: the desktop's, or the 3.1 one the app draws --
        # on X11 and Wayland the way back to the 3.1 one, their window
        # managers' menus taking no item of the app's)
        # (0.99.47: or the app's own bar in the title bar's place, `wfUnified`)
        const frames = [wfSystem, wfClassic, wfUnified]
        var fr = max(0, frames.find(windowFrame()))
        let own = if platformName() == "windows": "Windows' own frame"
                  else: "The desktop's own frame"
        let names = [own, "Windows 3.1 frame", "The app's bar as the title bar"]
        if settingCombo("Window", names.toOpenArray(0, if canUnifiedTitleBar(): 2 else: 1), fr):
          chooseWindowFrame(frames[fr])     # (kept for the app's next start)
          result = true
      # (the title bars the toolkit draws: the 3.1 frame's, dialogs', the windows' in the app)
      var cb = ord(captionButtons)
      if settingCombo("Title bar buttons", ["Windows 95 (with close)", "Windows 3.1 (no close)"], cb):
        captionButtons = CaptionButtons(cb)
        invalidate()
        result = true
      var gm = ord(gpuMode())
      if settingCombo("Drawing", ["Automatic (the GPU when there is a real one)", "With the GPU",
                                  "On the CPU"], gm):
        setGpuMode(GpuMode(gm))
        result = true
      if pxScale >= 2:
        var hd = if hdText(): 0 else: 1
        if settingCombo("Pixel icons on HD screens", ["Smooth", "Pixels (as in 1998, magnified)"], hd):
          setHdText(hd == 0)
          result = true
      var ics = ord(iconStyle())
      if settingCombo("Icons", ["Automatic (line icons in dark colors)", "Pixels (as in 1994)",
                                "Line (Nerd Fonts symbols)"], ics):
        setIconStyle(IconStyle(ics))
        result = true
      var smooth = smoothScrolling
      if settingToggle("Smooth scrolling", smooth,
                       "Lists and pages glide; a flicked finger keeps them moving"):
        setSmoothScrolling(smooth)
        result = true
      # (the look's own colors, firmer: what Apple's Increase Contrast asks -- 0.95)
      if settingToggle("More contrast", moreContrast,
                       "Stronger edges round fields and cards; secondary words darker"):
        invalidate()
        result = true
      if phoneLook():
        var fades = fadeScrolling
        if settingToggle("Fading edges", fades, "What scrolls out of sight fades at a list's top and foot"):
          fadeScrolling = fades
          invalidate()
          result = true
  if beginDialog(fontListOpen, "Installed Fonts", 420):
    # (the families installed on the system, found as you type; Use reads the chosen one, its
    # bold and italic beside it)
    edit(fontListFilter, hint = "Find a font")
    let want = strutils.toLowerAscii(fontListFilter)
    var shown: seq[InstalledFont]
    var names: seq[string]
    for fnt in installedFonts():
      if want.len == 0 or strutils.contains(strutils.toLowerAscii(fnt.family), want):
        shown.add fnt
        names.add fnt.family
    if shown.len == 0: label(if installedFonts().len == 0: "No fonts found on this system"
                             else: "None of that name")
    else:
      fontListSel = clamp(fontListSel, 0, shown.high)
      listbox(names, fontListSel, rows = 12)
    row:
      if button("Use", isDefault = true, enabled = shown.len > 0):
        try:
          loadUiFontFile(shown[fontListSel].path)
          fontFileError = ""
          result = true
        except CatchableError:
          fontFileError = shown[fontListSel].family & ": not a font we read"
        fontListOpen = false
      if button("Cancel"): fontListOpen = false
    endDialog()
  if fileDialog(fontFileOpen, fontFilePath, fmOpen, ["Fonts (*.ttf;*.otf;*.ttc;*.otc)", "All Files (*.*)"],
                "Font File"):
    try:
      loadUiFontFile(fontFilePath)
      result = true
    except CatchableError:
      fontFileError = fontFilePath.extractFilenameOf & ": not a font we read"
  if fontFileError.len > 0:
    label(fontFileError, color = readsHere(badColor()))

# ---- a shelf of cards ----------------------------------------------------------------------------

type ShelfCard* = tuple[title, subtitle: string; picture: Bitmap; glyph: string]
  ## A card of a `cardShelf`: its picture (nil: `glyph` on a tint instead), its title, a line
  ## under it.

proc cardShelf*(cards: openArray[ShelfCard]; key: string; side = 0;
                art: proc (i: int; r: Rect) {.closure.} = nil): int =
  ## A shelf of cards in a row the finger slides sideways, as phone apps show "your playlists"
  ## or "recently played": each a square picture with rounded corners, its title and a gray line
  ## under it; `side` its width (0: about a third of a phone's). Returns the one tapped (-1:
  ## none). A wheel or Shift+wheel slides it too; the cards are read as buttons. A card with no
  ## picture: `art` draws card `i`'s in `r` when it is given (its corners rounded), else its
  ## glyph on a tint.
  result = -1
  let w = if side > 0: side else: clamp(cellRoom() * 2 div 5, dp(110), dp(150))
  let gap = dp(12)
  let lh = lineHeight(style(bold = true))
  let h = w + dp(6) + lh + FontH + dp(4)
  let r = place(0, h, fill = true)
  let id = idOfLabel("shelf:", key)
  var st = state(id)
  let total = cards.len * w + max(0, cards.len - 1) * gap
  let hi = max(0, total - r.w)
  var x = clamp(st.scrollX, 0, hi)
  if hi > 0:
    scrollPan(id, x, hi, r, sideways = true)
    if hover(r) and canInput() and (ui.wheel != 0 or ui.wheelX != 0):
      x = clamp(x - (if ui.wheelX != 0: -ui.wheelX else: ui.wheel) * dp(48), 0, hi)
      ui.wheel = 0
      ui.wheelX = 0
    scrollTick(id, x, hi)
  pushClip(r)
  let fine = beginFine(scrollFine(id, x), 0)        # (0.99.59: between two units while it moves)
  if hi > 0: inScroller(true)
  for i, c in cards:
    let cx = r.x + i * (w + gap) - x
    if cx + w < r.x or cx > r.x + r.w: continue
    let pic = rect(cx, r.y, w, w)
    let hit = interact(id + 7 + Id(i), rect(cx, r.y, w, h), focusable = true)
    if c.picture != nil:
      masked(pic, float(dp(10))):
        drawBitmap(pic, c.picture)
    elif art != nil:
      masked(pic, float(dp(10))):
        art(i, pic)
    else:
      roundRect(pic, float(dp(10)), mixColor(th.window, accentColor(), 0.25))
      if c.glyph.len > 0:
        let gs = style(size = 2.6)
        text(pic.x + (pic.w - textWidth(c.glyph, gs)) div 2, pic.y + (pic.h - lineHeight(gs)) div 2, c.glyph,
             withAlpha(th.text, 150), gs)
    if hit.down: roundRect(pic, float(dp(10)), withAlpha(black, 50))     # (pressed: darker)
    if hit.focused: focusDots(inset(pic, 2))
    text(cx, r.y + w + dp(6), ellipsizeKept(c.title, w, style(bold = true))[], th.text, style(bold = true))
    if c.subtitle.len > 0: text(cx, r.y + w + dp(6) + lh, ellipsizeKept(c.subtitle, w)[], secondaryText())
    if accessOn: accessNode(arButton, c.title, id = id + 7 + Id(i), r = pic)
    if hit.clicked and not scrollCaught(): result = i
  if hi > 0: inScroller(false)
  if fine: endFine()
  popClip()
  if x != st.scrollX:
    st.scrollX = x
    state(id) = st
    ui.redraw = true
  ui.lastId = 0
  ui.lastRect = r

# ---- a search bar --------------------------------------------------------------------------------

proc searchBar*(s: var string; placeholder = "Search"; cancel = "Cancel"): bool {.discardable.} =
  ## A phone's search bar, the width of the row: the search box on its bar, and while it has
  ## the keys or text, `cancel` beside it -- it empties the box and lets the keyboard go ("":
  ## none). True when the text changed. Gloss: the steel-blue bar, a capsule in it.
  let h = if fingers(): (if modernGlass(): EditH + dp(10) else: dp(44)) else: EditH + dp(12)
  let cell = place(0, h, fill = true)
  let full = bleed(cell)
  let r = rect(full.x, cell.y, full.w, h)
  let boxId = peekIdOf(s, "search")     # (0.99.44: the search box's own, not one more of it)
  let showCancel = cancel.len > 0 and (ui.focus == boxId or s.len > 0)
  let gloss = glossLook()
  # (right under the glass effect's navigation bar: glass with it, the bars' glass one band)
  let band = glassBand.r
  let fxBar = glassFx() and layer() == LayerBase and glassBand.frame == ui.frameNo and
              abs(full.y - (band.y + band.h)) <= Gap and full.x < band.x + band.w and full.x + full.w > band.x
  let whole = if fxBar: rect(full.x, band.y + band.h, full.w, full.y + full.h - band.y - band.h) else: full
  if fxBar:
    setLayer(LayerDialog)
    inputAs = LayerBase
    glassBandFace(whole)
  elif glassFx(): fill(full, th.window)
  elif gloss and not onDarkWindow(): glossSearchFill(full)    # (lighter than a navigation bar, as then)
  elif gloss: glossBarFill(full)
  elif modernGlass(): fill(full, titleColors(true).bg)       # (the navigation bar's glass, the box a capsule on it)
  elif flatLook(): discard                                   # (Harmony: no bar -- the capsule on the window)
  elif glassLook(): fill(full, mixColor(th.window, th.face, 0.5))
  else:
    fill(full, th.face)
    hline(full.x, full.y, full.w, th.light)
    hline(full.x, full.y + full.h - 1, full.w, th.shadow)
  let bst = if gloss: glossButtonStyle() else: style()
  let side = dp(if modernGlass() and fingers(): GlassMargin else: 8)
  let cw = if not showCancel: 0
           elif gloss: max(dp(55), labelWidth(cancel, bst) + dp(20))
           elif modernGlass(): EditH            # (0.99.46: iOS 26's -- a round button, an X)
           else: labelWidth(cancel, bst) + dp(16)
  pushFrame(rect(r.x + side, r.y + (h - EditH) div 2, r.w - 2 * side - (if cw > 0: cw + dp(8) else: 0), 0))
  result = searchBox(s, placeholder)
  discard popFrame()
  if showCancel:
    let bh = if gloss: min(h - dp(12), if fingers(): dp(30) else: CtrlH) else: EditH
    let cr = rect(r.x + r.w - side - cw, r.y + (h - bh) div 2, cw, bh)
    let cid = boxId + 9
    var ch = interact(cid, cr, focusable = false, holdToo = true)
    var ink = accentText()
    if gloss:
      glossBarButton(cr, ch.down, onSearch = not onDarkWindow())
      ink = white
    elif not glassLook():
      buttonFace(cr, ch.down, 1)
      ink = th.text
    elif modernGlass():
      let g = if ch.down: liquidSwell(cr) else: cr
      barGlass(g, float(g.h) / 2, ch.down)
      let (cx, cy, k) = (float(cr.x) + float(cr.w) / 2, float(cr.y) + float(cr.h) / 2, float(cr.h) * 0.16)
      let t = max(1.6, dpf(2.2))
      thickLine(cx - k, cy - k, cx + k, cy + k, t, th.text)
      thickLine(cx - k, cy + k, cx + k, cy - k, t, th.text)
    elif ch.down: roundRect(cr, glassRadius(cr), withAlpha(th.text, 30))
    if not modernGlass():
      let lw = labelWidth(cancel, bst)
      let ly = cr.y + (cr.h - lineHeight(bst)) div 2
      if gloss: drawLabel(cr.x + (cr.w - lw) div 2, ly - 1, cancel, withAlpha(black, 102), bst)
      drawLabel(cr.x + (cr.w - lw) div 2, ly, cancel, ink, bst)
    if accessOn: accessNode(arButton, cancel, id = cid, r = cr)
    if ch.clicked:
      if s.len > 0:
        s = ""
        result = true
      keyboardForget()
      if ui.focus == boxId: ui.focus = 0
  if fxBar:
    inputAs = -1
    setLayer(LayerBase)
    ui.blockers.add whole
    glassBand.r = rect(band.x, band.y, band.w, whole.y + whole.h - band.y)
  ui.lastRect = cell
  ui.lastId = boxId          # (0.99.44: `hasKeys()` after it -- its search box's, not Cancel's)

# ---- an action bar -------------------------------------------------------------------------------


proc scopeBar*(scopes: openArray[string]; sel: var int): bool {.discardable.} =
  ## Under a `searchBar`: where to search -- All, Mail, Contacts -- two to four scopes in a
  ## segmented control the width of the row, as the guide has it. True when `sel` changed.
  beginRow()
  result = segmented(scopes, sel, w = available())
  endRow()

proc actionBar*(actions: openArray[(string, string)]; back = ""; signature = -1): int =
  ## The bar of a phone screen's actions along the bottom of the window (call it before the
  ## content, as `bottomNav`): a glyph and a label each (`[(nfPlus, "New"), (nfTrash,
  ## "Delete")]`), Back at its start (`back`: its label; "" none). Returns the action tapped,
  ## -2 for Back, -1 meanwhile. `signature`: the screen's main action, in the middle (Glass: a
  ## capsule of the highlight). Gloss: the steel-blue tool bar, white glyphs; Glass: see-through,
  ## glyphs in the highlight; Classic: a 3.1 tool bar at the foot.
  result = -1
  if keyboardUp(): return       # (the on-screen keyboard up: the bar left out, as phone apps leave it)
  let gloss = glossLook()
  let below = if ui.bottom >= ui.h - ui.safe.bottom: ui.h - ui.bottom else: 0
  let h = if fingers() and not gloss: dp(54) else: dp(44)
  let r = rect(ui.winX, ui.bottom - h, ui.w, h + below)
  pushLayer(LayerBase)
  defer: popLayer()
  if gloss: glossToolFill(r)
  elif glassLook():
    if not frostedFace(r, th.window): fill(r, mixColor(th.window, th.face, 0.6))
    hline(r.x, r.y, r.w, glassHair())
  else:
    fill(r, th.face)
    hline(r.x, r.y, r.w, th.frame)
    hline(r.x, r.y + 1, r.w, th.light)
  notePlaced(r)
  ui.bottom = r.y
  if accessOn: accessBegin(arToolBar, "", r)
  let inner = rect(ui.winX + ui.safe.left, r.y, ui.w - ui.safe.left - ui.safe.right, h)
  var x0 = inner.x
  let onBar = if gloss: white elif glassLook(): accentText() else: th.text
  if back.len > 0:
    let gbh = min(h - dp(14), if fingers(): dp(29) else: CtrlH)
    let bw = if gloss: min(gbh div 2, dp(13)) + max(dp(24), labelWidth(back, glossButtonStyle())) + dp(10)
             else: labelWidth(back) + dp(34)
    let br = if gloss: rect(inner.x + dp(5), inner.y + (h - gbh) div 2, bw, gbh)
             else: rect(inner.x, inner.y, bw, h)
    let bid = idOfLabel("actionbar:back:", back)
    var bh = interact(bid, br, holdToo = true)
    spaceKey(bid, bh)
    if bh.focused:
      ui.takesEnter = true
      if keyHit(KeyEnter): bh.clicked = true
    if gloss:
      glossBarButton(br, bh.down, back = true)
      let p = min(br.h div 2, dp(13))
      let bst = glossButtonStyle()
      let lx = br.x + p + (br.w - p - dp(8) - labelWidth(back, bst)) div 2
      let ly = br.y + (br.h - lineHeight(bst)) div 2
      drawLabel(lx, ly - 1, back, withAlpha(black, 102), bst)
      drawLabel(lx, ly, back, white, bst)
    else:
      if bh.down: fill(br, withAlpha(th.text, 30))
      chevron(br.x + dp(12), br.y + h div 2, max(dp(10), FontH * 2 div 3), true, onBar, max(1.6, float(dp(2))))
      drawLabel(br.x + dp(20), br.y + (h - FontH) div 2, back, onBar)
    if bh.focused: focusDots(inset(br, 3))
    if accessOn: accessNode(arButton, back, id = bid, r = br)
    if bh.clicked: result = -2
    x0 = br.x + br.w + dp(6)
  if actions.len == 0:
    if accessOn: accessEnd()
    return
  let slot = (inner.x + inner.w - x0) div actions.len
  let gst = style(size = 1.3)
  let lst = style(size = smallText(0.78), bold = gloss)
  for i, (glyph, label) in actions:
    let cell = rect(x0 + slot * i, inner.y, slot, h)
    let aid = makeId(fnv(label, fnv(":", fnv(i, static(fnv("actionbar:"))))))   # (idOf of them glued, not glued: 0.99.16)
    var hit = interact(aid, cell, holdToo = true)
    spaceKey(aid, hit)
    if hit.focused:
      ui.takesEnter = true
      if keyHit(KeyEnter): hit.clicked = true
    if hit.clicked: result = i
    if gloss:
      # (Gloss: the tool bar of its time -- white glyphs pressed into it, no words under them; a
      # glow round the one pressed)
      let big = style(size = 1.55)
      let gw = textWidth(glyph, big)
      let gx = cell.x + (cell.w - gw) div 2
      let gy = cell.y + (h - lineHeight(big)) div 2
      if hit.down:
        disc(float(cell.x + cell.w div 2), float(cell.y + h div 2), float(h) * 0.42, withAlpha(white, 60))
        disc(float(cell.x + cell.w div 2), float(cell.y + h div 2), float(h) * 0.26, withAlpha(white, 70))
      text(gx, gy - 1, glyph, withAlpha(black, 120), big)
      text(gx, gy, glyph, white, big)
      tooltip(label)
      if hit.focused: focusDots(inset(cell, dp(3)))
      if accessOn: accessNode(arButton, label, id = aid, r = cell)
      continue
    let gy = cell.y + (h - lineHeight(gst) - lineHeight(lst)) div 2
    if hit.down:
      if gloss: roundRect(inset(cell, dp(4)), float(dp(5)), withAlpha(black, 60))
      else: fill(inset(cell, 2), withAlpha(th.text, 30))
    elif hit.showsHover: fill(inset(cell, 2), withAlpha(if gloss: white else: th.text, 16))
    let gw = textWidth(glyph, gst)
    if gloss: text(cell.x + (cell.w - gw) div 2, gy - 1, glyph, withAlpha(black, 110), gst)
    text(cell.x + (cell.w - gw) div 2, gy, glyph, onBar, gst)
    let l = ellipsizeKept(tr(label), slot - dp(4), lst)
    text(cell.x + (cell.w - textWidth(l[], lst)) div 2, gy + lineHeight(gst), l[],
         if gloss: white else: onBar, lst)
    if hit.focused: focusDots(inset(cell, dp(3)))
    if accessOn: accessNode(arButton, label, id = aid, r = cell)
  if accessOn: accessEnd()

# ---- more of a phone's parts: round buttons, an index, bubbles, a clock, app icons, surfaces -----

type RoundKind* = enum
  ## What a `roundButton` is for.
  rkAdd,       ## a plus, green: add (a row of an editing list)
  rkRemove,    ## a minus, red: take away (a row of an editing list)
  rkDetail,    ## a chevron, blue: more about it
  rkInfo       ## an "i": about it

proc roundColor(kind: RoundKind): Color =
  case kind
  of rkAdd: schemeOr(th.good, color(4, 143, 1))
  of rkRemove: schemeOr(th.bad, color(189, 20, 33))
  of rkDetail: glossTint(color(36, 112, 216))
  of rkInfo: accentColor()

proc roundSign(cx, cy: float; d: int; kind: RoundKind; c: Color) =
  ## (a round button's sign, `d` across its middle)
  let s = max(5, d * 13 div 23)
  case kind
  of rkAdd: sign(int(cx), int(cy), s, true, c)
  of rkRemove: sign(int(cx), int(cy), s, false, c)
  of rkDetail: chevron(int(cx) + 1, int(cy), s * 2 div 3, false, c, max(1.8, float(dp(2)) + 0.3))
  of rkInfo:
    let st = style(bold = true, size = float(d) / 26)
    text(int(cx) - textWidth("i", st) div 2, int(cy) - lineHeight(st) div 2, "i", c, st)

proc roundFace(cx, cy: float; d: int; kind: RoundKind; down, enabled: bool; upright = false)

proc roundButton*(kind: RoundKind; label = ""; enabled = true): bool =
  ## A small round button with a sign on it, as a phone's lists have them: a green plus to add,
  ## a red minus to take away (an editing list's rows), a blue chevron for more about one, an
  ## "i". `label`: what it does, for its tooltip and screen readers (else the sign's name).
  ## True when clicked (Space and Enter with the focus). Gloss: iOS 6's -- a shining disc, a
  ## white ring round it, a shadow under it; Glass: a flat disc; Classic: 3.1's
  ## round button, the sign in its color.
  let d = if fingers(): dp(23) else: max(dp(18), FontH + dp(2))
  let r = place(d + dp(4), d + dp(4))
  let name = if label.len > 0: label else: ["Add", "Remove", "More", "About"][ord(kind)]
  let id = makeId(fnv(name, fnv(":", fnv(ord(kind), static(fnv("roundbutton:"))))))
  var hit = interact(id, r, enabled = enabled, holdToo = true)
  if enabled:
    spaceKey(id, hit)
    if hit.focused:
      ui.takesEnter = true
      if keyHit(KeyEnter): hit.clicked = true
  roundFace(float(r.x) + float(r.w) / 2, float(r.y) + float(r.h) / 2, d, kind, hit.down, enabled)
  if hit.focused: focusDots(inset(r, 1))
  tooltip(name)
  if accessOn: accessNode(arButton, name, id = id, r = r, states = offIf(enabled))
  ui.lastId = id
  ui.lastRect = r
  hit.clicked

proc roundFace(cx, cy: float; d: int; kind: RoundKind; down, enabled: bool; upright = false) =
  ## (a round button's face, `d` across, at its middle: Gloss's shining disc in a white ring,
  ## Glass's flat one, 3.1's raised one; `upright`: its minus turned up, as a row's before its
  ## Delete)
  let rad = float(d) / 2
  var base = if enabled: roundColor(kind) else: mixColor(th.face, th.gray, 0.4)
  if down: base = mixColor(base, black, 0.25)
  template signOf(dy: float; c: Color) =
    if upright and kind == rkRemove:
      let s = max(5, d * 13 div 23)
      let t = max(1, dp(2))
      fill(rect(int(cx) - t div 2, int(cy + dy) - s div 2, t, s), c)
    else: roundSign(cx, cy + dy, d, kind, c)
  if glossLook():
    disc(cx, cy + 2, rad + 1, withAlpha(black, 60))
    disc(cx, cy, rad + 0.5, withAlpha(black, 70))
    disc(cx, cy, rad, white)
    let f = rad - max(1.5, float(dp(2)))
    disc(cx, cy, f, base)
    # (its shine: the top two thirds, white fading)
    pushClip(rect(int(cx - rad), int(cy - f), int(2 * rad) + 1, int(f * 1.28)))
    discShaded(cx, cy, f, mixColor(base, white, 0.32), mixColor(base, white, 0.1))
    popClip()
    signOf(-0.6, withAlpha(black, 60))
    signOf(0.0, white)
  elif glassLook():
    disc(cx, cy, rad, base)
    signOf(0.0, inkOver(base, white))
  else:
    disc(cx, cy, rad, th.frame)
    disc(cx, cy, rad - 1, if down: th.shadow else: th.face)
    if not down:
      pushClip(rect(int(cx - rad), int(cy - rad), int(rad * 2) + 1, int(rad)))
      ring(cx, cy, rad - 1, 1.4, th.light)
      popClip()
    signOf(0.0, if enabled: readsOn(roundColor(kind), th.face) else: th.gray)

proc indexBar*(letters: openArray[string]; h = 0): int =
  ## The letters down the side of a long list -- A to Z, a contacts list's: touch one, or drag
  ## along them, and it returns the one under the finger (or the mouse) while it is down -- -1
  ## otherwise --, for the list to go to. `h`: its height (0: as the letters need); too many
  ## for it, every other one shows. Screen readers get a button each. Gloss: iOS 6's gray bold
  ## letters, a gray band behind them while they are touched; Glass: in the
  ## highlight; Classic: the text's color.
  result = -1
  if letters.len == 0: return
  let st = style(bold = true, size = if fingers(): 0.73 else: 0.8)
  let lh = lineHeight(st)
  var w = if fingers(): dp(28) else: dp(20)
  for l in letters: w = max(w, textWidth(l, st) + dp(6))
  let pad = dp(6)
  let r = place(w, if h > 0: h else: letters.len * (lh + dp(4)) + 2 * pad)
  let id = makeId(fnv(letters[^1], fnv(letters[0], fnv(":", fnv(letters.len, static(fnv("indexbar:")))))))
  let hit = interact(id, r, focusable = false)
  let held = ui.active == id and ui.mouseDown
  let gloss = glossLook()
  if held:
    ui.dragsActive = true
    result = clamp((ui.my - r.y - pad) * letters.len div max(1, r.h - 2 * pad), 0, letters.high)
    wakeIn(16)
  if held or (hit.showsHover and not gloss):
    roundRect(r, float(w) / 2, if gloss: withAlpha(black, 51) else: withAlpha(th.text, 20))
  let ink = if gloss: (if onDarkWindow(): color(176, 182, 192) else: glossTint(color(106, 115, 125)))
            elif glassLook(): accentText()
            else: th.text
  let step = float(r.h - 2 * pad) / float(letters.len)
  let every = if step >= float(lh) * 0.85: 1 else: int(ceil(float(lh) * 0.85 / step))
  for i, l in letters:
    let y = r.y + pad + int(step * float(i) + (step - float(lh)) / 2)
    if i mod every == 0:
      text(r.x + (r.w - textWidth(l, st)) div 2, y, l, ink, st)
    elif every == 2:
      disc(float(r.x) + float(r.w) / 2, float(y) + float(lh) / 2, max(1.5, float(dp(2))), ink)
    if accessOn:
      let sid = accessSubId(id, i)
      if accessPress == sid:
        accessPress = 0
        result = i
      accessNode(arButton, l, id = sid, r = rect(r.x, r.y + pad + int(step * float(i)), r.w, max(1, int(step))))
  ui.lastId = id
  ui.lastRect = r

type BubbleKind* = enum
  ## Whose a `messageBubble` is, and how it went.
  bkTheirs,     ## the other's: on the left, gray
  bkMine,       ## yours: on the right, in the highlight (Gloss: iOS 6's pale blue)
  bkMineText    ## yours, sent as a text message: on the right, green

proc bubbleTail(r: Rect; right: bool; c: Color) =
  ## (a bubble's tail at its foot, curling out to its side)
  let t = float(max(5, dp(7)))
  let y1 = float(r.y + r.h)
  let x = if right: float(r.x + r.w) else: float(r.x)
  let s = if right: 1.0 else: -1.0
  polygon([(x - s * t * 1.6, y1 - t * 1.9), (x - s * t * 0.2, y1 - t * 1.2), (x + s * t * 0.75, y1),
           (x - s * t * 0.4, y1 - 0.5), (x - s * t * 1.9, y1 - t * 0.6)], c)

proc messageBubble*(text: string; kind = bkTheirs; time = ""; maxW = 0) =
  ## A message of a conversation, as a phone's messages show them: in a bubble with a tail, the
  ## other's (`bkTheirs`) on the left in gray, yours on the right (`bkMine`; `bkMineText`, sent
  ## as a text message: green); `time` (or "Delivered") small under it. Its text wraps at
  ## `maxW` pixels (0: three quarters of the row). Gloss: iOS 6's -- shining, a dark edge, the
  ## words black with a light line under them; Glass: flat, rounded;
  ## Classic: 3.1's colors, a line round it.
  let room = cellRoom()
  let mine = kind != bkTheirs
  let gloss = glossLook()
  let padX = dp(10)
  let padY = dp(if gloss: 3 else: 5)
  let tail = dp(7)
  let maxText = max(dp(40), (if maxW > 0: maxW else: room * 3 div 4) - 2 * padX - tail)
  let lines = wrapLines(tr(text), maxText)
  var tw = 0
  for l in lines: tw = max(tw, textWidth(l))
  let bw = tw + 2 * padX
  let bh = max(lines.len, 1) * FontH + 2 * padY + dp(2)
  let small = style(bold = gloss, size = smallText(0.8))
  let timeH = if time.len > 0: lineHeight(small) + dp(2) else: 0
  let cell = place(0, bh + timeH, fill = true)
  let b = if mine: rect(cell.x + cell.w - tail - bw, cell.y, bw, bh) else: rect(cell.x + tail, cell.y, bw, bh)
  let dark = onDarkWindow()
  var ink = th.text
  if bubbleStyle.styleOn:
    # (the app's `bubbleStyle`, 0.99.43: the other side's `face`, yours `selected`, their inks,
    # its corners and line; no tail)
    let bs = bubbleStyle
    let p = if mine: (if bs.selected.color.a != 0: bs.selected else: paint(accentColor())) else: bs.face
    let rad = min(styleRadius(bs, b), float(bh) / 2)
    fillPaint(b, rad, p)
    if bs.border.a != 0: roundFrame(b, rad, max(1.0, dpf(if bs.borderWidth > 0: bs.borderWidth else: 1.0)), bs.border)
    ink = styledInk(bs, chosen = mine)
  elif gloss:
    let base = case kind
               of bkTheirs: (if dark: color(84, 86, 92) else: color(221, 221, 221))
               # (0.99.48: on a dark window yours too are deep, their words white: they shone as by day)
               of bkMine: glossTint(if dark: color(44, 96, 172) else: color(152, 199, 255))
               of bkMineText: (if dark: color(52, 116, 34) else: color(140, 207, 62))
    let rad = float(min(dp(13), bh div 2))
    let edge = mixColor(base, black, 0.45)
    # (its shadow, its dark edge, then its face: lighter at its foot, a shine along its top)
    roundRect(rect(b.x, b.y + 1, b.w, b.h), rad, withAlpha(black, 50))
    roundRect(b, rad, edge)
    bubbleTail(rect(b.x, b.y, b.w, b.h), mine, edge)
    let f = inset(b, 1)
    roundRectShaded(f, rad - 1, base, mixColor(base, white, if dark: 0.12 else: 0.35))
    bubbleTail(inset(rect(b.x, b.y, b.w, b.h), 1), mine, mixColor(base, white, if dark: 0.1 else: 0.3))
    let shine = rect(f.x + dp(6), f.y, f.w - dp(12), min(dp(13), f.h div 2))
    let lit = if dark: 0.38 else: 0.7
    if shine.w > 0: roundRectShaded(shine, float(shine.h) / 2, mixColor(base, white, lit), mixColor(base, white, if dark: 0.08 else: 0.2))
    ink = if dark: white else: black
  elif glassLook():
    let base = case kind
               of bkTheirs: mixColor(th.window, th.text, if dark: 0.18 else: 0.1)
               of bkMine: accentColor()
               of bkMineText: color(52, 199, 89)
    let rad = float(min(dp(17), bh div 2))
    roundRect(b, rad, base)
    bubbleTail(b, mine, base)
    ink = if kind == bkTheirs: th.text elif kind == bkMine: accentInk() else: white
  else:
    let base = if kind == bkTheirs: th.field elif kind == bkMine: th.select else: color(0, 128, 0)
    bubbleTail(b, mine, th.frame)
    roundRect(b, float(dp(6)), th.frame)
    roundRect(inset(b, 1), float(dp(5)), base)
    bubbleTail(inset(b, 1), mine, base)
    ink = if kind == bkTheirs: th.fieldText else: th.selectText
  for i, l in lines:
    let y = b.y + padY + dp(1) + i * FontH
    if gloss and not dark: text(b.x + padX, y + 1, l, withAlpha(white, 150))
    text(b.x + padX, y, l, ink)
  if time.len > 0:
    let tw2 = textWidth(time, small)
    let tx = if mine: b.x + b.w - tw2 else: b.x
    # (0.99.46: iOS 6's gray-blue, darker: it stood 2 to 1 off its window)
    let tc = if gloss and not dark: readsOn(glossTint(color(136, 146, 165)), th.window) else: secondaryText()
    if gloss and not dark: text(tx, b.y + b.h + dp(2) + 1, time, withAlpha(white, 204), small)
    text(tx, b.y + b.h + dp(2), time, tc, small)
  if accessOn:
    accessNode(arLabel, (if mine: "You: " else: "") & text, value = time, id = 0, r = b)
    accessLabelEnds()            # (0.99.42: a message names no box after it, nor lets a label before it)
  ui.lastId = 0
  ui.lastRect = cell

proc typingBubble*(what = ""; kind = bkTheirs) =
  ## (0.99.42) The other side at work, as a phone's messages show it: a bubble of three dots that
  ## rise in turn, `what` it is doing small beside it ("Thinking...", "Reading the rates...").
  ## It moves only while it is drawn, and not at all when less movement is asked.
  let mine = kind != bkTheirs
  let small = style(size = smallText(0.85))
  let bh = max(dp(30), FontH + dp(12))
  let bw = bh * 2
  let cell = place(0, bh + dp(4), fill = true)
  let b = if mine: rect(cell.x + cell.w - dp(7) - bw, cell.y + dp(2), bw, bh)
          else: rect(cell.x + dp(7), cell.y + dp(2), bw, bh)
  let dark = onDarkWindow()
  let bs = bubbleStyle
  let base = if bs.styleOn: (if mine and bs.selected.color.a != 0: bs.selected.color else: bs.face.color)
             elif glassLook(): mixColor(th.window, th.text, if dark: 0.18 else: 0.1) else: th.field
  if bs.styleOn:
    roundRect(b, min(styleRadius(bs, b), float(bh) / 2), base)
    if bs.border.a != 0: roundFrame(b, min(styleRadius(bs, b), float(bh) / 2), 1, bs.border)
  else:
    if not glassLook(): roundRect(inset(b, -1), float(bh) / 2 + 1, th.frame)
    roundRect(b, float(bh) / 2, base)
  let ink = if bs.styleOn: mixColor(styledInk(bs, chosen = mine), base, 0.35)
            elif glassLook(): mixColor(th.text, base, 0.45) else: th.gray
  let phase = if smoothScrolling: float(ui.now mod 1200) / 1200.0 else: 1.0
  for i in 0 .. 2:
    let p = phase - float(i) * 0.16
    let up = if p >= 0 and p < 0.4: sin(p / 0.4 * PI) else: 0.0
    disc(float(b.x + bw div 2 + (i - 1) * dp(11)), float(b.y + bh div 2) - up * float(dp(4)),
         float(dp(3)) + up * 0.6, mixColor(ink, accentColor(), up))
  if what.len > 0:
    let tw = textWidth(what, small)
    let tx = if mine: b.x - dp(10) - tw else: b.x + bw + dp(10)
    text(tx, cell.y + (cell.h - lineHeight(small)) div 2, what, secondaryText(), small)
  if accessOn:
    accessNode(arLabel, (if what.len > 0: what else: "..."), id = 0, r = cell)
    accessLabelEnds()
  if smoothScrolling: wakeIn(33)
  ui.lastId = 0
  ui.lastRect = cell

proc clockFace*(h, m: int; s = -1; size = 0; night = false; label = "") =
  ## A clock with hands: the hour `h` (0 to 23), the minute `m`, the second `s` (-1: no second
  ## hand), `size` pixels across (0: as a phone's world clock has it); `label` under it (a
  ## city). Gloss: iOS 6's world clock -- light gray (`night`: black), the hours' numbers, black
  ## hands, a red second hand, a shine across its top; Glass: flat, the hours as
  ## marks; Classic: 3.1's Clock -- dots for the minutes, squares for the hours.
  let d = if size > 0: size elif fingers(): dp(76) else: dp(96)
  let small = style(bold = true, size = 0.9)
  let lh = if label.len > 0: lineHeight(small) + dp(4) else: 0
  let cell = place(max(d, if label.len > 0: textWidth(label, small) else: 0), d + lh)
  let cx = float(cell.x) + float(cell.w) / 2
  let cy = float(cell.y) + float(d) / 2
  let rad = float(d) / 2
  # (0.99.59: a clock goes round to the right in a right-to-left interface too: mirrored, it told another time)
  let turned = mirrorsNow()
  if turned: beginNoMirror(rect(cell.x, cell.y, cell.w, d))
  let gloss = glossLook()
  let glass = glassLook() and not gloss
  var face, ink, mark: Color
  if gloss:
    face = if night: black else: color(222, 222, 222)
    ink = if night: white else: black
    disc(cx, cy - 0.5, rad + 0.5, withAlpha(black, 128))
    if night: disc(cx, cy, rad, black)
    else: discShaded(cx, cy, rad, color(213, 213, 213), color(231, 231, 231))
    # (its numbers, a line of shadow under each)
    let nst = style(bold = true, size = float(d) / 76 * (if fingers(): 0.62 else: 0.55))
    for k in 1 .. 12:
      let a = float(k) * PI / 6
      let nx = cx + sin(a) * rad * 0.79
      let ny = cy - cos(a) * rad * 0.79
      let t = $k
      let x = int(nx) - textWidth(t, nst) div 2
      let y = int(ny) - lineHeight(nst) div 2
      text(x, y + 1, t, if night: withAlpha(black, 204) else: withAlpha(white, 204), nst)
      text(x, y, t, ink, nst)
  elif glass:
    face = th.field
    ink = th.fieldText
    mark = mixColor(th.field, th.fieldText, 0.5)
    disc(cx, cy, rad, glassHair())
    disc(cx, cy, rad - 1, face)
    for k in 0 ..< 12:
      let a = float(k) * PI / 6
      let r0 = if k mod 3 == 0: rad * 0.78 else: rad * 0.85
      thickLine(cx + sin(a) * r0, cy - cos(a) * r0, cx + sin(a) * rad * 0.92, cy - cos(a) * rad * 0.92,
                if k mod 3 == 0: max(2.0, float(dp(2))) else: 1.2, mark)
  else:
    face = th.face
    ink = th.text
    disc(cx, cy, rad, th.frame)
    disc(cx, cy, rad - 1, face)
    for k in 0 ..< 60:
      let a = float(k) * PI / 30
      let px = cx + sin(a) * rad * 0.88
      let py = cy - cos(a) * rad * 0.88
      if k mod 5 == 0:
        let q = max(2, dp(3))
        fill(rect(int(px) - q div 2, int(py) - q div 2, q, q), th.select)
      else: fill(rect(int(px), int(py), 1, 1), th.shadow)
  # the hands
  let hh = (float(h mod 12) + float(m) / 60) * PI / 6
  let mm = (float(m) + (if s >= 0: float(s) / 60 else: 0.0)) * PI / 30
  let wH = max(2.5, rad * 0.09)
  let wM = max(2.0, rad * 0.065)
  thickLine(cx - sin(hh) * rad * 0.12, cy + cos(hh) * rad * 0.12, cx + sin(hh) * rad * 0.5, cy - cos(hh) * rad * 0.5, wH, ink)
  thickLine(cx - sin(mm) * rad * 0.12, cy + cos(mm) * rad * 0.12, cx + sin(mm) * rad * 0.74, cy - cos(mm) * rad * 0.74, wM, ink)
  disc(cx, cy, wH * 0.9, ink)
  if s >= 0:
    let ss = float(s) * PI / 30
    let red = if gloss or not glassLook(): color(218, 8, 18) else: accentColor()
    thickLine(cx - sin(ss) * rad * 0.18, cy + cos(ss) * rad * 0.18, cx + sin(ss) * rad * 0.84,
              cy - cos(ss) * rad * 0.84, max(1.2, rad * 0.025), red)
    disc(cx, cy, max(2.0, rad * 0.06), red)
  if gloss:
    # (the shine across its top half)
    pushClip(rect(int(cx - rad), int(cy - rad), int(2 * rad) + 1, int(rad * 0.92)))
    disc(cx, cy, rad - 0.5, withAlpha(white, if night: 30 else: 80))
    popClip()
  if turned: endNoMirror()
  if label.len > 0:
    let tw = textWidth(label, small)
    let ly = cell.y + d + dp(4)
    if gloss and not onDarkWindow(): text(int(cx) - tw div 2, ly + 1, label, withAlpha(white, 204), small)
    text(int(cx) - tw div 2, ly, label, th.text, small)
  if accessOn:
    accessNode(arImage, if label.len > 0: label else: "Clock",
               value = $(h mod 24) & ":" & (if m < 10: "0" else: "") & $m, id = 0, r = cell)
  ui.lastId = 0
  ui.lastRect = cell

proc appIcon*(glyph, label: string; tint = Color(); badge = ""; picture: Bitmap = nil;
              enabled = true): bool =
  ## An app to open, as a phone's home screen shows one: a rounded square with `glyph` (an
  ## icon font's) or `picture` on it, `label` under it, a red `badge` at its corner ("3"; ""
  ## none). True when clicked (Space and Enter with the focus). Put them in a `row` for a grid.
  ## Gloss: iOS 6's -- `tint` (else the highlight) lit as glass, a shine across its top half, a
  ## shadow under it; Glass: flat `tint`, white glyph; Classic: Program
  ## Manager's -- the glyph alone, its label chosen while it has the focus.
  let gloss = glossLook()
  let d = if fingers(): dp(57) else: dp(44)
  let lst = style(bold = gloss, size = if fingers(): 0.73 else: 0.85)
  let w = d + dp(20)
  let r = place(w, d + dp(6) + lineHeight(lst) + dp(4))
  let id = makeId(fnv(glyph, fnv(":", fnv(label, static(fnv("appicon:"))))))   # (idOf of them glued, not glued: 0.99.16)
  var hit = interact(id, r, enabled = enabled)
  if enabled:
    spaceKey(id, hit)
    if hit.focused:
      ui.takesEnter = true
      if keyHit(KeyEnter): hit.clicked = true
  let ic = rect(r.x + (w - d) div 2, r.y + dp(3), d, d)
  let base = if tint.a != 0: tint else: accentColor()
  let classic = not glassLook()
  let rad = if gloss: float(d) * 0.18 else: float(d) * 0.22
  if not classic:
    if gloss:
      roundRect(rect(ic.x, ic.y + 2, ic.w, ic.h), rad, withAlpha(black, 70))
      roundRect(rect(ic.x, ic.y + 1, ic.w, ic.h), rad, withAlpha(black, 60))
    if picture != nil and picture.w > 0:
      masked(ic, rad):
        drawBitmap(ic, picture)
    elif gloss: roundRectShaded(ic, rad, mixColor(base, white, 0.25), mixColor(base, black, 0.2))
    else: roundRect(ic, rad, base)
    if glyph.len > 0 and (picture == nil or picture.w == 0):
      let gs = style(size = float(d) / 22)
      let gw = textWidth(glyph, gs)
      let gy = ic.y + (d - lineHeight(gs)) div 2
      if gloss: text(ic.x + (d - gw) div 2, gy - 1, glyph, withAlpha(black, 90), gs)
      text(ic.x + (d - gw) div 2, gy, glyph, white, gs)
    if gloss:
      # (the shine: the top half, curved at its foot)
      pushClip(rect(ic.x, ic.y, ic.w, ic.h * 47 div 100))
      roundRect(ic, rad, withAlpha(white, 64))
      popClip()
      roundFrame(ic, rad, 1, withAlpha(black, 46))
    if hit.down: roundRect(ic, rad, withAlpha(black, 90))
  else:
    let gs = style(size = float(d) / 18)
    let gw = textWidth(glyph, gs)
    text(ic.x + (d - gw) div 2, ic.y + (d - lineHeight(gs)) div 2, glyph,
         if tint.a != 0: tint else: th.text, gs)
  if badge.len > 0:
    let bst = style(bold = true, size = smallText(0.8))
    let bh = lineHeight(bst) + dp(4)
    let bw2 = max(bh, textWidth(badge, bst) + dp(10))
    let br = rect(ic.x + ic.w - bw2 + dp(8), ic.y - dp(6), bw2, bh)
    if gloss:
      roundRect(rect(br.x, br.y + 1, br.w, br.h), float(bh) / 2, withAlpha(black, 80))
      roundRect(br, float(bh) / 2, white)
      tintedFace(inset(br, max(1, dp(2))), color(200, 0, 0), radius = float(bh) / 2 - 2)
    else: roundRect(br, float(bh) / 2, badgeColor())
    text(br.x + (br.w - textWidth(badge, bst)) div 2, br.y + (bh - lineHeight(bst)) div 2, badge, if gloss: white else: badgeInk(), bst)
  let l = ellipsizeKept(tr(label), w, lst)
  let lw = textWidth(l[], lst)
  let lr = rect(r.x + (w - lw) div 2, ic.y + d + dp(4), lw, lineHeight(lst))
  if classic and hit.focused:
    fill(inset(lr, -2), th.select)
    text(lr.x, lr.y, l[], th.selectText, lst)
  else:
    if gloss: text(lr.x, lr.y + (if onDarkWindow(): -1 else: 1), l[],
                   if onDarkWindow(): withAlpha(black, 160) else: withAlpha(white, 204), lst)
    text(lr.x, lr.y, l[], if enabled: th.text else: th.gray, lst)
    if hit.focused: focusDots(inset(ic, -2))
  if accessOn: accessNode(arButton, label, value = badge, id = id, r = r, states = offIf(enabled))
  ui.lastId = id
  ui.lastRect = r
  hit.clicked

type Texture* = enum
  ## A surface `texture` draws.
  txLinen,      ## linen, gray: the back of a phone's panels, a notification list's
  ## (the others' colors: `texture`'s `tint` changes them)
  txPaper,      ## lined paper, pale yellow, a red line down its margin: a notepad's
  txFelt,       ## felt, green: a game table's
  txLeather,    ## leather, brown, stitched round its edge: a diary's cover
  txPinstripe   ## thin upright stripes: Gloss's window (`glossPinstripes`)

var textureTiles: Table[(Texture, uint32, int), Bitmap]

proc textureTile(kind: Texture; c: Color; scale: int): Bitmap =
  ## (a square of `kind`'s grain in `c`, made once: textures repeat it)
  let key = (kind, (uint32(c.r) shl 16) or (uint32(c.g) shl 8) or uint32(c.b), scale)
  textureTiles.withValue(key, t):
    return t[]
  let n = 128 * scale
  result = newBitmap(n, n, 0xFF000000'u32)
  var seed = 0x9E3779B9'u32 xor uint32(ord(kind) * 7919)
  proc rnd(): float =
    seed = seed xor (seed shl 13)
    seed = seed xor (seed shr 17)
    seed = seed xor (seed shl 5)
    float(seed and 0xFFFF) / 65535.0
  var rows = newSeq[float](n)
  var cols = newSeq[float](n)
  for i in 0 ..< n:
    rows[i] = rnd() - 0.5
    cols[i] = rnd() - 0.5
  # (felt's and leather's soft blotches: noise on a coarse grid, smoothed)
  let g = 16
  var blot = newSeq[float](g * g)
  for i in 0 ..< g * g: blot[i] = rnd() - 0.5
  proc blotAt(x, y: int): float =
    let fx = float(x) / float(n) * float(g)
    let fy = float(y) / float(n) * float(g)
    let x0 = int(fx) mod g
    let y0 = int(fy) mod g
    let x1 = (x0 + 1) mod g
    let y1 = (y0 + 1) mod g
    let tx = fx - floor(fx)
    let ty = fy - floor(fy)
    let a = blot[y0 * g + x0] * (1 - tx) + blot[y0 * g + x1] * tx
    let b = blot[y1 * g + x0] * (1 - tx) + blot[y1 * g + x1] * tx
    a * (1 - ty) + b * ty
  for y in 0 ..< n:
    for x in 0 ..< n:
      let p = rnd() - 0.5
      let k = case kind
              of txLinen: rows[y] * 0.10 + cols[x] * 0.08 + p * 0.07 +
                          (if (x + y div 2) mod 3 == 0: 0.025 else: 0.0)
              of txPaper: p * 0.025 + cols[x] * 0.01
              of txFelt: p * 0.11 + blotAt(x, y) * 0.07
              of txLeather: p * 0.06 + blotAt(x, y) * 0.10 +
                            (if ((x * 7 + y * 3) mod 11) < 2: -0.04 else: 0.0)
              of txPinstripe: 0.0
      template ch(v: uint8): uint32 = uint32(clamp(int(float(v) * (1 + k)), 0, 255))
      result.px[y * n + x] = 0xFF000000'u32 or (ch(c.r) shl 16) or (ch(c.g) shl 8) or ch(c.b)
  textureTiles[key] = result

proc texture*(r: Rect; kind: Texture; tint = Color(); lineH = 0) =
  ## Fills `r` with a surface drawn in code, in every look: linen, lined paper, felt, stitched
  ## leather, pinstripes -- a page's background, a notes page, a card table, a cover. `tint`:
  ## its color (alpha 0: its own -- linen gray, paper pale yellow, felt green, leather brown,
  ## pinstripes the window's). `lineH`: paper's line spacing (0: a line of text's, `FontH`
  ## and a little).
  if r.w <= 0 or r.h <= 0: return
  let own = case kind
            of txLinen: color(62, 64, 70)
            of txPaper: color(252, 243, 192)
            of txFelt: color(36, 106, 58)
            of txLeather: color(104, 64, 38)
            of txPinstripe: th.window
  let c = if tint.a != 0: tint else: own
  pushClip(r)
  if kind == txPinstripe:
    fill(r, c)
    let lite = mixColor(c, white, 0.12)
    let period = max(5, dp(7))
    let sw = max(2, period * 3 div 7)
    var x = r.x
    while x < r.x + r.w:
      fill(rect(x, r.y, sw, r.h), lite)
      x += period
  else:
    let t = textureTile(kind, c, max(1, pxScale))
    let side = 128
    var y = r.y
    while y < r.y + r.h:
      var x = r.x
      while x < r.x + r.w:
        drawBitmap(rect(x, y, side, side), t)
        x += side
      y += side
    if kind == txPaper:
      let lh = if lineH > 0: lineH else: FontH + dp(8)
      var ly = r.y + lh + dp(10)
      let line = mixColor(c, color(120, 132, 170), 0.35)
      while ly < r.y + r.h:
        hline(r.x, ly, r.w, line)
        ly += lh
      let mx = r.x + dp(32)
      vline(mx, r.y, r.h, color(214, 120, 104))
      vline(mx + max(2, dp(3)), r.y, r.h, color(214, 120, 104))
    elif kind == txLeather and r.w > dp(40) and r.h > dp(40):
      # (stitches round it, a little in: light, a dark line beside each)
      let e = dp(9)
      let dash = dp(6)
      let gap = dp(4)
      let st = mixColor(c, color(255, 236, 200), 0.55)
      var x = r.x + e
      while x + dash <= r.x + r.w - e:
        fill(rect(x, r.y + e, dash, max(1, dp(1))), st)
        fill(rect(x, r.y + e + max(1, dp(1)), dash, 1), withAlpha(black, 90))
        fill(rect(x, r.y + r.h - e, dash, max(1, dp(1))), st)
        fill(rect(x, r.y + r.h - e + max(1, dp(1)), dash, 1), withAlpha(black, 90))
        x += dash + gap
      var y2 = r.y + e
      while y2 + dash <= r.y + r.h - e:
        fill(rect(r.x + e, y2, max(1, dp(1)), dash), st)
        fill(rect(r.x + e + max(1, dp(1)), y2, 1, dash), withAlpha(black, 90))
        fill(rect(r.x + r.w - e, y2, max(1, dp(1)), dash), st)
        fill(rect(r.x + r.w - e + max(1, dp(1)), y2, 1, dash), withAlpha(black, 90))
        y2 += dash + gap
  popClip()

type SlideState = object
  ## (a `slideToConfirm`'s knob: where it is, where the drag took it from)
  x: float               # its offset along the track (pixels)
  grab: int              # the pointer's x where the drag began (-1: not dragged)
  t: int                 # when it last sprang back a step

var slides: Table[Id, SlideState]

proc slideArrow(k: Rect; c: Color) =
  ## (the arrow on a `slideToConfirm`'s knob, pointing the way it goes)
  let s = float(min(k.w, k.h)) * 0.42
  let cx = float(k.x) + float(k.w) / 2
  let cy = float(k.y) + float(k.h) / 2
  let w = max(2.0, s / 6)
  thickLine(cx - s / 2, cy, cx + s / 2, cy, w, c)
  thickLine(cx + s / 2, cy, cx + s / 8, cy - s * 0.38, w, c)
  thickLine(cx + s / 2, cy, cx + s / 8, cy + s * 0.38, w, c)

proc slideToConfirm*(label: string; key = ""; enabled = true): bool =
  ## A track with a knob to slide to its end before something happens that should not happen by
  ## a stray tap -- "slide to answer", "slide to power off", "slide to pay": dragged all the way
  ## (or nearly), true once; let go before, it slides back. With the focus, Enter or Space
  ## confirms (a keyboard's press is meant); a screen reader's press too. Gloss: iOS 6's -- a
  ## dark track sunk into the window, a light gray knob with an arrow on it, the words lit by
  ## a shine that crosses them; Glass: a capsule, the knob in the highlight; Classic:
  ## a groove with a 3.1 button in it.
  let h = if fingers(): dp(56) else: max(dp(36), FontH + dp(16))
  let r = place(0, h, fill = true)
  let id = makeId(if key.len > 0: fnv(key, static(fnv("slideconfirm:"))) else: fnv(label, static(fnv("slideconfirm:"))))
  var hit = interact(id, r, enabled = enabled)
  var st = slides.getOrDefault(id, SlideState(grab: -1))
  let gloss = glossLook()
  let pad = if gloss: dp(4) else: dp(3)
  let kw = if gloss: h * 3 div 2 else: h - 2 * pad
  let kh = h - 2 * pad
  let travel = float(max(1, r.w - 2 * pad - kw))
  let knob0 = rect(r.x + pad + int(st.x), r.y + pad, kw, kh)
  if enabled:
    if hit.focused:
      ui.takesEnter = true
      if keyHit(KeyEnter) or keyHit(KeySpace): result = true
    if accessOn and accessPress == id:
      accessPress = 0
      result = true
    if ui.pressed and ui.active == id and knob0.contains(point(ui.mx, ui.my)):
      st.grab = ui.mx - int(st.x)
    if st.grab >= 0:
      if ui.mouseDown and ui.active == id:
        if hit.dragsAlong(id):
          st.x = clamp(float(ui.mx - st.grab), 0, travel)
          wakeIn(16)
      else:
        # let go: at the end -- or nearly -- it is done; else it slides back
        if st.x >= travel * 0.92:
          result = true
          if touchFeel != nil: touchFeel(5)
        st.grab = -1
        st.t = ui.now
  if st.grab < 0 and st.x > 0:
    let dt = float(max(1, min(50, ui.now - st.t)))
    st.t = ui.now
    st.x = if result: 0.0 else: st.x * exp(-dt / 60)
    if st.x < 0.5: st.x = 0
    if st.x > 0: wakeIn(16)
  if result: st.x = 0
  slides[id] = st
  let knob = rect(r.x + pad + int(st.x), r.y + pad, kw, kh)
  let shownFrac = st.x / travel
  let tst = style(size = if gloss and fingers(): 1.33 else: 1.1)
  let lw = textWidth(label, tst)
  let tx = knob.x + kw + (r.x + r.w - knob.x - kw - lw) div 2
  let ty = r.y + (h - lineHeight(tst)) div 2
  let fade = clamp(1 - shownFrac * 2.2, 0, 1)
  if gloss:
    let rad = float(dp(10))
    roundRect(rect(r.x, r.y + 1, r.w, r.h), rad, withAlpha(white, if onDarkWindow(): 30 else: 90))
    roundRect(r, rad, withAlpha(black, 178))
    glossTopShade(r, rad, [150, 70, 25])
    if fade > 0:
      pushClip(rect(knob.x + kw, r.y, r.x + r.w - knob.x - kw, r.h))
      text(tx, ty, label, withAlpha(color(140, 140, 140), int(255 * fade)), tst)
      # (the shine crossing the words: brighter in a band that moves along them)
      let period = 2200
      let p = float(ui.now mod period) / float(period)
      let bx = tx - dp(40) + int(p * float(lw + dp(80)))
      pushClip(rect(bx - dp(24), r.y, dp(48), r.h))
      text(tx, ty, label, withAlpha(white, int(235 * fade)), tst)
      popClip()
      popClip()
      wakeInShown(r, 33, "a shining label")
    let kr = float(dp(8))
    if flatLook():
      # (Harmony: white, a hairline round it)
      roundRect(knob, kr, white)
      roundFrame(knob, kr, 1, color(170, 172, 176))
    else:
      roundRectShaded(rect(knob.x, knob.y + 1, knob.w, knob.h), kr, withAlpha(black, 120), withAlpha(black, 120))
      roundRectShaded(knob, kr, color(252, 252, 252), color(196, 196, 198))
      pushClip(rect(knob.x, knob.y, knob.w, knob.h div 2))
      roundRect(inset(knob, 1), kr - 1, withAlpha(white, 120))
      popClip()
      roundFrame(knob, kr, 1, color(120, 120, 124))
    slideArrow(knob, if enabled: color(150, 150, 154) else: color(200, 200, 200))
  elif glassLook():
    let rad = float(h) / 2
    roundRect(r, rad, mixColor(th.window, th.text, if onDarkWindow(): 0.16 else: 0.08))
    if fade > 0:
      text(tx, ty, label, withAlpha(secondaryText(), int(255 * fade)), tst)
    let kc = if enabled: accentColor() else: th.gray
    roundRect(knob, float(kh) / 2, kc)
    slideArrow(knob, accentInk())
  else:
    fill(r, th.shadow)
    box(r, th.frame)
    if fade > 0: text(tx, ty, label, if fade > 0.5: th.text else: secondaryText(), tst)
    buttonFace(knob, st.grab >= 0)
    slideArrow(knob, th.text)
  if hit.focused: focusDots(inset(r, 2))
  if accessOn: accessNode(arButton, label, id = id, r = r, states = offIf(enabled))
  ui.lastId = id
  ui.lastRect = r

type BigTone* = enum
  ## A `bigButton`'s color.
  btGray,      ## the usual
  btGreen,     ## going on: Start, Call, Accept
  btRed,       ## stopping, ending, taking away: Stop, End, Delete
  btBlue       ## the highlight: Save, Done, Buy

proc bigButton*(label: string; tone = btGray; enabled = true; key = ""): bool =
  ## A button as wide as the row and tall for a thumb, for the one thing a screen is for --
  ## Start and Stop, Call, End, Pay. True when clicked (Space and Enter with the focus). Gloss:
  ## iOS 6's -- its color lit as glass in a dark frame, the label large and white; Glass: a
  ## flat capsule-cornered slab; Classic: a 3.1 push button, bold.
  let h = if fingers(): dp(52) else: max(dp(40), FontH + dp(18))
  let r = place(0, h, fill = true)
  let id = makeId(if key.len > 0: fnv(key, static(fnv("bigbutton:"))) else: fnv(label, static(fnv("bigbutton:"))))
  var hit = interact(id, r, enabled = enabled, holdToo = true)
  if enabled:
    spaceKey(id, hit)
    if hit.focused:
      ui.takesEnter = true
      if keyHit(KeyEnter): hit.clicked = true
  let base = if modernGlass():
               (case tone
                of btGray: color(139, 139, 139)
                of btGreen: color(29, 160, 73)       # (0.99.46: its white words 3.4 to 1, 2.7 before)
                of btRed: color(232, 58, 58)
                of btBlue: accentColor())
             else:
               (case tone
                of btGray: color(128, 128, 128)
                of btGreen: color(5, 150, 20)
                of btRed: color(178, 12, 14)
                of btBlue: glossTint(color(37, 98, 217)))
  var c = if enabled: base else: mixColor(base, th.window, 0.55)
  if hit.down: c = mixColor(c, black, 0.25)
  let gloss = glossLook()
  let lst = style(bold = true, size = if gloss and fingers(): 1.4 else: 1.15)
  var ink = white
  if gloss:
    # (a dark frame, the face inside it lit: its top half lighter, a hard edge at the middle)
    let rad = float(dp(12))
    roundRect(rect(r.x, r.y + 1, r.w, r.h), rad, withAlpha(white, if onDarkWindow(): 26 else: 120))
    roundRectShaded(r, rad, color(70, 70, 72), color(20, 20, 22))
    let f = inset(r, max(3, dp(4)))
    let fr = rad - float(max(3, dp(4)))
    glossTwoTone(f, fr, mixColor(c, white, 0.4), mixColor(c, white, 0.1), c,
                 mixColor(c, if tone == btGray: white else: black, 0.2))
    roundFrame(f, fr, 1, withAlpha(black, 110))
  elif modernGlass():
    # (a capsule lit from above, glowing in its color on the window; the gray one a pill of
    # glass, its label in the text's color)
    let pr = float(r.h) / 2
    if tone == btGray:
      if glassFx(): glassSurface(r, pr, if hit.down: mixColor(th.field, th.text, 0.1) else: th.field, lift = 3)
      else: glassPlate(r, pr, if hit.down: mixColor(th.field, th.text, 0.1) else: th.field)
      ink = if enabled: th.text else: th.gray
    else: glassBlue(r, pr, hit.down, c = c, glow = enabled)
  elif lumenLook():
    # (0.99.46: Windows 11's button, taller: the gray one its plain one, the others their color)
    if tone == btGray:
      lumenButton(r, hit.down, enabled and hovered(r), enabled = enabled)
      ink = if not enabled: th.gray elif hit.down: secondaryText() else: th.text
    else:
      let rad = lumenRadius(r, false)
      let f = if tone == btBlue: accentColor() else: c
      roundRect(r, rad, if hit.down: mixColor(f, th.window, 0.2) elif enabled and hovered(r): mixColor(f, th.window, 0.1) else: f)
      if tone == btBlue: ink = lumenOnAccent()
  elif glassLook():
    roundRect(r, float(dp(12)), c)
    if tone == btGray: ink = th.text
  else:
    buttonFace(r, hit.down)
    ink = if enabled: (case tone
                       of btGreen: readsOn(schemeOr(th.good, color(0, 128, 0)), th.face)
                       of btRed: readsOn(schemeOr(th.bad, color(170, 0, 0)), th.face)
                       of btBlue: th.select
                       of btGray: th.text)
          else: th.gray
  let l = ellipsizeKept(label, r.w - dp(16), lst)
  let lw = textWidth(l[], lst)
  let ly = r.y + (h - lineHeight(lst)) div 2 + (if hit.down and not glassLook(): 1 else: 0)
  if gloss: text(r.x + (r.w - lw) div 2, ly - 1, l[], withAlpha(black, 110), lst)
  text(r.x + (r.w - lw) div 2, ly, l[], ink, lst)
  if hit.focused: focusDots(inset(r, 3))
  if accessOn: accessNode(arButton, label, id = id, r = r, states = offIf(enabled))
  ui.lastId = id
  ui.lastRect = r
  hit.clicked

# ---- a slider standing up: an equalizer's band, a mixer's channel -------------------------------------

proc vslider*(v: var int; lo, hi: int; h = 0; label = ""; enabled = true;
              usual = low(int)): bool {.discardable.} =
  ## A slider standing up, bound to `v` in `lo..hi` -- `hi` at its top: an equalizer's band, a
  ## mixer's channel; `label` under it (a band's "125"). Drag its knob, or click along it; Up,
  ## Down, Page Up, Page Down, Home, End with the focus; the wheel while it has it. `h`: its
  ## height (0: 8 lines). Gloss: iOS 6's -- a track cut in, blue from its foot up to a round
  ## knob, gray to white above it; Glass and Classic their sliders' faces, standing. `usual`: what
  ## two quick presses on it bring back (an equalizer's 0, 0.99.52).
  ## True when `v` changed.
  let kd = if fingers(): dp(23) else: dp(17)
  let lst = style(size = 0.85)
  let lh = if label.len > 0: lineHeight(lst) + dp(4) else: 0
  let w = max(kd + dp(6), (if label.len > 0: textWidth(label, lst) + dp(4) else: 0))
  let r = place(w, (if h > 0: h else: FontH * 8) + lh)
  let id = idOf(v, "vslider:" & label)
  let track = rect(r.x, r.y + kd div 2, r.w, max(1, r.h - lh - kd))
  let hit = interact(id, rect(r.x, r.y, r.w, r.h - lh), enabled = enabled)
  let span = max(1, hi - lo)
  var nv = v
  if enabled:
    if usual in lo .. hi and pressedTwice(id): nv = usual
    elif hit.dragsAlong(id, dwUpDown):
      nv = lo + ((track.y + track.h - ui.my) * span + track.h div 2) div max(1, track.h)
    if hit.focused and canInput() and mouseIn(r) and ui.wheel != 0 and not ui.wheelUsed:
      ui.wheelUsed = true
      nv -= ui.wheel * max(1, span div 20)
    if hit.focused and canInput():
      let big = max(1, span div 10)
      case wayKey()
      of KeyUp, KeyRight: (inc nv; ui.keyUsed = true)
      of KeyDown, KeyLeft: (dec nv; ui.keyUsed = true)
      of KeyPageUp: (nv += big; ui.keyUsed = true)
      of KeyPageDown: (nv -= big; ui.keyUsed = true)
      of KeyHome: (nv = hi; ui.keyUsed = true)
      of KeyEnd: (nv = lo; ui.keyUsed = true)
      else: discard
  if accessOn and enabled and accessValueFor(id): nv = int(round(accessSet.num))
  nv = clamp(nv, lo, hi)
  if nv != v:
    v = nv
    result = true
  let cy = track.y + track.h - (clamp(v, lo, hi) - lo) * track.h div span
  let cx = r.x + r.w div 2
  if glossLook():
    let dark = onDarkWindow()
    let tk = if fingers(): dp(9) else: dp(7)
    let tr = rect(cx - tk div 2, track.y - tk div 2, tk, track.h + tk)
    let trad = float(tk) / 2
    let ti = inset(tr, 1)
    pushClip(rect(tr.x, cy, tr.w, max(0, tr.y + tr.h - cy)))
    if enabled:
      roundRectShaded(tr, trad, glossTint(color(30, 56, 107)), glossTint(color(97, 128, 183)))
      roundRectShaded(ti, trad - 1, glossTint(color(46, 89, 168)), glossTint(color(109, 159, 232)))
    else:
      roundRectShaded(tr, trad, color(120, 120, 120), color(160, 160, 160))
      roundRectShaded(ti, trad - 1, color(112, 112, 116), color(150, 150, 154))
    popClip()
    pushClip(rect(tr.x, tr.y, tr.w, max(0, cy - tr.y)))
    if dark:
      roundRect(tr, trad, black)
      roundRectShaded(ti, trad - 1, color(30, 30, 34), color(70, 72, 78))
    else:
      roundRectShaded(tr, trad, color(130, 130, 130), color(172, 172, 172))
      roundRectShaded(ti, trad - 1, color(184, 184, 184), white)
    popClip()
    let kcx = float(cx)
    let kcy = float(cy)
    disc(kcx, kcy + 1.5, float(kd) / 2, withAlpha(black, 77))
    disc(kcx, kcy, float(kd) / 2, if dark: black else: color(60, 60, 60))
    if hit.down: discShaded(kcx, kcy, float(kd) / 2 - 1, color(140, 140, 140), color(228, 228, 228))
    else: discShaded(kcx, kcy, float(kd) / 2 - 1, color(166, 166, 166), color(252, 252, 252))
    pushClip(rect(int(kcx) - kd, int(kcy) - kd, 2 * kd, kd div 2))
    ring(kcx, kcy, float(kd) / 2 - 1, 1, withAlpha(white, 178))
    popClip()
  elif lumenLook():
    # (0.99.46: WinUI's, standing)
    let tr = rect(cx - dp(2), track.y, dp(4), track.h)
    roundRect(tr, float(dp(2)), lumenColor(if enabled: liStrong else: liStrongOff))
    roundRect(rect(tr.x, cy, tr.w, tr.y + tr.h - cy), float(dp(2)), lumenAccent(false, false, enabled))
    lumenThumb(float(cx), float(cy), uint32(id), enabled and hovered(r), hit.down, enabled)
  elif glassLook():
    let tk = dp(4)
    let tr = rect(cx - tk div 2, track.y, tk, track.h)
    roundRect(tr, float(tk) / 2, mixColor(th.window, th.text, 0.12))
    if enabled: roundRect(rect(tr.x, cy, tk, tr.y + tr.h - cy), float(tk) / 2, accentColor())
    let knob = rect(cx - kd div 2, cy - kd div 2, kd, kd)
    disc(float(cx), float(cy) + 1, float(kd) / 2, withAlpha(black, 40))
    disc(float(cx), float(cy), float(kd) / 2, if hit.down: th.face else: th.field)
    ring(float(cx), float(cy), float(kd) / 2 - 0.5, 1, mixColor(th.window, th.text, 0.18))
    discard knob
  else:
    let chan = rect(cx - dp(2), track.y, dp(4), track.h)
    sunken(chan)
    let thumb = rect(r.x + (r.w - min(r.w, dp(22))) div 2, cy - dp(5), min(r.w, dp(22)), dp(11))
    buttonFace(thumb, hit.down, rounded = false, bevel = 1, hot = enabled and hovered(thumb))
  if label.len > 0:
    let lw = textWidth(label, lst)
    let ink = if glossLook() and not onDarkWindow(): glossTint(color(76, 86, 108)) else: th.gray
    text(r.x + (r.w - lw) div 2, r.y + r.h - lineHeight(lst), label, ink, lst)
  if hit.focused: focusDots(rect(r.x, r.y, r.w, r.h - lh))
  if accessOn:
    let k = accessNode(arSlider, label, value = $v, id = id, r = r, states = offIf(enabled))
    accessRange(k, lo.float, hi.float, v.float, 1.0)
  ui.lastId = id
  ui.lastRect = r

# ---- stars: a rating ------------------------------------------------------------------------------

proc starPoints(cx, cy, ro: float): seq[(float, float)] =
  ## (a five-pointed star round (`cx`, `cy`), its points `ro` out)
  let ri = ro * 0.42
  for k in 0 ..< 10:
    let a = -PI / 2 + float(k) * PI / 5
    let rr = if k mod 2 == 0: ro else: ri
    result.add (cx + cos(a) * rr, cy + sin(a) * rr)

var starsPress: tuple[id: Id; x, was: int; dragged: bool]

proc ratingStars*(v: var int; stars = 5; size = 0; enabled = true): bool {.discardable.} =
  ## A rating of 0 to `stars`: a tap or a click on a star gives that many (on the one it has
  ## again: none), a drag along them follows the finger; Left and Right, 0 to 9, Home and End
  ## with the focus. `size`: a star's height (0: a line's and a half; a finger's on a phone).
  ## Gloss: iOS 6's -- stars of the bars' slate blue, the empty ones dots; Glass the
  ## highlight's; Classic the text's. True when `v` changed.
  let d = if size > 0: size elif fingers(): dp(30) else: FontH * 3 div 2
  let r = place(stars * d, d)
  let id = idOf(v, "stars")
  var hit = interact(id, r, enabled = enabled)
  var nv = v
  if enabled:
    let k = clamp((ui.mx - r.x) div max(1, d) + 1, 1, stars)
    let drags = hit.dragsAlong(id)
    if ui.active == id and ui.mouseDown:
      if starsPress.id != id:
        starsPress = (id, ui.mx, v, false)
      elif drags and abs(ui.mx - starsPress.x) > dp(4):
        starsPress.dragged = true
      if starsPress.dragged: nv = k
    if hit.clicked:
      # (a tap: that many -- on the one it has, none; a drag ended: where it ended)
      nv = if not starsPress.dragged and k == starsPress.was: 0 else: k
    if not ui.mouseDown: starsPress.id = Id(0)
    if hit.focused and canInput():
      case wayKey()
      of KeyLeft, KeyDown: (dec nv; ui.keyUsed = true)
      of KeyRight, KeyUp: (inc nv; ui.keyUsed = true)
      of KeyHome: (nv = 0; ui.keyUsed = true)
      of KeyEnd: (nv = stars; ui.keyUsed = true)
      else: discard
      for c in ui.typed:
        if c in {'0' .. '9'}: nv = ord(c) - ord('0')
  if accessOn and enabled and accessValueFor(id): nv = int(round(accessSet.num))
  nv = clamp(nv, 0, stars)
  if nv != v:
    v = nv
    result = true
  let full = if glossLook(): (if onDarkWindow(): color(200, 206, 220) else: glossTint(color(76, 86, 108)))
             elif glassLook(): accentColor()
             else: th.text
  let empty = if glossLook(): mixColor(full, th.window, 0.55) else: mixColor(th.window, th.text, 0.3)
  beginKeepSides(r)
  for i in 0 ..< stars:
    let cx = float(r.x + i * d) + float(d) / 2
    let cy = float(r.y) + float(d) / 2
    let on = i < v
    let c = if enabled: (if on: full else: empty) else: mixColor(th.window, th.gray, 0.5)
    if on or not glossLook():
      if glossLook() and not onDarkWindow(): polygon(starPoints(cx, cy + 1, float(d) * 0.42), withAlpha(white, 160))
      polygon(starPoints(cx, cy, float(d) * 0.42), c)
      if not on and not glossLook():
        polygon(starPoints(cx, cy, float(d) * 0.42 - max(1.2, float(dp(1)) + 0.2)), th.window)
    else:
      disc(cx, cy, max(1.5, float(d) / 14), c)        # (iOS 6's: a dot where a star is not)
  endKeepSides()
  if hit.focused: focusDots(inset(r, 1))
  if accessOn:
    let k = accessNode(arSlider, "Rating", value = $v & " of " & $stars, id = id, r = r,
                       states = offIf(enabled))
    accessRange(k, 0, stars.float, v.float, 1.0)
  ui.lastId = id
  ui.lastRect = r

# ---- a list being edited: rows deleted, put in order ----------------------------------------------

type
  RowEditKind* = enum
    ## What was done to an `editRow`.
    reNone,      ## nothing
    reDelete,    ## delete it: its red minus, then Delete (the Delete key with the focus)
    reMove       ## move it from `index` to `to`: its grip dragged (Alt+Up, Alt+Down)
  RowEdit* = object
    ## What `editRow` says was done.
    kind*: RowEditKind
    index*, to*: int

var
  rowDrag: tuple[gid: Id; on: bool; src, to, grabY, h, frame: int; r: Rect;
                 title, detail, subtitle, glyph: string; tint: Color; picture: Bitmap;
                 deletable, movable: bool; keys: bool; since, count: int]
    # (`grabY`: how far down the row the pointer took it; `keys`: picked up by Space, moved by
    # the arrows; `since`: when it was taken, for its lift)
  rowDeleting: tuple[gid: Id; index: int; frame: int]

proc gripLines(r: Rect; c: Color) =
  ## (the handle a row is moved by: Gloss's three lines, as then; the newer looks' six dots,
  ## two by three, as a grip is drawn now -- 0.93)
  if glassLook() and not glossLook():
    let d = max(2.0, float(dp(3)))
    let gx = float(dp(6))
    let gy = float(dp(6))
    let cx = float(r.x) + float(r.w) / 2
    let cy = float(r.y) + float(r.h) / 2
    for i in 0 .. 1:
      for j in 0 .. 2:
        disc(cx + (float(i) - 0.5) * gx, cy + float(j - 1) * gy, d / 2, c)
    return
  let w = min(r.w - dp(4), dp(18))
  let x = r.x + (r.w - w) div 2
  let t = max(1, dp(2))
  let gap = max(t + 2, dp(5))
  let y0 = r.y + r.h div 2 - gap - t div 2
  for k in 0 .. 2: fill(rect(x, y0 + k * gap, w, t), c)

proc rowSay(kind: string; title: string; at, count: int) =
  ## (what a screen reader hears as a row is moved by the keys, 0.93: picked up, each step,
  ## dropped, put back)
  if not accessOn: return
  let msg = case kind
            of "grab": tr("Picked up $1, position $2 of $3.")
            of "move": tr("$1, position $2 of $3.")
            of "drop": tr("Dropped $1 at position $2 of $3.")
            else: tr("Moved $1 back to position $2 of $3.")
  accessAnnounce(strutils.`%`(msg, [title, $(at + 1), $count]))

proc editRowParts(r: Rect; deletable, movable, confirming: bool):
    tuple[minus, grip, del: Rect; x, endX: int] =
  ## (where a row's parts are: its minus, its grip, its Delete, its text between)
  let pad = tableRowPad()
  let d = if fingers(): dp(23) else: max(dp(18), FontH + dp(2))
  result.x = r.x + pad
  result.endX = r.x + r.w - pad
  if deletable:
    result.minus = rect(r.x + pad, r.y + (r.h - d) div 2, d, d)
    result.x = result.minus.x + d + dp(10)
  if movable:
    let gw = if fingers(): dp(36) else: dp(28)
    result.grip = rect(r.x + r.w - gw, r.y, gw, r.h)
    result.endX = result.grip.x - dp(4)
  if confirming:
    let st = style(bold = true)
    let bw = textWidth(tr("Delete"), st) + dp(22)
    let bh = min(r.h - dp(12), max(FontH + dp(10), dp(30)))
    result.del = rect(result.endX - bw, r.y + (r.h - bh) div 2, bw, bh)
    result.endX = result.del.x - dp(8)

proc editRowFace(r: Rect; title, detail, subtitle, glyph: string; tint: Color; picture: Bitmap;
                 deletable, movable, confirming, delDown, minusDown: bool; ink, sub, link: Color;
                 gripLit = false) =
  ## (a row's face as it is edited: the minus, the icon, the text, the Delete, the grip)
  let p = editRowParts(r, deletable, movable, confirming)
  if deletable:
    roundFace(float(p.minus.x) + float(p.minus.w) / 2, float(p.minus.y) + float(p.minus.h) / 2,
              p.minus.w, rkRemove, minusDown, true, upright = confirming)
  var x = p.x
  if glyph.len > 0: rowGlyph(r, x, glyph, tint, false, ink)
  if picture != nil and picture.w > 0:
    let d = r.h - dp(10)
    let pr = rect(x, r.y + dp(5), d, d)
    masked(pr, float(if glassLook(): dp(5) else: 0)):
      drawBitmap(pr, picture)
    x += d + dp(10)
  var endX = p.endX
  if confirming:
    let st = style(bold = true)
    let dr = p.del
    if glossLook():
      glossBarButton(dr, delDown, destructive = true)
      let lw = labelWidth(tr("Delete"), st)
      let ly = dr.y + (dr.h - lineHeight(st)) div 2
      drawLabel(dr.x + (dr.w - lw) div 2, ly - 1, tr("Delete"), withAlpha(black, 102), st)
      drawLabel(dr.x + (dr.w - lw) div 2, ly, tr("Delete"), white, st)
    else:
      let red = schemeOr(th.bad, color(200, 30, 40))
      if glassLook(): roundRect(dr, float(dp(8)), if delDown: mixColor(red, black, 0.2) else: red)
      else: buttonFace(dr, delDown, 1)
      let lw = labelWidth(tr("Delete"), st)
      drawLabel(dr.x + (dr.w - lw) div 2, dr.y + (dr.h - FontH) div 2, tr("Delete"),
                if glassLook(): badgeInk(red) else: red, st)
  elif detail.len > 0:
    let dw = textAtEnd(endX, r.y + (r.h - FontH) div 2, detail, max(dp(30), (endX - x) div 2), link)
    endX -= dw + dp(10)
  let bold = glossLook()
  if subtitle.len > 0:
    let y0 = r.y + (r.h - 2 * FontH - dp(2)) div 2
    textEllipsized(x, y0, title, endX - x, ink, bold)
    textEllipsized(x, y0 + FontH + dp(2), subtitle, endX - x, sub)
  else:
    textEllipsized(x, r.y + (r.h - FontH) div 2, title, endX - x, ink, bold)
  if movable:
    gripLines(p.grip, if glossLook(): color(150, 150, 150)
                      elif gripLit: mixColor(th.field, th.fieldText, 0.75)
                      else: mixColor(th.field, th.fieldText, 0.4))

proc editRow*(title: string; index: int; detail = ""; subtitle = ""; glyph = ""; tint = Color();
              picture: Bitmap = nil; deletable = true; movable = true; key = ""): RowEdit =
  ## A row of a `tableGroup` while its list is edited, as a phone's: a red minus at its start
  ## -- tapped, it turns up and a Delete button comes at the row's end; tapped, the row is to be
  ## deleted --, a grip at its end to drag it up or down the list (the rows round it make way;
  ## let go, it is to be moved there). `index`: its place in the list, 0 at the top -- the rows
  ## in the order they are, one `editRow` each. It returns what was done (`RowEdit`): the app
  ## deletes or moves the row in its list -- after the loop that draws them: a list changed while `for`
  ## goes through it ends the app. With the focus: Delete deletes, Alt+Up and Alt+Down
  ## move it. `deletable`, `movable`: its minus, its grip. Gloss: iOS 6's -- the shining red
  ## minus, the red Delete, the gray grip lines; the other looks their own.
  let two = subtitle.len > 0
  let slot = place(0, tableRowH(two), fill = true)
  let gid = if tableGroups.len > 0: tableGroups[^1].id else: Id(0)
  let count = if tableGroups.len > 0: max(tableGroups[^1].rowsBefore, index + 1) else: index + 1
  let id = Id(mixId(uint32(gid), (if key.len > 0: fnv(key, static(fnv("editrow:"))) else: fnv(title, static(fnv("editrow:"))))))
  if rowDrag.on and rowDrag.frame < ui.frameNo - 1: rowDrag.on = false     # (the list went away)
  let dragging = rowDrag.on and rowDrag.gid == gid
  # (a drag going on: this row the one dragged, or one making way for it)
  if dragging and index == rowDrag.src:
    rowDrag.frame = ui.frameNo
    rowDrag.count = count
    if tableGroups.len > 0: inc tableGroups[^1].rows
    rowDrag.r = slot
    if rowDrag.keys:
      # (picked up by Space: the arrows move it, Space or Enter drops it, Esc puts it back --
      # each step said to a screen reader; it keeps the focus meanwhile)
      let kr = rect(slot.x, slot.y + (rowDrag.to - rowDrag.src) * rowDrag.h, slot.w, slot.h)
      discard interact(id, kr)
      if ui.focus != id:
        rowDrag.on = false
      elif canInput() and not ui.keyUsed:
        if ui.key in {KeyUp, KeyDown}:
          let t = clamp(rowDrag.to + (if ui.key == KeyUp: -1 else: 1), 0, count - 1)
          ui.keyUsed = true
          if t != rowDrag.to:
            rowDrag.to = t
            rowSay("move", title, t, count)
        elif ui.key in {KeySpace, KeyEnter}:
          ui.keyUsed = true
          rowDrag.on = false
          rowSay("drop", title, rowDrag.to, count)
          if rowDrag.to != rowDrag.src: result = RowEdit(kind: reMove, index: rowDrag.src, to: rowDrag.to)
        elif ui.key == KeyEsc:
          ui.keyUsed = true
          rowDrag.on = false
          rowSay("cancel", title, rowDrag.src, count)
      ui.redraw = true
    elif ui.mouseDown:
      # (where it goes: its place in the list as far down as the row under the finger is -- the
      # page scrolling under it near its edges -- each row it passes the middle of making way)
      let top = ui.my - rowDrag.grabY
      rowDrag.to = clamp(rowDrag.src + int(round((top - slot.y).float / max(1, rowDrag.h).float)), 0, count - 1)
      ui.dragsActive = true
      noteEdgeDrag()
      ui.redraw = true
    else:
      rowDrag.on = false
      if rowDrag.to != rowDrag.src: result = RowEdit(kind: reMove, index: rowDrag.src, to: rowDrag.to)
      ui.redraw = true
    ui.lastId = id
    ui.lastRect = slot
    return
  var r = slot
  if dragging:
    let (a, b) = (rowDrag.src, rowDrag.to)
    if a < b and index > a and index <= b: r.y -= rowDrag.h
    elif b < a and index >= b and index < a: r.y += rowDrag.h
  if rowDeleting.frame < ui.frameNo - 1: rowDeleting.gid = Id(0)
  let confirming = rowDeleting.gid == gid and rowDeleting.index == index and not dragging
  if confirming: rowDeleting.frame = ui.frameNo
  let p = editRowParts(r, deletable, movable, confirming)
  var mh, dh, gh: Hit
  if deletable and not dragging:
    mh = interact(id + 1, inset(p.minus, -dp(8)), focusable = false)
    if mh.clicked:
      if confirming: rowDeleting.gid = Id(0)
      else: rowDeleting = (gid, index, ui.frameNo)
  if movable and not dragging:
    gh = interact(id + 3, p.grip, focusable = false)
    if gh.down and ui.mouseDown and ui.active == id + 3:
      rowDrag = (gid, true, index, index, ui.my - slot.y, slot.h, ui.frameNo, slot, title, detail, subtitle,
                 glyph, tint, picture, deletable, movable, false, ui.now, count)
      rowDeleting.gid = Id(0)
      ui.redraw = true
  if confirming:
    # (after the grip: the Delete that came at the row's end is on top of it, 0.99.3)
    dh = interact(id + 2, p.del, focusable = false)
    if dh.clicked:
      rowDeleting.gid = Id(0)
      result = RowEdit(kind: reDelete, index: index, to: index)
  var hit = interact(id, r, whole = true)
  if movable and not dragging and count > 1:
    # (a way to move it without dragging -- a right click, a long press, the menu key: up, down,
    # to the top, to the foot, 0.94)
    contextMenu:
      if menuItem("Move &Up", enabled = index > 0):
        result = RowEdit(kind: reMove, index: index, to: index - 1)
      if menuItem("Move &Down", enabled = index + 1 < count):
        result = RowEdit(kind: reMove, index: index, to: index + 1)
      menuSeparator()
      if menuItem("Move to &Top", enabled = index > 0):
        result = RowEdit(kind: reMove, index: index, to: 0)
      if menuItem("Move to &Bottom", enabled = index + 1 < count):
        result = RowEdit(kind: reMove, index: index, to: count - 1)
  if hit.clicked and confirming and not dh.clicked: rowDeleting.gid = Id(0)   # (a tap beside it: not deleted)
  if hit.focused and canInput():
    if keyHit(KeyDelete) and deletable: result = RowEdit(kind: reDelete, index: index, to: index)
    elif movable and not dragging and not ui.keyUsed and ui.key == KeySpace and
         ui.mods * {AltPressed, CtrlPressed, GuiPressed} == {}:
      # (Space picks it up: the arrows move it, Space drops it, Esc puts it back -- 0.93)
      ui.keyUsed = true
      rowDrag = (gid, true, index, index, 0, slot.h, ui.frameNo, slot, title, detail, subtitle,
                 glyph, tint, picture, deletable, movable, true, ui.now, count)
      rowDeleting.gid = Id(0)
      rowSay("grab", title, index, count)
      ui.redraw = true
    elif ui.key == KeyUp and AltPressed in ui.mods and movable and index > 0:
      ui.keyUsed = true
      result = RowEdit(kind: reMove, index: index, to: index - 1)
    elif ui.key == KeyDown and AltPressed in ui.mods and movable and index + 1 < count:
      ui.keyUsed = true
      result = RowEdit(kind: reMove, index: index, to: index + 1)
  let (_, _, ink, sub, link) = rowFrame(r, false)
  editRowFace(r, title, detail, subtitle, glyph, tint, picture, deletable, movable, confirming,
              dh.down, mh.down, ink, sub, link, gripLit = gh.showsHover or gh.down)
  if hit.focused: focusDots(inset(r, 2))
  if accessOn:
    accessNode(arListItem, title, value = detail, id = id, r = r,
               help = "Delete deletes it; Alt+Up and Alt+Down move it")
    if deletable: accessNode(arButton, "Delete " & title, id = id + 2, r = p.minus)
  ui.lastId = id
  ui.lastRect = r

proc floatingRow(gid: Id; g: Rect) =
  ## (the row being dragged, over the others of its group, under the finger -- moved by the
  ## keys, at its new place; where it will land a dashed outline. The newer looks lift it: a
  ## card a little bigger than the row, a soft shadow under it, 0.93)
  if not (rowDrag.on and rowDrag.gid == gid and rowDrag.frame == ui.frameNo): return
  var r = rowDrag.r
  let spot = rect(r.x, r.y + (rowDrag.to - rowDrag.src) * rowDrag.h, r.w, r.h)
  r.y = if rowDrag.keys: spot.y
        else: clamp(ui.my - rowDrag.grabY, g.y, max(g.y, g.y + g.h - r.h))
  let phone = glassLook()         # (Gloss's too, 0.95: its corners its grouped rows')
  if phone:
    # (the place it will land: a dashed outline, the rows round it making way)
    let pr = inset(spot, dp(4))
    dashedRoundFrame(pr, float(min(if glossLook(): dp(8) else: dp(12), pr.h div 2)),
                     float(max(1, dp(1))) * 1.5, mixColor(th.field, th.fieldText, 0.3))
    let t = if motionMs() > 0: easedSince(rowDrag.since, motionMs()) else: 1.0
    let grow = int(round(float(dp(4)) * t))
    let lr = rect(r.x - grow, r.y - grow div 2, r.w + 2 * grow, r.h + grow)
    let rad = float(min(if glossLook(): dp(9) else: dp(14), lr.h div 2))
    let dark = onDarkWindow()
    softRoundRect(rect(lr.x, lr.y + int(float(dp(6)) * t), lr.w, lr.h), rad, float(dp(18)) * t + 1,
                  withAlpha(black, int(float(if dark: 140 else: 60) * t)))
    let (rr, sm) = smoothShape(lr, rad)
    roundRect(lr, rr, th.field, sm)
    if not dark: roundFrame(lr, rr, 1, withAlpha(th.fieldText, 18), sm)
  else:
    fill(rect(r.x + 1, r.y + r.h, r.w - 2, dp(3)), withAlpha(black, 40))
    fill(rect(r.x, r.y - 1, r.w, 1), withAlpha(black, 30))
    fill(r, th.field)
    hline(r.x, r.y, r.w, mixColor(th.field, th.fieldText, 0.14))
    hline(r.x, r.y + r.h - 1, r.w, mixColor(th.field, th.fieldText, 0.14))
  if rowDrag.keys and ui.focusCues: focusDots(inset(r, 1))
  editRowFace(r, rowDrag.title, rowDrag.detail, rowDrag.subtitle, rowDrag.glyph, rowDrag.tint,
              rowDrag.picture, rowDrag.deletable, rowDrag.movable, false, false, false, th.fieldText,
              th.gray, if glossLook(): glossDetail() else: th.gray, gripLit = true)

# ---- Cover Flow: covers in a row, the one in the middle facing you --------------------------------

type FlowState = object
  at: float          # (where it is: the cover in the middle, between two while it moves)
  grabbing: bool
  grabX: int
  grabAt: float
  t: int
  vel: float

var
  flows: Table[Id, FlowState]
  flipped: Table[pointer, (uint64, Bitmap)]     # (each cover upside down, for the floor)

proc flippedOf(b: Bitmap): Bitmap =
  ## (`b` upside down: made once, again when it changed)
  let k = cast[pointer](b)
  let have = flipped.getOrDefault(k)
  if have[1] != nil and have[0] == stampOf(b) and have[1].w == b.w and have[1].h == b.h: return have[1]
  if flipped.len > 64: flipped.clear()
  result = newBitmap(b.w, b.h)
  for y in 0 ..< b.h:
    copyMem(addr result.px[y * b.w], unsafeAddr b.px[(b.h - 1 - y) * b.w], b.w * 4)
  result.changed()
  flipped[k] = (stampOf(b), result)

proc coverFlow*(covers: openArray[Bitmap]; sel: var int; titles: openArray[string] = [];
                subtitles: openArray[string] = []; h = 0; key = ""): int =
  ## Covers in a row, the chosen one (`sel`) in the middle facing you, the others turned away to
  ## its sides and shining on the floor under them -- the music player's Cover Flow: drag or
  ## flick them along, tap one at a side to bring it to the middle, Left and Right, Home and End
  ## with the focus; the middle one's title and subtitle under it. `covers`: the pictures (nil:
  ## a plain square). It returns the cover tapped, or Enter pressed on, in the middle (-1 none).
  ## `h`: its height (0: as the room and the width allow).
  result = -1
  let n = covers.len
  let r = place(0, if h > 0: h else: max(dp(160), min(remainingH(), cellRoom() * 11 div 20)), fill = true)
  let id = idOfLabel("coverflow:", key)
  var hit = interact(id, r)
  var fs = flows.getOrDefault(id, FlowState(at: float(sel), t: ui.now))
  if n == 0:
    fill(r, black)
    flows[id] = fs
    return
  sel = clamp(sel, 0, n - 1)
  let tst = style(bold = true)
  let textH = 2 * FontH + dp(10)
  let side = max(dp(40), min((r.h - textH - dp(10)) * 100 div 135, r.w * 9 div 20))
  let step = max(dp(8), side * 2 div 7)          # (how far apart the turned ones are)
  let dt = float(clamp(ui.now - fs.t, 0, 100))
  fs.t = ui.now
  # the finger, the mouse: dragged along, flicked; a tap at a side, the cover there
  if hit.down and ui.mouseDown and ui.active == id:
    let mine = hit.dragsAlong(id)
    if not fs.grabbing:
      fs.grabbing = true
      fs.grabX = ui.mx
      fs.grabAt = fs.at
      fs.vel = 0
    elif mine:
      let prev = fs.at
      fs.at = clamp(fs.grabAt - float(ui.mx - fs.grabX) / float(step), -0.4, float(n - 1) + 0.4)
      if dt > 0: fs.vel = fs.vel * 0.5 + 0.5 * (fs.at - prev) / dt
  elif fs.grabbing:
    fs.grabbing = false
    if abs(fs.at - fs.grabAt) > 0.15:
      sel = clamp(int(round(fs.at + fs.vel * 200)), 0, n - 1)
    elif hit.clicked:
      let off = ui.mx - (r.x + r.w div 2)
      if abs(off) <= side div 2: result = sel
      else:
        # (the cover there: the first beside it 0.62 of a side out, the next a step further each)
        let k = 1 + max(0, (abs(off) - side * 62 div 100 + step div 2) div step)
        sel = clamp(sel + (if off > 0: k else: -k), 0, n - 1)
    fs.vel = 0
  if hit.focused and canInput():
    ui.takesEnter = true
    if keyHit(wayKey(KeyLeft)): sel = max(0, sel - 1)
    elif keyHit(wayKey(KeyRight)): sel = min(n - 1, sel + 1)
    elif keyHit(KeyHome): sel = 0
    elif keyHit(KeyEnd): sel = n - 1
    elif keyHit(KeyEnter): result = sel
  # (it glides to the chosen one)
  if not fs.grabbing:
    let goal = float(sel)
    fs.at += (goal - fs.at) * (1 - exp(-dt / 70))
    if abs(goal - fs.at) < 0.002: fs.at = goal
    else: wakeInShown(r, 15, "a cover flow gliding")
  flows[id] = fs
  # drawing: black, the covers farthest first, the middle one last
  fill(r, black)
  pushClip(r)
  let cx = r.x + r.w div 2
  let top = r.y + dp(6)
  let floorY = top + side
  let rh = side * 35 div 100
  var order: seq[int]
  for i in 0 ..< n:
    if abs(float(i) - fs.at) < 9: order.add i
  order.sort(proc (p, q: int): int = cmp(abs(float(q) - fs.at), abs(float(p) - fs.at)))
  for i in order:
    block drawIt:
      let off = float(i) - fs.at                  # (-1 the one to the left, 1 to the right)
      let a = clamp(abs(off), 0, 1)               # (how far turned: 0 facing, 1 turned away)
      let sgn = if off < 0: -1.0 else: 1.0
      let mid = float(cx) + sgn * (a * float(side) * 0.62 + max(0.0, abs(off) - 1) * float(step))
      let w = float(side) * (1 - 0.62 * a)        # (its width, foreshortened)
      let x0 = mid - w / 2
      if x0 > float(r.x + r.w) or x0 + w < float(r.x): break drawIt
      let b = covers[i]
      let fb = if b != nil: flippedOf(b) else: nil
      # (its near edge full height, its far edge shorter: in strips)
      let strips = if a < 0.02: 1 else: clamp(int(w) div 3, 4, 24)
      for s in 0 ..< strips:
        let f0 = float(s) / float(strips)
        let f1 = float(s + 1) / float(strips)
        let far = if off < 0: 1 - (f0 + f1) / 2 else: (f0 + f1) / 2     # (0 near edge, 1 far)
        let hh = max(1, int(float(side) * (1 - 0.22 * a * far)))
        let sx0 = int(x0 + w * f0)
        let sx1 = max(sx0 + 1, int(x0 + w * f1))
        let yt = floorY - hh
        let dw = max(1, int(w))
        pushClip(rect(sx0, yt, sx1 - sx0, hh))
        if b != nil: drawBitmap(rect(int(x0), yt, dw, hh), b)
        else:
          fill(rect(int(x0), yt, dw, hh), color(70, 74, 82))
          fill(rect(int(x0) + 1, yt + 1, dw - 2, hh - 2), color(40, 42, 48))
        if a > 0: fill(rect(sx0, yt, sx1 - sx0, hh), withAlpha(black, int(110 * a)))
        popClip()
        # (the floor's reflection: the cover upside down under it, fading)
        pushClip(rect(sx0, floorY + 1, sx1 - sx0, min(hh, rh)))
        if fb != nil: drawBitmap(rect(int(x0), floorY + 1, dw, hh), fb)
        else: fill(rect(int(x0), floorY + 1, dw, hh), color(40, 42, 48))
        popClip()
      roundRectShaded(rect(int(x0), floorY + 1, max(1, int(w)), rh), 0, withAlpha(black, 150), black)
  popClip()
  let ty = floorY + rh + dp(4)
  let t = if sel < titles.len: titles[sel] else: ""
  let st = if sel < subtitles.len: subtitles[sel] else: ""
  if t.len > 0:
    let tt = ellipsizeKept(t, r.w - dp(20), tst)
    text(cx - textWidth(tt[], tst) div 2, min(ty, r.y + r.h - textH), tt[], white, tst)
  if st.len > 0:
    let ss = ellipsize(st, r.w - dp(20))
    text(cx - textWidth(ss) div 2, min(ty, r.y + r.h - textH) + FontH + dp(3), ss, color(170, 170, 176))
  if hit.focused: focusDots(inset(r, 2))
  if accessOn:
    accessNode(arListItem, (if t.len > 0: t else: "Cover " & $(sel + 1)), value = st, id = id, r = r,
               help = $(sel + 1) & " of " & $n & "; Left and Right go along, Enter opens it")
  ui.lastId = id
  ui.lastRect = r

# ---- the About box as a phone's page ---------------------------------------------------------------

var aboutCopiedAt = -1_000_000   # (when its Copy Info was tapped)

proc wordsRows(items: openArray[string]; bullet: bool) =
  ## (rows of words in a `tableGroup`, each wrapped -- a paragraph's text --, a dot before each
  ## when `bullet`)
  withTextStyle(style(read = true)):
    let pad = tableRowPad()
    let dot = if bullet: dp(16) else: 0
    for it in items:
      let w = available()
      let t = tr(it)
      let lines = wrapLines(t, max(dp(40), w - 2 * pad - dot))
      let h = max(tableRowH(false), lines.len * FontH + dp(18))
      let r = place(0, h, fill = true)
      let f = rowFrame(r, false)
      var y = r.y + (r.h - lines.len * FontH) div 2
      # (a right-to-left one -- Arabic -- set from the right, its dot at the right)
      let rtl = textIsRtl(t) and not ui.rtl
      let room = rect(r.x + pad + (if rtl: 0 else: dot), r.y, r.w - 2 * pad - dot, r.h)
      if bullet:
        let s = float(max(dp(3), 3))
        let dx = if rtl: r.x + r.w - pad - dp(4) else: r.x + pad + dp(4)
        disc(float(dx), float(y + FontH div 2), s, if glossLook(): glossDetail() else: accentColor())
      for ln in lines:
        text(lineStart(room, textWidth(ln), rtl), y, ln, f.ink)
        y += FontH
      if accessOn: accessNode(arLabel, tr(it), id = 0, r = r)

proc phoneAbout(open: var bool; a: AboutShown) =
  ## (`aboutBox` on a phone or a tablet: a page -- the icon large over the name, the version and
  ## what it is for; then groups: the version, who made it, the website and the e-mail; what it
  ## is; What's New; Credits; This Device; Copy Info)
  dialog(open, "About " & a.app, 460):
    # the icon, the name, the version, the tagline
    let d = if fingers(): dp(84) else: dp(72)
    let big = style(bold = true, size = 1.6)
    let hr = place(0, dp(14) + d + dp(10) + lineHeight(big) + FontH + dp(4) +
                      (if a.tagline.len > 0: FontH + dp(2) else: 0) + dp(6), fill = true)
    let ic = rect(hr.x + (hr.w - d) div 2, hr.y + dp(14), d, d)
    let gloss = glossLook()
    let rad = if gloss: float(d) * 0.18 else: float(d) * 0.22
    if gloss:
      roundRect(rect(ic.x, ic.y + 2, ic.w, ic.h), rad, withAlpha(black, 70))
      roundRect(rect(ic.x, ic.y + 1, ic.w, ic.h), rad, withAlpha(black, 60))
    else: softShadow(ic, rad, 6)
    if a.pic != nil and a.pic.w > 0:
      masked(ic, rad):
        drawBitmap(ic, a.pic)
    else:
      let base = accentColor()
      if flatLook(): roundRect(ic, rad, base)       # (Harmony: one color)
      else: roundRectShaded(ic, rad, mixColor(base, white, 0.25), mixColor(base, black, 0.2))
      let g = if a.glyph.len > 0: a.glyph else: nfWindowMaximize
      let gs = style(size = float(d) / 22)
      text(ic.x + (d - textWidth(g, gs)) div 2, ic.y + (d - lineHeight(gs)) div 2, g, white, gs)
    if gloss:
      # (the shine of an icon of then: its top half)
      pushClip(rect(ic.x, ic.y, ic.w, ic.h * 47 div 100))
      roundRect(ic, rad, withAlpha(white, 64))
      popClip()
      roundFrame(ic, rad, 1, withAlpha(black, 46))
    var y = ic.y + d + dp(10)
    let name = ellipsize(a.app, hr.w - dp(16), big)
    text(hr.x + (hr.w - textWidth(name, big)) div 2, y, name, th.text, big)
    y += lineHeight(big)
    if a.version.len > 0:
      let v = tr("Version ") & a.version
      text(hr.x + (hr.w - textWidth(v)) div 2, y, v, secondaryText())
    y += FontH + dp(2)
    if a.tagline.len > 0:
      let t = ellipsize(tr(a.tagline), hr.w - dp(16))
      text(hr.x + (hr.w - textWidth(t)) div 2, y, t, secondaryText())
    if accessOn:
      accessNode(arHeading, a.app & (if a.version.len > 0: " " & a.version else: ""), id = 0, r = hr,
                 help = a.tagline)
    # who made it, where to write
    tableGroup(""):
      if a.version.len > 0: discard tableRow("Version", a.version, key = "about-version")
      discard tableRow("Developer", RetroDeveloper, key = "about-dev")
      if tableRow("Website", RetroWebsite, taChevron, key = "about-web").clicked:
        discard openUrl("https://" & RetroWebsite)
      if tableRow("Email", RetroEmail, taChevron, key = "about-mail").clicked:
        discard openUrl("mailto:" & RetroEmail)
      if a.url.len > 0 and tableRow("More", a.url, taChevron, key = "about-url").clicked:
        discard openUrl(a.url)
    if a.lines.len > 0:
      tableGroup("About"):
        wordsRows(a.lines, false)
    if a.whatsNew.len > 0:
      tableGroup(tr("What's New") & (if a.version.len > 0: " " & tr("in") & " " & a.version else: "")):
        wordsRows(a.whatsNew, true)
    if a.credits.len > 0:
      tableGroup("Credits"):
        wordsRows(a.credits, false)
    tableGroup("This Device"):
      for (k, v) in a.facts:
        if k in ["Version", "Developer"]: continue      # (above)
        discard tableRow(k, v, key = "about-fact:" & k)
    let copied = ui.now - aboutCopiedAt < 1500
    tableGroup("", "What it runs on, as text: for a report of a fault."):
      if tableButton(if copied: "Copied" else: "Copy Info"):
        putClipboardText(a.info)
        aboutCopiedAt = ui.now
        wakeIn(1600)

when defined(android) or defined(ios) or not (defined(retroLean) or defined(retroTiny)):
  # (0.99.47: a desktop's smallest builds have the dialog alone: 58 KB)
  aboutPhone = phoneAbout
