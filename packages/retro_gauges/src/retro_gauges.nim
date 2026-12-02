## retro_gauges: a dial for a Retro Nim UI app -- a speed, a level, a load -- drawn by the kit
## alone, the same on every system. A Retro package (docs/packages.md of Retro Nim UI) made of
## Nim only: `import retro_gauges` and `dial` is one more control, in Retro Designer too
## (`retro_gauges/designer`).
##
## .. code-block:: nim
##   import retroui, retro_gauges
##   var speed = 72.0
##   app "Car", 360, 240:
##     row:
##       dial(speed, hi = 180, label = "Speed", unit = "km/h", w = 160, h = 130)
##       dial(0.4, hi = 1, label = "Fuel", zones = [(0.15, dialBad), (1.0, dialGood)],
##            w = 160, h = 130)
##     slider(speed, 0, 180)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[math, strutils]
import retroui

const
  dialGood* = color(46, 160, 67)       ## a zone's colors: all is well...
  dialWarn* = color(222, 160, 24)      ## ...watch it...
  dialBad* = color(208, 52, 44)        ## ...too much (or too little)
  sweep = 240.0                         # (degrees: from lower left, over the top, to lower right)

proc arcBand(cx, cy, r, width, a0, a1: float; c: Color) =
  ## (a part of a ring: from angle a0 to a1, degrees clockwise from the top)
  if a1 <= a0 or width <= 0: return
  let n = max(2, int((a1 - a0) / 4) + 1)
  var pts: seq[(float, float)]
  for i in 0 .. n:
    let a = degToRad(a0 + (a1 - a0) * i.float / n.float)
    pts.add (cx + r * sin(a), cy - r * cos(a))
  for i in countdown(n, 0):
    let a = degToRad(a0 + (a1 - a0) * i.float / n.float)
    pts.add (cx + (r - width) * sin(a), cy - (r - width) * cos(a))
  polygon(pts, c)

proc dial*(value: float; lo = 0.0; hi = 100.0; label = ""; unit = ""; w = 0; h = 0;
            zones: openArray[(float, Color)] = []; digits = 0; ticks = 10) =
  ## A dial: `value` between `lo` and `hi` shown by a needle over a scale of `ticks` steps, the
  ## number under it (`digits` after the point) with its `unit`, `label` at its foot. `zones`:
  ## the scale colored up to each value -- `[(60.0, dialGood), (85.0, dialWarn), (100.0,
  ## dialBad)]` --; without them the part up to `value` in the theme's selection color. `w`,
  ## `h`: its size (0: the room left on the line, 120 high).
  let r = place(if w > 0: w else: 0, if h > 0: h else: dp(120), fill = w <= 0)
  let th = ui.theme
  ui.lastId = 0
  ui.lastRect = r
  let span = if hi > lo: hi - lo else: 1.0
  let v = if value.isNaN: lo else: clamp(value, lo, hi)
  let f = (v - lo) / span
  let shown = (if digits <= 0: $int(round(v)) else: formatFloat(v, ffDecimal, digits)) &
              (if unit.len > 0: " " & unit else: "")
  if accessOn:
    let k = accessNode(arProgressBar, name = label, value = shown, id = 0, r = r)
    accessRange(k, lo, hi, v, span / ticks.float)
  # the dial: as big as fits, the number and the label in its open foot
  let rad = max(float(dp(10)), min(r.w, r.h).float / 2 - float(dp(2)))
  let cx = r.x.float + r.w.float / 2
  let cy = r.y.float + r.h.float / 2
  let band = max(3.0, rad / 7)
  let a0 = -sweep / 2
  disc(cx, cy, rad, th.field)
  ring(cx, cy, rad, 1.0, th.shadow)
  let outer = rad - float(dp(3))
  arcBand(cx, cy, outer, band, a0, a0 + sweep, th.face)
  if zones.len > 0:
    var from0 = lo
    for (upTo, c) in zones:
      let t0 = (clamp(from0, lo, hi) - lo) / span
      let t1 = (clamp(upTo, lo, hi) - lo) / span
      arcBand(cx, cy, outer, band, a0 + sweep * t0, a0 + sweep * t1, c)
      from0 = upTo
  else:
    arcBand(cx, cy, outer, band, a0, a0 + sweep * f, th.select)
  # the scale's marks
  let n = max(1, ticks)
  for i in 0 .. n:
    let a = degToRad(a0 + sweep * i.float / n.float)
    let long = i mod max(1, n div 2) == 0
    let r1 = outer - band - float(dp(2))
    let r2 = r1 - (if long: band * 1.4 else: band * 0.8)
    thickLine(cx + r1 * sin(a), cy - r1 * cos(a), cx + r2 * sin(a), cy - r2 * cos(a),
              if long: 2.0 else: 1.0, th.text)
  # the number, under the needle's hub
  let big = style(bold = true, size = clamp(rad / 60, 0.9, 2.0))
  let tw = textWidth(shown, big)
  let ty = int(cy + rad * 0.3)
  text(int(cx) - tw div 2, ty, shown, th.text, big)
  # the needle
  let a = degToRad(a0 + sweep * f)
  let len = outer - band * 0.6
  thickLine(cx, cy, cx + len * sin(a), cy - len * cos(a), max(2.0, rad / 30), dialBad)
  disc(cx, cy, max(3.0, rad / 11), th.text)
  if label.len > 0:
    let lw = textWidth(label)
    text(int(cx) - lw div 2, ty + lineHeight(big), label, th.gray)
