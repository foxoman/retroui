## PDF files in plain Nim: pages of any size, lines, shapes and curves,
## colors, dashes, clipping, pictures, links and text in the kit's built-in
## fonts (FreeSans and FreeMono in their four styles, Arabic from FreeSerif
## joined and right to left; the icon font) -- no libraries, nothing to
## install.
##
## Text is real text: the glyphs used are put into the file once each (as
## small Type 3 fonts drawn from the TrueType outlines), with a map back to
## their characters, so a reader can select, search and copy it.
##
## Coordinates are points (1/72 inch, `mm` converts) from the top-left
## corner of the page, y going down -- as on the screen.
##
## .. code-block:: nim
##   import retroui/pdf
##   var doc = newPdf("Invoice 42", author = "Acme Trading")
##   let p = doc.addPage(A4)
##   p.text(mm(20), mm(20), "Invoice 42", size = 22, bold = true)
##   p.line(mm(20), mm(32), mm(190), mm(32))
##   p.text(mm(20), mm(38), "مرحبا بالعالم -- Hello", size = 12)
##   doc.save("invoice.pdf")

import std/[tables, math, strutils, sequtils, os, algorithm]
import std/unicode except strip
import gfx, typeset, ttf, codec, jpeg

type
  PageSize* = tuple[w, h: float]
    ## A page's width and height in points.

const
  A3* : PageSize = (841.89, 1190.55)    ## 297 x 420 mm
  A4* : PageSize = (595.28, 841.89)     ## 210 x 297 mm
  A5* : PageSize = (419.53, 595.28)     ## 148 x 210 mm
  Letter* : PageSize = (612.0, 792.0)   ## 8.5 x 11 inches
  Legal* : PageSize = (612.0, 1008.0)   ## 8.5 x 14 inches
  MaxPages = 100_000            ## more pages are not added
  MaxCoord = 1e7                ## coordinates are kept inside +- this

proc mm*(v: float): float = v * 72 / 25.4
  ## Millimetres in points: `mm(20)` is 56.7.
proc inch*(v: float): float = v * 72
  ## Inches in points.
proc landscape*(s: PageSize): PageSize = (max(s.w, s.h), min(s.w, s.h))
  ## The page turned on its side: `addPage(landscape(A4))`.

type
  LineCap* = enum
    ## How the ends of stroked lines look.
    capButt, capRound, capSquare
  LineJoin* = enum
    ## How stroked lines meet at corners.
    joinMiter, joinRound, joinBevel

  T3Font = object
    face: FaceId
    gids: seq[uint16]                 ## code -> glyph

  EmbFont = object
    ## (a TrueType font embedded whole: its text stays text -- found,
    ## copied, edited in a PDF editor)
    face: Face
    used: Table[int, string]          ## glyph -> the characters it stands for
    widths: Table[int, int]           ## glyph -> its advance (font units)

  PdfImage = object
    w, h: int
    data: string                      ## the stream, compressed (or JPEG)
    filter: string
    colorSpace: string
    alpha: string                     ## the soft mask stream ("" none)

  PdfLink = object
    x0, y0, x1, y1: float
    uri: string
    page: int                         # (a link within the document: its page, 1 the first; 0: `uri`)
    top: float                        # (... where on it, points from its top)

  PdfSpot = object
    name: string
    cmyk: array[4, float]             ## (how it is printed in process inks: the alternate)

  PdfTag = object
    ## (a part of a page as readers read it: its kind, its alt text, the marked content it is)
    kind: string                      ## P, H1 .. H6, Figure, Table, L, LI, Link...
    alt, actual: string
    mcid: int
    lang: string

  PdfFieldKind* = enum
    ## The kinds of interactive form field (`formField`).
    pfText = "Text Field", pfCheck = "Check Box", pfRadio = "Radio Button", pfCombo = "Combo Box",
    pfList = "List Box", pfButton = "Button", pfSignature = "Signature"

  PdfField* = object
    ## A form field or a button of an interactive PDF, on a page.
    kind*: PdfFieldKind
    name*: string                     ## its name (radio buttons: the group's, the same for each)
    value*: string                    ## text: what it holds; check box, radio: "on" when it is;
                                      ## combo, list: the choice made
    exportValue*: string              ## a radio button: the value it gives its group ("" its number)
    choices*: seq[string]             ## combo, list: what can be chosen
    tooltip*: string                  ## what readers say of it (and show on hover)
    multiline*, required*, readOnly*, password*: bool
    size*: float                      ## its text's size, points (0: as it fits)
    caption*: string                  ## a button: what it says
    action*: string                   ## a button: "next", "prev", "first", "last", "page:N", a web
                                      ## address, "show:NAME", "hide:NAME", "print", "reset", "submit:URL"
    color*, back*: Color              ## its text's color, its fill (`back.a` 0: none)
    x0, y0, x1, y1: float

  PageTransition* = object
    ## How a page comes when it is shown full screen (a presentation): `style` "Split", "Blinds",
    ## "Box", "Wipe", "Dissolve", "Glitter", "Fly", "Push", "Cover", "Uncover", "Fade" ("" none).
    style*: string
    duration*: float                  ## seconds (0: 1)
    direction*: int                   ## degrees: 0 left to right, 90 bottom to top, 180, 270, 315
    vertical*: bool                   ## Split, Blinds: across (else down)
    inward*: bool                     ## Split, Box: in from the edges (else out from the middle)
    advance*: float                   ## seconds before the next page comes by itself (0: a click)

  PdfBookmark* = object
    ## An entry of the document's bookmarks (its outline, as readers list it beside the pages).
    title*: string
    page*: int                        ## the page it goes to, 1 the first
    top*: float                       ## where on it, in points from its top
    level*: int                       ## 0 at the outside; 1 under the entry before of level 0...

  PdfPage* = ref object
    ## A page: draw on it with the procs below. Made by `addPage`.
    w*, h*: float                     ## its size in points (1/72 inch)
    trim*, bleed*: tuple[x, y, w, h: float]
      ## (print) where the page is cut, and how far its pictures go past
      ## that (from its top-left corner, in points; w = 0: the whole page)
    doc: PdfDoc
    ops: string                       ## the content stream
    links: seq[PdfLink]
    fontsUsed, imagesUsed, alphasUsed: seq[int]   ## what its resources list
    embUsed: seq[int]                 ## the embedded fonts it uses
    spotsUsed: seq[int]               ## the spot inks it uses
    opUsed: set[0 .. 3]               ## the overprints it sets (fill 1, stroke 2)
    tags: seq[PdfTag]                 ## its parts as readers read them (a tagged PDF)
    open: seq[int]                    ## (the tags begun and not yet ended)
    fields*: seq[PdfField]            ## its form fields and buttons
    transition*: PageTransition       ## how it comes, full screen

  PdfDoc* = ref object
    ## A PDF document: its pages, and what they share (fonts, pictures).
    title*, author*, subject*, keywords*: string  ## its information, as readers show it ("" none)
    creator*: string                  ## the app that made it
    pages*: seq[PdfPage]              ## in order (`addPage` adds them)
    fonts: seq[T3Font]
    current: array[FaceId, int]       ## the font each face adds glyphs to (-1 none)
    codes: Table[uint32, uint16]      ## (face shl 16 or gid) -> (font shl 8 or code)
    images: seq[PdfImage]
    imageOf: Table[uint64, int]       ## a Bitmap's address -> its image
    held: seq[Bitmap]                 ## (kept, so no other takes that address)
    embFonts: seq[EmbFont]
    outputIntent*: tuple[icc, name, info: string]
      ## PDF/X: the printing condition the colors are for (its ICC profile,
      ## a name, a description); "" none
    pdfx*: string                     ## "PDF/X-4", "PDF/X-1a:2003"...: the standard it claims
    lang*: string
      ## the document's language, a BCP 47 tag ("ar", "fa", "en-GB"), for
      ## screen readers, search and copying; "" -- "ar" when the first text
      ## with letters is Arabic, "he" Hebrew, none for the others
    firstLang: string                 ## (what the first text with letters says: "-" none yet)
    bookmarks*: seq[PdfBookmark]      ## its bookmarks, in order ("": none)
    spots: seq[PdfSpot]               ## the spot inks (separations of their own)
    tagged*: bool                     ## a tagged PDF: its pages' parts in reading order for screen
                                      ## readers, pictures with their alt text (`beginTag`)
    displayTitle*: bool               ## readers show the title, not the file's name

proc newPdf*(title = ""; author = ""; creator = "Retro Nim UI"): PdfDoc =
  ## A new, empty document; add pages with `addPage`.
  typeset.pageFontsNow()                 # (0.99.49: a web page's, for good: a PDF is written once)
  result = PdfDoc(title: title, author: author, creator: creator, firstLang: "-")
  for f in FaceId: result.current[f] = -1

proc addPage*(d: PdfDoc; size = A4): PdfPage =
  ## A new page at the end of the document, `size` in points (`A4`,
  ## `Letter`, `landscape(A4)`, `(mm(100), mm(150))`...).
  let w = if size.w.classify in {fcNormal} and size.w > 0: min(size.w, 14400.0) else: A4.w
  let h = if size.h.classify in {fcNormal} and size.h > 0: min(size.h, 14400.0) else: A4.h
  result = PdfPage(w: w, h: h, doc: d)
  if d.pages.len < MaxPages: d.pages.add result

# ---- numbers and strings in the file ----------------------------------------------------------

proc num(s: var string; v: float) =
  ## `v` with at most 3 decimals, no exponent (what PDF readers want).
  var v = v
  if v.classify notin {fcNormal, fcSubnormal, fcZero, fcNegZero}: v = 0
  v = clamp(v, -MaxCoord, MaxCoord)
  let n = int64(round(v * 1000))
  if n < 0: s.add '-'
  let a = abs(n)
  s.add $(a div 1000)
  var frac = a mod 1000
  if frac != 0:
    s.add '.'
    var digits = 3
    while frac mod 10 == 0:
      frac = frac div 10
      dec digits
    let f = $frac
    for _ in f.len ..< digits: s.add '0'
    s.add f

proc nums(s: var string; vs: varargs[float]) =
  for i, v in vs:
    if i > 0: s.add ' '
    s.num(v)

proc pdfString(s: string): string =
  ## A PDF text string: plain when it is ASCII, else UTF-16 with a BOM.
  var ascii = true
  for c in s:
    if ord(c) >= 128 or ord(c) < 32: ascii = false
  if ascii:
    result = "("
    for c in s:
      if c in {'(', ')', '\\'}: result.add '\\'
      result.add c
    result.add ')'
  else:
    result = "<FEFF"
    for r in s.runes:
      var cp = int(r)
      if cp > 0xFFFF:
        cp -= 0x10000
        result.add toHex(0xD800 + (cp shr 10), 4)
        result.add toHex(0xDC00 + (cp and 0x3FF), 4)
      else: result.add toHex(cp, 4)
    result.add '>'

proc zlib(data: string): string =
  ## The zlib stream (RFC 1950) of `data`, for /FlateDecode.
  let b = toBytes(data)
  var z = newStringOfCap(data.len div 3 + 16)
  z.add "\x78\x9C"
  for x in deflate(b): z.add char(x)
  let a = adler32(b)
  for i in countdown(3, 0): z.add char((a shr (8 * i)) and 0xFF)
  z

# ---- drawing ---------------------------------------------------------------------------------------

proc py(p: PdfPage; y: float): float {.inline.} = p.h - y

proc colorOps(p: PdfPage; c: Color; stroke: bool) =
  p.ops.nums(float(c.r) / 255, float(c.g) / 255, float(c.b) / 255)
  p.ops.add(if stroke: " RG\n" else: " rg\n")

proc fillColor*(p: PdfPage; c: Color) =
  ## The color shapes and text are filled with from now on.
  p.colorOps(c, false)

proc strokeColor*(p: PdfPage; c: Color) =
  ## The color lines are drawn with from now on.
  p.colorOps(c, true)

proc fillCmyk*(p: PdfPage; c, m, y, k: float) =
  ## Fill with printing inks from now on (each 0.0 .. 1.0): for presses.
  p.ops.nums(clamp(c, 0.0, 1.0), clamp(m, 0.0, 1.0), clamp(y, 0.0, 1.0), clamp(k, 0.0, 1.0))
  p.ops.add " k\n"

proc strokeCmyk*(p: PdfPage; c, m, y, k: float) =
  ## Lines in printing inks from now on (each 0.0 .. 1.0).
  p.ops.nums(clamp(c, 0.0, 1.0), clamp(m, 0.0, 1.0), clamp(y, 0.0, 1.0), clamp(k, 0.0, 1.0))
  p.ops.add " K\n"

proc lineWidth*(p: PdfPage; w: float) =
  ## The width of lines from now on, in points.
  p.ops.num(max(0.0, w))
  p.ops.add " w\n"

proc lineCap*(p: PdfPage; c: LineCap) =
  ## How the ends of lines look.
  p.ops.add $ord(c) & " J\n"

proc lineJoin*(p: PdfPage; j: LineJoin) =
  ## How lines meet at corners.
  p.ops.add $ord(j) & " j\n"

proc dash*(p: PdfPage; pattern: openArray[float] = []; phase = 0.0) =
  ## Dashed lines from now on: `dash([4.0, 2.0])` draws 4 points, skips 2;
  ## no pattern: solid again.
  p.ops.add '['
  var n = 0
  for v in pattern:
    if v.classify in {fcNormal, fcZero} and v >= 0 and n < 16:
      if n > 0: p.ops.add ' '
      p.ops.num(v)
      inc n
  p.ops.add "] "
  p.ops.num(phase)
  p.ops.add " d\n"

proc opacity*(p: PdfPage; a: float) =
  ## How opaque what is drawn from now on is, 0.0 (invisible) to 1.0.
  let k = if a.classify in {fcNormal, fcZero, fcNegZero, fcSubnormal}:
            clamp(int(round(clamp(a, 0.0, 1.0) * 255)), 0, 255)
          else: 255
  if k notin p.alphasUsed: p.alphasUsed.add k
  p.ops.add "/GA" & $k & " gs\n"

proc spotInk*(d: PdfDoc; name: string; c, m, y, k: float): int =
  ## A spot color -- an ink of its own, its own separation (a Pantone, a varnish): its number
  ## for `fillSpot` and `strokeSpot`; `c`, `m`, `y`, `k` (0..1) how it is printed when there is
  ## no plate for it. The same name again: the same ink.
  for i, sp in d.spots:
    if sp.name == name: return i
  d.spots.add PdfSpot(name: name, cmyk: [clamp(c, 0.0, 1.0), clamp(m, 0.0, 1.0), clamp(y, 0.0, 1.0),
                                         clamp(k, 0.0, 1.0)])
  d.spots.high

proc spotInk*(p: PdfPage; name: string; c, m, y, k: float): int =
  ## `spotInk` of the page's document.
  p.doc.spotInk(name, c, m, y, k)

proc spotOps(p: PdfPage; ink: int; tint: float; stroke: bool) =
  if ink notin 0 .. p.doc.spots.high: return
  if ink notin p.spotsUsed: p.spotsUsed.add ink
  p.ops.add "/CS" & $ink & (if stroke: " CS " else: " cs ")
  p.ops.num(clamp(tint, 0.0, 1.0))
  p.ops.add(if stroke: " SCN\n" else: " scn\n")

proc fillSpot*(p: PdfPage; ink: int; tint = 1.0) =
  ## Fill with spot ink `ink` (`spotInk`) from now on, `tint` of it (0..1).
  p.spotOps(ink, tint, false)

proc strokeSpot*(p: PdfPage; ink: int; tint = 1.0) =
  ## Lines in spot ink `ink` from now on.
  p.spotOps(ink, tint, true)

proc overprint*(p: PdfPage; fill, stroke: bool) =
  ## From now on the inks of what is filled (`fill`), stroked (`stroke`) print over the inks
  ## under them instead of knocking them out -- an ink at 0 leaves the one under it (the
  ## nonzero overprint mode, as the layout programs set it).
  let k = (if fill: 1 else: 0) + (if stroke: 2 else: 0)
  p.opUsed.incl k
  p.ops.add "/OP" & $k & " gs\n"

proc beginTag*(p: PdfPage; kind: string; alt = ""; actual = ""; lang = "") =
  ## What is drawn until `endTag` is one part of the page for readers (a tagged PDF): `kind`
  ## "P" a paragraph, "H1" .. "H6" a heading, "Figure" a picture (`alt` what it shows),
  ## "Table", "L", "LI", "Link", "Formula"...; `actual` the words it stands for (an icon, an
  ## equation), `lang` its language. "Artifact": a decoration readers leave out.
  if kind == "Artifact":
    p.ops.add "/Artifact BMC\n"
    p.open.add -1
    return
  p.doc.tagged = true
  let mcid = p.tags.len
  p.tags.add PdfTag(kind: (if kind.len > 0: kind else: "P"), alt: alt, actual: actual, mcid: mcid, lang: lang)
  p.ops.add "/" & p.tags[^1].kind.multiReplace((" ", ""), ("/", "")) & " <</MCID " & $mcid & ">> BDC\n"
  p.open.add mcid

proc endTag*(p: PdfPage) =
  ## The end of the part `beginTag` began.
  if p.open.len == 0: return
  discard p.open.pop()
  p.ops.add "EMC\n"

proc formField*(p: PdfPage; f: PdfField; x, y, w, h: float) =
  ## A form field or a button of an interactive PDF (`PdfField`) in the rectangle.
  if f.name.len == 0 and f.kind != pfButton: return
  var g = f
  g.x0 = x; g.y0 = p.py(y + h); g.x1 = x + w; g.y1 = p.py(y)
  if g.name.len == 0:
    # (a name of its own in the whole document: the same name is the same field)
    var n = 1
    for q in p.doc.pages: n += q.fields.len
    g.name = "Button" & $n
  p.fields.add g

proc saveState*(p: PdfPage) =
  ## Remember colors, line styles, clipping and opacity (`restoreState`).
  p.ops.add "q\n"

proc restoreState*(p: PdfPage) =
  ## Back to what `saveState` remembered.
  p.ops.add "Q\n"

proc moveTo*(p: PdfPage; x, y: float) =
  ## Starts a new outline at `x`, `y` (then `lineTo`, `curveTo`...).
  p.ops.nums(x, p.py(y))
  p.ops.add " m\n"

proc lineTo*(p: PdfPage; x, y: float) =
  ## A straight line from the current point to `x`, `y`.
  p.ops.nums(x, p.py(y))
  p.ops.add " l\n"

proc curveTo*(p: PdfPage; c1x, c1y, c2x, c2y, x, y: float) =
  ## A cubic Bezier curve to `x`, `y` with the control points c1 and c2.
  p.ops.nums(c1x, p.py(c1y), c2x, p.py(c2y), x, p.py(y))
  p.ops.add " c\n"

proc closePath*(p: PdfPage) =
  ## Back to the outline's start with a straight line.
  p.ops.add "h\n"

proc rect*(p: PdfPage; x, y, w, h: float) =
  ## A rectangle outline (then `fill`, `stroke` or `clip`).
  p.ops.nums(x, p.py(y) - h, w, h)
  p.ops.add " re\n"

const kappa = 0.5522847498

proc ellipse*(p: PdfPage; cx, cy, rx, ry: float) =
  ## An ellipse outline centered on `cx`, `cy` (a circle when rx = ry).
  let ox = rx * kappa
  let oy = ry * kappa
  p.moveTo(cx + rx, cy)
  p.curveTo(cx + rx, cy + oy, cx + ox, cy + ry, cx, cy + ry)
  p.curveTo(cx - ox, cy + ry, cx - rx, cy + oy, cx - rx, cy)
  p.curveTo(cx - rx, cy - oy, cx - ox, cy - ry, cx, cy - ry)
  p.curveTo(cx + ox, cy - ry, cx + rx, cy - oy, cx + rx, cy)
  p.closePath()

proc roundRect*(p: PdfPage; x, y, w, h, r: float) =
  ## A rectangle outline with round corners of radius `r`.
  let r = clamp(r, 0.0, min(w, h) / 2)
  if r <= 0:
    p.rect(x, y, w, h)
    return
  let o = r * (1 - kappa)
  p.moveTo(x + r, y)
  p.lineTo(x + w - r, y)
  p.curveTo(x + w - o, y, x + w, y + o, x + w, y + r)
  p.lineTo(x + w, y + h - r)
  p.curveTo(x + w, y + h - o, x + w - o, y + h, x + w - r, y + h)
  p.lineTo(x + r, y + h)
  p.curveTo(x + o, y + h, x, y + h - o, x, y + h - r)
  p.lineTo(x, y + r)
  p.curveTo(x, y + o, x + o, y, x + r, y)
  p.closePath()

proc fill*(p: PdfPage; evenOdd = false) =
  ## Fills the outline drawn (nonzero winding, or even-odd).
  p.ops.add(if evenOdd: "f*\n" else: "f\n")

proc stroke*(p: PdfPage) =
  ## Draws the outline's lines.
  p.ops.add "S\n"

proc fillStroke*(p: PdfPage; evenOdd = false) =
  ## Fills the outline, then draws its lines.
  p.ops.add(if evenOdd: "B*\n" else: "B\n")

proc clip*(p: PdfPage; evenOdd = false) =
  ## What is drawn from now on shows only inside the outline (until
  ## `restoreState`).
  p.ops.add(if evenOdd: "W* n\n" else: "W n\n")

proc line*(p: PdfPage; x0, y0, x1, y1: float; color = color(0, 0, 0); width = 0.75) =
  ## A straight line in `color`, `width` points wide.
  p.saveState()
  p.strokeColor(color)
  p.lineWidth(width)
  p.moveTo(x0, y0)
  p.lineTo(x1, y1)
  p.stroke()
  p.restoreState()

proc box*(p: PdfPage; x, y, w, h: float; fill = Color(); stroke = Color(); width = 0.75) =
  ## A rectangle filled with `fill` and outlined with `stroke` (alpha 0:
  ## not filled / not outlined).
  if fill.a == 0 and stroke.a == 0: return
  p.saveState()
  if fill.a != 0: p.fillColor(fill)
  if stroke.a != 0:
    p.strokeColor(stroke)
    p.lineWidth(width)
  p.rect(x, y, w, h)
  if fill.a != 0 and stroke.a != 0: p.fillStroke()
  elif fill.a != 0: p.fill()
  else: p.stroke()
  p.restoreState()

proc link*(p: PdfPage; x, y, w, h: float; uri: string) =
  ## A link: a click on that part of the page opens `uri`.
  if uri.len == 0 or uri.len > 4096: return
  p.links.add PdfLink(x0: x, y0: p.py(y + h), x1: x + w, y1: p.py(y), uri: uri)

proc linkToPage*(p: PdfPage; x, y, w, h: float; page: int; top = 0.0) =
  ## A link within the document: a click on that part of the page goes to page `page` (1 the
  ## first), `top` points down from its top.
  if page < 1: return
  p.links.add PdfLink(x0: x, y0: p.py(y + h), x1: x + w, y1: p.py(y), page: page, top: top)

# ---- pictures --------------------------------------------------------------------------------------

proc imageIndex(p: PdfPage; b: Bitmap): int =
  ## (the picture stored once per document: its number)
  let d = p.doc
  let key = cast[uint64](b)              # (the same picture: stored once)
  var idx = d.imageOf.getOrDefault(key, -1)
  if idx < 0:
    var rgb = newStringOfCap(b.w * b.h * 3)
    var a = newString(b.w * b.h)
    var anyAlpha = false
    for i in 0 ..< b.w * b.h:
      let px = b.px[i]
      rgb.add char((px shr 16) and 0xFF)
      rgb.add char((px shr 8) and 0xFF)
      rgb.add char(px and 0xFF)
      let al = (px shr 24) and 0xFF
      a[i] = char(al)
      if al != 0xFF: anyAlpha = true
    d.images.add PdfImage(w: b.w, h: b.h, data: zlib(rgb), filter: "/FlateDecode",
                          colorSpace: "/DeviceRGB",
                          alpha: if anyAlpha: zlib(a) else: "")
    idx = d.images.high
    d.imageOf[key] = idx
    d.held.add b
  if idx notin p.imagesUsed: p.imagesUsed.add idx
  idx

proc image*(p: PdfPage; b: Bitmap; x, y, w, h: float) =
  ## The picture `b` stretched into the rectangle (stored once per
  ## document, however often it is used; transparency kept).
  if b == nil or b.w <= 0 or b.h <= 0 or b.px.len < b.w * b.h: return
  if b.w > 65535 or b.h > 65535: return
  let idx = p.imageIndex(b)
  p.ops.add "q\n"
  p.ops.nums(w, 0.0, 0.0, h, x, p.py(y) - h)
  p.ops.add " cm\n/Im" & $idx & " Do\nQ\n"

proc image*(p: PdfPage; b: Bitmap; topLeft, topRight, bottomLeft: (float, float)) =
  ## The picture `b` with its corners at these points (turned, slanted or
  ## stretched as they say; y down, as `image`'s rectangle is).
  if b == nil or b.w <= 0 or b.h <= 0 or b.px.len < b.w * b.h: return
  if b.w > 65535 or b.h > 65535: return
  let idx = p.imageIndex(b)
  let (blx, bly) = (bottomLeft[0], p.py(bottomLeft[1]))
  let (tlx, tly) = (topLeft[0], p.py(topLeft[1]))
  let (trx, try0) = (topRight[0], p.py(topRight[1]))
  p.ops.add "q\n"
  p.ops.nums(trx - tlx, try0 - tly, tlx - blx, tly - bly, blx, bly)
  p.ops.add " cm\n/Im" & $idx & " Do\nQ\n"

proc jpegImage*(p: PdfPage; data: string; x, y, w, h: float): bool {.discardable.} =
  ## A JPEG file's bytes put in as they are (no decoding, no loss), in the
  ## rectangle. False (and nothing drawn) when it is not a baseline or
  ## progressive JPEG in gray or RGB.
  if data.len < 4 or data[0] != '\xFF' or data[1] != '\xD8': return false
  let (iw, ih) = jpegSize(data)
  if iw <= 0 or ih <= 0: return false
  # the number of components, from the frame header
  var comps = 0
  var i = 2
  while i + 9 < data.len:
    if data[i] != '\xFF':
      inc i
      continue
    let m = ord(data[i + 1])
    if m in [0xC0, 0xC1, 0xC2]:
      comps = ord(data[i + 9])
      break
    if m == 0xD8 or m == 0xFF or m in 0xD0 .. 0xD7:
      i += (if m == 0xFF: 1 else: 2)
      continue
    i += 2 + ((ord(data[i + 2]) shl 8) or ord(data[i + 3]))
  if comps notin [1, 3]: return false
  let d = p.doc
  d.images.add PdfImage(w: iw, h: ih, data: data, filter: "/DCTDecode",
                        colorSpace: if comps == 1: "/DeviceGray" else: "/DeviceRGB")
  p.imagesUsed.add d.images.high
  p.ops.add "q\n"
  p.ops.nums(w, 0.0, 0.0, h, x, p.py(y) - h)
  p.ops.add " cm\n/Im" & $d.images.high & " Do\nQ\n"
  true

proc putImage(p: PdfPage; im: PdfImage; x, y, w, h: float) =
  let d = p.doc
  d.images.add im
  p.imagesUsed.add d.images.high
  p.ops.add "q\n"
  p.ops.nums(w, 0.0, 0.0, h, x, p.py(y) - h)
  p.ops.add " cm\n/Im" & $d.images.high & " Do\nQ\n"

proc alphaOf(b: Bitmap): string =
  ## (the alpha of `b`, compressed; "" when it is all opaque)
  var a = newString(b.w * b.h)
  var any = false
  for i in 0 ..< b.w * b.h:
    let v = (b.px[i] shr 24) and 0xFF
    a[i] = char(v)
    if v != 0xFF: any = true
  if any: zlib(a) else: ""

proc imageJpeg*(p: PdfPage; b: Bitmap; x, y, w, h: float; quality = 85) =
  ## The picture `b` in the rectangle, compressed as a JPEG of `quality`
  ## (small: for the screen and the web); its transparency kept losslessly.
  if b == nil or b.w <= 0 or b.h <= 0 or b.px.len < b.w * b.h: return
  p.putImage(PdfImage(w: b.w, h: b.h, data: encodeJpeg(b, quality = clamp(quality, 1, 100)),
                      filter: "/DCTDecode", colorSpace: "/DeviceRGB", alpha: alphaOf(b)), x, y, w, h)

proc imageCmyk*(p: PdfPage; iw, ih: int; cmyk: string; x, y, w, h: float; alpha = "") =
  ## A picture in printing inks: `cmyk` holds 4 bytes a pixel (cyan,
  ## magenta, yellow, black; 255 full ink), `iw` x `ih`, put in the
  ## rectangle losslessly. `alpha`: one byte a pixel ("" opaque).
  if iw <= 0 or ih <= 0 or cmyk.len < iw * ih * 4: return
  var a = ""
  if alpha.len >= iw * ih:
    var any = false
    for i in 0 ..< iw * ih:
      if alpha[i] != '\xFF':
        any = true
        break
    if any: a = zlib(alpha[0 ..< iw * ih])
  p.putImage(PdfImage(w: iw, h: ih, data: zlib(cmyk), filter: "/FlateDecode", colorSpace: "/DeviceCMYK",
                      alpha: a), x, y, w, h)

# ---- text --------------------------------------------------------------------------------------------

proc pdfFace*(bold, mono: bool; italic = false): FaceId =
  ## The face of a text style: FreeSans or FreeMono, in its bold, oblique
  ## or bold oblique.
  styled(if mono: fMono else: fSans, bold, italic)

proc pdfTextWidth*(s: string; size: float; bold = false; mono = false; rtl = -1; italic = false): float =
  ## How wide the line `s` is at `size` points, in points (as `text` writes
  ## it).
  if s.len == 0 or size.classify notin {fcNormal}: return 0
  float(widthEm(s, pdfFace(bold, mono, italic), rtl)) * size

proc pdfLineHeight*(size: float): float =
  ## The height of a line of text at `size` points, in points.
  float(lineFactor()) * size

proc codeOf(d: PdfDoc; face: FaceId; gid: uint16): tuple[font, code: int] =
  let key = (uint32(ord(face)) shl 16) or uint32(gid)
  let v = d.codes.getOrDefault(key, 0xFFFF'u16)
  if v != 0xFFFF'u16: return (int(v shr 8), int(v and 0xFF))
  var f = d.current[face]
  if f < 0 or d.fonts[f].gids.len >= 256:
    d.fonts.add T3Font(face: face)
    f = d.fonts.high
    d.current[face] = f
  let code = d.fonts[f].gids.len
  d.fonts[f].gids.add gid
  if d.fonts.len <= 255:
    d.codes[key] = uint16((f shl 8) or code)
  (f, code)

proc langOf(s: string): string =
  ## (the language the first letter of `s` says: "ar" Arabic, "he" Hebrew,
  ## "" another script, "-" no letter)
  for r in s.runes:
    let c = int(r)
    case strongDir($r)
    of 0: return ""
    of 1: return (if c in 0x0590 .. 0x05FF or c in 0xFB1D .. 0xFB4F: "he" else: "ar")
    else: discard
  "-"

proc readsBothWays(s: string): bool =
  ## (a line with right-to-left text in it, or direction controls: its
  ## glyphs do not stand in the order it is written)
  for r in s.runes:
    let c = int(r)
    if c in 0x0590 .. 0x08FF or c in 0xFB1D .. 0xFDFF or c in 0xFE70 .. 0xFEFC or
       c in 0x202A .. 0x202E or c in 0x2066 .. 0x2069 or c in 0x10800 .. 0x10FFF or
       c in 0x1E800 .. 0x1EFFF:
      return true

proc text*(p: PdfPage; x, y: float; s: string; size = 11.0; color = color(0, 0, 0);
           bold = false; italic = false; mono = false; rtl = -1): float {.discardable.} =
  ## Writes the line `s` with its top-left corner at `x`, `y`, `size`
  ## points high, and returns its width. Arabic letters are joined and
  ## right-to-left text is ordered (`rtl` 1 makes the line a right-to-left
  ## paragraph, 0 left-to-right, -1 from its first letter). `italic` is
  ## FreeSans Oblique (FreeMono Oblique).
  ##
  ## A line with Arabic or right-to-left text in it goes into the file with
  ## its text as written (`/ActualText`: in reading order, the letters
  ## themselves, a zero width non-joiner kept): a reader copies and
  ## searches it as it reads, not in the order its glyphs stand on the
  ## page. Each glyph maps back to its letters too, not their joined shapes.
  if s.len == 0 or size.classify notin {fcNormal} or size <= 0 or size > 2000: return 0
  let line = s.replace('\n', ' ').replace('\r', ' ')
  let run = shape(line, pdfFace(bold, mono, italic), rtl)
  if run.glyphs.len == 0: return float(run.width) * size
  let d = p.doc
  if d.firstLang == "-": d.firstLang = langOf(line)
  let actual = readsBothWays(line)
  if actual: p.ops.add "/Span << /ActualText " & pdfString(plainLetters(line)) & " >> BDC\n"
  let base = p.py(y + float(ascentFactor()) * size)
  p.ops.add "BT\n"
  p.fillColor(color)
  var curFont = -1
  var penX = 0.0                     # where the next glyph goes by the advances
  var lastY = 0'f32
  var inRun = false
  template endTj() =
    if inRun:
      p.ops.add ">] TJ\n"
      inRun = false
  for g in run.glyphs:
    let (fnt, code) = d.codeOf(g.face, g.gid)
    let gx = x + float(g.x) * size
    let gy = base + float(g.y) * size
    let f = face(g.face)
    let adv = float(f.advance(int(g.gid))) / float(f.unitsPerEm) * size
    if fnt != curFont:
      endTj()
      if fnt notin p.fontsUsed: p.fontsUsed.add fnt
      p.ops.add "/T" & $fnt & " "
      p.ops.num(size)
      p.ops.add " Tf\n"
      curFont = fnt
    let off = gx - penX
    if inRun and g.y == 0 and lastY == 0 and abs(off) < size * 4:
      if abs(off) > 0.0005 * size:
        # kerning, a tab, an icon's cell: an adjustment inside the run
        p.ops.add "> "
        p.ops.num(-off * 1000 / size)
        p.ops.add " <"
    else:
      endTj()
      p.ops.nums(1.0, 0.0, (if fauxStyle(g.face).italic: 0.2 else: 0.0), 1.0, gx, gy)
      p.ops.add " Tm\n[<"
      inRun = true
    p.ops.add toHex(code, 2)
    penX = gx + adv
    lastY = g.y
  endTj()
  p.ops.add "ET\n"
  if actual: p.ops.add "EMC\n"
  float(run.width) * size

proc subsetTtf*(data: string; keep: openArray[int]): string =
  ## The TrueType font with only glyphs `keep` drawn (and those they are
  ## made of) -- the others left empty, every glyph keeping its number: a
  ## small font to embed. The font as it is when it cannot be read.
  proc be16(i: int): int = (if i + 1 < data.len: (ord(data[i]) shl 8) or ord(data[i + 1]) else: 0)
  proc be32(i: int): int = (be16(i) shl 16) or be16(i + 2)
  if data.len < 12: return data
  let n = be16(4)
  var tabs: seq[tuple[tag: string; off, len: int]]
  for i in 0 ..< n:
    let e = 12 + 16 * i
    if e + 16 > data.len: return data
    tabs.add (data[e ..< e + 4], be32(e + 8), be32(e + 12))
  proc find(tag: string): int =
    for i, t in tabs:
      if t.tag == tag: return i
    -1
  let hi = find("head")
  let li = find("loca")
  let gi = find("glyf")
  let mi = find("maxp")
  if hi < 0 or li < 0 or gi < 0 or mi < 0: return data
  let numGlyphs = be16(tabs[mi].off + 4)
  let longLoca = be16(tabs[hi].off + 50) == 1
  proc gstart(g: int): int =
    if longLoca: be32(tabs[li].off + 4 * g) else: be16(tabs[li].off + 2 * g) * 2
  var want = newSeq[bool](numGlyphs)
  var todo = @[0]
  for g in keep:
    if g in 0 ..< numGlyphs: todo.add g
  while todo.len > 0:
    let g = todo.pop()
    if g < 0 or g >= numGlyphs or want[g]: continue
    want[g] = true
    let a = tabs[gi].off + gstart(g)
    let b = tabs[gi].off + gstart(g + 1)
    if b - a >= 10 and be16(a) >= 0x8000:
      # (a composite: its parts too)
      var at = a + 10
      while at + 4 <= b:
        let flags = be16(at)
        todo.add be16(at + 2)
        at += 4 + (if (flags and 1) != 0: 4 else: 2)
        if (flags and 8) != 0: at += 2
        elif (flags and 0x40) != 0: at += 4
        elif (flags and 0x80) != 0: at += 8
        if (flags and 0x20) == 0: break
  var glyf = ""
  var loca = newSeq[int](numGlyphs + 1)
  for g in 0 ..< numGlyphs:
    loca[g] = glyf.len
    if want[g]:
      let a = tabs[gi].off + gstart(g)
      let b = tabs[gi].off + gstart(g + 1)
      if b > a and b <= data.len: glyf.add data[a ..< b]
      while glyf.len mod 4 != 0: glyf.add '\0'
  loca[numGlyphs] = glyf.len
  var locaS = newString(4 * (numGlyphs + 1))
  for g, v in loca:
    for k in 0 .. 3: locaS[4 * g + k] = char((v shr (24 - 8 * k)) and 255)
  var head = data[tabs[hi].off ..< min(data.len, tabs[hi].off + tabs[hi].len)]
  if head.len >= 54:
    head[50] = '\0'
    head[51] = '\1'                       # (the glyph places as 32 bits)
    for k in 8 .. 11: head[k] = '\0'       # (checkSumAdjustment)
  # the font again: the same tables, glyf, loca and head new
  var bodies: seq[string]
  for t in tabs:
    bodies.add(case t.tag
               of "glyf": glyf
               of "loca": locaS
               of "head": head
               else: data[t.off ..< min(data.len, t.off + t.len)])
  result = data[0 ..< 12]
  var off = 12 + 16 * n
  var dir = ""
  var payload = ""
  for i, t in tabs:
    let body = bodies[i]
    var sum = 0'u32
    var k = 0
    while k < body.len:
      var v = 0'u32
      for q in 0 .. 3: v = (v shl 8) or (if k + q < body.len: uint32(ord(body[k + q])) else: 0'u32)
      sum += v
      k += 4
    dir.add t.tag
    for v in [sum, uint32(off + payload.len), uint32(body.len)]:
      for q in 0 .. 3: dir.add char((v shr (24 - 8 * q)) and 255)
    payload.add body
    while payload.len mod 4 != 0: payload.add '\0'
  result.add dir
  result.add payload

proc embedded(d: PdfDoc; f: Face): int =
  for i, e in d.embFonts:
    if e.face == f: return i
  d.embFonts.add EmbFont(face: f)
  d.embFonts.high

proc canEmbed*(f: Face): bool =
  ## The font can go into a PDF whole (a TrueType font with outlines) -- not a variable font
  ## at another weight than its default, whose file has its default outlines: that is drawn
  ## as its own outlines (Type 3).
  f != nil and not f.isInstance and fontData(f).len > 12 and
    fontData(f)[0 .. 3] in ["\x00\x01\x00\x00", "true"]

proc textRender*(p: PdfPage; mode: int) =
  ## How the next text is painted: 0 filled, 1 stroked, 2 both, 3 not at all.
  p.ops.add $clamp(mode, 0, 7) & " Tr\n"

proc glyphText*(p: PdfPage; f: Face; size: float; glyphs: openArray[tuple[gid: int; x, y: float; text: string]];
                hScale = 1.0; vScale = 1.0; shear = 0.0) =
  ## Glyphs of font `f` as text (the font embedded whole, the characters
  ## each stands for kept): each at `x`, `y` (its baseline, from the page's
  ## top left, points), `size` points, in the fill color set. A PDF editor
  ## finds, copies and edits it as text.
  if glyphs.len == 0 or size <= 0 or size.classify notin {fcNormal}: return
  let d = p.doc
  let fi = d.embedded(f)
  if fi notin p.embUsed: p.embUsed.add fi
  p.ops.add "BT\n/E" & $fi & " "
  p.ops.num(size)
  p.ops.add " Tf\n"
  for g in glyphs:
    if g.gid <= 0: continue
    if g.text.len > 0 and not d.embFonts[fi].used.hasKey(g.gid): d.embFonts[fi].used[g.gid] = g.text
    elif not d.embFonts[fi].used.hasKey(g.gid): d.embFonts[fi].used[g.gid] = ""
    d.embFonts[fi].widths[g.gid] = f.advance(g.gid)
    p.ops.nums(hScale, 0.0, shear * vScale, vScale, g.x, p.py(g.y))
    p.ops.add " Tm <" & toHex(g.gid, 4) & "> Tj\n"
  p.ops.add "ET\n"

# ---- the glyph outlines (TrueType glyf) ---------------------------------------------------------

type GlyfReader = object
  data: ptr string
  loca, glyf, numGlyphs: int
  longLoca: bool
  upem: int
  ok: bool

var
  readers: array[FaceId, GlyfReader]
  fontBytes: array[FaceId, string]

proc u8(r: GlyfReader; i: int): int {.inline.} =
  if i < 0 or i >= r.data[].len: 0 else: ord(r.data[][i])
proc u16(r: GlyfReader; i: int): int {.inline.} = (r.u8(i) shl 8) or r.u8(i + 1)
proc i16(r: GlyfReader; i: int): int {.inline.} =
  let v = r.u16(i)
  if v >= 0x8000: v - 0x10000 else: v
proc u32(r: GlyfReader; i: int): int {.inline.} = (r.u16(i) shl 16) or r.u16(i + 2)

proc reader(face: FaceId): ptr GlyfReader =
  let r = addr readers[face]
  if r.data == nil:
    fontBytes[face] = fontData(face)
    r.data = addr fontBytes[face]
    let n = r[].u16(4)
    var head, maxp = -1
    for i in 0 ..< min(n, 64):
      let e = 12 + 16 * i
      let tag = r.data[][e ..< min(e + 4, r.data[].len)]
      let off = r[].u32(e + 8)
      case tag
      of "head": head = off
      of "maxp": maxp = off
      of "loca": r.loca = off
      of "glyf": r.glyf = off
      else: discard
    r.ok = head > 0 and maxp > 0 and r.loca > 0 and r.glyf > 0
    if r.ok:
      r.upem = r[].u16(head + 18)
      r.longLoca = r[].i16(head + 50) == 1
      r.numGlyphs = r[].u16(maxp + 4)
  r

proc span(r: GlyfReader; g: int): (int, int) =
  if g < 0 or g >= r.numGlyphs: return (0, 0)
  if r.longLoca: (r.glyf + r.u32(r.loca + 4 * g), r.glyf + r.u32(r.loca + 4 * g + 4))
  else: (r.glyf + 2 * r.u16(r.loca + 2 * g), r.glyf + 2 * r.u16(r.loca + 2 * g + 2))

type GPoint = tuple[x, y: float; on: bool]

proc outline(r: GlyfReader; g: int; pts: var seq[GPoint]; ends: var seq[int];
             depth = 0; m = [1.0, 0, 0, 1, 0, 0]) =
  let (a, b) = r.span(g)
  if b - a < 10 or depth > 8 or a < 0 or b > r.data[].len or pts.len > 20000: return
  let n = r.i16(a)
  if n >= 0:
    let base = pts.len
    var p = a + 10
    var count = 0
    for i in 0 ..< n:
      let e = r.u16(p + 2 * i) + 1
      if e < count or e > 5000: return
      ends.add base + e
      count = e
    p += 2 * n
    p += 2 + r.u16(p)
    var flags = newSeq[int](count)
    var i = 0
    while i < count and p < b:
      let fl = r.u8(p)
      inc p
      flags[i] = fl
      inc i
      if (fl and 8) != 0:
        var rep = r.u8(p)
        inc p
        while rep > 0 and i < count:
          flags[i] = fl
          inc i
          dec rep
    var xs = newSeq[float](count)
    var v = 0
    for k in 0 ..< count:
      let fl = flags[k]
      if (fl and 2) != 0:
        let dd = r.u8(p)
        inc p
        v += (if (fl and 16) != 0: dd else: -dd)
      elif (fl and 16) == 0:
        v += r.i16(p)
        p += 2
      xs[k] = float(v)
    v = 0
    for k in 0 ..< count:
      let fl = flags[k]
      if (fl and 4) != 0:
        let dd = r.u8(p)
        inc p
        v += (if (fl and 32) != 0: dd else: -dd)
      elif (fl and 32) == 0:
        v += r.i16(p)
        p += 2
      let x = xs[k]
      let y = float(v)
      pts.add (m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5], (fl and 1) != 0)
  else:
    var p = a + 10
    var guard = 0
    while p + 4 <= b and guard < 64:
      inc guard
      let fl = r.u16(p)
      let sub = r.u16(p + 2)
      p += 4
      var dx, dy: float
      if (fl and 1) != 0:
        dx = float(r.i16(p)); dy = float(r.i16(p + 2)); p += 4
      else:
        dx = float(cast[int8](r.u8(p))); dy = float(cast[int8](r.u8(p + 1))); p += 2
      if (fl and 2) == 0: dx = 0; dy = 0
      var c = [1.0, 0, 0, 1]
      template f2d14(i: int): float = float(r.i16(i)) / 16384
      if (fl and 8) != 0:
        c[0] = f2d14(p); c[3] = c[0]; p += 2
      elif (fl and 0x40) != 0:
        c[0] = f2d14(p); c[3] = f2d14(p + 2); p += 4
      elif (fl and 0x80) != 0:
        c[0] = f2d14(p); c[1] = f2d14(p + 2); c[2] = f2d14(p + 4); c[3] = f2d14(p + 6)
        p += 8
      let k = [m[0] * c[0] + m[2] * c[1], m[1] * c[0] + m[3] * c[1],
               m[0] * c[2] + m[2] * c[3], m[1] * c[2] + m[3] * c[3],
               m[0] * dx + m[2] * dy + m[4], m[1] * dx + m[3] * dy + m[5]]
      r.outline(sub, pts, ends, depth + 1, k)
      if (fl and 0x20) == 0: break

proc glyphProc(face: FaceId; gid: int): string =
  ## The drawing of one glyph, in font units, for a Type 3 font.
  let f = typeset.face(face)
  let r = reader(face)
  let adv = f.advance(gid)
  let bb = f.bounds(gid)
  result.add $adv & " 0 " & $bb.x0 & " " & $bb.y0 & " " & $bb.x1 & " " & $bb.y1 & " d1\n"
  if not r.ok: return
  var pts: seq[GPoint]
  var ends: seq[int]
  r[].outline(gid, pts, ends)
  if pts.len == 0: return
  var start = 0
  proc pt(s: var string; x, y: float) =
    s.num(x)
    s.add ' '
    s.num(y)
  for e in ends:
    let n = e - start
    if n >= 2 and e <= pts.len:
      template P(i: int): GPoint = pts[start + i]
      var first: GPoint
      var k0 = 0
      var k1 = n
      if P(0).on:
        first = P(0); k0 = 1
      elif P(n - 1).on:
        first = P(n - 1); k1 = n - 1
      else:
        first = ((P(0).x + P(n - 1).x) / 2, (P(0).y + P(n - 1).y) / 2, true)
      var cx = first.x
      var cy = first.y
      result.pt(cx, cy)
      result.add " m\n"
      var ctrl: GPoint
      var hasCtrl = false
      template quad(qx, qy, ex, ey: float) =
        # a quadratic curve as the cubic PDF draws
        result.pt(cx + 2 / 3 * (qx - cx), cy + 2 / 3 * (qy - cy))
        result.add ' '
        result.pt(ex + 2 / 3 * (qx - ex), ey + 2 / 3 * (qy - ey))
        result.add ' '
        result.pt(ex, ey)
        result.add " c\n"
      for k in k0 ..< k1:
        let q = P(k)
        if q.on:
          if hasCtrl:
            quad(ctrl.x, ctrl.y, q.x, q.y)
            hasCtrl = false
          else:
            result.pt(q.x, q.y)
            result.add " l\n"
          cx = q.x
          cy = q.y
        else:
          if hasCtrl:
            let mx = (ctrl.x + q.x) / 2
            let my = (ctrl.y + q.y) / 2
            quad(ctrl.x, ctrl.y, mx, my)
            cx = mx
            cy = my
          ctrl = q
          hasCtrl = true
      if hasCtrl: quad(ctrl.x, ctrl.y, first.x, first.y)
      result.add "h\n"
    start = e
  result.add "f\n"

# ---- characters back from glyphs (for copying and searching) ------------------------------------

var unicodeOf: array[FaceId, Table[uint16, string]]
var unicodeDone: array[FaceId, bool]

proc gsubSources(f: Face): seq[tuple[made: int; src: seq[int]]] =
  ## The glyphs the font's GSUB makes and what each is made from (single,
  ## alternate and ligature substitutions; through an extension too): a
  ## glyph its map has no character for -- a joined or contextual shape --
  ## reads as the letters it stands for.
  let (gs, glen) = f.tableRange("GSUB")
  if gs < 0 or glen < 10: return
  let data = f.fontData
  proc u16(i: int): int = (if i >= 0 and i + 1 < data.len: (ord(data[i]) shl 8) or ord(data[i + 1]) else: 0)
  proc u32(i: int): int = (u16(i) shl 16) or u16(i + 2)
  proc covered(at: int): seq[int] =
    ## (a coverage table's glyphs, in their order)
    case u16(at)
    of 1:
      for i in 0 ..< min(u16(at + 2), 65536): result.add u16(at + 4 + 2 * i)
    of 2:
      for i in 0 ..< u16(at + 2):
        let r = at + 4 + 6 * i
        let (a, b) = (u16(r), u16(r + 2))
        if b >= a and b - a < 65536 and result.len < 65536:
          for g in a .. b: result.add g
    else: discard
  var made: seq[tuple[made: int; src: seq[int]]]
  proc sub(made: var seq[tuple[made: int; src: seq[int]]]; kind, at: int; depth = 0) =
    if made.len > 200_000: return
    case kind
    of 1:
      let cov = covered(at + u16(at + 2))
      if u16(at) == 1:
        let delta = u16(at + 4)
        for g in cov: made.add ((g + delta) and 0xFFFF, @[g])
      elif u16(at) == 2:
        for i, g in cov:
          if i < u16(at + 4): made.add (u16(at + 6 + 2 * i), @[g])
    of 3:
      let cov = covered(at + u16(at + 2))
      for i, g in cov:
        if i >= u16(at + 4): break
        let alt = at + u16(at + 6 + 2 * i)
        for k in 0 ..< u16(alt): made.add (u16(alt + 2 + 2 * k), @[g])
    of 4:
      let cov = covered(at + u16(at + 2))
      for i, g in cov:
        if i >= u16(at + 4): break
        let ls = at + u16(at + 6 + 2 * i)
        for k in 0 ..< u16(ls):
          let lig = ls + u16(ls + 2 + 2 * k)
          var src = @[g]
          for c in 1 ..< u16(lig + 2): src.add u16(lig + 4 + 2 * (c - 1))
          made.add (u16(lig), src)
    of 7:
      if depth == 0 and u16(at) == 1: sub(made, u16(at + 2), at + u32(at + 4), 1)
    else: discard
  let list = gs + u16(gs + 8)
  for li in 0 ..< u16(list):
    let lk = list + u16(list + 2 + 2 * li)
    for si in 0 ..< u16(lk + 4):
      sub(made, u16(lk), lk + u16(lk + 6 + 2 * si))
  made

proc textOf(face: FaceId; gid: uint16): string =
  ## The characters glyph `gid` of `face` stands for ("" none): from its map, else from what
  ## the font's substitutions made it of.
  if not unicodeDone[face]:
    unicodeDone[face] = true
    let f = typeset.face(face)
    const ranges = [(0x20, 0x7E), (0xA0, 0x24F), (0x250, 0x36F), (0x370, 0x52F),
                    (0x600, 0x6FF), (0x750, 0x77F), (0x8A0, 0x8FF), (0x2000, 0x206F),
                    (0x20A0, 0x20CF), (0x2100, 0x218F), (0x2190, 0x21FF), (0x2200, 0x22FF),
                    (0x2300, 0x23FF), (0x2500, 0x25FF), (0x2600, 0x27BF), (0xFB50, 0xFDFF),
                    (0xFE70, 0xFEFF), (0xE000, 0xF8FF)]
    for (a, b) in ranges:
      for cp in a .. b:
        let g = f.glyphOf(cp)
        if g != 0 and not unicodeOf[face].hasKey(uint16(g)):
          unicodeOf[face][uint16(g)] = $Rune(cp)
    # (a shape only the substitutions reach -- FreeSans's Arabic's contextual forms --: the
    # letters it is made from, a pass for each step of a chain)
    let made = gsubSources(f)
    for pass in 0 ..< 4:
      var more = false
      for (g, src) in made:
        if g <= 0 or g >= 65536 or unicodeOf[face].hasKey(uint16(g)): continue
        var t = ""
        for s in src:
          let u = unicodeOf[face].getOrDefault(uint16(s), "")
          if u.len == 0:
            t = ""
            break
          t.add u
        if t.len > 0:
          unicodeOf[face][uint16(g)] = t
          more = true
      if not more: break
  unicodeOf[face].getOrDefault(gid, "")

proc toUnicodeCMap(f: T3Font): string =
  result = "/CIDInit /ProcSet findresource begin\n12 dict begin\nbegincmap\n" &
    "/CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def\n" &
    "/CMapName /Adobe-Identity-UCS def\n/CMapType 2 def\n" &
    "1 begincodespacerange\n<00> <FF>\nendcodespacerange\n"
  var entries: seq[string]
  for code, gid in f.gids:
    let t = textOf(f.face, gid)
    if t.len == 0: continue
    # (an Arabic letter's joined shape maps to the letter itself, a ligature
    # to its letters: the text copied is the text, not its presentation forms)
    var u = ""
    for r in plainLetters(t).runes:
      let c = int(r)
      if c > 0xFFFF:
        u.add toHex(0xD800 + ((c - 0x10000) shr 10), 4) & toHex(0xDC00 + ((c - 0x10000) and 0x3FF), 4)
      else: u.add toHex(c, 4)
    entries.add "<" & toHex(code, 2) & "> <" & u & ">"
  var i = 0
  while i < entries.len:
    let n = min(100, entries.len - i)
    result.add $n & " beginbfchar\n"
    for k in i ..< i + n: result.add entries[k] & "\n"
    result.add "endbfchar\n"
    i += n
  result.add "endcmap\nCMapName currentdict /CMap defineresource pop\nend\nend\n"

# ---- writing the file -------------------------------------------------------------------------------

proc render*(d: PdfDoc): string =
  ## The document as the bytes of a PDF file (the same bytes for the same
  ## document: no dates or random ids in it).
  var objs: seq[string] = @["", "", ""]           # 1 catalog, 2 pages, 3 info
  proc put(objs: var seq[string]; body: string): int =
    objs.add body
    objs.len
  proc stream(dict, data: string; compress = true): string =
    if compress and data.len > 64:
      let z = zlib(data)
      "<< " & dict & " /Length " & $z.len & " /Filter /FlateDecode >>\nstream\n" & z &
        "\nendstream"
    else:
      "<< " & dict & " /Length " & $data.len & " >>\nstream\n" & data & "\nendstream"
  if d.pages.len == 0: discard d.addPage(A4)
  # fonts
  var fontObj: seq[int]
  for fi, f in d.fonts:
    let tf = typeset.face(f.face)
    let scale = 1.0 / float(max(1, tf.unitsPerEm))
    var procs = ""
    var widths = ""
    var diffs = "0"
    var x0, y0 = 1e9
    var x1, y1 = -1e9
    for code, gid in f.gids:
      let gp = objs.put(stream("", glyphProc(f.face, int(gid))))
      procs.add " /g" & $code & " " & $gp & " 0 R"
      widths.add " " & $tf.advance(int(gid))
      diffs.add " /g" & $code
      let bb = tf.bounds(int(gid))
      x0 = min(x0, float(bb.x0)); y0 = min(y0, float(bb.y0))
      x1 = max(x1, float(bb.x1)); y1 = max(y1, float(bb.y1))
    if x0 > x1:
      x0 = 0; y0 = 0; x1 = 0; y1 = 0
    let cmap = objs.put(stream("", toUnicodeCMap(f)))
    let sc = formatFloat(scale, ffDecimal, 10)
    let m = sc & " 0 0 " & sc & " 0 0"
    var bbox = ""
    bbox.nums(x0, y0, x1, y1)
    let fo = objs.put("<< /Type /Font /Subtype /Type3 /FontBBox [" & bbox & "] /FontMatrix [" &
                      m & "] /CharProcs <<" & procs & " >> /Encoding << /Type /Encoding " &
                      "/Differences [" & diffs & "] >> /FirstChar 0 /LastChar " &
                      $max(0, f.gids.high) & " /Widths [" & widths & " ] /Resources << >> " &
                      "/ToUnicode " & $cmap & " 0 R >>")
    fontObj.add fo
  # the fonts embedded whole (Type 0, TrueType outlines, Identity-H)
  var embObj: seq[int]
  for ei, e in d.embFonts:
    # (only the glyphs used: the font small; its glyphs keep their numbers)
    let data = subsetTtf(fontData(e.face), toSeq(e.widths.keys))
    let z = zlib(data)
    let ff = objs.put("<< /Length1 " & $data.len & " /Length " & $z.len &
                      " /Filter /FlateDecode >>\nstream\n" & z & "\nendstream")
    let upem = float(max(1, e.face.unitsPerEm))
    let k = 1000 / upem
    var name = (e.face.family & "-" & e.face.style).multiReplace((" ", ""), ("(", ""), (")", ""), ("/", ""))
    if name.len == 0 or name == "-": name = "Font"
    # (a subset's name: six capitals and a plus before it)
    var tag = ""
    for q in 0 ..< 6: tag.add char(ord('A') + (ei * 7 + q * 3 + name.len) mod 26)
    name = tag & "+" & name
    var bb = ""
    bb.nums(0.0, float(e.face.descent) * k, 1000.0, float(e.face.ascent) * k)
    let fd = objs.put("<< /Type /FontDescriptor /FontName /" & name & " /Flags 32 /FontBBox [" & bb &
                      "] /ItalicAngle 0 /Ascent " & $int(float(e.face.ascent) * k) & " /Descent " &
                      $int(float(e.face.descent) * k) & " /CapHeight " & $int(float(e.face.ascent) * k) &
                      " /StemV 80 /FontFile2 " & $ff & " 0 R >>")
    var gids = toSeq(e.widths.keys)
    gids.sort()
    var w = ""
    for g in gids: w.add " " & $g & " [" & $int(round(float(e.widths[g]) * k)) & "]"
    let cid = objs.put("<< /Type /Font /Subtype /CIDFontType2 /BaseFont /" & name &
                       " /CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >>" &
                       " /FontDescriptor " & $fd & " 0 R /CIDToGIDMap /Identity /DW 500 /W [" & w & " ] >>")
    var cmap = "/CIDInit /ProcSet findresource begin\n12 dict begin\nbegincmap\n" &
      "/CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def\n" &
      "/CMapName /Adobe-Identity-UCS def\n/CMapType 2 def\n" &
      "1 begincodespacerange\n<0000> <FFFF>\nendcodespacerange\n"
    var entries: seq[string]
    for g in gids:
      let t = e.used.getOrDefault(g, "")
      if t.len == 0: continue
      var u = ""
      for r in t.runes:
        let cp = int(r)
        if cp > 0xFFFF:
          let c = cp - 0x10000
          u.add toHex(0xD800 + (c shr 10), 4) & toHex(0xDC00 + (c and 0x3FF), 4)
        else: u.add toHex(cp, 4)
      entries.add "<" & toHex(g, 4) & "> <" & u & ">"
    var i = 0
    while i < entries.len:
      let n = min(100, entries.len - i)
      cmap.add $n & " beginbfchar\n"
      for k2 in i ..< i + n: cmap.add entries[k2] & "\n"
      cmap.add "endbfchar\n"
      i += n
    cmap.add "endcmap\nCMapName currentdict /CMap defineresource pop\nend\nend\n"
    let tu = objs.put(stream("", cmap))
    embObj.add objs.put("<< /Type /Font /Subtype /Type0 /BaseFont /" & name &
                        " /Encoding /Identity-H /DescendantFonts [" & $cid & " 0 R] /ToUnicode " & $tu & " 0 R >>")
  # pictures
  var imageObj: seq[int]
  for ii, im in d.images:
    var smask = ""
    if im.alpha.len > 0:
      let s = objs.put("<< /Type /XObject /Subtype /Image /Width " & $im.w & " /Height " & $im.h &
                       " /ColorSpace /DeviceGray /BitsPerComponent 8 /Filter /FlateDecode /Length " &
                       $im.alpha.len & " >>\nstream\n" & im.alpha & "\nendstream")
      smask = " /SMask " & $s & " 0 R"
    let io = objs.put("<< /Type /XObject /Subtype /Image /Width " & $im.w & " /Height " & $im.h &
                      " /ColorSpace " & im.colorSpace & " /BitsPerComponent 8 /Filter " &
                      im.filter & smask & " /Length " & $im.data.len & " >>\nstream\n" &
                      im.data & "\nendstream")
    imageObj.add io
  # spot inks: a Separation of their own each, printed in process inks where there is no plate
  var spotObj: seq[int]
  for sp in d.spots:
    var c1 = ""
    c1.nums(sp.cmyk[0], sp.cmyk[1], sp.cmyk[2], sp.cmyk[3])
    let fn = objs.put("<< /FunctionType 2 /Domain [0 1] /C0 [0 0 0 0] /C1 [" & c1 & "] /N 1 >>")
    var nm = ""
    for ch in sp.name:
      if ch in {'A'..'Z', 'a'..'z', '0'..'9', '-', '_', '.'}: nm.add ch
      else: nm.add "#" & toHex(ord(ch), 2)
    if nm.len == 0: nm = "Spot"
    spotObj.add objs.put("[/Separation /" & nm & " /DeviceCMYK " & $fn & " 0 R]")
  # pages, each with the fonts, pictures and opacities it uses
  proc resources(p: PdfPage): string =
    result = "<< /ProcSet [/PDF /Text /ImageB /ImageC]"
    if p.fontsUsed.len > 0 or p.embUsed.len > 0:
      result.add " /Font <<"
      for f in p.fontsUsed: result.add " /T" & $f & " " & $fontObj[f] & " 0 R"
      for f in p.embUsed: result.add " /E" & $f & " " & $embObj[f] & " 0 R"
      result.add " >>"
    if p.imagesUsed.len > 0:
      result.add " /XObject <<"
      for i in p.imagesUsed: result.add " /Im" & $i & " " & $imageObj[i] & " 0 R"
      result.add " >>"
    if p.alphasUsed.len > 0 or p.opUsed.card > 0:
      result.add " /ExtGState <<"
      for a in p.alphasUsed:
        var v = ""
        v.num(float(a) / 255)
        result.add " /GA" & $a & " << /Type /ExtGState /ca " & v & " /CA " & v & " >>"
      for k in p.opUsed:
        result.add " /OP" & $k & " << /Type /ExtGState /op " & $((k and 1) != 0) & " /OP " &
                   $((k and 2) != 0) & " /OPM 1 >>"
      result.add " >>"
    if p.spotsUsed.len > 0:
      result.add " /ColorSpace <<"
      for i in p.spotsUsed: result.add " /CS" & $i & " " & $spotObj[i] & " 0 R"
      result.add " >>"
    result.add " >>"
  var kids: seq[int]
  # (each page's object, known before: links and bookmarks go to them)
  for p in d.pages: kids.add objs.put("")
  proc dest(page: int; top: float): string =
    let k = clamp(page, 1, max(1, kids.len)) - 1
    var y = ""
    y.num(max(0.0, d.pages[k].h - top))
    "[" & $kids[k] & " 0 R /XYZ 0 " & y & " null]"
  # (an interactive PDF: its fields, the fonts their text is in)
  var formFields: seq[int]
  var helv, zadb = 0
  var radioParent: Table[string, int]
  var radioKids: Table[string, seq[int]]
  var radioOn: Table[string, string]
  var radioFlags: Table[string, int]
  proc pdfName(s: string): string =
    for ch in s:
      if ch in {'A'..'Z', 'a'..'z', '0'..'9', '-', '_', '.'}: result.add ch
      else: result.add "#" & toHex(ord(ch), 2)
    if result.len == 0: result = "On"
  proc rgbOf(c: Color): string =
    result = ""
    result.nums(float(c.r) / 255, float(c.g) / 255, float(c.b) / 255)
  proc fieldWidget(objs: var seq[string]; f: PdfField; pageObj, pi: int): int =
    if helv == 0:
      helv = objs.put("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>")
      zadb = objs.put("<< /Type /Font /Subtype /Type1 /BaseFont /ZapfDingbats >>")
    var r = ""
    r.nums(f.x0, f.y0, f.x1, f.y1)
    let w = f.x1 - f.x0
    let h = f.y1 - f.y0
    var bb = ""
    bb.nums(0.0, 0.0, w, h)
    let size = if f.size > 0: f.size else: 0.0
    var da = "/Helv "
    da.num(size)
    da.add " Tf " & rgbOf(f.color) & " rg"
    var flags = 0
    if f.readOnly: flags = flags or 1
    if f.required: flags = flags or 2
    var e = "<< /Type /Annot /Subtype /Widget /Rect [" & r & "] /P " & $pageObj & " 0 R /F 4"
    if f.tooltip.len > 0: e.add " /TU " & pdfString(f.tooltip)
    var mk = ""
    if f.back.a > 0: mk.add " /BG [" & rgbOf(f.back) & "]"
    mk.add " /BC [0.5 0.5 0.5]"
    template ap(body: string; font = 0): int =
      objs.put(stream("/Type /XObject /Subtype /Form /BBox [" & bb & "]" &
                      (if font > 0: " /Resources << /Font << /F " & $font & " 0 R >> >>" else: ""), body, false))
    var back = ""
    if f.back.a > 0:
      back = rgbOf(f.back) & " rg 0 0 "
      back.nums(w, h)
      back.add " re f\n"
    case f.kind
    of pfText, pfSignature:
      if f.kind == pfText:
        if f.multiline: flags = flags or 4096
        if f.password: flags = flags or 8192
        e.add " /FT /Tx /DA " & pdfString(da) & " /V " & pdfString(f.value)
      else: e.add " /FT /Sig"
      e.add " /MK <<" & mk & " >> /AP << /N " & $ap(back) & " 0 R >>"
    of pfCheck:
      let on = f.value.len > 0 and f.value.toLowerAscii notin ["off", "no", "false", "0"]
      let dac = "/ZaDb 0 Tf " & rgbOf(f.color) & " rg"
      var tick = back & "q BT /F "
      tick.num(max(4.0, h * 0.8))
      tick.add " Tf " & rgbOf(f.color) & " rg "
      tick.nums(w * 0.15, h * 0.2)
      tick.add " Td (4) Tj ET Q\n"
      let yes = ap(tick, zadb)
      let off = ap(back)
      e.add " /FT /Btn /DA " & pdfString(dac) & " /V /" & (if on: "Yes" else: "Off") & " /AS /" &
            (if on: "Yes" else: "Off") & " /MK <<" & mk & " /CA (4) >> /AP << /N << /Yes " & $yes &
            " 0 R /Off " & $off & " 0 R >> >>"
    of pfRadio:
      let ex = pdfName(if f.exportValue.len > 0: f.exportValue else: $(radioKids.getOrDefault(f.name).len + 1))
      let on = f.value.len > 0 and f.value.toLowerAscii notin ["off", "no", "false", "0"]
      var dot = back & "q BT /F "
      dot.num(max(4.0, h * 0.7))
      dot.add " Tf " & rgbOf(f.color) & " rg "
      dot.nums(w * 0.18, h * 0.22)
      dot.add " Td (l) Tj ET Q\n"
      let yes = ap(dot, zadb)
      let off = ap(back)
      if f.name notin radioParent:
        radioParent[f.name] = objs.put("")
        radioKids[f.name] = @[]
        formFields.add radioParent[f.name]
        radioFlags[f.name] = flags
      if on: radioOn[f.name] = ex
      e.add " /Parent " & $radioParent[f.name] & " 0 R /AS /" & (if on: ex else: "Off") & " /MK <<" & mk &
            " /CA (l) >> /AP << /N << /" & ex & " " & $yes & " 0 R /Off " & $off & " 0 R >> >>"
      let wo = objs.put(e & " >>")
      radioKids[f.name].add wo
      return wo
    of pfCombo, pfList:
      if f.kind == pfCombo: flags = flags or 131072
      var opt = ""
      for c in f.choices: opt.add " " & pdfString(c)
      e.add " /FT /Ch /DA " & pdfString(da) & " /Opt [" & opt & " ] /V " & pdfString(f.value) &
            " /MK <<" & mk & " >> /AP << /N " & $ap(back) & " 0 R >>"
    of pfButton:
      flags = flags or 65536
      var cap = back & "q BT /F "
      let cs = if size > 0: size else: max(6.0, min(h * 0.6, 14.0))
      cap.num(cs)
      cap.add " Tf " & rgbOf(f.color) & " rg "
      # (the caption in the middle, Helvetica's widths roughly)
      var tw = 0.0
      for ch in f.caption: tw += (if ch in {'i', 'l', 'j', 't', 'f', 'I', '.', ',', ' '}: 0.3 elif ch in {'m', 'w', 'M', 'W'}: 0.85 else: 0.56) * cs
      cap.nums(max(1.0, (w - tw) / 2), max(1.0, (h - cs * 0.7) / 2))
      var asc = ""
      for ch in f.caption:
        if ord(ch) < 128: asc.add ch
      cap.add " Td " & pdfString(asc) & " Tj ET Q\n"
      e.add " /FT /Btn /DA " & pdfString(da) & " /MK <<" & mk & " /CA " & pdfString(f.caption) &
            " >> /AP << /N " & $ap(cap, helv) & " 0 R >>"
      let act = f.action
      let low = act.toLowerAscii
      var a = ""
      if low in ["next", "prev", "previous", "first", "last", "print"]:
        let n = case low
                of "next": "NextPage"
                of "prev", "previous": "PrevPage"
                of "first": "FirstPage"
                of "last": "LastPage"
                else: "Print"
        a = "<< /S /Named /N /" & n & " >>"
      elif low.startsWith("page:"):
        let n = try: parseInt(act[5 .. ^1].strip) except ValueError: 0
        if n >= 1 and n <= kids.len: a = "<< /S /GoTo /D " & dest(n, 0) & " >>"
      elif low.startsWith("show:") or low.startsWith("hide:"):
        a = "<< /S /Hide /T " & pdfString(act[5 .. ^1]) & " /H " & $(low.startsWith("hide:")) & " >>"
      elif low == "reset": a = "<< /S /ResetForm >>"
      elif low.startsWith("submit:"):
        a = "<< /S /SubmitForm /F << /FS /URL /F " & pdfString(act[7 .. ^1]) & " >> /Flags 4 >>"
      elif act.len > 0 and act.len <= 4096: a = "<< /S /URI /URI " & pdfString(act) & " >>"
      if a.len > 0: e.add " /A " & a
    e.add " /T " & pdfString(f.name)
    if flags != 0: e.add " /Ff " & $flags
    result = objs.put(e & " >>")
    formFields.add result
  for pi, p in d.pages:
    let content = objs.put(stream("", p.ops))
    var annots = ""
    if p.links.len > 0:
      annots = " /Annots ["
      for l in p.links:
        var r = ""
        r.nums(l.x0, l.y0, l.x1, l.y1)
        let a = if l.page > 0 and l.page <= kids.len:
                  objs.put("<< /Type /Annot /Subtype /Link /Rect [" & r & "] /Border [0 0 0] /Dest " &
                           dest(l.page, l.top) & " >>")
                else:
                  objs.put("<< /Type /Annot /Subtype /Link /Rect [" & r &
                           "] /Border [0 0 0] /A << /S /URI /URI " & pdfString(l.uri) & " >> >>")
        annots.add " " & $a & " 0 R"
      annots.add " ]"
    # its form fields and buttons: widgets (one object a field; radio buttons: a group's)
    for f in p.fields:
      let w = fieldWidget(objs, f, kids[pi], pi)
      if w > 0:
        if annots.len == 0: annots = " /Annots [ ]"
        annots.insert(" " & $w & " 0 R", annots.len - 2)
    var box = ""
    box.nums(0.0, 0.0, p.w, p.h)
    var boxes = ""
    for (name, b) in [("TrimBox", p.trim), ("BleedBox", p.bleed)]:
      if b.w > 0 and b.h > 0:
        var r = ""
        r.nums(b.x, p.h - b.y - b.h, b.x + b.w, p.h - b.y)
        boxes.add " /" & name & " [" & r & "]"
    var more = ""
    if p.tags.len > 0: more.add " /StructParents " & $pi & " /Tabs /S"
    let t = p.transition
    if t.style.len > 0:
      let st = case t.style.toLowerAscii
               of "split": "Split"
               of "blinds": "Blinds"
               of "box": "Box"
               of "wipe": "Wipe"
               of "dissolve": "Dissolve"
               of "glitter": "Glitter"
               of "fly": "Fly"
               of "push": "Push"
               of "cover": "Cover"
               of "uncover": "Uncover"
               of "fade": "Fade"
               else: "R"
      var dur = ""
      dur.num(if t.duration > 0: min(t.duration, 60.0) else: 1.0)
      more.add " /Trans << /Type /Trans /S /" & st & " /D " & dur
      if st in ["Split", "Blinds"]: more.add " /Dm /" & (if t.vertical: "V" else: "H")
      if st in ["Split", "Box"]: more.add " /M /" & (if t.inward: "I" else: "O")
      if st in ["Wipe", "Glitter", "Fly", "Cover", "Uncover", "Push"]:
        let di = ((t.direction mod 360) + 360) mod 360
        let ok = if st == "Glitter": (if di in [0, 270, 315]: di else: 0)
                 else: (if di in [0, 90, 180, 270]: di else: 0)
        more.add " /Di " & $ok
      more.add " >>"
      if t.advance > 0:
        var a = ""
        a.num(min(t.advance, 3600.0))
        more.add " /Dur " & a
    objs[kids[pi] - 1] = "<< /Type /Page /Parent 2 0 R /MediaBox [" & box & "]" & boxes &
                         " /Resources " & resources(p) & " /Contents " & $content & " 0 R" & annots & more & " >>"
  var intents = ""
  if d.outputIntent.icc.len > 0 or d.outputIntent.name.len > 0:
    # (PDF/X: the printing condition the colors are for -- its profile
    # when there is one; else a condition registered at color.org by name)
    var dest = ""
    if d.outputIntent.icc.len > 0:
      let cmykProf = d.outputIntent.icc.len > 20 and d.outputIntent.icc[16 .. 19] == "CMYK"
      let prof = objs.put(stream("/N " & (if cmykProf: "4" else: "3"), d.outputIntent.icc))
      dest = " /DestOutputProfile " & $prof & " 0 R"
    let oi = objs.put("<< /Type /OutputIntent /S /GTS_PDFX /OutputConditionIdentifier " &
                      pdfString(if d.outputIntent.name.len > 0: d.outputIntent.name else: "Custom") &
                      " /OutputCondition " & pdfString(d.outputIntent.info) & " /Info " &
                      pdfString(d.outputIntent.info) & " /RegistryName (http://www.color.org)" & dest & " >>")
    intents = " /OutputIntents [" & $oi & " 0 R]"
  # the language (Arabic, Hebrew: the pages read right to left, as viewers
  # lay them out side by side)
  let lang = if d.lang.len > 0: d.lang elif d.firstLang != "-": d.firstLang else: ""
  var cat = ""
  if lang.len > 0: cat.add " /Lang " & pdfString(lang)
  if lang.len > 0 and lang.toLowerAscii.split('-')[0] in ["ar", "fa", "ur", "he", "yi", "ps", "sd", "ug", "ku", "dv"]:
    cat.add " /ViewerPreferences << /Direction /R2L >>"
  # the bookmarks: the outline readers list beside the pages, entries under entries by level
  if d.bookmarks.len > 0 and kids.len > 0:
    let root = objs.put("")
    let n = d.bookmarks.len
    var ids = newSeq[int](n)
    for k in 0 ..< n: ids[k] = objs.put("")
    var parent = newSeq[int](n)
    var levels = newSeq[int](n)
    var stack: seq[int]
    for k, bm in d.bookmarks:
      let lv = clamp(bm.level, 0, stack.len)
      stack.setLen(lv)
      levels[k] = lv
      parent[k] = if lv == 0: -1 else: stack[^1]
      stack.add k
    proc children(of0: int): seq[int] =
      for k in 0 ..< n:
        if parent[k] == of0: result.add k
    proc count(of0: int): int =
      for c in children(of0): result += 1 + count(c)
    for k, bm in d.bookmarks:
      let sibs = children(parent[k])
      let at = sibs.find(k)
      var e = "<< /Title " & pdfString(bm.title) & " /Parent " &
              $(if parent[k] < 0: root else: ids[parent[k]]) & " 0 R /Dest " & dest(bm.page, bm.top)
      if at > 0: e.add " /Prev " & $ids[sibs[at - 1]] & " 0 R"
      if at < sibs.high: e.add " /Next " & $ids[sibs[at + 1]] & " 0 R"
      let kidsOf = children(k)
      if kidsOf.len > 0:
        e.add " /First " & $ids[kidsOf[0]] & " 0 R /Last " & $ids[kidsOf[^1]] & " 0 R /Count " & $count(k)
      objs[ids[k] - 1] = e & " >>"
    let top = children(-1)
    objs[root - 1] = "<< /Type /Outlines /First " & $ids[top[0]] & " 0 R /Last " & $ids[top[^1]] &
                     " 0 R /Count " & $count(-1) & " >>"
    cat.add " /Outlines " & $root & " 0 R /PageMode /UseOutlines"
  # a tagged PDF: the structure -- each page's parts, in order, under the document's
  var anyTags = false
  for p in d.pages:
    if p.tags.len > 0: anyTags = true
  if anyTags:
    let root = objs.put("")
    let docElem = objs.put("")
    var kidsOf: seq[string]
    var parentTree = ""
    for pi, p in d.pages:
      if p.tags.len == 0: continue
      var arr = ""
      for t in p.tags:
        var e = "<< /Type /StructElem /S /" & t.kind.multiReplace((" ", ""), ("/", "")) & " /P " & $docElem &
                " 0 R /Pg " & $kids[pi] & " 0 R /K " & $t.mcid
        if t.alt.len > 0: e.add " /Alt " & pdfString(t.alt)
        if t.actual.len > 0: e.add " /ActualText " & pdfString(t.actual)
        if t.lang.len > 0: e.add " /Lang " & pdfString(t.lang)
        let eo = objs.put(e & " >>")
        kidsOf.add $eo & " 0 R"
        arr.add " " & $eo & " 0 R"
      parentTree.add " " & $pi & " [" & arr & " ]"
    objs[docElem - 1] = "<< /Type /StructElem /S /Document /P " & $root & " 0 R /K [" & kidsOf.join(" ") & "] >>"
    objs[root - 1] = "<< /Type /StructTreeRoot /K [" & $docElem & " 0 R] /ParentTree << /Nums [" & parentTree &
                     " ] >> /ParentTreeNextKey " & $d.pages.len & " >>"
    cat.add " /MarkInfo << /Marked true >> /StructTreeRoot " & $root & " 0 R"
  if d.displayTitle or anyTags:
    if "/ViewerPreferences" in cat: cat = cat.replace("/ViewerPreferences <<", "/ViewerPreferences << /DisplayDocTitle true")
    else: cat.add " /ViewerPreferences << /DisplayDocTitle true >>"
  # an interactive PDF: its form (a group of radio buttons: one field, its buttons its widgets)
  for name, parent in radioParent:
    objs[parent - 1] = "<< /FT /Btn /T " & pdfString(name) & " /Ff " & $(radioFlags[name] or 49152) &
                       " /V /" & radioOn.getOrDefault(name, "Off") & " /Kids [" &
                       radioKids[name].mapIt($it & " 0 R").join(" ") & "] >>"
  if formFields.len > 0:
    cat.add " /AcroForm << /Fields [" & formFields.mapIt($it & " 0 R").join(" ") &
            "] /NeedAppearances true /DA (/Helv 0 Tf 0 g) /DR << /Font << /Helv " & $helv &
            " 0 R /ZaDb " & $zadb & " 0 R >> >> >>"
  objs[0] = "<< /Type /Catalog /Pages 2 0 R" & intents & cat & " >>"
  objs[1] = "<< /Type /Pages /Kids [" & kids.mapIt($it & " 0 R").join(" ") & "] /Count " &
            $kids.len & " >>"
  var info = "<< /Producer (Retro Nim UI)"
  if d.title.len > 0: info.add " /Title " & pdfString(d.title)
  if d.author.len > 0: info.add " /Author " & pdfString(d.author)
  if d.subject.len > 0: info.add " /Subject " & pdfString(d.subject)
  if d.keywords.len > 0: info.add " /Keywords " & pdfString(d.keywords)
  if d.creator.len > 0: info.add " /Creator " & pdfString(d.creator)
  if d.pdfx.len > 0:
    info.add " /GTS_PDFXVersion " & pdfString(d.pdfx) & " /Trapped /False"
  info.add " >>"
  objs[2] = info
  # the file: header, objects, cross-reference table, trailer
  result = "%PDF-1.7\n%\xE2\xE3\xCF\xD3\n"
  var offsets = newSeq[int](objs.len)
  for i, o in objs:
    offsets[i] = result.len
    result.add $(i + 1) & " 0 obj\n" & o & "\nendobj\n"
  let xref = result.len
  result.add "xref\n0 " & $(objs.len + 1) & "\n0000000000 65535 f \n"
  for o in offsets: result.add align($o, 10, '0') & " 00000 n \n"
  result.add "trailer\n<< /Size " & $(objs.len + 1) & " /Root 1 0 R /Info 3 0 R >>\n" &
             "startxref\n" & $xref & "\n%%EOF\n"

proc save*(d: PdfDoc; path: string) =
  ## Writes the document to the file `path` (through a temporary file
  ## moved into place). Raises `IOError` or `OSError` when it cannot be
  ## written.
  let part = path & ".part"
  writeFile(part, d.render())
  try:
    moveFile(part, path)
  except OSError as e:
    removeFile(part)
    raise e
