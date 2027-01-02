## The drawing layer.
##
## Widgets record small commands (fills, text, dots, images) into layers.
## `present` rasterizes them into one software framebuffer -- only the tiles
## whose commands changed -- and hands those to uirelays' `blitRGBA`: the
## same pixels on every platform, nothing drawn or sent when nothing
## changed.

from rawsort import sort
from uirelays/target import androidApp   # (an APK, not a program in Termux)
import std/[tables, math, strutils, hashes, monotimes, times]
import threadstart
import uirelays/drivers/winimport   # (Windows' functions in the import table: winapi)
import std/unicode except strip   # (its strip cuts letters: docs/nim-bugs.md)
from std/os import getEnv, fileExists, removeFile, createDir, parentDir

when (defined(gcc) or defined(clang)) and not defined(retroSizeOnly):
  # (the loops over every pixel: compiled for speed even in an app built for
  # size, --opt:size -- they draw two to three times as fast so, for a few
  # kilobytes)
  {.localPassC: "-O3".}
from std/strutils import toLowerAscii, contains
from std/typetraits import distinctBase
import uirelays/[coords, screen]
import ttf, typeset, raster, parallel, simdkit, frameprof, lru, etc2dec
from busy import busyQuiet, busyStill, busyIsStill

proc hashF*(x: float): Hash {.inline.} =
  ## A float's hash from all its bits. (Nim's `hash(float)` keeps only the
  ## low 32 of them on a 32-bit system -- WebAssembly is one -- where 1.0,
  ## 1.5 and 2.0 hash alike: a cache keyed so would not see a new size.)
  hashWangYi1(cast[int64](x + 0.0))

proc hashFractions*[T](h: var Hash; x: T) =
  ## (0.99.58: `hashOf`'s) Every fraction in `x` -- itself, in a tuple, an object, a list -- mixed into `h` whole.
  when T is SomeFloat: h = h !& hashF(float(x))
  elif T is distinct: hashFractions(h, distinctBase(T)(x))
  elif T is tuple or T is object:
    for f in fields(x): hashFractions(h, f)
  elif T is seq or T is array:
    when typeof(x[low(x)]) isnot (SomeInteger | bool | char | enum | string | cstring | ref | ptr | pointer | proc):
      for v in x: hashFractions(h, v)

proc hashWhole*[T](x: T): Hash =
  ## (0.99.58: `hashOf` where an `int` has 32 bits) `hash(x)` and the fractions in it, all their bits.
  mixin hash
  result = hash(x)
  hashFractions(result, x)

template hashOf*(x: typed): Hash =
  ## (0.99.58) `hash(x)` that sees every fraction change on 32-bit systems too -- the browser, an older phone --, where
  ## Nim's own takes 10.0 and 10.5 for one (`hashF`): for a number kept to know whether something changed.
  when sizeof(Hash) >= 8: hash(x) else: hashWhole(x)

export typeset.textIsRtl, typeset.strongDir, typeset.setRtlInterface
export typeset.FontFallback, typeset.setFontFallback, typeset.fontFallback, typeset.systemFontsUsed,
       typeset.systemLettersDrawn

export coords.Rect, coords.rect, coords.Point, coords.point, coords.contains
export screen.Color, screen.color

const
  sansName = "FreeSans"
  serifName = "FreeSerif"
  monoName = "FreeMono"

type
  CmdKind = enum ckFill, ckDots, ckImage, ckSysText, ckLine, ckBitmap,
    ckVText, ckPath, ckPixIcon, ckAnts, ckTex, ckChecker, ckTurned,
    ckBlur, ckMaskSave, ckMaskCut, ckHole, ckMaterial, ckMesh
      ## (blur and the masks read what is drawn before them: `backdropBlur`, `beginMask`;
      ## ckMaterial, 0.99.11: the glass material's pane, its numbers in `pathArena`;
      ## ckMesh, 0.99.31: a picture over a mesh, its corners in `imgArena`)
  Cmd = object
    kind: CmdKind
    bold: bool
    flags: uint16         ## vector text: TextStyle bits
    mag: int32            ## image magnification
    size: float32         ## vector text: size in ems of the UI's text
    fine: int32           ## (0.99.59: the scrolled view it is in, drawn between two units: `beginFine`; 0 none)
    h: uint64             ## what it draws, hashed (for partial redraws)
    color: uint32         ## 0x00RRGGBB
    r: Rect               ## fill rect, text origin, dots rect, image dst
    clip: Rect
    a, b: int32           ## text: arena range -- image: pixel offset, width
    ch: uint64            ## what it draws besides where (`mixLast`): text, pixels (0.97)

  Icon* = object
    ## A small picture, 0xAARRGGBB per pixel; alpha 0 is transparent. Or,
    ## when `glyph` is set, a character of the icon font (see `nerdicons`)
    ## drawn in `tint`, filling a `w` x `h` box at any scale.
    w*, h*: int          ## size in logical pixels
    px*: seq[uint32]     ## the pixels, row by row (empty for a glyph)
    glyph*: string       ## a character of the icon font (empty for a picture)
    tint*: Color         ## the glyph's color

  TextStyle* = object
    ## How text looks. The default is the UI's regular text.
    bold*, italic*, mono*, underline*, strike*: bool
    rtl*: bool           ## a right-to-left paragraph (else: from the text)
    size*: float32       ## times the UI's text size (0 or 1: the same)
    serif*: bool         ## in the serif font (FreeSerif), whatever the UI's
    read*: bool          ## a paragraph's text (drawn in the UI's font: its cut for reading went
                         ## with Suhar App, 0.95)
    light*: bool         ## large numbers, a word drawn big (drawn in the UI's font: its light
                         ## cut went with Suhar App, 0.95)
    font*: uint8         ## (0.99.62) a font of the app's own (`appFont`'s number, 1 .. 8; 0: the UI's),
                         ## before `mono` and `serif`

  UiFont* = enum
    ## The font of the UI's text (see `setUiFont`).
    ufSans = sansName          ## FreeSans: GNU FreeFont's Helvetica-like sans, its Arabic
                               ## Sultan Al Isaiee's RetroSans, drawn for it (0.95)
    ufSerif = serifName        ## FreeSerif: GNU FreeFont's Times-like serif
    ufMono = monoName          ## FreeMono: GNU FreeFont's Courier-like monospaced font
    ufFile = "Font File"       ## a font from a file (`setUiFontFile`): one of the user's,
                               ## or the app's own (-d:retroAppFont)
    ufSystem = "System"        ## the system's own font (0.92, the default): Segoe UI on
                               ## Windows, San Francisco on macOS and iOS, the desktop's on
                               ## Linux, Roboto or the maker's on Android; where it can't be read
                               ## (a web page) FreeSans. A letter it has not drawn from FreeSans,
                               ## then the system's other fonts (`setFontFallback`, 0.99.40)

  BitmapFormat* = enum
    ## How a `Bitmap` keeps its pixels (0.99).
    bfArgb32     ## 0xAARRGGBB a pixel in `px` (the default: what every tool of the kit reads)
    bfRgb565     ## two bytes a pixel in `packed` (red 5 bits, green 6, blue 5, little-endian):
                 ## an opaque photo -- a poster, a backdrop -- in half the memory
    bfAlpha8     ## one byte a pixel in `packed`: how much of `ink` shows there -- a mask, a
                 ## shade, a shadow -- in a quarter of the memory
    bfEtc2       ## (0.99.22) ETC2 blocks in `packed`, half a byte a pixel, opaque: what the GPU
                 ## keeps as it is (`retroui/etc2`) -- an eighth of the memory there
    bfEtc2Alpha  ## (0.99.22) ETC2 with EAC alpha, a byte a pixel: a quarter

  Bitmap* {.acyclic.} = ref object     # (no cycles: ORC never walks them, 0.97)
    ## A picture of any size (a photo, a thumbnail), 0xAARRGGBB per pixel.
    ## Drawn scaled at the screen's full resolution. Call `changed` after
    ## editing `px` (with the rectangle that changed, when it is a part:
    ## only that part of the screen is drawn again). A bitmap of `bfRgb565` or `bfAlpha8`
    ## keeps its pixels in `packed` instead: for drawing (`drawBitmap`, `drawBitmapCover`);
    ## `toFormat(b, bfArgb32)` gives the kit's other tools one they read.
    w*, h*: int
    px*: seq[uint32]
    opaque*: bool        ## every pixel's alpha is 255 (drawn by copying)
    format*: BitmapFormat   ## (0.99) bfArgb32: `px`; the others: `packed`
    packed*: seq[byte]      ## (0.99) the pixels of bfRgb565 and bfAlpha8; bfEtc2's blocks (0.99.22)
    ink*: uint32            ## (0.99) bfAlpha8's color, 0xRRGGBB (black by default)
    stamp: uint64        ## any change
    whole: uint64        ## the last change of all of it
    dirty: Rect          ## what changed since the screen last showed it

const MaxLayers* = 4
  ## Drawing layers (0 the window, then popups, menus, tooltips: `setLayer`).

var
  layers: array[MaxLayers, seq[Cmd]]
  curLayer: int
  arena: string
  imgArena: seq[uint32]
  pathArena: seq[float32]
  frameBitmaps: seq[Bitmap]
  bitmapStamps: int      ## (atomic: worker threads make bitmaps too)
  clipStack: seq[Rect]
  curClip: Rect
  maskOpen: seq[tuple[layer: int; r, clip: Rect; corner: float32; saved: bool; flags: uint16; at: int]]
    ## (the masks begun and not ended: `beginMask`)
  fadeOpen: seq[tuple[layer, at, alpha: int; whole: bool]]
    ## (the fades begun and not ended: `beginFade`)
  fb: seq[uint32]
  fbMem: ptr UncheckedArray[uint32]   ## the frame's pixels: `fb`'s, or the
                                      ## window's own (`lockSurface`)
  fbSurface = false                   ## fbMem is the driver's buffer
  surfaceWanted = getEnv("RETRO_SURFACE") != "0"
    ## the window's own pixels used when the driver lends them
    ## ($RETRO_SURFACE=0: never -- to compare)
  fbW, fbH: int
  frameHash, shownHash: uint64
  clearColor: uint32
  screenPick: tuple[want, got: bool; x, y: int; c: uint32]
  framePick: tuple[want, got: bool; pic: Bitmap]   # (0.99.42: `readFramePicture`'s)
    ## (a pixel of the screen asked for: `readScreenPixel`)
  pxScale* = 1      ## device pixels per logical pixel
  unitPx* = 1       ## device pixels per driver coordinate unit
  zoom* = 1         ## driver coordinate units per logical pixel
  sysFonts: Table[(int, uint8), Font]     # (the system's font by its size, and bold and italic: `sysFontFor`)
  textEm = 12'f32       ## the UI's text size: logical pixels per em
  uiFontSel = ufSystem
    ## the UI's font (the system's, read when the app starts: FreeSans until then, and where it
    ## can't be read)
  systemFontIn = false
    ## (the system's font read into the font from a file's faces: `ufSystem` draws with them)
  baseStyle: TextStyle
    ## the style plain text is drawn in (`withTextStyle`; the default: the UI's)
  FontH* = 15           ## height of a line of the UI's text, logical pixels
  FontAscent* = 12      ## from a line's top to its baseline
  textLut: array[256, uint8]
    ## small text's coverage made a little darker (as it always was)

when defined(windows) and not defined(retroFake):
  proc SystemParametersInfoW(action, param: uint32; pv: pointer; winIni: uint32): int32 {.
    stdcall, winapi: "user32", importc.}

proc lettersAlways*(): bool =
  ## (Windows: the user asks for the access keys underlined always, not only while Alt is held:
  ## `accessLetters`)
  when defined(windows) and not defined(retroFake):
    var cues: int32 = 0
    result = SystemParametersInfoW(0x100A, 0, addr cues, 0) != 0 and cues != 0     # (SPI_GETKEYBOARDCUES)

proc screenStripsBgr(): bool =
  ## The screen's color strips are blue, green, red from the left (Windows
  ## knows it from ClearType's setting; elsewhere red, green, blue).
  when defined(windows) and not defined(retroFake):
    var order: uint32 = 1
    result = SystemParametersInfoW(0x2012, 0, addr order, 0) != 0 and order == 0
  result = result or getEnv("RETRO_TEXT") == "sharp-bgr"

var
  subpixelSel = getEnv("RETRO_TEXT") in ["sharp", "sharp-bgr"]
    ## text in the color strips (`setSubpixelText`): off unless asked for
  lcdBgr = screenStripsBgr()

const MaskSlots = 16384
var
  maskKeys: array[MaskSlots, uint64]   ## rendered glyphs, two places a glyph may be in
  maskSlots: array[MaskSlots, Mask]
  maskBytes: int                       ## (what the rendered glyphs kept take)
  maskSwept: uint32                    ## (the frame they were last let go of: once a frame)
  glyphCacheBudget* = 8 * 1024 * 1024
    ## The most memory the rendered glyphs are kept in: past it, those no frame drew lately are
    ## let go of (text in many sizes -- a zoom, a type tool -- holds no more than this). 0.15% of
    ## the device's memory, 4 to 8 MB (0.99.11).

proc forgetGlyphs() =
  ## The rendered glyphs let go of (another size, font or kind of text:
  ## none of them is drawn again -- their memory is not kept either).
  for k in maskKeys.mitems: k = 0
  for m in maskSlots.mitems:
    if m.a.len > 0: m = Mask()
  maskBytes = 0

proc pack(c: Color): uint32 {.inline.} =
  (c.r.uint32 shl 16) or (c.g.uint32 shl 8) or c.b.uint32

proc packText(c: Color): uint32 {.inline.} =
  ## (text's color: how much of it shows in the high byte, 0 all of it -- as a fill's, 0.99.50)
  pack(c) or (if c.a == 0 or c.a == 255: 0'u32 else: uint32(c.a) shl 24)

proc textShows(c: uint32): uint32 {.inline.} = (if c shr 24 == 0: 255'u32 else: c shr 24)

proc mix(h: var uint64; x: uint64) {.inline.} =
  h = (h xor x) * 0x9E3779B97F4A7C15'u64
  h = h xor (h shr 29)

proc mixRect(h: var uint64; r: Rect) {.inline.} =
  mix(h, cast[uint64](r.x) xor (cast[uint64](r.y) shl 32))
  mix(h, cast[uint64](r.w) xor (cast[uint64](r.h) shl 32))

proc union*(a, b: Rect): Rect =
  ## The smallest rectangle holding both.
  if a.w <= 0 or a.h <= 0: return b
  if b.w <= 0 or b.h <= 0: return a
  let x0 = min(a.x, b.x)
  let y0 = min(a.y, b.y)
  rect(x0, y0, max(a.x + a.w, b.x + b.w) - x0, max(a.y + a.h, b.y + b.h) - y0)

proc intersect*(a, b: Rect): Rect {.inline.} =
  ## The part of `a` that is also in `b` (0 wide or high when they do not
  ## meet).
  let x0 = max(a.x, b.x)
  let y0 = max(a.y, b.y)
  let x1 = min(a.x + a.w, b.x + b.w)
  let y1 = min(a.y + a.h, b.y + b.h)
  rect(x0, y0, max(0, x1 - x0), max(0, y1 - y0))


proc intersects*(a, b: Rect): bool =
  ## `a` and `b` share some room (rectangles of no size share none).
  a.w > 0 and a.h > 0 and b.w > 0 and b.h > 0 and
    a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h

proc inset*(r: Rect; d: int): Rect =
  ## `r` shrunk by `d` on every side (never below 0 wide or high).
  rect(r.x + d, r.y + d, max(0, r.w - 2*d), max(0, r.h - 2*d))

# ---- Recording --------------------------------------------------------------

var
  layerStack: seq[tuple[layer: int, clip: Rect, fine: int]]
  screenRect: Rect

# ---- a scrolled view between two units (0.99.59) -------------------------------------------------
#
# The layout is in whole units, two to four device pixels each on a phone; a page that glides or
# follows a finger by whole units goes in steps the eye sees. What a view draws between `beginFine`
# and `endFine` is put as many device pixels further on, each of its commands as it is: its text and
# shapes stay on whole pixels, cut at the view's own edge.

type FineGroup = object
  parent: int32
  dx, dy: int32            # (its own: device pixels)
  clip: Rect               # (the view: units, as the commands' clips are)
  mark: int                # (its layer's commands when it began)
  tx, ty: int32            # (with the views round it: `resolveFine`)
  view: Rect               # (... and where it shows, device pixels)
  h: uint64

var
  fineGroups: seq[FineGroup]      # (this frame's; the first is none)
  curFine = 0                     # (the one drawn in now; 0 none)
  fineLayer = 0                   # (... on this layer: a menu over it is where it always was)
  fineStack: seq[tuple[fine, layer, me: int; clip: Rect]]
  fineHeld = false                # (none begun now: `holdFine`)
  fineResolved = -1               # (the frame they were worked out for: `drawCount`)

proc holdFine(): tuple[fine: int; held: bool] =
  ## (a picture made in the middle of a frame: nothing in it between two units)
  result = (curFine, fineHeld)
  curFine = 0
  fineHeld = true

proc clearFine() =
  fineGroups.setLen(0)
  fineStack.setLen(0)
  curFine = 0

var drawCount = 0    # (frames begun: `beginDraw`)
var presentedDraw = -1   # (0.99.3: the frame last given to `present`: one being recorded is not)

proc beginDraw*(w, h: int; clear: Color) =
  ## Start a frame of `w` x `h` logical pixels.
  inc drawCount
  for l in layers.mitems: l.setLen(0)
  arena.setLen(0)
  imgArena.setLen(0)
  pathArena.setLen(0)
  frameBitmaps.setLen(0)
  clipStack.setLen(0)
  layerStack.setLen(0)
  maskOpen.setLen(0)
  fadeOpen.setLen(0)
  if fineGroups.len > 0: clearFine()
  curLayer = 0
  curClip = rect(0, 0, w, h)
  screenRect = curClip
  clearColor = pack(clear)
  frameHash = 0xcbf29ce484222325'u64
  mix(frameHash, clearColor)
  mix(frameHash, uint64(cast[uint32](textEm)) or (uint64(ord(uiFontSel)) shl 32))
  mixRect(frameHash, curClip)

proc setGround*(clear: Color) =
  ## (0.99.43) The frame's ground (`beginDraw`'s `clear`) changed while it is drawn: the scheme set
  ## after the frame began -- what nothing covers is drawn in the new one.
  let c = pack(clear)
  if c != clearColor:
    clearColor = c
    mix(frameHash, clearColor)

proc setLayer*(n: int) = curLayer = clamp(n, 0, MaxLayers - 1)
  ## Draw on layer `n` from now on (clip kept; see `pushLayer`).

proc pushLayer*(n: int) =
  ## Draw on layer `n` (a popup, a dialog) until `popLayer`, unclipped by
  ## the widgets around: a drop-down may reach out of a panel.
  layerStack.add (curLayer, curClip, curFine)
  curFine = 0
  curLayer = clamp(n, 0, MaxLayers - 1)
  curClip = screenRect

var layerPopped*: proc (depth: int) {.nimcall.}
  ## (0.99.16, the kit's: told after each `popLayer`, the layers still pushed -- `sheetScrim`'s
  ## sheet ends with its layer)

proc popLayer*() =
  ## Back to the layer (and clip) before the matching `pushLayer`.
  if layerStack.len > 0:
    let t = layerStack.pop()
    curLayer = t.layer
    curClip = t.clip
    curFine = t.fine
  else:
    curLayer = 0
  if layerPopped != nil: layerPopped(layerStack.len)

proc layerDepth*(): int = layerStack.len
  ## (0.99.16) How many layers are pushed now (`pushLayer`).
proc screenClip*(): Rect = screenRect
  ## What a pushed layer starts clipped to: the whole screen, or the box of
  ## a window drawn inside another (`windowBox`).
proc setScreenClip*(r: Rect) = screenRect = r
  ## The rectangle pushed layers are clipped to from now on (`screenClip`).
proc layer*(): int = curLayer
  ## The layer drawing goes to now.
proc clipRect*(): Rect = curClip
  ## The rectangle drawing is clipped to now.

proc pushClip*(r: Rect) =
  ## Clip drawing to `r` as well (inside the current clip) until `popClip`.
  clipStack.add curClip
  curClip = intersect(curClip, r)

proc endFine*(): bool {.discardable.}

proc resetClip*() =
  ## Back to the whole screen, forgetting every `pushClip`.
  while fineStack.len > 0: endFine()
  clipStack.setLen(0)
  curClip = screenRect

proc popClip*() =
  ## Back to the clip before the matching `pushClip`.
  if clipStack.len > 0: curClip = clipStack.pop()

var
  mirrorW* = 0
    ## > 0: the frame is drawn mirrored -- right to left, as an Arabic
    ## interface -- in a screen this wide (logical pixels); set by `core`.
  noMirror: seq[int]           # (the regions drawn as they are, moved over: how far)
  sideClip: Rect               # (the clip as it was before the first of them)

type DrawMark* = object
  ## Where the clip and layer stacks were (`drawMark`): what `drawRestore`
  ## goes back to when drawing stopped half way (a fault in a panel).
  clips, layers, fines, sides: int
  clip: Rect
  layer: int

proc drawMark*(): DrawMark =
  ## Where drawing is now (clips, layer): `drawRestore` goes back to it.
  DrawMark(clips: clipStack.len, layers: layerStack.len, clip: curClip, layer: curLayer, fines: fineStack.len,
           sides: noMirror.len)

proc drawRestore*(m: DrawMark) =
  ## The clips and layers pushed since `m` let go.
  if clipStack.len > m.clips: clipStack.setLen(m.clips)
  if layerStack.len > m.layers: layerStack.setLen(m.layers)
  if fineStack.len > m.fines:
    (curFine, fineLayer) = (fineStack[m.fines].fine, fineStack[m.fines].layer)
    fineStack.setLen(m.fines)
  if noMirror.len > m.sides: noMirror.setLen(m.sides)     # (0.99.59: else all after a fault in a text box was turned)
  curClip = m.clip
  curLayer = m.layer

proc cmdHash(c: Cmd): uint64 =
  result = 0x6a09e667f3bcc909'u64
  # (0.99.60: each in bits of its own. A shape's radius, a text's size lay over the color's alpha, the frame's width, the
  # second color and the flags -- `or` --, and what changed under them was the same number: nine in ten steps of a
  # small caption fading in were not drawn, nor a shaded button's other color; test_scenes, test_cmdhash)
  mix(result, uint64(ord(c.kind)) or (uint64(c.color) shl 8) or (uint64(c.bold) shl 40) or (uint64(c.flags) shl 48))
  mix(result, uint64(cast[uint32](c.mag)) or (uint64(cast[uint32](c.size)) shl 32))
  mixRect(result, c.r)
  mixRect(result, c.clip)

proc beginNoMirror*(area: Rect) =
  ## What is drawn from here to `endNoMirror` keeps its left and right (a
  ## picture and what is drawn over it, a text being edited): only moved to
  ## where `area` is in the mirrored frame.
  let over = if mirrorW > 0: mirrorW - 2 * area.x - area.w else: 0
  if mirrorW > 0 and noMirror.len == 0:
    # (0.99.59: the clip in force goes across, not over: a text box half out of a view scrolled sideways was cut at
    # its other end)
    sideClip = curClip
    curClip.x = mirrorW - curClip.x - curClip.w - over
  noMirror.add over

proc endNoMirror*() =
  ## Ends `beginNoMirror`.
  if noMirror.len == 0: return
  noMirror.setLen(noMirror.len - 1)
  if noMirror.len == 0 and mirrorW > 0: curClip = sideClip

proc mirrorsNow*(): bool {.inline.} =
  ## (0.99.59) Whether what is drawn here goes across the window -- a right-to-left interface, outside `beginNoMirror`:
  ## for words drawn a piece at a time, whose pieces are then placed from the other end.
  mirrorW > 0 and noMirror.len == 0

template unmirrored*(area: Rect; body: untyped) =
  ## (0.99.49) `body` drawn as it is where `area` is, in a right-to-left interface too: a check mark, a
  ## clock, a logo -- what a mirror would turn into another sign. Within `beginNoMirror` nothing more.
  if true:
    let across = mirrorsNow()
    if across: beginNoMirror(area)
    body
    if across: endNoMirror()

proc mirrorRect(r: var Rect) {.inline.} =
  if noMirror.len > 0: r.x += noMirror[^1]
  else: r.x = mirrorW - r.x - r.w

proc onScreenRect*(r: Rect): Rect =
  ## Where `r` of the layout is on the screen: the same, or across it in a right-to-left
  ## interface (a system view laid where a control is: 0.99).
  result = r
  if mirrorW > 0: mirrorRect(result)

proc mirrorCmd(c: var Cmd) =
  ## (a command drawn in the mirrored frame)
  case c.kind
  of ckLine:
    if noMirror.len > 0:
      c.r.x += noMirror[^1]
      c.r.w += noMirror[^1]           # (x2)
    else:
      c.r.x = mirrorW - 1 - c.r.x
      c.r.w = mirrorW - 1 - c.r.w
  of ckPath:
    let dx = if noMirror.len > 0: float32(noMirror[^1]) else: 0'f32
    var i = c.a.int
    while i < c.a.int + c.b.int and i < pathArena.len:
      let x = pathArena[i]
      if x == x:
        pathArena[i] = if noMirror.len > 0: x + dx else: float32(mirrorW) - x
      i += 2
    mirrorRect(c.r)
  of ckAnts:
    if noMirror.len > 0:
      c.r.x += noMirror[^1]
      if c.a.int < imgArena.len:
        imgArena[c.a.int] = cast[uint32](cast[int32](imgArena[c.a.int]) + int32(noMirror[^1] * max(1, pxScale)))
    else: mirrorRect(c.r)
  of ckTex, ckChecker:
    # (where they go is in device pixels, after the picture's key -- its x and width -- or
    # as the checkerboard's corners and the squares' start: moved, or mirrored, as `r`; a
    # picture is not turned round)
    let s = max(1, pxScale)
    let i = c.a.int + (if c.kind == ckTex: 2 else: 0)
    if c.a.int + 4 < imgArena.len:
      template at(j: int): int32 = cast[int32](imgArena[j])
      template put(j: int; v: int32) = imgArena[j] = cast[uint32](v)
      if noMirror.len > 0:
        let dx = int32(noMirror[^1] * s)
        put(i, at(i) + dx)
        if c.kind == ckChecker:
          put(i + 2, at(i + 2) + dx)
          put(i + 4, at(i + 4) + dx)
      else:
        let m = int32(mirrorW * s)
        if c.kind == ckTex: put(i, m - at(i) - at(i + 2))
        else:
          let x0 = at(i)
          put(i, m - at(i + 2))
          put(i + 2, m - x0)
          put(i + 4, m - at(i + 4))
    mirrorRect(c.r)
  of ckTurned:
    # (0.99.50, Naqra's 2: its middle goes across as its box does -- it stayed, and the picture was cut
    # off by its own box --; the picture is not turned round, as no picture is)
    let s = float32(max(1, pxScale))
    let x = cast[float32](imgArena[c.a])
    imgArena[c.a] = cast[uint32](if noMirror.len > 0: x + float32(noMirror[^1]) * s else: float32(mirrorW) * s - x)
    mirrorRect(c.r)
  of ckMesh:
    # (0.99.31: the mesh moved where its box goes, as a picture is -- not turned round)
    let s = float32(max(1, pxScale))
    let dx = if noMirror.len > 0: float32(noMirror[^1]) * s
             else: float32(mirrorW - 2 * c.r.x - c.r.w) * s
    let n = int(imgArena[c.a] + 1) * int(imgArena[c.a + 1] + 1)
    for k in 0 ..< n:
      let i = c.a.int + 2 + k * 5
      imgArena[i] = cast[uint32](cast[float32](imgArena[i]) + dx)
    mirrorRect(c.r)
  else: mirrorRect(c.r)
  if c.kind notin {ckFill, ckHole} and c.clip.w > 0: mirrorRect(c.clip)

proc add(c: sink Cmd) =
  # (0.99.53: hashed where it is kept, not copied for it)
  let l = addr layers[curLayer]
  l[].add c
  let p = addr l[][^1]
  if mirrorW > 0: mirrorCmd(p[])
  if curFine != 0 and curLayer == fineLayer: p.fine = int32(curFine)
  p.h = cmdHash(p[])
  mix(frameHash, p.h xor (uint64(curLayer) shl 61))

# ---- a part of the frame recorded, drawn again as it was (`memo`, 0.97) ---------------------------

type
  RecordMark* = object
    ## (where a recording started: the commands and the data they point at so far)
    layerLens: array[MaxLayers, int]
    layer: int
    text, img, path, bmps: int
    clip: Rect
    mirror: int
  Recording* = object
    ## The drawing commands a part of a frame made, with what they draw (text, pixels, paths,
    ## pictures): drawn again by `replay` without running the code that made them.
    ok*: bool
    cmds: seq[Cmd]
    text: string
    img: seq[uint32]
    path: seq[float32]
    bmps: seq[tuple[b: Bitmap; stamp: uint64]]
    clip: Rect
    layer, mirror: int
    text0, img0, path0, bmps0: int

proc beginRecording*(): RecordMark =
  ## Marks where a part of the frame starts (`endRecording` takes what it drew).
  for i in 0 ..< MaxLayers: result.layerLens[i] = layers[i].len
  result.layer = curLayer
  result.text = arena.len
  result.img = imgArena.len
  result.path = pathArena.len
  result.bmps = frameBitmaps.len
  result.clip = curClip
  result.mirror = mirrorW

proc endRecording*(m: RecordMark): Recording =
  ## What was drawn since `m`, to be drawn again with `replay`; `ok` false when it cannot be --
  ## it drew on another layer (a menu), blurred or masked what was under it, or used data drawn
  ## before it.
  result.clip = m.clip
  result.layer = m.layer
  result.mirror = m.mirror
  if curLayer != m.layer or curClip != m.clip: return
  for i in 0 ..< MaxLayers:
    if i != m.layer and layers[i].len != m.layerLens[i]: return
  let L = addr layers[m.layer]
  if L[].len < m.layerLens[m.layer]: return
  for i in m.layerLens[m.layer] ..< L[].len:
    let c = L[][i]
    case c.kind
    of ckBlur, ckMaskSave, ckMaskCut: return
    of ckSysText, ckVText:
      if c.a < m.text: return
    of ckImage, ckAnts, ckTex, ckChecker:
      if c.a < m.img: return
    of ckPath, ckMaterial:
      if c.a < m.path: return
    of ckBitmap:
      if c.a < m.bmps: return
    of ckTurned, ckMesh:
      if c.a < m.img or c.b < m.bmps: return
    else: discard
    result.cmds.add c
  result.text = arena[m.text ..< arena.len]
  result.img = imgArena[m.img ..< imgArena.len]
  result.path = pathArena[m.path ..< pathArena.len]
  for i in m.bmps ..< frameBitmaps.len: result.bmps.add (frameBitmaps[i], frameBitmaps[i].stamp)
  result.text0 = m.text
  result.img0 = m.img
  result.path0 = m.path
  result.bmps0 = m.bmps
  result.ok = true

proc replay*(rec: Recording): bool =
  ## `rec`'s commands drawn again here, as they were -- false (nothing drawn) when they cannot
  ## be: another clip, another layer, mirrored otherwise, or a picture in them changed.
  if not rec.ok or curLayer != rec.layer or curClip != rec.clip or mirrorW != rec.mirror: return
  for (b, st) in rec.bmps:
    if b.stamp != st: return
  let dt = int32(arena.len - rec.text0)
  let di = int32(imgArena.len - rec.img0)
  let dp = int32(pathArena.len - rec.path0)
  let db = int32(frameBitmaps.len - rec.bmps0)
  arena.add rec.text
  imgArena.add rec.img
  pathArena.add rec.path
  for (b, st) in rec.bmps:
    frameBitmaps.add b
    mix(frameHash, st)
  for c0 in rec.cmds:
    var c = c0
    case c.kind
    of ckSysText, ckVText: c.a += dt
    of ckImage, ckAnts, ckTex, ckChecker: c.a += di
    of ckPath, ckMaterial: c.a += dp
    of ckBitmap: c.a += db
    of ckTurned, ckMesh:
      c.a += di
      c.b += db
    else: discard
    c.fine = if curLayer == fineLayer: int32(curFine) else: 0
    mix(frameHash, c.h xor (uint64(curLayer) shl 61))
    layers[curLayer].add c
  true

proc beginFine*(dx, dy: int): bool =
  ## (0.99.59) What is drawn from here to `endFine`, on this layer, is put `dx`, `dy` device pixels further on
  ## (less than a unit): the content of a view that scrolls, between two whole units of the layout. The
  ## view is the clip now (`pushClip` before it): its content is drawn a unit past it, and cut at its edge.
  ## False, and nothing to end: no way to go, or a screen of one pixel a unit.
  let outer = if curLayer == fineLayer: curFine else: 0
  if pxScale <= 1 or fineHeld or (dx == 0 and dy == 0) or curClip.w <= 0 or curClip.h <= 0: return false
  if fineGroups.len == 0: fineGroups.add FineGroup()
  var g = FineGroup(parent: int32(outer), dx: int32(if mirrorW > 0 and noMirror.len == 0: -dx else: dx), dy: int32(dy),
                    clip: curClip, mark: layers[curLayer].len)
  if mirrorW > 0: mirrorRect(g.clip)
  fineStack.add (curFine, fineLayer, fineGroups.len, curClip)
  curFine = fineGroups.len
  fineLayer = curLayer
  fineGroups.add g
  let (gx, gy) = (ord(dx != 0), ord(dy != 0))
  curClip = rect(curClip.x - gx, curClip.y - gy, curClip.w + 2 * gx, curClip.h + 2 * gy)
  true

proc endFine*(): bool {.discardable.} =
  ## Ends what `beginFine` began (when it said true); true when it goes so. A view with something in it that is tied
  ## to its place on the screen -- a hole over a video or a page of the system's, a checkerboard, a dotted line, the
  ## system's own text -- goes by whole units, as before.
  if fineStack.len == 0: return
  let was = fineStack.pop()
  template g: untyped = fineGroups[was.me]
  const tied = {ckChecker, ckAnts, ckHole, ckDots, ckSysText}
  result = true
  for i in g.mark ..< layers[fineLayer].len:
    if layers[fineLayer][i].kind in tied:
      result = false
      break
  if not result:
    g.dx = 0
    g.dy = 0
    # (cut at the view's own edge again: what is drawn a unit past it is cut there as the frame is shown, but these)
    for i in g.mark ..< layers[fineLayer].len:
      template c: untyped = layers[fineLayer][i]
      if c.kind in tied:
        if c.kind == ckHole: c.r = intersect(c.r, g.clip) else: c.clip = intersect(c.clip, g.clip)
        c.h = cmdHash(c)
        mix(c.h, c.ch)
        mix(frameHash, c.h)
  curFine = was.fine
  fineLayer = was.layer
  curClip = was.clip

proc fineOn*(): bool {.inline.} = curFine != 0 and curLayer == fineLayer
  ## (0.99.59) What is drawn now is in a view between two units (`beginFine`).

proc putFineBy*(k: int): int =
  ## (`staysPut`'s: the view drawn in set to `k`, 0 none; the one it was)
  result = curFine
  curFine = k

template staysPut*(body: untyped) =
  ## (0.99.59) What `body` draws in a view that scrolls keeps its place on the screen: a head that stays at the
  ## view's top while its rows go under it, a letter over a list. (The rest of the view goes by the screen's own
  ## pixels, `fineScroll`: without this it would shake by one or two of them.)
  block:
    let fineWas = putFineBy(0)
    body
    discard putFineBy(fineWas)

proc fineHash(c: var Cmd) {.inline.} =
  ## (where its view put it, in what tells its tiles from the last frame's)
  c.h = c.h xor (fineGroups[c.fine].h * 0x9E3779B97F4A7C15'u64)

proc resolveFine() =
  ## (once a frame, before it is compared with the last: where each view's content goes, and the edge it is cut at)
  if fineGroups.len <= 1 or fineResolved == drawCount: return
  fineResolved = drawCount
  let s = pxScale
  for i in 1 ..< fineGroups.len:
    template g: untyped = fineGroups[i]
    let p = fineGroups[g.parent]                # (made before it)
    g.tx = g.dx + p.tx
    g.ty = g.dy + p.ty
    g.view = rect(g.clip.x * s + p.tx, g.clip.y * s + p.ty, g.clip.w * s, g.clip.h * s)
    if g.parent != 0: g.view = intersect(g.view, p.view)
    g.h = 0x51afd7ed558ccd4d'u64
    mix(g.h, uint64(cast[uint32](g.tx)) or (uint64(cast[uint32](g.ty)) shl 32))
    mixRect(g.h, g.view)
    mix(frameHash, g.h)
  for l in 0 ..< MaxLayers:
    for c in layers[l].mitems:
      if c.fine != 0: fineHash(c)

template fineMove(c: Cmd; r: Rect): Rect =
  ## (device rectangle `r` of a command where its view puts it)
  if c.fine == 0: r else: rect(r.x + fineGroups[c.fine].tx, r.y + fineGroups[c.fine].ty, r.w, r.h)

template fineBox(c: Cmd; r: Rect): Rect =
  ## (device rectangle `r` of a command where its view puts it, cut at the view's edge)
  if c.fine == 0: r
  else:
    let g = addr fineGroups[c.fine]
    intersect(rect(r.x + g.tx, r.y + g.ty, r.w, r.h), g.view)

proc cmdMark*(): int =
  ## How many drawing commands the current layer has so far (to mark where
  ## a part of the frame starts and ends, see `reorderSpans`).
  layers[curLayer].len

proc reorderSpans*(spans: openArray[tuple[a, b: int]]; order: openArray[int]) =
  ## Overlapping windows: the commands of the current layer in `spans`
  ## (each `a ..< b`, in recording order, not overlapping) are drawn in
  ## `order` (indices into `spans`, the last on top), after whatever was
  ## drawn between them.
  if spans.len < 2 or order.len == 0: return
  let L = addr layers[curLayer]
  let a0 = spans[0].a
  let b1 = spans[^1].b
  if a0 < 0 or b1 > L[].len or a0 >= b1: return
  # (0.99.59: drawn in that order already, nothing between them: nothing to move)
  block:
    var asIs = order.len == spans.len
    for j in 0 ..< spans.len:
      if not asIs: break
      asIs = order[j] == j and (j == 0 or spans[j].a == spans[j - 1].b)
    if asIs: return
  # (0.99.16: its two lists' room kept -- a card of glass behind its words drawn every frame
  # allocated them)
  var inSpan {.global.}: seq[bool]
  var outCmds {.global.}: seq[Cmd]
  inSpan.setLen(0)
  inSpan.setLen(b1 - a0)
  outCmds.setLen(0)
  for s in spans:
    if s.a < a0 or s.b > b1 or s.a > s.b: return
    for i in s.a ..< s.b: inSpan[i - a0] = true
  # (an order that drops or repeats a span: left as it was -- checked before any is moved)
  var n = 0
  for i in a0 ..< b1:
    if not inSpan[i - a0]: inc n
  for j, k in order:
    if k notin 0 .. spans.high: continue
    for j2 in 0 ..< j:
      if order[j2] == k: return
    n += spans[k].b - spans[k].a
  if n != b1 - a0: return
  # (moved, not copied: a command's text goes with it)
  for i in a0 ..< b1:
    if not inSpan[i - a0]: outCmds.add move(L[][i])
  for k in order:
    if k in 0 .. spans.high:
      for i in spans[k].a ..< spans[k].b: outCmds.add move(L[][i])
  for i in 0 ..< outCmds.len: L[][a0 + i] = move(outCmds[i])

proc clipSpan*(a, b: int; r: Rect) =
  ## The commands `a ..< b` of the current layer (`cmdMark`) kept inside `r` as well: a part of
  ## the frame drawn in full, shown only as far as `r` reaches -- a menu growing out of its
  ## button as it opens.
  let L = addr layers[curLayer]
  if a < 0 or b > L[].len or a >= b: return
  var cr = r
  if mirrorW > 0: cr.x = mirrorW - cr.x - cr.w
  for i in a ..< b:
    if L[][i].kind == ckFill:
      # (a fill is cut to its clip as it is made: the rectangle itself)
      let r2 = intersect(L[][i].r, cr)
      L[][i].r = if r2.w > 0 and r2.h > 0: r2 else: Rect()
    else: L[][i].clip = intersect(L[][i].clip, cr)
    L[][i].h = cmdHash(L[][i])
    mix(L[][i].h, L[][i].ch)          # (0.99.44: its text or shape too, not only where it is)
    mix(frameHash, L[][i].h)

proc noteState*(v: uint64) =
  ## Mixes `v` into what tells this frame from the last (a change that is
  ## not in the drawing commands themselves, such as their order).
  mix(frameHash, v)

proc mixLast(v: uint64) {.inline.} =
  ## Content of the command just added (text, pixels) into its hash.
  mix(frameHash, v)
  mix(layers[curLayer][^1].h, v)
  mix(layers[curLayer][^1].ch, v)

# ---- a scrolled view moved, not drawn again (0.97) ---------------------------------------------------
#
# A view whose content only moved since the last frame (scrolled: the same commands, each as far
# from the content's top) has its pixels moved on the CPU's framebuffer, and only what came into
# view drawn -- a flick costs the strip it uncovers, not the whole view.

type
  ScrollNote = object
    area: Rect                    # (the view, logical pixels)
    offset: int                   # (how far its content is scrolled, logical pixels)
    dev: int                      # (... and in the screen's own: 0.99.59, between two units)
    local: seq[tuple[h: uint64; r: Rect]]   # (its commands: each hashed, and where, in the content)
    layer, a, b: int              # (its commands: layer `layer`, a ..< b)
    ok: bool                      # (flat under it, its commands all movable)
    frame: int                    # (the frame it was noted in: `drawCount`)
  ScrollKept = object
    offset, dev: int
    local: seq[tuple[h: uint64; r: Rect]]
    over: seq[Rect]               # (device: what was drawn over it then -- a scroll bar, a fade)
    outer: Table[int, uint64]     # (the tiles it reaches into from round it: what else was drawn there)
    seen: int
var
  scrollNotes: seq[ScrollNote]
  scrollNoteCount = 0                # (this frame's notes: the first of `scrollNotes`)
  scrollKept: Table[Rect, ScrollKept]
  scrollMoves*: int
    ## How many times a scrolled view's pixels were moved instead of drawn again (0.97).
    ## (0.99.37) Read only: the kit adds to it.
  scrollMoveWhy*: string
    ## (0.99.20) Why the last scrolled view was drawn again instead of moved ("": it was moved):
    ## what a check says when its views were not -- the emulator's GPU, A2. (0.99.31) A view
    ## whose content cannot be moved says so too: the emulator's A2 said 0 moves and no reason.

proc cmdBox(c: Cmd): Rect

proc contentClip(cl, view: Rect; offset: int): Rect {.inline.} =
  ## (a command's clip where it is in a scrolled view's content, to tell frames apart: a card's
  ## own clip moves with it; the view's own top and foot, where the content is cut as it scrolls,
  ## left open -- what they cut lies in the bands drawn anyway)
  if cl.w <= 0 or cl.h <= 0: return cl          # (none kept: a fill is cut where it is made)
  let top = if cl.y <= view.y: -1_000_000 else: cl.y + offset
  let foot = if cl.y + cl.h >= view.y + view.h: 1_000_000 else: cl.y + cl.h + offset
  rect(cl.x, top, cl.w, foot - top)

# ---- (0.99.36) parts drawn again by the time alone: GPUI's timed transformations ---------------------

type
  TimedDraw* = proc (r: Rect; c: Color; arg: float; now: int) {.nimcall.}
    ## (0.99.36) What a part that moves with the time draws at `now` (ms, the kit's clock): a
    ## spinner's dots at that moment, in `r`, `c` and `arg` as `timedPart` was given them.
  TimedPart = object
    layer, a, b: int                # (its commands: layer `layer`, a ..< b)
    r, clip: Rect
    c: Color
    arg: float
    every: int
    draw: TimedDraw
    fine, fineLayer: int            # (0.99.59: the view they are in, between two units)
    mirror, side: int               # (0.99.60: the interface right to left -- `mirrorW` --, and how far over in what keeps its sides)

var
  timedParts: seq[TimedPart]
  timedFrame = -1                   # (the frame they were drawn in: `drawCount`)
  timedAt = 0                       # (when they were drawn last)
  timedRedraws*: int
    ## (0.99.36) Frames drawn again by the time alone (`timedPart`) -- the app's code not run --,
    ## since the start.
    ## (0.99.37) Read only: the kit adds to it.

proc timedPart*(r: Rect; everyMs: int; draw: TimedDraw; now: int; c = Color(); arg = 0.0): bool {.discardable.} =
  ## (0.99.36) Draws `draw(r, c, arg, now)` here and keeps it: while nothing else wants a frame
  ## -- no input, no `wakeIn` sooner --, the kit draws it again every `everyMs` by itself, the
  ## rest of the frame as it was, the app's code not run (GPUI's timed transformations: a
  ## spinner's frames cost next to nothing). True when it was kept -- false in a fading part,
  ## where it is only drawn: then ask for the frames yourself (`wakeInShown`). Right to left too
  ## (0.99.60: every frame of an Arabic app's spinner ran the whole of its code, before).
  ## What `draw` draws depends on `now` and its arguments only.
  if timedFrame != drawCount:
    timedParts.setLen(0)
    timedFrame = drawCount
  let a = layers[curLayer].len
  draw(r, c, arg, now)
  if fadeOpen.len > 0 or everyMs <= 0: return false
  timedParts.add TimedPart(layer: curLayer, a: a, b: layers[curLayer].len, r: r, clip: curClip, c: c,
                           arg: arg, every: everyMs, draw: draw, fine: curFine, fineLayer: fineLayer,
                           mirror: mirrorW, side: (if noMirror.len > 0: noMirror[^1] else: low(int)))
  timedAt = now
  true

proc timedDue*(): int =
  ## (0.99.36) When the frame's timed parts (`timedPart`) are to be drawn again (ms, the kit's
  ## clock); 0: it has none.
  if timedParts.len == 0 or timedFrame != drawCount: return 0
  var every = high(int)
  for p in timedParts: every = min(every, p.every)
  timedAt + every

var
  timedBase: tuple[draw, text, img, path, bitmaps: int]
    # (0.99.49: how much the frame itself put in the arenas: what comes after is its timed parts'
    # last drawing. It was never taken back -- a placeholder left shimmering, a spinner with no other
    # frame, added its points thirty times a second for as long as it showed)
  timedCmds: seq[Cmd]            # (a part's new commands on their way to its place: the room kept)

proc redrawTimed*(now: int): bool =
  ## (0.99.36) The frame's timed parts drawn again at `now`, in place of what they drew -- the rest
  ## of the frame's commands as they are; true when done (then `present` shows it). False when
  ## the frame has changed under them: a whole frame is wanted.
  if timedParts.len == 0 or timedFrame != drawCount: return false
  for p in timedParts:
    if p.layer notin 0 ..< MaxLayers or p.a > p.b or p.b > layers[p.layer].len: return false
  if timedBase.draw != drawCount:
    timedBase = (drawCount, arena.len, imgArena.len, pathArena.len, frameBitmaps.len)
  else:
    # (every timed part is drawn anew below: what they put there the last time is nobody's)
    arena.setLen(timedBase.text)
    imgArena.setLen(timedBase.img)
    pathArena.setLen(timedBase.path)
    frameBitmaps.setLen(timedBase.bitmaps)
  let keepLayer = curLayer
  let keepClip = curClip
  let keepMirror = mirrorW
  var moved = false
  for k in 0 ..< timedParts.len:
    let l = timedParts[k].layer
    curLayer = l
    curClip = timedParts[k].clip
    curFine = timedParts[k].fine
    fineLayer = timedParts[k].fineLayer
    mirrorW = timedParts[k].mirror
    noMirror.setLen(0)
    if timedParts[k].side != low(int): noMirror.add timedParts[k].side
    let mark = layers[l].len
    timedParts[k].draw(timedParts[k].r, timedParts[k].c, timedParts[k].arg, now)
    curFine = 0
    let n = layers[l].len - mark
    if fineResolved == drawCount:
      for j in mark ..< layers[l].len:
        if layers[l][j].fine != 0: fineHash(layers[l][j])
    let (a, b) = (timedParts[k].a, timedParts[k].b)
    if n == b - a:
      for j in 0 ..< n: layers[l][a + j] = layers[l][mark + j]
      layers[l].setLen(mark)
    else:
      # (as many commands as it drew now, where it drew before; those after it on its layer moved)
      # (0.99.49: in place -- the whole layer was made anew, 0.4 MB thirty times a second)
      timedCmds.setLen(0)
      for j in mark ..< mark + n: timedCmds.add layers[l][j]
      let d = n - (b - a)
      if d > 0:
        layers[l].setLen(mark + max(d, n))          # (never shorter than it is now while it is read)
        for j in countdown(mark - 1, b): layers[l][j + d] = layers[l][j]
      else:
        for j in b ..< mark: layers[l][j + d] = layers[l][j]
      for j in 0 ..< n: layers[l][a + j] = timedCmds[j]
      layers[l].setLen(mark + d)
      for q in k + 1 ..< timedParts.len:
        if timedParts[q].layer == l and timedParts[q].a >= b:
          timedParts[q].a += d
          timedParts[q].b += d
      timedParts[k].b = a + n
      moved = true
  curLayer = keepLayer
  curClip = keepClip
  mirrorW = keepMirror
  noMirror.setLen(0)
  if moved: scrollNoteCount = 0     # (the views' commands are where their notes say no more)
  # (the frame's hash anew, from its commands: `present` compares it, then its tiles)
  frameHash = 0xcbf29ce484222325'u64 xor uint64(now)
  for l in 0 ..< MaxLayers:
    for c in layers[l]: mix(frameHash, c.h xor (uint64(l) shl 61))
  timedAt = now
  inc timedRedraws
  true

var bigScroll: tuple[area: Rect; offset, frame: int]

proc biggestScroll*(): tuple[area: Rect; offset: int] =
  ## (0.99.37) This frame's biggest scrolled view -- where it is, how far it is scrolled --; an
  ## empty area when none was drawn: the report's judder follows it.
  if bigScroll.frame == drawCount: (bigScroll.area, bigScroll.offset) else: (Rect(), 0)

proc noteScrolled*(area: Rect; offset, mark: int; flat: bool; viewClip = Rect(); fineDy = 0) =
  ## A view in `area` (logical pixels) whose content, scrolled `offset` pixels, is the commands of
  ## the current layer from `mark` to now, a flat color under it (`flat`): when only its scroll
  ## changed by the next frame, its pixels are moved there and the strip uncovered drawn (the CPU's
  ## frame; `endPanel` notes its views). `viewClip`: the clip the view's content was drawn in
  ## (`area` when not given) -- clips inside it move with the content (0.99.3). `fineDy` (0.99.59): the
  ## device pixels `beginFine` put it further down by.
  if scrollNoteCount > 0 and scrollNotes[0].frame != drawCount: scrollNoteCount = 0
  # (0.99.37: the frame's biggest scrolled view and where it is, for the report's judder)
  if bigScroll.frame != drawCount or area.w * area.h > bigScroll.area.w * bigScroll.area.h:
    bigScroll = (area, offset, drawCount)
  # (the notes kept from frame to frame, their lists' room too: nothing allocated, 0.97)
  if scrollNoteCount == scrollNotes.len: scrollNotes.setLen(scrollNoteCount + 1)
  template n: untyped = scrollNotes[scrollNoteCount]
  # (0.99.60: right to left too, where it is drawn: every scroll of an Arabic list drew the whole of it again)
  var area = area
  var viewClip = viewClip
  if mirrorW > 0:
    mirrorRect(area)
    if viewClip.w > 0: mirrorRect(viewClip)
  n.area = area
  n.offset = offset
  n.dev = offset * max(1, pxScale) - fineDy
  n.layer = curLayer
  n.a = mark
  n.b = layers[curLayer].len
  n.ok = flat and curFine == 0        # (one in a view itself between two units: drawn)
  if not n.ok: scrollMoveWhy = (if flat: "a view inside one that is between two units" else: "more than one flat color under the view")
  n.frame = drawCount
  n.local.setLen(0)
  let view = if viewClip.w > 0: viewClip else: area
  if n.ok:
    for i in n.a ..< n.b:
      var c = layers[curLayer][i]
      var k = 0x9E3779B97F4A7C15'u64
      case c.kind
      of ckTex, ckChecker, ckAnts, ckTurned, ckBlur, ckMaterial, ckMesh:
        n.ok = false                    # (where they are is in their data too; a blur reads round it)
        scrollMoveWhy = "a GPU picture, a checker, ants, a turned picture, a blur or glass in the view"
        break
      of ckPath:
        # (its points where they are in the content, to a 256th of a pixel: the same shape a few
        # rows lower is the same; its own hash has them where they are in the view)
        for j in c.a ..< c.a + c.b:
          let v = pathArena[j]
          let w = if (j - c.a) mod 2 == 1 and v == v: float(v) + float(offset) else: float(v)
          mix(k, if w == w: uint64(cast[uint64](int64(round(w * 256)))) else: 0x7FF'u64)
      of ckDots:
        mix(k, c.ch)
        mix(k, uint64(c.r.y and 1))       # (its dots on every other pixel of the screen, not the content)
      else: mix(k, c.ch)
      # (0.99.59: one that stays put -- `staysPut` -- while the content goes between two units: not where it was in it)
      if fineDy != 0 and c.fine == 0: mix(k, uint64(cast[uint32](int32(fineDy))))
      var box = cmdBox(c)                # (what the view shows of it, where it is in the content)
      box.y += offset
      c.r.y += offset
      if c.kind == ckLine: c.r.h += offset      # (a line's second point)
      c.clip = contentClip(c.clip, view, offset)
      mix(k, cmdHash(c))
      n.local.add (k, box)
  if n.ok: inc scrollNoteCount



proc polygon*(pts: openArray[(float, float)]; c: Color)
  ## A filled polygon (any shape; where it crosses itself, it is filled).

proc seeThroughFill(r: Rect; c: Color)

proc fill*(r: Rect; c: Color) =
  ## A solid rectangle (see-through when the color's alpha is not 0 or
  ## 255: a selection's highlight over a picture).
  if c.a == 1: return                      # (withAlpha(c, 0): nothing, 0.99)
  let rr = intersect(r, curClip)
  if rr.w > 0 and rr.h > 0:
    if c.a != 0 and c.a != 255: seeThroughFill(rr, c)
    else:
      add Cmd(kind: ckFill, color: pack(c), r: rr)

proc hole*(r: Rect) =
  ## `r` made see-through: what is under the app's window shows there -- a video or a web page
  ## put under the app's drawing (`videoView`, `webView(under = true)` on Android),
  ## the desktop under a clear window (`setTransparentWindow`). What is drawn after it is drawn
  ## over it. In a window that is not clear, black (0.99).
  let rr = intersect(r, curClip)
  if rr.w > 0 and rr.h > 0: add Cmd(kind: ckHole, r: rr)

proc holeAtEnd*(l: int; r: Rect) =
  ## (0.99.3) `r` made see-through at the end of layer `l` as it stands now -- over all drawn in
  ## it, under the layers above: the place of a system view over the app's drawing (`overView`).
  ## Called once the layer is drawn (the kit: as the frame ends).
  if r.w <= 0 or r.h <= 0: return
  let was = curLayer
  curLayer = clamp(l, 0, MaxLayers - 1)
  add Cmd(kind: ckHole, r: r)
  curLayer = was

proc fill*(x, y, w, h: int; c: Color) {.inline.} = fill(rect(x, y, w, h), c)
  ## A solid rectangle at `x`, `y`, `w` x `h`.
proc hline*(x, y, w: int; c: Color) {.inline.} = fill(rect(x, y, w, 1), c)
  ## A horizontal line `w` pixels long.
proc vline*(x, y, h: int; c: Color) {.inline.} = fill(rect(x, y, 1, h), c)
  ## A vertical line `h` pixels long.

proc box*(r: Rect; c: Color; t = 1) =
  ## A rectangle outline `t` pixels thick, inside `r`.
  if t > 1:
    # (0.99.59: four sides as thick as each other -- the right and the bottom were one pixel thin --, none over
    # another: a see-through one is even at its corners)
    if r.w <= 2 * t or r.h <= 2 * t:
      fill(r, c)
      return
    fill(rect(r.x, r.y, r.w, t), c)
    fill(rect(r.x, r.y + r.h - t, r.w, t), c)
    fill(rect(r.x, r.y + t, t, r.h - 2 * t), c)
    fill(rect(r.x + r.w - t, r.y + t, t, r.h - 2 * t), c)
    return
  hline(r.x, r.y, r.w, c)
  hline(r.x, r.y + r.h - t, r.w, c)
  vline(r.x, r.y, r.h, c)
  vline(r.x + r.w - t, r.y, r.h, c)

proc line*(x1, y1, x2, y2: int; c: Color) =
  ## A one-pixel line in any direction.
  if c.a == 1: return                      # (withAlpha(c, 0): nothing, 0.99)
  let bb = rect(min(x1, x2), min(y1, y2), abs(x2 - x1) + 1, abs(y2 - y1) + 1)
  if intersect(bb, curClip).w > 0:
    add Cmd(kind: ckLine, color: pack(c), r: rect(x1, y1, x2, y2),
            clip: curClip)

var dotsInLook*: proc (r: Rect; c: Color): bool {.nimcall.}
  ## (0.99.46) The focus rectangle as the look draws it, true when it did: `dots` asks it first. The
  ## kit's own (a newer look's ring in place of 3.1's dots, retroui/widgets).

proc dots*(r: Rect; c: Color) =
  ## The dotted focus rectangle. (0.99.46: in the newer looks their own ring.)
  if dotsInLook != nil and dotsInLook(r, c): return
  if intersect(r, curClip).w > 0:
    add Cmd(kind: ckDots, color: pack(c), r: r, clip: curClip)

proc checker*(r: Rect; c: Color) =
  ## Every other logical pixel of `r` in `c`, as a checkerboard (the 3.1
  ## dither of scroll bar tracks and pressed tool buttons).
  if r.w > 0 and r.h > 0 and intersect(r, curClip).w > 0:
    add Cmd(kind: ckDots, bold: true, color: pack(c), r: r, clip: curClip)

proc reserveFill*(): int =
  ## Reserve a fill whose rectangle is known only later (a popup's
  ## background, drawn before its items).
  result = layers[curLayer].len
  layers[curLayer].add Cmd(kind: ckFill, fine: (if curLayer == fineLayer: int32(curFine) else: 0'i32))

const FillPending = 1'u16      ## (a fill's flag: reserved, its color said: `promiseFill`)

proc promiseFill*(i: int; under: Rect; c: Color) =
  ## (0.99.49) What the fill `i` from `reserveFill` will be: `c` under everything in `under` -- a
  ## card as wide as that, from its top down (its height not known yet: `under.h` is not looked at)
  ## --, so that what is drawn on it before it is there knows what it is on (`groundAt`).
  if i < 0 or i >= layers[curLayer].len: return
  var q = rect(under.x, under.y, under.w, 1_000_000)
  if mirrorW > 0: mirrorRect(q)
  layers[curLayer][i] = Cmd(kind: ckFill, color: pack(c), flags: FillPending, clip: q, fine: layers[curLayer][i].fine,
                            mag: (if c.a == 0: 255'i32 else: int32(c.a)))

proc patchFill*(i: int; r: Rect; c: Color) =
  ## Fills in the fill `i` from `reserveFill`: `r` in `c`.
  if i < 0 or i >= layers[curLayer].len: return
  var rr = intersect(r, curClip)
  if mirrorW > 0: mirrorRect(rr)
  layers[curLayer][i] = Cmd(kind: ckFill, color: pack(c), r: rr, fine: layers[curLayer][i].fine)
  layers[curLayer][i].h = cmdHash(layers[curLayer][i])
  mix(frameHash, layers[curLayer][i].h)

# ---- Text -------------------------------------------------------------------
#
# The UI's text is the system's font (the default), FreeSans -- its Arabic RetroSans's --,
# FreeSerif or FreeMono -- built in, each in its four styles -- or a font from a file;
# monospaced text is FreeMono, a letter a face lacks FreeFont's (FreeSans's first), icons the
# Nerd Fonts symbols. Glyphs are rendered at the screen's own
# resolution by the kit's TrueType engine (ttf.nim) -- gray, their heights
# on whole pixels at small sizes, their strokes as the font draws them (see
# `renderGlyph`; "Sharp" text in the screen's color strips is a choice) --
# and kept.

var hdTextOn = true
  ## pixel icons and small shapes at the screen's own resolution on HD
  ## screens (`setHdText`)
var fontGen = 0'u64
  ## (a new font from a file or of the system: its glyphs are not the
  ## glyphs kept for the face before, on the CPU or the GPU)

proc fontsSerial*(): uint64 {.inline.} = fontGen
  ## (0.99.52) Another each time a font comes or goes: a file's, the system's for a letter no other has -- found a
  ## moment after the letter was first drawn. What is measured once and kept (lines wrapped, a layout of your own)
  ## has it in its key: the letter is another width then.

typeset.facesChanged = proc () {.nimcall.} =
  # (0.99.40: a family of the system's fonts gave its place to another, or the fallback changed)
  forgetGlyphs()
  inc fontGen

proc familyOf(f: UiFont): FaceId {.inline.} =
  case f
  of ufSans: fSans
  of ufSerif: fSerif
  of ufMono: fMono
  of ufFile: fUser
  of ufSystem: (if systemFontIn: fUser else: fSans)

proc uiBase(): FaceId {.inline.} =
  ## The face of the UI's plain text.
  familyOf(uiFontSel)

var tallLinesOn = false   # (`setTallLines`)

proc lineBase(st: TextStyle): FaceId {.inline.} =
  ## (the face a line in style `st` has its height and its baseline of: the UI's for all of the kit's own, so that they
  ## stand on one line; a font of the app's, its own)
  if st.font in 1'u8 .. uint8(AppFonts): appFace(int(st.font)) else: uiBase()

proc lineK(mf = uiBase()): float32 =
  ## (the UI's lines: the font's height with its line gap, as a font file's
  ## always were -- FreeSans 1.2 em --, and a little more; tall lines: room for
  ## fully vowelled Arabic, 1.3 em over the baseline and 0.72 under it)
  let f = lineFactor(mf, withGap = true)
  if tallLinesOn:
    let a = ascentFactor(mf, true)
    max(a, 1.3'f32) + max(f - a, 0.72'f32) + 0.02
  else: f + 0.02

var
  varFont: FontBytes                        # (`setUiFontVariable`: its file, shared with its faces)
  varWeights: (float, float)
  varOptical: bool
  varGiven: float32                         # (... the text size its optical size was made for)

proc varStyles() =
  ## (the variable font's four styles at the text size now: its weights, its italic -- `ital`,
  ## or `slnt` -- where it has them, its optical size the text's, in points)
  let axes = parseFace(varFont).axes        # (0.99.21: its bytes not copied, `FontBytes`)
  var tags: seq[string]
  for a in axes: tags.add a.tag
  var common: seq[(string, float)]
  if varOptical and "opsz" in tags: common.add ("opsz", float(textEm) * 0.75)
  proc at(w: float; italic: bool): seq[(string, float)] =
    # (none: no weights in it, the bold made from the regular; no italic in it, slanted from
    # the regular)
    if "wght" notin tags and w != varWeights[0]: return @[]
    if italic and "ital" notin tags and "slnt" notin tags: return @[]
    result = common
    if "wght" in tags: result.add ("wght", w)
    if italic:
      if "ital" in tags: result.add ("ital", 1.0)
      else: result.add ("slnt", -10.0)
  setUserFontVariable(varFont, at(varWeights[0], false), at(varWeights[1], false),
                      at(varWeights[0], true), at(varWeights[1], true))
  varGiven = textEm

proc setTextSize*(em: float) =
  ## The UI's text size in logical pixels per em (12 on desktops and
  ## tablets, 15 on phones: `core`'s `DesktopTextEm`, `TouchTextEm`).
  ## `FontH` and `FontAscent` follow.
  textEm = clamp(float32(em), 6, 96)
  if varFont.size > 0 and varOptical and textEm != varGiven: varStyles()
  let e = textEm
  FontH = max(8, int(round(e * lineK())))
  FontAscent = int(round((float32(FontH) - lineFactor(uiBase(), true) * e) / 2 +
                         ascentFactor(uiBase(), true) * e))
  forgetGlyphs()
  for i in 0 .. 255:
    textLut[i] = uint8(round(pow(i.float / 255, 1 / 1.2) * 255))

# (the bold of the UI and the icons unpacked on a thread meanwhile: the
# first frame finds them there)
unpackFacesSoon([styled(uiBase(), true, false), fIcons])
setTextSize(12)

when defined(wasm):
  proc facesFirst(): cint {.exportc: "retro_faces_first", cdecl.} = cint(pageFaces(uiBase()))
    ## (0.99.48: asked by the page once the app is set up, before its first frame: the font its text
    ## is drawn in, brought meanwhile -- none for an app with its own)

proc textSize*(): float = textEm
  ## The UI's text size in logical pixels per em.

proc setTallLines*(on: bool) =
  ## Lines of text tall enough for fully vowelled Arabic -- a shadda and a vowel over a tall
  ## letter, tanween under a deep one: 1.3 em above the baseline, 0.72 under it -- in every
  ## row, label and field (`FontH` grows: about 2 em instead of the font's 1.3). Off, the
  ## default: the font's own line, where such marks reach past a row's edges. For an app whose
  ## text is vowelled (the Quran, poetry, children's books).
  if on == tallLinesOn: return
  tallLinesOn = on
  setTextSize(float(textEm))

proc tallLines*(): bool = tallLinesOn
  ## See `setTallLines`.

var defaultUiFont* = ufSystem
  ## The font an app's text is in until the user chooses another (`appearanceSettings`): the
  ## system's own (0.92). An app that wants another sets it, or calls
  ## `setUiFont`, before it starts.

var appStarted* = false
  ## (the app's window opened, `startApp`: a font chosen before it is the app's own default)

var loadSystemFont*: proc (): bool {.nimcall.}
  ## (`retroui/platform`'s: the system's font read into the font from a file's faces --
  ## `setUiFontFile`, `setUiFontVariable` --, true when it could be)
var systemFontOff* = defined(retroNoSystemFont)
  ## The system's font never read: `ufSystem` is FreeSans (a program drawn without a window --
  ## `useHeadless` -- and the tests, `-d:retroNoSystemFont`: the same pictures on every
  ## computer).

proc setSystemFont*(on: bool) =
  ## (0.99.37) The system's font read, or never (`ufSystem` FreeSans; `systemFontOff`: read it).
  systemFontOff = not on

proc setUiFont*(f: UiFont) =
  ## The font of every app's text: `ufSystem` (the system's own, the default since 0.92 -- see
  ## `systemFontName` for where it can be read; FreeSans where it can't), `ufSans` (FreeSans,
  ## its Arabic Sultan Al Isaiee's RetroSans, drawn for it: Latin and Arabic on one line),
  ## `ufSerif` (FreeSerif), `ufMono` (FreeMono) -- GNU FreeFont, each with Arabic --, all built
  ## in, or `ufFile` (a font file: `setUiFontFile`).
  ## Call it before `app` (or `startApp`) to choose an app's font, or at any
  ## time; `appearanceSettings` lets the user choose, `storeAppearance`
  ## keeps it. Monospaced text (code, hex) is FreeMono. The letters a font from a file or the
  ## system's has not drawn -- Arabic in Roboto, say -- come from FreeSans, then from the system's
  ## fonts that have them (0.99.40: the order `setFontFallback` gives; `-d:retroFonts=none`, no
  ## FreeFont at all: the app's font, the system's for the rest).
  if f == ufSystem and not systemFontIn and not systemFontOff and loadSystemFont != nil:
    # (read now: it takes the font from a file's faces, `ufFile` for a moment)
    systemFontIn = loadSystemFont()
    uiFontSel = ufSans                   # (made to apply again)
  if not appStarted: defaultUiFont = f   # (chosen before the app started: its own default)
  if f == uiFontSel: return
  uiFontSel = f
  # (0.99.24: FreeSans's bold unpacked ahead for the UI, let go of when the UI's text is another's)
  forgetSoonBut([styled(uiBase(), true, false)])
  setTextSize(float(textEm))

var systemSemibold* = false
  ## (0.99.46) The system font's bold is its semibold: what iOS and Windows 11 write their titles
  ## and headers in, so the Glass and Lumen looks do. Set by the look (`useSystemSemibold`).

proc useSystemSemibold*(on: bool) =
  ## (0.99.46: the system's font read again with the other bold, when it is the one in use)
  if on == systemSemibold: return
  systemSemibold = on
  if systemFontIn:
    let was = uiFontSel
    systemFontIn = false
    if was == ufSystem: setUiFont(ufSystem)

proc systemFontRead*(): bool = systemFontIn
  ## The system's font was read: `ufSystem` draws in it (not FreeSans).

proc uiFont*(): UiFont = uiFontSel
  ## The font of the UI's text (see `setUiFont`).

const builtinUiFonts*: seq[UiFont] = @[ufSans, ufSerif, ufMono]
  ## The fonts the kit carries, in the order a menu offers them (`$f` is a
  ## font's name; a font from a file, `ufFile`, is not among them).

proc setHdText*(on: bool) =
  ## Pixel icons and small shapes (check marks, arrows) on high-resolution
  ## screens and in large text: smoothed, at the screen's own resolution
  ## (`on`, the default), or each pixel of their art a block of whole
  ## screen pixels -- the look of a 1998 screen magnified.
  if on == hdTextOn: return
  hdTextOn = on
  setTextSize(float(textEm))

proc hdText*(): bool = hdTextOn
  ## See `setHdText`.

proc setUiFontFile*(regular: FontBytes; bold: FontBytes = nil; italic: FontBytes = nil;
                    boldItalic: FontBytes = nil) =
  ## A font of the user's as the UI's (`bold`, `italic`, `boldItalic`: its other styles, or nil to
  ## make them from the regular): `ufFile`. Its bytes shared with its faces (0.99.21:
  ## `fontFileBytes` maps a file from the disk, nothing copied). Raises `FontError` when it is not
  ## a font we read.
  systemFontIn = false                   # (its faces the file's now)
  varFont = nil
  setUserFont(regular, bold, italic, boldItalic)
  forgetGlyphs()
  inc fontGen
  uiFontSel = ufSans                     # (made to apply again)
  setUiFont(ufFile)

template saysOwnFont() =
  ## (0.99.49, the web: a font given in the code marks the program as one with its own font -- the
  ## words `retrokit web` looks for in it --, so its page does not bring FreeSans at the start. Only
  ## `-d:retroAppFont...` did)
  when defined(wasm):
    {.emit: """{ static const char retroOwnFont[] = "retro_own_font"; __asm__ volatile("" : : "r"(retroOwnFont)); }""".}

proc setUiFontFile*(regular: sink string; bold: sink string = ""; italic: sink string = "";
                    boldItalic: sink string = "") =
  ## A font of the user's as the UI's (TrueType bytes, taken over; `bold`, `italic`,
  ## `boldItalic`: its other styles, or "" to make them from the regular): `ufFile`. Raises
  ## `FontError` when it is not a font we read.
  proc held(s: sink string): FontBytes = (if s.len > 0: fontBytes(s) else: nil)
  saysOwnFont()
  setUiFontFile(fontBytes(regular), held(bold), held(italic), held(boldItalic))

# (0.99.62) Fonts of the app's own beside the UI's, for a part of its text: a page's, a document's.

var
  appFontKeys: array[1 .. AppFonts, string]
  appFontAsked: array[1 .. AppFonts, int]
  appFontTick: int

proc appFont*(key: string): int =
  ## The number of the font kept as `key` (`style(font = ...)`), 0 when none is: it was never given, or has made room.
  for n in 1 .. AppFonts:
    if appFontKeys[n].len > 0 and appFontKeys[n] == key:
      inc appFontTick
      appFontAsked[n] = appFontTick
      return n

proc dropAppFont*(key: string) =
  ## The font kept as `key` let go of, its place free.
  let n = appFont(key)
  if n == 0: return
  appFontKeys[n] = ""
  dropAppFace(n)
  forgetGlyphs()
  inc fontGen

proc appFont*(key: string; regular: FontBytes; bold: FontBytes = nil; italic: FontBytes = nil;
              boldItalic: FontBytes = nil): int =
  ## (0.99.62) A font of the app's own for a part of its text -- a web page's, a document's, a title's -- kept as `key`,
  ## its number for `style(font = ...)`: what `text`, `styledText`, `edit`, `editArea` and `withTextStyle` draw in it.
  ## Asked again with the same key it is there already. Its lines have its own height; a letter it has not comes from the
  ## fonts the UI's letters do. `bold`, `italic`, `boldItalic`: its other styles, or nil to have them made. Eight
  ## are kept at a time (`AppFonts`): the one asked for least lately makes room -- ask each frame, by the key alone.
  ## Raises `FontError` when it is not a font we read.
  ##
  ## .. code-block:: nim
  ##   var inter = appFont("Inter")
  ##   if inter == 0: inter = appFont("Inter", fontFileBytes("Inter.ttf"))
  ##   editArea notes, style = style(font = inter, size = 1.2)
  result = appFont(key)
  if result > 0: return
  var n = 1
  for k in 1 .. AppFonts:
    if appFontKeys[k].len == 0:
      n = k
      break
    if appFontAsked[k] < appFontAsked[n]: n = k
  let evicted = appFontKeys[n].len > 0
  setAppFace(n, regular, bold, italic, boldItalic)      # (raises before anything is changed)
  appFontKeys[n] = key
  inc appFontTick
  appFontAsked[n] = appFontTick
  if evicted: forgetGlyphs()
  inc fontGen
  result = n

proc appFont*(key: string; regular: sink string; bold: sink string = ""; italic: sink string = "";
              boldItalic: sink string = ""): int =
  ## `appFont` of font files' bytes, taken over ("" for a style to be made from the regular).
  result = appFont(key)
  if result > 0: return
  proc held(s: sink string): FontBytes = (if s.len > 0: fontBytes(s) else: nil)
  result = appFont(key, fontBytes(regular), held(bold), held(italic), held(boldItalic))

proc setUiFontVariable*(d: FontBytes; regular = 400.0; bold = 700.0; opticalSize = true) =
  ## One variable font file as the UI's font (`ufFile`): its regular and bold the font at
  ## weights `regular` and `bold` (its `wght` axis), its italics at `ital` 1 (or `slnt`) where it
  ## has those axes -- else slanted from the regular --, and with `opticalSize`, where it has an
  ## `opsz` axis, the optical size of the UI's text size in points, made again when the size
  ## changes. One file for every style: an app ships one. Its bytes shared, not copied (0.99.21).
  ## Raises `FontError` when it is not a font we read.
  systemFontIn = false
  varFont = nil
  if parseFace(d) == nil: raise newException(FontError, "not a font we read")
  varFont = d
  varWeights = (regular, bold)
  varOptical = opticalSize
  varStyles()
  forgetGlyphs()
  inc fontGen
  uiFontSel = ufSans                     # (made to apply again)
  setUiFont(ufFile)

proc setUiFontVariable*(data: sink string; regular = 400.0; bold = 700.0; opticalSize = true) =
  ## `setUiFontVariable` of a font file's bytes (taken over). Raises `FontError` when it is not a
  ## font we read.
  saysOwnFont()
  setUiFontVariable(fontBytes(data), regular, bold, opticalSize)


proc style*(bold = false; italic = false; mono = false; size = 1.0;
            underline = false; strike = false; serif = false; read = false;
            light = false; font = 0): TextStyle =
  ## A text style (`size` scales the UI font's size; `read`: a paragraph's text; `light`:
  ## large numbers -- both in the UI's font since 0.95, their cuts gone with Suhar App; `font`: one of
  ## the app's own, `appFont`'s number, 0.99.62).
  TextStyle(bold: bold, italic: italic, mono: mono, size: size,
            underline: underline, strike: strike, serif: serif, read: read, light: light, font: uint8(clamp(font, 0, AppFonts)))

proc sizeOf(st: TextStyle): float32 {.inline.} =
  if st.size <= 0: 1 else: st.size

proc faceOf*(st: TextStyle): FaceId =
  ## The face text in style `st` is drawn in: the UI's font in its bold,
  ## italic or bold italic (the font's own -- FreeSans Oblique, not FreeSans
  ## slanted); FreeMono for `mono`, FreeSerif for `serif`.
  let fam = if st.font in 1'u8 .. uint8(AppFonts): appFace(int(st.font))
            elif st.mono: fMono
            elif st.serif: fSerif
            else: familyOf(uiFontSel)
  styled(fam, st.bold, st.italic)

proc emOf(st: TextStyle; f: FaceId): float32 {.inline.} =
  ## The size text in style `st` (face `f`) is drawn at, logical pixels per em.
  textEm * sizeOf(st)

proc emNow*(st: TextStyle): float32 {.inline.} = textEm * sizeOf(st)
  ## (0.99.48) How big text in style `st` is drawn now, logical pixels per em.

proc flagsOf(st: TextStyle): uint16 =
  uint16(ord(st.bold)) or (uint16(ord(st.italic)) shl 1) or
    (uint16(ord(st.mono)) shl 2) or (uint16(ord(st.underline)) shl 3) or
    (uint16(ord(st.strike)) shl 4) or (uint16(ord(st.rtl)) shl 5) or (uint16(ord(st.serif)) shl 6) or
    (uint16(st.font and 3) shl 8) or (uint16(st.font shr 2 and 3) shl 14)

proc styleOf(flags: uint16; size: float32): TextStyle =
  TextStyle(bold: (flags and 1) != 0, italic: (flags and 2) != 0,
            mono: (flags and 4) != 0, underline: (flags and 8) != 0,
            strike: (flags and 16) != 0, rtl: (flags and 32) != 0, serif: (flags and 64) != 0,
            font: uint8((flags shr 8 and 3) or (flags shr 14 shl 2)), size: size)

proc lineHeight*(st = TextStyle()): int =
  ## Height of a line of text in style `st`.
  let k = sizeOf(st)
  if k == 1 and st.font == 0: FontH
  else: max(4, int(round(emOf(st, uiBase()) * lineK(lineBase(st)))))

const SysFontPath = when defined(wasm): "sans" else: ""
  ## (the system's own font: each driver's, but the page's, whose "" is monospaced)

proc sysFontFor(size: int; flags: uint16): Font =
  ## The system's font at `size` pixels, bold and italic as the text is (`flagsOf`). It was the interface's own
  ## size, upright, for every text: a heading in Chinese or Hindi was as small as the words under it.
  let look = uint8(flags and 3)
  sysFonts.withValue((size, look), f): return f[]
  if sysFonts.len >= 24:
    for f in sysFonts.values: closeFont(f)
    sysFonts.clear()
  var fm = FontMetrics()
  var style: FontStyles
  if (look and 1) != 0: style.incl FontStyle.bold
  if (look and 2) != 0: style.incl FontStyle.italics
  result = openFont(SysFontPath, size, fm, style)
  sysFonts[(size, look)] = result

proc sysSize(unit: int; ems: float32): int {.inline.} =
  ## (`ems`: the text's size, in the interface's own)
  if ems <= 0 or ems == 1: FontH * unit else: clamp(int(round(float32(FontH * unit) * ems)), 4, 2000)

var sysWidths = initLru[(Hash, int), tuple[s: string; w: int]](512)
  ## (0.99.16: the system font's widths of texts the kit's fonts lack -- emoji, a script it has
  ## none of --, kept: each was asked of the system several times a frame, on Android a call into
  ## Java with a string made there for it)

proc sysTextWidth(s: string; st = TextStyle()): int =
  let size = sysSize(zoom, st.size)
  let look = flagsOf(st) and 3
  let key = (hash(s), size * 4 + int(look))
  let kept = sysWidths.lookup(key)
  if kept != nil and kept.s == s: return kept.w
  result = measureText(sysFontFor(size, look), s).w
  let e = sysWidths.slot(key)
  e.s = s
  e.w = result

var systemLays* = androidApp or defined(macosx) or defined(ios) or defined(windows) or defined(wasm)
  ## (0.99.50) The system's own text finds a font for each letter and joins them: a line with a letter
  ## no font of the kit's has is drawn whole by it. Not X11's, whose text has one font: there such a
  ## line -- its Arabic unjoined, every letter after the missing one in another font -- is the kit's,
  ## the letter an empty box.

proc kitDraws(s: string; f: FaceId): bool =
  ## (text the kit draws itself: every letter has a glyph, or the system would draw it no better)
  hasGlyphs(s, f, true) or not systemLays or sysTextWidth(s) <= 0

# The platform's text as pictures (`renderText`): drawn into the frame in its
# place among the other drawing -- under a menu over it, on the GPU too --
# rather than by the system over the frame afterwards.

type SysRun = object
  w, h: int
  cover: seq[uint8]           ## how much of each pixel the letters cover

var
  sysRuns: Table[(string, int), SysRun]     ## (by the text, and its size in the screen's pixels with its look)

proc sysRunsOn(): bool {.inline.} = fontRelays.renderText != nil
  ## The driver hands out text as pixels.

proc sysRunOf(s: string; ems: float32; flags: uint16; make = true): ptr SysRun =
  ## `s` in the system font at this scale, as coverage (kept: the same text
  ## is drawn every frame); nil without `renderText`. Not `make`: only one
  ## made already (the rasterizing threads read; the driver is asked on the
  ## main thread, before them).
  if not sysRunsOn(): return nil
  let size = sysSize(pxScale, ems)
  let key = (s, size * 4 + int(flags and 3))
  if not make:
    if key notin sysRuns: return nil
    return addr sysRuns[key]
  if key notin sysRuns:
    if sysRuns.len >= 400: sysRuns.clear()
    var px: seq[uint32]
    # (in white: its alpha is the coverage, painted in any color after)
    let e = renderText(sysFontFor(size, flags), s, color(255, 255, 255), px)
    var r = SysRun(w: e.w, h: e.h)
    if e.w > 0 and e.h > 0 and px.len >= e.w * e.h:
      r.cover.setLen(e.w * e.h)
      for i in 0 ..< e.w * e.h: r.cover[i] = uint8(px[i] shr 24)
    else:
      r.w = 0
      r.h = 0
    sysRuns[key] = r
  addr sysRuns[key]

# ---- emoji as the system paints them (0.99.50, Naqra's 6) ---------------------
#
# In the interface's text an emoji the system has in colors is its picture, laid in the line as a letter
# is (`typeset.emojiOf`): it was drawn as the text of a script the kit's fonts lack is, by how much of
# each pixel it covers, in the text's one color.

type
  EmojiPixels* = object
    ## An emoji's picture (`emojiDrawn`), premultiplied 0xAARRGGBB, row by row.
    w*, h*: int
    px*: seq[uint32]
    wide*: int             ## (0.99.51) How wide the system laid it out, before the cut to its ink; 0: one glyph
                           ## of a font, one picture whatever its shape.
  EmojiInk = object
    s: string              ## (its characters: one, a flag's two, a family joined)
    part: float32          ## (its picture's longer side, of the font's size)
  EmojiPic = object
    w, h: int
    px: seq[uint32]        ## (premultiplied 0xAARRGGBB)
    wide: int              ## (`EmojiPixels.wide`)
    key: uint64            ## (its number and size: the GPU's atlas knows it by)

const
  EmojiEm = 1.17'f32       # (as big as this of the text's em, as every system draws them)
  EmojiSlot = -(1'i32 shl 30)   # (a prepared glyph's slot from here down: a picture of `emojiPics`)

var
  emojiInks: seq[EmojiInk]                 # (by its number - 1)
  emojiNumber: Table[string, int]          # (0: none in color)
  emojiOne = 0                             # (how wide the system lays one out, at `emojiFound`'s size)
  emojiPics: seq[EmojiPic]
  emojiPicAt: Table[(int32, int32), int32] # (its number, its longer side in pixels: where in `emojiPics`)

var emojiDrawn*: proc (cluster: string; size: int): EmojiPixels {.nimcall.}
  ## An emoji from a font of them the kit reads itself, about `size` pixels an em, all it covers
  ## (`retroui/emojifont`'s: Linux, Windows); empty: none. nil: the system's own text alone.

var
  emojiKits: typeof(emojiDrawn)     # (what paints them where the app's own painter is there, `setEmojiPainter`)
  emojiOwn = false

const emojiInkColor* = Color(r: 255, g: 0, b: 255, a: 255)
  ## (the ink an emoji is painted in to see whether it has colors of its own: no emoji's)

proc emojiCut*(w, h: int; px: openArray[uint32]): EmojiPixels =
  ## `px`, text painted in `emojiInkColor`, cut to what it covers; empty when it has no colors but
  ## that one -- a sign drawn in the text's ink.
  if w <= 0 or h <= 0 or px.len < w * h: return
  var x0 = w
  var y0 = h
  var x1, y1 = -1
  var ink, own = 0
  for y in 0 ..< h:
    for x in 0 ..< w:
      let v = px[y * w + x]
      let a = int(v shr 24)
      if a < 8: continue
      x0 = min(x0, x); x1 = max(x1, x)
      y0 = min(y0, y); y1 = max(y1, y)
      if a < 64: continue
      inc ink
      if int((v shr 16) and 255) < a - 12 or int((v shr 8) and 255) > 12 or int(v and 255) < a - 12: inc own
  if own * 4 < ink or x1 < x0: return
  result.w = x1 - x0 + 1
  result.h = y1 - y0 + 1
  result.wide = w
  result.px = newSeq[uint32](result.w * result.h)
  for y in 0 ..< result.h:
    for x in 0 ..< result.w: result.px[y * result.w + x] = px[(y0 + y) * w + x0 + x]

proc has(p: EmojiPixels): bool {.inline.} = p.w > 0 and p.h > 0 and p.px.len >= p.w * p.h

proc systemEmoji*(cluster: string; size: int): EmojiPixels =
  ## (0.99.59) Emoji `cluster` as the system paints it, about `size` pixels an em, premultiplied 0xAARRGGBB, cut to
  ## what it covers; empty where the system has none in color. For an app's own painter (`setEmojiPainter`), and for a
  ## picture of one anywhere else.
  let kits = if emojiOwn: emojiKits else: emojiDrawn
  if kits != nil:
    var p = kits(cluster, size)
    if p.has: return move p
  if not sysRunsOn(): return
  var fm = FontMetrics()
  let f = openFont(SysFontPath, size, fm)
  var px: seq[uint32]
  # (in magenta: what comes out in another color is its own)
  let e = renderText(f, cluster, emojiInkColor, px)
  closeFont(f)
  result = emojiCut(e.w, e.h, px)

proc emojiPainted(s: string; size: int): EmojiPic =
  ## `s` in color, cut to what it covers -- by the app's own painter, else as the system has it --; empty when it is
  ## a sign drawn in one color, the text's. (0.99.59: with no word of the busy box, though unpacking one is work that
  ## ticks: a line of text is being laid out or drawn here.)
  busyQuiet:
    var p = if emojiOwn and emojiDrawn != nil: emojiDrawn(s, size) else: EmojiPixels()
    if not p.has: p = systemEmoji(s, size)
    if p.has: result = EmojiPic(w: p.w, h: p.h, px: move p.px, wide: p.wide)

proc emojiFound(cluster: string): int {.nimcall.} =
  ## (`typeset.emojiOf`: asked once for each)
  if not sysRunsOn() and emojiDrawn == nil: return 0
  let kept = emojiNumber.getOrDefault(cluster, -1)
  if kept >= 0: return kept
  const probe = 32
  if emojiOne == 0:
    emojiOne = emojiPainted("\u{1F600}", probe).wide
    if emojiOne <= 0: emojiOne = probe * 5 div 4
  let p = emojiPainted(cluster, probe)
  # (laid out wider than one and a half of one: the parts of one the system has not joined. 0.99.51, Naqra's 1: by
  # the room it was given, not by what its ink covers -- a car, spectacles, a bed are low and wide, and were
  # taken for two)
  if p.w > 0 and p.wide * 2 <= emojiOne * 3 and emojiInks.len < 65000:
    emojiInks.add EmojiInk(s: cluster, part: float32(max(p.w, p.h)) / probe)
    result = emojiInks.len
  emojiNumber[cluster] = result

proc fitted(p: EmojiPic; w, h: int): EmojiPic =
  ## (`p` as `w` x `h`: each pixel what it covers of the old ones)
  result = EmojiPic(w: w, h: h, px: newSeq[uint32](w * h))
  for y in 0 ..< h:
    let fy0 = float32(y) * float32(p.h) / float32(h)
    let fy1 = float32(y + 1) * float32(p.h) / float32(h)
    for x in 0 ..< w:
      let fx0 = float32(x) * float32(p.w) / float32(w)
      let fx1 = float32(x + 1) * float32(p.w) / float32(w)
      var acc: array[4, float32]
      var sum = 0'f32
      for sy in int(fy0) .. min(p.h - 1, int(ceil(fy1)) - 1):
        let wy = min(fy1, float32(sy + 1)) - max(fy0, float32(sy))
        for sx in int(fx0) .. min(p.w - 1, int(ceil(fx1)) - 1):
          let k = wy * (min(fx1, float32(sx + 1)) - max(fx0, float32(sx)))
          let v = p.px[sy * p.w + sx]
          for c in 0 .. 3: acc[c] += k * float32((v shr (8 * c)) and 255)
          sum += k
      if sum <= 0: continue
      var v = 0'u32
      for c in 0 .. 3: v = v or (uint32(clamp(int(acc[c] / sum + 0.5), 0, 255)) shl (8 * c))
      result.px[y * w + x] = v

proc emojiPicture(n: int; em: float32): int32 =
  ## Where in `emojiPics` emoji `n` is for text of `em` device pixels, made when it is not (-1: none).
  if n < 1 or n > emojiInks.len: return -1
  let side = max(4, int(round(em * EmojiEm)))
  let key = (int32(n), int32(side))
  result = emojiPicAt.getOrDefault(key, -1)
  if result >= 0: return
  let ink = addr emojiInks[n - 1]
  var p = emojiPainted(ink.s, max(4, int(round(float32(side) / ink.part))))
  if p.w <= 0: return -1
  if abs(max(p.w, p.h) - side) > 1:          # (a font of pictures of one size)
    let k = float32(side) / float32(max(p.w, p.h))
    p = fitted(p, max(1, int(round(float32(p.w) * k))), max(1, int(round(float32(p.h) * k))))
  p.key = (0x5E'u64 shl 56) xor (uint64(n) shl 20) xor uint64(side)
  result = int32(emojiPics.len)
  emojiPics.add p
  emojiPicAt[key] = result

proc trimEmoji() =
  ## (a frame's start: too many sizes of too many kept, all let go: those shown made again)
  if emojiPics.len > 600:
    emojiPics.setLen(0)
    emojiPicAt.clear()

proc emojiAnew() =
  ## (each emoji asked for again: other pictures of them from here on)
  emojiNumber.clear()
  emojiOne = 0
  forgetPictures()
  inc fontGen

proc setEmojiPainter*(painter: proc (cluster: string; size: int): EmojiPixels {.nimcall.}) =
  ## (0.99.59, Daftar's) The app's own emoji -- a set it brings, drawn its way -- in the interface's text from now on:
  ## `painter` gives the picture of one (`cluster`: its characters, a flag's two, a family joined), about `size`
  ## pixels an em, premultiplied 0xAARRGGBB; empty: the system's is drawn (`systemEmoji` calls for that one by hand).
  ## Asked once for each emoji and size, the text laid out again when it changes; nil: the system's own set again.
  ## Emoji in one color (`setColorEmoji(false)`) stay so.
  if not emojiOwn: emojiKits = emojiDrawn
  emojiOwn = painter != nil
  emojiDrawn = if painter != nil: painter else: emojiKits
  emojiAnew()

proc setColorEmoji*(on: bool) =
  ## (0.99.50) Emoji in the interface's text in the system's own colors, where it paints them so
  ## (Android, macOS, iOS, a web page, Linux with a font of them) -- the default --, or in the
  ## text's one color, from the kit's fonts.
  let was = emojiOf != nil
  if on == was: return
  emojiOf = if on: emojiFound else: nil
  emojiAnew()                              # (0.99.51: looked at anew: another painter may be there now)

proc colorEmoji*(): bool = emojiOf != nil
  ## See `setColorEmoji`.

when not defined(retroTiny): emojiOf = emojiFound

# ---- pixel icons in text ------------------------------------------------------
#
# Characters U+10F000 and up are pixel-art icons (see `pixelicons`): in any
# text -- a label, a tool button, a tab, a tree node -- they are drawn as
# color pictures, sharp at every scale (whole device pixels per art pixel),
# 16 x 16 art for small text and 32 x 32 art for big text.

const PixIconFirst* = 0x10F000
  ## The first character of the pixel icons.

var pixIcons: seq[tuple[small, big: Icon]]
var pixReady: seq[bool]          ## the icon is in `pixIcons` (else `pixSource` makes it)
var hdArts: Table[uint64, Icon]
var pixMade: seq[uint16]         # (0.99.60: how often one was set over another: none, for most apps)

proc pixMadeOf(i: int): int {.inline.} = (if i < pixMade.len: int(pixMade[i]) else: 0)
var pixSource: proc (i: int): tuple[small, big: Icon] {.nimcall.}
var pixTwins: seq[tuple[glyph: string; color: uint32]]
var lineIconsOn = false
var lineInk = Color(r: 0, g: 0, b: 0, a: 255)

proc setPixelIcon*(i: int; small: sink Icon; big: sink Icon = Icon()) =
  ## Makes character `PixIconFirst + i` the icon `small` (16 x 16), with
  ## `big` (32 x 32) where text is large.
  if pixIcons.len <= i: pixIcons.setLen(i + 1)
  if pixReady.len <= i: pixReady.setLen(i + 1)
  # (0.99.60: another picture where one was shown already: drawn again, not the one kept of it)
  if pixReady[i]:
    if pixMade.len <= i: pixMade.setLen(i + 1)
    inc pixMade[i]
    for big in 0'u64 .. 1'u64:
      for s in 2'u64 .. 4'u64: hdArts.del((uint64(i) shl 8) or (big shl 4) or s)
  pixIcons[i] = (small, big)
  pixReady[i] = true

proc setPixelIconSource*(count: int; load: proc (i: int): tuple[small, big: Icon] {.nimcall.}) =
  ## Pixel icons 0 ..< `count` made by `load` the first time they are drawn
  ## or measured: an app holds only the icons it shows (the toolkit's own
  ## set is made so). `setPixelIcon` still sets any of them at once.
  pixSource = load
  if pixIcons.len < count: pixIcons.setLen(count)
  if pixReady.len < pixIcons.len: pixReady.setLen(pixIcons.len)

proc loadPixIcon(idx: int) {.inline.} =
  ## (made on the UI thread -- measuring and preparing the frame come first
  ## -- so the threads that draw only read them)
  if idx < pixReady.len and not pixReady[idx] and pixSource != nil:
    pixIcons[idx] = pixSource(idx)
    pixReady[idx] = true

proc setPixelTwin*(i: int; glyph: string; color = 0'u32) =
  ## The line icon drawn for pixel icon `i` when `setLineIcons` is on: a
  ## glyph of the icon font (a Nerd Fonts symbol), in the text's color or
  ## its own (`color`, 0xRRGGBB; 0: the text's).
  if pixTwins.len <= i: pixTwins.setLen(i + 1)
  pixTwins[i] = (glyph, color)

proc setLineIcons*(on: bool; ink = Color(r: 0, g: 0, b: 0, a: 255)) =
  ## Pixel icons drawn as their line twins (`setPixelTwin`) -- crisp at any
  ## size, in the text's color (`ink` where no text color is given, the
  ## buttons' icons): what dark themes and OLED black use, where the pixel
  ## art's black outlines would not show.
  if on != lineIconsOn or ink != lineInk:
    lineIconsOn = on
    lineInk = ink

proc lineIcons*(): bool = lineIconsOn
  ## Whether pixel icons are drawn as line icons (see `setLineIcons`).

proc twinOf(idx: int): tuple[glyph: string; color: uint32] {.inline.} =
  if lineIconsOn and idx >= 0 and idx < pixTwins.len: pixTwins[idx] else: ("", 0'u32)

proc pixelIconChar*(i: int): string =
  ## The character of pixel icon `i` (UTF-8).
  $Rune(PixIconFirst + i)

const noPixIcons = defined(retroTiny) and not defined(retroPixelIcons)
  # (0.99.48: a tiny program that names no pixel icon carries nothing that draws one)

proc hasPixIcons(s: string): bool {.inline.} =
  when noPixIcons: return false
  for i in 0 ..< s.len - 1:
    if s[i] == '\xF4' and s[i + 1] == '\x8F': return true

proc pixArt(idx, boxDev: int): tuple[big: bool; f, size: int] =
  ## Which art (16 or 32) and how many device pixels per art pixel, for a
  ## line `boxDev` device pixels high.
  if idx < 0 or idx >= pixIcons.len: return (false, 1, 16)
  loadPixIcon(idx)
  let bw = pixIcons[idx].big.w
  let sw = max(1, pixIcons[idx].small.w)
  # the detailed art when it is not much smaller than the room, else the
  # small art made bigger; always whole device pixels per art pixel
  let fb = if bw > 0: (boxDev + 4) div bw else: 0
  if fb >= 1: return (true, fb, bw * fb)
  let f = max(1, (boxDev + 4) div sw)
  (false, f, sw * f)

proc scale2x(px: openArray[uint32]; w, h: int): seq[uint32] =
  ## EPX / Scale2x: twice the size, the one-pixel steps of diagonals filled
  ## in (edges stay hard: no new colors).
  result = newSeq[uint32](w * h * 4)
  template at(x, y: int): uint32 = px[clamp(y, 0, h - 1) * w + clamp(x, 0, w - 1)]
  for y in 0 ..< h:
    for x in 0 ..< w:
      let p = at(x, y)
      let a = at(x, y - 1)
      let b = at(x + 1, y)
      let c = at(x - 1, y)
      let d = at(x, y + 1)
      let o = (2 * y) * (2 * w) + 2 * x
      result[o] = if c == a and c != d and a != b: a else: p
      result[o + 1] = if a == b and a != c and b != d: b else: p
      result[o + 2 * w] = if d == c and d != b and c != a: c else: p
      result[o + 2 * w + 1] = if b == d and b != a and d != c: d else: p

proc scale3x(px: openArray[uint32]; w, h: int): seq[uint32] =
  ## AdvMAME3x / Scale3x: three times the size, as Scale2x does it.
  result = newSeq[uint32](w * h * 9)
  template at(x, y: int): uint32 = px[clamp(y, 0, h - 1) * w + clamp(x, 0, w - 1)]
  let W3 = 3 * w
  for y in 0 ..< h:
    for x in 0 ..< w:
      let A = at(x - 1, y - 1)
      let B = at(x, y - 1)
      let C = at(x + 1, y - 1)
      let D = at(x - 1, y)
      let E = at(x, y)
      let F = at(x + 1, y)
      let G = at(x - 1, y + 1)
      let H = at(x, y + 1)
      let I = at(x + 1, y + 1)
      var e = [E, E, E, E, E, E, E, E, E]
      if B != H and D != F:
        e[0] = if D == B: D else: E
        e[1] = if (D == B and E != C) or (B == F and E != A): B else: E
        e[2] = if B == F: F else: E
        e[3] = if (D == B and E != G) or (D == H and E != A): D else: E
        e[5] = if (B == F and E != I) or (H == F and E != C): F else: E
        e[6] = if D == H: D else: E
        e[7] = if (D == H and E != I) or (H == F and E != G): H else: E
        e[8] = if H == F: F else: E
      let o = (3 * y) * W3 + 3 * x
      for k in 0 .. 8: result[o + (k div 3) * W3 + (k mod 3)] = e[k]



proc hdArt(ic: ptr Icon; idx: int; big: bool; f: int): tuple[ic: ptr Icon; f: int] =
  ## (HD) Pixel art magnified `f` times: by Scale2x, Scale3x or both as far
  ## as they go (smooth diagonals, hard edges), the rest by whole pixels.
  if not hdTextOn or f < 2 or ic.w <= 0 or ic.px.len < ic.w * ic.h: return (ic, f)
  let s = if f mod 4 == 0: 4 elif f mod 3 == 0: 3 else: 2
  if f mod s != 0: return (ic, f)
  let key = (uint64(idx) shl 8) or (uint64(ord(big)) shl 4) or uint64(s)
  if key notin hdArts:
    var px = ic.px
    var w = ic.w
    var h = ic.h
    if s == 3: px = scale3x(px, w, h)
    else:
      px = scale2x(px, w, h)
      if s == 4: px = scale2x(px, w * 2, h * 2)
    hdArts[key] = Icon(w: w * s, h: h * s, px: px)
  (addr hdArts[key], f div s)

proc pixIconAdvance(idx, lineH: int): int =
  let (_, _, size) = pixArt(idx, lineH * pxScale)
  (size + pxScale - 1) div pxScale + 1

iterator iconRuns(s: string): tuple[icon: int; a, b: int] =
  ## Pieces of `s`: a pixel icon (`icon` >= 0) or text `s[a ..< b]`.
  var i = 0
  var start = 0
  while i < s.len:
    if i + 3 < s.len and s[i] == '\xF4' and s[i + 1] == '\x8F':
      if i > start: yield (-1, start, i)
      let cp = ((ord(s[i]) and 0x07) shl 18) or ((ord(s[i + 1]) and 0x3F) shl 12) or
               ((ord(s[i + 2]) and 0x3F) shl 6) or (ord(s[i + 3]) and 0x3F)
      yield (cp - PixIconFirst, 0, 0)
      i += 4
      start = i
    else:
      inc i
  if start < s.len: yield (-1, start, s.len)

proc textWidth*(s: string; st: TextStyle): int
  ## Width of `s` in logical pixels.

var iconSegW, iconSegD: string   # (a text's piece between its icons: its room kept, 0.99.20)

proc iconTextWidth(s: string; st: TextStyle): int =
  let lh = lineHeight(st)
  for r in iconRuns(s):
    if r.icon >= 0: result += pixIconAdvance(r.icon, lh)
    else:
      iconSegW.setLen(r.b - r.a)
      if r.b > r.a: copyMem(addr iconSegW[0], unsafeAddr s[r.a], r.b - r.a)
      result += textWidth(iconSegW, st)

proc textWidth*(s: string; st: TextStyle): int =
  ## Width of `s` in logical pixels.
  if s.len == 0: return 0
  if plainAscii(s) and not st.rtl:
    # (0.99.53: most texts, once through them: no icon, no letter another font has to give)
    let f = faceOf(st)
    return int(ceil(asciiWidthEm(s, f) * emOf(st, f) - 0.01))
  if hasPixIcons(s): return iconTextWidth(s, st)
  let f = faceOf(st)
  if not plainAscii(s) and not kitDraws(s, f):
    return (sysTextWidth(s, st) + zoom - 1) div zoom
  let em = widthEm(s, f, (if st.rtl: 1 else: -1), true)
  int(ceil(em * emOf(st, f) - 0.01))

proc textWidthF*(s: string; st: TextStyle): float32 =
  ## (0.99.40) `textWidth` before it is rounded up to a whole pixel: what the pieces of one line
  ## add up to (`textWidth` of them joined is this sum rounded up the same way).
  if s.len == 0: return 0
  if hasPixIcons(s): return float32(iconTextWidth(s, st))
  let f = faceOf(st)
  if not plainAscii(s) and not kitDraws(s, f):
    return float32((sysTextWidth(s, st) + zoom - 1) div zoom)
  widthEm(s, f, (if st.rtl: 1 else: -1), true) * emOf(st, f)

var inkReachCache = initLru[(Hash, uint16, float32, float32, int), tuple[s: string; above, below: int]](4096)
  ## (0.99.16: keyed by the text's hash, the text kept beside -- looked up without it copied)

proc inkReach*(s: string; st: TextStyle): tuple[above, below: int] =
  ## How far the ink of `s`, one line in style `st`, reaches over the top of its line and under
  ## its foot, in logical pixels (0, 0 when it stays in it): the marks of vowelled Arabic -- a
  ## shadda with its vowel over a tall letter, tanween under a deep one. `label`, `paragraph`,
  ## `styledText` and `heading` grow by it, so such a line is not cut or run into its neighbours.
  if s.len == 0 or plainAscii(s): return
  let f = faceOf(st)
  if not kitDraws(s, f): return
  let key = (hash(s) !& hash(fontGen), flagsOf(st), sizeOf(st), textEm, FontH)
  let kept = inkReachCache.lookup(key)
  if kept != nil and kept.s == s: return (kept.above, kept.below)
  let em = emOf(st, f)
  let lh = float32(lineHeight(st))
  let mf = lineBase(st)
  let base = (lh - lineFactor(mf, true) * em) / 2 + ascentFactor(mf, true) * em
  let run = shapeCached(s, f, (if st.rtl: 1 else: -1), true)
  var top = 0'f32
  var foot = 0'f32
  for g in run.glyphs:
    if g.face == fEmoji: continue             # (within the line)
    let ff = face(g.face)
    let b = ff.bounds(int(g.gid))
    if b.x1 <= b.x0: continue                 # (no outline: a space)
    let upm = float32(ff.unitsPerEm)
    top = max(top, (float32(b.y1) / upm + g.y) * em)
    foot = min(foot, (float32(b.y0) / upm + g.y) * em)
  # (a pixel of soft edge is the line's own, and a pixel more past it left alone: lines of the
  # UI's text do not move by a pixel for a damma -- the UI's lines hold most vowelled Arabic
  # to within one at its sizes)
  let up = int(ceil(top - base - 1))
  let down = int(ceil(-foot - (lh - base) - 1))
  result.above = if up >= 2: up else: 0
  result.below = if down >= 2: down else: 0
  discard inkReachCache.put(key, (s, result.above, result.below))

proc plainStyle(bold: bool; mag: int): TextStyle {.inline.} =
  ## (what plain text is in: the UI's, or `withTextStyle`'s)
  result = baseStyle
  result.bold = result.bold or bold
  result.size = sizeOf(baseStyle) * float32(mag)

proc plainTextStyle*(bold = false): TextStyle =
  ## (0.99.29) The style plain text is in now -- the UI's, or `withTextStyle`'s --, bold or not:
  ## what `textWidth(s, bold)` measures in.
  plainStyle(bold, 1)

proc inkReach*(s: string; bold = false): tuple[above, below: int] =
  ## How far the ink of `s` in the UI's text (`textWidth(s, bold)`'s style) reaches out of its
  ## line (see the other `inkReach`).
  inkReach(s, plainStyle(bold, 1))

proc textWidth*(s: string; bold = false; mag = 1): int =
  ## Width of `s` in logical pixels.
  textWidth(s, plainStyle(bold, mag))

type LineMeter* = object
  ## A line of plain ASCII measured as it grows (`add`): `width` is each time what `textWidth`
  ## gives for all of it, without measuring it again from its start -- a paragraph wrapped
  ## word by word costs its letters once, not once for every word of each line. For text in
  ## another style (`ok` false: right to left) measure with `textWidth`.
  face: FaceId
  scale: float32
  em: float32
  prev: int
  ok*: bool              ## measured so: plain ASCII in a left-to-right style

proc lineMeter*(st: TextStyle): LineMeter =
  ## An empty line in style `st`.
  let f = faceOf(st)
  LineMeter(face: f, scale: emOf(st, f), prev: -1, ok: not st.rtl)

proc lineMeter*(bold = false; mag = 1): LineMeter =
  ## An empty line in the UI's text (`textWidth(s, bold, mag)`'s style).
  lineMeter(plainStyle(bold, mag))

proc add*(m: var LineMeter; s: openArray[char]) {.inline.} =
  ## `s` (plain ASCII: 32..126) after the line.
  asciiCarry(m.em, m.prev, s, m.face)

proc width*(m: LineMeter): int {.inline.} =
  ## The line's width in logical pixels: `textWidth` of all that was added.
  if m.prev < 0: 0 else: int(ceil(m.em * m.scale - 0.01))

proc text*(x, y: int; s: string; c: Color; st: TextStyle)
  ## Draw `s` in style `st`, the top-left corner of its line at `x`, `y`.

proc iconText(x, y: int; s: string; c: Color; st: TextStyle) =
  ## Text with pixel icons in it: the pieces one after the other. An icon
  ## in a gray color (disabled) is drawn embossed, as Windows did.
  let lh = lineHeight(st)
  let disabled = c.r == c.g and c.g == c.b and c.r in 96'u8 .. 176'u8
  var cx = x
  for r in iconRuns(s):
    if r.icon >= 0:
      let w = pixIconAdvance(r.icon, lh)
      let tw = twinOf(r.icon)
      if tw.glyph.len > 0:
        # (a line icon: the symbol in the text's color, as big as the line's
        # letters, in the pixel icon's room)
        let ist = TextStyle(size: st.size * 1.18, bold: false)
        let gw = textWidth(tw.glyph, ist)
        let col = if tw.color != 0 and not disabled: Color(r: uint8(tw.color shr 16), g: uint8(tw.color shr 8),
                                                           b: uint8(tw.color), a: 255)
                  else: c
        text(cx + (w - gw) div 2, y + (lh - lineHeight(ist)) div 2, tw.glyph, col, ist)
      elif intersect(rect(cx, y - 2, w, lh + 4), curClip).w > 0 and
         r.icon < pixIcons.len:
        add Cmd(kind: ckPixIcon, r: rect(cx, y, w - 1, lh), clip: curClip,
                a: r.icon.int32, flags: uint8(ord(disabled)))
        mixLast(uint64(r.icon) * 0x9E3779B97F4A7C15'u64 + uint64(ord(disabled)))
        if pixMadeOf(int(r.icon)) != 0: mixLast(uint64(pixMadeOf(int(r.icon))))
      cx += w
    else:
      iconSegD.setLen(r.b - r.a)
      if r.b > r.a: copyMem(addr iconSegD[0], unsafeAddr s[r.a], r.b - r.a)
      let sw = textWidth(iconSegD, st)
      text(cx, y, iconSegD, c, st)
      cx += sw

const
  OutlineShift = 10
    ## (a vector text command's flags from bit 10, four of them: its outline's width, logical pixels -- 0.99.1)
  OutlineBits = 0x3C00'u16

var
  textAheadOn* = true
    ## (0.99.7) The glyphs of text a view's height out of sight made while nothing moves
    ## (`prepareTextAhead`): a row scrolled in draws letters made already.
const TextAheadMost = 128           # (lines held at most)

proc setTextAhead*(on: bool) =
  ## (0.99.37) Text out of sight made ahead while nothing moves, or not (`textAheadOn`: read it).
  textAheadOn = on

var
  # (a ring of slots kept: a line noted copies its text into a slot's string, whose room stays --
  # nothing allocated a frame once the slots have grown)
  textAhead: array[TextAheadMost, tuple[x, y: int; s: string; color: uint32; bold: bool; flags: uint16;
                                       size: float32; everywhere: bool]]
  aheadFirst, aheadCount: int
  aheadSeen: array[4096, uint64]    # (the lines noted lately, by their hash: each made once)

for t in textAhead.mitems: t.s = newStringOfCap(80)   # (a line's room made once, as the program starts)

proc noteTextAhead(x, y: int; s: string; c: Color; st: TextStyle; outline: int; everywhere = false) =
  ## (a line just out of view: held for `prepareTextAhead`, once; `everywhere`: `warmText`'s, for
  ## wherever it will be drawn)
  if s.len > 400 or hasPixIcons(s) or
     not (plainAscii(s) or not faceMade(faceOf(st)) or kitDraws(s, faceOf(st))): return
  var k = 0xcbf29ce484222325'u64 xor uint64(cast[uint32](sizeOf(st))) xor (uint64(flagsOf(st)) shl 40) xor
          (uint64(ord(st.bold)) shl 60) xor uint64(x and 3) shl 56
  for ch in s: k = (k xor ord(ch).uint64) * 0x100000001B3'u64
  if k == 0 or aheadSeen[int(k and 4095)] == k: return
  aheadSeen[int(k and 4095)] = k
  if aheadCount == TextAheadMost:                 # (full: the oldest goes)
    aheadFirst = (aheadFirst + 1) mod TextAheadMost
    dec aheadCount
  let i = (aheadFirst + aheadCount) mod TextAheadMost
  textAhead[i].x = x
  textAhead[i].y = y
  textAhead[i].s.setLen(0)
  textAhead[i].s.add s
  textAhead[i].color = pack(c)
  textAhead[i].bold = st.bold
  textAhead[i].flags = flagsOf(st) or uint16(outline shl OutlineShift)
  textAhead[i].size = sizeOf(st)
  textAhead[i].everywhere = everywhere
  inc aheadCount

var facesAhead: seq[FaceId]      # (`warmFont`'s: unpacked on a thread, read while nothing moves)

proc warmFont*(st = TextStyle()) =
  ## (0.99.46) The font text in `st` is drawn in made ready before a frame needs it: unpacked on a
  ## thread of its own now, read while nothing moves. A font of the kit's is unpacked by the first
  ## frame that measures or draws in it -- 8 to 10 ms for FreeMono, 17 on a phone, the longest frame
  ## of a scroll that brings the first line of code (Jamra). Call it when a page that may have such
  ## text opens, or at the start; asked again it costs nothing. `warmText` does it for its style by
  ## itself. (`-d:retroFonts` without that font: nothing.)
  ##
  ## .. code-block:: nim
  ##   warmFont(style(mono = true))            # (a thread that may have code in it)
  let id = faceOf(st)
  if faceMade(id) or id in facesAhead: return
  unpackSourceSoon(id)
  facesAhead.add id

proc fontsAheadWaiting*(): int = facesAhead.len
  ## (0.99.46) The fonts `warmFont` has still to read.

proc prepareFontsAhead*(budgetMs = 3.0) =
  ## (0.99.46; the kit calls it while the app waits for input and nothing moves) `warmFont`'s fonts
  ## read, those a thread has unpacked meanwhile.
  let t0 = getMonoTime()
  var i = 0
  while i < facesAhead.len and float((getMonoTime() - t0).inMicroseconds) < budgetMs * 1000:
    if faceUnpacked(facesAhead[i]):
      discard face(facesAhead[i])
      facesAhead.del i
    else: inc i

proc warmText*(texts: openArray[string]; st = TextStyle(); color = Color(r: 0, g: 0, b: 0, a: 255)) =
  ## (0.99.15) The glyphs of `texts` in `st` made while nothing moves (`prepareTextAhead`), and on
  ## the GPU sent to its atlas then: a page about to show -- the next tab's, a pager's next --
  ## draws its first frame with letters ready (Dial's World page made 88 glyphs and sent 138
  ## masks in its first frame, 13 ms). `color`: the text's -- a glyph is the same in every color
  ## (0.99.23: said; what makes one apart is its face, its size to a quarter of a pixel, the quarter
  ## of a pixel it falls on, sharp text (`setSubpixelText`) and an outline; on the GPU small text,
  ## under 20 pixels, has its own).
  ## 0.99.17: in each of the four places a letter can fall between two pixels -- a glyph is made
  ## for its quarter of a pixel, and a line warmed at the left edge had only those of its own
  ## (Dial's desktop World page still made 26 in its first frame); and 8 ms at a time while
  ## nothing moves, not 3. The report says, for a page's first frame, what was still made
  ## ("glyphs not made ahead").
  ##
  ## (0.99.18) What it costs: each letter four times -- its four quarters of a pixel --, a
  ## letter of 16 pixels some 1.3 KB in the mask atlas then (a light one on a dark color twice
  ## that; the screen's color strips three times): warm a page's own words, not a font's. On the
  ## GPU they go in the atlas only where it has room: an atlas is never made bigger for letters
  ## made ahead -- the page's first frame makes it bigger if it must. The report prints the
  ## styles as this takes them ("size 0.75, 12 px"). Words not known at the first frames -- the
  ## GPU's name before it is up, a list being read -- are warmed once they are: after
  ## `framesShown() >= 3`, say, not at the start.
  warmFont(st)                       # (0.99.46: its font unpacked on a thread, not by the first line made)
  for s in texts: noteTextAhead(0, 0, s, color, st, 0, everywhere = true)

proc textAheadWaiting*(): int = aheadCount
  ## (0.99.7) Lines out of view whose glyphs `prepareTextAhead` has still to make.

when defined(retroInkCheck):
  var inkSeen*: seq[tuple[r: Rect; s: string; c: Color; size: float32]]
    ## (0.99.46, `-d:retroInkCheck`, tests/test_inks: every line of words drawn, what of it shows,
    ## its color)
  var faceSeen*: seq[tuple[r: Rect; radius: float; lines: int]]
    ## (0.99.47: ... and every rounded face, `lines` drawn before it: the words after it may lie on it)
  var wordsSeen*: seq[tuple[r: Rect; s: string]]
    ## (0.99.48, `retrokit check`: ... and each line whole, whatever of it shows)
  var inkHidden*: bool
    ## (... and with this on, none drawn: the faces under them alone)
  var inkPaint*: Color
    ## (... all drawn in this color: those of which nothing shows are under something)

proc wordsHash(s: string): uint64 {.inline.} =
  ## (a text's hash, eight letters at a time: 0.99.53)
  result = 0xcbf29ce484222325'u64 xor uint64(s.len)
  var i = 0
  while i + 8 <= s.len:
    var v: uint64
    copyMem(addr v, unsafeAddr s[i], 8)
    result = (result xor v) * 0x9E3779B97F4A7C15'u64
    result = result xor (result shr 32)
    i += 8
  if i < s.len:
    var v = 0'u64
    copyMem(addr v, unsafeAddr s[i], s.len - i)
    result = (result xor v) * 0x9E3779B97F4A7C15'u64
    result = result xor (result shr 29)

proc textWith(x, y: int; s: string; c: Color; st: TextStyle; outline = 0): bool =
  ## (`text`; `outline` > 0: its letters' outline that many logical pixels thick, drawn as one --
  ## false when `s` is not the kit's own vector text: the caller draws it another way)
  if c.a == 1: return true                 # (withAlpha(c, 0): nothing, 0.99)
  if s.len == 0: return true
  # (0.99.53: a line two views down or more is nothing's, whatever is in it)
  if y - outline >= curClip.y + 2 * curClip.h and curClip.h > 0 and outline == 0: return true
  let h = lineHeight(st)
  if y + h < curClip.y - curClip.h and curClip.h > 0 and outline == 0: return true
  let plain = plainAscii(s)
  if not plain and hasPixIcons(s):
    if outline > 0: return false
    iconText(x, y, s, c, st)
    return true
  # (a line above or below the clip draws nothing: not measured, not kept --
  # the rows of a long page out of view; 0.99.7: one within a view's height of it is noted, its
  # glyphs made while nothing moves -- `prepareTextAhead` --, ready when it scrolls in)
  if y - outline >= curClip.y + curClip.h or y + h + outline <= curClip.y:
    if textAheadOn and curClip.h > 0 and y < curClip.y + 2 * curClip.h and y + h > curClip.y - curClip.h:
      noteTextAhead(x, y, s, c, st, outline)
    return true
  let w = textWidth(s, st)
  if intersect(rect(x - outline, y - outline, w + 2 * outline, h + 2 * outline), curClip).w == 0: return true
  when defined(retroInkCheck):
    if outline == 0:
      inkSeen.add (intersect(rect(x, y, w, h), curClip), s, c, float32(sizeOf(st)))
      wordsSeen.add (rect(x, y, w, h), s)
    if inkHidden: return true
    let c = if inkPaint.a != 0: inkPaint else: c
  let kind = if plain or kitDraws(s, faceOf(st)): ckVText else: ckSysText
  if outline > 0 and kind != ckVText: return false
  let a = arena.len
  arena.add s
  add Cmd(kind: kind, color: packText(c), bold: st.bold, flags: flagsOf(st) or uint16(outline shl OutlineShift),
          size: sizeOf(st), r: rect(x, y, w, h), clip: curClip,
          a: a.int32, b: s.len.int32)
  mixLast(wordsHash(s) + uint64(outline))
  true

proc text*(x, y: int; s: string; c: Color; st: TextStyle) =
  ## Draw `s` in style `st`, the top-left corner of its line at `x`, `y`.
  discard textWith(x, y, s, c, st)

proc textOutlined*(x, y: int; s: string; fill, outline: Color; st: TextStyle; width = 1) =
  ## `s` in `fill` with an outline of `outline` round its letters, `width` logical pixels thick
  ## (0.99): a caption on a picture, a place's large numeral. Hollow letters: `fill` the color
  ## of what is under them; the outline alone: `withAlpha(fill, 0)`.
  ##
  ## 0.99.1: the outline drawn once -- each letter's grown from it in the glyph cache (round, up to
  ## 15 pixels thick), on the GPU as on the CPU; text the kit does not draw itself (the system's,
  ## with icons in it) is still drawn round its place.
  if s.len == 0: return
  let w = clamp(width, 1, 15)
  if outline.a != 1 and not textWith(x, y, s, outline, st, w):
    # (the letters drawn round their place, a pixel apart out to the outline's width: the
    # outline is their union)
    for dy in -w .. w:
      for dx in -w .. w:
        if (dx != 0 or dy != 0) and dx * dx + dy * dy <= w * w + w:
          text(x + dx, y + dy, s, outline, st)
  text(x, y, s, fill, st)

proc text*(x, y: int; s: string; c: Color; bold = false; mag = 1) =
  ## Draw `s` with its top-left corner at `x`, `y` (transparent background).
  text(x, y, s, c, plainStyle(bold, mag))

type Align* = enum
  ## Where text goes: from its left end, round its middle, to its right end -- in a grid's cell,
  ## a report's paragraph (`retroui/business`, `retroui/report`), and from `x` (`text(align)`,
  ## 0.99.9).
  alLeft, alCenter, alRight

proc anchoredX*(x: int; w: int; align: Align): int {.inline.} =
  ## (`x` the `align` point of something `w` wide: its left end)
  case align
  of alLeft: x
  of alCenter: x - w div 2
  of alRight: x - w

proc text*[S: TextStyle](x, y: int; s: string; c: Color; st: S; align: Align) =
  ## `s` with `x` its left end, its middle (`alCenter`: a label under a dial) or its right end
  ## (`alRight`: a number in a column), its line's top at `y` (0.99.9). (0.99.42: generic, so that
  ## with both named -- `text(x, y, s, c, align = alCenter, st = ...)` -- the overload below is
  ## the one meant, not two of them: it does the same.)
  text(anchoredX(x, (if align == alLeft: 0 else: textWidth(s, st)), align), y, s, c, TextStyle(st))

proc text*(x, y: int; s: string; c: Color; align: Align; st = TextStyle()) =
  ## `s` with `x` its left end, its middle or its right end (0.99.9): `text(x, y, s, c, align =
  ## alCenter)`.
  text(x, y, s, c, st, align)

const CellText = 0x80'u16
  ## (a vector text command's flag: each letter in a cell of its own, `textCells`)

proc textCells*(x, y: int; s: string; c: Color; st: TextStyle; cellW: int) =
  ## Plain ASCII `s` in style `st` (monospaced: `mono`), each letter in a cell of its own
  ## `cellW` wide from `x` -- where `text` would put each one alone: a terminal's row, a grid of
  ## letters. One command for all of them, not one a letter. Not plain ASCII: drawn by `text`.
  if s.len == 0 or c.a == 1: return        # (withAlpha(c, 0): nothing)
  if st.rtl or not plainAscii(s):
    text(x, y, s, c, st)
    return
  let h = lineHeight(st)
  if y >= curClip.y + curClip.h or y + h <= curClip.y: return
  let w = cellW * s.len
  if intersect(rect(x, y, w, h), curClip).w == 0: return
  let a = arena.len
  arena.add s
  add Cmd(kind: ckVText, color: packText(c), bold: st.bold, flags: flagsOf(st) or CellText,
          size: sizeOf(st), r: rect(x, y, w, h), clip: curClip, a: a.int32, b: s.len.int32)
  var th = 0xcbf29ce484222325'u64 xor uint64(cellW)
  for ch in s: th = (th xor ord(ch).uint64) * 0x100000001B3'u64
  mixLast(th)

proc textScaleNow*(): float32 = sizeOf(baseStyle)
  ## How many times the UI's size plain text is now (`withTextStyle`; else 1).

proc textStyleNow*(): TextStyle = baseStyle
  ## The style plain text is in now (`withTextStyle`; the default: the UI's).

proc setTextStyleNow*(st: TextStyle; h, ascent: int) =
  ## (what `withTextStyle` puts back)
  baseStyle = st
  FontH = h
  FontAscent = ascent

proc beginTextStyle*(st: TextStyle) =
  ## Plain text in style `st` from here on (see `withTextStyle`): sizes
  ## multiply, `FontH` and `FontAscent` follow.
  if st == TextStyle(): return            # (the UI's own: as it is)
  var n = st
  n.size = sizeOf(st) * sizeOf(baseStyle)
  n.bold = st.bold or baseStyle.bold
  n.italic = st.italic or baseStyle.italic
  n.serif = st.serif or baseStyle.serif
  n.mono = st.mono or baseStyle.mono
  n.read = st.read or baseStyle.read
  n.light = st.light or baseStyle.light
  if n.font == 0: n.font = baseStyle.font
  baseStyle = n
  let e = textEm * n.size
  let mf = lineBase(n)
  FontH = max(8, int(round(e * lineK(mf))))
  FontAscent = int(round((float32(FontH) - lineFactor(mf, true) * e) / 2 + ascentFactor(mf, true) * e))

template withTextStyle*(st: TextStyle; body: untyped) =
  ## Plain text -- what the controls draw their labels, their numbers and
  ## what is typed in -- is in style `st` while `body` runs: a button with
  ## a large bold label, a number box with large digits. `FontH` follows,
  ## so the controls inside lay their text out by it.
  let savedStyle = textStyleNow()
  let savedH = FontH
  let savedAscent = FontAscent
  beginTextStyle(st)
  try:
    body
  finally:
    setTextStyleNow(savedStyle, savedH, savedAscent)

# ---- Shapes -----------------------------------------------------------------
#
# Filled outlines in logical coordinates (fractions allowed), anti-aliased
# at the screen's full resolution: circles stay round at any size.

proc beginPath(): int =
  result = pathArena.len

const
  PathShaded = 1'u8     ## (a path's flags: shaded from its color to `mag`'s, top to foot)
  PathRound = 2'u8      ## (a rectangle with rounded corners, `size` its radius: drawn by spans)
  PathFrame = 4'u8      ## (with PathRound: its outline, `mag` / 256 thick)
  PathSmooth = 8'u8     ## (with PathRound: its corners a squircle's continuous curve)
  PathSoft = 16'u8      ## (with PathRound: its edge fading out over `mag` / 256 pixels: a shadow)
  PathHollow = 32'u8    ## (with PathSoft: none of it where it is whole -- what covers it is there)
  PathFade = 64'u8      ## (with PathShaded: its alpha from `flags`' high byte at its top to `mag`'s
                        ## high byte at its foot -- `color`'s own alpha unused -- 0.99)
  PathCircle = 128'u8   ## (0.99.9: a disc or a ring -- `size` its radius, `mag` / 256 its hole's --
                        ## drawn exactly, on the GPU by its shader: no mask made for it)
  PathLine = PathCircle or PathFrame
    ## (0.99.11: a thick line -- its four corners the points --, each pixel's cover by its distance
    ## from it, on the GPU by its shader: `lineOf`)
  PathArc = PathCircle or PathSoft
    ## (0.99.11: an arc -- the points its middle, its ends, its middle point, its edge there and its
    ## box --, the same way; with PathHollow its ends round: `arcOf`)
  PathKind = PathCircle or PathFrame or PathSoft    ## (what tells a line and an arc from a disc)
  PathDiscs = PathCircle or PathHollow
    ## (0.99.35: many discs of one size and color as one command -- `discs` --, each its four
    ## extremes and a NaN pair; `size` their radius: on the GPU a quad each of the disc's shader, in
    ## one draw; on the CPU each one's cover)
  PathKindDiscs = PathCircle or PathFrame or PathSoft or PathHollow   ## (what tells many discs)

var headlessFrames* = false
  ## The window is kept in memory (`retroui/headless`): pictures made of it are not caught in
  ## the middle of a change -- a scheme's colors fading in (`fadeToTheme`) are there at once.

var smoothCorners* = false
  ## The rounded rectangles drawn from here have smooth corners -- a squircle's continuous
  ## curve (|x|^4 + |y|^4), as the glass material's, with no point where the arc meets the
  ## straight side -- not a circle's arc: `roundRect`, `roundRectShaded`, `roundFrame` and the
  ## controls drawn with them (a capsule, a card, the Glass look's buttons). Each also takes
  ## `smooth` itself.

proc hides(c: Cmd; r: Rect): bool =
  ## (what `c` draws lies over all of `r`: a dialog's face, a menu, a picture -- not a line round it,
  ## a frame, a path of the app's)
  let on = intersect(c.r, if c.kind == ckFill: c.r else: c.clip)
  if on.w < r.w or on.h < r.h or on.x > r.x or on.y > r.y or on.x + on.w < r.x + r.w or
     on.y + on.h < r.y + r.h: return false
  case c.kind
  of ckFill, ckMaterial, ckBitmap, ckBlur: true
  of ckPath: (c.flags and uint16(PathFrame or PathHollow)) == 0 and
             ((c.flags and uint16(PathRound)) != 0 or on == screenRect)
  else: false

iterator shownWords*(): tuple[r, clip: Rect; st: TextStyle; s: string] =
  ## (0.99.48) The lines of words the last frame drew, in the order they were drawn, where they show:
  ## not those something drawn later covers (a dialog, a menu). What a web page lays its own text
  ## over the picture from, and tests read.
  for l in 0 ..< MaxLayers:
    for i in 0 ..< layers[l].len:
      let c = layers[l][i]
      if c.kind notin {ckVText, ckSysText} or c.b <= 0 or (c.flags and OutlineBits) != 0: continue
      let r = intersect(c.r, c.clip)
      if r.w <= 0 or r.h <= 0: continue
      var hidden = false
      block look:
        for m in l ..< MaxLayers:
          for j in (if m == l: i + 1 else: 0) ..< layers[m].len:
            if layers[m][j].kind in {ckFill, ckMaterial, ckBitmap, ckBlur, ckPath} and
               layers[m][j].hides(r):
              hidden = true
              break look
      if hidden: continue
      var st = styleOf(c.flags, c.size)
      st.bold = c.bold
      yield (c.r, c.clip, st, arena[c.a ..< c.a + c.b])

proc firstPoint(a: int): (float64, float64) {.inline.} =
  ## (a path's first point, its points hashed from it: 0 where it is not a number)
  let x = float64(pathArena[a])
  let y = float64(pathArena[min(a + 1, pathArena.high)])
  result = ((if x == x: x else: 0.0), (if y == y: y else: 0.0))

proc pointBits(x, y, x0, y0: float64): uint64 {.inline.} =
  ## (a point from another, each way in 32 bits of its own. 0.99.60: mixed in with `mix`, which brings the top bits down
  ## -- multiplied only, a sign stayed the top bit it was, and two of them undid each other: a shape and its mirror
  ## image, an arrow left and right, an arc on one side and the other, were the same number, and the kit did not draw
  ## what had turned, nor ask the graphics card for another mask)
  uint64(cast[uint32](float32(x - x0))) or (uint64(cast[uint32](float32(y - y0))) shl 32)

proc anchorOf(x, y: float64; box: Rect): uint64 {.inline.} =
  ## (where a path's first point is in its box, to the bit: a whole pixel moved, the same)
  pointBits(x, y, float64(box.x), float64(box.y))

proc endPath(a: int; c: Color; bottom = Color(); circle = 0.0; hole = 0.0; kind = 0'u8) =
  ## (`bottom`'s alpha not 0: the shape shaded from `c` at its top to `bottom` at its foot. A
  ## rectangle, its corners rounded or not: `roundPath`)
  let n = pathArena.len - a
  if n < 6:
    pathArena.setLen(a)
    return
  var x0, y0 = 1e9'f32
  var x1, y1 = -1e9'f32
  # (the points hashed in the same pass, when `add` does not move them: a
  # mirrored frame's are hashed after)
  let fused = mirrorW <= 0
  var ph = 0x84222325'u64
  let hi = pathArena.high
  # (0.99.44: its points from its first, as GPUI Fast keys its paths -- the same shape moved whole
  # pixels hashed the same, its mask or tiles kept on the GPU found again; where that first point is
  # in its box mixed in after: with the box in the command's own hash, where it is all the same)
  let (fx0, fy0) = firstPoint(a)
  var i = a
  while i < pathArena.len:
    let x = pathArena[i]
    if x == x:                       # not the NaN that ends a contour
      x0 = min(x0, x); x1 = max(x1, x)
      y0 = min(y0, pathArena[i+1]); y1 = max(y1, pathArena[i+1])
    if fused: mix(ph, pointBits(float64(x), float64(pathArena[min(i + 1, hi)]), fx0, fy0))
    i += 2
  let bb = rect(int(floor(x0)), int(floor(y0)), int(ceil(x1)) - int(floor(x0)) + 1,
                int(ceil(y1)) - int(floor(y0)) + 1)
  if intersect(bb, curClip).w == 0:
    pathArena.setLen(a)
    return
  # (a color's alpha, when it is not 0 or 255: the shape see-through)
  let al = if c.a == 0 or c.a == 255: 0'u32 else: uint32(c.a)
  var fl = 0'u16
  var mag = 0'i32
  if bottom.a != 0:
    fl = PathShaded
    mag = cast[int32](pack(bottom))
  if circle > 0 and bottom.a == 0 and circle * float(pxScale) < 4000:
    fl = fl or PathCircle
    mag = int32(hole * 256)
  fl = fl or kind                  # (0.99.11: a line's, an arc's)
  add Cmd(kind: ckPath, color: pack(c) or (al shl 24), r: bb, clip: curClip, a: a.int32,
          b: n.int32, flags: fl, mag: mag,
          size: float32(if (fl and PathCircle) != 0: circle else: 0.0))
  if not fused:
    ph = 0x84222325'u64
    let (mx0, my0) = firstPoint(a)
    for k in countup(a, pathArena.high, 2):
      mix(ph, pointBits(float64(pathArena[k]), float64(pathArena[min(k + 1, pathArena.high)]), mx0, my0))
    mix(ph, anchorOf(mx0, my0, layers[curLayer][^1].r))
  else: mix(ph, anchorOf(fx0, fy0, bb))
  mixLast(ph)

proc pt(x, y: float) {.inline.} =
  pathArena.add float32(x)
  pathArena.add float32(y)

proc closeContour() {.inline.} =
  pathArena.add NaN
  pathArena.add NaN

proc polygon*(pts: openArray[(float, float)]; c: Color) =
  ## A filled polygon (any shape; where it crosses itself, it is filled).
  if c.a == 1: return                      # (withAlpha(c, 0): nothing, 0.99)
  let a = beginPath()
  # (the arena made long enough once, the points written in)
  pathArena.setLen(a + 2 * pts.len + 2)
  for i in 0 ..< pts.len:
    pathArena[a + 2 * i] = float32(pts[i][0])
    pathArena[a + 2 * i + 1] = float32(pts[i][1])
  pathArena[a + 2 * pts.len] = NaN
  pathArena[a + 2 * pts.len + 1] = NaN
  endPath(a, c)

proc fillContours*(contours: openArray[seq[(float, float)]]; c: Color; ox = 0.0; oy = 0.0;
                   k = 1.0) =
  ## Filled outlines as one shape -- where they overlap, filled once (turned
  ## the same way they join; the other way, one cuts a hole in another) --
  ## each point (x, y) drawn at (x * `k` + `ox`, y * `k` + `oy`): a drawing
  ## kept in its own units, panned and zoomed.
  let a = beginPath()
  for cn in contours:
    if cn.len < 3: continue
    for (x, y) in cn: pt(x * k + ox, y * k + oy)
    closeContour()
  endPath(a, c)

var unitCircle: array[2, array[161, seq[(float, float)]]]
  ## the cosines and sines of a circle's `n` steps (one way round and the
  ## other), worked out once: discs are drawn in great numbers (a chart's
  ## points) every frame

proc circlePoints(cx, cy, r: float; reverse = false) =
  let n = clamp(int(r * float(pxScale) * 0.9) + 8, 8, 160)
  let rv = ord(reverse)
  if unitCircle[rv][n].len != n:
    var steps = newSeq[(float, float)](n)
    for i in 0 ..< n:
      let t = (if reverse: -1.0 else: 1.0) * 2 * PI * float(i) / float(n)
      steps[i] = (cos(t), sin(t))
    unitCircle[rv][n] = steps
  let o = pathArena.len
  pathArena.setLen(o + 2 * n + 2)
  let steps = addr unitCircle[rv][n]
  for i in 0 ..< n:
    pathArena[o + 2 * i] = float32(cx + r * steps[i][0])
    pathArena[o + 2 * i + 1] = float32(cy + r * steps[i][1])
  pathArena[o + 2 * n] = NaN
  pathArena[o + 2 * n + 1] = NaN

proc disc*(cx, cy, r: float; c: Color) =
  ## A filled circle centered at `cx`, `cy`.
  if c.a == 1: return                      # (withAlpha(c, 0): nothing, 0.99)
  if r <= 0: return
  let a = beginPath()
  if r * float(pxScale) < 4000:
    # (0.99.34: drawn by its middle and radius -- the GPU's shader, the CPU's own cover --, its
    # points only its four extremes, where its box and its middle are: a dot matrix's hundreds of
    # dots a frame wrote a dozen points each)
    pathArena.setLen(a + 10)
    pathArena[a] = float32(cx + r)
    pathArena[a + 1] = float32(cy)
    pathArena[a + 2] = float32(cx)
    pathArena[a + 3] = float32(cy + r)
    pathArena[a + 4] = float32(cx - r)
    pathArena[a + 5] = float32(cy)
    pathArena[a + 6] = float32(cx)
    pathArena[a + 7] = float32(cy - r)
    pathArena[a + 8] = NaN
    pathArena[a + 9] = NaN
  else: circlePoints(cx, cy, r)
  endPath(a, c, circle = r)

proc ring*(cx, cy, r, width: float; c: Color) =
  ## A circle's outline, `width` thick, inside radius `r`.
  if c.a == 1: return                      # (withAlpha(c, 0): nothing, 0.99)
  if r <= 0 or width <= 0: return
  let a = beginPath()
  circlePoints(cx, cy, r)
  if width < r: circlePoints(cx, cy, r - width, reverse = true)
  endPath(a, c, circle = r, hole = max(0.0, r - width))

proc arc*(cx, cy, r, a0, a1, width: float; c: Color; round = true; to = Color(); glow = 0.0)

proc alphaOf(c: Color): int {.inline.} = (if c.a == 0: 255 else: int(c.a))
  ## (a color's alpha: 0 is opaque in a `Color` made without one)

proc mixColor2(a, b: Color; t: float): Color =
  ## (`a` moved `t` of the way to `b`, its alpha too)
  template m(x, y: int): uint8 = uint8(clamp(int(float(x) + (float(y) - float(x)) * t + 0.5), 1, 255))
  Color(r: m(int(a.r), int(b.r)), g: m(int(a.g), int(b.g)), b: m(int(a.b), int(b.b)),
        a: m(alphaOf(a), alphaOf(b)))

proc arcPlain(cx, cy, r, a0, a1, width: float; c: Color; round: bool) =
  ## (one arc in one color: `arc`'s)
  if c.a == 1 or r <= 0 or width <= 0 or a0 == a1: return
  if abs(a1 - a0) >= 2 * PI:
    ring(cx, cy, r, width, c)
    return
  let w = min(width, r)
  let mid = r - w / 2
  let m = (a0 + a1) / 2
  # (0.99.11: drawn exactly -- each pixel by its distance from the arc, the GPU's shader the same:
  # a dial's value that grows each frame sends nothing to the GPU. Its points: its middle, its
  # ends and its middle point on the line along it, its edge there, its box -- a mirrored frame
  # moves them as they are)
  let a = beginPath()
  pt(cx, cy)
  pt(cx + mid * cos(a0), cy + mid * sin(a0)); pt(cx + mid * cos(a1), cy + mid * sin(a1))
  pt(cx + mid * cos(m), cy + mid * sin(m)); pt(cx + r * cos(m), cy + r * sin(m))
  pt(cx - r - 1, cy - r - 1); pt(cx + r + 1, cy + r + 1)
  closeContour()
  endPath(a, c, kind = PathArc or (if round: PathHollow else: 0'u8))

proc arc*(cx, cy, r, a0, a1, width: float; c: Color; round = true; to = Color(); glow = 0.0) =
  ## A part of a circle's outline (0.99.9), `width` thick inside radius `r`, from angle `a0` to
  ## `a1` -- radians, as a canvas's `arc`: 0 at three o'clock, going clockwise on the screen; `a1`
  ## less than `a0` goes the other way --, its ends round (`round`) or cut square: a dial's
  ## track and its value, a progress ring, a gauge. A whole turn or more is `ring`.
  ## `to` (0.99.32): the color it turns to along it, `c` at `a0` (a gradient); `glow`: pixels of
  ## a soft light of its color round it. Both drawn as arcs: the GPU's shapes, no picture.
  if c.a == 1 or r <= 0 or width <= 0 or a0 == a1: return
  let w = min(width, r)
  if glow > 0:
    # (the light: wider arcs under it, fainter outward)
    for k in countdown(3, 1):
      let g = glow * float(k) / 3
      var tint = if to.a != 0: mixColor2(c, to, 0.5) else: c
      tint.a = uint8(max(1, alphaOf(tint) * (4 - k) div 12))
      arcPlain(cx, cy, r + g, a0, a1, w + 2 * g, tint, true)
  if to.a == 0 or to == c or abs(a1 - a0) >= 2 * PI:
    arcPlain(cx, cy, r, a0, a1, width, c, round)
    return
  # (a gradient: pieces cut square, a little over each other when they are opaque, the ends
  # rounded by a disc of their color)
  let n = clamp(int(abs(a1 - a0) / 0.1) + 1, 2, 48)
  let mid = r - w / 2
  let over = if alphaOf(c) == 255 and alphaOf(to) == 255: 0.6 / max(1.0, mid) else: 0.0
  let dir = if a1 > a0: 1.0 else: -1.0
  for i in 0 ..< n:
    let s0 = a0 + (a1 - a0) * float(i) / float(n)
    let s1 = a0 + (a1 - a0) * float(i + 1) / float(n) + (if i < n - 1: over * dir else: 0.0)
    arcPlain(cx, cy, r, s0, s1, w, mixColor2(c, to, (float(i) + 0.5) / float(n)), false)
  if round:
    disc(cx + mid * cos(a0), cy + mid * sin(a0), w / 2, c)
    disc(cx + mid * cos(a1), cy + mid * sin(a1), w / 2, to)

var apartKnown: Table[Hash, bool]   # (0.99.20: the answers for dots seen before -- a clock's digits)

proc discsApart(points: openArray[(float, float)]; r: float): bool =
  ## (no two of the discs overlap: sorted across, each against those within a diameter of it;
  ## the answer for the same dots kept -- the sort made a list each frame. 0.99.34: the same dots
  ## anywhere are the same: kept by where each is from the first -- a clock's digits on a card
  ## that moves, scrolled or rising as its page opens, were sorted again each frame)
  var h = hashF(r)
  let (x0, y0) = points[0]
  for p in points: h = h !& hashF(p[0] - x0) !& hashF(p[1] - y0)
  apartKnown.withValue(h, v): return v[]
  if apartKnown.len > 1024: apartKnown.clear()
  apartKnown[h] = false
  var xs = newSeqOfCap[(float, float)](points.len)
  for p in points: xs.add p
  xs.sort(proc (a, b: (float, float)): int = cmp(a[0], b[0]))
  let d = 2 * r
  for i in 0 ..< xs.len:
    var j = i + 1
    while j < xs.len and xs[j][0] - xs[i][0] < d:
      let dy = xs[j][1] - xs[i][1]
      let dx = xs[j][0] - xs[i][0]
      if dx * dx + dy * dy < d * d: return false
      inc j
  apartKnown[h] = true
  true

proc discs*(points: openArray[(float, float)]; r: float; c: Color) =
  ## Many filled circles of one size and color as one shape (0.99.9): a chart's points, a dial's
  ## ticks, a starfield -- one mask and one draw for them all, not one each. Where two overlap
  ## they are filled once. 0.99.14: where none overlaps another (a dot matrix, a dial's ticks;
  ## up to 512 of them) each is drawn as `disc` draws one -- the GPU's shader's, no mask: dots
  ## that change each frame send the GPU nothing (Dial's dot cell under a blur sent its mask
  ## each frame).
  if c.a == 1 or r <= 0 or points.len == 0: return
  if points.len <= 4096 and r * float(pxScale) < 4000 and discsApart(points, r):
    # (0.99.35: one command for them all -- each its four extremes --, not one each: a dot matrix's
    # 400 dots were 400 commands a frame, each hashed, kept and sent)
    let a = beginPath()
    pathArena.setLen(a + 10 * points.len)
    var k = a
    for (x, y) in points:
      pathArena[k] = float32(x + r)
      pathArena[k + 1] = float32(y)
      pathArena[k + 2] = float32(x)
      pathArena[k + 3] = float32(y + r)
      pathArena[k + 4] = float32(x - r)
      pathArena[k + 5] = float32(y)
      pathArena[k + 6] = float32(x)
      pathArena[k + 7] = float32(y - r)
      pathArena[k + 8] = NaN
      pathArena[k + 9] = NaN
      k += 10
    endPath(a, c, circle = r, kind = PathHollow)
    return
  let a = beginPath()
  for (x, y) in points: circlePoints(x, y, r)
  endPath(a, c)

proc polygonShaded*(pts: openArray[(float, float)]; top, bottom: Color) =
  ## A filled polygon shaded from `top` at its top to `bottom` at its foot (`top`'s alpha for
  ## both): a button with a pointed end lit from above.
  if pts.len < 3: return
  let a = beginPath()
  for (x, y) in pts: pt(x, y)
  closeContour()
  endPath(a, top, Color(r: bottom.r, g: bottom.g, b: bottom.b, a: 255))

proc discShaded*(cx, cy, r: float; top, bottom: Color) =
  ## A filled circle shaded from `top` at its top to `bottom` at its foot (`top`'s alpha for
  ## both): a knob lit from above.
  if r <= 0: return
  let a = beginPath()
  circlePoints(cx, cy, r)
  endPath(a, top, Color(r: bottom.r, g: bottom.g, b: bottom.b, a: 255))

proc thickLine*(x1, y1, x2, y2, width: float; c: Color) =
  ## A line `width` thick between two points (square ends).
  if c.a == 1: return                      # (withAlpha(c, 0): nothing, 0.99)
  let dx = x2 - x1
  let dy = y2 - y1
  let l = sqrt(dx * dx + dy * dy)
  if l == 0: return
  let nx = -dy / l * width / 2
  let ny = dx / l * width / 2
  # (0.99.11: its corners, drawn exactly -- each pixel by its distance from it, the GPU's shader
  # the same: one that turns each frame, a clock's hand, sends nothing to the GPU)
  let a = beginPath()
  pt(x1 + nx, y1 + ny); pt(x2 + nx, y2 + ny); pt(x2 - nx, y2 - ny); pt(x1 - nx, y1 - ny)
  closeContour()
  endPath(a, c, kind = PathLine)

proc roundPath(r: Rect; rad: float; c: Color; bottom = Color(); frameW = 0.0; smooth = false; soft = 0.0;
               hollow = false; fade = false): bool {.discardable.} =
  ## (a rectangle with corners rounded `rad` recorded: `endPath`'s for these. 0.99.53: from its two corners alone --
  ## its spans, its shader and its mask are worked out from those and the radius, and an outline of 4 x 13 points was made
  ## and hashed for each, those out of the clip too: half of what a page of 3,000 rows took. False: out of the clip)
  var bb = rect(r.x, r.y, r.w + 1, r.h + 1)
  if soft > 0: bb = inset(bb, -(int(ceil(soft / 2)) + 1))    # (its fade outside it)
  if bb.x >= curClip.x + curClip.w or bb.y >= curClip.y + curClip.h or bb.x + bb.w <= curClip.x or
     bb.y + bb.h <= curClip.y or curClip.w <= 0 or curClip.h <= 0: return false
  let al = if c.a == 0 or c.a == 255 or fade: 0'u32 else: uint32(c.a)
  var fl = uint16(PathRound) or (if smooth: uint16(PathSmooth) else: 0'u16)
  var mag = 0'i32
  if bottom.a != 0:
    fl = fl or PathShaded
    mag = cast[int32](pack(bottom))
    if fade:
      # (its alphas: the top's in the flags' high byte, the foot's in `mag`'s)
      fl = fl or PathFade or (uint16(c.a) shl 8)
      mag = cast[int32](pack(bottom) or (uint32(if bottom.a == 1: 0'u8 else: bottom.a) shl 24))
  elif frameW > 0:
    fl = fl or PathFrame
    mag = int32(frameW * 256)
  elif soft > 0:
    fl = fl or PathSoft or (if hollow: uint16(PathHollow) else: 0'u16)
    mag = int32(soft * 256)
  let a = pathArena.len
  pathArena.setLen(a + 4)
  pathArena[a] = float32(r.x)
  pathArena[a + 1] = float32(r.y)
  pathArena[a + 2] = float32(r.x + r.w)
  pathArena[a + 3] = float32(r.y + r.h)
  add Cmd(kind: ckPath, color: pack(c) or (al shl 24), r: bb, clip: curClip, a: a.int32, b: 4, flags: fl, mag: mag,
          size: float32(max(0.0, rad)))
  mixLast(0x84222325'u64 xor uint64(r.w) xor (uint64(r.h) shl 32))
  true

proc seeThroughFill(r: Rect; c: Color) = roundPath(r, 0, c)
  ## (`fill` in a see-through color. 0.99.53: a rectangle, its two corners -- it was a path of four points, a mask
  ## made of it and sent to the GPU)

proc roundRect*(r: Rect; radius: float; c: Color; smooth = smoothCorners) =
  ## A filled rectangle with rounded corners (`smooth`: a squircle's, `smoothCorners`).
  if c.a == 1: return                      # (withAlpha(c, 0): nothing, 0.99)
  let rad = min(radius, min(r.w, r.h) / 2)
  if rad <= 0.5:
    fill(r, c)
    return
  when defined(retroInkCheck):
    if c.a == 0 or c.a >= 8: faceSeen.add (r, rad, inkSeen.len)
  roundPath(r, rad, c, smooth = smooth)

proc patchRoundRect*(i: int; r: Rect; radius: float; c: Color; width = 0.0; smooth = smoothCorners) =
  ## The fill `i` from `reserveFill` made a rectangle with rounded corners: a card whose size is
  ## known only once what is on it is drawn, under it all the same. `width` > 0: only a band that
  ## wide inside its edge (`roundFrame`'s: a shadow round what covers the rest).
  if i < 0 or i >= layers[curLayer].len: return
  let rad = min(radius, min(r.w, r.h) / 2)
  if r.w <= 0 or r.h <= 0 or intersect(r, curClip).w <= 0:
    layers[curLayer][i] = Cmd(kind: ckFill)
    return
  let a = pathArena.len
  pathArena.add [float32(r.x), float32(r.y), float32(r.x + r.w), float32(r.y + r.h)]    # (as `roundPath`)
  let band = width > 0 and r.w.float > 2 * width and r.h.float > 2 * width
  let al = if c.a == 0 or c.a == 255: 0'u32 else: uint32(c.a)
  var cmd = Cmd(kind: ckPath, color: pack(c) or (al shl 24), r: rect(r.x, r.y, r.w + 1, r.h + 1),
                clip: curClip, a: a.int32, b: int32(pathArena.len - a),
                flags: PathRound or (if band: PathFrame else: 0'u8) or (if smooth: PathSmooth else: 0'u8),
                mag: (if band: int32(width * 256) else: 0'i32), size: float32(max(0.0, rad)))
  if mirrorW > 0: mirrorCmd(cmd)
  cmd.fine = layers[curLayer][i].fine
  cmd.h = cmdHash(cmd)
  for k in countup(a, pathArena.high, 2):
    mix(cmd.h, uint64(cast[uint32](pathArena[k])) xor (uint64(cast[uint32](pathArena[min(k + 1, pathArena.high)])) shl 32))
  layers[curLayer][i] = cmd
  mix(frameHash, cmd.h)

proc roundRectShaded*(r: Rect; radius: float; top, bottom: Color; smooth = smoothCorners) =
  ## A rectangle with rounded corners shaded from `top` at its top to `bottom` at its foot
  ## (`top`'s alpha for both: see-through when it is not 255; `smooth`: a squircle's corners).
  let rad = min(radius, min(r.w, r.h) / 2)
  roundPath(r, (if rad <= 0.5: max(0.0, rad) else: rad), top, Color(r: bottom.r, g: bottom.g, b: bottom.b, a: 255),
            smooth = smooth)

proc gradientFill*(r: Rect; top, bottom: Color; radius = 0.0; smooth = smoothCorners) =
  ## `r` filled from `top` at its top to `bottom` at its foot, their colors and their alphas
  ## both between them (0.99): a picture fading into the page (`withAlpha(page, 0)` to `page`),
  ## a shade under a caption. Its corners rounded `radius`. An alpha of 0 (`Color()`) is opaque,
  ## as everywhere; `withAlpha(c, 0)` clear.
  if r.w <= 0 or r.h <= 0: return
  template alphaOf(c: Color): uint8 = (if c.a == 0: 255'u8 elif c.a == 1: 0'u8 else: c.a)
  let a0 = alphaOf(top)
  let a1 = alphaOf(bottom)
  if a0 == 0 and a1 == 0: return
  let rad = min(radius, min(r.w, r.h) / 2)
  roundPath(r, rad, Color(r: top.r, g: top.g, b: top.b, a: a0),
            Color(r: bottom.r, g: bottom.g, b: bottom.b, a: max(1'u8, a1)), smooth = smooth, fade = true)

proc softRoundRect*(r: Rect; radius, blur: float; c: Color; hollow = false) =
  ## A shadow: a rectangle with rounded corners whose edge fades out over `blur` pixels -- half of
  ## them outside `r`, half inside --, drawn by spans as one shape: the soft shadow under a card,
  ## a menu, a lifted row, a glow round a chosen item, in one command where rings of fainter
  ## outlines took several (0.93). `hollow`: only its fading edge, none of it where it is whole
  ## -- under a surface that covers that, not drawn twice. `blur` under a pixel: `roundRect`.
  if c.a == 1: return                      # (withAlpha(c, 0): nothing, 0.99)
  if r.w <= 0 or r.h <= 0: return
  if blur < 1:
    roundRect(r, radius, c, smooth = false)
    return
  let rad = max(0.0, min(radius, min(r.w, r.h) / 2))
  roundPath(r, rad, c, soft = blur, hollow = hollow)

proc patchSoftRect*(i: int; r: Rect; radius, blur: float; c: Color) =
  ## The fill `i` from `reserveFill` made a shadow (`softRoundRect`, hollow) in the clip of now: one
  ## under a surface whose size is known only once what is on it is drawn (0.99.46).
  if i < 0 or i >= layers[curLayer].len: return
  let n = layers[curLayer].len
  softRoundRect(r, radius, blur, c, hollow = true)
  if layers[curLayer].len > n: layers[curLayer][i] = layers[curLayer].pop()

proc roundFrame*(r: Rect; radius, width: float; c: Color; smooth = smoothCorners) =
  ## The outline of a rectangle with rounded corners, `width` thick, inside `r` (a hairline:
  ## 1) -- what is in it left as it is. `smooth`: a squircle's corners.
  if c.a == 1: return                      # (withAlpha(c, 0): nothing, 0.99)
  let rad = min(radius, min(r.w, r.h) / 2)
  if r.w <= 0 or r.h <= 0: return
  let hollow = r.w.float > 2 * width and r.h.float > 2 * width
  roundPath(r, max(0.0, rad), c, frameW = (if hollow: width else: 0.0), smooth = smooth)

proc pieSlice*(cx, cy, r, a0, a1: float; c: Color) =
  ## A slice of a disc from angle `a0` to `a1` (radians, clockwise from
  ## the right, as the screen's y grows down).
  if c.a == 1: return                      # (withAlpha(c, 0): nothing, 0.99)
  if r <= 0 or a1 <= a0: return
  let a = beginPath()
  pt(cx, cy)
  let n = clamp(int((a1 - a0) * r * float(pxScale) * 0.15) + 2, 2, 200)
  for i in 0 .. n:
    let t = a0 + (a1 - a0) * float(i) / float(n)
    pt(cx + r * cos(t), cy + r * sin(t))
  closeContour()
  endPath(a, c)

# ---- Images -----------------------------------------------------------------

proc glyphIcon*(glyph: string; tint: Color; size = 16): Icon =
  ## An icon drawn from the icon font: `glyphIcon(nfFolder, yellow)`.
  ## `size` is the box in logical pixels.
  Icon(w: size, h: size, glyph: glyph, tint: tint)

proc isPixelIcon*(glyph: string): bool {.inline.} =
  ## `glyph` is one of the pixel icons (see `pixelicons`).
  glyph.len == 4 and glyph[0] == '\xF4' and glyph[1] == '\x8F'

proc pixelIconAt*(r: Rect; glyph: string; disabled = false) =
  ## Draws the pixel icon `glyph` as big as fits in `r` (whole device
  ## pixels per art pixel), centered.
  if not isPixelIcon(glyph) or intersect(r, curClip).w == 0: return
  let idx = int(glyph.runeAt(0)) - PixIconFirst
  if idx < 0 or idx >= pixIcons.len: return
  let tw = twinOf(idx)
  if tw.glyph.len > 0:
    # (its line twin, filling the box, in the ink -- or its own color)
    let h = min(r.w, r.h)
    let st = TextStyle(size: float32(h) / textEm)
    let col = if disabled: Color(r: 128, g: 128, b: 128, a: 255)
              elif tw.color != 0: Color(r: uint8(tw.color shr 16), g: uint8(tw.color shr 8), b: uint8(tw.color),
                                        a: 255)
              else: lineInk
    text(r.x + (r.w - textWidth(tw.glyph, st)) div 2, r.y + (r.h - lineHeight(st)) div 2, tw.glyph, col, st)
    return
  add Cmd(kind: ckPixIcon, r: r, clip: curClip, a: idx.int32, flags: uint8(ord(disabled)))
  mixLast(uint64(idx) * 0x9E3779B97F4A7C15'u64 + uint64(ord(disabled)) +
          uint64(r.w) shl 20 + uint64(r.h) shl 40)
  if pixMadeOf(idx) != 0: mixLast(uint64(pixMadeOf(idx)))

proc image*(x, y: int; ic: Icon; mag = 1) =
  ## Draw an icon at `x`, `y`, `mag` times as large.
  if isPixelIcon(ic.glyph):
    pixelIconAt(rect(x, y, ic.w * max(1, mag), ic.h * max(1, mag)), ic.glyph)
    return
  if ic.glyph.len > 0:
    let h = ic.h * max(1, mag)
    let st = TextStyle(size: float32(h) / textEm)
    let tw = textWidth(ic.glyph, st)
    # (a symbol asked for in black: in the ink with line icons -- a dark theme)
    let tint = if lineIconsOn and ic.tint.r == 0 and ic.tint.g == 0 and ic.tint.b == 0: lineInk else: ic.tint
    text(x + (ic.w * max(1, mag) - tw) div 2, y + (h - lineHeight(st)) div 2,
         ic.glyph, tint, st)
    return
  if ic.w <= 0 or ic.h <= 0 or ic.px.len < ic.w * ic.h: return
  let m = max(1, mag)
  let r = rect(x, y, ic.w * m, ic.h * m)
  if intersect(r, curClip).w == 0: return
  let a = imgArena.len
  imgArena.add ic.px
  add Cmd(kind: ckImage, r: r, clip: curClip, a: a.int32, b: ic.w.int32,
          mag: m.int32)
  var ih = 0x84222325'u64
  for p in ic.px: ih = (ih xor p.uint64) * 0x100000001B3'u64
  mixLast(ih)

proc newBitmap*(w, h: int; fill = 0'u32): Bitmap =
  ## A `w` x `h` bitmap with every pixel `fill` (ARGB; 0 is transparent).
  let stamp = uint64(atomicInc(bitmapStamps))
  result = Bitmap(w: max(0, w), h: max(0, h), stamp: stamp, whole: stamp)
  result.px = newSeq[uint32](result.w * result.h)
  if fill != 0:
    for p in result.px.mitems: p = fill
  result.opaque = (fill shr 24) == 255


# ---- more kinds of picture file ---------------------------------------------------------------

type PictureReader* = proc (path: string; maxW, maxH: int): Bitmap {.nimcall, gcsafe.}
  ## Reads the picture of a kind of file the toolkit does not know (a
  ## program's own documents: layered images, drawings), no larger than
  ## `maxW` x `maxH` -- or a smaller picture it holds; nil when it cannot.
  ## It runs on worker threads.

var pictureReaders: seq[tuple[ext: string; read: PictureReader]]

proc addPictureReader*(exts: openArray[string]; read: PictureReader) =
  ## Teaches `loadPicture` -- and so the file lists' pictures, the
  ## previews, Open dialogs -- to show files ending in `exts` (".psd"),
  ## read with `read`. Call it at the start, before pictures are asked for.
  for e in exts: pictureReaders.add (e.toLowerAscii, read)

proc pictureReaderFor*(path: string): PictureReader =
  ## The reader added for `path`'s kind (by its extension); nil: none.
  {.cast(gcsafe).}:
    let dot = path.rfind('.')
    if dot < 0 or pictureReaders.len == 0: return nil
    for (x, r) in pictureReaders:
      # (compared letter by letter, case aside: nothing made -- 0.99.16)
      if x.len == path.len - dot:
        var same = true
        for k in 0 ..< x.len:
          if toLowerAscii(path[dot + k]) != x[k]:
            same = false
            break
        if same: return r

type PageReader* = proc (path: string; page, maxW, maxH: int): Bitmap {.nimcall, gcsafe.}
  ## Draws page `page` (from 0) of a document of many pages (a PDF), no
  ## larger than `maxW` x `maxH`; nil when it cannot.

var pageReaders: seq[tuple[ext: string; read: PageReader]]

proc addPageReader*(exts: openArray[string]; read: PageReader) =
  ## Teaches `pageAsync` to draw the pages of files ending in `exts`.
  for e in exts: pageReaders.add (e.toLowerAscii, read)

proc pageReaderFor*(path: string): PageReader =
  ## The page reader added for `path`'s kind; nil: none.
  {.cast(gcsafe).}:
    let dot = path.rfind('.')
    if dot < 0 or pageReaders.len == 0: return nil
    let e = path[dot .. ^1].toLowerAscii
    for (x, r) in pageReaders:
      if x == e: return r

proc pixelsReady*(b: Bitmap): bool {.inline.} =
  ## `b` holds all its pixels, in its format.
  b != nil and b.w > 0 and b.h > 0 and (case b.format
    of bfArgb32: b.px.len >= b.w * b.h
    of bfRgb565: b.packed.len >= 2 * b.w * b.h
    of bfAlpha8: b.packed.len >= b.w * b.h
    of bfEtc2, bfEtc2Alpha: b.packed.len >= etc2Bytes(b.w, b.h, b.format == bfEtc2Alpha))

proc bitmapBytes*(b: Bitmap): int =
  ## The memory `b`'s pixels take (0.99): 4, 2 or 1 bytes a pixel by its format (ETC2's blocks:
  ## half a byte, or one).
  if b == nil: 0
  else: (case b.format
    of bfArgb32: 4 * b.w * b.h
    of bfRgb565: 2 * b.w * b.h
    of bfAlpha8: b.w * b.h
    of bfEtc2, bfEtc2Alpha: etc2Bytes(b.w, b.h, b.format == bfEtc2Alpha))

proc rgb565Of*(argb: uint32): uint16 {.inline.} =
  ## A color as bfRgb565 keeps it (rounded to the nearest).
  let r = (argb shr 16) and 255
  let g = (argb shr 8) and 255
  let bl = argb and 255
  uint16(((r * 31 + 127) div 255) shl 11 or ((g * 63 + 127) div 255) shl 5 or ((bl * 31 + 127) div 255))

proc argbOf565*(v: uint16): uint32 {.inline.} =
  ## A bfRgb565 pixel as 0xFFRRGGBB.
  let r = (uint32(v) shr 11) and 31
  let g = (uint32(v) shr 5) and 63
  let b = uint32(v) and 31
  0xFF000000'u32 or ((r shl 3 or r shr 2) shl 16) or ((g shl 2 or g shr 4) shl 8) or (b shl 3 or b shr 2)

proc pixelOf*(b: Bitmap; x, y: int): uint32 =
  ## The pixel at `x`, `y` as 0xAARRGGBB, whatever `b`'s format (bfAlpha8: `ink` at that much
  ## alpha, premultiplied as the kit's pictures are not -- straight); 0 outside.
  if not b.pixelsReady or x < 0 or y < 0 or x >= b.w or y >= b.h: return 0
  let i = y * b.w + x
  case b.format
  of bfArgb32: b.px[i]
  of bfRgb565: argbOf565(uint16(b.packed[2 * i]) or uint16(b.packed[2 * i + 1]) shl 8)
  of bfAlpha8: (uint32(b.packed[i]) shl 24) or (b.ink and 0xFFFFFF'u32)
  of bfEtc2, bfEtc2Alpha:
    # (its block read: the one pixel of it)
    let alpha = b.format == bfEtc2Alpha
    let bb = if alpha: 16 else: 8
    let at = ((y div 4) * ((b.w + 3) div 4) + x div 4) * bb
    var blk: array[16, uint32]
    var v = 0'u64
    for k in 0 ..< 8: v = (v shl 8) or uint64(b.packed[at + (if alpha: 8 else: 0) + k])
    colorBlock(v, blk)
    if alpha:
      v = 0
      for k in 0 ..< 8: v = (v shl 8) or uint64(b.packed[at + k])
      alphaBlock(v, blk)
    blk[(y mod 4) * 4 + x mod 4]

proc changed*(b: Bitmap) {.gcsafe.}      # (0.99.54: said here, before what it does: a picture made in a thread too)

proc packedBitmap*(w, h: int; format: BitmapFormat; ink = 0'u32): Bitmap =
  ## A `w` x `h` bitmap of `format` (0.99): bfRgb565 black, bfAlpha8 clear (`ink` its color).
  let stamp = uint64(atomicInc(bitmapStamps))
  result = Bitmap(w: max(0, w), h: max(0, h), stamp: stamp, whole: stamp, format: format,
                  ink: ink and 0xFFFFFF'u32)
  case format
  of bfArgb32: result.px = newSeq[uint32](result.w * result.h)
  of bfRgb565:
    result.packed = newSeq[byte](2 * result.w * result.h)
    result.opaque = true
  of bfAlpha8: result.packed = newSeq[byte](result.w * result.h)
  of bfEtc2, bfEtc2Alpha:
    result.packed = newSeq[byte](etc2Bytes(result.w, result.h, format == bfEtc2Alpha))
    result.opaque = format == bfEtc2

proc toFormat*(b: Bitmap; format: BitmapFormat; ink = 0'u32): Bitmap =
  ## `b` in another format (0.99): bfRgb565 keeps the colors (on black where `b` is see-through,
  ## rounded to 5 and 6 bits), bfAlpha8 the alpha (`ink` its color), bfArgb32 all of it. `b` itself
  ## when it is in that format already. (0.99.22) A bfEtc2 picture is read in any of them; one
  ## made ETC2 is `retroui/etc2`'s `etc2Of` (asked here: bfArgb32).
  if b == nil or (b.format == format and (format != bfAlpha8 or ink == 0 or ink == b.ink)): return b
  if format in {bfEtc2, bfEtc2Alpha}: return toFormat(b, bfArgb32)
  if b.format in {bfEtc2, bfEtc2Alpha}:
    # (its blocks read once, then as any picture of all its pixels)
    let whole = Bitmap(w: b.w, h: b.h, format: bfArgb32, opaque: b.format == bfEtc2)
    when defined(retroTiny) and not defined(retroEtc2): discard    # (0.99.48: -d:retroEtc2 keeps them)
    else: etc2Decode(b.w, b.h, b.packed, b.format == bfEtc2Alpha, whole.px)
    if format == bfArgb32:
      changed(whole)
      return whole
    return toFormat(whole, format, ink)
  result = packedBitmap(b.w, b.h, format, if format == bfAlpha8 and ink == 0: b.ink else: ink)
  if not b.pixelsReady: return
  let n = b.w * b.h
  # (each pixel read straight from its own format: `pixelOf` with a division and a check for each
  # one took 43 ms for an 800 x 460 backdrop on a tablet -- a frame and more; 0.99.7)
  template src(i: int): uint32 =
    case b.format
    of bfArgb32: b.px[i]
    of bfRgb565: argbOf565(uint16(b.packed[2 * i]) or uint16(b.packed[2 * i + 1]) shl 8)
    of bfAlpha8: (uint32(b.packed[i]) shl 24) or (b.ink and 0xFFFFFF'u32)
    of bfEtc2, bfEtc2Alpha: 0'u32                 # (read above)
  case format
  of bfArgb32:
    for i in 0 ..< n: result.px[i] = src(i)
    result.opaque = b.format == bfRgb565
  of bfRgb565:
    for i in 0 ..< n:
      var p = src(i)
      let a = p shr 24
      if a < 255:                                   # (over black)
        p = (((p shr 16 and 255) * a div 255) shl 16) or (((p shr 8 and 255) * a div 255) shl 8) or
            ((p and 255) * a div 255)
      let v = rgb565Of(p)
      result.packed[2 * i] = byte(v and 255)
      result.packed[2 * i + 1] = byte(v shr 8)
  of bfAlpha8:
    if b.format == bfAlpha8: result.packed = b.packed      # (another ink: the same alpha)
    else:
      for i in 0 ..< n: result.packed[i] = byte(src(i) shr 24)
  of bfEtc2, bfEtc2Alpha: discard                         # (returned above)

proc changed*(b: Bitmap) {.gcsafe.} =
  ## Tell the screen that `b.px` changed.
  b.stamp = uint64(atomicInc(bitmapStamps))
  b.whole = b.stamp
  b.dirty = rect(0, 0, 0, 0)

proc changed*(b: Bitmap; r: Rect) =
  ## Tell the screen that `r` (bitmap pixels) of `b.px` changed: only the
  ## part of the screen it is drawn on is drawn and sent again.
  let c = intersect(r, rect(0, 0, b.w, b.h))
  if c.w <= 0 or c.h <= 0: return
  b.stamp = uint64(atomicInc(bitmapStamps))
  b.dirty = union(b.dirty, c)

# ---- a big picture drawn small: a copy at that size kept (0.97) -----------------------------------

var
  smallCopies = initLru[(uint64, int, int), Bitmap](512)
  smallBytes = 0'i64
  smallWanted: tuple[key: (uint64, int, int); frame: int]   # (drawn so last frame: made if again)
  smallMadeAt = -1                                          # (one made a frame at most)
  smallCopyBudget* = 32'i64 shl 20
    ## Bytes of smaller copies of big pictures kept: a picture drawn at a quarter of its size or
    ## less, at the same size two frames running, is drawn from a copy made at that size --
    ## not sampled again from all its pixels each frame (a gallery of camera photos scrolled,
    ## 0.97). 0: none kept. Half a percent of the device's memory, 8 to 32 MB (0.99.11).

proc shrunk(b: Bitmap; w, h: int): Bitmap =
  ## (`b` made `w` x `h`, each pixel the average of those it covers -- the rows on all the cores)
  result = newBitmap(w, h)
  let src = cast[ptr UncheckedArray[uint32]](addr b.px[0])
  let dst = cast[ptr UncheckedArray[uint32]](addr result.px[0])
  let (bw, bh) = (b.w, b.h)
  parallelChunks(h, lo, hi):
    for y in lo ..< hi:
      let sy0 = y * bh div h
      let sy1 = max(sy0 + 1, (y + 1) * bh div h)
      for x in 0 ..< w:
        let sx0 = x * bw div w
        let sx1 = max(sx0 + 1, (x + 1) * bw div w)
        var a, r, g, bl = 0'u32
        for sy in sy0 ..< sy1:
          for sx in sx0 ..< sx1:
            let p = src[sy * bw + sx]
            a += p shr 24
            r += (p shr 16) and 255
            g += (p shr 8) and 255
            bl += p and 255
        let n = uint32((sy1 - sy0) * (sx1 - sx0))
        dst[y * w + x] = ((a div n) shl 24) or ((r div n) shl 16) or ((g div n) shl 8) or (bl div n)
  result.opaque = b.opaque
  changed(result)

proc smallCopyOf(b: Bitmap; r: Rect): Bitmap =
  ## (the copy of big `b` at `r`'s size on the screen, when one is kept or made now; nil: `b`)
  if smallCopyBudget <= 0: return nil
  let s = max(1, pxScale)
  let (dw, dh) = (r.w * s, r.h * s)
  if b.w < 4 * dw or b.h < 4 * dh or dw <= 0 or dh <= 0: return nil
  let key = (b.stamp, dw, dh)
  let kept = smallCopies.lookup(key)
  if kept != nil: return kept[]
  if smallWanted.key == key and smallWanted.frame == drawCount - 1 and smallMadeAt != drawCount:
    smallMadeAt = drawCount
    if b.format == bfArgb32: result = shrunk(b, dw, dh)
    else:
      # (a packed picture, 0.99.1: its small copy packed the same way -- made from it unpacked
      # for the moment)
      result = toFormat(shrunk(toFormat(b, bfArgb32), dw, dh), b.format, b.ink)
    discard smallCopies.put(key, result)
    smallBytes += int64(bitmapBytes(result))
    while smallBytes > smallCopyBudget and smallCopies.len > 1:
      let (_, old) = smallCopies.popOldest()
      smallBytes -= int64(bitmapBytes(old))
    return
  if smallWanted.frame != drawCount: smallWanted = (key, drawCount)

proc gpuHolds*(b: Bitmap): bool
  ## (0.99.11) The GPU holds `b` whole -- drawn from its texture: its pixels may be let go of
  ## (`releasePixels`).

proc unpackedView(b: Bitmap): Bitmap
proc drawnWithGpu*(): bool

proc drawBitmap*(r: Rect; b: Bitmap) =
  ## Draw `b` stretched into `r`; the pixels are sampled at the screen's
  ## full resolution, so a photo stays sharp at any zoom. A big picture drawn
  ## at a quarter of its size or less, the same two frames running, is drawn
  ## from a copy made at that size (`smallCopyBudget`). (0.99.22) An ETC2 picture goes to the GPU
  ## as it is; drawn by the processor, it is unpacked while it is drawn (the last four kept).
  if b == nil or r.w <= 0 or r.h <= 0 or intersect(r, curClip).w == 0: return
  if b.format in {bfEtc2, bfEtc2Alpha} and not drawnWithGpu() and b.pixelsReady:
    if b.stamp == 0: changed(b)
    drawBitmap(r, unpackedView(b))
    return
  if not b.pixelsReady and not gpuHolds(b): return    # (0.99.11: one the GPU holds alone too)
  if b.stamp == 0: changed(b)
  let small = if b.pixelsReady: smallCopyOf(b, r) else: nil
  if small != nil:
    frameBitmaps.add small
    add Cmd(kind: ckBitmap, r: r, clip: curClip, a: int32(frameBitmaps.high))
    mixLast(small.whole xor (cast[uint64](small) shl 1))
    mix(frameHash, small.stamp)
    return
  frameBitmaps.add b
  add Cmd(kind: ckBitmap, r: r, clip: curClip, a: int32(frameBitmaps.high))
  # (the command is the same while only parts change: those parts are
  # drawn again, see `present`)
  mixLast(b.whole xor (cast[uint64](b) shl 1))
  mix(frameHash, b.stamp)

const BitmapTinted = 1'u16
  ## (a picture's command, 0.99.40: drawn in `color` -- an ARGB picture's colors times it, a mask's
  ## in it -- with `mag` of it showing)

proc drawBitmapCover*(r: Rect; b: Bitmap) =
  ## `b` filling `r` with its shape kept: as large as it must be to cover `r`, its middle in
  ## `r`'s, what passes `r` cut off -- a poster in a card, a backdrop (0.99).
  if not b.pixelsReady or r.w <= 0 or r.h <= 0: return
  let k = max(r.w / b.w, r.h / b.h)
  let w = max(1, int(ceil(b.w.float * k)))
  let h = max(1, int(ceil(b.h.float * k)))
  pushClip(r)
  drawBitmap(rect(r.x + (r.w - w) div 2, r.y + (r.h - h) div 2, w, h), b)
  popClip()

var unpackedViews: seq[tuple[pic: Bitmap; stamp: uint64; view: Bitmap; used: int]]
  ## (packed pictures drawn turned or in parts: unpacked while they are, the last four)

proc unpackedView(b: Bitmap): Bitmap =
  ## (a packed picture as 0xAARRGGBB, for the turned and part-drawing rasters; made once while it
  ## is drawn so -- the four used last kept)
  for e in unpackedViews.mitems:
    if e.pic == b and e.stamp == b.stamp:
      e.used = drawCount
      return e.view
  result = toFormat(b, bfArgb32)
  changed(result)
  if unpackedViews.len >= 4:
    var oldest = 0
    for i, e in unpackedViews:
      if e.used < unpackedViews[oldest].used: oldest = i
    unpackedViews.del oldest
  unpackedViews.add (b, b.stamp, result, drawCount)

proc rasterTurned(c: Cmd) {.nimcall.}
proc rasterMesh(c: Cmd) {.nimcall.}
proc rasterMaterial(c: Cmd) {.nimcall.}
proc cpuBarrier(c: Cmd; d: Rect) {.nimcall.}
var barrierDraw: proc (c: Cmd; d: Rect) {.nimcall.}   # (0.99.47: ... and a blur, a mask, between the bands)
var turnedDraw, meshDraw, materialDraw: proc (c: Cmd) {.nimcall.}   # (0.99.47: the processor's drawing of each,
                                                      # set by the first one drawn)

proc drawBitmapPart*(b: Bitmap; src: Rect; cx, cy, w, h: float; angle = 0.0; alpha = 255;
                     smooth = true; flipX = false; flipY = false; tint = 0xFFFFFFFF'u32) =
  ## The part `src` of `b` (its pixels) drawn `w` x `h` logical pixels with its middle at `cx`,
  ## `cy`, turned `angle` radians, `alpha` of it showing, mirrored across (`flipX`) or upside
  ## down (`flipY`), its colors times `tint`'s (white: as they are): a sprite of a sheet
  ## (`retroui/game`). Each pixel the part's nearest unless `smooth`; not turned, at a whole
  ## pixel, rows of it are mixed in four or eight pixels at a time. Parts of the same picture,
  ## one after another, are one draw for the GPU (0.97). A packed picture (bfRgb565, bfAlpha8) is
  ## unpacked while it is drawn so (0.99.1).
  if b != nil and b.format != bfArgb32 and b.pixelsReady and b.stamp != 0:
    drawBitmapPart(unpackedView(b), src, cx, cy, w, h, angle, alpha, smooth, flipX, flipY, tint)
    return
  if b == nil or b.w <= 0 or b.h <= 0 or b.px.len < b.w * b.h or w <= 0 or h <= 0 or
     alpha <= 0: return
  let sr = intersect(src, rect(0, 0, b.w, b.h))
  if sr.w <= 0 or sr.h <= 0: return
  let co = if angle == 0: 1.0 else: cos(angle)
  let si = if angle == 0: 0.0 else: sin(angle)
  var box: Rect
  if angle == 0:
    # (straight: its own box -- half a pixel more round it when smooth, for its soft edge)
    let m = if smooth: 0.5 else: 0.0
    let x0 = int(floor(cx - w / 2 - m))
    let y0 = int(floor(cy - h / 2 - m))
    box = rect(x0, y0, int(ceil(cx + w / 2 + m)) - x0, int(ceil(cy + h / 2 + m)) - y0)
  else:
    let ex = abs(w / 2 * co) + abs(h / 2 * si)
    let ey = abs(w / 2 * si) + abs(h / 2 * co)
    box = rect(int(floor(cx - ex)) - 1, int(floor(cy - ey)) - 1, int(ceil(2 * ex)) + 3,
               int(ceil(2 * ey)) + 3)
  if intersect(box, curClip).w == 0: return
  if b.stamp == 0: changed(b)
  frameBitmaps.add b
  let s = float(max(1, pxScale))
  let a = imgArena.len
  for v in [cx * s, cy * s, w * s, h * s, co, si]: imgArena.add cast[uint32](float32(v))
  imgArena.add uint32(sr.x)
  imgArena.add uint32(sr.y)
  imgArena.add uint32(sr.w)
  imgArena.add uint32(sr.h)
  imgArena.add tint
  turnedDraw = rasterTurned       # (0.99.47: linked with the first one: 33 KB)
  add Cmd(kind: ckTurned, r: box, clip: curClip, a: a.int32, b: int32(frameBitmaps.high),
          mag: int32(clamp(alpha, 0, 255)),
          flags: uint16(ord(not smooth)) or uint16(ord(flipX) shl 1) or uint16(ord(flipY) shl 2))
  template pair(x, y: float): uint64 = uint64(cast[uint32](float32(x))) or (uint64(cast[uint32](float32(y))) shl 32)
  mixLast(b.whole xor (cast[uint64](b) shl 1))
  mixLast(pair(cx, cy))
  mixLast(pair(w, h))
  mixLast(uint64(cast[uint32](float32(angle))) or (uint64(tint) shl 32))
  mixLast(uint64(sr.x and 0xFFFF) or (uint64(sr.y and 0xFFFF) shl 16) or (uint64(sr.w and 0xFFFF) shl 32) or
          (uint64(sr.h and 0xFFFF) shl 48))
  mix(frameHash, b.stamp)

proc drawBitmap*(r: Rect; b: Bitmap; tint: Color; alpha = 255) =
  ## (0.99.40) `b` stretched into `r` in a colour: an ARGB picture's colours times `tint`'s (a
  ## white icon drawn in `tint`; white: as it is), a mask's (`bfAlpha8`) in `tint` itself in place
  ## of its `ink` -- the picture not changed, nothing made again --, `alpha` of it showing
  ## (0..255). An icon in the theme's colour, a mask fading in: as cheap as `drawBitmap`.
  if b == nil or alpha <= 0 or r.w <= 0 or r.h <= 0 or intersect(r, curClip).w == 0: return
  if b.format in {bfEtc2, bfEtc2Alpha, bfRgb565} and b.pixelsReady:
    # (a packed photo: its colours times the tint as the turned draw does them)
    drawBitmapPart(b, rect(0, 0, b.w, b.h), float(r.x) + float(r.w) / 2, float(r.y) + float(r.h) / 2,
                   float(r.w), float(r.h), alpha = min(alpha, 255),
                   tint = 0xFF000000'u32 or (uint32(tint.r) shl 16) or (uint32(tint.g) shl 8) or uint32(tint.b))
    return
  if not b.pixelsReady and not gpuHolds(b): return
  if b.stamp == 0: changed(b)
  let col = (uint32(tint.r) shl 16) or (uint32(tint.g) shl 8) or uint32(tint.b)
  frameBitmaps.add b
  add Cmd(kind: ckBitmap, r: r, clip: curClip, a: int32(frameBitmaps.high), flags: BitmapTinted,
          color: col, mag: int32(min(alpha, 255)))
  mixLast(b.whole xor (cast[uint64](b) shl 1) xor (uint64(col) shl 24) xor uint64(min(alpha, 255)))
  mix(frameHash, b.stamp)

proc drawBitmapMesh*(b: Bitmap; cols, rows: int; pos: openArray[(float, float)];
                     tex: openArray[(float, float)] = []; tints: openArray[uint32] = [];
                     alpha = 255; smooth = true) =
  ## (0.99.31) `b` drawn over a grid of `cols` x `rows` cells whose corners are `pos` -- (cols + 1)
  ## x (rows + 1) points, logical pixels, row by row --: each cell two triangles of the picture,
  ## so it bends, curls, wraps round a cylinder or leans in perspective as the points do.
  ## `tex`: where each corner is in the picture, in its own pixels, `b.w` x `b.h` (none: an even grid over all of
  ## it; past its edges nothing is drawn). `tints`: each corner's colors and alpha times its own
  ## (0xAARRGGBB; white as they are), mixed across the cells -- a shade where it bends away, a
  ## fade at an end. One command, one draw on the GPU; the CPU draws the same pixels (each whose
  ## middle is in a triangle). `smooth` false: each pixel the picture's nearest.
  ##
  ## .. code-block:: nim
  ##   var pos: seq[(float, float)]
  ##   for j in 0 .. 1:
  ##     for i in 0 .. 8:                          # (a strip of 8 cells, bent round its middle)
  ##       let a = (i / 8 - 0.5) * PI / 2
  ##       pos.add (cx + sin(a) * 120, top + float(j) * 160 - cos(a) * 12)
  ##   drawBitmapMesh(photo, 8, 1, pos)
  if b != nil and b.format != bfArgb32 and b.pixelsReady and b.stamp != 0:
    drawBitmapMesh(unpackedView(b), cols, rows, pos, tex, tints, alpha, smooth)
    return
  let n = (cols + 1) * (rows + 1)
  if b == nil or b.w <= 0 or b.h <= 0 or (b.px.len < b.w * b.h and not gpuHolds(b)) or cols <= 0 or rows <= 0 or
     pos.len < n or (tex.len > 0 and tex.len < n) or (tints.len > 0 and tints.len < n) or
     alpha <= 0: return
  var x0, y0 = Inf
  var x1, y1 = -Inf
  for i in 0 ..< n:
    x0 = min(x0, pos[i][0])
    y0 = min(y0, pos[i][1])
    x1 = max(x1, pos[i][0])
    y1 = max(y1, pos[i][1])
  if not (x1 >= x0 and y1 >= y0) or x1 - x0 > 1e6 or y1 - y0 > 1e6: return   # (NaN, or no size)
  let box = rect(int(floor(x0)) - 1, int(floor(y0)) - 1, int(ceil(x1)) - int(floor(x0)) + 3,
                 int(ceil(y1)) - int(floor(y0)) + 3)
  if intersect(box, curClip).w == 0: return
  if b.stamp == 0: changed(b)
  frameBitmaps.add b
  let s = float(max(1, pxScale))
  let a = imgArena.len
  imgArena.add uint32(cols)
  imgArena.add uint32(rows)
  var h = 0x9E3779B97F4A7C15'u64
  for i in 0 ..< n:
    let u = if tex.len > 0: tex[i][0] else: float(i mod (cols + 1)) * float(b.w) / float(cols)
    let v = if tex.len > 0: tex[i][1] else: float(i div (cols + 1)) * float(b.h) / float(rows)
    for f in [pos[i][0] * s, pos[i][1] * s, u, v]:
      let w = cast[uint32](float32(f))
      imgArena.add w
      mix(h, uint64(w))
    let t = if tints.len > 0: tints[i] else: 0xFFFFFFFF'u32
    imgArena.add t
    mix(h, uint64(t))
  meshDraw = rasterMesh           # (0.99.47: linked with the first one: 20 KB)
  add Cmd(kind: ckMesh, r: box, clip: curClip, a: a.int32, b: int32(frameBitmaps.high),
          mag: int32(clamp(alpha, 0, 255)), flags: uint16(ord(not smooth)))
  mixLast(h xor b.whole xor (cast[uint64](b) shl 1))
  mix(frameHash, b.stamp)

proc drawBitmapTurned*(b: Bitmap; cx, cy, w, h: float; angle = 0.0; alpha = 255; smooth = true) =
  ## `b` drawn `w` x `h` logical pixels with its middle at `cx`, `cy`, turned `angle` radians
  ## (clockwise, the screen's y growing down), `alpha` of it showing (0..255): a record that
  ## spins, a picture that grows as it opens, a needle on a dial. Smooth at any size and angle,
  ## its edges soft; drawn by the GPU where it draws the window, else by the CPU. `smooth`
  ## false: each pixel the picture's nearest -- less work for the CPU while it moves (0.87).
  if b == nil: return
  drawBitmapPart(b, rect(0, 0, b.w, b.h), cx, cy, w, h, angle, alpha, smooth)

var roundCuts: Table[uint64, tuple[pic: Bitmap; stamp: uint64; used: int]]
var roundUse: int

proc roundCut(b: Bitmap; side: int): Bitmap =
  ## (`b` cut into a disc `side` pixels across -- its middle, filling it, the edge soft --, made
  ## once for its pixels and size; the 16 used last kept)
  let key = cast[uint64](b) xor (uint64(side) shl 48)
  inc roundUse
  roundCuts.withValue(key, e):
    if e.stamp == b.stamp:
      e.used = roundUse
      return e.pic
  result = newBitmap(side, side)
  let sq = min(b.w, b.h)                  # (the picture's middle square, filling the disc)
  let ox = (b.w - sq) div 2
  let oy = (b.h - sq) div 2
  let k = float(sq) / float(side)
  let rad = float(side) / 2
  for y in 0 ..< side:
    for x in 0 ..< side:
      let dx = float(x) + 0.5 - rad
      let dy = float(y) + 0.5 - rad
      let cover = clamp(rad - sqrt(dx * dx + dy * dy) + 0.5, 0.0, 1.0)
      if cover <= 0: continue
      let sx = clamp(ox + int((float(x) + 0.5) * k), 0, b.w - 1)
      let sy = clamp(oy + int((float(y) + 0.5) * k), 0, b.h - 1)
      let q = if b.format == bfArgb32: b.px[sy * b.w + sx] else: b.pixelOf(sx, sy)
      let a = uint32(float(if b.opaque: 255'u32 else: q shr 24) * cover + 0.5)
      result.px[y * side + x] = (a shl 24) or (q and 0xFFFFFF'u32)
  result.opaque = false
  changed(result)
  roundCuts[key] = (result, b.stamp, roundUse)
  if roundCuts.len > 8:
    var oldest: uint64
    var least = high(int)
    for k2, e in roundCuts:
      if e.used < least:
        least = e.used
        oldest = k2
    roundCuts.del oldest

proc drawBitmapRound*(b: Bitmap; cx, cy, r: float; angle = 0.0; alpha = 255; smooth = true) =
  ## `b` as a disc of radius `r` logical pixels round `cx`, `cy` -- its middle filling it, the
  ## edge soft --, turned `angle` radians: a record's label, an artwork that spins, a round
  ## avatar. The disc is cut once for the picture and its size, then only drawn (0.87).
  if not b.pixelsReady or r <= 0: return
  if b.stamp == 0: changed(b)
  let side = max(2, int(ceil(2 * r * float(max(1, pxScale)))))
  drawBitmapTurned(roundCut(b, side), cx, cy, 2 * r, 2 * r, angle, alpha, smooth)

proc turnedOf(c: Cmd): tuple[cx, cy, w, h, co, si: float32; sx, sy, sw, sh: int; tint: uint32] =
  ## (a turned picture's middle and size, device pixels, and its turn; the part of the picture
  ## drawn and its tint)
  let p = cast[ptr UncheckedArray[uint32]](unsafeAddr imgArena[c.a + 10])   # (checked once)
  template f(i: int): float32 = cast[float32](p[i - 10])
  template n(i: int): int = int(p[i - 10])
  (f(0), f(1), f(2), f(3), f(4), f(5), n(6), n(7), n(8), n(9), p[0])

proc devBoxOf(d: Rect): Rect =
  ## The logical pixels device rectangle `d` touches.
  let s = max(1, pxScale)
  let x0 = floorDiv(d.x, s)
  let y0 = floorDiv(d.y, s)
  rect(x0, y0, floorDiv(d.x + d.w + s - 1, s) - x0, floorDiv(d.y + d.h + s - 1, s) - y0)

proc drawGpuImage*(key: uint64; dev: Rect; ver: int; smooth = false; alpha = 255) =
  ## A picture sent with `gpuImage` (or drawn with `gpuInkImage`) drawn at `dev` (device pixels,
  ## any size: the GPU scales it, smoothly when `smooth`), `alpha` of it showing (0..255); `ver`
  ## changes with what it shows. Nothing when the CPU draws.
  let box = devBoxOf(dev)
  if dev.w <= 0 or dev.h <= 0 or intersect(box, curClip).w == 0 or alpha <= 0: return
  let a = imgArena.len
  imgArena.add uint32(key and 0xFFFFFFFF'u64)
  imgArena.add uint32(key shr 32)
  for v in [dev.x, dev.y, dev.w, dev.h]: imgArena.add cast[uint32](int32(v))
  add Cmd(kind: ckTex, r: box, clip: curClip, a: a.int32, b: 6, flags: uint8(ord(smooth)),
          mag: int32(clamp(alpha, 0, 255)))
  # (0.99.60: one after another -- laid over each other, a new version moved 16 pixels down was the one before)
  mixLast(key)
  mixLast(uint64(ver))
  mixLast(uint64(cast[uint32](int32(dev.x))) or (uint64(cast[uint32](int32(dev.y))) shl 32))
  mixLast(uint64(cast[uint32](int32(dev.w))) or (uint64(cast[uint32](int32(dev.h))) shl 32))

proc checkerAt*(dev: Rect; cell, ox, oy: int; c0, c1: Color) =
  ## A checkerboard over device rectangle `dev`: squares of `cell` device
  ## pixels from (`ox`, `oy`), `c0` on the even ones (what is under a
  ## see-through picture).
  let box = devBoxOf(dev)
  if dev.w <= 0 or dev.h <= 0 or intersect(box, curClip).w == 0: return
  let a = imgArena.len
  for v in [dev.x, dev.y, dev.x + dev.w, dev.y + dev.h, ox, oy]: imgArena.add cast[uint32](int32(v))
  imgArena.add pack(c0)
  imgArena.add pack(c1)
  add Cmd(kind: ckChecker, r: box, clip: curClip, a: a.int32, b: 8, mag: int32(max(1, cell)))
  mixLast(uint64(pack(c0)) or (uint64(pack(c1)) shl 32))
  mixLast(uint64(cast[uint32](int32(ox))) or (uint64(cast[uint32](int32(oy))) shl 32))
  mixLast(uint64(cast[uint32](int32(dev.x))) or (uint64(cast[uint32](int32(dev.y))) shl 32))
  mixLast(uint64(cast[uint32](int32(dev.w))) or (uint64(cast[uint32](int32(dev.h))) shl 32))

proc cornerOf(r: Rect; corner: float): float32 {.inline.} =
  float32(clamp(corner, 0.0, float(max(0, min(r.w, r.h))) / 2))

const BlurSquircle* = 0x100'u16
  ## (a blur's corners a squircle's: `backdropBlur(squircle = true)`)

var
  cheapGlass* = false
    ## (0.99.3) Frosted glass (`backdropBlur`) drawn in its cheaper form always: its tint alone,
    ## solid, its corners as they are -- what nothing shows through costs nothing to blur.
  cheapGlassAuto* = true
    ## (0.99.3) ... by itself where blurring it would cost much (`blurCostly`); false: blurred
    ## everywhere it can be (the tests: the same pictures on any machine).
  blurNsPx = 0.0                   # (the CPU's blurs lately: ns a pixel; 0 none made yet)
  glassOnGpu: proc (): int {.nimcall.}
    ## (gfxgpu's: 0 the CPU draws; 1 the GPU, frosted glass made by its shaders; 2 the GPU, by
    ## the frame read back)

proc blurCostly*(r: Rect): bool =
  ## (0.99.3) Frosted glass in `r` (logical pixels) costs much to blur here: on the CPU more than
  ## 4 ms each time what is under it changes (as fast as its blurs went lately); on the GPU
  ## where it would read the frame back for it (no shaders for it: an old GPU). There
  ## `backdropBlur` draws its cheaper form (`cheapGlassAuto`).
  let g = if glassOnGpu != nil: glassOnGpu() else: 0
  if g > 0: return g == 2
  blurNsPx > 0 and blurNsPx * float(r.w * r.h * pxScale * pxScale) > 4_000_000

proc grainAt*(x, y: int): uint32 {.inline.} =
  ## (0.99.11) A pixel's grain, 0 .. 255, from its place alone -- the glass material's: the same
  ## every frame; a tile of 128 x 128, as the GPU's shader takes it.
  var h = uint32(x and 127) * 0x9E3779B1'u32 xor uint32(y and 127) * 0x85EBCA77'u32
  h = (h xor (h shr 15)) * 0x2C1B3C6D'u32
  h = (h xor (h shr 12)) * 0x297A2D39'u32
  (h xor (h shr 15)) and 255

const MaterialNumbers = 23
  ## (a material pane's numbers in `pathArena`: its corners, a squircle's, the body's color and
  ## how much of it, the band, the accent and its glow, the glow's reach, the rim's five whites,
  ## its width, the edge, the grain's levels, the body's luma, the design's scale)

proc materialPane*(r: Rect; corner: float; squircle: bool; body: Color; bodyAlpha, band: float;
                   accent: Color; glow, glowReach: float; rim: array[5, float]; rimWidth, edge: float;
                   grainLow, grainHigh, bodyLuma: int; designScale: float) =
  ## (0.99.11, `glassMaterial`'s on a frame the GPU draws) A pane of the glass material's still
  ## parts in `r` -- the body `bodyAlpha` of `body`, the band of light, `accent`'s glow from under
  ## its foot, the grain, the rim and the edge, in its corners (`corner` logical pixels, as far as
  ## a squircle's reach with `squircle`) -- drawn by the GPU's shader, each pixel as the CPU makes
  ## it: no picture made, sent or kept, a pane that grows each frame costs what one that stays does.
  if r.w <= 0 or r.h <= 0 or intersect(r, curClip).w <= 0: return
  let a = pathArena.len
  for v in [corner, float(ord(squircle)), float(body.r), float(body.g), float(body.b), bodyAlpha, band,
            float(accent.r), float(accent.g), float(accent.b), (if accent.a != 0 and glow > 0: glow else: 0.0),
            glowReach, rim[0], rim[1], rim[2], rim[3], rim[4], rimWidth, edge, float(grainLow),
            float(grainHigh), float(bodyLuma), designScale]:
    pathArena.add float32(v)
  materialDraw = rasterMaterial   # (0.99.47: linked with the first one)
  add Cmd(kind: ckMaterial, r: r, clip: curClip, a: int32(a), b: int32(MaterialNumbers))
  for i in a ..< pathArena.len: mixLast(uint64(cast[uint32](pathArena[i])) * 0x9E3779B97F4A7C15'u64 + uint64(i - a))

proc backdropBlur*(r: Rect; radius = 16; tint = Color(); corner = 0.0; lens = 0; squircle = false;
                   dispersion = 0.0) =
  ## Frosted glass: what is drawn under `r` so far, blurred -- each color spread about `radius`
  ## logical pixels round it -- with `tint` over it (its alpha: how much of it; none when 0), in
  ## `r` with its corners rounded `corner` pixels (the edge smooth). What is drawn after it is
  ## drawn over it as it is. The same on the CPU and the GPU; while it is on the screen, a
  ## change under it or near it draws it again (what is under it read back, made smaller,
  ## blurred and put back: a little work, more the bigger it is). `lens`: its edge, that many
  ## logical pixels in, bends what is under it as a lens's thick rim does -- what lies just
  ## outside drawn in, squeezed, along its edge (the glass effect's). `squircle`: its corners
  ## a squircle's continuous curve (`glassMaterial`'s), not a circle's arc. `dispersion` (0.99.37,
  ## 0 .. 1): the lens's rim bends red less than green and green less than blue, as glass does --
  ## colours fringed along the edge, more the nearer it. Where it would cost
  ## much (`blurCostly`), or `cheapGlass`: its cheaper form, the tint alone, solid (0.99.3) --
  ## (0.99.45) a dimming (a dark tint, under half there) keeps its alpha: the page dimmed behind
  ## a lifted item, not black.
  ##
  ## Its cost (0.99.9, as Dial found it): nothing while what is under it stays; each frame
  ## something under it or within `radius` of it moves -- an animation under a sheet of glass,
  ## a clock's hand beneath a frosted face -- the GPU copies what is under it, makes it smaller
  ## and blurs it (a few hundred microseconds on a phone for a card; a whole screen's several
  ## milliseconds), the CPU more. What moves goes over the glass, not under it; or the glass is
  ## a color's alpha (`roundRect` with a see-through color) while it moves.
  if r.w <= 0 or r.h <= 0 or radius <= 0 or intersect(r, curClip).w <= 0: return
  if cheapGlass or (cheapGlassAuto and blurCostly(r)):
    let dimming = tint.a > 1 and tint.a < 128 and
                  int(tint.r) * 3 + int(tint.g) * 6 + int(tint.b) < 800   # (dark: luma under 80)
    let solid = if dimming: tint
                elif tint.a > 1: Color(r: tint.r, g: tint.g, b: tint.b, a: 255)
                else: Color(r: 236, g: 236, b: 240, a: 255)
    # (0.99.46: a squircle's corners reach further along the sides than a circle's as round: drawn
    # as a circle's they were cut deep inside the pane's own rim)
    if corner >= 0.5: roundRect(r, corner, solid, smooth = squircle) else: fill(r, solid)
    return
  barrierDraw = cpuBarrier
  add Cmd(kind: ckBlur, r: r, clip: curClip, mag: int32(clamp(radius, 1, 64)),
          color: pack(tint) or (uint32(tint.a) shl 24), size: cornerOf(r, corner),
          flags: uint16(clamp(lens, 0, 255)) or (if squircle: BlurSquircle else: 0'u16) or
                 (uint16(round(clamp(dispersion, 0.0, 1.0) * 15)) shl 12))

proc patchBlur*(i: int; r: Rect; radius = 16; tint = Color(); corner = 0.0; lens = 0) =
  ## The fill `i` from `reserveFill` made a `backdropBlur` of `r` instead: a surface whose size
  ## is known only once what is in it is drawn (a menu), blurred under it all the same.
  if i < 0 or i >= layers[curLayer].len: return
  var c = Cmd(kind: ckFill)
  if r.w > 0 and r.h > 0 and radius > 0 and intersect(r, curClip).w > 0:
    barrierDraw = cpuBarrier
    c = Cmd(kind: ckBlur, r: r, clip: curClip, mag: int32(clamp(radius, 1, 64)),
            color: pack(tint) or (uint32(tint.a) shl 24), size: cornerOf(r, corner),
            flags: uint16(clamp(lens, 0, 255)))
    if mirrorW > 0: mirrorCmd(c)
  c.fine = layers[curLayer][i].fine
  c.h = cmdHash(c)
  layers[curLayer][i] = c
  mix(frameHash, c.h)

const
  MaskSquircle = 2'u16
    ## (a mask's flag, 0.99.10: its corners a squircle's)
  MaskShader = 4'u16
    ## (0.99.11: only pictures and fills reach its corners: the GPU rounds them as it draws them --
    ## the CPU copies and puts back as ever)

proc beginMask*(r: Rect; corner: float; squircle = false) =
  ## What is drawn from here to `endMask` kept inside `r` with its corners rounded `corner`
  ## logical pixels: clipped to `r`, and in its corners what was there before put back, the
  ## edge smooth -- a picture in a circle (`corner` half its side), a card's content in its
  ## rounded corners. Masks may be inside one another. `squircle` (0.99.10): the corners a
  ## squircle's continuous curve, `corner` as far along the sides as it reaches -- the glass
  ## material's are `glassCorner`'s.
  let c = cornerOf(r, corner)
  pushClip(r)
  let saved = c >= 0.5 and curClip.w > 0 and curClip.h > 0
  let flags = if squircle: MaskSquircle else: 0'u16
  maskOpen.add (curLayer, r, curClip, c, saved, flags, layers[curLayer].len)
  barrierDraw = cpuBarrier
  if saved: add Cmd(kind: ckMaskSave, r: r, clip: curClip, size: c, flags: flags)

var masksByShader*: int
  ## (0.99.35) How many masks were found rounded by the GPU's shader -- each corner one picture or
  ## one fill, or a fill under a picture that covers it --, nothing under their corners copied.
  ## (0.99.37) Read only: the kit adds to it.

proc endMask*() =
  ## Ends `beginMask` (on the layer it began on).
  if maskOpen.len == 0: return
  let m = maskOpen.pop()
  if m.saved:
    let keep = curLayer
    curLayer = m.layer
    # (0.99.11: only a picture or a fill reaches each of its corners -- a card's photo --: the GPU
    # rounds it by its shader as it is drawn, nothing under the corners copied and put back)
    var flags = m.flags
    template L: untyped = layers[m.layer]
    if m.at < L.len and L[m.at].kind == ckMaskSave:
      let k = int(ceil(m.corner))
      # (0.99.60: where it is drawn -- the rectangle as the command has it, mirrored where the interface is, as what is
      # in it has been: by the app's own, right to left, what was in a corner was looked for on the other side)
      let mr = L[m.at].r
      let corners = [rect(mr.x, mr.y, k, k), rect(mr.x + mr.w - k, mr.y, k, k),
                     rect(mr.x, mr.y + mr.h - k, k, k), rect(mr.x + mr.w - k, mr.y + mr.h - k, k, k)]
      # (one of them at most in each corner: two over one another there would each be rounded --
      # the one under showing at the edge -- where the CPU rounds what they make together.
      # 0.99.35: but a fill under an opaque picture that covers that corner and runs across the fill
      # or down it -- a card's photo over its ground --: the fill cut to the picture's edge, a pixel
      # under it -- hidden there, so the same pixels --, and then one in the corner)
      var byShader = true
      var reached: array[4, int]
      var under: array[4, int] = [-1, -1, -1, -1]     # (the fill under the picture in each corner)
      var cover: array[4, Rect]                       # (... and the picture over it)
      for i in m.at + 1 ..< L.len:
        let b = cmdBox(L[i])
        for j, q in corners:
          if intersects(b, q):
            inc reached[j]
            if L[i].kind notin {ckBitmap, ckFill}: byShader = false
            elif reached[j] == 1:
              if L[i].kind == ckFill: under[j] = i
            elif reached[j] == 2 and L[i].kind == ckBitmap and under[j] >= 0 and
                 L[i].a in 0 .. frameBitmaps.high and
                 (frameBitmaps[L[i].a].opaque or frameBitmaps[L[i].a].format in {bfRgb565, bfEtc2}) and
                 b.x <= q.x and b.y <= q.y and b.x + b.w >= q.x + q.w and b.y + b.h >= q.y + q.h:
              let f = cmdBox(L[under[j]])
              if (b.x <= f.x and b.x + b.w >= f.x + f.w) or (b.y <= f.y and b.y + b.h >= f.y + f.h):
                cover[j] = b
              else: byShader = false                  # (a picture in the corner alone: copied)
            else: byShader = false
        if not byShader: break
      if byShader:
        flags = flags or MaskShader
        L[m.at].flags = L[m.at].flags or MaskShader
        inc masksByShader
        for j in 0 .. 3:
          if reached[j] == 2:
            let b = cover[j]
            var f = L[under[j]].r
            if b.x <= f.x and b.x + b.w >= f.x + f.w:     # (across it: its top or its foot)
              if j < 2:
                let t = max(f.y, b.y + b.h - 1)
                f = rect(f.x, t, f.w, max(0, f.y + f.h - t))
              else: f.h = max(0, min(f.y + f.h, b.y + 1) - f.y)
            else:                                         # (down it: its left or its right)
              if j mod 2 == 0:
                let l = max(f.x, b.x + b.w - 1)
                f = rect(l, f.y, max(0, f.x + f.w - l), f.h)
              else: f.w = max(0, min(f.x + f.w, b.x + 1) - f.x)
            L[under[j]].r = f
    barrierDraw = cpuBarrier
    add Cmd(kind: ckMaskCut, r: m.r, clip: m.clip, size: m.corner, flags: flags)
    curLayer = keep
  popClip()

proc drawBitmap*(r: Rect; b: Bitmap; radius: float; squircle = false) =
  ## `b` stretched into `r` with its corners rounded `radius` logical pixels -- a squircle's with
  ## `squircle` (`beginMask`): a wallpaper ending at a pane's corners, a photo in a circle
  ## (`radius` half its side), 0.99.10. A pane of the glass material's shape: `glassCorner`.
  beginMask(r, radius, squircle)
  drawBitmap(r, b)
  endMask()

proc drawBitmapFaded*(r: Rect; b: Bitmap; alpha: int; radius = 0.0; squircle = false) =
  ## (0.99.29) `b` stretched into `r`, `alpha` of it showing (0..255) -- a cover fading out as the
  ## next one comes, a picture laid soft over another --, its corners rounded `radius` (a
  ## squircle's with `squircle`) where given. The GPU's turned-picture draw, unturned: as cheap
  ## as `drawBitmap`, no layer faded (`beginFade` fades what several draws make together).
  if b == nil or alpha <= 0 or r.w <= 0 or r.h <= 0: return
  if alpha >= 255 and radius <= 0:
    drawBitmap(r, b)
    return
  if b.format == bfAlpha8:
    # (0.99.40, Kaff: a mask faded drawn as it is, in its ink -- not unpacked into a picture of
    # colours, the last four of them kept: a launcher's forty icons fading made forty a frame)
    if radius > 0: beginMask(r, radius, squircle)
    drawBitmap(r, b, Color(r: uint8((b.ink shr 16) and 255), g: uint8((b.ink shr 8) and 255),
                           b: uint8(b.ink and 255), a: 255), alpha)
    if radius > 0: endMask()
    return
  if radius > 0: beginMask(r, radius, squircle)
  drawBitmapTurned(b, float(r.x) + float(r.w) / 2, float(r.y) + float(r.h) / 2, float(r.w), float(r.h),
                   0.0, min(alpha, 255))
  if radius > 0: endMask()

const MaskFade = 1'u16
  ## (a mask's flag: a fade -- all it holds kept `mag` / 255 of, what was under it the rest)

proc beginFade*(alpha: int; r = Rect()) =
  ## What is drawn from here to `endFade` seen through: `alpha` of it (0 none, 255 all), what was
  ## under it the rest -- as one layer, where two of its parts overlap the one on top hides the
  ## other as it does unfaded (0.99.9: a page fading in, a control going away, a sheet's
  ## content as it opens). `r`: only there (clipped to it); none: where it draws. What it draws on
  ## another layer -- a menu -- is not faded. The GPU copies what is under it once and puts it
  ## back by a shader; a fade of a large place costs as a blur's copy does: fade a part, not the
  ## window, where one will do -- or a color's alpha, a shape alone.
  let a = clamp(alpha, 0, 255)
  let whole = r.w <= 0 or r.h <= 0
  mix(frameHash, 0xFADE00'u64 + uint64(a))   # (none of it drawn and all of it: not the same frame)
  fadeOpen.add (curLayer, layers[curLayer].len, a, whole)
  if not whole: pushClip(r)
  if a < 255 and a > 0:
    barrierDraw = cpuBarrier
    add Cmd(kind: ckMaskSave, r: curClip, clip: curClip, flags: MaskFade, mag: int32(a))

proc endFade*() =
  ## Ends `beginFade` (on the layer it began on).
  if fadeOpen.len == 0: return
  let f = fadeOpen.pop()
  if not f.whole: popClip()
  if f.alpha >= 255: return
  template L: untyped = layers[f.layer]
  if f.alpha == 0:
    L.setLen(min(L.len, f.at))         # (none of it seen: nothing of it drawn)
    return
  if f.at >= L.len or L[f.at].kind != ckMaskSave: return
  if f.whole:
    # (where it drew: the place copied and put back -- the commands are drawn as the frame ends)
    var u = Rect()
    for i in f.at + 1 ..< L.len: u = union(u, cmdBox(L[i]))
    L[f.at].r = intersect(u, L[f.at].clip)
    L[f.at].h = cmdHash(L[f.at])
  var cut = L[f.at]
  cut.kind = ckMaskCut
  cut.h = cmdHash(cut)
  mix(frameHash, cut.h xor (uint64(f.layer) shl 61))
  L.add cut

template faded*(alpha: int; body: untyped) =
  ## What `body` draws seen through, `alpha` of it (`beginFade`): `faded(int(255 * t)):` a page
  ## fading in as `t` goes from 0 to 1.
  beginFade(alpha)
  try: body
  finally: endFade()

template faded*(alpha: int; r: Rect; body: untyped) =
  ## What `body` draws in `r` seen through, `alpha` of it (`beginFade`).
  beginFade(alpha, r)
  try: body
  finally: endFade()

template masked*(r: Rect; corner: float; body: untyped) =
  ## What `body` draws kept inside `r` with its corners rounded `corner` (`beginMask`).
  beginMask(r, corner)
  try: body
  finally: endMask()

proc sortInPlace[T](a: var seq[T]; before: proc (x, y: T): bool {.nimcall.}) =
  ## (0.99.22) `a` put in order in place (Shell's sort): `algorithm.sort` makes a list for its
  ## merges -- each frame it sorts in, an allocation. Not stable.
  var gap = a.len div 2
  while gap > 0:
    for i in gap ..< a.len:
      let t = a[i]
      var j = i
      while j >= gap and before(t, a[j - gap]):
        a[j] = a[j - gap]
        j -= gap
      a[j] = t
    gap = gap div 2

var antRuns: seq[tuple[key: int64; r: array[4, int32]]]

proc marchingAnts*(area: Rect; segs: openArray[array[4, int32]]; phase: int) =
  ## A selection's outline over a picture drawn in `area`: `segs` are
  ## horizontal and vertical runs (x0, y0, x1, y1; device pixels from the
  ## area's corner, x1/y1 past the end), dotted black and white, moving
  ## with `phase`. Only the parts of the screen they cross are drawn again
  ## as they march.
  # (0.99.60: right to left, over the picture where that has gone -- a picture is moved across, not turned round. Only
  # their box went: the dots stayed where the picture had been, and were left behind there)
  if mirrorsNow():
    beginNoMirror(area)
    marchingAnts(area, segs, phase)
    endNoMirror()
    return
  let cl = intersect(area, curClip)
  if cl.w <= 0 or cl.h <= 0 or segs.len == 0: return
  # (the runs in pieces no taller than a band and no wider than a tile, so
  # each piece only touches the screen where it is)
  const PieceH = 32
  const PieceW = 256
  let ox = area.x * pxScale
  let oy = area.y * pxScale
  # (0.99.22: the runs in a list kept, put in order of their piece -- a table of lists made each
  # frame the ants march, before)
  antRuns.setLen(0)
  template put(x0, y0, x1, y1: int) =
    let key = (int64((oy + y0) div PieceH) shl 32) or int64((ox + x0) div PieceW)
    antRuns.add (key, [int32(x0), int32(y0), int32(x1), int32(y1)])
  for s in segs:
    if s[1] == s[3] - 1 or s[1] == s[3]:            # horizontal
      var x = int(s[0])
      let xe = int(s[2])
      while x < xe:
        let nx = min(xe, ((ox + x) div PieceW + 1) * PieceW - ox)
        put(x, int(s[1]), nx, int(s[1]) + 1)
        x = nx
    else:                                            # vertical
      var y = int(s[1])
      let ye = int(s[3])
      while y < ye:
        let ny = min(ye, ((oy + y) div PieceH + 1) * PieceH - oy)
        put(int(s[0]), y, int(s[0]) + 1, ny)
        y = ny
  sortInPlace(antRuns, proc (x, y: tuple[key: int64; r: array[4, int32]]): bool {.nimcall.} = x.key < y.key)
  var i = 0
  while i < antRuns.len:
    var j = i
    var bx0, by0 = high(int)
    var bx1, by1 = low(int)
    while j < antRuns.len and antRuns[j].key == antRuns[i].key:
      let q = antRuns[j].r
      bx0 = min(bx0, int(q[0])); by0 = min(by0, int(q[1]))
      bx1 = max(bx1, int(q[2])); by1 = max(by1, int(q[3]))
      inc j
    # (the box in logical pixels, a pixel larger than the device run)
    let s = max(1, pxScale)
    let box = rect(area.x + bx0 div s, area.y + by0 div s, (bx1 - bx0 + s - 1) div s + 1,
                   (by1 - by0 + s - 1) div s + 1)
    let a = imgArena.len
    imgArena.add cast[uint32](int32(ox))           # (the area's corner, device pixels)
    imgArena.add cast[uint32](int32(oy))
    var h = 0xcbf29ce484222325'u64
    for k in i ..< j:
      for v in antRuns[k].r:
        imgArena.add cast[uint32](v)
        h = (h xor uint64(cast[uint32](v))) * 0x100000001B3'u64
    add Cmd(kind: ckAnts, r: box, clip: cl, a: a.int32, b: int32((j - i) * 4), mag: int32(phase and 7))
    mixLast(h xor uint64(phase and 7))
    i = j

# ---- Rasterizing ------------------------------------------------------------
#
# Every index below is clipped to the framebuffer first, so the hot loops
# run without per-pixel bounds checks.

{.push boundChecks: off, overflowChecks: off.}

var bandClip {.threadvar.}: Rect
  ## the part of the framebuffer being drawn now (each thread its own)

var fineBytes {.threadvar.}: int
  ## (0.99.59: a command of a view between two units drawn: how far on in the framebuffer, `rasterAt`)

proc devClip(r: Rect): Rect {.inline.} =
  intersect(rect(r.x * pxScale, r.y * pxScale, r.w * pxScale, r.h * pxScale),
            bandClip)

template fbPtr(): ptr UncheckedArray[uint32] =
  ## The framebuffer's pixels (a local pointer: loops over it vectorize,
  ## where the global would be loaded again for every pixel).
  cast[ptr UncheckedArray[uint32]](cast[int](fbMem) + fineBytes)

template blend(q, c: uint32; a: uint32): uint32 =
  ## `c` over `q` with alpha `a` (0..255), red and blue in one multiply,
  ## alpha and green in another (`c` whole where it covers: its own alpha
  ## byte is not read); rounded like v div 255. The frame's alpha so kept
  ## -- premultiplied, on a clear frame -- is what a clear window shows.
  let na = 255'u32 - a
  var rb = (c and 0xFF00FF'u32) * a + (q and 0xFF00FF'u32) * na + 0x800080'u32
  rb = ((rb + ((rb shr 8) and 0xFF00FF'u32)) shr 8) and 0xFF00FF'u32
  var ag = (((c shr 8) and 0xFF'u32) or 0xFF0000'u32) * a + ((q shr 8) and 0xFF00FF'u32) * na +
           0x800080'u32
  ag = ((ag + ((ag shr 8) and 0xFF00FF'u32)) shr 8) and 0xFF00FF'u32
  rb or (ag shl 8)

proc mixPx(a, b, t: uint32): uint32 {.inline.} =
  ## (`b` weighed `t` of 256 against `a`, the alpha bytes too)
  let u = 256'u32 - t
  let rb = ((a and 0xFF00FF'u32) * u + (b and 0xFF00FF'u32) * t) shr 8
  let ag = (((a shr 8) and 0xFF00FF'u32) * u + ((b shr 8) and 0xFF00FF'u32) * t) shr 8
  (rb and 0xFF00FF'u32) or ((ag and 0xFF00FF'u32) shl 8)

proc mixFour(q00, q10, q01, q11, tx, ty: uint32; opaque: bool): uint32 {.inline.} =
  ## (between four pixels of a picture: `tx`, `ty` of 256 to the right and down. Where they are not equally clear each
  ## color counts by its alpha too, as the graphics card has it since 0.99.59: the black of a clear pixel mixed in was
  ## a dark line round a logo drawn at another size, a sprite turned -- 0.99.60. The top byte is no alpha)
  if opaque or (((q00 xor q10) or (q00 xor q01) or (q00 xor q11)) shr 24) == 0:
    return mixPx(mixPx(q00, q10, tx), mixPx(q01, q11, tx), ty)
  # (parts of 256, as `ruk_mixfour4` has them: the same pixel to the bit)
  let p11 = (tx * ty + 128) shr 8
  let w00 = (256'u32 - tx - ty + p11) * (q00 shr 24)
  let w10 = (tx - p11) * (q10 shr 24)
  let w01 = (ty - p11) * (q01 shr 24)
  let w11 = p11 * (q11 shr 24)
  let sum = w00 + w10 + w01 + w11
  if sum == 0: return 0
  template chan(sh: int): uint32 =
    ((((q00 shr sh) and 255) * w00 + ((q10 shr sh) and 255) * w10 + ((q01 shr sh) and 255) * w01 +
      ((q11 shr sh) and 255) * w11 + sum div 2) div sum) shl sh
  chan(16) or chan(8) or chan(0)

proc rfill(x, y, w, h: int; c: uint32; clip: Rect) {.inline.} =
  let c = c or 0xFF000000'u32        # (opaque: what a clear window shows whole)
  let x0 = max(x, clip.x)
  let y0 = max(y, clip.y)
  let x1 = min(x + w, clip.x + clip.w)
  let y1 = min(y + h, clip.y + clip.h)
  if x0 >= x1 or y0 >= y1: return
  let p = fbPtr()
  let stride = fbW
  for yy in y0 ..< y1:
    let row = yy * stride
    when kitSimd: fill32(addr p[row + x0], x1 - x0, c)
    else:
      for xx in x0 ..< x1: p[row + xx] = c

proc rfillShown(x, y, w, h: int; c: uint32; clip: Rect) =
  ## (a line under text or through it: as much of its color as the text shows)
  let shows = textShows(c)
  if shows == 255:
    rfill(x, y, w, h, c, clip)
    return
  let r = intersect(rect(x, y, w, h), clip)
  let p = fbPtr()
  let stride = fbW
  for yy in r.y ..< r.y + r.h:
    let row = cast[ptr UncheckedArray[uint32]](addr p[yy * stride])
    for xx in r.x ..< r.x + r.w: row[xx] = blend(row[xx], c or 0xFF000000'u32, shows)

type
  PrepGlyph = object
    x, y: int32          ## where the glyph's mask goes (device pixels)
    slot: int32          ## its mask: >= 0 in the cache, < 0 in `frameMasks`

var
  inParallel: bool       ## tiles being drawn on worker threads
  prepGlyphs: seq[PrepGlyph]
  prepSpans: seq[tuple[a, n, base: int32; emDev: float32]]
    ## a prepared text command's glyphs, by its `mag` - 1
  frameMasks: seq[Mask]  ## glyphs this frame needs that the cache had no room for
  frameMaskN: int        ## (how many: the others' room kept for the next frames)
  slotFrame: array[MaskSlots, uint32]
  frameNo = 1'u32

proc rasterSysRun(c: Cmd; run: SysRun) =
  ## The platform's text (`sysRunOf`) blended into the frame, in its color.
  if run.w <= 0 or run.h <= 0: return
  let d = devClip(c.clip)
  let x0 = c.r.x * pxScale
  let y0 = c.r.y * pxScale + max(0, (c.r.h * pxScale - run.h) div 2)
  let r = intersect(rect(x0, y0, run.w, run.h), d)
  if r.w <= 0 or r.h <= 0: return
  let p = fbPtr()
  let cr = (c.color shr 16) and 255
  let cg = (c.color shr 8) and 255
  let cb = c.color and 255
  let shows = textShows(c.color)
  for y in r.y ..< r.y + r.h:
    let src = (y - y0) * run.w - x0
    let row = y * fbW
    for x in r.x ..< r.x + r.w:
      let a = (uint32(run.cover[src + x]) * shows + 127) div 255
      if a == 0: continue
      let o = p[row + x]
      if a == 255:
        p[row + x] = 0xFF000000'u32 or (cr shl 16) or (cg shl 8) or cb
        continue
      let ia = 255 - a
      let rr = (cr * a + ((o shr 16) and 255) * ia + 127) div 255
      let gg = (cg * a + ((o shr 8) and 255) * ia + 127) div 255
      let bb = (cb * a + (o and 255) * ia + 127) div 255
      let aa = (255 * a + (o shr 24) * ia + 127) div 255
      p[row + x] = (aa shl 24) or (rr shl 16) or (gg shl 8) or bb

proc lutFor(col: uint32; small: bool): ptr array[256, uint8] {.inline.} =
  ## Small text's coverage table (nil: as it is).
  if small: addr textLut else: nil

proc blendLcd(m: Mask; x0, y0: int; col: uint32; clip: Rect; lut: ptr array[256, uint8]) =
  ## A glyph in the screen's color strips (`m.lcd`): each of a pixel's red,
  ## green and blue mixed by its own coverage.
  let xa = max(x0, clip.x)
  let ya = max(y0, clip.y)
  let xb = min(x0 + m.w, clip.x + clip.w)
  let yb = min(y0 + m.h, clip.y + clip.h)
  if xa >= xb or ya >= yb: return
  if m.a.len < 3 * m.w * m.h or m.a.len == 0: return
  let fp = fbPtr()
  let mp = cast[ptr UncheckedArray[uint8]](unsafeAddr m.a[0])
  let cr = (col shr 16) and 255
  let cg = (col shr 8) and 255
  let cb = col and 255
  for y in ya ..< yb:
    let src = (y - y0) * m.w - x0
    let row = y * fbW
    for x in xa ..< xb:
      let i = 3 * (src + x)
      var ar = uint32(mp[i])
      var ag = uint32(mp[i + 1])
      var ab = uint32(mp[i + 2])
      if (ar or ag or ab) == 0: continue
      if lut != nil:
        ar = uint32(lut[ar]); ag = uint32(lut[ag]); ab = uint32(lut[ab])
      let o = fp[row + x]
      let rr = (cr * ar + ((o shr 16) and 255) * (255 - ar) + 127) div 255
      let gg = (cg * ag + ((o shr 8) and 255) * (255 - ag) + 127) div 255
      let bb = (cb * ab + (o and 255) * (255 - ab) + 127) div 255
      fp[row + x] = 0xFF000000'u32 or (rr shl 16) or (gg shl 8) or bb

proc blendMask(m: Mask; x0, y0: int; col: uint32; clip: Rect; lut: ptr array[256, uint8] = nil) =
  let col = col or 0xFF000000'u32
  let xa = max(x0, clip.x)
  let ya = max(y0, clip.y)
  let xb = min(x0 + m.w, clip.x + clip.w)
  let yb = min(y0 + m.h, clip.y + clip.h)
  if xa >= xb or ya >= yb: return
  if m.a.len < m.w * m.h or m.a.len == 0: return
  let fp = fbPtr()
  let mp = cast[ptr UncheckedArray[uint8]](unsafeAddr m.a[0])
  for y in ya ..< yb:
    let src = (y - y0) * m.w - x0
    let row = y * fbW
    when kitSimd:
      blendMaskRow(addr fp[row + xa], addr mp[src + xa], xb - xa, col,
                   if lut == nil: nil else: cast[ptr uint8](lut))
    else:
      for x in xa ..< xb:
        var a = uint32(mp[src + x])
        if a == 0: continue
        if lut != nil: a = uint32(lut[a])
        if a >= 255: fp[row + x] = col
        else: fp[row + x] = blend(fp[row + x], col, a)

proc blendEmoji(m: EmojiPic; x0, y0: int; shows: uint32; clip: Rect) =
  ## An emoji's picture, `shows` of 255 of it.
  let r = intersect(rect(x0, y0, m.w, m.h), clip)
  let p = fbPtr()
  for y in r.y ..< r.y + r.h:
    let src = (y - y0) * m.w - x0
    let row = y * fbW
    for x in r.x ..< r.x + r.w:
      var v = m.px[src + x]
      if v == 0: continue
      if shows != 255:
        var w = 0'u32
        for c in 0 .. 3: w = w or ((((v shr (8 * c)) and 255) * shows + 127) div 255) shl (8 * c)
        v = w
      let ia = 255 - (v shr 24)
      if ia == 0:
        p[row + x] = v
        continue
      let o = p[row + x]
      var w = 0'u32
      for c in 0 .. 3:
        w = w or (min(255'u32, ((v shr (8 * c)) and 255) + (((o shr (8 * c)) and 255) * ia + 127) div 255) shl (8 * c))
      p[row + x] = w

const LcdFilter = [0, 85, 86, 85, 0]
  ## (FreeType's light filter, near ClearType's: a strip's coverage shared
  ## with its neighbours, so that the letters do not show colored edges;
  ## they add up to 256)

proc lcdMask(m: Mask; bgr: bool): Mask =
  ## A glyph drawn three times as wide (a column per color strip) as a mask
  ## of red, green and blue coverage per pixel.
  if m.w <= 0 or m.h <= 0: return Mask(lcd: true)
  let s0 = m.left - 2                 # (the filter reaches two strips out)
  let s1 = m.left + m.w + 2
  let p0 = floorDiv(s0, 3)
  let p1 = -floorDiv(-s1, 3)
  let w = p1 - p0
  result = Mask(w: w, h: m.h, left: p0, top: m.top, lcd: true)
  result.a = newSeq[uint8](3 * w * m.h)
  for y in 0 ..< m.h:
    let srow = y * m.w
    let drow = y * w * 3
    for i in 0 ..< 3 * w:
      let sx = 3 * p0 + i - m.left
      var acc = 0
      for k in 0 .. 4:
        let j = sx + k - 2
        if j >= 0 and j < m.w: acc += LcdFilter[k] * int(m.a[srow + j])
      if acc == 0: continue
      let ch = i mod 3
      result.a[drow + 3 * (i div 3) + (if bgr: 2 - ch else: ch)] = uint8(min(255, (acc + 128) shr 8))

proc renderGlyph*(f: FaceId; gid: int; size: float32; dx = 0'f32; lcd = false): Mask =
  ## Glyph `gid` of face `f` at `size` device pixels per em, `dx` of a pixel
  ## to the right, as the screen draws it: its heights (baseline, x-height,
  ## caps) on whole pixels at small sizes, its strokes as the font has them
  ## (FreeMono's, thin, darkened there); a style the font lacks made
  ## bold or slanted from its regular. `lcd`: in the screen's color strips
  ## (`Mask.lcd`), its stems fitted to the pixels.
  let fx = fauxStyle(f)
  let fc = face(f)
  if lcd:
    return lcdMask(fc.render(gid, size, dx * 3, if fx.italic: 0.2 else: 0,
                             embolden = (if fx.bold: size * FauxBoldEm else: 0),
                             fitStems = true, bold = isBold(f), darken = fc.darkening(size),
                             xScale = 3), lcdBgr)
  # (gray: the heights on the pixels, the strokes as the font has them --
  # a stem a little over a pixel shows so, darker than one fitted to a pixel;
  # only FreeMono's thin strokes darkened)
  fc.render(gid, size, dx, if fx.italic: 0.2 else: 0,
            embolden = (if fx.bold: size * FauxBoldEm else: 0),
            bold = isBold(f), darken = (if regularOf(f) == fMono: fc.darkening(size) else: 0))

proc renderGlyphInto(f: FaceId; gid: int; size: float32; dx: float32; lcd: bool; into: var Mask) =
  ## (`renderGlyph` written into `into`, its room reused: a gray glyph rendered into a cache's
  ## slot allocates nothing, 0.99.5)
  if lcd:
    into = renderGlyph(f, gid, size, dx, true)
    return
  let fx = fauxStyle(f)
  let fc = face(f)
  fc.renderInto(gid, size, into, dx, if fx.italic: 0.2 else: 0,
                embolden = (if fx.bold: size * FauxBoldEm else: 0),
                bold = isBold(f), darken = (if regularOf(f) == fMono: fc.darkening(size) else: 0))

proc setSubpixelText*(on: bool) =
  ## Text drawn in the screen's color strips (red, green, blue: three times
  ## as sharp across, as Windows' ClearType draws: "Sharp" in
  ## `appearanceSettings`) or smooth in gray ("Smooth", the default on every
  ## platform; `$RETRO_TEXT` "sharp" turns it on at the start). Used only on
  ## screens of one device pixel per pixel (`pxScale` 1).
  if on == subpixelSel: return
  subpixelSel = on
  forgetGlyphs()
  inc fontGen

proc subpixelText*(): bool = subpixelSel
  ## See `setSubpixelText`.

proc systemSubpixelText*(): bool = false
  ## The default of `setSubpixelText`: off (gray text, everywhere).

var screenWaited: float   # (0.99.10: the last frame's wait on the screen, ms: `screenWaitMs`)

proc screenWaitMs*(): float = screenWaited
  ## (0.99.10) How long the last frame waited on the screen, ms: for the frame before it to be
  ## put there, for the GPU's swap -- in step with the screen's refresh, up to a refresh's time
  ## however little the frame did. `frameTime` holds it; `frameWork` does not.

var transparentFrame* = false
  ## The frame keeps its alpha, premultiplied, by the GPU and the CPU alike: for a window that
  ## shows what is behind it (`setTransparentWindow`), or system views laid under the app's
  ## picture (Android's `underView`, its holes clear).

var clearGround* = false
  ## (0.99.38) Where nothing is drawn the frame is clear -- a window that shows what is behind it
  ## (`setTransparentWindow`). False: the window's colour there, opaque, even when the frame keeps
  ## its alpha for a view under it -- an Android app with a web page shown went white wherever the
  ## app drew nothing of its own (Jamra, its dark scheme).

var frameShown* = Rect()
  ## The part of the frame the screen shows (device pixels; empty: all of it): a floating
  ## window shows the top left of its picture (`setFloatingSize`). Nothing outside it is drawn
  ## or sent. 0.87.
var shownBefore = Rect()        # (the part shown at the last frame: grown, the rest drawn)

proc subpixelNow*(): bool {.inline.} = subpixelSel and pxScale == 1 and not transparentFrame
  ## Text drawn in the color strips at this moment (asked for, and the
  ## screen's pixels are not small).

proc grown(m: Mask; r: int): Mask =
  ## (0.99.1: a glyph's coverage spread `r` device pixels every way -- round, each pixel the
  ## most the glyph has within `r` of it: its outline's, drawn under the glyph, kept in the
  ## glyph cache as the glyph is)
  result = Mask(w: m.w + 2 * r, h: m.h + 2 * r, left: m.left - r, top: m.top - r)
  result.a = newSeq[uint8](result.w * result.h)
  if m.w <= 0 or m.h <= 0: return
  for dy in -r .. r:
    let hw = int(sqrt(float(r * r + r - dy * dy)))
    for sy in 0 ..< m.h:
      let ty = sy + dy + r
      let row = ty * result.w
      for sx in 0 ..< m.w:
        let v = m.a[sy * m.w + sx]
        if v == 0: continue
        for tx in sx + r - hw .. sx + r + hw:
          if result.a[row + tx] < v: result.a[row + tx] = v

var
  warmPhases = false               # (0.99.17: `warmText`'s line being made: each quarter of a pixel)
  warmExtra: seq[tuple[slot: int32; small: bool]]
                                   # (... the other quarters' glyphs, for the GPU's atlas after the lines)
  extraColor: uint32
  warmingAhead = false             # (... text made ahead: not counted as the frame's own)
  aheadUntil = MonoTime()          # (0.99.51: ... no glyph begun after this -- between a gliding page's frames; none set: MonoTime())
  aheadCut = false                 # (... and the line was cut short by it: made to its end another time)
  glyphsMadeNow: array[12, tuple[face: FaceId; sq: uint64; n: int; gids: array[8, uint16]; gn: int]]
    ## (this frame's, by style -- 0.99.23: and the first 8 glyphs of each, to name its letters)
  glyphsMadeKinds = 0

proc noteGlyphMade(f: FaceId; sq: uint64; gid: uint16) =
  ## (a glyph the frame had to make, counted by its face and size -- for the report's line on a
  ## page's first frame: what `warmText` did not make)
  template one(i: int) =
    inc glyphsMadeNow[i].n
    block seen:
      for k in 0 ..< glyphsMadeNow[i].gn:
        if glyphsMadeNow[i].gids[k] == gid: break seen
      if glyphsMadeNow[i].gn < glyphsMadeNow[i].gids.len:
        glyphsMadeNow[i].gids[glyphsMadeNow[i].gn] = gid
        inc glyphsMadeNow[i].gn
  for i in 0 ..< glyphsMadeKinds:
    if glyphsMadeNow[i].face == f and glyphsMadeNow[i].sq == sq:
      one(i)
      return
  if glyphsMadeKinds < glyphsMadeNow.len:
    glyphsMadeNow[glyphsMadeKinds].face = f
    glyphsMadeNow[glyphsMadeKinds].sq = sq
    glyphsMadeNow[glyphsMadeKinds].n = 0
    glyphsMadeNow[glyphsMadeKinds].gn = 0
    inc glyphsMadeKinds
    one(glyphsMadeKinds - 1)
  else: inc glyphsMadeNow[^1].n

proc letterOf(f: FaceId; gid: uint16): string =
  ## (the letter a glyph draws, as the report names it: 'O' -- searched in the Latin and Arabic
  ## letters, else its glyph's number)
  let fc = face(f)
  for (a, b) in [(32, 0x24F), (0x370, 0x3FF), (0x400, 0x4FF), (0x600, 0x6FF), (0x2000, 0x206F),
                 (0x20A0, 0x20CF), (0x2100, 0x21FF)]:
    for cp in a .. b:
      if fc.glyphOf(cp) == int(gid):
        var r = "'"
        r.add Rune(cp).toUTF8
        r.add '\''
        return r
  "#" & $gid

proc sizeWord(v: float): string =
  ## (a style's size as `style(size = ...)` takes it: two decimals at most, no zeros after them)
  result = formatFloat(v, ffDecimal, 2)
  while result.endsWith("0"): result.setLen(result.len - 1)
  if result.endsWith("."): result.setLen(result.len - 1)

proc glyphsMadeText(): string {.nimcall.} =
  ## ("59 (size 1.35, 18 px: 25, bold 1.6, 21.5 px: 5, ...)": what this frame made, by the style it
  ## was for -- 0.99.18: as `warmText` takes it, and its pixels: "size 0.7" was 0.75)
  var total = 0
  for i in 0 ..< glyphsMadeKinds: total += glyphsMadeNow[i].n
  if total == 0: return ""
  let base = emOf(TextStyle(), uiBase()) * float32(pxScale)
  result = $total & " ("
  for i in 0 ..< glyphsMadeKinds:
    let g = glyphsMadeNow[i]
    let bold = isBold(g.face)
    if i > 0: result.add ", "
    result.add (if bold: "bold " else: "size ") & sizeWord(float(g.sq) / 4 / max(1.0, base)) & ", " &
               sizeWord(float(g.sq) / 4) & " px: " & $g.n
    # (0.99.23: which letters -- a glyph made for each quarter of a pixel it fell on counts apart)
    if g.gn > 0:
      result.add " -- "
      for k in 0 ..< g.gn:
        if k > 0: result.add ','
        result.add letterOf(g.face, g.gids[k])
      if g.n > g.gn and g.gn == g.gids.len: result.add ",..."
  result.add ")"

glyphsMadeHook = glyphsMadeText

# ---- (0.99.49) letters learnt: what the frames of the last run made, made ahead in this one ----------
#
# Ramsa TV's player made 92 glyphs in its first frame, in ten sizes; `warmText` makes them ahead for who
# lists a page's words and styles. The kit can keep the list itself: each glyph a frame had to make is
# noted (its font, size, place between two pixels: its key in the glyph cache, never the text), kept in
# the app's folder for caches, and made while nothing moves in the next run -- by the second start
# every page seen before opens with its letters ready. On on a phone and a tablet (`setLearnLetters`);
# a desktop makes them in a millisecond or two.
#
# 0.99.51 (Ramsa TV's Library still made 19 in its first frame): the list was full at 1,200 and learnt no more. It
# holds 2,400, each with the runs gone by since it was drawn last: those come first that were drawn lately, a
# letter not drawn for 12 runs goes, and a full list gives up its longest unused for a new one.

const
  LettersMost = 2400                       # (glyphs kept: some 0.8 MB of them drawn)
  LetterRuns = 12                          # (runs a letter stays that is drawn in none)
  LetterBits = (1'u64 shl 50) - 1          # (a key without the fonts' generation)

var
  learnLetters* = androidApp or defined(ios)
    ## (0.99.49) The glyphs the frames make noted, for the next run (`setLearnLetters`).
  letters: seq[uint64]                     # (the last run's, then this one's new ones)
  lettersAt = 0                            # (the next to make ahead: those before are made)
  lettersOld = 0                           # (how many are the last run's)
  lettersMade = 0
  letterPrints: array[256, uint32]         # (each font's as the last run had it; 0 not said)
  lettersNew = 0                           # (... and this run's own so far)
  letterAges: seq[uint8]                   # (runs since each was drawn: 0 in this one)
  letterSlots: seq[tuple[slot: int32; frame: uint32]]   # (where the last run's was made ahead, and by which frame: drawn
                                           # since, it is this run's too; -1 not made)

proc setLearnLetters*(on: bool) = learnLetters = on
  ## (0.99.49) The glyphs each page had to make kept for the next run, which makes them while nothing
  ## moves -- so a page's first frame finds its letters ready without a `warmText` of its words -- or
  ## not. On on a phone and a tablet. Set before the app starts.

proc lettersDrawn()
  ## (those made ahead that a frame has drawn since: this run's)

proc lettersForget(): bool =
  ## (the list full: the last run's letter unused the longest gives up its place, two runs at least)
  lettersDrawn()
  var at = -1
  for i in 0 ..< lettersOld:
    if letterAges[i] >= 2 and (at < 0 or letterAges[i] > letterAges[at]): at = i
  if at < 0: return false
  letters.delete(at)
  letterAges.delete(at)
  letterSlots.delete(at)
  dec lettersOld
  if at < lettersAt: dec lettersAt
  true

proc learnLetter(key: uint64) =
  for i, k in letters:
    if k == key:
      letterAges[i] = 0
      return
  if letters.len >= LettersMost and not lettersForget(): return
  letters.add key
  letterAges.add 0
  letterSlots.add (-1'i32, 0'u32)
  inc lettersNew

proc lettersLearnt*(): tuple[known, made, new: int] =
  ## (0.99.49) How many glyphs the last run left, how many of them were made ahead in this one, how
  ## many this one added.
  (lettersOld, lettersMade, lettersNew)

proc lettersWaiting*(): int = max(0, lettersOld - lettersAt)
  ## (0.99.49) The last run's glyphs still to make ahead.

proc facePrint(id: FaceId): uint32 =
  ## (what tells a font from another of its place: an update brings one with other glyphs)
  let f = face(id)
  result = 2166136261'u32
  for cp in [int('A'), int('g'), int('0'), int('z'), 0xE9, 0x416, 0x627, 0x64A, 0x660, 0x20AC]:
    result = (result xor uint32(f.glyphOf(cp) and 0xFFFFFF)) * 16777619'u32

proc lettersText*(): string =
  ## (0.99.49) The glyphs learnt, to be kept in a file: eight bytes each after the fonts they are of.
  ## (0.99.51: the lately drawn first, the runs since in the highest byte)
  if letters.len == 0: return ""
  lettersDrawn()
  var used: set[uint8]
  for k in letters: used.incl uint8((k shr 16) and 0xFF)
  result = "RNLT2" & char(card(used))
  for u in used:
    result.add char(u)
    # (a font not opened in this run: as the last one had it)
    let p = if faceMade(FaceId(u)): facePrint(FaceId(u)) else: letterPrints[u]
    for i in 0 .. 3: result.add char((p shr (8 * i)) and 0xFF)
  for age in 0'u8 .. uint8(LetterRuns):
    for n, k in letters:
      if letterAges[n] != age: continue
      let v = k or (uint64(age) shl 56)
      for i in 0 .. 7: result.add char((v shr (8 * i)) and 0xFF)

proc lettersFrom*(data: string) =
  ## (0.99.49) What `lettersText` wrote, read back: made ahead from now on (`prepareLetters`).
  if data.len < 6 or not (data.startsWith("RNLT1") or data.startsWith("RNLT2")): return
  let n = ord(data[5])
  var at = 6
  if data.len < at + 5 * n: return
  for f in 0 ..< n:
    var p = 0'u32
    for i in 0 .. 3: p = p or (uint32(ord(data[at + 1 + i])) shl (8 * i))
    letterPrints[ord(data[at])] = p
    at += 5
  var old: seq[uint64]
  var ages: seq[uint8]
  while at + 8 <= data.len and old.len < LettersMost:
    var k = 0'u64
    for i in 0 .. 7: k = k or (uint64(ord(data[at + i])) shl (8 * i))
    at += 8
    # (one more run gone by for each: the one that begins)
    let age = int(k shr 56) + 1
    k = k and not (0xFF'u64 shl 56)
    let f = int((k shr 16) and 0xFF)
    if f <= ord(high(FaceId)) and (k and LetterBits) == k and age <= LetterRuns:
      old.add k
      ages.add uint8(age)
  lettersOld = old.len
  # (this run's own first frames made some meanwhile: after them)
  lettersNew = 0
  for k in letters:
    let i = old.find(k)
    if i >= 0: ages[i] = 0
    elif old.len < LettersMost:
      old.add k
      ages.add 0
      inc lettersNew
  letters = move old
  letterAges = move ages
  letterSlots.setLen(0)
  for i in 0 ..< letters.len: letterSlots.add (-1'i32, 0'u32)
  lettersAt = 0

proc lettersDrawn() =
  for i in 0 ..< min(lettersAt, lettersOld):
    let s = letterSlots[i]
    if letterAges[i] == 0 or s.slot < 0: continue
    if ((maskKeys[s.slot] - 1) and LetterBits) == letters[i] and slotFrame[s.slot] > s.frame: letterAges[i] = 0

proc prepMask(f: FaceId; gid: uint16; size: float32; phase: int; grow = 0): int32 =
  ## The rendered glyph, from a cache where each glyph has two places (two
  ## array look-ups): its slot, or (when glyphs of this frame hold both) a
  ## copy of its own in `frameMasks` (-1, -2...). Not on worker threads.
  ## `grow` (0.99.1): its outline's, that many device pixels round it.
  let sq = min(uint64(round(size * 4)), (1'u64 shl 17) - 1)
  let lcd = subpixelNow() and size <= 64 and grow == 0
  let key = (uint64(gid) or (uint64(ord(f)) shl 16) or (uint64(phase) shl 24) or
             (uint64(ord(lcd)) shl 26) or (sq shl 27) or (uint64(min(grow, 63)) shl 44) or
             ((fontGen and 0x3FF) shl 50)) + 1
  let s1 = int(((key * 0x9E3779B97F4A7C15'u64) shr 50) and (MaskSlots - 1))
  let s2 = int(((key * 0xC2B2AE3D27D4EB4F'u64) shr 50) and (MaskSlots - 1))
  if maskKeys[s1] == key:
    slotFrame[s1] = frameNo
    return int32(s1)
  if maskKeys[s2] == key:
    slotFrame[s2] = frameNo
    return int32(s2)
  if profOn:
    profCount("CPU glyphs rendered", 1)
    if not warmingAhead: noteGlyphMade(f, sq, gid)
  if learnLetters and not warmingAhead: learnLetter((key - 1) and LetterBits)
  # (rendered where it is kept -- into the room of the glyph it takes the place of: nothing
  # allocated, 0.99.5)
  template renderTo(m: var Mask) =
    if grow > 0: m = grown(renderGlyph(f, int(gid), size, float32(phase) / 4, false), min(grow, 63))
    else: renderGlyphInto(f, int(gid), size, float32(phase) / 4, lcd, m)
  # (its place: the one this frame does not use, the longer unused of the two -- a glyph
  # drawn frame after frame keeps its place)
  let slot = if slotFrame[s1] == frameNo: s2
             elif slotFrame[s2] == frameNo: s1
             elif slotFrame[s1] <= slotFrame[s2]: s1
             else: s2
  if slotFrame[slot] == frameNo:
    if frameMaskN >= frameMasks.len: frameMasks.setLen(frameMaskN + 1)
    renderTo(frameMasks[frameMaskN])
    inc frameMaskN
    return -int32(frameMaskN)
  maskBytes -= maskSlots[slot].a.len
  renderTo(maskSlots[slot])
  maskBytes += maskSlots[slot].a.len
  maskKeys[slot] = key
  slotFrame[slot] = frameNo
  if maskBytes > glyphCacheBudget and maskSwept != frameNo:
    # (over the budget: the glyphs not drawn this frame or the last let go of, once a frame)
    maskSwept = frameNo
    for i in 0 ..< MaskSlots:
      if maskKeys[i] != 0 and slotFrame[i] + 1 < frameNo:
        maskBytes -= maskSlots[i].a.len
        maskKeys[i] = 0
        maskSlots[i] = Mask()
  int32(slot)

template maskAt(i: int32): ptr Mask =
  (if i >= 0: addr maskSlots[i] else: addr frameMasks[-i - 1])

var shapeKey {.threadvar.}: string   # (a vector text's letters, shaped: `prepVText`)

proc aheadOver(): bool {.inline.} =
  ## (text made ahead between two frames of a page that moves: its time is up. A frame's own never is)
  if not warmingAhead or aheadUntil == MonoTime(): return false
  if getMonoTime() < aheadUntil: return false
  aheadCut = true
  true

proc prepVText(c: var Cmd) =
  ## Where each glyph of vector text `c` goes and its mask, worked out on
  ## the main thread (shaping and the glyph cache are not shared); the
  ## drawing itself may then run on any thread.
  let st = styleOf(c.flags, c.size)
  let f = faceOf(st)
  let emDev = emOf(st, f) * float32(pxScale)
  let lineDev = float32(lineHeight(st) * pxScale)
  # (every style of a line on one baseline: the UI font's)
  let mf = lineBase(st)
  let base = c.r.y * pxScale + int(round((lineDev - lineFactor(mf, true) * emDev) / 2 +
                                         ascentFactor(mf, true) * emDev))
  let x0 = float32(c.r.x * pxScale)
  let a = prepGlyphs.len
  let grow = int((c.flags shr OutlineShift) and 0xF) * pxScale
  template one(g: PGlyph; gxAt: float32) =
    if aheadOver(): break                    # (0.99.51: the time between two frames is up)
    let gx = gxAt
    var ix = int(floor(gx))
    var ph = int(round((gx - float32(ix)) * 4))
    if ph == 4:
      inc ix
      ph = 0
    let k = prepMask(g.face, g.gid, emDev, ph, grow)
    let m = maskAt(k)
    if m.w > 0:
      let my = base - int(round(g.y * emDev)) + m.top
      prepGlyphs.add PrepGlyph(x: int32(ix + m.left), y: int32(my), slot: k)
    if warmPhases:
      # (`warmText`'s: the other quarters of a pixel too, sent to the GPU after the lines, where
      # the atlas has room -- grown for them, it was emptied of the lines' own)
      for p in 0 .. 3:
        if p == ph: continue
        let k2 = prepMask(g.face, g.gid, emDev, p, grow)
        if k2 >= 0 and maskAt(k2).w > 0: warmExtra.add (int32(k2), emDev < 20)
  if (c.flags and CellText) != 0:
    # (each letter in its cell: where it would be alone, at the cell's left -- whole pixels)
    let pitch = c.r.w * pxScale div max(1, c.b.int)
    var i = 0
    for g in asciiGlyphs(arena.toOpenArray(c.a, c.a + c.b - 1), f):
      one(g, float32(c.r.x * pxScale + i * pitch))
      inc i
  elif not st.rtl and plainAscii(arena.toOpenArray(c.a, c.a + c.b - 1)):
    for g in asciiGlyphs(arena.toOpenArray(c.a, c.a + c.b - 1), f): one(g, x0 + g.x * emDev)
  else:
    # (the cached run read where it is: nothing in `one` shapes text)
    shapeKey.setLen(c.b)            # (the text copied into a buffer kept: nothing allocated)
    if c.b > 0: copyMem(addr shapeKey[0], addr arena[c.a], c.b)
    let run = shapeCached(shapeKey, f, (if st.rtl: 1 else: -1), true)
    for i in 0 ..< run.glyphs.len:
      if run.glyphs[i].face == fEmoji:
        # (0.99.50: a picture, in the middle of its cell and of the capitals' height; none in an
        # outline's pass)
        if grow > 0: continue
        let k = emojiPicture(int(run.glyphs[i].gid), emDev)
        if k < 0: continue
        let p = addr emojiPics[k]
        prepGlyphs.add PrepGlyph(
          x: int32(round(x0 + (run.glyphs[i].x + IconCell / 2) * emDev - float32(p.w) / 2)),
          y: int32(round(float32(base) - 0.36'f32 * emDev - float32(p.h) / 2)), slot: EmojiSlot - k)
      else: one(run.glyphs[i], x0 + run.glyphs[i].x * emDev)
  prepSpans.add (int32(a), int32(prepGlyphs.len - a), int32(base), emDev)
  c.mag = int32(prepSpans.len)

proc gpuGlyphsAhead(sp: int; color: uint32)
proc gpuGlyphsExtra(color: uint32)
  ## (gfxgpu's: the glyphs of prepared span `sp` sent to the GPU's atlas now, when it draws --
  ## 0.99.15)

proc prepareTextAhead*(budgetMs = 3.0; mostMs = 8.0; send = true): int =
  ## (0.99.7; the kit calls it while the app waits for input and nothing moves) The glyphs of the
  ## lines noted a view's height out of sight made, `budgetMs` at most -- the rows that scroll in
  ## next find their letters made (a row's first frame made 65 glyphs: most of its cost). How many
  ## lines were made. (0.99.51) Between the frames of a page that moves too, in what a refresh leaves: a line is
  ## cut short then, not finished late. `send` false: not sent to the GPU, which the frame that draws
  ## them does.
  if aheadCount == 0: return 0
  busyStill()
  let t0 = getMonoTime()
  let (a0, g0, s0) = (arena.len, prepGlyphs.len, prepSpans.len)
  # (0.99.17: `warmText`'s lines -- a page about to show -- 8 ms at a time)
  # (0.99.18: never past `mostMs` -- the time to the next frame, when one is due)
  let budget = min(mostMs, if textAhead[aheadFirst].everywhere: max(budgetMs, 8.0) else: budgetMs)
  warmingAhead = true
  if mostMs < 3.0: aheadUntil = t0 + initDuration(microseconds = int(mostMs * 1000))
  while aheadCount > 0 and float((getMonoTime() - t0).inMicroseconds) < budget * 1000:
    template l: untyped = textAhead[aheadFirst]
    aheadCut = false
    warmPhases = l.everywhere
    let a = arena.len
    arena.add l.s
    var c = Cmd(kind: ckVText, color: l.color, bold: l.bold, flags: l.flags, size: l.size,
                r: rect(l.x, l.y, 0, 0), a: int32(a), b: int32(l.s.len))
    prepVText(c)
    # (0.99.15: on the GPU, sent to its atlas too -- a page's first frame sent 138 of them)
    if c.mag > 0 and send: gpuGlyphsAhead(c.mag - 1, c.color)
    extraColor = c.color
    if aheadCut: break                       # (the same line first the next time: its made letters are found then)
    aheadFirst = (aheadFirst + 1) mod TextAheadMost
    dec aheadCount
    inc result
  if warmExtra.len > 0:
    if send: gpuGlyphsExtra(extraColor)
    warmExtra.setLen(0)
  warmPhases = false
  warmingAhead = false
  aheadUntil = MonoTime()
  arena.setLen(a0)
  prepGlyphs.setLen(g0)
  prepSpans.setLen(s0)

proc prepareLetters*(budgetMs = 4.0; color = Color(r: 0, g: 0, b: 0, a: 255)): int =
  ## (0.99.49; the kit calls it while the app waits for input and nothing moves) The glyphs the last run
  ## had to make made now, `budgetMs` at most, and sent to the GPU's atlas where it has room (`color`:
  ## the text's most, for the small ones). A font not used yet in this run is unpacked on a thread first.
  if lettersWaiting() == 0: return 0
  let t0 = getMonoTime()
  let lcdNow = subpixelNow()
  warmingAhead = true
  while lettersAt < lettersOld and float((getMonoTime() - t0).inMicroseconds) < budgetMs * 1000:
    let k = letters[lettersAt]
    let id = FaceId((k shr 16) and 0xFF)
    if not faceMade(id) and not faceUnpacked(id):
      unpackSourceSoon(id)                 # (the next look finds it, or the one after)
      break
    let lcd = ((k shr 26) and 1) == 1
    let p = letterPrints[ord(id)]
    inc lettersAt
    if (lcd and not lcdNow) or p == 0 or facePrint(id) != p: continue
    let size = float32((k shr 27) and 0x1FFFF) / 4
    let grow = int((k shr 44) and 0x3F)
    if size <= 0 or size > 400: continue
    let slot = prepMask(id, uint16(k and 0xFFFF), size, int((k shr 24) and 3), grow)
    letterSlots[lettersAt - 1] = (slot, frameNo)
    if slot >= 0 and maskAt(slot).w > 0: warmExtra.add (slot, size < 20)
    inc lettersMade
    inc result
  if warmExtra.len > 0:
    gpuGlyphsExtra(pack(color))
    warmExtra.setLen(0)
  warmingAhead = false

proc overlaps(c: Cmd): bool =
  ## (a line whose letters may lie on each other: joined ones -- Arabic's --, marks, outlines, slanted)
  (c.flags and OutlineBits) != 0 or not plainAscii(arena.toOpenArray(c.a, c.a + c.b - 1)) or
    isItalic(faceOf(styleOf(c.flags, c.size)))

proc lineMask(a, n: int; lut: ptr array[256, uint8]; m: var Mask): tuple[x, y: int] =
  ## (0.99.50) The prepared glyphs `a ..< a + n` as one mask into `m`, and where it goes: a see-through
  ## line is laid down once -- letter by letter, where two lie on each other it was darker.
  var x0, y0 = int32.high
  var x1, y1 = int32.low
  for i in a ..< a + n:
    let g = prepGlyphs[i]
    if g.slot <= EmojiSlot: continue
    let k = maskAt(g.slot)
    if k.w <= 0 or k.h <= 0 or k.a.len < k.w * k.h * (if k.lcd: 3 else: 1): continue
    x0 = min(x0, g.x); x1 = max(x1, g.x + int32(k.w))
    y0 = min(y0, g.y); y1 = max(y1, g.y + int32(k.h))
  m.w = 0
  m.h = 0
  if x1 <= x0: return
  m.w = int(x1 - x0)
  m.h = int(y1 - y0)
  m.lcd = false
  m.a.setLen(m.w * m.h)
  zeroMem(addr m.a[0], m.a.len)
  for i in a ..< a + n:
    let g = prepGlyphs[i]
    if g.slot <= EmojiSlot: continue
    let k = maskAt(g.slot)
    if k.w <= 0 or k.h <= 0 or k.a.len < k.w * k.h * (if k.lcd: 3 else: 1): continue
    for y in 0 ..< k.h:
      let row = (int(g.y - y0) + y) * m.w + int(g.x - x0)
      for x in 0 ..< k.w:
        var v = uint32(if k.lcd: k.a[3 * (y * k.w + x) + 1] else: k.a[y * k.w + x])
        if v == 0: continue
        if lut != nil: v = uint32(lut[v])
        let o = uint32(m.a[row + x])
        m.a[row + x] = uint8(v + o - (v * o + 127) div 255)
  (int(x0), int(y0))

var faintLine {.threadvar.}: Mask        # (`lineMask`'s, its room kept)

proc blitVText(c: Cmd) =
  ## Vector text `c`, prepared (`prepVText`), drawn.
  let clip = devClip(c.clip)
  if clip.w <= 0 or clip.h <= 0 or c.mag <= 0: return
  let sp = prepSpans[c.mag - 1]
  var lut = lutFor(c.color, sp.emDev < 20)
  let shows = textShows(c.color)
  var faded {.noinit.}: array[256, uint8]
  if shows != 255:
    # (0.99.50, Naqra's 5: a color that shows a part of itself -- `withAlpha` -- in text too: each
    # pixel's cover that much less)
    for i in 0 .. 255: faded[i] = uint8((uint32(if lut == nil: uint8(i) else: lut[i]) * shows + 127) div 255)
    lut = addr faded
  let st = styleOf(c.flags, c.size)
  let whole = shows != 255 and overlaps(c)
  if whole:
    let at = lineMask(sp.a, sp.n, lutFor(c.color, sp.emDev < 20), faintLine)
    for i in 0 .. 255: faded[i] = uint8((uint32(i) * shows + 127) div 255)
    blendMask(faintLine, at.x, at.y, c.color, clip, addr faded)
  for i in sp.a ..< sp.a + sp.n:
    let g = prepGlyphs[i]
    if g.slot <= EmojiSlot:
      blendEmoji(emojiPics[EmojiSlot - g.slot], int(g.x), int(g.y), shows, clip)
      continue
    if whole: continue
    let m = maskAt(g.slot)
    if m.lcd: blendLcd(m[], int(g.x), int(g.y), c.color, clip, lut)
    else: blendMask(m[], int(g.x), int(g.y), c.color, clip, lut)
  if (st.underline or st.strike) and (c.flags and OutlineBits) == 0:
    let emDev = sp.emDev
    let base = int(sp.base)
    let t = max(1, int(round(emDev / 14)))
    let w = c.r.w * pxScale
    if st.underline:
      rfillShown(c.r.x * pxScale, base + max(1, int(round(emDev * 0.09))), w, t,
                 c.color, clip)
    if st.strike:
      rfillShown(c.r.x * pxScale, base - int(round(emDev * 0.3)), w, t, c.color, clip)

proc rasterVText(c: Cmd) =
  if c.mag > 0: blitVText(c)
  elif inParallel: discard           # (not made ready: not in what is drawn)
  else:
    var cc = c
    prepVText(cc)
    blitVText(cc)

type RoundGeom = object
  ## (a rounded rectangle's shape at the screen's scale: its sides, its corners' radius; a
  ## frame's, the inside's too)
  x0, y0, x1, y1, rad: float32
  frame, smooth, soft, hollow: bool
  blur: float32          ## (a soft one's: how wide its edge fades, device pixels)
  ix0, iy0, ix1, iy1, irad: float32
  side: float32          ## (from each side, how far a row's pixels may be partly covered)

proc roundGeom(c: Cmd): RoundGeom =
  ## (its sides from its points -- mirrored or not, as they are -- its radius and thickness from
  ## the command)
  let s = float32(pxScale)
  var x0, y0 = 1e9'f32
  var x1, y1 = -1e9'f32
  var i = c.a.int
  let e = min(c.a.int + c.b.int, pathArena.len)
  while i + 1 < e:
    let x = pathArena[i]
    if x == x:
      x0 = min(x0, x); x1 = max(x1, x)
      y0 = min(y0, pathArena[i + 1]); y1 = max(y1, pathArena[i + 1])
    i += 2
  result.x0 = round(x0 * s); result.y0 = round(y0 * s)
  result.x1 = round(x1 * s); result.y1 = round(y1 * s)
  result.rad = min(c.size * s, min(result.x1 - result.x0, result.y1 - result.y0) / 2)
  result.side = result.rad
  result.smooth = (c.flags and PathSmooth) != 0
  if (c.flags and PathFrame) != 0:
    let w = float32(c.mag) / 256 * s
    result.frame = true
    result.ix0 = result.x0 + w; result.iy0 = result.y0 + w
    result.ix1 = result.x1 - w; result.iy1 = result.y1 - w
    result.irad = max(0'f32, result.rad - w)
    result.side = max(result.rad, w)
  elif (c.flags and PathSoft) != 0:
    result.soft = true
    result.hollow = (c.flags and PathHollow) != 0
    result.smooth = false
    result.blur = max(1'f32, float32(c.mag) / 256 * s)
    result.side = result.rad + result.blur      # (rows and columns that far in from its sides fade)

proc roundCover(x0, y0, x1, y1, rad: float32; px, py: int; smooth = false): float32 {.inline.} =
  ## (how much of device pixel `px`, `py` a rounded rectangle covers: its corners by the
  ## distance from their circles -- `smooth`: their squircles --, its sides by the part of the
  ## pixel inside them)
  let cx = float32(px) + 0.5
  let cy = float32(py) + 0.5
  if rad > 0:
    let kx = if cx < x0 + rad: x0 + rad elif cx > x1 - rad: x1 - rad else: NaN
    let ky = if cy < y0 + rad: y0 + rad elif cy > y1 - rad: y1 - rad else: NaN
    if kx == kx and ky == ky:
      let dx = cx - kx
      let dy = cy - ky
      if smooth:
        # (|x|^4 + |y|^4 = rad^4: `squircleReach`, the glass material's corner)
        let ax = abs(dx) / rad
        let ay = abs(dy) / rad
        return clamp(rad - rad * sqrt(sqrt(ax * ax * ax * ax + ay * ay * ay * ay)) + 0.5, 0, 1)
      return clamp(rad - sqrt(dx * dx + dy * dy) + 0.5, 0, 1)
  let ox = max(0'f32, min(float32(px + 1), x1) - max(float32(px), x0))
  let oy = max(0'f32, min(float32(py + 1), y1) - max(float32(py), y0))
  min(1'f32, ox) * min(1'f32, oy)

proc softCover(g: RoundGeom; px, py: int): uint8 {.inline.} =
  ## (a soft one's coverage of device pixel `px`, `py`: by its distance from the rounded
  ## rectangle's edge -- out or in --, eased from all of it `blur` / 2 inside to none as far out)
  let cx = float32(px) + 0.5
  let cy = float32(py) + 0.5
  let hx = (g.x1 - g.x0) / 2
  let hy = (g.y1 - g.y0) / 2
  let dx = abs(cx - (g.x0 + hx)) - (hx - g.rad)
  let dy = abs(cy - (g.y0 + hy)) - (hy - g.rad)
  let ox = max(dx, 0'f32)
  let oy = max(dy, 0'f32)
  let d = sqrt(ox * ox + oy * oy) + min(max(dx, dy), 0'f32) - g.rad
  let t = clamp((d + g.blur / 2) / g.blur, 0'f32, 1'f32)
  if t <= 0 and g.hollow: return 0'u8            # (whole there: what covers it is drawn over it)
  uint8((1 - t * t * (3 - 2 * t)) * 255 + 0.5)

proc roundAt(g: RoundGeom; px, py: int): uint8 {.inline.} =
  if g.soft: return softCover(g, px, py)
  var v = roundCover(g.x0, g.y0, g.x1, g.y1, g.rad, px, py, g.smooth)
  if g.frame and v > 0:
    v = max(0'f32, v - roundCover(g.ix0, g.iy0, g.ix1, g.iy1, g.irad, px, py, g.smooth))
  uint8(v * 255 + 0.5)

proc cornerCover(g: RoundGeom; kl, kr, e, c, b, a: float32; x, y: int): uint8 {.inline.} =
  ## (`roundAt` in a corner's row, by the pixel's distance across from the corner's middle: `e`
  ## and `c` how far the outer circle reaches across on this row, out and in by half a pixel;
  ## `b`, `a` the inner one's, a frame's -- clear of them by a pixel, known; else measured)
  let cx = float32(x) + 0.5
  let h = if cx < kl: kl - cx elif cx > kr: cx - kr else: -1'f32
  if h <= 0: g.roundAt(x, y)
  elif e < 0 or h > e + 1: 0'u8
  elif h < c - 1 and (not g.frame or h > b + 1): 255'u8
  elif g.frame and h < a - 1: 0'u8
  else: g.roundAt(x, y)

proc roundRow(g: RoundGeom; y, xa, xb: int; buf: ptr UncheckedArray[uint8]): tuple[a, b: int; mid: uint8] =
  ## (row `y`'s coverage from `xa` to `xb` into `buf` (`buf[0]` is `xa`'s): where the middle --
  ## all one coverage -- starts and ends, and that coverage)
  # (in the rows between the corners only a frame's sides are partly covered, and only as wide
  # as it is thick: a filled one's row is all one)
  let cy = float32(y) + 0.5
  let side = if g.soft: g.side
             elif g.rad > 0 and (cy < g.y0 + g.rad or cy > g.y1 - g.rad): g.side
             elif g.frame: g.ix0 - g.x0
             else: 0'f32
  let ml = max(xa, int(ceil(g.x0 + side)))
  let mr = min(xb, int(floor(g.x1 - side)))
  let corner = g.rad > 0 and not g.soft and (cy < g.y0 + g.rad or cy > g.y1 - g.rad) and
               (not g.frame or g.irad > 0)
  if corner and (g.frame or ml >= mr):
    # (a corner's row of a frame, or of a shape as narrow as its corners: each pixel by its
    # distance across from the corner's middle -- well inside or outside the circles, it is
    # known without measuring; near them measured, the same coverage as `roundAt`'s)
    let ky = if cy < g.y0 + g.rad: g.y0 + g.rad else: g.y1 - g.rad
    let dy2 = (cy - ky) * (cy - ky)
    # (0.99.2: a squircle's -- the glass look's frames -- the same way, by its own reach:
    # |x|^4 + |y|^4 = r^4)
    template reach(r: float32): float32 =
      (if g.smooth: (let q = r * r * r * r - dy2 * dy2; if q > 0: sqrt(sqrt(q)) else: -1'f32)
       else: (let q = r * r - dy2; if q > 0: sqrt(q) else: -1'f32))
    let e = reach(g.rad + 0.5)
    let c = reach(g.rad - 0.5)
    let b = if g.frame: reach(g.irad + 0.5) else: 1e9'f32
    let a = if g.frame: reach(g.irad - 0.5) else: -1'f32
    let kl = g.x0 + g.rad
    let kr = g.x1 - g.rad
    template cover(x: int): uint8 = cornerCover(g, kl, kr, e, c, b, a, x, y)
    if ml >= mr:
      for x in xa ..< xb: buf[x - xa] = cover(x)
      return (xb, xb, 0'u8)
    let mid = g.roundAt(ml, y)
    for x in xa ..< ml: buf[x - xa] = cover(x)
    for x in mr ..< xb: buf[x - xa] = cover(x)
    return (ml, mr, mid)
  if ml >= mr:
    for x in xa ..< xb: buf[x - xa] = g.roundAt(x, y)
    return (xb, xb, 0'u8)
  let mid = g.roundAt(ml, y)
  if g.soft:
    # (0.99.24: a soft one's -- a shadow's -- row in its corners: level with a corner's middle,
    # the row's middle's coverage; out past where it fades, none; only between them measured.
    # The very values of measuring each: `softCover`'s own numbers, a pixel's margin out)
    let hx = (g.x1 - g.x0) / 2
    let hy = (g.y1 - g.y0) / 2
    let dy = abs(cy - (g.y0 + hy)) - (hy - g.rad)
    if dy > 0:
      let q = (g.rad + g.blur / 2) * (g.rad + g.blur / 2) - dy * dy
      let reach = if q > 0: sqrt(q) + 1 else: 1'f32
      template one(x: int) =
        let dx = abs(float32(x) + 0.5 - (g.x0 + hx)) - (hx - g.rad)
        buf[x - xa] = if dx <= 0: mid elif dx > reach: 0'u8 else: softCover(g, x, y)
      for x in xa ..< ml: one(x)
      for x in mr ..< xb: one(x)
      return (ml, mr, mid)
  if g.rad > 0 and not g.frame and not g.soft and side > 0:
    # (a corner's row of a filled one: only the pixels near its circle are partly covered --
    # those well inside it all, those well outside none --, so only they are measured; the
    # same coverage as measuring each, in a few of them. A squircle's (`smooth`) the same, by
    # its own reach: |x|^4 + |y|^4, 0.93)
    let ky = if cy < g.y0 + g.rad: g.y0 + g.rad else: g.y1 - g.rad
    let dy = cy - ky
    var xin, xout: float32
    if g.smooth:
      let dy4 = dy * dy * dy * dy
      let ri = g.rad - 0.5
      let ro = g.rad + 0.5
      let inner = ri * ri * ri * ri - dy4
      let outer = ro * ro * ro * ro - dy4
      xin = if inner > 0 and ri > 0: sqrt(sqrt(inner)) else: -1'f32
      xout = if outer > 0: sqrt(sqrt(outer)) else: 0'f32
    else:
      let inner = (g.rad - 0.5) * (g.rad - 0.5) - dy * dy
      let outer = (g.rad + 0.5) * (g.rad + 0.5) - dy * dy
      xin = if inner > 0: sqrt(inner) else: -1'f32
      xout = if outer > 0: sqrt(outer) else: 0'f32
    # (the left corner: none of it out to `lo`, measured to `hi`, all of it after)
    let kl = g.x0 + g.rad
    let lo = clamp(int(floor(kl - xout - 0.5)) - 1, xa, ml)
    let hi = if xin < 0: ml else: clamp(int(ceil(kl - xin - 0.5)) + 1, lo, ml)
    for x in xa ..< lo: buf[x - xa] = 0
    for x in lo ..< hi: buf[x - xa] = g.roundAt(x, y)
    for x in hi ..< ml: buf[x - xa] = 255
    # (the right corner, the other way round)
    let kr = g.x1 - g.rad
    let rhi = clamp(int(ceil(kr + xout - 0.5)) + 2, mr, xb)
    let rlo = if xin < 0: mr else: clamp(int(floor(kr + xin - 0.5)) - 1, mr, rhi)
    for x in mr ..< rlo: buf[x - xa] = 255
    for x in rlo ..< rhi: buf[x - xa] = g.roundAt(x, y)
    for x in rhi ..< xb: buf[x - xa] = 0
    return (ml, mr, mid)
  for x in xa ..< ml: buf[x - xa] = g.roundAt(x, y)
  for x in mr ..< xb: buf[x - xa] = g.roundAt(x, y)
  (ml, mr, mid)

var roundBuf {.threadvar.}: seq[uint8]

proc roundMaskInto(c: Cmd; clip: Rect; m: var Mask) =
  ## (`pathMaskInto` for a rounded rectangle or its frame: the same coverage the screen's
  ## spans draw)
  let g = roundGeom(c)
  let w = clip.w + 2
  m.w = w
  m.h = clip.h
  m.left = 0
  m.top = 0
  m.a.setLen(w * clip.h)
  if m.a.len == 0: return
  let xa = clip.x - 1
  for j in 0 ..< clip.h:
    let row = cast[ptr UncheckedArray[uint8]](addr m.a[j * w])
    let (a, b, mid) = g.roundRow(clip.y + j, xa, xa + w, row)
    for x in a ..< b: row[x - xa] = mid

proc circleOf*(c: Cmd): tuple[cx, cy, r: float32; r16: int; holeB: uint8] =
  ## (a disc's or a ring's middle in device pixels -- its points' mean, as they are after a
  ## mirrored frame moved them --, its radius as the GPU takes it: in sixteenths of a device
  ## pixel, 16 bits; its hole's as a 255th of that)
  let s = float32(pxScale)
  var sx, sy = 0'f32
  var n = 0
  var i = c.a.int
  while i + 1 < c.a.int + c.b.int and pathArena[i] == pathArena[i]:
    sx += pathArena[i]
    sy += pathArena[i + 1]
    inc n
    i += 2
  result.cx = sx / float32(max(1, n)) * s
  result.cy = sy / float32(max(1, n)) * s
  result.r16 = clamp(int(c.size * s * 16 + 0.5), 1, 65535)
  result.r = float32(result.r16) / 16
  let hole = float32(c.mag) / 256 * s
  result.holeB = uint8(clamp(int(hole / result.r * 255 + 0.5), 0, 255))

proc discsMaskInto(c: Cmd; clip: Rect; m: var Mask) =
  ## (0.99.35: `pathMaskInto` for many discs -- `PathDiscs` --: each one's cover in its own box, as
  ## the GPU's shader works each out; none overlaps another)
  let s = float32(pxScale)
  let w = clip.w + 2
  m.w = w
  m.h = clip.h
  m.left = 0
  m.top = 0
  m.a.setLen(w * clip.h)
  for v in m.a.mitems: v = 0
  # (the radius as the GPU takes it: in sixteenths of a device pixel -- `circleOf`'s)
  let r = float32(clamp(int(c.size * s * 16 + 0.5), 1, 65535)) / 16
  var k = c.a.int
  while k + 9 < c.a.int + c.b.int:
    let cx = (pathArena[k] + pathArena[k + 4]) / 2 * s
    let cy = (pathArena[k + 3] + pathArena[k + 7]) / 2 * s
    let j0 = max(0, int(floor(cy - r)) - 1 - clip.y)
    let j1 = min(clip.h - 1, int(ceil(cy + r)) + 1 - clip.y)
    let i0 = max(0, int(floor(cx - r)) - 1 - (clip.x - 1))
    let i1 = min(w - 1, int(ceil(cx + r)) + 1 - (clip.x - 1))
    for j in j0 .. j1:
      let dy = float32(clip.y + j) + 0.5 - cy
      for i in i0 .. i1:
        let dx = float32(clip.x - 1 + i) + 0.5 - cx
        let a = uint8(clamp(r - sqrt(dx * dx + dy * dy) + 0.5, 0, 1) * 255 + 0.5)
        if a > m.a[j * w + i]: m.a[j * w + i] = a
    k += 10

proc circleMaskInto(c: Cmd; clip: Rect; m: var Mask) =
  ## (`pathMaskInto` for a disc or a ring: each pixel's cover by its middle's distance from the
  ## circle's -- as the GPU's shader works it out, from the same numbers)
  let g = circleOf(c)
  let w = clip.w + 2
  m.w = w
  m.h = clip.h
  m.left = 0
  m.top = 0
  m.a.setLen(w * clip.h)
  let hole = g.r * float32(g.holeB) / 255
  for j in 0 ..< clip.h:
    let dy = float32(clip.y + j) + 0.5 - g.cy
    for i in 0 ..< w:
      let dx = float32(clip.x - 1 + i) + 0.5 - g.cx
      let d = sqrt(dx * dx + dy * dy)
      var a = clamp(g.r - d + 0.5, 0, 1)
      if g.holeB > 0: a *= clamp(d - hole + 0.5, 0, 1)
      m.a[j * w + i] = uint8(a * 255 + 0.5)

proc bandCover(t, h: float32): float32 {.inline.} =
  ## (how much of a pixel whose middle is `t` from a band's middle the band `h` either side of it
  ## covers, across: the shaders' `bandCover`)
  clamp(min(t + 0.5'f32, h) - max(t - 0.5'f32, -h), 0, 1)

proc lineOf*(c: Cmd): tuple[cx, cy, ux, uy, hl, hw: float32] =
  ## (0.99.11: a thick line's middle, its way along, its half length and half width, device
  ## pixels -- from its four corners)
  let s = float32(pxScale)
  let a = c.a.int
  template p(i: int): float32 = pathArena[a + i] * s
  let (x0, y0) = ((p(0) + p(6)) / 2, (p(1) + p(7)) / 2)
  let (x1, y1) = ((p(2) + p(4)) / 2, (p(3) + p(5)) / 2)
  let l = max(1e-6'f32, sqrt((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0)))
  result = ((x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / l, (y1 - y0) / l, l / 2,
            sqrt((p(0) - p(6)) * (p(0) - p(6)) + (p(1) - p(7)) * (p(1) - p(7))) / 2)

proc lineCover(g: tuple[cx, cy, ux, uy, hl, hw: float32]; dx, dy: float32): float32 {.inline.} =
  ## (a thick line's cover of the pixel whose middle is `dx`, `dy` from the line's: the shaders')
  bandCover(dx * g.ux + dy * g.uy, g.hl) * bandCover(dy * g.ux - dx * g.uy, g.hw)

proc arcOf*(c: Cmd): tuple[cx, cy, r, hw, cm, sm, hs: float32; round: bool] =
  ## (0.99.11: an arc's middle, the radius of the line along it, its half width, the way to its
  ## middle point (cos, sin) and its half turn either side of it, its ends round -- device pixels)
  let s = float32(pxScale)
  let a = c.a.int
  template p(i: int): float32 = pathArena[a + i] * s
  let (cx, cy) = (p(0), p(1))
  let (mx, my) = (p(6) - cx, p(7) - cy)
  let r = max(1e-6'f32, sqrt(mx * mx + my * my))
  let (ex, ey) = (p(8) - cx, p(9) - cy)
  let (sx, sy) = (p(2) - cx, p(3) - cy)
  let sl = max(1e-6'f32, sqrt(sx * sx + sy * sy))
  result = (cx, cy, r, sqrt(ex * ex + ey * ey) - r, mx / r, my / r,
            arccos(clamp((sx * mx + sy * my) / (sl * r), -1'f32, 1'f32)), (c.flags and PathHollow) != 0)

proc arcCover(g: tuple[cx, cy, r, hw, cm, sm, hs: float32; round: bool]; ch, sh: float32;
              vx, vy: float32): float32 =
  ## (an arc's cover of the pixel whose middle is `vx`, `vy` from its middle, turned so its middle
  ## point is on the right: the shaders' -- the band along it, its ends round or cut; `ch`, `sh`
  ## its half turn's cosine and sine, worked out once an arc: 0.99.24)
  let len = sqrt(vx * vx + vy * vy)
  let radial = bandCover(len - g.r, g.hw)
  # (0.99.24: off the band none of it -- a round end is in it too, as near its circle: what was
  # worked out for every pixel of its box)
  if g.hs >= 3.1415 or radial <= 0: return radial
  let sg = if vy < 0: -1'f32 else: 1'f32
  if g.round:
    if vx >= len * ch: return radial    # (within its turn: |angle| <= its half turn)
    let ex = g.r * ch - vx
    let ey = sg * g.r * sh - vy
    return clamp(g.hw - sqrt(ex * ex + ey * ey) + 0.5'f32, 0, 1)
  radial * clamp(0.5'f32 + vx * sh - vy * sg * ch, 0, 1)

proc exactMaskInto(c: Cmd; clip: Rect; m: var Mask) =
  ## (`pathMaskInto` for a line or an arc: each pixel's cover by its distance -- the GPU's shader
  ## from the same numbers)
  let w = clip.w + 2
  m.w = w
  m.h = clip.h
  m.left = 0
  m.top = 0
  m.a.setLen(w * clip.h)
  if (c.flags and PathKind) == PathLine:
    let g = lineOf(c)
    for j in 0 ..< clip.h:
      let dy = float32(clip.y + j) + 0.5'f32 - g.cy
      for i in 0 ..< w:
        m.a[j * w + i] = uint8(lineCover(g, float32(clip.x - 1 + i) + 0.5'f32 - g.cx, dy) * 255 + 0.5)
  else:
    let g = arcOf(c)
    let ch = cos(g.hs)
    let sh = sin(g.hs)
    for j in 0 ..< clip.h:
      let dy = float32(clip.y + j) + 0.5'f32 - g.cy
      for i in 0 ..< w:
        let dx = float32(clip.x - 1 + i) + 0.5'f32 - g.cx
        m.a[j * w + i] = uint8(arcCover(g, ch, sh, dx * g.cm + dy * g.sm, dy * g.cm - dx * g.sm) * 255 + 0.5)

proc pathMaskInto(c: Cmd; clip: Rect; r: var Raster; m: var Mask) =
  ## Path command `c`'s coverage in device rectangle `clip` (its left edge
  ## a pixel left of `clip`'s), the color's alpha in it: into `m`, drawn
  ## with `r` (both keep their memory for the next shape).
  if (c.flags and PathKind) == PathLine or (c.flags and PathKind) == PathArc:
    exactMaskInto(c, clip, m)
    let al = c.color shr 24
    if al != 0:
      for v in m.a.mitems: v = uint8(uint32(v) * al div 255)
    return
  if (c.flags and PathKindDiscs) == PathDiscs:
    discsMaskInto(c, clip, m)
    let al = c.color shr 24
    if al != 0:
      for v in m.a.mitems: v = uint8(uint32(v) * al div 255)
    return
  if (c.flags and PathCircle) != 0:
    circleMaskInto(c, clip, m)
    let al = c.color shr 24
    if al != 0:
      for v in m.a.mitems: v = uint8(uint32(v) * al div 255)
    return
  if (c.flags and PathRound) != 0:
    roundMaskInto(c, clip, m)
    let al = c.color shr 24
    if al != 0:
      for v in m.a.mitems: v = uint8(uint32(v) * al div 255)
    return
  let s = float32(pxScale)
  let w = clip.w + 2
  r.reset(w, clip.h)
  let ox = float32(clip.x - 1)
  let oy = float32(clip.y)
  var i = c.a.int
  let e = c.a.int + c.b.int
  var fx, fy, px, py: float32
  var started = false
  while i + 1 < e:
    let x = pathArena[i]
    if x != x:
      if started: r.edge(px, py, fx, fy)
      started = false
    else:
      let dx = x * s - ox
      let dy = pathArena[i+1] * s - oy
      if started: r.edge(px, py, dx, dy)     # (cut at the sides: what is past them, on them)
      else:
        fx = dx
        fy = dy
        started = true
      px = dx
      py = dy
    i += 2
  if started: r.edge(px, py, fx, fy)
  m.w = w
  m.h = clip.h
  m.left = 0
  m.top = 0
  r.coverageInto(m.a)
  let al = c.color shr 24
  if al != 0:
    # see-through: the coverage times the alpha
    for v in m.a.mitems: v = uint8(uint32(v) * al div 255)

proc pathMask(c: Cmd; clip: Rect; coverOnly = false): Mask =
  ## Path command `c`'s coverage in device rectangle `clip` (`pathMaskInto`). `coverOnly`
  ## (0.99.14, the GPU's): without the color's alpha -- the GPU gives it as it draws, so a shape
  ## fading is one mask, not one a frame.
  var r: Raster
  var plain = c
  if coverOnly: plain.color = plain.color and 0xFFFFFF'u32
  pathMaskInto(plain, clip, r, result)

var
  pathRaster {.threadvar.}: Raster
  pathCover {.threadvar.}: Mask
    ## (each drawing thread's, for one shape after another: a chart's
    ## thousands are not each given memory of their own)

proc shadeAt(c: Cmd; y: int): uint32 {.inline.} =
  ## (a shaded shape's color at device row `y`: between its top's and its foot's)
  let s = max(1, pxScale)
  let y0 = c.r.y * s
  let h = max(1, c.r.h * s)
  let t = uint32(clamp(((y - y0) * 2 + 1) * 128 div h, 0, 256))
  mixPx(c.color and 0xFFFFFF'u32, cast[uint32](c.mag) and 0xFFFFFF'u32, t)

proc fadeAt(c: Cmd; y: int): uint32 {.inline.} =
  ## (a fading shape's alpha at device row `y`: between its top's and its foot's)
  let s = max(1, pxScale)
  let y0 = c.r.y * s
  let h = max(1, c.r.h * s)
  let t = uint32(clamp(((y - y0) * 2 + 1) * 128 div h, 0, 256))
  let a0 = uint32(c.flags shr 8)
  let a1 = cast[uint32](c.mag) shr 24
  (a0 * (256 - t) + a1 * t + 128) shr 8

proc blendRow(y, x, n: int; m: ptr UncheckedArray[uint8]; col: uint32) {.inline.} =
  ## (`n` pixels of row `y` from `x` mixed with `col` by the coverages `m`)
  if n <= 0: return
  let col = col or 0xFF000000'u32
  let fp = fbPtr()
  let row = y * fbW
  when kitSimd: blendMaskRow(addr fp[row + x], addr m[0], n, col, nil)
  else:
    for i in 0 ..< n:
      let a = uint32(m[i])
      if a == 0: continue
      if a >= 255: fp[row + x + i] = col
      else: fp[row + x + i] = blend(fp[row + x + i], col, a)

proc rasterRound(c: Cmd; clip: Rect) =
  ## A rounded rectangle or its frame, a row at a time: its middle filled (or, a frame's,
  ## skipped), its ends mixed in by their coverage -- not a coverage worked out for every pixel
  ## of it, as any shape's is.
  let g = roundGeom(c)
  let fade = (c.flags and PathFade) != 0
  var al = c.color shr 24
  let xa = clip.x
  let xb = clip.x + clip.w
  if roundBuf.len < 2 * clip.w: roundBuf.setLen(2 * clip.w)
  let buf = cast[ptr UncheckedArray[uint8]](addr roundBuf[0])
  # (0.99.2: its rows between the corners -- a frame's, its hole's too; a soft one's, a shadow's,
  # those away from its top and foot -- are all the same, each pixel's coverage by how far
  # across it is alone: worked out for the first of them, copied to the others)
  let sameBuf = cast[ptr UncheckedArray[uint8]](addr roundBuf[clip.w])
  var sameRow: tuple[made: bool; a, b: int; mid: uint8]
  var sameReach = -1e9'f32
  let hy = (g.y1 - g.y0) / 2
  if g.soft:
    let hx = (g.x1 - g.x0) / 2
    let ml = max(xa, int(ceil(g.x0 + g.side)))
    let mr = min(xb, int(floor(g.x1 - g.side)))
    template across(x: int): float32 = abs(float32(x) + 0.5 - (g.x0 + hx)) - (hx - g.rad)
    if mr > ml: sameReach = min(across(ml), across(mr - 1))
  for y in clip.y ..< clip.y + clip.h:
    let col = if (c.flags and PathShaded) != 0: c.shadeAt(y) else: c.color and 0xFFFFFF'u32
    if fade:
      # (its alpha at this row: between its top's and its foot's, 0.99)
      let a = c.fadeAt(y)
      if a == 0: continue
      al = if a == 255: 0'u32 else: a
    var a, b: int
    var mid0: uint8
    let cy = float32(y) + 0.5
    let same = if g.soft: abs(cy - (g.y0 + hy)) - (hy - g.rad) <= sameReach
               else: cy >= g.y0 + g.rad and cy <= g.y1 - g.rad and float32(y) >= g.y0 and float32(y + 1) <= g.y1 and
                     (not g.frame or (cy >= g.iy0 + g.irad and cy <= g.iy1 - g.irad and float32(y) >= g.iy0 and
                                      float32(y + 1) <= g.iy1))
    if same:
      if not sameRow.made:
        let (a1, b1, m1) = g.roundRow(y, xa, xb, sameBuf)
        sameRow = (true, a1, b1, m1)
      (a, b, mid0) = (sameRow.a, sameRow.b, sameRow.mid)
      if a > xa: copyMem(buf, sameBuf, a - xa)
      if xb > b: copyMem(addr buf[b - xa], addr sameBuf[b - xa], xb - b)
    else: (a, b, mid0) = g.roundRow(y, xa, xb, buf)
    if al != 0:
      for x in xa ..< a: buf[x - xa] = uint8(uint32(buf[x - xa]) * al div 255)
      for x in b ..< xb: buf[x - xa] = uint8(uint32(buf[x - xa]) * al div 255)
    let mid = if al != 0: uint8(uint32(mid0) * al div 255) else: mid0
    if b <= a:
      blendRow(y, xa, xb - xa, buf, col)
      continue
    blendRow(y, xa, a - xa, buf, col)
    if mid == 255: rfill(a, y, b - a, 1, col, clip)
    elif mid != 0:
      when kitSimd: blendConstRow(addr fbPtr()[y * fbW + a], b - a, col, uint32(mid))
      else:
        for x in a ..< b: buf[x - xa] = mid
        blendRow(y, a, b - a, cast[ptr UncheckedArray[uint8]](addr buf[a - xa]), col)
    blendRow(y, b, xb - b, cast[ptr UncheckedArray[uint8]](addr buf[b - xa]), col)

proc rasterPath(c: Cmd) =
  let clip = intersect(devClip(c.clip), devClip(c.r))
  if clip.w <= 0 or clip.h <= 0: return
  if (c.flags and PathRound) != 0:
    rasterRound(c, clip)
    return
  template draw(m: Mask) =
    if (c.flags and PathShaded) != 0:
      # (shaded: a row at a time, each in its color)
      for y in clip.y ..< clip.y + clip.h:
        blendMask(m, clip.x - 1, clip.y, c.shadeAt(y), rect(clip.x, y, clip.w, 1))
    else: blendMask(m, clip.x - 1, clip.y, c.color and 0xFFFFFF'u32, clip)
  if (clip.w + 2) * clip.h > 1 shl 18:
    # (a big one -- an overlay's -- not kept)
    let m = pathMask(c, clip)
    draw(m)
    return
  pathMaskInto(c, clip, pathRaster, pathCover)
  draw(pathCover)

proc rasterDots(c: Cmd) =
  ## Every other logical pixel of a frame or (bold: `checker`) of the whole rectangle: clipped once, then its
  ## rows written (0.99.57).
  let clip = devClip(c.clip)
  let r = c.r
  let s = pxScale
  let q = if s == 1: intersect(r, clip)
          else: intersect(r, rect(clip.x div s, clip.y div s, clip.w div s + 2, clip.h div s + 2))
  if q.w <= 0 or q.h <= 0: return
  let fp = fbPtr()
  let stride = fbW
  let col = c.color or 0xFF000000'u32
  let cx0 = clip.x
  let cx1 = clip.x + clip.w
  template dots(line, fromX, toX: int) =
    var x = fromX + ((fromX + line) and 1)
    if s == 1:
      let row = cast[ptr UncheckedArray[uint32]](addr fp[line * stride])
      while x < toX:
        row[x] = col
        x += 2
    else:
      for yy in max(line * s, clip.y) ..< min(line * s + s, clip.y + clip.h):
        let row = cast[ptr UncheckedArray[uint32]](addr fp[yy * stride])
        var d = x * s
        while d < toX * s:
          for xx in max(d, cx0) ..< min(d + s, cx1): row[xx] = col
          d += 2 * s
  if c.bold:
    for y in q.y ..< q.y + q.h: dots(y, q.x, q.x + q.w)
    return
  if q.y == r.y: dots(r.y, q.x, q.x + q.w)
  if q.y + q.h == r.y + r.h and r.h > 1: dots(r.y + r.h - 1, q.x, q.x + q.w)
  for y in max(q.y, r.y + 1) ..< min(q.y + q.h, r.y + r.h - 1):
    if q.x == r.x: dots(y, r.x, r.x + 1)
    if q.x + q.w == r.x + r.w: dots(y, r.x + r.w - 1, r.x + r.w)

proc rasterLine(c: Cmd) =
  ## Bresenham, one logical pixel (a `pxScale` square) per step. (0.99.57: only the steps that fall in the clip:
  ## a tile's row of a long line is not walked to from the line's start.)
  let clip = devClip(c.clip)
  let s = pxScale
  let long = abs(c.r.w - c.r.x) >= abs(c.r.h - c.r.y)          # (more across than down)
  let most = int64(if long: abs(c.r.w - c.r.x) else: abs(c.r.h - c.r.y))
  let least = int64(if long: abs(c.r.h - c.r.y) else: abs(c.r.w - c.r.x))
  let sx = if c.r.x < c.r.w: 1 else: -1
  let sy = if c.r.y < c.r.h: 1 else: -1
  # the logical pixels that reach into the clip, counted from the line's start, along it and across it
  template steps(at, dir, lo, size: int): (int64, int64) =
    let a = lo div s
    let b = (lo + size + s - 1) div s
    if dir > 0: (int64(a - at), int64(b - at)) else: (int64(at - b + 1), int64(at - a + 1))
  if clip.w <= 0 or clip.h <= 0: return
  let (ax, bx) = steps(c.r.x, sx, clip.x, clip.w)
  let (ay, by) = steps(c.r.y, sy, clip.y, clip.h)
  let (a, b) = if long: (ax, bx) else: (ay, by)
  let (across0, across1) = if long: (ay, by) else: (ax, bx)
  # (step n is (2 n least + most) div (2 most) across)
  let two = 2 * max(most, 1)
  template firstAt(k: int64): int64 =
    # (the first step that is `k` across)
    if k <= 0: 0'i64
    elif least == 0: most + 1
    else: (two * k - most + 2 * least - 1) div (2 * least)
  let n0 = max(max(a, 0), firstAt(across0))
  let n1 = min(min(b, most + 1), if across1 <= 0: 0'i64 else: firstAt(across1))
  if n0 >= n1: return
  let start = 2 * n0 * least + most
  var k = int(start div two)
  var rest = start mod two
  if s == 1:
    let fp = fbPtr()
    let stride = fbW
    let col = c.color or 0xFF000000'u32
    # (along: a pixel or a row on; across: the other)
    let along = if long: sx else: sy * stride
    let aside = if long: sy * stride else: sx
    var at = (if long: (c.r.y + k * sy) * stride + c.r.x + int(n0) * sx
              else: (c.r.y + int(n0) * sy) * stride + c.r.x + k * sx)
    for n in n0 ..< n1:
      fp[at] = col
      at += along
      rest += 2 * least
      if rest >= two:
        rest -= two
        at += aside
    return
  # (the steps as far across as the one before: one fill)
  var from0 = int(n0)
  for n in int(n0) ..< int(n1):
    rest += 2 * least
    let turns = rest >= two
    if turns or n == int(n1) - 1:
      let m = n - from0 + 1
      if long: rfill((if sx > 0: c.r.x + from0 else: c.r.x - n) * s, (c.r.y + k * sy) * s, m * s, s, c.color, clip)
      else: rfill((c.r.x + k * sx) * s, (if sy > 0: c.r.y + from0 else: c.r.y - n) * s, s, m * s, c.color, clip)
      from0 = n + 1
    if turns:
      rest -= two
      inc k

proc rasterArt(px: ptr UncheckedArray[uint32]; w, h, ox, oy, f: int; clip: Rect) =
  ## A picture's pixels, each `f` x `f` of the screen's, those with no alpha left out: clipped once, then row
  ## by row (0.99.57).
  let x0 = max(ox, clip.x)
  let y0 = max(oy, clip.y)
  let x1 = min(ox + w * f, clip.x + clip.w)
  let y1 = min(oy + h * f, clip.y + clip.h)
  if x0 >= x1 or y0 >= y1: return
  let fp = fbPtr()
  let stride = fbW
  if f == 1:
    for y in y0 ..< y1:
      let src = cast[ptr UncheckedArray[uint32]](addr px[(y - oy) * w + x0 - ox])
      let dst = cast[ptr UncheckedArray[uint32]](addr fp[y * stride + x0])
      for i in 0 ..< x1 - x0:
        let p = src[i]
        dst[i] = if (p shr 24) != 0: p or 0xFF000000'u32 else: dst[i]
    return
  let i0 = (x0 - ox) div f
  let i1 = (x1 - ox + f - 1) div f
  for y in y0 ..< y1:
    let src = cast[ptr UncheckedArray[uint32]](addr px[((y - oy) div f) * w])
    let dst = cast[ptr UncheckedArray[uint32]](addr fp[y * stride])
    for i in i0 ..< i1:
      let p = src[i]
      if (p shr 24) == 0: continue
      for x in max(ox + i * f, x0) ..< min(ox + (i + 1) * f, x1): dst[x] = p or 0xFF000000'u32

proc rasterImage(c: Cmd) =
  let m = max(1, c.mag.int)
  let w = c.b.int
  let h = c.r.h div m
  if w <= 0 or h <= 0: return
  rasterArt(cast[ptr UncheckedArray[uint32]](addr imgArena[c.a.int]), w, h, c.r.x * pxScale, c.r.y * pxScale,
            pxScale * m, devClip(c.clip))

proc prepPixIcon(c: Cmd) =
  ## (before the tiles are drawn on several threads: the magnified art of
  ## the icon made and kept, so the threads only read the cache)
  if c.a < 0 or c.a.int >= pixIcons.len: return
  let boxW = c.r.w * pxScale
  let boxH = c.r.h * pxScale
  let (big, f0, _) = pixArt(c.a.int, if c.r.w > c.r.h * 2: boxH else: min(boxW + 2 * pxScale, boxH))
  let ic0 = if big: addr pixIcons[c.a].big else: addr pixIcons[c.a].small
  if ic0.w <= 0 or ic0.px.len < ic0.w * ic0.h: return
  discard hdArt(ic0, c.a.int, big, f0)

proc rasterPixIcon(c: Cmd) =
  let clip = devClip(c.clip)
  if clip.w <= 0 or clip.h <= 0 or c.a < 0 or c.a.int >= pixIcons.len: return
  let boxW = c.r.w * pxScale
  let boxH = c.r.h * pxScale
  let (big, f0, size) = pixArt(c.a.int, if c.r.w > c.r.h * 2: boxH else: min(boxW + 2 * pxScale, boxH))
  let ic0 = if big: addr pixIcons[c.a].big else: addr pixIcons[c.a].small
  if ic0.w <= 0 or ic0.px.len < ic0.w * ic0.h: return
  let ox = c.r.x * pxScale + (boxW - size) div 2
  let oy = c.r.y * pxScale + (boxH - size) div 2
  let d0 = max(1, f0 div 2)
  let (ic, f) = hdArt(ic0, c.a.int, big, f0)
  let px = cast[ptr UncheckedArray[uint32]](unsafeAddr ic.px[0])
  if c.flags != 0:
    # disabled: the dark pixels embossed (white, then gray one pixel up-left)
    let fp = fbPtr()
    let stride = fbW
    for pass in 0 .. 1:
      let d = if pass == 0: d0 else: 0
      let col = if pass == 0: 0xFFFFFFFF'u32 else: 0xFF808080'u32
      let x0 = max(ox + d, clip.x)
      let x1 = min(ox + d + ic.w * f, clip.x + clip.w)
      for y in max(oy + d, clip.y) ..< min(oy + d + ic.h * f, clip.y + clip.h):
        let src = cast[ptr UncheckedArray[uint32]](addr px[((y - oy - d) div f) * ic.w])
        let dst = cast[ptr UncheckedArray[uint32]](addr fp[y * stride + ox + d])
        template dark(p: uint32): bool =
          (p shr 24) != 0 and ((p shr 16) and 0xFF) * 3 + ((p shr 8) and 0xFF) * 6 + (p and 0xFF) < 1300
        if f == 1:
          for i in x0 - ox - d ..< x1 - ox - d:
            let p = src[i]
            dst[i] = if dark(p): col else: dst[i]
        else:
          for i in x0 - ox - d ..< x1 - ox - d:
            if dark(src[i div f]): dst[i] = col
    return
  rasterArt(px, ic.w, ic.h, ox, oy, f, clip)

var bitmapCols {.threadvar.}: seq[int32]

proc nearestOf(at, n, shown: int): int {.inline.} =
  ## (which of a picture's `n` pixels the screen's `at`th of `shown` is: the one its middle is in, as the graphics card
  ## picks it -- by its corner, a photo at another size moved by a pixel when the other one drew it: 0.99.60)
  (2 * at + 1) * n div (2 * shown)

type TurnedCol = object
  ex: float32           # (how far in from the left and right edges, device pixels)
  i0, i1: int32         # (the picture's two columns it falls between)
  tx: uint32            # (how far to the second, of 256)
var turnedCols {.threadvar.}: seq[TurnedCol]

proc rasterSmaller(c: Cmd; bmp: ptr Bitmap; dr, cl: Rect) =
  ## (a picture drawn smaller than it is, across or down: between its pixels, as the graphics card has it -- each
  ## screen pixel's nearest left a photo's thin lines broken where the processor drew it, and it moved a little when
  ## the other one took over: 0.99.60)
  template b: untyped = bmp[]
  let tinted = (c.flags and BitmapTinted) != 0
  let fp = fbPtr()
  turnedCols.setLen(cl.w)
  template clampI(v, hi: int): int32 = int32(if v < 0: 0 elif v > hi: hi else: v)
  template place(at, n, shown: int): (int, uint32) =
    # (where it falls between the picture's pixels: the first of two, and how far on -- from its place alone)
    let q = int(int64(2 * at + 1) * int64(n) * 128 div int64(shown)) - 128      # (in 256ths of a pixel)
    let i = ashr(q, 8)
    (i, uint32(q - i * 256))
  for i in 0 ..< cl.w:
    let (u, tx) = place(cl.x + i - dr.x, b.w, dr.w)
    turnedCols[i] = TurnedCol(ex: 1, i0: clampI(u, b.w - 1), i1: clampI(u + 1, b.w - 1), tx: tx)
  let plain = b.format == bfArgb32 and not tinted
  let bp = if b.format == bfArgb32: cast[ptr UncheckedArray[uint32]](unsafeAddr b.px[0]) else: nil
  let pk = if b.format != bfArgb32: cast[ptr UncheckedArray[byte]](unsafeAddr b.packed[0]) else: nil
  let tint = c.color and 0xFFFFFF'u32
  let ink = (if tinted: c.color else: b.ink) and 0xFFFFFF'u32
  let al = if tinted: uint32(c.mag) else: 255'u32
  let solid = if b.opaque: 0xFF000000'u32 else: 0'u32
  for y in cl.y ..< cl.y + cl.h:
    let (v, ty) = place(y - dr.y, b.h, dr.h)
    let r0 = int(clampI(v, b.h - 1)) * b.w
    let r1 = int(clampI(v + 1, b.h - 1)) * b.w
    let row = y * fbW + cl.x
    when kitSimd and not defined(retroTiny):      # (2 KB)
      if plain:
        uprightRow(addr fp[row], cl.w, addr bp[r0], addr bp[r1], addr turnedCols[0], ty, int32(ord(b.opaque)), 255)
        continue
    template at(j: int): uint32 =
      # (a pixel of the picture; one loop for its three formats: a loop each weighed 2 KB in the smallest programs)
      if b.format == bfArgb32: bp[j] or solid
      elif b.format == bfRgb565: argbOf565(uint16(pk[2 * j]) or uint16(pk[2 * j + 1]) shl 8)
      else: uint32(pk[j]) shl 24
    for i in 0 ..< cl.w:
      let k = turnedCols[i]
      let (q00, q10, q01, q11) = (at(r0 + int(k.i0)), at(r0 + int(k.i1)), at(r1 + int(k.i0)), at(r1 + int(k.i1)))
      var q = mixFour(q00, q10, q01, q11, k.tx, ty, false)
      var a = mixPx(mixPx(q00, q10, k.tx), mixPx(q01, q11, k.tx), ty) shr 24
      if b.format == bfAlpha8: q = ink
      elif tinted and b.format == bfArgb32:
        q = (((q shr 16) and 255) * (tint shr 16) div 255 shl 16) or
            (((q shr 8) and 255) * ((tint shr 8) and 255) div 255 shl 8) or ((q and 255) * (tint and 255) div 255)
      a = a * al div 255
      if a >= 255: fp[row + i] = 0xFF000000'u32 or q
      elif a != 0: fp[row + i] = blend(fp[row + i], (a shl 24) or (q and 0xFFFFFF'u32), a)

proc rasterBitmap(c: Cmd) =
  let bmp = unsafeAddr frameBitmaps[c.a]      # (no reference counted: any thread)
  template b: untyped = bmp[]
  if not b.pixelsReady: return                # (0.99.11: one the GPU held alone, the GPU gone)
  let s = pxScale
  let dx = c.r.x * s
  let dy = c.r.y * s
  let dw = c.r.w * s
  let dh = c.r.h * s
  let cl = intersect(devClip(c.clip), rect(dx, dy, dw, dh))
  if cl.w <= 0 or cl.h <= 0 or not b.pixelsReady: return
  if b.format in {bfEtc2, bfEtc2Alpha}: return      # (unpacked when drawn: `drawBitmap`)
  let tinted = (c.flags and BitmapTinted) != 0
  if dw < b.w or dh < b.h:
    rasterSmaller(c, bmp, rect(dx, dy, dw, dh), cl)
    return
  if tinted and b.format == bfArgb32:
    # (0.99.40: its colours times the tint, `mag` of it showing -- each screen pixel's nearest)
    let fp = fbPtr()
    let bp = cast[ptr UncheckedArray[uint32]](unsafeAddr b.px[0])
    let tr = (c.color shr 16) and 255
    let tg = (c.color shr 8) and 255
    let tb = c.color and 255
    let al = uint32(c.mag)
    for y in cl.y ..< cl.y + cl.h:
      let src = nearestOf(y - dy, b.h, dh) * b.w
      let row = y * fbW
      for x in cl.x ..< cl.x + cl.w:
        let p = bp[src + nearestOf(x - dx, b.w, dw)]
        let a = (if b.opaque: 255'u32 else: p shr 24) * al div 255
        if a == 0: continue
        let q = (((p shr 16) and 255) * tr div 255 shl 16) or (((p shr 8) and 255) * tg div 255 shl 8) or
                ((p and 255) * tb div 255)
        fp[row + x] = if a == 255: 0xFF000000'u32 or q else: blend(fp[row + x], (a shl 24) or q, a)
    return
  if b.format != bfArgb32:
    # (a packed picture, 0.99: each screen pixel's nearest, unpacked as it is drawn -- bfRgb565
    # copied, bfAlpha8 its ink mixed in by its alpha)
    let fp = fbPtr()
    let pk = cast[ptr UncheckedArray[byte]](unsafeAddr b.packed[0])
    bitmapCols.setLen(cl.w)
    for i in 0 ..< cl.w: bitmapCols[i] = int32(nearestOf(cl.x + i - dx, b.w, dw))
    let ink = (if tinted: c.color else: b.ink) and 0xFFFFFF'u32
    let al = if tinted: uint32(c.mag) else: 255'u32   # (0.99.40: a mask in a colour, faded)
    for y in cl.y ..< cl.y + cl.h:
      let src = nearestOf(y - dy, b.h, dh) * b.w
      let row = y * fbW + cl.x
      if b.format == bfRgb565:
        for i in 0 ..< cl.w:
          let k = 2 * (src + int(bitmapCols[i]))
          fp[row + i] = argbOf565(uint16(pk[k]) or uint16(pk[k + 1]) shl 8)
      else:
        for i in 0 ..< cl.w:
          let a = uint32(pk[src + int(bitmapCols[i])]) * al div 255
          if a == 255: fp[row + i] = 0xFF000000'u32 or ink
          elif a != 0: fp[row + i] = blend(fp[row + i], (a shl 24) or ink, a)
    return
  let fp0 = fbPtr()
  if dw == b.w and dh == b.h and b.opaque:
    # one bitmap pixel to one screen pixel: rows copied (on a clear frame, opaque: a picture
    # said to be may have its alpha bytes unset)
    for y in cl.y ..< cl.y + cl.h:
      if transparentFrame:
        let sp = cast[ptr UncheckedArray[uint32]](unsafeAddr b.px[(y - dy) * b.w + (cl.x - dx)])
        for i in 0 ..< cl.w: fp0[y * fbW + cl.x + i] = sp[i] or 0xFF000000'u32
      else:
        copyMem(addr fp0[y * fbW + cl.x], unsafeAddr b.px[(y - dy) * b.w + (cl.x - dx)], cl.w * 4)
    return
  let fp = fbPtr()
  let bp = cast[ptr UncheckedArray[uint32]](unsafeAddr b.px[0])
  when kitSimd:
    if dw == b.w and dh == b.h:
      # (one to one, with alpha: each row mixed in)
      for y in cl.y ..< cl.y + cl.h:
        overRow(addr fp[y * fbW + cl.x], addr bp[(y - dy) * b.w + (cl.x - dx)], cl.w)
      return
    if b.opaque and dw == 2 * b.w and dh == 2 * b.h and ((cl.x - dx) and 1) == 0 and (cl.w and 1) == 0:
      # (an opaque picture at twice its size, the screen's scale: each row widened once, then
      # copied to the rows below it that show the same row)
      var y = cl.y
      while y < cl.y + cl.h:
        let sy = (y - dy) * b.h div dh
        let row = addr fp[y * fbW + cl.x]
        widenRow(row, addr bp[sy * b.w + (cl.x - dx) div 2], cl.w div 2, 2)
        var y2 = y + 1
        while y2 < cl.y + cl.h and (y2 - dy) * b.h div dh == sy:
          copyMem(addr fp[y2 * fbW + cl.x], row, cl.w * 4)
          inc y2
        y = y2
      return
  # the source column of each screen column, worked out once (in the
  # drawing thread's own table)
  bitmapCols.setLen(cl.w)
  template xs: untyped = bitmapCols
  for i in 0 ..< cl.w: xs[i] = int32(nearestOf(cl.x + i - dx, b.w, dw))
  for y in cl.y ..< cl.y + cl.h:
    let src = nearestOf(y - dy, b.h, dh) * b.w
    let row = y * fbW + cl.x
    var i = 0
    while i < cl.w:
      when kitSimd:
        # (the opaque pixels gathered four at a time, up to one with alpha, 0.97)
        i += gatherOpaque(addr fp[row + i], addr bp[src], addr xs[i], cl.w - i)
        if i >= cl.w: break
      let p = bp[src + int(xs[i])]
      let a = p shr 24
      if a == 255: fp[row + i] = p
      elif a != 0: fp[row + i] = blend(fp[row + i], p, a)
      inc i

proc rasterAnts(c: Cmd) =
  ## Dotted runs: black and white in fours, along x + y, moved by the phase.
  let clip = devClip(c.clip)
  if clip.w <= 0 or clip.h <= 0: return
  let ox = int(cast[int32](imgArena[c.a]))
  let oy = int(cast[int32](imgArena[c.a + 1]))
  let ph = int(c.mag)
  let fp = fbPtr()
  var i = c.a.int + 2
  let e = c.a.int + 2 + c.b.int
  while i + 3 < e:
    let x0 = int(cast[int32](imgArena[i]))
    let y0 = int(cast[int32](imgArena[i + 1]))
    let x1 = int(cast[int32](imgArena[i + 2]))
    let y1 = int(cast[int32](imgArena[i + 3]))
    for y in max(y0, clip.y - oy) ..< min(y1, clip.y + clip.h - oy):
      let row = (oy + y) * fbW + ox
      for x in max(x0, clip.x - ox) ..< min(x1, clip.x + clip.w - ox):
        fp[row + x] = if ((x + y + ph) and 7) < 4: 0xFF000000'u32 else: 0xFFFFFFFF'u32
    i += 4

proc rasterChecker(c: Cmd) =
  let clip = intersect(devClip(c.clip), rect(int(cast[int32](imgArena[c.a])), int(cast[int32](imgArena[c.a + 1])),
    int(cast[int32](imgArena[c.a + 2])) - int(cast[int32](imgArena[c.a])),
    int(cast[int32](imgArena[c.a + 3])) - int(cast[int32](imgArena[c.a + 1]))))
  if clip.w <= 0 or clip.h <= 0: return
  let ox = int(cast[int32](imgArena[c.a + 4]))
  let oy = int(cast[int32](imgArena[c.a + 5]))
  let cell = max(1, c.mag.int)
  let c0 = imgArena[c.a + 6] or 0xFF000000'u32
  let c1 = imgArena[c.a + 7] or 0xFF000000'u32
  let fp = fbPtr()
  for y in clip.y ..< clip.y + clip.h:
    let ry = floorDiv(y - oy, cell)
    let row = y * fbW
    for x in clip.x ..< clip.x + clip.w:
      fp[row + x] = if ((floorDiv(x - ox, cell) + ry) and 1) == 0: c0 else: c1

proc drawOneSysText(c: Cmd; d: Rect) =
  let u = unitPx
  let bgp = fbMem[clamp((c.r.y * pxScale) * fbW + c.r.x * pxScale, 0, fbW * fbH - 1)]
  let bg = color(uint8(bgp shr 16), uint8(bgp shr 8), uint8(bgp))
  let fg = color(uint8(c.color shr 16), uint8(c.color shr 8), uint8(c.color))
  saveState()
  setClipRect(rect(d.x div u, d.y div u, d.w div u, d.h div u))
  discard drawText(sysFontFor(sysSize(zoom, c.size), c.flags), c.r.x * zoom, c.r.y * zoom,
                   arena[c.a ..< c.a + c.b], fg, bg)
  restoreState()

proc drawSysTexts(runs: seq[Rect]) =
  ## Texts the platform draws (scripts the built-in fonts lack), over the
  ## parts just sent.
  for l in 0 ..< MaxLayers:
    for c in layers[l]:
      if c.kind != ckSysText: continue
      for r in runs:
        bandClip = r
        let d = devClip(c.clip)
        bandClip = rect(0, 0, fbW, fbH)
        if d.w > 0 and d.h > 0: drawOneSysText(c, d)

proc fallbackBlit(y0, y1: int) =
  ## For a surface that takes no pixels: the changed rows as runs of fills.
  for y in y0 ..< y1:
    var x = 0
    while x < fbW:
      let p = fbMem[y * fbW + x]
      var e = x + 1
      while e < fbW and fbMem[y * fbW + e] == p: inc e
      fillRect(rect(x, y, e - x, 1),
               color(uint8(p shr 16), uint8(p shr 8), uint8(p)))
      x = e

const BandH = 32
  ## The framebuffer is cut in tiles of `TileW` x `BandH` device pixels:
  ## only the tiles whose drawing commands changed are drawn again and sent
  ## to the screen.
const retroTileW {.intdefine.} = 64
const TileW = retroTileW
  ## (64: a lit button, a caret, a value that changed is drawn and sent as a
  ## few small tiles; `-d:retroTileW=128` or 256 for wider ones, to measure)

const ParallelMinPx = 96 * 1024
  ## Device pixels to draw again before the tiles are shared out among the
  ## cores: under it (a caret, a button lit up, a few rows) they are drawn
  ## on this thread -- waking the others costs more than drawing them.

var
  tileHash, shownTiles, tileSalt: seq[uint64]
  tilesX, tilesY: int
  scratch: seq[uint32]            ## a part of the framebuffer, rows together, for sending
  frameRuns: seq[Rect]            ## (the frame's tiles to draw, in runs: kept, as the rest
  bandItems: seq[Rect]            ## below, from frame to frame -- a frame takes no memory)
  bandSys: seq[bool]
  phaseKeys: seq[uint32]          ## (the blurs and masks in the tiles drawn, in order)
  cmdDev: array[MaxLayers, seq[Rect]]
    ## each command's device box on the screen, worked out once a frame
    ## (`tileRuns`) for all that looks where commands are

proc tinted(q, t: uint32): uint32 {.inline.} =
  ## (a pixel's colors times a tint's, its alpha kept)
  let r = ((q shr 16) and 255) * ((t shr 16) and 255) div 255
  let g = ((q shr 8) and 255) * ((t shr 8) and 255) div 255
  let b = (q and 255) * (t and 255) div 255
  (q and 0xFF000000'u32) or (r shl 16) or (g shl 8) or b

static: doAssert sizeof(TurnedCol) == 16     # (simdkit.h's ruk_tcol: `uprightRow` reads them)

proc rasterMesh(c: Cmd) {.nimcall.} =
  ## (0.99.31: a picture over a mesh -- `drawBitmapMesh` --: each cell two triangles, each pixel
  ## whose middle is in one -- on an edge, the triangle the edge is the top or the left of, as a
  ## GPU has it -- taken from the picture where it falls, between its four nearest or the
  ## nearest, times the corners' tints mixed. Only in the band: the bands are drawn at once)
  let bmp = unsafeAddr frameBitmaps[c.b]
  template b: untyped = bmp[]
  let d = intersect(devClip(c.r), devClip(c.clip))
  if d.w <= 0 or d.h <= 0 or b.w <= 0 or b.h <= 0 or b.px.len < b.w * b.h: return
  let cols = int(imgArena[c.a])
  let rows = int(imgArena[c.a + 1])
  let p = fbPtr()
  let bp = cast[ptr UncheckedArray[uint32]](unsafeAddr b.px[0])
  let al = float32(c.mag) / 255
  let nearest = (c.flags and 1) != 0
  let base = c.a.int + 2
  template f(k, j: int): float32 = cast[float32](imgArena[base + k * 5 + j])
  template tintOf(k: int): uint32 = imgArena[base + k * 5 + 4]
  template owns(dx, dy: float32): bool = dy < 0 or (dy == 0 and dx > 0)   # (top or left)
  template tri(k0, k1, k2: int) =
    block triangle:
      var ka = k0
      var kb = k1
      var kc = k2
      let area = (f(kb, 0) - f(ka, 0)) * (f(kc, 1) - f(ka, 1)) - (f(kb, 1) - f(ka, 1)) * (f(kc, 0) - f(ka, 0))
      if abs(area) < 1e-6 or area != area: break triangle
      if area < 0: swap(kb, kc)
      let ax = f(ka, 0)
      let ay = f(ka, 1)
      let bx = f(kb, 0)
      let by = f(kb, 1)
      let cx = f(kc, 0)
      let cy = f(kc, 1)
      let inv = 1 / abs(area)
      let x0 = max(d.x, int(floor(min(ax, min(bx, cx)))))
      let x1 = min(d.x + d.w - 1, int(ceil(max(ax, max(bx, cx)))))
      let y0 = max(d.y, int(floor(min(ay, min(by, cy)))))
      let y1 = min(d.y + d.h - 1, int(ceil(max(ay, max(by, cy)))))
      if x0 > x1 or y0 > y1: break triangle
      let ta = tintOf(ka)
      let tb = tintOf(kb)
      let tc = tintOf(kc)
      let plain = ta == 0xFFFFFFFF'u32 and tb == ta and tc == ta
      template ch(t: uint32; sh: int): float32 = float32((t shr sh) and 255)
      template side(px, py, ux, uy, vx, vy: float32): float32 = (vx - ux) * (py - uy) - (vy - uy) * (px - ux)
      let oa = owns(cx - bx, cy - by)        # (the edge across from each corner)
      let ob = owns(ax - cx, ay - cy)
      let oc = owns(bx - ax, by - ay)
      for y in y0 .. y1:
        let py = float32(y) + 0.5'f32
        let row = y * fbW
        for x in x0 .. x1:
          let px = float32(x) + 0.5'f32
          let wa = side(px, py, bx, by, cx, cy)
          let wb = side(px, py, cx, cy, ax, ay)
          let wc = side(px, py, ax, ay, bx, by)
          if wa < 0 or wb < 0 or wc < 0: continue
          if (wa == 0 and not oa) or (wb == 0 and not ob) or (wc == 0 and not oc): continue
          let la = wa * inv
          let lb = wb * inv
          let lc = wc * inv
          let u = la * f(ka, 2) + lb * f(kb, 2) + lc * f(kc, 2)
          let v = la * f(ka, 3) + lb * f(kb, 3) + lc * f(kc, 3)
          if u < 0 or v < 0 or u > float32(b.w) or v > float32(b.h): continue   # (past its edge: none)
          var col: uint32
          var a = 255'f32
          if nearest:
            col = bp[clamp(int(floor(v)), 0, b.h - 1) * b.w + clamp(int(floor(u)), 0, b.w - 1)]
            if not b.opaque: a = float32(col shr 24)
          else:
            let su = u - 0.5
            let sv = v - 0.5
            let fu = floor(su)
            let fv = floor(sv)
            let i0 = clamp(int(fu), 0, b.w - 1)
            let i1 = clamp(int(fu) + 1, 0, b.w - 1)
            let j0 = clamp(int(fv), 0, b.h - 1) * b.w
            let j1 = clamp(int(fv) + 1, 0, b.h - 1) * b.w
            let tx = uint32(clamp(int((su - fu) * 256), 0, 256))
            let ty = uint32(clamp(int((sv - fv) * 256), 0, 256))
            let (q00, q10, q01, q11) = (bp[j0 + i0], bp[j0 + i1], bp[j1 + i0], bp[j1 + i1])
            col = mixFour(q00, q10, q01, q11, tx, ty, b.opaque)
            if not b.opaque: a = float32(mixPx(mixPx(q00, q10, tx), mixPx(q01, q11, tx), ty) shr 24)
          if not plain:
            let tr = la * ch(ta, 16) + lb * ch(tb, 16) + lc * ch(tc, 16)
            let tg = la * ch(ta, 8) + lb * ch(tb, 8) + lc * ch(tc, 8)
            let tbl = la * ch(ta, 0) + lb * ch(tb, 0) + lc * ch(tc, 0)
            let tal = la * ch(ta, 24) + lb * ch(tb, 24) + lc * ch(tc, 24)
            col = tinted(col, (uint32(clamp(int(tr + 0.5), 0, 255)) shl 16) or
                              (uint32(clamp(int(tg + 0.5), 0, 255)) shl 8) or uint32(clamp(int(tbl + 0.5), 0, 255)))
            a = a * tal / 255
          let ai = uint32(clamp(int(a * al + 0.5), 0, 255))
          if ai == 0: continue
          p[row + x] = if ai >= 255: col or 0xFF000000'u32 else: blend(p[row + x], col, ai)
  for r in 0 ..< rows:
    for q in 0 ..< cols:
      let k00 = r * (cols + 1) + q
      let k01 = k00 + cols + 1
      tri(k00, k00 + 1, k01 + 1)
      tri(k00, k01 + 1, k01)

proc rasterTurned(c: Cmd) {.nimcall.} =
  ## (a turned picture: each pixel of its box taken from the picture where it falls, between
  ## its four nearest -- or the nearest, not smooth --, its edges soft. Each row only where the
  ## picture is, stepped along it: 0.87. A part of it -- a sprite of a sheet --, mirrored,
  ## tinted; not turned and the nearest, or one to one at a whole pixel: rows of it, 0.97)
  # (no reference counted: the bands are drawn on several threads at once, and a count changed
  # by two of them at the same time can be lost -- the picture let go of while still shown: 0.88)
  let bmp = unsafeAddr frameBitmaps[c.b]
  template b: untyped = bmp[]
  let t = turnedOf(c)
  let d = intersect(devClip(c.r), devClip(c.clip))
  if d.w <= 0 or d.h <= 0 or t.w <= 0 or t.h <= 0 or t.sw <= 0 or t.sh <= 0 or
     t.sx + t.sw > b.w or t.sy + t.sh > b.h: return
  let p = fbPtr()
  let kx = t.w / float32(t.sw)           # (device pixels per picture pixel)
  let ky = t.h / float32(t.sh)
  let al = uint32(c.mag)
  let nearest = (c.flags and 1) != 0
  let flipX = (c.flags and 2) != 0
  let flipY = (c.flags and 4) != 0
  let tint = t.tint
  let plain = tint == 0xFFFFFFFF'u32
  if t.si == 0 and t.co == 1:
    let left = t.cx - t.w / 2
    let top = t.cy - t.h / 2
    template iround(v: float32): int = (if v >= 0: int(v + 0.5) else: -int(0.5 - v))
    if nearest or (kx == 1 and ky == 1 and float32(iround(left)) == left and
                   float32(iround(top)) == top):
      # (straight: each row of the box from one row of the part, each pixel its nearest)
      let L = iround(left)
      let T = iround(top)
      let dw = max(1, iround(t.w))
      let dh = max(1, iround(t.h))
      let r = intersect(rect(L, T, dw, dh), d)
      if r.w <= 0 or r.h <= 0: return
      let bp = cast[ptr UncheckedArray[uint32]](unsafeAddr b.px[0])
      if dw == t.sw and dh == t.sh and not flipX and not flipY and plain and al == 255:
        # (one to one: rows of it mixed in, or copied when it is opaque)
        var src = (t.sy + r.y - T) * b.w + t.sx + r.x - L
        var row = r.y * fbW + r.x
        for y in 0 ..< r.h:
          if b.opaque:                  # (its alpha bytes may be unset: made whole)
            for x in 0 ..< r.w: p[row + x] = bp[src + x] or 0xFF000000'u32
          else:
            when kitSimd: overRow(addr p[row], addr bp[src], r.w)
            else:
              for x in 0 ..< r.w:
                let q = bp[src + x]
                let a = q shr 24
                if a == 255: p[row + x] = q
                elif a != 0: p[row + x] = blend(p[row + x], q, a)
          src += b.w
          row += fbW
        return
      for y in r.y ..< r.y + r.h:
        var j = nearestOf(y - T, t.sh, dh)
        if flipY: j = t.sh - 1 - j
        let src = (t.sy + j) * b.w + t.sx
        let row = y * fbW
        for x in r.x ..< r.x + r.w:
          var i = nearestOf(x - L, t.sw, dw)
          if flipX: i = t.sw - 1 - i
          var q = bp[src + i]
          var a = if b.opaque: 255'u32 else: q shr 24
          if a == 0: continue
          if not plain: q = tinted(q, tint)
          if al < 255: a = a * al div 255
          p[row + x] = if a >= 255: q or 0xFF000000'u32 else: blend(p[row + x], q, a)
      return
  let hw = t.w / 2 + 0.5
  let hh = t.h / 2 + 0.5
  template clampI(v, lo, hi: int): int = (if v < lo: lo elif v > hi: hi else: v)
  # (upright and smooth -- a picture at another size --: each column's place in the picture is
  # the same in every row, worked out once, the very same values: 0.98)
  let upright = t.si == 0 and t.co == 1 and not nearest
  var colsX0 = 0
  var colsX1 = -1
  var colIn0, colIn1 = 0
  let bp = cast[ptr UncheckedArray[uint32]](unsafeAddr b.px[0])
  for y in d.y ..< d.y + d.h:
    let fy = float32(y) + 0.5 - t.cy
    # (the row's span inside the picture: |lx| <= hw and |ly| <= hh, both straight in x)
    var lo = float32(d.x) + 0.5 - t.cx
    var hi = float32(d.x + d.w - 1) + 0.5 - t.cx
    template within(k, c0, lim: float32) =
      # k * fx + c0 in -lim .. lim
      if abs(k) < 1e-6:
        if abs(c0) > lim: lo = 1; hi = 0
      else:
        let e1 = (-lim - c0) / k
        let e2 = (lim - c0) / k
        lo = max(lo, min(e1, e2))
        hi = min(hi, max(e1, e2))
    within(t.co, fy * t.si, hw)
    within(-t.si, fy * t.co, hh)
    if lo > hi: continue
    let x0 = max(d.x, int(floor(lo + t.cx - 0.5)))
    let x1 = min(d.x + d.w - 1, int(ceil(hi + t.cx - 0.5)))
    var fx = float32(x0) + 0.5 - t.cx
    var lx = fx * t.co + fy * t.si
    var ly = -fx * t.si + fy * t.co
    let row = y * fbW
    if upright:
      if x0 != colsX0 or x1 != colsX1:
        turnedCols.setLen(x1 - x0 + 1)
        for x in x0 .. x1:
          let cx = float32(x) + 0.5 - t.cx       # (0.99.60: by the pixel, not added up from where the part drawn begins)
          var u = (cx + t.w / 2) / kx - 0.5
          if flipX: u = float32(t.sw - 1) - u
          let fu = floor(u)
          # (0.99.60: the pixel after it by where it is, not by where it was brought in to: the first half of a pixel
          # showed the second one of the picture)
          turnedCols[x - x0] = TurnedCol(ex: t.w / 2 - abs(cx), i0: int32(t.sx + clampI(int(fu), 0, t.sw - 1)),
                                         i1: int32(t.sx + clampI(int(fu) + 1, 0, t.sw - 1)),
                                         tx: uint32(clampI(int((u - fu) * 256), 0, 256)))
        colsX0 = x0
        colsX1 = x1
        # (0.99.24: the columns no edge of it is in, from the first to the last)
        colIn0 = 0
        while colIn0 < turnedCols.len and not (turnedCols[colIn0].ex >= 0.5): inc colIn0
        colIn1 = turnedCols.len - 1
        while colIn1 >= colIn0 and not (turnedCols[colIn1].ex >= 0.5): dec colIn1
      let ey = t.h / 2 - abs(ly)
      if not (ey > -0.5): continue
      var v = (ly + t.h / 2) / ky - 0.5
      if flipY: v = float32(t.sh - 1) - v
      let fv = floor(v)
      let j0 = t.sy + clampI(int(fv), 0, t.sh - 1)
      let j1 = t.sy + clampI(int(fv) + 1, 0, t.sh - 1)
      let ty = uint32(clampI(int((v - fv) * 256), 0, 256))
      let r0 = j0 * b.w
      let r1 = j1 * b.w
      template one(x: int) =
        block pixel:
          let cc = turnedCols[x - x0]
          if not (cc.ex > -0.5): break pixel
          let tx = cc.tx
          let q00 = bp[r0 + cc.i0]
          let q10 = bp[r0 + cc.i1]
          let q01 = bp[r1 + cc.i0]
          let q11 = bp[r1 + cc.i1]
          var a: uint32
          if b.opaque: a = 255
          else:
            if ((q00 or q10 or q01 or q11) shr 24) == 0: break pixel
            let a0 = (q00 shr 24) * (256 - tx) + (q10 shr 24) * tx
            let a1 = (q01 shr 24) * (256 - tx) + (q11 shr 24) * tx
            a = (a0 * (256 - ty) + a1 * ty) shr 16
          var col = mixFour(q00, q10, q01, q11, tx, ty, b.opaque)
          if not plain: col = tinted(col, tint)
          if cc.ex < 0.5 or ey < 0.5:
            let edge = min(clamp(cc.ex + 0.5, 0, 1), clamp(ey + 0.5, 0, 1))
            a = uint32(float32(a * al div 255) * edge)
          elif al < 255: a = a * al div 255
          if a > 0:
            let i = row + x
            p[i] = if a >= 255: col or 0xFF000000'u32 else: blend(p[i], col, a)
      # (0.99.24: the columns where no edge is, in a row where none is, four at a time --
      # `uprightRow`, the very values of `one`)
      var xa = x1 + 1
      var xb = x1
      when kitSimd:
        if plain and ey >= 0.5 and colIn1 - colIn0 >= 7:
          xa = x0 + colIn0
          xb = x0 + colIn1
      if xa <= xb:
        for x in x0 ..< xa: one(x)
        uprightRow(addr p[row + xa], xb - xa + 1, addr bp[r0], addr bp[r1], addr turnedCols[colIn0], ty,
                   int32(ord(b.opaque)), al)
        for x in xb + 1 .. x1: one(x)
      else:
        for x in x0 .. x1: one(x)
      continue
    # (0.99.21: its place in the picture stepped along the row in fixed point, 16 bits of a
    # pixel's fraction -- not worked out with two divisions, two floors and four conversions at
    # each pixel: the turned sprites' scene a third quicker)
    # (0.99.60: from its middle's column, whatever part of it is drawn: added up from where a tile begins, a picture
    # drawn again in part had a column or a row of its pixels one of the screen's beside where it was)
    let xm = int(floor(t.cx))
    let fm = float32(xm) + 0.5 - t.cx
    let lxm = fm * t.co + fy * t.si
    let lym = -fm * t.si + fy * t.co
    template atX(x: int) =
      lx = lxm + float32(x - xm) * t.co
      ly = lym - float32(x - xm) * t.si
    var u0 = (lxm + t.w / 2) / kx - 0.5
    var v0 = (lym + t.h / 2) / ky - 0.5
    var du = t.co / kx
    var dv = -t.si / ky
    if flipX:
      u0 = float32(t.sw - 1) - u0
      du = -du
    if flipY:
      v0 = float32(t.sh - 1) - v0
      dv = -dv
    var uq = int(floor(float(u0) * 65536))
    var vq = int(floor(float(v0) * 65536))
    let duq = int(round(float(du) * 65536))
    let dvq = int(round(float(dv) * 65536))
    uq += (x0 - xm) * duq
    vq += (x0 - xm) * dvq
    atX(x0)
    # (0.99.24: where no edge of it is -- its pixels this far in --, smooth and untinted, the row
    # four at a time: `turnedRow`, the very values of this loop; its numbers kept as this loop
    # steps them, after)
    let fast = kitSimd and not nearest and plain and abs(uq) < (1 shl 30) and abs(vq) < (1 shl 30) and
               abs(duq) < (1 shl 20) and abs(dvq) < (1 shl 20)
    let inX = t.w / 2 - 0.51
    let inY = t.h / 2 - 0.51
    var x = x0
    while x <= x1:
      when kitSimd:
        if fast and abs(lx) <= inX and abs(ly) <= inY:
          var k = float32(x1 - x)
          if t.co > 1e-6: k = min(k, (inX - lx) / t.co)
          elif t.co < -1e-6: k = min(k, (-inX - lx) / t.co)
          if t.si > 1e-6: k = min(k, (ly + inY) / t.si)
          elif t.si < -1e-6: k = min(k, (ly - inY) / t.si)
          let m = int(k) + 1
          if m >= 8 and abs(uq + m * duq) < (1 shl 30) and abs(vq + m * dvq) < (1 shl 30):
            turnedRow(addr p[row + x], m, bp[0].addr, b.w, int32(t.sx), int32(t.sy), int32(t.sw),
                      int32(t.sh), int32(uq), int32(vq), int32(duq), int32(dvq), int32(ord(b.opaque)), al)
            uq += m * duq
            vq += m * dvq
            x += m
            atX(x)
            continue
      let ex = t.w / 2 - abs(lx)           # (how far in from its edges, device pixels)
      let ey = t.h / 2 - abs(ly)
      if ex > -0.5 and ey > -0.5:
        var col: uint32
        var a: uint32
        if nearest:
          let q = bp[(t.sy + clampI(ashr(vq + 32768, 16), 0, t.sh - 1)) * b.w + t.sx +
                     clampI(ashr(uq + 32768, 16), 0, t.sw - 1)]
          col = q
          a = if b.opaque: 255'u32 else: q shr 24
        else:
          let i0 = t.sx + clampI(ashr(uq, 16), 0, t.sw - 1)
          let j0 = t.sy + clampI(ashr(vq, 16), 0, t.sh - 1)
          let i1 = t.sx + clampI(ashr(uq, 16) + 1, 0, t.sw - 1)
          let j1 = t.sy + clampI(ashr(vq, 16) + 1, 0, t.sh - 1)
          let tx = uint32(ashr(uq, 8) and 255)
          let ty = uint32(ashr(vq, 8) and 255)
          let q00 = bp[j0 * b.w + i0]
          let q10 = bp[j0 * b.w + i1]
          let q01 = bp[j1 * b.w + i0]
          let q11 = bp[j1 * b.w + i1]
          if b.opaque: a = 255
          else:
            if ((q00 or q10 or q01 or q11) shr 24) == 0:
              uq += duq
              vq += dvq
              inc x
              atX(x)
              continue                       # (all four clear: nothing here)
            let a0 = (q00 shr 24) * (256 - tx) + (q10 shr 24) * tx
            let a1 = (q01 shr 24) * (256 - tx) + (q11 shr 24) * tx
            a = (a0 * (256 - ty) + a1 * ty) shr 16
          col = mixFour(q00, q10, q01, q11, tx, ty, b.opaque)
        if not plain: col = tinted(col, tint)
        if ex < 0.5 or ey < 0.5:
          let edge = min(clamp(ex + 0.5, 0, 1), clamp(ey + 0.5, 0, 1))
          a = uint32(float32(a * al div 255) * edge)
        elif al < 255: a = a * al div 255
        if a > 0:
          let i = row + x
          p[i] = if a >= 255: col or 0xFF000000'u32 else: blend(p[i], col, a)
      uq += duq
      vq += dvq
      inc x
      atX(x)

proc cmdBox(c: Cmd): Rect =
  ## The logical rectangle command `c` can touch.
  case c.kind
  of ckFill, ckHole: c.r
  of ckPixIcon:
    intersect(rect(c.r.x - 2, c.r.y - c.r.h div 2, c.r.w + 4, c.r.h * 2), c.clip)
  of ckVText, ckSysText:
    let m = c.r.h div 2 + 2 + int((c.flags and OutlineBits) shr OutlineShift)
    intersect(rect(c.r.x - m, c.r.y - m, c.r.w + 2 * m, c.r.h + 2 * m), c.clip)
  of ckLine:
    intersect(rect(min(c.r.x, c.r.w), min(c.r.y, c.r.h), abs(c.r.w - c.r.x) + 1,
                   abs(c.r.h - c.r.y) + 1), c.clip)
  else: intersect(c.r, c.clip)


const CmdKindNames: array[CmdKind, string] = ["fill", "dots", "image", "system text", "line",
  "bitmap", "text", "path", "pixel icon", "ants", "texture", "checker", "turned", "blur", "mask kept",
  "mask cut", "hole", "material", "mesh"]
  ## (0.99.35: what `flatMiss` says)

var flatMiss*: tuple[what: string; box: Rect; color: uint32]
  ## (0.99.35) What made the last `flatUnder` false: a command's kind ("fill": one of another
  ## colour), where it is, its colour -- kept, no text made: the emulator's A2 said "more than one
  ## flat color under the view" and not what.

proc inRound(x, y: int; b: Rect; rad: float): bool {.inline.} =
  ## (the point in the box `b` whose corners are rounded `rad`)
  if x < b.x or y < b.y or x > b.x + b.w or y > b.y + b.h: return false
  let dx = max(0.0, max(float(b.x) + rad - float(x), float(x) - (float(b.x + b.w) - rad)))
  let dy = max(0.0, max(float(b.y) + rad - float(y), float(y) - (float(b.y + b.h) - rad)))
  dx * dx + dy * dy <= rad * rad

proc roundHolds(cmd: Cmd; r: Rect; inset = 0.0): bool =
  ## (all of `r` inside the rounded rectangle `cmd` draws, `inset` in from its edge)
  if not (cmd.clip.x <= r.x and cmd.clip.y <= r.y and cmd.clip.x + cmd.clip.w >= r.x + r.w and
          cmd.clip.y + cmd.clip.h >= r.y + r.h): return false
  let k = int(ceil(inset))
  let b = rect(cmd.r.x + k, cmd.r.y + k, cmd.r.w - 1 - 2 * k, cmd.r.h - 1 - 2 * k)   # (its box is a pixel more)
  let rad = max(0.0, float(cmd.size) - inset)
  inRound(r.x, r.y, b, rad) and inRound(r.x + r.w, r.y, b, rad) and
    inRound(r.x, r.y + r.h, b, rad) and inRound(r.x + r.w, r.y + r.h, b, rad)

type GroundKind = enum gkMisses, gkCovers, gkVeils, gkPart, gkOther

proc groundOf(cmd: Cmd; r: Rect; col: var uint32; shaded = false): GroundKind =
  ## (0.99.49) What a command is to `r`: it does not touch it, it covers it with one color (`col`: a
  ## fill, a card's rounded face -- `shaded`: one shaded from its top to its foot too, its color
  ## there), it covers it with a see-through one (its alpha in `col`'s high byte), it covers a part
  ## of it, or it is something else.
  if cmd.kind == ckFill and cmd.flags == FillPending:
    let p = cmd.clip
    if not shaded or r.x < p.x or r.y < p.y or r.x + r.w > p.x + p.w: return gkMisses
    col = cmd.color
    if cmd.mag >= 255: return gkCovers
    col = col or (uint32(cmd.mag) shl 24)
    return gkVeils
  let b = cmdBox(cmd)
  if b.w <= 0 or b.h <= 0 or not intersects(b, r): return gkMisses
  case cmd.kind
  of ckFill, ckHole:
    # (a hole -- under a view under the app's drawing, 0.99.3 -- as flat as a fill, of its own)
    col = if cmd.kind == ckHole: 0xFE000000'u32 else: cmd.color
    if cmd.r.x <= r.x and cmd.r.y <= r.y and cmd.r.x + cmd.r.w >= r.x + r.w and
       cmd.r.y + cmd.r.h >= r.y + r.h: gkCovers
    else: gkPart
  of ckPath:
    let f = cmd.flags
    if (f and PathRound) == 0: return gkOther
    if (f and PathFrame) != 0:
      # (a line round it: nothing to what is inside)
      return if roundHolds(cmd, r, float(cmd.mag) / 256): gkMisses else: gkOther
    if (f and uint16(PathSoft or PathFade or PathCircle)) != 0 or not roundHolds(cmd, r): return gkOther
    col = cmd.color
    if (col shr 24) != 0: return if shaded and (f and PathShaded) == 0: gkVeils else: gkOther
    if (f and PathShaded) != 0:
      if not shaded: return gkOther
      let t = clamp(float(2 * (r.y - cmd.r.y) + r.h) / float(2 * max(1, cmd.r.h - 1)), 0.0, 1.0)
      let foot = cast[uint32](cmd.mag)
      col = 0
      for k in [16, 8, 0]:
        let p = float((cmd.color shr k) and 255)
        col = col or uint32(p + (float((foot shr k) and 255) - p) * t + 0.5) shl k
    gkCovers
  else: gkOther

proc flatUnder*(r: Rect; c: var Color; before = -1; holes = false): bool =
  ## Nothing but one flat color is under `r` so far this frame -- its blur would be that color,
  ## so a pane of glass over it needs no blur (0.87: a card on a plain page, the glass of a
  ## floating window over nothing). `c` the color: the window's own where nothing is drawn, none
  ## (no alpha) in a window clear there (`clearGround`). `before`: only the current layer's
  ## commands before that mark (`cmdMark`) count -- what is drawn on the pane came first.
  ## `holes`: a hole cut for a view under the app's drawing counts as a flat ground of its own
  ## (what a scrolled view's pixels may move over, 0.99.3; not what glass would blur). What a
  ## fill or a card's face covers is not looked at (0.99.49: from the top down).
  # (0.99.60: where it is drawn, as `groundAt`: right to left, a pane's glass asked for the ground on the other side of
  # the window -- no blur where there was something behind it, its tint from another card's color)
  var r = r
  if mirrorW > 0: mirrorRect(r)
  var base = if clearGround: 0xFF000000'u32 else: clearColor   # (0xFF000000: clear)
  var part = 0'u32
  var parts = false
  block down:
    for l in countdown(curLayer, 0):
      let n = if l == curLayer and before >= 0: min(before, layers[l].len) else: layers[l].len
      for ci in countdown(n - 1, 0):
        var col = 0'u32
        let k = groundOf(layers[l][ci], r, col)
        if k == gkMisses: continue
        let cmd = layers[l][ci]
        if k in {gkOther, gkVeils} or (cmd.kind == ckHole and not holes) or (k == gkPart and parts and col != part):
          flatMiss = (CmdKindNames[cmd.kind], cmdBox(cmd), cmd.color)
          return false
        if k == gkCovers:
          base = col
          break down
        part = col
        parts = true
  if parts and part != base:
    flatMiss = ("fill", r, part)
    return false
  c = if base == 0xFF000000'u32: Color()
      else: color(uint8(base shr 16), uint8(base shr 8), uint8(base))
  true

proc groundAt*(r: Rect; c: var Color; before = -1): bool =
  ## (0.99.49) The color a small `r` is on so far this frame, where it can be told: the window's, a
  ## fill's, a card's -- one shaded too, its color there; a see-through one's over what it is on; one
  ## that is to come (`promiseFill`). False over anything else: a picture, words, glass, an edge.
  ## What draws round corners on a square asks it.
  var veils: array[4, uint32]
  var nv = 0
  template found(base: uint32) =
    var b = base
    for i in countdown(nv - 1, 0):
      let a = (veils[i] shr 24) and 255
      var o = 0'u32
      for k in [16, 8, 0]:
        o = o or ((((veils[i] shr k) and 255) * a + ((b shr k) and 255) * (255 - a) + 127) div 255) shl k
      b = o
    c = color(uint8((b shr 16) and 255), uint8((b shr 8) and 255), uint8(b and 255))
    return true
  var r = r
  if mirrorW > 0: mirrorRect(r)
  for l in countdown(curLayer, 0):
    let n = if l == curLayer and before >= 0: min(before, layers[l].len) else: layers[l].len
    for ci in countdown(n - 1, 0):
      var col = 0'u32
      case groundOf(layers[l][ci], r, col, shaded = true)
      of gkMisses: discard
      of gkCovers:
        if layers[l][ci].kind == ckHole: return false
        found(col)
      of gkVeils:
        if nv == veils.len: return false
        veils[nv] = col
        inc nv
      of gkPart, gkOther: return false
  if clearGround: return false
  found(clearColor)

proc squircleReach*(dx, dy, rad: float32): float32 {.inline.}

proc materialAt(p: ptr UncheckedArray[float32]; s: int; w, h: float; x, y: int): uint32 =
  ## (a material pane's pixel `x`, `y` from its top left -- `w` x `h` device pixels --: its color,
  ## straight, and its alpha in the high byte; as widgets' `makeMaterial` and the shader make it)
  let fx = float(x) + 0.5
  let fy = float(y) + 0.5
  let rad = float(p[0]) * float(s)
  var depth = min(min(fx, w - fx), min(fy, h - fy))
  if rad > 0.5:
    let cx = if fx < rad: rad elif fx > w - rad: w - rad else: -1.0
    let cy = if fy < rad: rad elif fy > h - rad: h - rad else: -1.0
    if cx >= 0 and cy >= 0:
      let d = if p[1] > 0.5: float(squircleReach(float32(fx - cx), float32(fy - cy), float32(rad)))
              else: sqrt((fx - cx) * (fx - cx) + (fy - cy) * (fy - cy))
      depth = rad - d
  let inside = clamp(depth + 0.5, 0.0, 1.0)
  if inside <= 0: return 0
  var r, gg, b, a: float
  template over(cr, cg, cb, ca: float) =
    let k = clamp(ca, 0.0, 1.0)
    r = cr * k + r * (1 - k)
    gg = cg * k + gg * (1 - k)
    b = cb * k + b * (1 - k)
    a = k + a * (1 - k)
  if p[5] > 0: over(float(p[2]), float(p[3]), float(p[4]), float(p[5]))
  let t = 1 - abs(fx / w + fy / h - 1)
  over(255, 255, 255, float(p[6]) * t * t * (3 - 2 * t))
  if p[10] > 0:
    let gr = max(1.0, h * (0.3 + float(p[11])))
    let d = 1 - sqrt((fx - w / 2) * (fx - w / 2) + (fy - h * 1.3) * (fy - h * 1.3)) / gr
    if d > 0: over(float(p[7]), float(p[8]), float(p[9]), float(p[10]) * d * d)
  let lo = int(p[19])
  let hi = int(p[20])
  let luma = float(p[21])
  if hi > lo:
    let lv = lo + int(grainAt(x, y)) * (hi - lo + 1) div 256
    if lv > 0: over(255, 255, 255, float(lv) / max(8.0, 255 - luma))
    elif lv < 0: over(0, 0, 0, float(-lv) / luma)
  let edgeW = if p[18] > 0: max(1.0, float(p[22]) * float(s) * 0.8) else: 0.0
  let rimW = max(1.0, float(p[17]) * float(s))
  let rc = clamp(depth - edgeW + 0.5, 0.0, 1.0) - clamp(depth - edgeW - rimW + 0.5, 0.0, 1.0)
  if rc > 0:
    let u = clamp((fx / w + fy / h) / 2, 0.0, 1.0) * 4
    let i = min(3, int(u))
    let wv = float(p[12 + i]) + (float(p[13 + i]) - float(p[12 + i])) * (u - float(i))
    over(255, 255, 255, wv * rc)
  if edgeW > 0:
    let ec = clamp(depth + 0.5, 0.0, 1.0) - clamp(depth - edgeW + 0.5, 0.0, 1.0)
    if ec > 0: over(20, 28, 44, float(p[18]) * ec)
  a *= inside
  if a <= 0.002: return 0
  let ia = 1 / max(a, 1e-6) * inside
  (uint32(clamp(a * 255 + 0.5, 0, 255)) shl 24) or (uint32(clamp(r * ia, 0, 255)) shl 16) or
    (uint32(clamp(gg * ia, 0, 255)) shl 8) or uint32(clamp(b * ia, 0, 255))

proc rasterMaterial(c: Cmd) {.nimcall.} =
  ## (a material pane in `bandClip`, each pixel as `materialAt` makes it: the CPU's own frames draw
  ## the pane's picture instead -- this is the frame the GPU gave up in the middle of)
  if c.a < 0 or c.a.int + MaterialNumbers > pathArena.len: return
  let p = cast[ptr UncheckedArray[float32]](addr pathArena[c.a])
  let s = max(1, pxScale)
  let dr = rect(c.r.x * s, c.r.y * s, c.r.w * s, c.r.h * s)
  let cl = intersect(intersect(dr, devClip(c.clip)), bandClip)
  let fp = fbPtr()
  for y in cl.y ..< cl.y + cl.h:
    for x in cl.x ..< cl.x + cl.w:
      let q = materialAt(p, s, float(dr.w), float(dr.h), x - dr.x, y - dr.y)
      let al = q shr 24
      if al > 0: fp[y * fbW + x] = blend(fp[y * fbW + x], q and 0xFFFFFF'u32, al)

proc rasterCmd(c: Cmd): bool =
  ## One command drawn in `bandClip`; true for a system-font text (drawn
  ## by the system later).
  case c.kind
  of ckFill:
    rfill(c.r.x * pxScale, c.r.y * pxScale, c.r.w * pxScale,
          c.r.h * pxScale, c.color, bandClip)
  of ckHole:
    # (clear: 0, alpha too -- in a window that keeps no alpha, black)
    let x0 = max(c.r.x * pxScale, bandClip.x)
    let y0 = max(c.r.y * pxScale, bandClip.y)
    let x1 = min((c.r.x + c.r.w) * pxScale, bandClip.x + bandClip.w)
    let y1 = min((c.r.y + c.r.h) * pxScale, bandClip.y + bandClip.h)
    if x1 > x0 and y1 > y0:
      let p = fbPtr()
      let v = if transparentFrame: 0'u32 else: 0xFF000000'u32
      for yy in y0 ..< y1:
        when kitSimd: fill32(addr p[yy * fbW + x0], x1 - x0, v)
        else:
          for xx in x0 ..< x1: p[yy * fbW + xx] = v
  of ckVText: rasterVText(c)
  of ckPath: rasterPath(c)
  of ckDots: rasterDots(c)
  of ckImage: rasterImage(c)
  of ckPixIcon:
    when not noPixIcons: rasterPixIcon(c)
  of ckBitmap: rasterBitmap(c)
  of ckMaterial:
    if materialDraw != nil: materialDraw(c)
  of ckLine: rasterLine(c)
  of ckAnts: rasterAnts(c)
  of ckChecker: rasterChecker(c)
  of ckTurned:
    if turnedDraw != nil: turnedDraw(c)
  of ckMesh:
    if meshDraw != nil: meshDraw(c)
  of ckTex: discard              # (the GPU's own pictures)
  of ckBlur, ckMaskSave, ckMaskCut: discard   # (between the bands: `present`)
  of ckSysText:
    let run = sysRunOf(arena[c.a ..< c.a + c.b], c.size, c.flags, make = false)
    if run == nil: return true     # (drawn by the system, over the frame)
    rasterSysRun(c, run[])

proc rasterAt(c: Cmd): bool =
  ## (`rasterCmd` where the command's view puts it: drawn where it always is, in a framebuffer and a band that
  ## lie as far back -- 0.99.59)
  if c.fine == 0: return rasterCmd(c)
  let g = addr fineGroups[c.fine]
  let keep = bandClip
  let v = intersect(keep, g.view)
  if v.w <= 0 or v.h <= 0: return false
  bandClip = rect(v.x - g.tx, v.y - g.ty, v.w, v.h)
  fineBytes = (int(g.ty) * fbW + int(g.tx)) * 4
  result = rasterCmd(c)
  fineBytes = 0
  bandClip = keep

var
  bandCmds: seq[seq[uint32]]
    ## per row of tiles, the commands that reach into it (layer shl 28 or
    ## index), in the order they are drawn: a band looks only at its own
  bandWanted: seq[bool]           ## (the rows of tiles drawn this frame)

var hiddenCmds {.threadvar.}: seq[bool]
var fillParts {.threadvar.}: seq[Rect]            ## (the parts of fills left showing)
var fillSpan {.threadvar.}: seq[tuple[a, n: int32]]  ## (each command's in `fillParts`; n < 0 whole)

proc minusRect*(parts: var seq[Rect]; from0: int; cv: Rect) =
  ## The rectangles `parts[from0 ..]` less `cv`: each one it overlaps cut in up to four, the old one
  ## left empty.
  let e = parts.len
  for i in from0 ..< e:
    let r = parts[i]
    if r.w <= 0 or r.x >= cv.x + cv.w or r.x + r.w <= cv.x or r.y >= cv.y + cv.h or r.y + r.h <= cv.y:
      continue
    # (what is left: above, below, then left and right of it between them; the old one emptied)
    parts[i].w = 0
    let y0 = max(r.y, cv.y)
    let y1 = min(r.y + r.h, cv.y + cv.h)
    if cv.y > r.y: parts.add rect(r.x, r.y, r.w, cv.y - r.y)
    if cv.y + cv.h < r.y + r.h: parts.add rect(r.x, cv.y + cv.h, r.w, r.y + r.h - cv.y - cv.h)
    if cv.x > r.x: parts.add rect(r.x, y0, cv.x - r.x, y1 - y0)
    if cv.x + cv.w < r.x + r.w: parts.add rect(cv.x + cv.w, y0, r.x + r.w - cv.x - cv.w, y1 - y0)
  # (the emptied ones taken out)
  var k = from0
  for i in from0 ..< parts.len:
    if parts[i].w > 0:
      parts[k] = parts[i]
      inc k
  parts.setLen(k)

proc coverOf(c: Cmd): Rect =
  ## (the device pixels command `c` paints whole, each of them: a fill's, an opaque picture's;
  ## none for the others)
  case c.kind
  of ckFill, ckHole:
    let s = pxScale
    fineBox(c, rect(c.r.x * s, c.r.y * s, c.r.w * s, c.r.h * s))
  of ckBitmap:
    let b = unsafeAddr frameBitmaps[c.a]
    if not b[].opaque or not b[].pixelsReady: return
    if (c.flags and BitmapTinted) != 0 and c.mag < 255: return   # (0.99.40: faded)
    let s = pxScale
    if c.fine == 0: intersect(devClip(c.clip), rect(c.r.x * s, c.r.y * s, c.r.w * s, c.r.h * s))
    else:
      intersect(bandClip, fineBox(c, intersect(rect(c.clip.x * s, c.clip.y * s, c.clip.w * s, c.clip.h * s),
                                               rect(c.r.x * s, c.r.y * s, c.r.w * s, c.r.h * s))))
  else: Rect()

# ---- blurs and masks: what reads the pixels drawn before it --------------------------------------
#
# A blur (`backdropBlur`) and a mask's two ends (`beginMask`) read what the commands before them
# drew: the CPU draws the frame in phases -- every band up to the first, then it, then on to the
# next -- and the GPU reads its pixels back where one is. A blur reads around itself too: what
# is drawn before it there is hashed, and its blur kept while that stays the same (a menu's item
# lit, a dialog's caret: only that drawn again, over the kept blur); when it changes, all the
# blur reads is drawn again (on the GPU, the frame whole).

type
  BlurKept = object
    ## (a blur, made smaller, of what was under it)
    sw, sh, f: int
    src: Rect
    px: seq[uint32]
    used: uint32          # (the last frame it was on the screen)
    tex: uint32           # (on the GPU: its texture, 0 none yet)

var
  barriers: seq[tuple[l, i: int]]   ## (the frame's blurs and masks, in the order drawn)
  tileWant: seq[bool]               ## (the tiles drawn this frame)
  blurTmp: seq[uint32]
  blurXs: seq[int32]                ## (where each column of a blur samples it)
  blurKept: Table[uint64, BlurKept]
    ## the blurs made, by what was under them (`blurKey`)

proc blurReach(c: Cmd): int {.inline.} = max(1, int(c.mag) * max(1, pxScale))
  ## (how far a blur spreads, device pixels: also how far round it it reads)

proc blurSrc(d: Rect; c: Cmd): Rect {.inline.} =
  ## (what a blur at device rectangle `d` reads)
  intersect(inset(d, -blurReach(c)), rect(0, 0, fbW, fbH))

proc squircleReach*(dx, dy, rad: float32): float32 {.inline.} =
  ## How far out a point is from a squircle corner's middle, `dx`, `dy` from it, measured as a
  ## circle's radius is: its edge where this is `rad` (|x|^4 + |y|^4 = rad^4 -- the continuous
  ## curve of a squircle, with no point where a circle's arc meets the straight side).
  let ax = abs(dx) / max(rad, 1e-3)
  let ay = abs(dy) / max(rad, 1e-3)
  let q = ax * ax * ax * ax + ay * ay * ay * ay
  rad * sqrt(sqrt(q))

proc cornerCover(x, y: int; dr: Rect; rad: float32; squircle = false): uint32 {.inline.} =
  ## (how much of device pixel `x`, `y` is inside `dr` with its corners rounded `rad` -- a
  ## squircle's, with `squircle` --, of 256)
  let fx = float32(x) + 0.5
  let fy = float32(y) + 0.5
  let l = float32(dr.x) + rad
  let r = float32(dr.x + dr.w) - rad
  let t = float32(dr.y) + rad
  let b = float32(dr.y + dr.h) - rad
  let cx = if fx < l: l elif fx > r: r else: return 256
  let cy = if fy < t: t elif fy > b: b else: return 256
  let d = if squircle: squircleReach(fx - cx, fy - cy, rad)
          else: sqrt((fx - cx) * (fx - cx) + (fy - cy) * (fy - cy))
  uint32(clamp(int((rad - d + 0.5) * 256), 0, 256))

proc cornerRects(dr: Rect; rad: float32; inside: Rect): array[4, Rect] =
  ## (the four corners of `dr` rounded `rad`, side by side and not over one another, each in
  ## `inside`)
  let sq = int(ceil(rad))
  let wl = min(sq, (dr.w + 1) div 2)
  let wr = min(sq, dr.w - wl)
  let ht = min(sq, (dr.h + 1) div 2)
  let hb = min(sq, dr.h - ht)
  result[0] = intersect(rect(dr.x, dr.y, wl, ht), inside)
  result[1] = intersect(rect(dr.x + dr.w - wr, dr.y, wr, ht), inside)
  result[2] = intersect(rect(dr.x, dr.y + dr.h - hb, wl, hb), inside)
  result[3] = intersect(rect(dr.x + dr.w - wr, dr.y + dr.h - hb, wr, hb), inside)

proc boxLine(p: ptr UncheckedArray[uint32]; step, n, hs: int; withAlpha: static bool) =
  ## (a row or a column of `blurSmall`, `n` pixels `step` apart: each the average of the
  ## 2 `hs` + 1 round it, the ends taken again past them; a clear frame's alpha too)
  if n <= 1: return
  if blurTmp.len < n: blurTmp.setLen(n)
  for k in 0 ..< n: blurTmp[k] = p[k * step]
  var r, g, b, al: int
  template take(k, s: int) =
    let q = blurTmp[clamp(k, 0, n - 1)]
    r += s * int((q shr 16) and 255)
    g += s * int((q shr 8) and 255)
    b += s * int(q and 255)
    when withAlpha: al += s * int(q shr 24)
  for k in -hs .. hs: take(k, 1)
  let w = 2 * hs + 1
  for k in 0 ..< n:
    p[k * step] = (uint32(r div w) shl 16) or (uint32(g div w) shl 8) or uint32(b div w)
    when withAlpha: p[k * step] = p[k * step] or (uint32((al + w div 2) div w) shl 24)
    take(k + hs + 1, 1)
    take(k - hs, -1)

proc shrinkBlur(px: ptr UncheckedArray[uint32]; stride: int; src: Rect; rd: int; k: var BlurKept;
                withAlpha = transparentFrame) =
  ## The pixels `src` of `px` (rows `stride` apart, 0x..RRGGBB) blurred about `rd` pixels, into
  ## `k`: made `k.f` times smaller (`k.sw` x `k.sh`, each the average of its square), then
  ## three box passes each way -- near enough a Gaussian, and cheap at any size.
  let f = clamp(rd div 4, 1, 16)
  let sw = max(1, (src.w + f - 1) div f)
  let sh = max(1, (src.h + f - 1) div f)
  k.f = f
  k.sw = sw
  k.sh = sh
  template blurSmall: untyped = k.px
  blurSmall.setLen(sw * sh)
  for j in 0 ..< sh:
    let y0 = src.y + j * f
    let y1 = min(src.y + src.h, y0 + f)
    for i in 0 ..< sw:
      let x0 = src.x + i * f
      let x1 = min(src.x + src.w, x0 + f)
      var r, g, b, al: uint32
      for y in y0 ..< y1:
        let row = y * stride
        for x in x0 ..< x1:
          let q = px[row + x]
          r += (q shr 16) and 255
          g += (q shr 8) and 255
          b += q and 255
          al += q shr 24
      let n = uint32(max(1, (y1 - y0) * (x1 - x0)))
      blurSmall[j * sw + i] = (((al + n div 2) div n) shl 24) or ((r div n) shl 16) or
                              ((g div n) shl 8) or (b div n)
  let hs = max(1, (rd - f + (3 * f) div 2) div (3 * f))
  let p = cast[ptr UncheckedArray[uint32]](addr blurSmall[0])
  # (a clear frame's alpha blurred with its colors: they are premultiplied)
  for pass in 0 ..< 3:
    for j in 0 ..< sh:
      if withAlpha: boxLine(cast[ptr UncheckedArray[uint32]](addr p[j * sw]), 1, sw, hs, true)
      else: boxLine(cast[ptr UncheckedArray[uint32]](addr p[j * sw]), 1, sw, hs, false)
    for i in 0 ..< sw:
      if withAlpha: boxLine(cast[ptr UncheckedArray[uint32]](addr p[i]), sw, sh, hs, true)
      else: boxLine(cast[ptr UncheckedArray[uint32]](addr p[i]), sw, sh, hs, false)

proc blurredPicture*(b: Bitmap; radius: int): Bitmap =
  ## (0.99.10) `b` blurred about `radius` of its pixels, made smaller as far as the blur allows
  ## (up to 16 times each way): each pixel the average of a square of `b`'s, then three box passes
  ## each way -- `backdropBlur`'s, near enough a Gaussian and cheap at any size. Drawn stretched
  ## to `b`'s size, a frosted picture: a wallpaper under a pane (`wallpaperPicture(blur)`).
  if b == nil or b.w <= 0 or b.h <= 0 or radius <= 0: return b
  let src = if b.format == bfArgb32: b else: toFormat(b, bfArgb32)
  var k: BlurKept
  shrinkBlur(cast[ptr UncheckedArray[uint32]](unsafeAddr src.px[0]), src.w, rect(0, 0, src.w, src.h),
             radius, k, withAlpha = true)
  result = newBitmap(k.sw, k.sh)
  result.px = move k.px
  result.opaque = src.opaque
  changed(result)

proc smallAt(k, f, n: int): tuple[i0, i1: int; t: uint32] {.inline.} =
  ## (device pixel `k` from a blur's start: the two small pixels it is between, how far)
  let u = ((2 * k + 1) * 128) div f - 128
  if u <= 0: return (0, 0, 0'u32)
  let i0 = min(u shr 8, n - 1)
  (i0, min(i0 + 1, n - 1), uint32(u and 255))

proc blurredAt(k: BlurKept; x, y: int; tint: uint32): uint32 =
  ## (the blur at device pixel `x`, `y`: between the four small pixels round it, the tint over it)
  let (i0, i1, tx) = smallAt(x - k.src.x, k.f, k.sw)
  let (j0, j1, ty) = smallAt(y - k.src.y, k.f, k.sh)
  result = mixPx(mixPx(k.px[j0 * k.sw + i0], k.px[j0 * k.sw + i1], tx),
                 mixPx(k.px[j1 * k.sw + i0], k.px[j1 * k.sw + i1], tx), ty)
  let ta = tint shr 24
  if ta > 0: result = blend(result, tint and 0xFFFFFF'u32, ta)

proc blurKey(c: Cmd): uint64 {.inline.} =
  ## (what was under a blur, hashed by `tileRuns`; its lens and its corners with it)
  (uint64(cast[uint32](c.a)) or (uint64(cast[uint32](c.b)) shl 32)) xor
    (uint64(c.flags) * 0x9E3779B97F4A7C15'u64) xor (uint64(cast[uint32](c.size)) shl 17)

proc dispersionOf(c: Cmd): float32 {.inline.} =
  ## (0.99.37: a blur's lens's dispersion, 0 .. 1, in its flags' top four bits)
  float32((c.flags shr 12) and 15) / 15

proc lensWarp(k: var BlurKept; dr: Rect; rad: float32; band: int; disp = 0'f32) =
  ## (a blur bent by a lens's rim, `band` device pixels in from the edge of `dr` -- rounded
  ## `rad`: each small pixel there shows what lies further out, the more the nearer the edge,
  ## so what is just outside comes in squeezed along it; deeper in, as it is. 0.99.37, `disp`:
  ## red bent less than green, green less than blue, as glass bends them)
  if band <= 0 or k.sw < 2 or k.sh < 2 or dr.w <= 0 or dr.h <= 0: return
  let f = float32(k.f)
  let cx = float32(dr.x) + float32(dr.w) / 2
  let cy = float32(dr.y) + float32(dr.h) / 2
  let rr = min(rad, min(float32(dr.w), float32(dr.h)) / 2)
  let hx = float32(dr.w) / 2 - rr
  let hy = float32(dr.h) / 2 - rr
  let bandF = min(float32(band), min(float32(dr.w), float32(dr.h)) / 2)
  let src = k.px
  template at(x, y: int): uint32 = src[clamp(y, 0, k.sh - 1) * k.sw + clamp(x, 0, k.sw - 1)]
  for j in 0 ..< k.sh:
    let py = float32(k.src.y) + (float32(j) + 0.5) * f
    let dy = py - cy
    let qy = abs(dy) - hy
    for i in 0 ..< k.sw:
      let px = float32(k.src.x) + (float32(i) + 0.5) * f
      let dx = px - cx
      let qx = abs(dx) - hx
      var d, nx, ny: float32
      if qx > 0 and qy > 0:
        let l = sqrt(qx * qx + qy * qy)
        d = l - rr
        nx = (if dx >= 0: qx else: -qx) / l
        ny = (if dy >= 0: qy else: -qy) / l
      elif qx > qy:
        d = qx - rr
        nx = (if dx >= 0: 1'f32 else: -1'f32)
      else:
        d = qy - rr
        ny = (if dy >= 0: 1'f32 else: -1'f32)
      if d >= 0 or d <= -bandF: continue
      let t = 1 + d / bandF                     # (1 at the edge, 0 a band in)
      let amt = bandF * 0.9 * t * t
      template bent(amt: float32): uint32 =
        let u = (px + nx * amt - float32(k.src.x)) / f - 0.5
        let v = (py + ny * amt - float32(k.src.y)) / f - 0.5
        let i0 = int(floor(u))
        let j0 = int(floor(v))
        let tx = uint32(clamp(int((u - float32(i0)) * 256), 0, 256))
        let ty = uint32(clamp(int((v - float32(j0)) * 256), 0, 256))
        mixPx(mixPx(at(i0, j0), at(i0 + 1, j0), tx), mixPx(at(i0, j0 + 1), at(i0 + 1, j0 + 1), tx), ty)
      var c = bent(amt)
      if disp > 0:
        # (blue bent the most, green less, red least -- none from further out than before)
        let r = bent(amt * (1 - 0.5 * disp))
        let g = bent(amt * (1 - 0.25 * disp))
        c = (g and 0xFF00FF00'u32) or (r and 0x00FF0000'u32) or (c and 0xFF'u32)
      k.px[j * k.sw + i] = c

var
  phaseHi: uint32 = high(uint32)  ## (the phase drawn now: the commands before this one)
  phaseFirst = true                ## (the first phase: the band cleared)
  itemPos: seq[int]                ## (each band's place in its commands, phase to phase)

proc drawRegion(d: Rect; band, item: int): bool =
  ## Rasterizes the device rectangle `d` (in row of tiles `band`, the `item`th drawn) -- its
  ## commands of this phase, from where the last one stopped to `phaseHi`; true if a
  ## system-font text is there.
  bandClip = d
  let p = fbPtr()
  let cc = if clearGround: 0'u32 else: clearColor or 0xFF000000'u32   # (a clear window: clear)
  # (what a later fill or opaque picture paints over is not drawn: going back from the last
  # command, each fill or picture hidden whole by one after it is left out, a big fill drawn
  # only where it shows -- and the clearing, when one paints all of `d`; the same pixels. Only
  # within the phase: a blur or a mask reads what is under the ones after it)
  let cmds = addr bandCmds[band]
  let ja = itemPos[item]
  var jb = ja
  while jb < cmds[].len and cmds[][jb] < phaseHi: inc jb
  itemPos[item] = jb
  hiddenCmds.setLen(cmds[].len)
  fillSpan.setLen(cmds[].len)
  fillParts.setLen(0)
  var covers: array[16, Rect]
  var ncov = 0
  var all = false
  for j in countdown(jb - 1, ja):
    let k = cmds[][j]
    let l = int(k shr 28)
    let i = int(k and 0xFFFFFFF'u32)
    let box = intersect(cmdDev[l][i], d)
    hiddenCmds[j] = false
    fillSpan[j] = (0'i32, -1'i32)
    if box.w <= 0 or box.h <= 0: continue
    var under = false
    # (only what paints inside its own box is left out: a fill, a picture -- a text's glyphs or
    # a line's ends may reach past theirs)
    let kind = layers[l][i].kind
    for q in 0 ..< (if kind in {ckFill, ckHole, ckBitmap, ckChecker}: ncov else: 0):
      let cv = covers[q]
      if cv.x <= box.x and cv.y <= box.y and cv.x + cv.w >= box.x + box.w and cv.y + cv.h >= box.y + box.h:
        under = true
        break
    if under:
      hiddenCmds[j] = true
      continue
    if layers[l][i].kind == ckFill and ncov > 0 and box.w * box.h >= 1024:
      # (a big fill: only its parts the later ones leave showing)
      let a = fillParts.len
      fillParts.add box
      for q in 0 ..< ncov:
        fillParts.minusRect(a, covers[q])
        if fillParts.len - a > 24: break
      if fillParts.len - a <= 24: fillSpan[j] = (int32(a), int32(fillParts.len - a))
      else: fillParts.setLen(a)
    let cv = intersect(coverOf(layers[l][i]), d)
    if cv.w > 0 and cv.h > 0 and cv.w * cv.h >= 256:
      if cv == d: all = true
      if ncov < covers.len:
        covers[ncov] = cv
        inc ncov
      else:
        # (room for the biggest)
        var small = 0
        for q in 1 ..< ncov:
          if covers[q].w * covers[q].h < covers[small].w * covers[small].h: small = q
        if covers[small].w * covers[small].h < cv.w * cv.h: covers[small] = cv
  if not all and phaseFirst:
    for y in d.y ..< d.y + d.h:
      when kitSimd: fill32(addr p[y * fbW + d.x], d.w, cc)
      else:
        let row = y * fbW
        for x in d.x ..< d.x + d.w: p[row + x] = cc
  for j in ja ..< jb:
    let k = cmds[][j]
    let l = int(k shr 28)
    let i = int(k and 0xFFFFFFF'u32)
    if hiddenCmds[j]:
      # (hidden: a system-font text still says so, as it did when drawn)
      if layers[l][i].kind == ckSysText and sysRunOf(arena[layers[l][i].a ..< layers[l][i].a + layers[l][i].b],
                                                      layers[l][i].size, layers[l][i].flags, make = false) == nil:
        result = true
      continue
    if fillSpan[j].n >= 0:
      let c = layers[l][i]
      for q in fillSpan[j].a ..< fillSpan[j].a + fillSpan[j].n:
        let r = fillParts[q]
        rfill(r.x, r.y, r.w, r.h, c.color, bandClip)
      continue
    let b = cmdDev[l][i]
    if b.y + b.h <= d.y or b.y >= d.y + d.h or b.x + b.w <= d.x or b.x >= d.x + d.w:
      continue
    if rasterAt(layers[l][i]): result = true
  bandClip = rect(0, 0, fbW, fbH)

var cpuMasks: seq[tuple[dr: Rect; rad: float32; parts: array[4, Rect]; px: seq[uint32]]]
  ## (the masks begun in the phases drawn so far: their corners as they were)

proc cpuBarrier(c: Cmd; d: Rect) {.nimcall.} =
  ## (a blur or a mask's end at device rectangle `d`, on the CPU: what the phases so far drew)
  let s = max(1, pxScale)
  let dr = fineMove(c, rect(c.r.x * s, c.r.y * s, c.r.w * s, c.r.h * s))
  let rad = c.size * float32(s)
  case c.kind
  of ckBlur:
    let src = blurSrc(d, c)
    if d.w <= 0 or d.h <= 0 or src.w <= 0 or src.h <= 0: return
    let key = blurKey(c)
    if key notin blurKept or blurKept[key].px.len == 0:
      # (what is under it changed: all it reads was drawn again, up to it; or the GPU made it)
      var k = BlurKept(src: src, used: frameNo)
      let blurFrom = getMonoTime()
      shrinkBlur(fbMem, fbW, src, blurReach(c), k)
      # (0.99.3: how fast it went, a pixel: `blurCostly`)
      let ns = float((getMonoTime() - blurFrom).inNanoseconds) / float(max(1, src.w * src.h))
      blurNsPx = if blurNsPx <= 0: ns else: blurNsPx * 0.8 + ns * 0.2
      if (c.flags and 0xFF) > 0: lensWarp(k, dr, rad, int(c.flags and 0xFF) * s, dispersionOf(c))
      blurKept[key] = move k
    let k = addr blurKept[key]
    let sq = (c.flags and BlurSquircle) != 0
    template sm: untyped = k.px
    let ta = c.color shr 24
    let tint = c.color and 0xFFFFFF'u32
    let round = rad >= 0.5
    # (back at full size where the tiles are drawn, each pixel between the four small ones round
    # it, the tint over it)
    for run in frameRuns:
      let part = intersect(run, d)
      if part.w <= 0 or part.h <= 0: continue
      blurXs.setLen(3 * part.w)
      for j in 0 ..< part.w:
        let (i0, i1, t) = smallAt(part.x + j - k.src.x, k.f, k.sw)
        blurXs[3 * j] = int32(i0)
        blurXs[3 * j + 1] = int32(i1)
        blurXs[3 * j + 2] = int32(t)
      for y in part.y ..< part.y + part.h:
        let (j0, j1, ty) = smallAt(y - k.src.y, k.f, k.sh)
        let r0 = j0 * k.sw
        let r1 = j1 * k.sw
        let row = y * fbW
        when kitSimd:
          if ta == 0 and not round:
            # (the common pane: no tint, no corners in this row's part -- four pixels a step, 0.97)
            bilerpRow(addr fbMem[row + part.x], addr sm[r0], addr sm[r1], addr blurXs[0], part.w,
                      uint32(ty))
            continue
        for j in 0 ..< part.w:
          let i0 = int(blurXs[3 * j])
          let i1 = int(blurXs[3 * j + 1])
          let tx = uint32(blurXs[3 * j + 2])
          var q = mixPx(mixPx(sm[r0 + i0], sm[r0 + i1], tx), mixPx(sm[r1 + i0], sm[r1 + i1], tx), ty)
          if ta > 0: q = blend(q, tint, ta)
          let x = part.x + j
          if round:
            let cov = cornerCover(x, y, dr, rad, sq)
            if cov < 256: q = mixPx(fbMem[row + x], q, cov)
          fbMem[row + x] = q
  of ckMaskSave:
    # (its corners as they are, before what is drawn in it)
    cpuMasks.setLen(cpuMasks.len + 1)
    template m: untyped = cpuMasks[^1]
    m.dr = dr
    m.rad = rad
    m.parts = if (c.flags and MaskFade) != 0: [intersect(dr, d), Rect(), Rect(), Rect()]
              else: cornerRects(dr, rad, d)
    var n = 0
    for r in m.parts:
      if r.w > 0 and r.h > 0: n += r.w * r.h
    m.px = newSeqUninit[uint32](n)
    n = 0
    for r in m.parts:
      if r.w <= 0: continue
      for y in r.y ..< r.y + r.h:
        copyMem(addr m.px[n], addr fbMem[y * fbW + r.x], r.w * 4)
        n += r.w
  of ckMaskCut:
    # (outside its rounded corners, what was there put back)
    if cpuMasks.len == 0: return
    let m = cpuMasks.pop()
    let fade = (c.flags and MaskFade) != 0
    let fp = fbPtr()
    let stride = fbW
    var k = 0
    for r in m.parts:
      if r.w <= 0: continue
      for y in r.y ..< r.y + r.h:
        let row = cast[ptr UncheckedArray[uint32]](addr fp[y * stride + r.x])
        let was = cast[ptr UncheckedArray[uint32]](addr m.px[k])
        k += r.w
        if fade and m.rad < 0.5:
          # (all of it the same: that much of what was drawn)
          let cov = 256'u32 * uint32(c.mag) div 255
          if cov < 256:
            for i in 0 ..< r.w: row[i] = mixPx(was[i], row[i], cov)
          continue
        for i in 0 ..< r.w:
          var cov = cornerCover(r.x + i, y, m.dr, m.rad, (c.flags and MaskSquircle) != 0)
          if fade: cov = cov * uint32(c.mag) div 255   # (a fade: that much of what was drawn)
          if cov < 256: row[i] = mixPx(was[i], row[i], cov)
  else: discard

proc send(d: Rect) =
  ## The framebuffer's rectangle `d` (device pixels) to the screen, widened
  ## to whole driver units.
  let u = unitPx
  let x0 = (d.x div u) * u
  let y0 = (d.y div u) * u
  let x1 = min(fbW, ((d.x + d.w + u - 1) div u) * u)
  let y1 = min(fbH, ((d.y + d.h + u - 1) div u) * u)
  if x1 <= x0 or y1 <= y0: return
  let w = x1 - x0
  let h = y1 - y0
  if fbSurface:
    # (the window's own pixels: only told where they changed)
    surfaceRelays.presentSurface(rect(x0, y0, w, h))
    return
  var p: ptr UncheckedArray[uint32]
  if x0 == 0 and w == fbW:
    p = cast[ptr UncheckedArray[uint32]](addr fbMem[y0 * fbW])
  else:
    if scratch.len < w * h: scratch.setLen(w * h)
    for y in 0 ..< h:
      copyMem(addr scratch[y * w], addr fbMem[(y0 + y) * fbW + x0], w * 4)
    p = cast[ptr UncheckedArray[uint32]](addr scratch[0])
  let dst = rect(x0 div u, y0 div u, w div u, h div u)
  let fmt = if transparentFrame: RGBAFormat.argbPremultiplied else: RGBAFormat.rgbOpaque
  let ok = if u == 1: blitRGBA(p, w, h, dst, fmt) else: drawRGBA(p, w, h, dst, fmt)
  if not ok: fallbackBlit(y0, y1)

# ---- (0.99.1) the frame put on the screen by a thread of its own: a compositor thread ----------------
#
# Where the driver lets another thread put pictures (`presentAnyThread`: a framebuffer console,
# whose memory is slow to write), the frame's changed parts are put by a thread of their own while
# the program goes on with the next frame -- its events, its controls laid out, its drawing listed;
# the next frame's pixels wait for the last to be put (`presentWait`). A frame with the system's own
# text in it is put as before (the driver's text is the program's thread's).

var presentThreadOn* = true
  ## (0.99.1) The frame put by a thread of its own where the driver allows it; false: by the
  ## program's thread, as before.

proc setPresentThread*(on: bool) =
  ## (0.99.37) The frame put by a thread of its own, or by the program's (`presentThreadOn`: read it).
  presentThreadOn = on

var framePresenter*: proc (px: ptr UncheckedArray[uint32]; w, h: int;
                           rows: openArray[tuple[y0, y1: int]]; whole: bool): bool {.nimcall, gcsafe.}
  ## (0.99.1) The CPU's frame shown by a GPU's API instead of the driver (`retroui/gpuframes`):
  ## its pixels (`w` x `h`), the rows that changed; false: it was not, the driver shows it. `px`
  ## nil: the driver shows this frame (the system's own text in it). nil (the default): the
  ## driver's way.
var presentRows: seq[tuple[y0, y1: int]]

proc presentWithApi(runs, more: openArray[Rect]): bool =
  presentRows.setLen 0
  for r in runs: presentRows.add (r.y, r.y + r.h)
  for r in more: presentRows.add (r.y, r.y + r.h)
  framePresenter(fbMem, fbW, fbH, presentRows, false)

when compileOption("threads") and not defined(wasm):
  import std/[locks, typedthreads]
  var
    presLock: Lock
    presCond: Cond
    presBusy: bool                 # (guarded by presLock)
    presJob: seq[Rect]             # (written by the program's thread only while not busy)
    presMade, presRuns: bool       # (the lock made; the thread there)
    presThread: Thread[void]
    presFrames*: int               # (frames put by the thread: tests)

  proc presentLoop() {.thread.} =
    while true:
      acquire(presLock)
      while not presBusy: wait(presCond, presLock)
      release(presLock)
      {.cast(gcsafe).}:
        for r in presJob: send(r)
        refresh()
        inc presFrames
      acquire(presLock)
      presBusy = false
      broadcast(presCond)
      release(presLock)

  proc presentWait*() =
    ## (0.99.1) Waits for the last frame to be put on the screen by the compositor thread (at once
    ## when there is none at work): before its pixels are drawn on again.
    if not presRuns: return
    acquire(presLock)
    while presBusy: wait(presCond, presLock)
    release(presLock)

  proc presentAsync(runs, more: openArray[Rect]): bool =
    ## (the changed parts handed to the thread; false: not here)
    if not presentThreadOn or not windowRelays.presentAnyThread: return false
    if not presMade:
      presMade = true
      initLock(presLock)
      initCond(presCond)
    if not presRuns:
      # (none now: here, as before; asked again with a later frame, not waited for. 0.99.61)
      presRuns = startThread(presThread, presentLoop, wait = false)
      if not presRuns: return false
    presentWait()
    presJob.setLen 0
    presJob.add runs
    presJob.add more
    acquire(presLock)
    presBusy = true
    signal(presCond)
    release(presLock)
    true
else:
  proc presentWait*() = discard
  proc presentAsync(runs, more: openArray[Rect]): bool = false

proc forgetShown(dr: Rect) =
  ## The tiles under `dr` (device pixels) drawn again by the next frame.
  if tilesX == 0 or dr.w <= 0 or dr.h <= 0: return
  for ty in max(0, dr.y div BandH) .. min(tilesY - 1, (dr.y + dr.h - 1) div BandH):
    for tx in max(0, dr.x div TileW) .. min(tilesX - 1, (dr.x + dr.w - 1) div TileW):
      shownTiles[ty * tilesX + tx] = 0

proc devBox(c: Cmd): Rect {.inline.} =
  let b = cmdBox(c)
  result = rect(b.x * pxScale, b.y * pxScale, b.w * pxScale, b.h * pxScale)
  if c.fine != 0: result = fineBox(c, result)

template eachTile(d: Rect; t: untyped; body: untyped) =
  ## The tiles device rectangle `d` touches.
  if d.w > 0 and d.h > 0:
    let tx0 = max(0, d.x div TileW)
    let tx1 = min(tilesX - 1, (d.x + d.w - 1) div TileW)
    for ty in max(0, d.y div BandH) .. min(tilesY - 1, (d.y + d.h - 1) div BandH):
      for tx in tx0 .. tx1:
        let t = ty * tilesX + tx
        body

var
  scrollBlock: seq[int32]         # (0.99.25: a tile under what is drawn over a moved view: this stamp)
  scrollStamp: int32
  scrollSends: seq[Rect]          # (views moved this frame: sent whole)
  scrollOver: seq[Rect]           # (`moveScrolled`'s lists, reused)
  scrollOuter: Table[int, uint64]
  drawNsPx = 0.0                  # (a pixel drawn, lately: ns)
  moveNsPx = 0.4                  # (a pixel moved, lately: ns -- a guess until measured)
  scrollMovesAlways* = false
    ## true: a scrolled view's pixels moved whenever they can be (to see and test it); false (the
    ## default): when that costs this machine less than drawing them (0.97)
  cpuFrame: bool                  # (the CPU draws this frame: its framebuffer is the screen's)

var scrollMover: proc (ad: Rect; d: int): bool {.nimcall.}
  ## (0.99.3, the GPU's, while it draws a frame where the last one is: a view's pixels moved `d`
  ## rows up (down: < 0) inside `ad` (device pixels) there -- false when it could not be)

proc moveScrolled(whole = false) =
  ## (the CPU's framebuffer, before its tiles are drawn -- the GPU's, `scrollMover`: each view
  ## that only scrolled has its pixels moved, the tiles they cover claimed as drawn -- the strip
  ## it uncovered drawn on its own -- and sent. `whole`: the frame is drawn whole: nothing moved, what each
  ## view shows kept for the next one)
  for ni in 0 ..< scrollNoteCount:
    template n: untyped = scrollNotes[ni]
    if n.frame != drawCount: continue
    let s = max(1, pxScale)
    let ad = intersect(rect(n.area.x * s, n.area.y * s, n.area.w * s, n.area.h * s), rect(0, 0, fbW, fbH))
    # (what is drawn over it: after its commands, on its layer and those above -- kept in lists
    # reused from frame to frame: nothing allocated)
    template over: untyped = scrollOver
    template outer: untyped = scrollOuter
    over.setLen(0)
    outer.clear()
    for l in n.layer ..< MaxLayers:
      for i in (if l == n.layer: n.b else: 0) ..< layers[l].len:
        let d = cmdDev[l][i]
        if intersects(d, ad): over.add d
    # (the tiles it reaches into from round it: what else is drawn in them, hashed)
    if ad.w > 0 and ad.h > 0:
      for ty in max(0, ad.y div BandH) .. min(tilesY - 1, (ad.y + ad.h - 1) div BandH):
        for tx in max(0, ad.x div TileW) .. min(tilesX - 1, (ad.x + ad.w - 1) div TileW):
          let tr = rect(tx * TileW, ty * BandH, TileW, BandH)
          if tr.x < ad.x or tr.y < ad.y or tr.x + tr.w > ad.x + ad.w or tr.y + tr.h > ad.y + ad.h:
            outer[ty * tilesX + tx] = 0xcbf29ce484222325'u64
      if outer.len > 0:
        let edge = rect(ad.x - TileW, ad.y - BandH, ad.w + 2 * TileW, ad.h + 2 * BandH)
        # (0.99.25: only the ring of the view's own tiles each command is looked for in -- those
        # partly in it are on its first and last row and column; a page's background walked all
        # its tiles, a table's lookup each: 4 to 5 ms of a scroll frame on a 2560 x 1600 tablet)
        let rx0 = max(0, ad.x div TileW)
        let rx1 = min(tilesX - 1, (ad.x + ad.w - 1) div TileW)
        let ry0 = max(0, ad.y div BandH)
        let ry1 = min(tilesY - 1, (ad.y + ad.h - 1) div BandH)
        for l in 0 ..< MaxLayers:
          for i in 0 ..< layers[l].len:
            let cd = cmdDev[l][i]
            # (0.99.44: the view's own commands count too where they reach out of it -- a chosen
            # row's fill a pixel past it, under its frame: moved with the rows, its stripe there was
            # left behind where the row had been; test_oracle's frame drawn whole showed it)
            if l == n.layer and i >= n.a and i < n.b and cd.x >= ad.x and cd.y >= ad.y and
               cd.x + cd.w <= ad.x + ad.w and cd.y + cd.h <= ad.y + ad.h: continue
            if not intersects(cd, edge) or cd.w <= 0 or cd.h <= 0: continue
            let hh = layers[l][i].h xor (uint64(l) shl 61)
            let cx0 = max(rx0, cd.x div TileW)
            let cx1 = min(rx1, (cd.x + cd.w - 1) div TileW)
            let cy0 = max(ry0, cd.y div BandH)
            let cy1 = min(ry1, (cd.y + cd.h - 1) div BandH)
            if cx0 > cx1 or cy0 > cy1: continue
            for ty in cy0 .. cy1:
              if ty == ry0 or ty == ry1:
                for tx in cx0 .. cx1:          # (a ring row: each of its tiles)
                  outer.withValue(ty * tilesX + tx, v): mix(v[], hh)
              else:
                if cx0 == rx0: outer.withValue(ty * tilesX + rx0, v): mix(v[], hh)
                if cx1 == rx1 and rx1 != rx0: outer.withValue(ty * tilesX + rx1, v): mix(v[], hh)
    let kp = addr scrollKept.mgetOrPut(n.area, ScrollKept())
    template k: untyped = kp[]
    let d = n.dev - k.dev                        # (> 0: its content went up)
    # (the same commands, in the same order, where the view showed them both times: what came in
    # at one edge and went out at the other does not count)
    # (moved only where that is cheaper than drawing: a fast processor drawing plain text draws
    # about as fast as it moves memory; a phone drawing photos and glass does not)
    # (on the GPU always: a copy of what is there costs it next to nothing)
    var same = not whole and k.seen > 0 and k.seen != drawCount and d != 0 and abs(d) < ad.h div 2 and ad.w > 0 and
               (scrollMover != nil or (fbMem != nil and (scrollMovesAlways or moveNsPx < drawNsPx * 0.8)))
    # (a band at each edge of what both showed is left out, and drawn: what reaches into it from
    # outside -- a line's ink below its height, culled in one frame and not the other -- is not
    # compared)
    let m = (BandH + s - 1) div s
    if same:
      let lo = max(n.offset, k.offset) + n.area.y + m
      let hi = min(n.offset, k.offset) + n.area.y + n.area.h - m
      var i, j = 0
      while same:
        while i < n.local.len and (n.local[i].r.y + n.local[i].r.h <= lo or n.local[i].r.y >= hi): inc i
        while j < k.local.len and (k.local[j].r.y + k.local[j].r.h <= lo or k.local[j].r.y >= hi): inc j
        if i >= n.local.len or j >= k.local.len:
          same = i >= n.local.len and j >= k.local.len
          break
        if n.local[i].h != k.local[j].h: same = false
        inc i
        inc j
    if same:
      # (the rows moved: up when it scrolled down)
      if scrollMover != nil:
        let tMove = profBegin("GPU: move")
        same = scrollMover(ad, d)
        profEnd("GPU: move", tMove)
      else:
        let tMove = profBegin("CPU: move")
        let moveFrom = getMonoTime()
        if d > 0:
          for y in ad.y ..< ad.y + ad.h - d:
            moveMem(addr fbMem[y * fbW + ad.x], addr fbMem[(y + d) * fbW + ad.x], ad.w * 4)
        else:
          for y in countdown(ad.y + ad.h - 1, ad.y - d):
            moveMem(addr fbMem[y * fbW + ad.x], addr fbMem[(y + d) * fbW + ad.x], ad.w * 4)
        profEnd("CPU: move", tMove)
        let mns = float((getMonoTime() - moveFrom).inNanoseconds) / float(max(1, ad.w * (ad.h - abs(d))))
        moveNsPx = moveNsPx * 0.9 + mns * 0.1
    # (why not, said: literals, nothing made; no frame to move it in -- the GPU's said why)
    if not same and (scrollMover != nil or fbMem != nil):
      scrollMoveWhy = if whole: "the frame was drawn whole"
                      elif k.seen == 0 or k.seen == drawCount: "the view not seen in the frame before"
                      elif d == 0: "it did not move"
                      elif abs(d) >= ad.h div 2: "it moved half its height or more"
                      else: "its drawing changed, or the move was refused"
    elif same: scrollMoveWhy = ""
    if same:
      # (the rows that only moved: not the strip it uncovered, nor the bands at the edges)
      let M = m * s
      let goodY0 = (if d > 0: ad.y else: ad.y - d) + M
      let goodY1 = (if d > 0: ad.y + ad.h - d else: ad.y + ad.h) - M
      # (each tile it touches: as it should be now when wholly in those rows -- but one under what
      # is drawn over it now or was then, or one it reaches into whose other drawing changed:
      # drawn again)
      # (0.99.25: the tiles under what is drawn over it now, or was then -- there, or where its rows
      # came from -- marked once, not each tile tested against each: 4,000 tiles of a 2560 x 1600
      # view against all drawn over it took 4 to 5 ms of a scroll frame on a tablet)
      inc scrollStamp
      if scrollBlock.len != tilesX * tilesY:
        scrollBlock.setLen(tilesX * tilesY)
        for b in scrollBlock.mitems: b = 0
      for o in over:
        eachTile(o, t): scrollBlock[t] = scrollStamp
      for o in k.over:
        eachTile(o, t): scrollBlock[t] = scrollStamp
        let back = intersect(rect(o.x, o.y - d, o.w, o.h), ad)   # (over the rows where they came from)
        eachTile(back, t): scrollBlock[t] = scrollStamp
      eachTile(ad, t):
        let tr = rect((t mod tilesX) * TileW, (t div tilesX) * BandH, TileW, BandH)
        var clean = tr.y >= goodY0 and tr.y + tr.h <= goodY1 and scrollBlock[t] != scrollStamp
        if clean and t in outer and k.outer.getOrDefault(t, 1) != outer[t]: clean = false
        shownTiles[t] = if clean: tileHash[t] else: 0
      scrollSends.add ad
      inc scrollMoves
    k.offset = n.offset
    k.dev = n.dev
    swap(k.local, n.local)              # (this frame's lists kept, the last one's room reused)
    swap(k.over, scrollOver)
    swap(k.outer, scrollOuter)
    k.seen = drawCount
  # (views not seen this frame forgotten)
  var gone: seq[Rect]
  for a, k in scrollKept.mpairs:        # (not `pairs`: each kept view copied, every frame)
    if k.seen != drawCount: gone.add a
  for a in gone: scrollKept.del a

proc tileRuns(force: var bool; result: var seq[Rect]) =
  ## The tiles whose drawing changed since the screen got them (all of them
  ## when `force`, or when the grid is made anew for another size: then
  ## `force` is set), in runs along each row of tiles, whole rows together,
  ## into `result`. Their hashes are left in `tileHash`, for `shownTiles`
  ## once shown. (The CPU draws only these tiles; the GPU, where it keeps
  ## the frame, too.)
  result.setLen(0)
  bandClip = rect(0, 0, fbW, fbH)
  let nx = (fbW + TileW - 1) div TileW
  let ny = (fbH + BandH - 1) div BandH
  if nx != tilesX or ny != tilesY:
    tilesX = nx
    tilesY = ny
    shownTiles = newSeq[uint64](nx * ny)
    tileSalt = newSeq[uint64](nx * ny)
    force = true
  let n = nx * ny
  # pictures that changed in part: only the tiles under that part differ
  # (kept in the tiles' salt, so the next frame does not draw them again)
  for l in 0 ..< MaxLayers:
    for c in layers[l]:
      if c.kind notin {ckBitmap, ckTurned, ckMesh}: continue
      let b = frameBitmaps[if c.kind == ckBitmap: c.a else: c.b]
      if b.dirty.w <= 0 or b.stamp == b.whole: continue
      if c.kind != ckBitmap:
        # (0.99.49: turned, a part of it, over a mesh: where its pixels land is the shape's own --
        # all of it, unless the part drawn is not the part that changed)
        if c.kind == ckTurned:
          let a = int(c.a)
          if intersect(b.dirty, rect(int(imgArena[a + 6]) - 1, int(imgArena[a + 7]) - 1,
                                     int(imgArena[a + 8]) + 2, int(imgArena[a + 9]) + 2)).w <= 0: continue
        eachTile(intersect(devBox(c), bandClip), t):
          mix(tileSalt[t], b.stamp)
        continue
      let s = pxScale
      let dx = c.r.x * s
      let dy = c.r.y * s
      let dw = c.r.w * s
      let dh = c.r.h * s
      # (0.99.60: one drawn smaller is drawn between its pixels: each reaches over the next one, however wide that is on
      # the screen -- squeezed across and stretched down, what was round a changed part stayed as it was)
      let smooth = dw < b.w or dh < b.h
      let mx = if smooth: 1 + (dw + b.w - 1) div b.w else: 1
      let my = if smooth: 1 + (dh + b.h - 1) div b.h else: 1
      let x0 = dx + b.dirty.x * dw div b.w - mx
      let x1 = dx + ((b.dirty.x + b.dirty.w) * dw + b.w - 1) div b.w + mx
      let y0 = dy + b.dirty.y * dh div b.h - my
      let y1 = dy + ((b.dirty.y + b.dirty.h) * dh + b.h - 1) div b.h + my
      let d = intersect(intersect(rect(x0, y0, x1 - x0, y1 - y0), devBox(c)), bandClip)
      eachTile(d, t):
        mix(tileSalt[t], b.stamp)
  tileHash.setLen(n)
  let clearKey = clearColor.uint64 * 31 + (if transparentFrame: 0x9E3779B97F4A7C15'u64 else: 0) +
                 (if clearGround: 0x632BE59BD9B4E019'u64 else: 0)
  for t in 0 ..< n: tileHash[t] = (clearKey + t.uint64) xor tileSalt[t]
  barriers.setLen(0)
  for l in 0 ..< MaxLayers:
    cmdDev[l].setLen(layers[l].len)
    for i in 0 ..< layers[l].len:
      let d = intersect(devBox(layers[l][i]), bandClip)
      cmdDev[l][i] = d
      if layers[l][i].kind in {ckBlur, ckMaskSave, ckMaskCut} and d.w > 0 and d.h > 0:
        barriers.add (l, i)
      let hh = layers[l][i].h xor (uint64(l) shl 61)
      eachTile(d, t):
        mix(tileHash[t], hh)
  # (each blur: what is drawn before it where it reads, hashed -- its key in `blurKept`)
  for (bl, bi) in barriers:
    template c: untyped = layers[bl][bi]
    if c.kind != ckBlur: continue
    let e = blurSrc(cmdDev[bl][bi], c)
    var h = 0x84222325cbf29ce4'u64
    mix(h, clearColor)
    mixRect(h, e)
    mix(h, uint64(blurReach(c)))
    for l in 0 .. bl:
      for i in 0 ..< (if l == bl: bi else: layers[l].len):
        if intersects(cmdDev[l][i], e):
          mix(h, layers[l][i].h xor (uint64(l) shl 61))
          # (0.99.60: a turned one, a mesh's too: a video turned under glass, its first frame behind it for good)
          case layers[l][i].kind
          of ckBitmap: mix(h, frameBitmaps[layers[l][i].a].stamp)
          of ckTurned, ckMesh: mix(h, frameBitmaps[layers[l][i].b].stamp)
          else: discard
    c.a = cast[int32](uint32(h and 0xFFFFFFFF'u64))
    c.b = cast[int32](uint32(h shr 32))
    blurKept.withValue(blurKey(c), k): k.used = frameNo     # (its lens and corners in its key)
  scrollSends.setLen(0)
  if cpuFrame or scrollMover != nil or force:
    # (0.99.60: in a frame drawn whole too, where nothing moves: what is kept of each view was then of a frame before it, and
    # the next scroll moved its rows by how far they were from there -- lines of an older place stayed among the new:
    # `invalidate` as a list scrolls, a scheme changed; test_scenes)
    let tm = profBegin("CPU: scrolled")
    moveScrolled(whole = force)
    profEnd("CPU: scrolled", tm)
  else:
    # (a GPU that moves nothing in this frame, and draws the tiles that changed)
    for k in scrollKept.mvalues: k.seen = 0
  tileWant.setLen(n)
  for t in 0 ..< n: tileWant[t] = force or tileHash[t] != shownTiles[t]
  if not force and barriers.len > 0:
    # (a blur reads round itself: when a tile it reads is drawn again, all it reads is -- and
    # what that reaches of another blur's)
    var more = true
    var rounds = 0
    while more and rounds <= barriers.len:
      more = false
      inc rounds
      for (l, i) in barriers:
        if layers[l][i].kind != ckBlur or blurKey(layers[l][i]) in blurKept: continue
        let e = blurSrc(cmdDev[l][i], layers[l][i])
        var touched = false
        eachTile(e, t):
          if tileWant[t]: touched = true
        if touched:
          eachTile(e, t):
            if not tileWant[t]:
              tileWant[t] = true
              more = true
  if frameShown.w > 0:
    # (a floating window shows only part of its picture: the tiles outside it are not drawn,
    # and keep what they had for when they come into sight)
    for ty in 0 ..< ny:
      for tx in 0 ..< nx:
        if not intersects(rect(tx * TileW, ty * BandH, TileW, BandH), frameShown):
          let t = ty * nx + tx
          tileWant[t] = false
          tileHash[t] = shownTiles[t]
  # the tiles to draw, in runs along each row of tiles; whole rows together
  for ty in 0 ..< ny:
    var tx = 0
    while tx < nx:
      let t = ty * nx + tx
      if tileWant[t]:
        var e = tx
        while e < nx and tileWant[ty * nx + e]: inc e
        let r = rect(tx * TileW, ty * BandH, min(fbW, e * TileW) - tx * TileW,
                     min(fbH, (ty + 1) * BandH) - ty * BandH)
        if result.len > 0 and r.x == 0 and r.w == fbW and result[^1].x == 0 and
           result[^1].w == fbW and result[^1].y + result[^1].h == r.y:
          result[^1].h += r.h
        else:
          result.add r
        tx = e
      else: inc tx

include gfxgpu

proc lentGone(): bool =
  ## The window's own pixels the last frame was drawn in are not there any
  ## more: the window was sized since (its events read while work went on;
  ## Windows makes its buffer anew then).
  fbSurface and (surfaceRelays.lockSurface == nil or surfaceRelays.lockSurface(fbW, fbH) != fbMem)

var
  cpuTakesWindow* = androidApp
    ## (0.99.63, from Qaws) A window the processor has drawn on is given to no graphics API any more (Android): after a loss of
    ## the GPU one frame by the processor was enough, and the app was drawn by it, slowly, from then on. While the GPU is
    ## started again nothing is drawn, the last picture stays; one that is the processor's is made anew (`freshWindow`).
proc gpuComing*(): bool

proc overlayNow*(r: Rect; body: proc ()) =
  ## What `body` draws, put at once over what is on the screen (in `r`,
  ## logical pixels) and shown -- in the middle of a frame, which is kept
  ## as it was: a box shown while the program works between frames. The
  ## next frame draws those rows again.
  if (fbMem == nil and not gpuOn) or fbW <= 0 or fbH <= 0: return
  if busyIsStill(): return              # (0.99.59: in the middle of a drawing pass: what it draws would be lost)
  busyStill()
  if not gpuOn and lentGone(): return
  presentWait()
  var saved: array[MaxLayers, seq[Cmd]]
  for l in 0 ..< MaxLayers:
    saved[l] = move(layers[l])
    layers[l] = @[]
  let aLen = arena.len
  let iLen = imgArena.len
  let pLen = pathArena.len
  let bLen = frameBitmaps.len
  let sLayer = curLayer
  let sClip = curClip
  let sClips = clipStack
  let sLayers = layerStack
  let sHash = frameHash
  let sFine = holdFine()
  let sScreen = screenRect
  curLayer = 0
  screenRect = rect(0, 0, fbW div max(1, pxScale), fbH div max(1, pxScale))
  curClip = intersect(r, screenRect)
  clipStack.setLen(0)
  layerStack.setLen(0)
  try:
    body()
    let dr = intersect(rect(r.x * pxScale, r.y * pxScale, r.w * pxScale, r.h * pxScale),
                       rect(0, 0, fbW, fbH))
    if gpuOn:
      gpuOverlay(dr)
      shownHash = 0
    elif cpuTakesWindow and gpuComing(): discard       # (0.99.63: the window kept free for the GPU)
    elif dr.w > 0 and dr.h > 0:
      bandClip = dr
      for c in layers[0]: discard rasterAt(c)
      bandClip = rect(0, 0, fbW, fbH)
      send(dr)
      refresh()
      forgetShown(dr)
      shownHash = 0
  finally:
    for l in 0 ..< MaxLayers: layers[l] = move(saved[l])
    arena.setLen(aLen)
    imgArena.setLen(iLen)
    pathArena.setLen(pLen)
    frameBitmaps.setLen(bLen)
    curLayer = sLayer
    curClip = sClip
    clipStack = sClips
    layerStack = sLayers
    frameHash = sHash
    (curFine, fineHeld) = sFine
    screenRect = sScreen

var drawingExtra = false
  ## (a window besides the program's own is drawn: no surface, no GPU)

type
  FrameState* = object
    ## Everything a frame's drawing keeps -- its commands, clips, layers --
    ## and its window's pixels and tiles: a window besides the program's own
    ## has one of its own, swapped in while it is drawn (`swapFrameState`).
    layers: array[MaxLayers, seq[Cmd]]
    arena: string
    imgArena: seq[uint32]
    pathArena: seq[float32]
    frameBitmaps: seq[Bitmap]
    clipStack: seq[Rect]
    layerStack: seq[tuple[layer: int, clip: Rect, fine: int]]
    curLayer: int
    curClip, screenRect: Rect
    clearColor: uint32
    frameHash, shownHash: uint64
    mirrorW: int
    noMirror: seq[int]
    fineGroups: seq[FineGroup]
    fineStack: seq[tuple[fine, layer, me: int; clip: Rect]]
    curFine, fineLayer: int
    fb: seq[uint32]
    fbMem: ptr UncheckedArray[uint32]
    fbSurface: bool
    fbW, fbH: int
    tileHash, shownTiles, tileSalt: seq[uint64]
    tilesX, tilesY: int
    extra*: bool              ## another window's (no surface, no GPU)

proc swapFrameState*(s: var FrameState) =
  ## Puts `s`'s drawing in place of the one going on, and the one going on
  ## into `s` (nothing copied): a frame of another window, drawn in the
  ## middle of this one.
  for l in 0 ..< MaxLayers: swap(s.layers[l], layers[l])
  swap(s.arena, arena)
  swap(s.imgArena, imgArena)
  swap(s.pathArena, pathArena)
  swap(s.frameBitmaps, frameBitmaps)
  swap(s.clipStack, clipStack)
  swap(s.layerStack, layerStack)
  swap(s.curLayer, curLayer)
  swap(s.curClip, curClip)
  swap(s.screenRect, screenRect)
  swap(s.clearColor, clearColor)
  swap(s.frameHash, frameHash)
  swap(s.shownHash, shownHash)
  swap(s.mirrorW, mirrorW)
  swap(s.noMirror, noMirror)
  swap(s.fineGroups, fineGroups)
  swap(s.fineStack, fineStack)
  swap(s.curFine, curFine)
  swap(s.fineLayer, fineLayer)
  swap(s.fb, fb)
  swap(s.fbMem, fbMem)
  swap(s.fbSurface, fbSurface)
  swap(s.fbW, fbW)
  swap(s.fbH, fbH)
  swap(s.tileHash, tileHash)
  swap(s.shownTiles, shownTiles)
  swap(s.tileSalt, tileSalt)
  swap(s.tilesX, tilesX)
  swap(s.tilesY, tilesY)
  var e = drawingExtra
  swap(s.extra, e)
  drawingExtra = e
  # (the buffer of our own moved: its pointer follows it)
  if not fbSurface and fb.len > 0: fbMem = cast[ptr UncheckedArray[uint32]](addr fb[0])
  if not s.fbSurface and s.fb.len > 0: s.fbMem = cast[ptr UncheckedArray[uint32]](addr s.fb[0])

proc framePicture*(): Bitmap =
  ## The window's pixels as last drawn (device pixels, 0xFFRRGGBB), for checks and screenshots
  ## the app takes of itself; nil before the first frame. (0.99.3) While the GPU draws: the
  ## frame drawn again by it and read back -- before, nil. (0.99.42) The last frame shown: one
  ## drawn while input waited, or one that asked to be drawn again, is passed over for the next
  ## -- `readFramePicture` asks for the next frame's whatever.
  busyStill()
  if gpuOn:
    let px = gpuPicture()
    if px.len == fbW * fbH and px.len > 0:
      result = newBitmap(fbW, fbH)
      for i in 0 ..< px.len: result.px[i] = px[i] or 0xFF000000'u32
      result.opaque = true
  elif fbMem != nil and fbW > 0 and fbH > 0 and not lentGone():
    result = newBitmap(fbW, fbH)
    for i in 0 ..< fbW * fbH: result.px[i] = fbMem[i] or 0xFF000000'u32
    result.opaque = true

iterator eachHook*[T](hooks: seq[T]): T =
  ## (0.99.59) What is in a list of hooks, one added by a hook as it runs too: a `for` over the list itself ends the
  ## app there (the first `toast` of a hook puts one in).
  var i = 0
  while i < hooks.len:
    yield hooks[i]
    inc i

var dropFrameHooks*: seq[proc () {.nimcall.}]
  ## (0.99.37) Run by `dropFrame` before the frame is let go of, its pixels still there
  ## (`framePicture`): `retroui/lastframe` keeps the window's picture then.

proc dropFrame*() =
  ## (0.99.37) The processor's frame let go of while nobody sees the window -- its pixels, and
  ## the buffer the window's driver lent for them where it can make another (X11's shared
  ## memory) --: the next frame shown is drawn whole, in a new one. The kit calls it a second
  ## after the window was hidden; between frames only. Nothing while the GPU draws (its frame
  ## is its own), nor where the system shows the window from the buffer it lent (Windows,
  ## macOS: kept).
  if gpuOn or fbMem == nil: return
  if fbSurface and surfaceRelays.dropSurface == nil: return
  presentWait()
  for hook in eachHook(dropFrameHooks): hook()
  if fbSurface: surfaceRelays.dropSurface()
  fb = @[]
  fbMem = nil
  fbSurface = false
  tilesX = 0

proc readScreenPixel*(x, y: int) =
  ## An eyedropper's color from anywhere in the window: asks for the pixel the
  ## screen shows at `x`, `y` (logical pixels, as on the screen -- not
  ## mirrored in an Arabic interface); it is read as the next frame is drawn,
  ## by the GPU or the CPU, and `screenPixelRead` gives it (0xFFRRGGBB) once
  ## `done`.
  screenPick = (true, false, x, y, 0'u32)

proc screenPixelRead*(): tuple[done: bool; color: uint32] =
  ## The pixel `readScreenPixel` asked for (0xFFRRGGBB), once a frame was shown.
  (screenPick.got, screenPick.c)

proc readFramePicture*() =
  ## (0.99.42) Asks for the picture of the next frame drawn -- shown whatever: not passed over
  ## because input waits or the frame asked to be drawn again, as `framePicture`'s last frame
  ## shown may have been. `framePictureRead` gives it once `done` (the frame after this one's
  ## code, at the latest). For a check, a screenshot an app takes of itself, a save.
  framePick = (true, false, nil)

proc framePictureRead*(): tuple[done: bool; picture: Bitmap] =
  ## (0.99.42) The picture `readFramePicture` asked for, once the frame was drawn.
  (framePick.got, framePick.pic)

proc framePictureWanted*(): bool = framePick.want
  ## (0.99.42) `readFramePicture` asked, and its frame not drawn yet (the kit: shown whatever).

proc takeScreenPixel(fb: ptr UncheckedArray[uint32]) =
  ## (the pixel asked for, from the CPU's frame just drawn)
  if not screenPick.want or fb == nil or fbW <= 0 or fbH <= 0: return
  let s = max(1, pxScale)
  let x = clamp(screenPick.x * s + s div 2, 0, fbW - 1)
  let y = clamp(screenPick.y * s + s div 2, 0, fbH - 1)
  screenPick = (false, true, screenPick.x, screenPick.y, 0xFF000000'u32 or (fb[y * fbW + x] and 0xFFFFFF'u32))

proc forgetBlurs(all = false) =
  ## (the blurs kept that were not on the screen in the last frames let go of: all of them)
  var gone: seq[uint64]
  for key, k in blurKept.mpairs:        # (not `pairs`: each blur's pixels copied, 0.99.22)
    if all or k.used + 1 < frameNo: gone.add key
  for key in gone:
    let k = addr blurKept[key]
    if k.tex != 0 and gpuOn:
      # (0.99.14: one the GPU made -- what was under it changed -- kept for the next of its size)
      if k.px.len == 0 and not all: fxGiveBack(Tex(k.tex), k.sw, k.sh, tkTarget)
      else: be.freeTexture(Tex(k.tex))
    blurKept.del key

proc trimDrawingAtRest*(deep = true) =
  ## (0.99.11, the kit calls it when the app rests: `restTrimMs`) What the screen does not show let
  ## go of: the blurs not on it, the pictures' textures not drawn in the last frame, the GPU's
  ## atlases back to their first size when they grew -- all made again if drawn again.
  ## `deep` false (0.99.16): only what the screen does not show -- the frame kept, the atlases and
  ## the blurs' spare textures stay for the next frame (`restDeepMs`).
  forgetBlurs()
  gpuTrimAtRest(deep)

var
  cpuFirstDone = false
  gpuStartDue = false                  # (the next present starts the GPU: drawn whole, never passed over)
  gpuStartNext* = false
    ## (0.99.27) The first frame was shown by the processor and the GPU starts with the next: the
    ## app's loop draws that one at once (`core`).
  gpuStartIn* = 1
    ## (0.99.63) ... in so many milliseconds.
  backTries = 0                        # (starts left after a loss, before the processor takes the window)
  freshTries = 0                       # (new windows asked for since the GPU last drew)
  freshAwaited = false

proc gpuComing*(): bool =
  ## (0.99.62) No GPU draws the frames yet, and one is about to: the processor shows an app's first, and those after a loss.
  not gpuOn and gpuWanted != gmCpu and (gpuStartDue or gpuStartNext or gpuRetryIn > 0)

proc startAgainIn(ms: int) =
  ## (the GPU tried with the next frame, which the app's loop draws in `ms`)
  gpuTried = false
  gpuStartDue = true
  gpuStartNext = true
  gpuStartIn = ms

proc windowAway(): bool =
  ## (0.99.63) There is no window now: the app is in the background, its picture on the way to another.
  cpuTakesWindow and windowRelays.nativeWindow != nil and windowRelays.nativeWindow().a == nil

proc cpuFirstNow(): bool =
  ## (0.99.27) The first frame of an app drawn by the GPU shown by the processor while the GPU
  ## starts -- once, in an X11 window (the window takes the GPU's surface after it; Android's
  ## does not let go of the processor's hold without a private call, Windows' and macOS' are not
  ## measured). RETRO_CPU_FIRST=0: the GPU's from the first frame, as before.
  if cpuFirstDone: return false
  cpuFirstDone = true
  if getEnv("RETRO_CPU_FIRST") == "0" or windowRelays.nativeWindow == nil: return false
  windowRelays.nativeWindow().kind == "x11"

proc present*(devW, devH: int; force: bool): bool =
  ## Rasterize and show the frame. Nothing happens -- not even a driver
  ## call -- when the frame is the one already on screen; otherwise only
  ## the tiles that changed are drawn and sent.
  busyStill()                           # (0.99.59: an emoji unpacked in here showed the busy box over half a frame)
  presentedDraw = drawCount
  screenWaited = 0
  resolveFine()
  if not force and not gpuStartDue and frameHash == shownHash and devW == fbW and devH == fbH and
     not screenPick.want and not framePick.want and frameShown == shownBefore:
    return false
  let waitAt = getMonoTime()
  presentWait()                         # (the last frame put before this one is drawn: 0.99.1)
  screenWaited = float((getMonoTime() - waitAt).inMicroseconds) / 1000
  var force = force
  if blurKept.len > 0: forgetBlurs()
  if devW != fbW or devH != fbH:
    fbW = max(1, devW)
    fbH = max(1, devH)
    force = true
  if frameShown != shownBefore:
    # (the part shown changed: what comes into sight drawn)
    shownBefore = frameShown
    force = true
  # with the GPU when there is one (tried once -- again when it was lost --; the CPU's
  # framebuffer is then not needed)
  if gpuRetryIn > 0:
    dec gpuRetryIn
    if gpuRetryIn == 0: gpuTried = false
  if not drawingExtra and not gpuTried and gpuWanted != gmCpu and
     (gpuRelays.startGpu != nil or gpuRendererRelays != nil):
    if windowAway():
      # (0.99.63: nothing to start it on -- OpenGL's start ended the app here --; the window that comes has its frame drawn whole)
      gpuStartDue = true
      return false
    if cpuTakesWindow and freshTries < 3 and windowRelays.freshWindow != nil and windowRelays.freshWindow():
      if not freshAwaited: inc freshTries
      freshAwaited = true
      startAgainIn(50)
      return false
    freshAwaited = false
    if cpuFirstNow():
      # (0.99.27: the first frame shown by the processor -- on Xvfb 49 ms after the start where
      # OpenGL's came at 77, 66 where Vulkan's came at 97 --, the GPU started for the next, asked
      # for at once: `gpuStartNext`)
      gpuStartNext = true
      gpuStartDue = true
    elif (gpuStartDue = false; startGpu()):
      backTries = 0
      freshTries = 0
      fb = @[]
      fbMem = nil
      fbSurface = false
      force = true
    elif backTries > 0:
      # (0.99.63: just lost -- its window may be on the way from one surface to another --: tried again, the processor kept off it)
      dec backTries
      startAgainIn(80)
      return false
  if gpuOn and not drawingExtra:
    if not be.ready():
      return false                  # (no surface now: in the background -- the backend's, 0.99.5)
    var shown = false
    if gpuLoseAsked:
      # (0.99.62: taken as lost, for a test: what a loss does, from here on)
      gpuLoseAsked = false
      gpuLosses = min(gpuLosses, 1)
    elif gpuPresent(force, shown):
      # (0.99.7: something held back for the next frame -- `gpuUploadBudget` --: that frame is
      # compared tile by tile, not passed over as the same)
      shownHash = if gpuDeferred.len > 0: 0'u64 else: frameHash
      return shown
    # (the context or the window's surface was lost -- a floating window's picture moved to its
    # own surface --: the CPU draws this frame, and the GPU is started again a few frames on;
    # three losses in a row, and the CPU draws from then on)
    guardOff()                     # (a loss is not a crash: not counted -- 0.99.7)
    stopGpu()
    force = true
    if gpuLosses < 3:
      inc gpuLosses
      if cpuTakesWindow:
        # (0.99.63: no frame by the processor: it would have the window for good)
        backTries = 12
        startAgainIn(1)
        return false
      gpuRetryIn = 8
    else: gpuWhyNot = "its context was lost three times in a row"
  # the window's own pixels when the driver lends them (nothing copied on
  # the way to the screen), else a buffer of our own
  let lent = if unitPx == 1 and surfaceRelays.lockSurface != nil and surfaceWanted and
                not drawingExtra and not transparentFrame and framePresenter == nil:
               surfaceRelays.lockSurface(fbW, fbH)
             else: nil
  if lent != nil:
    if not fbSurface or lent != fbMem:
      force = true                    # (a new buffer: all of it drawn)
    fbMem = lent
    fbSurface = true
    if fb.len > 0: fb = @[]
  else:
    if fbSurface or fb.len != fbW * fbH:
      # (back from the GPU or the window's buffer: one of our own, all of
      # it drawn)
      fbSurface = false
      fb.setLen(fbW * fbH)
      tilesX = 0
      force = true
    fbMem = cast[ptr UncheckedArray[uint32]](addr fb[0])
  cpuFrame = true
  tileRuns(force, frameRuns)
  cpuFrame = false
  template runs: untyped = frameRuns
  let nx = tilesX
  let ny = tilesY
  let n = nx * ny
  for b in frameBitmaps: b.dirty = rect(0, 0, 0, 0)
  # texts made ready on this thread (shaping and the glyph cache are not
  # shared), then the tiles drawn -- on all the cores when they are many --
  # then sent
  inc frameNo
  glyphsMadeKinds = 0              # (0.99.17: this frame's glyphs made, counted afresh)
  prepGlyphs.setLen(0)
  trimEmoji()
  prepSpans.setLen(0)
  frameMaskN = 0
  if runs.len > 0:
    for l in 0 ..< MaxLayers:
      for i in 0 ..< layers[l].len:
        template c: untyped = layers[l][i]
        case c.kind
        of ckPixIcon, ckVText, ckSysText:
          # (only what is in the tiles drawn)
          let d = cmdDev[l][i]
          var inside = false
          for r in runs:
            if intersects(r, d):
              inside = true
              break
          if c.kind == ckVText:
            c.mag = 0
            if inside: prepVText(c)
          elif not inside: discard
          elif c.kind == ckPixIcon:
            when not noPixIcons: prepPixIcon(c)
          elif sysRunsOn():
            # (the platform's text made into pixels here, on this thread)
            discard sysRunOf(arena[c.a ..< c.a + c.b], c.size, c.flags)
        else: discard
  template items: untyped = bandItems
  items.setLen(0)
  var area = 0
  for r in runs:
    var y = r.y
    area += r.w * r.h
    while y < r.y + r.h:
      let h = min(BandH, r.y + r.h - y)
      items.add rect(r.x, y, r.w, h)
      y += h
  # the commands that reach into each row of tiles drawn, in order (a band
  # then goes through its own, not through every command of the frame)
  if items.len > 0:
    if bandCmds.len < ny: bandCmds.setLen(ny)
    if bandWanted.len < ny: bandWanted.setLen(ny)
    for ty in 0 ..< ny: bandWanted[ty] = false
    for it in items:
      bandWanted[it.y div BandH] = true
      bandCmds[it.y div BandH].setLen(0)
    for l in 0 ..< MaxLayers:
      for i in 0 ..< layers[l].len:
        let b = cmdDev[l][i]
        if b.w <= 0 or b.h <= 0: continue
        for ty in max(0, b.y div BandH) .. min(ny - 1, (b.y + b.h - 1) div BandH):
          if bandWanted[ty]: bandCmds[ty].add (uint32(l) shl 28) or uint32(i)
  template sys: untyped = bandSys
  sys.setLen(items.len)
  if profOn:
    profCount("CPU pixels drawn", area)
    profCount("CPU bands", items.len)
  let tDraw = profBegin("CPU: draw")
  let drawFrom = getMonoTime()
  # (in phases: up to each blur or mask end in the tiles drawn, then it)
  phaseKeys.setLen(0)
  for (l, i) in barriers:
    for r in runs:
      if intersects(r, cmdDev[l][i]):
        phaseKeys.add (uint32(l) shl 28) or uint32(i)
        break
  itemPos.setLen(items.len)
  for i in 0 ..< items.len:
    sys[i] = false
    itemPos[i] = 0
  cpuMasks.setLen(0)
  for ph in 0 .. phaseKeys.len:
    phaseHi = if ph < phaseKeys.len: phaseKeys[ph] else: high(uint32)
    phaseFirst = ph == 0
    if items.len >= 2 and area >= ParallelMinPx and threadCount() > 1:
      inParallel = true
      # (the bands and their answers are globals: the closure holds nothing,
      # so it is not made anew for every frame)
      parallelFor(items.len, proc (lo, hi: int) =
        for i in lo ..< hi:
          if drawRegion(bandItems[i], bandItems[i].y div BandH, i): bandSys[i] = true,
        keepAlive = false)
      inParallel = false
    else:
      for i in 0 ..< items.len:
        if drawRegion(items[i], items[i].y div BandH, i): sys[i] = true
    if ph < phaseKeys.len:
      let k = phaseKeys[ph]
      let l = int(k shr 28)
      let i = int(k and 0xFFFFFFF'u32)
      if barrierDraw != nil: barrierDraw(layers[l][i], cmdDev[l][i])
  phaseHi = high(uint32)
  phaseFirst = true
  profEnd("CPU: draw", tDraw)
  if area > 4096:
    # (what a pixel costs this machine to draw, lately: what moving a scrolled view's is weighed
    # against)
    let ns = float((getMonoTime() - drawFrom).inNanoseconds) / float(area)
    drawNsPx = if drawNsPx <= 0: ns else: drawNsPx * 0.9 + ns * 0.1
  var hasSys = false
  for v in sys: hasSys = hasSys or v
  takeScreenPixel(fbMem)              # (an eyedropper's, from the frame as drawn)
  if framePick.want and fbMem != nil:
    # (0.99.42: `readFramePicture`'s, from the frame as drawn)
    var pic = newBitmap(fbW, fbH)
    for i in 0 ..< fbW * fbH: pic.px[i] = fbMem[i] or 0xFF000000'u32
    pic.opaque = true
    framePick = (false, true, pic)
  let tSend = profBegin("CPU: send")
  if (runs.len > 0 or scrollSends.len > 0) and not hasSys and not fbSurface and not transparentFrame and
     framePresenter != nil and presentWithApi(runs, scrollSends):
    discard                            # (0.99.1: shown through Vulkan)
  elif (runs.len > 0 or scrollSends.len > 0) and not hasSys and not fbSurface and not transparentFrame and
     presentAsync(runs, scrollSends):
    discard                            # (0.99.1: put by the compositor thread)
  else:
    if framePresenter != nil and (runs.len > 0 or scrollSends.len > 0):
      discard framePresenter(nil, 0, 0, [], false)   # (the driver shows this one)
    for r in runs: send(r)
    for r in scrollSends: send(r)      # (a view's pixels moved: sent, not drawn)
    if hasSys: drawSysTexts(runs)
    if runs.len > 0 or scrollSends.len > 0: refresh()
  for t in 0 ..< n: shownTiles[t] = tileHash[t]
  profEnd("CPU: send", tSend)
  shownHash = frameHash
  result = runs.len > 0 or scrollSends.len > 0

{.pop.}

var pictureBuf: seq[uint32]          ## (`pictureOf`'s pixels, kept for the next)

proc pictureOnGpu*(body: proc (); into: Bitmap = nil; area = Rect(); scale = 1.0): Bitmap =
  ## (0.99.52) What `body` draws -- where it would be in the window, all of it -- made by the GPU into a
  ## picture of the window, device pixels, held by the GPU alone: no pixel made by the processor, none
  ## sent. Drawn like any other bitmap (`drawBitmap`, `drawBitmapMesh`): a page
  ## that curls as it turns, a view that shrinks into its card, a still page drawn as one picture while
  ## something moves over it. Any app, wherever the GPU draws (0.99.53: Metal, Direct3D, WebGPU, WebGL and OpenGL
  ## ES 2 too). nil while the processor draws -- `pictureOf` then --, and in the first frame after the window's size
  ## changed. `into`: one made before, drawn again in its place, its texture used again.
  ##
  ## `area` (0.99.61): only that part of the window (logical pixels; none given: all of it), the picture as big as it.
  ## `scale`: the picture that much of its size, 0.1 to 1 -- at 0.5 a quarter of the memory: a page behind another, one
  ## that moves, a cover. It is drawn small part by part, no texture of the window's size made on the way, and every
  ## line and letter of it counts; drawn larger again it is read smoothly. Its pixels are its own: `b.w` x `b.h`,
  ## `area` times the screen's pixels a unit times `scale` -- what `drawBitmapMesh`'s `tex` counts in. (A blur or a rounded
  ## clip in `body` needs what is round it: the window is drawn whole aside for a moment then.)
  ##
  ## It is gone when the GPU's memory is short, the GPU was lost, or it was not drawn for some 120
  ## frames (`gpuKeep(b)` keeps it all the same): `gpuHolds(b)` says; make it again then. Done with one, `gpuLetGo(b)`.
  let part = if area.w > 0 and area.h > 0: intersect(area, screenRect) else: screenRect
  if part.w <= 0 or part.h <= 0: return nil
  if not gpuOn or fbW <= 0 or fbH <= 0 or transparentFrame: return nil
  # (a window just turned or sized: the GPU's frame is of the size before till one was shown -- not now)
  if abs(fbW - screenRect.w * pxScale) >= max(1, pxScale) or abs(fbH - screenRect.h * pxScale) >= max(1, pxScale): return nil
  presentWait()
  var saved: array[MaxLayers, seq[Cmd]]
  for l in 0 ..< MaxLayers:
    saved[l] = move(layers[l])
    layers[l] = @[]
  let aLen = arena.len
  let iLen = imgArena.len
  let pLen = pathArena.len
  let bLen = frameBitmaps.len
  let sLayer = curLayer
  let sClip = curClip
  let sClips = clipStack
  let sLayers = layerStack
  let sMasks = maskOpen
  let sHash = frameHash
  let sFine = holdFine()
  curLayer = 0
  curClip = screenRect          # (all of it recorded: a blur in `area` reads what is round it)
  clipStack.setLen(0)
  layerStack.setLen(0)
  maskOpen.setLen(0)
  try:
    body()
    let b = if into != nil: into else: Bitmap()
    busyStill()
    # (right to left it lies across the window, as all that is drawn)
    let at = onScreenRect(part)
    let dev = if part == screenRect: rect(0, 0, fbW, fbH)
              else: intersect(rect(at.x * pxScale, at.y * pxScale, at.w * pxScale, at.h * pxScale), rect(0, 0, fbW, fbH))
    if dev.w > 0 and dev.h > 0 and gpuDrawnInto(b, dev, clamp(scale, 0.1, 1.0)): result = b
  finally:
    for l in 0 ..< MaxLayers: layers[l] = move(saved[l])
    arena.setLen(aLen)
    imgArena.setLen(iLen)
    pathArena.setLen(pLen)
    frameBitmaps.setLen(bLen)
    curLayer = sLayer
    curClip = sClip
    clipStack = sClips
    layerStack = sLayers
    maskOpen = sMasks
    frameHash = sHash
    (curFine, fineHeld) = sFine

proc pictureOf*(r: Rect; body: proc (); back = Color()): Bitmap =
  ## What `body` draws in `r` -- the window's logical pixels: kit controls laid out there, text,
  ## shapes, as they would be on the screen -- made into a picture of `r` (device pixels)
  ## instead of being shown: controls inside a picture of your own, an effect over them, a
  ## canvas's still layer. Where nothing was drawn it is clear (`back` with alpha: that color
  ## behind instead). `r` may reach past the window (a picture taller than it). Controls in it
  ## take the pointer and the keys at `r` as usual: draw the picture where they are. Drawn by the CPU, whatever draws the window; the system's own
  ## fonts are left out, and a frosted surface in it blurs only what is in it.
  presentWait()
  let s = max(1, pxScale)
  let x0 = max(0, r.x)
  let y0 = max(0, r.y)
  let bw = (r.x + r.w) * s
  let bh = (r.y + r.h) * s
  result = newBitmap(max(1, r.w * s), max(1, r.h * s))
  if r.w <= 0 or r.h <= 0 or bw <= 0 or bh <= 0: return
  # (the frame's drawing so far put aside, as `overlayNow` does)
  var saved: array[MaxLayers, seq[Cmd]]
  for l in 0 ..< MaxLayers:
    saved[l] = move(layers[l])
    layers[l] = @[]
  let aLen = arena.len
  let iLen = imgArena.len
  let pLen = pathArena.len
  let bLen = frameBitmaps.len
  let sLayer = curLayer
  let sClip = curClip
  let sClips = clipStack
  let sLayers = layerStack
  let sMasks = maskOpen
  let sHash = frameHash
  let sFine = holdFine()
  let sScreen = screenRect
  let sMem = fbMem
  let sW = fbW
  let sH = fbH
  let sRuns = frameRuns
  let sMirror = mirrorW
  # (right to left: mirrored inside `r`, not across the window -- else it is drawn outside it)
  if mirrorW > 0: mirrorW = 2 * r.x + r.w
  curLayer = 0
  screenRect = rect(0, 0, r.x + r.w, r.y + r.h)
  curClip = r
  clipStack.setLen(0)
  layerStack.setLen(0)
  maskOpen.setLen(0)
  try:
    body()
    busyStill()
    let dr = rect(x0 * s, y0 * s, bw - x0 * s, bh - y0 * s)
    pictureBuf.setLen(bw * bh)
    fbMem = cast[ptr UncheckedArray[uint32]](addr pictureBuf[0])
    fbW = bw
    fbH = bh
    frameRuns = @[dr]
    proc pass(clear: uint32) =
      for y in dr.y ..< dr.y + dr.h:
        let row = cast[ptr UncheckedArray[uint32]](addr fbMem[y * fbW + dr.x])
        for x in 0 ..< dr.w: row[x] = clear
      bandClip = dr
      cpuMasks.setLen(0)
      for l in 0 ..< MaxLayers:
        for c in layers[l]:
          if c.kind in {ckBlur, ckMaskSave, ckMaskCut}:
            let d = intersect(intersect(devBox(c), rect(c.clip.x * s, c.clip.y * s, c.clip.w * s,
                                                         c.clip.h * s)), dr)
            if d.w > 0 and d.h > 0 and barrierDraw != nil: barrierDraw(c, d)
          else: discard rasterAt(c)
      bandClip = rect(0, 0, fbW, fbH)
    let ox = (x0 - r.x) * s
    let oy = (y0 - r.y) * s
    if back.a == 255:
      pass(pack(back) or 0xFF000000'u32)
      for y in 0 ..< dr.h:
        let src = cast[ptr UncheckedArray[uint32]](addr fbMem[(dr.y + y) * fbW + dr.x])
        let dst = cast[ptr UncheckedArray[uint32]](addr result.px[(oy + y) * result.w + ox])
        for x in 0 ..< dr.w: dst[x] = src[x] or 0xFF000000'u32
      result.opaque = true
    else:
      # (drawn on black and on white: how much the two differ is how clear each pixel is)
      pass(0xFF000000'u32)
      var dark = newSeq[uint32](dr.w * dr.h)
      for y in 0 ..< dr.h:
        copyMem(addr dark[y * dr.w], addr fbMem[(dr.y + y) * fbW + dr.x], dr.w * 4)
      pass(0xFFFFFFFF'u32)
      let ba = int(back.a)
      for y in 0 ..< dr.h:
        let onWhite = cast[ptr UncheckedArray[uint32]](addr fbMem[(dr.y + y) * fbW + dr.x])
        let onBlack = cast[ptr UncheckedArray[uint32]](addr dark[y * dr.w])
        let dst = cast[ptr UncheckedArray[uint32]](addr result.px[(oy + y) * result.w + ox])
        for x in 0 ..< dr.w:
          let k = onBlack[x]
          let w = onWhite[x]
          if ((k xor w) and 0xFFFFFF'u32) == 0:
            dst[x] = k or 0xFF000000'u32          # (the same on both: nothing shows through)
            continue
          var diff = 0
          for sh in [16, 8, 0]:
            diff += int((w shr sh) and 255) - int((k shr sh) and 255)
          var a = clamp(255 - (diff + 1) div 3, 0, 255)
          var px = 0'u32
          if a > 0:
            for sh in [16, 8, 0]:
              px = px or (uint32(clamp(int((k shr sh) and 255) * 255 div a, 0, 255)) shl sh)
          if ba > 0 and a < 255:
            # (the color asked for behind what is clear)
            let t = ba * (255 - a) div 255
            var q = 0'u32
            for sh in [16, 8, 0]:
              let bc = int(if sh == 16: back.r elif sh == 8: back.g else: back.b)
              let pc = int((px shr sh) and 255)
              let na = a + t
              q = q or (uint32(if na > 0: (pc * a + bc * t) div na else: 0) shl sh)
            px = q
            a = a + t
          dst[x] = (uint32(a) shl 24) or px
      result.opaque = false
    changed(result)
  finally:
    mirrorW = sMirror
    fbMem = sMem
    fbW = sW
    fbH = sH
    frameRuns = sRuns
    for l in 0 ..< MaxLayers: layers[l] = move(saved[l])
    arena.setLen(aLen)
    imgArena.setLen(iLen)
    pathArena.setLen(pLen)
    frameBitmaps.setLen(bLen)
    curLayer = sLayer
    curClip = sClip
    clipStack = sClips
    layerStack = sLayers
    maskOpen = sMasks
    frameHash = sHash
    (curFine, fineHeld) = sFine
    screenRect = sScreen

template offscreen*(r: Rect; body: untyped): Bitmap =
  ## `pictureOf` as a block: `let pic = offscreen(r): button("Play")` -- what the block draws
  ## in `r` made into a picture of its own instead of shown. `r` may be larger than the window:
  ## a whole report or a long list in one picture, to save or share.
  pictureOf(r, proc () = body)

var roundedKept: Table[string, tuple[version: int; w, h, s: int; pic: Bitmap]]
  ## (0.99.35: `roundedOnce`'s pictures, by their keys)

proc roundedOncePic(key: string; version: int; r: Rect; draw: proc ()): Bitmap =
  let s = max(1, pxScale)
  roundedKept.withValue(key, k):
    if k.version == version and k.w == r.w and k.h == r.h and k.s == s: return k.pic
  result = pictureOf(r, draw)
  if roundedKept.len > 256: roundedKept.clear()
  roundedKept[key] = (version, r.w, r.h, s, result)

template roundedOnce*(r: Rect; corner: float; key: string; version: int; body: untyped) =
  ## (0.99.35) What `body` draws in `r` made a picture once -- off the screen, by the CPU
  ## (`pictureOf`) -- and from then on shown as that picture with its corners rounded `corner`:
  ## again only when `version`, `r`'s size or the scale changed. One picture in a mask: the GPU
  ## rounds it by its shader as it draws it, nothing under its corners copied and put back each
  ## frame, as a card of text and pictures in `masked` is. For a card that only shows (a ticket, a
  ## poster with its title): what takes input in it would be a picture. `key` tells it apart.
  drawBitmap(r, roundedOncePic(key, version, r, proc () = body), corner)

proc forgetRoundedOnce*() =
  ## (0.99.35) `roundedOnce`'s pictures let go of: made again as they are drawn.
  roundedKept.clear()

proc dropDrawingCaches*(keptToo = true) =
  ## What drawing keeps to be fast and can make again -- rendered glyphs,
  ## magnified icons, the system's text as pictures, buffers of the last
  ## frames; with the GPU its textures of pictures, its blurs' and the kept
  ## frame (0.89) -- let go of (the device short of memory, the app in the
  ## background). Between frames only. `keptToo` (0.99.61): the pictures the app keeps on the GPU, `gpuKeep`, too.
  forgetGlyphs()
  frameMasks = @[]
  frameMaskN = 0
  prepGlyphs = @[]
  prepSpans = @[]
  hdArts.clear()
  sysRuns.clear()
  scratch = @[]
  bandCmds = @[]
  bandItems = @[]
  bandSys = @[]
  frameRuns = @[]
  itemPos = @[]
  phaseKeys = @[]
  blurTmp = @[]
  forgetBlurs(all = true)
  blurXs = @[]
  tileWant = @[]
  for l in 0 ..< MaxLayers: cmdDev[l] = @[]
  # (this thread's buffers for a shape at a time, as big as the biggest drawn: a gradient
  # filling a big picture left them its size)
  pathRaster = default(Raster)
  pathCover = default(Mask)
  roundBuf = @[]
  bitmapCols = @[]
  trimGpuCaches(keptToo)      # (and the GPU's: the pictures' textures, the blurs', the kept frame)

proc stampOf*(b: Bitmap): uint64 =
  ## A number that changes whenever `changed(b)` is called (0 for nil):
  ## lets code that keeps a drawing (a canvas) tell when a picture it draws
  ## was edited.
  if b == nil: 0'u64 else: b.stamp

proc drawingMemory*(): seq[tuple[what: string; bytes: int64]] =
  ## (0.99.14, `memwatch.memoryFacts`) What the drawing holds, by part: the frame's pixels on the
  ## CPU, the glyphs drawn and kept, and on the GPU its atlases, the pictures' textures, the
  ## blurs, the frame kept and a frame's vertices -- what they hold, not what the GPU's driver
  ## keeps for them (on a phone the GPU's memory is the driver's share of the program's).
  result.add ("frame's pixels (CPU)", int64(fb.len) * 4)
  result.add ("glyphs drawn", int64(maskBytes))
  # (0.99.49: what the frame is made of -- its commands, its words, its shapes' points)
  var cmds = 0
  for l in layers: cmds += l.capacity
  result.add ("frame's commands and shapes", int64(cmds) * sizeof(Cmd) + arena.capacity +
              int64(imgArena.capacity + pathArena.capacity) * 4)
  var atl = 0'i64
  if maskAtlas.tex != Tex(0): atl += int64(maskAtlas.size) * maskAtlas.size
  if colorAtlas.tex != Tex(0): atl += int64(colorAtlas.size) * colorAtlas.size * 4
  # (0.99.15: their next sizes, made ahead as they filled)
  if maskAtlas.ahead != Tex(0): atl += int64(min(maskAtlas.size * 2, maskAtlas.most)) ^ 2
  if colorAtlas.ahead != Tex(0): atl += int64(min(colorAtlas.size * 2, colorAtlas.most)) ^ 2 * 4
  result.add ("GPU atlases", atl)
  var pics = 0'i64
  for e in texCache.values:
    if not e.outside:
      for t in e.tiles:
        if t.page < 0:
          pics += (case e.etc2
                   of 1: int64(t.w) * t.h div 2
                   of 2: int64(t.w) * t.h
                   else: int64(t.w) * t.h * (if e.packed: 2 else: 4))
  result.add ("GPU pictures", pics)
  var pages = 0'i64
  for a in picPages:
    if a.tex != Tex(0): pages += int64(a.size) * a.size * (if a.fmt == tkRgb565: 2 else: 4)
  result.add ("GPU pages of small pictures", pages)
  var blurs = 0'i64
  for k in blurKept.values:
    if k.tex != 0: blurs += int64(k.sw) * k.sh * 4
  for s in fxSpare: blurs += int64(s.w) * s.h * 4
  result.add ("GPU blurs", blurs)
  result.add ("GPU frame kept", int64(keptW) * keptH * 4 + int64(moveW) * moveH * 4)
  result.add ("GPU vertices", int64(max(verts.len, lastVerts.len)) * sizeof(Vtx))

proc drawingTextures*(): seq[tuple[what: string; n: int]] =
  ## (0.99.17, `memwatch.memoryFacts`) How many textures the drawing holds, by part -- beside the
  ## GPU API's own count of them ("68 textures": which are whose).
  var atl = 0
  for t in [maskAtlas.tex, colorAtlas.tex, maskAtlas.ahead, colorAtlas.ahead]:
    if t != Tex(0): inc atl
  result.add ("atlases", atl)
  var pics = 0
  for e in texCache.values:
    if not e.outside:
      for t in e.tiles:
        if t.page < 0: inc pics
  result.add ("pictures (their tiles)", pics)
  var pages = 0
  for a in picPages:
    if a.tex != Tex(0): inc pages
  result.add ("pages of small pictures", pages)
  var kept = 0
  for k in blurKept.values:
    if k.tex != 0: inc kept
  result.add ("blurs kept", kept)
  result.add ("blurs' spares", fxSpare.len)
  result.add ("frame kept", (if keptW > 0: 1 else: 0) + (if moveW > 0: 1 else: 0))
