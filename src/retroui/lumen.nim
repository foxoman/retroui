## The Lumen look's parts (0.99.46): controls as Windows 11's apps draw them -- WinUI 3 --, each
## from its published measures: a button 32 high with its lower edge darker, a text box with a
## strong line along its foot that turns to two pixels of the accent while it has the keys, a check
## box and a radio button 20 across, a switch 40 by 20 whose knob grows under the pointer and
## stretches while it is held, a slider's dot that swells and shrinks in its white knob, a progress
## bar three pixels high on a line of one, a short bar of the accent beside a chosen row, a ring of
## two strokes round what has the keys. The colors are WinUI's, light and dark, with the alphas it
## gives them, so a control sits right on a card, a pane or the page; its accent the scheme's.
##
## The numbers were read from WinUI's resources as github.com/winuihub/winonweb keeps them (MIT);
## the drawing is the kit's own. `widgets` calls these where each control is drawn; a control of an
## app's own drawn in the look may call them too.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[math, tables]
import gfx, core
import uirelays/coords

template th: untyped = ui.theme

proc lumenDark*(): bool {.inline.} =
  ## The Lumen look's colors are its dark ones now (the window is dark).
  int(th.window.r) * 3 + int(th.window.g) * 6 + int(th.window.b) < 1280

proc argb(v: uint32): Color {.inline.} =
  color(uint8(v shr 16), uint8(v shr 8), uint8(v), uint8(v shr 24))

proc pick(light, dark: uint32): Color {.inline.} = argb(if lumenDark(): dark else: light)

proc fade(c: Color; a: float): Color {.inline.} = color(c.r, c.g, c.b, uint8(float(c.a) * a + 0.5))

type LumenInk* = enum
  ## The look's colors by what they are for, WinUI's names shortened (`lumenColor`).
  liText, liSecondary, liTertiary, liDisabled,          ## words
  liControl, liControlHot, liControlDown, liControlOff, ## a control's face: at rest, under the
                                                        ## pointer, held, grayed
  liInput,                                              ## a text box's face while it has the keys
  liAlt, liAltHot, liAltDown,                           ## what is off: a check box, a switch
  liSubtleHot, liSubtleDown,                            ## a row or a quiet button under the
                                                        ## pointer or chosen; held
  liStroke, liStrokeEdge,                               ## a control's line; its darker (lighter,
                                                        ## in the dark) edge
  liStrong, liStrongOff,                                ## a line that must be seen
  liCard, liCardLine, liDivider, liFlyout, liFlyoutLine ## a card, a line, a menu's face and line

proc blend(a, b: Color; f: float): Color =
  ## (`b` over `a`, `f` of it: solid)
  template m(x, y: uint8): uint8 = uint8(clamp(int(float(x) + (float(y) - float(x)) * f + 0.5), 0, 255))
  color(m(a.r, b.r), m(a.g, b.g), m(a.b, b.b))

proc lumenColor*(k: LumenInk): Color =
  ## A color of the Lumen look, light or dark as the window is, with WinUI's alpha: drawn over
  ## what is there.
  case k
  of liText: pick(0xE4000000'u32, 0xFFFFFFFF'u32)
  of liSecondary: pick(0x9E000000'u32, 0xC5FFFFFF'u32)
  of liTertiary: pick(0x72000000'u32, 0x87FFFFFF'u32)
  of liDisabled: pick(0x5C000000'u32, 0x5DFFFFFF'u32)
  of liControl: pick(0xB3FFFFFF'u32, 0x0FFFFFFF'u32)
  of liControlHot: pick(0x80F9F9F9'u32, 0x15FFFFFF'u32)
  of liControlDown: pick(0x4DF9F9F9'u32, 0x08FFFFFF'u32)
  of liControlOff: pick(0x4DF9F9F9'u32, 0x0BFFFFFF'u32)
  of liInput: pick(0xFFFFFFFF'u32, 0xB31E1E1E'u32)
  of liAlt: pick(0x06000000'u32, 0x19000000'u32)
  of liAltHot: pick(0x0F000000'u32, 0x0BFFFFFF'u32)
  of liAltDown: pick(0x18000000'u32, 0x12FFFFFF'u32)
  of liSubtleHot: pick(0x09000000'u32, 0x0FFFFFFF'u32)
  of liSubtleDown: pick(0x06000000'u32, 0x0AFFFFFF'u32)
  of liStroke: pick(0x0F000000'u32, 0x12FFFFFF'u32)
  of liStrokeEdge: pick(0x29000000'u32, 0x18FFFFFF'u32)
  of liStrong: pick(0x72000000'u32, 0x8BFFFFFF'u32)
  of liStrongOff: pick(0x37000000'u32, 0x28FFFFFF'u32)
  of liCard: pick(0xB3FFFFFF'u32, 0x0DFFFFFF'u32)
  of liCardLine: pick(0x0F000000'u32, 0x19000000'u32)
  of liDivider: pick(0x0F000000'u32, 0x15FFFFFF'u32)
  of liFlyout: pick(0xD9FCFCFC'u32, 0xF52C2C2C'u32)
  of liFlyoutLine: pick(0x0F000000'u32, 0x33000000'u32)

proc lumenWords*(k: LumenInk; over = th.window): Color =
  ## `lumenColor` for words: solid, as it comes out over `over`.
  let c = lumenColor(k)
  blend(over, c, float(c.a) / 255)

proc lumenAccent*(hot = false; down = false; enabled = true): Color =
  ## The accent as the look fills with it: nine tenths of it under the pointer, eight held, a
  ## gray where it can't be used.
  if not enabled: return pick(0x37000000'u32, 0x28FFFFFF'u32)
  let a = if th.accent.a != 0: th.accent else: th.select
  if down: fade(a, 0.8) elif hot: fade(a, 0.9) else: a

proc lumenDressed*(): bool {.inline.} =
  ## Whether what is drawn now is dressed in the accent (`button(accent = true)`, `accentTheme`):
  ## the scheme's face is the accent then.
  th.face == (if th.accent.a != 0: th.accent else: th.select)

proc lumenOnAccent*(down = false; enabled = true): Color =
  ## Words and marks on `lumenAccent`.
  if not enabled: return pick(0xFFFFFFFF'u32, 0xFF9A9A9A'u32)
  let c = if th.accentText.a != 0: th.accentText else: th.selectText
  # (solid: held, over the accent as it is then)
  if down: blend(if th.accent.a != 0: th.accent else: th.select, c, if lumenDark(): 0.5 else: 0.7) else: c

# ---- its movement ---------------------------------------------------------------------------------

proc lumenCurve*(t: float): float =
  ## WinUI's curve for what comes and goes (its spline 0,0 0,1), `t` and the answer 0 to 1: quick
  ## at once, then settling. (Of that spline time is s^3 and place 3 s^2 - 2 s^3: solved, not
  ## searched for.)
  let x = clamp(t, 0.0, 1.0)
  if x <= 0: 0.0 else: clamp(3 * pow(x, 2 / 3) - 2 * x, 0.0, 1.0)

var moves: Table[uint32, tuple[a, b: float; at, seen: int]]

proc lumenTo*(key: uint32; goal: float; ms = 167): float =
  ## A part's size on its way to `goal`, as WinUI moves it -- 83, 167 or 250 ms --: a knob under
  ## the pointer, a slider's dot. `key` tells the parts apart; there at once with less movement.
  if not smoothScrolling: return goal
  var m = moves.getOrDefault(key, (goal, goal, 0, 0))
  template now(): float = m.a + (m.b - m.a) * lumenCurve(float(ui.now - m.at) / float(max(1, ms)))
  if ui.now - m.seen > 1000: m = (goal, goal, 0, 0)        # (not drawn a while: there already)
  elif m.b != goal: m = (now(), goal, ui.now, 0)
  m.seen = ui.now
  if moves.len > 256: moves.clear()
  moves[key] = m
  if m.a != m.b and ui.now - m.at < ms: wakeIn(16)
  now()

# ---- faces ---------------------------------------------------------------------------------------

proc lineW(): float {.inline.} = max(1.0, float(dp(1)))

proc edged(r: Rect; rad: float; line, edge: Color; atTop: bool) =
  ## (a control's line, one edge of it -- its foot, or its top in the dark -- in another color, the
  ## corners each half of one and half of the other, as WinUI's three pixels of gradient give it)
  let w = lineW()
  let n = max(1, int(w))
  let strip = if atTop: rect(r.x, r.y, r.w, n) else: rect(r.x, r.y + r.h - n, r.w, n)
  let rest = if atTop: rect(r.x, r.y + n, r.w, r.h - n) else: rect(r.x, r.y, r.w, r.h - n)
  pushClip(intersect(clipRect(), rest))
  roundFrame(r, rad, w, line)
  popClip()
  pushClip(intersect(clipRect(), strip))
  roundFrame(r, rad, w, edge)
  popClip()

proc within(r: Rect; rad: float): tuple[r: Rect; rad: float] {.inline.} =
  let n = int(lineW())
  (rect(r.x + n, r.y + n, max(0, r.w - 2 * n), max(0, r.h - 2 * n)), max(0.0, rad - float(n)))

proc lumenRadius*(r: Rect; overlay = false): float =
  ## The look's corners: 4 for what is in the page, 8 (`overlay`) for what lies over it -- a menu,
  ## a dialog, a card. (Half a line more than that at their outer edge: Windows 11 measures them in
  ## the middle of their line.)
  min(float(dp(if overlay: 8 else: 4)) + lineW() / 2, float(min(r.w, r.h)) / 2)

proc lumenButton*(r: Rect; pressed = false; hot = false; primary = false; enabled = true) =
  ## A button's face: white, a line round it darker along its foot (lighter along its top in the
  ## dark); `primary`, the accent. Held, its line even and its face fainter.
  if r.w <= 2 or r.h <= 2: return
  let rad = lumenRadius(r)
  if primary or lumenDressed():
    roundRect(r, rad, lumenAccent(hot, pressed, enabled))
    if enabled and not pressed: edged(r, rad, argb(0x14FFFFFF'u32), pick(0x66000000'u32, 0x23000000'u32), false)
    return
  let (f, fr) = within(r, rad)
  roundRect(f, fr, lumenColor(if not enabled: liControlOff elif pressed: liControlDown
                              elif hot: liControlHot else: liControl))
  if pressed or not enabled: roundFrame(r, rad, lineW(), lumenColor(liStroke))
  else: edged(r, rad, lumenColor(liStroke), lumenColor(liStrokeEdge), lumenDark())

proc lumenField*(r: Rect; focused = false; hot = false; enabled = true) =
  ## A text box's face: a strong line along its foot; with the keys in it, white (near black in the
  ## dark) and that line two pixels of the accent, cut by its corners.
  if r.w <= 2 or r.h <= 2: return
  let rad = lumenRadius(r)
  let (f, fr) = within(r, rad)
  roundRect(f, fr, lumenColor(if not enabled: liControlOff elif focused: liInput
                              elif hot: liControlHot else: liControl))
  if not enabled: roundFrame(r, rad, lineW(), lumenColor(liStroke))
  elif focused:
    let n = 2 * int(lineW())
    pushClip(intersect(clipRect(), rect(r.x, r.y, r.w, r.h - n)))
    roundFrame(r, rad, lineW(), lumenColor(liStroke))
    popClip()
    pushClip(intersect(clipRect(), rect(r.x, r.y + r.h - n, r.w, n)))
    roundRect(r, rad, lumenAccent())
    popClip()
  else: edged(r, rad, lumenColor(liStroke), lumenColor(liStrong), false)

proc lumenCard*(r: Rect; radius = -1.0) =
  ## A card's face, a list's, an area's: a little lighter than the page, a faint line round it.
  let rad = if radius < 0: lumenRadius(r) else: radius
  let (f, fr) = within(r, rad)
  roundRect(f, fr, lumenColor(liCard))
  roundFrame(r, rad, lineW(), lumenColor(liCardLine))

proc lumenRow*(r: Rect; chosen = false; hot = false; down = false; bar = true) =
  ## A row of a list, a tree or a side menu: a faint veil in from its ends under the pointer or
  ## chosen, and `chosen` a short bar of the accent at its start -- shorter while it is held.
  if chosen or hot or down:
    let p = rect(r.x + dp(4), r.y + dp(2), r.w - dp(8), r.h - dp(4))
    if p.w > 0 and p.h > 0:
      roundRect(p, lumenRadius(p), lumenColor(if chosen: (if hot and not down: liSubtleDown else: liSubtleHot)
                                              elif down: liSubtleDown else: liSubtleHot))
  if chosen and bar:
    let bh = min(max(dp(16), r.h - dp(24)), r.h - dp(8))
    let h = if down: bh - dp(6) else: bh
    let w = dp(3)
    # (0.99.49: at the row's start, the right in Arabic: the window's mirroring moves it there, and
    # it was moved here as well -- back to the end)
    roundRect(rect(r.x + dp(4), r.y + (r.h - h) div 2, w, h), float(w) / 2, lumenAccent())

proc lumenUnderline*(r: Rect; w = 0) =
  ## The short bar of the accent under a chosen tab or segment, `w` wide (0: 16 design pixels).
  let bw = min(if w > 0: w else: dp(16), r.w)
  let h = dp(3)
  roundRect(rect(r.x + (r.w - bw) div 2, r.y + r.h - h - int(lineW()), bw, h), float(h) / 2, lumenAccent())

proc lumenFocus*(r: Rect; radius = -1.0; inside = false) =
  ## The ring round what has the keys: two strokes, the outer two pixels of the words' color, the
  ## inner one of the page's between it and the control. `inside`: within `r` (a row's).
  let one = int(lineW())
  let c = if inside: rect(r.x + 3 * one, r.y + 3 * one, r.w - 6 * one, r.h - 6 * one) else: r
  if c.w <= 0 or c.h <= 0: return
  let rad = if radius < 0: lumenRadius(c) else: radius
  roundFrame(rect(c.x - one, c.y - one, c.w + 2 * one, c.h + 2 * one), rad + float(one), float(one),
             pick(0xB3FFFFFF'u32, 0xB3000000'u32))
  roundFrame(rect(c.x - 3 * one, c.y - 3 * one, c.w + 6 * one, c.h + 6 * one), rad + float(3 * one),
             float(2 * one), lumenColor(liText))

# ---- what is on or off ---------------------------------------------------------------------------

proc tick(b: Rect; amt: float; ink: Color) =
  let (x, y, w) = (float(b.x), float(b.y), float(b.w))
  let t = max(1.2, w / 15)
  let a = clamp(amt * 2.4, 0.0, 1.0)
  let c = clamp((amt * 2.4 - 1) / 1.4, 0.0, 1.0)
  if a > 0: thickLine(x + w * 0.27, y + w * 0.51, x + w * (0.27 + 0.16 * a), y + w * (0.51 + 0.16 * a), t, ink)
  if c > 0: thickLine(x + w * 0.43, y + w * 0.67, x + w * (0.43 + 0.31 * c), y + w * (0.67 - 0.31 * c), t, ink)

proc lumenCheck*(b: Rect; on, mixed: bool; hot = false; down = false; enabled = true; mark = -1.0) =
  ## A check box's square: a strong line round a faint gray; on, the accent with a thin tick drawn
  ## in it (`mark`, 0 to 1, how far), or a dash (`mixed`).
  let rad = lumenRadius(b)
  if not on and not mixed:
    let (f, fr) = within(b, rad)
    roundRect(f, fr, lumenColor(if not enabled: liAlt elif down: liAltDown elif hot: liAltHot else: liAlt))
    roundFrame(b, rad, lineW(), lumenColor(if down or not enabled: liStrongOff else: liStrong))
    return
  roundRect(b, rad, lumenAccent(hot, down, enabled))
  let ink = lumenOnAccent(down, enabled)
  if mixed:
    let y = float(b.y) + float(b.h) / 2
    thickLine(float(b.x) + float(b.w) * 0.29, y, float(b.x) + float(b.w) * 0.71, y, max(1.2, float(b.w) / 15), ink)
  else: unmirrored(b): tick(b, if mark < 0 or not enabled: 1.0 else: clamp(mark, 0.0, 1.0), ink)

proc lumenRadio*(x, y, d: int; on: bool; hot = false; down = false; enabled = true) =
  ## A radio button's circle: off, a strong line round a faint gray; on, the accent with a white
  ## dot in it, bigger under the pointer, smaller held.
  let c = rect(x, y, d, d)
  let (cx, cy, r) = (float(x) + d / 2, float(y) + d / 2, d / 2)
  let k = float(d) / 20
  if on: disc(cx, cy, r, lumenAccent(hot, down, enabled))
  else:
    disc(cx, cy, r - lineW(), lumenColor(if not enabled: liAlt elif down: liAltDown elif hot: liAltHot else: liAlt))
    roundFrame(c, r, lineW(), lumenColor(if down or not enabled: liStrongOff else: liStrong))
  let goal = if on: (if down: 5.0 elif hot or not enabled: 6.8 else: 5.7) elif down and enabled: 5.0 else: 0.0
  let rr = lumenTo(uint32(x * 73 + y * 7919 + 11), goal, if hot or down: 250 else: 167) * k
  if rr > 0.4: disc(cx, cy, rr, lumenOnAccent(false, enabled))

proc lumenSwitch*(track: Rect; on: bool; at: float; hot = false; down = false; enabled = true;
                  face = Color(); knob = Color()) =
  ## A switch: off, a strong line round a faint gray and a gray knob; on, the accent and a knob of
  ## its ink. The knob 12 across, 14 under the pointer, 17 by 14 while it is held -- stretched
  ## toward the other side. `at`, 0 to 1: how far across it is. `face` (off) and `knob` (0.99.51):
  ## in those colors.
  let rad = float(track.h) / 2
  let k = float(track.h) / 20
  if on: roundRect(track, rad, lumenAccent(hot, down, enabled))
  elif face.a != 0: roundRect(track, rad, face.fade(if enabled: 1.0 else: 0.6))
  else:
    let (f, fr) = within(track, rad)
    roundRect(f, fr, lumenColor(if not enabled: liAlt elif down: liAltDown elif hot: liAltHot else: liAlt))
    roundFrame(track, rad, lineW(), lumenColor(if enabled: liStrong else: liStrongOff))
  let key = uint32(track.x * 73 + track.y * 7919)
  let kw = lumenTo(key + 1, if down and enabled: 17.0 elif hot and enabled: 14.0 else: 12.0, 83) * k
  let kh = lumenTo(key + 2, if (down or hot) and enabled: 14.0 else: 12.0, 83) * k
  let push = (kw - kh) / 2                      # (held, it grows inward: its outer end stays)
  let mid = float(track.x) + (9.5 + 0.5) * k + (float(track.w) - 20 * k) * clamp(at, 0.0, 1.0) +
            push * (1 - 2 * clamp(at, 0.0, 1.0))
  let ink = if knob.a != 0 and enabled: knob elif on: lumenOnAccent(false, enabled) else: lumenColor(if enabled: liSecondary else: liDisabled)
  let cy = float(track.y) + float(track.h) / 2
  if push < 0.3: disc(mid, cy, kh / 2, ink)
  else:
    let w = int(kw + 0.5)
    let h = int(kh + 0.5)
    roundRect(rect(int(mid - kw / 2 + 0.5), int(cy - kh / 2 + 0.5), w, h), float(h) / 2, ink)

proc lumenThumb*(cx, cy: float; key: uint32; hot = false; down = false; enabled = true; face = Color()) =
  ## A slider's knob: white (a dark gray in the dark; `face`: in that color, 0.99.51), 20 across with a
  ## fine line, a dot of the accent in it that swells under the pointer and shrinks while it is held.
  let r = float(dp(20)) / 2
  let one = lineW()
  disc(cx, cy, r + one, lumenColor(liStroke))
  pushClip(intersect(clipRect(), rect(int(cx - r) - 3, int(cy + r * 0.4), int(2 * r) + 6, int(r) + 4)))
  disc(cx, cy, r + one, lumenColor(liStrokeEdge))
  popClip()
  disc(cx, cy, r, if face.a != 0: face else: pick(0xFFFFFFFF'u32, 0xFF454545'u32))
  let s = lumenTo(key, if down: 0.71 elif hot: 1.167 else: 0.86)
  disc(cx, cy, float(dp(12)) / 2 * s, lumenAccent(hot, down, enabled))

proc lumenTrack*(r: Rect; filled: int; enabled = true; face = Color()) =
  ## A slider's track, 4 high: a strong gray (`face`: in that color, 0.99.51), the accent up to `filled`
  ## pixels.
  let h = dp(4)
  let t = rect(r.x, r.y + (r.h - h) div 2, r.w, h)
  roundRect(t, float(h) / 2, (if face.a != 0: face else: pick(0x72000000'u32, 0x8BFFFFFF'u32)).fade(if enabled: 1.0 else: 0.6))
  if filled > 0 : roundRect(rect(t.x, t.y, min(filled, t.w), h), float(h) / 2, lumenAccent(enabled = enabled))

proc lumenProgress*(r: Rect; f: float) =
  ## A progress bar in `r`: a line one pixel high, three of the accent as far as it is done.
  let h = dp(3)
  let one = max(1, dp(1))
  let y = r.y + (r.h - h) div 2
  fill(rect(r.x, y + (h - one) div 2, r.w, one), lumenColor(liStrong))
  let w = int(float(r.w) * clamp(f, 0.0, 1.0) + 0.5)
  if w > 0: roundRect(rect(r.x, y, max(h, w), h), float(h) / 2, lumenAccent())

proc lumenChevron*(cx, cy: float; ink: Color; size = 0.0) =
  ## The thin chevron of a drop-down's end, 8 across.
  let k = if size > 0: size else: dpf(4.4)
  let t = max(1.0, dpf(1.0))
  thickLine(cx - k, cy - k / 2, cx, cy + k / 2, t, ink)
  thickLine(cx, cy + k / 2, cx + k, cy - k / 2, t, ink)

proc lumenCross*(cx, cy: float; ink: Color; size = 0.0) =
  ## The thin X that closes a tab, 9 across.
  let k = if size > 0: size else: dpf(4.0)
  let t = max(1.0, dpf(1.0))
  thickLine(cx - k, cy - k, cx + k, cy + k, t, ink)
  thickLine(cx - k, cy + k, cx + k, cy - k, t, ink)

proc lumenPlus*(cx, cy: float; ink: Color) =
  ## The thin plus of a tab view's button, 11 across.
  let k = dpf(5.5)
  let t = max(1.0, dpf(1.0))
  thickLine(cx - k, cy, cx + k, cy, t, ink)
  thickLine(cx, cy - k, cx, cy + k, t, ink)

proc lumenSubtle*(r: Rect; hot, down: bool) =
  ## The face of a button with none of its own -- a tab's X, a calendar's arrow --: a faint veil
  ## under the pointer, fainter held.
  if hot or down: roundRect(r, lumenRadius(r), lumenColor(if down: liSubtleDown else: liSubtleHot))

proc lumenShadow*(r: Rect; radius: float; big = false; slot = -1) =
  ## The soft shadow under what floats: a menu's, a list's, a little below it, drawn only where it
  ## shows past `r` -- what blurs what is under it does not blur its own shadow --; `big`, a
  ## dialog's. `slot`: a menu's, in the four fills kept from there (`reserveFill`).
  if big:
    softRoundRect(rect(r.x - dp(6), r.y + dp(26), r.w + 2 * dp(6), r.h + dp(6)), radius + dpf(28), dpf(84),
                  color(0, 0, 0, if lumenDark(): 120'u8 else: 62'u8), hollow = true)
    softRoundRect(rect(r.x, r.y + dp(2), r.w, r.h), radius + dpf(3), dpf(20),
                  color(0, 0, 0, if lumenDark(): 90'u8 else: 44'u8), hollow = true)
    return
  let far = dp(20)
  let e = max(1, int(radius * 0.3))
  let mid = r.h - 2 * e
  let c = color(0, 0, 0, if lumenDark(): 66'u8 else: 38'u8)
  let o = rect(r.x, r.y + dp(8), r.w, r.h)
  for k, band in [rect(r.x - far, r.y - far, r.w + 2 * far, far + e), rect(r.x - far, r.y + e, far + e, mid),
                  rect(r.x + r.w - e, r.y + e, far + e, mid), rect(r.x - far, r.y + r.h - e, r.w + 2 * far, far + e)]:
    pushClip(intersect(clipRect(), band))
    if slot >= 0: patchSoftRect(slot + k, o, radius, dpf(18), c)
    else: softRoundRect(o, radius, dpf(18), c, hollow = true)
    popClip()
