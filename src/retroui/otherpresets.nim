## The presets photographers and designers already have, from the programs they used before, read
## so that they carry on here (0.90):
##
## - a raw developer's presets (.xmp: Camera Raw's and Lightroom's) as `Develop` settings and,
##   for what it has no slider for -- the tone curve, the colors one by one, split toning, color
##   grading, black and white --, adjustment layers (`readDevelopXmp`);
## - actions (.atn): each step's event and its settings (`readAtn`), for an app to do what it
##   knows of them;
## - layer styles (.asl) as `LayerFx` (`readAsl`);
## - custom shapes (.csh) as the Custom Shape tool's `CustomShape` (`readCsh`);
## - color tables: .3dl as well as .cube (`retroui/photofx`'s `parse3dl`).
##
## .. code-block:: nim
##   let p = readDevelopXmp(readFile("Golden Hour.xmp"))
##   d.beginStep(p.name)
##   d.applyFilter(0, developFn(p.develop))
##   discard d.applyPreset(p.layers)
##   d.endStep()
##
## Every reader raises `PresetError` for a file it does not read.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, math, os]
import std/unicode except strip
import psd, photo, photodevelop, photopresets, photofiles, photoshapes, photosvg

type
  PresetError* = object of ValueError
    ## Not a file of that kind (or a damaged one).

  DevelopPreset* = object
    ## A raw developer's preset.
    name*: string
    develop*: Develop          ## what `Develop` does of it
    layers*: AdjPreset         ## the rest, as adjustment layers (none: nothing more)

  AtnStep* = object
    ## A step of an action.
    event*: string             ## what it does: Photoshop's four letters ("GsnB") or its name ("gaussianBlur")
    title*: string             ## the step as its program listed it ("Gaussian Blur")
    enabled*: bool             ## played (its check)
    dialog*: bool              ## its dialog shown when played
    settings*: PsdValue        ## its settings (nil: none)

  AtnAction* = object
    ## An action: its steps, in order.
    name*: string
    steps*: seq[AtnStep]

  AtnSet* = object
    ## An actions file: a set of actions.
    name*: string
    actions*: seq[AtnAction]

  StylePreset* = object
    ## A layer style of a styles file.
    name*: string
    fx*: LayerFx

proc bad(m: string) {.noreturn.} = raise newException(PresetError, m)

# ---- a raw developer's presets (.xmp) ---------------------------------------------------------------------

proc xmpValues(text: string): seq[(string, string)] =
  ## (the crs: settings: as attributes, crs:Key="value", or as elements, <crs:Key>value</crs:Key>)
  var i = 0
  while true:
    let a = text.find("crs:", i)
    if a < 0: break
    var j = a + 4
    while j < text.len and (text[j].isAlphaNumeric or text[j] == '_'): inc j
    let key = text[a + 4 ..< j]
    if j + 1 < text.len and text[j] == '=' and text[j + 1] in {'"', '\''}:
      let q = text[j + 1]
      let e = text.find(q, j + 2)
      if e < 0: break
      result.add (key, text[j + 2 ..< e])
      i = e + 1
    elif j < text.len and text[j] == '>' and a > 0 and text[a - 1] == '<':
      let e = text.find("</crs:" & key & ">", j)
      if e < 0:
        i = j
        continue
      result.add (key, text[j + 1 ..< e])
      i = e
    else: i = j

proc liItems(s: string): seq[string] =
  ## (the <rdf:li> items of an element's text)
  var i = 0
  while true:
    let a = s.find("<rdf:li", i)
    if a < 0: break
    let b = s.find('>', a)
    if b < 0: break
    let e = s.find("</rdf:li>", b)
    if e < 0: break
    result.add s[b + 1 ..< e].strip
    i = e + 9

proc readDevelopXmp*(text: string; name = ""): DevelopPreset =
  ## A raw developer's preset (.xmp, as Camera Raw and Lightroom save them; also the settings
  ## kept beside a raw photo): its light, color, detail and effects as `Develop` settings, the
  ## tone curve, the colors one by one (HSL), split toning, color grading and black and white as
  ## adjustment layers.
  if "crs:" notin text: bad("not a raw developer's preset")
  let vals = xmpValues(text)
  proc has(k: string): bool =
    for (key, _) in vals:
      if key == k: return true
  proc str(k: string): string =
    for (key, v) in vals:
      if key == k: return v
  proc num(k: string; d = 0.0): float =
    for (key, v) in vals:
      if key == k:
        try: return parseFloat(v.strip.replace("+", ""))
        except ValueError: return d
    d
  proc ci(x: float; lo = -100; hi = 100): int = clamp(int(round(x)), lo, hi)
  result.name = name
  let nm = str("Name")
  if nm.len > 0:
    let items = liItems(nm)
    result.name = if items.len > 0: items[0] else: nm.strip
  if result.name.len == 0: result.name = "Imported Preset"
  var d = Develop()
  if has("IncrementalTemperature"): d.temperature = ci(num("IncrementalTemperature"))
  elif has("Temperature"): d.temperature = ci((num("Temperature", 5500) - 5500) / 30)
  if has("IncrementalTint"): d.tint = ci(num("IncrementalTint"))
  elif has("Tint"): d.tint = ci(num("Tint") * 100 / 150)
  d.exposure = ci(num(if has("Exposure2012"): "Exposure2012" else: "Exposure") * 100, -500, 500)
  d.contrast = ci(num(if has("Contrast2012"): "Contrast2012" else: "Contrast"))
  d.highlights = ci(num(if has("Highlights2012"): "Highlights2012" else: "HighlightRecovery"))
  d.shadows = ci(num(if has("Shadows2012"): "Shadows2012" else: "FillLight"))
  d.whites = ci(num("Whites2012"))
  d.blacks = ci(num("Blacks2012"))
  d.clarity = ci(num(if has("Clarity2012"): "Clarity2012" else: "Clarity"))
  d.dehaze = ci(num("Dehaze"))
  d.vibrance = ci(num("Vibrance"))
  d.saturation = ci(num("Saturation"))
  d.sharpen = ci(num("Sharpness"), 0, 150)
  if has("SharpenRadius"): d.sharpenRadius = ci(num("SharpenRadius") * 10, 5, 30)
  d.noise = ci(num("LuminanceSmoothing"), 0, 100)
  d.colorNoise = ci(num("ColorNoiseReduction"), 0, 100)
  d.vignette = ci(num("PostCropVignetteAmount"))
  d.grain = ci(num("GrainAmount"), 0, 100)
  result.develop = d
  var steps: seq[PresetStep]
  # (the tone curve and each channel's, when they are not straight)
  proc curve(k: string): seq[(int, int)] =
    let s = str(k)
    if s.len == 0: return
    for it in liItems(s):
      let xy = it.split(',')
      if xy.len == 2:
        try: result.add (clamp(parseInt(xy[0].strip), 0, 255), clamp(parseInt(xy[1].strip), 0, 255))
        except ValueError: discard
  proc straight(c: seq[(int, int)]): bool =
    for (x, y) in c:
      if x != y: return false
    true
  let master = curve("ToneCurvePV2012")
  let red = curve("ToneCurvePV2012Red")
  let green = curve("ToneCurvePV2012Green")
  let blue = curve("ToneCurvePV2012Blue")
  if not (master.straight and red.straight and green.straight and blue.straight):
    steps.add PresetStep(adjust: adjCurves(master, red, green, blue), opacity: 100)
  # (the colors one by one: eight in a raw developer, six in Hue/Saturation -- orange shared by the
  # reds and yellows, purple by the blues and magentas)
  var any = false
  proc hsl(c: string): (float, float, float) =
    let v = (num("HueAdjustment" & c), num("SaturationAdjustment" & c), num("LuminanceAdjustment" & c))
    if v[0] != 0 or v[1] != 0 or v[2] != 0: any = true
    v
  let (rr, oo, yy, gg, aa, bb, pp, mm) = (hsl("Red"), hsl("Orange"), hsl("Yellow"), hsl("Green"), hsl("Aqua"),
                                          hsl("Blue"), hsl("Purple"), hsl("Magenta"))
  if any:
    proc range3(a, b: (float, float, float); wb = 0.5): (int, int, int) =
      (ci((a[0] + b[0] * wb) * 0.3, -180, 180), ci(a[1] + b[1] * wb), ci((a[2] + b[2] * wb) * 0.5))
    steps.add PresetStep(adjust: adjHueSat((0, 0, 0), range3(rr, oo), range3(yy, oo), range3(gg, (0.0, 0.0, 0.0)),
                                           range3(aa, (0.0, 0.0, 0.0)), range3(bb, pp), range3(mm, pp)),
                         opacity: 100)
  if num("SplitToningShadowSaturation") > 0 or num("SplitToningHighlightSaturation") > 0:
    steps.add PresetStep(adjust: Adjustment(kind: "Split Toning",
                                            args: @[num("SplitToningHighlightHue"), num("SplitToningHighlightSaturation"),
                                                    num("SplitToningBalance"), num("SplitToningShadowHue"),
                                                    num("SplitToningShadowSaturation")]), opacity: 100)
  var grade = false
  for k in ["ColorGradeShadowSat", "ColorGradeMidtoneSat", "ColorGradeHighlightSat", "ColorGradeGlobalSat",
            "ColorGradeShadowLum", "ColorGradeMidtoneLum", "ColorGradeHighlightLum", "ColorGradeGlobalLum"]:
    if num(k) != 0: grade = true
  if grade:
    steps.add PresetStep(adjust: Adjustment(kind: "Color Grading",
      args: @[num("SplitToningShadowHue"), num("ColorGradeShadowSat"), num("ColorGradeShadowLum"),
              num("ColorGradeMidtoneHue"), num("ColorGradeMidtoneSat"), num("ColorGradeMidtoneLum"),
              num("SplitToningHighlightHue"), num("ColorGradeHighlightSat"), num("ColorGradeHighlightLum"),
              num("ColorGradeGlobalHue"), num("ColorGradeGlobalSat"), num("ColorGradeGlobalLum"),
              num("ColorGradeBlending", 50), num("SplitToningBalance")]), opacity: 100)
  if str("ConvertToGrayscale").toLowerAscii == "true":
    steps.insert(PresetStep(adjust: adjBlackWhite(), opacity: 100), 0)
  result.layers = AdjPreset(name: result.name, category: "Imported", steps: steps)

# ---- actions (.atn) ---------------------------------------------------------------------------------------

proc be32(s: string; at: int): int =
  if at < 0 or at + 4 > s.len: bad("the file ends early")
  (ord(s[at]) shl 24) or (ord(s[at + 1]) shl 16) or (ord(s[at + 2]) shl 8) or ord(s[at + 3])

proc be16(s: string; at: int): int =
  if at < 0 or at + 2 > s.len: bad("the file ends early")
  (ord(s[at]) shl 8) or ord(s[at + 1])

proc uniStr(s: string; at: var int): string =
  ## (a length in UTF-16 units, the text big-endian; its ending 0 left out)
  let n = be32(s, at)
  at += 4
  if n < 0 or n > 100_000: bad("a damaged text")
  var i = 0
  while i < n:
    var c = be16(s, at)
    at += 2
    inc i
    if c >= 0xD800 and c < 0xDC00 and i < n:
      let lo = be16(s, at)
      at += 2
      inc i
      c = 0x10000 + ((c - 0xD800) shl 10) + (lo - 0xDC00)
    if c != 0: result.add Rune(c).toUTF8

proc byteStr(s: string; at: var int): string =
  let n = be32(s, at)
  at += 4
  if n < 0 or at + n > s.len: bad("a damaged text")
  result = s[at ..< at + n]
  at += n

proc readAtn*(data: string): AtnSet =
  ## An actions file (.atn): its set's name and its actions, each step's event, title, check and
  ## settings.
  if data.len < 12: bad("not an actions file")
  var at = 0
  let version = be32(data, at)
  at += 4
  if version notin [12, 16]: bad("not an actions file (or one of a version not read)")
  result.name = uniStr(data, at)
  at += 1                                   # (shown open)
  let n = be32(data, at)
  at += 4
  if n < 0 or n > 10_000: bad("a damaged actions file")
  for _ in 0 ..< n:
    var a = AtnAction()
    at += 2 + 1 + 1 + 2                     # (its key, Shift, Ctrl, its color)
    a.name = uniStr(data, at)
    at += 1                                 # (shown open)
    let steps = be32(data, at)
    at += 4
    if steps < 0 or steps > 100_000: bad("a damaged action")
    for _ in 0 ..< steps:
      var st = AtnStep()
      if at + 8 > data.len: bad("the file ends early")
      st.enabled = data[at + 1] != '\0'
      st.dialog = data[at + 2] != '\0'
      at += 4                               # (shown open, on, dialog, dialog options)
      let idKind = data[at ..< at + 4]
      at += 4
      if idKind == "TEXT": st.event = byteStr(data, at)
      elif idKind == "long":
        if at + 4 > data.len: bad("the file ends early")
        st.event = data[at ..< at + 4]
        at += 4
      else: bad("a damaged step")
      st.title = byteStr(data, at)
      let has = be32(data, at)
      at += 4
      if has != 0:
        if version == 16:
          # (some keep the descriptor's version first: 16)
          if be32(data, at) == 16 and at + 8 <= data.len and data[at + 4 .. at + 7] != "\0\0\0\0":
            discard
        try: st.settings = readDescriptorAt(data, at)
        except PsdError as e: bad("a step's settings: " & e.msg)
      a.steps.add st
    result.actions.add a

# ---- layer styles (.asl) ---------------------------------------------------------------------------------

proc readAsl*(data: string): seq[StylePreset] =
  ## A styles file (.asl): each style's name and effects (its patterns, for a Pattern Overlay, read
  ## with it).
  if data.len < 12 or data[2 ..< 6] != "8BSL": bad("not a styles file")
  var at = 6
  discard be16(data, at)                    # (the patterns' version: 3)
  at += 2
  let psize = be32(data, at)
  at += 4
  if psize < 0 or at + psize > data.len: bad("a damaged styles file")
  let patterns = readPatternsData(data[at ..< at + psize])
  at += psize
  let n = be32(data, at)
  at += 4
  for _ in 0 ..< min(n, 10_000):
    let size = be32(data, at)
    at += 4
    if size <= 0 or size > data.len - at: break   # (by taking away: never an overflow, in 32 bits)
    let stop = at + size
    var name = ""
    try:
      discard be32(data, at)                # (16)
      var p = at + 4
      let head = readDescriptorAt(data, p)  # (its name and id)
      if head["Nm  "] != nil and head["Nm  "].kind == pkText: name = head["Nm  "].s
      discard be32(data, p)                 # (16)
      p += 4
      let body = readDescriptorAt(data, p)  # ('Styl': its effects in 'Lefx')
      let fx = body["Lefx"]
      if fx != nil: result.add StylePreset(name: (if name.len > 0: name else: "Style " & $(result.len + 1)),
                                           fx: layerStyleOf(fx, patterns))
    except PsdError: discard
    at = stop
    while at mod 4 != 0: inc at

# ---- custom shapes (.csh) --------------------------------------------------------------------------------

proc readCsh*(data: string): seq[CustomShape] =
  ## A custom shapes file (.csh): each shape's name and outline, as the Custom Shape tool keeps one
  ## (SVG path data over 100 x 100), in the set "Imported".
  if data.len < 12 or data[0 ..< 4] != "cush": bad("not a custom shapes file")
  var at = 4
  discard be32(data, at)                    # (2)
  at += 4
  let n = be32(data, at)
  at += 4
  for _ in 0 ..< min(n, 10_000):
    var name = uniStr(data, at)
    while at mod 4 != 0: inc at
    if be32(data, at) != 1: break
    at += 4
    let size = be32(data, at)
    at += 4
    if size <= 0 or size > data.len - at: break   # (by taking away: never an overflow, in 32 bits)
    let stop = at + size
    let idLen = ord(data[at])
    at += 1 + idLen
    let y1 = be32(data, at)
    let x1 = be32(data, at + 4)
    let y2 = be32(data, at + 8)
    let x2 = be32(data, at + 12)
    at += 16
    let w = max(1.0, float(x2) - float(x1))   # (as floats: two damaged ints taken away overflow)
    let h = max(1.0, float(y2) - float(y1))
    let side = max(w, h)
    # (its path's records, 26 bytes each: as a vector mask's -- a point's numbers a fraction of the
    # shape's width and height)
    var subs: seq[PsdSubpath]
    var cur = -1
    while at + 26 <= stop:
      let sel = be16(data, at)
      let rec = at + 2
      case sel
      of 0, 3:
        let op = be16(data, rec + 2)
        subs.add PsdSubpath(closed: sel == 0, operation: (if op >= 0x8000: op - 0x10000 else: op))
        cur = subs.high
      of 1, 2, 4, 5:
        if cur >= 0:
          var pts: array[3, (float, float)]
          for k in 0 .. 2:
            # (its 32 bits as signed, in a 32-bit program too: there be32 may be below 0)
            let vy = float(cast[int32](uint32(int64(be32(data, rec + k * 8)) and 0xFFFF_FFFF'i64))) /
                     16777216
            let vx = float(cast[int32](uint32(int64(be32(data, rec + k * 8 + 4)) and 0xFFFF_FFFF'i64))) /
                     16777216
            # (over 100 x 100, its proportions kept)
            pts[k] = (vx * w * 100 / side, vy * h * 100 / side)
          subs[cur].knots.add PsdKnot(pre: pts[0], anchor: pts[1], post: pts[2])
      else: discard
      at += 26
    at = stop
    let p = pathOfVector(subs)
    if p.subs.len == 0: continue
    var parts: seq[(PathOp, string)]
    for k, sp in p.subs:
      parts.add ((if k == 0: poAdd else: sp.op), pathData(Path(subs: @[sp])))
    if name.len == 0: name = "Shape " & $(result.len + 1)
    result.add CustomShape(name: name, category: "Imported", parts: parts)

# ---- which kind -----------------------------------------------------------------------------------------

proc presetKind*(path, data: string): string =
  ## Which kind of preset file `data` is: "develop", "actions", "styles", "shapes", "lut" or ""
  ## (by its content, and its name's ending).
  let ext = path.splitFile.ext.toLowerAscii
  if data.len >= 6 and data[2 ..< 6] == "8BSL": return "styles"
  if data.startsWith("cush"): return "shapes"
  if ext == ".atn" or (data.len > 8 and be32(data, 0) in [12, 16] and ext == ".atn"): return "actions"
  if ext == ".xmp" and "crs:" in data: return "develop"
  if ext in [".3dl", ".cube"]: return "lut"
  ""
