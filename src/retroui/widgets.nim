## The standard widgets, drawn and behaving like Windows 3.1, by mouse,
## keyboard and finger:
##
## - text: `label`, `paragraph`, `separator`, `image`, `canvas`
## - buttons and choices: `button`, `checkbox`, `radio`, `combo`, `listbox`
## - text boxes: `edit`, `editArea` (`editAt` for widgets made of one)
## - values: `slider`, `spin`, `progress`, `vscroll`, `hscroll`
## - containers: `group`, `tabs`, `tabStrip`, `scrollPanel`, `dialog`,
##   `msgBox`
## - bars and menus: `menubar` / `menu` / `menuItem` / `submenu`,
##   `contextMenu`, `popupMenu`, `toolbar` / `toolButton`, `statusbar`,
##   `captionBar` (and the Windows 3.1 window frame on desktops:
##   `frameLayout`, `framePartAt`, `sizingBorder`)
## - the pieces they are made of: `buttonFace`, `raised`, `sunken`,
##   `checkbox`, `radioDisc`, `arrow`, `scrollbarAt`, `focusDots`

from otshape import syllableSign, joinsNext, scriptOf, syllabic   # (0.99.48: India's letters: a caret's steps)
import std/[strutils, tables, math, hashes, monotimes, times]
from std/os import getEnv
import std/unicode except strip   # (its strip cuts letters: docs/nim-bugs.md)
import uirelays/input
import core, lumen, nerdicons, pixelicons, busy, memwatch, lru, spellhook
export lumen   # (0.99.46: the Lumen look's parts)
from typeset import bidiInfo, visualOrderOf, isMark, shownRtl, plainLetters, joinsAt, plainAscii, textIsRtl

template th: untyped = ui.theme

proc glyphWords(g: string): string {.nimcall.} =
  ## (an icon font's glyph as words a screen reader says: its name in `nerdIconNames` --
  ## "FolderOpen" read "Folder open", in the app's language when its words have it (`tr`); ""
  ## when it is not one, 0.94)
  for (n, c) in nerdIconNames:
    if c == g:
      var name = n
      if name.len > 1 and name[^1] == 'O' and name[^2] in {'a'..'z'}: name.setLen(name.len - 1)
      for i, ch in name:
        if i > 0 and ch in {'A'..'Z'}:
          result.add ' '
          result.add toLowerAscii(ch)
        else: result.add ch
      result = tr(result)
      return

when not defined(retroTiny): glyphName = glyphWords

const CaretBlinkFor* = 10_000
  ## How long a caret blinks after it last moved, in milliseconds; then it
  ## stays shown, and a window left with a text box focused runs no frames.

var
  caretT: int      ## when the caret last moved; it blinks from there
  repeatAt: int    ## next auto-repeat of a held scroll arrow or spin button
  grab: int        ## where a dragged scroll thumb was taken hold of
  grabFrom: int    ## (... and where the bar was then: dragged far off the bar, it goes back)

# ---- look -------------------------------------------------------------------

proc lookHair(): Color =
  ## (the Glass look's hairline: see `glassHair`; Harmony's gray, of the text's color --
  ## `moreContrast`: two and a half times as strong, 0.95)
  let dark = (int(th.window.r) * 77 + int(th.window.g) * 151 + int(th.window.b) * 28) shr 8 < 128
  let k = if moreContrast: 2.5 else: 1.0
  template a(v: int): uint8 = uint8(min(255, int(float(v) * k)))
  if flatLook(): Color(r: th.text.r, g: th.text.g, b: th.text.b, a: if dark: a(40) else: a(30))
  elif dark: Color(r: 255, g: 255, b: 255, a: a(36))
  else: Color(r: 20, g: 30, b: 60, a: a(46))

proc raised*(r: Rect; t = 2) =
  ## A raised 3D edge `t` pixels thick inside `r`. (Glass: a hairline, the light along its top.)
  if glassLook():
    box(r, lookHair())
    if r.w > 2 and not flatLook(): hline(r.x + 1, r.y + 1, r.w - 2, Color(r: 255, g: 255, b: 255, a: 90))
    return
  for i in 0 ..< t:
    hline(r.x, r.y + i, r.w - i, th.light)
    vline(r.x + i, r.y, r.h - i, th.light)
    hline(r.x + i, r.y + r.h - 1 - i, r.w - i, th.shadow)
    vline(r.x + r.w - 1 - i, r.y + i, r.h - i, th.shadow)

proc sunken*(r: Rect) =
  ## A 1-pixel sunken 3D edge inside `r`. (Glass: a hairline.)
  if glassLook():
    box(r, lookHair())
    return
  hline(r.x, r.y, r.w, th.shadow)
  vline(r.x, r.y, r.h, th.shadow)
  hline(r.x, r.y + r.h - 1, r.w, th.light)
  vline(r.x + r.w - 1, r.y, r.h, th.light)

proc outline*(r: Rect; t = 1; rounded = true) =
  ## The black frame of a button; `rounded` leaves the corner pixels out.
  let o = if rounded: 1 else: 0
  hline(r.x + o, r.y, r.w - 2*o, th.frame)
  hline(r.x + o, r.y + r.h - 1, r.w - 2*o, th.frame)
  vline(r.x, r.y + o, r.h - 2*o, th.frame)
  vline(r.x + r.w - 1, r.y + o, r.h - 2*o, th.frame)
  if t > 1: outline(inset(r, 1), t - 1, false)

const InvalidRed* = Color(r: 224, g: 32, b: 32, a: 255)
  ## The red of a text box whose text is not right (`edit(invalid = true)`).

proc mixColor*(a, b: Color; t: float): Color =
  ## `a` moved `t` (0..1) of the way to `b`.
  template m(x, y: uint8): uint8 = uint8(float(x) + (float(y) - float(x)) * t + 0.5)
  color(m(a.r, b.r), m(a.g, b.g), m(a.b, b.b))

proc hoverColor*(): Color =
  ## The background of a row or item under the mouse.
  if th.hover.a != 0: th.hover else: mixColor(th.field, th.select, 0.13)

proc onDark(): bool {.inline.} = (int(th.window.r) * 77 + int(th.window.g) * 151 + int(th.window.b) * 28) shr 8 < 128
  ## (the scheme is a dark one: its states' colours lighter)

proc goodColor*(): Color =
  ## The scheme's colour of "all is well" (`Theme.good`, else a green that
  ## shows on its window).
  if th.good.a != 0: th.good elif onDark(): color(84, 200, 122) else: color(30, 140, 70)

proc warnColor*(): Color =
  ## ... of "take care" (`Theme.warn`, else an amber).
  if th.warn.a != 0: th.warn elif onDark(): color(240, 190, 70) else: color(200, 140, 0)

proc badColor*(): Color =
  ## ... of "something is wrong" (`Theme.bad`, else a red).
  if th.bad.a != 0: th.bad elif onDark(): color(244, 110, 110) else: color(200, 40, 40)

proc infoColor*(): Color =
  ## ... of "for your information" (`Theme.info`, else a blue).
  if th.info.a != 0: th.info elif onDark(): color(110, 176, 250) else: color(33, 110, 200)

proc schemeOr*(named, own: Color): Color {.inline.} =
  ## (0.99.60) A colour the scheme names -- `ui.theme.bad`, `ui.theme.good`... -- where it names it, else `own`: a red, a
  ## green of a control's own that a scheme can still say.
  if named.a != 0: named else: own

proc badgeColor*(): Color =
  ## (0.99.60) What a count and a dot for something new are drawn in: the scheme's `bad` where it names it, else red.
  schemeOr(th.bad, color(220, 40, 40))

proc goodBack*(): Color =
  ## The pale green behind text that says all is well: a cell, a strip
  ## (`Theme.goodBack`, else the window a fifth of the way to `goodColor`).
  if th.goodBack.a != 0: th.goodBack else: mixColor(th.window, goodColor(), 0.22)

proc warnBack*(): Color =
  ## ... behind "take care".
  if th.warnBack.a != 0: th.warnBack else: mixColor(th.window, warnColor(), 0.22)

proc badBack*(): Color =
  ## ... behind "something is wrong".
  if th.badBack.a != 0: th.badBack else: mixColor(th.window, badColor(), 0.22)

proc infoBack*(): Color =
  ## ... behind "for your information".
  if th.infoBack.a != 0: th.infoBack else: mixColor(th.window, infoColor(), 0.22)

proc accentColor*(): Color =
  ## The face of the button that matters most (`Theme.accent`, else the
  ## highlight's).
  if th.accent.a != 0: th.accent else: th.select

proc accentInk*(): Color =
  ## ... and its text (`Theme.accentText`, else the highlight's text).
  if th.accentText.a != 0: th.accentText else: th.selectText

proc accentTheme*(): Theme =
  ## The scheme with a button's face, edges and text in the accent's
  ## colours: what `button(accent = true)` is drawn in (`withTheme`).
  result = th
  let a = accentColor()
  let ink = accentInk()
  result.face = a
  result.text = ink
  # (0.99.46: named, so a default button in it is the accent's too: Harmony's took the text, white on
  # white)
  result.accent = a
  result.accentText = ink
  result.light = mixColor(a, color(255, 255, 255), 0.45)
  result.face2 = mixColor(a, color(255, 255, 255), 0.2)
  result.shadow = mixColor(a, color(0, 0, 0), 0.55)
  result.gray = mixColor(a, ink, 0.5)

template withTheme*(t: Theme; body: untyped) =
  ## Draws `body` in the colours of `t`, then puts the window's own back:
  ## one control, or a part of the window, in colours of its own.
  let savedTheme = ui.theme
  ui.theme = t
  try:
    body
  finally:
    ui.theme = savedTheme

type MobileStyle* = object
  ## How the phone controls are drawn, past the scheme and the look: a color with alpha 0, a size
  ## 0, is the look's own (in the scheme's colors). Set `mobileStyle` for the whole app, or
  ## `withMobileStyle` for a part of it -- as `withTheme` does for colors.
  bar*, barText*: Color      ## the bars at the top: `navBar`, a page's, the app's title bar
  statusBar*: Color          ## under the system's status bar (alpha 0: the top bar's, darker)
  systemNavBar*: Color
    ## (0.99.45) under the system's navigation bar at the foot of a phone's screen -- Android's
    ## buttons or gesture line --, its buttons dark or light by it (alpha 0: none, the page under
    ## it, the buttons by the page)
  tabBar*, tabText*, tabChosen*: Color
    ## `bottomNav`: its bar, a place's glyph and label, the chosen place's
  sideMenu*, sideMenuText*: Color   ## `sideMenu`: its face, its items' words
  group*, groupLine*: Color  ## a `tableGroup`'s face, the line between its rows
  rowText*, rowDetail*: Color       ## a row's title, the value at its end
  groupCorner*: float        ## a `tableGroup`'s corners (a negative: square)
  rowHeight*: int            ## a row's height, in design pixels (`dp`)
  # (0.93: the shapes, the edges, the focus and the movement of the controls in the Glass, Gloss
  # and Harmony looks -- 0 the look's own, as above)
  corner*: float             ## a control's corners -- a button's, a field's, a chip's --, design
                             ## pixels: 0 the look's (a capsule); negative: square
  cardCorner*: float         ## a card's, a group's, a menu's, a sheet's: 0 the look's (18; Gloss 10)
  smoothing*: float          ## how far a corner's curve runs on into its sides, 0..1, as drawing
                             ## programs' "corner smoothing": 0 the look's (0.6); negative: a
                             ## circle's arc
  gap*: int                  ## between a field's label, its box and its caption, design pixels:
                             ## 0 the look's (6)
  shadow*, edge*: int        ## a surface's shadow under it and the line along its top inside it,
                             ## 0..255 (Glass): 0 the look's (38 and 51; on a dark window 20 and
                             ## 41, softer); negative: none
  focusRing*: Color          ## the ring round what has the keys (alpha 0: the text's color;
                             ## Harmony's the highlight)
  focusGap*, focusWidth*: int  ## the ring's gap from the control and its width, design pixels:
                             ## 0 the look's (2 and 2)
  motion*: int               ## how long a control's change takes -- the focus ring coming, a
                             ## check box's mark, a pressed face --, ms: 0 the look's (140);
                             ## negative: at once

var mobileStyle*: MobileStyle
  ## The phone controls' colors and sizes of the app's own (see `MobileStyle`): none, the look's.

template withMobileStyle*(s: MobileStyle; body: untyped) =
  ## Draws `body` with the phone controls in `s` (`MobileStyle`), then as they were.
  let savedMobile = mobileStyle
  mobileStyle = s
  try:
    body
  finally:
    mobileStyle = savedMobile

proc hotFace*(): Color =
  ## A button face under the mouse: a little lighter.
  mixColor(th.face, th.light, 0.45)

proc lumaOfColor*(c: Color): int =
  ## How light a color is (0..255).
  (int(c.r) * 77 + int(c.g) * 151 + int(c.b) * 28) shr 8

proc contrastOf*(a, b: Color): float

proc badgeInk*(on = badgeColor()): Color =
  ## ... and the words on it: white, or nearly black where white is hard to read on it.
  if contrastOf(color(255, 255, 255), on) >= 3.0: color(255, 255, 255) else: color(20, 20, 20)

proc contrastInk*(bg, a, b: Color): Color =
  ## Of `a` and `b`, the one that shows better on `bg` -- and reads there: 3 to 1 at least, where one of
  ## them does (0.99.50: white on a sky blue is further from it than the scheme's text, and less read).
  let (near, other) = if abs(lumaOfColor(a) - lumaOfColor(bg)) >= abs(lumaOfColor(b) - lumaOfColor(bg)): (a, b)
                      else: (b, a)
  let c = contrastOf(near, bg)
  if c < 3 and contrastOf(other, bg) > c: other else: near

proc softLight*(): Color =
  ## The second, softer highlight inside a raised face (`Theme.face2`).
  if th.face2.a != 0: th.face2 else: mixColor(th.face, th.light, 0.5)

# ---- the Glass look (`uiLook`) ---------------------------------------------------------------
# (the light on a face's upper half and along its top edge, a hairline round it, a soft shadow
# under it; the scheme's colors -- its face, its highlight -- so Glass goes with every scheme;
# menus, dialogs and dropped lists of frosted glass, what is under them blurred: `frostedGlass`)

proc withAlpha*(c: Color; a: int): Color {.inline.} =
  ## `c` with alpha `a` (0..255): drawn see-through; 0 (or less): nothing drawn (0.99 -- an
  ## alpha of 0 in a `Color` is opaque, as a color made without one is: what fades out to 0 no
  ## longer comes back whole at its end).
  Color(r: c.r, g: c.g, b: c.b, a: uint8(clamp(a, 1, 255)))

proc glassHair*(): Color =
  ## The hairline round a surface of the Glass look.
  lookHair()

proc modernGlass*(): bool {.inline.} =
  ## The controls drawn in the Glass look itself now -- not Gloss, which shares its
  ## shapes (`glassLook`).
  lookGlass in builtLooks and uiLook == lookGlass and glassLook()

var materialDepth* = 0
  ## (inside `onMaterial`: the controls drawn on the glass material)

proc onMaterialNow*(): bool {.inline.} =
  ## The controls drawn on a pane of the glass material now (`onMaterial`), in the Glass look.
  materialDepth > 0 and modernGlass()

proc materialFace(r: Rect; rad: float; pressed, hot: bool; sunk = false) =
  ## (a control's face or track on the glass material: see-through, a hairline round it)
  let dark = lumaOfColor(th.window) < 128
  let k = (if sunk: (if dark: -1 else: 1) else: 1) * (if pressed: 2 elif hot: 1 else: 0)
  let face = if dark: withAlpha(if sunk: color(0, 0, 0) else: color(255, 255, 255),
                                (if sunk: 70 else: 20) + 10 * k)
             else: withAlpha(if sunk: color(0, 0, 0) else: color(255, 255, 255),
                             (if sunk: 16 else: 150) + (if sunk: 8 else: -30) * k)
  roundRect(r, rad, face)
  roundFrame(r, rad, 1, withAlpha(color(255, 255, 255), if dark: 34 else: 170))

proc liquidLook*(): bool {.inline.} =
  ## (0.99.44) The Glass look's controls drawn as Liquid Glass now -- capsules of clear glass lit
  ## along their rims, white oblong knobs that swell into lenses while held, quiet gray tracks --:
  ## the Glass look itself (`modernGlass`), not on the glass material (`onMaterialNow`).
  modernGlass() and materialDepth == 0

proc liquidFill*(back: Color): Color =
  ## (0.99.44) Liquid Glass's quiet fill over `back`: a text box's, a switch's track when off, a
  ## segmented choice's trough, a stepper's -- a gray with a little blue in it, more of it over a
  ## dark color.
  # (0.99.46: iOS's own tertiary fill: 24 % on dark, 12 % on light)
  mixColor(back, color(118, 118, 128), if lumaOfColor(back) < 128: 0.24 else: 0.12)

proc liquidOn*(): Color =
  ## (0.99.44) A Liquid Glass switch's color when on: green, a little brighter on a dark window.
  if lumaOfColor(th.window) < 128: color(48, 209, 88) else: color(52, 199, 89)

proc liquidSwell*(r: Rect): Rect =
  ## (0.99.46) A Liquid Glass button's place while a finger holds it: 16 points more along its longer
  ## side, a third at the most, and as much more, in part, the other way.
  let k = min(0.36, dpf(16) / float(max(1, max(r.w, r.h))))
  let (dx, dy) = (int(float(r.w) * k / 2), int(float(r.h) * k / 2))
  rect(r.x - dx, r.y - dy, r.w + 2 * dx, r.h + 2 * dy)

proc liquidFace*(r: Rect; radius: float; pressed = false; hot = false; tint = Color(); lift = true) =
  ## (0.99.44) A control's face of Liquid Glass's regular glass in `r`: a soft shadow under it
  ## (`lift`), a body of nearly white glass (a veil of white over a dark window), its rim lit
  ## along its top and a faint line round it; brighter under the pointer and held. `tint`: a face
  ## of that color with the same rim -- the main button's, a chosen chip's.
  if r.w <= 0 or r.h <= 0: return
  let dark = lumaOfColor(th.window) < 128
  if tint.a != 0:
    # (0.99.46, as iOS's: one plain color -- no lit rim, no line, the faintest shadow)
    if lift and not pressed and not dark:
      softRoundRect(rect(r.x, r.y + dp(1), r.w, r.h), radius, float(dp(5)), withAlpha(color(0, 0, 0), 16))
    roundRect(r, radius, if pressed: mixColor(tint, color(255, 255, 255), if dark: 0.14 else: 0.18)
                         elif hot: mixColor(tint, color(255, 255, 255), 0.08) else: tint)
    if moreContrast: roundFrame(r, radius, float(max(1, dp(1))), withAlpha(th.text, if dark: 110 else: 120))
    return
  if lift and not pressed:
    softRoundRect(rect(r.x, r.y + dp(2), r.w, r.h), radius, float(dp(8)), withAlpha(color(0, 0, 0), if dark: 60 else: 20))
  # (0.99.46: over what it is on, not the window -- white over a card's gray too: on black 24, on a
  # dark card 3B, as measured)
  roundRect(r, radius, withAlpha(color(255, 255, 255), if dark: (if pressed: 66 elif hot: 48 else: 36)
                                                       else: (if pressed: 255 elif hot: 240 else: 214)))
  roundFrame(r, radius, float(if moreContrast: max(1, dp(1)) else: 1),
             if moreContrast: withAlpha(th.text, if dark: 110 else: 120)   # (more contrast: a line that shows)
             elif dark: withAlpha(color(255, 255, 255), 26) else: withAlpha(color(0, 0, 0), 18))
  # (the rim's light: along its top, fainter along its foot)
  if r.h >= 6:
    pushClip(intersect(rect(r.x, r.y, r.w, max(2, r.h * 2 div 5)), clipRect()))
    roundFrame(inset(r, 1), max(0.0, radius - 1), 1, withAlpha(color(255, 255, 255), if dark: 44 else: 240))
    popClip()

proc liquidChosen*(r: Rect) =
  ## (0.99.44) Liquid Glass's chosen part on a track -- a segmented choice's, a tab's: a white
  ## capsule (a lighter gray on a dark window) with a soft shadow under it.
  if r.w <= 0 or r.h <= 0: return
  let dark = lumaOfColor(th.window) < 128
  let rad = float(r.h) / 2
  softRoundRect(rect(r.x, r.y + dp(1), r.w, r.h), rad, float(dp(4)), withAlpha(color(0, 0, 0), if dark: 70 else: 30))
  roundRect(r, rad, if dark: color(99, 99, 102) else: color(255, 255, 255))     # (0.99.46: iOS's #636366)
  if moreContrast: roundFrame(r, rad, float(max(1, dp(1))), withAlpha(th.text, if dark: 110 else: 120))
  elif not dark: roundFrame(r, rad, 1, withAlpha(color(0, 0, 0), 10))

proc glossOnyx*(): bool {.inline.} =
  ## Gloss with its black scheme, `GlossOnyx`: its tab bar a floating capsule, its buttons pills.
  uiLook == lookGloss and glassLook() and th.window == GlossOnyx.window and th.select == GlossOnyx.select

proc glassRadius*(r: Rect): float =
  ## (a surface's corners: a control -- a button, a field, a chip -- a capsule; what is bigger a
  ## card's corners, 18 design pixels (Harmony's 16); Gloss's a rounded rectangle, 6.
  ## `MobileStyle.corner` and `cardCorner`: the app's own, 0.93)
  let half = float(min(r.w, r.h)) / 2
  let control = min(r.w, r.h) <= max(CtrlH, EditH) + dp(12)
  let own = if control: mobileStyle.corner else: mobileStyle.cardCorner
  if own < 0: return 0.0
  if own > 0: return min(half, dpf(own))
  if glossLook(): return min(half, float(dp(6)))
  if lumenLook(): return min(half, float(dp(if control: 4 else: 8)))   # (0.99.46: Windows 11's)
  if control: return half
  min(half, float(dp(if flatLook(): 16 else: 18)))


proc flatPress(c: Color; pressed: bool; hot = false): Color =
  ## Harmony: a face's color `c` pressed (a shade toward the text: darker on a light window,
  ## lighter on a dark one) or under the pointer (half as much).
  if pressed: mixColor(c, th.text, 0.12) elif hot: mixColor(c, th.text, 0.05) else: c

proc flatVeil*(pressed = false; hot = false): Color =
  ## Harmony: the face of a button, a field, a track -- the text's color, a little of it, over
  ## what it is on: a gray on a light window or card, a lighter gray on a dark one; more of it
  ## under the pointer and pressed.
  let dark = (int(th.window.r) * 77 + int(th.window.g) * 151 + int(th.window.b) * 28) shr 8 < 128
  withAlpha(th.text, (if dark: 30 else: 15) + (if pressed: (if dark: 26 else: 20) elif hot: 10 else: 0))

proc harmonyMain(): bool {.inline.} =
  ## (0.99.44: Harmony's button that matters most in the scheme's text -- a near-black capsule, a
  ## near-white one in the dark, as today's flat apps have it -- where the scheme has no accent of
  ## its own; the highlight stays what is on, chosen, a switch's)
  uiLook == lookHarmony and th.accent.a == 0

proc mainFace*(): Color =
  ## (0.99.44) The face of the button that matters most as the look draws it: `accentColor`; in
  ## Harmony with no accent in the scheme, the scheme's text.
  if harmonyMain() and glassLook(): th.text else: accentColor()

proc mainInk*(): Color =
  ## (0.99.44) ... and its words.
  if harmonyMain() and glassLook(): th.window else: accentInk()

proc flatInk*(): Color =
  ## Harmony: the color of a label in the highlight -- a button's, a chosen place's: the
  ## highlight, a little lighter on a dark window so it reads there.
  let dark = (int(th.window.r) * 77 + int(th.window.g) * 151 + int(th.window.b) * 28) shr 8 < 128
  if dark: mixColor(accentColor(), color(255, 255, 255), 0.3) else: accentColor()

proc wcagLuma(c: Color): float =
  ## (a color's relative luminance, as WCAG measures it: 0 black .. 1 white)
  proc lin(v: uint8): float =
    let x = float(v) / 255
    if x <= 0.03928: x / 12.92 else: pow((x + 0.055) / 1.055, 2.4)
  0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b)

proc contrastOf*(a, b: Color): float =
  ## How well `a` reads on `b`: WCAG's contrast ratio, 1 (none) .. 21 (black on white); 4.5 is
  ## enough for text, 3 for large text and icons.
  let la = wcagLuma(a)
  let lb = wcagLuma(b)
  (max(la, lb) + 0.05) / (min(la, lb) + 0.05)

proc harmonyScheme*(accent, paper, ink: Color; dark: bool): Theme =
  ## (0.99.34) A whole scheme from a few colors -- the one that matters (`accent`), the window's
  ## (`paper`) and the text's (`ink`) --, Harmony's way: the fields, faces, lines, edges, the hover,
  ## the gray, the tooltips and the state colors (good, warn, bad, info) worked out from them, each
  ## readable on the window (4.5 to 1 for text, by `contrastOf`). `dark`: a dark scheme's (lighter
  ## states, black shadows). For `schemePair` (light and dark) or `ui.theme`.
  ##
  ## .. code-block:: nim
  ##   schemePair(harmonyScheme(color(0, 128, 114), color(244, 241, 234), color(22, 34, 36), false),
  ##              harmonyScheme(color(52, 211, 178), color(9, 14, 15), color(226, 236, 233), true))
  ##
  ## (0.99.38) Its colours opaque whatever alpha they came with: a scheme's window is never clear.
  let accent = withAlpha(accent, 255)
  let paper = withAlpha(paper, 255)
  let ink = withAlpha(ink, 255)
  result = if dark: HarmonyDark else: HarmonyLight
  let white = color(255, 255, 255)
  proc readable(c, on: Color; atLeast = 4.5): Color =
    ## (`c` moved toward the text until it reads on `on`)
    result = c
    var k = 0
    while contrastOf(result, on) < atLeast and k < 12:
      result = mixColor(result, ink, 0.12)
      inc k
  result.window = paper
  result.text = ink
  result.field = if dark: mixColor(paper, ink, 0.07) else: mixColor(paper, white, 0.75)
  result.fieldText = ink
  result.face = mixColor(paper, ink, if dark: 0.16 else: 0.07)
  result.face2 = result.field
  result.light = if dark: mixColor(paper, ink, 0.26) else: white
  result.shadow = if dark: color(0, 0, 0) else: mixColor(paper, ink, 0.15)
  result.frame = mixColor(paper, ink, 0.45)
  result.select = accent
  result.selectText = contrastInk(accent, white, mixColor(ink, color(0, 0, 0), if dark: 0.85 else: 0.4))
  result.gray = readable(mixColor(paper, ink, 0.5), paper, 3.0)
  result.scroll = paper
  result.tip = if dark: mixColor(paper, ink, 0.12) else: white
  result.tipText = ink
  result.line = mixColor(paper, ink, if dark: 0.1 else: 0.06)
  result.edge = mixColor(paper, ink, if dark: 0.16 else: 0.12)
  result.link = readable(accent, paper)
  result.hover = mixColor(paper, accent, if dark: 0.16 else: 0.1)
  result.inactiveTitle = paper
  result.inactiveTitleText = result.gray
  result.accent = accent
  result.accentText = result.selectText
  result.good = readable(if dark: color(74, 222, 128) else: color(22, 140, 84), paper, 3.0)
  result.warn = readable(if dark: color(251, 191, 36) else: color(196, 120, 0), paper, 3.0)
  result.bad = readable(if dark: color(248, 113, 113) else: color(200, 52, 52), paper, 3.0)
  result.info = result.link
  result.goodBack = mixColor(paper, result.good, 0.16)
  result.warnBack = mixColor(paper, result.warn, 0.16)
  result.badBack = mixColor(paper, result.bad, 0.16)
  result.infoBack = mixColor(paper, result.info, 0.16)

proc flatChosen*(): Color =
  ## Harmony: the color of the place chosen in a tab bar or a rail -- the accent, darker on a
  ## light window (lighter on a dark one) until it reads clearly there (4.5:1), so where you
  ## are shows at a glance whatever the scheme (0.92).
  let dark = (int(th.window.r) * 77 + int(th.window.g) * 151 + int(th.window.b) * 28) shr 8 < 128
  let a = accentColor()
  let toward = if dark: color(255, 255, 255) else: color(0, 0, 0)
  result = if dark: a else: mixColor(a, toward, 0.15)   # (a light window: a shade darker always)
  var k = 0.15
  while contrastOf(result, th.window) < 4.5 and k < 0.7:
    k += 0.05
    result = mixColor(a, toward, k)

proc readableAccent*(bg: Color; ratio = 4.5): Color =
  ## The accent (`accentColor`) as words or a glyph on `bg` read it: darker on a light `bg`,
  ## lighter on a dark one, until it reads clearly there (`ratio` to 1, 4.5: text's) -- a chosen
  ## chip's label, a link on a card (0.93).
  let a = accentColor()
  let dark = lumaOfColor(bg) < 128
  let toward = if dark: color(255, 255, 255) else: color(0, 0, 0)
  result = a
  var k = 0.0
  while contrastOf(result, bg) < ratio and k < 0.8:
    k += 0.05
    result = mixColor(a, toward, k)

const white0 = color(255, 255, 255)
const black0 = color(0, 0, 0)

var secondaryCache: tuple[text, window, field: Color; more: bool; ink: Color]

proc secondaryText*(): Color =
  ## The color of secondary words -- a detail under a title, a date, a count, a hint in an empty
  ## box, an axis's name --: the text's moved toward the window only as far as reading allows,
  ## 4.5 to 1 on both the window and the fields (7 with `moreContrast`), in every scheme (0.95).
  ## The grayed text (`Theme.gray`) is for what can't be used now.
  if lumenLook() and not moreContrast:        # (0.99.46: WinUI's own secondary words)
    return if lumenDark(): mixColor(th.window, th.text, 0.773) else: mixColor(th.window, color(0, 0, 0), 0.62)
  if secondaryCache.text == th.text and secondaryCache.window == th.window and
     secondaryCache.field == th.field and secondaryCache.more == moreContrast and
     secondaryCache.ink.a != 0:
    return secondaryCache.ink
  let goal = if moreContrast: 7.0 else: 4.5
  let bg = mixColor(th.window, th.field, 0.5)
  var k = 0.55
  result = mixColor(th.text, bg, k)
  while (contrastOf(result, th.window) < goal or contrastOf(result, th.field) < goal) and k > 0:
    k -= 0.05
    result = mixColor(th.text, bg, max(0.0, k))
  secondaryCache = (th.text, th.window, th.field, moreContrast, result)

# ---- what a control is drawn on (0.99.46) ---------------------------------------------------------

type
  InkSurface* = enum
    ## (0.99.46) What the controls drawn now are on (`inkSurface`).
    isWindow      ## the window, a card, a dialog: the scheme's own inks
    isBar         ## a bar of the look's (`appBar`): Gloss's is dark, its words white
    isRow         ## a row of a list (`tableItem`, `feedRow`): chosen, on the highlight in some looks
    isControl     ## a face of the app's own: a colored card, a picture
  InkHere = object
    ## (0.99.46) A surface: its kind, the color of words right on it, of softer ones, its own.
    kind: InkSurface
    ink, muted, face: Color

var
  surfaceNow: InkHere            # (`ink` clear: the window)
  surfaceLayer, surfaceFrame: int
  surfacesUnder: seq[tuple[s: InkHere; layer, frame: int]]

proc surfaceOn(): bool {.inline.} =
  ## (a surface of its own, and what is drawn is on it: a menu or a dialog opened from a bar is not)
  surfaceNow.ink.a != 0 and surfaceFrame == ui.frameNo and surfaceLayer == layer()

proc inkSurface*(): InkSurface =
  ## (0.99.46) What the controls drawn now are on.
  if surfaceOn(): surfaceNow.kind else: isWindow

proc hereInk*(): Color =
  ## (0.99.46) The color of words drawn right on what is under them now: the scheme's text on the
  ## window, a card, a dialog; white on Gloss's bar and its chosen row. A control with a face of
  ## its own -- a button, a text box -- writes in that face's ink instead (`inkOver`), whatever it
  ## stands on. Words an app draws itself with `text` take this.
  if surfaceOn(): surfaceNow.ink else: th.text

proc hereMuted*(): Color =
  ## (0.99.46) `hereInk`'s softer: a detail, a date, a count (`secondaryText` on the window).
  if surfaceOn(): surfaceNow.muted else: secondaryText()

proc hereFace*(): Color =
  ## (0.99.46) The color of what is under the controls drawn now, about (a bar's, a chosen row's).
  if surfaceOn() and surfaceNow.face.a != 0: surfaceNow.face else: th.window

proc beginInk*(kind: InkSurface; ink = Color(); face = Color(); muted = Color()) =
  ## (0.99.46) What is drawn from here to `endInk` stands on a surface of its own, its color
  ## `face`: words right on it in `ink` (`muted`: softer ones, else worked out from both). With
  ## no `ink`: the window's again -- a card on a bar.
  surfacesUnder.add (surfaceNow, surfaceLayer, surfaceFrame)
  surfaceNow = InkHere(kind: kind, ink: ink, face: face,
                       muted: if muted.a != 0: muted else: mixColor(ink, if face.a != 0: face else: th.window, 0.3))
  surfaceLayer = layer()
  surfaceFrame = ui.frameNo

proc endInk*() =
  ## (0.99.46) Ends a `beginInk`.
  if surfacesUnder.len == 0:
    surfaceNow = InkHere()
    return
  let u = surfacesUnder.pop()
  (surfaceNow, surfaceLayer, surfaceFrame) = (u.s, u.layer, u.frame)

proc inkOver*(face: Color; own = Color()): Color =
  ## (0.99.46) The color of words on a face `face` -- a control's, a card's of the app's own --:
  ## `own` (the scheme's text) where it reads there, 3 to 1 at least; else the ink of the surface it
  ## stands on, or white or black, whichever does. A face that is a faint veil (alpha under half):
  ## the surface's ink.
  let mine = if own.a != 0: own else: th.text
  if face.a < 128: return (if surfaceOn(): surfaceNow.ink else: mine)
  if contrastOf(mine, face) >= 3: mine
  elif surfaceOn() and contrastOf(surfaceNow.ink, face) >= 3: surfaceNow.ink
  else: contrastInk(face, white0, black0)

proc bareInk*(c: Color; enabled = true): Color =
  ## (0.99.46) The ink of words drawn right on the surface, asked for in `c` (none: the surface's
  ## own): the scheme's text, gray and secondary colors come out as the surface has them, any other
  ## as it is. What `label`, `paragraph` and `icon` draw with.
  if not surfaceOn(): (if not enabled: th.gray elif c.a == 0: th.text else: c)
  elif not enabled: mixColor(surfaceNow.ink, hereFace(), 0.5)
  elif c.a == 0 or c == th.text or c == th.fieldText: surfaceNow.ink
  elif c == th.gray or c == secondaryText(): surfaceNow.muted
  else: c

proc readsOn*(c, face: Color; ratio = 3.5; toward = Color()): Color =
  ## (0.99.46) `c` -- the accent, a link's blue, a state's green -- as words or a glyph on `face`
  ## read it: as it is where it does (3 to 1 and a little: a glyph, large words), else moved
  ## `toward` white or black, the one further from `face`, until it does.
  result = c
  if contrastOf(c, face) >= ratio: return
  let toward = if toward.a != 0: toward elif lumaOfColor(face) < 140: white0 else: black0
  var k = 0.0
  while contrastOf(result, face) < ratio and k < 1:
    k += 0.08
    result = mixColor(c, toward, min(1.0, k))

proc readsHere*(c: Color; ratio = 3.5): Color =
  ## (0.99.46) `readsOn` what is under the controls drawn now (`hereFace`), moved toward its ink.
  readsOn(c, hereFace(), ratio, if surfaceOn(): surfaceNow.ink else: Color())

proc hintInk*(): Color =
  ## (0.99.46) The hint in an empty box: `secondaryText`, or -- in a chosen row, whose color shows
  ## through a field of glass -- the field's words softened over it.
  if surfaceOn(): mixColor(th.fieldText, hereFace(), 0.28) else: secondaryText()

proc goodInk*(): Color =
  ## The scheme's green as words -- "Paid", "Saved", a figure gone up --: darker on a light
  ## field, lighter on a dark one, until it reads there (4.5 to 1), 0.95.
  let a = goodColor()
  let toward = if lumaOfColor(th.field) < 128: white0 else: black0
  result = a
  var k = 0.0
  while contrastOf(result, th.field) < 4.5 and k < 0.8:
    k += 0.05
    result = mixColor(a, toward, k)

proc nearColor(a, b: Color): bool =
  ## (two colors hardly told apart: a card as light as the window it is on)
  abs(int(a.r) - int(b.r)) + abs(int(a.g) - int(b.g)) + abs(int(a.b) - int(b.b)) < 18

const white = color(255, 255, 255)
const black = color(0, 0, 0)

# ---- the phone looks' shapes, edges, focus and motion (0.93: `MobileStyle`'s tokens) -------------
# (a surface drawn with shadows, not a line round it: a soft one under it, a line of light -- or,
# a field's, of shadow -- along its top inside; softer on a dark window; the ring round what has
# the keys outside it, a gap between; card corners smoothed into their sides; controls changing
# over a short movement, not at once)

proc motionMs*(): int =
  ## How long a control's change takes in the phone looks -- the focus ring coming, a check
  ## box's mark, a chip chosen (`MobileStyle.motion`: 140 ms): 0 at once, when it is asked so or
  ## less movement is (`smoothScrolling` off).
  if mobileStyle.motion < 0 or not smoothScrolling: 0
  elif mobileStyle.motion > 0: mobileStyle.motion
  else: 140

type MotionKind* = enum
  ## What a movement is for -- how long it takes (`motionFor`, 0.94): a press, a state changing
  ## (a check, a switch, a chosen chip), a popover or a menu coming, a page coming in.
  mkPress, mkState, mkPopover, mkPage

proc motionFor*(k: MotionKind; leaving = false): int =
  ## How long a movement of kind `k` takes in the phone looks, ms: a press 140, a state 200, a
  ## popover 260, a page 450 -- `MobileStyle.motion` scales them (it is a press's); `leaving`:
  ## two thirds of it, as what goes leaves faster than it came. 0: at once (less movement asked).
  let base = motionMs()
  if base <= 0: return 0
  let ms = case k
           of mkPress: 140
           of mkState: 200
           of mkPopover: 260
           of mkPage: 450
  result = ms * base div 140
  if leaving: result = result * 2 div 3

proc lookGap*(): int =
  ## The room between a field's label, its box and its caption (`MobileStyle.gap`: 6 design
  ## pixels in the phone looks, 4 in the 3.1 look).
  if mobileStyle.gap > 0: dp(mobileStyle.gap) elif glassLook(): dp(6) else: dp(4)

proc hairPx(): int {.inline.} = max(1, dp(1) div 2)
  ## (half a design pixel, one at the least: a shadow's offset, an edge's width)

proc smoothShape*(r: Rect; rad: float): tuple[rad: float; smooth: bool] =
  ## A corner of `rad` as the phone looks draw it: a card's smoothed -- its curve running on into
  ## its sides, a squircle's, as round as the arc it replaces looks (`MobileStyle.smoothing`,
  ## 0.6) --, a capsule's ends round. Gloss keeps the arcs of its time; the 3.1 look draws none.
  let half = float(min(r.w, r.h)) / 2
  let s = if mobileStyle.smoothing < 0: 0.0
          elif mobileStyle.smoothing > 0: min(1.0, mobileStyle.smoothing)
          elif glossLook(): 0.0
          else: 0.6
  if s <= 0 or not glassLook() or rad >= half - 0.5 or rad < 3: return (rad, false)
  (min(half, rad * (1 + s)), true)

proc shadowAlpha(): int =
  ## (the shadow under a surface: `MobileStyle.shadow`, else 15% -- 8% on a dark window)
  if mobileStyle.shadow < 0: 0
  elif mobileStyle.shadow > 0: min(255, mobileStyle.shadow)
  elif onDark(): 20 else: 38

proc edgeAlpha(): int =
  ## (the line along a surface's top inside it: `MobileStyle.edge`, else 20% -- 16% on a dark
  ## window)
  if mobileStyle.edge < 0: 0
  elif mobileStyle.edge > 0: min(255, mobileStyle.edge)
  elif onDark(): 41 else: 51

proc liftedFace*(r: Rect; face: Color; radius = -1.0; sunk = false; pressed = false;
                 shade = true; lift = true) =
  ## Glass: a surface drawn with shadows, not a line round it (0.93) -- a soft shadow under it,
  ## half a design pixel down (`lift`); `face` in it (`shade`: lit from above, a raised one); along
  ## its top inside a line of light -- of shadow on a `sunk` one, a field, cut in; on a dark window
  ## a soft glow, both. `pressed`: no shadow, the line a shadow. A light face on a light window
  ## gets a faint line round it, so it still shows on a white card too. Three shapes where five
  ## were.
  if r.w <= 0 or r.h <= 0: return
  let (rad, sm) = smoothShape(r, if radius < 0: glassRadius(r) else: radius)
  let dark = onDark()
  let hair = hairPx()
  let sa = shadowAlpha()
  if lift and sa > 0 and not pressed and r.h >= dp(6):
    # (half a design pixel down: a shape's own soft edge is all the blur it needs; only its edge
    # drawn -- the face covers the rest)
    roundFrame(rect(r.x, r.y + hair, r.w, r.h), rad, float(2 * hair + 1), withAlpha(black, sa), sm)
  let ea = edgeAlpha()
  let edge = if pressed: mixColor(face, black, if dark: 0.3 else: 0.12)
             elif ea <= 0: face
             elif dark: mixColor(face, white, float(ea) / 255)
             elif sunk: mixColor(face, black, float(ea) / 255)
             else: mixColor(face, white, 0.7)
  let f = rect(r.x, r.y + hair, r.w, r.h - hair)
  if edge != face and f.h > 2 * hair:
    # (the line along its top: the edge's color where the face, a hair lower, leaves it -- only
    # its top drawn, the face covers the rest)
    pushClip(rect(r.x, r.y, r.w, min(r.h, int(rad) + 2 * hair + 1)))
    roundRect(r, rad, edge, sm)
    popClip()
  else: roundRect(r, rad, face, sm)
  if f.h > 2 * hair and edge != face:
    if shade and not sunk and not pressed:
      roundRectShaded(f, rad, mixColor(face, white, if dark: 0.05 else: 0.35),
                      mixColor(face, black, if dark: 0.08 else: 0.03), sm)
    else: roundRect(f, rad, face, sm)
  # (a light face on a light window -- or on a white card, which it does not know -- gets a
  # faint line round it, so it still shows where its shadow alone would not)
  if moreContrast:
    # (more contrast asked: every surface's edge a line that shows, light or dark -- 0.95)
    roundFrame(r, rad, float(max(1, dp(1))), withAlpha(th.text, if dark: 110 else: 120), sm)
  elif not dark and (nearColor(face, th.window) or lumaOfColor(face) > 205):
    roundFrame(r, rad, 1, withAlpha(th.text, if sunk: 16 else: 22), sm)

proc pictureEdge*(r: Rect; radius = 0.0) =
  ## A faint line just inside a picture (0.94), in the phone looks: black at a tenth on a light
  ## window, white at a tenth on a dark one -- so a photo's pale sky or dark night keeps its edge
  ## on a page of its own color. The kit's pictures have it (`pictureBox`, the file views'
  ## thumbnails); one an app draws itself gets it from here. The 3.1 look frames its pictures.
  if not glassLook() or r.w < dp(16) or r.h < dp(16): return
  let a = if moreContrast: 64 else: 26
  let c = if onDark(): withAlpha(white, a) else: withAlpha(black, a)
  if radius > 0: roundFrame(r, radius, 1, c)
  else:
    # (four sides that don't overlap: a corner blended once, as the rest)
    fill(rect(r.x, r.y, r.w, 1), c)
    fill(rect(r.x, r.y + r.h - 1, r.w, 1), c)
    fill(rect(r.x, r.y + 1, 1, r.h - 2), c)
    fill(rect(r.x + r.w - 1, r.y + 1, 1, r.h - 2), c)

var
  haloOf: Id          # (the control the focus ring came to last, and when)
  haloSince: int

proc focusHalo*(r: Rect; radius = -1.0; ink = Color(); gap = -1)

proc ringForDots(r: Rect; c: Color): bool {.nimcall.} =
  ## (0.99.46: 3.1's dotted rectangle on a list's row, a grid's cell, a picture: the newer looks' own
  ## ring inside it while the keys are used, a fine line round it else -- the dots showed through in
  ## every look)
  if not glassLook() or glossLook(): return false
  if r.w > 2 and r.h > 2:
    if ui.focusCues: focusHalo(r, float(min(dp(5), min(r.w, r.h) div 2)), gap = 0)
    else: roundFrame(r, float(min(dp(4), min(r.w, r.h) div 2)), 1, mixColor(th.window, th.text, 0.34))
  true
dotsInLook = ringForDots

proc focusHalo*(r: Rect; radius = -1.0; ink = Color(); gap = -1) =
  ## The ring round what has the keys, in the phone looks (0.93): outside it, apart from it -- 2
  ## design pixels, 2 wide (`MobileStyle.focusGap`, `focusWidth`; `gap` the caller's) -- in the
  ## text's color, black on a light window and white on a dark one (Harmony and Gloss: the
  ## highlight's; `MobileStyle.focusRing`, `ink`: one of the app's), moving out to its place as
  ## the focus comes.
  if r.w <= 0 or r.h <= 0: return
  if lumenLook() and ink.a == 0 and mobileStyle.focusRing.a == 0:
    ringDrawn = ui.frameNo
    lumenFocus(r, inside = gap == 0)          # (0.99.46: WinUI's two strokes; a row's inside it)
    return
  let gp = if gap >= 0: gap elif mobileStyle.focusGap > 0: dp(mobileStyle.focusGap) else: dp(2)
  let w = if mobileStyle.focusWidth > 0: dp(mobileStyle.focusWidth) else: max(1, dp(2))
  let c = if ink.a != 0: ink
          elif mobileStyle.focusRing.a != 0: mobileStyle.focusRing
          elif glossLook(): withAlpha(accentColor(), 150)
          elif flatLook() or modernGlass(): accentColor()     # (0.99.46, Glass: Apple's, in the accent)
          else: th.text
  ringDrawn = ui.frameNo
  if ui.focus != haloOf:
    haloOf = ui.focus
    haloSince = ui.now
  let t = if motionMs() > 0: easedSince(haloSince, motionMs()) else: 1.0
  let g = int(round(float(gp) * t))
  let o = inset(r, -(g + w))
  let (rad0, sm) = smoothShape(r, if radius < 0: glassRadius(r) else: radius)
  roundFrame(o, rad0 + float(g + w), float(w), withAlpha(c, int(float(c.a) * (0.35 + 0.65 * t))), sm)

proc fieldRadius*(r: Rect): float =
  ## The corners of a text box, a list, a field of `r` as the look draws it: the phone looks' line
  ## of text a capsule (Gloss's rounded 6), a bigger one a card's; the 3.1 look's square.
  if not glassLook(): return 0.0
  if glossLook(): return float(min(dp(6), r.h div 2))
  if lumenLook(): return lumenRadius(r)
  if r.h <= EditH + dp(10): return glassRadius(r)
  float(min(if flatLook(): dp(12) else: dp(10), r.h div 2))

proc textInset*(r: Rect): int =
  ## How far in from its side a line of text box `r` starts its text (and its hint): in a phone
  ## look's capsule a third of its height (0.93), else a few pixels.
  if lumenLook(): dp(11)                      # (0.99.46: WinUI's padding and line)
  elif not glassLook(): 3
  elif glossLook() or r.h > EditH + dp(10): dp(8)          # (0.99.47: 3 from a rounded edge before)
  else: max(3, max((r.h - FontH) div 2, r.h div 3))

proc capPad*(r: Rect): int =
  ## How far in from a capsule's end its icon or text starts, in the phone looks: as far as the
  ## line of text is from its top (0.93: an icon as big as the line centred in the cap); else the
  ## 3.1 look's few pixels.
  if not glassLook() or glossLook() or r.h > EditH + dp(10): return dp(3)
  max(dp(3), (r.h - FontH) div 2)

# ---- Gloss's colors: the scheme's own hue ---------------------------------------------------------

proc hsvOf(c: Color): tuple[h, s, v: float] =
  let r = float(c.r) / 255
  let g = float(c.g) / 255
  let b = float(c.b) / 255
  let mx = max(r, max(g, b))
  let mn = min(r, min(g, b))
  let d = mx - mn
  result.v = mx
  result.s = if mx > 0: d / mx else: 0.0
  if d <= 0: return
  var h = if mx == r: (g - b) / d elif mx == g: 2 + (b - r) / d else: 4 + (r - g) / d
  h *= 60
  if h < 0: h += 360
  result.h = h

proc hsvColor(h, s, v: float): Color =
  let s = clamp(s, 0.0, 1.0)
  let v = clamp(v, 0.0, 1.0)
  let c = v * s
  let hh = (h mod 360) / 60
  let x = c * (1 - abs(hh mod 2 - 1))
  let (r, g, b) = if hh < 1: (c, x, 0.0) elif hh < 2: (x, c, 0.0) elif hh < 3: (0.0, c, x)
                  elif hh < 4: (0.0, x, c) elif hh < 5: (x, 0.0, c) else: (c, 0.0, x)
  let m = v - c
  Color(r: uint8(clamp(int((r + m) * 255 + 0.5), 0, 255)), g: uint8(clamp(int((g + m) * 255 + 0.5), 0, 255)),
        b: uint8(clamp(int((b + m) * 255 + 0.5), 0, 255)), a: 255)

proc glossOwnAccent(): bool =
  # (the accent is Gloss Light's or Gloss Dark's: iOS 6's blues as they were)
  let a = accentColor()
  for t in [GlossLight.select, GlossDark.select]:
    if a.r == t.r and a.g == t.g and a.b == t.b: return true
  false

proc glossAs(s, v: float; from0: Color): Color =
  ## (0.99.47) One of iOS 6's blues (`s` as colored, `v` as bright; `from0` its luma to keep under)
  ## in the scheme's accent. The strong ones -- a chosen row, a chosen segment, the switch, the
  ## alert -- are the accent itself, lighter or darker by as much as they were beside iOS 6's blue,
  ## one tone on one screen (a brick accent had a chosen row in orange, a switch in red: the blues'
  ## own saturation and their few degrees of hue are too much in another hue); the pale ones and the
  ## steel ones take its hue, grayed as it is.
  let (h, sa, va) = hsvOf(accentColor())
  let strong = clamp((s - 0.55) / 0.3, 0.0, 1.0)
  # (how colored the scheme's accent is: a grayish one grays them, a near-black one too)
  let k = clamp(sa / 0.6, 0.0, 1.0) * clamp(va / 0.3, 0.0, 1.0)
  let s1 = s * (k + (min(1.0, sa) - k) * strong)
  let v1 = min(1.0, v * (1 + (va / 0.91 - 1) * strong))
  result = hsvColor(h, s1, v1)
  # (as light as the blue would be: a green or a yellow as bright as the blue reads lighter --
  # darker, so a hue looks as deep as Gloss's blue, and white words read on it)
  let want = min(255, lumaOfColor(from0) * 4 div 3)
  let got = lumaOfColor(result)
  if got > want and got > 0: result = hsvColor(h, s1, v1 * float(want) / float(got))

proc glossTone*(s, v: float): Color =
  ## Gloss: a color of the scheme's own hue -- its accent's (`accentColor`) --, `s` as colored
  ## as iOS 6's blue parts were (less in a scheme whose accent is grayish), `v` as bright. Every
  ## part of Gloss that was steel blue or blue takes its color from here: the bars, the chosen
  ## row, the default button, the switch, the slider, the alert, the popover -- so a scheme's
  ## accent colors them all (Gloss Light's own: the blue of then; 0.99.47: another accent's strong
  ## parts are the accent itself, `s` and `v` only shading it).
  let blue = hsvColor(hsvOf(accentColor()).h, s, v)
  if glossOwnAccent(): blue else: glossAs(s, v, hsvColor(215, s, v))

proc glossTint*(c: Color): Color =
  ## Gloss: one of iOS 6's colors -- drawn then in its blue, Gloss Light's highlight's hue -- in
  ## the scheme's own hue, as `glossTone` colors Gloss's parts: in Gloss Light the very color, in
  ## a green scheme the same steel in green, grayed in a grayish one. Its alpha kept.
  if glossOwnAccent(): return c
  let (_, s, v) = hsvOf(c)
  result = glossAs(s, v, c)
  result.a = c.a

proc towards(a, b: Color; t: float): Color =
  ## (the color `t` of the way from `a` to `b` -- past `b` when `t` > 1 --, clamped)
  template ch(x, y: uint8): uint8 = uint8(clamp(int(round(float(x) + (float(y) - float(x)) * t)), 0, 255))
  Color(r: ch(a.r, b.r), g: ch(a.g, b.g), b: ch(a.b, b.b), a: a.a)

proc bandOf(r: Rect; stops: openArray[Color]; i: int): tuple[band: Rect; top, foot: Color] =
  ## (the `i`th band of a face shaded through `stops`, and the colors at the face's top and foot
  ## a gradient through that band's two stops would have)
  let n = stops.len - 1
  let y0 = r.y + r.h * i div n
  let bh = r.y + r.h * (i + 1) div n - y0
  if bh <= 0: return (rect(r.x, y0, r.w, 0), stops[i], stops[i])
  let (a, b) = (stops[i], stops[i + 1])
  (rect(r.x, y0, r.w, bh), towards(a, b, float(r.y - y0) / float(bh)),
   towards(a, b, float(r.y + r.h - y0) / float(bh)))

proc glossStopsAt*(r: Rect; rad: float; stops: openArray[(float, Color)]) =
  ## Gloss: a face shaded through `stops` -- each a place from its top (0.0) to its foot (1.0)
  ## and the color there --, its corners rounded `rad`: iOS 6's bars, buttons, sheets.
  if r.w <= 0 or r.h <= 0 or stops.len == 0: return
  if stops.len == 1 or r.h < 2 * stops.high:
    roundRectShaded(r, rad, stops[0][1], stops[^1][1])
    return
  let ext = int(ceil(min(rad, float(min(r.w, r.h)) / 2)))
  for i in 0 ..< stops.high:
    let y0 = r.y + int(round(float(r.h) * clamp(stops[i][0], 0.0, 1.0)))
    let y1 = r.y + int(round(float(r.h) * clamp(stops[i + 1][0], 0.0, 1.0)))
    let bh = y1 - y0
    if bh <= 0: continue
    let (a, b) = (stops[i][1], stops[i + 1][1])
    # (the band drawn longer than it is where it meets another, so the rounded corners fall
    # outside it there: only the face's own top and foot are rounded)
    let up = if i == 0: 0 else: ext
    let down = if i == stops.high - 1: 0 else: ext
    pushClip(rect(r.x, y0, r.w, bh))
    roundRectShaded(rect(r.x, y0 - up, r.w, bh + up + down), rad,
                    towards(a, b, -float(up) / float(bh)), towards(a, b, float(bh + down) / float(bh)))
    popClip()

proc glossStops*(r: Rect; rad: float; stops: openArray[Color]) =
  ## Gloss: a face shaded through `stops`, spaced evenly from its top to its foot -- iOS 6's bars
  ## and buttons, four (at 0, a third, two thirds, the foot) --, its corners rounded `rad`.
  if stops.len == 0: return
  var at: array[16, (float, Color)]   # shortcut: 16 stops at most (Gloss's have four), more dropped
  let n = min(stops.len, at.len)
  for i in 0 ..< n:
    at[i] = ((if n == 1: 0.0 else: float(i) / float(n - 1)), stops[i])
  glossStopsAt(r, rad, at.toOpenArray(0, n - 1))

proc glossStopsShape*(pts: openArray[(float, float)]; r: Rect; stops: openArray[Color]) =
  ## Gloss: the polygon `pts` (`r` round it) shaded through `stops` as `glossStops` -- a Back
  ## button's pointed end.
  if r.w <= 0 or r.h <= 0 or stops.len == 0: return
  let n = stops.len - 1
  if n == 0 or r.h < 2 * n:
    polygonShaded(pts, stops[0], stops[^1])
    return
  for i in 0 ..< n:
    let (band, top, foot) = bandOf(r, stops, i)
    if band.h <= 0: continue
    pushClip(band)
    polygonShaded(pts, top, foot)
    popClip()

proc glossInsetLines*(r: Rect; top: openArray[Color]; foot: openArray[Color] = []; cut = 0) =
  ## Gloss: the lines just inside a face's top (`top`, from the top down) and its foot (`foot`,
  ## from the foot up) -- iOS 6's inner shadows and lights --, `cut` short of its ends.
  for k, c in top:
    if c.a != 0 and k < r.h: hline(r.x + cut, r.y + k, r.w - 2 * cut, c)
  for k, c in foot:
    if c.a != 0 and k < r.h: hline(r.x + cut, r.y + r.h - 1 - k, r.w - 2 * cut, c)

proc alphaOf(c: Color; a: float): Color = withAlpha(c, int(round(a * 255)))

proc glossTopShade*(f: Rect; rad: float; alphas: openArray[int]; ink = black) =
  ## Gloss: the shadow inside a sunk face's top (`f`, its corners rounded `rad`) -- a row of
  ## `ink` (black) each `alphas`, from the top down, as wide as the face is at that row: iOS 6's
  ## fields and wells, cut into what holds them; in white, the light along a sheet's top.
  let rr = min(rad, float(min(f.w, f.h)) / 2)
  for k, a in alphas:
    if k >= f.h or a <= 0: continue
    let dy = rr - float(k) - 0.5
    let dx = if dy > 0: rr - sqrt(max(0.0, rr * rr - dy * dy)) else: 0.0
    let cut = int(round(dx))
    if f.w > 2 * cut: hline(f.x + cut, f.y + k, f.w - 2 * cut, withAlpha(ink, min(255, a)))

proc glossDetail*(): Color =
  ## Gloss: the color of a value at a row's end, a check mark, a link in a table -- iOS 6's
  ## slate blue in the scheme's hue, dark on a light window, light on a dark one.
  if lumaOfColor(th.field) < 128 or lumaOfColor(th.window) < 100: glossTone(0.4, 0.92)
  else: glossTint(color(56, 84, 135))

proc glossShine*(f: Rect; rad: float; base: Color; dark: bool) =
  ## (Gloss: a face in `base` with its shine -- its top half lighter, a hard edge at its middle,
  ## the light falling off down its top half; its foot a little darker)
  roundRectShaded(f, rad, mixColor(base, white, if dark: 0.08 else: 0.25),
                  mixColor(base, black, if dark: 0.16 else: 0.10))
  let hh = f.h div 2
  if hh >= 2:
    pushClip(rect(f.x, f.y, f.w, hh))
    roundRectShaded(f, rad, mixColor(base, white, if dark: 0.26 else: 0.9),
                    mixColor(base, white, if dark: 0.10 else: 0.42))
    popClip()

type Elevation* = enum
  ## How far a surface stands off what it is on (`elevation`, 0.94): a control, a card, a menu
  ## or a dialog -- a shadow in two layers, a crisp ring where it touches and a soft one round it.
  elControl, elCard, elFloat

proc elevation*(r: Rect; radius: float; level: Elevation; hollow = true; ink = Color()) =
  ## The shadows of a surface in `r` standing `level` off what it is on, drawn before it -- in
  ## layers, as light falls: a thin, crisp ring where it touches, then a soft layer round it
  ## (0.94); a dark window's stronger, as shadows on dark need. `hollow`: only where they show
  ## past an opaque surface; `ink`: their color (black; on a dark window always black).
  if r.w <= 0 or r.h <= 0: return
  let dark = onDark()
  let k = if dark: 2.6 else: 1.0
  let c = if dark or ink.a == 0: black else: ink
  template layer(dy, blur: int; a: float) =
    softRoundRect(rect(r.x, r.y + dy, r.w, r.h), radius, float(max(1, blur)),
                  withAlpha(c, int(min(255.0, a * k))), hollow = hollow)
  template contact(dy: int; a: float) =
    # (the close, crisp layer where it touches: a thin ring a little down, its top under the
    # surface -- what a soft shape would draw there, for next to nothing)
    roundFrame(rect(r.x, r.y + dy, r.w, r.h), radius, float(max(1, dp(1))),
               withAlpha(c, int(min(255.0, a * k))))
  # (two layers, as wide as one shadow was: more of them, or wider, cost the frame more than
  # they show)
  case level
  of elControl:
    layer(dp(1) div 2 + 1, dp(2), 26)
  of elCard:
    contact(dp(1) div 2 + 1, 22)
    layer(dp(3), dp(6), 20)
  of elFloat:
    contact(dp(1), 26)
    layer(dp(4), dp(8), 30)

var pressFx: tuple[id: Id; x, y, down, up: int; r: Rect; rad: float]
  # (the press under a finger or the pointer: where it came, when it came and went, 0.94)

proc roundBands(r: Rect; radius: float): seq[Rect] =
  ## (a rounded shape as bands of rows, each as wide as the shape is there -- to clip a light to
  ## it: the straight middle one band, the rounded ends a band a design pixel; 0.95)
  let rad = max(0.0, min(radius, float(min(r.w, r.h)) / 2))
  if rad < 1: return @[r]
  let step = max(1, dp(1))
  var yy = r.y
  while yy < r.y + r.h:
    let mid = float(yy) + float(step) / 2
    let d = if mid < float(r.y) + rad: float(r.y) + rad - mid
            elif mid > float(r.y + r.h) - rad: mid - (float(r.y + r.h) - rad)
            else: 0.0
    if d == 0.0:
      let y1 = r.y + r.h - int(ceil(rad))
      result.add rect(r.x, yy, r.w, max(step, y1 - yy))
      yy = max(yy + step, y1)
      continue
    let cut = int(ceil(rad - sqrt(max(0.0, rad * rad - d * d))))
    if r.w - 2 * cut > 0: result.add rect(r.x + cut, yy, r.w - 2 * cut, min(step, r.y + r.h - yy))
    yy += step

proc pressLight*(r: Rect; radius: float; onLight = true) =
  ## The newer looks' press, on the control drawn last (`ui.lastId`) -- a soft light where the
  ## finger or the pointer came down, held while it is down, and on letting go a wave of it out
  ## to the control's edge, as glass pressed would (0.94; Gloss's too). The keys' press starts in
  ## its middle. Less movement asked: the light alone, no wave. The 3.1 look sinks its buttons.
  if not glassLook() or r.w <= 0 or r.h <= 0: return
  let id = ui.lastId
  if id == 0: return
  let held = ui.active == id and (ui.mouseDown or ui.spaceDown)
  if held:
    if pressFx.id != id or pressFx.up >= pressFx.down:
      let byKeys = ui.spaceDown and not ui.mouseDown
      pressFx = (id, (if byKeys: r.x + r.w div 2 else: ui.mx), (if byKeys: r.y + r.h div 2 else: ui.my),
                 ui.now, 0, r, radius)
    pressFx.r = r
  elif pressFx.id == id and pressFx.up < pressFx.down:
    pressFx.up = ui.now                      # (let go: the wave starts)
  if pressFx.id != id: return
  # (on a light face a faint shade -- a light would not show there -- and no wave; on a dark or
  # colored one, light)
  let ink = if onLight: black else: white
  let strength = if onLight: 12.0 else: 60.0
  # (kept inside the control's own shape: a square clip would light the window past a capsule's
  # end, 0.95)
  let bands = roundBands(r, radius)
  template inShape(body: untyped) =
    for band in bands:
      pushClip(band)
      body
      popClip()
  if held:
    let rr = float(max(r.h, min(r.w, r.h * 2))) * 0.7
    inShape:
      softRoundRect(rect(pressFx.x - int(rr), pressFx.y - int(rr), int(2 * rr), int(2 * rr)), rr,
                    rr * 1.4, withAlpha(ink, int(strength)))
  elif pressFx.up > 0 and motionMs() > 0 and not onLight:
    let ms = motionFor(mkPopover)
    let t = float(ui.now - pressFx.up) / float(max(1, ms))
    if t < 1:
      let reach = float(max(abs(pressFx.x - r.x), abs(r.x + r.w - pressFx.x))) +
                  float(max(abs(pressFx.y - r.y), abs(r.y + r.h - pressFx.y)))
      let e = 1 - pow(1 - t, 1.7)
      let wr = max(2.0, e * reach)
      let band = max(2.0, float(dp(14)) * (1 - t * 0.4))
      # (a soft ring: the fading edge of a round shape, its inside left out)
      inShape:
        softRoundRect(rect(pressFx.x - int(wr), pressFx.y - int(wr), int(2 * wr), int(2 * wr)), wr,
                      band, withAlpha(ink, int(strength * (1 - t))), hollow = true)
      wakeIn(16)

proc pressShape*(r: Rect; pressed: bool): Rect =
  ## A control pressed in the newer looks -- Glass, Gloss, Harmony --: a little smaller -- 96% --,
  ## as a pressed thing feels; as it is with less movement asked, and in the 3.1 look (0.94).
  if not pressed or not glassLook() or motionMs() <= 0: return r
  let dx = int(round(float(r.w) * 0.02))
  let dy = int(round(float(r.h) * 0.02))
  rect(r.x + dx, r.y + dy, r.w - 2 * dx, r.h - 2 * dy)

proc rimLight*(r: Rect; radius: float) =
  ## Glass and Gloss, with a mouse: a card catching the pointer's light, as today's glass does
  ## (0.95; a light along its rim, 0.94) -- a faint glow on its surface under the pointer, and
  ## its edge lit there, the light fading smoothly along the rim away from it: white on a dark
  ## card; on a light one, where white would not show, its edge a little firmer and the glow a
  ## breath of the accent. Not with a finger (no hover), not in Harmony (flat), not with less
  ## movement asked.
  if not glassLook() or flatLook() or ui.touch or not canHover() or r.w <= 0 or r.h <= 0: return
  if not smoothScrolling: return
  let p = point(ui.mx, ui.my)
  let near = dp(56)
  if p.x < r.x - near or p.x > r.x + r.w + near or p.y < r.y - near or p.y > r.y + r.h + near: return
  let dark = onDark()
  # (the glow: a soft round light under the pointer, kept to the card's own rounded shape)
  if mouseIn(r):
    let g = float(dp(90))
    for band in roundBands(r, radius):
      pushClip(band)
      softRoundRect(rect(p.x - int(g), p.y - int(g), int(2 * g), int(2 * g)), g, g * 1.2,
                    if dark: withAlpha(white, 18) else: withAlpha(accentColor(), 12))
      popClip()
  # (the edge: short pieces, each as bright as it is near the pointer -- fading smoothly along
  # the rim, nothing past 160 design pixels; the corners each a piece)
  let ink = if dark: white else: th.text
  let peak = if dark: 130.0 else: 50.0
  let lw = max(1, dp(1))
  let reach = float(dp(160))
  let rr = int(ceil(max(0.0, min(radius, float(min(r.w, r.h)) / 2))))
  # (0.99.32: a template, not a closure -- one was made each frame the pointer was near a card)
  template lit(atX, atY: int): int =
    let dx = float(atX - p.x)
    let dy = float(atY - p.y)
    let k = max(0.0, 1.0 - sqrt(dx * dx + dy * dy) / reach)
    int(peak * k * k)
  let seg = max(2, dp(3))
  var x = r.x + rr
  while x < r.x + r.w - rr:
    let w = min(seg, r.x + r.w - rr - x)
    let at = lit(x + w div 2, r.y)
    if at > 0: fill(rect(x, r.y, w, lw), withAlpha(ink, at))
    let ab = lit(x + w div 2, r.y + r.h)
    if ab > 0: fill(rect(x, r.y + r.h - lw, w, lw), withAlpha(ink, ab))
    x += w
  var y = r.y + rr
  while y < r.y + r.h - rr:
    let h = min(seg, r.y + r.h - rr - y)
    let al = lit(r.x, y + h div 2)
    if al > 0: fill(rect(r.x, y, lw, h), withAlpha(ink, al))
    let ar = lit(r.x + r.w, y + h div 2)
    if ar > 0: fill(rect(r.x + r.w - lw, y, lw, h), withAlpha(ink, ar))
    y += h
  if rr > 0:
    for (cx, cy) in [(r.x, r.y), (r.x + r.w - rr, r.y), (r.x, r.y + r.h - rr), (r.x + r.w - rr, r.y + r.h - rr)]:
      let a = lit(cx + rr div 2, cy + rr div 2)
      if a > 0:
        pushClip(rect(cx, cy, rr, rr))
        roundFrame(r, radius, float(lw), withAlpha(ink, a))
        popClip()

var tabPart: string          # (0.99.17: a part of a tabular text, written in place -- made anew each frame)

template partOf(s: string; a, b: int) =
  tabPart.setLen(0)
  for k in a ..< b: tabPart.add s[k]

type TabPart = tuple[a, b, at, w: int; rtl: bool]   # (`s[a ..< b]`, `at` from the left, `w` wide)
var tabParts: seq[TabPart]   # (0.99.59: a tabular text's parts, in the order they are shown; used again)

proc orderTabParts(s: string) =
  ## (0.99.59: words with right-to-left letters among them: "12 يوم" has its number at the right, the number itself
  ## read from its left. What is between the digits is cut where its direction changes)
  let info = bidiInfo(s, ord(shownRtl(s)))
  var parts: seq[TabPart]
  var levels: seq[int8]
  var i, k = 0
  while i < s.len:
    let a = i
    var r: Rune
    fastRuneAt(s, i, r)
    let level = if k < info.levels.len: info.levels[k] else: 0'i8
    if parts.len == 0 or s[a] in Digits or s[parts[^1].a] in Digits or levels[^1] != level:
      parts.add (a, i, 0, 0, (level and 1) == 1)
      levels.add level
    else: parts[^1].b = i
    inc k
  for n in visualOrderOf(levels): tabParts.add parts[n]

proc tabPartNow(s: string; p: TabPart) =
  ## (`tabPart`: that part of `s`; signs alone, in a right-to-left run, told so by a mark -- a bracket turns)
  partOf(s, p.a, p.b)
  if p.rtl and not textIsRtl(tabPart): tabPart.add "\u200F"

proc layTabular(s: string; st: TextStyle): int =
  ## (`tabParts`: `s` as `drawTabular` lays it out, each digit in a place as wide as the widest, what is
  ## between them as one run -- 0.99.9: a byte at a time drew "·" as two broken halves, and the
  ## letters' widths one by one were not the run's --; how wide it is in all)
  tabParts.setLen(0)
  var dw = 0
  for d in '0' .. '9':
    tabPart.setLen(0)
    tabPart.add d
    dw = max(dw, textWidth(tabPart, st))
  var ordered = false        # (letters of the right-to-left scripts, by their first bytes)
  for ch in s:
    if ch in {'\xD6' .. '\xE0', '\xEF', '\xF0'}: ordered = true
  if ordered: orderTabParts(s)
  else:
    var i = 0
    while i < s.len:
      var j = i + 1
      if s[i] notin Digits:
        while j < s.len and s[j] notin Digits: inc j
      tabParts.add (i, j, 0, 0, false)
      i = j
  for p in tabParts.mitems:
    tabPartNow(s, p)
    p.w = textWidth(tabPart, st)
    if s[p.a] in Digits:
      p.at = result + (dw - p.w) div 2
      result += dw
    else:
      p.at = result
      result += p.w

proc tabularWidth*(s: string; st = TextStyle()): int =
  ## How wide `s` is with its digits all as wide as the widest (`drawTabular`).
  layTabular(s, st)

proc drawTabular*(x, y: int; s: string; c: Color; st = TextStyle(); align = alLeft) =
  ## `s` with its digits all as wide as the widest, each in the middle of its place -- a count, a
  ## time, a percentage that changes as it is looked at does not shift what is beside it (0.94).
  ## `align`: `x` its left end, its middle or its right end (0.99.9).
  let w = layTabular(s, st)
  let x0 = if align == alLeft: x else: anchoredX(x, w, align)
  # (0.99.59: right to left, each part goes across the window by itself -- 86% was read %68 --: placed from the
  # other end, they are in order again there)
  let turned = mirrorsNow()
  for p in tabParts:
    tabPartNow(s, p)
    text(if turned: x0 + w - p.at - p.w else: x0 + p.at, y, tabPart, c, st)

proc glassFace*(r: Rect; pressed = false; hot = false; radius = -1.0; ring = Color(); shadow = true) =
  ## A surface of frosted glass in `r` (the Glass look): a soft shadow under it, a hairline round
  ## it (`ring`, when given: in its color -- the default button's), its face in the scheme's face
  ## color (lighter under the pointer, darker pressed), the light on its upper half and along its
  ## top edge. `radius` -1: as round as `glassRadius`.
  if r.w <= 0 or r.h <= 0: return
  let rad = if radius < 0: glassRadius(r) else: radius
  let dark = onDark()
  if flatLook():
    # (a veil of the text's color over what it is on -- a gray pill on a light window or card,
    # a lighter one on a dark --, more of it under the pointer, pressed; a face of a color of its
    # own -- the accent's, `button(accent = true)` -- that color)
    if nearColor(th.face, accentColor()): roundRect(r, rad, flatPress(th.face, pressed, hot))
    else: roundRect(r, rad, flatVeil(pressed, hot))
    if ring.a != 0: roundFrame(r, rad, float(max(1, dp(1))), ring)
    return
  if glossLook():
    # (a shine on its top half, a deep outline, on a light window a white line under it: pressed
    # in, it reads as cut into the window)
    if shadow and not dark and r.h >= 8:
      roundRect(rect(r.x, r.y + 1, r.w, r.h), rad, withAlpha(white, 170))
    roundRect(r, rad, if ring.a != 0: ring else: mixColor(th.face, black, if dark: 0.6 else: 0.46))
    let f = inset(r, 1)
    if f.w > 0 and f.h > 0:
      let base = if pressed: mixColor(th.face, th.shadow, 0.45)
                 elif hot: mixColor(th.face, th.light, 0.35)
                 else: th.face
      glossShine(f, max(0.0, rad - 1), base, dark)
    return
  if onMaterialNow():
    materialFace(r, rad, pressed, hot)
    return
  if liquidLook():
    # (0.99.44: Liquid Glass's regular glass; the default button's ring kept)
    # (0.99.46: a face of a color of its own -- the accent's, `button(accent = true)` -- that color:
    # its white words were on white glass since 0.99.44)
    liquidFace(r, rad, pressed, hot, lift = shadow,
               tint = if nearColor(th.face, accentColor()): accentColor() else: Color())
    if ring.a != 0: roundFrame(r, rad, float(max(1, dp(1))), ring)
    return
  # (0.93: shadows, not a line round it -- `liftedFace`; the default button's ring kept)
  let base = if pressed: mixColor(th.face, th.shadow, 0.16)
             elif hot: mixColor(th.face, th.light, if dark: 0.2 else: 0.45)
             else: th.face
  liftedFace(r, base, rad, pressed = pressed, lift = shadow)
  if ring.a != 0: roundFrame(r, smoothShape(r, rad).rad, float(max(1, dp(1))), ring, smoothShape(r, rad).smooth)

proc glassWell*(r: Rect; radius = -1.0; back = th.field) =
  ## A sunk surface of the Glass look -- a check box's, a switch's track, a field: `back`, a
  ## hairline round it, a soft shadow inside along its top.
  if r.w <= 0 or r.h <= 0: return
  let rad = if radius < 0: glassRadius(r) else: radius
  if flatLook():
    # (a veil of the text's color over what it is on -- a shade darker on a light window or
    # card, lighter on a dark one, so it shows on both)
    roundRect(r, rad, flatVeil())
    return
  if glossLook():
    # (cut into the window: a deep line round it, its inside shaded along its top)
    roundRect(r, rad, mixColor(back, black, if onDark(): 0.5 else: 0.42))
    let f = inset(r, 1)
    roundRectShaded(f, max(0.0, rad - 1), mixColor(back, black, if onDark(): 0.25 else: 0.16), back)
    return
  if onMaterialNow():
    materialFace(r, rad, false, false, sunk = true)
    return
  if liquidLook():
    roundRect(r, rad, liquidFill(back))      # (0.99.44: Liquid Glass's quiet gray, no line --
    if moreContrast:                         # but with more contrast asked)
      roundFrame(r, rad, float(max(1, dp(1))), withAlpha(th.text, if onDark(): 110 else: 120))
    return
  liftedFace(r, back, rad, sunk = true)      # (0.93: cut in by shadows, no line round it)

proc glassAccent*(r: Rect; radius = -1.0) =
  ## What is on in the Glass look -- a check box ticked, a radio button chosen, a switch on, a
  ## slider's filled part: the scheme's highlight, lit from above.
  if r.w <= 0 or r.h <= 0: return
  let rad = if radius < 0: glassRadius(r) else: radius
  let a = accentColor()
  if onMaterialNow() or flatLook() or liquidLook():   # (0.99.44: Liquid Glass's one color too)
    roundRect(r, rad, a)
    return
  if glossLook():
    roundRect(r, rad, mixColor(a, black, 0.42))
    let f = inset(r, 1)
    if f.w > 0 and f.h > 0: glossShine(f, max(0.0, rad - 1), a, onDark())
    return
  roundRect(r, rad, mixColor(a, color(0, 0, 0), 0.2))
  let f = inset(r, 1)
  roundRectShaded(f, max(0.0, rad - 1), mixColor(a, color(255, 255, 255), 0.22), mixColor(a, color(0, 0, 0), 0.06))
  let cut = int(max(0.0, rad - 1) * 0.7)
  if f.w > 2 * cut + 2: hline(f.x + cut, f.y, f.w - 2 * cut, withAlpha(color(255, 255, 255), 70))

proc tintedFace*(r: Rect; base: Color; pressed = false; radius = -1.0) =
  ## A button's face in a color of its own (`base`: a destructive one's red, a bar's buttons), as
  ## the look draws one: 3.1's raised edges round it; Glass lit from above; Gloss
  ## with its shine. Pressed: darker.
  if r.w <= 0 or r.h <= 0: return
  let b = if pressed: mixColor(base, black, 0.22) else: base
  if not glassLook():
    box(r, th.frame)
    let f = inset(r, 1)
    fill(f, b)
    if pressed:
      hline(f.x, f.y, f.w, mixColor(b, black, 0.4))
      vline(f.x, f.y, f.h, mixColor(b, black, 0.4))
    else:
      hline(f.x, f.y, f.w, mixColor(b, white, 0.45))
      vline(f.x, f.y, f.h, mixColor(b, white, 0.45))
      hline(f.x, f.y + f.h - 1, f.w, mixColor(b, black, 0.4))
      vline(f.x + f.w - 1, f.y, f.h, mixColor(b, black, 0.4))
    return
  let rad = if radius < 0: glassRadius(r) else: radius
  if flatLook():
    roundRect(r, rad, b)
    return
  if glossLook():
    # (the gentler shine: white on it reads)
    roundRect(r, rad, mixColor(b, black, 0.45))
    let f = inset(r, 1)
    if f.w > 0 and f.h > 0: glossShine(f, max(0.0, rad - 1), b, true)
    return
  roundRect(r, rad, mixColor(b, black, 0.2))
  let f = inset(r, 1)
  roundRectShaded(f, max(0.0, rad - 1), mixColor(b, white, 0.22), mixColor(b, black, 0.06))

# ---- Gloss's parts as phones drew them then: bars, bar buttons, the blue of a chosen row ---------

const
  # (iOS 6's own colors, as the Legacy iOS UI Kit measures them: in Gloss Light's hue, tinted
  # to a scheme's by `glossTint`)
  navStops = [color(193, 209, 228), color(161, 178, 201), color(117, 140, 171), color(85, 112, 148)]
    ## a navigation bar, a title bar
  toolStops = [color(181, 196, 215), color(152, 171, 195), color(113, 137, 168), color(87, 114, 150)]
    ## a tool bar at the foot
  steelStops = [color(162, 178, 201), color(121, 142, 172), color(80, 109, 148), color(64, 95, 138)]
    ## a bar's button, a chosen segment
  blueStops = [color(147, 181, 246), color(103, 144, 225), color(60, 113, 218), color(37, 98, 217)]
    ## a bar's blue button (Done, Save)
  redStops = [color(219, 139, 146), color(195, 98, 106), color(178, 48, 59), color(176, 26, 39)]
    ## a bar's red button (Delete)
  segStops = [color(177, 193, 213), color(145, 163, 187), color(114, 138, 169), color(96, 125, 160)]
    ## a bar's segment not chosen
  cancelStops = [color(141, 155, 175), color(130, 145, 167), color(111, 129, 154), color(101, 120, 146)]
    ## a search bar's Cancel
  searchStops = [color(214, 221, 226), color(204, 212, 217), color(189, 199, 205), color(178, 189, 196)]
    ## a search bar

proc tinted(stops: openArray[Color]): array[4, Color] =
  for i in 0 .. 3: result[i] = glossTint(stops[min(i, stops.high)])

proc glossOwnScheme*(): bool =
  ## Gloss in a scheme of its own (Gloss Light, Gloss Dark, Gloss Onyx): iOS 6's steel blue and
  ## black bars. In another scheme the bars, the tab bar and the side menu take its colors.
  for t in [GlossLight, GlossDark, GlossOnyx]:
    if th.window == t.window and th.face == t.face and th.select == t.select: return true
  false

proc glossBarColors*(): tuple[top, foot: Color] =
  ## Gloss: a navigation bar's, a tool bar's, a title bar's gradient -- on a light window iOS
  ## 6's steel blue in the scheme's hue (`glossTint`); on a dark one black in Gloss's own schemes,
  ## the scheme's face in its highlight's hue in the others (`MobileStyle.bar`: that color's).
  if mobileStyle.bar.a != 0: (mixColor(mobileStyle.bar, white, 0.22), mixColor(mobileStyle.bar, black, 0.22))
  elif onDark() and glossOwnScheme(): (color(80, 82, 88), color(12, 12, 14))
  elif onDark():
    let base = mixColor(th.face, accentColor(), 0.4)
    (mixColor(base, white, 0.2), mixColor(base, black, 0.35))
  else: (glossTint(navStops[0]), glossTint(navStops[3]))

proc glossDarkFace*(): Color =
  ## Gloss: the face of its dark parts -- the tab bar, the side menu: iOS 6's black and charcoal
  ## in Gloss's own schemes, the bars' color made darker in the others.
  if glossOwnScheme() and mobileStyle.bar.a == 0: color(30, 30, 33)
  else: mixColor(glossBarColors().foot, black, 0.35)

proc glossBarFill*(r: Rect) =
  ## Gloss: a navigation bar's face in `r`: iOS 6's steel blue through its four stops, a light
  ## line along its top (two: the glass catching it), a faint dark one along its foot; black
  ## gloss on a dark window.
  if r.w <= 0 or r.h <= 0: return
  if onDark() or mobileStyle.bar.a != 0:
    let (top, foot) = glossBarColors()
    roundRectShaded(r, 0, top, foot)
    hline(r.x, r.y, r.w, withAlpha(white, 46))
    hline(r.x, r.y + 1, r.w, withAlpha(white, 14))
    hline(r.x, r.y + r.h - 1, r.w, black)
    return
  glossStops(r, 0, tinted(navStops))
  glossInsetLines(r, [alphaOf(white, 0.6), alphaOf(white, 0.3)], [alphaOf(black, 0.1)])

proc glossToolFill*(r: Rect) =
  ## Gloss: a tool bar's face at the foot of the window in `r` -- a little lighter than a
  ## navigation bar, a dark line along its top and two of light under it; black on a dark one.
  if r.w <= 0 or r.h <= 0: return
  if onDark():
    glossBarFill(r)
    return
  glossStops(r, 0, tinted(toolStops))
  glossInsetLines(r, [glossTint(color(95, 116, 140)), alphaOf(white, 0.4), alphaOf(white, 0.2)])

proc glossSearchFill*(r: Rect) =
  ## Gloss: a search bar's face in `r` -- grayer and lighter than a navigation bar, a dark line
  ## along its foot; black on a dark window.
  if r.w <= 0 or r.h <= 0: return
  if onDark():
    glossBarFill(r)
    return
  glossStops(r, 0, tinted(searchStops))
  glossInsetLines(r, [alphaOf(white, 0.3), alphaOf(white, 0.2)], [alphaOf(black, 0.5)])

proc glossBarShadow*(r: Rect; up = false) =
  ## Gloss: the soft shadow a bar casts on the page -- under a navigation bar, over a tool bar
  ## (`up`).
  for k in 0 ..< max(2, dp(2)):
    let a = if k == 0: 70 else: 26
    if up: hline(r.x, r.y - 1 - k, r.w, withAlpha(black, a))
    else: hline(r.x, r.y + r.h + k, r.w, withAlpha(black, a))

proc glossBlue*(r: Rect; radius = 0.0) =
  ## Gloss: the blue of a chosen row, a pressed button, a chosen segment -- lighter at its top;
  ## in the scheme's hue (`glossTone`).
  if r.w > 0 and r.h > 0: roundRectShaded(r, radius, glossTone(0.98, 0.96), glossTone(1.0, 0.86))

proc arrowPoints(r: Rect; point, radius, inset: float): array[15, (float, float)] =
  ## (a button's outline with its left end a point and its right corners rounded, `inset` in)
  let x0 = float(r.x) + inset * 1.4
  let y0 = float(r.y) + inset
  let x1 = float(r.x + r.w) - inset
  let y1 = float(r.y + r.h) - inset
  let rr = max(0.0, radius - inset)
  var n = 0
  template put(p: (float, float)) =
    result[n] = p
    inc n
  put (x0, (y0 + y1) / 2)
  put (float(r.x) + point, y0)
  for k in 0 .. 5:
    let a = -PI / 2 + PI / 2 * float(k) / 5
    put (x1 - rr + rr * cos(a), y0 + rr + rr * sin(a))
  for k in 0 .. 5:
    let a = PI / 2 * float(k) / 5
    put (x1 - rr + rr * cos(a), y1 - rr + rr * sin(a))
  put (float(r.x) + point, y1)

proc darker(stops: openArray[Color]; k: float): array[4, Color] =
  for i in 0 .. 3: result[i] = mixColor(stops[min(i, stops.high)], black, k)

proc glossBarButton*(r: Rect; pressed: bool; back = false; done = false; destructive = false;
                     onSearch = false) =
  ## Gloss: a bar's bordered button, as iOS 6 drew one -- the bar's steel a shade deeper through
  ## its four stops, a dark edge round it and a darker line inside its top (set into the bar), a
  ## light line under it; `back`: its left end a point (a navigation bar's Back); `done`: blue
  ## (Done, Save); `destructive`: red (Delete); `onSearch`: a search bar's grayer steel (Cancel).
  ## Pressed: darker. Its label goes on it white, bold (`glossButtonStyle`), a dark line over it.
  if r.w <= 0 or r.h <= 0: return
  let dark = onDark()
  # (on bars of the scheme's or the app's color: that color, a shade deeper)
  let own = mobileStyle.bar.a != 0 or (dark and not glossOwnScheme())
  let (bt, bf) = glossBarColors()
  var stops = if destructive: redStops
              elif done: tinted(blueStops)
              elif own: [mixColor(bt, black, 0.05), mixColor(bt, bf, 0.55), mixColor(bf, black, 0.15),
                         mixColor(bf, black, 0.3)]
              elif dark: [color(92, 94, 100), color(58, 60, 66), color(34, 35, 39), color(20, 20, 22)]
              elif onSearch: tinted(cancelStops)
              else: tinted(steelStops)
  if pressed: stops = darker(stops, 0.25)
  let edge = mixColor(stops[3], black, if dark: 0.7 else: 0.45)
  let rad = float(min(dp(5), r.h div 2))
  let lift = withAlpha(white, if dark: 26 else: 102)
  if back:
    let p = float(min(r.h div 2, dp(13)))
    # (the light under it, then its edge, then its face)
    polygon(arrowPoints(rect(r.x, r.y + 1, r.w, r.h), p, rad, 0), lift)
    polygon(arrowPoints(r, p, rad, 0), edge)
    let f = inset(r, 1)
    glossStopsShape(arrowPoints(r, p, rad, 1), f, stops)
    hline(r.x + int(p), r.y + 1, r.w - int(p) - int(rad), withAlpha(black, 102))
  else:
    roundRect(rect(r.x, r.y + 1, r.w, r.h), rad, lift)
    roundRect(r, rad, edge)
    glossStops(inset(r, 1), max(0.0, rad - 1), stops)
    hline(r.x + int(rad), r.y + 1, r.w - 2 * int(rad), withAlpha(black, 102))

proc glossButtonStyle*(): TextStyle =
  ## Gloss: the style of a bar button's label -- bold, iOS 6's 12 points on a phone.
  style(bold = true, size = if fingers(): 0.8 else: 0.9)

proc beyond(a, b: Color): Color =
  ## (the color as far past `b` as `b` is from `a`: a gradient's end whose middle is `b`)
  template ch(x, y: uint8): uint8 = uint8(clamp(2 * int(y) - int(x), 0, 255))
  Color(r: ch(a.r, b.r), g: ch(a.g, b.g), b: ch(a.b, b.b), a: b.a)

proc glossTwoTone*(f: Rect; rad: float; top, mid, low, foot: Color) =
  ## Gloss: a face lit as glass was then -- its top half from `top` to `mid`, a hard edge at its
  ## middle, its lower half from `low` to `foot`.
  if f.w <= 0 or f.h <= 0: return
  roundRectShaded(f, rad, beyond(foot, low), foot)
  let hh = f.h div 2
  if hh >= 1:
    pushClip(rect(f.x, f.y, f.w, hh))
    roundRectShaded(f, rad, top, beyond(top, mid))
    popClip()

proc glossButtonFace*(r: Rect; pressed: bool; primary = false; hot = false) =
  ## Gloss on a light window: a push button as iOS 6 drew one -- light gray to a shade darker,
  ## a gray line round it (darker at its top), a white line inside its top and one under it;
  ## the default one (`primary`) blue, and blue while it is pressed.
  if r.w <= 0 or r.h <= 0: return
  # (0.99.44, Gloss made new: rounder, a soft shadow under it, its line round it lighter -- iOS 6's
  # gloss kept, its edges today's)
  let rad = float(min(if fingers(): dp(12) else: dp(9), r.h div 2))
  if r.h >= 8:
    roundRect(rect(r.x, r.y + 2, r.w, r.h), rad, withAlpha(black, 16))
    roundRect(rect(r.x, r.y + 1, r.w, r.h), rad, white)
  let f = inset(r, 1)
  if pressed or primary:
    # (in the scheme's hue: iOS 6's blue in Gloss Light's)
    var stops = tinted(blueStops)
    # (0.99.46: in another hue -- a red, a green -- no stop so pale that its white words are lost)
    let own = stops[0] == blueStops[0]
    if not own:
      for c in stops.mitems: c = readsOn(c, white, 2.6)
    if pressed:
      for c in stops.mitems: c = mixColor(c, black, 0.12)
    roundRectShaded(r, rad, mixColor(stops[0], black, 0.3), mixColor(stops[3], black, 0.28))
    glossStops(f, max(0.0, rad - 1), stops)
    glossTopShade(f, max(0.0, rad - 1), if own: [90, 30] else: [40, 12], white)
  else:
    let (top, foot) = if hot: (color(249, 249, 250), color(231, 232, 234))
                      else: (color(244, 244, 246), color(225, 226, 229))
    roundRectShaded(r, rad, color(196, 198, 203), color(202, 204, 209))
    roundRectShaded(f, max(0.0, rad - 1), top, foot)
    glossTopShade(f, max(0.0, rad - 1), [255, 140], white)

proc glossSheetButton*(r: Rect; pressed: bool; kind = 0) =
  ## Gloss: a button of an action sheet, as iOS 6 drew one -- in a dark well, light gray lit at
  ## its top (`kind` 0), red (1: Delete), slate (2: Cancel; black on a dark window); blue while
  ## it is pressed.
  if r.w <= 0 or r.h <= 0: return
  let wr = float(min(dp(12), r.h div 2))
  # (its well: darker than the sheet, a light line under it, a shadow inside along its top)
  roundRect(rect(r.x, r.y + 1, r.w, r.h), wr, withAlpha(white, 51))
  roundRect(r, wr, withAlpha(black, 77))
  glossTopShade(r, wr, [150, 70, 20])
  let p = max(2, dp(3))
  let f = inset(r, p)
  let fr = max(0.0, wr - float(p))
  roundRect(rect(f.x, f.y + 1, f.w, f.h + 1), fr, withAlpha(black, 90))
  let (top, mid, foot) =
    if pressed: (mixColor(glossTint(blueStops[0]), white, 0.2), glossTint(blueStops[2]), glossTint(blueStops[3]))
    elif kind == 1: (mixColor(color(212, 12, 13), white, 0.55), color(212, 12, 13), mixColor(color(212, 12, 13), white, 0.3))
    elif kind == 2 and lumaOfColor(th.window) < 128: (mixColor(color(8, 8, 8), white, 0.35), color(8, 8, 8), mixColor(color(8, 8, 8), white, 0.1))
    elif kind == 2: (mixColor(color(43, 48, 56), white, 0.3), color(43, 48, 56), mixColor(color(43, 48, 56), white, 0.05))
    else: (white, color(194, 195, 197), mixColor(color(194, 195, 197), white, 0.6))
  glossStopsAt(f, fr, [(0.0, top), (0.7, mid), (1.0, foot)])
  roundFrame(f, fr, 1, withAlpha(white, 26))

proc glossAlertButton*(r: Rect; pressed: bool; primary = false) =
  ## Gloss: a button of an alert, as iOS 6 drew one -- the alert's blue lit as glass, its top
  ## half lighter with a hard edge at its middle (`primary`, the last of two: lighter still), a
  ## dark line round it, a faint light one under it. Pressed: darker.
  if r.w <= 0 or r.h <= 0: return
  let rad = float(min(dp(5), r.h div 2))
  roundRect(rect(r.x, r.y + 1, r.w, r.h), rad, withAlpha(white, 51))
  roundRect(r, rad, withAlpha(black, 102))
  let base = glossTint(color(16, 32, 78))
  let ks = if primary: [0.6, 0.36, 0.24, 0.36] else: [0.4, 0.16, 0.04, 0.08]
  var c: array[4, Color]
  for i in 0 .. 3:
    c[i] = mixColor(base, white, ks[i])
    if pressed: c[i] = mixColor(c[i], black, 0.3)
  glossTwoTone(inset(r, 1), max(0.0, rad - 1), c[0], c[1], c[2], c[3])

proc glossText*(x, y: int; s: string; c: Color; bold = true; shadowDown = false) =
  ## Gloss: text pressed into its face, as it was written then: a dark line above white text
  ## (on a bar, a blue button), a white one under dark text (`shadowDown`: on a light face).
  if shadowDown: text(x, y + 1, s, withAlpha(white, 190), bold)
  else: text(x, y - 1, s, withAlpha(black, 95), bold)
  text(x, y, s, c, bold)

proc buttonBold*(): bool =
  ## A push button's label is bold (Gloss's buttons on a light window).
  glossLook() and not onDark() and lumaOfColor(th.face) >= 160

proc buttonInk*(pressed: bool; enabled = true; primary = false): Color =
  ## The color of a push button's label as the look writes it: the scheme's text; Gloss on a
  ## light window, iOS 6's dark gray -- white on the blue of the default button (`primary`)
  ## and of one pressed; Harmony, the highlight (white on the default button's).
  if lumenLook():
    # (0.99.46: WinUI's: held, fainter)
    if primary or lumenDressed(): lumenOnAccent(pressed, enabled)
    elif not enabled: th.gray
    elif pressed: secondaryText()
    else: th.text
  elif not enabled: th.gray
  elif flatLook():
    # (Harmony: the label in the scheme's text on its gray pill, the accent's ink on the main
    # button's -- 0.99.44: as today's flat apps, the highlight before)
    if primary: mainInk() else: th.text
  elif buttonBold() and (pressed or primary): white
  elif primary and modernGlass(): white
  elif buttonBold(): color(60, 60, 60)
  else: th.text

proc buttonLabel*(x, y: int; label: string; ink: Color; bold: bool) =
  ## (a push button's label with its mnemonic: Gloss's pressed into its face -- a white line
  ## under dark text, a dark one over white text)
  if buttonBold():
    if lumaOfColor(ink) >= 160: drawLabel(x, y - 1, label, withAlpha(black, 100), bold)
    else: drawLabel(x, y + 1, label, withAlpha(white, 200), bold)
  drawLabel(x, y, label, ink, bold)

proc glassTrack*(r: Rect) =
  ## Glass: the track a segmented choice sits in -- a page's tabs, `segmented`: a capsule a
  ## little darker than the window (lighter on a dark one).
  if r.w > 0 and r.h > 0:
    if glossLook():
      glassFace(r, radius = float(min(dp(6), r.h div 2)))
      return
    if onMaterialNow():
      materialFace(r, float(r.h) / 2, false, false, sunk = true)
      return
    roundRect(r, float(r.h) / 2, if liquidLook(): withAlpha(color(118, 118, 128), if onDark(): 61 else: 31)   # (0.99.46: over what it is on)
                                 else: mixColor(th.window, th.text, if flatLook(): 0.06 elif onDark(): 0.12 else: 0.07))

proc softShadow*(r: Rect; radius: float; depth = 4) =
  ## Glass: the soft shadow of a surface floating over the window -- a menu, a dropped list, a
  ## dialog -- under `r`, `depth` pixels wide; drawn before the surface. (Gloss: deeper.)
  if lumenLook():
    lumenShadow(r, radius)
    return
  if flatLook():
    # (Harmony: no shadow -- a hairline round it, all it takes to stand off what is under it)
    roundFrame(inset(r, -1), radius + 1, 1, lookHair())
    return
  let depth = if glossLook(): depth + 2 else: depth
  # (shadows in layers whose edges fade, 0.94 -- one shape each, only where they show past the
  # surface: a frosted one does not blur its own shadow)
  elevation(r, radius, if depth >= 3: elFloat else: elCard)

# ---- control styles: a kind of control drawn your way ------------------------------------------

type
  Paint* = object
    ## A fill: one color (`to` with no alpha), or shaded from `color` at its top to `to` at its
    ## foot.
    color*, to*: Color

  ControlStyle* = object
    ## How a kind of control is drawn in place of the look's way -- app-wide in `buttonStyle`,
    ## `segmentStyle`, `switchStyle`, `sliderStyle`, or for the controls of a block with
    ## `styled`. A style whose `face` has no alpha is off: the look draws the control. What is
    ## left unset takes a sensible value from what is set.
    face*: Paint           ## its face; a segmented choice's, a switch's, a slider's track
    hover*: Paint          ## under the pointer (none: the face a little lighter)
    pressed*: Paint        ## held down (none: the face a little darker)
    selected*: Paint       ## what is chosen or on: the default button, the chosen segment, a
                           ## switch that is on, a slider's filled part (none: the accent)
    knob*: Paint           ## a switch's and a slider's knob (none: white)
    ink*: Color            ## its label (none: the look's)
    selectedInk*: Color    ## ... on what is chosen (none: the accent's ink)
    border*: Color         ## a line round it (none: no line)
    selectedBorder*: Color ## (0.99.44) ... round what is chosen (none: `border`) -- the default
                           ## button's its own face's, a chosen chip's a stronger tint
    borderWidth*: float    ## ... its width, design pixels (0: 1)
    radius*: float         ## its corners, design pixels (0: square; 999: a capsule)
    shadow*: int           ## a soft shadow under it, design pixels deep (0: none)
    text*: TextStyle       ## its label's style (bold, a size...); the default: the look's
    keepLook*: bool        ## (0.99.51) a slider's or a switch's: the look goes on drawing it -- its shapes, how it
                           ## moves, the glass its knob swells into while it is held --, in the style's colors alone:
                           ## `face` its track, `selected` what is filled or on, `knob` its knob and that glass's
                           ## tint. Each left unset is the look's own; `face` need not be set.

var
  buttonStyle*: ControlStyle     ## push buttons (`button`, `buttonAt`), app-wide: see `ControlStyle`
  segmentStyle*: ControlStyle    ## `segmented` choices, app-wide
  switchStyle*: ControlStyle     ## `toggle`'s switches, app-wide
  sliderStyle*: ControlStyle     ## `slider`s, app-wide
  fieldStyle*: ControlStyle
    ## (0.99.42) text fields -- `edit`, `combo`, `searchBox`, `datePicker` -- app-wide: `face` the
    ## field's fill, `hover` under the pointer, `border` and `borderWidth` its line, `radius`, a
    ## `shadow`, `selected` the ring while it has the keys (none: the highlight); its words in
    ## `ink`, else the scheme's `fieldText` where it reads on `face` (0.99.47). A `menuButton` and a `splitButton` take `buttonStyle`.
  checkStyle*: ControlStyle
    ## (0.99.43) check boxes and radio buttons: `face` the box off, `selected` on, `selectedInk`
    ## the tick or the dot (none: the accent's ink), `border` its line (none: a faint one of the
    ## label's color), `radius` a box's corners (a radio button is round), `ink` and `text` the
    ## label
  toolStyle*: ControlStyle
    ## (0.99.43) tool buttons (`toolButton`): `face` at rest -- `withAlpha(c, 1)`: none until the
    ## pointer is over it --, `hover`, `pressed`, `selected` one switched on (`down`), `ink` its
    ## glyph or words, `selectedInk` a `checked` one's, `radius`, `border`
  linkStyle*: ControlStyle
    ## (0.99.43) links (`link`): `ink` (none: the accent), `selectedInk` under the pointer,
    ## `text`; nothing is drawn behind it -- any `face` turns the style on
  chipStyle*: ControlStyle
    ## (0.99.43) chips (`chips`) and tags (`pill`): `face`, `selected` a chosen chip, `ink`,
    ## `selectedInk`, `border`, `radius`, `text`
  cardStyle*: ControlStyle
    ## (0.99.43) cards -- `surfaceCard`, `cardFace`, `statTile`, `floatCard`: `face`, `border`,
    ## `borderWidth`, `radius`, `shadow`; `ink` and `text` a card's title
  tabStyle*: ControlStyle
    ## (0.99.43) tabs (`tabStrip`): `face` the strip behind them, `selected` the chosen tab,
    ## `ink`, `selectedInk`, `hover`, `radius`, `border`, `text`
  listStyle*: ControlStyle
    ## (0.99.43) the chosen row of a list, a table, a tree (`selectFill`): `selected` its fill
    ## (none: the scheme's highlight), `radius`, `border`; the words on it stay the scheme's
    ## `selectText`, as the fill's color is the scheme's `select` unless `selected` says
  menuStyle*: ControlStyle
    ## (0.99.43) menus that drop down or pop up, a combo box's list: `face`, `border`, `radius`,
    ## `shadow`, `selected` the lit item
  progressStyle*: ControlStyle
    ## (0.99.43) progress bars (`progress`): `face` the track, `selected` what is done, `border`,
    ## `radius`, `ink` and `text` its words
  bubbleStyle*: ControlStyle
    ## (0.99.43) message bubbles (`messageBubble`, `typingBubble`): `face` the other side's,
    ## `selected` yours, `ink`, `selectedInk`, `radius`, `text`
  sheetStyle*: ControlStyle
    ## (0.99.43) sheets (`sheetCard`, a rising `floatCard`): `face`, `border`, `radius`
  tipStyle*: ControlStyle
    ## (0.99.43) tooltips: `face`, `ink`, `border`, `radius`, `shadow`, `text`
  scrollStyle*: ControlStyle
    ## (0.99.43) scroll bars: `face` the track (alpha 1: none), `knob` the thumb (`hover` while
    ## the pointer is on it or it is dragged), `ink` the arrows, `radius` the thumb's corners
    ## (999: round); the thin bars of the newer looks (`overlayBars`) in `knob` too

proc paint*(c: Color): Paint = Paint(color: c)
  ## A fill of one color.

proc paint*(top, foot: Color): Paint = Paint(color: top, to: foot)
  ## A fill shaded from `top` to `foot`.

template styled*(which: var ControlStyle; st: ControlStyle; body: untyped) =
  ## The controls of `body` of that kind drawn in `st`: `styled(buttonStyle, pill): button("OK")`.
  let savedStyle = which
  which = st
  try:
    body
  finally:
    which = savedStyle

proc styleOn*(s: ControlStyle): bool {.inline.} = s.face.color.a != 0
  ## The style is on: it draws its controls (its face has a color).

proc styleDraws*(s: ControlStyle): bool {.inline.} = s.styleOn and not s.keepLook
  ## (0.99.51) The style draws its controls itself (`keepLook`: the look does, in its colors).

proc fillPaint*(r: Rect; radius: float; p: Paint) =
  ## `r` filled with `p`, its corners rounded `radius`.
  if p.color.a == 0: return
  if p.to.a == 0: roundRect(r, radius, p.color)
  else: roundRectShaded(r, radius, p.color, p.to)

proc styleRadius*(s: ControlStyle; r: Rect): float =
  ## The corners a control drawn in `s` has at `r`.
  min(float(min(r.w, r.h)) / 2, if s.radius >= 999: 1e9 else: dpf(s.radius))

proc shaded(p: Paint; k: float): Paint =
  ## (a paint lighter (k > 0) or darker (k < 0))
  let c = if k > 0: color(255, 255, 255) else: color(0, 0, 0)
  Paint(color: mixColor(p.color, c, abs(k)),
        to: if p.to.a == 0: p.to else: mixColor(p.to, c, abs(k)))

proc styledFace*(s: ControlStyle; r: Rect; down = false; hot = false; chosen = false) =
  ## A control's face drawn in style `s`: its shadow, its fill as it is now -- held, under the
  ## pointer, chosen -- and the line round it.
  let rad = styleRadius(s, r)
  if s.shadow > 0 and not down: softShadow(r, rad, dp(s.shadow))
  let p = if chosen: (if s.selected.color.a != 0: s.selected else: paint(accentColor()))
          elif down: (if s.pressed.color.a != 0: s.pressed else: shaded(s.face, -0.14))
          elif hot: (if s.hover.color.a != 0: s.hover else: shaded(s.face, 0.08))
          else: s.face
  fillPaint(r, rad, if chosen and down: shaded(p, -0.12) else: p)
  let line = if chosen and s.selectedBorder.a != 0: s.selectedBorder else: s.border
  if line.a != 0:
    roundFrame(r, rad, max(1.0, dpf(if s.borderWidth > 0: s.borderWidth else: 1.0)), line)

proc styledInk*(s: ControlStyle; chosen = false; enabled = true): Color =
  ## The label's color of a control drawn in style `s`.
  if not enabled: th.gray
  elif chosen: (if s.selectedInk.a != 0: s.selectedInk else: accentInk())
  elif s.ink.a != 0: s.ink
  else: th.text

proc styledKnob*(s: ControlStyle; cx, cy, rad: float; down = false) =
  ## A switch's or a slider's round knob in style `s`: a soft shadow, its paint; (0.99.44) a ring
  ## of the style's `border` round it when it has one (the Web look's slider: shadcn/ui's).
  disc(cx, cy + 1, rad + 0.5, withAlpha(color(0, 0, 0), 50))
  let p = if s.knob.color.a != 0: s.knob else: paint(color(255, 255, 255))
  let p2 = if down: shaded(p, -0.08) else: p
  var rr = rad
  if s.border.a != 0:
    disc(cx, cy, rad, s.border)
    rr = rad - max(1.0, dpf(if s.borderWidth > 0: s.borderWidth else: 1.0))
  if p2.to.a == 0: disc(cx, cy, rr, p2.color)
  else: discShaded(cx, cy, rr, p2.color, p2.to)

proc glassPlate*(r: Rect; radius: float; back = th.field; lift = 3) =
  ## Glass: a card standing over the window -- a group of rows, a floating tab bar, a pill of a
  ## button: a soft shadow round it (`lift` pixels wide), faintly blue on a light window; `back`
  ## in it, a hairline round it.
  if r.w <= 0 or r.h <= 0: return
  if flatLook():
    # (a card of one color; a hairline round it where it is as light as the window -- 0.99.44:
    # Harmony's on a light window always, as today's flat cards have one)
    let (rr, sm) = smoothShape(r, radius)
    roundRect(r, rr, back, sm)
    if nearColor(back, th.window) or not onDark(): roundFrame(r, rr, 1, lookHair(), sm)
    return
  # (its shadows in layers, faintly blue on a light window -- 0.94 -- and the surface's own,
  # `liftedFace`: no line round it)
  let (rr, _) = smoothShape(r, radius)
  if lift > 0:
    elevation(r, rr, if lift >= 6: elFloat else: elCard, ink = color(34, 64, 128))
  liftedFace(r, back, radius, shade = false)
  rimLight(r, rr)

proc glassBlue*(r: Rect; radius: float; pressed = false; c = Color(); glow = true) =
  ## Glass: a vivid face in the highlight (or `c`) -- the chosen row, the default button, the
  ## chosen segment: lit from above, a light line along its top, glowing on the window round it
  ## (`glow`; not while `pressed`).
  if r.w <= 0 or r.h <= 0: return
  let c = if c.a == 0: accentColor() else: c
  let base = if pressed: mixColor(c, black, 0.18) else: c
  if onMaterialNow() or flatLook():
    roundRect(r, radius, base)          # (on the glass material, in Harmony: flat, one color)
    return
  if liquidLook():
    liquidFace(r, radius, pressed, tint = c, lift = glow)   # (0.99.44: tinted Liquid Glass)
    return
  if glow and not pressed:
    # (its glow: one soft shape under it, a little down -- 0.93)
    softRoundRect(rect(r.x, r.y + dp(2), r.w, r.h), radius, float(dp(8)), withAlpha(c, 90))
  roundRectShaded(r, radius, mixColor(base, white, 0.24), mixColor(base, black, 0.12))
  let cut = int(radius * 0.8)
  if r.w > 2 * cut + 2 and r.h >= 6 and not pressed:
    hline(r.x + cut, r.y + 1, r.w - 2 * cut, withAlpha(white, 84))

proc glossMenuEdge*(): int =
  ## Gloss: how wide the dark frame round a popover, a menu, a dropped list is (0 in the other
  ## looks).
  if glossLook(): max(4, dp(6)) else: 0

proc glossPopoverFrame*(r: Rect; arrowX = -1; arrowUp = true) =
  ## Gloss: the dark frame of a popover round `r` -- as tablets had it then: in the scheme's
  ## hue (`glossTone`), lit at its top, the corners of `r` rounded off in it, an arrow at
  ## `arrowX` (up from its top, or down from its foot; -1: none). Drawn outside `r`: what is in
  ## `r` is the caller's, before or after.
  let edge = max(4, dp(6))
  let fr = inset(r, -edge)
  let rad = float(dp(10))
  let top = glossTone(0.385, 0.41)
  let foot = glossTone(0.65, 0.13)
  let line = glossTone(0.7, 0.08)
  for strip in [rect(fr.x, fr.y, fr.w, edge), rect(fr.x, r.y + r.h, fr.w, edge),
                rect(fr.x, r.y, edge, r.h), rect(r.x + r.w, r.y, edge, r.h)]:
    pushClip(strip)
    roundRect(fr, rad, line)
    roundRectShaded(inset(fr, 1), rad - 1, top, foot)
    popClip()
  hline(fr.x + int(rad), fr.y + 1, fr.w - 2 * int(rad), withAlpha(white, 80))
  # (the corners of `r` rounded: the frame's color outside a small arc in each)
  let cr = float(max(3, dp(5)))
  for (cx, cy, sx, sy) in [(r.x, r.y, 1, 1), (r.x + r.w, r.y, -1, 1), (r.x, r.y + r.h, 1, -1),
                           (r.x + r.w, r.y + r.h, -1, -1)]:
    var pts: seq[(float, float)]
    pts.add (float(cx), float(cy))
    for k in 0 .. 6:
      let a = PI / 2 * float(k) / 6
      pts.add (float(cx) + float(sx) * (cr - cr * cos(a)), float(cy) + float(sy) * (cr - cr * sin(a)))
    let t = clamp(float(cy - fr.y) / float(max(1, fr.h)), 0.0, 1.0)
    polygon(pts, mixColor(top, foot, t))
  if arrowX >= 0:
    let ah = max(6, dp(9))
    let ax = clamp(arrowX, fr.x + int(rad) + ah, fr.x + fr.w - int(rad) - ah)
    let at = if arrowUp: fr.y else: fr.y + fr.h - 1
    for k in 0 .. ah:
      let yy = if arrowUp: at - k else: at + k
      let half = ah - k
      hline(ax - half, yy, 2 * half + 1, if arrowUp: top else: foot)
      fill(rect(ax - half - 1, yy, 1, 1), line)
      fill(rect(ax + half + 1, yy, 1, 1), line)
proc frosted*(): bool {.inline.} = uiLook == lookGlass and glassLook() and frostedGlass
  ## Menus, dialogs and dropped lists drawn as frosted glass now (`frostedGlass`, in the Glass
  ## look).

proc lumenAcrylic(): bool {.inline.} = frostedGlass and not glassSolid and not cheapGlass
  ## (0.99.46: the Lumen look's menus and lists see through, as Windows 11's acrylic)

proc frostAlpha(): uint8 = (if onDark(): 208 else: 196)
  ## (how much of a frosted face's color is over the blur)

proc glassFx*(): bool {.inline.} = lookGlass in builtLooks and uiLook == lookGlass and glassLook() and glassEffect
  ## The modern glass effect drawn now (`glassEffect`, in the Glass look).

var glassLight* = 0.28
  ## Where the light falls on the glass effect's glass, across its top: 0.0 its left end .. 1.0
  ## its right (its glint at the foot across from it). The tilt of a phone moves it (`tilted`,
  ## with the sensors on); a pointer or a finger on a pane of glass draws the glint to it.

proc glassParams*(): tuple[blur, alpha, lens: int] =
  ## How the glass effect's glass is drawn now, by `glassTint`: how far what is under it is
  ## blurred, how much of its own color is over it (of 255) and how far in its edge bends what
  ## is under it (`backdropBlur`'s `lens`). Clear: a light blur, little color, a deep lens;
  ## tinted: frosted, more color, a shallow lens.
  let t = clamp(glassTint, 0.0, 1.0)
  let dark = onDark()
  result.blur = dp(int(round(5.0 + 15.0 * t)))
  result.alpha = int(round((if dark: 92.0 else: 70.0) + (if dark: 110.0 else: 120.0) * t))
  result.lens = dp(int(round(14.0 - 7.0 * t)))

proc concentric*(outer: float; inset: int; least = 0.0): float =
  ## The corner radius of a shape `inset` pixels inside one rounded `outer`, so their curves keep
  ## one center -- a card in a sheet, a button in a bar --, never less than `least`: the glass
  ## effect rounds things inside each other so.
  max(least, outer - float(inset))

proc glassRim*(r: Rect; radius: float) =
  ## The lit edge of a pane of glass in `r` (`glassSurface`): a bright line round its top
  ## fading down its sides, a faint one at its foot where the light comes through, a second line
  ## of light just inside its top, and a faint dark hairline round it to set it off what is
  ## behind. With the glass effect, a glint where the light falls (`glassLight`) -- under the
  ## pointer or a finger when one is on it -- and a fainter one across at its foot.
  if r.w <= 2 or r.h <= 2: return
  let dark = onDark()
  let half = r.h div 2
  if glassFx() and r.w >= dp(24):
    let over = canHover() and mouseIn(r) or ui.mouseDown and mouseIn(r)
    let f = if over: clamp((ui.mx - r.x) / max(1, r.w), 0.08, 0.92) else: glassLight
    let lx = r.x + int(float(r.w) * f)
    let rx = r.x + r.w - (lx - r.x)
    let span = max(dp(18), r.w * 2 div 5)
    for k in 1 .. 4:
      let w = span * k div 4
      pushClip(rect(lx - w div 2, r.y - 1, w, max(3, r.h div 3)))
      roundFrame(r, radius, 1, withAlpha(white, if dark: 16 else: 30))
      popClip()
      pushClip(rect(rx - w div 2, r.y + r.h - max(3, r.h div 3), w, max(3, r.h div 3) + 1))
      roundFrame(r, radius, 1, withAlpha(white, if dark: 9 else: 18))
      popClip()
  # (0.99.46: fainter, as iOS's -- a breath of a line, brighter along its top)
  roundFrame(inset(r, -1), radius + 1, 1, withAlpha(black, if dark: 70 else: 15))
  pushClip(rect(r.x - 1, r.y - 1, r.w + 2, half + 1))
  roundFrame(r, radius, 1, withAlpha(white, if dark: 48 else: 220))
  popClip()
  pushClip(rect(r.x - 1, r.y + half, r.w + 2, r.h - half + 1))
  roundFrame(r, radius, 1, withAlpha(white, if dark: 26 else: 110))
  popClip()
  pushClip(rect(r.x, r.y, r.w, max(2, r.h div 4)))
  roundFrame(inset(r, 1), max(0.0, radius - 1), 1, withAlpha(white, if dark: 14 else: 90))
  popClip()

proc glassSheen(r: Rect; radius: float) =
  ## (light coming down from the top of a pane of glass, fading out before its middle)
  let dark = onDark()
  let top = if dark: 26 else: 70
  let n = max(1, r.h * 45 div 100)
  masked(r, radius):
    for k in 0 ..< n:
      let a = top * (n - k) div n
      if a > 0: hline(r.x, r.y + k, r.w, withAlpha(white, a))

# ---- the glass material ---------------------------------------------------------------------------
#
# A frosted card that is mostly itself: one flat body, a band of light laid across it from its
# lower left to its upper right, the accent glowing up from under its foot, a fine grain and a
# hairline rim lit at its upper left and lower right -- drawn over what is behind it, blurred,
# as much of that showing as `GlassShow` says. The parts that do not change (the band, the glow,
# the grain, the rim and the corners) are one picture per size and accent, made once.

type
  GlassShow* = enum
    ## How much of what is behind a pane of the glass material shows through it.
    gsClear,         ## a quarter to a third of it, hardly blurred
    gsFrosted,       ## about half, blurred
    gsSolid          ## none: the body alone (also with `glassSolid`)
    gsTint           ## as clear, over what is under it as it is: nothing blurred, never the cheap
                     ## form -- a picture the app blurred itself under the pane (0.99.10)

  GlassRecipe* = object
    ## The glass material's numbers (`glassMaterial`): one for dark pages (`glassRecipeDark`),
    ## one for light ones (`glassRecipeLight`), the window's colors choosing.
    body*: Color          ## the body: one flat shade
    band*: float          ## the light band's white at its middle (0 .. 1), clear at both ends
    glow*: float          ## the accent's glow at its middle (0 .. 1), rising from under the foot
    glowReach*: float     ## how far up the glow reaches, times the pane's height
    grainLow*, grainHigh*: int  ## each pixel's grain, levels darker .. lighter, fixed to its place
    rim*: array[5, float] ## the hairline rim's white, from the upper left to the lower right
    rimWidth*: float      ## the rim's width, design pixels (just inside the edge)
    radius*: float        ## the corners, design pixels, as a circle's radius would be
                          ## (`glassMaterial`'s `radius` below 0)
    squircle*: bool       ## the corners a squircle's continuous curve, not a circle's arc: as
                          ## round, drawn over a longer stretch of the sides
    clearShows*: float    ## how much of what is behind shows through `gsClear`, `gsTint` (0 .. 1)
    frostedShows*: float  ## ... through `gsFrosted`
    blur*: int            ## how far `gsFrosted` blurs it, design pixels
    shadow*: int          ## the soft shadow under it, pixels deep (0: none)
    edge*: float          ## a dark hairline at the very edge (0 .. 1 black): what gives a white
                          ## pane its outline on a white page, where its white rim can't (0.87)

var
  glassRecipeDark* = GlassRecipe(body: color(0x1e, 0x1f, 0x21), band: 0.13, glow: 0.34,
                                 glowReach: 0.5, grainLow: -3, grainHigh: 4, rim: [0.70, 0.25, 0.11, 0.25, 0.55],
                                 rimWidth: 1.3, radius: 34, squircle: true, clearShows: 0.3,
                                 frostedShows: 0.5, blur: 40, shadow: 0)
    ## The glass material on a dark page: a dark frosted card, mostly itself.
  glassRecipeLight* = GlassRecipe(body: color(0xf7, 0xf8, 0xfb), band: 0.5, glow: 0.16,
                                  glowReach: 0.45, grainLow: -1, grainHigh: 1, rim: [0.95, 0.6, 0.35, 0.6, 0.85],
                                  rimWidth: 1.3, radius: 34, squircle: true, clearShows: 0.14,
                                  frostedShows: 0.24, blur: 40, shadow: 8, edge: 0.09)
    ## ... on a light page: a clean, cool white, so dark words read on it over a dark picture
    ## too -- a soft sheen across it, a white rim inside a faint dark hairline, a soft shadow
    ## under it (0.87: whiter and cooler than 0.86's warm gray).

var glassFromScheme* = true
  ## The glass material's body (`glassRecipe`) in the color scheme's own colors -- its field's,
  ## a little of its window in it: a warm scheme's cards warm, a cool one's cool (0.92); false:
  ## the recipes' own body, a cool white or a neutral dark whatever the scheme (as before). Glass
  ## Light and Glass Dark, the look's own schemes, keep the recipes' body; an app that gives a
  ## recipe a body of its own keeps it either way.

const
  recipeLightBody = color(0xf7, 0xf8, 0xfb)   # (the recipes' own bodies, as they come)
  recipeDarkBody = color(0x1e, 0x1f, 0x21)

proc glassRecipe*(): GlassRecipe =
  ## The glass material's numbers now: the dark ones on a dark page, else the light -- their body
  ## the scheme's (`glassFromScheme`; Glass Light's and Glass Dark's as the material was made).
  let dark = onDark()
  result = if dark: glassRecipeDark else: glassRecipeLight
  if glassFromScheme and result.body == (if dark: recipeDarkBody else: recipeLightBody) and
     th.select != HighContrast.select and th.window != GlassLight.window and th.window != GlassDark.window:
    # (a card a shade off the window, of the field's color: light, the field with a quarter of
    # the window in it; dark, the field and the window halfway)
    result.body = mixColor(th.field, th.window, if dark: 0.5 else: 0.25)

proc materialRadius*(): float =
  ## The glass material's corners now, logical pixels (`GlassRecipe.radius`).
  dpf(glassRecipe().radius)

type MaterialKey = tuple[w, h, rad, accent, body: int; squircle: bool; recipe: Hash; strip: int]

var
  materialPics: Table[MaterialKey, tuple[pic: Bitmap; used, frame: int]]
  materialUse = 0

proc materialAtRest() {.nimcall.} =
  ## (0.99.11: the app resting -- `restTrimMs` --: the material's pictures not drawn in this frame
  ## let go of: an animated pane's sizes, a page left)
  var gone: seq[MaterialKey]
  for k, e in materialPics:
    if e.frame < ui.frameNo: gone.add k
  for k in gone: materialPics.del k

onRest(materialAtRest)

proc recipeHash(g: GlassRecipe): Hash =
  var h: Hash = 0
  h = h !& hash(int(g.body.r) shl 16 or int(g.body.g) shl 8 or int(g.body.b))
  for v in [g.band, g.glow, g.glowReach, g.rimWidth, g.radius, g.edge]: h = h !& hash(int(v * 10000))
  for v in g.rim: h = h !& hash(int(v * 10000))
  h = h !& hash(g.grainLow * 100 + g.grainHigh) !& hash(g.squircle)
  !$h

proc makeMaterial(w, h: int; rad: float; squircle: bool; accent: Color; bodyAlpha: float;
                  g: GlassRecipe; scale: float; y0 = 0; rows = -1): Bitmap =
  ## (the picture of the material's still parts, `w` x `h` device pixels: what is outside its
  ## corners clear; the body in it too, `bodyAlpha` of it -- 1 a solid pane. `y0`, `rows`: only
  ## those rows of it, a strip of a big pane)
  let n = if rows < 0: h else: clamp(rows, 0, h - y0)
  result = newBitmap(w, n)
  let fw = float(w)
  let fh = float(h)
  let rimW = max(1.0, g.rimWidth * scale)
  let bodyLuma = max(8.0, float(lumaOfColor(g.body)))
  # (the glow: a circle whose middle is just under the foot's)
  let gx = fw / 2
  let gy = fh + fh * 0.3
  let gr = max(1.0, fh * (0.3 + g.glowReach))
  let invW = 1 / fw
  let invH = 1 / fh
  for row in 0 ..< n:
    let y = row + y0
    let fy = float(y) + 0.5
    let yh = fy * invH                     # (the row's share of the height: the band's, the rim's)
    for x in 0 ..< w:
      let fx = float(x) + 0.5
      # how much of the pixel is inside, and how far in from the edge it is
      var inside = 1.0
      var depth = min(min(fx, fw - fx), min(fy, fh - fy))
      if rad > 0.5:
        let cx = if fx < rad: rad elif fx > fw - rad: fw - rad else: -1.0
        let cy = if fy < rad: rad elif fy > fh - rad: fh - rad else: -1.0
        if cx >= 0 and cy >= 0:
          let d = if squircle: float(squircleReach(float32(fx - cx), float32(fy - cy), float32(rad)))
                  else: sqrt((fx - cx) * (fx - cx) + (fy - cy) * (fy - cy))
          depth = rad - d
      inside = clamp(depth + 0.5, 0.0, 1.0)
      if inside <= 0:
        continue
      # the colors laid over one another, premultiplied: (body,) band, glow, grain, rim
      var r, gg, b, a: float
      template over(cr, cg, cb, ca: float) =
        let k = clamp(ca, 0.0, 1.0)
        r = cr * k + r * (1 - k)
        gg = cg * k + gg * (1 - k)
        b = cb * k + b * (1 - k)
        a = k + a * (1 - k)
      if bodyAlpha > 0: over(float(g.body.r), float(g.body.g), float(g.body.b), bodyAlpha)
      # the band: from the lower left corner to the upper right one, its white along that
      # diagonal and clear at the other two corners
      let t = 1 - abs(fx * invW + yh - 1)
      over(255, 255, 255, g.band * t * t * (3 - 2 * t))
      if accent.a != 0 and g.glow > 0:
        let d = 1 - sqrt((fx - gx) * (fx - gx) + (fy - gy) * (fy - gy)) / gr
        if d > 0: over(float(accent.r), float(accent.g), float(accent.b), g.glow * d * d)
      # the grain: a few levels lighter or darker, as the body is
      if g.grainHigh > g.grainLow:
        let lv = g.grainLow + int(grainAt(x, y)) * (g.grainHigh - g.grainLow + 1) div 256
        if lv > 0: over(255, 255, 255, float(lv) / max(8.0, 255 - bodyLuma))
        elif lv < 0: over(0, 0, 0, float(-lv) / bodyLuma)
      # the rim: just inside the edge, lit at the upper left and the lower right
      let edgeW = if g.edge > 0: max(1.0, scale * 0.8) else: 0.0
      let rc = clamp(depth - edgeW + 0.5, 0.0, 1.0) - clamp(depth - edgeW - rimW + 0.5, 0.0, 1.0)
      if rc > 0:
        let u = clamp((fx * invW + yh) / 2, 0.0, 1.0) * 4
        let i = min(3, int(u))
        let wv = g.rim[i] + (g.rim[i + 1] - g.rim[i]) * (u - float(i))
        over(255, 255, 255, wv * rc)
      # (outside the rim: the dark hairline at the very edge, a light pane's outline)
      if edgeW > 0:
        let ec = clamp(depth + 0.5, 0.0, 1.0) - clamp(depth - edgeW + 0.5, 0.0, 1.0)
        if ec > 0: over(20, 28, 44, g.edge * ec)
      a *= inside
      if a <= 0.002: continue
      let ia = 1 / max(a, 1e-6) * inside
      result.px[row * w + x] = (uint32(clamp(a * 255 + 0.5, 0, 255)) shl 24) or
        (uint32(clamp(r * ia, 0, 255)) shl 16) or (uint32(clamp(gg * ia, 0, 255)) shl 8) or
        uint32(clamp(b * ia, 0, 255))
  result.opaque = false
  changed(result)

const MaterialStrip = 120
  ## (a big pane's strips, in device pixels: whole for any pixel scale up to 6 and 8)

proc materialPicture(r: Rect; rad: float; squircle: bool; accent: Color; bodyAlpha: float;
                     g: GlassRecipe; strip = -1): Bitmap =
  ## (the material's still parts for `r`, made once for its size, corners, accent and numbers --
  ## or, `strip` 0 and on, that strip of it, `MaterialStrip` device rows; the ones used last kept)
  let s = max(1, pxScale)
  let key: MaterialKey = (r.w * s, r.h * s, int(rad * float(s) * 16),
                          int(accent.a) shl 24 or int(accent.r) shl 16 or int(accent.g) shl 8 or
                          int(accent.b), int(bodyAlpha * 255 + 0.5), squircle, recipeHash(g), strip)
  inc materialUse
  materialPics.withValue(key, e):
    e.used = materialUse
    e.frame = ui.frameNo
    return e.pic
  result = if strip < 0:
             makeMaterial(r.w * s, r.h * s, rad * float(s), squircle, accent, bodyAlpha, g,
                          ui.k * float(s))
           else:
             makeMaterial(r.w * s, r.h * s, rad * float(s), squircle, accent, bodyAlpha, g,
                          ui.k * float(s), y0 = strip * MaterialStrip, rows = MaterialStrip)
  materialPics[key] = (result, materialUse, ui.frameNo)
  # (the last 96 kept, and no more than a budget of the device's memory: on a big screen a pane
  # is megabytes -- 0.87)
  var bytes = 0
  for k, e in materialPics: bytes += e.pic.w * e.pic.h * 4
  let budget = int(cacheBudget(0.01, 8 * 1048576, 64 * 1048576))
  while materialPics.len > 1 and (materialPics.len > 96 or bytes > budget):
    var oldest: MaterialKey
    var least = high(int)
    for k, e in materialPics:
      if e.used < least:
        least = e.used
        oldest = k
    materialPics.withValue(oldest, e): bytes -= e.pic.w * e.pic.h * 4
    materialPics.del oldest

var materialFrame: int
var materialSpent: int64                 # (the microseconds spent making strips this frame)

proc materialMade(r: Rect; rad: float; squircle: bool; accent: Color; bodyAlpha: float;
                  g: GlassRecipe; strip: int): bool =
  ## (that strip of the material is made and kept)
  let s = max(1, pxScale)
  let key: MaterialKey = (r.w * s, r.h * s, int(rad * float(s) * 16),
                          int(accent.a) shl 24 or int(accent.r) shl 16 or int(accent.g) shl 8 or
                          int(accent.b), int(bodyAlpha * 255 + 0.5), squircle, recipeHash(g), strip)
  key in materialPics

proc drawMaterial(r: Rect; rad: float; squircle: bool; accent: Color; bodyAlpha: float;
                  g: GlassRecipe) =
  ## (the material's still parts drawn in `r`: a pane up to about a screen made whole once; a
  ## bigger one -- a list's card as tall as all its rows, most of it scrolled out of sight -- made
  ## and drawn a strip at a time, only the strips seen: 0.88, it was made whole, a page of a
  ## hundred rows tens of megapixels, a second or more on a tablet each time it changed)
  if drawnWithGpu():
    # (0.99.11: the GPU's shader draws it, each pixel as `makeMaterial` makes it -- no picture made,
    # sent or kept: a pane that grows each frame costs what one that stays does)
    materialPane(r, rad, squircle, g.body, bodyAlpha, g.band, accent, g.glow, g.glowReach, g.rim,
                 g.rimWidth * ui.k, g.edge, g.grainLow, g.grainHigh, max(8, int(lumaOfColor(g.body))), ui.k)
    return
  let s = max(1, pxScale)
  let dw = r.w * s
  let dh = r.h * s
  if dw * dh <= 2_400_000 or dh <= 2 * MaterialStrip:
    drawBitmap(r, materialPicture(r, rad, squircle, accent, bodyAlpha, g))
    return
  let seen = intersect(r, clipRect())
  if seen.w <= 0 or seen.h <= 0: return
  let first = max(0, (seen.y - r.y) * s div MaterialStrip)
  let last = min((dh - 1) div MaterialStrip, ((seen.y + seen.h - r.y) * s - 1) div MaterialStrip)
  if materialFrame != ui.frameNo:
    materialFrame = ui.frameNo
    materialSpent = 0
  for k in first .. last:
    let top = k * MaterialStrip
    let rows = min(MaterialStrip, dh - top)
    # (each strip as many logical rows as it has device rows over the scale: MaterialStrip is
    # whole for every integer scale up to 6, and 8)
    let sr = rect(r.x, r.y + top div s, r.w, (rows + s - 1) div s)
    let edge = k == 0 or top + rows >= dh            # (its corners: always made)
    let made = materialMade(r, rad, squircle, accent, bodyAlpha, g, k)
    if not edge and not made and materialSpent >= 6000:
      # (more than a frame should spend making strips -- 6 ms --: the body alone for now, the
      # strip made in a frame soon; a page opened is never held up by its panes)
      if bodyAlpha > 0: fill(sr, withAlpha(g.body, int(clamp(bodyAlpha, 0.0, 1.0) * 255)))
      wakeIn(1)
      continue
    let t0 = getMonoTime()
    drawBitmap(sr, materialPicture(r, rad, squircle, accent, bodyAlpha, g, strip = k))
    if not made: materialSpent += (getMonoTime() - t0).inMicroseconds

var materialUnder = -1   # (`materialBehind`: the mark the pane goes under -- what is on it came first)

onMemoryPressure(proc (level: MemoryPressure) =
  # (memory short, or the app sent to the background: the panes made again when next drawn)
  materialPics.clear())

proc glassCorner*(r: Rect; radius = -1.0): tuple[corner: float; squircle: bool] =
  ## The corners of a pane of the glass material in `r` (`glassMaterial`, its `radius`): how far
  ## along the sides they reach and whether a squircle's -- for a picture drawn in its shape,
  ## `let (c, sq) = glassCorner(r); drawBitmap(r, wallpaper, c, sq)`, or `beginMask(r, c, sq)`
  ## (0.99.10).
  let g = glassRecipe()
  let half = float(min(r.w, r.h)) / 2
  let rad = clamp(if radius < 0: dpf(g.radius) else: radius, 0.0, half)
  # (a squircle as round as a circle of `rad` is 1.84 times as long: as far in at 45 degrees;
  # a pill stays a pill)
  let squircle = g.squircle and rad < half - 0.5
  result = (rad, squircle)
  if squircle: result.corner = min(rad * 1.84, half)

proc glassMaterial*(r: Rect; radius = -1.0; accent = Color(); show = gsFrosted; lift = -1;
                    shows = -1.0) =
  ## A pane of the glass material in `r`: a card, a panel, a sheet, a bar, a control's face --
  ## a dark frosted card that is mostly itself (`glassRecipe`: one flat body, a band of light
  ## from its lower left to its upper right, `accent` glowing up from under its foot -- none
  ## when it has no alpha --, a fine grain that stays put, a hairline rim). `show`: how much of
  ## what is behind shows through it -- clear, frosted (blurred) or solid; solid with
  ## `glassSolid` too, and where the kit can blur nothing (it draws the tinted body then).
  ## `radius` below 0: the recipe's corners (a squircle's). `lift`: a soft shadow under it, the
  ## recipe's on a light page and none on a dark one when below 0. What goes on it -- words,
  ## icons, pictures, controls -- is drawn after it, solid; its controls take its accent in a
  ## `glassAccent` block.
  ##
  ## Over one flat color -- a plain page -- nothing is blurred: the pane is made once and only
  ## drawn. In a window clear where the app draws nothing (`setTransparentWindow`, a floating
  ## window) with nothing of the app's own under the pane, `gsClear` and `gsFrosted` are its body
  ## that see-through (`clearShows`, `frostedShows`) over the other apps: they show through it
  ## tinted, not blurred -- the kit can't read their pixels; `gsSolid` is the body whole (0.87).
  ## `gsTint` (0.99.10): what the app drew under it -- a wallpaper it blurred itself -- seen
  ## through it as it is, as clear; nothing blurred again. `shows` (0.99.15, 0 .. 1): how much of
  ## what is behind shows through this pane, in place of the recipe's (`clearShows`,
  ## `frostedShows`) -- Clear and Clearer as two strengths of one `gsTint` pane; below 0 the
  ## recipe's.
  if r.w <= 0 or r.h <= 0: return
  let g = glassRecipe()
  let (reach, squircle) = glassCorner(r, radius)
  let rad = clamp(if radius < 0: dpf(g.radius) else: radius, 0.0, float(min(r.w, r.h)) / 2)
  let depth = if lift >= 0: lift else: g.shadow
  let solid = show == gsSolid or glassSolid
  var flat: Color
  let flatBehind = not solid and show != gsTint and flatUnder(r, flat, materialUnder)   # (before its own shadow)
  if depth > 0: softShadow(r, rad, depth)
  if not solid:
    let shows = if shows >= 0: clamp(shows, 0.0, 1.0)
                elif show == gsFrosted: g.frostedShows else: g.clearShows
    if show == gsTint:
      drawMaterial(r, reach, squircle, accent, clamp(1 - shows, 0.0, 1.0), g)
      return
    if flatBehind:
      # (0.87: one flat color behind it -- a plain page, nothing in a clear floating window --:
      # its blur would be that color, so the pane is its body over it, made once and only drawn:
      # nothing to blur again each frame, no tiles drawn again round it)
      if flat.a == 0:
        drawMaterial(r, reach, squircle, accent, clamp(1 - shows, 0.0, 1.0), g)
      else:
        var g2 = g
        g2.body = mixColor(flat, g.body, clamp(1 - shows, 0.0, 1.0))
        drawMaterial(r, reach, squircle, accent, 1.0, g2)
      return
    let blur = if show == gsClear: max(1, dp(2)) else: max(1, dp(g.blur))
    backdropBlur(r, blur, withAlpha(g.body, int(clamp(1 - shows, 0.0, 1.0) * 255)), reach,
                 squircle = squircle)
  drawMaterial(r, reach, squircle, accent, if solid: 1.0 else: 0.0, g)

proc materialBehind*(mark: int; r: Rect; radius = -1.0; accent = Color(); show = gsFrosted;
                     lift = -1) =
  ## A pane of the glass material (`glassMaterial`) in `r`, under what was drawn since `mark`
  ## (`cmdMark`, or a slot from `reserveFill`): for a panel whose size is known only once what
  ## is in it is drawn -- a card, a menu.
  let a = cmdMark()
  materialUnder = mark
  glassMaterial(r, radius, accent, show, lift)
  materialUnder = -1
  let b = cmdMark()
  if mark >= 0 and mark <= a and b > a: reorderSpans([(mark, a), (a, b)], [1, 0])

proc materialAccent(c: Color) =
  ## (the scheme's highlight and accent `c` while controls are drawn on the material; none: as
  ## they are)
  if c.a == 0: return
  ui.theme.accent = c
  ui.theme.select = c
  ui.theme.selectText = if lumaOfColor(c) > 170: color(20, 20, 22) else: color(255, 255, 255)
  ui.theme.accentText = ui.theme.selectText

template onMaterial*(accent: Color; body: untyped) =
  ## The controls in `body` drawn on a pane of the glass material (`glassMaterial`): in the
  ## Glass look their tracks and faces see-through -- a little lighter than it on a dark page,
  ## a little darker on a light one, a hairline round them, no shadow --, and what is chosen
  ## or on in `accent` (none: the scheme's highlight) -- the chosen segment, a switch that is
  ## on, a slider's filled part, the default button, the chosen row. (`accent` is any color:
  ## `onMaterial(player.tint)`, 0.87.)
  let savedMaterialTheme = ui.theme
  let savedMaterialDepth = materialDepth
  materialAccent(accent)
  inc materialDepth
  try:
    body
  finally:
    ui.theme = savedMaterialTheme
    materialDepth = savedMaterialDepth

var materialCards: seq[tuple[cell: Rect; mark, pad, minH: int; accent: Color; show: GlassShow;
                             radius: float; theme: Theme; depth: int]]

proc beginMaterialCard*(accent = Color(); show = gsFrosted; w = 0; h = 0; radius = -1.0;
                        pad = -1) =
  ## A card of the glass material in the page's layout (see `materialCard`): `w` wide (0: the
  ## column's width), at least `h` high (0: as tall as what is in it), `pad` round what is in
  ## it (-1: as far in as the material's corners need).
  let cell = beginCell(w, fill = w <= 0)
  let p = if pad >= 0: pad else: max(dp(16), int(min(if radius < 0: materialRadius() else: radius,
                                                    float(dp(48))) * 0.62))
  materialCards.add (cell, cmdMark(), p, h, accent, show, radius, ui.theme, materialDepth)
  materialAccent(accent)
  inc materialDepth
  pushFrame(rect(cell.x + p, cell.y + p, cell.w - 2 * p, 0), reserve = p, inPage = true)

proc endMaterialCard*() =
  ## Ends a `beginMaterialCard`: the material drawn under what was put in it.
  if materialCards.len == 0: return
  let used = popFrame()
  let c = materialCards.pop()
  ui.theme = c.theme
  materialDepth = c.depth
  let natural = used + 2 * c.pad
  let r = rect(c.cell.x, c.cell.y, c.cell.w, max(natural, c.minH))
  materialBehind(c.mark, r, c.radius, c.accent, c.show)
  endCell(r, r.h, natural)

template materialCard*(accent: Color; body: untyped) =
  ## A card of the glass material in the page's layout, as tall as what is in it: `body` laid
  ## out in it, its controls drawn on it (`onMaterial`), what is chosen and its glow in `accent`.
  ## (`beginMaterialCard` takes its width, height, corners and how much shows through it.)
  beginMaterialCard(accent)
  try:
    body
  finally:
    endMaterialCard()

proc materialMuted*(): Color =
  ## The muted gray of words on the glass material: its labels, a value's unit.
  mixColor(th.text, glassRecipe().body, 0.48)

var upperMemo = initLru[Hash, tuple[s, up: string]](128)

proc hasLower(s: string): bool =
  for ch in s:
    if ch in {'a' .. 'z'}: return true

proc upperKept(s: string): ptr string =
  ## (0.99.16: `s.toUpperAscii`, kept -- a material label drawn every frame allocates nothing; it
  ## holds until the next one is kept)
  let e = upperMemo.lookup(hash(s))
  if e != nil and e.s == s: return addr e.up
  let n = upperMemo.slot(hash(s))
  n.s = s
  n.up = s.toUpperAscii
  addr n.up

proc materialLabel*(label: string; value = ""; ink = Color(); apart = false) =
  ## A line on a pane of the glass material: `label` in small capitals of the monospaced font,
  ## muted (`materialMuted`) -- "AVG. SPEED:" --, `value` after it in the same letters in the
  ## text's color, or `ink` (the card's accent) -- "30 KM/H"; `apart`: the value at the line's
  ## far end ("GOAL ... 2.5L"). An empty `label`: the value alone.
  let st = style(mono = true, bold = true, size = 1.2)
  # (both kept first, then found: the second kept may move the first)
  if hasLower(label): discard upperKept(label)
  if hasLower(value): discard upperKept(value)
  let lp = if hasLower(label): upperKept(label) else: unsafeAddr label
  let vp = if hasLower(value): upperKept(value) else: unsafeAddr value
  template lt: string = lp[]
  template vt: string = vp[]
  let lw = if lt.len > 0: textWidth(lt, st) else: 0
  let vw = if vt.len > 0: textWidth(vt, st) else: 0
  let gap = if lt.len > 0 and vt.len > 0: textWidth(" ", st) else: 0
  let r = place(lw + gap + vw, max(lineHeight(st), FontH), fill = apart)
  let y = r.y + (r.h - lineHeight(st)) div 2
  if lt.len > 0: text(r.x, y, lt, materialMuted(), st)
  if vt.len > 0:
    text(if apart: r.x + r.w - vw else: r.x + lw + gap, y, vt, if ink.a != 0: ink else: th.text, st)
  if accessOn:
    var said {.global.}: string        # (0.99.16: made in a room kept)
    said.setLen(0)
    said.add label
    if value.len > 0:
      said.add ' '
      said.add value
    accessNode(arLabel, said, id = 0, r = r)

proc materialValue*(value: string; unit = ""; size = 3.2; ink = Color()) =
  ## A value on a pane of the glass material: large light numerals -- "21.8" -- in the text's
  ## color (or `ink`), and `unit` after them, smaller and muted, on the same line -- "km/h".
  ## `size`: the numerals' size, times the UI's text.
  let vs = style(light = true, size = size)
  let us = style(size = max(1.0, size * 0.42))
  let vw = textWidth(value, vs)
  let gap = if unit.len > 0: dp(8) else: 0
  let uw = if unit.len > 0: textWidth(unit, us) else: 0
  let h = lineHeight(vs)
  let r = place(vw + gap + uw, h)
  text(r.x, r.y, value, if ink.a != 0: ink else: th.text, vs)
  if unit.len > 0:
    # (on the numerals' baseline: the bottoms of the two lines' letters together)
    let base = r.y + int(float(h) * 0.78)
    text(r.x + vw + gap, base - int(float(lineHeight(us)) * 0.78), unit, materialMuted(), us)
  if accessOn: accessNode(arLabel, value & (if unit.len > 0: " " & unit else: ""), id = 0, r = r)

proc glassSurface*(r: Rect; radius: float; tint = Color(); lift = 4; clear = false;
                   material = false) =
  ## A pane of the modern glass (`glassEffect`) in `r`, its corners rounded `radius`: a soft
  ## shadow under it (`lift`), what is under it blurred and seen through it -- bent at its edge
  ## as through a lens --, `tint` over that a little (the field's color when none), a sheen of
  ## light down from its top and its edges lit (`glassRim`), as `glassTint` sets it from clear
  ## to tinted. `clear`: clearer still, for glass over pictures and video (a knob held, a
  ## player's buttons). What goes in it is drawn after it. The floating tab bar, the bars'
  ## buttons, a toast; menus, dialogs, sheets and alerts through `frostedFace`. With
  ## `glassSolid` (reduce transparency) nothing shows through it. `material`: a pane of the
  ## glass material instead (`glassMaterial`, frosted) -- a bar, a card, a menu; the lens
  ## glass is for knobs and small buttons.
  if r.w <= 0 or r.h <= 0: return
  if material and not clear:
    glassMaterial(r, radius, lift = lift)
    return
  if lift > 0: softShadow(r, radius, lift)
  let base = if tint.a == 0: th.field else: Color(r: tint.r, g: tint.g, b: tint.b, a: 255)
  if glassSolid:
    roundRect(r, radius, base)
  else:
    var g = glassParams()
    if clear:
      g.blur = max(dp(2), g.blur div 3)
      g.alpha = g.alpha div 3
      g.lens = g.lens + dp(4)
    backdropBlur(r, g.blur, withAlpha(base, g.alpha), radius, lens = g.lens)
  glassSheen(r, radius)
  glassRim(r, radius)

proc solidOver*(c, under: Color): Color =
  ## (0.99.51) `c`, see-through by its alpha, as it shows on `under`: solid.
  result = mixColor(under, c, float(c.a) / 255)
  result.a = 255

proc glassKnob*(k: Rect; down: bool; enabled = true; tint = Color()) =
  ## The round knob of a slider or a switch in the Glass look: white; with the glass effect,
  ## held, it swells into a lens of clear glass over the track, what is under it showing bent
  ## through it -- as the glass effect's knobs do while they are dragged. `tint` (0.99.51): the
  ## knob in that color, its glass tinted with it.
  let rest = if tint.a != 0: tint else: color(255, 255, 255)
  let kd = min(k.w, k.h)
  let cx = float(k.x) + float(k.w) / 2
  let cy = float(k.y) + float(k.h) / 2
  let pill = liquidLook()
  if down and enabled and glassFx() and not glassSolid:
    # (0.99.44, Liquid Glass: its oblong knob half again as big, a lens)
    let w = if pill: int(float(max(k.w, int(float(kd) * 1.54))) * 1.5) else: int(float(k.w) * 1.7)
    let h = if pill: int(float(k.h) * 1.5) else: int(float(k.h) * 1.3)
    let g = rect(int(cx) - w div 2, int(cy) - h div 2, w, h)
    glassSurface(g, float(h) / 2, if tint.a != 0: tint else: th.field, lift = 3, clear = true)
    if tint.a != 0: roundRect(g, float(h) / 2, withAlpha(tint, 44))
    return
  if pill:
    # (0.99.44: Liquid Glass's knob -- an oblong white capsule, half again as wide as high, a soft
    # shadow under it; a rect wider than high is the knob as it is)
    let w = if k.w > k.h: k.w else: int(float(kd) * 1.54)
    let p = rect(int(cx) - w div 2, k.y, w, k.h)
    let rad = float(p.h) / 2
    softRoundRect(rect(p.x, p.y + dp(1), p.w, p.h), rad, float(dp(4)), withAlpha(color(0, 0, 0), 46))
    roundRect(p, rad, if not enabled: mixColor(th.face, th.gray, 0.3)
                      elif down: (if tint.a != 0: mixColor(tint, black, 0.07) else: color(236, 237, 240)) else: rest)
    roundFrame(p, rad, 1, withAlpha(color(0, 0, 0), 14))
    return
  if flatLook():
    # (Harmony: white, a hairline round it -- no shadow)
    disc(cx, cy, float(kd) / 2 - 0.5,
         if not enabled: mixColor(th.face, th.gray, 0.3) elif down: mixColor(rest, th.text, 0.08) else: rest)
    ring(cx, cy, float(kd) / 2 - 0.5, 1, lookHair())
    return
  roundRect(rect(k.x, k.y + 1, k.w, k.h), float(kd) / 2, withAlpha(color(0, 0, 0), 60))
  disc(cx, cy, float(kd) / 2 - 0.5,
       if not enabled: mixColor(th.face, th.gray, 0.3) elif not down: rest
       elif tint.a != 0: mixColor(tint, black, 0.08) else: color(232, 234, 238))

var paneCovered*: tuple[r: Rect; frame: int]
  ## (0.99.47) The pane a `paneSheet`'s card is over, this frame: it doesn't scroll under it.
var barFoot*: tuple[y, frame: int]
  ## (0.99.47) Where the last bar's face ends (`navBar`, `appBar`): a page that scrolls under it is
  ## cut there.
var glassBand*: tuple[r: Rect; frame: int]
  ## (the glass effect's bars at the top of the window -- `navBar`, a `searchBar` under it --
  ## drawn this `frame` over `r`: a plain panel starting under them runs on up under the glass,
  ## what scrolls up there showing through it blurred)

var ownBand = -1
  ## (the frame a bar of the app's own was laid over the content in: `barOver`)

var
  glassUnders: seq[tuple[x, frame: int]]   # (the bars, by their left edge, something went under)
  glassEdges: tuple[frame: int; xs: seq[int]]   # (... whose hairline is drawn this frame)

proc glassUnder(x: int): bool =
  ## (something has scrolled up under the bars at `x`: last frame or this one)
  for u in glassUnders:
    if u.x == x and u.frame >= ui.frameNo - 1: return true

proc glassUnderNow(x: int) =
  for u in glassUnders.mitems:
    if u.x == x:
      u.frame = ui.frameNo
      return
  var i = 0
  while i < glassUnders.len:                # (bars gone: let go)
    if glassUnders[i].frame < ui.frameNo - 1: glassUnders.del(i)
    else: inc i
  glassUnders.add (x, ui.frameNo)

proc scrollEdge*(r: Rect; top: bool) =
  ## The glass effect's soft edge in `r`, where content scrolls under a bar of glass: the
  ## window's color over it, strongest at the bar (`top`: the bar above `r`, else below it) and
  ## fading out across `r` -- words going under the bar fade before they meet it. A bar of the
  ## app's own over scrolling content draws it beside itself.
  if r.w <= 0 or r.h <= 0: return
  let a0 = if onDark(): 150 else: 170
  for k in 0 ..< r.h:
    let t = 1.0 - (float(k) + 0.5) / float(r.h)
    let a = int(float(a0) * t * t)
    if a > 0: hline(r.x, (if top: r.y + k else: r.y + r.h - 1 - k), r.w, withAlpha(th.window, a))

proc glassBandAbove*(r: Rect): int =
  ## How far above `r` the glass effect's bars at the top of the window start when `r` is right
  ## under them (0 when it isn't): a view there runs on up under them, clipped to that much more
  ## (`panel`s and `pageView` do).
  let b = glassBand.r
  if glassBand.frame != ui.frameNo or r.y < b.y + b.h - Pad - 2 or r.y > b.y + b.h + Gap + Pad or
     r.x >= b.x + b.w or r.x + r.w <= b.x: return 0
  result = r.y - b.y
  if ownBand == ui.frameNo: return           # (the app's own bar: its edge is its own)
  if glassEdges.frame != ui.frameNo: glassEdges = (ui.frameNo, @[])
  if b.x notin glassEdges.xs and glassUnder(b.x):
    # (something under the glass: a hairline at its foot, once, over the bars; the glass
    # effect's soft edge instead -- what scrolls up fading into the bars, the window's color
    # coming up over it a little way under them)
    glassEdges.xs.add b.x
    let was = layer()
    setLayer(LayerDialog)
    if glassFx(): scrollEdge(rect(b.x, b.y + b.h, b.w, dp(16)), true)
    else: hline(b.x, b.y + b.h - 1, b.w, withAlpha(th.text, if onDark(): 44 else: 32))
    setLayer(was)

proc glassBandFace*(r: Rect) =
  ## The glass of the bars at the top of the window with the glass effect (`navBar`,
  ## `searchBar`): the window's own face while nothing is under it; what has scrolled up under
  ## it blurred and seen through it, as through a menu's glass (a hairline at its foot: the view
  ## under it draws it, `glassBandAbove`).
  if glassUnder(r.x) and glassFx() and not glassSolid:
    let g = glassParams()
    backdropBlur(r, g.blur, withAlpha(th.window, min(230, g.alpha + 40)), 0)
  elif glassUnder(r.x) and not glassSolid:
    backdropBlur(r, dp(18), withAlpha(th.window, if onDark(): 176 else: 156), 0)
  else: fill(r, th.window)

proc frostedFace*(r: Rect; back: Color; corner = 0.0): bool {.discardable.} =
  ## A face of frosted glass in `r` when the look draws them so (`frosted`): what is under it
  ## blurred, `back` over it most of the way, its corners rounded `corner`; false -- nothing
  ## drawn -- otherwise. With the modern glass effect (`glassEffect`) more of what is under it
  ## shows, a sheen of light down from its top and its edges lit (`glassSurface`).
  if not frosted(): return false
  if glassFx():
    # (menus, dialogs, sheets: the glass material, frosted -- solid when transparency is
    # reduced)
    glassMaterial(r, corner, lift = 0)
    return true
  backdropBlur(r, dp(16), withAlpha(back, int(frostAlpha())), corner)
  true

proc pillRadius*(inMenu = false): float =
  ## The corners of a row's pill in the newer looks -- the chosen row's, the one under the
  ## pointer -- in a menu (`inMenu`) or a list: its box's corners less the room round the pill,
  ## so the two curves run side by side, concentric (0.94: they were rounder than their box).
  if lumenLook(): return float(dp(4))
  let outer = if inMenu: (if glassFx(): dp(12) else: dp(8))
              elif flatLook(): dp(12) else: dp(10)
  float(max(dp(2), outer - dp(3)))

proc selectInk*(glow = false): Color =
  ## (0.99.44) The words on a chosen row `selectFill` drew: the highlight's ink, or the style's
  ## own -- its `selectedInk`, else the darker or lighter of the words and the page, as reads on its
  ## fill (the Web look's chosen row is a quiet gray, its words the page's).
  let st = if glow and menuStyle.selected.color.a != 0: menuStyle
           elif listStyle.styleOn or listStyle.selected.color.a != 0: listStyle
           else: ControlStyle()
  if st.selectedInk.a != 0: st.selectedInk
  elif st.selected.color.a != 0: contrastInk(st.selected.color, th.text, th.window)
  elif lumenLook(): th.text                    # (0.99.46: a faint veil behind it, not the highlight)
  else: th.selectText

proc selectFill*(r: Rect; glow = false) =
  ## The highlight behind a chosen row -- a menu's item, a list's, an open menu's title: the
  ## scheme's highlight color (Glass: a rounded pill of it, a little in from the row's ends;
  ## `glow`, a menu's lit item, a soft glow of it round it, 0.93). The app's own (0.99.43): a
  ## menu's lit item in `menuStyle.selected`, a row in `listStyle` -- its `selected` fill (or
  ## the highlight's color), corners and line, a little in from the row's ends when rounded.
  let st = if glow and menuStyle.selected.color.a != 0: menuStyle
           elif listStyle.styleOn or listStyle.selected.color.a != 0: listStyle
           else: ControlStyle()
  if st.selected.color.a != 0 or st.styleOn:
    let inset = if st.radius > 0: dp(3) else: 0
    let p = rect(r.x + inset, r.y + (if inset > 0: 1 else: 0), r.w - 2 * inset, r.h - (if inset > 0: 2 else: 0))
    if p.w <= 0 or p.h <= 0: return
    let rad = styleRadius(st, p)
    fillPaint(p, rad, if st.selected.color.a != 0: st.selected else: paint(th.select))
    if st.border.a != 0: roundFrame(p, rad, max(1.0, dpf(if st.borderWidth > 0: st.borderWidth else: 1.0)), st.border)
    return
  if lumenLook():
    lumenRow(r, chosen = not glow, hot = glow, down = ui.mouseDown and mouseIn(r))
    return
  if glossLook():
    # (the blue of a chosen row, lighter at its top)
    if onDark(): roundRectShaded(r, 0, mixColor(th.select, white, 0.28), mixColor(th.select, black, 0.12))
    else: glossBlue(r)
    return
  if glassLook():
    # (lit from above: lighter at its top; Harmony's one color)
    let p = rect(r.x + dp(3), r.y + 1, r.w - 2 * dp(3), r.h - 2)
    if p.w > 0 and p.h > 0:
      # (its corners its box's less the room round it: `pillRadius`)
      let rr = min(pillRadius(glow), float(p.h) / 2)
      if flatLook() or liquidLook(): roundRect(p, rr, th.select)   # (0.99.44: Liquid Glass's flat too)
      else:
        if glow and not onMaterialNow():
          softRoundRect(rect(p.x, p.y + dp(1), p.w, p.h), rr, float(dp(8)), withAlpha(th.select, 80))
        roundRectShaded(p, rr, mixColor(th.select, white, 0.16), mixColor(th.select, black, 0.06))
    return
  fill(r, th.select)

proc raisedFace*(f: Rect; bevel = 2) =
  ## The 3D edge of a raised face inside its black border: white at the
  ## top left (and, with `bevel` 2, a softer line inside it), gray at the
  ## bottom right -- the look of the Win31 desktop. (Glass: its light along the top only; Harmony:
  ## none.)
  if glassLook():
    if not flatLook(): hline(f.x + 1, f.y, max(0, f.w - 2), withAlpha(color(255, 255, 255), if onDark(): 40 else: 170))
    return
  hline(f.x, f.y, f.w - 1, th.light)
  vline(f.x, f.y, f.h - 1, th.light)
  if bevel >= 2 and f.w > 4 and f.h > 4:
    hline(f.x + 1, f.y + 1, f.w - 3, softLight())
    vline(f.x + 1, f.y + 1, f.h - 3, softLight())
  hline(f.x, f.y + f.h - 1, f.w, th.shadow)
  vline(f.x + f.w - 1, f.y, f.h, th.shadow)

proc buttonFace*(r: Rect; pressed: bool; t = 1; rounded = true; bevel = 2;
                 hot = false; primary = false; enabled = true) =
  ## A push button's face: a black border, the gray face with its raised
  ## edge (`bevel` 2: two highlight lines, 1: one), or sunk in while
  ## `pressed`. `t` 2 adds the ring of the default button around it (one
  ## pixel apart, as the Win31 desktop draws it). `hot`: the mouse is over
  ## it (a little lighter). (`rounded` is kept for compatibility.) In the Glass look: a capsule
  ## of frosted glass (`glassFace`), the default button's ring in the highlight. Gloss on a light
  ## window: the button of its time (`glossButtonFace`) -- light gray, the default one
  ## (`primary`) blue, blue while pressed (its label in `buttonInk`); `t` 2 a glow round it.
  if buttonBold():
    # (pressed, a little smaller, the light of the press where it came down -- as the other newer
    # looks', 0.95: on its blue, pressed or the default one; a shade on its gray)
    let r = pressShape(r, pressed)
    glossButtonFace(r, pressed, primary, hot)
    if t >= 2 and not primary and not pressed:
      # (the keys on it: a line of the highlight inside its edge)
      roundFrame(inset(r, 1), float(max(0, min(dp(7), r.h div 2) - 1)), 2, withAlpha(accentColor(), 150))
    pressLight(r, float(min(if fingers(): dp(10) else: dp(7), r.h div 2)), not (pressed or primary))
    return
  if glossOnyx():
    # (Gloss Onyx: pills of black gloss -- the default one lit in the highlight --, a light line
    # under them on the window, lighter under the mouse)
    let r = pressShape(r, pressed)
    let rad = float(r.h) / 2
    roundRect(rect(r.x, r.y + 1, r.w, r.h), rad, withAlpha(white, 20))
    let base = if primary: accentColor() else: color(36, 37, 41)
    roundRect(r, rad, if primary: mixColor(base, black, 0.5) else: black)
    let f = inset(r, 1)
    if f.w > 0 and f.h > 0:
      glossShine(f, max(0.0, rad - 1), if pressed: mixColor(base, black, 0.35)
                                       elif hot: mixColor(base, white, 0.08) else: base, true)
    if t >= 2 and not primary and not pressed:
      roundFrame(inset(r, 1), max(0.0, rad - 1), 2, withAlpha(accentColor(), 170))
    pressLight(r, rad, false)
    return
  if lumenLook():
    lumenButton(r, pressed, hot, primary, enabled)
    return
  if glassLook():
    # (0.94: pressed, a little smaller; the light of the press where it came down)
    let r = pressShape(r, pressed)
    if primary and (modernGlass() or flatLook()):
      # (Glass's default button: the highlight's blue, glowing, its label white -- as Gloss's
      # is blue; Harmony's the highlight, flat)
      glassBlue(r, glassRadius(r), pressed, c = if hot and not pressed: mixColor(mainFace(), white, 0.08)
                                               else: mainFace())
    elif t >= 2 and r.w > 6 and r.h > 6:
      glassFace(inset(r, 1), pressed, hot, ring = withAlpha(accentColor(), 200))
    else:
      glassFace(r, pressed, hot)
    pressLight(r, glassRadius(r), lumaOfColor(if primary and (modernGlass() or flatLook()): mainFace()
                                              else: th.face) > 170)
    return
  var b = r
  if t >= 2 and r.w > 6 and r.h > 6:
    box(r, th.frame)
    b = inset(r, 2)
  box(b, th.frame)
  let f = inset(b, 1)
  fill(f, if hot and not pressed: hotFace() else: th.face)
  if pressed:
    hline(f.x, f.y, f.w, th.shadow)
    vline(f.x, f.y, f.h, th.shadow)
  else:
    raisedFace(f, bevel)

proc fieldFrame*(r: Rect; enabled = true) =
  ## The frame of an edit field, list or other sunken area: a black border
  ## with a gray inner shadow at the top left. (Glass: a hairline, a soft shadow inside its top.)
  if lumenLook():
    box(r, lumenWords(liStrokeEdge, th.field))      # (0.99.46: a hairline)
    return
  if glassLook():
    box(r, if enabled: mixColor(th.field, th.fieldText, 0.2) else: mixColor(th.field, th.gray, 0.4))
    if r.w > 4 and r.h > 4: hline(r.x + 1, r.y + 1, r.w - 2, withAlpha(color(0, 0, 0), if onDark(): 60 else: 18))
    return
  box(r, if enabled: th.edge else: th.gray)
  if r.w > 4 and r.h > 4:
    hline(r.x + 1, r.y + 1, r.w - 2, th.shadow)
    vline(r.x + 1, r.y + 1, r.h - 2, th.shadow)

proc fieldFace*(r: Rect; back: Color; enabled = true; focused = false; hot = false) =
  ## The face of a text box, a list or another field: `back` in its frame -- the 3.1 look's
  ## black border with its gray shadow inside; Glass: rounded, a hairline round it, a soft
  ## shadow inside its top, a ring in the highlight while it has the keyboard. `hot`: under
  ## the mouse -- Glass draws its line darker, as the systems of now do (3.1 and
  ## Gloss did not).
  if not glassLook():
    fill(r, back)
    fieldFrame(r, enabled)
    return
  if r.w <= 0 or r.h <= 0: return
  let dark = onDark()
  if lumenLook():
    # (0.99.46: a line of text WinUI's text box; a list, an area a card, its foot in the accent
    # while the keys type in it)
    if r.h <= EditH + dp(10) or (focused and typing()): lumenField(r, focused, hot, enabled)
    else: lumenCard(r)
    return
  if glossLook():
    # (rounded, cut in: shaded inside along its top; a glow of the highlight while it has the
    # keyboard)
    let rad = float(min(dp(8), r.h div 2))      # (0.99.44: Gloss made new -- rounder)
    if focused and enabled:
      let a = accentColor()
      roundFrame(inset(r, -3), rad + 3, 2, withAlpha(a, 60))
      roundFrame(inset(r, -1), rad + 1, 1, withAlpha(a, 200))
    roundRect(r, rad, if enabled: mixColor(back, black, if dark: 0.5 else: 0.40) else: mixColor(th.field, th.gray, 0.4))
    let f = inset(r, 1)
    roundRect(f, max(0.0, rad - 1), back)
    let cut = int(rad * 0.6)
    if f.w > 2 * cut + 2:
      hline(f.x + cut, f.y, f.w - 2 * cut, withAlpha(black, if dark: 80 else: 40))
      hline(f.x + cut div 2, f.y + 1, f.w - cut, withAlpha(black, if dark: 40 else: 16))
    return
  let small = r.h <= EditH + dp(10)
  let rad = fieldRadius(r)
  if flatLook():
    # (Harmony: a line's box a capsule, a veil of the text's color over what it is on; a list, a
    # page of text, the field's color in a hairline; the ring of the highlight outside it, apart,
    # while it has the keys -- 0.93)
    let (rr, sm) = smoothShape(r, rad)
    if small and back == th.field:
      roundRect(r, rr, if enabled: flatVeil(hot = hot) else: withAlpha(th.text, 8), sm)
    else:
      roundRect(r, rr, back, sm)
      roundFrame(r, rr, 1, lookHair(), sm)
    if focused and enabled: focusHalo(r, rad)
    return
  if liquidLook() and small and back == th.field:
    # (0.99.44, Liquid Glass: a line's box the quiet gray, no line round it; the ring outside it
    # while it has the keys)
    let (rr, sm) = smoothShape(r, rad)
    # (0.99.46: over what it is on, as iOS's fill)
    roundRect(r, rr, withAlpha(color(118, 118, 128), (if dark: 61 else: 31) div (if enabled: 1 else: 2) +
                                                     (if hot and not focused: 10 else: 0)), sm)
    if moreContrast: roundFrame(r, rr, float(max(1, dp(1))), withAlpha(th.text, if dark: 110 else: 120), sm)
    if focused and enabled: focusHalo(r, rad)
    return
  # (Glass, 0.93: no line round it -- a shadow under it, one cut in along its top inside --, a
  # capsule for a line of text; the ring outside it, apart, while it has the keys)
  let face = if not enabled: mixColor(back, th.gray, 0.12)
             elif hot and not focused: mixColor(back, th.fieldText, if dark: 0.06 else: 0.025)
             else: back
  liftedFace(r, face, rad, sunk = true)
  if focused and enabled: focusHalo(r, rad)

proc hairOver(back: Color): Color =
  ## (the look's hairline as it is over `back`: no alpha, so a corner's arc over its side is no darker)
  let h = lookHair()
  mixColor(back, Color(r: h.r, g: h.g, b: h.b), float(h.a) / 255)

type ViewFace* = object
  ## (0.99.49) A view's frame begun by `beginView`, for `endView`.
  r*: Rect
  radius*: float            ## its corners, 0: square
  cut*: bool                ## what is drawn in it runs to its edges: `endView` rounds it
  line: Color
  ground: array[4, Color]

proc beginView*(r: Rect; back: Color; enabled = true): ViewFace =
  ## (0.99.49) The face of a control whose content runs to its edges -- a table, a tree, a page of
  ## code -- in every look: 3.1's sunken frame; in the newer ones the corners and the hairline a
  ## list box has. Draw the content inside `inset(r, 1)`, then `endView`:
  ##
  ## .. code-block:: nim
  ##   let v = beginView(r, ui.theme.field)
  ##   pushClip(inset(r, 1))
  ##   ...                       # the rows
  ##   popClip()
  ##   endView(v)
  result.r = r
  if r.w <= 0 or r.h <= 0: return
  if not glassLook():
    fill(r, back)
    fieldFrame(r, enabled)
    return
  let rad = fieldRadius(r)
  result.radius = rad
  result.line = if lumenLook(): lumenWords(liStrokeEdge, back)
                elif glossLook(): mixColor(back, black, if onDark(): 0.5 else: 0.40)
                else: hairOver(back)
  # (what is under each corner known: the face stays a plain fill, which scrolls by moving its
  # pixels, and `endView` draws the corners on it)
  let k = int(ceil(rad)) + 1
  result.cut = rad >= 1 and r.w > 2 * k and r.h > 2 * k
  if result.cut:
    for i in 0 .. 3:
      let at = rect(if (i and 1) == 0: r.x else: r.x + r.w - k, if i < 2: r.y else: r.y + r.h - k, k, k)
      # (a corner scrolled out of what shows needs none)
      if intersect(at, clipRect()).w > 0 and not groundAt(intersect(at, clipRect()), result.ground[i]):
        result.cut = false
        break
  if result.cut:
    fill(r, back)
    hline(r.x + k, r.y, r.w - 2 * k, result.line)
    hline(r.x + k, r.y + r.h - 1, r.w - 2 * k, result.line)
    vline(r.x, r.y + k, r.h - 2 * k, result.line)
    vline(r.x + r.w - 1, r.y + k, r.h - 2 * k, result.line)
  else:
    roundRect(r, rad, back, false)
    roundFrame(r, rad, 1, result.line, false)

proc viewBand*(v: ViewFace; r: Rect; c: Color) =
  ## A band of `c` over `r`, a part of the view that runs to its edges -- a table's header, a line
  ## numbers' gutter --, its corners the view's.
  if v.radius <= 1 or v.cut: fill(r, c)
  else:
    pushClip(intersect(r, inset(v.r, 1)))
    roundRect(inset(v.r, 1), v.radius - 1, c, false)
    popClip()

proc endView*(v: ViewFace) =
  ## Ends the frame `beginView` began: its corners rounded over what was drawn in it.
  if not v.cut: return
  let k = int(ceil(v.radius)) + 1
  let r = v.r
  for i in 0 .. 3:
    let at = rect(if (i and 1) == 0: r.x else: r.x + r.w - k, if i < 2: r.y else: r.y + r.h - k, k, k)
    if intersect(at, clipRect()).w <= 0: continue
    pushClip(at)
    roundFrame(inset(r, -k), v.radius + float(k), float(k), v.ground[i], false)
    roundFrame(r, v.radius, 1, v.line, false)
    popClip()

proc etchedBox*(r: Rect) =
  ## A group box's etched line: gray, with white one pixel down and right. (Glass: a hairline
  ## with rounded corners.)
  if glassLook():
    roundFrame(r, float(if flatLook(): dp(16) else: dp(10)), 1, glassHair())
    return
  box(rect(r.x + 1, r.y + 1, r.w - 1, r.h - 1), th.light)
  box(rect(r.x, r.y, r.w - 1, r.h - 1), th.line)

proc etchedLine*(x, y, w: int) =
  ## A horizontal etched separator. (Glass: a hairline.)
  if glassLook():
    hline(x, y, w, glassHair())
    return
  hline(x, y, w, th.line)
  hline(x, y + 1, w, th.light)

proc glossBar*(): Color =
  ## Gloss: the color of a title bar, a navigation bar, a tool bar -- the middle of its gradient
  ## (`glossBarColors`): steel blue, near black on a dark window.
  let (top, foot) = glossBarColors()
  mixColor(top, foot, 0.5)

proc titleColors*(active: bool): tuple[bg, fg: Color] =
  ## A title bar's colors: navy for the window in front, white for the
  ## others (`Theme.inactiveTitle`). (Glass: the window's face with its text, the others
  ## fainter: a bar of glass, not a band of color.)
  if active and mobileStyle.bar.a != 0:
    return (mobileStyle.bar, if mobileStyle.barText.a != 0: mobileStyle.barText
                             elif lumaOfColor(mobileStyle.bar) < 150: white else: color(0, 0, 0))
  if glossLook():
    return if active: (glossBar(), white) else: (mixColor(glossBar(), th.window, 0.55),
                                                    readsOn(mixColor(white, th.window, 0.3), mixColor(glossBar(), th.window, 0.55)))
  if flatLook():
    # (Harmony: the window's own color -- no band --, its text; the others' grayer)
    return if active: (th.window, th.text) else: (th.window, mixColor(th.window, th.text, 0.55))
  if glassLook():
    return if active: (mixColor(th.window, th.face, 0.6), th.text)
           else: (th.window, mixColor(th.window, th.text, 0.55))
  if active: (th.select, th.selectText)
  else: ((if th.inactiveTitle.a != 0: th.inactiveTitle else: th.window),
         (if th.inactiveTitleText.a != 0: th.inactiveTitleText else: th.text))

proc statusBarColor*(): Color =
  ## What the app draws under the system's status bar over its own bars (`appNavBars`): the top
  ## bar's color, darker -- as iOS 6 tinted its status bar to the navigation bar --, so the
  ## system's icons stand on the scheme's colors (`MobileStyle.statusBar`: that color).
  if mobileStyle.statusBar.a != 0: mobileStyle.statusBar
  elif glassFx() and mobileStyle.bar.a == 0: th.window     # (the modern glass: no band, the page's face)
  elif flatLook() and mobileStyle.bar.a == 0: th.window    # (0.99.45: Harmony's and the Web look's too --
                                                           # the Web's was a gray band, Jamra)
  elif glossLook(): mixColor(glossBarColors().foot, black, 0.3)
  else: mixColor(titleColors(true).bg, black, 0.1)

proc titleBar*(r: Rect; active: bool) =
  ## A title bar's band in `r`, as the look draws it: one color (`titleColors`); Gloss's a glossy
  ## bar of `glossBar`.
  let bg = titleColors(active).bg
  if glossLook():
    if active: glossBarFill(r)
    elif r.w > 0 and r.h > 0: roundRectShaded(r, 0, mixColor(bg, white, 0.3), bg)
    return
  fill(r, bg)

proc barFace*(r: Rect) =
  ## A tool bar's or a status bar's face in `r`: the scheme's face color; Gloss's lit from
  ## above, lighter at its top.
  if r.w <= 0 or r.h <= 0: return
  if glossLook():
    let dark = onDark()
    roundRectShaded(r, 0, mixColor(th.face, white, if dark: 0.08 else: 0.55),
                    mixColor(th.face, black, if dark: 0.22 else: 0.07))
  elif modernGlass():
    # (Glass, 0.87: a pane of light glass -- lighter at its top, as lit from above)
    let dark = onDark()
    roundRectShaded(r, 0, mixColor(th.face, white, if dark: 0.06 else: 0.6), th.face)
  elif flatLook(): fill(r, th.window)         # (Harmony: the window's own color)
  else:
    fill(r, th.face)

proc windowFrame*(r: Rect; border = 5) =
  ## A window's frame, `border` pixels wide: a black line, the gray band
  ## with its 3D edge, and the black line around the inside (the title bar
  ## and the client area go inside `inset(r, border)`). (Glass: the band in the window's color,
  ## a hairline round it.)
  if glassLook():
    let b = inset(r, 1)
    fill(rect(b.x, b.y, b.w, border - 1), th.window)
    fill(rect(b.x, b.y + b.h - border + 1, b.w, border - 1), th.window)
    fill(rect(b.x, b.y, border - 1, b.h), th.window)
    fill(rect(b.x + b.w - border + 1, b.y, border - 1, b.h), th.window)
    box(r, mixColor(th.window, th.text, 0.3))
    return
  let band = max(1, border - 2)
  box(r, th.frame)
  let b = inset(r, 1)
  fill(rect(b.x, b.y, b.w, band), th.face)
  fill(rect(b.x, b.y + b.h - band, b.w, band), th.face)
  fill(rect(b.x, b.y, band, b.h), th.face)
  fill(rect(b.x + b.w - band, b.y, band, b.h), th.face)
  hline(b.x, b.y, b.w - 1, th.light)
  vline(b.x, b.y, b.h - 1, th.light)
  hline(b.x, b.y + b.h - 1, b.w, th.shadow)
  vline(b.x + b.w - 1, b.y, b.h, th.shadow)
  box(inset(r, border - 1), th.frame)

proc captionButton*(r: Rect; pressed: bool) =
  ## A button of a title bar (the control-menu box, minimize, maximize):
  ## the gray face with its edge, sunk in while pressed. (Glass: a round button of glass.)
  if glassLook():
    let d = max(4, min(r.w, r.h) - 2)
    glassFace(rect(r.x + (r.w - d) div 2, r.y + (r.h - d) div 2, d, d), pressed, radius = float(d) / 2,
              shadow = false)
    return
  fill(r, th.face)
  if pressed:
    hline(r.x, r.y, r.w, th.shadow)
    vline(r.x, r.y, r.h, th.shadow)
    hline(r.x, r.y + r.h - 1, r.w, th.light)
    vline(r.x + r.w - 1, r.y, r.h, th.light)
  else:
    hline(r.x, r.y, r.w - 1, th.light)
    vline(r.x, r.y, r.h - 1, th.light)
    hline(r.x, r.y + r.h - 1, r.w, th.shadow)
    vline(r.x + r.w - 1, r.y, r.h, th.shadow)

proc controlMenuMark*(r: Rect; pressed = false) =
  ## The bar in the control-menu box: white, black-edged, with a gray
  ## shadow under it.
  let o = if pressed: 1 else: 0
  if glassLook():
    # (Glass: a short smooth bar)
    let w = float(max(dp(8), r.w * 2 div 5))
    let cx = float(r.x + o) + float(r.w) / 2
    let cy = float(r.y + o) + float(r.h) / 2
    thickLine(cx - w / 2, cy, cx + w / 2, cy, max(1.5, float(dp(2))), th.text)
    return
  let w = max(dp(13), r.w * 13 div 23)
  let h = max(5, dp(5))
  let x = r.x + (r.w - w) div 2 + o
  let y = r.y + (r.h - h) div 2 + o
  fill(rect(x, y, w, h), th.field)
  box(rect(x, y, w, h), th.frame)
  hline(x + 1, y + h, w, th.shadow)

proc ditherFill*(r: Rect; a, b: Color) =
  ## `r` in a checkerboard of `a` and `b` (a scroll bar's track).
  fill(r, a)
  if a != b: checker(r, b)

type Dir* = enum
  ## Where an `arrow` points.
  dUp, dDown, dLeft, dRight

proc hdDetail*(): bool {.inline.} =
  ## Small shapes (check marks, radio dots, arrows) drawn at the screen's
  ## own resolution: on HD screens, with smooth large text on (`setHdText`).
  hdText() and pxScale >= 2

proc arrow*(cx, cy: int; d: Dir; c: Color; n = 0) =
  ## A filled triangle centered on `cx`, `cy`, `n` pixels high (0: the
  ## normal size).
  let n = if n > 0: n else: dp(4)
  if hdDetail():
    # (the same triangle, its edges smooth at the screen's resolution)
    let a = float(cx) + 0.5
    let t = float(cy - n div 2)
    let b = t + float(n)
    let m = float(cy) + 0.5
    let l = float(cx - n div 2)
    let r = l + float(n)
    case d
    of dUp: polygon([(a, t), (a + float(n), b), (a - float(n), b)], c)
    of dDown: polygon([(a - float(n), t), (a + float(n), t), (a, b)], c)
    of dLeft: polygon([(l, m), (r, m - float(n)), (r, m + float(n))], c)
    of dRight: polygon([(l, m - float(n)), (r, m), (l, m + float(n))], c)
    return
  for i in 0 ..< n:
    let k = case d
      of dUp, dLeft: i
      of dDown, dRight: n - 1 - i
    case d
    of dUp, dDown: hline(cx - k, cy - n div 2 + i, 2*k + 1, c)
    of dLeft, dRight: vline(cx - n div 2 + i, cy - k, 2*k + 1, c)

proc captionArrow*(r: Rect; up: bool; pressed = false) =
  ## The triangle of a minimize (down) or maximize (up) button.
  let o = if pressed: 1 else: 0
  arrow(r.x + r.w div 2 + o, r.y + r.h div 2 + o, if up: dUp else: dDown, th.text,
        max(4, r.h * 7 div 23 + 1))

proc captionRestore*(r: Rect; pressed = false) =
  ## The two triangles of a restore button.
  let o = if pressed: 1 else: 0
  let n = max(3, r.h * 5 div 23 + 1)
  arrow(r.x + r.w div 2 + o, r.y + r.h div 2 - n div 2 - 1 + o, dUp, th.text, n)
  arrow(r.x + r.w div 2 + o, r.y + r.h div 2 + n div 2 + 1 + o, dDown, th.text, n)

type CaptionMark* = enum
  ## The mark on a title bar's button (`captionMark`).
  cmMinimize, cmMaximize, cmRestore, cmClose

proc captionMark*(r: Rect; mark: CaptionMark; pressed = false; enabled = true) =
  ## The mark on a title bar's button in `r`, in the style of
  ## `captionButtons`: Windows 95's _ □ (restore: two windows) X, or 3.1's
  ## triangles (3.1 had no close button: `cmClose` draws its X then too).
  ## `enabled` false: grayed.
  if captionButtons == cbWin31 and mark != cmClose:
    case mark
    of cmMinimize: captionArrow(r, false, pressed)
    of cmMaximize: captionArrow(r, true, pressed)
    else: captionRestore(r, pressed)
    return
  let o = if pressed: 1 else: 0
  if glassLook():
    # (Glass: fine smooth strokes, a little smaller)
    let c = if enabled: th.text else: mixColor(th.text, th.face, 0.55)
    let g = float(max(6, r.h * 2 div 5))
    let w = float(dp(3)) / 2
    let x0 = float(r.x + o) + (float(r.w) - g) / 2
    let y0 = float(r.y + o) + (float(r.h) - g) / 2
    case mark
    of cmMinimize: thickLine(x0, y0 + g / 2, x0 + g, y0 + g / 2, w, c)
    of cmMaximize: roundFrame(rect(int(x0), int(y0), int(g), int(g)), 2.0, w, c)
    of cmRestore:
      let s = int(g * 0.75)
      roundFrame(rect(int(x0 + g) - s, int(y0), s, s), 2.0, w, c)
      roundRect(rect(int(x0), int(y0 + g) - s, s, s), 2.0, th.face)
      roundFrame(rect(int(x0), int(y0 + g) - s, s, s), 2.0, w, c)
    of cmClose:
      thickLine(x0, y0, x0 + g, y0 + g, w, c)
      thickLine(x0 + g, y0, x0, y0 + g, w, c)
    return
  let g = max(7, r.h * 9 div 16)             # (the mark's square: 11 in a 20-pixel button)
  let t = max(2, (g + 3) div 7)              # (its strokes)
  let x = r.x + (r.w - g) div 2 + o
  let y = r.y + (r.h - g) div 2 + o
  let c = if enabled: th.text else: th.shadow
  case mark
  of cmMinimize:
    fill(rect(x + g div 6, y + g - t, g - g div 3, t), c)
  of cmMaximize:
    box(rect(x, y, g, g), c)
    fill(rect(x, y, g, t), c)
  of cmRestore:
    # (the window behind, and the one in front of it)
    let s = g * 3 div 4
    box(rect(x + g - s, y, s, s), c)
    fill(rect(x + g - s, y, s, t), c)
    fill(rect(x, y + g - s, s, s), th.face)
    box(rect(x, y + g - s, s, s), c)
    fill(rect(x, y + g - s, s, t), c)
  of cmClose:
    for k in 0 ..< t:
      line(x + k, y, x + g - t + k, y + g - 1, c)
      line(x + g - t + k, y, x + k, y + g - 1, c)

proc pattern*(x, y: int; rows: openArray[string]; keys: string;
             cols: openArray[Color]) =
  ## Pixel art: each character of `rows` is a pixel whose color is the
  ## entry of `cols` at that character's place in `keys`.
  for j, row in rows:
    var i = 0
    while i < row.len:
      let k = keys.find(row[i])
      var e = i + 1
      while e < row.len and row[e] == row[i]: inc e
      if k >= 0: hline(x + i, y + j, e - i, cols[k])
      i = e

const
  radioRing = [
    "....kkkk....", "..kkwwwwkk..", ".kwwwwwwwwk.", ".kwwwwwwwwk.",
    "kwwwwwwwwwwk", "kwwwwwwwwwwk", "kwwwwwwwwwwk", "kwwwwwwwwwwk",
    ".kwwwwwwwwk.", ".kwwwwwwwwk.", "..kkwwwwkk..", "....kkkk...."]
  radioDot = ["..kk..", ".kkkk.", "kkkkkk", "kkkkkk", ".kkkk.", "..kk.."]
  checkMark = ["......k", ".....kk", "k...kkk", "kk.kkk.", "kkkkk..",
               ".kkk...", "..k...."]

proc focusDots*(r: Rect) =
  ## The dotted rectangle around the widget with the keyboard focus. (Glass, Gloss: a
  ## soft ring in the highlight, shown only while the keyboard moves the focus -- Tab, the
  ## arrows --, as browsers do: a tap or a click takes the focus without it.)
  if glassLook():
    if not ui.focusCues: return
    # (0.93: a control's ring outside it, apart from it; a row's -- taller than a control, its
    # neighbours close round it -- just inside its edge)
    if r.h <= CtrlH + dp(12): focusHalo(r)
    else: focusHalo(inset(r, dp(2)), float(min(dp(10), r.h div 2)), gap = 0)
    return
  dots(r, th.text)

template itemTextY*(y: int): int = y + (ItemH - FontH) div 2
  ## Text in a list or menu row of `ItemH` pixels, centered.

template boxH*: int =
  ## Height of a check box or radio button row: a touch screen gets a
  ## finger-sized row around the same 13-pixel box.
  (if fingers(): CtrlH elif lumenLook(): max(dp(32), FontH) else: max(dp(13), FontH))

proc flatRingW(): float = max(1.2, float(dp(3)) / 2)
  ## (Harmony: how thick the ring of a check box or a radio button off is)

proc flatRing(enabled, lit: bool): Color =
  ## (... and its color: the text's gray, the highlight's under the pointer or pressed)
  if not enabled: withAlpha(th.text, 40) elif lit: accentColor() else: withAlpha(th.text, 110)

proc checkSize*(): int =
  ## How big a check box's square and a radio button's circle are: 13 design pixels in the 3.1
  ## look; in the phone looks as big as the line's letters (0.93), 13 at the least.
  if lumenLook(): dp(20) elif glassLook(): max(dp(13), FontH * 5 div 6) else: dp(13)

proc checkStroke*(cx, cy, k, w: float; ink: Color; up = 0.8) =
  ## (0.99.49) A check mark round `cx`, `cy`, `k` to each side, its lines `w` thick, its long one going
  ## `up` of `k` over the middle: a chosen row's, a menu item's. The same in a right-to-left interface.
  unmirrored(rect(int(floor(cx - k)), int(cy - k), 2 * (int(cx) - int(floor(cx - k))) + ord(cx != floor(cx)), int(2 * k))):
    thickLine(cx - k, cy, cx - k / 3, cy + k * 0.7, w, ink)
    thickLine(cx - k / 3, cy + k * 0.7, cx + k, cy - k * up, w, ink)

proc tickLines(b: Rect; amt: float; ink: Color) =
  ## (a check mark in `b`, drawn as far as `amt`, 0..1: its short stroke, then its long one)
  let (x0, y0) = (float(b.x), float(b.y))
  let w = float(b.w)
  let t = max(1.4, w / 8)
  let a = clamp(amt * 2, 0.0, 1.0)
  let c = clamp(amt * 2 - 1, 0.0, 1.0)
  if a > 0:
    thickLine(x0 + w * 0.24, y0 + w * 0.52, x0 + w * (0.24 + 0.19 * a), y0 + w * (0.52 + 0.2 * a), t, ink)
  if c > 0:
    thickLine(x0 + w * 0.41, y0 + w * 0.72, x0 + w * (0.41 + 0.37 * c), y0 + w * (0.72 - 0.42 * c), t, ink)

proc styledCheck(b: Rect; on, down, enabled, hot, mixed, round: bool; mark: float) =
  ## (a check box's square or a radio button's circle in `checkStyle`, 0.99.43: the face off, the
  ## `selected` one growing in from its middle as it comes on, its tick, dash or dot)
  let s = checkStyle
  let rad = if round: float(b.w) / 2 else: styleRadius(s, b)
  let amt = if mark < 0 or mixed or not enabled: (if on or mixed: 1.0 else: 0.0) else: clamp(mark, 0.0, 1.0)
  let off = if down: (if s.pressed.color.a != 0: s.pressed else: shaded(s.face, -0.1))
            elif hot and enabled: (if s.hover.color.a != 0: s.hover else: shaded(s.face, 0.06))
            else: s.face
  fillPaint(b, rad, off)
  let line = if s.border.a != 0: s.border else: mixColor(s.face.color, styledInk(s), 0.45)
  if amt < 1: roundFrame(b, rad, max(1.0, dpf(if s.borderWidth > 0: s.borderWidth else: 1.0)), line)
  if amt > 0:
    let k = int(float(b.w) * (1 - amt) * 0.3)
    let inner = inset(b, k)
    let onP = if s.selected.color.a != 0: s.selected else: paint(accentColor())
    fillPaint(inner, if round: float(inner.w) / 2 else: max(0.0, rad - float(k) / 2), onP)
    let ink = if s.selectedInk.a != 0: s.selectedInk else: accentInk()
    if round:
      disc(float(b.x) + float(b.w) / 2, float(b.y) + float(b.h) / 2, amt * max(1.5, float(b.w) * 0.2), ink)
    elif mixed:
      let y = float(b.y) + float(b.h) / 2
      thickLine(float(b.x) + float(b.w) * 0.26, y, float(b.x) + float(b.w) * 0.74, y, max(1.6, float(b.w) / 7), ink)
    else: unmirrored(b): tickLines(b, clamp((amt - 0.3) / 0.7, 0.0, 1.0), ink)
  if not enabled: roundRect(b, rad, withAlpha(th.window, 120))

proc checkInk(enabled: bool): Color {.inline.} =
  ## (a check box's or a radio button's label: `checkStyle`'s ink when it is on)
  if checkStyle.styleOn: styledInk(checkStyle, enabled = enabled) else: bareInk(Color(), enabled)

proc markFace(b: Rect; radius: float) =
  ## The highlight a tick or a dot is on. (0.99.62: in Gloss with a shade of its own -- a button's shine, white at its top,
  ## took a mark of 13 pixels away with it.)
  if glossLook() and not onDark():
    roundRect(b, radius, mixColor(glossTone(1.0, 0.86), black, 0.3))
    glossBlue(inset(b, 1), max(1.0, radius - 1))
  else: glassAccent(b, radius)

proc checkbox*(b: Rect; checked, down, enabled: bool; hot = false; mixed = false; mark = -1.0) =
  ## The square of a check box (pixel exact at 100%, drawn smooth when
  ## scaled). (Glass: rounded; ticked, the highlight with a white check mark.) `hot`: under
  ## the mouse -- the newer looks light it (3.1 did not). `mixed`: neither on nor off (things
  ## chosen together that differ): 3.1 fills the square with a gray check of dots, the newer
  ## looks put a dash in it. `mark`, 0..1: how far the phone looks' tick is in, as it comes or
  ## goes (`checkbox` moves it, 0.93); -1: as `checked` says.
  if checkStyle.styleOn:
    styledCheck(b, checked, down, enabled, hot, mixed, round = false, mark)
    return
  if lumenLook():
    lumenCheck(b, checked or mark > 0, mixed, hot, down, enabled, if mixed: -1.0 else: mark)
    return
  if glassLook():
    let rad = max(2.0, float(b.w) / 4)
    let amt = if mark < 0 or mixed or not enabled: (if checked: 1.0 else: 0.0) else: clamp(mark, 0.0, 1.0)
    if amt > 0 and amt < 1:
      # (on its way: the box off, the highlight growing in it from its middle, the tick drawn)
      if flatLook(): roundFrame(b, rad, flatRingW(), flatRing(enabled, hot or down))
      else:
        glassWell(b, rad, th.field)
        if not glossLook() or onDark(): roundFrame(b, rad, float(max(1, dp(1))) * 0.75, mixColor(th.field, th.text, 0.42))
      let k = int(float(b.w) * (1 - amt) * 0.3)
      markFace(inset(b, k), max(1.0, rad - float(k) / 2))
      unmirrored(b): tickLines(b, clamp((amt - 0.3) / 0.7, 0.0, 1.0), accentInk())
      return
    if mixed:
      if enabled: markFace(b, rad) else: glassWell(b, rad, th.field)
      let t = max(1.6, float(b.w) / 7)
      let y = float(b.y) + float(b.h) / 2
      thickLine(float(b.x) + float(b.w) * 0.26, y, float(b.x) + float(b.w) * 0.74, y, t,
                if enabled: accentInk() else: th.gray)
      return
    if checked and enabled:
      markFace(b, rad)
      if hot and not down: roundRect(b, rad, withAlpha(white, 46))
      unmirrored(b): tickLines(b, 1.0, accentInk())
    elif flatLook():
      # (Harmony: a ring of the text's gray, the highlight's under the pointer or pressed)
      roundFrame(b, rad, flatRingW(), flatRing(enabled, hot or down))
    else:
      glassWell(b, rad, if down: mixColor(th.field, th.select, 0.15)
                        elif hot and enabled: mixColor(th.field, th.select, 0.08)
                        else: th.field)
      # (Glass, 0.93: its edge a line that shows -- 3 to 1 on its window -- where a field's is
      # a shadow: a small control needs it to be seen)
      if not glossLook() or onDark():
        roundFrame(b, rad, float(max(1, dp(1))) * 0.75, mixColor(th.field, th.text, if enabled: 0.42 else: 0.2))
    if checked and not enabled:
      let (x0, y0) = (float(b.x), float(b.y))
      let w = float(b.w)
      let t = max(1.4, w / 8)
      unmirrored(b):
        thickLine(x0 + w * 0.24, y0 + w * 0.52, x0 + w * 0.43, y0 + w * 0.72, t, th.gray)
        thickLine(x0 + w * 0.41, y0 + w * 0.72, x0 + w * 0.78, y0 + w * 0.3, t, th.gray)
    return
  fill(b, th.field)
  box(b, if enabled: th.edge else: th.gray)
  if down: box(inset(b, 1), th.edge)
  if mixed:
    # (3.1's third state: the square filled with dots of gray, a check of them)
    let ib = inset(b, if down: 2 else: 1)
    for y in ib.y ..< ib.y + ib.h:
      for x in ib.x ..< ib.x + ib.w:
        if ((x - ib.x) + (y - ib.y)) mod 2 == 0: fill(x, y, 1, 1, th.gray)
    return
  if not checked: return
  let c = if enabled: th.fieldText else: th.gray
  if b.w == 13 and not hdDetail():
    for i in 0 ..< 11:
      fill(b.x + 1 + i, b.y + 1 + i, 1, 1, c)
      fill(b.x + 11 - i, b.y + 1 + i, 1, 1, c)
  else:
    let t = max(1.0, b.w / 12)
    let (x0, y0) = (float(b.x) + 1, float(b.y) + 1)
    let (x1, y1) = (float(b.x + b.w) - 1, float(b.y + b.h) - 1)
    pushClip(inset(b, 1))
    thickLine(x0, y0, x1, y1, t, c)
    thickLine(x1, y0, x0, y1, t, c)
    popClip()

proc radioDisc*(x, y, d: int; selected, down, enabled: bool; hot = false; mark = -1.0) =
  ## The circle of a radio button, `d` pixels across, top-left at `x`, `y`. (Glass: chosen, the
  ## highlight with a white dot.) `hot`: under the mouse -- the newer looks light it. `mark`,
  ## 0..1: how far the phone looks' choice is in, as it comes or goes (`radio` moves it, 0.93);
  ## -1: as `selected` says.
  if checkStyle.styleOn:
    styledCheck(rect(x, y, d, d), selected, down, enabled, hot, mixed = false, round = true, mark)
    return
  if lumenLook():
    lumenRadio(x, y, d, selected, hot, down, enabled)
    return
  if glassLook():
    let r = rect(x, y, d, d)
    let amt = if mark < 0 or not enabled: (if selected: 1.0 else: 0.0) else: clamp(mark, 0.0, 1.0)
    if amt > 0 and amt < 1:
      # (on its way: the circle off, the highlight growing in it from its middle, then its dot)
      if flatLook():
        ring(float(x) + d / 2, float(y) + d / 2, float(d) / 2 - flatRingW() / 2, flatRingW(), flatRing(enabled, hot or down))
      else:
        glassWell(r, float(d) / 2, th.field)
        if not glossLook() or onDark(): roundFrame(r, float(d) / 2, float(max(1, dp(1))) * 0.75, mixColor(th.field, th.text, 0.42))
      let k = int(float(d) * (1 - amt) * 0.35)
      markFace(inset(r, k), float(d - 2 * k) / 2)
      disc(float(x) + d / 2, float(y) + d / 2, amt * (if flatLook(): max(1.5, float(d) * 0.26) else: max(1.5, d / 6)),
           accentInk())
      return
    if selected and enabled:
      markFace(r, float(d) / 2)
      if hot and not down: roundRect(r, float(d) / 2, withAlpha(white, 46))
      # (Harmony: a ring of the highlight round a white middle)
      disc(float(x) + d / 2, float(y) + d / 2, if flatLook(): max(1.5, float(d) * 0.26) else: max(1.5, d / 6),
           accentInk())
    elif flatLook():
      ring(float(x) + d / 2, float(y) + d / 2, float(d) / 2 - flatRingW() / 2, flatRingW(), flatRing(enabled, hot or down))
      if selected: disc(float(x) + d / 2, float(y) + d / 2, max(1.5, d / 6), th.gray)
    else:
      glassWell(r, float(d) / 2, if down: mixColor(th.field, th.select, 0.15)
                                 elif hot and enabled: mixColor(th.field, th.select, 0.08)
                                 else: th.field)
      if not glossLook() or onDark():
        roundFrame(r, float(d) / 2, float(max(1, dp(1))) * 0.75, mixColor(th.field, th.text, if enabled: 0.42 else: 0.2))
      if selected: disc(float(x) + d / 2, float(y) + d / 2, max(1.5, d / 6), th.gray)
    return
  let k = if enabled: th.edge else: th.gray
  if d == 12 and not hdDetail():
    pattern(x, y, radioRing, "kw", [k, th.field])
    if down: pattern(x + 1, y + 1, ["..kkkkkk..", ".k......k.",
      "k........k", "k........k", "k........k", "k........k", "k........k",
      "k........k", ".k......k.", "..kkkkkk.."], "k", [k])
    if selected:
      pattern(x + 3, y + 3, radioDot, "k", [if enabled: th.fieldText else: th.gray])
  else:
    let r = d / 2
    let (cx, cy) = (float(x) + r, float(y) + r)
    disc(cx, cy, r, k)
    disc(cx, cy, r - max(1.0, d / 12), th.field)
    if down: ring(cx, cy, r - max(1.0, d / 12), max(1.0, d / 12), k)
    if selected:
      disc(cx, cy, d / 4, if enabled: th.fieldText else: th.gray)

# ---- shared behavior ---------------------------------------------------------

proc spaceKey*(id: Id; hit: var Hit) =
  ## Space presses a focused button and releases it as a click, as in 3.1.
  if hit.focused and canInput():
    # (Space alone: Alt+Space is the window's menu, Ctrl+Space the app's)
    if ui.key == KeySpace and not ui.keyUsed and
       ui.mods * {AltPressed, CtrlPressed, GuiPressed} == {}:
      ui.keyUsed = true
      ui.active = id
      ui.spaceDown = true
    elif ui.keyUp == KeySpace and ui.active == id and ui.spaceDown:
      hit.clicked = true
      ui.active = 0
      ui.spaceDown = false
  if ui.active == id and ui.spaceDown: hit.down = true

proc dropKey*(): bool =
  ## F4 or Alt+Down was pressed (and is taken): what drops a drop-down with
  ## the focus open, or closes it, as in Windows -- combo boxes, date
  ## pickers, menu buttons, a grid's drop-down cells. (Enter opens a closed
  ## one too; Alt+Up and Esc close an open one.)
  if canInput() and not ui.keyUsed and
     ((ui.key == KeyDown and AltPressed in ui.mods) or
      (ui.key == KeyF4 and ui.mods * {AltPressed, CtrlPressed, ShiftPressed, GuiPressed} == {})):
    ui.keyUsed = true
    result = true

proc mnemonicHit*(label: string): bool =
  ## Alt + the underlined letter.
  if ui.mnemonic != '\0' and not ui.keyUsed and canInput() and
     mnemonicOf(label) == ui.mnemonic:
    ui.keyUsed = true
    true
  else: false

proc doubleClicked*(): bool =
  ## The list, grid, tree or edit just drawn got a double click (or Enter
  ## in a list) this frame.
  ui.doubleClick and ui.doubleClickId == ui.lastId

proc tapped*(id: Id; hit: Hit): bool =
  ## Where a list-like widget picks its item: on the press with a mouse, on
  ## the release of a tap (that did not turn into a drag) with a finger --
  ## not a tap that only stopped a flicked list (`scrollCaught`).
  if accessPressed == id and hit.clicked: true    # (a screen reader pressed it)
  elif finger(): hit.clicked and not scrollCaught() else: ui.active == id and ui.pressed

var ampMemo = initLru[Hash, tuple[s, plain: string]](64)

proc noAmpKept(s: string): ptr string =
  ## (0.99.16: `s.replace("&", "")`, kept -- an icon button's tip drawn every frame makes no string;
  ## it holds until the next one is kept)
  let e = ampMemo.lookup(hash(s))
  if e != nil and e.s == s: return addr e.plain
  let n = ampMemo.slot(hash(s))
  n.s = s
  n.plain = s.replace("&", "")
  addr n.plain

tipFace = proc (r: Rect): Color {.nimcall.} =
  # (a tooltip in `tipStyle`, 0.99.43)
  if not tipStyle.styleOn: return Color()
  styledFace(tipStyle, r)
  styledInk(tipStyle)

proc tooltip*(text: string) =
  ## Show `text` when the mouse rests on the widget drawn last (never after
  ## a finger was lifted there).
  if text.len > 0 and canInput() and canHover() and mouseIn(ui.lastRect): ui.tip = text
  if text.len > 0 and ui.lastId != 0 and ui.lastId == ui.focus and ui.focusCues and canInput():
    # (the keys brought the focus here: its tip shows under it, as the mouse's would, 0.94)
    ui.keyTip = text
    ui.keyTipRect = ui.lastRect
  if text.len > 0: noteTipHelp(text)
  if accessOn: accessTip(text)

# ---- static widgets ---------------------------------------------------------

proc wrapLines*(s: string; maxW: int; bold = false): seq[string]
  ## Word-wrap `s` to `maxW` pixels; a word longer than a line is broken.

proc scrubLabel*(s: string; v: var int; lo, hi: int; step = 1): bool {.discardable.} =
  ## A label that changes a number when dragged across: right more, left
  ## less (Shift: ten times as fast), as Photoshop's "scrubby sliders" --
  ## the field or slider beside it shows it. True when `v` changed.
  let w = labelWidth(s, false)
  let r = place(w, FontH + dp(4))
  let id = idOfLabel("scrub:", s)
  let hit = interact(id, r, focusable = false)
  var st = state(id)
  if hit.hover or ui.active == id: ui.cursor = curSizeWE
  if hit.down and ui.pressed:
    st.anchor = ui.mx
    st.caret = v
  if hit.dragsAlong(id) and ui.mouseDown and not ui.pressed:
    let k = if ShiftPressed in ui.mods: 10 * step else: step
    let nv = clamp(st.caret + (ui.mx - st.anchor) div max(1, dp(2)) * k, lo, hi)
    if nv != v:
      v = nv
      result = true
  state(id) = st
  drawLabel(r.x, r.y + (r.h - FontH) div 2, s, hereInk())    # (in the app's language, as it was measured)
  if accessOn:
    # (read as the label it is, naming the field after it)
    accessLabelFor(s)
    accessNode(arLabel, s, id = 0, r = r)

template offWhen(enabled: bool): set[AccessState] =
  ## (a screen reader's state of a control that is grayed)
  (if enabled: {} else: {asDisabled})

proc lineStart*(r: Rect; lineW: int; rtlText: bool): int =
  ## Where a line `lineW` wide starts in `r`: a right-to-left paragraph's (Arabic) at the right in
  ## a left-to-right interface; otherwise at the interface's start (the left, or the right in a
  ## mirrored one, `setRightToLeft`, where every line is set from the right).
  if rtlText and not ui.rtl: r.x + r.w - lineW else: r.x

proc marqueeText*(r: Rect; s: string; color = Color(); st = TextStyle(); speed = 30.0;
                  pause = 1500; key = ""; fade = 0) =
  ## `s` in `r` on one line: when it fits, still; when it doesn't, gliding left `speed` logical
  ## pixels a second, round and round with a gap, resting `pause` ms at its start each time --
  ## a long song title in a player. Asks for its own frames only while it moves and can be seen
  ## (`wakeInShown`). `key` tells apart two with the same text (0.87). `fade` (0.99.29): its ends
  ## faded over that many logical pixels while it does not fit -- the right one always, the left
  ## once it has moved off its start: words going under an edge, not cut by it.
  let ink = bareInk(color)
  let tw = textWidth(s, st)
  let ty = r.y + (r.h - lineHeight(st)) div 2
  if tw <= r.w or r.w <= 0:
    text(r.x, ty, s, ink, st)
    return
  let id = makeId(if key.len > 0: fnv(key, static(fnv("marquee:"))) else: fnv(s, static(fnv("marquee:"))))   # (idOf of them glued, not glued: 0.99.16)
  var w = state(id)
  if w.buf != s or w.aux == 0:
    w.buf = s
    w.aux = ui.now or 1                      # (when it started)
    state(id) = w
  let gap = max(dp(32), r.w div 4)
  let loopMs = int(float(tw + gap) / max(1.0, speed) * 1000) + pause
  let t = (ui.now - w.aux) mod max(1, loopMs)
  let off = if t < pause: 0 else: int(float(t - pause) * speed / 1000)
  template line(cl: Rect; c: Color) =
    pushClip(cl)
    text(r.x - off, ty, s, c, st)
    if off > tw + gap - r.w: text(r.x - off + tw + gap, ty, s, c, st)
    popClip()
  let f = if fade > 0: min(dp(fade), r.w div 3) else: 0
  if f <= 0: line(r, ink)
  else:
    # (0.99.29: the ends in strips, each a little fainter toward the edge -- a fade of each strip
    # alone, small: a text's color takes no alpha)
    const Strips = 6
    let left = if off > 0: f else: 0
    line(rect(r.x + left, r.y, r.w - left - f, r.h), ink)
    for i in 0 ..< Strips:
      let a = 255 * (2 * i + 1) div (2 * Strips)
      let x0 = f * i div Strips
      let x1 = f * (i + 1) div Strips
      if x1 <= x0: continue
      for strip in [rect(r.x + r.w - x1, r.y, x1 - x0, r.h), rect(r.x + x0, r.y, x1 - x0, r.h)]:
        if strip.x < r.x + left or strip.x >= r.x + r.w - f:
          beginFade(a, strip)
          line(strip, ink)
          endFade()
  wakeInShown(r, if t < pause: max(16, pause - t) else: 33, "a marquee")

proc marquee*(s: string; w = 0; color = Color(); bold = false; speed = 30.0; fade = 0) =
  ## A label of one line (`marqueeText`) in the layout, `w` wide (0: the room left): it glides
  ## when it doesn't fit (0.87); `fade`: its ends faded (0.99.29).
  let st = style(bold = bold)
  let r = place(if w > 0: w else: 0, lineHeight(st), fill = w <= 0)
  marqueeText(r, s, color, st, speed, fade = fade)
  ui.lastRect = r
  if accessOn: accessNode(arLabel, s, r = r)

type LabelLines = object
  ## (a label's lines as laid out: `label`)
  s, lang, shown: string
  stamp, w, h: int
  lines: seq[string]
  rtls: seq[bool]
  widths: seq[int]
  reaches: seq[tuple[above, below: int]]

var labelMemo = initLru[(Hash, int, bool, bool), LabelLines](256)
  ## (0.99.16: labels of more than one line, laid out, the 256 drawn most recently)

proc wrapStamp(): int
  ## (the font's measure this frame: what was wrapped in another is wrapped again)

proc labelText(s: string; bold: bool; color: Color; enabled, literal, marks: bool)

proc label*(s: string; bold = false; color = Color(); enabled = true; literal = false) =
  ## Static text; '\n' starts a new line, '&' underlines the next letter
  ## (Alt + that letter moves the focus to the control after the label, as
  ## in a 3.1 dialog).
  ## Wider than the room it is in (a narrow dialog, a phone), it wraps, as
  ## a 3.1 static text does. In another language (`setUiLanguage`) the
  ## whole text is looked up before it wraps (glued from fixed parts and
  ## values -- `"Page " & $i & " of " & $n` -- those parts, see `tr`).
  ## `literal`: shown as it is -- a file's name: not translated, its '&'
  ## kept.
  ## Ending in ':', it names the field after it: in a row that wraps, the
  ## two go to the next line together (`keepWithNext`).
  labelText(s, bold, color, enabled, literal, marks = not literal)

proc labelText(s: string; bold: bool; color: Color; enabled, literal, marks: bool) =
  ## (a label's body: `literal` not translated; `marks`: '&' underlines the next letter and a
  ## line ending ':' keeps with the next -- the sized label's '&' shown as it is, 0.99.39)
  if marks and s.len > 1 and s[^1] == ':': keepWithNext()
  if '\n' notin s and (literal or uiLanguage() in ["", "en"]):
    # (one line, nothing to look up: when it fits, drawn as below, without
    # the text split into lines and copied every frame)
    let w1 = if not marks: textWidth(s, bold) else: labelWidth(s, bold)
    let room1 = cellRoom()
    if not (w1 > room1 and room1 > dp(40)):
      # (taller by what its marks reach out of the line: vowelled Arabic -- `inkReach`)
      let reach = inkReach(s, bold)
      let r = place(max(1, min(w1, max(room1, w1))), FontH + reach.above + reach.below)
      ui.lastId = 0
      ui.lastRect = r
      if accessOn:
        accessLabelFor(s)
        accessNode(arLabel, s, id = 0, r = r, states = offWhen(enabled))
      if enabled and marks and '&' in s and mnemonicHit(s): focusNext()
      let c = bareInk(color, enabled)
      if not marks: text(r.x, r.y + reach.above, s, c, bold)
      else: drawLabel(r.x, r.y + reach.above, s, c, bold)
      return
  # (0.99.16: its lines -- looked up, split, wrapped, measured -- kept while its text, its room and
  # the font are the same: a label of two lines or a wrapped one drawn every frame allocates
  # nothing)
  let room = cellRoom()
  let ts = textStyleNow()            # (the text's style now -- `withTextStyle` -- part of the key)
  let key = (hash(s) !& hashF(ts.size) !& hash(ts.mono) !& hash(ts.serif) !& hash(ts.read) !&
             hash(ts.light) !& hash(ts.italic) !& hash(ts.bold) !& hash(ts.font) !& hash(FontH) !& hash(marks), room, bold,
             literal)
  var e = labelMemo.lookup(key)
  if e == nil or e.s != s or e.stamp != wrapStamp() or e.lang != uiLanguage():
    e = labelMemo.slot(key)
    e.s = s
    e.stamp = wrapStamp()
    e.lang = uiLanguage()
    e.shown = s
    if not literal and uiLanguage() notin ["", "en"]:
      let plain = if marks: s.replace("&&", "\1").replace("&", "").replace("\1", "&") else: s
      let t = tr(plain)
      if t != plain: e.shown = t
    template width(line: string): int =
      (if not marks: textWidth(line, bold) else: labelWidth(line, bold))
    e.lines.setLen(0)
    e.rtls.setLen(0)
    e.w = 0
    for line in e.shown.split('\n'):
      e.lines.add line
      e.rtls.add textIsRtl(line)        # (each line's paragraph right to left: set from the right)
      e.w = max(e.w, width(line))
    if e.w > room and room > dp(40):
      var wrapped: seq[string]
      var wrappedRtl: seq[bool]
      for i, line in e.lines:
        for part in wrapLines(line, room, bold):
          wrapped.add part
          wrappedRtl.add e.rtls[i]
      e.lines = wrapped
      e.rtls = wrappedRtl
      e.w = 0
      for line in e.lines: e.w = max(e.w, width(line))
    # (each line taller by what its marks reach out of it: vowelled Arabic -- `inkReach`)
    e.reaches.setLen(0)
    e.h = 0
    for line in e.lines:
      e.reaches.add inkReach(line, bold)
      e.h += FontH + e.reaches[^1].above + e.reaches[^1].below
    e.widths.setLen(0)
    for line in e.lines: e.widths.add width(line)
  # (an empty label is 1 pixel wide: 0 would ask for the whole row)
  let r = place(max(1, min(e.w, max(room, e.w))), e.h)
  ui.lastId = 0
  ui.lastRect = r
  if accessOn:
    accessLabelFor(e.shown)
    accessNode(arLabel, e.shown, id = 0, r = r, states = offWhen(enabled))
  # Alt + its underlined letter: the control after it takes the focus
  if enabled and marks and '&' in s and mnemonicHit(s): focusNext()
  let c = bareInk(color, enabled)
  var y = r.y
  for i in 0 ..< e.lines.len:
    let x = if e.rtls[i]: lineStart(r, e.widths[i], true) else: r.x
    y += e.reaches[i].above
    if not marks: text(x, y, e.lines[i], c, bold)
    else: drawLabel(x, y, e.lines[i], c, bold)
    y += FontH + e.reaches[i].below

proc label*(s: string; size: float; bold = false; color = Color(); enabled = true) =
  ## A label at `size` times the UI's text (0.99: 1.4 a large line, 0.85 a small one); as the
  ## other `label` -- translated, wrapped in the room it has, each line from its own side.
  ## (0.99.39: the other `label`'s body in that size -- its lines kept while its text, room and
  ## size are the same: Jamra's list of fifty sized labels made 534 allocations a frame, split and
  ## measured again every frame. Its '&' is shown as it is, as before.)
  if size == 1.0 or size <= 0:
    label(s, bold, color, enabled)
    return
  withTextStyle(style(size = size)):
    labelText(s, bold, color, enabled, literal = false, marks = false)   # ('&' as it is, as before)

var wrapSpare: seq[string]   # (line buffers a shorter wrap set free: taken again, nothing allocated)

proc putLine(lines: var seq[string]; n: var int; src: openArray[char]) =
  ## (line `n` written into the buffer kept there from the wrap before -- or a spare one --:
  ## nothing allocated once the buffers are as long as the lines, 0.99.5)
  if n == lines.len: lines.add(if wrapSpare.len > 0: wrapSpare.pop() else: "")
  lines[n].setLen(src.len)
  if src.len > 0: copyMem(addr lines[n][0], unsafeAddr src[0], src.len)
  inc n

proc wrapAscii(para: string; pa, pb, maxW: int; st: TextStyle; lines: var seq[string]; n: var int) =
  ## (`wrapOther` for a paragraph of plain ASCII, `para[pa ..< pb]`: the same lines, each word
  ## measured once and the line's width carried on by `LineMeter` -- not the whole line measured
  ## again for every word -- and each line a piece of `para` written into a kept buffer)
  let none = lineMeter(st)
  template widthOf(a, b: int): int =
    (var m = none; m.add para.toOpenArray(a, b - 1); m.width)
  var line = none                       # the line so far: para[ls ..< le], its width `line`
  var ls, le = pa
  var ws = pa                           # each word: para[ws ..< we] (split at every space)
  while true:
    var we = if ws < pb: para.find(' ', ws, pb - 1) else: -1
    if we < 0: we = pb
    var startsLine = true
    if le > ls:
      var cand = line                   # the line, a space and the word
      cand.add " "
      cand.add para.toOpenArray(ws, we - 1)
      if cand.width > maxW:
        putLine(lines, n, para.toOpenArray(ls, le - 1))
      else:
        (le, line, startsLine) = (we, cand, false)
    else:
      var word = none                   # (measured alone only when it is a line's first)
      word.add para.toOpenArray(ws, we - 1)
      if word.width <= maxW:
        (ls, le, line, startsLine) = (ws, we, word, false)
    if startsLine:
      # the word starts a line; broken while it is too wide -- after a "/" or "-" when there is
      # one (paths, names), else where it must
      var a = ws
      while widthOf(a, we) > maxW and we - a > 1:
        var lo = 1
        var hi = min(we - a - 1, max(1, maxW))
        while lo < hi:                  # the longest start that fits
          let mid = (lo + hi + 1) div 2
          if widthOf(a, a + mid) <= maxW: lo = mid
          else: hi = mid - 1
        var cut = -1
        for i in countdown(lo - 1, lo div 2):
          if para[a + i] in {'/', '\\', '-', '_', '.', ',', ';'}:
            cut = i
            break
        if cut > 0:
          putLine(lines, n, para.toOpenArray(a, a + cut))
          a += cut + 1
        else:
          putLine(lines, n, para.toOpenArray(a, a + lo - 1))
          a += lo
      ls = a
      le = we
      line = none
      line.add para.toOpenArray(a, we - 1)
    if we >= pb: break
    ws = we + 1
  putLine(lines, n, para.toOpenArray(ls, le - 1))

proc wrapOther(para: string; maxW: int; st: TextStyle): seq[string] =
  ## (a paragraph not of plain ASCII wrapped: its words measured as they join a line)
  var line = ""
  for w in para.split(' '):
    var word = w
    let cand = if line.len == 0: word else: line & " " & word
    if line.len > 0 and textWidth(cand, st) > maxW:
      result.add line
      line = ""
    elif line.len > 0 or textWidth(word, st) <= maxW:
      line = cand
      continue
    # `word` starts a line; break it while it is too wide -- after a
    # "/" or "-" when there is one (paths, names), else where it must
    while textWidth(word, st) > maxW and word.runeLen > 1:
      var lo = 1
      var hi = min(word.runeLen - 1, max(1, maxW))   # (glyphs are 1 px or more)
      while lo < hi:                   # the longest start that fits
        let mid = (lo + hi + 1) div 2
        if textWidth(word.runeSubStr(0, mid), st) <= maxW: lo = mid
        else: hi = mid - 1
      let head = word.runeSubStr(0, lo)
      var cut = -1
      for i in countdown(head.high, head.len div 2):
        if head[i] in {'/', '\\', '-', '_', '.', ',', ';'}:
          cut = i
          break
      if cut > 0:
        result.add head[0 .. cut]
        word = word[cut + 1 .. ^1]
      else:
        result.add head
        word = word.runeSubStr(lo)
    line = word
  result.add line
  # a line of the paragraph keeps its direction: an English paragraph's
  # line that starts with an Arabic word is still read from the left
  if result.len > 1:
    let rtl = textIsRtl(para)
    for i in 0 ..< result.len:
      if textIsRtl(result[i]) != rtl:
        result[i] = (if rtl: "\u200F" else: "\u200E") & result[i]

proc wrapInto(s: string; maxW: int; st: TextStyle; lines: var seq[string]) =
  ## (`s` wrapped into `lines`, each line written into the buffer kept there: a paragraph of
  ## plain ASCII wrapped to a new width allocates nothing once the buffers are warm, 0.99.5)
  var n = 0
  let plain = lineMeter(st).ok
  var a = 0
  while true:
    var b = s.find('\n', a)
    if b < 0: b = s.len
    if plain and plainAscii(s.toOpenArray(a, b - 1)):
      wrapAscii(s, a, b, maxW, st, lines, n)   # (no right-to-left letters: no marks to add)
    else:
      for l in wrapOther(s[a ..< b], maxW, st): putLine(lines, n, l)
    if b >= s.len: break
    a = b + 1
  while lines.len > n: wrapSpare.add lines.pop()   # (the buffers kept for the next wrap)

# Lists and icon views wrap the same names every frame: what was wrapped is
# kept (the 1,024 used most recently: a feed scrolled back finds its posts
# kept, 0.97 -- more held a document's every width as it was resized), and forgotten when the font
# changes.
var
  wrapMemo = initLru[(Hash, int, bool), tuple[s: string; lines: seq[string]]](1024)
    ## (keyed by the text's hash: looked up without the text copied; the text kept beside its
    ## lines, compared)
  wrapsDone = 0
  wrapFont: tuple[frame, w: int] = (-1, 0)

proc wrapLinesKept*(s: string; maxW: int; bold = false): ptr seq[string]

proc wrapLines*(s: string; maxW: int; bold = false): seq[string] =
  ## Word-wrap `s` to `maxW` pixels; a word longer than a line is broken.
  wrapLinesKept(s, maxW, bold)[]

proc wrapStamp(): int =
  if wrapFont.frame != ui.frameNo:
    let w = textWidth("The quick brown fox, 0123456789!") +
            1000 * textWidth("Wide WM", true)
    if w != wrapFont.w: wrapMemo.clear()
    wrapFont = (ui.frameNo, w)
  wrapFont.w

proc wrapLinesKept*(s: string; maxW: int; bold = false): ptr seq[string] =
  ## (the kit's: `wrapLines`' lines where they are kept -- nothing copied: a paragraph drawn every
  ## frame allocates nothing, 0.97; it holds until the next text is wrapped)
  discard wrapStamp()
  let key = (hash(s), maxW, bold)
  let kept = wrapMemo.lookup(key)
  if kept != nil and kept.s == s: return addr kept.lines
  inc wrapsDone
  let e = wrapMemo.slot(key)      # (the oldest entry's room taken over: its text's, its lines')
  e.s = s
  wrapInto(s, maxW, plainTextStyle(bold), e.lines)
  addr e.lines

var
  styledWraps = initLru[(Hash, int, Hash), tuple[s: string; lines: seq[string]]](256)
    ## (0.99.29: `wrapLines` in a style of the app's own: the 256 wrapped most recently)
  styledFont = 0

proc wrapLines*(s: string; maxW: int; st: TextStyle): seq[string] =
  ## (0.99.29) `wrapLines` in style `st` -- its size, its weight, its font --: the lines
  ## `text(x, y, line, color, st)` draws one under another, a song's lyrics in a large type.
  ## Kept as the plain ones are (the 256 wrapped most recently, forgotten when the font changes).
  let f = wrapStamp()
  if f != styledFont:
    styledWraps.clear()
    styledFont = f
  let key = (hash(s), maxW, hash((st.bold, st.italic, st.mono, st.rtl, st.size, st.serif, st.read, st.light, st.font)))
  let kept = styledWraps.lookup(key)
  if kept != nil and kept.s == s: return kept.lines
  inc wrapsDone
  let e = styledWraps.slot(key)
  e.s = s
  wrapInto(s, maxW, st, e.lines)
  e.lines

proc wrapsMade*(): int = wrapsDone
  ## How many texts were wrapped (not found among those kept) since the program started (0.97):
  ## a frame that wraps none found all its paragraphs kept.

proc clusterAfter*(s: string; i: int): int

proc clusterEnds(s: string): seq[int] =
  ## (0.99.36: where each of `s`'s clusters ends -- a letter with its marks, an emoji whole: a
  ## text is cut only there, never inside a family of joined emoji or between a flag's halves)
  var i = 0
  while i < s.len:
    i = clusterAfter(s, i)
    result.add i

proc ellipsize*(s: string; maxW: int; st = TextStyle()): string =
  ## `s`, cut short with "..." to fit `maxW` pixels (between letters as the caret steps: a
  ## letter's marks, an emoji kept with it).
  if textWidth(s, st) <= maxW: return s
  let ell = "\u2026"
  let ends = clusterEnds(s)
  # the longest start that fits with the "..." (`lo` clusters of it)
  var lo = 0
  var hi = ends.len - 1
  while lo < hi:
    let mid = (lo + hi + 1) div 2
    if textWidth(s[0 ..< ends[mid - 1]] & ell, st) <= maxW: lo = mid
    else: hi = mid - 1
  result = (if lo > 0: s[0 ..< ends[lo - 1]] else: "") & ell

var ellMemo = initLru[(Hash, int, int), tuple[s: string; cut: string]](256)

proc ellipsizeKept*(s: string; maxW: int; st = TextStyle()): ptr string =
  ## (0.99.16) `ellipsize(s, maxW, st)` where it is kept: a text too long for its room drawn every
  ## frame -- a row's title in a narrow column -- was cut again, a string each step of the
  ## search. It holds until the next text is cut.
  let key = (hash(s) !& hashF(st.size) !& hash(st.bold) !& hash(st.italic) !& hash(st.mono) !&
             hash(st.serif) !& hash(st.read) !& hash(st.light) !& hash(st.font) !& hash(FontH), maxW, wrapStamp())
  let kept = ellMemo.lookup(key)
  if kept != nil and kept.s == s: return addr kept.cut
  let e = ellMemo.slot(key)
  e.s = s
  e.cut = ellipsize(s, maxW, st)
  addr e.cut

proc elided*(s: string; maxW: int; st = TextStyle()): lent string =
  ## (0.99.40, Kaff) `s` cut to `maxW` pixels with "..." (`ellipsize`), kept as text layouts are:
  ## one that fits given as it is, one cut short made once while it, the width and the font stay
  ## -- nothing copied, nothing measured again, drawn every frame.
  if textWidth(s, st) <= maxW: return s
  ellipsizeKept(s, maxW, st)[]

proc elided*(s: string; st: TextStyle; maxW: int): lent string = elided(s, maxW, st)
  ## (0.99.40) `elided` with the style first.

proc textEllipsized*(x, y: int; s: string; maxW: int; c: Color; st: TextStyle) =
  ## (0.99.5) `s` drawn as `text` draws it, cut short with "..." to fit `maxW` pixels
  ## (`ellipsize`); a text that fits drawn as it is, not copied: a row's title drawn every frame
  ## allocates nothing -- 0.99.16: one cut short neither.
  if textWidth(s, st) <= maxW: text(x, y, s, c, st) else: text(x, y, ellipsizeKept(s, maxW, st)[], c, st)

proc textEllipsized*(x, y: int; s: string; maxW: int; c: Color; bold = false) =
  ## (0.99.5) The same in the UI's text, bold or not (`text`'s).
  if textWidth(s, bold) <= maxW: text(x, y, s, c, bold)
  else: text(x, y, ellipsizeKept(s, maxW, style(bold = bold))[], c, bold)

proc ellipsizeMiddle*(s: string; maxW: int; st = TextStyle()): string =
  ## `s` cut short in its middle to fit `maxW` pixels -- its start and its end kept, "..."
  ## between ("Annual report 2026 \u2026 final.pdf"): for names whose ends tell them apart.
  if textWidth(s, st) <= maxW: return s
  let ell = "\u2026"
  let ends = clusterEnds(s)
  let n = ends.len
  # (its first `a` clusters and its last `b`, whole)
  template head(a: int): string = (if a > 0: s[0 ..< ends[a - 1]] else: "")
  template tail(b: int): string = (if b > 0: s[ends[n - b - 1] .. ^1] else: "")
  var lo = 0
  var hi = n - 1
  while lo < hi:
    let mid = (lo + hi + 1) div 2
    let a = (mid + 1) div 2
    if textWidth(head(a) & ell & tail(mid - a), st) <= maxW: lo = mid
    else: hi = mid - 1
  let a = (lo + 1) div 2
  result = head(a) & ell & tail(lo - a)

proc ellipsizePath*(path: string; maxW: int; st = TextStyle()): string =
  ## A path cut short to fit `maxW` pixels as the guide has it: its first folder and as many of
  ## its last parts as fit, "..." for the folders between ("/home/\u2026/2026/report.pdf",
  ## "C:\\\u2026\\Example"); the name itself cut in its middle when even that is too long. Show
  ## the whole path as its tooltip.
  if textWidth(path, st) <= maxW: return path
  let sep = if '\\' in path and '/' notin path: '\\' else: '/'
  let parts = path.split(sep)
  let first = if parts[0].len == 0 and parts.len > 1: 1 else: 0   # (/home: its first folder)
  if parts.len < first + 3: return ellipsizeMiddle(path, maxW, st)
  let head = parts[0 .. first].join($sep) & $sep & "\u2026"
  var tail = ""
  for i in countdown(parts.high, first + 1):
    let t = $sep & parts[i] & tail
    if tail.len > 0 and textWidth(head & t, st) > maxW: break
    tail = t
    if textWidth(head & tail, st) > maxW: break
  result = head & tail
  if textWidth(result, st) > maxW: result = ellipsizeMiddle(result, maxW, st)

var paraReach: seq[tuple[above, below: int]]   # (`paragraph`'s, kept from frame to frame)

proc paragraphOf(t: string; maxW: int; color: Color) =
  withTextStyle(style(read = true)):
    let lines = wrapLinesKept(t, maxW)
    # (each line taller by what its marks reach out of it: vowelled Arabic -- `inkReach`)
    paraReach.setLen(0)
    template reaches: untyped = paraReach
    var h = 0
    for line in lines[]:
      reaches.add inkReach(line)
      h += FontH + reaches[^1].above + reaches[^1].below
    let r = place(maxW, h)
    ui.lastId = 0
    ui.lastRect = r
    if accessOn: accessNode(arLabel, t, id = 0, r = r)
    let c = bareInk(color)
    let rtl = textIsRtl(t)
    var y = r.y
    for i, line in lines[]:
      let x = if rtl: lineStart(r, textWidth(line), rtl) else: r.x
      y += reaches[i].above
      text(x, y, line, c)
      y += FontH + reaches[i].below

proc paragraph*(s: string; w = 0; color = Color()) =
  ## Word-wrapped text as wide as the space it is in (or `w`), in the UI font's cut for
  ## reading (`TextStyle.read`); a right-to-left paragraph (Arabic) set from the
  ## right.
  let maxW = if w > 0: w else: available()
  # (in English, nothing to look up: the text itself, not a copy of it, 0.97)
  if uiLanguage() in ["", "en"]: paragraphOf(s, maxW, color)
  else: paragraphOf(tr(s), maxW, color)

# ---- (0.99.37) text that streams in: its newest words fading in ------------------------------------

const StreamFadeMs = 280            ## (a piece of text that came: this long to show whole)

type StreamSeen = object
  len: int                          ## (how long the text was the frame before)
  hash: uint64                      ## (... what it held)
  settled: int                      ## (what is shown whole: up to here)
  came: seq[tuple[upto, at: int]]   ## (the pieces still fading after it: where each ends, when it came)
  seen: int

var streamSeen: Table[Id, StreamSeen]

proc textHash(t: string; n: int): uint64 =
  result = 0x9E3779B97F4A7C15'u64
  for i in 0 ..< n: result = (result xor uint64(ord(t[i]))) * 0x100000001B3'u64

proc streamFadeOf(id: Id; t: string): ptr StreamSeen =
  ## (the text's pieces still fading: what came since the frame before noted, those faded in let
  ## go of; a text seen the first time, or another one, shown whole at once)
  let now = ui.now
  var st = streamSeen.getOrDefault(id)
  if st.seen == 0 or t.len < st.len or textHash(t, st.len) != st.hash:
    st.settled = t.len
    st.came.setLen(0)
  elif t.len > st.len:
    st.came.add (t.len, now)
  while st.came.len > 0 and now - st.came[0].at >= StreamFadeMs:
    st.settled = st.came[0].upto
    st.came.delete(0)
  st.len = t.len
  st.hash = textHash(t, t.len)
  st.seen = now
  streamSeen[id] = st
  if streamSeen.len > 256:
    var old: seq[Id]
    for kk, v in streamSeen:
      if now - v.seen > 10_000: old.add kk
    for kk in old: streamSeen.del kk
  addr streamSeen[id]

proc streamingText*(t: string; key = ""; w = 0; color = Color(); back = Color()) =
  ## (0.99.37) Word-wrapped text that grows as it comes -- a model's answer streamed in
  ## (`partialAnswer`), a log, a transcript --: what came since the frames before fades in, piece
  ## by piece, not words popping up -- from `back`, the colour under it (the window's when not
  ## given: a bubble's own on a bubble). Laid out as `paragraph`; `key` tells one text from
  ## another. The first time a text is seen, or when it is another, it shows whole at once; with
  ## less movement asked, each piece at once; right-to-left text (Arabic) too, its letters joined
  ## across the pieces. Frames are asked only while a piece fades.
  let maxW = if w > 0: w else: available()
  let st = streamFadeOf(idOf(if key.len > 0: key else: "streamingText"), t)
  if st.came.len == 0 or not smoothScrolling or textIsRtl(t):   # (less movement asked: at once)
    paragraphOf(t, maxW, color)
    return
  withTextStyle(style(read = true)):
    let lines = wrapLines(t, maxW, style(read = true))
    var h = 0                        # (as tall as `paragraph` makes it: no jump when the last piece settles)
    for line in lines: h += FontH + inkReach(line).above + inkReach(line).below
    let r = place(maxW, max(FontH, h))
    ui.lastId = 0
    ui.lastRect = r
    if accessOn: accessNode(arLabel, t, id = 0, r = r)
    let c = bareInk(color)
    let under = if back.a == 0: th.window else: back
    var at = 0                       # (where in `t` the next line starts: the lines are `t` cut)
    var y = r.y
    for line in lines:
      let found = t.find(line, at)
      let start = if found >= 0: found else: at
      at = start + line.len
      let reach = inkReach(line)
      y += reach.above
      var x = r.x
      var i = 0
      while i < line.len:
        # (a run of the line shown alike: settled, or one piece fading by its age)
        let pos = start + i
        var stop = line.len
        var a = 255
        if pos < st.settled:
          stop = min(line.len, st.settled - start)
        else:
          for p in st.came:
            if pos < p.upto:
              stop = min(line.len, p.upto - start)
              a = clamp((ui.now - p.at) * 255 div StreamFadeMs, 0, 255)
              break
        stop = max(stop, i + 1)
        let part = line[i ..< stop]
        # (a text's colour has no alpha of its own: a fading piece is its colour on the way from
        # what is under it)
        text(x, y, part, if a >= 255: c else: mixColor(under, c, float(a) / 255))
        x += textWidth(part)
        i = stop
      y += FontH + reach.below
    wakeInShown(r, 16, "streaming text fading in")

proc separator*() =
  ## A horizontal etched line.
  let r = place(0, 2, fill = true)
  etchedLine(r.x, r.y, r.w)

proc image*(ic: Icon) =
  ## A picture at its own size.
  let r = place(ic.w, ic.h)
  ui.lastId = 0
  ui.lastRect = r
  image(r.x, r.y, ic)

proc canvas*(w, h: int): Rect =
  ## Room for your own drawing: draw into the returned rectangle with
  ## `fill`, `box`, `hline`, `vline`, `text` and `image`. `w` and `h` are
  ## pixels as they are (0 or less for `w`: all the width there is): give
  ## `dp(74)` for a size that follows the UI's scale, as a row's widths do
  ## by themselves.
  result = place(w, h, fill = w <= 0)
  ui.lastId = 0
  ui.lastRect = result

# ---- buttons ----------------------------------------------------------------

proc buttonWidth*(label: string): int =
  ## How wide `button(label)` is.
  max(dp(72), labelWidth(label, buttonBold()) + dp(24))

var styledAt: tuple[r: Rect; frame: int]      # (the field's face drawn last in `fieldStyle`, `fieldInkAt`)

proc styledField*(r: Rect; enabled = true; focused = false; hot = false): bool =
  ## (0.99.42) A text field's face at `r` drawn in `fieldStyle`; false when that is off (the look
  ## draws it).
  let s = fieldStyle
  if not s.styleOn: return false
  styledAt = (r, ui.frameNo)
  styledFace(s, r, hot = enabled and hot and not focused)
  let rad = styleRadius(s, r)
  if not enabled: roundRect(r, rad, withAlpha(th.gray, 70))
  elif focused:
    roundFrame(r, rad, max(1.0, dpf(if s.borderWidth > 0: s.borderWidth else: 1.0)) + 1.0,
               if s.selected.color.a != 0: s.selected.color else: accentColor())
  true

proc fieldInk*(): Color =
  ## (0.99.47) The color of the words in a text field: the scheme's, or in `fieldStyle` its `ink`, else
  ## the one that reads on its face -- cream fields in a dark scheme had white words on them.
  if not fieldStyle.styleOn: th.fieldText
  elif fieldStyle.ink.a != 0: fieldStyle.ink
  else: inkOver(fieldStyle.face.color, th.fieldText)

proc fieldInkAt(area: Rect): Color =
  ## (the words of a text box at `area`: with no frame of its own on another widget's face, that one's)
  if not fieldStyle.styleOn or styledAt.frame == ui.frameNo and
     styledAt.r.contains(point(area.x + area.w div 2, area.y + area.h div 2)): fieldInk()
  else: th.fieldText

proc styleAll*(accent: Color; face = Color(); line = Color(); ink = Color(); muted = Color();
               radius = 9.0; bold = true) =
  ## (0.99.43) Every kind of control drawn one way of the app's own, from a few colors -- what Rate
  ## Monitor set by hand, one style at a time: `accent` what is chosen, on or the default, `face`
  ## the controls', fields' and cards' face (none: the scheme's field), `line` their lines (none:
  ## a little of the words in the face), `ink` their words (none: the scheme's text), `muted`
  ## quieter words -- a segment not chosen, a chip's (none: between the words and the face),
  ## `radius` their corners, design pixels (999: capsules; cards and sheets rounder), `bold` a
  ## button's, a tab's and a segment's words. It sets `buttonStyle` (the default button in the
  ## accent), `segmentStyle`, `switchStyle`, `sliderStyle`, `fieldStyle`, `checkStyle`,
  ## `toolStyle`, `linkStyle`, `chipStyle`, `cardStyle`, `tabStyle`, `listStyle`, `menuStyle`,
  ## `progressStyle`, `bubbleStyle`, `sheetStyle`, `tipStyle` and `scrollStyle`; table groups follow
  ## `cardStyle`, meters `progressStyle`. Change any after it. Called at
  ## each frame's start, after `schemePair`, what it leaves unset follows the scheme of the
  ## moment, light or dark; it makes nothing (no memory). `styleNone` gives them back to the look.
  ##
  ## ```nim
  ## schemePair(light, dark, useDark = night)
  ## styleAll(accent = color(102, 53, 174), face = if night: color(27, 23, 37) else: white, radius = 9)
  ## ```
  let f = if face.a != 0: face else: th.field
  let w = if ink.a != 0: ink else: th.text
  let mu = if muted.a != 0: muted else: mixColor(w, f, 0.42)
  let ln = if line.a != 0: line else: mixColor(f, w, 0.14)
  let on = contrastInk(accent, color(255, 255, 255), color(0, 0, 0))
  let soft = mixColor(f, accent, 0.12)
  let well = mixColor(f, w, 0.06)
  let aText = block:
    # (the accent as words on the face: toward the words' color until it reads, 4.5 to 1)
    var a = accent
    var k = 0.0
    while contrastOf(a, f) < 4.5 and k < 0.8:
      k += 0.05
      a = mixColor(accent, w, k)
    a
  let words = style(bold = bold, size = smallText(0.92))
  let rad = radius
  buttonStyle = ControlStyle(face: paint(f), hover: paint(mixColor(f, accent, 0.06)), ink: w, border: ln,
                             radius: rad, text: words, selected: paint(accent), selectedInk: on)
  segmentStyle = ControlStyle(face: paint(well), selected: paint(f), ink: mu, selectedInk: aText,
                              radius: rad, text: words)
  switchStyle = ControlStyle(face: paint(mixColor(f, w, 0.2)), selected: paint(accent), knob: paint(color(255, 255, 255)),
                             radius: 999)
  sliderStyle = ControlStyle(face: paint(mixColor(f, w, 0.16)), selected: paint(accent),
                             knob: paint(color(255, 255, 255)), radius: 999)
  fieldStyle = ControlStyle(face: paint(f), border: ln, radius: rad, selected: paint(accent))
  checkStyle = ControlStyle(face: paint(f), selected: paint(accent), selectedInk: on, border: mixColor(f, w, 0.35),
                            radius: min(rad, 6.0), ink: w)
  toolStyle = ControlStyle(face: paint(withAlpha(f, 1)), hover: paint(mixColor(th.window, w, 0.07)),
                           pressed: paint(mixColor(th.window, w, 0.13)), selected: paint(soft), ink: w,
                           selectedInk: aText, radius: rad)
  linkStyle = ControlStyle(face: paint(withAlpha(accent, 1)), ink: aText, selectedInk: mixColor(aText, w, 0.35))
  chipStyle = ControlStyle(face: paint(well), selected: paint(soft), ink: mu, selectedInk: aText,
                           radius: min(rad, 8.0), text: style(bold = true, size = smallText(0.8)))
  cardStyle = ControlStyle(face: paint(f), border: ln, radius: (if rad >= 999: 24.0 else: rad + 7), ink: w,
                           text: style(bold = true))
  tabStyle = ControlStyle(face: paint(well), selected: paint(f), ink: mu, selectedInk: w, radius: rad, text: words)
  listStyle = ControlStyle(face: paint(f), selected: paint(th.select), radius: min(rad, 8.0))
  menuStyle = ControlStyle(face: paint(f), border: ln, radius: min(rad, 12.0), shadow: 4, selected: paint(th.select))
  progressStyle = ControlStyle(face: paint(mixColor(f, w, 0.12)), selected: paint(accent), radius: 999, ink: mu)
  bubbleStyle = ControlStyle(face: paint(mixColor(f, w, 0.08)), selected: paint(accent), ink: w, selectedInk: on,
                             radius: (if rad >= 999: 18.0 else: rad * 2))
  sheetStyle = ControlStyle(face: paint(f), border: ln, radius: (if rad >= 999: 28.0 else: rad + 10))
  tipStyle = ControlStyle(face: paint(w), ink: f, radius: min(rad, 6.0), shadow: 2)
  scrollStyle = ControlStyle(face: paint(withAlpha(f, 1)), knob: paint(mixColor(th.window, w, 0.32)),
                             hover: paint(mixColor(th.window, w, 0.5)), ink: mu, radius: 999)

template eachStyle(body: untyped) =
  ## (every kind's app-wide style, `s` a pointer to it, `k` its number)
  var k {.inject.} = 0
  for s {.inject.} in [addr buttonStyle, addr segmentStyle, addr switchStyle, addr sliderStyle, addr fieldStyle,
            addr checkStyle, addr toolStyle, addr linkStyle, addr chipStyle, addr cardStyle, addr tabStyle,
            addr listStyle, addr menuStyle, addr progressStyle, addr bubbleStyle, addr sheetStyle, addr tipStyle,
            addr scrollStyle]:
    body
    inc k

proc styleNone*() =
  ## (0.99.43) Every kind of control back to the look's way (`styleAll` undone).
  eachStyle: s[] = ControlStyle()

var
  webPut: array[18, ControlStyle]   # (0.99.44: the Web look's style of each kind, as it put it)
  webOwns: array[18, bool]           # (... and the kinds it put: an app's own style it leaves)

proc webStyleOf(k: int): ControlStyle =
  ## (the Web look's style of a kind -- shadcn/ui's way --, from the scheme of the moment: its page,
  ## words, quiet face, lines and what matters most, and `webRadius`)
  let bg = th.window
  let fg = th.text
  let card = if th.face2.a != 0: th.face2 else: th.field
  let muted = th.face
  let mutedFg = th.gray
  let line = th.line
  let input = if th.edge.a != 0: th.edge else: th.line
  let prim = if th.accent.a != 0: th.accent else: th.select
  let primFg = if th.accentText.a != 0: th.accentText else: th.selectText
  let dark = lumaOfColor(bg) < 128
  let r = webRadius
  let words = style(bold = true, size = smallText(0.9))
  case k
  of 0:   # (a button: shadcn's outline one; the default, the primary -- filled)
    ControlStyle(face: paint(card), hover: paint(muted), pressed: paint(line), ink: fg, border: input,
                 radius: r, text: words, selected: paint(prim), selectedInk: primFg, selectedBorder: prim)
  of 1, 10:   # (a segmented choice, tabs: a muted trough, the chosen one a card in it -- in the dark
              # a lighter one, where a shadow would not show)
    ControlStyle(face: paint(muted), selected: paint(if dark: mixColor(muted, fg, 0.12) else: card),
                 ink: mutedFg, selectedInk: fg, radius: r, shadow: 1, text: words)
  of 2:   # (a switch: its knob white, the words' color in the dark)
    ControlStyle(face: paint(if dark: mixColor(bg, fg, 0.2) else: input), selected: paint(prim),
                 knob: paint(if dark: fg else: color(255, 255, 255)), radius: 999)
  of 3:   # (a slider: primary/20 under, primary filled, a white knob ringed in it)
    ControlStyle(face: paint(mixColor(bg, prim, 0.2)), selected: paint(prim), knob: paint(bg), border: prim,
                 radius: 999)
  of 4:   # (a text box: a hairline, the ring while it has the keys; in the dark sunk in the page's own
          # color, lower than a card)
    ControlStyle(face: paint(if dark: bg else: card), border: input, radius: r,
                 selected: paint(mixColor(bg, prim, 0.6)), ink: fg)
  of 5:   # (a check box, a radio button)
    ControlStyle(face: paint(card), selected: paint(prim), selectedInk: primFg, border: mixColor(input, fg, 0.15),
                 radius: max(2.0, r / 2), ink: fg)
  of 6:   # (a tool button: shadcn's ghost one)
    ControlStyle(face: paint(withAlpha(bg, 1)), hover: paint(muted), pressed: paint(line), selected: paint(muted),
                 ink: fg, selectedInk: fg, radius: r)
  of 7:   # (a link)
    ControlStyle(face: paint(withAlpha(prim, 1)), ink: prim, selectedInk: mixColor(prim, fg, 0.35))
  of 8:   # (a chip, a tag: a round badge, quiet; chosen, tinted with what matters most, ringed in it)
    ControlStyle(face: paint(muted), border: line, selected: paint(mixColor(bg, prim, if dark: 0.14 else: 0.12)),
                 selectedBorder: mixColor(bg, prim, 0.4),
                 ink: fg, selectedInk: mixColor(prim, fg, if dark: 0.3 else: 0.45), radius: 999,
                 text: style(bold = true, size = smallText(0.78)))
  of 9:   # (a card)
    ControlStyle(face: paint(card), border: line, radius: r + 6, shadow: 1, ink: fg, text: style(bold = true))
  of 11:  # (a list's chosen row: tinted with what matters most)
    ControlStyle(face: paint(card), selected: paint(mixColor(bg, prim, if dark: 0.2 else: 0.13)),
                 selectedInk: fg, radius: max(2.0, r - 2))
  of 12:  # (a menu)
    ControlStyle(face: paint(card), border: line, radius: r, shadow: 4, selected: paint(muted))
  of 13:  # (a progress bar)
    ControlStyle(face: paint(mixColor(bg, prim, 0.2)), selected: paint(prim), radius: 999, ink: mutedFg)
  of 14:  # (a message bubble)
    ControlStyle(face: paint(muted), selected: paint(prim), ink: fg, selectedInk: primFg, radius: r + 6)
  of 15:  # (a sheet)
    ControlStyle(face: paint(card), border: line, radius: r + 10)
  of 16:  # (a tooltip)
    ControlStyle(face: paint(prim), ink: primFg, radius: max(2.0, r - 2), shadow: 2)
  else:   # (a scroll bar: thin, its thumb a line's gray)
    ControlStyle(face: paint(withAlpha(bg, 1)), knob: paint(mixColor(bg, fg, 0.18)), hover: paint(mixColor(bg, fg, 0.32)),
                 ink: mutedFg, radius: 999)

proc lumenStyleOf(k: int): ControlStyle =
  ## (0.99.46: the Lumen look's style of a kind a style says whole; the others -- buttons, fields,
  ## checks, switches, sliders, lists, menus, bars -- `retroui/lumen` draws: none here)
  let acc = lumenAccent()
  case k
  of 6:   # (a tool button: WinUI's subtle one; switched on, the accent)
    ControlStyle(face: paint(withAlpha(th.window, 1)), hover: paint(lumenColor(liSubtleHot)),
                 pressed: paint(lumenColor(liSubtleDown)), selected: paint(acc), ink: th.text,
                 selectedInk: lumenOnAccent(), radius: 4)
  of 7:   # (a link)
    ControlStyle(face: paint(withAlpha(acc, 1)), ink: th.link, selectedInk: acc)
  of 8:   # (a chip)
    ControlStyle(face: paint(th.field), border: th.line, selected: paint(acc), selectedBorder: acc, ink: th.text,
                 selectedInk: lumenOnAccent(), radius: 4, text: style(size = smallText(0.86)))
  of 9:   # (a card)
    ControlStyle(face: paint(th.field), border: th.line, radius: 8, ink: th.text, text: style(bold = true))
  of 14:  # (a message bubble)
    ControlStyle(face: paint(th.field), border: th.line, selected: paint(acc), ink: th.text,
                 selectedInk: lumenOnAccent(), radius: 8)
  of 15:  # (a sheet, a dialog)
    ControlStyle(face: paint(th.field), border: th.line, radius: 8)
  of 16:  # (a tooltip)
    ControlStyle(face: paint(th.tip), ink: th.tipText, border: th.line, radius: 4, shadow: 3,
                 text: style(size = smallText(0.86)))
  else: ControlStyle()

proc webStyles*() =
  ## (0.99.44) The Web look's styles put for this frame -- each frame's start does it while the look
  ## is on: every kind of control drawn its way, from the scheme's colors (`webScheme`) and
  ## `webRadius`. A kind whose style the app set itself (`buttonStyle = ...`, `styleAll`) keeps the
  ## app's; the look on no more, the kinds it put go back to the look's way. (0.99.46) The Lumen
  ## look's too.
  let on = webLook() or lumenLook()
  eachStyle:
    if webOwns[k] and s[] != webPut[k]: webOwns[k] = false   # (the app's own since: left to it)
    if on and (webOwns[k] or not (s[].styleOn or s[].keepLook)):
      webPut[k] = if lumenLook(): lumenStyleOf(k) else: webStyleOf(k)
      s[] = webPut[k]
      webOwns[k] = true
    elif not on and webOwns[k]:
      s[] = ControlStyle()
      webOwns[k] = false

beginFrameHooks.add webStyles

proc lookTinted*(s: ControlStyle; k: int): ControlStyle =
  ## (0.99.51: a slider's or a switch's style -- `k` 3, 2 -- as it is drawn now: one that keeps the look, in the Web
  ## look -- itself a style --, that look's own with the colors `s` sets)
  if not s.keepLook or not webLook(): return s
  result = webStyleOf(k)
  if s.face.color.a != 0: result.face = s.face
  if s.selected.color.a != 0:
    result.selected = s.selected
    if k == 3: result.border = s.selected.color
  if s.knob.color.a != 0: result.knob = s.knob

proc schemeOn*(face: Color): Theme =
  ## (0.99.46) The scheme whose controls read on `face`: the one on now, or -- a dark card in a light
  ## scheme, a light one in a dark -- the look's other (`lookSchemes`), with the app's own accent.
  ## `withInk` takes it by itself; for a part of the window drawn in it whole: `withTheme`.
  let dark = lumaOfColor(face) < 128
  if (lumaOfColor(th.window) < 128) == dark: return ui.theme
  let pair = lookSchemes(uiLook)
  result = if dark: pair.dark else: pair.light
  let mine = if dark: pair.light else: pair.dark
  if th.accent != mine.accent or th.select != mine.select:
    (result.accent, result.accentText, result.select, result.selectText) =
      (th.accent, th.accentText, th.select, th.selectText)
    # (0.99.47: as deep, or as light, as reads there: a dark scheme's pale tint of the app's accent
    # was 1.9 to 1 on a white card)
    for (c, words) in [(addr result.accent, addr result.accentText), (addr result.select, addr result.selectText)]:
      let deep = readsOn(c[], face)
      if deep != c[]:
        c[] = deep
        words[] = contrastInk(deep, color(255, 255, 255), color(1, 1, 1))

proc beginOwnFace(ink, face: Color): Theme =
  ## (`withInk`: the scheme before it, for `endOwnFace`)
  result = ui.theme
  let there = schemeOn(face)
  if there != result:
    ui.theme = there
    if webLook() or lumenLook(): webStyles()       # (these looks' faces are styles made from the scheme)
    if lineIcons(): setLineIcons(true, there.text)
  beginInk(isControl, ink, face)

proc endOwnFace(before: Theme) =
  endInk()
  if ui.theme != before:
    ui.theme = before
    if webLook() or lumenLook(): webStyles()
    if lineIcons(): setLineIcons(true, before.text)

template withInk*(inkColor, faceColor: Color; body: untyped) =
  ## (0.99.46) `body`'s controls on a face of the app's own -- a card in the brand's color, a
  ## picture --: their labels, check boxes' words, icons and links in `inkColor`; buttons, text boxes
  ## and the like keep faces and inks of their own, of the look's scheme that reads on `faceColor`
  ## (`schemeOn`: its dark one on a dark card of a light page).
  ##
  ## .. code-block:: nim
  ##   fill(r, color(120, 20, 60))
  ##   withInk(color(255, 255, 255), color(120, 20, 60)):
  ##     label "Tonight"
  ##     checkbox "Late check-out", late
  ##     button "Book"
  let before = beginOwnFace(inkColor, faceColor)
  try:
    body
  finally:
    endOwnFace(before)

# ---- a control of your own -----------------------------------------------------------------------

proc control*(id: Id; r: Rect; role = arButton; label = ""; value = ""; enabled = true;
              focusable = true; checked = false; chosen = false; style = ControlStyle()): Hit =
  ## A control you draw yourself at `r` (`idOf("dial")` its id): what happened to it this
  ## frame -- the pointer over it, held, clicked or tapped (`Hit`), the keyboard's focus (Tab and
  ## Shift+Tab reach it in the order the controls are drawn), Space or Enter as a click while it
  ## has it --; a screen reader reads it as `role` named `label` (its `value`; `checked`,
  ## `chosen`) and can press it. Draw it after, by what it says; `focusDots` round it shows the
  ## focus. Keys of its own: `keyHit` while `hit.focused`. `style` (0.99.51): its face drawn in
  ## that style, as a button's is in `buttonStyle` -- under the pointer, held, `checked` or
  ## `chosen` in its `selected` --, and the focus round it; only what is on it is left to draw.
  result = interact(id, r, focusable = focusable, enabled = enabled)
  if enabled and focusable:
    spaceKey(id, result)
    if result.focused:
      ui.takesEnter = true      # (Enter is its own: a default button leaves it alone)
      if canInput() and ui.key == KeyEnter and not ui.keyUsed:
        ui.keyUsed = true
        result.clicked = true
  if accessOn:
    var st: set[AccessState] = {}
    if focusable: st.incl asFocusable
    if result.focused: st.incl asFocused
    if not enabled: st.incl asDisabled
    if checked: st.incl asChecked
    if chosen: st.incl asSelected
    accessNode(role, label, value, st, id = id, r = r)
  if style.styleOn:
    styledFace(style, r, enabled and result.down, enabled and result.showsHover, checked or chosen)
    if result.focused: focusDots(r)

var accentMain = false
  ## (0.99.46, Gloss: the button drawn now takes the accent as the default one does -- its own blue
  ## face, or the scheme's --, not a face made from it: washed out at its top on a light window, gray
  ## in Onyx)

template dressed(accent: bool; st: TextStyle; body: untyped) =
  ## (`body` in the accent's colours and in the text style `st`)
  let dressedTheme = ui.theme
  let dressedMain = accentMain
  # (0.99.47, Rate Monitor: where the look's or the app's style draws the button -- the Web look, Lumen,
  # `buttonStyle` -- its own fill of what is chosen: the scheme's colors made anew did not reach it)
  accentMain = accent and (buttonBold() or glossOnyx() or buttonStyle.styleOn)
  if accent and not accentMain: ui.theme = accentTheme()
  # (0.99.62: its picture in the ink of its words: a pixel icon's black and navy on the accent's navy were not seen)
  let dressedLines = lineIcons()
  if accent and not dressedLines: setLineIcons(true, if accentMain: accentInk() else: ui.theme.text)
  try:
    withTextStyle(st):
      body
  finally:
    ui.theme = dressedTheme
    accentMain = dressedMain
    if accent and not dressedLines: setLineIcons(false, ui.theme.text)

proc styledH(h, plain, uiFontH: int): int {.inline.} =
  ## (a control's height: `h`, else its usual one grown by the text's)
  if h > 0: h else: plain + max(0, FontH - uiFontH)

var
  dlgFoot: tuple[on: bool; slots, y0: int; r: Rect]
    ## (0.99.46, the Lumen look's dialog: its face in fills kept before what is in it, where its
    ## content starts, and it)
  dlgLast: tuple[on: bool; y, h: int]
    ## (... and its last push button, the lowest)

proc shortLabel(r: Rect; y: int; label: string; ink: Color; st: TextStyle) =
  ## (0.99.48: a button narrower than its words, as the app gave its width: cut with "..." inside it.
  ## They ran out over what is beside it, to both sides)
  let room = max(dp(8), r.w - dp(8))
  let words = splitMnemonic(label)[0]          # (in the app's language, its letter not underlined)
  let shown = elided(words, room, st)
  text(r.x + (r.w - textWidth(shown, st)) div 2, y, shown, ink, st)

proc pushButton(label: string; isDefault, enabled: bool; w, h, uiFontH: int): bool =
  let id = idOf(label)
  let sty = buttonStyle
  let bw = if w > 0: w
           elif w < 0: available()
           elif sty.styleOn: max(buttonWidth(label), labelWidth(label, sty.text) + dp(28))
           else: buttonWidth(label)
  let r = place(bw, styledH(h, max(CtrlH, if sty.styleOn: lineHeight(sty.text) + dp(10) else: 0), uiFontH))
  if dlgLast.on and r.y >= dlgLast.y: (dlgLast.y, dlgLast.h) = (r.y, r.h)   # (0.99.46: a dialog's lowest)
  var hit = interact(id, r, enabled = enabled, holdToo = true)
  if enabled:
    spaceKey(id, hit)
    if hit.focused:
      ui.takesEnter = true
      if keyHit(KeyEnter): hit.clicked = true
    elif isDefault and not ui.prevTakesEnter and keyHit(KeyEnter):
      hit.clicked = true
    if mnemonicHit(label): hit.clicked = true
  let thick = enabled and (hit.focused or (isDefault and not ui.prevTakesEnter))
  let primary = enabled and (isDefault or accentMain)
  if sty.styleOn:
    # (drawn in the app's style: `buttonStyle`)
    styledFace(sty, r, hit.down, enabled and hovered(r), chosen = primary)
    let tw = labelWidth(label, sty.text)
    let tx = r.x + (r.w - tw) div 2
    let ty = r.y + (r.h - lineHeight(sty.text)) div 2
    if tw > r.w: shortLabel(r, ty, label, styledInk(sty, primary, enabled), sty.text)
    else: drawLabel(tx, ty, label, styledInk(sty, primary, enabled), sty.text)
    if hit.focused: focusDots(inset(r, dp(3)))
    if accessOn:
      accessNode(arButton, label, id = id, r = r,
                 states = (if isDefault: {asDefault} else: {}) + offWhen(enabled))
    return hit.clicked
  buttonFace(r, hit.down, if thick: 2 else: 1, hot = enabled and hovered(r), primary = primary,
             enabled = enabled)
  let bold = buttonBold() or (flatLook() and not lumenLook())
  let tw = labelWidth(label, bold)
  let d = if hit.down and not bold: 1 else: 0
  let tx = r.x + (r.w - tw) div 2 + d
  let ty = r.y + (r.h - FontH) div 2 + d
  if tw > r.w: shortLabel(r, ty, label, buttonInk(hit.down, enabled, primary), style(bold = bold))
  else:
    if not enabled and not bold and not glassLook():
      drawLabel(tx + 1, ty + 1, label, th.light, bold)   # embossed, as 3.1 grays text (0.99.46: 3.1 alone -- a dark Glass had it)
    buttonLabel(tx, ty, label, buttonInk(hit.down, enabled, primary), bold)
  if hit.focused: focusDots(if tw > r.w: inset(r, dp(4)) else: rect(tx - 2, ty - 1, tw + 4, FontH + 2))
  if accessOn:
    accessNode(arButton, label, id = id, r = r,
               states = (if isDefault: {asDefault} else: {}) + offWhen(enabled))
  hit.clicked

proc button*(label: string; isDefault = false; enabled = true;
             w = 0; accent = false; style = TextStyle(); h = 0): bool {.discardable.} =
  ## A push button; true when clicked. `isDefault` = Enter clicks it.
  ## `accent`: in the scheme's accent colours -- the button that matters
  ## most, one a window. `style`: its label's (`style(bold = true, size =
  ## 1.3)`): the button grows with it; `h`: its height, else by its text.
  ## `w`: as wide as its words (0), `w` pixels, or the rest of its line (-1, 0.99.53).
  let uiFontH = FontH
  # (0.99.52: one that cannot be pressed is not in the accent: Glass, Harmony and 3.1 kept its full bright face; Windows 11 has a gray one of its own for it)
  dressed(accent and (enabled or lumenLook()), style):
    result = pushButton(label, isDefault, enabled, w, h, uiFontH)

proc unfoldButton*(label: string; open: var bool; enabled = true): bool {.discardable.} =
  ## A button that shows more of a dialog: "Options >>" while folded, "Options <<" unfolded; the
  ## app draws the more while `open`, and the dialog grows by it -- for choices most people
  ## never need, kept out of the way (the guide's unfold button). True when it flipped.
  if button(label & (if open: " <<" else: " >>"), enabled = enabled):
    open = not open
    result = true

proc glassButton*(label: string; prominent = false; clear = false; glyph = ""; w = 0;
                  enabled = true): bool {.discardable.} =
  ## A button of glass: a capsule with its label (`glyph`: an icon before it, or alone when
  ## `label` is ""), true when clicked. `prominent`: tinted in the highlight -- the one action
  ## that matters on the screen (Done, Buy, Play) --; `clear`: clearer glass, for a button over a
  ## picture or a video. Pressed it swells a little and lights where the finger is. Without the
  ## glass effect, a usual `button` (`prominent`: the accent button).
  if not glassFx():
    let t = if glyph.len > 0 and label.len > 0: glyph & "  " & label elif glyph.len > 0: glyph else: label
    return button(t, accent = prominent, enabled = enabled, w = w)
  let st = style()                  # (0.99.46: iOS's -- its words not bold, its height a button's)
  let gw = if glyph.len > 0: textWidth(glyph, st) else: 0
  let lw = if label.len > 0: labelWidth(label) else: 0
  let h = if fingers(): CtrlH else: max(CtrlH + dp(4), dp(30))
  let natural = if lw == 0: max(h, gw + dp(26)) else: gw + (if gw > 0: dp(8) else: 0) + lw + dp(26)
  let r = place(if w > 0: w elif w < 0: available() else: natural, h)
  let id = idOfLabel("glassbtn:", label, glyph)
  var hit = interact(id, r, enabled = enabled, holdToo = true)
  if enabled:
    spaceKey(id, hit)
    if mnemonicHit(label): hit.clicked = true
  # (pressed: bigger, as iOS's swell under a finger -- 16 points along their length, a third at the
  # most --, 0.99.46)
  let g = if hit.down: liquidSwell(r) else: r
  let rad = float(g.h) / 2
  if prominent and enabled and not clear: liquidFace(g, rad, hit.down, tint = accentColor())   # (iOS's: one plain color)
  else:
    glassSurface(g, rad, if onDark() and not clear: color(98, 98, 104) else: th.field, lift = (if hit.down: 6 else: 3), clear = clear)
    if hit.down: roundRect(g, rad, withAlpha(if onDark(): white else: th.text, 16))
  let ink = if not enabled: th.gray elif prominent: accentInk() else: th.text
  var x = r.x + (r.w - (gw + (if gw > 0 and lw > 0: dp(8) else: 0) + lw)) div 2
  let ty = r.y + (r.h - FontH) div 2
  if gw > 0:
    text(x, ty, glyph, ink, st)
    x += gw + (if lw > 0: dp(8) else: 0)
  if lw > 0: drawLabel(x, ty, label, ink)
  if hit.focused: focusDots(inset(r, dp(3)))
  if accessOn:
    accessNode(arButton, (if label.len > 0: label else: glyph), id = id, r = r, states = offWhen(enabled))
  hit.clicked

proc buttonAt*(key: string; r: Rect; label: string; st = TextStyle(); enabled = true;
               down = false): bool {.discardable.} =
  ## A push button at `r` (for bars and overlays laid out by hand); true
  ## when clicked. `down` draws it held in (a toggle that is on).
  let hit = interact(idOfLabel("btnat:", key), r, focusable = false, enabled = enabled, holdToo = true)
  if accessOn:
    accessNode(if down: arToggleButton else: arButton, label,
               states = (if down: {asPressed} else: {}) + offWhen(enabled))
  let pressed = down or hit.down
  if buttonStyle.styleOn:
    styledFace(buttonStyle, r, hit.down, enabled and hit.hover, chosen = down)
    let st2 = if st == TextStyle(): buttonStyle.text else: st
    text(r.x + (r.w - textWidth(label, st2)) div 2, r.y + (r.h - lineHeight(st2)) div 2, label,
         styledInk(buttonStyle, down, enabled), st2)
    return hit.clicked
  buttonFace(r, pressed, 1, hot = enabled and hit.hover, enabled = enabled)
  let d = if pressed and not buttonBold(): 1 else: 0
  let tx = r.x + (r.w - textWidth(label, st)) div 2 + d
  let ty = r.y + (r.h - lineHeight(st)) div 2 + d
  let ink = buttonInk(pressed, enabled)
  if not enabled and not glassLook(): text(tx + 1, ty + 1, label, th.light, st)
  elif buttonBold():
    if lumaOfColor(ink) >= 160: text(tx, ty - 1, label, withAlpha(black, 100), st)
    else: text(tx, ty + 1, label, withAlpha(white, 200), st)
  text(tx, ty, label, ink, st)
  hit.clicked

var sweep: tuple[id: Id; on, moved: bool; frame, y0, y1: int]
  ## (0.99.49: a check box the mouse went down on, what those it is dragged over become, and the
  ## pointer's way since the frame before: a quick one passes several)

proc swept*(id: Id; r: Rect; v: bool; hit: var Hit; enabled = true): bool {.discardable.} =
  ## (0.99.49) Several boxes with one press: the mouse held on one and dragged over others gives them all
  ## what the first becomes, as painting (`checkbox`, `toggle`). For a box of your own, right after
  ## `interact`: `hit.clicked` is made true when `v` is to change. True for the first box once the mouse
  ## went on to another (its own drag, a switch's knob, is over). A finger scrolls the page instead.
  if not enabled or (finger() and sweep.id == 0): return
  if hit.down and ui.pressed: sweep = (id, not v, false, int(ui.frameNo), ui.my, ui.my)
  if sweep.id == 0: return
  if not ui.mouseDown and not ui.released:
    sweep.id = 0
    return
  if sweep.frame != int(ui.frameNo):
    sweep.frame = int(ui.frameNo)
    sweep.y0 = sweep.y1
    sweep.y1 = ui.my
  if sweep.id == id:
    # (the first one: as the pointer reaches another; let go on it after that, nothing more)
    if sweep.moved:
      hit.clicked = v != sweep.on
      result = true
  elif ui.mouseDown and v != sweep.on:
    let q = intersect(r, clipRect())
    let a = min(sweep.y0, sweep.y1)
    let b = max(sweep.y0, sweep.y1)
    if q.w > 0 and q.h > 0 and ui.mx >= q.x and ui.mx < q.x + q.w and b >= q.y and a < q.y + q.h:
      hit.clicked = true
      if not sweep.moved: ui.redraw = true
      sweep.moved = true

proc checkGap(): int {.inline.} = dp(if lumenLook(): 8 else: 6)
  ## (from a check box to its label)

proc checkbox*(label: string; v: var bool; enabled = true): bool {.discardable.} =
  ## A check box bound to `v`; true when toggled.
  let id = idOf(v, label)
  let tw = labelWidth(label)
  let bs = checkSize()
  let r = place(bs + checkGap() + tw + 2, max(boxH, bs))
  var hit = interact(id, r, enabled = enabled, holdToo = true)
  if enabled:
    spaceKey(id, hit)
    if mnemonicHit(label): hit.clicked = true
    swept(id, r, v, hit)
  if hit.clicked:
    v = not v
    result = true
  let b = rect(r.x, r.y + (r.h - bs) div 2, bs, bs)
  # (the phone looks: the tick comes and goes over a short movement, 0.93)
  let mk = if glassLook() and motionMs() > 0: animatedAt(id + 0x5143, if v: 1.0 else: 0.0, motionFor(mkState)) else: -1.0
  checkbox(b, v, hit.down, enabled, hot = enabled and hit.showsHover, mark = mk)
  let y0 = r.y + (r.h - FontH) div 2
  drawLabel(r.x + bs + checkGap(), y0, label, checkInk(enabled))
  if hit.focused:
    if glassLook():
      if lumenLook(): focusDots(r)              # (0.99.46: round it and its words, as WinUI's)
      elif ui.focusCues: focusHalo(b, max(2.0, float(bs) / 4))
    else: focusDots(rect(r.x + bs + dp(4), y0 - 1, tw + 4, FontH + 2))
  if accessOn:
    accessNode(arCheckBox, label, id = id, r = r,
               states = (if v: {asChecked} else: {}) + offWhen(enabled))

type CheckState* = enum
  ## A check box's three states (`checkbox` with a `var CheckState`): off, on, and mixed --
  ## neither, for things chosen together that differ (some bold, some not).
  csOff, csOn, csMixed

var mixedFrom: seq[Id]                 # (three-state boxes that started mixed: they cycle back to it)

proc checkbox*(label: string; v: var CheckState; enabled = true): bool {.discardable.} =
  ## A check box of three states bound to `v`: `csMixed` shows what is chosen together
  ## differs. Clicked (or Space) it goes on, then off; a box that was mixed goes back to mixed
  ## after off, so what was there can be kept -- as the guide asks. True when it changed.
  let id = idOf(v, label)
  let tw = labelWidth(label)
  let bs = checkSize()
  let r = place(bs + checkGap() + tw + 2, max(boxH, bs))
  var hit = interact(id, r, enabled = enabled, holdToo = true)
  if enabled:
    spaceKey(id, hit)
    if mnemonicHit(label): hit.clicked = true
  if v == csMixed and id notin mixedFrom: mixedFrom.add id
  if hit.clicked:
    v = case v
        of csMixed: csOn
        of csOn: csOff
        of csOff: (if id in mixedFrom: csMixed else: csOn)
    result = true
  let b = rect(r.x, r.y + (r.h - bs) div 2, bs, bs)
  let mk = if glassLook() and motionMs() > 0 and v != csMixed:
             animatedAt(id + 0x5143, if v == csOn: 1.0 else: 0.0, motionFor(mkState))
           else: -1.0
  checkbox(b, v == csOn, hit.down, enabled, hot = enabled and hit.showsHover, mixed = v == csMixed, mark = mk)
  let y0 = r.y + (r.h - FontH) div 2
  drawLabel(r.x + bs + checkGap(), y0, label, checkInk(enabled))
  if hit.focused:
    if glassLook():
      if lumenLook(): focusDots(r)              # (0.99.46: round it and its words, as WinUI's)
      elif ui.focusCues: focusHalo(b, max(2.0, float(bs) / 4))
    else: focusDots(rect(r.x + bs + dp(4), y0 - 1, tw + 4, FontH + 2))
  if accessOn:
    accessNode(arCheckBox, label, id = id, r = r,
               states = (case v
                         of csOn: {asChecked}
                         of csMixed: {asMixed}
                         of csOff: {}) + offWhen(enabled))

proc mixedOf*(values: openArray[bool]): CheckState =
  ## The state a three-state box shows for `values` chosen together: on when all are, off
  ## when none, mixed otherwise (`csOff` for none at all).
  var on, off = false
  for b in values:
    if b: on = true else: off = true
  if on and off: csMixed elif on: csOn else: csOff

type RadioGroup = object
  key: uint                            # the variable the options share
  ids, prevIds: seq[Id]                # its options this frame, and last frame
  values, prevValues: seq[int]

var radioGroups: tuple[frame: int; groups: seq[RadioGroup]]
  ## The radio buttons drawn this frame and the last, by group, for the
  ## arrow keys.

proc radioGroup(key: uint): int =
  if radioGroups.frame != ui.frameNo:
    radioGroups.frame = ui.frameNo
    # (last frame's options kept for the arrow keys; their seqs used again,
    # so a frame takes no memory for them)
    var n = 0
    for i in 0 ..< radioGroups.groups.len:
      if radioGroups.groups[i].ids.len > 0:    # (groups not drawn any more are forgotten)
        if n != i: swap(radioGroups.groups[n], radioGroups.groups[i])
        template g: untyped = radioGroups.groups[n]
        swap(g.prevIds, g.ids)
        swap(g.prevValues, g.values)
        g.ids.setLen(0)
        g.values.setLen(0)
        inc n
    radioGroups.groups.setLen(n)
  for i in 0 ..< radioGroups.groups.len:     # (by index: no copy of a group)
    if radioGroups.groups[i].key == key: return i
  radioGroups.groups.add RadioGroup(key: key)
  radioGroups.groups.high

proc radio*(label: string; v: var int; value: int;
            enabled = true; boxed = false): bool {.discardable.} =
  ## One option of a group: selected when `v == value`; true when chosen.
  ## The options sharing `v` are a group: the arrow keys move the choice
  ## (and the focus) between them, as in 3.1. `boxed`: an option button --
  ## the option in a box of its own as wide as its cell, all of it taking
  ## the click, the chosen one tinted with the highlight.
  let id = idOf(v, label)
  let gk = cast[uint](addr v)
  let tw = labelWidth(label)
  let d = if glassLook() or checkStyle.styleOn: checkSize() else: dp(12)
  let lx = d + dp(if lumenLook(): 8 else: 7)      # (where its label starts)
  let whole = if boxed: place(lx + tw + dp(22), max(boxH, d) + dp(12), fill = true)
              else: place(lx + tw + 2, max(boxH, d))
  # (the disc and the label: in the box, a little in from its left)
  let r = if boxed: rect(whole.x + dp(9), whole.y + (whole.h - max(boxH, d)) div 2, whole.w - dp(12), max(boxH, d))
          else: whole
  var hit = interact(id, whole, enabled = enabled, holdToo = true)
  let gi = radioGroup(gk)
  if enabled:
    radioGroups.groups[gi].ids.add id
    radioGroups.groups[gi].values.add value
  # the group's options as drawn last frame: where the arrows go
  template prevIds: untyped = radioGroups.groups[gi].prevIds
  template prevValues: untyped = radioGroups.groups[gi].prevValues
  if enabled:
    spaceKey(id, hit)
    if mnemonicHit(label): hit.clicked = true
    if hit.focused and canInput() and not ui.keyUsed and
       ui.key in {KeyUp, KeyDown, KeyLeft, KeyRight}:
      let at = prevIds.find(id)
      if at >= 0 and prevIds.len > 1:
        let d = if wayKey() in {KeyUp, KeyLeft}: -1 else: 1
        let to = (at + d + prevIds.len) mod prevIds.len
        ui.focus = prevIds[to]
        ui.focusMoved = ui.frameNo
        ui.focusByKeys = true
        ui.focusCues = true
        if v != prevValues[to]:
          v = prevValues[to]
          result = true
        ui.keyUsed = true
        ui.redraw = true
  if hit.clicked and v != value:
    v = value
    result = true
  if boxed:
    let on = v == value
    let base = mixColor(th.face, th.light, 0.6)
    let bg = if on: mixColor(base, th.select, 0.25)
             elif enabled and hit.showsHover: mixColor(base, th.light, 0.5)
             else: base
    roundRect(whole, float(dp(4)), mixColor(bg, th.shadow, if on: 0.7 else: 0.5))
    roundRect(inset(whole, 1), float(dp(3)), bg)
  let mk = if glassLook() and motionMs() > 0: animatedAt(id + 0x5144, if v == value: 1.0 else: 0.0, motionFor(mkState))
           else: -1.0
  radioDisc(r.x, r.y + (r.h - d) div 2, d, v == value, hit.down, enabled, hot = enabled and hit.showsHover, mark = mk)
  let y0 = r.y + (r.h - FontH) div 2
  drawLabel(r.x + lx, y0, label, checkInk(enabled))
  if hit.focused:
    if glassLook():
      if lumenLook(): focusDots(r)
      elif ui.focusCues: focusHalo(rect(r.x, r.y + (r.h - d) div 2, d, d), float(d) / 2)
    else: focusDots(rect(r.x + lx - dp(2), y0 - 1, tw + 4, FontH + 2))
  if accessOn:
    let k = accessNode(arRadioButton, label, id = id, r = whole,
                       states = (if v == value: {asChecked} else: {}) + offWhen(enabled))
    let at = radioGroups.groups[gi].ids.find(id)
    accessItem(k, at + 1, max(at + 1, radioGroups.groups[gi].prevIds.len))

# ---- scroll bars --------------------------------------------------------------

proc thinArrow(x, y: float; d: Dir; c: Color) =
  ## (0.99.47: the newer looks' arrow: two thin strokes, 7 across)
  let k = dpf(3.5)
  let h = k * 0.55
  let t = max(1.2, dpf(1.4))
  let (ax, ay, tx, ty) = case d
    of dUp: (k, 0.0, 0.0, -h)
    of dDown: (k, 0.0, 0.0, h)
    of dLeft: (0.0, k, -h, 0.0)
    of dRight: (0.0, k, h, 0.0)
  thickLine(x - ax - tx, y - ay - ty, x + tx, y + ty, t, c)
  thickLine(x + tx, y + ty, x + ax - tx, y + ay - ty, t, c)

var barInside = false    # (`scrollBarPaint` draws: a bar over the face it scrolls, no lane of its own)

template barParts(id: Id; r: Rect; vert: bool; v, lo, hi, page: int; enabled: bool) {.dirty.} =
  ## (a scroll bar's arrows, thumb and track, where they are: for what moves it and what draws it)
  let a = if vert: r.w else: r.h
  let len = if vert: r.h else: r.w
  let span = max(1, hi - lo)
  let track = len - 2 * a
  let can = enabled and hi > lo and track > 0
  let thumbOn = can and track >= a
  # (0.99.49: the newer looks' thumb as long as the part in view, as systems have it today; 3.1's
  # is a square, whatever it scrolls)
  let tl = if thumbOn and glassLook() and page > 0:
             clamp(int(int64(track) * int64(page) div (int64(page) + int64(span))), max(a, dp(20)), max(a, track * 9 div 10))
           else: a
  let pos = if thumbOn: (clamp(v, lo, hi) - lo) * (track - tl) div span else: 0
  # (a template, not a nested proc: that would be a closure made anew
  # every frame)
  template part(o, n: int): Rect =
    (if vert: rect(r.x, r.y + o, r.w, n) else: rect(r.x + o, r.y, n, r.h))
  let a1 = part(0, a)
  let a2 = part(len - a, a)
  let thumb = part(a + pos, tl)
  let before = part(a, pos)
  let after = part(a + pos + tl, max(0, track - pos - tl))
  let ids = [id + 1, id + 2, id + 3, id + 4, id + 5]
  let rects = [a1, a2, before, after, thumb]

proc scrollbarFace*(id: Id; r: Rect; vert: bool; v, lo, hi, page: int; enabled = true) =
  ## (0.99.49) `scrollbarAt`'s drawing alone, for a view that draws its face after its bar was moved.
  barParts(id, r, vert, v, lo, hi, page, enabled)
  # draw: the track dithered white and gray, its arrow buttons and the
  # thumb as raised faces in black borders (Glass: a plain track, the arrows
  # alone, a slim rounded thumb; `scrollStyle`: the app's)
  if scrollStyle.styleOn:
    let ss = scrollStyle
    if ss.face.color.a > 1: fillPaint(r, 0, ss.face)
    let ink = if ss.ink.a != 0: ss.ink else: mixColor(th.window, th.text, 0.5)
    let ac = if can: ink else: mixColor(ink, th.window, 0.55)
    for i, d in [(if vert: dUp else: dLeft), (if vert: dDown else: dRight)]:
      if not (can and (hovered(r) or ui.active in ids)): break        # (0.99.47: none at rest)
      thinArrow(float(rects[i].x + rects[i].w div 2) + 0.5, float(rects[i].y + rects[i].h div 2) + 0.5, d, ac)
    if thumbOn:
      let hot = hovered(thumb) or ui.active == ids[4]
      let slim = max(4, a * (if hot: 9 else: 6) div 16)
      let tr = if vert: rect(thumb.x + (thumb.w - slim) div 2, thumb.y + 2, slim, max(2, thumb.h - 4))
               else: rect(thumb.x + 2, thumb.y + (thumb.h - slim) div 2, max(2, thumb.w - 4), slim)
      let k = if hot and ss.hover.color.a != 0: ss.hover
              elif ss.knob.color.a != 0: ss.knob else: paint(withAlpha(th.text, if hot: 120 else: 80))
      fillPaint(tr, styleRadius(ss, tr), k)
    return
  if lumenLook():
    # (0.99.46: WinUI's: a thin line at rest; under the pointer it widens on a faint band, its
    # arrows small triangles at the ends)
    let over = can and (hovered(r) or ui.active in ids)
    let k = lumenTo(uint32(id) + 71, if over: 1.0 else: 0.0)
    if k > 0.02: roundRect(r, float(min(r.w, r.h)) / 2, withAlpha(th.text, int(12 * k)))
    if over:
      for i, d in [(if vert: dUp else: dLeft), (if vert: dDown else: dRight)]:
        arrow(rects[i].x + rects[i].w div 2, rects[i].y + rects[i].h div 2, d, lumenColor(liStrong), max(3, dp(3)))
    if thumbOn:
      let slim = max(2, int(float(dp(2)) + float(dp(4)) * k + 0.5))
      let tr = if vert: rect(thumb.x + (thumb.w - slim) div 2, thumb.y, slim, thumb.h)
               else: rect(thumb.x, thumb.y + (thumb.h - slim) div 2, thumb.w, slim)
      roundRect(tr, float(slim) / 2, lumenColor(liStrong))
    return
  if glassLook():
    let quiet = flatLook() or liquidLook()
    # (0.99.49: the thumb alone at rest, as today's systems have it -- its lane, the window's gray,
    # stood as a strip on a white card --, a faint lane under the pointer)
    if not quiet and not barInside: fill(r, mixColor(th.window, th.scroll, 0.6))
    elif can and (hovered(r) or ui.active in ids):
      roundRect(r, float(min(r.w, r.h)) / 2, withAlpha(th.text, 14))
    let ac = if can: mixColor(th.window, th.text, 0.5) else: mixColor(th.window, th.text, 0.22)
    # (0.99.47, Jamra: 3.1's small triangles were left at its ends in the flat looks -- there none
    # at rest, a thin chevron at each while the pointer is on the bar)
    for i, d in [(if vert: dUp else: dLeft), (if vert: dDown else: dRight)]:
      if quiet and not (can and (hovered(r) or ui.active in ids)): break
      let pr = ui.active == ids[i] and ui.mouseDown and mouseIn(rects[i])
      if pr or (can and hovered(rects[i])):
        let c = min(rects[i].w, rects[i].h) - 4
        roundRect(rect(rects[i].x + (rects[i].w - c) div 2, rects[i].y + (rects[i].h - c) div 2, c, c),
                  float(c) / 2, withAlpha(th.text, if pr: 46 else: 22))
      let (cx, cy) = (rects[i].x + rects[i].w div 2, rects[i].y + rects[i].h div 2)
      if quiet: thinArrow(float(cx) + 0.5, float(cy) + 0.5, d, ac)
      else: arrow(cx, cy, d, ac, max(3, dp(3)))
    if thumbOn:
      let hot = hovered(thumb) or ui.active == ids[4]
      let slim = max(4, a * (if hot: 9 else: 6) div 16)
      let tr = if vert: rect(thumb.x + (thumb.w - slim) div 2, thumb.y + 2, slim, max(2, thumb.h - 4))
               else: rect(thumb.x + 2, thumb.y + (thumb.h - slim) div 2, max(2, thumb.w - 4), slim)
      roundRect(tr, float(slim) / 2, withAlpha(th.text, if hot: 120 else: 80))
    return
  ditherFill(r, th.scroll, th.light)
  box(r, th.frame)
  for i in 2 .. 3:
    if ui.active == ids[i] and ui.mouseDown and mouseIn(rects[i]):
      fill(inset(rects[i], 1), th.shadow)
  let ac = if can: th.frame else: th.gray
  for i, d in [(if vert: dUp else: dLeft), (if vert: dDown else: dRight)]:
    let pr = ui.active == ids[i] and ui.mouseDown and mouseIn(rects[i])
    buttonFace(rects[i], pr, bevel = 1, hot = can and hovered(rects[i]))
    let o = if pr: 1 else: 0
    arrow(rects[i].x + rects[i].w div 2 + o, rects[i].y + rects[i].h div 2 + o,
          d, ac)
  if thumbOn:
    buttonFace(thumb, false, bevel = 1,
               hot = hovered(thumb) or ui.active == ids[4])

proc scrollbarAt*(id: Id; r: Rect; vert: bool; v: var int; lo, hi, page: int;
                  enabled = true; step = 1; paint = true): bool =
  ## A scroll bar at `r` (for widgets that scroll their own content): its
  ## arrows move `v` by `step`, a click on the track by `page`, the thumb
  ## drags it (see `scrollBarFor` for one that glides). (0.99.49) `paint` false: not drawn here,
  ## `scrollbarFace` does it later, over the face of what it scrolls.
  let was = v
  barParts(id, r, vert, v, lo, hi, page, enabled)
  let steps = [-max(1, step), max(1, step), -max(1, page), max(1, page), 0]
  var nv = v
  if can and canInput():
    for i in 0 .. 4:
      # (0.99.17: no thumb, no place of it -- a bar as long as its two arrows had a thumb's place
      # over the second arrow, which took its presses: the gallery's Windows page said so)
      if i == 4 and not thumbOn: continue
      if takePressIn(rects[i]):
        ui.active = ids[i]
        ui.dragsActive = true
        if i == 4:
          grab = (if vert: ui.my - thumb.y else: ui.mx - thumb.x)
          grabFrom = v
        else:
          nv += steps[i]
          repeatAt = ui.now + 400
    for i in 0 .. 3:
      if ui.active == ids[i] and ui.mouseDown and not ui.pressed:
        if ui.now >= repeatAt:
          if mouseIn(rects[i]): nv += steps[i]
          repeatAt = ui.now + 50
        wakeIn(repeatAt - ui.now)
    if ui.active == ids[4] and ui.mouseDown and track > tl:
      let m = (if vert: ui.my - r.y else: ui.mx - r.x) - grab - a
      nv = lo + (m * span + (track - tl) div 2) div (track - tl)
      # (the mouse taken far off to the side of the bar: back where the drag began, as Windows
      # does -- a drag gone wrong let go of; back near the bar, it follows again)
      let off = if vert: max(r.x - ui.mx, ui.mx - (r.x + r.w)) else: max(r.y - ui.my, ui.my - (r.y + r.h))
      if not ui.touch and off > max(dp(100), 6 * (if vert: r.w else: r.h)): nv = grabFrom
  nv = clamp(nv, lo, max(lo, hi))
  if nv != v:
    v = nv
    result = true
  if paint: scrollbarFace(id, r, vert, was, lo, hi, page, enabled)

proc scrollLine*(r: Rect; y, maxY: int; alpha = 1.0; vert = true) =
  ## The thin scroll bar of `overlayBars`: a rounded line along the right of `r` (`vert` false:
  ## along its foot), as long as the part of the content in view, where it is (`alpha`: how much
  ## of it shows).
  if maxY <= 0 or r.h <= 0 or r.w <= 0 or alpha <= 0: return
  let span = if vert: r.h else: r.w
  let total = span + maxY
  let len = max(dp(24), span * span div total)
  let at = dp(2) + (span - dp(4) - len) * y div maxY
  let w = max(2, dp(3))
  let line = if vert: rect(r.x + r.w - w - dp(2), r.y + at, w, len)
             else: rect(r.x + at, r.y + r.h - w - dp(2), len, w)
  let k = scrollStyle.knob.color
  roundRect(line, float(w) / 2,
            if scrollStyle.styleOn and k.a != 0: withAlpha(k, int(float(k.a) * alpha))
            elif onDark(): withAlpha(white, int(110 * alpha)) else: withAlpha(black, int(100 * alpha)))

proc fadingEdges*(): bool {.inline.} =
  ## A scrolling view's edges fade now (`fadeScrolling`, in one of the newer looks).
  fadeScrolling and phoneLook()

proc scrollFade*(r: Rect; y, maxY: int; under: Color; top = true; bottom = true; depth = -1) =
  ## The edges of a scrolling view `r` faded: its top, once its content has gone up under it
  ## (`y` > 0), and its foot while more of it is below (`y` < `maxY`), `under` -- the color the
  ## view is on -- coming over its content there, a little at first and then all of it, `depth`
  ## pixels deep (-1: 32 dp, or a fifth of the view when that is less). `panel`s and the page do
  ## it in the newer looks (`fadingEdges`); a scroller of your own may.
  if maxY <= 0 or r.w <= 0 or r.h <= 0: return
  let d = if depth > 0: min(depth, r.h div 3) else: min(dp(32), r.h div 5)
  if d < 2: return
  # (eased both ways: gone at the very edge, clear a little way in, smooth between)
  proc cover(k, n: int): int =
    let s = 1 - float(k) / float(n)
    int(255 * s * s * (3 - 2 * s))
  let pull = min(1.0, float(y) / float(d))                    # (it grows as the content goes up)
  let push = min(1.0, float(maxY - y) / float(d))
  template band(y0, k: int; strength: float) =
    let a = int(float(cover(k, d)) * strength)
    if a > 0: fill(rect(r.x, y0, r.w, 1), withAlpha(under, a))   # (an alpha of 0: nothing)
  if top and y > 0:
    for k in 0 ..< d: band(r.y + k, k, pull)
  if bottom and y < maxY:
    for k in 0 ..< d: band(r.y + r.h - 1 - k, k, push)

type ScrollHint = object
  frame, shownAt, lastY, lastMax: int

var scrollHints: Table[Id, ScrollHint]

proc scrollHint*(id: Id; r: Rect; y, maxY: int; line = true; edge = true; vert = true) =
  ## On a touch screen, as phones say there is more to see: the thin scroll line flashed when the
  ## page comes up (or grows) with more than shows, shown while it moves, fading a second after;
  ## a hairline with a soft shadow under the top edge once the content has gone up under it
  ## (`edge`). (`overlayBars` pages call it; a scroller of your own may, `line` false when it
  ## draws its own; `vert` false: a sideways one, its line along the foot.)
  var h = scrollHints.getOrDefault(id)
  if h.frame < ui.frameNo - 1 or y != h.lastY or maxY > h.lastMax: h.shownAt = ui.now   # (come up, moved, grown)
  h.frame = ui.frameNo
  h.lastY = y
  h.lastMax = maxY
  scrollHints[id] = h
  if edge and vert and maxY > 0 and y > 0:
    # (the edge content went under: a hairline, a soft shadow below it)
    let c = if onDark(): black else: color(0, 0, 0)
    hline(r.x, r.y, r.w, withAlpha(c, if onDark(): 120 else: 46))
    for k in 1 .. max(2, dp(3)):
      hline(r.x, r.y + k, r.w, withAlpha(c, max(4, (if onDark(): 60 else: 22) - 7 * k)))
  if line and maxY > 0:
    let age = ui.now - h.shownAt
    let a = if age < 1000: 1.0 elif age < 1400: 1 - float(age - 1000) / 400 else: 0.0
    scrollLine(r, y, maxY, a, vert)
    if a > 0: wakeIn(if age < 1000: 1000 - age + 16 else: 33)

proc scrollBarFor*(barId, id: Id; r: Rect; vert: bool; v: var int; hi, page, step: int;
                   enabled = true; overlay = true; paint = true): bool {.discardable.} =
  ## The standard scroll bar at `r` of the scroller `id` (see `scrollTo`),
  ## for a position `v` in pixels (0 .. `hi`): the thumb drags it pixel by
  ## pixel, the arrows (`step`) and a click on the track (`page`) glide. On a touch
  ## screen in the newer looks (`overlayBars`) a thin line in its place, shown while it moves --
  ## the finger moves the content (`overlay` false: the bar, for a view a finger doesn't move).
  ## (0.99.49) `paint` false: only what moves it, `scrollBarPaint` draws it (`viewBar`).
  if overlay and overlayBars():
    if paint: scrollHint(barId + 6, r, v, hi, edge = false, vert = vert)
    return false
  var nv = v
  if scrollbarAt(barId, r, vert, nv, 0, max(0, hi), page, enabled, step, paint):
    if ui.active == barId + 5 or not smoothScrolling:   # the thumb
      scrollStop(id)
      v = nv
    else:
      scrollBy(id, v, nv - v, hi)
    result = true

proc scrollBarPaint*(barId: Id; r: Rect; vert: bool; v, hi, page: int; enabled = true; overlay = true) =
  ## (0.99.49) Draws the bar of `scrollBarFor(..., paint = false)`, `v` where the view is now: over
  ## the view's own face, so the bar is inside its frame.
  if overlay and overlayBars():
    scrollHint(barId + 6, r, v, hi, edge = false, vert = vert)
    return
  barInside = true
  scrollbarFace(barId, r, vert, clamp(v, 0, max(0, hi)), 0, max(0, hi), page, enabled)
  barInside = false

proc viewBar*(r: Rect; vert = true; before = 0; after = 0): Rect =
  ## (0.99.49) Where the scroll bar of the framed view `r` is: at its right end (`vert` false: along
  ## its foot), `before` and `after` left free at its two ends (a header, the other bar). In the newer
  ## looks it is within the frame, and drawn after the face; in 3.1's its own line is the frame.
  let k = if glassLook(): 1 else: 0
  if vert: rect(r.x + r.w - SbW, r.y + before + k, max(1, SbW - k), max(0, r.h - before - after - 2 * k))
  else: rect(r.x + before + k, r.y + r.h - SbW, max(0, r.w - before - after - 2 * k), max(1, SbW - k))

pageBar = proc (view: Rect; v: var int; hi: int): bool {.nimcall.} =
  if fadingEdges() and hi > 0:
    # (the newer looks: the page's foot fades into the window while more of it is below -- its
    # top is under the bars)
    let pv = ui.pageView
    scrollFade(rect(pv.x, pv.y, pv.w - (if overlayBars(): 0 else: SbW), pv.h), v, hi, th.window,
               top = false)
  if overlayBars():
    # (a touch screen in the newer looks: the thin line over the page, shown while it moves)
    scrollHint(Id(0x9a6e5c12'u32), view, v, hi)
    return false
  scrollBarFor(Id(0x9a6e5c11'u32), Id(0x9a6e5c90'u32), view, true, v, hi,
               max(ItemH, view.h - 2 * ItemH), ItemH)
pageBarX = proc (view: Rect; v: var int; hi: int): bool {.nimcall.} =
  scrollBarFor(Id(0x9a6e5c51'u32), Id(0x9a6e5c91'u32), view, false, v, hi,
               max(ItemH, view.w - 2 * ItemH), ItemH)

proc wheelOn(r: Rect; v: var int; lo, hi, step: int; enabled: bool): bool =
  ## The wheel over `r` moves `v` by `step` a notch.
  if enabled and canInput() and mouseIn(r) and wheeled() and not ui.wheelUsed:
    ui.wheelUsed = true
    let nv = clamp(v - ui.wheel * step, lo, max(lo, hi))
    if nv != v:
      v = nv
      result = true

proc scrollArea*(key: string; area: Rect; contentLen: int; v: var int; sideways = false;
                 hint = true): bool {.discardable.} =
  ## A place of your own that scrolls (0.99.9): what is drawn in `area` is `contentLen` long --
  ## down, or across (`sideways`) --, `v` how far it is scrolled (0 to what does not show): the
  ## wheel, a finger's drag and its fling, gliding as the kit's lists do; on a touch screen the
  ## thin scroll line while it moves (`hint`). Draw it `v` up (or to the left) in `area`'s clip.
  ## `key` names it among the window's scrollers. True when `v` moved.
  let id = idOfLabel("scrollArea:", key)
  let hi = max(0, contentLen - (if sideways: area.w else: area.h))
  v = clamp(v, 0, hi)
  let was = v
  if canInput():
    scrollWheel(id, v, hi, area, 3 * ItemH, sideways)
    scrollPan(id, v, hi, area, sideways)
  scrollTick(id, v, hi)
  result = v != was
  if hint and hi > 0: scrollHint(id, area, v, hi, edge = not sideways, vert = not sideways)

proc vscroll*(v: var int; lo, hi: int; page = 1; h = 0;
              enabled = true): bool {.discardable.} =
  ## A vertical scroll bar bound to `v` in `lo..hi`; `page` is how far a
  ## click on the track moves it. The wheel over it moves it too.
  let r = place(SbW, if h > 0: h else: 100)
  let id = idOf(v, "vs")
  result = wheelOn(r, v, lo, hi, max(1, page div 3), enabled)
  if scrollbarAt(id, r, true, v, lo, hi, page, enabled): result = true
  ui.lastId = id
  ui.lastRect = r

proc hscroll*(v: var int; lo, hi: int; page = 1; w = 0;
              enabled = true): bool {.discardable.} =
  ## A horizontal scroll bar bound to `v` in `lo..hi` (`w` 0: as wide as
  ## the room). The wheel over it moves it too.
  let r = place(if w > 0: w else: 0, SbW, fill = w <= 0)
  let id = idOf(v, "hs")
  result = wheelOn(r, v, lo, hi, max(1, page div 3), enabled)
  if scrollbarAt(id, r, false, v, lo, hi, page, enabled): result = true
  ui.lastId = id
  ui.lastRect = r

# ---- edit ---------------------------------------------------------------------

proc runeBefore(s: string; i: int): int =
  var j = i - 1
  while j > 0 and (s[j].uint8 and 0xC0) == 0x80: dec j
  max(0, j)

proc runeAfter(s: string; i: int): int =
  if i >= s.len: return s.len
  var j = i + 1
  while j < s.len and (s[j].uint8 and 0xC0) == 0x80: inc j
  j

proc lineEnd(s: string; i: int): int =
  result = i
  while result < s.len and s[result] != '\n': inc result

proc cpAt(s: string; i: int): int =
  ## (the character starting at byte `i`; -1 past the end)
  if i >= s.len: -1 else: int(unicode.runeAt(s, i))

proc extends(cp: int): bool {.inline.} =
  ## (a character that belongs to the one before it: a mark -- an Arabic
  ## vowel, an accent --, a joiner or non-joiner; 0.99.36: an emoji's skin
  ## tone, a flag's tags)
  cp >= 0x300 and (isMark(cp) or cp == 0x200C or cp == 0x200D or cp in 0x1F3FB .. 0x1F3FF or
                   cp in 0xE0020 .. 0xE007F or syllableSign(cp))

proc pictographic(cp: int): bool {.inline.} =
  ## (an emoji's own character: what a joiner after it joins to the next)
  cp in 0x1F000 .. 0x1FAFF or cp in 0x2600 .. 0x27BF or cp in 0x2300 .. 0x23FF or
    cp in 0x2B00 .. 0x2BFF or cp in [0xA9, 0xAE, 0x203C, 0x2049, 0x2122]

proc regional(cp: int): bool {.inline.} = cp in 0x1F1E6 .. 0x1F1FF   # (a flag's half)

proc boundBefore(s: string; i: int): bool =
  ## (0.99.48: the consonant at `i` is bound to what is before it by a virama -- Hindi's ksha, drawn as
  ## one: no caret between them; a joiner after the virama too)
  if i <= 0 or i >= s.len: return false
  var k = runeBefore(s, i)
  let joiner = cpAt(s, k) == 0x200D and k > 0
  if joiner: k = runeBefore(s, k)
  # (0.99.54: Sinhala's sign binds only with a joiner after it)
  (joinsNext(cpAt(s, k)) or joiner and cpAt(s, k) == 0x0DCA) and scriptOf(cpAt(s, i)).syllabic and not syllableSign(cpAt(s, i))

proc clusterAfter*(s: string; i: int): int =
  ## The caret's next stop after byte `i`: a letter and the marks on it are one step (the caret
  ## never stands between them); 0.99.36: an emoji whole -- people joined by joiners
  ## ("👨‍👩‍👧"), a skin tone, a flag's two halves.
  let first = cpAt(s, i)
  var pict = pictographic(first)
  var halves = if regional(first): 1 else: 0
  result = runeAfter(s, i)
  while result < s.len:
    let cp = cpAt(s, result)
    if extends(cp):
      result = runeAfter(s, result)
      if boundBefore(s, result): result = runeAfter(s, result)
      # (an emoji, a joiner, an emoji: one picture)
      if cp == 0x200D and pict and result < s.len and pictographic(cpAt(s, result)):
        result = runeAfter(s, result)
    elif halves == 1 and regional(cp):
      result = runeAfter(s, result)
      halves = 2
    else: break

proc clusterBefore*(s: string; i: int): int =
  ## The caret's stop before byte `i` (see `clusterAfter`).
  result = runeBefore(s, i)
  while result > 0 and (extends(cpAt(s, result)) or boundBefore(s, result)): result = runeBefore(s, result)
  # (0.99.36: an emoji's sequence, a flag: its clusters counted from where one surely starts --
  # a plain letter --, a little before)
  if result > 0 and (pictographic(cpAt(s, result)) or regional(cpAt(s, result))):
    var p = result
    while p > 0 and result - p < 256 and not (s[p - 1].uint8 < 0x80): dec p
    if p > 0 and s[p - 1].uint8 < 0x80: dec p     # (the plain letter: a cluster's start)
    var start = p
    var k = p
    while k < i:
      start = k
      k = clusterAfter(s, k)
    result = start

proc wordChar(c: char): bool = c.isAlphaNumeric or c == '_' or c.uint8 >= 0x80

proc wordLeft(s: string; i: int): int =
  result = i
  while result > 0 and not wordChar(s[result - 1]): dec result
  while result > 0 and wordChar(s[result - 1]): dec result

proc wordRight(s: string; i: int): int =
  result = i
  while result < s.len and wordChar(s[result]): inc result
  while result < s.len and not wordChar(s[result]) and s[result] != '\n':
    inc result

proc wordEnd(s: string; i: int): int =
  ## (a Mac's Option+Right: past the spaces, to the end of the word -- Windows' Ctrl+Right stops
  ## at the next one's start, 0.95)
  result = i
  while result < s.len and not wordChar(s[result]) and s[result] != '\n': inc result
  while result < s.len and wordChar(s[result]): inc result

proc shownInto(t: var string; s: string; a, b: int; pass: bool) =
  ## Shown line `a ..< b` into `t` (its room kept from frame to frame: a
  ## frame takes no memory for it).
  if not pass:
    t.setLen(b - a)
    if b > a: copyMem(addr t[0], unsafeAddr s[a], b - a)
    return
  t.setLen(0)
  var i = a
  while i < b:
    t.add '*'
    i = runeAfter(s, i)

var shownBuf, lineBuf: string   # (the text being shown, measured or drawn)

template shown(s: string; a, b: int; pass: bool): string =
  ## What `s[a ..< b]` shows (stars for a password), in a buffer used again
  ## (taken as it is, at once: the next `shown` changes it).
  shownInto(shownBuf, s, a, b, pass)
  shownBuf

proc partW(s: string; a, i: int): int

proc indexAt(s: string; a, b, x: int; pass: bool): int =
  ## The character boundary in `s[a..<b]` nearest to `x` pixels.
  # (0.99.62: by the width of the line up to a letter, as the caret is drawn. The letters' own widths, each in whole
  # pixels, added up to more than the line's -- a click at the fiftieth letter put the caret some letters before the
  # mouse -- and an Arabic letter alone is not as wide as in its word)
  template upTo(i: int): int = (if pass: textWidth(shown(s, a, i, true)) else: partW(s, a, i))
  var lo = a
  var hi = b
  var wl = 0
  if x <= 0 or a >= b: return a
  var wh = upTo(b)
  while true:
    let next = min(hi, if pass: runeAfter(s, lo) else: clusterAfter(s, lo))
    if next >= hi: break
    var m = lo + (hi - lo) div 2
    while m > lo and (s[m].uint8 and 0xC0) == 0x80: dec m
    if not pass and m > lo: m = clusterBefore(s, runeAfter(s, m))
    if m <= lo: m = next
    let w = upTo(m)
    if w <= x:
      lo = m
      wl = w
    else:
      hi = m
      wh = w
  if x < wl + (wh - wl) div 2: lo else: hi

type VLine = tuple[a, b: int; soft: bool]
  ## A line as shown in a multi-line text box: bytes `a ..< b` of the
  ## text; `soft` when it was wrapped (the next one goes on at `b`).

var wrapCache = initLru[Id, tuple[text: string; w: int; look: Hash; lines: seq[VLine]]](64)
  ## (the text kept as it was wrapped: a change is found by comparing, and
  ## only the lines of the text it touched are wrapped again; the 64 boxes
  ## used most recently)

proc wrapInto(s: string; w: int; first, last: int; res: var seq[VLine]; styled = false;
              st = TextStyle()) =
  ## The lines as shown (`visualLines`) of the text's lines from the one
  ## starting at byte `first` to the one holding byte `last`, added to `res`.
  ## (`styled`, 0.99.40: measured in style `st`, `wrappedLines`'s)
  template textWidth(x: string): int =
    (if styled: gfx.textWidth(x, st) else: gfx.textWidth(x))
  # (each character measured once: its width alone is what wrapping adds up)
  var asciiW: array[128, int32]           # width + 1; 0: not measured yet
  var otherW: Table[int, int32]
  var a = first
  while true:
    let e = lineEnd(s, a)
    if w <= 0:
      res.add (a, e, false)
    else:
      var segA = a
      var i = a
      var x = 0
      var lastBreak = -1
      while i < e:
        let j = runeAfter(s, i)
        var cw: int
        if j == i + 1 and ord(s[i]) < 128:
          let k = ord(s[i])
          if asciiW[k] == 0: asciiW[k] = int32(textWidth(s[i ..< j])) + 1
          cw = int(asciiW[k]) - 1
        elif j - i <= 4:
          var key = 0
          for p in i ..< j: key = (key shl 8) or ord(s[p])
          otherW.withValue(key, v):
            cw = int(v[])
          do:
            cw = textWidth(s[i ..< j])
            otherW[key] = int32(cw)
        else:
          cw = textWidth(s[i ..< j])
        if x + cw > w and i > segA and s[i] != ' ':
          let cut = if lastBreak > segA: lastBreak else: i
          res.add (segA, cut, true)
          segA = cut
          i = cut
          x = 0
          lastBreak = -1
        else:
          x += cw
          if s[i] == ' ': lastBreak = j
          i = j
      res.add (segA, e, false)
    if e >= s.len or e >= last: break
    a = e + 1

proc visualLines(s: string; w: int): seq[VLine] =
  ## The lines of `s` as shown: one per line of the text, or (`w` > 0)
  ## word-wrapped to `w` pixels -- after a space where there is one, else
  ## where the line is full.
  wrapInto(s, w, 0, s.len, result)

proc wrapLook(): Hash =
  ## (what the characters' widths depend on: the font, its size, the scale)
  !$(hashF(textSize()) !& ord(uiFont()) !& pxScale !& ord(hdText()) !& FontH !& hash(fontsSerial()) !& int(textStyleNow().font) !&
     textWidth("Wide words wrap: 0123456789, mm ii"))

proc wrappedLines*(s: string; maxW: int; st = TextStyle(); most = 0): seq[string] =
  ## (0.99.40, Kaff) `s`'s lines as a multi-line text box wraps them (`edit`, `editAt(multi = true,
  ## wrap = true)`): each of its own lines, long ones broken after a space where there is one,
  ## else where the line is full -- at `maxW` pixels (`editTextWidth(w)` for a box `w` wide: then
  ## the very lines the box shows), in style `st`; `most` of them at most (0: all). Their height:
  ## `lines.len * FontH` in the UI's text; a box's: `editHeight`.
  var v: seq[VLine]
  wrapInto(s, max(1, maxW), 0, s.len, v, true, st)
  for l in v:
    if most > 0 and result.len >= most: break
    result.add s[l.a ..< l.b]

proc editTextWidth*(w: int): int =
  ## (0.99.40) The width a multi-line text box `w` pixels wide wraps its text at -- its scroll bar's
  ## room, its frame and its margins off: `wrappedLines(s, editTextWidth(w))` are its lines.
  let cp = if glassLook(): textInset(rect(0, 0, w, 4 * EditH)) - 3 else: 0
  max(FontH, w - SbW - 8 - 2 * cp)

var editHeights = initLru[(Hash, int, Hash), tuple[s: string; h: int]](64)

proc editHeight*(s: string; w: int; wrap = true): int =
  ## (0.99.40, Kaff) How tall a multi-line text box `w` pixels wide is to show all of `s` with no
  ## scrolling: its lines as it wraps them (`wrap`; else one a line of the text) and its frame. A
  ## note's box sized to its note. Kept while the text, the width and the font stay.
  let key = (hash(s), w * 2 + ord(wrap), wrapLook())
  let kept = editHeights.lookup(key)
  if kept != nil and kept.s == s: return kept.h
  var n = 1
  if wrap:
    var v: seq[VLine]
    wrapInto(s, editTextWidth(w), 0, s.len, v)
    n = max(1, v.len)
  else: n = s.count('\n') + 1
  let e = editHeights.slot(key)
  e.s = s
  e.h = n * FontH + 4
  e.h

proc samePrefix(a, b: string): int =
  ## How many bytes `a` and `b` start with alike.
  let m = min(a.len, b.len)
  const Chunk = 256
  while result + Chunk <= m and equalMem(unsafeAddr a[result], unsafeAddr b[result], Chunk):
    result += Chunk
  while result < m and a[result] == b[result]: inc result

proc sameSuffix(a, b: string; most: int): int =
  ## How many bytes `a` and `b` end with alike (`most` at most).
  const Chunk = 256
  while result + Chunk <= most and
        equalMem(unsafeAddr a[a.len - result - Chunk], unsafeAddr b[b.len - result - Chunk], Chunk):
    result += Chunk
  while result < most and a[a.len - 1 - result] == b[b.len - 1 - result]: inc result

proc linesOf(id: Id; s: string; w: int): seq[VLine] =
  ## `visualLines`, remembered while the text, the width and the font stay;
  ## when the text changed, only the lines of it the change touched are
  ## wrapped again (typing in a long text costs what its line costs).
  let look = wrapLook()
  let c = wrapCache.lookup(id)
  if c != nil:
    if c.w == w and c.look == look:
      if c.text == s: return c.lines
      let o = c.text.len
      let n = s.len
      let p = samePrefix(c.text, s)
      let q = sameSuffix(c.text, s, min(o, n) - p)
      # the text's lines from the one the change starts in to the one it
      # ends in are wrapped again; those before stay, those after move
      var hs = p
      while hs > 0 and s[hs - 1] != '\n': dec hs
      let heOld = lineEnd(c.text, o - q)
      let heNew = lineEnd(s, n - q)
      template firstFrom(lo0: int; past: untyped): int =
        # (the first shown line starting past where it is said: they are in order)
        var lo = lo0
        var hi = c.lines.len
        while lo < hi:
          let m = (lo + hi) shr 1
          let a {.inject.} = c.lines[m].a
          if past: hi = m else: lo = m + 1
        lo
      let k0 = firstFrom(0, a >= hs)
      let k1 = firstFrom(k0, a > heOld)
      var lines = newSeqOfCap[VLine](c.lines.len + 8)
      for k in 0 ..< k0: lines.add c.lines[k]
      wrapInto(s, w, hs, heNew, lines)
      let d = n - o
      for k in k1 ..< c.lines.len:
        lines.add (c.lines[k].a + d, c.lines[k].b + d, c.lines[k].soft)
      c.text = s
      c.lines = lines
      return lines
  result = visualLines(s, w)
  discard wrapCache.put(id, (s, w, look, result))

var editLines: seq[VLine]   # (the lines of the text box being drawn)

proc runeLenOf(s: string; b: int): int =
  ## The characters (not bytes) in `s[0 ..< b]`.
  var i = 0
  while i < b:
    i += max(1, runeLenAt(s, i))
    inc result

proc typedText(t: string; multi: bool; allowed: set[char]): string =
  ## What of `t` goes into a text box: no CR, no new line in a one-line
  ## box, only the `allowed` characters (when any are given).
  for c in plainLetters(t):
    if c == '\r': continue
    if c == '\n' and not multi: continue
    if allowed != {} and c notin allowed: continue
    result.add c

proc shownLines(dst: var seq[VLine]; id: Id; s: string; w: int; multi: bool) =
  ## The lines a text box shows, into `dst` (its room kept from frame to
  ## frame: a frame takes no memory for them).
  if not multi:
    dst.setLen(1)
    dst[0] = (0, s.len, false)
    return
  let look = wrapLook()
  var hit = false
  let c = wrapCache.lookup(id)
  if c != nil:
    if c.w == w and c.look == look and c.text == s:
      dst.setLen(c.lines.len)
      for i in 0 ..< c.lines.len: dst[i] = c.lines[i]
      hit = true
  if not hit:
    let l = linesOf(id, s, w)
    dst.setLen(l.len)
    for i in 0 ..< l.len: dst[i] = l[i]

proc lineOf(vl: seq[VLine]; i: int): int =
  ## The shown line the caret at byte `i` is on.
  var lo = 0
  var hi = vl.high
  while lo < hi:
    let m = (lo + hi + 1) shr 1
    if vl[m].a <= i: lo = m else: hi = m - 1
  lo

proc onLine(s: string; vl: seq[VLine]; k, x: int; pass: bool): int =
  ## The character boundary nearest to `x` on shown line `k` (a wrapped
  ## line ends before its last character: its end starts the next one).
  result = indexAt(s, vl[k].a, vl[k].b, x, pass)
  if vl[k].soft and result >= vl[k].b and vl[k].b > vl[k].a: result = runeBefore(s, vl[k].b)

type
  DirRun = tuple[a, b, x, w: int; rtl: bool]
    ## (a piece of a shown line in one direction: bytes `a ..< b` of the
    ## text, `x` pixels from the line's left, `w` wide)
  LineGeo = tuple[rtl: bool; w, left: int; runs: seq[DirRun]]
    ## (`runs`: a line that mixes directions -- Arabic with Latin words or
    ## numbers in it -- in its pieces as shown; empty for one direction)

var partBuf: string     # (0.99.15: `partW`'s, kept -- a text box drew three new strings a frame)

proc partW(s: string; a, i: int): int =
  ## Width of bytes `a ..< i`, the letter before `i` joined as it is in the
  ## whole word (a zero width joiner after it).
  if i <= a: return 0
  partBuf.setLen(0)
  for j in a ..< i: partBuf.add s[j]
  if joinsAt(s, i): partBuf.add "\u200D"
  textWidth(partBuf)

proc lineRtl(t: string; pass: bool): bool =
  ## (a shown line of a text box reads right to left: drawn so; in a
  ## right-to-left interface a line with no letters -- an empty one -- too)
  not pass and (shownRtl(t) or (ui.rtl and strongDir(t) < 0))

proc lineGeo(s: string; a, b: int; pass: bool; tx, avail: int; runs = true): LineGeo =
  ## How shown line `a ..< b` sits in a text box whose text starts at `tx`:
  ## a right-to-left one (Arabic) at the right edge when it fits. `runs`:
  ## its pieces in each direction too (for its caret and selection).
  shownInto(lineBuf, s, a, b, pass)
  template t: untyped = lineBuf
  result.rtl = lineRtl(t, pass)
  result.w = textWidth(t)
  result.left = if result.rtl and result.w < avail: tx + avail - result.w else: tx
  if pass or not runs or t.len == 0: return
  var high = false
  for c in t:
    if c.uint8 >= 0xD6: high = true            # (U+0580 on: Hebrew, Arabic and the rest)
  if not high and not result.rtl: return
  let info = bidiInfo(t, ord(result.rtl))
  var lv: seq[int8]
  var i = 0
  var ri = 0
  while i < t.len and ri < info.levels.len:
    let l = info.levels[ri]
    var j = i
    while j < t.len and ri < info.levels.len and info.levels[ri] == l:
      j = runeAfter(t, j)
      inc ri
    result.runs.add (a: a + i, b: a + j, x: 0, w: partW(t, i, j), rtl: (l and 1) == 1)
    lv.add l
    i = j
  if result.runs.len == 1 and result.runs[0].rtl == result.rtl:
    result.runs.setLen(0)                      # (one direction: as plain text)
    return
  var x = 0
  for o in visualOrderOf(lv):
    result.runs[o].x = x
    x += result.runs[o].w

proc vxOf(s: string; a, i: int; pass: bool; g: LineGeo): int =
  ## Where the caret at byte `i` of the line starting at `a` is, from the
  ## line's left end (from its right end the text goes on, right to left).
  ## In a line of both directions: just after the character before it --
  ## where the next one typed goes --, the line's start before its first.
  if g.runs.len > 0:
    var k = 0
    if i > g.runs[0].a:
      while k < g.runs.high and g.runs[k].b < i: inc k
    let r = g.runs[k]
    let w = partW(s, r.a, clamp(i, r.a, r.b))
    return if r.rtl: r.x + r.w - w else: r.x + w
  let w = if pass: textWidth(shown(s, a, i, pass)) else: partW(s, a, i)
  if g.rtl: g.w - w else: w

proc hitOf(s: string; vl: seq[VLine]; k, vx: int; pass: bool; g: LineGeo): int =
  ## The character boundary of shown line `k` nearest to `vx` from its left end.
  if g.runs.len == 0:
    return onLine(s, vl, k, (if g.rtl: g.w - vx else: vx), pass)
  var bestD = high(int)
  for r in g.runs:
    var o = r.a
    while true:
      let w = partW(s, r.a, o)
      let d = abs((if r.rtl: r.x + r.w - w else: r.x + w) - vx)
      if d < bestD:
        bestD = d
        result = o
      if o >= r.b: break
      o = min(r.b, clusterAfter(s, o))
  if vl[k].soft and result >= vl[k].b and vl[k].b > vl[k].a: result = runeBefore(s, vl[k].b)

var menuBeside: tuple[id: Id; r: Rect; rows: int]
  ## (0.99.46: the open menu that keeps off what it is for: `openPopupMenuBeside`)

proc openPopupMenuBeside*(key: string; r: Rect; rows = 3)
# (the menus come later in this file; a text box has one)
proc openPopupMenu*(key: string; x, y: int)
  ## Opens the menu `key` with its top left at `x`, `y` (under a button
  ## that drops it down); draw it with `popupMenu(key)`.
proc beginPopupMenuFor*(key: string): bool
  ## The menu `key` opened with `openPopupMenu` (see `popupMenu`): true while
  ## it is open.
proc menuItem*(label: string; shortcut = ""; checked = false; enabled = true;
               hint = ""; isDefault = false): bool
  ## An item of the open menu; true when chosen.
proc menuSeparator*()
  ## A line between groups of menu items.
proc endMenu*()
  ## Ends an open menu (`beginMenu`, `beginSubmenu`, `beginContextMenu`,
  ## `beginPopupMenuFor`): draws its frame; Up, Down, Home, End, Esc.

var tapFocus: Id
  ## A text box a finger landed on: it takes the focus (and the on-screen
  ## keyboard comes up) when the finger is lifted without scrolling.

var wordSel: tuple[id: Id; a, b: int]
  ## (a double click's word, the button still held: the selection grows by whole words)

var fingerSel: Id
  ## (the text box whose selection a finger made -- a double tap, a word held, a handle dragged,
  ## Select All from its menu: its handles shown; the keys' or the mouse's has none)

var selGrip: tuple[id: Id; fixed, dy: int]
  ## (a finger dragging an end of a text box's selection by its handle: the box, the end that
  ## stays, and how far below the line the finger holds it)

var
  editsDrawn: int                         # (0.99.38: text boxes drawn so far -- `entered` asks the last's)
  enterAt: tuple[n, frame: int]           # (... the one Enter was pressed in, and when)

# (0.99.62) Where each text box drawn this frame has its letters: for `editLetterAt` and `editLetterPlace`.
type EditPlace = object
  id: Id
  inner: Rect
  tx, ty, sx, sy, wrapW: int
  multi, pass: bool
  st: TextStyle
  fh, fa: int                             # (its lines' height and where they stand)

var
  editPlaces: seq[EditPlace]
  editPlacesAt = -1
  editShown: Id                           # (a selection chosen from outside: into view)

proc entered*(): bool =
  ## (0.99.38) Enter was pressed this frame in the one-line text box drawn last -- `edit`,
  ## `searchBox`, a combo box's, a form's: its submit, asked right after it (Jamra's search read
  ## the key itself with `keyHit`, or put a default button beside it). The key is left for a
  ## default button.
  ##
  ## .. code-block:: nim
  ##   searchBox(query)
  ##   if entered(): runSearch(query)
  enterAt.frame == ui.frameNo and enterAt.n == editsDrawn

proc heldOf(s: string): uint64 =
  ## (a text box's text as it left it: its length in the high half, its letters hashed in the
  ## low -- of a long one its first and last 4 KB, a frame's look at it cheap)
  result = 0xcbf29ce484222325'u64 xor uint64(s.len)
  template take(i: int) = result = (result xor uint64(ord(s[i]))) * 0x100000001B3'u64
  if s.len <= 8192:
    for i in 0 ..< s.len: take(i)
  else:
    for i in 0 ..< 4096: take(i)
    for i in s.len - 4096 ..< s.len: take(i)
  result = (result and 0xFFFFFFFF'u64) or (uint64(min(s.len, 0x7FFFFFFF)) shl 32) or 1

var boldMenus* = true
  ## Menus in bold, as Windows 3.1's System font drew them. (0.99.45) In 3.1's look only: the
  ## newer looks' menus are in the text's own weight, as today's systems draw theirs.

proc squiggle*(x, y, w: int; c: Color; clip: Rect) =
  ## A misspelled word's wavy line, `w` pixels wide from `x`, its top at `y`, inside `clip`; the
  ## waves keep their places on the screen, so pieces of a word join up. (Before 0.99.48:
  ## `retroui/richedit`'s.)
  if w <= 0: return
  let s = max(2, dp(2))
  let r = intersect(rect(x, y, w, s + 1), clip)
  if r.w <= 0 or r.h <= 0: return
  pushClip(r)
  var px = (x div s) * s
  var up = ((px div s) and 1) == 0
  while px < x + w:
    line(px, (if up: y + s else: y), px + s, (if up: y else: y + s), c)
    px += s
    up = not up
  popClip()

proc spellRed*(): Color =
  ## The red of a misspelled word's line, on the fields' color now.
  if lumaOfColor(th.field) < 128: color(255, 96, 96) else: color(255, 0, 0)

proc setSpellBoxes*(on = true) =
  ## (0.99.48) Every text box of several lines checks its spelling, as a browser's do -- not only
  ## those given `spell = true`. The checker: `import retroui/spell`.
  spellBoxes = on

var
  lineMarks: Table[uint64, seq[tuple[a, b: int]]]    # (a shown line's misspelled words, by its text)
  boxSpell: tuple[id: Id; a, b: int; word: string; sugs: seq[string]]
    # (the misspelled word the box's menu is for)

when not defined(release):
  var spellTold = false

proc plainLine(s: string; a, b: int): bool =
  ## (no letter of a right-to-left script in it)
  for i in a ..< b:
    if s[i].uint8 >= 0xD6: return false
  true

proc marksOf(s: string; a, b: int): ptr seq[tuple[a, b: int]] =
  ## The misspelled words of bytes `a ..< b` of `s` (places from `a`), kept by the text itself.
  var h = 0xcbf29ce484222325'u64 xor uint64(speller.generation())
  for i in a ..< b: h = (h xor uint64(ord(s[i]))) * 0x100000001B3'u64
  if h notin lineMarks:
    if lineMarks.len > 4000: lineMarks.clear()
    var m: seq[tuple[a, b: int]]
    speller.marks(s.toOpenArray(a, b - 1), m)
    lineMarks[h] = m
  addr lineMarks[h]

proc editAt*(id: Id; s: var string; r: Rect; multi, pass, enabled: bool;
             allowed: set[char] = {}; right = false; frameless = false;
             wrap = false; readOnly = false; invalid = false; spell = false): bool =
  ## A text box at `r` (for widgets made of one: spin, number fields...).
  ## `allowed` limits the characters typed, `right` aligns the text right,
  ## `frameless` leaves out the border and the field's face (the widget
  ## around draws them -- or the app's own box shows under the text: 0.99.9),
  ## `wrap` (several lines) wraps long lines at the words, `readOnly`: the
  ## text is selected, copied and scrolled through, not changed.
  ## `invalid`: what is typed is not right yet (a date that is none): the
  ## box is red until it is. `spell` (0.99.48): its misspelled words underlined in red, corrections
  ## in its menu (`import retroui/spell`).
  ## Its menu (a right click, a long press): Cut, Copy, Paste, Delete,
  ## Select all. In a right-to-left interface its text keeps its own
  ## direction (a line of Arabic at the right, of Latin at the left, an
  ## empty box's caret at the right), not mirrored with the frame.
  inc editsDrawn                         # (0.99.38: `entered`)
  # (the keyboard asked for it -- `textKeyboard` --, taken by this box alone)
  let kb = ui.nextKeyboard
  ui.nextKeyboard.set = false
  var st: WState
  swap(st, state(id))         # (taken out and put back: no copy of its text)
  # (0.99.47: one without a frame -- a composer's -- has its scroll bar, and the room for it, only when
  # its text is taller: in a box one line high it was two arrows on each other)
  var barW = if multi: SbW else: 0
  let spellOn = (spell or (spellBoxes and multi)) and enabled and not pass and not readOnly and
                speller.marks != nil
  when not defined(release):
    if spell and speller.marks == nil and not spellTold:
      spellTold = true
      stderr.writeLine "retroui: spell = true, but no checker: add `import retroui/spell`"
  if multi and frameless and s.len < 8192:
    shownLines(editLines, id, s, if wrap and not pass: max(FontH, r.w - 8) else: 0, multi)
    if editLines.len * FontH <= r.h - 4: barW = 0
  let area = rect(r.x, r.y, r.w - (if barW > 0 and overlayBars(): 0 else: barW), r.h)
  # (a line in a phone look's capsule: its text as far in from the ends as from the top, 0.93)
  let cp = if frameless or (multi and not glassLook()): 0 else: textInset(area) - 3
  let inner = if cp > 0: rect(area.x + 1 + cp, area.y + 1, area.w - 2 - 2 * cp, area.h - 2)
              else: inset(area, 1)
  var tx = inner.x + 2
  if right and not multi:
    tx += max(0, inner.w - 6 - textWidth(shown(s, 0, s.len, pass)))
  let visLines = max(1, (inner.h - 2) div FontH)
  let ty = if multi: inner.y + 1 else: inner.y + (inner.h - FontH) div 2
  var changed = false
  var moved = editShown == id
  if moved:
    # (chosen from outside, `selectInEdit`: at whole letters)
    editShown = Id(0)
    for c in [addr st.caret, addr st.anchor]:
      c[] = clamp(c[], 0, s.len)
      while c[] > 0 and c[] < s.len and (s[c[]].uint8 and 0xC0) == 0x80: dec c[]
  # the lines as shown (wrapped, or one per line of the text)
  let wrapW = if multi and wrap and not pass: max(FontH, inner.w - 6) else: 0
  shownLines(editLines, id, s, wrapW, multi)
  template vl: untyped = editLines
  if wrapW > 0: st.scrollX = 0
  # The scroll bar of a multi-line edit comes first: it is on top. (Its
  # lines scroll by the pixel: `st.scrollY`.)
  let viewH = inner.h - 2
  let maxOff = if multi: max(0, vl.len * FontH - viewH) else: 0
  if multi:
    var sy = clamp(st.scrollY, 0, maxOff)
    if barW > 0:
      scrollBarFor(id + 9, id, viewBar(r), true, sy, maxOff, max(FontH, viewH - FontH), FontH, enabled,
                   paint = not glassLook())
    if enabled:
      scrollWheel(id, sy, maxOff, r, 3 * FontH)
      scrollPan(id, sy, maxOff, r)
    st.scrollY = sy
  if ui.textFocusWanted and enabled and canInput() and
     (not ui.textFocusInDialog or layer() >= LayerDialog):
    ui.textFocusWanted = false
    ui.textFocusId = id
    ui.focus = id
  let focusBefore = ui.focus
  # (0.99.44, Ramsa TV's 9: its text set from outside while it has the keys -- a word tapped in
  # the searches made lately --: the box takes it, the caret at its end, and what the keyboard
  # was still composing is dropped, not settled over it as the keys go)
  if ui.focus == id and st.held != 0 and st.held != heldOf(s):
    # (0.99.59: an emptied one too: the keyboard had taken its last word up again, and went on from it)
    if ui.composing.len > 0 or s.len == 0: keyboardForget()
    # (a text of another length: the caret at its end; the same length -- the app's own change of
    # case, a letter put right --: where it was)
    if int(st.held shr 32) != s.len or st.caret > s.len:
      st.caret = s.len
      st.anchor = s.len
  # (0.99.40, Kaff: focused, drawn inert -- a page sliding in --: what is typed waits for it)
  if ui.focus == id and enabled and ui.inertDepth > 0: focusedInert = true
  beginKeepSides(area)           # (the text as it reads, the mouse with it)
  # (a finger's selection: a handle at each end, on the line's foot, dragged to move that end
  # -- before the box's own press, which would put the caret there)
  template lineFoot(i: int): Point =
    let hl = if multi: lineOf(vl, i) else: 0
    let hg = lineGeo(s, vl[hl].a, vl[hl].b, pass, tx, inner.w - 6)
    point(hg.left - st.scrollX + vxOf(s, vl[hl].a, i, pass, hg),
          (if multi: ty + hl * FontH - st.scrollY else: ty) + FontH)
  template indexAt(px, py: int): int =
    let hl = if multi: clamp((st.scrollY + py - ty) div FontH, 0, vl.high) else: 0
    let hg = lineGeo(s, vl[hl].a, vl[hl].b, pass, tx, inner.w - 6)
    hitOf(s, vl, hl, px - (hg.left - st.scrollX), pass, hg)
  let gripR = dp(5)                 # (a handle's dot: above the start, below the end)
  template gripsOf(): untyped =
    var gs: array[2, tuple[at: Point; r: Rect; seen: bool]]
    let seenArea = intersect(inset(inner, 1), clipRect())
    for e, i in [min(st.caret, st.anchor), max(st.caret, st.anchor)]:
      let p = lineFoot(i)
      let t = dp(40)
      let dotY = if e == 0: p.y - FontH - gripR else: p.y + gripR
      gs[e] = (p, rect(p.x - t div 2, dotY - t div 2, t, t),
               p.x >= seenArea.x - 1 and p.x <= seenArea.x + seenArea.w + 1 and
               p.y - 1 >= seenArea.y and p.y - FontH <= seenArea.y + seenArea.h)
    gs
  template gripsWanted(): bool =
    enabled and not pass and ui.touch and fingerSel == id and ui.focus == id and st.caret != st.anchor
  if gripsWanted() and canInput():
    let grips = gripsOf()
    for e in 0 .. 1:
      if grips[e].seen and takePressIn(grips[e].r):
        selGrip = (id, (if e == 0: max(st.caret, st.anchor) else: min(st.caret, st.anchor)),
                   ui.my - (grips[e].at.y - FontH div 2))
        ui.active = id + 13
  if selGrip.id == id and ui.active == id + 13:
    ui.dragsActive = true                 # (the finger moves the end, not the page)
    if ui.mouseDown:
      let i = indexAt(ui.mx, ui.my - selGrip.dy)
      if i != selGrip.fixed and (i != st.caret or st.anchor != selGrip.fixed):
        st.anchor = selGrip.fixed
        st.caret = i
        moved = true
        ui.redraw = true
      if not mouseIn(inner): wakeIn(50)   # (held past the edge: it scrolls on)
    else:
      ui.active = 0
      selGrip.id = 0
  var hit = interact(id, area, enabled = enabled)
  if gripsWanted() and canInput():
    # (0.99.3: the handles on top of the box -- a press on one is its, not the box's)
    let grips = gripsOf()
    for e in 0 .. 1:
      if grips[e].seen: hitOnTop(0, grips[e].r)
  if hit.focused: focusFrame(r)
  if hit.hover and canHover(): ui.cursor = curIbeam
  if accessOn and enabled and not readOnly and accessValueFor(id):
    # (a screen reader put text in it)
    let t = typedText(accessSet.text, multi, allowed)
    if t != s:
      s = t
      changed = true
    st.caret = s.len
    st.anchor = s.len
  var tapAt = false
  if finger() and enabled:
    # a finger that lands on a text box may be scrolling the page: the box
    # takes the focus (and the keyboard comes up) only when it is lifted
    # there without moving away
    if ui.pressed and ui.active == id and focusBefore != id:
      ui.focus = focusBefore
      hit.focused = false
      tapFocus = id
    elif hit.clicked and tapFocus == id:
      ui.focus = id
      hit.focused = true
      tapAt = true
      ui.redraw = true
    if not ui.mouseDown and not hit.clicked and tapFocus == id: tapFocus = 0
  # (0.99.57: a finger moves the lines of a box that has more than it shows, whether the keys are in it or not --
  # the caret goes where it taps, a word is taken by a second tap or a long press)
  let fingerPans = finger() and multi and maxOff > 0 and ui.clicks < 2 and wordSel.id != id
  if fingerPans and hit.focused and focusBefore == id and hit.clicked: tapAt = true
  st.caret = clamp(st.caret, 0, s.len)
  st.anchor = clamp(st.anchor, 0, s.len)
  let focusedNow = hit.focused and enabled
  if focusedNow and st.aux == 0:
    caretT = ui.now
    if not multi and not ui.pressed and not tapAt:
      st.anchor = 0                       # (focused by Tab: all of it selected)
      st.caret = s.len
  st.aux = ord(focusedNow)
  template hitIndex(st: WState): int =
    let ln = if multi: clamp((st.scrollY + ui.my - ty) div FontH, 0, vl.high) else: 0
    let g = lineGeo(s, vl[ln].a, vl[ln].b, pass, tx, inner.w - 6)
    hitOf(s, vl, ln, ui.mx - (g.left - st.scrollX), pass, g)
  if focusedNow:
    ui.takesText = not readOnly           # (0.99.57: no phone's keyboard for what is only read)
    ui.editsText = true
    if multi: ui.takesEnter = true
    # (a phone's keyboard for it: a password's, what the app asked, else letters)
    ui.keyboard = if pass: kbPassword elif kb.set: kb.kind else: kbText
    ui.keyboardEnter = if kb.set: kb.enter else: keReturn
    # (0.99.50: its shift on at a sentence's start in a box of several lines)
    ui.keyboardCaps = if kb.set and kb.caps != kcAuto: kb.caps elif multi: kcSentences else: kcNone
    # mouse; a tap puts the caret where the finger was
    if tapAt:
      st.caret = hitIndex(st)
      st.anchor = st.caret
      moved = true
    elif fingerPans: discard
    elif ui.active == id and ui.pressed:
      let i = hitIndex(st)
      st.caret = i
      if ShiftPressed notin ui.mods: st.anchor = i
      wordSel.id = 0
      fingerSel = 0
      if ui.clicks >= 2 and not pass:
        st.anchor = wordLeft(s, i)
        st.caret = wordRight(s, i)
        wordSel = (id, st.anchor, st.caret)
        if finger(): fingerSel = id
        markDouble(id)
      moved = true
    elif ui.active == id and ui.mouseDown:
      let i = hitIndex(st)
      if wordSel.id == id:
        # (held after a double click: from the word, by whole words either way)
        let (na, nc) = if i >= wordSel.a: (wordSel.a, max(wordSel.b, wordRight(s, i)))
                       else: (wordSel.b, wordLeft(s, i))
        if na != st.anchor or nc != st.caret:
          st.anchor = na
          st.caret = nc
          moved = true
      elif i != st.caret:
        st.caret = i
        moved = true
      if not mouseIn(inner): wakeIn(50)
    # keys
    let shift = ShiftPressed in ui.mods
    let ctrl = CtrlPressed in ui.mods
    # (by word: Option on a Mac, Ctrl elsewhere; Command -- reported as Ctrl -- on a Mac the
    # line's or the text's ends, 0.95)
    let byWordKey = if macTextKeys: AltPressed in ui.mods else: ctrl
    let toEnds = macTextKeys and ctrl
    let a0 = min(st.caret, st.anchor)
    let b0 = max(st.caret, st.anchor)
    template moveTo(n: int) =
      st.caret = n
      if not shift: st.anchor = st.caret
      moved = true
      ui.keyUsed = true
      if fingerSel == id: fingerSel = 0
    template replaceSel(t: string) =
      if not readOnly:
        let a = min(st.caret, st.anchor)
        let b = max(st.caret, st.anchor)
        s = s[0 ..< a] & t & s[b .. ^1]
        st.caret = a + t.len
        st.anchor = st.caret
        changed = true
        moved = true
    # (a template: a nested proc would be a closure, made on every call)
    template clean(t: string): string = typedText(t, multi, allowed)
    if canInput() and not ui.keyUsed:
      case ui.key
      of KeyLeft, KeyRight:
        # (in a right-to-left line Left goes on through the text, as it reads)
        let ln = if multi: lineOf(vl, st.caret) else: 0
        let fwd = (ui.key == KeyRight) != lineRtl(s[vl[ln].a ..< vl[ln].b], pass)
        if toEnds:
          # (Command on a Mac: the line's end or its start, as it reads)
          if not multi: moveTo(if fwd: s.len else: 0)
          elif fwd: moveTo(if vl[ln].soft and vl[ln].b > vl[ln].a: runeBefore(s, vl[ln].b) else: vl[ln].b)
          else: moveTo(vl[ln].a)
        elif not shift and a0 != b0: moveTo(if fwd: b0 else: a0)
        elif fwd: moveTo(if not byWordKey: clusterAfter(s, st.caret)
                         elif macTextKeys: wordEnd(s, st.caret) else: wordRight(s, st.caret))
        else: moveTo(if byWordKey: wordLeft(s, st.caret) else: clusterBefore(s, st.caret))
      of KeyHome:
        moveTo(if ctrl or not multi: 0 else: vl[lineOf(vl, st.caret)].a)
      of KeyEnd:
        if ctrl or not multi: moveTo(s.len)
        else:
          let k = lineOf(vl, st.caret)
          moveTo(if vl[k].soft and vl[k].b > vl[k].a: runeBefore(s, vl[k].b) else: vl[k].b)
      of KeyUp, KeyDown, KeyPageUp, KeyPageDown:
        if toEnds and ui.key in {KeyUp, KeyDown}:
          # (Command on a Mac: the text's start or its end)
          moveTo(if ui.key == KeyUp: 0 else: s.len)
        elif multi:
          let ln = lineOf(vl, st.caret)
          let g0 = lineGeo(s, vl[ln].a, vl[ln].b, pass, tx, inner.w - 6)
          let x = g0.left + vxOf(s, vl[ln].a, st.caret, pass, g0)
          let d = case ui.key
            of KeyUp: -1
            of KeyDown: 1
            of KeyPageUp: -visLines
            else: visLines
          let t = clamp(ln + d, 0, vl.high)
          let g1 = lineGeo(s, vl[t].a, vl[t].b, pass, tx, inner.w - 6)
          moveTo(hitOf(s, vl, t, x - g1.left, pass, g1))
      of KeyBackspace:
        # (Ctrl+Backspace -- Option on a Mac -- the word before the caret;
        # Cmd+Backspace on a Mac, the line before it; a password's words
        # are not shown: all of it before the caret)
        ui.keyUsed = true
        let byWord = byWordKey
        let byLine = toEnds
        if a0 != b0: replaceSel("")
        elif st.caret > 0:
          st.anchor =
            if pass and (byWord or byLine): 0
            elif byLine: s.rfind('\n', 0, st.caret - 1) + 1
            elif byWord: wordLeft(s, st.caret)
            else: runeBefore(s, st.caret)
          replaceSel("")
      of KeyDelete:
        ui.keyUsed = true
        let byWord = byWordKey
        if shift and a0 != b0 and not pass:
          putClipboardText(s[a0 ..< b0])
          replaceSel("")
        elif a0 != b0: replaceSel("")
        elif st.caret < s.len:
          # (Ctrl+Delete -- Option on a Mac -- the word after the caret)
          st.anchor = if byWord: (if pass: s.len elif macTextKeys: wordEnd(s, st.caret)
                                  else: wordRight(s, st.caret))
                      else: clusterAfter(s, st.caret)    # (a letter with its marks)
          replaceSel("")
      of KeyInsert:
        ui.keyUsed = true
        if ctrl and a0 != b0 and not pass: putClipboardText(s[a0 ..< b0])
        elif shift: replaceSel(clean(getClipboardText()))
      of KeyEnter:
        if multi and not readOnly:
          ui.keyUsed = true
          replaceSel("\n")
        elif not multi:
          enterAt = (editsDrawn, ui.frameNo)  # (0.99.38: `entered` -- the box's own Enter)
      of KeyA, KeyE:
        if macTextKeys and GuiPressed in ui.mods and not ctrl:
          # (Control+A, Control+E on a Mac -- Control is reported as the Gui key --: the line's
          # start, its end, as every Mac text box has them)
          let ln = if multi: lineOf(vl, st.caret) else: 0
          if not multi: moveTo(if ui.key == KeyA: 0 else: s.len)
          elif ui.key == KeyA: moveTo(vl[ln].a)
          else: moveTo(if vl[ln].soft and vl[ln].b > vl[ln].a: runeBefore(s, vl[ln].b) else: vl[ln].b)
        elif ctrl and ui.key == KeyA:
          ui.keyUsed = true
          st.anchor = 0
          st.caret = s.len
      of KeyC:
        if ctrl:
          ui.keyUsed = true
          if a0 != b0 and not pass: putClipboardText(s[a0 ..< b0])
      of KeyX:
        if ctrl:
          ui.keyUsed = true
          if a0 != b0 and not pass:
            putClipboardText(s[a0 ..< b0])
            replaceSel("")
      of KeyV:
        if ctrl:
          ui.keyUsed = true
          replaceSel(clean(getClipboardText()))
      else: discard
    if ui.typed.len > 0 and canInput():
      let t = clean(ui.typed)
      if t.len > 0: replaceSel(t)
  if moved: caretT = ui.now
  if changed: shownLines(editLines, id, s, wrapW, multi)
  # What the system's keyboard composes, drawn in the text at the caret, underlined (0.99.50: it was
  # laid over the text -- the words after it covered, in Arabic the words before it, and at a line's
  # end it was cut off): the lines laid out with it, the text put back as it was after.
  let composes = focusedNow and not pass and not readOnly and ui.composing.len > 0
  var plain: tuple[s: string; caret, anchor: int]
  var composed: tuple[a, b: int]
  var composedAt = 0
  if composes:
    let a = min(st.caret, st.anchor)
    let b = max(st.caret, st.anchor)
    swap(plain.s, s)
    plain.caret = st.caret
    plain.anchor = st.anchor
    let part = if multi: ui.composing else: ui.composing.replace('\n', ' ')
    s = plain.s[0 ..< a] & part & plain.s[b .. ^1]
    composed = (a, a + part.len)
    st.caret = a + clamp(ui.composeCaret, 0, part.len)
    st.anchor = st.caret
    shownLines(editLines, id, s, wrapW, multi)
    moved = true
  # keep the caret in view
  let ln = if multi: lineOf(vl, st.caret) else: 0
  let cl = vl[ln].a
  let gc = lineGeo(s, cl, vl[ln].b, pass, tx, inner.w - 6)
  let cx = gc.left - tx + vxOf(s, cl, st.caret, pass, gc)
  if moved or changed:
    if wrapW == 0:
      if cx - st.scrollX > inner.w - 6: st.scrollX = cx - inner.w + 6 + inner.w div 4
      if cx - st.scrollX < 0: st.scrollX = max(0, cx - inner.w div 4)
    if multi:
      let maxNow = max(0, vl.len * FontH - viewH)
      if ui.key in {KeyPageUp, KeyPageDown}:     # a page: it glides
        scrollShow(id, st.scrollY, ln * FontH, (ln + 1) * FontH, viewH, maxNow)
      else:                                        # typing, arrows: at once
        let nv = clamp(clamp(st.scrollY, (ln + 1) * FontH - viewH, ln * FontH), 0, maxNow)
        if nv != st.scrollY:
          scrollStop(id)
          st.scrollY = nv
  if multi: scrollTick(id, st.scrollY, max(0, vl.len * FontH - viewH))
  # draw
  if right and not multi:
    tx = inner.x + 2 + max(0, inner.w - 6 - textWidth(shown(s, 0, s.len, pass)))
    if tx > inner.x + 2: st.scrollX = 0
  let back = if invalid and enabled: mixColor(th.field, InvalidRed, 0.3) else: th.field
  let whole = if glassLook() and barW > 0: r else: area     # (0.99.49: its scroll bar within the frame)
  # (the frame and the bar are the interface's: mirrored with it, where the text keeps its sides)
  if whole.w != area.w: endKeepSides()
  if frameless:
    # (the face the widget round it drew shows through, in every look -- 0.99.9, Glass filled the
    # field's white: a box the app drew could not show; an invalid text's tint is still laid)
    if back != th.field: fill(area, back)
  elif not styledField(whole, enabled, hit.focused, hot = enabled and hovered(whole)):
    fieldFace(whole, back, enabled, hit.focused, hot = enabled and hovered(whole))
  if multi and barW > 0 and glassLook():
    scrollBarPaint(id + 9, viewBar(r), true, st.scrollY, max(0, vl.len * FontH - viewH),
                   max(FontH, viewH - FontH), enabled)
  if invalid and enabled:
    if glassLook():
      let (rr, sm) = smoothShape(whole, fieldRadius(whole))
      roundFrame(whole, rr, float(max(1, dp(1))) * (if phoneLook(): 1.5 else: 1.0), InvalidRed, sm)
    else: box(area, InvalidRed)
  if whole.w != area.w: beginKeepSides(area)
  pushClip(inset(inner, 1))
  let ink = fieldInkAt(area)
  let fg = if enabled: ink else: th.gray
  let selA = min(st.caret, st.anchor)
  let selB = max(st.caret, st.anchor)
  let firstLine = if multi: clamp(st.scrollY div FontH, 0, vl.high) else: 0
  var k = firstLine
  var y = if multi: ty + firstLine * FontH - st.scrollY else: ty
  var shownLines = 0
  while shownLines < (if multi: visLines + 2 else: 1) and k < vl.len:
    let a = vl[k].a
    let b = vl[k].b
    let marked = focusedNow and (selA != selB and selA <= b and selB >= a or st.caret in a .. b)
    let g = lineGeo(s, a, b, pass, tx, inner.w - 6, runs = marked)
    let x0 = g.left - st.scrollX
    var lst = textStyleNow()          # (the UI's text, or `withTextStyle`'s)
    lst.rtl = g.rtl
    text(x0, y, shown(s, a, b, pass), fg, lst)
    if focusedNow and selA != selB and selA <= b and selB >= a and
       not (vl[k].soft and selA == b):
      let sa = max(selA, a)
      let sb = min(selB, b)
      if g.runs.len > 0 or (g.rtl and not pass):
        # (right-to-left text: the selected part of each piece in one
        # direction -- a selection of mixed text can be in several places
        # --, the line drawn again over it in the selection's colors, its
        # letters joined as they are)
        let pieces = if g.runs.len > 0: g.runs else: @[(a: a, b: b, x: 0, w: g.w, rtl: true)]
        for r in pieces:
          let ra = max(sa, r.a)
          let rb = min(sb, r.b)
          if ra >= rb: continue
          let wa = partW(s, r.a, ra)
          let wb = partW(s, r.a, rb)
          let xa = if r.rtl: x0 + r.x + r.w - wb else: x0 + r.x + wa
          let sel = rect(xa, y, max(1, wb - wa), FontH)
          fill(sel, th.select)
          pushClip(intersect(sel, inset(inner, 1)))
          text(x0, y, shown(s, a, b, pass), th.selectText, lst)
          popClip()
      else:
        let xa = x0 + vxOf(s, a, sa, pass, g)
        let xb = x0 + vxOf(s, a, sb, pass, g)
        let px0 = min(xa, xb)
        var pw = abs(xb - xa)
        if selB > b and multi and not vl[k].soft and not g.rtl: pw += 4
        fill(px0, y, pw, FontH, th.select)
        text(px0, y, shown(s, sa, sb, pass), th.selectText)
    if spellOn and b > a:
      let bad = marksOf(s, a, b)
      if bad[].len > 0:
        let g2 = if marked or not g.rtl and plainLine(s, a, b): g else: lineGeo(s, a, b, pass, tx, inner.w - 6)
        for (wa, wb) in bad[]:
          # (not the word being written: its end is not there yet; nor half a word a line was cut in)
          if focusedNow and st.caret == a + wb: continue
          if vl[k].soft and a + wb == b and b < s.len and s[b] != ' ' and s[b - 1] != ' ': continue
          let xa = x0 + vxOf(s, a, a + wa, pass, g2)
          let xb = x0 + vxOf(s, a, a + wb, pass, g2)
          squiggle(min(xa, xb), y + FontAscent + 1, abs(xb - xa), spellRed(), inset(inner, 1))
    if composes and composed.a < b and composed.b > a:
      # (underlined in each piece of one direction)
      let ca = max(composed.a, a)
      let cb = min(composed.b, b)
      let pieces = if g.runs.len > 0: g.runs else: @[(a: a, b: b, x: 0, w: g.w, rtl: g.rtl)]
      for r in pieces:
        let ra = max(ca, r.a)
        let rb = min(cb, r.b)
        if ra >= rb: continue
        let wa = partW(s, r.a, ra)
        let wb = partW(s, r.a, rb)
        hline(if r.rtl: x0 + r.x + r.w - wb else: x0 + r.x + wa, y + FontH - 1, max(1, wb - wa), fg)
    if focusedNow and ui.active31 and st.caret >= a and
       (st.caret < b or (st.caret == b and not vl[k].soft)) and
       (ui.now - caretT >= CaretBlinkFor or ((ui.now - caretT) div 530) mod 2 == 0):
      vline(x0 + vxOf(s, a, st.caret, pass, g), y, FontH, fg)
    inc shownLines
    inc k
    y += FontH
  popClip()
  if focusedNow and ui.active31 and ui.now - caretT < CaretBlinkFor:
    # (it blinks a while after it last moved, then stays: no frames for a
    # caret nobody is using, as Windows stops its blinking)
    wakeIn(min(530 - (ui.now - caretT) mod 530, CaretBlinkFor - (ui.now - caretT)))
    # (the system's input method composes at the caret)
    noteTextCaret(rect(globalX(gc.left - st.scrollX + vxOf(s, cl, st.caret, pass, gc)),
                       (if multi: ty + ln * FontH - st.scrollY else: ty), 1, FontH))
  if composes:
    swap(plain.s, s)                   # (`plain.s` with the word in it from here on)
    composedAt = st.caret
    st.caret = plain.caret
    st.anchor = plain.anchor
    shownLines(editLines, id, s, wrapW, multi)
  if gripsWanted():
    # (on top of what is around: the dots reach out of the box)
    let grips = gripsOf()
    pushLayer(min(layer() + 1, LayerTip))
    for e in 0 .. 1:
      if not grips[e].seen: continue
      let p = grips[e].at
      let bw = max(2, dp(2))
      fill(rect(p.x - bw div 2, p.y - FontH, bw, FontH), th.select)
      let cy = if e == 0: p.y - FontH - gripR + 1 else: p.y + gripR - 1
      disc(float(p.x), float(cy), float(gripR), th.select)
    popLayer()
  # (a finger held on a word, nothing chosen: the word chosen, as phones do -- its menu then
  # has Cut and Copy for it)
  if enabled and canInput() and ui.rpressed and finger() and longPressed() and not pass and
     st.caret == st.anchor and s.len > 0 and mouseIn(inner):
    let i = hitIndex(st)
    st.anchor = wordLeft(s, i)
    st.caret = wordRight(s, i)
    fingerSel = id
  endKeepSides()
  # its menu: a right click, a long press, the menu key
  # (its name made only when a menu is open: a frame takes no memory)
  template menuKey: string = "edit-menu:" & $uint32(id)
  if enabled and canInput() and ui.rpressed and mouseIn(area):
    ui.focus = id
    st.aux = 1                            # (focused by the menu: what was chosen stays so)
    boxSpell.id = Id(0)
    if spellOn:
      # (the misspelled word it is on: its corrections first)
      let at = if ui.menuKey: st.caret else: hitIndex(st)
      let ln = lineOf(vl, at)
      for (wa, wb) in marksOf(s, vl[ln].a, vl[ln].b)[]:
        let (a, b) = (vl[ln].a + wa, vl[ln].a + wb)
        if at >= a and at <= b:
          let word = s[a ..< b]
          boxSpell = (id, a, b, word, speller.suggest(word))
          if not readOnly:
            st.anchor = a
            st.caret = b
          break
    if boxSpell.id != id and pageFieldMenu(if pass: "" else: s[min(st.caret, st.anchor) ..< max(st.caret, st.anchor)],
                     not readOnly):
      discard                             # (0.99.48: in a web page the browser's own menu)
    elif finger() and longPressed() and st.caret != st.anchor and not pass:
      # (0.99.46: off the words chosen and their handles -- it had opened over the end one, Jamra)
      let p0 = lineFoot(min(st.caret, st.anchor))
      let p1 = lineFoot(max(st.caret, st.anchor))
      let words = rect(min(p0.x, p1.x), p0.y - FontH, abs(p1.x - p0.x), max(FontH, p1.y - p0.y + FontH))
      let seen = intersect(words, area)
      let k = if seen.w > 0 and seen.h > 0: seen else: rect(ui.mx, ui.my - FontH, 1, 2 * FontH)
      openPopupMenuBeside(menuKey, rect(k.x, k.y - 2 * gripR, max(1, k.w), k.h + 4 * gripR), 5)
    else: openPopupMenu(menuKey, ui.mx, ui.my)
  if ui.popup != 0 and beginPopupMenuFor(menuKey):
    let a0 = min(st.caret, st.anchor)
    let b0 = max(st.caret, st.anchor)
    let some = a0 != b0
    template put(t: string) =
      s = s[0 ..< a0] & t & s[b0 .. ^1]
      st.caret = a0 + t.len
      st.anchor = st.caret
      changed = true
    if boxSpell.id == id and boxSpell.b <= s.len and s[boxSpell.a ..< boxSpell.b] == boxSpell.word:
      # (0.99.48: as the rich editor's: the suggestions in bold, Ignore All, Add to Dictionary)
      if not readOnly:
        if boxSpell.sugs.len == 0: discard menuItem("(no spelling suggestions)", enabled = false)
        let bold0 = boldMenus
        boldMenus = true
        for w in boxSpell.sugs:
          if menuItem(w.replace("&", "&&")):
            s = s[0 ..< boxSpell.a] & w & s[boxSpell.b .. ^1]
            st.caret = boxSpell.a + w.len
            st.anchor = st.caret
            changed = true
        boldMenus = bold0
        menuSeparator()
      if menuItem("&Ignore All"): speller.ignore(boxSpell.word)
      if menuItem("&Add to Dictionary"): speller.learn(boxSpell.word)
      menuSeparator()
    if menuItem("Cu&t", "Ctrl+X", enabled = some and not pass and enabled and not readOnly):
      putClipboardText(s[a0 ..< b0])
      put("")
    if menuItem("&Copy", "Ctrl+C", enabled = some and not pass):
      putClipboardText(s[a0 ..< b0])
    if menuItem("&Paste", "Ctrl+V", enabled = enabled and not readOnly) and not pagePaste():
      var t = ""
      for c in plainLetters(getClipboardText()):
        if c == '\r' or (c == '\n' and not multi): continue
        if allowed != {} and c notin allowed: continue
        t.add c
      put(t)
    if menuItem("&Delete", "Del", enabled = some and enabled and not readOnly): put("")
    menuSeparator()
    if menuItem("Select &all", "Ctrl+A", enabled = s.len > 0):
      st.anchor = 0
      st.caret = s.len
      if finger(): fingerSel = id
    endMenu()
  if accessOn:
    # (0.99.16: its text given as it is -- an `if` of it was a copy each frame)
    template node(v: string): int =
      accessNode(if pass: arPasswordField elif multi: arTextArea else: arTextField,
                 value = v, id = id, r = area,
                 states = offWhen(enabled) + (if readOnly: {asReadOnly} else: {}) +
                          (if multi: {asMultiLine} else: {}) +
                          (if pass: {asProtected} else: {}))
    let withIt = composes and accessWordToo
    let k = if pass: node("") elif withIt: node(plain.s) else: node(s)
    if withIt:
      let c = runeLenOf(plain.s, clamp(composedAt, 0, plain.s.len))
      accessText(k, c, c, c)
    elif not pass:
      let c = runeLenOf(s, clamp(st.caret, 0, s.len))
      let a = runeLenOf(s, clamp(min(st.caret, st.anchor), 0, s.len))
      let b = runeLenOf(s, clamp(max(st.caret, st.anchor), 0, s.len))
      accessText(k, c, a, b)
  if focusedNow and keyboardSees and not pass: noteTextAround(s, st.caret, st.anchor)
  if focusedNow and not pass and not readOnly: noteWordAt(s, id, min(st.caret, st.anchor), max(st.caret, st.anchor))
  if editPlacesAt != ui.frameNo:
    editPlacesAt = ui.frameNo
    editPlaces.setLen(0)
  editPlaces.add EditPlace(id: id, inner: inner, tx: tx, ty: ty, sx: st.scrollX, sy: (if multi: st.scrollY else: 0),
                           wrapW: wrapW, multi: multi, pass: pass, st: textStyleNow(), fh: FontH, fa: FontAscent)
  st.held = if ui.focus == id: heldOf(s) else: 0
  swap(state(id), st)
  if barW > 0:
    ui.lastId = id
    ui.lastRect = r                    # (0.99.49: all of it, its scroll bar too)
  changed

proc focusEdit*(id: Id; caretAtEnd = true) =
  ## (0.99.40, Kaff) Gives the text box `id` the focus, its caret at the end of its text (or its
  ## start), nothing selected: typing anywhere goes on in it -- a launcher's search. (The focus
  ## Tab gives a one-line box selects all of it, which the next letter replaced.) Its id: the
  ## box's `ui.lastId` from a frame before.
  ui.focus = id
  let st = addr state(id)
  st.aux = 1                    # (focused already: not "just focused", nothing selected)
  st.caret = if caretAtEnd: high(int32) else: 0
  st.anchor = st.caret

# (0.99.62, from Qaws: a page's scripts ask a text box where its letters are, and choose words in it)

template inPlaceOf(idAsked: Id; body: untyped) =
  ## (`p`: where box `idAsked` -- Id(0): the one drawn last -- is, drawn this frame; `body` in its text's style)
  if editPlacesAt == ui.frameNo:
    for k in countdown(editPlaces.high, 0):
      if idAsked != Id(0) and editPlaces[k].id != idAsked: continue
      let p {.inject.} = editPlaces[k]
      let h0 = FontH
      let a0 = FontAscent
      let st0 = textStyleNow()
      setTextStyleNow(p.st, p.fh, p.fa)
      body
      setTextStyleNow(st0, h0, a0)
      break

proc editLetterAt*(s: string; x, y: int; id = Id(0)): int =
  ## (0.99.62) The place in `s`, in bytes, of the letter boundary nearest to the point `x`, `y` in the text box that shows
  ## it -- `edit`, `editArea`, `editAt` --, drawn this frame: `id`'s, or the one drawn last. A point outside the box: the
  ## nearest one in it (ask `mouseIn(ui.lastRect)` first when that matters). -1: no such box.
  result = -1
  inPlaceOf(id):
    shownLines(editLines, p.id, s, p.wrapW, p.multi)
    let ln = if p.multi: clamp((p.sy + y - p.ty) div FontH, 0, editLines.high) else: 0
    let g = lineGeo(s, editLines[ln].a, editLines[ln].b, p.pass, p.tx, p.inner.w - 6)
    result = hitOf(s, editLines, ln, x - (g.left - p.sx), p.pass, g)

proc editLetterPlace*(s: string; at: int; id = Id(0)): Rect =
  ## (0.99.62) Where the caret stands before the letter at byte `at` of `s`, in the text box that shows it
  ## (`editLetterAt`): as tall as a line, one pixel wide, in the window's pixels -- outside the box when it is scrolled out
  ## of sight. Empty: no such box.
  inPlaceOf(id):
    shownLines(editLines, p.id, s, p.wrapW, p.multi)
    let i = clamp(at, 0, s.len)
    let ln = if p.multi: lineOf(editLines, i) else: 0
    let a = editLines[ln].a
    let g = lineGeo(s, a, editLines[ln].b, p.pass, p.tx, p.inner.w - 6)
    result = rect(g.left - p.sx + vxOf(s, a, i, p.pass, g), (if p.multi: p.ty + ln * FontH - p.sy else: p.ty), 1, FontH)

proc editSelection*(id: Id): tuple[anchor, caret: int] =
  ## (0.99.62) What is chosen in the text box `id` (its `ui.lastId`), in bytes of its text: from where it began to the
  ## caret -- the two the same: nothing, the caret alone.
  let st = addr state(id)
  (int(st.anchor), int(st.caret))

proc selectInEdit*(id: Id; anchor, caret: int; focus = true) =
  ## (0.99.62) Chooses from outside what is selected in the text box `id`: from byte `anchor` of its text to `caret`, where
  ## the caret is then (the same twice: the caret alone); past its end is its end. The box scrolls to the caret, and with
  ## `focus` has the keys: a selection shows in the box that has them.
  let st = addr state(id)
  if focus:
    ui.focus = id
    st.aux = 1                    # (focused already: not "just focused", all selected)
  if ui.focus == id and ui.composing.len > 0: keyboardForget()
  st.anchor = max(0, anchor)
  st.caret = max(0, caret)
  st.held = 0                     # (its text set in the same frame: the caret stays as asked)
  if fingerSel == id: fingerSel = Id(0)
  editShown = id
  caretT = ui.now
  ui.redraw = true

proc edit*(s: var string; w = 0; password = false;
           enabled = true; readOnly = false; invalid = false;
           h = 0; style = TextStyle(); hint = ""; maxLen = 0; autoExit = false;
           spell = false): bool {.discardable.} =
  ## A one-line text box bound to `s`; true when the text changed.
  ## `readOnly`: selected and copied, not changed. `invalid`: red, what is
  ## typed is not right yet (a form says so as it is typed). `style`: its
  ## text's (large, bold, serif): the box grows with it; `h`: its height.
  ## `hint`: gray words in it while it is empty ("New task"), its name for screen readers.
  ## `maxLen`: at most that many characters (more typed or pasted are left out). `autoExit`
  ## with it: filled, the focus goes on to the next box by itself, with what was typed past its
  ## end -- for the parts of a fixed code (a card's groups of four, a date's day, month and
  ## year), sparingly, as the guide says. `spell` (0.99.48): misspelled words underlined, their
  ## corrections in its menu -- a title, a subject, not a name or a code (`import retroui/spell`).
  let uiFontH = FontH
  withTextStyle(style):
    let r = place(if w > 0: w else: 0, styledH(h, EditH, uiFontH), fill = w <= 0)
    if hint.len > 0 and accessOn: accessNameOr(tr(hint))
    let id = idOf(s, "edit")
    result = editAt(id, s, r, false, password, enabled, readOnly = readOnly,
                    invalid = invalid, spell = spell)
    if result and maxLen > 0:
      var over = ""
      if s.runeLen > maxLen:
        over = s.runeSubStr(maxLen)
        s = s.runeSubStr(0, maxLen)
      if autoExit and ui.focus == id and s.runeLen == maxLen:
        # (on to the next box, what was typed past the end with it: "12345" fills "1234" and
        # starts the next with "5")
        focusNext()
        ui.typed = over
      elif over.len > 0 or s.runeLen == maxLen: ui.typed.setLen(0)
    if hint.len > 0 and hintShows(id, s):
      pushClip(inset(r, 2))
      let hx = r.x + max(dp(4), textInset(r))
      text(hx, r.y + (r.h - FontH) div 2, tr(hint), hintInk())
      popClip()

proc editArea*(s: var string; lines = 6; w = 0;
               enabled = true; wrap = true; readOnly = false; spell = false; h = 0;
               style = TextStyle()): bool {.discardable.} =
  ## A multi-line text box with a scroll bar. `lines` < 0 fills the
  ## height left in the window; `h` (0.99.62): its height in pixels, `lines` not asked. Long lines wrap at the words (`wrap`
  ## false: they scroll sideways). `readOnly`: the text can be selected,
  ## copied and scrolled through, not changed (a log, a message's source). `spell` (0.99.48): the
  ## misspelled words underlined in red, a right click on one offers its corrections, Ignore All and
  ## Add to Dictionary (`import retroui/spell`; for every such box: `setSpellBoxes()`). `style` (0.99.62): its
  ## text's -- larger, serif, a font of the app's own (`style(font = appFont(...))`). `editLetterAt`: the letter
  ## under a point of it; `selectInEdit`: words chosen in it by the program.
  withTextStyle(style):
    let tall = if h > 0: h elif lines < 0: fillH() else: lines * FontH + 6
    let r = place(if w > 0: w else: 0, tall, fill = w <= 0)
    result = editAt(idOf(s, "area"), s, r, true, false, enabled, wrap = wrap, readOnly = readOnly, spell = spell)

# ---- lists ------------------------------------------------------------------

var itemBuf: string    # (a column of a list's item)
var numBuf: string     # (a number shown: a progress bar's, a spin box's)

proc drawItem(x, y, w: int; s: string; c: Color; tabs: openArray[int]) =
  ## An item; '\t' moves to the next tab stop. (The stops grow with the
  ## UI's size, as the text does, and a column's text stops short of the
  ## next: at 150% the columns ran into each other.)
  if '\t' notin s:
    text(x, y, s, c)
    return
  var cx = x
  var k = 0
  var a = 0
  while true:
    let t = s.find('\t', a)
    let e = if t < 0: s.len else: t
    let next = x + dp(if k < tabs.len: tabs[k] else: (k + 1) * 90)
    # (the column into a buffer used again: a frame takes no memory for it)
    itemBuf.setLen(e - a)
    if e > a: copyMem(addr itemBuf[0], unsafeAddr s[a], e - a)
    if t >= 0 and textWidth(itemBuf) > next - cx - dp(4):
      text(cx, y, ellipsize(itemBuf, next - cx - dp(4)), c)
    else:
      text(cx, y, itemBuf, c)
    if t < 0: break
    cx = next
    a = t + 1
    inc k

proc listbox*(items: openArray[string]; sel: var int; rows = 6; w = 0;
              tabs: openArray[int] = []; enabled = true): bool {.discardable.} =
  ## A list bound to the selected index `sel`; true when it changed.
  ## Items may hold '\t' columns aligned on `tabs` (pixels at 100%: they
  ## grow with the UI's size).
  let h = if rows < 0: fillH() else: rows * ItemH + 2
  let r = place(if w > 0: w else: 0, h, fill = w <= 0)
  let id = idOf(sel, "list")
  var st = state(id)
  let viewH = r.h - 2
  let vis = max(1, viewH div ItemH)
  let n = items.len
  let maxOff = max(0, n * ItemH - viewH)        # (scrolled by the pixel)
  let bar = maxOff > 0
  let area = if bar: rect(r.x, r.y, r.w - barRoom(), r.h) else: r
  var off = clamp(st.scrollY, 0, maxOff)
  # (the selection set by the app since the last frame: shown at once, as
  #  `tree` does)
  if st.aux2 != 0 and st.aux2 - 1 != sel and sel >= 0 and sel < n:
    scrollStop(id)
    off = clamp(clamp(off, (sel + 1) * ItemH - viewH, sel * ItemH), 0, maxOff)
  if bar:
    scrollBarFor(id + 9, id, viewBar(r), true, off, maxOff, max(ItemH, viewH - ItemH), ItemH, enabled,
                 paint = not glassLook())
  let hit = interact(id, area, enabled = enabled)
  if hit.focused: focusFrame(r)
  var nsel = sel
  var follow = false
  if enabled and canInput():
    scrollWheel(id, off, maxOff, r, 3 * ItemH)
    scrollPan(id, off, maxOff, r)
    # (a right click, or a finger held on a row: that row chosen first -- the menu the app opens
    # then is for it, as in the tree and the grids)
    if ui.rpressed and n > 0 and mouseIn(r) and ui.my - (r.y + 1) in 0 ..< viewH:
      nsel = clamp((ui.my - (r.y + 1) + off) div ItemH, 0, n - 1)
      ui.focus = id
    if finger():
      # A tap selects (on release); a drag scrolls instead.
      if tapped(id, hit) and n > 0:
        nsel = clamp((ui.my - (r.y + 1) + off) div ItemH, 0, n - 1)
        if ui.clicks >= 2: markDouble(id)
    elif ui.active == id and ui.mouseDown and n > 0:
      let my = ui.my - (r.y + 1)
      if my < 0 and off > 0:
        if ui.now >= repeatAt:
          scrollStop(id)
          off = max(0, off - ItemH)
          repeatAt = ui.now + 60
        wakeIn(60)
      elif my >= viewH and off < maxOff:
        if ui.now >= repeatAt:
          scrollStop(id)
          off = min(maxOff, off + ItemH)
          repeatAt = ui.now + 60
        wakeIn(60)
      nsel = clamp((clamp(my, 0, viewH - 1) + off) div ItemH, 0, n - 1)
      if ui.pressed and ui.clicks >= 2: markDouble(id)
    if hit.focused and n > 0:
      if not ui.touch: ui.takesText = true   # type-ahead; no keyboard pops up
      # (with Ctrl or Alt the keys are the app's: a list in a panel does not
      # move as the app's own shortcut runs)
      let plain = not ui.keyUsed and ui.mods * {CtrlPressed, AltPressed, GuiPressed} == {}
      case (if plain: ui.key else: KeyNone)
      of KeyUp: nsel = max(0, nsel - 1); follow = true
      of KeyDown: nsel = min(n - 1, nsel + 1); follow = true
      of KeyPageUp: nsel = max(0, nsel - vis + 1); follow = true
      of KeyPageDown: nsel = min(n - 1, nsel + vis - 1); follow = true
      of KeyHome: nsel = 0; follow = true
      of KeyEnd: nsel = n - 1; follow = true
      of KeyEnter:
        markDouble(id)
      else: discard
      if follow: ui.keyUsed = true
      if ui.typed.len > 0:
        let c = ui.typed[0].toLowerAscii
        for k in 1 .. n:
          let i = (max(0, nsel) + k) mod n
          if items[i].len > 0 and items[i][0].toLowerAscii == c:
            nsel = i
            follow = true
            break
  if accessPress != 0 and enabled:
    # (a screen reader picked an item)
    for i in 0 ..< n:
      if accessSubId(id, i) == accessPress:
        nsel = i
        follow = true
        accessPress = 0
        ui.focus = id
        break
  if nsel != sel and nsel >= 0 and nsel < n:
    sel = nsel
    result = true
  st.aux2 = sel + 1
  if follow and sel >= 0:
    scrollShow(id, off, sel * ItemH, (sel + 1) * ItemH, viewH, maxOff)
  scrollTick(id, off, maxOff)
  st.scrollY = off
  state(id) = st
  # draw
  # (0.99.49: its frame round its scroll bar too in the newer looks -- the bar stood beside the list)
  let whole = if glassLook(): r else: area
  if not styledField(whole, enabled, hit.focused): fieldFace(whole, th.field, enabled, hit.focused)
  if bar and glassLook(): scrollBarPaint(id + 9, viewBar(r), true, off, maxOff, max(ItemH, viewH - ItemH), enabled)
  pushClip(inset(area, 1))
  let fineY = scrollFine(id, off)
  let fine = beginFine(0, fineY)               # (0.99.59: between two units while it moves)
  let top = max(0, off div ItemH - ord(fineY > 0))
  let glass = glassLook()
  let pillRows = glass or listStyle.styleOn    # (the chosen row a pill, the words in from it)
  # (0.99.47: 8 from the pill's end, 3 of it before)
  let wordX = 2 + (if lumenLook(): dp(14) elif pillRows: dp(10) else: 0)
  for i in top ..< min(n, top + vis + 2):
    let y = r.y + 1 + i * ItemH - off
    let ir = rect(area.x + 1, y, area.w - 2, ItemH)
    if i != sel and enabled and hovered(ir):
      if lumenLook(): lumenRow(ir, hot = true)
      elif glass:
        let p = rect(ir.x + dp(3), ir.y + 1, ir.w - 2 * dp(3), ir.h - 2)
        roundRect(p, min(pillRadius(), float(p.h) / 2), hoverColor())   # (as the chosen one's)
      else: fill(ir, hoverColor())
    if i == sel:
      if glass or listStyle.styleOn:
        # (Glass: a rounded pill of the highlight, a little in from the row's ends; the app's
        # `listStyle`, 0.99.43)
        if enabled: selectFill(ir)
        else:
          let p = rect(ir.x + dp(3), ir.y + 1, ir.w - 2 * dp(3), ir.h - 2)
          roundRect(p, float(min(dp(6), p.h div 2)), th.gray)
      else: fill(ir, if enabled: th.select else: th.gray)
      drawItem(ir.x + wordX, itemTextY(y), ir.w, items[i],
               (if pillRows: selectInk() else: th.selectText), tabs)
      if hit.focused and not pillRows: dots(ir, th.selectText)
    else:
      drawItem(ir.x + wordX, itemTextY(y), ir.w, items[i],
               if enabled: th.fieldText else: th.gray, tabs)
  if fine: endFine()
  if hit.focused and (sel < 0 or sel >= n):
    dots(rect(area.x + 1, r.y + 1, area.w - 2, ItemH), th.fieldText)
  popClip()
  if accessOn:
    # (the list and the items it shows; the selected one has the focus)
    accessBegin(arList, id = id, r = area, states = offWhen(enabled), takesLabel = true)
    for i in top ..< min(n, top + vis + 2):
      let y = r.y + 1 + i * ItemH - off
      let k = accessNode(arListItem, items[i], id = accessSubId(id, i),
                         r = rect(area.x + 1, y, area.w - 2, ItemH),
                         states = (if i == sel: {asSelected} else: {}))
      accessItem(k, i + 1, n)
      if i == sel and hit.focused: accessFocus(k)
    accessEnd()
  ui.lastId = id
  ui.lastRect = r                      # (0.99.49: all of it, its scroll bar too)

type ItemPreview* = proc (i: int; r: Rect; selected: bool) {.closure.}
  ## Draws item `i` of a drop-down list in `r` (its background is drawn
  ## already): a font's name in the font, a color, a line style.

var typeAhead: tuple[id: Id; text: string; at: int]

proc typeAheadPick(id: Id; items: openArray[string]; current: int): int =
  ## (letters typed on a list: the next item that starts with them; typed
  ## quickly one after the other, a longer start -- "fr" finds France after
  ## Finland; the same letter again goes on to the next with it) -1 none.
  result = -1
  if ui.typed.len == 0 or items.len == 0: return
  if typeAhead.id != id or ui.now - typeAhead.at > 1000: typeAhead.text = ""
  typeAhead.id = id
  typeAhead.at = ui.now
  let t = unicode.toLower(ui.typed)
  var want = typeAhead.text & t
  var same = true
  for c in want:
    if c != want[0]: same = false
  if same and want.len > 1: want = t          # (the same letter again: the next one)
  typeAhead.text = want
  let start = if want.len > t.len: max(0, current) else: current + 1
  for k in 0 ..< items.len:
    let i = (start + k + items.len) mod items.len
    if unicode.toLower(tr(items[i])).startsWith(want): return i

proc dropFace*(r: Rect) =
  ## (0.99.46) The face of what drops from a box -- its list, its slider -- as the look draws it: a
  ## shadow, corners, what is under it blurred through it in the looks that do so; 3.1's square one.
  if lumenLook():
    let rad = lumenRadius(r, true)
    lumenShadow(r, rad)
    if lumenAcrylic(): backdropBlur(r, dp(30), lumenColor(liFlyout), rad)
    else: roundRect(r, rad, th.tip)
    roundFrame(r, rad, 1, lumenColor(liFlyoutLine))
  elif glassLook():
    let rad = float(dp(8))
    softShadow(r, rad)
    if not frostedFace(r, th.field, rad): roundRect(r, rad, th.field)
    roundFrame(r, rad, 1, glassHair())
  else:
    fill(r, th.field)
    box(r, th.edge)

proc boxChevron*(r: Rect; hot, down, enabled: bool; up = false; color = Color()) =
  ## (0.99.46) The chevron at the end of a box that drops a list or steps its number, in `r`, as the
  ## newer looks draw it: a veil under the pointer, a thin chevron (in `color`; without it the look's gray).
  if lumenLook(): lumenSubtle(r, enabled and hot, down)
  elif enabled and (hot or down): roundRect(r, float(min(dp(5), r.h div 2)), withAlpha(th.text, if down: 30 else: 14))
  let k = min(dpf(4.2), float(min(r.w, r.h)) / 3.4)
  let (cx, cy) = (float(r.x) + float(r.w) / 2, float(r.y) + float(r.h) / 2)
  let d = if up: -1.0 else: 1.0
  let t = if lumenLook(): max(1.0, dpf(1)) else: max(1.2, dpf(1.4))
  let ink = if color.a != 0: color elif enabled: secondaryText() else: th.gray
  thickLine(cx - k, cy - d * k / 2, cx, cy + d * k / 2, t, ink)
  thickLine(cx, cy + d * k / 2, cx + k, cy - d * k / 2, t, ink)

proc dropArrow*(cx, cy: int; ink = Color(); d = dDown; size = 0) =
  ## (0.99.46) The arrow of what opens (below; `d`: another way), its middle at `cx`, `cy`: a thin
  ## chevron in the newer looks, 3.1's triangle in the others. `ink`: its color (else the text's).
  let c = if ink.a != 0: ink else: th.text
  if glassLook() and not glossLook():
    let k = dpf(if size > 0: float(size) else: 4.0)
    let w = max(1.1, dpf(1.3))
    let (x, y) = (float(cx), float(cy))
    let h = if d in {dUp, dLeft}: -k / 2 else: k / 2
    if d in {dUp, dDown}:
      thickLine(x - k, y - h, x, y + h, w, c)
      thickLine(x, y + h, x + k, y - h, w, c)
    else:
      thickLine(x - h, y - k, x + h, y, w, c)
      thickLine(x + h, y, x - h, y + k, w, c)
  else: arrow(cx, cy, d, c, size)

proc slideBar*(r: Rect; at: float; key: Id; hot, down, enabled: bool; from0 = 0.0; knob = true) =
  ## (0.99.46) A slider's bar and knob across the middle of `r` in the look now, `at` (0 to 1) of the
  ## way: what a player's position, a dropped slider, a range is drawn with (`slider`'s own is the
  ## same). `from0`: where its filled part starts; `knob` false: the bar alone.
  let f = clamp(at, 0.0, 1.0)
  let g = clamp(from0, 0.0, 1.0)
  let kd = min(r.h, if lumenLook(): dp(20) else: dp(16))
  let bar = rect(r.x + kd div 2, r.y + r.h div 2 - dp(2), max(1, r.w - kd), dp(4))
  let cx = float(bar.x) + float(bar.w) * f
  let cy = float(r.y) + float(r.h) / 2
  if not glassLook():
    let c = rect(bar.x, bar.y - dp(2), bar.w, dp(8))
    fill(c, th.field)
    sunken(c)
    fill(rect(c.x + int(float(c.w) * g), c.y + 1, int(float(c.w) * max(0.0, f - g)), c.h - 2), if enabled: th.select else: th.gray)
    if knob: buttonFace(rect(int(cx) - dp(4), r.y + dp(1), dp(8), r.h - dp(2)), down, rounded = false, bevel = 1, hot = hot)
    return
  let rad = float(bar.h) / 2
  roundRect(bar, rad, if lumenLook(): lumenColor(if enabled: liStrong else: liStrongOff) else: mixColor(th.window, th.text, 0.14))
  let x0 = bar.x + int(float(bar.w) * g)
  let w = int(cx) - x0
  if w > 0: roundRect(rect(x0, bar.y, w, bar.h), rad, if lumenLook(): lumenAccent(false, false, enabled) elif enabled: accentColor() else: th.gray)
  if not knob: return
  if lumenLook(): lumenThumb(cx, cy, uint32(key), hot, down, enabled)
  else:
    let k = rect(int(cx) - kd div 2, int(cy) - kd div 2, kd, kd)
    glassKnob(k, down, enabled)

template comboRowH(): int = max(FontH + dp(12), dp(if fingers(): 40 else: 37))
  ## (0.99.46: a row of the Lumen look's drop-down list)

var comboPress: tuple[id: Id; x, y: int]
  ## (0.99.46, Lumen: the press that opened a drop-down list, still held)

proc popupList(id: Id; r: Rect; items: openArray[string]; sel: var int;
               preview: ItemPreview = nil; arrowX = -1; arrowUp = true): bool =
  ## The list a combo box drops down. Runs in the popup layer. (Gloss: in a popover's frame, its
  ## arrow at `arrowX` toward the box.)
  var st = state(id)
  let lumen = lumenLook()
  let rowH = if lumen: comboRowH() else: ItemH
  let pad = if lumen: dp(4) else: 1                 # (over its first row)
  # (0.99.56: as many as its place has room for -- half of a foldable)
  let vis = min(min(items.len, if lumen: 12 else: 8), max(1, (r.h - 2 * pad) div rowH))
  let viewH = vis * rowH
  let maxOff = max(0, items.len * rowH - viewH)
  var off = clamp(st.scrollY, 0, maxOff)
  let gloss = glossLook()
  let edge = glossMenuEdge()
  pushLayer(LayerPopup)
  ui.popupRectNow = if gloss: inset(r, -edge - max(6, dp(9))) else: r
  if gloss:
    # (Gloss: as a select list was then, a popover -- its white inside, its dark frame round it)
    softShadow(inset(r, -edge), float(dp(10)))
    roundRect(r, float(max(3, dp(5))), th.field)
    glossPopoverFrame(r, arrowX, arrowUp)
  let bar = maxOff > 0
  let area = if bar: rect(r.x, r.y, r.w - barRoom(), r.h) else: r
  if bar:
    scrollBarFor(id + 9, id, viewBar(r), true, off, maxOff, max(rowH, viewH - rowH), rowH,
                 paint = not glassLook())
  if canInput():
    scrollWheel(id, off, maxOff, r, 3 * rowH)
    if ui.pressed: st.anchor = 0                 # (a new touch: not scrolled yet)
    if scrollPan(id, off, maxOff, r):
      st.anchor = 1                              # a finger scrolled: no pick on release
    if mouseIn(area):
      let i = (ui.my - area.y - pad + off) div rowH
      if i >= 0 and i < items.len and (ui.mouseMoved or ui.mouseDown):
        ui.popupHi = i
      # (0.99.46: Lumen's list opens over its box, the chosen row where the press was: that press let
      # go in place picks nothing)
      let opened = comboPress.id == id and ui.released and
                   abs(ui.mx - comboPress.x) + abs(ui.my - comboPress.y) < dp(8)
      if ui.released: comboPress.id = 0
      if opened: discard
      elif ui.released and ui.popupHi >= 0 and st.anchor == 0 and
         not (finger() and longPressed()):
        sel = ui.popupHi
        result = true
        ui.popup = 0
    if dropKey() or (ui.key == KeyUp and AltPressed in ui.mods and not ui.keyUsed):
      # F4, Alt+Down, Alt+Up: closed, the item lit picked (as Windows does)
      if ui.popupHi >= 0 and ui.popupHi != sel:
        sel = ui.popupHi
        result = true
      ui.popup = 0
      ui.keyUsed = true
    case ui.key
    of KeyUp: ui.popupHi = max(0, ui.popupHi - 1); ui.keyUsed = true
    of KeyDown: ui.popupHi = min(items.len - 1, ui.popupHi + 1); ui.keyUsed = true
    of KeyPageUp: ui.popupHi = max(0, ui.popupHi - vis + 1); ui.keyUsed = true
    of KeyPageDown: ui.popupHi = min(items.len - 1, ui.popupHi + vis - 1); ui.keyUsed = true
    of KeyHome: ui.popupHi = 0; ui.keyUsed = true
    of KeyEnd: ui.popupHi = items.len - 1; ui.keyUsed = true
    of KeyEnter:
      if ui.popupHi >= 0:
        sel = ui.popupHi
        result = true
      ui.popup = 0
      ui.keyUsed = true
    of KeyEsc, KeyTab:
      ui.popup = 0
      ui.keyUsed = true
    else: discard
    if ui.typed.len > 0:
      # (letters typed: the item that starts with them, lit)
      ui.takesText = true
      let i = typeAheadPick(id, items, ui.popupHi)
      if i >= 0:
        ui.popupHi = i
        ui.keyUsed = true
      ui.typed = ""
    if ui.popupHi >= 0 and ui.keyUsed:
      scrollShow(id, off, ui.popupHi * rowH, (ui.popupHi + 1) * rowH, viewH, maxOff)
    elif ui.popupHi >= 0 and not scrolling(id) and not mouseIn(area):
      # (just opened: the current item in view at once)
      off = clamp(off, (ui.popupHi + 1) * rowH - viewH, ui.popupHi * rowH)
      off = clamp(off, 0, maxOff)
  scrollTick(id, off, maxOff)
  if gloss: discard          # (drawn above, under its scroll bar)
  else: dropFace(if glassLook(): r else: area)
  if bar and glassLook(): scrollBarPaint(id + 9, viewBar(r), true, off, maxOff, max(rowH, viewH - rowH))
  pushClip(inset(area, 1))
  let top = off div rowH
  for i in top ..< min(items.len, top + vis + 1):
    let ir = rect(area.x + 1, area.y + pad + i * rowH - off, area.w - 2, rowH)
    if lumen:
      # (0.99.46: WinUI's rows: a veil in from its edges, the accent's bar at the chosen one)
      let v = rect(ir.x + dp(4), ir.y + dp(2), ir.w - dp(8), ir.h - dp(4))
      if i == sel or i == ui.popupHi:
        roundRect(v, dpf(3), lumenColor(if i == ui.popupHi and ui.mouseDown: liSubtleDown else: liSubtleHot))
      if i == sel:
        let bh = dp(16)
        roundRect(rect(v.x, v.y + (v.h - bh) div 2, dp(3), bh), dpf(1.5), lumenAccent())
      if preview != nil:
        pushClip(ir)
        preview(i, ir, false)
        popClip()
      else: text(ir.x + dp(16), ir.y + (ir.h - FontH) div 2, tr(items[i]), th.text)
      continue
    if gloss and i > top and i != ui.popupHi and i - 1 != ui.popupHi:
      # (Gloss: a line between the rows)
      hline(ir.x, ir.y, ir.w, mixColor(th.field, th.fieldText, 0.12))
    if i == ui.popupHi: selectFill(ir)
    if preview != nil:
      pushClip(ir)
      preview(i, ir, i == ui.popupHi)
      popClip()
    elif gloss:
      # (bold, as a list's rows were; the one chosen with a check mark at its end)
      let ink = if i == ui.popupHi: selectInk() else: th.fieldText
      text(ir.x + dp(8), ir.y + (rowH - FontH) div 2, tr(items[i]), ink, style(bold = true))
      if i == sel:
        let k = float(max(dp(4), FontH div 4))
        let cx = float(ir.x + ir.w - dp(14))
        let cy = float(ir.y + ir.h div 2)
        let w = max(1.8, float(dp(2)))
        let ck = if i == ui.popupHi: ink else: glossDetail()
        checkStroke(cx, cy, k, w, ck)
    elif i == ui.popupHi:
      text(ir.x + 2, ir.y + (rowH - FontH) div 2, tr(items[i]), th.selectText)
    else:
      text(ir.x + 2, ir.y + (rowH - FontH) div 2, tr(items[i]), th.fieldText)
  popClip()
  if accessOn:
    # (the open list and the items it shows, the lit one focused; a screen
    # reader's press on one picks it)
    accessBegin(arList, id = id, r = area)
    for i in top ..< min(items.len, top + vis + 1):
      let iid = accessSubId(id, i)
      if accessPress != 0 and accessPress == iid:
        accessPress = 0
        sel = i
        result = true
        ui.popup = 0
        ui.redraw = true
      let k = accessNode(arListItem, tr(items[i]), id = iid,
                         r = rect(area.x + 1, area.y + pad + i * rowH - off, area.w - 2, rowH),
                         states = (if i == ui.popupHi: {asSelected} else: {}))
      accessItem(k, i + 1, items.len)
      if i == ui.popupHi: accessFocus(k)
    accessEnd()
  st.scrollY = off
  state(id) = st
  popLayer()

proc combo*(items: openArray[string]; sel: var int; w = 0;
            enabled = true; preview: ItemPreview = nil): bool {.discardable.} =
  ## A drop-down list bound to the selected index `sel`; `preview` draws
  ## its items in the list (a font's name in the font). With the focus:
  ## Enter, Alt+Down or F4 open it (F4, Alt+Up or Enter close it on
  ## the item lit; Esc without), Up / Down / Home / End pick, letters typed
  ## pick the item that starts with them (in the open list; in the closed
  ## one when Tab brought the focus -- a list clicked leaves the letters to
  ## the app's keys).
  var mw = 40
  # (0.99.17: the items' own words measured unless translated -- `tr` copied each one each frame)
  for it in items: mw = max(mw, if translating(): textWidth(tr(it)) else: textWidth(it))
  let r = place(if w > 0: w else: mw + SbW + 12, EditH)
  let id = idOf(sel, "combo")
  let open = ui.popup == id
  let hit = interact(id, r, enabled = enabled)
  if accessOn and enabled:
    if accessPressed == id and not open:
      # (a screen reader opened it)
      ui.popup = id
      ui.menuOpen = false
      ui.popupHi = sel
      ui.redraw = true
    if accessValueFor(id):
      for i, it in items:
        if tr(it) == accessSet.text or it == accessSet.text:
          if sel != i:
            sel = i
            result = true
          break
    accessNode(arComboBox, value = (if sel >= 0 and sel < items.len: tr(items[sel]) else: ""),
               id = id, r = r, states = offWhen(enabled) + {asExpandable} +
                                       (if open: {asExpanded} else: {}))
  if enabled:
    # a press opens it (a tap, with a finger: a finger may be scrolling)
    if not open and ((not finger() and hit.hover and ui.active == id and ui.pressed) or
                     (finger() and hit.clicked)):
      ui.popup = id
      ui.menuOpen = false
      ui.popupHi = sel
      ui.redraw = true
    # (Enter is its own while it has the focus: it opens the list, or picks
    # in it -- a default button drawn before it leaves Enter to it, #9)
    if hit.focused: ui.takesEnter = true
    if hit.focused and canInput() and not open:
      # (type-ahead when the keyboard brought the focus: a list clicked once
      # does not take the letters an app's keys of one letter are -- a
      # paint program's tools; no keyboard pops up on a touch screen)
      let ahead = ui.focusByKeys and not ui.touch
      if ahead: ui.takesText = true
      # (not Space, as in Windows: an app's Space -- a paint program's Hand
      # -- still works with a list focused)
      if not ui.keyUsed and ((ui.key == KeyDown and AltPressed in ui.mods) or ui.key == KeyF4 or
                             (ui.key == KeyEnter and ui.mods == {})):
        ui.popup = id
        ui.popupHi = sel
        ui.keyUsed = true
        ui.redraw = true
      elif ui.typed.len > 0 and ahead:
        let i = typeAheadPick(id, items, sel)
        if i >= 0 and i != sel:
          sel = i
          result = true
        ui.typed = ""
      elif ui.key == KeyUp and sel > 0:
        dec sel
        ui.keyUsed = true
        result = true
      elif ui.key == KeyDown and sel < items.len - 1:
        inc sel
        ui.keyUsed = true
        result = true
  let field = rect(r.x, r.y, r.w - SbW + 1, r.h)
  let btn = rect(r.x + r.w - SbW, r.y, SbW, r.h)
  var shown: string                # (the chosen one translated, while translating)
  var sp = addr shown
  if sel >= 0 and sel < items.len:
    if translating(): shown = tr(items[sel]) else: sp = unsafeAddr items[sel]
  template s: untyped = sp[]       # (0.99.17: the chosen one's words, not copied)
  let ty = r.y + (r.h - FontH) div 2
  if glassLook() or fieldStyle.styleOn:
    # (Glass: one rounded field, a chevron at its end; lit under the pointer, the highlight's
    # ring while open or with the keyboard; the app's `fieldStyle` in every look)
    if styledField(r, enabled, hit.focused or open, hot = hovered(r) and not open): discard
    elif lumenLook(): lumenButton(r, open or hit.down, enabled and hovered(r), enabled = enabled)
    else:
      fieldFace(r, if enabled and hovered(r) and not open: mixColor(th.field, th.light, 0.5) else: th.field,
                enabled, hit.focused or open)
    # (its words as far in as a text box's, its chevron in the middle of the capsule's round
    # end -- 0.93)
    let tx = r.x + (if lumenLook(): dp(12) else: max(dp(6), textInset(r)))
    let cap = if phoneLook() and not glossLook(): min(r.h div 2, r.w div 4) else: 0
    # (0.99.47: cut short with "..." before its chevron: in a box narrower than its words Lumen's ran
    # under it)
    let room = r.x + r.w - (if lumenLook(): dp(30) else: SbW + dp(2)) - tx
    pushClip(rect(tx - 2, r.y, r.w - SbW - (tx - 2 - r.x), r.h))
    if textWidth(s) <= room: text(tx, ty, s, if enabled: fieldInk() else: th.gray)
    else: text(tx, ty, ellipsizeKept(s, max(dp(8), room))[], if enabled: fieldInk() else: th.gray)
    popClip()
    let cx = if cap > 0: float(r.x + r.w - cap) else: float(btn.x + btn.w div 2)
    let cy = float(r.y + r.h div 2)
    let k = float(max(3, min(btn.w, r.h) div 5))
    let ink = if enabled: mixColor(fieldInk(), th.field, 0.25) else: th.gray
    if lumenLook(): lumenChevron(float(r.x + r.w) - dpf(19.5), cy + dpf(0.5), if enabled: secondaryText() else: th.gray)
    else:
      thickLine(cx - k, cy - k / 2, cx, cy + k / 2, 1.6, ink)
      thickLine(cx, cy + k / 2, cx + k, cy - k / 2, 1.6, ink)
    if lumenLook() and hit.focused and not open: focusDots(r)
  else:
    fill(field, th.field)
    fieldFrame(field, enabled)
    if hit.focused and not open:
      let tr = rect(field.x + 2, field.y + 2, field.w - 4, field.h - 4)
      fill(tr, th.select)
      text(field.x + 4, ty, s, th.selectText)
      dots(tr, th.selectText)
    else:
      text(field.x + 4, ty, s, if enabled: fieldInk() else: th.gray)
    let pressedBtn = open
    buttonFace(btn, pressedBtn, rounded = false, bevel = 1,
               hot = enabled and hovered(r))
  # (the wheel over it while it has the focus: the one before or after, as Windows' drop-down
  # lists do -- not when it hasn't, so a page scrolled past it never changes it)
  if enabled and hit.focused and canInput() and not open and items.len > 0 and mouseIn(r) and
     wheeled() and not ui.wheelUsed:
    ui.wheelUsed = true
    let to = clamp(sel - ui.wheel, 0, items.high)
    if to != sel:
      sel = to
      result = true
  # (Home / End pick the first / last when it is closed)
  if enabled and hit.focused and canInput() and not open and items.len > 0 and
     ui.key in {KeyHome, KeyEnd} and not ui.keyUsed:
    let to = if ui.key == KeyHome: 0 else: items.high
    if to != sel:
      sel = to
      result = true
    ui.keyUsed = true
  if not glassLook():
    let o = if open: 1 else: 0
    let c = if enabled: th.frame else: th.gray
    arrow(btn.x + btn.w div 2 + o, btn.y + btn.h div 2 - 2 + o, dDown, c)
    hline(btn.x + btn.w div 2 - 3 + o, btn.y + btn.h div 2 + 3 + o, 7, c)
  if ui.popup == id:
    let room = popupRoom(r)
    let foot = room.y + room.h
    let vis = min(min(items.len, 8), max(3, (room.h - dp(8)) div ItemH))
    # (Gloss: a popover's frame and arrow between it and the box)
    let gap = if glossLook(): glossMenuEdge() + max(6, dp(9)) + dp(2) elif glassLook(): dp(3) else: 0
    var pr = rect(r.x, r.y + r.h - 1 + gap, r.w, vis * ItemH + 2)
    var up = true
    var over = false
    if pr.y + pr.h + glossMenuEdge() > foot:
      pr.y = r.y - pr.h + 1 - gap
      up = false
      if pr.y < room.y:
        # (0.99.56: no room over it either -- half of a foldable, a low window --: on the box, as far down as
        # there is; it had gone over the window's top)
        pr.y = max(room.y, foot - pr.h - glossMenuEdge())
        over = true
    if lumenLook():
      # (0.99.46: as WinUI's -- over the box, its chosen row on it, kept in the window)
      let rows = min(min(items.len, 12), max(3, (room.h - dp(16)) div comboRowH()))
      let ph = rows * comboRowH() + 2 * dp(4)
      pr = rect(r.x, r.y + r.h div 2 - dp(4) - (comboRowH() + 1) div 2 - comboRowH() * clamp(sel, 0, max(0, rows - 1)), r.w, ph)
      pr.y = clamp(pr.y, room.y + dp(4), max(room.y + dp(4), foot - ph - dp(4)))
      over = true
    if over and not open: comboPress = (id + 17, ui.mx, ui.my)
    if popupList(id + 17, pr, items, sel, preview, if glossLook() and not over: r.x + r.w div 2 else: -1, up):
      result = true

# ---- values -------------------------------------------------------------------

proc sliderTicks*(ticks: int): int {.inline.} =
  ## (0.99.49) The marks under a slider: `ticks` as given, else (-1) 3.1's ten in Classic and none in
  ## the newer looks, whose sliders have none.
  if ticks >= 0: ticks elif glassLook(): 0 else: 10

proc pressedTwice*(id: Id): bool =
  ## (0.99.52; for a control of your own that is dragged) The control `id` was pressed twice quickly, just now:
  ## the drag its second press began is over.
  if ui.active == id and ui.pressed and ui.clicks >= 2:
    ui.active = 0
    result = true

proc slider*(v: var int; lo, hi: int; w = 0; ticks = -1;
             enabled = true; usual = low(int)): bool {.discardable.} =
  ## A track bar bound to `v` in `lo..hi`; arrows, PgUp/PgDn, Home/End.
  ## On touch screens the thumb is large enough for a finger, and a swipe up or down that starts on it
  ## scrolls the page (0.99.52). `ticks`: so many marks under it; 0
  ## none; not given, ten in Classic, none in the newer looks. `usual` (0.99.52): what two quick
  ## presses on it bring back -- a balance's middle, an effect's own value; not given, nothing.
  let ticks = sliderTicks(ticks)
  let st = lookTinted(sliderStyle, 3)
  let own = st.styleDraws                         # (0.99.51: `keepLook`: the look draws it, in the style's colors)
  let liquid = liquidLook() and not own
  let tw = if liquid: dp(if fingers(): 38 else: 24) elif fingers() or lumenLook(): dp(20) else: dp(11)   # the thumb
  let tht = if liquid: dp(if fingers(): 24 else: 16) elif fingers(): dp(26) elif lumenLook(): dp(24) else: dp(18)
  let tick = if ticks > 0: dp(5) else: 0
  var r = place(if w > 0: w else: 0, max(tht + tick + dp(2), FontH + 8), fill = w <= 0)
  let id = idOf(v, "slider")
  let hit = interact(id, r, enabled = enabled)
  if tick == 0 and glassLook():
    # (0.99.46: no marks under it: its bar in the middle of its line, level with the words beside it)
    let top = max(0, r.h - tht) div 2
    r = rect(r.x, r.y + top, r.w, r.h - top)
  let span = max(1, hi - lo)
  # (0.99.46, iOS's: a bar 6 high from end to end, a white capsule 38 by 24 on it)
  let thick = if liquid: dp(if fingers(): 6 else: 4) else: dp(4)
  let chan = rect(r.x + tw div 2, r.y + tht div 2 - thick div 2, max(1, r.w - tw), thick)
  let travel = max(1, chan.w)
  var nv = v
  if enabled:
    if usual in lo .. hi and pressedTwice(id): nv = usual
    elif hit.dragsAlong(id): nv = lo + ((ui.mx - chan.x) * span + travel div 2) div travel
    if hit.focused and canInput() and mouseIn(r) and wheeled() and not ui.wheelUsed:
      ui.wheelUsed = true                         # (the wheel: only when focused,
      nv += ui.wheel * max(1, span div 20)        #  so scrolling a page never moves it)
    if hit.focused and canInput():
      let big = max(1, span div 10)
      case wayKey()
      of KeyLeft, KeyDown: dec nv; ui.keyUsed = true
      of KeyRight, KeyUp: inc nv; ui.keyUsed = true
      of KeyPageDown: nv -= big; ui.keyUsed = true
      of KeyPageUp: nv += big; ui.keyUsed = true
      of KeyHome: nv = lo; ui.keyUsed = true
      of KeyEnd: nv = hi; ui.keyUsed = true
      else: discard
  if accessOn and enabled and accessValueFor(id):
    nv = int(round(accessSet.num))
  nv = clamp(nv, lo, hi)
  if nv != v:
    v = nv
    result = true
  if accessOn:
    let k = accessNode(arSlider, value = $v, id = id, r = r, states = offWhen(enabled))
    accessRange(k, lo.float, hi.float, v.float, 1.0)
  let cx = chan.x + (clamp(v, lo, hi) - lo) * travel div span
  let thumb = rect(cx - tw div 2, r.y, tw, tht)
  let tint = if st.keepLook: st.knob.color else: Color()
  let track = if st.keepLook: st.face else: Paint()
  let accentWas = ui.theme.accent
  if st.keepLook and st.selected.color.a != 0: ui.theme.accent = st.selected.color
  if own:
    # (drawn in the app's style, `sliderStyle`: its face the track, filled up to the knob in its
    # selected paint)
    let s = st
    let tk = dp(6)
    let tr = rect(chan.x - tk div 2, r.y + tht div 2 - tk div 2, chan.w + tk, tk)
    var ts = s
    ts.border = Color()            # (0.99.44: its line is the knob's ring, not the track's)
    styledFace(ts, tr)
    if enabled and cx > chan.x:
      var fs = s
      fs.shadow = 0
      fs.border = Color()
      styledFace(fs, rect(tr.x, tr.y, cx - tr.x + tk div 2, tr.h), chosen = true)
    let kd = min(tht, tw + dp(8))
    styledKnob(s, float(cx), float(r.y + tht div 2), float(kd) / 2, hit.down)
  elif lumenLook():
    # (0.99.46: WinUI's: 4 high, the accent up to a white knob with a dot of it)
    lumenTrack(rect(chan.x - dp(9), r.y, chan.w + dp(18), tht), cx - chan.x + dp(9), enabled, track.color)
    lumenThumb(float(cx), float(r.y + tht div 2), uint32(id), enabled and hovered(r), hit.down, enabled, tint)
  elif glossLook():
    # (as phones had it then: a track cut in, blue up to a round white knob, light after it)
    # (iOS 6's: a track 9 high cut in -- blue darker at its top up to the knob, gray to white
    # after it, a shadow inside along its top --, a round knob gray at its top to white at its
    # foot, a dark line round it and a light one inside its top)
    let dark = onDark()
    let tk = if fingers(): dp(9) else: dp(7)
    let tr = rect(chan.x - tk div 2, r.y + tht div 2 - tk div 2, chan.w + tk, tk)
    let trad = float(tk) / 2
    let ti = inset(tr, 1)
    pushClip(rect(tr.x, tr.y, max(0, cx - tr.x), tr.h))
    if enabled:
      roundRectShaded(tr, trad, glossTint(color(30, 56, 107)), glossTint(color(97, 128, 183)))
      roundRectShaded(ti, trad - 1, glossTint(color(46, 89, 168)), glossTint(color(109, 159, 232)))
    else:
      roundRectShaded(tr, trad, color(120, 120, 120), color(160, 160, 160))
      roundRectShaded(ti, trad - 1, color(150, 150, 150), color(200, 200, 200))
    popClip()
    pushClip(rect(cx, tr.y, max(0, tr.x + tr.w - cx), tr.h))
    if track.color.a != 0:
      let c = solidOver(track.color, th.window)
      roundRect(tr, trad, mixColor(c, black, 0.4))
      roundRect(ti, trad - 1, c)
    elif dark:
      roundRect(tr, trad, black)
      roundRectShaded(ti, trad - 1, color(30, 30, 34), color(70, 72, 78))
    else:
      roundRectShaded(tr, trad, color(130, 130, 130), color(172, 172, 172))
      roundRectShaded(ti, trad - 1, color(184, 184, 184), white)
    popClip()
    glossTopShade(ti, trad - 1, [51])
    let kd = if fingers(): dp(23) else: dp(17)
    let kcx = float(cx)
    let kcy = float(r.y + tht div 2)
    disc(kcx, kcy + 1.5, float(kd) / 2, withAlpha(black, 77))
    disc(kcx, kcy, float(kd) / 2, if dark: black else: color(60, 60, 60))
    if tint.a != 0:
      discShaded(kcx, kcy, float(kd) / 2 - 1, mixColor(tint, black, if hit.down: 0.34 else: 0.24), mixColor(tint, white, 0.35))
    elif hit.down: discShaded(kcx, kcy, float(kd) / 2 - 1, color(140, 140, 140), color(228, 228, 228))
    else: discShaded(kcx, kcy, float(kd) / 2 - 1, color(166, 166, 166), color(252, 252, 252))
    pushClip(rect(int(kcx) - kd, int(kcy) - kd, 2 * kd, kd div 2))
    ring(kcx, kcy, float(kd) / 2 - 1, 1, withAlpha(white, 178))
    popClip()
  elif glassLook():
    # (a slim track, filled in the highlight up to a round knob of glass)
    let tr = if liquid: rect(r.x, chan.y, r.w, chan.h) else: rect(chan.x, chan.y, chan.w, chan.h)
    if track.color.a != 0: fillPaint(tr, float(tr.h) / 2, track)
    elif liquid: roundRect(tr, float(tr.h) / 2, withAlpha(color(120, 120, 128), if onDark(): 64 else: 47))
    else: glassWell(tr, float(tr.h) / 2, mixColor(th.window, th.text, 0.12))
    if enabled and cx > tr.x:
      let done = rect(tr.x, chan.y, cx - tr.x + tr.h div 2, tr.h)
      if st.keepLook and st.selected.to.a != 0: fillPaint(done, float(tr.h) / 2, st.selected)
      else: glassAccent(done, float(tr.h) / 2)
    let kd = min(tht, tw + dp(6))
    let knob = if liquid: rect(cx - tw div 2, r.y, tw, tht) else: rect(cx - kd div 2, r.y + (tht - kd) div 2, kd, kd)
    if glassFx() and ui.active == id and ui.mouseDown: glassKnob(knob, true, enabled, tint)
    elif onMaterialNow() or flatLook() or liquidLook() or tint.a != 0:   # (white on the material, as a switch's; Harmony's; 0.99.44: Liquid Glass's oblong one)
      glassKnob(knob, hit.down, enabled, tint)
    else: glassFace(knob, hit.down, enabled and hovered(thumb), radius = float(kd) / 2)
  else:
    sunken(chan)
    if track.color.a != 0: fill(inset(chan, 1), track.color)
    hline(chan.x + 1, chan.y + 1, chan.w - 2, th.frame)
    if tint.a != 0: tintedFace(thumb, tint, hit.down)
    else:
      buttonFace(thumb, hit.down, rounded = false, bevel = 1,
                 hot = enabled and hovered(thumb))
  ui.theme.accent = accentWas
  if ticks > 0:
    for i in 0 .. ticks:
      vline(chan.x + i * travel div ticks, r.y + tht + dp(2), dp(3),
            if not enabled: th.gray elif glassLook(): hereMuted() else: th.text)
  if hit.focused: focusDots(rect(r.x, r.y - 1, r.w, r.h + 2))

proc progressFace(r: Rect; f: float; showText = true)

proc progress*(value: float; w = 0; showText = true) =
  ## A progress bar, `value` from 0.0 to 1.0, with the percentage.
  let r = place(if w > 0: w else: 0, max(dp(18), FontH + 4), fill = w <= 0)
  ui.lastId = 0
  ui.lastRect = r
  let f = if value.isNaN: 0.0 else: clamp(value, 0.0, 1.0)
  if accessOn:
    let k = accessNode(arProgressBar, value = $int(f * 100.0 + 0.5) & "%", id = 0, r = r)
    accessRange(k, 0, 100, f * 100.0, 1.0)
  progressFace(r, f, showText)

proc progressFace(r: Rect; f: float; showText = true) =
  ## What `progress` draws, in `r`: the look's bar, `f` of it done, with the percentage.
  if progressStyle.styleOn:
    # (the app's `progressStyle`, 0.99.43: its track, what is done in `selected`, the percentage
    # after it in its ink)
    let ps = progressStyle
    var tw = 0
    if showText:
      numBuf.setLen(0)
      numBuf.addInt int(f * 100.0 + 0.5)
      numBuf.add '%'
      tw = textWidth("100%", ps.text) + dp(8)
    let bh = max(dp(8), min(r.h, dp(10)))
    let track = rect(r.x, r.y + (r.h - bh) div 2, max(bh, r.w - tw), bh)
    let rad = styleRadius(ps, track)
    fillPaint(track, rad, ps.face)
    let fw = int(float(track.w) * f + 0.5)
    if fw > 0:
      fillPaint(rect(track.x, track.y, max(if rad > 0: bh else: 1, fw), bh), rad,
                if ps.selected.color.a != 0: ps.selected else: paint(accentColor()))
    if ps.border.a != 0: roundFrame(track, rad, max(1.0, dpf(if ps.borderWidth > 0: ps.borderWidth else: 1.0)), ps.border)
    if showText:
      text(track.x + track.w + dp(8), r.y + (r.h - lineHeight(ps.text)) div 2, numBuf, readsHere(styledInk(ps)), ps.text)
    return
  if lumenLook():
    # (0.99.46: WinUI's: a line one pixel high, three of the accent; the percentage after it)
    var tw = 0
    if showText:
      numBuf.setLen(0)
      numBuf.addInt int(f * 100.0 + 0.5)
      numBuf.add '%'
      tw = textWidth("100%") + dp(12)
    lumenProgress(rect(r.x, r.y, max(dp(8), r.w - tw), r.h), f)
    if showText: text(r.x + r.w - tw + dp(12), r.y + (r.h - FontH) div 2, numBuf, hereMuted())
    return
  if liquidLook() or flatLook():
    # (0.99.44, Liquid Glass: a slim track of the quiet gray, what is done in the highlight, the
    # percentage after it; 0.99.49: Harmony's too, which was as thick as a button)
    var tw = 0
    if showText:
      numBuf.setLen(0)
      numBuf.addInt int(f * 100.0 + 0.5)
      numBuf.add '%'
      tw = textWidth("100%") + dp(8)
    let bh = dp(6)
    let track = rect(r.x, r.y + (r.h - bh) div 2, max(bh, r.w - tw), bh)
    roundRect(track, float(bh) / 2, liquidFill(th.window))
    let fw = int(float(track.w) * f + 0.5)
    if fw > 0: roundRect(rect(track.x, track.y, max(bh, fw), bh), float(bh) / 2, accentColor())
    if showText: text(track.x + track.w + dp(8), r.y + (r.h - FontH) div 2, numBuf, hereMuted())
    return
  if glossLook():
    # (Gloss: the thin bar of its time -- a gray track cut in, the blue part lit from above --,
    # the percentage after it)
    var tw = 0
    if showText:
      numBuf.setLen(0)
      numBuf.addInt int(f * 100.0 + 0.5)
      numBuf.add '%'
      tw = textWidth("100%") + dp(8)
    let bh = max(dp(9), 7)
    let track = rect(r.x, r.y + (r.h - bh) div 2, max(bh, r.w - tw), bh)
    let rad = float(bh) / 2
    let dark = onDark()
    roundRect(track, rad, if dark: black else: color(132, 136, 144))
    roundRectShaded(inset(track, 1), rad - 1, if dark: color(30, 30, 34) else: color(196, 198, 204),
                    if dark: color(70, 70, 76) else: color(248, 248, 250))
    let fw = int(float(track.w) * f + 0.5)
    if fw > 0:
      let bar = rect(track.x, track.y, max(bh, fw), bh)
      roundRect(bar, rad, glossTone(0.88, 0.63))
      glossTwoTone(inset(bar, 1), rad - 1, glossTone(0.52, 0.98), glossTone(0.72, 0.93),
                   glossTone(0.82, 0.88), glossTone(0.85, 0.81))
    if showText:
      text(track.x + track.w + dp(8), r.y + (r.h - FontH) div 2, numBuf,
           if inkSurface() != isWindow: hereMuted() elif dark: th.text else: glossTone(0.30, 0.42))   # (the window's)
    return
  let inner = inset(r, 1)
  let done = rect(inner.x, inner.y, int(inner.w.float * f + 0.5), inner.h)
  if glassLook():
    # (a rounded well, filled in the highlight, lit from above)
    glassWell(r, glassRadius(r))
    if done.w > 0:
      let bar = rect(r.x, r.y, max(r.h, done.w + 1), r.h)
      if glossLook():
        # (Gloss: the blue bar of its time, its top half shining)
        tintedFace(bar, glossTint(color(32, 116, 230)), radius = glassRadius(r))
      else: glassAccent(bar, glassRadius(r))
  else:
    fill(inner, th.field)
    fill(done, th.select)
    box(r, th.edge)
  if showText:
    # (in a buffer used again: a frame takes no memory for it)
    numBuf.setLen(0)
    numBuf.addInt int(f * 100.0 + 0.5)
    numBuf.add '%'
    template s: untyped = numBuf
    # (its digits all as wide: as it climbs, "9%" to "10%" does not jump about -- 0.94)
    let tx = r.x + (r.w - tabularWidth(s)) div 2
    let ty = r.y + (r.h - FontH) div 2
    pushClip(rect(done.x + done.w, inner.y, inner.w - done.w, inner.h))
    drawTabular(tx, ty, s, if glassLook(): readsOn(th.select, mixColor(th.window, th.text, 0.12)) else: th.select)
    popClip()
    pushClip(done)
    if glossLook():
      # (Gloss: on the striped bar, the label pressed in: a darker line under it)
      drawTabular(tx, ty - 1, s, withAlpha(black, 110))
    drawTabular(tx, ty, s, th.selectText)
    popClip()

proc busyInLook(elapsed: int; cancel: var Rect): bool {.nimcall.} =
  ## (0.99.59, `busyBoxDraws`) The busy box in the newer looks: a card of the look's -- its face and corners --, what
  ## is being done, the look's bar as far as it is, or a light crossing it, the seconds, and Cancel. 3.1's own box
  ## stays the Classic look's.
  if not glassLook(): return false
  let pad = dp(20)
  let pic = busyPicture
  let picH = if pic != nil and pic.w > 0 and pic.h > 0: min(dp(180), ui.h div 3) else: 0
  let canStop = busyCancelDepth > 0
  let st = style(bold = true)
  let bw = min(ui.w - dp(24), dp(320))
  let lineH = lineHeight(st)
  let bh = 2 * pad + lineH + dp(12) + dp(10) + (if picH > 0: picH + dp(14) else: 0) + (if canStop: dp(14) + CtrlH else: 0)
  let r = rect((ui.w - bw) div 2, (ui.h - bh) div 2, bw, bh)
  var stop = Rect()
  overlayNow(inset(r, -2), proc () =
    let rad = if lumenLook(): lumenRadius(r, true) elif flatLook(): float(dp(20)) elif liquidLook(): float(dp(26))
              else: float(dp(12))
    let face = th.field
    # (its line in one solid color: the box is drawn over itself again and again, and a see-through one grew dark)
    roundRect(inset(r, -1), rad + 1, mixColor(face, th.text, if glossLook(): 0.45 else: 0.16))
    roundRect(r, rad, face)
    var y = r.y + pad
    let x = r.x + pad
    let w = r.w - 2 * pad
    if picH > 0:
      let k = min(w / pic.w, picH / pic.h)
      let (pw, ph) = (max(1, int(float(pic.w) * k)), max(1, int(float(pic.h) * k)))
      drawBitmap(rect(x + (w - pw) div 2, y + (picH - ph) div 2, pw, ph), pic)
      y += picH + dp(14)
    let secs = $(elapsed div 1000) & " s"
    let sw = textWidth(secs)
    text(x + w - sw, y, secs, mixColor(th.text, face, 0.4))
    text(x, y, ellipsize(if busyLabel.len > 0: busyLabel else: tr("Working"), w - sw - dp(12), st), th.text, st)
    y += lineH + dp(12)
    let bar = rect(x, y, w, dp(10))
    if busyFraction >= 0: progressFace(bar, clamp(busyFraction, 0.0, 1.0), showText = false)
    else:
      # (as far as nobody knows: a light crossing the track, as `busyBar`'s)
      let track = rect(x, y + dp(3), w, dp(4))
      let one = track.w div 3
      let at = float(elapsed mod 1100) / 1100
      roundRect(track, float(track.h) / 2, withAlpha(accentColor(), 40))
      pushClip(track)
      roundRect(rect(track.x - one + int(float(track.w + one) * at * at * (3 - 2 * at)), track.y, one, track.h),
                float(track.h) / 2, accentColor())
      popClip()
    if canStop:
      let label = tr("Cancel")
      let cw = max(dp(76), labelWidth(label) + dp(28))
      stop = rect(r.x + r.w - pad - cw, bar.y + bar.h + dp(14), cw, CtrlH)
      buttonFace(stop, false)
      drawLabel(stop.x + (cw - labelWidth(label)) div 2, stop.y + (stop.h - FontH) div 2, label, th.text))
  cancel = stop
  true

when not defined(retroTiny): busyBoxDraws = busyInLook

type SumReader = object
  t: string
  i: int
  bad: bool

proc sumExpr(r: var SumReader): float

proc sumAtom(r: var SumReader): float =
  if r.i < r.t.len and r.t[r.i] in {'-', '+'}:
    let neg = r.t[r.i] == '-'
    inc r.i
    let x = r.sumAtom()
    return (if neg: -x else: x)
  if r.i < r.t.len and r.t[r.i] == '(':
    inc r.i
    result = r.sumExpr()
    if r.i < r.t.len and r.t[r.i] == ')': inc r.i else: r.bad = true
    return
  let st = r.i
  while r.i < r.t.len and r.t[r.i] in {'0'..'9', '.'}: inc r.i
  if r.i == st:
    r.bad = true
    return 0
  try: result = parseFloat(r.t[st ..< r.i])
  except ValueError: r.bad = true

proc sumTerm(r: var SumReader): float =
  result = r.sumAtom()
  while not r.bad and r.i < r.t.len and r.t[r.i] in {'*', '/'}:
    let op = r.t[r.i]
    inc r.i
    let y = r.sumAtom()
    if op == '*': result *= y
    elif y == 0: r.bad = true
    else: result /= y

proc sumExpr(r: var SumReader): float =
  result = r.sumTerm()
  while not r.bad and r.i < r.t.len and r.t[r.i] in {'+', '-'}:
    let op = r.t[r.i]
    inc r.i
    let y = r.sumTerm()
    if op == '+': result += y else: result -= y

proc evalNumber*(s: string; v: var float): bool =
  ## A number typed, or a little sum that makes one -- "1200/2", "40+15",
  ## "3*(8-2)", "-2.5" -- into `v` (as a photo editor's fields take them): + - * /,
  ## brackets, decimals, spaces; thousands separators (",") ignored. False (`v`
  ## left alone) when it is not one yet ("12*"), divides by nothing, or is too big.
  var r = SumReader()
  for c in s:
    if c notin {' ', ','}: r.t.add c
  if r.t.len == 0: return false
  let x = r.sumExpr()
  if r.bad or r.i != r.t.len or classify(x) in {fcNan, fcInf, fcNegInf}: return false
  v = x
  true

const NumberSumChars* = {'0'..'9', '-', '+', '*', '/', '(', ')', ' '}
  ## (what a number box takes: digits and a little sum's signs)

proc spinBox(v: var int; lo, hi, w, step: int; enabled: bool; h, uiFontH: int;
             wrap = false): bool =
  let r = place(w, styledH(h, EditH, uiFontH))
  let id = idOf(v, "spin")
  var st: WState
  swap(st, state(id))         # (taken out and put back: no copy of its text)
  let editId = id + 31
  if ui.focus != editId:
    # (the number as text only when it changed: a frame takes no memory)
    numBuf.setLen(0)
    numBuf.addInt v
    if st.buf != numBuf: st.buf = numBuf
  var nv = v
  # the arrows: finger-sized on touch, and as wide as a tall box asks
  # (0.99.46, Lumen: WinUI's -- one box, its two chevrons side by side in it; one over the other
  # in a narrow one)
  let lumen = lumenLook() and not fieldStyle.styleOn
  let wide = lumen and r.w >= dp(124)
  let aw = if wide: 2 * dp(34) elif lumen: dp(26) else: max(if fingers(): dp(26) else: dp(16), r.h * 2 div 3)
  let ups = if wide: rect(r.x + r.w - aw, r.y, aw div 2, r.h) else: rect(r.x + r.w - aw, r.y, aw, r.h div 2 + 1)
  let downs = if wide: rect(r.x + r.w - aw div 2, r.y, aw div 2, r.h)
              else: rect(r.x + r.w - aw, r.y + r.h div 2, aw, r.h - r.h div 2)
  if lumen: lumenField(r, ui.focus == editId, enabled and hovered(r), enabled)
  let inL = if lumen: dp(8) else: 0
  if editAt(editId, st.buf, rect(r.x + inL, r.y, r.w - aw + 1 - inL, r.h), false, false,
             enabled, NumberSumChars, frameless = lumen):
    var x: float
    if evalNumber(st.buf, x) and abs(x) < 1e15: nv = int(round(x))
  let typedV = nv
  if enabled and canInput():
    if ui.focus == editId:
      if keyHit(KeyUp): nv += step
      if keyHit(KeyDown): nv -= step
      if keyHit(KeyPageUp): nv += step * 10
      if keyHit(KeyPageDown): nv -= step * 10
      if mouseIn(r) and wheeled() and not ui.wheelUsed:
        ui.wheelUsed = true
        nv += ui.wheel * step
    for i, b in [ups, downs]:
      let bid = id + 40 + i.uint32
      if takePressIn(b):
        ui.active = bid
        nv += (if i == 0: step else: -step)
        repeatAt = ui.now + 400
      elif ui.active == bid and ui.mouseDown:
        if ui.now >= repeatAt:
          if mouseIn(b): nv += (if i == 0: step else: -step)
          repeatAt = ui.now + 50
        wakeIn(repeatAt - ui.now)
  if wrap and nv != typedV:
    # (stepped past an end: round to the other, as a clock's minutes do)
    if nv > hi: nv = lo
    elif nv < lo: nv = hi
  nv = clamp(nv, lo, hi)
  if nv != v:
    v = nv
    st.buf = $v
    result = true
  swap(state(id), st)
  if accessOn:
    # (one node for the box and its arrows, named as its text box was: by
    # the label before it; a value a screen reader puts comes through the box)
    var nm {.global.}: string            # (0.99.16: made in a room kept)
    var vt {.global.}: string
    nm.setLen(0)
    if accessTree.len > 0 and accessTree[^1].id == uint32(editId):
      nm.add accessTree[^1].name
      accessDropLast()
    vt.setLen(0)
    vt.addInt v
    let k = accessNode(arSpinButton, nm, value = vt, id = editId, r = r, states = offWhen(enabled))
    accessRange(k, lo.float, hi.float, v.float, step.float)
  if lumen:
    for i, b in [ups, downs]:
      let f = if wide: rect(b.x + dp(1), b.y + dp(4), b.w - dp(5), b.h - dp(8)) else: rect(b.x, b.y + dp(2), b.w - dp(3), b.h - dp(3))
      lumenSubtle(f, enabled and hovered(b), ui.active == id + 40 + i.uint32 and ui.mouseDown)
      let k = if wide: dpf(4.4) else: dpf(3.5)
      let (cx, cy) = (float(f.x) + float(f.w) / 2, float(f.y) + float(f.h) / 2)
      let d = if i == 0: -1.0 else: 1.0
      let ink = if enabled: secondaryText() else: th.gray
      thickLine(cx - k, cy - d * k / 2, cx, cy + d * k / 2, max(1.0, dpf(1)), ink)
      thickLine(cx, cy + d * k / 2, cx + k, cy - d * k / 2, max(1.0, dpf(1)), ink)
  elif glassLook():
    # (Glass: a stepper of glass beside the field, a chevron each way, a hairline between)
    let sr = rect(ups.x + dp(2), r.y, aw - dp(2), r.h)
    glassFace(sr, false, enabled and hovered(sr), radius = float(min(dp(7), sr.w div 2)), shadow = false)
    for i, b in [ups, downs]:
      let half = if i == 0: rect(sr.x + 1, sr.y + 1, sr.w - 2, sr.h div 2 - 1)
                 else: rect(sr.x + 1, sr.y + sr.h div 2, sr.w - 2, sr.h - sr.h div 2 - 1)
      if ui.active == id + 40 + i.uint32 and ui.mouseDown and mouseIn(b):
        fill(half, withAlpha(color(0, 0, 0), if onDark(): 50 else: 22))
      let cx = float(half.x + half.w div 2)
      let cy = float(half.y + half.h div 2)
      let k = float(max(2, min(half.w, half.h * 2) div 6))
      let ink = if enabled: mixColor(th.text, th.face, 0.2) else: th.gray
      let d = if i == 0: -1.0 else: 1.0
      thickLine(cx - k, cy - d * k / 2, cx, cy + d * k / 2, 1.5, ink)
      thickLine(cx, cy + d * k / 2, cx + k, cy - d * k / 2, 1.5, ink)
    hline(sr.x + dp(3), sr.y + sr.h div 2, sr.w - 2 * dp(3), glassHair())
  else:
    for i, b in [ups, downs]:
      let pr = ui.active == id + 40 + i.uint32 and ui.mouseDown and mouseIn(b)
      buttonFace(b, pr, rounded = false, bevel = 1)
      let o = if pr: 1 else: 0
      arrow(b.x + b.w div 2 + o, b.y + b.h div 2 + o, if i == 0: dUp else: dDown,
            if enabled: th.frame else: th.gray, max(3, b.h div 4))
  ui.lastId = editId
  ui.lastRect = r

proc spin*(v: var int; lo, hi: int; w = 80; step = 1;
           enabled = true; h = 0; style = TextStyle(); wrap = false): bool {.discardable.} =
  ## A number box with up and down arrows bound to `v` in `lo..hi`: type a
  ## number (or a little sum: "1200/2", `evalNumber`), click or hold the arrows, or with the
  ## focus Up / Down (`step`), Page Up / Page Down (ten steps) and the wheel. `style`: its
  ## digits' (`style(size = 1.6, bold = true)`); the box and its arrows grow with
  ## them, or to `h`. `wrap`: stepping past an end goes round to the other (minutes, a
  ## month's days, degrees); typed, it stops at the end.
  let uiFontH = FontH
  if not ui.nextKeyboard.set: textKeyboard(if lo < 0: kbDecimal else: kbNumber)   # (digits)
  withTextStyle(style):
    result = spinBox(v, lo, hi, w, step, enabled, h, uiFontH, wrap)

proc numberText(v: float; decimals: int): string =
  ## (a number shown with at most `decimals` places, none when it is whole: "12", "10.5")
  let d = clamp(decimals, 0, 6)
  result = formatFloat(v, ffDecimal, d)
  if '.' in result:
    result = result.strip(leading = false, chars = {'0'})
    if result.endsWith("."): result.setLen(result.len - 1)
  if result == "-0": result = "0"

proc numberSpin*(v: var float; lo, hi: float; step = 1.0; decimals = 1; w = 90;
                 sizes: openArray[float] = []; enabled = true; wrap = false): bool {.discardable.} =
  ## A number box with up and down arrows for a number with decimals -- a type size in points, a
  ## length in millimeters -- and, with `sizes`, a list of the usual ones beside it, as a font's
  ## size box has (8, 9, 10, 12, 14, 18, 24...). Type a number (or a little sum: "12*1.5",
  ## `evalNumber`), click or hold the arrows (`step`), Up / Down with the focus (Page Up / Page
  ## Down: ten steps), the wheel, or pick one from the list (its arrow, Alt+Down, F4). It shows at
  ## most `decimals` places, none for a whole number ("12", "10.5"); true when `v` changed. It is
  ## known by its place among the number spins of its id scope (`pushId` tells them apart), so
  ## `v` may be a local made from the app's value each frame -- a size in points from pixels.
  ## `wrap`: stepping past an end goes round to the other (an angle: 359 -> 0).
  let r = place(w, EditH)
  let id = idOfLabel("numspin", "")
  let editId = id + 31
  let listId = id + 50
  var st: WState
  swap(st, state(id))
  if ui.focus != editId:
    let t = numberText(v, decimals)
    if st.buf != t: st.buf = t
  var nv = v
  let aw = max(if fingers(): dp(26) else: dp(16), r.h * 2 div 3)
  let lw = if sizes.len > 0: SbW else: 0
  let ups = rect(r.x + r.w - aw, r.y, aw, r.h div 2 + 1)
  let downs = rect(r.x + r.w - aw, r.y + r.h div 2, aw, r.h - r.h div 2)
  let lb = rect(r.x + r.w - aw - lw, r.y, lw, r.h)
  # (0.99.46, Lumen: one box, its chevrons in it)
  let lumen = lumenLook() and not fieldStyle.styleOn
  let inL = if lumen: dp(8) else: 0
  if lumen: lumenField(r, ui.focus == editId, enabled and hovered(r), enabled)
  let field = rect(r.x + inL, r.y, r.w - aw - lw + 1 - inL, r.h)
  if not ui.nextKeyboard.set: textKeyboard(kbDecimal)
  if editAt(editId, st.buf, field, false, false, enabled, NumberSumChars + {'.', ','}, frameless = lumen):
    var x: float
    if evalNumber(st.buf.replace(',', '.'), x) and abs(x) < 1e15: nv = x
  let typedV = nv
  let open = ui.popup == listId
  if enabled and canInput():
    if ui.focus == editId:
      if keyHit(KeyUp): nv += step
      if keyHit(KeyDown): nv -= step
      if keyHit(KeyPageUp): nv += step * 10
      if keyHit(KeyPageDown): nv -= step * 10
      if sizes.len > 0 and not open and dropKey():
        ui.popup = listId
        ui.menuOpen = false
        ui.redraw = true
      if mouseIn(r) and wheeled() and not ui.wheelUsed:
        ui.wheelUsed = true
        nv += float(ui.wheel) * step
    for i, b in [ups, downs]:
      let bid = id + 40 + i.uint32
      if takePressIn(b):
        ui.active = bid
        nv += (if i == 0: step else: -step)
        repeatAt = ui.now + 400
      elif ui.active == bid and ui.mouseDown:
        if ui.now >= repeatAt:
          if mouseIn(b): nv += (if i == 0: step else: -step)
          repeatAt = ui.now + 50
        wakeIn(repeatAt - ui.now)
    if sizes.len > 0 and takePressIn(lb):
      ui.popup = if open: 0 else: listId
      ui.menuOpen = false
      ui.redraw = true
  if sizes.len > 0 and ui.popup == listId:
    var names: seq[string]
    var pick = -1
    for i, s in sizes:
      names.add numberText(s, decimals)
      if abs(s - v) < 1e-6: pick = i
    let room = popupRoom(r)
    let lh = min(min(sizes.len, 8), max(3, (room.h - dp(8)) div ItemH)) * ItemH + 2
    var pr = rect(r.x, r.y + r.h - 1, r.w, lh)
    if pr.y + pr.h > room.y + room.h:
      pr.y = r.y - lh + 1
      if pr.y < room.y:
        pr.y = max(room.y, room.y + room.h - lh)
        if not open: comboPress = (listId, ui.mx, ui.my)
    var sel = pick
    if popupList(listId, pr, names, sel) and sel >= 0:
      nv = sizes[sel]
      ui.popup = 0
  if wrap and nv != typedV:
    if nv > hi + 1e-9: nv = lo
    elif nv < lo - 1e-9: nv = hi
  nv = clamp(nv, lo, hi)
  if abs(nv - v) > 1e-9:
    v = nv
    st.buf = numberText(v, decimals)
    result = true
  swap(state(id), st)
  if accessOn:
    var nm = ""
    if accessTree.len > 0 and accessTree[^1].id == uint32(editId):
      nm = accessTree[^1].name
      accessDropLast()
    let k = accessNode(arSpinButton, nm, value = numberText(v, decimals), id = editId, r = r,
                       states = offWhen(enabled))
    accessRange(k, lo, hi, v, step)
  if lumen:
    if lw > 0: boxChevron(rect(lb.x, lb.y + dp(4), lb.w, lb.h - dp(8)), hovered(lb), ui.popup == listId, enabled)
    for i, b in [ups, downs]:
      boxChevron(rect(b.x, b.y + dp(2), b.w - dp(3), b.h - dp(3)), hovered(b),
                 ui.active == id + 40 + i.uint32 and ui.mouseDown, enabled, up = i == 0)
    ui.lastId = editId
    ui.lastRect = r
    return
  if lw > 0:
    let pr = ui.popup == listId
    if glassLook():
      let cx = float(lb.x + lb.w div 2)
      let cy = float(lb.y + lb.h div 2)
      let k = float(max(3, lb.w div 5))
      let ink = if enabled: mixColor(th.text, th.face, 0.2) else: th.gray
      if pr or (enabled and hovered(lb)): roundRect(inset(lb, 2), float(dp(4)), withAlpha(th.text, if pr: 30 else: 14))
      thickLine(cx - k, cy - k / 2, cx, cy + k / 2, 1.5, ink)
      thickLine(cx, cy + k / 2, cx + k, cy - k / 2, 1.5, ink)
    else:
      buttonFace(lb, pr, rounded = false, bevel = 1, hot = enabled and hovered(lb))
      let o = if pr: 1 else: 0
      arrow(lb.x + lb.w div 2 + o, lb.y + lb.h div 2 - 1 + o, dDown, if enabled: th.frame else: th.gray)
  if glassLook():
    let sr = rect(ups.x + dp(2), r.y, aw - dp(2), r.h)
    glassFace(sr, false, enabled and hovered(sr), radius = float(min(dp(7), sr.w div 2)), shadow = false)
    for i, b in [ups, downs]:
      let half = if i == 0: rect(sr.x + 1, sr.y + 1, sr.w - 2, sr.h div 2 - 1)
                 else: rect(sr.x + 1, sr.y + sr.h div 2, sr.w - 2, sr.h - sr.h div 2 - 1)
      if ui.active == id + 40 + i.uint32 and ui.mouseDown and mouseIn(b):
        fill(half, withAlpha(color(0, 0, 0), if onDark(): 50 else: 22))
      let cx = float(half.x + half.w div 2)
      let cy = float(half.y + half.h div 2)
      let k = float(max(2, min(half.w, half.h * 2) div 6))
      let ink = if enabled: mixColor(th.text, th.face, 0.2) else: th.gray
      let d = if i == 0: -1.0 else: 1.0
      thickLine(cx - k, cy - d * k / 2, cx, cy + d * k / 2, 1.5, ink)
      thickLine(cx, cy + d * k / 2, cx + k, cy - d * k / 2, 1.5, ink)
    hline(sr.x + dp(3), sr.y + sr.h div 2, sr.w - 2 * dp(3), glassHair())
  else:
    for i, b in [ups, downs]:
      let pr = ui.active == id + 40 + i.uint32 and ui.mouseDown and mouseIn(b)
      buttonFace(b, pr, rounded = false, bevel = 1)
      let o = if pr: 1 else: 0
      arrow(b.x + b.w div 2 + o, b.y + b.h div 2 + o, if i == 0: dUp else: dDown,
            if enabled: th.frame else: th.gray, max(3, b.h div 4))
  ui.lastId = editId
  ui.lastRect = r

proc popupSlider*(v: var int; lo, hi: int; w = 0; unit = "%";
                  enabled = true): bool {.discardable.} =
  ## A number box with a slider that drops down from its arrow, as a tool's
  ## options bar has for Opacity, Flow or Tolerance: type the number (or a sum); or
  ## press the arrow and drag (letting go closes it); or click the arrow,
  ## then click or drag on the slider (Enter, Esc or a click outside close
  ## it). Up / Down and the wheel step it when it has the focus; F4 or
  ## Alt+Down drop the slider from the keyboard (Left / Right move it).
  let r = place(if w > 0: w else: textWidth($hi & unit) + SbW + dp(14), EditH)
  let id = idOf(v, "popslider")
  let editId = id + 31
  let popId = id + 7
  let dragId = id + 8
  var st = state(id)
  if ui.focus != editId: st.buf = $v & unit
  let lumen = lumenLook() and not fieldStyle.styleOn      # (0.99.46: one box, its chevron in it)
  let bw = if lumen: dp(26) else: SbW
  let inL = if lumen: dp(8) else: 0
  if lumen: lumenField(r, ui.focus == editId, enabled and hovered(r), enabled)
  let field = rect(r.x + inL, r.y, r.w - bw + 1 - inL, r.h)
  let btn = rect(r.x + r.w - bw, r.y, bw, r.h)
  var allowed = NumberSumChars
  for c in unit: allowed.incl c
  var buf = st.buf
  var nv = v
  if editAt(editId, buf, field, false, false, enabled, allowed, frameless = lumen):
    var sum = ""
    for c in buf:
      if c in NumberSumChars: sum.add c
    var x: float
    if evalNumber(sum, x) and abs(x) < 1e15: nv = int(round(x))
  st.buf = buf
  if enabled and canInput():
    if takePressIn(btn):
      ui.popup = if ui.popup == popId: 0 else: popId
      ui.menuOpen = false
      if ui.popup == popId:
        ui.active = dragId
        st.anchor = 0                        # (pressed on the arrow, not dragged yet)
        st.aux = ui.mx
      ui.redraw = true
    if ui.focus == editId:
      if ui.popup != popId and dropKey():
        # (F4, Alt+Down: the slider drops; again, or Alt+Up: it closes)
        ui.popup = popId
        ui.menuOpen = false
        st.anchor = 1                        # (it stays open: Left / Right move it)
        ui.redraw = true
      if keyHit(KeyUp): inc nv
      if keyHit(KeyDown): dec nv
      if keyHit(KeyPageUp): nv += 10
      if keyHit(KeyPageDown): nv -= 10
      if mouseIn(r) and wheeled() and not ui.wheelUsed:
        ui.wheelUsed = true
        nv += ui.wheel
  if lumen: boxChevron(rect(btn.x, btn.y + dp(4), btn.w - dp(3), btn.h - dp(8)), hovered(btn), ui.popup == popId, enabled)
  else:
    buttonFace(btn, ui.popup == popId, rounded = false, bevel = 1, hot = enabled and hovered(btn))
    let o = if ui.popup == popId: 1 else: 0
    arrow(btn.x + btn.w div 2 + o, btn.y + btn.h div 2 - 1 + o, dDown, if enabled: th.frame else: th.gray)
  if ui.popup == popId:
    let pw = max(r.w, dp(170))
    let ph = if fingers(): dp(40) else: dp(28)
    var pr = rect(r.x + r.w - pw, r.y + r.h - 1, pw, ph)
    let room = popupRoom(r)
    if pr.x < room.x: pr.x = room.x
    if pr.x + pr.w > room.x + room.w: pr.x = max(room.x, room.x + room.w - pr.w)
    if pr.y + pr.h > room.y + room.h: pr.y = r.y - ph + 1
    let tw = if fingers(): dp(16) else: dp(9)
    let chan = rect(pr.x + dp(8) + tw div 2, pr.y + ph div 2 - dp(2), pr.w - dp(16) - tw, dp(4))
    let span = max(1, hi - lo)
    let travel = max(1, chan.w)
    pushLayer(LayerPopup)
    ui.popupRectNow = pr
    if canInput() and takePressIn(pr):
      ui.active = dragId
      st.anchor = 1                          # (pressed on the slider: it stays open)
    if ui.active == dragId and ui.mouseDown:
      ui.dragsActive = true
      nv = lo + ((ui.mx - chan.x) * span + travel div 2) div travel
      if st.anchor == 0 and abs(ui.mx - st.aux) > dp(3): st.anchor = 2
    if ui.active == dragId and ui.released and st.anchor == 2:
      ui.popup = 0
    if canInput(): ui.takesEnter = true    # (Enter closes the slider: #9)
    if canInput() and (keyHit(KeyEsc) or keyHit(KeyEnter) or dropKey() or
                       (ui.key == KeyUp and AltPressed in ui.mods and keyHit(KeyUp))):
      ui.popup = 0
    if canInput():
      if keyHit(wayKey(KeyLeft)): dec nv
      if keyHit(wayKey(KeyRight)): inc nv
    if glassLook():
      # (0.99.46: in the newer looks their own panel and slider)
      dropFace(pr)
      let kd = min(ph, if lumenLook(): dp(20) else: dp(16))
      slideBar(rect(chan.x - kd div 2, pr.y, chan.w + kd, ph), float(clamp(nv, lo, hi) - lo) / float(span),
               dragId, mouseIn(pr), ui.active == dragId and ui.mouseDown, enabled)
    else:
      fill(pr, th.face)
      box(pr, th.frame)
      raisedFace(inset(pr, 1))
      sunken(chan)
      hline(chan.x + 1, chan.y + 1, chan.w - 2, th.frame)
      let cx = chan.x + (clamp(nv, lo, hi) - lo) * travel div span
      let thumb = rect(cx - tw div 2, chan.y - dp(6), tw, dp(16))
      buttonFace(thumb, ui.active == dragId and ui.mouseDown, rounded = false, bevel = 1)
    popLayer()
  nv = clamp(nv, lo, hi)
  if nv != v:
    v = nv
    st.buf = $v & unit
    result = true
  state(id) = st
  ui.lastId = editId
  ui.lastRect = r

# ---- containers ---------------------------------------------------------------

type GroupLook* = enum
  ## How a group of controls is framed (`group`, `card`).
  glEtched     ## 3.1's: an etched line, the title set into it
  glCaption    ## a raised panel, its title in a strip of the highlight colour

var groupLook* = glEtched
  ## The look of the groups and cards that do not say theirs.

var captionGroups: seq[tuple[cell: Rect; fillAt: int; title: string; minH, depth: int]]

proc captionStripH(): int = FontH + dp(10)

var glassGroups: seq[tuple[slot, depth: int]]

var tabStack: seq[tuple[x, y, w, selX, selW, tabH: int; id: Id; same: bool; card: int]]

proc flatCard*(nested = false): Color =
  ## Harmony: a card's color -- a group's, a tab's page: the scheme's field (white) on the
  ## window; on another card (`nested`) a shade of it toward the text, so it stands out of the
  ## one it is on; on a window as light as the field, a shade of the window.
  if nested: mixColor(th.field, th.text, if onDark(): 0.07 else: 0.035)
  elif nearColor(th.field, th.window): mixColor(th.window, th.text, 0.04)
  else: th.field

proc flatNested(): bool =
  ## (Harmony: a card drawn now is on another -- a tab's page, a group round it, a dialog)
  # (0.99.49: the Web look's tab page is no card)
  (if webLook(): 0 else: tabStack.len) + glassGroups.len + captionGroups.len > 0 or ui.curDialog != 0

proc glassCard*(): Color =
  ## Glass: the colour of a card on the window (a group, a tab's page) -- white, a little of it
  ## (more on a light window), so a frosted dialog still shows through it and a card on a
  ## card stands out of it.
  # (0.99.46: iOS's grouped background's: white, #1C1C1E -- glass is what floats over the content,
  # never the content)
  if modernGlass() and materialDepth == 0:
    if ui.curDialog != 0: return liquidFill(th.window)
    # (0.99.49: on another card the page's gray, a lighter one in the dark, as iOS's own second
    # level -- white on white, a group on a tab's page had no edge at all)
    return if not flatNested(): th.field elif onDark(): mixColor(th.field, th.text, 0.07) else: th.window
  withAlpha(color(255, 255, 255), if onDark(): 11 else: 150)

proc cardLine*(): bool {.inline.} =
  ## (0.99.46) Whether a card wants a hairline round it: not in Glass, as iOS's -- its white (or its
  ## near-black) stands off the page by itself -- but where the scheme has the two alike.
  not modernGlass() or (nearColor(glassCard(), th.window) and not flatNested()) or moreContrast

proc groupCard(): Color =
  ## (a group's card, a tab page's in the newer looks -- the Web look's group shadcn's, 0.99.49:
  ## white, the page's color, in a hairline)
  if webLook(): th.field elif flatLook(): flatCard(flatNested()) else: glassCard()

proc beginGroup*(title: string; look: GroupLook) =
  ## Starts a group in the `look` way (see `group`); `endGroup` ends it.
  if look == glEtched:
    # (Glass: a card under it -- its place kept, drawn as tall as it is at the end)
    let slot = if glassLook(): reserveFill() else: -1
    beginGroup(title)
    if slot >= 0:
      promiseFill(slot, groupCell(), groupCard())
      glassGroups.add (slot, layoutDepth())
    return
  let cell = beginCell(0, fill = true)
  if accessOn: accessBegin(arGroup, title, rect(cell.x, cell.y, cell.w, FontH))
  let minH = rowHeight()
  let head = if title.len > 0: captionStripH() + dp(4) else: 0
  let fillAt = reserveFill()
  if glassLook(): promiseFill(fillAt, cell, if flatLook(): flatCard(flatNested()) else: glassCard())
  pushFrame(rect(cell.x + Pad + 3, cell.y + Pad + 3 + head, cell.w - 2 * Pad - 6, 0),
            reserve = Pad + 3, inPage = true)
  captionGroups.add (cell, fillAt, title, minH, layoutDepth())
  nodeBegin(nkGroup, 0, rect(cell.x, cell.y, cell.w, minH), title)

proc raisedPanel*(r: Rect; c: Color) =
  ## A panel standing out of the window: `c` inside a gray line, lighter
  ## along its top and left, darker along its bottom and right.
  fill(r, c)
  box(r, th.shadow)
  if r.w > 4 and r.h > 4:
    hline(r.x + 1, r.y + 1, r.w - 2, th.light)
    vline(r.x + 1, r.y + 1, r.h - 2, th.light)
    hline(r.x + 1, r.y + r.h - 2, r.w - 2, mixColor(c, th.shadow, 0.3))
    vline(r.x + r.w - 2, r.y + 1, r.h - 2, mixColor(c, th.shadow, 0.3))

proc captionStrip*(r: Rect; title: string) =
  ## A strip in the highlight colour with a bold title: the head of a
  ## panel (`glCaption`'s). (Glass: rounded, lit from above.)
  if glassLook():
    glassAccent(r, float(dp(6)))
    pushClip(r)
    drawLabel(r.x + dp(8), r.y + (r.h - FontH) div 2, title, accentInk(), true)
    popClip()
    return
  fill(r, th.select)
  hline(r.x, r.y, r.w, mixColor(th.select, th.selectText, 0.25))
  pushClip(r)
  drawLabel(r.x + dp(8), r.y + (r.h - FontH) div 2, title, th.selectText, true)
  popClip()

proc endGroup*() =
  ## Ends a `beginGroup`: draws the box and its title.
  if captionGroups.len > 0 and captionGroups[^1].depth == layoutDepth():
    let (cell, fillAt, title, minH, _) = captionGroups.pop()
    let h = popFrame()
    let head = if title.len > 0: captionStripH() + dp(4) else: 0
    let natural = h + 2 * Pad + 6 + head
    let r = rect(cell.x, cell.y, cell.w, max(natural, minH))
    nodeEnd(r.h)
    if glassLook():
      # (Glass: a rounded card, its title strip a band of the highlight rounded inside it;
      # Harmony: a card of one color)
      let rad = float(if lumenLook(): dp(8) elif flatLook(): dp(16) elif modernGlass() and fingers(): dp(26) else: dp(10))
      if flatLook():
        patchRoundRect(fillAt, r, rad, flatCard(flatNested()))
        if lumenLook(): roundFrame(r, rad, 1, lumenColor(liCardLine))
      else:
        patchRoundRect(fillAt, r, rad, glassCard())
        if cardLine(): roundFrame(r, rad, 1, glassHair())
      if title.len > 0:
        captionStrip(rect(r.x + dp(4), r.y + dp(4), r.w - dp(8), captionStripH()), title)
      endCell(r, r.h, natural)
      if accessOn: accessEnd(r)
      return
    # (the panel under what was placed in it: its place kept, filled now)
    patchFill(fillAt, r, mixColor(th.window, th.light, 0.35))
    box(r, th.shadow)
    hline(r.x + 1, r.y + 1, r.w - 2, th.light)
    vline(r.x + 1, r.y + 1, r.h - 2, th.light)
    if title.len > 0:
      captionStrip(rect(r.x + dp(4), r.y + dp(4), r.w - dp(8), captionStripH()), title)
    endCell(r, r.h, natural)
    if accessOn: accessEnd(r)
    return
  let slot = if glassGroups.len > 0 and glassGroups[^1].depth == layoutDepth(): glassGroups.pop().slot
             else: -1
  let (cell, title) = groupEnd()
  if accessOn: accessEnd(cell)
  if slot >= 0:
    # (Glass: a rounded card with a hairline round it, its title a quiet bold line at its top;
    # Harmony: a card of one color)
    let rad = float(if lumenLook(): dp(8) elif flatLook(): dp(16) elif modernGlass() and fingers(): dp(26) else: dp(10))
    let card = if title.len > 0: cell else: rect(cell.x, cell.y + FontH div 2 - 1, cell.w, cell.h - FontH div 2 + 1)
    patchRoundRect(slot, card, rad, groupCard())
    if webLook(): roundFrame(card, rad, 1, glassHair())
    elif lumenLook(): roundFrame(card, rad, 1, lumenColor(liCardLine))
    elif not flatLook() and cardLine(): roundFrame(card, rad, 1, glassHair())
    if title.len > 0:
      pushClip(rect(cell.x + 4, cell.y, cell.w - 8, FontH + groupHead()))
      drawLabel(cell.x + 10, cell.y + dp(7), title, mixColor(th.text, th.window, 0.3), true)
      popClip()
    return
  let top = FontH div 2 - 1
  etchedBox(rect(cell.x, cell.y + top, cell.w, cell.h - top))
  if title.len > 0:
    let tw = labelWidth(title)
    fill(cell.x + 6, cell.y, tw + 8, FontH, th.window)
    drawLabel(cell.x + 10, cell.y, title, th.text)

template group*(title: string; body: untyped) =
  ## A group box: a frame with a title around `body` (in the look
  ## `groupLook` says: 3.1's etched line, or a panel with a title strip).
  beginGroup(title, groupLook)
  body
  endGroup()

template group*(title: string; look: GroupLook; body: untyped) =
  ## A group in a look of its own: `group "Your Measurements", glCaption:`.
  beginGroup(title, look)
  body
  endGroup()

type TabLook* = enum
  ## How tabs look (`tabs`, `tabStrip`; `tabLook` for all of them).
  tlDocument     ## Windows 3.1's: rounded, the chosen one white with its label in bold
  tlPalette      ## Retro Photo's (a palette's, `paletteTabs`): gray folder tabs, the
                 ## chosen one joined to the page under it, the others darker behind it

var tabLook* = tlPalette
  ## How the app's tabs look, unless a call says (`setTabLook`); Retro
  ## Photo's palette tabs since 0.9.

proc setTabLook*(look: TabLook) =
  ## Every `tabs` and `tabStrip` from now on in this look (a change draws
  ## again; the same look again, nothing).
  if look == tabLook: return
  tabLook = look
  ui.redraw = true

proc paletteTabH*(): int =
  ## The height of a palette's tabs -- the docked panels', a document's
  ## (`tabStrip` in `tlPalette`), a dialog's: the same everywhere.
  FontH + dp(5) + (if fingers(): dp(8) else: 0)

proc paletteTabFace*(r: Rect; front, hover: bool): Color =
  ## Draws a palette tab's face in `r` (the one in `front` the panel's gray
  ## and joined to it, its edges lit; the others darker behind it) and
  ## gives the color its label is drawn in. One look for the docked
  ## panels, the documents' tabs and the dialogs' tabs. (Glass: the one in front a tab of
  ## glass rounded at its top, joined to the page; the others plain, lit under the pointer.)
  if glassLook():
    let rad = float(min(dp(7), r.h div 2))
    if front:
      roundRect(rect(r.x, r.y, r.w, r.h + int(rad)), rad, glassHair())
      roundRect(rect(r.x + 1, r.y + 1, r.w - 2, r.h + int(rad)), max(0.0, rad - 1), th.face)
      hline(r.x + int(rad), r.y + 1, max(0, r.w - 2 * int(rad)),
            withAlpha(color(255, 255, 255), if onDark(): 46 else: 200))
      return th.text
    if hover:
      roundRect(rect(r.x + 2, r.y + 2, r.w - 4, r.h - 3), rad, withAlpha(th.text, 20))
    return if glossLook() and onDark(): th.text else: mixColor(th.window, th.text, 0.7)   # (its box is lighter there)
  if front:
    fill(r, th.face)
    hline(r.x + 1, r.y, r.w - 2, th.frame)
    vline(r.x, r.y + 1, r.h - 1, th.frame)
    vline(r.x + r.w - 1, r.y + 1, r.h - 1, th.frame)
    hline(r.x + 1, r.y + 1, r.w - 2, th.light)
    vline(r.x + 1, r.y + 1, r.h - 2, th.light)
    th.text
  else:
    # (behind: darker than the panel -- in a dark theme, where the shadow
    # is the panel's own black, lifted a little instead)
    let back = if hover: th.gray
               elif lumaOfColor(th.shadow) + 24 >= lumaOfColor(th.face): mixColor(th.face, th.light, 0.45)
               else: th.shadow
    fill(rect(r.x, r.y, r.w, r.h - 1), back)
    hline(r.x + 1, r.y, r.w - 2, th.frame)
    vline(r.x, r.y + 1, r.h - 2, th.frame)
    vline(r.x + r.w - 1, r.y + 1, r.h - 2, th.frame)
    # (the light color a candidate too: in Gray the window's color is the
    # panel's gray, and labels were gray on dark gray -- hard to read; and the text's
    # color when none of them stands out: a light gray, white on it)
    let ink = contrastInk(back, contrastInk(back, th.window, th.light), th.gray)
    if abs(lumaOfColor(ink) - lumaOfColor(back)) < 70: contrastInk(back, ink, th.text) else: ink

proc plainLabel(l: string): string =
  ## A label shown plain: "&&" an "&", a lone "&" left out (in one pass what
  ## `.replace("&&", "\0").replace("&", "").replace("\0", "&")` gives).
  if '&' notin l and '\0' notin l: return l
  result = newStringOfCap(l.len)
  var i = 0
  while i < l.len:
    if l[i] == '&':
      if i + 1 < l.len and l[i + 1] == '&':
        result.add '&'
        inc i
      elif i + 1 >= l.len or l[i + 1] == ' ': result.add '&'   # ("& " is the word: 0.99.42)
    elif l[i] == '\0': result.add '&'
    else: result.add l[i]
    inc i

proc beginTabs*(sel: var int; labels: openArray[string]; sameHeight = false) =
  ## Tabs over a page (see `tabs`). When they do not fit, two arrow
  ## buttons scroll them, as on Windows 95; the chosen one is kept in view.
  ## `sameHeight`: the page keeps the height of the tallest page shown so
  ## far (a settings dialog does not jump when another tab is chosen).
  let cell = beginCell(0, fill = true)
  let id = idOf(sel, "tabs")
  # (Glass: a page's tabs a segmented control over a card, whichever look -- a palette's own
  # tabs, the docked panels', stay joined to their panels)
  let pal = tabLook == tlPalette and not glassLook()
  let pst = style(size = 0.9)
  let tabH = if pal: paletteTabH() elif lumenLook(): max(dp(40), FontH + dp(20)) else: CtrlH - 1
  let x0 = if lumenLook(): cell.x else: cell.x + 2      # (where the first starts)
  let strip = rect(cell.x, cell.y, cell.w, tabH)
  let ty = cell.y + (tabH - (if pal: lineHeight(pst) else: FontH)) div 2
  if labels.len > 0: sel = clamp(sel, 0, labels.high)
  var ws {.global.}: seq[int]             # (0.99.16: its room kept, not made each frame)
  ws.setLen(labels.len)
  var total = 0
  # (the palette's labels as shown, worked out once a frame)
  var plain {.global.}: seq[string]
  var plainOf {.global.}: seq[Hash]       # (0.99.20: made again when a label or the language changed)
  if pal:
    plain.setLen(labels.len)
    plainOf.setLen(labels.len)
    for i in 0 ..< labels.len:
      template l: untyped = labels[i]   # (`pairs` copies each)
      let h = hash(l) !& hash(uiLanguageGeneration()) !& 1
      if plainOf[i] != h:
        plainOf[i] = h
        plain[i] = core.tr(plainLabel(l))
  for i in 0 ..< labels.len:
    template l: untyped = labels[i]   # (`pairs` copies each)
    ws[i] = if pal: textWidth(plain[i], pst) + dp(12)
            elif lumenLook(): labelWidth(l) + dp(24)
            else: labelWidth(l, true) + dp(22)          # room for the bold (chosen) label
    total += ws[i]
  # the arrows, when the tabs are wider than the page
  var st = state(id)
  let arrowW = if fingers(): CtrlH else: SbW
  let over = total + 6 > cell.w and labels.len > 1
  let room = if over: cell.w - 2 * arrowW - 6 else: cell.w - 4
  var first = if over: clamp(st.aux, 0, labels.high) else: 0
  proc widthFrom(ws: seq[int]; a, b: int): int =
    for k in a .. b: result += ws[k]
  if over:
    let lr = rect(cell.x + cell.w - 2 * arrowW, cell.y + 1, arrowW, tabH - 3)
    let rr = rect(lr.x + arrowW, lr.y, arrowW, lr.h)
    let canL = first > 0
    let canR = widthFrom(ws, first, labels.high) > room
    let hl = interact(id + 1, lr, focusable = false, enabled = canL)
    let hr = interact(id + 2, rr, focusable = false, enabled = canR)
    if hl.clicked and canL: dec first
    if hr.clicked and canR: inc first
    # a finger swiping over the tabs, or the wheel, scrolls them too
    if canInput():
      let p = takePanX(strip)
      if p != 0:
        st.scrollY += p
        if st.scrollY >= dp(36) and canR:
          inc first
          st.scrollY = 0
        elif st.scrollY <= -dp(36) and canL:
          dec first
          st.scrollY = 0
      if mouseIn(strip) and wheeled() and not ui.wheelUsed:
        ui.wheelUsed = true
        if ui.wheel > 0 and canL: dec first
        elif ui.wheel < 0 and canR: inc first
    for (r, d, can, h) in [(lr, dLeft, canL, hl), (rr, dRight, canR, hr)]:
      let pr = h.down and can
      buttonFace(r, pr, rounded = false, bevel = 1, hot = can and h.showsHover)
      let o = if pr: 1 else: 0
      arrow(r.x + r.w div 2 + o, r.y + r.h div 2 + o, d, if can: th.frame else: th.gray)
  let hit = interact(id, rect(strip.x, strip.y, room + 4, strip.h), whole = true)
  # a click on a tab, its letter (Alt), the arrow keys, Ctrl+Tab
  var x = x0
  for i in first ..< labels.len:
    let tr = rect(x, cell.y + 2, ws[i], tabH - 1)
    # a press picks it; with a finger, a tap (a finger may be swiping)
    if x < x0 + room and
       ((not finger() and hover(tr) and ui.active == id and ui.pressed) or
        (finger() and hit.clicked and mouseIn(tr))):
      sel = i
    x += ws[i]
  for i in 0 ..< labels.len:
    template l: untyped = labels[i]   # (`pairs` copies each)
    if mnemonicHit(l): sel = i
    if accessPress != 0 and accessPress == accessSubId(id, i):
      # (a screen reader chose it)
      accessPress = 0
      sel = i
      ui.focus = id
      ui.redraw = true
  if hit.focused and canInput() and not ui.keyUsed:
    case wayKey()
    of KeyLeft:
      if sel > 0: dec sel
      ui.keyUsed = true
    of KeyRight:
      if sel < labels.len - 1: inc sel
      ui.keyUsed = true
    of KeyHome: sel = 0; ui.keyUsed = true
    of KeyEnd: sel = max(0, labels.high); ui.keyUsed = true
    else: discard
  # Ctrl+Tab, Ctrl+PageDown: the next page; with Shift, Ctrl+PageUp: back
  if canInput() and labels.len > 0 and not ui.keyUsed and CtrlPressed in ui.mods:
    if ui.key == KeyTab:
      sel = if ShiftPressed in ui.mods: (sel + labels.len - 1) mod labels.len
            else: (sel + 1) mod labels.len
      ui.keyUsed = true
    elif ui.key == KeyPageDown:
      sel = (sel + 1) mod labels.len
      ui.keyUsed = true
    elif ui.key == KeyPageUp:
      sel = (sel + labels.len - 1) mod labels.len
      ui.keyUsed = true
  # the chosen tab in view (when it changed; the arrows may look away)
  if over and sel != st.aux2 - 1:
    if sel < first: first = sel
    while first < sel and widthFrom(ws, first, sel) > room: inc first
  st.aux = first
  st.aux2 = sel + 1
  state(id) = st
  var selX, selW = 0
  x = x0
  if pal:
    # (the page in the panels' gray, as the dock's panels -- as tall as it
    # was last time: what is on it is drawn after)
    let ph = state(id + 3).aux
    if ph > 0: fill(rect(cell.x, cell.y + tabH, cell.w, ph), th.face)
  pushClip(rect(strip.x, strip.y, room + 4, strip.h + 2))
  if glassLook() and not pal and not lumenLook():
    # (Glass: the track the tabs sit in, as wide as the ones shown)
    var tw = 0
    for i in first ..< labels.len:
      if cell.x + 2 + tw >= cell.x + 2 + room: break
      tw += ws[i]
    glassTrack(rect(cell.x, cell.y + dp(1), min(tw + 4, room + 4), tabH - dp(1)))
  for i in first ..< labels.len:
    let l = labels[i]
    let tw = ws[i]
    if x >= x0 + room: break
    let up = i == sel
    if pal:
      # (Retro Photo's: the chosen one in the page's color, joined to it; the
      # others darker behind it, a little lower; the labels small, plain)
      let tr = if up: rect(x, cell.y, tw, tabH + 1) else: rect(x, cell.y + dp(2), tw, tabH - dp(2))
      if up:
        selX = x
        selW = tw
      let ink = paletteTabFace(tr, up, hovered(tr) and canInput() and not up)
      template shown: untyped = plain[i]
      let lw = textWidth(shown, pst)
      let lx = x + dp(6)                       # (as the docked panels': at the left)
      text(lx, tr.y + (tr.h - lineHeight(pst)) div 2, shown, ink, pst)
      if up and hit.focused:
        focusDots(rect(lx - 3, ty - 1, lw + 6, lineHeight(pst) + 2))
      x += tw
      continue
    if lumenLook():
      # (0.99.46: WinUI's selector bar: words, the chosen one's underlined by a bar of the accent)
      let tr = rect(x, cell.y, tw, tabH)
      let hot = hovered(tr) and canInput()
      let lw = labelWidth(l)
      drawLabel(x + (tw - lw) div 2, tr.y + (tr.h - FontH) div 2, l,
                if hot and ui.mouseDown and not up: lumenWords(liTertiary) elif hot: secondaryText() else: th.text)
      if up: lumenUnderline(tr)
      if up and hit.focused: focusDots(inset(tr, dp(3)))
      x += tw
      continue
    if glassLook():
      # (Glass: a segmented control -- the chosen one a pill of glass on a track, the others
      # their labels, lit under the pointer; the page a card below)
      let pill = rect(x, cell.y + dp(3), tw, tabH - dp(5))
      if up: glassFace(pill, false, false, radius = float(pill.h) / 2, shadow = true)
      elif hovered(pill) and canInput():
        roundRect(pill, float(pill.h) / 2, withAlpha(th.text, if onDark(): 26 else: 14))
      let lw = labelWidth(l, up)
      let lx = x + (tw - lw) div 2
      drawLabel(lx, pill.y + (pill.h - FontH) div 2, l, if up or glossLook() and onDark(): th.text else: mixColor(th.text, th.window, 0.25), up)
      if up and hit.focused: focusDots(pill)
      x += tw
      continue
    if up:
      selX = x - 2
      selW = tw + 4
    let tr = if up: rect(x - 2, cell.y, tw + 4, tabH + 1)
             else: rect(x, cell.y + 2, tw, tabH - 2)
    # (the tabs behind: the face; in a dark theme, where it is the window's
    # own black, lifted a little)
    if up: fill(tr, th.window)
    else: fill(inset(tr, 1), if lumaOfColor(th.face) == lumaOfColor(th.window): mixColor(th.face, th.light, 0.45)
                             else: th.face)
    hline(tr.x + 2, tr.y, tr.w - 4, th.edge)
    vline(tr.x, tr.y + 2, tr.h - 2, th.edge)
    vline(tr.x + tr.w - 1, tr.y + 2, tr.h - 2, th.edge)
    fill(tr.x + 1, tr.y + 1, 1, 1, th.edge)
    fill(tr.x + tr.w - 2, tr.y + 1, 1, 1, th.edge)
    let lw = labelWidth(l, up)
    let lx = x + (tw - lw) div 2                    # centered, bold or not
    drawLabel(lx, ty + (if up: 0 else: 1), l, th.text, up)
    if up and hit.focused:
      focusDots(rect(lx - 3, ty - 1, lw + 6, FontH + 2))
    x += tw
  popClip()
  if selW > 0 and selX + selW > cell.x + 4 + room: selW = max(0, cell.x + 4 + room - selX)
  if accessOn:
    # (the tabs, then the page of the chosen one: its controls inside)
    accessBegin(arTabList, "", strip, id)
    var ax = x0
    for i in first ..< labels.len:
      let k = accessNode(arTab, labels[i], id = accessSubId(id, i),
                         r = rect(ax, cell.y, ws[i], tabH),
                         states = (if i == sel: {asSelected} else: {}))
      accessItem(k, i + 1, labels.len)
      if i == sel and hit.focused: accessFocus(k)
      ax += ws[i]
    accessEnd()
    accessBegin(arPane, (if sel >= 0 and sel < labels.len: labels[sel] else: ""),
                rect(cell.x, cell.y + tabH, cell.w, FontH), accessSubId(id, 8888))
  # (Glass: the page a card under what is put on it -- its place kept, drawn as tall as it is
  # at the end)
  let card = if glassLook(): reserveFill() else: -1
  if card >= 0 and not webLook(): promiseFill(card, rect(cell.x, cell.y + tabH, cell.w, 0), groupCard())
  tabStack.add (cell.x, cell.y, cell.w, selX, selW, tabH, id, sameHeight, card)
  let gap = if card >= 0: dp(4) else: 0          # (Glass: the card a little under the tabs)
  let side = if card >= 0 and webLook(): 0 else: Pad + 2     # (no card: the page in line with the tabs)
  pushFrame(rect(cell.x + side, cell.y + tabH + gap + Pad + 2,
                 cell.w - 2 * side, 0), reserve = Pad + 2, inPage = true)

proc endTabs*() =
  ## Ends a `beginTabs`: draws the page's frame.
  var h = popFrame()
  let t = tabStack.pop()
  if t.same:
    var st = state(t.id)
    if h > st.anchor:
      st.anchor = h
      state(t.id) = st
    h = st.anchor
  let gap = if t.card >= 0: dp(4) else: 0
  let page = rect(t.x, t.y + t.tabH + gap, t.w, h + 2*Pad + 4)
  if accessOn: accessEnd(page)
  if tabLook == tlPalette and t.card < 0:
    var ps = state(t.id + 3)
    if ps.aux != page.h:
      ps.aux = page.h
      state(t.id + 3) = ps
      ui.redraw = true                 # (its gray drawn as tall as it is now)
  if t.card >= 0:
    # (Glass: a rounded card, a little lighter than the window, a hairline round it; Harmony: a
    # card of one color)
    let rad = float(if lumenLook(): dp(8) elif flatLook(): dp(16) elif modernGlass() and fingers(): dp(26) else: dp(10))
    if webLook(): discard                    # (0.99.49: the page itself, no slab behind it)
    elif flatLook():
      patchRoundRect(t.card, page, rad, groupCard())
      if lumenLook(): roundFrame(page, rad, 1, lumenColor(liCardLine))
    else:
      patchRoundRect(t.card, page, rad, glassCard())
      if cardLine(): roundFrame(page, rad, 1, glassHair())
    endCell(rect(t.x, t.y, t.w, 0), page.y + page.h - t.y)
    return
  let line = if glassLook(): glassHair() elif tabLook == tlPalette: th.frame else: th.edge
  if t.selW > 0:
    hline(page.x, page.y, t.selX - page.x, line)
    hline(t.selX + t.selW, page.y, page.x + page.w - t.selX - t.selW, line)
  else:
    hline(page.x, page.y, page.w, line)   # the chosen tab is scrolled away
  vline(page.x, page.y, page.h, line)
  vline(page.x + page.w - 1, page.y, page.h, line)
  hline(page.x, page.y + page.h - 1, page.w, line)
  endCell(rect(t.x, t.y, t.w, 0), page.y + page.h - t.y)

type TabStripEvent* = object
  ## What happened in a `tabStrip` this frame.
  selected*: bool          ## `sel` changed
  closed*: int             ## the tab whose x was clicked (or middle-clicked), -1
  added*: bool             ## the + button was clicked (or the empty part double-clicked)
  dropOn*: int             ## a drag was dropped on this tab, -1
  menu*: int               ## a tab right-clicked or long-pressed (its menu), -1
  tornOff*: int            ## a tab dragged out of the strip (up or down), -1: float it
  moved*: tuple[a, b: int] ## tab `a` dragged to where `b` is (move it there); a -1: none

var tabSpring: tuple[id: Id; tab, since: int]


proc tabStrip*(labels: openArray[string]; sel: var int; glyphs: openArray[string] = [];
               closable = true; addButton = true; dropKind = "";
               enabled = true; look = tabLook): TabStripEvent =
  ## Document tabs (a browser's, a file manager's): a strip of tabs with
  ## an x to close each and a + to add one; the page is yours to draw under
  ## it. Tabs shrink when there are many, and scroll when they still do not
  ## fit (arrow buttons, the wheel, a finger). With `dropKind`, a drag of
  ## that kind resting on a tab selects it, and dropping on it is reported.
  ## Keys: Ctrl+Tab / Ctrl+Shift+Tab anywhere; Left, Right, Home, End when
  ## the strip has the focus. The middle button closes a tab; a right click
  ## or a long press reports `menu` (show a menu with `contextMenu` after).
  result.closed = -1
  result.dropOn = -1
  result.menu = -1
  result.tornOff = -1
  result.moved = (-1, -1)
  let pal = look == tlPalette and not tabStyle.styleOn and not lumenLook()   # (the app's tabs: its own, 0.99.43)
  let lumen = lumenLook() and not pal and not tabStyle.styleOn
  let lst = if pal: style(size = 0.9) elif lumen: style(bold = true, size = 0.86) else: style(bold = true)
  let tabH = if pal: paletteTabH()
             elif lumen: dp(40)            # (0.99.46: WinUI's -- 32 of tab, 8 of the bar over it)
             else: CtrlH + (if fingers(): dp(4) else: dp(2))
  let r = place(0, tabH, fill = true)
  if pal: fill(r, th.face)
  let id = idOf(sel, "tabstrip")
  ui.lastRect = r
  let n = labels.len
  if n > 0: sel = clamp(sel, 0, n - 1)
  var st = state(id + 97)
  let addW = if addButton: tabH else: 0
  let xw = if closable: textWidth(nfTimes) + dp(10) else: 0
  var natural = 0
  var widths {.global.}: seq[int]      # (its room kept: written each frame, not made -- 0.99.20)
  widths.setLen(0)
  for i in 0 ..< labels.len:
    template l: untyped = labels[i]   # (`pairs` copies each)
    let g = if i < glyphs.len and glyphs[i].len > 0: textWidth(glyphs[i]) + dp(6) else: 0
    widths.add min(dp(240), g + textWidth(l, lst) + xw + (if pal: dp(16) else: dp(26)))
    natural += widths[^1]
  var room = r.w - addW - dp(4)
  let minW = if fingers(): dp(96) else: dp(80)
  if lumen and n > 0:
    # (as WinUI's: all as wide as each other, 100 to 240)
    room -= dp(5)
    let each = clamp(room div n, dp(100), dp(240))
    natural = 0
    for wd in widths.mitems:
      wd = each
      natural += each
  if natural > room and n > 0 and not lumen:
    for wd in widths.mitems: wd = max(min(wd, minW), wd * room div natural)
  var total = 0
  for wd in widths: total += wd
  # still too wide: the tabs scroll, with two arrows at the right
  let arrowW = if fingers(): CtrlH else: SbW + dp(2)
  let over = total > room
  if over: room -= 2 * arrowW
  let maxOff = max(0, total - room)
  var off = clamp(st.scrollX, 0, maxOff)
  let live = enabled and canInput()
  if over and live:
    scrollPan(id + 97, off, maxOff, r, sideways = true)       # a finger (flicks too)
    if mouseIn(r) and wheeled() and not ui.wheelUsed:     # the wheel: it glides
      ui.wheelUsed = true
      wheelScroll(id + 97, off, dp(60), maxOff)
  # keys
  let strip = rect(r.x, r.y, room + dp(2), r.h)
  if live and ui.focus == id and n > 0 and not ui.keyUsed:
    let before = sel
    case wayKey()
    of KeyLeft: sel = max(0, sel - 1)
    of KeyRight: sel = min(n - 1, sel + 1)
    of KeyHome: sel = 0
    of KeyEnd: sel = n - 1
    else: discard
    if sel != before:
      ui.keyUsed = true
      result.selected = true
  if live and ui.key == KeyTab and CtrlPressed in ui.mods and not ui.keyUsed and n > 1:
    sel = if ShiftPressed in ui.mods: (sel + n - 1) mod n else: (sel + 1) mod n
    result.selected = true
    ui.keyUsed = true
  # the chosen tab in view when it changed
  if over and sel != st.aux2 - 1 and n > 0:
    var left = 0
    for k in 0 ..< sel: left += widths[k]
    scrollShow(id + 97, off, left, left + widths[sel], room, maxOff)
  scrollTick(id + 97, off, maxOff)
  st.aux2 = sel + 1
  if tabStyle.styleOn and not pal:
    fillPaint(r, styleRadius(tabStyle, r), tabStyle.face)     # (the strip behind them, `tabStyle`)
    if tabStyle.border.a != 0: hline(r.x, r.y + r.h - 1, r.w, tabStyle.border)
  else: hline(r.x, r.y + r.h - 1, r.w, if pal: th.frame elif lumen: lumenColor(liCardLine) else: th.edge)
  var x = r.x + dp(if lumen: 7 else: 2) - off
  pushClip(strip)
  if accessOn: accessBegin(arTabList, "", r, accessSubId(id, 7777), takesLabel = true)
  for i in 0 ..< labels.len:
    template l: untyped = labels[i]   # (`pairs` copies each)
    let tw = widths[i]
    if x + tw < strip.x or x > strip.x + strip.w:
      x += tw
      continue
    let up = i == sel
    let tr = if lumen: rect(x, r.y + dp(8), tw, r.h - dp(8))
             elif up: rect(x, r.y, tw, r.h) else: rect(x, r.y + dp(2), tw, r.h - dp(2))
    let tabId = id + uint32(i * 2 + 1)
    let hit = interact(tabId, tr, focusable = false, enabled = enabled)
    let xr = if lumen: rect(tr.x + tr.w - dp(36), tr.y + dp(4), if closable: dp(32) else: 0, dp(24))
             else: rect(tr.x + tr.w - xw - dp(2), tr.y, xw, tr.h)
    if hit.down and ui.pressed: ui.focus = id      # the strip takes the keys
    if live and ui.active == tabId and ui.mouseDown and not ui.pressed and result.moved.a < 0:
      # dragged: out of the strip (torn off), or past a neighbor's middle (moved)
      if abs(ui.my - (r.y + r.h div 2)) > r.h + dp(16):
        result.tornOff = i
        ui.active = 0
      elif i > 0 and ui.mx < x - widths[i - 1] div 2:
        result.moved = (i, i - 1)
        ui.active = id + uint32((i - 1) * 2 + 1)
      elif i < n - 1 and ui.mx > x + tw + widths[i + 1] div 2:
        result.moved = (i, i + 1)
        ui.active = id + uint32((i + 1) * 2 + 1)
      if result.moved.a >= 0 or result.tornOff >= 0: ui.redraw = true
    if accessOn:
      let k = accessNode(arTab, l, id = tabId, r = tr,
                         states = accessStates(enabled) + (if up: {asSelected} else: {}))
      accessItem(k, i + 1, n)
      if up and ui.focus == id: accessFocus(k)
      if closable:
        let cid = accessSubId(tabId, 0)
        if accessPress != 0 and accessPress == cid and enabled:
          accessPress = 0
          result.closed = i
        accessNode(arButton, "Close " & plainName(l), id = cid, r = xr, states = accessStates(enabled))
    if hit.clicked:
      if closable and xr.contains(point(ui.mx, ui.my)) and accessPressed != tabId: result.closed = i
      elif sel != i:
        sel = i
        result.selected = true
    if live and mouseIn(tr) and mouseIn(strip):
      if closable and middleClicked(tr): result.closed = i
      if ui.rpressed:
        result.menu = i
        ui.focus = id
    if dropKind.len > 0:
      case dropTarget(tr, dropKind)
      of dsOver:
        if tabSpring.id != id or tabSpring.tab != i:
          tabSpring = (id, i, ui.now)
        elif ui.now - tabSpring.since > 600 and sel != i:
          sel = i
          result.selected = true
        wakeIn(100)
      of dsDropped: result.dropOn = i
      else: discard
    var ink = if enabled: th.text else: th.gray
    if tabStyle.styleOn and not pal:
      # (the app's `tabStyle`, 0.99.43: each tab its face, the chosen one `selected`)
      let ts = tabStyle
      let fr = rect(tr.x + dp(1), r.y + dp(2), tr.w - dp(2), r.h - dp(4))
      if up: styledFace(ts, fr, chosen = true)
      elif hit.down or hit.showsHover:
        fillPaint(fr, styleRadius(ts, fr), if hit.down: shaded(ts.face, -0.12)
                                           elif ts.hover.color.a != 0: ts.hover else: shaded(ts.face, 0.08))
      ink = styledInk(ts, chosen = up, enabled = enabled)
    elif lumenLook() and not pal:
      # (0.99.46: WinUI's tab view: the chosen one a lighter leaf, its top corners round, open to
      # the page under it; the others words on the bar, a veil under the pointer)
      let rad = float(dp(8))
      if up:
        pushClip(intersect(clipRect(), rect(tr.x - 1, tr.y, tr.w + 2, tr.h)))
        let leaf = rect(tr.x, tr.y, tr.w, tr.h + dp(12))
        roundRect(leaf, rad, if lumenDark(): color(40, 40, 40) else: color(249, 249, 249))
        roundFrame(leaf, rad, 1, lumenColor(liCardLine))
        popClip()
      elif hit.down or hit.showsHover:
        pushClip(intersect(clipRect(), tr))
        roundRect(rect(tr.x + 1, tr.y, tr.w - 2, tr.h + dp(12)), rad,
                  if hit.down: lumenColor(liControl) else: lumenColor(liSubtleHot))
        popClip()
      if not up and i + 1 != sel and not (hit.down or hit.showsHover):
        vline(tr.x + tr.w - 1, tr.y + dp(8), dp(16), lumenColor(liDivider))
      if enabled and not up: ink = if hit.down: lumenWords(liTertiary) else: secondaryText()
    elif pal:
      # (a palette's tabs, as the docked panels': the chosen one gray and
      # joined to the panel, the others dark behind it)
      let k = paletteTabFace(tr, up, hit.showsHover)
      if enabled: ink = k
    else:
      let behind = if lumaOfColor(th.face) == lumaOfColor(th.window): mixColor(th.face, th.light, 0.45)
                   else: th.face            # (a dark theme's tabs behind: lifted from the black)
      let bg = if up: th.window elif hit.showsHover: hoverColor() else: behind
      fill(inset(tr, 1), bg)
      hline(tr.x + 2, tr.y, tr.w - 4, th.edge)
      vline(tr.x, tr.y + 2, tr.h - 2, th.edge)
      vline(tr.x + tr.w - 1, tr.y + 2, tr.h - 2, th.edge)
      if up: hline(tr.x + 1, tr.y + tr.h - 1, tr.w - 2, th.window)
    # the glyph and the label centered in the room left of the x, whether
    # the label is bold (the chosen tab) or not
    let tst = if pal: lst
              elif lumen: style(bold = up, size = 0.86)
              elif tabStyle.styleOn and tabStyle.text != TextStyle(): tabStyle.text
              else: style(bold = up)
    let lh = lineHeight(tst)
    let ty = tr.y + (tr.h - lh) div 2
    let roomL = tr.x + (if pal: dp(6) else: dp(8))
    let roomR = if lumen: tr.x + tr.w - (if closable: dp(40) else: dp(8))
                else: tr.x + tr.w - xw - (if pal: dp(2) else: dp(6))
    let gw = if i < glyphs.len and glyphs[i].len > 0: textWidth(glyphs[i]) + dp(6) else: 0
    template shown: untyped = ellipsizeKept(l, max(0, roomR - roomL - gw), tst)[]   # (cut where it is kept)
    var tx = if pal or lumen: roomL else: roomL + max(0, (roomR - roomL - gw - textWidth(shown, tst)) div 2)
    pushClip(rect(tr.x + 1, tr.y, tr.w - xw - dp(4), tr.h))
    if gw > 0:
      text(tx, ty, glyphs[i], ink)
      tx += gw
    text(tx, ty, shown, ink, tst)
    if up and ui.focus == id:
      focusDots(rect(tx - 2, ty - 1, textWidth(shown, tst) + 4, lh + 2))
    popClip()
    if closable:
      let overX = canInput() and canHover() and mouseIn(xr)
      if lumen:
        lumenSubtle(xr, overX, overX and ui.mouseDown)
        lumenCross(float(xr.x) + float(xr.w) / 2, float(xr.y) + float(xr.h) / 2, if up or overX: th.text else: secondaryText())
      elif glassLook():
        # (Glass: a round spot under the pointer, the x in the label's gray)
        let d = min(xr.w, tr.h) - dp(6)
        if overX: disc(float(xr.x) + float(xr.w) / 2, float(tr.y) + float(tr.h) / 2, float(d) / 2,
                       withAlpha(th.text, if onDark(): 40 else: 22))
        text(xr.x + (xr.w - textWidth(nfTimes)) div 2, tr.y + (tr.h - FontH) div 2, nfTimes,
             if overX: th.text else: mixColor(th.text, th.window, if glossLook() and onDark(): 0.25 else: 0.45))
      else:
        if overX: fill(inset(xr, dp(3)), if pal and not up: th.gray else: th.face)
        text(xr.x + (xr.w - textWidth(nfTimes)) div 2, tr.y + (tr.h - FontH) div 2, nfTimes,
             if overX: th.text elif pal and not up: th.light else: th.gray)
    if result.dropOn == i or (dragging(dropKind) and dropKind.len > 0 and
                              tabSpring.id == id and tabSpring.tab == i and
                              mouseIn(tr)):
      dropHighlight(tr)
    x += tw
  popClip()
  if accessOn: accessEnd()
  # the arrows (scrolling) and the + button
  var bx = strip.x + strip.w + dp(2)
  if over:
    for (d, delta) in [(dLeft, -1), (dRight, 1)]:
      let ar = rect(bx, r.y + dp(3), arrowW - dp(2), r.h - dp(6))
      let can = if delta < 0: off > 0 else: off < maxOff
      let h = interact(id + uint32(200 + delta), ar, focusable = false, enabled = enabled and can)
      buttonFace(ar, h.down, rounded = false, bevel = 1, hot = can and h.showsHover)
      let o = if h.down: 1 else: 0
      arrow(ar.x + ar.w div 2 + o, ar.y + ar.h div 2 + o, d, if can: th.frame else: th.gray)
      if h.clicked: scrollBy(id + 97, off, delta * max(dp(80), room div 2), maxOff)
      if h.down and heldFor() > 400:                       # held: keeps going
        scrollStop(id + 97)
        off = clamp(off + delta * dp(8), 0, maxOff)
        wakeIn(30)
      bx += arrowW
  if addButton:
    let ax = if over: bx else: min(x + dp(2), r.x + r.w - addW)
    # (with fingers as tall as the strip, and as wide)
    let m = if fingers(): dp(1) else: dp(3)
    let plusR = rect(ax, r.y + m, addW - (if fingers(): dp(2) else: dp(4)), r.h - 2 * m)
    # (an id of its own: the strip's is its stop of Tab, the tabs' focus)
    let pid = id + 300'u32
    let hit = interact(pid, plusR, focusable = false, enabled = enabled)
    if accessOn: accessNode(arButton, tr("New tab"), id = pid, r = plusR, states = accessStates(enabled))
    if lumen:
      let f = rect(plusR.x + dp(2), r.y + dp(12), dp(32), dp(24))
      lumenSubtle(f, enabled and hovered(plusR), hit.down)
      lumenPlus(float(f.x) + float(f.w) / 2, float(f.y) + float(f.h) / 2, if enabled: th.text else: th.gray)
    else:
      buttonFace(plusR, hit.down, bevel = 1, hot = hovered(plusR))
      text(plusR.x + (plusR.w - textWidth(nfPlus)) div 2, plusR.y + (plusR.h - FontH) div 2, nfPlus,
           th.text)
    if hit.clicked: result.added = true
  # a double click on the empty part of the strip: a new tab
  if addButton and live and ui.pressed and ui.clicks >= 2 and mouseIn(r) and
     not ui.pressUsed and x < r.x + r.w and ui.mx > x and ui.mx < strip.x + strip.w:
    ui.pressUsed = true
    result.added = true
  st.scrollX = off
  state(id + 97) = st
  # the strip is a stop for Tab (the arrow keys then move between tabs)
  if enabled: discard tabStop(id, r)
  ui.lastId = id
  ui.lastRect = r

template tabs*(sel: var int; labels: openArray[string]; body: untyped) =
  ## Tabs bound to `sel`; draw the page for `sel` in `body`.
  beginTabs(sel, labels)
  body
  endTabs()

template tabs*(sel: var int; labels: openArray[string]; sameHeight: bool;
               body: untyped) =
  ## Tabs whose page keeps the height of the tallest one shown so far
  ## (property sheets, settings dialogs).
  beginTabs(sel, labels, sameHeight)
  body
  endTabs()

# ---- a drag near a scrolling area's edge scrolls it (0.93) ----------------------------------------

var
  edgeDragAt = -9              # (the frame a drag of a control's own was last on: `noteEdgeDrag`)
  edgeScrolledAt = -9          # (the frame an area scrolled under a drag: the ones round it wait)

proc noteEdgeDrag*() =
  ## A drag of the control's own -- a row moved by its grip, a card dragged on a board -- is on
  ## this frame: a scrolling area under it scrolls as the pointer nears its top or its foot, as
  ## it does for `startDrag`'s.
  edgeDragAt = ui.frameNo

proc edgeScroll*(y: var int; maxY: int; r: Rect): bool =
  ## While something is dragged, the scrolling area `r` -- its content `y` of `maxY` scrolled --
  ## scrolls when the pointer is near its top or its foot (or past them): 48 design pixels in,
  ## faster nearer the edge, 18 a frame at the most -- the innermost area first, the ones round
  ## it when it can go no further. True when it scrolled. (`beginScroll`'s and `beginPanel`'s
  ## areas do it themselves.)
  if maxY <= 0 or r.h <= 0 or edgeScrolledAt == ui.frameNo: return
  if not (ui.drag.active or edgeDragAt >= ui.frameNo - 1) or not ui.mouseDown: return
  if ui.mx < r.x or ui.mx >= r.x + r.w: return
  let band = max(1, min(dp(48), r.h div 4))
  var v = 0.0
  if ui.my < r.y + band and y > 0: v = -min(1.0, float(r.y + band - ui.my) / float(band))
  elif ui.my >= r.y + r.h - band and y < maxY: v = min(1.0, float(ui.my - (r.y + r.h - band) + 1) / float(band))
  if v == 0: return
  var step = int(round(v * abs(v) * float(dp(18))))
  if step == 0: step = if v < 0: -1 else: 1
  y = clamp(y + step, 0, maxY)
  edgeScrolledAt = ui.frameNo
  ui.redraw = true
  wakeIn(16)
  true

proc dropLine*(x, y, w: int; c = Color()) =
  ## Where a dragged thing will go between two others -- rows, cards --: a line across at `y`,
  ## `w` long, from `x`; in the newer looks a ring at its start, as drawing programs show it
  ## (0.93). `c`: its color (the accent's).
  let c = if c.a != 0: c else: accentColor()
  let t = max(2, dp(2))
  if glassLook():
    let rr = float(max(3, dp(4)))
    ring(float(x) + rr + 1, float(y), rr, float(t) * 0.8, c)
    fill(rect(x + int(2 * rr) + 1, y - t div 2, max(0, w - int(2 * rr) - 1), t), c)
  else: fill(rect(x, y - t div 2, w, t), c)

proc dashedRoundFrame*(r: Rect; radius, width: float; c: Color; dash = 0) =
  ## The outline of a rounded rectangle in dashes (`dash` long, as far apart; 0: 4 design pixels)
  ## -- where a dragged row or card will land, a place to drop files (0.93). Its corners drawn
  ## whole, its sides in dashes.
  if r.w <= 0 or r.h <= 0: return
  let rad = min(radius, float(min(r.w, r.h)) / 2)
  let k = int(ceil(rad))
  let dl = if dash > 0: dash else: dp(4)
  let wd = max(1, int(round(width)))
  for (cx, cy) in [(r.x, r.y), (r.x + r.w - k, r.y), (r.x, r.y + r.h - k), (r.x + r.w - k, r.y + r.h - k)]:
    pushClip(rect(cx, cy, k, k))
    roundFrame(r, rad, width, c)
    popClip()
  var x = r.x + k + dl div 2
  while x < r.x + r.w - k:
    let e = min(x + dl, r.x + r.w - k)
    fill(rect(x, r.y, e - x, wd), c)
    fill(rect(x, r.y + r.h - wd, e - x, wd), c)
    x += 2 * dl
  var y = r.y + k + dl div 2
  while y < r.y + r.h - k:
    let e = min(y + dl, r.y + r.h - k)
    fill(rect(r.x, y, wd, e - y), c)
    fill(rect(r.x + r.w - wd, y, wd, e - y), c)
    y += 2 * dl

var scrollStack: seq[tuple[id: Id; r: Rect; framed, fine, scrolls: bool]]
var
  dlgClient: Rect      ## the dialog being drawn: its client area
  dlgTall: bool        ## ... scrolls

proc beginScroll*(height: int; key = ""; framed = true) =
  ## A framed area whose content scrolls (`key` tells several apart);
  ## `height` 0 or less: down to the bottom of the pane or window. Not
  ## `framed`: on the background it is in (a tab's page, a dialog), its
  ## scroll bar shown only when the content is taller.
  let r = place(0, (if height <= 0: fillH() else: height), fill = true)
  let id = makeId(fnv(key, static(fnv("scroll-panel"))))
  let st = state(id)
  if framed and not styledField(r):   # (0.99.43: in `fieldStyle`, as a list box)
    if glassLook(): endView(beginView(r, th.window)) else: fieldFrame(r)
  let inner = rect(r.x + 1, r.y + 1, r.w - 1 - barRoom(), r.h - 2)
  pushClip(inner)
  scrollStack.add (id, r, framed, beginFine(0, scrollFine(id, st.scrollY)), st.aux != 0)
  if st.aux != 0: inScroller(true)          # (taller than its place, as the last frame had it)
  ui.focusRect = rect(0, 0, 0, 0)
  beginClipped()
  pushFrame(rect(inner.x + Pad, inner.y + Pad - st.scrollY,
                 inner.w - 2 * Pad, 0))

proc endScroll*() =
  ## Ends a `beginScroll`: its scroll bar, the wheel, a finger, and Tab
  ## into a widget out of view.
  let ch = popFrame() + 2 * Pad
  endClipped()
  let (id, r, framed, fine, scrolls) = scrollStack.pop()
  if fine: endFine()
  if scrolls: inScroller(false)
  popClip()
  var st = state(id)
  let fineWas = scrollFine(id, st.scrollY)
  let maxY = max(0, ch - (r.h - 2))
  st.aux = ord(maxY > 0)
  var y = clamp(st.scrollY, 0, maxY)
  scrollWheel(id, y, maxY, r, 3 * ItemH)
  scrollPan(id, y, maxY, r)
  scrollTick(id, y, maxY)
  discard edgeScroll(y, maxY, r)
  # Tab into a widget out of view scrolls it into view (one a screen
  # reader asks to see too).
  let f = wantSeen()
  if f.w > 0:
    if f.y < r.y + 1: y = clamp(y - (r.y + 1 + Pad - f.y), 0, maxY)
    elif f.y + f.h > r.y + r.h - 1:
      y = clamp(y + (f.y + f.h + Pad - (r.y + r.h - 1)), 0, maxY)
  if framed or maxY > 0:
    # (0.99.49: within its frame in the newer looks)
    let inside = framed and glassLook()
    let lane = if inside: viewBar(r) else: rect(r.x + r.w - SbW, r.y, SbW, r.h)
    scrollBarFor(id + 9, id, lane, true, y, maxY, max(ItemH, r.h - 2 - ItemH), ItemH, paint = not inside)
    if inside: scrollBarPaint(id + 9, lane, true, y, maxY, max(ItemH, r.h - 2 - ItemH))
  if y != st.scrollY:
    st.scrollY = y
    ui.redraw = true
  elif scrollFine(id, y) != fineWas: ui.redraw = true
  state(id) = st

template scrollPanel*(height: int; body: untyped) =
  ## A framed area of `height` pixels whose content scrolls (-1: down to
  ## the bottom).
  beginScroll(height)
  body
  endScroll()

var panelStack: seq[tuple[id: Id; inner: Rect; top, reveal: int; glide: bool; underX, mark: int]]
var panelFine: seq[tuple[dy: int; on, scrolls: bool]]   # (0.99.59: ... and what `beginFine` was given, and said)
var panelOffsets: seq[int]   # (beside `panelStack`: how far each one's content is scrolled, as drawn)
var panelClips: seq[Rect]    # (... and the clip its content is drawn in, 0.99.3)

# ---- touch: the ends stretched, pull to refresh, the fast-scroll thumb ---------------------------

type PanelPull = object
  ## (a panel's stretch on a touch screen: pulled past its top or its end, as a phone's page)
  tracking, moved: bool     # the finger down in it; past the slop
  startY, lastY: int
  off: float                # > 0: pulled down at the top; < 0: up at the end (pixels)
  vel: float                # how fast `off` moves as it springs (pixels a millisecond)
  t: int                    # when it last sprang back a step
  wants: bool               # `pullRefresh` this frame: let go far enough asks for fresh content
  refreshing: bool          # ... and it is being fetched: held open, a spinner in it
  fired: bool               # let go past the threshold: true once to the app
  frame: int                # the frame it was last drawn in

var panelPulls: Table[Id, PanelPull]

template PullAt: int = dp(64)          # (how far a pull asks for fresh content)

proc stretched*(): bool =
  ## The ends of panels stretch under the finger and spring back, as on phones: a touch screen --
  ## as this system's scrollers do (0.99.4, `scrollFeel`).
  ui.touch

proc pullRefresh*(refreshing: bool): bool =
  ## Inside a panel (right after `beginPanel`), on a touch screen: pulling its content down from
  ## the top and letting go past a threshold asks for fresh content -- true once, with a tap felt.
  ## While `refreshing` is true it stays pulled open a little, a spinner turning in the room, and
  ## closes when it is false again. (Elsewhere: false, nothing drawn.)
  if panelStack.len == 0 or not stretched(): return false
  let (id, inner, _, _, _, _, _) = panelStack[^1]
  var ps = panelPulls.getOrDefault(id)
  ps.wants = true
  ps.refreshing = refreshing
  result = ps.fired
  ps.fired = false
  panelPulls[id] = ps
  let room = int(ps.off)
  if room <= dp(4) and not refreshing: return
  # the spinner in the room the pull opened, over the content's top
  let fineWas = putFineBy(0)               # (0.99.59: in its place, whatever the rows under it do)
  defer: discard putFineBy(fineWas)
  let d = dp(26)
  let cx = inner.x + inner.w div 2
  let cy = inner.y + max(d div 2 + dp(4), room div 2)
  pushClip(rect(inner.x, inner.y, inner.w, max(room, 0)))
  if glossLook() and not refreshing and room < PullAt:
    # (Gloss: iOS 6's drop -- a gray bead with the turning arrow on it, its foot drawn out
    # thinner the further it is pulled, until it lets go at the threshold)
    let t = clamp(float(room) / float(PullAt), 0, 1)
    let r0 = float(dp(15)) * (1 - 0.3 * t)
    let r1 = float(dp(15)) * (1 - 0.78 * t)
    let x = float(cx)
    let y0 = float(inner.y + dp(6)) + r0
    let y1 = max(y0, float(inner.y + room - dp(6)) - r1)
    # (a template, not a closure: its room is not made on every call -- a frame of a panel
    # allocates nothing, 0.97)
    template drop(g: float): seq[(float, float)] =
      var res: seq[(float, float)]
      for i in 0 .. 20:
        let a = PI + PI * float(i) / 20          # (the top half of the head)
        res.add (x + cos(a) * (r0 + g), y0 + sin(a) * (r0 + g))
      for i in 0 .. 20:
        # (the lower half: from the head's width at its middle down to the foot, narrowing)
        let a = PI * float(i) / 20
        let w = (r1 + g) + (r0 - r1) * (1 - sin(a))
        res.add (x + cos(a) * w, y0 + sin(a) * (y1 - y0 + r1 + g))
      res
    let slate = if onDark(): color(120, 126, 138) else: glossTint(color(146, 154, 167))
    polygon(drop(1.0), mixColor(slate, black, 0.35))
    polygonShaded(drop(0.0), mixColor(slate, white, 0.3), slate)
    let gs = style(size = r0 / float(FontH) * 1.25)
    let gx = int(x) - textWidth(nfRefresh, gs) div 2
    let gy = int(y0) - lineHeight(gs) div 2
    text(gx, gy - 1, nfRefresh, withAlpha(black, 70), gs)
    text(gx, gy, nfRefresh, white, gs)
    popClip()
    wakeIn(16)
    return
  let ink = if onDark(): withAlpha(white, 200) else: withAlpha(black, 150)
  let spokes = 12
  let turn = if refreshing: (ui.now div 80) mod spokes else: 0
  let shown = if refreshing: spokes else: clamp(int(float(spokes) * float(room) / float(PullAt)), 0, spokes)
  for k in 0 ..< shown:
    let a = float(k) * 2 * PI / float(spokes) - PI / 2
    let fade = if refreshing: 60 + 195 * ((k - turn + spokes) mod spokes) div spokes else: 220
    let (r0, r1) = (float(d) * 0.22, float(d) * 0.48)
    thickLine(float(cx) + cos(a) * r0, float(cy) + sin(a) * r0, float(cx) + cos(a) * r1,
              float(cy) + sin(a) * r1, float(max(2, dp(2))), withAlpha(ink, fade))
  popClip()
  if refreshing: wakeInShown(rect(cx - d div 2, cy - d div 2, d, d), 80, "a pull to refresh's spinner")

var feelSaid = false   # (the note of `pullStep`, said once)

proc pullStep(id: Id; inner: Rect; y: var int; maxY: int) =
  ## (endPanel's: the finger's pull past either end -- a pan up or down begun in it, no widget
  ## dragging by itself, no scroller inside it taking the gesture --, the spring back after it)
  var ps = panelPulls.getOrDefault(id)
  ps.frame = ui.frameNo
  # (0.99.4: as this system's scrollers do past an end -- `scrollFeel`: iOS's bounce, Android's
  # smaller give, a desktop's none -- but a pull to refresh, asked for, pulls anywhere)
  let feel = scrollFeel.overscroll
  let refreshTop = ps.wants and y <= 0
  let pulling = finger() and ui.mouseDown and ui.panAlong == 2 and not ui.dragsActive and
                freeAt(inner, ui.panFrom) and (ui.panOwner == 0 or ui.panOwner == uint32(id))
  let mine = pulling and (feel != osNone or refreshTop)
  when not defined(release):
    if pulling and feel != osBounce and not feelSaid and (y <= 0 or y >= maxY):
      # (R2: a rule changed is said -- what bounced before 0.99.4 now does as this system does)
      feelSaid = true
      stderr.writeLine "retroui: a pull past a panel's end does as this system's do (0.99.4: " &
                       "scrollFeel.overscroll = " & $feel & "; it bounced everywhere before) -- " &
                       "RETRO_SCROLL=ios, or scrollFeel = platformScrollFeel(\"ios\"), for the bounce"
  if mine:
    ps.tracking = true
    let d = float(-ui.panY)                   # (down: more than 0)
    let most = float(inner.h) * (if feel == osStretch and not refreshTop: 0.15 else: 0.4)
    let resist = if feel == osNone or refreshTop: max(0.55, scrollFeel.pullResist) else: scrollFeel.pullResist
    if y <= 0 and (d > 0 or ps.off > 0):
      # (past the top: held back more the further it goes; moved back first when it turns)
      if d > 0: ps.off += d * resist * max(0.1, 1 - ps.off / most)
      else: ps.off = max(0, ps.off + d)
      y = 0
    elif y >= maxY and (d < 0 or ps.off < 0) and feel != osNone:
      if d < 0: ps.off += d * resist * max(0.1, 1 + ps.off / most)
      else: ps.off = min(0, ps.off + d)
      y = maxY
  elif ps.tracking and not ui.mouseDown:
    # let go: past the threshold with `pullRefresh`, fresh content asked for
    ps.tracking = false
    ps.vel = 0
    if ps.wants and ps.off >= float(PullAt):
      ps.fired = true
      ps.refreshing = true
      if touchFeel != nil: touchFeel(5)
    ps.t = ui.now
  if not mine:
    # a flick that ran into an end goes on past it as far as its speed takes it, and comes
    # back (as phones' pages bounce): the speed handed to the spring
    let hit = flingHitEnd(id)
    if hit != 0 and maxY > 0 and feel != osNone:
      let most = if feel == osStretch: 1.0 else: 2.5
      ps.vel = clamp(-hit, -most, most)
      ps.t = ui.now - 16
  let goal = if ps.wants and (ps.refreshing or ps.fired): float(PullAt) * 0.75 else: 0.0
  if not ps.tracking and (ps.off != goal or ps.vel != 0):
    # (springing back -- to the spinner's room while it refreshes --: a spring damped just
    # enough not to swing past, in steps of a few milliseconds)
    if ps.t == 0: ps.t = ui.now - 16
    var dt = float(max(1, min(50, ui.now - ps.t)))
    ps.t = ui.now
    let w = 1 / max(10.0, scrollFeel.springMs)   # (its stiffness: back in about 0.4 s on iOS)
    while dt > 0:
      let h = min(dt, 4.0)
      let acc = -w * w * (ps.off - goal) - 2 * w * ps.vel
      ps.vel += acc * h
      ps.off += ps.vel * h
      dt -= h
    if abs(ps.off - goal) < 0.5 and abs(ps.vel) < 0.01:
      ps.off = goal
      ps.vel = 0
    if ps.off != goal or ps.vel != 0: wakeIn(16)
  elif ps.tracking: wakeIn(16)
  ps.wants = false
  if ps.off == 0 and ps.vel == 0 and not ps.tracking and not ps.fired and not ps.refreshing:
    panelPulls.del(id)
  else: panelPulls[id] = ps

type FastThumb = object
  shownAt: int              # (when the list last moved: the thumb shows for a while after)
  lastY: int
  grab: int                 # dragged: where in the thumb it was taken (-1: not dragged)

var fastThumbs: Table[Id, FastThumb]

proc fastScroll(id: Id; r: Rect; y: var int; maxY: int): bool =
  ## (a long page's thumb on a touch screen, as phones have it: shown while it moves, a pill at
  ## the right a finger drags to go anywhere at once; true while it is dragged)
  var ft = fastThumbs.getOrDefault(id, FastThumb(grab: -1))
  if y != ft.lastY:
    ft.lastY = y
    ft.shownAt = ui.now
  let tw = dp(6)
  let th = dp(44)
  let span = max(1, r.h - th - dp(8))
  let top = r.y + dp(4) + span * y div maxY
  let hitR = rect(r.x + r.w - dp(30), top - dp(6), dp(30), th + dp(12))
  let shown = ft.grab >= 0 or ui.now - ft.shownAt < 1500
  if shown and canInput() and ui.pressed and takePressIn(hitR):
    ft.grab = ui.my - top
    if touchFeel != nil: touchFeel(5)
  if ft.grab >= 0:
    if ui.mouseDown:
      y = clamp((ui.my - ft.grab - r.y - dp(4)) * maxY div span, 0, maxY)
      ft.shownAt = ui.now
      ft.lastY = y
      result = true
    else: ft.grab = -1
  let age = ui.now - ft.shownAt
  if shown:
    # (fading out after it stopped)
    let a = if ft.grab >= 0 or age < 1100: 1.0 else: max(0.0, 1 - float(age - 1100) / 400)
    let base = if onDark(): white else: color(60, 60, 64)
    let pill = rect(r.x + r.w - tw - dp(4), top, tw + (if ft.grab >= 0: dp(2) else: 0), th)
    roundRect(pill, float(pill.w) / 2, withAlpha(base, int(170 * a)))
    if age < 1500: wakeIn(40)
  fastThumbs[id] = ft

proc beginPanel*(height = -1; key = ""; plain = false; scrollBy = 0) =
  ## Starts a `panel`: a framed white area (as a list's) whose content sits
  ## `Pad` in from every side and scrolls when it is taller, with a scroll
  ## bar only then. `height` -1: down to the bottom of the pane or window.
  ## `plain`: no frame, no white (a `pane`: the dialog's own face). `scrollBy`: its content
  ## scrolled that many pixels on from where it was, this frame (0.97).
  let r = place(0, (if height <= 0: fillH() else: height), fill = true)
  let id = makeId(fnv(key, fnv("panel")))     # (fnv(key, static(fnv("panel"))), nothing allocated)
  var st = state(id)
  if scrollBy != 0 and st.aux != 0:
    st.scrollY = max(0, st.scrollY + scrollBy)
    state(id) = st
    scrollShift(id, scrollBy)
  if not plain and not styledField(r):    # (0.99.43: in `fieldStyle`, as a list box)
    endView(beginView(r, th.window))
  let inner = if plain: rect(r.x - Pad + 1, r.y - Pad + 1, r.w + 2 * Pad - 2, r.h + 2 * Pad - 2)
              else: rect(r.x + 2, r.y + 2, r.w - 3, r.h - 3)
  let over = st.aux != 0                     # (it was taller last frame)
  let y = if over: st.scrollY else: 0
  # (pulled past an end on a touch screen: the content follows the finger, held back)
  let pull = if id in panelPulls: int(panelPulls[id].off) else: 0
  # (a plain panel right under the glass effect's bars: it runs on up under them -- its content
  # where it was, what scrolls up showing through the glass)
  var clip = inner
  # (0.99.47, Jamra: cut at its own place where something is above it or below it -- a finger's Pad
  # is twice the gap, and rows were drawn over a bar's words --, half the gap past it at rest, for a
  # focus ring; under a bar (`navBar`, `appBar`) up to its foot; at the window's own edges as far as
  # they are)
  if plain:
    let past = min(Pad - 1, Gap div 2)
    if r.y - Pad > ui.barY + 1:
      let top = if barFoot.frame == ui.frameNo and barFoot.y in r.y - Pad .. r.y: barFoot.y
                elif y > 0: r.y
                else: r.y - past
      clip = rect(clip.x, top, clip.w, clip.y + clip.h - top)
    if r.y + r.h < ui.bottom - Pad - 2: clip.h = r.y + r.h + past - clip.y
  let mark = cmdMark()                       # (what is under it: its edges fade into that)
  let up = if plain: glassBandAbove(inner) else: 0
  if up > 0: clip = rect(inner.x, inner.y - up, inner.w, inner.h + up)
  if plain and fadingEdges():
    # (its edges fading: what scrolls kept to its own place, not a little past it over the bars
    # above and below it -- the fade is the edge; under the glass effect's bars, on up under them)
    let top = if up > 0: clip.y else: r.y
    clip = rect(clip.x, top, clip.w, r.y + r.h - top)
  pushClip(clip)
  beginClipped()
  nodeBegin(nkPanel, id, inner, key)
  nodeScroll(y - pull)
  ui.focusRect = rect(0, 0, 0, 0)
  panelStack.add (id, inner, inner.y + Pad - y, -1, true, (if up > 0: glassBand.r.x else: -1), mark)
  panelOffsets.add y - pull
  panelClips.add clipRect()
  # (0.99.59: between two units while it moves, or is pulled past its end)
  let fineY = scrollFine(id, y) + (if id in panelPulls and pxScale > 1: int(round((float(panelPulls[id].off) - float(pull)) * float(pxScale))) else: 0)
  panelFine.add (fineY, beginFine(0, fineY), over)
  if over: inScroller(true)
  pushFrame(rect(inner.x + Pad, inner.y + Pad - y + pull,
                 inner.w - 2 * Pad - (if over and not overlayBars(): SbW else: 0), inner.h - 2 * Pad))

var panelEndAsked: Id      # (the panel asked to stay at its end this frame: `panelScrollTo`)

proc endPanel*() =
  ## Ends a `beginPanel`.
  var ch = popFrame() + 2 * Pad
  nodeEnd()
  endClipped()
  let fine = panelFine.pop()
  let went = fine.on and endFine()
  if fine.scrolls: inScroller(false)
  popClip()
  let (id, inner, _, reveal, glide, underX, mark) = panelStack.pop()
  # (its content's commands noted: only scrolled by the next frame, its pixels are moved, 0.97)
  var flatC: Color
  let clip = panelClips.pop()
  noteScrolled(inner, panelOffsets.pop(), mark, flatUnder(inner, flatC, mark, holes = true), clip,
               fineDy = if went: fine.dy else: 0)
  # (0.99.47: where it is cut at its top -- its edge's line, its bar, its thumb start there)
  var seen = inner
  if underX < 0:
    seen.y = clamp(clip.y, inner.y, inner.y + Pad)
    seen.h = clamp(clip.y + clip.h, inner.y + inner.h - Pad, inner.y + inner.h) - seen.y
  let underBand = underX >= 0      # (it runs on up under the glass effect's bars at `underX`)
  # (down to the window's foot, under glass floating over it -- Glass's tab bar --: room to
  # scroll its end out from under it)
  if ui.floatInset > 0 and inner.y + inner.h >= ui.bottom - Pad - 2:
    ch += ui.floatInset
    ui.floatTaken = true
  var st = state(id)
  let maxY = if ch - inner.h > dp(2): ch - inner.h else: 0
  let fineWas = scrollFine(id, st.scrollY)
  var y = clamp(st.scrollY, 0, maxY)
  if reveal >= 0:
    let goal = clamp(reveal, 0, maxY)
    if not glide:
      scrollStop(id)
      y = goal
    elif scrollTarget(id, y) != goal: scrollTo(id, y, goal, maxY)
  var thumbHeld = false
  if maxY > 0 and overlayBars() and maxY > 2 * inner.h:
    thumbHeld = fastScroll(id + 41, seen, y, maxY)       # (a long page: its fast-scroll thumb)
  if maxY > 0 and not thumbHeld:
    scrollWheel(id, y, maxY, inner, 3 * ItemH)
    scrollPan(id, y, maxY, inner)
    scrollTick(id, y, maxY)
    discard edgeScroll(y, maxY, inner)        # (a drag near its edge, 0.93)
    let f = wantSeen()                        # Tab to a widget out of view
    if f.w > 0:
      if f.y < inner.y: y = clamp(y - (inner.y + Pad - f.y), 0, maxY)
      elif f.y + f.h > inner.y + inner.h:
        y = clamp(y + (f.y + f.h + Pad - (inner.y + inner.h)), 0, maxY)
  if stretched() and not thumbHeld: pullStep(id, inner, y, maxY)
  # (the newer looks: what scrolls out of sight fades at the edges, as HarmonyOS's lists do)
  # (its own place -- a plain one's runs a little past it, over the bars round it -- and only
  # when one flat color is under it there)
  var under: Color
  let own = inset(inner, Pad - 1)
  # (its middle looked at: the bars round it may cast a shadow, or their text reach, a little in)
  let faded = maxY > 0 and fadingEdges() and own.h > dp(64) and
              flatUnder(rect(own.x + dp(4), own.y + dp(24), own.w - dp(8), own.h - dp(48)), under, mark) and
              under.a > 0
  if faded:
    let bar = if overlayBars(): 0 else: SbW
    scrollFade(rect(own.x, own.y, own.w - bar, own.h), y, maxY, under, top = not underBand)
  if maxY > 0:
    if overlayBars(): scrollHint(id + 43, seen, y, maxY, line = maxY <= 2 * inner.h,
                                 edge = not underBand and not faded)
    else:
      scrollBarFor(id + 9, id, rect(inner.x + inner.w - SbW, seen.y, SbW, seen.h), true,
                   y, maxY, max(ItemH, inner.h - ItemH), ItemH)
  if underBand and y > 0: glassUnderNow(underX)     # (the bars' glass shows it)
  let over = ord(maxY > 0)
  if y != st.scrollY: noteMainScroll(inner, st.scrollY, y)
  if y != st.scrollY or over != st.aux:
    st.scrollY = y
    st.aux = over
    ui.redraw = true
  elif scrollFine(id, y) != fineWas: ui.redraw = true
  if st.aux2 != maxY:
    st.aux2 = maxY
    if panelEndAsked == id and st.scrollY != maxY:   # (it grew: `panelScrollTo`'s end is further on)
      st.scrollY = maxY
      ui.redraw = true
  if panelEndAsked == id: panelEndAsked = Id(0)
  state(id) = st

proc panelScrollBy*(dy: int) =
  ## Inside a `panel` (or `pane`): its content scrolled `dy` pixels from where it is, from the next
  ## frame, a flick going on as it was (0.97) -- what is in view kept in its place when what is
  ## above it grew, shrank or came in (`feed`).
  if panelStack.len == 0 or dy == 0: return
  let id = panelStack[^1].id
  var st = state(id)
  st.scrollY = max(0, st.scrollY + dy)
  state(id) = st
  scrollShift(id, dy)
  ui.redraw = true

proc panelScrollTo*(y: int) =
  ## Inside a `panel` (or `pane`): its content scrolled to `y` pixels from its top at once, from the
  ## next frame (0.97) -- a long way, where a glide would only blur (`feed`'s `scrollTo`).
  if panelStack.len == 0: return
  let id = panelStack[^1].id
  var st = state(id)
  # (0.99.60: at its end already, asked there again -- `panelScrollTo(high(int))` each frame, a chat that keeps its last
  # line in view --: nothing to do. Each frame was laid out four times over: moved past the end, and back)
  if st.aux2 > 0 and st.scrollY == st.aux2 and y >= st.aux2:
    panelEndAsked = id
    return
  if y == st.scrollY and not scrolling(id): return
  scrollStop(id)
  st.scrollY = max(0, y)
  state(id) = st
  ui.redraw = true

proc panelScrollY*(): int =
  ## Inside a `panel` (or `pane`): how far its content is scrolled, in pixels (0.97).
  if panelStack.len == 0: 0 else: state(panelStack[^1].id).scrollY

proc panelScrollOf*(key: string): int =
  ## How far the `panel` (or `pane`) of `key` is scrolled, in pixels -- read anywhere, before it
  ## is drawn this frame too: a bar over it growing solid as the page goes up under it (0.99).
  state(firstId(fnv(key, fnv("panel")))).scrollY

template barOver*(area: Rect; body: untyped) =
  ## The app's own bar at `area` -- where `place` put it, above the page -- drawn over the page's
  ## content (0.99): a plain panel (`pane`, `beginPanel(plain = true)`, `pageView`) starting right
  ## under it runs on up under it, what scrolls up showing through where the bar is see-through
  ## (`withAlpha`, `gradientFill`); presses on the bar are its own, none go to what is under it.
  ## `panelScrollOf` says how far the page under it has gone, to shade the bar by it.
  block:
    let barWas = layer()
    setLayer(LayerDialog)
    inputAs = LayerBase
    nodeBegin(nkBar, 0, area)
    body
    nodeEnd()
    inputAs = -1
    setLayer(barWas)
    ui.blockers.add area
    glassBand.r = area
    glassBand.frame = ui.frameNo
    ownBand = ui.frameNo

proc revealInPanel*(r: Rect; glide = true) =
  ## Inside a `panel` (or `pane`): scrolls it so that `r` (drawn this frame)
  ## comes to its top, or as near as it can: a message picked in a
  ## conversation, a heading jumped to. `glide` false: at once.
  if panelStack.len == 0: return
  let p = addr panelStack[^1]
  p.reveal = r.y - p.top
  p.glide = glide

template panel*(body: untyped) =
  ## A framed white area down to the bottom, its content `Pad` in from
  ## every edge, scrolling (with a scroll bar) only when it is taller: the
  ## page of an app beside a tree or a list, as in File Manager.
  beginPanel()
  body
  endPanel()

template panel*(height: int; body: untyped) =
  ## `panel` `height` pixels high.
  beginPanel(height)
  body
  endPanel()

# ---- rows in view -------------------------------------------------------------------------------

type RowsMemo {.acyclic.} = ref object
  pitch: int              ## same height: a row's height and the gap after it, as drawn
  heights: seq[int32]     ## varying: each row's, when it was last drawn (0: not yet)
  rel: int                ## (0.99.40) where the list starts in its panel's content (`scrollToRow`)
  est: int                ## ... a row's height guessed, for those not drawn yet

var rowsMemo: Table[Id, RowsMemo]

iterator visibleRows*(n: int; rowH = -1; key = ""; varying = false): int =
  ## The rows `0 ..< n` that are in view, to draw in the loop's body: in a
  ## `panel`, `scrollPanel`, `pane` or the page, a list you draw yourself
  ## costs what is on the screen, not its length (3,000 labels, a release
  ## build: 1.5 ms a frame drawn all, under 0.1 ms so; `tests/test_rows.nim`
  ## measures it). The others keep their room, so
  ## the scroll bar and what comes after are where they would be.
  ##
  ## Each row is what the body places in the column for its index, the same
  ## height each (`rowH`: its cells' height, `ItemH` when -1; measured as
  ## drawn) or, `varying`, its own -- text that wraps, a message with a
  ## picture: each row's is kept from the last time it was drawn, `rowH`
  ## guessed for those not drawn yet. `key` tells several lists apart.
  ## Rows not drawn take no focus, no Tab stop; never `break` out of it (the
  ## room of the rows after would be lost). In a `row` it draws them all.
  ##
  ## .. code-block:: nim
  ##   panel:
  ##     for i in visibleRows(lines.len, key = "log"):
  ##       withId(i): label(lines[i])
  let est = (if rowH > 0: rowH else: ItemH) + Gap
  if n > 0 and not inColumn():
    for i in 0 ..< n: yield i
  elif n > 0:
    let id = makeId(fnv(key, static(fnv("visible-rows"))))
    var m = rowsMemo.getOrDefault(id)
    if m == nil:
      m = RowsMemo()
      rowsMemo[id] = m
    # (a row's height is kept until it is drawn again: wider or narrower,
    # the rows in view are measured anew, the others as they were)
    let clip = clipRect()
    let top0 = layoutY()
    m.rel = if panelStack.len > 0: top0 - panelStack[^1].top else: top0
    m.est = est
    var changed = false
    if not varying:
      let p = if m.pitch > 0: m.pitch else: est
      let first = clamp((clip.y - top0) div p, 0, n)
      let last = if clip.y + clip.h <= top0: -1
                 else: min(n - 1, (clip.y + clip.h - top0 - 1) div p)
      skipDown(first * p)
      for i in first .. last:
        let y0 = layoutY()
        yield i
        let got = layoutY() - y0
        if i == first and got > 0 and got != m.pitch:   # (the first one's: all alike)
          m.pitch = got
          changed = true
      skipDown((n - max(last + 1, first)) * p)
    else:
      if m.heights.len != n: m.heights.setLen(n)
      var y = top0
      var i = 0
      while i < n:                        # (the rows above the view: room only)
        let h = if m.heights[i] > 0: int(m.heights[i]) else: est
        if y + h - Gap > clip.y: break
        y += h
        inc i
      skipDown(y - top0)
      while i < n and layoutY() < clip.y + clip.h:
        let y0 = layoutY()
        yield i
        let got = layoutY() - y0
        if got > 0 and got != int(m.heights[i]):
          if m.heights[i] != 0 or got != est: changed = true
          m.heights[i] = int32(got)
        inc i
      var rest = 0
      while i < n:
        rest += (if m.heights[i] > 0: int(m.heights[i]) else: est)
        inc i
      skipDown(rest)
    # (a guess that was wrong: once more, where the rows really are)
    if changed: ui.redraw = true

proc scrollToRow*(row: int; key = ""; glide = false) =
  ## (0.99.40, Kaff) In the `panel` (or `pane`) a `visibleRows` list of `key` is in: scrolled so
  ## its row `row` comes to the top -- from the rows' heights as they were last drawn, those not
  ## drawn yet guessed --, at once from the next frame, or gliding there (`glide`). Call it inside
  ## that panel. Nothing before the list was drawn once.
  if panelStack.len == 0: return
  let m = rowsMemo.getOrDefault(makeId(fnv(key, static(fnv("visible-rows")))))
  if m == nil: return
  var y = m.rel
  if m.heights.len > 0:
    for i in 0 ..< clamp(row, 0, m.heights.len):
      y += (if m.heights[i] > 0: int(m.heights[i]) else: m.est)
  else: y += max(0, row) * (if m.pitch > 0: m.pitch else: m.est)
  if glide: revealInPanel(rect(0, panelStack[^1].top + y, 1, 1))
  else: panelScrollTo(y)

type VisibleCell* = object
  ## (0.99.45) A cell of `visibleCells`: which, where, and what happened to it.
  i*: int          ## its index
  r*: Rect         ## its place
  hit*: Hit        ## the kit's: a tap or Enter (`clicked`), pressed (`down`), a long press or a right
                   ## click (`held`), the keys on it (`focused`)

iterator visibleCells*(n: int; cellH: int; cellW = 0; gap = -1; key = ""): VisibleCell =
  ## (0.99.45) Cells `0 ..< n` -- posters, tiles, rows of your own -- laid in rows across the room
  ## there is, as many a row as fit `cellW` and stretched to fill it (`cellW` 0: one a row, the whole
  ## width -- a list), `gap` between them (-1: the look's). Only those in view are yielded -- in a
  ## `scrollPanel`, a `pane` or the page, a hundred thousand cost what a screenful does --, the
  ## others' room kept. Each is a control of the kit's: tapped or Enter, `hit.clicked`; held,
  ## `hit.held`; a remote's or a keyboard's arrows go from cell to cell, across and down a row,
  ## Home and End to the first and the last, Page Up and Down a screen, scrolling the one they reach
  ## into view; the look's ring goes round the one with the keys. Draw the cell at `c.r` in the
  ## loop's body. Ramsa TV drew three of these by hand, each with its own arrow keys.
  ##
  ## .. code-block:: nim
  ##   scrollPanel(-1):
  ##     for c in visibleCells(films.len, cellH = dp(240), cellW = dp(150), key = "films"):
  ##       poster(c.r, films[c.i], c.hit.down)
  ##       if c.hit.clicked: open(films[c.i])
  if n > 0:
    let g = if gap < 0: Gap else: gap
    let w = max(1, layoutWidth())
    let cols = if cellW <= 0: 1 else: max(1, (w + g) div (cellW + g))
    let cw = max(1, (w - (cols - 1) * g) div cols)
    let rowsN = (n + cols - 1) div cols
    let pitch = max(1, cellH + g)
    let all = place(0, rowsN * pitch - g, fill = true)
    let clip = clipRect()
    let seed = fnv(key, static(fnv("visible-cells")))
    template cellAt(i: int): Rect =
      let k = i
      let col = k mod cols
      rect(all.x + col * (cw + g), all.y + (k div cols) * pitch, cw, cellH)
    var moveTo = -1
    if clip.y + clip.h > all.y and clip.y < all.y + all.h:
      let first = clamp((clip.y - all.y) div pitch, 0, rowsN - 1)
      let last = clamp((clip.y + clip.h - all.y - 1) div pitch, 0, rowsN - 1)
      let page = max(1, last - first) * cols
      for i in first * cols .. min(n - 1, last * cols + cols - 1):
        var c = VisibleCell(i: i, r: cellAt(i))
        c.hit = interact(makeId(fnv(i, seed)), c.r)
        if c.hit.focused and canInput():
          # (a remote's or a keyboard's keys: from cell to cell -- across in the reading's way;
          # Enter is the cell's: a default button drawn before leaves it)
          ui.takesEnter = true
          let ahead = if ui.rtl: KeyLeft else: KeyRight
          let back = if ui.rtl: KeyRight else: KeyLeft
          if keyHit(KeyEnter) or keyHit(KeySpace): c.hit.clicked = true
          elif cols > 1 and i + 1 < n and keyHit(ahead): moveTo = i + 1
          elif cols > 1 and i > 0 and keyHit(back): moveTo = i - 1
          elif i + cols < n and keyHit(KeyDown): moveTo = i + cols
          elif i - cols >= 0 and keyHit(KeyUp): moveTo = i - cols
          elif i > 0 and keyHit(KeyHome): moveTo = 0
          elif i < n - 1 and keyHit(KeyEnd): moveTo = n - 1
          elif i < n - 1 and keyHit(KeyPageDown): moveTo = min(n - 1, i + page)
          elif i > 0 and keyHit(KeyPageUp): moveTo = max(0, i - page)
          if c.hit.focused: focusFrame(c.r)
        yield c
      if moveTo >= 0:
        # (the cell reached: the keys on it, brought into view -- one not drawn this frame
        # answers here, so the focus is not taken from it as from a control gone)
        let tr = cellAt(moveTo)
        let tid = firstId(fnv(moveTo, seed))
        if (moveTo div cols) < first or (moveTo div cols) > last:
          discard interact(tid, tr)
        ui.focus = tid
        ui.focusMoved = ui.frameNo
        ui.focusByKeys = true
        ui.focusCues = true
        bringIntoSight(tr)
        ui.redraw = true

template pane*(height: int; body: untyped) =
  ## An area `height` pixels high on the dialog's face (no frame) whose
  ## content scrolls when it is taller: the pages of a dialog that keeps its
  ## size (Preferences).
  beginPanel(height, plain = true)
  body
  endPanel()

# ---- menus ------------------------------------------------------------------

const MenuShadeN = 4      # (Glass: the soft shadow under a menu, in so many fills)

type PopMenu = object
  id: Id
  x, y, w, cy: int
  n, bg, measured, level: int
  shade: int        ## (Glass: the first of the soft shadow's fills, under its face)
  subAt: int        ## index of the item whose submenu is open, or -1
  colX: int         ## the column being filled (a menu taller than the screen
                    ## breaks into columns, as 3.1's long menus did)
  cols: int         ## how many columns so far
  bottom: int       ## the lowest a row may reach
  maxCy: int        ## the longest column's end
  natural: int      ## the height of the rows in one column
  mark: int         ## where its drawing starts (`cmdMark`)
  fixedTop: bool    ## a menu bar's (it stays under its title)
  letters: seq[char]  ## each item's underlined letter ('\0': none, or disabled)
  arrowX: int       ## (Gloss: where its arrow points up at its title; 0: none)

var
  menuLetters: Table[Id, seq[char]]
    ## (each open menu's items' letters, as the last frame drew them: a
    ## letter two items have lights the next of them, as Windows' menus do)
  barX: int
  barIds: seq[Id]
  barRow: int                    # (the menu bar's row the next title goes on)
  barRowsOf: array[bool, int] = [1, 1]
    ## (its rows last frame, the app's window's and a window's of its own:
    ## the menus wrap on a narrow screen)
  menuSwitch: int
  pms: seq[PopMenu]  ## the open menu, and its open submenus (one in another)
  lastPopup: Id
  waitSince: int

const MenuDepth = 4
  ## (a menu and the submenus open one in another: four deep at most)

var
  subIds: array[MenuDepth, Id]
    ## (the submenu each open menu has open, by the menu's level: 0 the menu's own)
  subHis: array[MenuDepth, int] = [-1, -1, -1, -1]   ## (... the item lit in it)
  subSpans: array[MenuDepth, tuple[a, b: int]] = [(-1, -1), (-1, -1), (-1, -1), (-1, -1)]
    ## (... its drawing, put over its menu's)
  subRects: array[MenuDepth, Rect]                   ## (... where it was drawn)
  aims: array[MenuDepth, tuple[x, y: int]]
    ## (where the pointer was last frame, by the menu's level: on its way to its submenu?)
  waitRows: array[MenuDepth, int] = [-1, -1, -1, -1]
    ## (the row the pointer rests on while the submenu stays open, by the menu's level)

proc closeSubs(level: int) =
  ## (the submenus open from the menu at `level` -- and those in them -- closed)
  for j in max(0, level) ..< MenuDepth: subIds[j] = 0

proc openSub(level: int; id: Id; hi: int) =
  ## (the menu at `level` opens its submenu `id`, item `hi` of it lit; one in it closes)
  subIds[level] = id
  subHis[level] = hi
  closeSubs(level + 1)
  ui.redraw = true

const SubMenuRest = 300
  ## (ms the pointer, on its way to an open submenu, may rest on another
  ## row before that row takes over; moving any other way, it does at once)

template pm: untyped = pms[^1]

template MenuRowH: int =
  ## A row of a drop-down menu: roomy as on the Win31 desktop (finger-sized
  ## on touch screens; a phone's 44 in its looks, Glass and Gloss: 0.87).
  (if lumenLook(): max(FontH + dp(8), dp(if fingers(): 40 else: 32))
   elif modernGlass() and fingers(): max(FontH + dp(14), dp(42))        # (0.99.46: iOS's 42)
   elif fingers(): (if phoneLook(): max(ItemH + 2, dp(44)) else: ItemH + 2)
   else: max(ItemH + 2, dp(21)))

template MenuPad: int = (if modernGlass() and fingers(): dp(10) else: 3)
  ## (0.99.46: over a menu's first row and under its last -- iOS's roomier, its corners round)

var menuMarks: seq[Id]
  ## (0.99.46, Lumen: the menus with a checked item -- the words of all of theirs start past the
  ## column of their marks)

proc hiOf(level: int): var int =
  if level == 0: return ui.popupHi
  return subHis[clamp(level - 1, 0, MenuDepth - 1)]

# ---- the menus walked, not drawn: what the command search lists (retroui/commandhud) ----------

type MenuCommand* = tuple[path: seq[string]; keys: string; enabled, checked: bool]
  ## An item of the menu bar's menus: its menus and its label (no '&'), its shortcut, whether it
  ## can be chosen now, whether it is checked.

var
  menuWalk*: bool
    ## This frame the menu bar's menus are walked, not drawn: each item noted in `menuWalked`
    ## (set before the menu bar by `menubarHooks.before`: the command search's).
  menuWalked*: seq[MenuCommand]
    ## The items the walk found, in the menus' order.
  menuWalkRun*: seq[string]
    ## An item to choose (its menus and label, as `menuWalked` has it): the walk's `menuItem`
    ## for it returns true, as a click would, and this is emptied.
  menubarHooks*: tuple[before, after: proc () {.nimcall.}]
    ## Called as the menu bar begins (before its menus) and as it ends (after them).
  walkDepth: int                  # (how deep in the menus the walk is: 0 not walking)
  walkPath: seq[string]

proc walkItem(label, shortcut: string; checked, enabled: bool): bool =
  var path = walkPath
  path.add splitMnemonic(label).text
  if menuWalkRun.len > 0 and enabled and menuWalkRun == path:
    menuWalkRun.setLen(0)
    result = true
  menuWalked.add (path, shortcut, enabled, checked)

var
  menuBarElsewhere*: proc (): bool {.nimcall.}
    ## (the menu bar's menus shown by the system -- a Mac's menu bar at the top of the screen,
    ## retroui/macmenu --: true while they are, and the window draws no bar of its own)
  barElsewhere: bool                # (this frame's menu bar is so)
  barH0: int                        # (0.99.47: how high it is now...
  barLead: int                      # ... how far down its menus start on it -- higher than one row
                                    # in the title bar's place --, and what the window's buttons
  barEnds: tuple[left, right: int]  # take of its first row, `titleBarRoom`)

proc beginMenubar*() =
  ## Starts the menu bar (see `menubar`).
  barElsewhere = menuBarElsewhere != nil and menuBarElsewhere()
  if barElsewhere:
    # (the system shows its menus: walked, not drawn, no room taken in the window)
    pushLayer(LayerBase)
    walkDepth = 0
    walkPath.setLen(0)
    if menubarHooks.before != nil: menubarHooks.before()
    return
  pushLayer(LayerBase)              # above the scrolled content, unclipped
  # (as many rows as its menus took last frame: on a phone they wrap)
  let barRows = barRowsOf[inWindow()]
  barH0 = MenuH * barRows
  if inTitlePlace(ui.barY): barH0 = max(barH0, titleStripLeast())
  barLead = (barH0 - MenuH * barRows) div 2
  let r = rect(ui.winX, ui.barY, ui.w, barH0)
  barEnds = titleBarRoom(r, if glossLook(): white else: th.text)     # (Gloss: its bar's words white)
  if glossLook():
    # (Gloss: a bar lit from above in the scheme's hue, as a tool bar was then)
    glossBarFill(r)
    hline(ui.winX, r.y + r.h, ui.w, withAlpha(black, 70))
  elif modernGlass():
    # (Glass, 0.87: the window's glass, lighter at its top, a hairline under it)
    roundRectShaded(r, 0, mixColor(th.window, white, if onDark(): 0.05 else: 0.6), th.window)
    hline(ui.winX, r.y + r.h, ui.w, glassHair())
  else:
    fill(r, th.window)
    hline(ui.winX, r.y + r.h, ui.w, th.edge)
  notePlaced(rect(r.x, r.y, r.w, r.h + 1))
  barX = ui.winX + ui.safe.left + barEnds.left
  barRow = 0
  barIds.setLen(0)
  menuSwitch = 0
  # (finger-sized: room under the bar, so a menu and the control under it are not a finger's
  # mistake apart -- 8 points at least, as the touch tours ask; 0.98)
  shiftContent(barH0 + 1 + (if fingers(): dp(4) else: 0))
  if accessOn: accessBegin(arMenuBar, "", r)
  walkDepth = 0
  walkPath.setLen(0)
  if menubarHooks.before != nil: menubarHooks.before()

proc endMenubar*() =
  ## Ends the menu bar: F10 opens its first menu; Left / Right go along it.
  if barElsewhere:
    popLayer()
    walkDepth = 0
    if menubarHooks.after != nil: menubarHooks.after()
    barElsewhere = false
    return
  if accessOn: accessEnd()
  if barRow == 0 and inTitlePlace(ui.barY):
    # (0.99.47: the window's title between the menus and its buttons, in the bar's middle where
    # there is room for it there)
    let x0 = barX + dp(12)
    let room = ui.winX + ui.w - ui.safe.right - barEnds.right - dp(12) - x0
    if room >= dp(48) and ui.title.len > 0:
      let t = ellipsizeKept(ui.title, room)
      let tw = textWidth(t[])
      text(clamp(ui.winX + (ui.w - tw) div 2, x0, x0 + room - tw), ui.barY + (barH0 - FontH) div 2,
           t[], if glossLook(): withAlpha(white, 210) else: hereMuted())
  popLayer()
  walkDepth = 0
  if menubarHooks.after != nil: menubarHooks.after()
  ui.barY += barH0 + 1 + (if fingers(): dp(4) else: 0)   # (a tool bar under it too)
  if barRow + 1 != barRowsOf[inWindow()]:
    barRowsOf[inWindow()] = barRow + 1   # (the rows its menus took: the bar that tall next frame)
    ui.redraw = true
  if ui.menuOpen and menuSwitch != 0 and barIds.len > 0:
    let i = barIds.find(ui.popup)
    if i >= 0:
      ui.popup = barIds[(i + menuSwitch + barIds.len) mod barIds.len]
      ui.popupHi = 0
      ui.redraw = true
  if ui.menuOpen and menuSwitch != 0: ui.popupOpened = true
  if barIds.len > 0: noteMenuBar(barIds[0])     # (F6 after the last area)
  # F10, or Alt pressed and let go alone: the first menu, its first item lit
  # (the arrows go on from there); again: closed
  let opener = (ui.key == KeyF10 and ShiftPressed notin ui.mods) or ui.altTapped
  if opener and ui.popup == 0 and barIds.len > 0 and
     ui.inputLayer == LayerBase and not ui.keyUsed:
    ui.popup = barIds[0]
    ui.menuOpen = true
    ui.popupHi = 0
    ui.popupOpened = true             # (drawn from the next frame: kept till then)
    ui.keyUsed = true
    ui.redraw = true
  elif opener and ui.menuOpen and barIds.find(ui.popup) >= 0 and not ui.keyUsed:
    ui.popup = 0
    ui.menuOpen = false
    ui.keyUsed = true
    ui.redraw = true

template menubar*(body: untyped) =
  ## The menu bar at the top of the window; call it first.
  beginMenubar()
  body
  endMenubar()

proc menuCols(st: WState; x, y: int; fixedTop: bool): int =
  ## (how many columns a menu opened at `x`, `y` takes, by last frame: one unless
  ## it is taller than the room it has -- 0.99.56: a foldable half open, in the half it is opened in)
  let area = popupRoom(rect(x, y, 0, 0))
  let room = if fixedTop: area.y + area.h - dp(6) - y else: area.h - dp(8)
  if st.caret == 0 or st.caret <= room: 1 else: max(1, st.anchor)

var menuSeen: Table[Id, tuple[frame, at: int]]   # (menus drawn: the frame last, when they opened)

proc beginPopupMenu(id: Id; x, y: int; level = 0; fixedTop = false; arrowAt = -1): bool =
  ## (`fixedTop`: a menu bar's menu, which hangs from its title; `arrowAt`: Gloss's arrow
  ## points up there)
  let st = state(id)
  # (Gloss: the rows inside its frame -- under the arrow for a menu bar's menu)
  let edge = glossMenuEdge()
  let x = x + edge
  let y0 = y + edge + (if edge > 0 and arrowAt >= 0: max(6, dp(9)) else: 0)
  if level < MenuDepth: subSpans[level] = (-1, -1)
  if level == 0:
    if id != lastPopup:
      lastPopup = id
      closeSubs(0)
      for w in waitRows.mitems: w = -1
  # A menu that would pass the bottom of the screen moves up as far as it
  # needs (by last frame's height in one column); only one taller than the
  # whole screen -- or a menu bar's, which stays under its title -- goes on
  # in columns beside.
  let area = popupRoom(rect(x, y, 0, 0))     # (0.99.56: the half it is opened in, a foldable half open)
  let top = area.y + dp(2)
  let bottom = area.y + area.h - dp(6)       # (0.99.53, Qaws': over the keyboard, not behind it)
  let nh = st.caret
  var y = y0
  if menuBeside.id == id and id != 0 and level == 0:
    # (0.99.46: off what it is for: over it, else under it, else where the more room is)
    let h = if nh > 0: nh else: menuBeside.rows * MenuRowH + 2 * MenuPad
    let k = menuBeside.r
    let gap = dp(8)
    y = if k.y - gap - h >= top: k.y - gap - h
        elif k.y + k.h + gap + h <= bottom: k.y + k.h + gap
        elif k.y - top > bottom - k.y - k.h: top
        else: max(top, bottom - h)
  elif not fixedTop and nh > 0 and y + nh > bottom: y = max(top, bottom - nh)
  # (a phone's menu in its looks: as wide as a thumb's reach wants it, 0.87)
  let minW = if fingers() and phoneLook(): min(dp(250), area.w - dp(24)) else: dp(120)
  var m = PopMenu(id: id, x: x, y: y, w: max(st.aux, minW), cy: y + MenuPad,
                  level: level, subAt: -1, fixedTop: fixedTop,
                  arrowX: if edge > 0 and arrowAt >= 0: arrowAt else: 0)
  # (not measured yet: in one column -- a frame later it is in place)
  m.bottom = if nh == 0 and not fixedTop: high(int) div 4 else: bottom
  if nh > 0:
    # (in columns: of about the same height, not a full one and a stub)
    let rowsH = nh - 2 * MenuPad
    let avail = bottom - (y + MenuPad)
    if rowsH > avail and avail > MenuRowH:
      let cols = (rowsH + avail - 1) div avail
      let t = (rowsH + cols - 1) div cols
      m.bottom = min(bottom, y + MenuPad + t + MenuRowH + dp(9))
  m.cols = 1
  m.maxCy = m.cy
  let cols = menuCols(st, x, y, fixedTop)
  let (left, right) = if area.w < ui.w: (max(ui.winX, area.x), min(ui.winX + ui.w, area.x + area.w))
                      else: (ui.winX, ui.winX + ui.w)
  if m.x + m.w * cols + 3 + edge > right: m.x = max(left + edge, right - m.w * cols - 3 - edge)
  m.colX = m.x
  pushLayer(LayerPopup)
  m.mark = cmdMark()
  m.shade = -1
  if glassLook():
    m.shade = reserveFill()
    for k in 1 ..< MenuShadeN: discard reserveFill()
  m.bg = reserveFill()
  pms.add m
  if accessOn:
    # (its items go inside; its place is known once they are drawn)
    accessBegin(arMenu, "", rect(m.x, y, m.w, MenuRowH), accessSubId(id, 9999))
  true

proc endMenu*() =
  ## Ends an open menu (`beginMenu`, `beginSubmenu`, `beginContextMenu`,
  ## `beginPopupMenuFor`): draws its frame; Up, Down, Home, End, Esc.
  if walkDepth > 0:
    dec walkDepth
    if walkPath.len > 0: walkPath.setLen(walkPath.len - 1)
    return
  var m = pms.pop()
  if menuLetters.getOrDefault(m.id) != m.letters: menuLetters[m.id] = move m.letters
  if menuLetters.len > 64: menuLetters.clear()     # (menus opened long ago)
  let r = rect(m.x, m.y, m.w * m.cols, max(m.cy, m.maxCy) - m.y + MenuPad)
  notePlaced(r)
  if accessOn: accessEnd(r)
  let edge = glossMenuEdge()
  let arrowH = if m.arrowX > 0: max(6, dp(9)) else: 0
  if menuStyle.styleOn:
    # (the app's `menuStyle`, 0.99.43: its face, corners, line and shadow -- its fills kept
    # before its items, as the looks' are)
    let ms = menuStyle
    let rad = min(styleRadius(ms, r), float(dp(24)))
    if m.shade >= 0:
      for k in 0 ..< MenuShadeN:
        let g = k + 1
        patchRoundRect(m.shade + k, rect(r.x - g + 1, r.y - g + 3, r.w + 2 * g - 2, r.h + 2 * g - 2),
                       rad + float(g), withAlpha(color(0, 0, 0), if ms.shadow > 0: max(0, 22 - 5 * k) else: 0),
                       width = float(g + 3))
    patchRoundRect(m.bg, r, rad, ms.face.color)
    if ms.border.a != 0: roundFrame(r, rad, max(1.0, dpf(if ms.borderWidth > 0: ms.borderWidth else: 1.0)), ms.border)
  elif lumenLook():
    # (0.99.46: WinUI's flyout: acrylic -- what is under it blurred through near white --, corners
    # of 8, a faint line, one soft shadow eight down)
    let rad = lumenRadius(r, true)
    if m.shade >= 0: lumenShadow(r, rad, slot = m.shade)
    if lumenAcrylic(): patchBlur(m.bg, r, dp(30), lumenColor(liFlyout), rad)
    else: patchRoundRect(m.bg, r, rad, th.tip)
    roundFrame(r, rad, 1, lumenColor(liFlyoutLine))
  elif edge > 0:
    # (Gloss: as a popover was then -- its rows on white in a dark frame in the scheme's hue,
    # lit at its top, an arrow up at the title it hangs from, a deep shadow under it)
    let fr = inset(r, -edge)
    let rad = float(dp(10))
    if m.shade >= 0:
      for k in 0 ..< MenuShadeN:
        let g = k + 1
        patchRoundRect(m.shade + k, rect(fr.x - g + 1, fr.y - g + 4, fr.w + 2 * g - 2, fr.h + 2 * g - 2),
                       rad + float(g), withAlpha(color(0, 0, 0), 30 - 6 * k), width = float(g + 3))
    patchFill(m.bg, r, th.field)
    glossPopoverFrame(r, if m.arrowX > 0: m.arrowX else: -1)
  elif glassLook():
    # (Glass: rounded, a hairline round it, a soft shadow under it -- its fills kept before its
    # face; frosted, what is under it blurred through it)
    let rad = float(dp(if modernGlass() and glassFx() and fingers(): 32 else: 8))
    if m.shade >= 0:
      for k in 0 ..< MenuShadeN:
        let g = k + 1
        patchRoundRect(m.shade + k, rect(r.x - g + 1, r.y - g + 3, r.w + 2 * g - 2, r.h + 2 * g - 2),
                       rad + float(g), withAlpha(color(0, 0, 0), if onDark(): 34 - 5 * k else: 12 - 2 * k),
                       width = float(g + 3))
    if glassFx() and frosted():
      # (the glass effect: the glass material, as the bars' and the sheets')
      materialBehind(m.bg, r, float(dp(if fingers(): 32 else: 12)), lift = 0)      # (0.99.46: iOS's 32)
    else:
      if frosted() and not glassSolid: patchBlur(m.bg, r, dp(16), withAlpha(th.window, int(frostAlpha())), rad)
      else: patchRoundRect(m.bg, r, rad, th.window)
      roundFrame(r, rad, 1, glassHair())
  else:
    patchFill(m.bg, r, th.window)
    box(r, th.edge)
    # the hard black shadow of the Win31 menus, 3 pixels down and right
    fill(r.x + 3, r.y + r.h, r.w, 3, th.frame)
    fill(r.x + r.w, r.y + 3, 3, r.h, th.frame)
  # (its place for the clicks it keeps: Gloss's frame and arrow with it)
  let pr = rect(r.x - edge, r.y - edge - arrowH, r.w + 2 * edge, r.h + 2 * edge + arrowH)
  if m.level == 0: ui.popupRectNow = rect(pr.x, pr.y, pr.w + 3, pr.h + 3)
  elif ui.popupRect2Now.w == 0: ui.popupRect2Now = rect(pr.x, pr.y, pr.w + 3, pr.h + 3)
  else:
    # (submenus one in another: the box round them all)
    let o = ui.popupRect2Now
    let x0 = min(o.x, pr.x)
    let y0 = min(o.y, pr.y)
    ui.popupRect2Now = rect(x0, y0, max(o.x + o.w, pr.x + pr.w + 3) - x0, max(o.y + o.h, pr.y + pr.h + 3) - y0)
  # (the lines between columns)
  for c in 1 ..< m.cols: vline(m.x + c * m.w, m.y + 2, r.h - 4, th.shadow)
  if glassFx() and smoothScrolling:
    # (the glass effect: a menu grows out of where it hangs from as it opens, in a sixth of a
    # second -- its button turning into it)
    let seen = menuSeen.getOrDefault(m.id, (-10, 0))
    let at = if seen.frame < ui.frameNo - 1: ui.now else: seen.at
    menuSeen[m.id] = (ui.frameNo, at)
    let t = float(ui.now - at) / 170.0
    if t < 1:
      let e = 1 - (1 - t) * (1 - t) * (1 - t)
      let w0 = min(r.w, dp(90))
      let h0 = min(r.h, MenuRowH + dp(6))
      let gw = int(float(w0) + float(r.w - w0) * e)
      let gh = int(float(h0) + float(r.h - h0) * e)
      clipSpan(m.mark, cmdMark(), rect(r.x - dp(8), r.y - dp(8), gw + dp(16), gh + dp(16)))
      wakeIn(16)
    if menuSeen.len > 64: menuSeen.clear()
  let lv = clamp(m.level, 0, MenuDepth - 1)
  if m.level >= 1:
    # (a submenu: where it is, for the menu it opened from)
    subSpans[lv - 1] = (m.mark, cmdMark())
    subRects[lv - 1] = rect(pr.x, pr.y, pr.w + 3, pr.h + 3)
    if subRects[lv - 1].contains(point(ui.mx, ui.my)): waitRows[lv - 1] = -1
  aims[lv] = (ui.mx, ui.my)
  if subIds[lv] == 0: subRects[lv] = rect(0, 0, 0, 0)
  if subSpans[lv].a >= 0:
    # (its submenu over the rows and frame of this menu drawn after it)
    let e = cmdMark()
    let sp = subSpans[lv]
    if sp.a < sp.b and sp.b <= e:
      reorderSpans([sp, (sp.b, e)], [1, 0])
    subSpans[lv] = (-1, -1)
  var st = state(m.id)
  let natural = m.natural + 2 * MenuPad
  if m.measured != st.aux or r.h != st.aux2 or m.cols != st.anchor or
     natural != st.caret:
    st.aux = m.measured
    st.aux2 = r.h
    st.anchor = m.cols
    st.caret = natural
    state(m.id) = st
    ui.redraw = true
  if canInput() and not ui.keyUsed and subIds[lv] == 0:
    var hi = addr hiOf(m.level)
    case wayKey()
    of KeyUp:
      hi[] = (max(0, hi[]) + m.n - 1) mod max(1, m.n)
      ui.keyUsed = true
    of KeyDown:
      hi[] = (hi[] + 1) mod max(1, m.n)
      ui.keyUsed = true
    of KeyHome:
      hi[] = 0
      ui.keyUsed = true
    of KeyEnd:
      hi[] = max(0, m.n - 1)
      ui.keyUsed = true
    of KeyLeft:
      if m.level >= 1: closeSubs(lv - 1)
      else: menuSwitch = -1
      ui.keyUsed = true
    of KeyRight:
      if m.level == 0: menuSwitch = 1
      ui.keyUsed = true
    of KeyEsc:
      if m.level >= 1: closeSubs(lv - 1)
      else:
        ui.popup = 0
        ui.menuOpen = false
      ui.keyUsed = true
    else: discard
  popLayer()


proc menuBold(): bool {.inline.} = boldMenus and not glassLook()

proc beginMenu*(title: string): bool =
  ## A menu of the menu bar (see `menu`): true while it is open (draw its
  ## items, then `endMenu`).
  if barElsewhere:
    # (the system shows the menus: this one only walked, when they are)
    if not menuWalk: return false
    walkDepth = 1
    walkPath = @[splitMnemonic(title).text]
    menuWalked.add (walkPath & "\x01", "", true, false)    # (where a menu starts)
    return true
  let id = idOfLabel("menu:", title)
  let tw = labelWidth(title, menuBold()) + dp(16)
  if barX + tw > ui.winX + ui.w - ui.safe.right - (if barRow == 0: barEnds.right else: 0) and
     barX > ui.winX + ui.safe.left + (if barRow == 0: barEnds.left else: 0):
    # (no room left on this row: the next one -- a phone's narrow screen)
    barX = ui.winX + ui.safe.left
    inc barRow
  let tr = rect(barX, ui.barY + barLead + barRow * MenuH, tw, MenuH)
  notePlaced(tr)
  barX += tr.w
  barIds.add id
  let barLive = ui.inputLayer == LayerBase or
                (ui.inputLayer == LayerPopup and ui.menuOpen)
  if barLive and tr.contains(point(ui.mx, ui.my)):
    if ui.pressed and not ui.pressUsed:
      ui.pressUsed = true
      if ui.popup == id:
        ui.popup = 0
        ui.menuOpen = false
      else:
        ui.popup = id
        ui.menuOpen = true
        ui.popupHi = -1
      ui.redraw = true
    elif ui.menuOpen and ui.popup != id and ui.popup != 0 and (ui.mouseMoved or ui.mouseDown):
      # (the pointer moved onto another menu's title: that one opens -- only
      # when it moved: a pointer resting there leaves the arrow keys free)
      ui.popup = id
      ui.popupHi = -1
      ui.redraw = true
  if barLive and ui.mnemonic != '\0' and mnemonicOf(title) == ui.mnemonic and
     not ui.keyUsed:
    ui.keyUsed = true
    ui.popup = id
    ui.menuOpen = true
    ui.popupHi = 0
    ui.redraw = true
  if accessPress != 0 and accessPress == id:
    # (a screen reader opened it)
    accessPress = 0
    ui.popup = id
    ui.menuOpen = true
    ui.popupHi = 0
    ui.redraw = true
  let open = ui.popup == id
  if accessOn:
    accessNode(arMenu, title, id = id, r = tr,
               states = {asExpandable, asFocusable} + (if open: {asExpanded} else: {}))
  let lx = tr.x + dp(8)
  if glossLook():
    # (Gloss: white titles pressed into the bar; the open one a bar button held down)
    let ty = tr.y + (MenuH - FontH) div 2
    if open: glossBarButton(rect(tr.x + dp(2), tr.y + dp(3), tr.w - dp(4), tr.h - dp(6)), true)
    elif barLive and canHover() and not ui.mouseDown and tr.contains(point(ui.mx, ui.my)):
      roundRect(rect(tr.x + dp(2), tr.y + dp(3), tr.w - dp(4), tr.h - dp(6)), float(dp(5)),
                withAlpha(white, 46))
    drawLabel(lx, ty - 1, title, withAlpha(black, 100), menuBold())
    drawLabel(lx, ty, title, white, menuBold())
  elif lumenLook():
    # (0.99.46: WinUI's: a veil behind the open one and the one under the pointer)
    let over = barLive and canHover() and tr.contains(point(ui.mx, ui.my))
    lumenSubtle(rect(tr.x + dp(1), tr.y + dp(3), tr.w - dp(2), tr.h - dp(6)), open or over, open)
    drawLabel(lx, tr.y + (MenuH - FontH) div 2, title, th.text)
  elif open:
    selectFill(tr)
    drawLabel(lx, tr.y + (MenuH - FontH) div 2, title, if glassLook(): selectInk() else: th.selectText, menuBold())
  else:
    if barLive and canHover() and not ui.mouseDown and
       tr.contains(point(ui.mx, ui.my)):
      fill(inset(tr, 1), hoverColor())
    drawLabel(lx, tr.y + (MenuH - FontH) div 2, title, th.text, menuBold())
  if menuWalk and walkDepth == 0:
    # (walked, not opened: its items noted)
    walkDepth = 1
    walkPath = @[splitMnemonic(title).text]
    return true
  if open: beginPopupMenu(id, tr.x, tr.y + tr.h, fixedTop = true, arrowAt = tr.x + tr.w div 2)
  else: false

template menu*(title: string; body: untyped) =
  ## A menu of the menu bar; `body` (its items) runs only while it is open.
  if beginMenu(title):
    body
    endMenu()

type MenuShown* = object
  ## What `showMenu` put aside (for `hideMenu`).
  popup: Id
  subs: array[MenuDepth, Id]
  open: bool
  hi: int
  subHis: array[MenuDepth, int]

proc showMenu*(path: openArray[string]): MenuShown =
  ## Opens the menu bar's menu `path[0]` -- and in it the submenu `path[1]`
  ## -- as if it had been clicked, for the menu bar drawn next: a designer
  ## showing the menu whose items are being set, a tour of an app. The
  ## titles are written as in `menu` and `submenu`; `hideMenu` puts back
  ## what was open.
  result = MenuShown(popup: ui.popup, open: ui.menuOpen, hi: ui.popupHi, subs: subIds,
                     subHis: subHis)
  if path.len == 0: return
  let id = peekId(fnv(path[0], fnv("menu:")))     # (the id its `menu` will take)
  ui.popup = id
  ui.menuOpen = true
  ui.popupHi = -1
  closeSubs(0)
  if path.len > 1: subIds[0] = mixId(id, fnv("sub:" & path[1]))
  subHis[0] = -1

proc hideMenu*(s: MenuShown) =
  ## What was open before `showMenu` open again.
  ui.popup = s.popup
  ui.menuOpen = s.open
  ui.popupHi = s.hi
  subIds = s.subs
  subHis = s.subHis

proc newMenuColumn() =
  ## (the open menu goes on in a column beside)
  pm.maxCy = max(pm.maxCy, pm.cy)
  pm.colX += pm.w
  inc pm.cols
  pm.cy = pm.y + MenuPad

proc menuSlot(h: int): Rect =
  ## (where the open menu's next row goes: under the last, or at the top of
  ## a new column when it would pass the bottom of the screen)
  if pm.cy + h > pm.bottom and pm.cy > pm.y + MenuPad + h: newMenuColumn()
  rect(pm.colX + 1, pm.cy, pm.w - 2, h)

var
  menuHintText: string            # (the lit item's hint, `menuHint`)
  menuHintAt = -5                 # (... the frame it was lit in)

proc stdMenuGlyph(label: string): string =
  ## (the icon of a usual command, by its words: the Glass look shows it beside the item)
  let t = splitMnemonic(label).text.toLowerAscii.strip(chars = {'.', ' ', '\xE2', '\x80', '\xA6'})
  case t
  of "cut": nfCut
  of "copy": nfCopy
  of "paste": nfPaste
  of "undo": nfUndo
  of "redo": nfRedo
  of "delete": nfTrash
  of "select all": nfSelectAll
  of "find", "search": nfSearch
  of "print": nfPrint
  of "save": nfSave
  of "share": nfShare
  of "new": nfPlus
  of "open": nfFolderOpen
  of "rename", "edit": nfPencil
  of "refresh", "reload": nfRefresh
  of "properties", "settings", "preferences", "options": nfCog
  of "close": nfWindowClose
  of "help": nfHelpCircle
  of "info", "get info", "about": nfInfoOutline
  of "export": nfFileExport
  else: ""

proc itemRow(label, shortcut: string; checked, enabled, arrowRight: bool;
             i: int; isDefault = false): Rect =
  ## Lays out and draws one row of the open menu (its shortcut in this
  ## system's words: Cmd+S on a Mac for Ctrl+S).
  let shortcut = shortcutText(shortcut)
  result = menuSlot(MenuRowH)
  notePlaced(result)
  pm.cy += result.h
  pm.natural += result.h
  let sw = if shortcut.len > 0: textWidth(shortcut, menuBold()) + dp(24) else: 0
  if not lumenLook(): pm.measured = max(pm.measured, labelWidth(label, menuBold()) + sw + dp(42))
  let r = result
  let hi = hiOf(pm.level) == i
  let gloss = glossLook()
  if lumenLook() and not menuStyle.styleOn:
    # (0.99.46: WinUI's row: a veil in from the menu's edges, its words at 16, the marks' column
    # when one of the menu's has one, the keys small and gray at its end)
    if checked and pm.id notin menuMarks:
      if menuMarks.len > 64: menuMarks.setLen(0)
      menuMarks.add pm.id
      ui.redraw = true
    let marks = pm.id in menuMarks
    let ks = style(size = 0.86)
    pm.measured = max(pm.measured, labelWidth(label, isDefault) + dp(31) + (if marks: dp(28) else: 0) +
                                   (if shortcut.len > 0: textWidth(shortcut, ks) + dp(24) else: 0) +
                                   (if arrowRight: dp(24) else: 0))
    if hi: roundRect(rect(r.x + dp(3), r.y + dp(2), r.w - dp(6), r.h - dp(4)), lumenRadius(r),
                     lumenColor(if ui.mouseDown and enabled: liSubtleDown else: liSubtleHot))
    let c = if enabled: th.text else: th.gray
    var lx = r.x + dp(15)
    let cy = float(r.y) + float(r.h) / 2
    if checked:
      let (cx, k, w) = (float(lx) + dpf(6), dpf(4.5), max(1.0, dpf(1.2)))
      checkStroke(cx, cy, k, w, c, 0.7)
    if marks: lx += dp(28)
    drawLabel(lx, r.y + (r.h - FontH) div 2, label, c, isDefault)
    if shortcut.len > 0:
      text(r.x + r.w - dp(15) - textWidth(shortcut, ks), r.y + (r.h - lineHeight(ks)) div 2 + dp(1), shortcut,
           if enabled: secondaryText() else: th.gray, ks)
    if arrowRight:
      let (ax, k, w) = (float(r.x + r.w) - dpf(18), dpf(4), max(1.0, dpf(1)))
      thickLine(ax - k / 2, cy - k, ax + k / 2, cy, w, if enabled: secondaryText() else: th.gray)
      thickLine(ax + k / 2, cy, ax - k / 2, cy + k, w, if enabled: secondaryText() else: th.gray)
    return
  if fingers() and phoneLook():
    # (a phone's menu, 0.87: a row a thumb hits, its words at the start, the usual command's
    # icon at the end, a hairline between rows; pressed, a tint under it, not the highlight;
    # Delete in red, as a phone's menus have it)
    let g = stdMenuGlyph(label)
    let red = g == nfTrash
    let c = if not enabled: th.gray elif red: badColor() elif gloss: th.fieldText else: th.text
    if modernGlass():
      # (0.99.46, as iOS's: no lines between its rows, the pressed one a soft capsule in from its
      # edges, the icons -- and the checks -- before the words, in one column)
      if hi: roundRect(rect(r.x + dp(10), r.y, r.w - dp(20), r.h), float(r.h) / 2,
                       if onDark(): withAlpha(white, 38) else: withAlpha(black, 20))
      let marked = checked or g.len > 0
      if marked and pm.id notin menuMarks:
        if menuMarks.len > 64: menuMarks.setLen(0)
        menuMarks.add pm.id
        ui.redraw = true
      let marks = pm.id in menuMarks
      var lx = r.x + dp(26)
      let cy = float(r.y) + float(r.h) / 2
      if checked:
        let (cx, k, w) = (float(lx) + dpf(9), dpf(6), max(1.6, dpf(2)))
        checkStroke(cx, cy, k, w, c)
      elif g.len > 0:
        let k = dp(20)
        image(lx, r.y + (r.h - k) div 2, glyphIcon(g, c, k))
      if marks: lx += dp(30)
      pm.measured = max(pm.measured, lx - r.x + labelWidth(label, isDefault) + dp(26) +
                                     (if shortcut.len > 0: textWidth(shortcut) + dp(16) elif arrowRight: dp(24) else: 0))
      drawLabel(lx, r.y + (r.h - FontH) div 2, label, c, isDefault)
      if arrowRight: dropArrow(r.x + r.w - dp(26) - dp(3), r.y + r.h div 2, if enabled: secondaryText() else: th.gray, dRight)
      elif shortcut.len > 0:
        text(r.x + r.w - dp(26) - textWidth(shortcut), r.y + (r.h - FontH) div 2, shortcut, secondaryText())
      return
    if r.y > pm.y + 4:
      hline(r.x + dp(12), r.y, r.w - dp(12), mixColor(if gloss: th.field else: th.window, c, 0.14))
    if hi: fill(r, withAlpha(th.text, if onDark(): 40 else: 22))
    let ty = r.y + (r.h - FontH) div 2
    var lx = r.x + dp(16)
    if checked:
      let k = float(max(dp(4), FontH div 4))
      let cx = float(lx + dp(4))
      let cy = float(r.y + r.h div 2)
      let w = max(1.8, float(dp(2)))
      checkStroke(cx, cy, k, w, accentColor())
      lx += dp(20)
    drawLabel(lx, ty, label, c, isDefault)
    # (0.99.51, Qaws': one that opens a menu as the others, its arrow where their icons are: it was a desktop's
    # row among a phone's)
    if arrowRight: dropArrow(r.x + r.w - dp(16) - dp(3), r.y + r.h div 2, if enabled: secondaryText() else: th.gray, dRight)
    elif g.len > 0:
      let k = dp(18)
      image(r.x + r.w - dp(16) - k, r.y + (r.h - k) div 2, glyphIcon(g, c, k))
    elif shortcut.len > 0:
      text(r.x + r.w - dp(16) - textWidth(shortcut), ty, shortcut, secondaryText())
    return
  let c = if not enabled: th.gray elif hi: selectInk(glow = true) elif gloss: th.fieldText else: th.text
  if gloss and r.y > pm.y + 4 and not hi:
    # (Gloss: a line between rows, as a list in a popover)
    hline(r.x, r.y, r.w, mixColor(th.field, th.fieldText, 0.12))
  if hi: selectFill(r, glow = true)
  let ty = r.y + (r.h - FontH) div 2
  if checked and gloss:
    # (Gloss: the check mark of a list, in the scheme's hue)
    let k = float(max(dp(4), FontH div 4))
    let cx = float(r.x + dp(11))
    let cy = float(r.y + r.h div 2)
    let w = max(1.8, float(dp(2)))
    let ck = if hi: c else: glossDetail()
    checkStroke(cx, cy, k, w, ck)
  elif checked:
    let m = rect(r.x + dp(7), r.y + (r.h - 7) div 2, checkMark[0].len, 7)
    unmirrored(m): pattern(m.x, m.y, checkMark, "k", [c])
  elif glassFx() and not arrowRight:
    let g = stdMenuGlyph(label)
    if g.len > 0:
      let k = dp(14)
      image(r.x + dp(4), r.y + (r.h - k) div 2, glyphIcon(g, c, k))
  drawLabel(r.x + dp(22), ty, label, c, menuBold() or isDefault)
  if isDefault and menuBold():
    drawLabel(r.x + dp(22) + 1, ty, label, c, true)   # (all are bold: this one bolder)
  if shortcut.len > 0:
    text(r.x + r.w - dp(14) - textWidth(shortcut, menuBold()), ty, shortcut, c, menuBold())
  if arrowRight: arrow(r.x + r.w - dp(10), r.y + r.h div 2, dRight, c)

proc overSub(): bool =
  ## (the pointer is on an open submenu of this menu -- or one in it --, over this menu's rows:
  ## they leave it alone)
  for j in clamp(pm.level, 0, MenuDepth - 1) ..< MenuDepth:
    if subIds[j] != 0 and subRects[j].contains(point(ui.mx, ui.my)): return true

proc towardSub(): bool =
  ## (the pointer moving toward the open submenu: inside the triangle from
  ## where it was last frame to the submenu's near edge. The rows it crosses
  ## on the way -- another column of the menu among them -- leave it open;
  ## moving any other way, down the menu say, the row under it takes over
  ## at once, as Windows' and the Mac's menus do)
  let lv = clamp(pm.level, 0, MenuDepth - 1)
  let subRect = subRects[lv]
  let (aimX, aimY) = aims[lv]
  if subIds[lv] == 0 or subRect.w == 0 or ui.mouseDown or ui.mx == aimX: return false
  let right = subRect.x >= aimX
  if right != (ui.mx > aimX): return false
  let nx = float(if right: subRect.x else: subRect.x + subRect.w)
  let ax = float(aimX)
  let ay = float(aimY)
  if abs(nx - ax) < 1: return true
  let t = (float(ui.mx) - ax) / (nx - ax)         # (how far to that edge)
  if t <= 0: return false
  let slack = float(dp(6))
  let top = ay + (float(subRect.y) - slack - ay) * t
  let bottom = ay + (float(subRect.y + subRect.h) + slack - ay) * t
  float(ui.my) >= top and float(ui.my) <= bottom

proc rowTakesOver(i: int): bool =
  ## (row `i` under the pointer, another submenu open: true when the row
  ## takes over -- a click, a move that is not toward the submenu, a rest
  ## on the way of `SubMenuRest`; false while it heads for the submenu)
  let lv = clamp(pm.level, 0, MenuDepth - 1)
  if ui.pressed: return true
  if ui.mouseMoved:
    if not towardSub():
      waitRows[lv] = -1
      return true
    waitRows[lv] = i                      # (on its way: the rest starts again)
    waitSince = ui.now
    wakeIn(SubMenuRest)
    return false
  if waitRows[lv] != i: return false
  let left = SubMenuRest - (ui.now - waitSince)
  if left > 0:
    wakeIn(left)
    return false
  waitRows[lv] = -1
  true

proc menuKeysLive(): bool =
  ## Keys reach this menu level: a menu with an open submenu leaves them
  ## to the submenu.
  canInput() and not ui.keyUsed and subIds[clamp(pm.level, 0, MenuDepth - 1)] == 0

proc menuLetter(label: string; enabled: bool; i, level: int): bool =
  ## (the letter pressed is item `i`'s: true when it is chosen by it -- the
  ## only item with that letter; one of several: the next of them is lit
  ## instead, as in Windows, and the key taken)
  let c = if enabled: mnemonicOf(label) else: '\0'
  pm.letters.add(if c in {'a'..'z', '0'..'9'}: c else: '\0')
  if not menuKeysLive() or c == '\0' or ui.mods * {CtrlPressed, AltPressed} != {}: return
  let k = if ui.key in KeyA..KeyZ: char(ord('a') + ord(ui.key) - ord(KeyA))
          elif ui.key in Key0..Key9: char(ord('0') + ord(ui.key) - ord(Key0))
          else: '\0'
  if k != c: return
  ui.keyUsed = true
  # (the letter is the menu's, not typed in the box with the focus: its text
  # came with this frame's events, or comes with the next one's)
  if ui.typed.len > 0: ui.typed = "" else: dropKeyText = true
  let before = menuLetters.getOrDefault(pm.id)
  var same = 0
  for x in before:
    if x == c: inc same
  if same <= 1: return true
  # several: from the one lit on, the next that has it
  let n = before.len
  let at = hiOf(level)
  for step in 1 .. n:
    let j = (at + step + n) mod n
    if j >= 0 and before[j] == c:
      hiOf(level) = j
      break
  ui.redraw = true

proc menuHint*(): string =
  ## What the menu item lit now says of itself (its `hint`): `statusbar` shows it across the
  ## whole bar while a menu is open, as the guide asks ("Copies the selection to the
  ## Clipboard"; for one grayed, why). Empty when no menu is open or its item has none.
  if menuHintAt >= ui.frameNo - 1 and (ui.menuOpen or ui.popup != 0): menuHintText else: ""

proc menuItem*(label: string; shortcut = ""; checked = false;
               enabled = true; hint = ""; isDefault = false): bool =
  ## An item of the open menu; true when chosen. `hint`: a line saying what it does (or, grayed,
  ## why it can't now), shown in the status bar while it is lit (`menuHint`). `isDefault`: the
  ## item a double click does (Open in a file's menu), drawn bolder. In the Glass look the usual
  ## commands -- Cut, Copy, Paste, Undo, Redo, Delete, Find, Print, Save, Share... -- show their
  ## icon beside them by themselves.
  if walkDepth > 0: return walkItem(label, shortcut, checked, enabled)
  let i = pm.n
  inc pm.n
  let level = pm.level
  let r = menuSlot(MenuRowH)
  if canInput() and not overSub():
    let lv = clamp(level, 0, MenuDepth - 1)
    if mouseIn(r) and (ui.mouseMoved or ui.mouseDown or waitRows[lv] == i):
      if subIds[lv] != 0:
        if rowTakesOver(i):
          hiOf(level) = i
          closeSubs(lv)
          ui.redraw = true
      else:
        hiOf(level) = i
    # chosen on release (not the release of the long press that opened it)
    if ui.released and mouseIn(r) and enabled and not (finger() and longPressed()):
      result = true
  if menuKeysLive():
    if hiOf(level) == i and enabled and keyHit(KeyEnter): result = true  # (an open menu's)
  if menuLetter(label, enabled, i, level): result = true
  let itemId = accessSubId(pm.id, i)
  if accessPress != 0 and accessPress == itemId and enabled:
    # (a screen reader chose it)
    accessPress = 0
    result = true
  if result:
    ui.popup = 0
    ui.menuOpen = false
    closeSubs(0)
    ui.redraw = true
  discard itemRow(label, shortcut, checked, enabled, false, i, isDefault)
  if hint.len > 0 and hiOf(level) == i:
    if menuHintText != hint or menuHintAt < ui.frameNo - 1: ui.redraw = true
    menuHintText = hint
    menuHintAt = ui.frameNo
  if accessOn:
    let k = accessNode(arMenuItem, label, id = itemId, r = r,
                       states = offWhen(enabled) + (if checked: {asChecked} else: {}))
    if k >= 0: accessTree[k].key = shortcut
    accessItem(k, i + 1, 0)
    if hiOf(level) == i: accessFocus(k)

proc beginSubmenu*(label: string; enabled = true): bool =
  ## An item that opens a menu of its own (see `submenu`): true while it is
  ## open.
  if walkDepth > 0:
    if not enabled: return false
    inc walkDepth
    walkPath.add splitMnemonic(label).text
    if barElsewhere: menuWalked.add (walkPath & "\x01", "", true, false)   # (a submenu starts)
    return true
  let i = pm.n
  inc pm.n
  let level = pm.level
  let id = mixId(pm.id, fnv(label, static(fnv("sub:"))))
  let r = itemRow(label, "", false, enabled, true, i)
  let lv = clamp(level, 0, MenuDepth - 1)
  let deeper = level < MenuDepth - 1               # (room for a menu in it)
  if menuLetter(label, enabled and deeper, i, level):
    # (its letter: it opens, its first item lit)
    hiOf(level) = i
    openSub(lv, id, 0)
  if accessOn:
    let k = accessNode(arMenuItem, label, id = id, r = r,
                       states = offWhen(enabled) + {asExpandable} +
                                (if subIds[lv] == id: {asExpanded} else: {}))
    if hiOf(level) == i: accessFocus(k)
  if accessPress != 0 and accessPress == id and enabled and deeper:
    accessPress = 0
    hiOf(level) = i
    openSub(lv, id, 0)
  if not deeper or not enabled: return false
  if canInput() and not overSub():
    if mouseIn(r) and (ui.mouseMoved or ui.pressed or waitRows[lv] == i):
      if subIds[lv] == 0 or (subIds[lv] != id and rowTakesOver(i)):
        hiOf(level) = i
        openSub(lv, id, -1)
      elif subIds[lv] == id:
        hiOf(level) = i
    if hiOf(level) == i and subIds[lv] == 0 and not ui.keyUsed and
       (wayKey() == KeyRight or ui.key == KeyEnter):   # (an open menu's)
      ui.keyUsed = true
      openSub(lv, id, 0)
  if subIds[lv] != id: return false
  # Right of the whole menu (all its columns), else left of it, else on the
  # side with more room
  let st = state(id)
  let sw = max(st.aux, dp(120)) * menuCols(st, r.x, r.y - 3, false)
  let mw = pm.w * max(menuCols(state(pm.id), pm.x, pm.y, pm.fixedTop), pm.cols)
  let edge = glossMenuEdge()
  var x = pm.x + mw - 3 + edge
  let right = ui.winX + ui.w
  if x + sw + 3 > right:
    if pm.x - sw + 3 >= ui.winX: x = pm.x - sw + 3
    elif right - (pm.x + mw) >= pm.x - ui.winX: x = max(ui.winX, right - sw - 3)
    else: x = ui.winX
  beginPopupMenu(id, x, r.y - 3, level + 1)

template submenu*(label: string; body: untyped) =
  ## An item that opens a menu of its own -- in a menu, or in a submenu (four deep at most).
  if beginSubmenu(label):
    body
    endMenu()

proc menuSeparator*() =
  ## A line between groups of menu items (none at the top of a column).
  if walkDepth > 0:
    if barElsewhere: menuWalked.add (walkPath & "-", "", false, false)   # (a line, for the system's menu)
    return
  let high = if lumenLook(): dp(3) else: dp(9)
  pm.natural += high
  if pm.cy + high + MenuRowH > pm.bottom and pm.cy > pm.y + MenuPad + MenuRowH:
    newMenuColumn()                      # (the next row starts a column: no line)
    return
  if pm.cy <= pm.y + MenuPad and pm.cols > 1: return
  notePlaced(rect(pm.colX + 1, pm.cy, pm.w - 2, high))
  if glossLook():
    # (Gloss: a band between the groups of rows, as between a list's groups)
    fill(rect(pm.colX, pm.cy, pm.w, high), mixColor(th.field, th.window, 0.55))
    hline(pm.colX, pm.cy, pm.w, mixColor(th.field, th.fieldText, 0.16))
    hline(pm.colX, pm.cy + high - 1, pm.w, mixColor(th.field, th.fieldText, 0.16))
  elif lumenLook(): hline(pm.colX + 1, pm.cy + dp(1), pm.w - 2, lumenColor(liDivider))
  elif modernGlass() and fingers():
    hline(pm.colX + dp(26), pm.cy + high div 2, pm.w - 2 * dp(26), if onDark(): withAlpha(white, 46) else: withAlpha(black, 36))
  elif glassLook() and fingers():
    # (a phone's: a band between the groups, as a phone's menus part them)
    fill(rect(pm.colX, pm.cy, pm.w, high), withAlpha(th.text, if onDark(): 34 else: 16))
  elif glassLook(): hline(pm.colX + dp(10), pm.cy + dp(4), pm.w - 2 * dp(10), glassHair())
  else: hline(pm.colX + 3, pm.cy + dp(4), pm.w - 6, th.shadow)
  pm.cy += high

proc beginContextMenu*(): bool =
  ## The menu of the widget drawn last (see `contextMenu`): true while it is
  ## open.
  let id = mixId(ui.lastId, fnv("context") + uint32(ui.lastRect.x * 7 +
                 ui.lastRect.y))
  if ui.rpressed and canInput() and mouseIn(ui.lastRect):
    ui.popup = id
    ui.menuOpen = false
    ui.popupHi = -1
    var st = state(id)
    st.scrollX = ui.mx
    st.scrollY = ui.my
    state(id) = st
    ui.redraw = true
  if ui.popup != id: return false
  let st = state(id)
  beginPopupMenu(id, st.scrollX, st.scrollY)

template contextMenu*(body: untyped) =
  ## A menu that a right click (a long press on a touch screen) on the
  ## widget drawn last opens.
  if beginContextMenu():
    body
    endMenu()

proc popupId(key: string): Id = Id(mixId(fnv(key), 0x5f1d0b17'u32))

proc openPopupMenu*(key: string; x, y: int) =
  ## Opens the menu `key` with its top left at `x`, `y` (under a button
  ## that drops it down); draw it with `popupMenu(key)`. (0.99.45) In the newer looks it comes
  ## six points under `y`, apart from what dropped it -- their menus had touched it, or sat over
  ## its edge; 3.1's hangs from it.
  let id = popupId(key)
  if menuBeside.id == id: menuBeside.id = Id(0)
  ui.popup = id
  ui.menuOpen = false
  ui.popupHi = -1
  var st = state(id)
  st.scrollX = globalX(x)
  st.scrollY = y + (if lumenLook(): dp(4) elif glassLook(): dp(6) else: 0)
  state(id) = st
  ui.redraw = true

proc openPopupMenuBeside*(key: string; r: Rect; rows = 3) =
  ## (0.99.46) Opens the menu `key` for what is in `r` -- the words chosen, a picture -- without
  ## covering it: over it, where a phone's selection has its menu; under it where there is no room
  ## over. `rows`: about how many items it has, for its first frame.
  openPopupMenu(key, r.x, r.y)
  menuBeside = (popupId(key), r, rows)

proc popupMenuOpen*(key: string): bool = ui.popup == popupId(key)
  ## The menu `key` is open.

proc beginPopupMenuFor*(key: string): bool =
  ## The menu `key` opened with `openPopupMenu` (see `popupMenu`): true while
  ## it is open.
  let id = popupId(key)
  if ui.popup != id: return false
  let st = state(id)
  beginPopupMenu(id, st.scrollX, st.scrollY)

template popupMenu*(key: string; body: untyped) =
  ## The menu opened with `openPopupMenu(key, x, y)`: `menuItem`s in
  ## `body`; it closes when one is chosen, on Esc or a click outside.
  if beginPopupMenuFor(key):
    body
    endMenu()

# ---- a menu round the pointer (0.99.49) -------------------------------------------------------------

proc openPieMenu*(key: string; x = low(int); y = low(int)) =
  ## (0.99.49) Opens the pie menu `key` round `x`, `y` -- the pointer, when they are not given (a right
  ## click, a finger held, a key); draw it with `pieMenu(key, items)`.
  let id = popupId(key)
  ui.popup = id
  ui.menuOpen = false
  ui.popupHi = -1
  var st = state(id)
  st.scrollX = globalX(if x == low(int): ui.mx else: x)
  st.scrollY = if y == low(int): ui.my else: y
  st.aux = ord(ui.mouseDown or ui.rmouseDown)      # (opened with the button down: let go on one takes it)
  st.aux2 = ui.now
  state(id) = st
  ui.redraw = true

proc pieMenu*(key: string; items: openArray[string]; icons: openArray[string] = [];
              off: set[0 .. 7] = {}): int =
  ## (0.99.49) Two to eight commands round the pointer, the first over it, the others clockwise, each
  ## always the same way from it: learned by the hand, not read. Opened by `openPieMenu(key)`. Hold the
  ## button (or a finger), move towards one and let go; or let go first and click, or press its number, 1
  ## to 8, or an arrow and Enter. Esc, or letting go in the middle, takes none. `icons`: a glyph
  ## before each; `off`: those that cannot be chosen now. The one chosen, that frame; else -1.
  ##
  ## .. code-block:: nim
  ##   if ui.rpressed and mouseIn(r): openPieMenu("tools")
  ##   case pieMenu("tools", ["Brush", "Eraser", "Move", "Fill"])
  ##   of 0: tool = tBrush
  ##   else: discard
  result = -1
  let id = popupId(key)
  if ui.popup != id: return
  var st = state(id)
  let n = min(items.len, 8)
  if n == 0:
    ui.popup = 0
    return
  let ph = max(ItemH, FontH + dp(6)) + dp(if fingers(): 6 else: 2)
  var ws: array[8, int]
  var most = 0
  for i in 0 ..< n:
    let t = if translating(): textWidth(tr(items[i])) else: textWidth(items[i])
    ws[i] = t + (if i < icons.len and icons[i].len > 0: FontH + dp(8) else: 0) + dp(22)
    most = max(most, ws[i])
  # (round enough that no two touch: a side has at most three, one under the other)
  let rad = float(max(dp(52), (if n > 4: ph * 7 div 4 else: ph + dp(20))))
  let mx = most + int(rad) + dp(8)
  let my = int(rad * 1.3) + ph
  # (kept in the window; the way is taken from where it was opened)
  let cx = if ui.w > 2 * mx: clamp(st.scrollX, mx, ui.w - mx) else: ui.w div 2
  let cy = if ui.h > 2 * my: clamp(st.scrollY, my, ui.h - my) else: ui.h div 2
  let grow = if glassLook() and motionMs() > 0: animatedAt(id + 0x91E, 1.0, motionFor(mkState), start = 0.0) else: 1.0
  template way(i: int): (float, float) =
    (sin(float(i) * 2 * PI / float(n)), -cos(float(i) * 2 * PI / float(n)))
  proc placeOf(i, n, w, ph, cx, cy: int; rad, grow: float; way: (float, float)): Rect =
    # (the ones above and below are over the middle, those at the sides begin beside it)
    let (dx, dy) = way
    let side = if abs(dx) < 0.01: 0.0 elif dx > 0: 0.5 else: -0.5
    let up = if abs(dx) < 0.01 and n > 4: 1.3 else: 1.0
    let x = float(cx) + dx * rad * grow + side * float(w)
    let y = float(cy) + dy * rad * up * grow
    rect(int(x) - w div 2, int(y) - ph div 2, w, ph)
  pushLayer(LayerPopup)
  ui.popupRectNow = rect(0, 0, ui.w, ui.h)          # (every press is its own while it is open)
  var hi = ui.popupHi
  let dx = float(ui.mx - st.scrollX)
  let dy = float(ui.my - st.scrollY)
  let far = dx * dx + dy * dy >= float(dp(18)) * float(dp(18))
  if ui.mouseMoved or ui.pressed or ui.released:
    hi = -1
    for i in 0 ..< n:
      if placeOf(i, n, ws[i], ph, cx, cy, rad, 1.0, way(i)).contains(point(ui.mx, ui.my)): hi = i
    if hi < 0 and far:
      var a = arctan2(dx, -dy)
      if a < 0: a += 2 * PI
      hi = int(round(a / (2 * PI / float(n)))) mod n
  template take(i: int) =
    if i >= 0 and i < n and i notin off:
      result = i
      ui.popup = 0
  if canInput():
    let letGo = ui.released or (st.aux == 1 and not ui.mouseDown and not ui.rmouseDown)
    if letGo:
      if hi >= 0 and (st.aux == 0 or far): take(hi)
      elif st.aux == 0: ui.popup = 0                 # (a click in its middle: none)
      st.aux = 0
    if not ui.keyUsed:
      case wayKey()
      of Key1 .. Key8:
        take(ord(ui.key) - ord(Key1))
        ui.keyUsed = true
      of KeyEsc, KeyTab:
        ui.popup = 0
        ui.keyUsed = true
      of KeyEnter:
        take(hi)
        ui.keyUsed = true
      of KeyUp, KeyRight, KeyDown, KeyLeft:
        # (the one nearest that way; the next one round from it)
        let a = float(case wayKey()
                      of KeyUp: 0
                      of KeyRight: 1
                      of KeyDown: 2
                      else: 3) / 4
        var best = 2.0
        for i in 0 ..< n:
          var d = abs(float(i) / float(n) - a)
          d = min(d, 1 - d)
          if d < best - 1e-9:
            best = d
            hi = i
        ui.keyUsed = true
      else: discard
  if accessPress != 0:
    for i in 0 ..< n:
      if accessPress == accessSubId(id, i):
        accessPress = 0
        take(i)
  if hi in 0 .. 7 and hi in off: hi = -1
  ui.popupHi = hi
  # (its middle: a ring, open towards the one lit)
  let ringR = float(dp(13))
  let ink = if glassLook(): accentColor() else: th.select
  if glassLook():
    disc(float(cx), float(cy), ringR + float(dp(3)), mixColor(th.window, th.field, 0.5))
    ring(float(cx), float(cy), ringR + float(dp(3)), 1.0, glassHair())
    ring(float(cx), float(cy), ringR, float(dp(3)), mixColor(th.field, th.fieldText, 0.18))
  else:
    disc(float(cx), float(cy), ringR + float(dp(3)), th.frame)
    disc(float(cx), float(cy), ringR + float(dp(3)) - 1, th.face)
    ring(float(cx), float(cy), ringR, float(dp(3)), th.shadow)
  if hi >= 0:
    let a = float(hi) * 2 * PI / float(n) - PI / 2
    arc(float(cx), float(cy), ringR, a - 0.5, a + 0.5, float(dp(3)), ink)
  if accessOn: accessBegin(arMenu, "", rect(cx - mx, cy - my, 2 * mx, 2 * my), id, {})
  for i in 0 ..< n:
    let q = placeOf(i, n, ws[i], ph, cx, cy, rad, 0.55 + 0.45 * grow, way(i))
    let lit = i == hi
    var c: Color
    if glassLook():
      let round = if lumenLook(): float(dp(6)) else: float(q.h) / 2
      softShadow(q, round)
      roundRect(q, round, if lit: ink else: th.field)
      if not lit: roundFrame(q, round, 1.0, glassHair())
      c = if lit: inkOver(ink, th.selectText) elif i in off: th.gray else: th.fieldText
    else:
      buttonFace(q, lit, 1)
      c = if i in off: th.gray else: th.text
    var x = q.x + dp(11)
    if i < icons.len and icons[i].len > 0:
      image(x, q.y + (q.h - FontH) div 2, glyphIcon(icons[i], c, FontH))
      x += FontH + dp(8)
    let ty = q.y + (q.h - FontH) div 2
    if translating(): text(x, ty, tr(items[i]), c, bold = lit) else: text(x, ty, items[i], c, bold = lit)
    if accessOn:
      let k = accessNode(arMenuItem, items[i], id = accessSubId(id, i), r = q,
                         states = (if i in off: {asDisabled} else: {}))
      accessItem(k, i + 1, n)
      if lit: accessFocus(k)
  if accessOn: accessEnd()
  popLayer()
  state(id) = st


# ---- tool bar, status bar ---------------------------------------------------

type ButtonLook* = enum
  ## How a button with an icon and a label shows them.
  blDefault = "Default"            ## tool bars: `toolbarLook`; other buttons: text beside the icon
  blIconOnly = "Icon only"         ## the label is its tooltip
  blTextOnly = "Text only"
  blTextBelow = "Text below icon"  ## (a tool bar of these is taller, as Explorer's)
  blTextBeside = "Text beside icon"

var toolbarLook* = blIconOnly
  ## How tool bars show `barButton`s that do not say (Explorer's "Text
  ## Labels"; a setting the app can offer: `setToolbarLook`).

proc setToolbarLook*(look: ButtonLook) =
  ## Every tool bar's buttons from now on (blDefault: icon only). Cheap to
  ## call every frame: only a change draws again.
  let l = if look == blDefault: blIconOnly else: look
  if l != toolbarLook:
    toolbarLook = l
    ui.redraw = true

template ToolH: int =
  (if toolbarLook == blTextBelow: CtrlH + FontH + dp(5) else: CtrlH + 5)

var tbar: tuple[on, full: bool; y, h: int; chosen: string;
                items: seq[tuple[key, label: string; enabled, down: bool]];
                itemsN: int;    # (0.99.20: how many of `items` this frame -- their texts' room kept)
                tailId: Id; sprung, jumped, again: bool;
                groupX, groupSlot, groupLayer: int]
  ## The tool bar being drawn: buttons that do not fit go into its "more"
  ## menu (`chosen`: the one picked there, which clicks next frame).
  ## `toolSpace()`: what follows it is at the bar's right end (`sprung`),
  ## as wide as it was measured the frame before (kept under `tailId`);
  ## `jumped`: it was put there this frame; `again`: it did not fit there
  ## -- measured again, where it falls.

# A run of tool buttons -- a tool bar's, between its boxes; a palette's tools
# -- is one stop of Tab, as Windows' tool bars are: the arrows go along it,
# Home and End to its ends, Space or Enter presses the one lit. It is the
# buttons drawn one after another with no other control between them.
var trun: tuple[id, last: Id; frame, n, hot, mask: int; on: bool]
const RunBits = sizeof(int) * 8 - 2
  ## (the buttons of a run whose being enabled `trun.mask` keeps: 62, or 30
  ## where an int has 32 bits -- the rest count as enabled)

proc runNext(mask, n, start, step: int): int =
  ## (the next button of the run that is enabled, from `start` going `step`)
  var i = start
  for _ in 0 ..< n:
    i = (i + step + n) mod n
    if i >= RunBits or (mask and (1 shl i)) != 0: return i
  start

proc toolRun(id: Id; r: Rect; enabled: bool): bool =
  ## (button `id` joins the run of tool buttons drawn now; true: it is the
  ## one lit, the run having the focus -- it draws the focus and takes
  ## Space and Enter)
  if trun.frame != ui.frameNo or ui.lastId != trun.last or trun.last == 0:
    # a new run: one stop of Tab (not the one a window starts at), the
    # arrows going along it by last frame's buttons
    trun.frame = ui.frameNo
    trun.id = Id(uint32(id) xor 0x544F_4F4C'u32)
    trun.n = 0
    trun.mask = 0
    let st = state(trun.id)
    let (count, was) = (st.aux2, st.anchor)
    trun.hot = st.aux
    trun.on = false
    if not (count > 0 and was == 0):          # (none enabled: no stop)
      trun.on = tabStop(trun.id, r, first = false)
    if count > 0:
      if trun.hot < 0 or trun.hot >= count or
         (trun.hot < RunBits and (was and (1 shl trun.hot)) == 0):
        trun.hot = runNext(was, count, max(0, min(trun.hot, count - 1)) - 1, 1)
      if trun.on and not ui.keyUsed and canInput() and
         ui.mods * {CtrlPressed, AltPressed, GuiPressed} == {}:
        let fwd = if ui.rtl: KeyLeft else: KeyRight
        let bwd = if ui.rtl: KeyRight else: KeyLeft
        let k = ui.key
        let to = if k == fwd or k == KeyDown: runNext(was, count, trun.hot, 1)
                 elif k == bwd or k == KeyUp: runNext(was, count, trun.hot, -1)
                 elif k == KeyHome: runNext(was, count, count - 1, 1)
                 elif k == KeyEnd: runNext(was, count, 0, -1)
                 else: -1
        if to >= 0:
          ui.keyUsed = true
          ui.spaceDown = false
          ui.focusMoved = ui.frameNo
          ui.redraw = true
          trun.hot = to
    state(trun.id).aux = trun.hot
  let i = trun.n
  inc trun.n
  if enabled and i < RunBits: trun.mask = trun.mask or (1 shl i)
  trun.last = id
  var st = addr state(trun.id)
  st.aux2 = trun.n
  st.anchor = trun.mask
  if ui.focus == id and id != 0:
    # (a screen reader or the driver focused the button itself: the run,
    # lit there)
    ui.focus = trun.id
    trun.on = true
    trun.hot = i
    st.aux = i
  result = trun.on and i == trun.hot and enabled
  if result: focusAt(r)

proc runClicked(hit: Hit) =
  ## (a button of the run clicked with the run focused: it is the one lit)
  if hit.clicked and trun.on:
    state(trun.id).aux = trun.n - 1

proc runNode(n: int; lit: bool) =
  ## (the reader's node of a run's button: the lit one takes the focus)
  if n < 0: return
  if trun.hot == trun.n - 1: accessTree[n].states.incl asFocusable
  if lit: accessFocus(n)

proc runKeys(id: Id; hit: var Hit) =
  ## (the lit button of a focused run: Space and Enter press it)
  hit.focused = true
  spaceKey(id, hit)
  ui.takesEnter = true
  if keyHit(KeyEnter): hit.clicked = true

proc toolGroupOpen() =
  ## (the glass effect: a group of tool buttons begins -- room kept under them for its capsule
  ## of glass, its size known when it ends)
  tbar.groupSlot = -1
  if not glassFx(): return
  tbar.groupX = layoutX()
  tbar.groupLayer = layer()
  tbar.groupSlot = reserveFill()

proc toolGroupClose() =
  ## (... it ends: its capsule of glass under its buttons, their edges lit over them -- the
  ## glass effect's tool bar, its buttons grouped by what they do, as the guide has it)
  if tbar.groupSlot < 0: return
  let x1 = layoutX()
  let slot = tbar.groupSlot
  tbar.groupSlot = -1
  if x1 - tbar.groupX < dp(8) or layer() != tbar.groupLayer: return
  let gh = tbar.h - dp(8)
  let g = rect(tbar.groupX - dp(4), tbar.y + (tbar.h - gh) div 2, x1 - tbar.groupX + dp(4), gh)
  if glassSolid: patchFill(slot, g, th.field)
  else:
    let p = glassParams()
    patchBlur(slot, g, p.blur, withAlpha(th.field, p.alpha), float(gh) / 2, lens = p.lens div 2)
  glassRim(g, float(gh) / 2)

proc beginToolbar*() =
  ## Starts the tool bar (see `toolbar`).
  pushLayer(LayerBase)
  tbar.h = ToolH
  if inTitlePlace(ui.barY): tbar.h = max(tbar.h, titleStripLeast())
  let r = rect(ui.winX, ui.barY, ui.w, tbar.h)
  let ends = titleBarRoom(r, th.text)       # (0.99.47: the window's buttons on it, `wfUnified`)
  notePlaced(r)
  barFace(r)
  hline(ui.winX, r.y, ui.w, th.light)
  hline(ui.winX, r.y + r.h - 1, ui.w, th.shadow)
  pushRow(rect(ui.winX + ui.safe.left + 6 + ends.left, r.y + 3,
               ui.w - ui.safe.left - 12 - ends.left - ends.right, tbar.h - 6),
          tbar.h - 6)
  shiftContent(tbar.h)
  if accessOn: accessBegin(arToolBar, "", r)
  beginArea(makeId(uint32(ui.barY) * 0x9E3779B1'u32 + 0x7B))   # (F6: the tool bar)
  tbar.on = true
  inBarNow = true
  tbar.full = false
  tbar.y = r.y
  tbar.itemsN = 0
  tbar.tailId = makeId(uint32(ui.barY) * 0x9E3779B1'u32 + 0x7C)
  tbar.sprung = false
  tbar.jumped = false
  tbar.again = false
  toolGroupOpen()

proc overflowsNow(w: int): bool {.inline.} =
  # (what was put at the bar's right end fits there as measured: no room kept for "more")
  tbar.on and (tbar.full or available() < w + (if tbar.jumped: 0 else: (CtrlH + 1) + Gap))

template overflows(w: int; kind, a, b, label, more: string; enabled, down: bool; clicked: var bool): bool =
  ## In a tool bar too narrow for it: the button goes into the "more" menu
  ## (and is clicked when it was picked there). (Its key -- `kind`, `a` and `b` -- written into
  ## the menu's slot in place, kept from the frames before: a tool button in the menu every frame
  ## makes nothing, 0.99.20.)
  (if overflowsNow(w): overflowItem(kind, a, b, label, more, enabled, down, clicked) else: false)

proc overflowItem(kind, a, b, label, more: string; enabled, down: bool; clicked: var bool): bool =
  if tbar.jumped: tbar.again = true      # (it grew since it was measured)
  tbar.full = true
  # (written into a slot kept from the frames before: no texts made each frame)
  if tbar.items.len <= tbar.itemsN: tbar.items.setLen(tbar.itemsN + 1)
  template slot: untyped = tbar.items[tbar.itemsN]
  slot.key.setLen(0)
  slot.key.add kind
  slot.key.add a
  slot.key.add b
  slot.label.setLen(0)
  slot.label.add label
  if more.len > 0:                      # (its tip after its caption)
    slot.label.add "   "
    slot.label.add more
  slot.enabled = enabled
  slot.down = down
  if tbar.chosen == slot.key:
    tbar.chosen = ""
    clicked = enabled
  inc tbar.itemsN
  true

proc endToolbar*() =
  ## Ends the tool bar: the buttons that did not fit go into its "more" menu.
  toolGroupClose()
  if tbar.sprung:
    # (how wide what followed `toolSpace()` is, for the next frame to put it at the
    # right end: kept as it was where the bar is too narrow to tell)
    let st = addr state(tbar.tailId)
    let tail = if tbar.again: 0 elif tbar.full and not tbar.jumped: st.aux2 else: barTail()
    if tail != st.aux2:
      st.aux2 = tail
      ui.redraw = true
  tbar.on = false
  inBarNow = false
  if tbar.itemsN > 0:
    # the buttons that did not fit, in a menu
    let r = place(CtrlH + 1, CtrlH - 1)
    let id = idOf("toolbar-more")
    let lit = toolRun(id, r, true)
    var hit = interact(id, r, focusable = false)
    if lit: runKeys(id, hit)
    let open = ui.popup == id
    if accessOn:
      runNode(accessNode(arButton, tr("More"), id = id, r = r,
                         states = {asExpandable} + (if open: {asExpanded} else: {})), lit)
    buttonFace(r, open or hit.down, bevel = 1, hot = hovered(r))
    let g = "\uf142"                     # a vertical ellipsis (nfEllipsisV)
    text(r.x + (r.w - textWidth(g)) div 2, r.y + (r.h - FontH) div 2, g, th.text)
    if lit: focusDots(inset(r, 3))
    if accessOn: accessEnd()
    if hit.clicked:
      ui.popup = if open: 0 else: id
      ui.menuOpen = false
      ui.popupHi = if lit: 0 else: -1     # (opened with the keys: its first item lit)
      ui.redraw = true
    if ui.popup == id and beginPopupMenu(id, max(0, r.x + r.w - dp(200)), tbar.y + tbar.h):
      for i in 0 ..< tbar.itemsN:
        template it: untyped = tbar.items[i]
        if menuItem(it.label, checked = it.down, enabled = it.enabled):
          tbar.chosen = it.key
      endMenu()
  elif accessOn: accessEnd()
  endArea()
  discard popFrame()
  popLayer()
  ui.barY += tbar.h

template toolbar*(body: untyped) =
  ## A bar of tool buttons below the menu bar.
  beginToolbar()
  body
  endToolbar()

proc grayed(ic: Icon): Icon =
  result = ic
  for p in result.px.mitems:
    if (p shr 24) != 0: p = 0xFF808080'u32

proc toolStyleNow(): ptr ControlStyle =
  ## (0.99.43: the style a tool button draws with -- `toolStyle`; without it, out of a tool bar,
  ## the app's `buttonStyle`: an icon button beside styled buttons is one of them, not the look's
  ## round one an app drew again by hand. nil: the look's)
  if toolStyle.styleOn: addr toolStyle
  elif buttonStyle.styleOn and not tbar.on: addr buttonStyle
  else: nil

proc toolFace(r: Rect; pressed, hot: bool; on = false) =
  ## (a tool button's face: 3.1's raised one; with the glass effect, in the tool bar, none --
  ## its group's capsule is its glass --, a pill of the highlight pressed, a faint one under the
  ## mouse. Glass and Harmony, in the tool bar (0.93): none at rest, a round gray one pressed or
  ## switched on, a fainter one under the mouse, as today's bars draw them. `toolStyle`: the
  ## app's, 0.99.43 -- `on`, switched on, its `selected`; out of a tool bar `buttonStyle` without it)
  let sp = toolStyleNow()
  if sp != nil:
    template s: untyped = sp[]
    let rad = styleRadius(s, r)
    if on and s.selected.color.a != 0 and not pressed: fillPaint(r, rad, s.selected)
    elif pressed: fillPaint(r, rad, if s.pressed.color.a != 0: s.pressed else: shaded(s.face, -0.12))
    elif hot: fillPaint(r, rad, if s.hover.color.a != 0: s.hover else: shaded(s.face, 0.08))
    elif s.face.color.a > 1: fillPaint(r, rad, s.face)
    if s.border.a != 0: roundFrame(r, rad, max(1.0, dpf(if s.borderWidth > 0: s.borderWidth else: 1.0)), s.border)
    return
  let pressed = pressed or on
  if tbar.on and glassFx():
    let pr = rect(r.x + dp(1), r.y + dp(1), r.w - dp(2), r.h - dp(2))
    if pressed: roundRect(pr, float(pr.h) / 2, withAlpha(accentColor(), 70))
    elif hot: roundRect(pr, float(pr.h) / 2, withAlpha(th.text, 20))
  elif tbar.on and glassLook() and not glossLook():
    let pr = rect(r.x + dp(1), r.y + dp(1), r.w - dp(2), r.h - dp(2))
    let rad = float(min(pr.w, pr.h)) / 2
    if pressed: roundRect(pr, rad, withAlpha(th.text, if onDark(): 48 else: 30))
    elif hot: roundRect(pr, rad, withAlpha(th.text, if onDark(): 26 else: 14))
  elif liquidLook():
    # (0.99.44, Liquid Glass: out of a tool bar a round button of glass; switched on, tinted --
    # 0.99.45: one with a word, wider than it is high, a pill of it: "All saved" was a blob, Jamra)
    let d = min(r.w, r.h)
    let c = if r.w > r.h + dp(4): r else: rect(r.x + (r.w - d) div 2, r.y + (r.h - d) div 2, d, d)
    liquidFace(c, float(d) / 2, pressed and not on, hot,
               tint = if on: mixColor(th.window, accentColor(), 0.2) else: Color())
  else: buttonFace(r, pressed, bevel = 1, hot = hot)

proc looksOwn(sp: ptr ControlStyle): bool =
  ## (a tool button's style is the look's own -- the Web look's, Lumen's --, not the app's)
  if sp == addr toolStyle: webOwns[6] elif sp == addr buttonStyle: webOwns[0] else: false

proc toolFaceColor(): Color =
  ## (0.99.46: about the color of a tool button's face at rest; clear where it has none -- in a
  ## tool bar of the newer looks, on the bar itself)
  let sp = toolStyleNow()
  if sp != nil and sp.face.color.a > 1:
    return if sp.face.color.a == 255: sp.face.color else: mixColor(hereFace(), withAlpha(sp.face.color, 255), float(sp.face.color.a) / 255)
  if sp != nil: return withAlpha(hereFace(), 0)
  if tbar.on and glassLook() and not glossLook(): return withAlpha(hereFace(), 0)
  if flatLook(): mixColor(hereFace(), hereInk(), 0.1)
  elif liquidLook(): (if onDark(): mixColor(hereFace(), white, 0.14) else: mixColor(hereFace(), white, 0.7))
  else: th.face

proc toolOnFace(r: Rect; held, hot: bool): Color =
  ## (0.99.47: the face of a tool button whose `checked` is on, and the ink its glyph or its word
  ## takes: clear without its color too, in every look -- Jamra drew a ring of its own round it.
  ## 3.1: its dithering; Gloss: the blue of what is chosen; Glass: glass of the accent; Harmony: a
  ## capsule of it; the Web look: tinted, a line of it round; Lumen: filled with it, WinUI's toggle)
  let sp = toolStyleNow()
  let acc = accentColor()
  if sp != nil and not (webLook() and looksOwn(sp)):
    toolFace(r, held, hot, on = true)
    return if sp.selectedInk.a != 0 and sp.selected.color.a != 0: sp.selectedInk else: readsOn(acc, toolFaceColor())
  if webLook() or (flatLook() and not lumenLook()):
    let face = mixColor(hereFace(), acc, (if webLook(): 0.12 elif onDark(): 0.34 else: 0.18) + (if held: 0.12 elif hot: 0.05 else: 0.0))
    let rad = if sp != nil: styleRadius(sp[], r) else: float(min(r.w, r.h)) / 2
    roundRect(r, rad, face)
    if webLook(): roundFrame(r, rad, max(1.0, dpf(1.0)), mixColor(face, acc, 0.6))
    return readsOn(acc, face)
  if glossLook():
    buttonFace(r, true, bevel = 1, hot = hot)
    let f = inset(r, max(1, dp(1)))
    glossBlue(f, max(0.0, glassRadius(r) - 1))
    if held: roundRect(f, max(0.0, glassRadius(r) - 1), withAlpha(black, 60))
    return white
  if liquidLook() and not tbar.on:
    let d = min(r.w, r.h)
    let c = if r.w > r.h + dp(4): r else: rect(r.x + (r.w - d) div 2, r.y + (r.h - d) div 2, d, d)
    let face = mixColor(th.window, acc, if onDark(): 0.42 else: 0.24)
    liquidFace(c, float(d) / 2, held, hot, tint = face)
    return readsOn(acc, face)
  toolFace(r, held, hot, on = true)
  if not glassLook():
    if not held: checker(inset(r, 2), th.light)   # (3.1's, switched on)
    return th.text
  readsOn(acc, mixColor(toolFaceColor(), acc, 0.2))

proc glyphCaption(caption: string): bool =
  ## (a tool button's caption an icon font's glyph or a sign, not a word)
  let r = int(caption.runeAt(0))
  r in 0xE000 .. 0xF8FF or r >= 0xF0000 or r < 0x30 or r in 0x2190 .. 0x2BFF

proc toolWordRoom(caption: string): int =
  ## (0.99.47: the room beside a tool button's caption, both sides together: a word's in the newer
  ## looks 8 from each end of its rounded face, a glyph's as it was)
  if not glassLook() or caption.len == 0: return dp(10)
  let r = int(caption.runeAt(0))
  if r in 0xE000 .. 0xF8FF or r >= 0xF0000 or r < 0x30: dp(10) else: dp(16)

# (0.99.39: a tool button switched on -- `down` -- is 3.1's dithering in the Classic look alone; in
# the newer looks the look's own pressed face says it, in a tool bar or out of one: Jamra's round
# Harmony button in a row had the dithered square over its face)

proc tinted*(ic: Icon; c: Color): Icon

proc toolButton*(ic: Icon; tip = ""; down = false;
                 enabled = true): bool {.discardable.} =
  ## A tool bar button with a 16x16 icon. `down` shows it pressed in.
  if overflows(CtrlH + 1, "tool:", tip, "", tip, "", enabled, down, result): return
  let r = place(CtrlH + 1, if tbar.on: tbar.h - 6 else: CtrlH - 1)
  let id = idOfLabel("tool:", tip)
  let lit = toolRun(id, r, enabled)
  var hit = interact(id, r, focusable = false, enabled = enabled, holdToo = true)
  if lit: runKeys(id, hit)
  runClicked(hit)
  if accessOn:
    runNode(accessNode(if down: arToggleButton else: arButton, tip,
                       states = offWhen(enabled) + (if down: {asPressed} else: {})), lit)
  let pr = hit.down or down
  toolFace(r, hit.down, enabled and hovered(r), on = down)
  let styled = toolStyleNow() != nil
  if down and not hit.down and not glassLook() and not styled:
    checker(inset(r, 2), th.light)   # (switched on: dithered, 3.1 alone)
  let o = if pr and not styled: 1 else: 0
  # (the icon itself, not a copy of it, when it is not grayed; 0.99.46: switched on in Lumen, on the
  # accent, in one ink that reads there)
  if enabled and down and lumenLook() and styled:
    image(r.x + (r.w - ic.w) div 2, r.y + (r.h - ic.h) div 2, tinted(ic, lumenOnAccent()))
  elif enabled: image(r.x + (r.w - ic.w) div 2 + o, r.y + (r.h - ic.h) div 2 + o, ic)
  else: image(r.x + (r.w - ic.w) div 2 + o, r.y + (r.h - ic.h) div 2 + o, grayed(ic))
  if lit: focusDots(inset(r, 3))
  tooltip(tip)
  hit.clicked

proc toolButton*(label: string; tip = ""; down = false; bold = false;
                 enabled = true; size = 1.0; tint = Color(); checked = false;
                 checkedGlyph = ""): bool {.discardable.} =
  ## A tool bar button showing a short text, or an icon of the icon font
  ## (`toolButton(nfCopy, "Copy", size = 1.3)`). (0.99.38) `tint`: its text's or glyph's colour;
  ## `checked`: a state set -- a story saved, a filter on -- on the look's face of what is on
  ## (0.99.47: the accent's; its glyph's colour alone before, little to who does not see the
  ## colour), `checkedGlyph` in place of `label` (the same button, its focus
  ## kept as it changes), in `tint` or the accent's colour, a screen reader told it is on
  ## (Jamra's bookmark: `toolButton(nfBookmark, "Save", checked = saved, checkedGlyph =
  ## nfBookmarkCheck)`).
  let st = style(bold = bold, size = size)
  let shown = if checked and checkedGlyph.len > 0: checkedGlyph else: tr(label)
  let tw = textWidth(shown, st)
  let need = max(CtrlH + 1, tw + toolWordRoom(shown))
  if overflows(need, "tool:", label, tip, label, tip, enabled, down or checked,
               result): return
  let r = place(need, if tbar.on: tbar.h - 6 else: CtrlH - 1)
  let id = idOfLabel("tool:", label, tip)
  let lit = toolRun(id, r, enabled)
  var hit = interact(id, r, focusable = false, enabled = enabled, holdToo = true)
  if lit: runKeys(id, hit)
  runClicked(hit)
  if accessOn:
    # (0.99.49, Jamra: a word is its name, the tip what it does; a glyph, or one letter -- a tool
    # bar's B --, is named by its tip)
    let word = label.len > 0 and (tip.len == 0 or not (glyphCaption(label) or label.runeLen == 1))
    runNode(accessNode(if down or checked: arToggleButton else: arButton, (if word: label else: tip),
                       states = offWhen(enabled) + (if down or checked: {asPressed} else: {}),
                       help = (if word and tip != label: tip else: "")), lit)
  let isOn = checked and not down
  let pr = hit.down or down or (isOn and not glassLook())
  var onInk = Color()
  if isOn: onInk = toolOnFace(r, hit.down, enabled and hovered(r))
  else: toolFace(r, hit.down, enabled and hovered(r), on = down)
  let styled = toolStyleNow() != nil
  if down and not hit.down and not glassLook() and not styled:
    checker(inset(r, 2), th.light)   # (switched on: dithered, 3.1 alone)
  let o = if pr and not styled: 1 else: 0
  let sp = toolStyleNow()
  let ink = if not enabled: th.gray
            elif tint.a != 0: tint
            elif isOn: onInk
            elif glossLook() and sp == nil and pr: buttonInk(true)     # (0.99.46: white on the blue of one switched on)
            elif sp != nil and down and sp.selectedInk.a != 0: sp.selectedInk
            elif sp != nil and sp.ink.a != 0: sp.ink
            else: inkOver(toolFaceColor())
  text(r.x + (r.w - tw) div 2 + o, r.y + (r.h - lineHeight(st)) div 2 + o, shown, ink, st)
  if lit: focusDots(inset(r, 3))
  tooltip(tip)
  hit.clicked

# (`[S: string]`: only a call that writes `caption =` goes there, one with a text alone to the other)
proc toolButton*[S: string](caption: S; tip = ""; down = false; bold = false; enabled = true; size = 1.0;
                 tint = Color(); checked = false; checkedGlyph = ""): bool {.discardable, deprecated: "write `label =` (gone in 1.0)".} =
  ## `toolButton` with its parameter's name of before 0.99.55.
  toolButton(label = caption, tip, down, bold, enabled, size, tint, checked, checkedGlyph)

# ---- buttons with an icon and a label: icon only, text only, text below or beside ----

type ButtonPic* = object
  ## What a labeled button shows as its picture: a bitmap icon, or a glyph
  ## of the icon font (`nfCopy`...).
  icon*: Icon
  glyph*: string
  size*: float                  ## the glyph's size (1.0: the text's)

converter toButtonPic*(ic: Icon): ButtonPic = ButtonPic(icon: ic)
  ## (an icon where a picture is asked for)

proc glyphPic*(glyph: string; size = 1.25): ButtonPic =
  ## An icon-font glyph as a button's picture (`glyphPic(nfCopy)`).
  ButtonPic(glyph: glyph, size: size)

proc glyphStyle(p: ButtonPic): TextStyle =
  ## (a glyph's size: its own times the text's -- `withTextStyle`)
  style(size = (if p.size > 0: p.size else: 1.0) * textScaleNow())

proc picSize(p: ButtonPic): (int, int) =
  if p.glyph.len > 0:
    let st = glyphStyle(p)
    (textWidth(p.glyph, st), lineHeight(st))
  else: (p.icon.w, p.icon.h)

proc tinted*(ic: Icon; c: Color): Icon =
  ## `ic` in one color: each pixel `c`, as see-through as it was (a glyph: in `c`). For a
  ## picture on a button of a `ControlStyle`, in its ink.
  result = ic
  if ic.glyph.len > 0:
    result.tint = c
    return
  let rgb = (uint32(c.r) shl 16) or (uint32(c.g) shl 8) or uint32(c.b)
  for p in result.px.mitems:
    let a = (p shr 24) * uint32(c.a) div 255
    p = (a shl 24) or rgb

proc drawPic(p: ButtonPic; x, y: int; enabled: bool; ink = Color()) =
  ## (`ink`: in that one color -- a button of a `ControlStyle`)
  if p.glyph.len > 0:
    text(x, y, p.glyph, if ink.a != 0: ink elif enabled: th.text else: th.gray, glyphStyle(p))
  elif p.icon.w > 0:
    if ink.a != 0: image(x, y, tinted(p.icon, ink))
    elif enabled: image(x, y, p.icon) else: image(x, y, grayed(p.icon))

proc labeledSize*(pic: ButtonPic; label: string; look: ButtonLook; minH = CtrlH; st = TextStyle()): (int, int) =
  ## How big a button showing `pic` and `label` the `look` way is, its words in the style `st`.
  let (pw, ph) = pic.picSize
  let tw = labelWidth(label, st)
  case look
  of blIconOnly: (max(minH + 1, pw + dp(10)), max(minH, ph + dp(6)))
  of blTextOnly: (max(minH + 1, tw + (if glassLook(): dp(20) else: dp(14))), minH)      # (0.99.47: 10 from its rounded ends)
  of blTextBelow: (max(max(pw, tw) + dp(14), dp(50)), max(minH, ph + FontH + dp(8)))
  of blTextBeside, blDefault: (pw + dp(5) + tw + (if glassLook(): dp(20) else: dp(14)), max(minH, ph + dp(6)))

proc drawLabeled*(r: Rect; pic: ButtonPic; label: string; look: ButtonLook; enabled, pressed: bool;
                  ink = Color(); st = TextStyle()) =
  ## The picture and the label inside a button's face at `r`, the `look`
  ## way (pressed: a pixel down and right, as 3.1 did). `ink`: both in that one color, the
  ## picture as a shape of it (a button of a `ControlStyle`: `styledInk`). `st` (0.99.52): the
  ## words' style, a `ControlStyle`'s `text`.
  let (pw, ph) = pic.picSize
  let tw = labelWidth(label, st)
  let lh = lineHeight(st)
  let o = if pressed and ink.a == 0: 1 else: 0
  template lab(x, y: int) =
    if ink.a != 0: drawLabel(x, y, label, ink, st)
    else:
      # (engraved, as 3.1 grays text; 0.99.51, Rate Monitor's: 3.1 alone -- in the newer looks the words
      # were drawn twice, a pixel apart)
      if not enabled and not glassLook(): drawLabel(x + 1, y + 1, label, th.light, st)
      drawLabel(x, y, label, (if enabled: th.text else: th.gray), st)
  case look
  of blIconOnly:
    pic.drawPic(r.x + (r.w - pw) div 2 + o, r.y + (r.h - ph) div 2 + o, enabled, ink)
  of blTextOnly:
    lab(r.x + (r.w - tw) div 2 + o, r.y + (r.h - lh) div 2 + o)
  of blTextBelow:
    let top = r.y + (r.h - ph - lh - dp(2)) div 2 + o
    pic.drawPic(r.x + (r.w - pw) div 2 + o, top, enabled, ink)
    lab(r.x + (r.w - tw) div 2 + o, top + ph + dp(2))
  of blTextBeside, blDefault:
    let x0 = r.x + (r.w - pw - dp(5) - tw) div 2 + o
    pic.drawPic(x0, r.y + (r.h - ph) div 2 + o, enabled, ink)
    lab(x0 + pw + dp(5), r.y + (r.h - lh) div 2 + o)

proc styledPicInk(s: ControlStyle; chosen, down, hot, enabled: bool): Color =
  ## (a picture's color on a button of style `s`, by its state: as its label's, a little
  ## brighter under the pointer, a little deeper held)
  let c = styledInk(s, chosen, enabled)
  if not enabled: c
  elif down: mixColor(c, if lumaOfColor(c) > 128: black else: white, 0.18)
  elif hot: mixColor(c, if lumaOfColor(c) > 128: white else: black, 0.12)
  else: c

proc picButton(label: string; pic: ButtonPic; look: ButtonLook; isDefault, enabled: bool;
               w, h: int): bool =
  let id = idOfLabel("picbutton:", label)
  let lk = if look == blDefault: blTextBeside else: look
  # (0.99.52: its words as a style's -- the Web look's are smaller --, as one of words alone has them; a button given
  # a style of its own, `withTextStyle`'s, keeps that)
  let st = if buttonStyle.styleOn: buttonStyle.text else: TextStyle()
  let (nw, nh) = labeledSize(pic, label, lk, st = st)
  let r = place(if w > 0: w elif w < 0: available() else: max(nw, if lk == blTextOnly: buttonWidth(label) else: 0),
                if h > 0: h else: nh)
  var hit = interact(id, r, enabled = enabled, holdToo = true)
  if accessOn:
    accessNode(arButton, label, states = offWhen(enabled) + (if isDefault: {asDefault} else: {}))
  if enabled:
    spaceKey(id, hit)
    if hit.focused:
      ui.takesEnter = true
      if keyHit(KeyEnter): hit.clicked = true
    elif isDefault and not ui.prevTakesEnter and keyHit(KeyEnter):
      hit.clicked = true
    if mnemonicHit(label): hit.clicked = true
  let thick = enabled and (hit.focused or (isDefault and not ui.prevTakesEnter))
  # (0.99.47, Rate Monitor: one in the accent filled as one of words alone is -- in the Web look and in
  # Lumen it had the plain outline)
  let main = enabled and (isDefault or accentMain)
  if buttonStyle.styleOn:
    styledFace(buttonStyle, r, hit.down, enabled and hovered(r), chosen = main)
    drawLabeled(inset(r, 2), pic, label, lk, enabled, false, st = st,
                ink = styledPicInk(buttonStyle, main, hit.down, enabled and hovered(r), enabled))
  else:
    # (0.99.46: the default one, and Gloss's in the accent, the main button's face, as a plain one's)
    let primary = enabled and (isDefault or accentMain) and glassLook()
    buttonFace(r, hit.down, if thick: 2 else: 1, hot = enabled and hovered(r), primary = primary, enabled = enabled)
    # (0.99.51: disabled, its words and glyph in the gray one of words alone has: in Lumen the accent's own gray was
    # blue on a gray face)
    let gray = ui.theme.gray
    if not enabled: ui.theme.gray = buttonInk(false, false, false)
    drawLabeled(inset(r, 2), pic, label, lk, enabled, hit.down,
                ink = if primary: buttonInk(hit.down, enabled, true) else: Color())
    ui.theme.gray = gray
  if hit.focused: focusDots(inset(r, 4))
  if lk == blIconOnly:
    if '&' in label: tooltip(noAmpKept(label)[]) else: tooltip(label)   # (no copy: 0.99.16)
  hit.clicked

proc button*(label: string; pic: ButtonPic; look = blTextBeside; isDefault = false;
             enabled = true; w = 0; h = 0; accent = false;
             style = TextStyle()): bool {.discardable.} =
  ## A push button with a picture: icon only (the label its tooltip), text
  ## only, the text below the icon, or beside it. True when clicked.
  ## `accent` and `style` as the plain button's: the picture of the icon
  ## font grows with the label.
  # (0.99.47: bold where one of words alone is)
  let st = if style == TextStyle() and look != blIconOnly and
              (buttonBold() or (flatLook() and not lumenLook())): TextStyle(bold: true, size: 1.0) else: style
  dressed(accent and (enabled or lumenLook()), st):
    result = picButton(label, pic, look, isDefault, enabled, w, h)

proc barButton*(pic: ButtonPic; label: string; tip = ""; down = false; enabled = true;
                look = blDefault): bool {.discardable.} =
  ## A tool bar button with a picture and a label, shown as the bar's look
  ## (`toolbarLook`, Explorer's "Text Labels") or as `look` says.
  let lk = if look == blDefault: toolbarLook else: look
  let rowH = if tbar.on: tbar.h - 6 else: CtrlH - 1
  let (bw, _) = labeledSize(pic, label, lk, minH = CtrlH - 1)
  # (0.99.17: its key made only when it goes into the "more" menu, as a tool button's -- made each
  # frame before; its id the same, from its words, nothing glued)
  if overflows(bw, "bar:", label, tip, label, "", enabled, down, result): return
  let r = place(bw, rowH)
  let id = idOfLabel("bar:", label, tip)
  let lit = toolRun(id, r, enabled)
  var hit = interact(id, r, focusable = false, enabled = enabled, holdToo = true)
  if lit: runKeys(id, hit)
  runClicked(hit)
  if accessOn:
    runNode(accessNode(if down: arToggleButton else: arButton, (if label.len > 0: label else: tip),
                       states = offWhen(enabled) + (if down: {asPressed} else: {}), help = tip), lit)
  let pr = hit.down or down
  toolFace(r, hit.down, enabled and hovered(r), on = down)
  let styled = toolStyleNow() != nil
  if down and not hit.down and not glassLook() and not styled:
    checker(inset(r, 2), th.light)   # (switched on: dithered, 3.1 alone)
  drawLabeled(inset(r, 1), pic, label, lk, enabled, pr and not styled)
  if lit: focusDots(inset(r, 3))
  if tip.len > 0: tooltip(tip)
  elif lk == blIconOnly:
    if '&' in label: tooltip(noAmpKept(label)[]) else: tooltip(label)   # (no copy: 0.99.16)
  hit.clicked

proc buttonAt*(key: string; r: Rect; label: string; pic: ButtonPic; look = blTextBeside;
               enabled = true; down = false): bool {.discardable.} =
  ## `buttonAt` with a picture, the `look` way.
  let hit = interact(idOfLabel("btnat:", key), r, focusable = false, enabled = enabled, holdToo = true)
  if accessOn:
    accessNode(if down: arToggleButton else: arButton, label,
               states = (if down: {asPressed} else: {}) + offWhen(enabled))
  let pressed = down or hit.down
  let lk = if look == blDefault: blTextBeside else: look
  if buttonStyle.styleOn:
    # (a style of the app's: its face, the picture and the label in its ink -- 0.87)
    styledFace(buttonStyle, r, hit.down, enabled and hit.hover, chosen = down)
    drawLabeled(inset(r, 1), pic, label, lk, enabled, false, st = buttonStyle.text,
                ink = styledPicInk(buttonStyle, down, hit.down, enabled and hit.hover, enabled))
  else:
    buttonFace(r, pressed, 1, hot = enabled and hit.hover)
    drawLabeled(inset(r, 1), pic, label, lk, enabled, pressed)
  if look == blIconOnly:
    if '&' in label: tooltip(noAmpKept(label)[]) else: tooltip(label)   # (no copy: 0.99.16)
  hit.clicked

proc button*(label: string; glyph: string; look = blTextBeside; isDefault = false;
             enabled = true; w = 0; h = 0; accent = false;
             style = TextStyle()): bool {.discardable.} =
  ## `button` with a glyph of the icon font as its picture (`pxSave`,
  ## `nfCopy`...).
  button(label, glyphPic(glyph, 1.0), look, isDefault, enabled, w, h, accent, style)

proc barButton*(glyph: string; label: string; tip = ""; down = false; enabled = true;
                look = blDefault): bool {.discardable.} =
  ## `barButton` with a glyph of the icon font as its picture.
  barButton(glyphPic(glyph, 1.0), label, tip, down, enabled, look)

proc buttonAt*(key: string; r: Rect; label: string; glyph: string; look = blTextBeside;
               enabled = true; down = false): bool {.discardable.} =
  ## `buttonAt` with a glyph of the icon font as its picture.
  buttonAt(key, r, label, glyphPic(glyph, 1.0), look, enabled, down)

proc toolSeparator*(line = false) =
  ## A gap between groups of tool buttons. `line`: an etched line in the
  ## gap, as the tool bars after 3.1 have between their groups. With the glass effect each group
  ## is a capsule of glass of its own -- Undo and Redo in one, Bold, Italic and Underline in
  ## another --, a gap between them, no line.
  if tbar.on and tbar.full: return
  if tbar.on and glassFx():
    toolGroupClose()
    space(dp(10))
    toolGroupOpen()
    return
  if not line:
    space(8)
    return
  let r = place(dp(9), if tbar.on: tbar.h - 6 else: CtrlH - 1)
  let x = r.x + r.w div 2
  vline(x - 1, r.y + 2, r.h - 4, th.shadow)
  vline(x, r.y + 2, r.h - 4, th.light)
  ui.lastId = 0
  ui.lastRect = r

proc toolSpace*(w = 0) =
  ## Room between tool buttons: `w` pixels of it, or -- 0 -- all the bar
  ## has left, so what comes after it is at the bar's right end (a search
  ## box, a Help button).
  if tbar.on and tbar.full: return
  if tbar.on and glassFx(): toolGroupClose()
  if w > 0: space(w)
  elif not tbar.on: spring()
  else:
    let tail = state(tbar.tailId).aux2
    tbar.sprung = true
    tbar.jumped = tail > 0 and available() >= tail
    barSpring(if tbar.jumped: tail else: 0)
  if tbar.on and glassFx(): toolGroupOpen()

proc statusbar*(parts: varargs[string]) =
  ## The status bar at the bottom of the window: the first part takes the
  ## spare room. Content above it can fill down to it (`rows = -1`).
  let h = FontH + 8
  let r = rect(ui.winX, ui.bottom - h, ui.w, h)
  notePlaced(rect(ui.winX, r.y, ui.w, ui.h - r.y))
  pushLayer(LayerBase)
  defer: popLayer()
  barFace(rect(ui.winX, r.y, ui.w, ui.h - r.y))
  if modernGlass(): hline(ui.winX, r.y, ui.w, glassHair())    # (Glass: a hairline, 0.87)
  else:
    hline(ui.winX, r.y, ui.w, th.shadow)
    hline(ui.winX, r.y + 1, ui.w, th.light)
  ui.bottom = r.y
  # the parts, the first one taking the spare room, between etched lines
  # (the last one left of the frame's size grip, in the bar's corner)
  let ty = r.y + 1 + (h - 1 - FontH) div 2
  let grip = sizeGrip()
  var x = r.x + r.w - 6 - ui.safe.right - (if grip.y >= r.y: grip.w else: 0)
  let hint = menuHint()
  if hint.len > 0:
    # (a menu open: what its lit item does, across the whole bar)
    let x0 = r.x + 6 + ui.safe.left
    pushClip(rect(x0, r.y + 2, max(0, x - x0 - 4), h - 3))
    text(x0, ty, tr(hint), th.text)
    popClip()
    if accessOn: accessNode(arStatusBar, tr(hint), id = 0, r = r)
    return
  # (0.99.16: a part drawn as it is when nothing is translated -- not copied each frame)
  for i in countdown(parts.high, 1):
    template drawPart(part: string) =
      let w = textWidth(part) + 14
      x -= w
      text(x + 8, ty, part, th.text)
    if translating():
      let p = tr(parts[i])
      drawPart(p)
    else: drawPart(parts[i])
    vline(x, r.y + 4, h - 7, th.shadow)
    vline(x + 1, r.y + 4, h - 7, th.light)
  if parts.len > 0:
    let x0 = r.x + 6 + ui.safe.left
    pushClip(rect(x0, r.y + 2, max(0, x - x0 - 4), h - 3))
    if translating(): text(x0, ty, tr(parts[0]), th.text) else: text(x0, ty, parts[0], th.text)
    popClip()
  if accessOn:
    # (its parts read as one line -- made in a room kept, 0.99.16)
    var all {.global.}: string
    all.setLen(0)
    for p in parts:
      if p.len > 0:
        if all.len > 0: all.add ", "
        if translating(): all.add tr(p) else: all.add p
    accessNode(arStatusBar, all, id = 0, r = r)

proc beginStatusBar*(): Rect =
  ## Starts a status bar of your own at the bottom of the window (see
  ## `statusBar`); returns where it is.
  let h = max(FontH + 8, EditH + 4)
  let r = rect(ui.winX, ui.bottom - h, ui.w, h)
  notePlaced(rect(ui.winX, r.y, ui.w, ui.h - r.y))
  pushLayer(LayerBase)
  fill(rect(ui.winX, r.y, ui.w, ui.h - r.y), th.face)
  hline(ui.winX, r.y, ui.w, th.shadow)
  hline(ui.winX, r.y + 1, ui.w, th.light)
  ui.bottom = r.y
  if accessOn: accessBegin(arStatusBar, "", r)
  let grip = sizeGrip()
  let gw = if grip.y >= r.y: grip.w else: 0     # (the frame's size grip at its end)
  pushFrame(rect(r.x + dp(4) + ui.safe.left, r.y + 3,
                 r.w - dp(8) - ui.safe.left - ui.safe.right - gw, h - 4))
  beginClipped()                 # (not the page's content: it does not scroll it)
  r

proc endStatusBar*() =
  ## Ends a `beginStatusBar`.
  endClipped()
  discard popFrame()
  popLayer()
  if accessOn: accessEnd()

template statusRow*(body: untyped) =
  ## A status bar with controls in it (an editable zoom field, a menu
  ## arrow, texts), laid out by `body` -- usually one `row`. Separate the
  ## parts with `statusSep`. (`statusbar` is the one of texts only.)
  discard beginStatusBar()
  body
  endStatusBar()

proc statusSep*() =
  ## The etched line between two parts of a status bar.
  let r = place(dp(4), max(FontH, EditH) - 2)
  vline(r.x + r.w div 2 - 1, r.y + 1, r.h - 2, th.shadow)
  vline(r.x + r.w div 2, r.y + 1, r.h - 2, th.light)

# ---- dialogs -------------------------------------------------------------------

template TitleH: int = FontH + (if fingers(): dp(10) else: dp(5))

var dlgCloseOff = false     # (the next dialog's close button grayed: `msgBox`)
var dlgAlert = false        # (the next dialog a message box: a small alert, even where dialogs are pages)

proc noCloseButton*() = dlgCloseOff = true
  ## (0.99.46) The next `dialog` waits for one of its buttons: its close button grayed, Esc nothing.

proc dialogAsAlert*() = dlgAlert = true
  ## (0.99.46) The next `dialog` a small box even where dialogs are whole pages (`dialogPages`).

var dlgPage = false         # (the dialog drawn now is a page)
var afterDialogs: seq[tuple[dialog: Id; frame: int; draw: proc () {.closure.}]]
  # (what is to be drawn as the dialog it was asked in ends: over it)

proc afterDialog*(draw: proc () {.closure.}) =
  ## Draws `draw` -- a dialog or a page of its own, opened from a control in a dialog (a settings
  ## row's page of choices) -- as the dialog it is called in ends, so it lies over that dialog
  ## and not under the rest of its content; outside a dialog, now.
  if ui.curDialog == 0: draw()
  else: afterDialogs.add (ui.curDialog, ui.frameNo, draw)

type DialogPages* = enum
  ## How dialogs open (`dialogPages`).
  dpAuto,      ## as pages of the app on a phone -- Android and iOS, in the looks made for them (`phoneLook`), a
               ## window under 600 across or 480 down --; else over it (0.99.53: on a tablet too)
  dpPages,     ## always as pages of the app
  dpWindows    ## always as windows over the app

var dialogPages* = case getEnv("RETRO_DIALOGS")
                   of "pages": dpPages
                   of "windows": dpWindows
                   else: dpAuto
  ## Dialogs as pages of the app -- the whole window, sliding up, a navigation bar with their
  ## title and Close, their content scrolling -- as phone apps have them, or as windows over
  ## the app. A message box (`msgBox`) stays a small alert either way, as phones show them.
  ## $RETRO_DIALOGS ("pages", "windows") sets it at the start: to try an app's pages on a
  ## computer.

proc setDialogPages*(how: DialogPages) =
  ## (0.99.37) How dialogs open, from now on (`dialogPages`: read it).
  dialogPages = how

proc dialogsAsPages*(): bool =
  ## Dialogs open as pages now (`dialogPages`).
  case dialogPages
  of dpPages: true
  of dpWindows: false
  of dpAuto: (defined(android) or defined(ios)) and phoneLook() and (isCompact() or ui.h < dp(480))

var pageDialogsOpen: Table[Id, tuple[opened, frame: int]]

proc beginPageDialog(open: var bool; title: string; id: Id; st: var WState): bool =
  ## (a dialog as a page: the whole window, sliding up when it opens, its title and Close in a
  ## navigation bar, its content scrolling under it)
  var pd = pageDialogsOpen.getOrDefault(id, (-1, -1))
  if pd.frame < ui.frameNo - 1: pd.opened = ui.now          # (just opened: it slides up)
  pd.frame = ui.frameNo
  pageDialogsOpen[id] = pd
  let room = ui.h - ui.winY
  let age = ui.now - pd.opened
  let slide = if not smoothScrolling or age >= 300: 0.0 else: pow(1 - float(age) / 300, 3)
  if slide > 0: wakeIn(16)
  let dy = int(slide * float(room))
  let full = rect(ui.winX, ui.winY + dy, ui.w, room)
  notePlaced(full)
  # its face, and a dimmed shadow of the page under it while it slides
  if dy > 0: fill(rect(ui.winX, ui.winY, ui.w, dy), withAlpha(black, int(60 * (1 - slide))))
  fill(full, if glossLook() and not onDark(): mixColor(th.window, color(222, 226, 232), 0.5) else: th.window)
  # the navigation bar: under the status bar, its title in the middle, Close at its start
  let safeTop = max(0, ui.safe.top - ui.winY)
  let barH = if fingers(): dp(44) else: max(dp(32), CtrlH + dp(8))
  let bar = rect(full.x, full.y, full.w, safeTop + barH)
  let inBar = rect(full.x + ui.safe.left, full.y + safeTop, full.w - ui.safe.left - ui.safe.right, barH)
  # (under the system's status bar: the bar's color, darker -- as over the app's own bars --, the
  # bar itself under it)
  if safeTop > 0: fill(rect(bar.x, bar.y, bar.w, safeTop), statusBarColor())
  let face = rect(bar.x, bar.y + safeTop, bar.w, barH)
  if glassFx(): discard                    # (the modern glass effect: the page's own face)
  elif glassLook(): titleBar(face, true)
  else:
    fill(face, th.face)
    hline(bar.x, bar.y + bar.h - 1, bar.w, th.frame)
  let (_, tfg) = if glassLook(): titleColors(true) else: (th.face, th.text)
  let bst = style(bold = true, size = 0.9)
  let closeLabel = tr("Close")
  let bw = labelWidth(closeLabel, bst) + dp(20)
  let bh = if glossLook(): min(barH - dp(10), dp(30)) else: barH - dp(10)
  let br = rect(inBar.x + dp(6), inBar.y + (barH - bh) div 2, bw, bh)
  var hit: Hit
  if canInput():
    hit = interact(id + 3, br, focusable = false)
    if hit.clicked or keyHit(KeyEsc) or backPressed():
      if backPressed(): cancelClose()
      open = false
  if not open:
    pageDialogsOpen.del(id)
    nodeEnd()
    popLayer()
    ui.curDialog = 0
    ui.redraw = true
    return false
  var ink = tfg
  if glossLook():
    glossBarButton(br, hit.down)
    ink = white
  elif glassFx():
    glassSurface(br, float(br.h) / 2, if hit.down: mixColor(th.field, th.text, 0.08) else: th.field, lift = 2)
  elif hit.down: roundRect(br, float(dp(6)), withAlpha(th.text, 30))
  let lw = labelWidth(closeLabel, bst)
  let ly = br.y + (br.h - lineHeight(bst)) div 2
  if glossLook(): drawLabel(br.x + (br.w - lw) div 2, ly - 1, closeLabel, withAlpha(black, 100), bst)
  drawLabel(br.x + (br.w - lw) div 2, ly, closeLabel, if glossLook(): ink else: accentColor(), bst)
  let tst = if glossLook(): style(bold = true, size = 1.2) else: style(bold = true)
  let t = ellipsize(tr(title), max(dp(24), inBar.w - 2 * (bw + dp(16))), tst)
  let tw = textWidth(t, tst)
  let tx = inBar.x + (inBar.w - tw) div 2
  let ty = inBar.y + (barH - lineHeight(tst)) div 2
  if glossLook(): text(tx, ty - 1, t, withAlpha(black, 110), tst)
  text(tx, ty, t, tfg, tst)
  # its content, as wide as reads well, scrolling
  let cy = bar.y + bar.h
  let client = rect(full.x + ui.safe.left, cy, full.w - ui.safe.left - ui.safe.right,
                    full.y + full.h - cy - ui.safe.bottom)
  let cw = min(client.w, dp(680))
  if accessOn:
    accessBegin(arDialog, title, full, id, {asModal})
    accessNode(arButton, closeLabel, id = id + 3, r = br)
  dlgClient = client
  dlgTall = true
  dlgPage = true
  pushClip(client)
  pushFrame(rect(client.x + (client.w - cw) div 2 + Pad, client.y + Pad - st.caret, cw - 2 * Pad, 0))
  true

proc lumenDialogFoot(id: Id; ch: int) =
  ## (0.99.46: WinUI's dialog: what it says on white, and its last row, when buttons, on a strip of
  ## the page's color under it, a line between them -- found by where its lowest button was)
  let (_, s, y0, r) = dlgFoot
  dlgFoot.on = false
  let rad = lumenRadius(r, true)
  let face = if lumenDark(): color(43, 43, 43) else: color(255, 255, 255)
  var top = -1
  if dlgLast.on and dlgLast.h > 0 and dlgLast.y + dlgLast.h >= y0 + ch - dp(2):
    top = dlgLast.y - y0 - (if footGap.put: footGap.add else: 0)
  dlgLast.on = false
  var st = state(id + 0x46)
  if st.aux != top + 1:
    st.aux = top + 1                     # (kept a pixel more: 0 is none)
    state(id + 0x46) = st
    ui.redraw = true
  footGap.at = -1
  let y = dlgLast.y - dp(24)
  if footGap.put and top > 0 and y > r.y + 2 * dp(8):
    patchRoundRect(s, r, rad, th.window)
    patchRoundRect(s + 1, rect(r.x, r.y, r.w, y - r.y), rad, face)
    patchFill(s + 2, rect(r.x, r.y + dp(9), r.w, y - r.y - dp(9)), face)
    patchFill(s + 3, rect(r.x, y, r.w, max(1, dp(1))), lumenWords(liCardLine))
  else: patchRoundRect(s, r, rad, face)
  footGap.put = false
  roundFrame(r, rad, 1, if lumenDark(): color(117, 117, 117, 102) else: color(117, 117, 117, 102))

proc beginDialog*(open: var bool; title: string; width: int): bool =
  ## Starts a modal dialog (see `dialog`): true while it is `open`.
  let closeOff = dlgCloseOff
  dlgCloseOff = false
  let alert = dlgAlert
  dlgAlert = false
  dlgPage = false
  if not open: return false
  # (known by its title, not by where `open` is: a dialog drawn from a proc's own flag -- the
  # Color dialog's -- has it on the stack, at an address the same each frame only by luck; under
  # AddressSanitizer each frame's is another, the dialog never the one on top: no keys, no Tab)
  let id = makeId(fnv(title, fnv("\x1Fdialog\x1F")))   # (idOf of the two glued, not glued: 0.99.16)
  var st = state(id)
  ui.curDialog = id
  ui.dialogTopNow = id
  pushLayer(LayerDialog)
  nodeBegin(nkDialog, id, rect(ui.winX, ui.winY, ui.w, ui.h - ui.winY), title)
  if dialogsAsPages() and not alert:
    result = beginPageDialog(open, title, id, st)
    state(id) = st
    return
  var w = min(dp(width), ui.w - 8)
  # (the window's height, a box's in a `windowBox`; 0.99.53: over the keyboard, a tablet's dialog)
  var room = ui.h - ui.winY - keyboardRect().h
  # (0.99.46, Lumen: WinUI's measures -- 24 all round, a title of 20 in 28)
  let lumen = lumenLook()
  let TitleH = if lumen: dp(39) else: TitleH
  let CardPad = if lumen: dp(24) - 5 else: CardPad
  let titleSt = if lumen: style(bold = true, size = 1.43) else: style(bold = true)
  var h = if lumen: TitleH + 6 + CardPad + st.aux + dp(24) else: TitleH + 10 + st.aux + 2 * CardPad
  var tall = h > room - 4               # taller than the screen: it scrolls
  if tall: h = room - 4
  var x = ui.winX + (ui.w - w) div 2 + st.scrollX
  var y = ui.winY + (room - h) div 2 + st.scrollY
  x = clamp(x, ui.winX, ui.winX + max(0, ui.w - w))
  y = clamp(y, ui.winY, ui.winY + max(0, room - h))
  if st.scrollX == 0 and st.scrollY == 0:
    # (0.99.44: a foldable's fold across it: the dialog in the half it is most in; 0.99.56: no bigger than that
    # half -- it went on over the fold, held as a laptop --, scrolling where it is taller)
    let off = clearOfFold(rect(x, y, w, h))
    (x, y, w) = (off.x, off.y, off.w)
    if off.h < h: (h, tall, room) = (off.h, true, off.h + 4)
  let r = rect(x, y, w, h)
  notePlaced(r)
  let bar = rect(x + 5, y + 5, w - 10, TitleH)
  let sysBox = rect(bar.x, bar.y, TitleH, TitleH)
  # (Windows 95's close button at the right: what Esc does)
  let xBox = if lumen and captionButtons == cbWin95: rect(r.x + r.w - dp(41), r.y + dp(8), dp(33), dp(32))
             elif captionButtons == cbWin95: rect(bar.x + bar.w - TitleH, bar.y, TitleH, TitleH)
             else: rect(bar.x + bar.w, bar.y, 0, TitleH)
  var xHit: Hit
  if canInput():
    # (the bar first, the boxes at its ends after it: on top of it -- a press on one is its, 0.99.3)
    let barHit = takePressIn(bar)
    let sysHit = takePressIn(sysBox)
    if xBox.w > 0 and not closeOff: xHit = interact(id + 3, xBox, focusable = false)
    if xHit.clicked or keyHit(KeyEsc) or (sysHit and not flatLook()):   # (0.99.46: no box there, no press)
      open = false
    elif barHit:
      ui.active = id
      ui.dragsActive = true
      st.aux2 = ui.mx - st.scrollX
      st.anchor = ui.my - st.scrollY
    if ui.active == id and ui.mouseDown:
      st.scrollX = ui.mx - st.aux2
      st.scrollY = ui.my - st.anchor
  if not open:
    nodeEnd()
    popLayer()
    ui.curDialog = 0
    ui.redraw = true
    state(id) = st
    return false
  # the frame of the Win31 desktop: a black line, the gray border with its
  # 3D edge, a black line; the title bar navy in front (white while
  # another dialog is over this one), the control-menu box at its left
  let active = ui.dialogTop == id or ui.dialogTop == 0
  let (tbg, tfg) = titleColors(active)
  let glass = frosted()
  let flat = flatLook()
  if glass:
    # (Glass, frosted: a soft shadow round it, what is under it blurred through it, a hairline
    # round it, its title bar a little darker glass)
    let rad = float(dp(10))
    for k in 1 .. 6:
      roundFrame(rect(r.x - k, r.y - k + 4, r.w + 2 * k, r.h + 2 * k), rad + float(k), float(k + 5),
                 withAlpha(color(0, 0, 0), if onDark(): 30 - 4 * k else: 13 - 2 * k))
    frostedFace(r, th.window, rad)
    roundFrame(r, rad, 1, glassHair())
    fill(bar, withAlpha(tbg, if active: 150 else: 90))
  elif lumen:
    # (0.99.46: WinUI's: the page dimmed behind the one in front, a deep soft shadow, its face put
    # once its buttons are known, `lumenDialogFoot`)
    if active: fill(rect(ui.winX, ui.winY, ui.w, room), color(0, 0, 0, 0x4D))
    lumenShadow(r, lumenRadius(r, true), big = true)
    let s = reserveFill()
    for k in 1 .. 3: discard reserveFill()
    dlgFoot = (true, s, 0, r)
  elif flat:
    # (Harmony: a card of the field's color, round, a hairline round it -- no shadow --, its
    # title at its left on the card itself, a plain X)
    let rad = float(dp(20))
    # (0.99.62: the page dimmed behind the one in front, as HarmonyOS's and the web's: a card with no shadow on a page of
    # its own color did not stand over it)
    if active: fill(rect(ui.winX, ui.winY, ui.w, room), color(0, 0, 0, if webLook(): 0x80'u8 elif onDark(): 0x66'u8 else: 0x33'u8))
    roundFrame(inset(r, -1), rad + 1, 1, lookHair())
    roundRect(r, rad, th.field)
  else:
    windowFrame(r)
    titleBar(bar, active)
  if not flat:
    hline(bar.x, bar.y + bar.h, bar.w, if glass: glassHair() else: th.frame)
    captionButton(sysBox, ui.active == id + 1)
    if not glass: vline(sysBox.x + sysBox.w, sysBox.y, sysBox.h, th.frame)
    controlMenuMark(sysBox)
  if xBox.w > 0:
    if not glass and not flat: vline(xBox.x, xBox.y, xBox.h, th.frame)
    let face = rect(xBox.x + 1, xBox.y, xBox.w - 1, xBox.h)
    if flat:
      if xHit.down or (xHit.hover and canHover()):
        if lumen: lumenSubtle(face, true, xHit.down)
        else: roundRect(inset(face, dp(2)), float(face.h - 2 * dp(2)) / 2, flatVeil(xHit.down))
    else: captionButton(face, xHit.down)
    if lumen: lumenCross(float(face.x) + float(face.w) / 2, float(face.y) + float(face.h) / 2, th.text)
    else: captionMark(face, cmClose, xHit.down, enabled = not closeOff)
    if xHit.hover and canHover(): ui.tip = "Close"
  let title = tr(title)
  let tw = textWidth(title, true)
  let titleRoom = bar.w - TitleH - xBox.w
  if lumen:
    text(r.x + dp(24), r.y + dp(24) + (dp(28) - lineHeight(titleSt)) div 2,
         ellipsize(title, r.w - 2 * dp(24) - xBox.w, titleSt), th.text, titleSt)
  elif flat:
    text(bar.x + dp(14), bar.y + (TitleH - FontH) div 2, ellipsize(title, bar.w - xBox.w - dp(20), style(bold = true)),
         th.text, true)
  else:
    text(bar.x + TitleH + max(dp(4), (titleRoom - tw) div 2),
         bar.y + (TitleH - FontH) div 2, ellipsize(title, titleRoom - dp(8), style(bold = true)),
         tfg, true)
  let client = rect(x + 5, bar.y + bar.h + 1, w - 10, h - TitleH - 11)
  if not glass and not flat: fill(client, th.window)
  if accessOn:
    accessBegin(arDialog, title, r, id, {asModal})
    if xBox.w > 0: accessNode(arButton, "Close", id = id + 3, r = xBox, states = accessStates(not closeOff))
  if not tall: st.caret = 0
  state(id) = st
  dlgClient = client
  dlgTall = tall
  pushClip(client)                       # nothing drawn outside the frame
  let barW = if tall: SbW else: 0
  pushFrame(rect(client.x + CardPad, client.y + CardPad - st.caret,
                 client.w - 2 * CardPad - barW, 0))
  if lumen:
    dlgFoot.y0 = client.y + CardPad - st.caret
    dlgLast = (not tall, 0, 0)
    let k = state(id + 0x46).aux - 1
    setFootGap(if tall or k <= 0: -1 else: k, 2 * dp(24) - Gap)
  true

proc endDialog*() =
  ## Ends a `beginDialog`: it scrolls (with its scroll bar) when it is
  ## taller than the window.
  if accessOn: accessEnd()
  let ch = popFrame()
  nodeEnd()
  let id = ui.curDialog
  var st = state(id)
  if ch != st.aux:
    st.aux = ch
    ui.redraw = true
  popClip()
  if dlgFoot.on: lumenDialogFoot(id, ch)
  if dlgTall:
    let c = dlgClient
    let hi = max(0, st.aux + (if lumenLook(): 2 * (dp(24) - 5) else: 2 * Pad) - c.h)
    var y = clamp(st.caret, 0, hi)
    if canInput():
      scrollWheel(id, y, hi, c, 3 * ItemH)
      scrollPan(id, y, hi, c)
    scrollTick(id, y, hi)
    let f = wantSeen()
    if canInput() and f.w > 0:
      if f.y < c.y: y -= c.y + Pad - f.y
      elif f.y + f.h > c.y + c.h: y += f.y + f.h + Pad - (c.y + c.h)
    # the standard scroll bar, fingers too (they can also drag the content); a page's, the thin
    # line phones show
    y = clamp(y, 0, hi)
    if dlgPage: scrollHint(id + 78, c, y, hi)
    else:
      scrollBarFor(id + 77, id, rect(c.x + c.w - SbW, c.y, SbW, c.h), true,
                   y, hi, max(ItemH, c.h - 2 * ItemH), ItemH)
    y = clamp(y, 0, hi)
    if y != st.caret:
      st.caret = y
      ui.redraw = true
  state(id) = st
  popLayer()
  ui.curDialog = 0
  dlgPage = false
  # (what was asked in it to be drawn over it: now)
  # (one of a frame before -- its dialog closed before it ended --: dropped)
  var k = 0
  while k < afterDialogs.len:
    if afterDialogs[k].frame != ui.frameNo:
      afterDialogs.delete(k)
    elif afterDialogs[k].dialog == id:
      let d = afterDialogs[k].draw
      afterDialogs.delete(k)
      d()
    else: inc k

template dialog*(open: var bool; title: string; width: int; body: untyped) =
  ## A modal dialog, `width` design pixels wide (520, not `dp(520)`; no wider
  ## than its window), shown while `open` is true. Esc,
  ## the close button (`captionButtons`) and the control-menu box close it;
  ## drag it by its title. Work that
  ## takes a while in it (its OK) is named by its title in the box that
  ## comes up.
  if beginDialog(open, title, width):
    beginBusy(title)
    try:
      body
    finally:
      endBusy()
    endDialog()

template window*(open: var bool; title: string; w, h: int; body: untyped) =
  ## A window of the system's own besides the app's, `w` x `h` design
  ## pixels when it opens, shown while `open` is true: a tool palette, a
  ## second view for another monitor, a preview. It is laid out and drawn
  ## as the app's window is (menus, dialogs, tool bars in it are its own),
  ## at the place in the frame the app draws it; its close button sets
  ## `open` to false; it closes when it is no longer drawn. Where the
  ## system has one window (phones, the browser) it is a dialog over the
  ## app (`dialog`).
  ##
  ## .. code-block:: nim
  ##   var toolsOpen = true
  ##   app "Editor", 800, 600:
  ##     if menuItem("&Tools"): toolsOpen = true
  ##     window(toolsOpen, "Tools", 240, 360):
  ##       if button("&Bold"): bold = not bold
  if windowsAvailable() and open:
    if beginWindow(open, title, w, h):
      var closedNow = false
      try:
        captionBar()
        body
      finally:
        closedNow = endWindow()
      if closedNow: open = false
    elif not windowsAvailable():
      dialog(open, title, w):
        body
  else:
    dialog(open, title, w):
      body

type MsgIcon* = enum
  ## The sign of a message box.
  miNone, miInfo, miQuestion, miWarning, miStop

proc disc(x, y, d: int; c: Color) =
  let r = d div 2
  for j in 0 ..< d:
    let dy = j - r + 1
    var dx = 0
    while (dx + 1) * (dx + 1) + dy * dy <= r * r: inc dx
    hline(x + r - dx, y + j, 2 * dx, c)

proc msgIcon*(kind: MsgIcon) =
  ## A 32x32 message box icon (at 100%: it grows with the UI's size).
  let cell = place(dp(32), dp(32))
  if retroIcons and kind != miNone:
    pixelIconAt(cell, case kind
      of miStop: pxError
      of miQuestion: pxQuestion
      of miWarning: pxWarning
      else: pxInfo)
    return
  # (the drawn icons are 32 pixels: in the middle of the cell)
  let r = rect(cell.x + (cell.w - 32) div 2, cell.y + (cell.h - 32) div 2, 32, 32)
  case kind
  of miNone: discard
  of miStop:
    for j in 0 ..< 32:
      let cut = max(0, max(9 - j, j - 22))
      hline(r.x + cut, r.y + j, 32 - 2 * cut, th.frame)
      if j > 0 and j < 31:
        let c2 = max(0, max(9 - j, j - 22)) + 1
        hline(r.x + c2, r.y + j, 32 - 2 * c2, color(220, 0, 0))
    let tw = textWidth("STOP", true)
    text(r.x + (32 - tw) div 2, r.y + 10, "STOP", color(255, 255, 255), true)
  else:
    disc(r.x, r.y, 32, th.frame)
    disc(r.x + 1, r.y + 1, 30,
         if kind == miWarning: color(255, 255, 0) else: color(255, 255, 255))
    let g = case kind
      of miInfo: "i"
      of miQuestion: "?"
      else: "!"
    let gc = if kind == miWarning: color(0, 0, 0) else: color(0, 0, 255)
    let tw = textWidth(g, true, 2)
    text(r.x + (32 - tw) div 2 + 1, r.y + 4, g, gc, true, 2)

proc msgBoxOf(open: var bool; title, msg: string; buttons: openArray[string]; icon: MsgIcon;
              dontAsk: ptr bool; dontAskLabel: string): int

var dontAskShown: seq[tuple[key: uint32; frame: int]]   # (boxes with "Don't show this again" up)

proc msgBox*(open: var bool; title, message: string;
             buttons: openArray[string] = ["OK"]; icon = miInfo): int =
  ## A message box while `open`. Returns the number of the button clicked
  ## (1 = first) once, closing it; Esc and the close button count as the
  ## last button. A question with no way out but its answers -- its last
  ## button not Cancel, Close or OK: Yes and No, Abort, Retry and Ignore --
  ## has its close button grayed, as Windows has it (Esc still counts).
  msgBoxOf(open, title, message, buttons, icon, nil, "")

proc msgBox*(open: var bool; title, message: string; buttons: openArray[string]; icon: MsgIcon;
             dontAsk: var bool; dontAskLabel = "Do&n't show this again"): int =
  ## A message box with a check box under its words -- "Don't show this again" -- bound to
  ## `dontAsk` (keep it with the app's settings). While `dontAsk` is true the box isn't shown:
  ## opened, it answers its first button at once. For a warning the user may well know by
  ## heart; never for one about losing work.
  let key = fnv(message, fnv("\x1F", fnv(title)))     # (fnv(title & "\x1F" & message), nothing glued: 0.99.17)
  var shown = -5
  for (k, f) in dontAskShown:
    if k == key: shown = f
  if open and dontAsk and shown < ui.frameNo - 1:
    # (opened now, and the user said not to ask: its first answer)
    open = false
    return 1
  var i = 0
  while i < dontAskShown.len:
    if dontAskShown[i].key == key or dontAskShown[i].frame < ui.frameNo - 1: dontAskShown.del(i)
    else: inc i
  if open: dontAskShown.add (key, ui.frameNo)
  msgBoxOf(open, title, message, buttons, icon, addr dontAsk, dontAskLabel)

proc msgBox*[S: string](open: var bool; title: string; msg: S; buttons: openArray[string] = ["OK"]; icon = miInfo): int
    {.deprecated: "write `message =` (gone in 1.0)".} =
  ## `msgBox` with its parameter's name of before 0.99.55.
  msgBox(open, title, message = msg, buttons, icon)

proc msgBox*[S: string](open: var bool; title: string; msg: S; buttons: openArray[string]; icon: MsgIcon;
             dontAsk: var bool; dontAskLabel = "Do&n't show this again"): int {.deprecated: "write `message =` (gone in 1.0)".} =
  ## The same of the one with a check box.
  msgBox(open, title, message = msg, buttons, icon, dontAsk, dontAskLabel)

var
  msgMeasuredFor: (Hash, int, int)
  msgMeasured: int

proc msgBoxOf(open: var bool; title, msg: string; buttons: openArray[string]; icon: MsgIcon;
              dontAsk: ptr bool; dontAskLabel: string): int =
  if not open: return 0          # (0.99.17: a closed box measures and wraps nothing -- each frame it did)
  # (the sizes grow with the UI's: at 300% a message wrapped at 360
  # pixels broke after every word or two, beside a tiny icon. 0.99.20: measured when the message,
  # the size or the font changed -- an open box wrapped it again every frame)
  let measureKey = (hash(msg), dp(360), textWidth("Mw"))     # (the font changed: "Mw" too)
  if measureKey != msgMeasuredFor:
    msgMeasuredFor = measureKey
    msgMeasured = 0
    for line in wrapLines(msg, dp(360)): msgMeasured = max(msgMeasured, textWidth(line))
  let tw = msgMeasured
  let bw = buttons.len * dp(72) + (buttons.len - 1) * Gap
  let inner = max(tw + (if icon == miNone: 0 else: dp(48)), bw) + 8
  # (0.99.47: a dialog's width is design pixels: what was measured on the screen, unscaled -- a box was
  # twice as wide as its words on a tablet of 200 %)
  let w = int(ceil(float(min(inner + 2 * Pad + 10, ui.w - 16)) / dpf(1.0)))
  let was = open
  # (the last button is Cancel, Close or OK -- read in place: "&Cancel" is "cancel")
  proc plainIs(b, word: string): bool =
    var k = 0
    for ch in b:
      if ch == '&': continue
      if k >= word.len or toLowerAscii(ch) != word[k]: return false
      inc k
    k == word.len
  let closes = buttons.len > 0 and (plainIs(buttons[^1], "cancel") or plainIs(buttons[^1], "close") or
                                    plainIs(buttons[^1], "ok"))
  dlgCloseOff = buttons.len > 1 and not closes
  dlgAlert = true
  if beginDialog(open, title, w):
    row:
      if icon != miNone: msgIcon(icon)
      col:
        space(if msg.contains('\n') or tw > dp(300): dp(2) else: dp(9))
        paragraph(msg, min(tw + 2, available()))
        if dontAsk != nil:
          space(4)
          checkbox(dontAskLabel, dontAsk[])
    space(4)
    beginRow()
    space(max(0, (available() - bw) div 2))
    for i in 0 ..< buttons.len:
      template b: untyped = buttons[i]   # (`pairs` copies each)
      if button(b, isDefault = i == 0):
        result = i + 1
        open = false
    endRow()
    endDialog()
  if was and not open and result == 0: result = buttons.len

# ---- the 3.1 window frame on desktops ---------------------------------------------

import uirelays/services

type
  FramePart* = enum
    ## A part of the 3.1 window frame (`framePartAt`).
    fpNone,                                ## not the frame: the window's content
    fpCaption,                             ## the title bar: drags the window,
                                           ## a double click maximizes it
    fpControlBox, fpMinimize, fpMaximize,  ## the title bar's buttons (and
    fpClose,                               ## Windows 95's close: `captionButtons`)
    fpLeft, fpRight, fpTop, fpBottom,      ## the sizing border...
    fpTopLeft, fpTopRight, fpBottomLeft, fpBottomRight  ## ... and its corners

  FrameLayout* = object
    ## Where the parts of the 3.1 frame are this frame (`frameLayout`), in
    ## logical pixels.
    border*: int                           ## the sizing border's width (0 maximized)
    corner*: int                           ## how far a corner's part reaches along
                                           ## the border (to the dark lines across it)
    caption*: Rect                         ## the title bar, without the line under it
    controlBox*, minimize*, maximize*: Rect
    close*: Rect                           ## empty with 3.1's buttons (`captionButtons`)

const
  ClassicMenuId = Id(0x31f2a7c5'u32)       # the control menu
  ClassicMinId = Id(0x31f2a7c6'u32)
  ClassicMaxId = Id(0x31f2a7c7'u32)

var
  classicDrawn = -1        # the frame `classicCaption` last ran in
  classicHeld = fpNone     # the button the mouse went down on

proc frameLayout*(): FrameLayout =
  ## The parts of the 3.1 frame (`setClassicFrame`): the sizing border all
  ## round, the title bar inside it with the control-menu box at its left
  ## and the minimize, maximize and close buttons at its right -- the close
  ## button a little apart, as Windows 95 has it (with 3.1's buttons,
  ## `captionButtons`, no close button). All empty when the frame is not
  ## drawn. A window that keeps its size (`setResizable`) has no maximize
  ## button.
  if not ui.ownFrame or ui.captionH == 0: return
  let b = ui.frameBorder
  let h = max(1, ui.captionH - 1)
  result.border = b
  result.corner = b + h          # (in line with the title bar's bottom)
  result.caption = rect(b, b, ui.w - 2 * b, h)
  result.controlBox = rect(b, b, h, h)
  var right = ui.w - b
  if captionButtons == cbWin95:
    result.close = rect(right - h, b, h, h)
    right -= h + dp(2)           # (a slip off the maximize button doesn't close)
  if resizable():
    result.maximize = rect(right - h, b, h, h)
    right -= h
  result.minimize = rect(right - h, b, h, h)

proc edgePart(x, y, b, c: int): FramePart =
  ## (the part of a sizing border `b` wide at `x`, `y`, its corners reaching `c` along it)
  if b <= 0 or not resizable() or x < 0 or y < 0 or x >= ui.w or y >= ui.h: return fpNone
  let left = x < b
  let right = x >= ui.w - b
  let top = y < b
  let bottom = y >= ui.h - b
  if not (left or right or top or bottom): return fpNone
  let nearL = x < c
  let nearR = x >= ui.w - c
  let nearT = y < c
  let nearB = y >= ui.h - c
  if nearT and nearL: fpTopLeft
  elif nearT and nearR: fpTopRight
  elif nearB and nearL: fpBottomLeft
  elif nearB and nearR: fpBottomRight
  elif left: fpLeft
  elif right: fpRight
  elif top: fpTop
  else: fpBottom

proc framePartAt*(x, y: int): FramePart =
  ## Which part of the 3.1 frame is at `x`, `y` (`fpNone`: the content, or
  ## no such frame). A corner's part reaches as far along the border as
  ## the title bar is low, as in 3.1.
  if not ui.ownFrame or ui.captionH == 0: return fpNone
  let f = frameLayout()
  let p = point(x, y)
  if f.controlBox.contains(p): return fpControlBox
  if f.minimize.contains(p): return fpMinimize
  if f.maximize.contains(p): return fpMaximize
  if f.close.contains(p): return fpClose
  if rect(f.caption.x, f.caption.y, f.caption.w, ui.captionH).contains(p): return fpCaption
  # (the size grip sizes the window as the corner does)
  if sizeGrip().contains(p): return fpBottomRight
  edgePart(x, y, f.border, f.corner)

proc onScreen(p: FramePart): FramePart =
  ## (a part as the system sees it: right to left, the window is drawn
  ## mirrored, and its left edge is on the right)
  if not ui.rtl: return p
  case p
  of fpLeft: fpRight
  of fpRight: fpLeft
  of fpTopLeft: fpTopRight
  of fpTopRight: fpTopLeft
  of fpBottomLeft: fpBottomRight
  of fpBottomRight: fpBottomLeft
  else: p

proc systemPart*(p: FramePart): WindowPart =
  ## The part of the window the system moves or sizes it by
  ## (`startWindowResize`) for a part of the 3.1 frame.
  case onScreen(p)
  of fpCaption: wpCaption
  of fpLeft: wpLeft
  of fpRight: wpRight
  of fpTop: wpTop
  of fpBottom: wpBottom
  of fpTopLeft: wpTopLeft
  of fpTopRight: wpTopRight
  of fpBottomLeft: wpBottomLeft
  of fpBottomRight: wpBottomRight
  else: wpClient

proc unifiedPartAt(x, y: int): WindowPart

proc classicPartAt(x, y: int): WindowPart =
  ## (`windowPartAt` for the drivers whose system asks where the frame is
  ## before a press comes: the part of the 3.1 frame at `x`, `y` in the
  ## window's pixels; none while a menu is open, which a press closes. The
  ## maximize button is `wpMaxButton`: Windows 11 shows its snap layouts
  ## over it, and the press still comes here)
  if ui.unified and ui.popup == 0: return unifiedPartAt(x, y)
  if not ui.ownFrame or ui.captionH == 0 or ui.popup != 0: return wpClient
  let z = max(1, zoomLevel())
  let lx = x div z
  let p = framePartAt(if ui.rtl: ui.w - 1 - lx else: lx, y div z)
  if p == fpMaximize: wpMaxButton else: systemPart(p)

windowPartAt = classicPartAt

proc frameCursor(p: FramePart): CursorKind =
  case onScreen(p)
  of fpLeft, fpRight: curSizeWE
  of fpTop, fpBottom: curSizeNS
  of fpTopLeft, fpBottomRight: curSizeNWSE
  of fpTopRight, fpBottomLeft: curSizeNESW
  else: curDefault

proc sizeGripMark*(r: Rect) =
  ## A size grip in `r` (the bottom right corner of a window): three
  ## ridges across the corner, light over dark, as on the status bars of
  ## the Windows that came after 3.1. Right to left, it is drawn mirrored,
  ## in the bottom left corner.
  if r.w <= 0 or r.h <= 0: return
  let u = max(1, r.w div 16)               # (16: a scroll bar's width at 100 %)
  let x1 = r.x + r.w - 1 - u
  let y1 = r.y + r.h - 1 - u
  for k in 0 .. 2:
    let d = (3 + 4 * k) * u
    for i in 0 ..< u:
      line(x1 - d - i, y1, x1, y1 - d - i, th.light)
    for i in 1 .. 2 * u:
      line(x1 - d - u - i + 1, y1, x1, y1 - d - u - i + 1, th.shadow)

proc sizingBorder*(r: Rect; border, corner: int) =
  ## The 3.1 window's sizing border round `r`: the gray band between two
  ## black lines, cut by dark lines `corner` pixels from each corner -- the
  ## parts that size the window both ways. A window that keeps its size
  ## (`setResizable`) has the band without the cuts, as 3.1's dialogs had.
  windowFrame(r, border)
  if border < 3 or not resizable() or glassLook(): return      # (0.99.54: no cuts in the newer looks)
  let band = border - 2
  for x in [r.x + corner, r.x + r.w - corner]:
    vline(x, r.y + 1, band, th.frame)
    vline(x, r.y + r.h - 1 - band, band, th.frame)
  for y in [r.y + corner, r.y + r.h - 1 - corner]:
    hline(r.x + 1, y, band, th.frame)
    hline(r.x + r.w - 1 - band, y, band, th.frame)

proc openControlMenu() =
  ui.popup = ClassicMenuId
  ui.menuOpen = false
  ui.popupHi = -1
  ui.redraw = true

var captionPic: tuple[bmp: Bitmap; size, source: int]

proc captionPicture(want: int): Bitmap =
  ## (the app's icon for a title bar `want` device pixels high: the window
  ## icon's picture of that size, or the next larger)
  if windowIcon.len < 3 and windowIconLater.read != nil:
    windowIcon = windowIconLater.read(windowIconLater.png, [16, 24, 32, 48, 64, 128])
    windowIconLater = default(typeof(windowIconLater))
  if windowIcon.len < 3: return nil
  if captionPic.bmp != nil and captionPic.size == want and captionPic.source == windowIcon.len:
    return captionPic.bmp
  var at = 0
  var best = -1
  var bestN = 0
  while at + 2 <= windowIcon.len:
    let n = int(windowIcon[at])
    if n <= 0 or at + 2 + n * n > windowIcon.len: break
    if best < 0 or (bestN < want and n > bestN) or (n >= want and n < bestN):
      best = at
      bestN = n
    at += 2 + n * n
  if best < 0: return nil
  let b = newBitmap(bestN, bestN)
  for i in 0 ..< bestN * bestN: b.px[i] = windowIcon[best + 2 + i]
  b.changed()
  captionPic = (b, want, windowIcon.len)
  b

proc captionTitle(left, right, y, h: int; fg: Color; atLeft = false) =
  ## (a title bar's icon and title between `left` and `right`: centred, or
  ## at the left -- `captionAlign`, `captionIcon`, `captionStyle`)
  let st = captionTitleStyle()
  var x0 = left
  var pic: Bitmap
  var ps = 0
  if captionIcon:
    ps = max(8, h - dp(6))
    pic = captionPicture(ps * pxScale)
    if pic == nil: ps = 0
  let room = right - x0 - dp(8) - (if ps > 0: ps + dp(6) else: 0)
  let t = ellipsize(ui.title, room, st)
  let tw = textWidth(t, st)
  let whole = tw + (if ps > 0: ps + dp(6) else: 0)
  var x = if captionAlign == caLeft or atLeft: x0 + dp(6)
          else: x0 + max(dp(4), (right - x0 - whole) div 2)
  if ps > 0:
    drawBitmap(rect(x, y + (h - ps) div 2, ps, ps), pic)
    x += ps + dp(6)
  text(x, y + (h - lineHeight(st)) div 2, t, fg, st)

# ---- the app's own bar in the title bar's place (0.99.47) -----------------------------------------
#
# `wfUnified`: the window has no title bar of the system's; the first bar of the app's at its top --
# a menu bar, a tool bar, `navBar`, `appBar`, one that calls `titleBarRoom` -- is it, with the
# window's buttons on it (a Mac's own, else drawn here), and where there is none, a plain one here.

export TitleButton, TitleButtons, standardTitleButtons, titleButtonsOf

var titleButtons* = standardTitleButtons
  ## (0.99.47) The buttons of a unified title bar where the kit draws them (Windows, Linux; a Mac's
  ## are its own): the desktop's order at the app's start -- GNOME's, Cinnamon's and MATE's setting --,
  ## the standard one elsewhere. An app sets its own after `openApp`, or none.

const UnifiedMenuId = Id(0x31f2a7d5'u32)      # the window's menu

var
  unifiedRan = -1             # the frame `unifiedCaption` last ran in
  unifiedHeld = tbNone        # the button the mouse went down on
  unifiedMenuAt: Point
  unifiedMenuAsked = false    # (a right click as the last frame ended: the menu opens with this one)

proc titleButtonW(): int =
  ## (how wide a window's button is: Windows' 46, a round one's cell, 3.1's square)
  result = if uiLook == lookClassic: min(ui.titleH, MenuH + dp(4))
           elif platformName() == "windows": dp(46)
           else: dp(36)
  if fingers(): result = max(result, dp(44))

iterator titleButtonPlaces(): tuple[b: TitleButton; r: Rect] =
  let w = titleButtonW()
  # (Windows' go down 48 at most from the top; the others stand in the bar's middle)
  let h = if uiLook == lookClassic: w elif platformName() == "windows": min(ui.titleH, dp(48)) else: ui.titleH
  let y = if uiLook == lookClassic: (ui.titleH - h) div 2 else: 0
  var x = 0
  for b in titleButtons.atStart:
    if b != tbNone and (b != tbMaximize or resizable()):
      yield (b, rect(x, y, w, h))
      x += w
  x = ui.w
  for i in countdown(2, 0):
    let b = titleButtons.atEnd[i]
    if b != tbNone and (b != tbMaximize or resizable()):
      x -= w
      yield (b, rect(x, y, w, h))

proc titleButtonRoom(): tuple[left, right: int] =
  for (b, r) in titleButtonPlaces():
    if r.x < ui.w div 2: result.left = max(result.left, r.x + r.w)
    else: result.right = max(result.right, ui.w - r.x)
  # (a round button's cell ends in air already, Windows' and 3.1's do not)
  if result.left > 0: result.left += dp(4)
  if result.right > 0: result.right += dp(4)

unifiedButtonsRoom = titleButtonRoom

proc titleButtonAt(x, y: int): TitleButton =
  if appDrawsButtons() and not windowFullScreen():
    for (b, r) in titleButtonPlaces():
      if r.contains(point(x, y)): return b
  tbNone

proc unifiedEdgeAt(x, y: int): FramePart =
  ## (where the window is sized by, over the app's content: a few pixels inside its edges, for it
  ## has no frame round it -- none where the system keeps its own, maximized or full screen)
  if systemKeepsBorders() or windowMaximized() or windowFullScreen(): fpNone
  else: edgePart(x, y, dp(4), dp(14))

proc unifiedPartAt(x, y: int): WindowPart =
  ## (`windowPartAt` of a unified window: the maximize button, for Windows 11's snap layouts, and
  ## the top edge, the one the system does not have)
  if windowFullScreen(): return wpClient
  let z = max(1, zoomLevel())
  let lx = x div z
  let ly = y div z
  case titleButtonAt(if ui.rtl: ui.w - 1 - lx else: lx, ly)
  of tbMaximize: wpMaxButton
  of tbMinimize, tbClose: wpClient
  of tbNone:
    if ly < dp(4) and resizable() and not windowMaximized():
      if lx < dp(8): wpTopLeft elif lx >= ui.w - dp(8): wpTopRight else: wpTop
    else: wpClient

proc openWindowMenu(x, y: int) =
  unifiedMenuAt = point(x, y)
  ui.popup = UnifiedMenuId
  ui.menuOpen = false
  ui.popupHi = -1
  ui.redraw = true

proc drawTitleButton(b: TitleButton; r: Rect; maxed: bool; ink: Color) =
  let over = ui.popup == 0 and canHover() and r.contains(point(ui.mx, ui.my)) and
             (unifiedHeld in {tbNone, b})
  let down = unifiedHeld == b and r.contains(point(ui.mx, ui.my)) and ui.mouseDown
  let mark = case b
             of tbMinimize: cmMinimize
             of tbMaximize: (if maxed: cmRestore else: cmMaximize)
             else: cmClose
  if uiLook == lookClassic:
    box(r, th.frame)
    captionButton(inset(r, 1), down)
    captionMark(inset(r, 1), mark, down)
    return
  let ink = if windowActive() or over: ink else: withAlpha(ink, int(ink.a) * 55 div 100)
  var fg = ink
  var c = r
  if platformName() == "windows":
    if over or down:
      if b == tbClose:
        fill(r, if down: color(196, 43, 28, 230) else: color(196, 43, 28))
        fg = white
      else: fill(r, withAlpha(ink, if down: 16 else: 26))
  else:
    # (a round one, its face a veil, as the desktops of today have them)
    let d = min(dp(24), r.h - dp(4))
    c = rect(r.x + (r.w - d) div 2, r.y + (r.h - d) div 2, d, d)
    roundRect(c, float(d) / 2, withAlpha(ink, if down: 64 elif over: 44 else: 24))
  # its mark: lines of one weight on whole pixels, 10 across (a round one's 8)
  let s = if platformName() == "windows": dp(10) else: dp(8)
  let x = c.x + (c.w - s) div 2
  let y = c.y + (c.h - s) div 2
  let t = max(1, dp(1))
  template frame4(q: Rect) =
    fill(rect(q.x, q.y, q.w, t), fg)
    fill(rect(q.x, q.y + q.h - t, q.w, t), fg)
    fill(rect(q.x, q.y + t, t, q.h - 2 * t), fg)
    fill(rect(q.x + q.w - t, q.y + t, t, q.h - 2 * t), fg)
  case mark
  of cmMinimize: fill(rect(x, y + (if platformName() == "windows": s div 2 else: s - 2 * t), s, t), fg)
  of cmMaximize: frame4(rect(x, y, s, s))
  of cmRestore:
    let o = max(2, dp(2))
    frame4(rect(x, y + o, s - o, s - o))
    fill(rect(x + o, y, s - o, t), fg)
    fill(rect(x + s - t, y + t, t, s - o - t), fg)
  else:
    let (fx, fy, fs) = (float(x), float(y), float(s))
    thickLine(fx, fy, fx + fs, fy + fs, max(1.1, dpf(1.1)), fg)
    thickLine(fx + fs, fy, fx, fy + fs, max(1.1, dpf(1.1)), fg)

proc unifiedCaption() =
  ## (as a unified window's frame begins, before the app's own controls: a press on the window's
  ## buttons and on its edges is taken; its menu; the title bar the kit draws when the app has no
  ## bar at the top)
  unifiedRan = ui.frameNo
  if windowFullScreen(): return
  if unifiedMenuAsked:
    unifiedMenuAsked = false
    openWindowMenu(unifiedMenuAt.x, unifiedMenuAt.y)
  let maxed = windowMaximized()
  let free = ui.popup == 0
  let over = titleButtonAt(ui.mx, ui.my)
  let edge = if over == tbNone: unifiedEdgeAt(ui.mx, ui.my) else: fpNone
  if ui.pressed and not ui.pressUsed and free and (over != tbNone or edge != fpNone):
    ui.pressUsed = true
    if over != tbNone:
      unifiedHeld = over
      ui.redraw = true
    else: startWindowResize(systemPart(edge))
  if unifiedHeld != tbNone and (ui.released or not ui.mouseDown):
    if ui.released and over == unifiedHeld:
      case over
      of tbMinimize: minimizeApp()
      of tbClose: requestClose()
      else: maximizeWindow(not maxed)
    unifiedHeld = tbNone
    ui.redraw = true
  if not systemKeepsBorders() and not ui.keyUsed and AltPressed in ui.mods:
    # (where the system's frame is gone with its keys: Alt+Space its menu, Alt+F4 closes)
    if ui.key == KeySpace:
      ui.keyUsed = true
      if ui.popup == UnifiedMenuId: ui.popup = 0 else: openWindowMenu(dp(4), ui.titleH)
    elif ui.key == KeyF4 and not defined(windows):
      ui.keyUsed = true
      requestClose()
  if free and ui.active == 0 and not ui.mouseDown:
    let c = frameCursor(edge)
    if c != curDefault: ui.cursor = c
    if canHover():
      case over
      of tbMinimize: ui.tip = "Minimize"
      of tbMaximize: ui.tip = if maxed: "Restore" else: "Maximize"
      of tbClose: ui.tip = "Close"
      of tbNone: discard
  # (nothing under them answers the mouse)
  if appDrawsButtons():
    for (b, r) in titleButtonPlaces(): ui.blockers.add r
  if ui.captionH > 0:
    # (no bar of the app's at its top: a title bar in the look)
    pushLayer(LayerBase)
    let cap = rect(0, ui.safe.top, ui.w, ui.captionH)
    let lit = ui.active31 and windowActive()
    if uiLook == lookClassic:
      titleBar(cap, lit)
      hline(0, cap.y + cap.h - 1, ui.w, th.frame)
    else:
      titleBar(cap, true)
      if modernGlass(): hline(0, cap.y + cap.h - 1, ui.w, glassHair())
    let fg = titleColors(lit or uiLook != lookClassic).fg
    var (x0, x1) = (ui.titleL, ui.w - ui.titleR)
    if captionAlign == caCenter and platformName() != "windows":
      # (in the window's middle where the title fits there, else between the buttons)
      let side = max(ui.titleL, ui.titleR)
      if ui.w - 2 * side - dp(16) >= textWidth(ui.title, captionTitleStyle()):
        (x0, x1) = (side, ui.w - side)
    captionTitle(x0, x1, cap.y, cap.h, fg, atLeft = platformName() == "windows")
    if accessOn: accessNode(arHeading, ui.title, r = cap)
    popLayer()
  # the window's menu: a right click on an empty part of the bar, Alt+Space
  if ui.popup == UnifiedMenuId and beginPopupMenu(UnifiedMenuId, unifiedMenuAt.x, unifiedMenuAt.y):
    let sizes = resizable()
    if menuItem("&Restore", enabled = maxed): maximizeWindow(false)
    if menuItem("&Move", enabled = not maxed): startWindowMove(keyboard = true)
    if menuItem("&Size", enabled = sizes and not maxed): startWindowResize(wpBottomRight, keyboard = true)
    if menuItem("Mi&nimize"): minimizeApp()
    if menuItem("Ma&ximize", enabled = sizes and not maxed): maximizeWindow(true)
    menuSeparator()
    # (the user's choice, kept for the app: `userFrameChoice`)
    if userFrameChoice and canClassicFrame() and menuItem("System &Title Bar"): chooseWindowFrame(wfSystem)
    if menuItem("&Close", "Alt+F4"): requestClose()
    endMenu()

proc overDialog(p: Point): bool =
  ## (a dialog, a sheet or a float covers the bar there)
  if ui.dialogTop != 0 and ui.inputLayer != LayerBase: return true
  for r in ui.blockers:
    if r.contains(p) and not (r.y <= 0 and r.h <= ui.titleH + dp(8)): return true    # (the bar itself)

proc unifiedEnd() =
  ## (as its frame ends: a press the app's bar left alone moves the window, a double click
  ## maximizes it, a right click opens the window's menu; its buttons, over the bar; the hairline
  ## round a window that has no frame of the system's)
  if not ui.unified: return
  # (an app whose own loop does not call `captionBar`)
  if unifiedRan != ui.frameNo: unifiedCaption()
  unifiedFrameEnds()
  if windowFullScreen(): return
  let maxed = windowMaximized()
  let p = point(ui.mx, ui.my)
  if ui.popup == 0 and rect(0, 0, ui.w, ui.titleH).contains(p) and titleButtonAt(ui.mx, ui.my) == tbNone and
     (ui.pressed and not ui.pressUsed or ui.rpressed) and not overDialog(p):
    if ui.rpressed:
      unifiedMenuAt = p
      unifiedMenuAsked = true
      ui.redraw = true
    else:
      ui.pressUsed = true
      if ui.clicks >= 2 and resizable(): maximizeWindow(not maxed)
      elif ui.clicks < 2: startWindowMove()
  pushLayer(LayerDialog)
  if appDrawsButtons():
    let said = titleBarInk()
    let ink = if said.a != 0: said else: titleColors(true).fg
    for (b, r) in titleButtonPlaces():
      drawTitleButton(b, r, maxed, ink)
      if accessOn:
        accessNode(arButton, (case b
                              of tbMinimize: "Minimize"
                              of tbClose: "Close"
                              else: (if maxed: "Restore" else: "Maximize")),
                   id = Id(uint32(UnifiedMenuId) + uint32(ord(b))), r = r)
  if not systemKeepsBorders() and not maxed: box(rect(0, 0, ui.w, ui.h), withAlpha(th.text, 70))
  popLayer()

proc classicCaption() =
  ## (the 3.1 frame's title bar: drawn first in the frame, so its presses
  ## are its own; the border is drawn last, over the bars, by
  ## `classicFrameEnd`)
  classicDrawn = ui.frameNo
  pushLayer(LayerBase)
  defer: popLayer()
  let f = frameLayout()
  let maxed = windowMaximized()
  # the frame takes the mouse (in front of the dialogs too) unless a menu is
  # open, which a press anywhere closes
  let free = ui.popup == 0
  let part = framePartAt(ui.mx, ui.my)
  if ui.pressed and not ui.pressUsed and part != fpNone:
    if part == fpControlBox and ui.popup == ClassicMenuId:
      # (its own menu open: a second click closes the window, one closes the menu)
      ui.pressUsed = true
      ui.popup = 0
      ui.redraw = true
      if ui.clicks >= 2: requestClose()
    elif free:
      ui.pressUsed = true
      case part
      of fpControlBox:
        if ui.clicks >= 2: requestClose() else: openControlMenu()
      of fpMinimize, fpMaximize, fpClose:
        classicHeld = part
        ui.redraw = true
      of fpCaption:
        if ui.clicks >= 2 and resizable(): maximizeWindow(not maxed)
        elif ui.clicks < 2: startWindowMove()
      else:
        startWindowResize(systemPart(part))
  if classicHeld != fpNone and (ui.released or not ui.mouseDown):
    if ui.released and part == classicHeld:
      case classicHeld
      of fpMinimize: minimizeApp()
      of fpClose: requestClose()
      else: maximizeWindow(not maxed)
    classicHeld = fpNone
    ui.redraw = true
  # the keyboard: Alt+Space opens the control menu; Alt+F4 closes (Windows
  # closes on its own)
  if not ui.keyUsed and AltPressed in ui.mods:
    if ui.key == KeySpace:
      ui.keyUsed = true
      if ui.popup == ClassicMenuId: ui.popup = 0 else: openControlMenu()
    elif ui.key == KeyF4 and not defined(windows):
      ui.keyUsed = true
      requestClose()
  if free and ui.active == 0 and not ui.mouseDown:
    let c = frameCursor(part)
    if c != curDefault: ui.cursor = c
    if canHover():
      case part
      of fpMinimize: ui.tip = "Minimize"
      of fpMaximize: ui.tip = if maxed: "Restore" else: "Maximize"
      of fpClose: ui.tip = "Close"
      else: discard
  # draw: the title bar in the active colors (white while another window is
  # in front), the line under it, its buttons, the title
  let (tbg, tfg) = titleColors(ui.active31 and windowActive())
  let cap = f.caption
  titleBar(cap, ui.active31 and windowActive())
  hline(cap.x, cap.y + cap.h, cap.w, th.frame)
  let cb = f.controlBox
  captionButton(cb, false)
  let ruled = not glassLook()        # (0.99.54: lines between them in 3.1's look alone)
  if ruled: vline(cb.x + cb.w, cap.y, cap.h, th.frame)
  controlMenuMark(cb)
  for (r, p) in [(f.minimize, fpMinimize), (f.maximize, fpMaximize), (f.close, fpClose)]:
    if r.w <= 0: continue            # (no maximize button: a window that keeps its size)
    if ruled: vline(r.x, r.y, r.h, th.frame)
    let face = rect(r.x + 1, r.y, r.w - 1, r.h)
    let down = classicHeld == p and part == p and ui.mouseDown
    captionButton(face, down)
    captionMark(face, (case p
                       of fpMinimize: cmMinimize
                       of fpClose: cmClose
                       else: (if maxed: cmRestore else: cmMaximize)), down)
  captionTitle(cb.x + cb.w + 1, f.minimize.x, cap.y, cap.h, tfg)
  # (nothing under the frame answers the mouse)
  ui.blockers.add rect(0, 0, ui.w, f.border + ui.captionH)
  if f.border > 0:
    ui.blockers.add rect(0, 0, f.border, ui.h)
    ui.blockers.add rect(ui.w - f.border, 0, f.border, ui.h)
    ui.blockers.add rect(0, ui.h - f.border, ui.w, f.border)
  let grip = sizeGrip()
  if grip.w > 0: ui.blockers.add grip
  # the control menu
  # (hanging from the box, as a menu bar's menu from its title)
  if ui.popup == ClassicMenuId and
     beginPopupMenu(ClassicMenuId, cb.x, cap.y + ui.captionH, fixedTop = true):
    let sizes = resizable()
    if menuItem("&Restore", enabled = maxed): maximizeWindow(false)
    if menuItem("&Move", enabled = not maxed): startWindowMove(keyboard = true)
    if menuItem("&Size", enabled = sizes and not maxed):
      startWindowResize(wpBottomRight, keyboard = true)
    if menuItem("Mi&nimize"): minimizeApp()
    if menuItem("Ma&ximize", enabled = sizes and not maxed): maximizeWindow(true)
    menuSeparator()
    if menuItem("&Close", "Alt+F4"): requestClose()
    menuSeparator()
    # (the user's choice of frame, kept for the app: `userFrameChoice`)
    if userFrameChoice and
       menuItem(if platformName() == "windows": "&Windows' Own Frame" else: "&Desktop's Own Frame"):
      chooseClassicFrame(false)
    # (the title bars' buttons, as "Title bar buttons" in `appearanceSettings`)
    if menuItem(if captionButtons == cbWin95: "Windows 3.1 &Buttons" else: "Windows 95 &Buttons"):
      captionButtons = if captionButtons == cbWin95: cbWin31 else: cbWin95
      noteLookChanged()
      ui.redraw = true
    menuSeparator()
    if menuItem("&Larger", "Ctrl++", enabled = uiScale() < 300):
      setUiScale(scaleStep(1))
    if menuItem("Sm&aller", "Ctrl+-", enabled = uiScale() > 50):
      setUiScale(scaleStep(-1))
    if menuItem("N&ormal size", "Ctrl+0", enabled = uiScale() != 100):
      setUiScale(100)
    endMenu()

proc classicFrameEnd() =
  ## (end of the frame: the sizing border over the bars and the content
  ## that reach the window's edges; the sizing arrows over it)
  if not ui.ownFrame or ui.captionH == 0: return
  # (an app whose own loop does not call `captionBar`: its title bar now)
  if classicDrawn != ui.frameNo: classicCaption()
  let f = frameLayout()
  if f.border > 0:
    pushLayer(LayerBase)
    sizingBorder(rect(0, 0, ui.w, ui.h), f.border, f.corner)
    # (the size grip, over what is in the corner: the content's, a scroll
    # bar's corner, the status bar's end)
    let grip = sizeGrip()
    if grip.w > 0:
      fill(grip, th.face)
      sizeGripMark(grip)
    popLayer()
  if ui.popup == 0 and ui.active == 0 and not ui.mouseDown:
    let c = frameCursor(framePartAt(ui.mx, ui.my))
    if c != curDefault: ui.cursor = c

endFrameHooks.add classicFrameEnd
endFrameHooks.add unifiedEnd

# ---- the title bar on phones ---------------------------------------------------

var captionCalled = false             # (this frame: the app drew its title bar)

proc captionRoomEnd() =
  ## (a frame ends: the room for a phone's title bar kept only while the app draws one -- an app
  ## with its own frame loop that never calls `captionBar` gets no empty band)
  if not ui.ownFrame and ui.ownCaption and captionCalled == ui.captionLeft:
    ui.captionLeft = not captionCalled
    ui.redraw = true
  captionCalled = false

endFrameHooks.add captionRoomEnd

proc systemNavBand() =
  ## (0.99.45: the band under the system's navigation bar, `MobileStyle.systemNavBar` -- over all,
  ## as the system's bar is; its buttons follow its color, read from the frame)
  if mobileStyle.systemNavBar.a != 0 and ui.safe.bottom > 0:
    pushLayer(LayerTip)
    fill(rect(0, ui.h - ui.safe.bottom, ui.w, ui.safe.bottom), mobileStyle.systemNavBar)
    popLayer()

endFrameHooks.add systemNavBand

var phoneCaption = true               # (0.99.38: `setTitleBar`)

proc setTitleBar*(on: bool) =
  ## (0.99.38) A phone's and a tablet's title bar of the kit's -- the bar `captionBar` draws there,
  ## its buttons -- shown (true, the default) or not: the app's own top from under the status bar,
  ## the status bar's band its colour, the padding round the content kept (`setBareWindow` takes
  ## that too). `app(..., caption = false)` says it at the start (Jamra's: a Harmony app on a
  ## tablet had the bar). Desktops: the 3.1 frame's title bar is the frame's, not this.
  if phoneCaption != on:
    phoneCaption = on
    ui.redraw = true

proc titleBarShown*(): bool = phoneCaption
  ## (0.99.38) A phone's title bar of the kit's is shown (`setTitleBar`).

proc captionBar*() =
  ## The window's 3.1 title bar where the app draws it. Phones and tablets:
  ## the system does not draw one there -- navy from the top of the screen
  ## (under the status bar, whose icons turn white over it), the
  ## control-menu box (zoom, minimize, close; also Alt+Space), the title,
  ## and the minimize button where the system has one (Android); a window
  ## besides the app's also gets the close button (`captionButtons`).
  ## Desktops with the 3.1 frame on (`setClassicFrame`): the title bar
  ## inside the sizing border, its control-menu box, its minimize, maximize
  ## and close buttons. `app` calls it every frame; with the system's frame
  ## it draws nothing. An app with its own frame loop that never calls it gets no room for a
  ## title bar (`ui.captionLeft`).
  if ui.ownFrame:
    captionCalled = true
    if ui.captionH > 0: classicCaption()
    return
  if ui.unified:
    unifiedCaption()
    return
  if not phoneCaption:
    # (0.99.38: no title bar of the kit's -- as an app that never calls it: no room for one from
    # the frame's end -- the status bar's band still its colour in the newer looks)
    if ui.safe.top > 0 and glassLook():
      pushLayer(LayerBase)
      defer: popLayer()
      fill(rect(0, 0, ui.w, ui.safe.top), statusBarColor())
    return
  captionCalled = true
  if ui.captionH == 0:
    if ui.ownCaption and ui.safe.top > 0 and glassLook():
      # (the app's own bars: the status bar over it -- black in Gloss, as phones had it then;
      # Glass's the window's)
      pushLayer(LayerBase)
      defer: popLayer()
      fill(rect(0, 0, ui.w, ui.safe.top), statusBarColor())
    return
  pushLayer(LayerBase)
  defer: popLayer()
  let top = ui.safe.top
  let ch = ui.captionH
  # (the newer looks: their title bar's color, Gloss's steel blue lit from above; under the
  # system's status bar the same, darker)
  if glassLook(): titleBar(rect(0, top, ui.w, ch), true)
  else: fill(rect(0, top, ui.w, ch), titleColors(true).bg)
  if top > 0: fill(rect(0, 0, ui.w, top), statusBarColor())
  let cap = rect(ui.safe.left, top, ui.w - ui.safe.left - ui.safe.right, ch)
  let s = ch - 6
  let boxR = rect(cap.x + 3, cap.y + 3, s, s)
  let id = idOf("captionbar")
  let menuId = id + 1
  # the control-menu box: a gray square with the "space bar"
  let hit = interact(id + 2, boxR, focusable = false)
  if accessOn:
    accessNode(arButton, "Window menu", id = id + 2, r = boxR,
               states = {asExpandable} + (if ui.popup == menuId: {asExpanded} else: {}))
  # (0.99.54: 3.1's black outline in 3.1's look alone -- the newer looks' round buttons stood in squares)
  template edged(r: Rect) =
    if not glassLook(): box(r, th.frame)
  edged(boxR)
  captionButton(inset(boxR, 1), hit.down)
  controlMenuMark(inset(boxR, 1), hit.down)
  if hit.clicked or (ui.key == KeySpace and AltPressed in ui.mods and
                     canInput() and not ui.keyUsed):
    ui.keyUsed = true
    ui.popup = menuId
    ui.menuOpen = false
    ui.popupHi = -1
    ui.redraw = true
  var right = cap.x + cap.w
  # a window besides the app's (where the system draws no frame round it):
  # Windows 95's close button -- not the app's own window, which a phone
  # closes with Back and a kiosk's screen must not close with a tap
  if inWindow() and captionButtons == cbWin95:
    let xr = rect(right - s - 3, cap.y + 3, s, s)
    let xh = interact(id + 4, xr, focusable = false)
    if accessOn: accessNode(arButton, "Close", id = id + 4, r = xr)
    edged(xr)
    captionButton(inset(xr, 1), xh.down)
    captionMark(inset(xr, 1), cmClose, xh.down)
    if xh.clicked: requestClose()
    right = xr.x
  # the minimize button, where the system can do it
  let canMin = platformName() == "android"
  if canMin:
    let mr = rect(right - s - 3, cap.y + 3, s, s)
    let mh = interact(id + 3, mr, focusable = false)
    if accessOn: accessNode(arButton, "Minimize", id = id + 3, r = mr)
    edged(mr)
    captionButton(inset(mr, 1), mh.down)
    captionMark(inset(mr, 1), cmMinimize, mh.down)
    if mh.clicked: minimizeApp()
    right = mr.x
  # (a desktop's window: dragged by its title bar)
  when not (defined(android) or defined(ios)):
    let barR = rect(boxR.x + boxR.w + 3, cap.y, right - (boxR.x + boxR.w + 3), ch)
    if canInput() and takePressIn(barR): discard startWindowMove()
  # the title, centered between them (or as `captionAlign` says) -- kept to the bar (0.99.35: its
  # line's box, taller than the bar, reached into the page under it: no scrolled view moved there)
  let titleInk = if glassLook(): titleColors(true).fg else: th.selectText
  pushClip(cap)
  if captionAlign == caLeft or captionIcon or captionStyle != TextStyle():
    captionTitle(boxR.x + boxR.w + 3, right - 3, cap.y, ch, titleInk)
  else:
    let room = right - (boxR.x + boxR.w) - 12
    let t = ellipsize(ui.title, room, style(bold = true))
    let tw = textWidth(t, true)
    let tx = max(boxR.x + boxR.w + 6, cap.x + (cap.w - tw) div 2)
    if glossLook(): text(tx, cap.y + (ch - FontH) div 2 - 1, t, withAlpha(black, 110), true)
    text(tx, cap.y + (ch - FontH) div 2, t, titleInk, true)
  popClip()
  # its menu
  if ui.popup == menuId and inWindow() and beginPopupMenu(menuId, boxR.x, cap.y + ch):
    # (a window besides the app's: its size is the app's)
    if menuItem("&Close", "Alt+F4"): requestClose()
    endMenu()
  elif ui.popup == menuId and beginPopupMenu(menuId, boxR.x, cap.y + ch):
    if menuItem("&Larger", "Ctrl++", enabled = uiScale() < 300):
      setUiScale(scaleStep(1))
    if menuItem("&Smaller", "Ctrl+-", enabled = uiScale() > 50):
      setUiScale(scaleStep(-1))
    if menuItem("&Normal size", "Ctrl+0", enabled = uiScale() != 100):
      setUiScale(100)
    menuSeparator()
    if canMin and menuItem("Mi&nimize"): minimizeApp()
    if menuItem("&Close", "Alt+F4"): requestClose()
    endMenu()
