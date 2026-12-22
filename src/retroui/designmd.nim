## A design from a DESIGN.md (0.99.44): the colors and corners of a design system written for
## coding agents -- the format of Google Stitch, and of the collection of them taken from
## well-known sites, github.com/VoltAgent/awesome-design-md -- as the Web look's tokens. Pick one
## there, put its DESIGN.md beside the app, and the app is drawn in it:
##
## .. code-block:: nim
##   import retroui
##   useDesignMd(staticRead("DESIGN.md"))       # the Web look in its colors and corners
##   app "Rates", 640, 420:
##     ...
##
## Its tokens are read from the YAML at its top (`colors:`, `rounded:`): `canvas` the page, `ink`
## the words, `primary` and `on-primary` what matters most, `hairline` the lines, a `surface` the
## cards, `ink-muted` (`muted`, `mute`, `ink-subtle`...) the quieter words, `error` what failed,
## `rounded.md` the corners. Its scheme is light or dark as its page is; the other one is made from
## its `primary` (`webAccent`). Its prose -- the shapes of its buttons, its shadows, its type -- is
## for the app's own touches after it (`buttonStyle`, `styleAll`); a DESIGN.md with no tokens at
## its top is read by a person, or an agent, into `useWebTokens` by hand. `RETRO_DESIGN=DESIGN.md`
## tries one on any app.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, tables]
import core

type DesignMd* = object
  ## (0.99.44) What `readDesignMd` found in a DESIGN.md.
  name*: string               ## its `name:`
  colors*: Table[string, Color]   ## its `colors:`, by their names
  radius*: float              ## its `rounded.md` (else `sm`, `lg`), design pixels; -1 none
  dark*: bool                 ## its page is dark
  tokens*: WebTokens          ## the Web look's tokens made from them

proc hexColor(s: string; c: var Color): bool =
  ## ("#5e6ad2", "#fff", "5e6ad2ff": a color)
  var h = s.strip(chars = {' ', '"', '\''})
  if h.startsWith("#"): h = h[1 .. ^1]
  if h.len == 3: h = $h[0] & h[0] & h[1] & h[1] & h[2] & h[2]
  if h.len notin [6, 8]: return false
  try:
    c = color(uint8(parseHexInt(h[0 .. 1])), uint8(parseHexInt(h[2 .. 3])), uint8(parseHexInt(h[4 .. 5])))
    true
  except ValueError: false

proc luma(c: Color): int = (int(c.r) * 299 + int(c.g) * 587 + int(c.b) * 114) div 1000

proc mixed(a, b: Color; t: float): Color =
  color(uint8(a.r.float + (b.r.float - a.r.float) * t), uint8(a.g.float + (b.g.float - a.g.float) * t),
        uint8(a.b.float + (b.b.float - a.b.float) * t))

proc readDesignMd*(text: string): DesignMd =
  ## (0.99.44) A DESIGN.md's colors and corners, and the Web look's tokens made from them (`tokens`;
  ## `dark` as its page is). Nothing found -- no YAML at its top --: `colors` empty, `tokens` the
  ## Web look's own (zinc).
  result.radius = -1
  result.tokens = webTokens()
  if not text.startsWith("---"): return
  let stop = text.find("\n---", 3)
  if stop < 0: return
  var section = ""
  var radii: Table[string, float]
  for raw in text[3 ..< stop].splitLines:
    if raw.strip.len == 0 or raw.strip.startsWith("#"): continue
    let indent = raw.len - raw.strip(trailing = false).len
    let line = raw.strip
    let colon = line.find(':')
    if colon < 0: continue
    let key = line[0 ..< colon].strip.strip(chars = {'"', '\''}).toLowerAscii
    let value = line[colon + 1 .. ^1].strip
    if indent == 0:
      section = key
      if key == "name": result.name = value.strip(chars = {'"', '\''})
    elif indent <= 2 and value.len > 0:
      if section == "colors":
        var c: Color
        if hexColor(value, c): result.colors[key] = c
      elif section == "rounded":
        let n = value.strip(chars = {'"', '\''}).replace("px", "").strip
        try: radii[key] = parseFloat(n) except ValueError: discard
  for k in ["md", "sm", "lg"]:
    if k in radii:
      result.radius = radii[k]
      break
  if result.colors.len == 0: return
  template pick(names: openArray[string]; fallback: Color): Color =
    block:
      var got = fallback
      for n in names:
        if n in result.colors:
          got = result.colors[n]
          break
      got
  let canvas = pick(["canvas", "background", "surface", "base"], color(255, 255, 255))
  let ink = pick(["ink", "foreground", "text", "on-surface", "body-strong", "body"], color(10, 10, 10))
  let dark = luma(canvas) < 128
  result.dark = dark
  let primary = pick(["primary", "brand", "accent", "link"], ink)
  let onPrimary = pick(["on-primary"], if luma(primary) > 150: color(10, 10, 10) else: color(255, 255, 255))
  let card = pick(["surface-card", "surface", "surface-1", "card", "surface-elevated", "canvas-soft", "surface-soft"], canvas)
  let muted = pick(["surface-soft", "surface-2", "canvas-soft", "surface-strong", "surface-chip"],
                   mixed(canvas, ink, 0.06))
  let mutedInk = pick(["ink-muted", "muted", "mute", "ink-subtle", "ink-soft", "ink-secondary", "body"],
                      mixed(ink, canvas, 0.45))
  let line = pick(["hairline", "border", "hairline-soft", "divider"], mixed(canvas, ink, 0.12))
  let input = pick(["input-border", "hairline-strong", "hairline", "border"], line)
  result.tokens = WebTokens(background: canvas, foreground: ink, card: card, cardForeground: ink,
    popover: card, popoverForeground: ink, primary: primary, primaryForeground: onPrimary,
    secondary: muted, secondaryForeground: ink, muted: muted, mutedForeground: mutedInk,
    accent: muted, accentForeground: ink,
    destructive: pick(["error", "semantic-error", "danger", "destructive"],
                      if dark: color(220, 38, 38) else: color(239, 68, 68)),
    border: line, input: input, ring: pick(["primary-focus", "focus", "ring", "primary"], primary))

proc useDesignMd*(text: string; look = true) =
  ## (0.99.44) The Web look in a DESIGN.md's design (`readDesignMd`): its scheme -- light or dark as
  ## its page is -- and the other one made from its `primary` (`webAccent`), its corners; with
  ## `look`, the Web look on and the window in its scheme. A DESIGN.md with no tokens at its top
  ## changes nothing.
  let d = readDesignMd(text)
  if d.colors.len == 0: return
  let other = webAccent(d.tokens.primary, dark = not d.dark)
  useWebTokens(if d.dark: other else: d.tokens, if d.dark: d.tokens else: other,
               if d.radius >= 0: min(d.radius, 24.0) else: webRadius)
  if look:
    uiLook = lookWeb
    ui.theme = if d.dark: webSchemes.dark else: webSchemes.light
    invalidate()
