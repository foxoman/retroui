# (included by gfx.nim) The frame drawn with OpenGL ES 2 / OpenGL 2.1.
#
# Every drawing command becomes rectangles: fills of a color, glyphs and
# shapes from a texture of masks (made on the CPU by the same code that
# draws them there, so the text looks the same), icons from a texture of
# pictures, photos and other bitmaps from textures of their own (only what
# changed is sent again), patterns (the 3.1 dither, a selection's marching
# ants) worked out by the shader. As on the CPU, only the tiles whose
# drawing changed are drawn again (see `gpuPresent`), and nothing at all
# when nothing did.
## Frames drawn with the GPU (gfxgpu, included by `gfx`): `setGpuMode`
## chooses it, `drawnWithGpu` tells whether it is in use.

import glapi, gpubackend, gpushaders
export GpuApi
import uirelays/target   # (androidApp: an APK, not a program in Termux)

type
  GpuMode* = enum
    ## How frames are drawn (`setGpuMode`).
    gmAuto = "Automatic"       ## with the GPU when it is a real one, else the CPU
    gmGpu = "GPU"              ## with the GPU when there is one (even a software one)
    gmCpu = "CPU"              ## on the CPU, always

  AtlasEntry = tuple[x, y, w, h: int32]

  Atlas = object
    ## Small pictures (glyphs' masks, icons) in one texture, packed by a skyline: the top of
    ## what is taken, in segments across; a picture goes where it is lowest. Full, the texture
    ## is made twice as big (to `most`), then emptied.
    tex: Tex
    size: int                  ## its side now
    most: int                  ## ... at most
    fmt: TexKind
    sky: seq[tuple[x, y, w: int]]   ## the skyline, left to right, all of the width
    map: Table[uint64, AtlasEntry]
    ahead: Tex                 ## (0.99.15) its next size, made between frames as it filled
    limit: int                 ## (0.99.56) the app's (`gpuAtlasMost`) it was made for
    noRoom: bool               ## ... the GPU had no memory for a bigger one: none asked for again
    wiped, busy: int           ## ... emptied in this window frame; frames running it was, too often
    running: int               ## (0.99.57) ... frames running it was at all

  TexTile = object
    tex: Tex
    x, y, w, h: int            ## where it is in its picture
    linear: bool
    fromFoot: bool             ## (0.99.52) its rows from the bottom, as the renderer draws them (`pictureOnGpu`)
    page: int = -1             ## (0.99.21) a page of small pictures it is in (`picPages`), -1 none:
    ox, oy: int                ## ... and where in it (a pixel round it, its edges' own: its
                               ## pictures share one texture, one batch -- a list of covers one draw)

  TexEntry = object
    tiles: seq[TexTile]
    w, h: int
    whole: uint64              ## the bitmap's version (all of it) the texture has
    outside: bool              ## a texture of other code's (`gpuShowTexture`): not given back here
    stamp: uint64              ## ... and its last change
    used: int                  ## the frame it was last drawn in
    packed: bool               ## (0.99.1) two bytes a pixel: a bfRgb565 or bfAlpha8 picture's
    etc2: int8                 ## (0.99.22) held as ETC2 on the GPU: 1 opaque (half a byte a pixel),
                               ## 2 with alpha (a byte)
    soft: bool                 ## (0.99.59) drawn between its pixels: its clear ones along what shows have that's color
    straight: bool             ## (0.99.61) `pictureOnGpu`'s, drawn into it at once (its colours read the other way round)
    small: bool                ## ... made smaller than it is drawn: read between its pixels, larger too
    changes: int               ## (0.99.21) its changes sent while it is in a page: past a few, a
                               ## texture of its own

const
  ModeSolid = 0'u8
  ModeMask = 1'u8
  ModeColor = 2'u8
  ModeBitmap = 3'u8
  ModeChecker = 4'u8
  ModeAnts = 5'u8
  ModeChecker2 = 6'u8
  ModeDisc = 7'u8      ## (0.99.9: a disc or a ring by its distance from its middle: `uv` its
                       ## middle (0.99.12), mode's bytes its hole and its radius)
  ModeRound = 8'u8     ## (0.99.11: a rectangle with rounded corners, its frame, its soft edge --
                       ## `uv` its middle, `shape` its half sizes, its corners, its frame's width
                       ## or its blur; mode's byte smooth 1, frame 2, soft 4, hollow 8)
  ModeLine = 9'u8      ## (0.99.11: a thick line -- `uv` its middle, `shape` its half length, half
                       ## width and its way's cos and sin)
  ModeArc = 10'u8      ## (0.99.11: an arc -- `uv` its middle; `shape` its radius, half width, half
                       ## turn and its middle's angle; mode's byte its round ends)
  ModeBitmapRound = 11'u8  ## (0.99.11: a picture in a mask's rounded corners -- `shape` the mask's
                           ## middle and half sizes, mode's bytes a squircle's and its corners'
                           ## radius in sixteenths of a pixel)
  ModePath = 12'u8     ## (0.99.36: a shape's tile of 16 x 16 pixels, its coverage the shader's --
                       ## `uv` its record in the colour atlas, `shape` the tile's top left and a
                       ## texel's width there; mode's byte its edges: `coverQuad`)
  AtlasMaskSize = 1024        ## the atlases' sides to start with ...
  AtlasColorSize = 512
  AtlasMaskMost = 4096         ## ... and at most, where the app says nothing (`gpuAtlasMost`)
  AtlasColorMost = 2048
  MaxParts = 8                 ## rectangles a frame's change is drawn in
  QuadsPerDraw = 16384         ## rectangles a draw call takes at most (16-bit indices: 65,536 corners)

var
  gpuThreadId = -1             # (the thread the GPU draws on: its filters there only)
  be: GpuBackend               ## the GPU's API frames are drawn with (0.99.5: `gpubackend`)
  gpuCaps: GpuInfo             ## ... what it says of itself
  gpuNoDevice = false          # (auto: no graphics device found, OpenGL not tried)
  gpuWanted = gmAuto
  gpuOn: bool                  ## frames drawn with OpenGL now
  gpuTried: bool               ## a start was tried (again when the mode changes)
  gpuGen = -1
  gpuCrashed: bool             ## the last run stopped while starting the GPU
  gpuTextureBudget* = 160 * 1024 * 1024
    ## The pictures' textures kept on the GPU at most (bytes): past it the
    ## least recently drawn are given back at once (not only those not
    ## drawn for a while) -- a viewer flicking through photos keeps a few.
    ## 1.5% of the device's memory, 32 to 160 MB (0.99.11: 160 everywhere before).
  gpuGuardPath*: string
    ## A file that is there while the GPU is being started and for the first
    ## frames: found at the next start, it says that run crashed there, and
    ## frames are drawn on the CPU (set by the app's start). (0.99.7) It counts such starts for each
    ## API: an API is passed over for the next only once it stopped the app `gpuStartTries` times
    ## running -- a crash that was not its doing does not take the GPU away.
  gpuStartTries* = 2
    ## (0.99.7) How many starts running with an API that stopped the app (before a frame was
    ## shown and 3 seconds went by) before that API is passed over for the next.
  gpuFramesOk: int
  gpuStartedAt: MonoTime            # (when the API that draws started: 3 s, then it holds)
  guardFails: array[GpuApi, int]    # (each API's starts that stopped the app, running)
  slowStarts = 0                    # (0.99.60: this many starts more by the processor, faster here when tried: `cpuInstead`)
  guardStarting = -1                # (the API being started now, as the guard says: -1 none)
  gpuLosses: int               ## (times the GPU was lost: tried again, three times at most)
  gpuRetryIn: int              ## (frames until it is tried again)
  maskAtlas, colorAtlas: Atlas
  asideMask, asideColor: Tex   ## (a mask or a picture too big for its atlas, drawn now from a texture of its own)
  atlasMark = 0                ## (0.99.56: goes up when what an atlas held is gone: a frame drawn from it before
                               ## cannot be drawn again, `gpuOverlay`)
  lastMark = 0                 ## ... as it was when the last frame shown was drawn
  texCache: Table[pointer, TexEntry]
  keptPics: Table[pointer, Bitmap]      ## (0.99.61: `gpuKeep`'s: held by the app's word, drawn or not)
  picPages: seq[Atlas]         ## (0.99.21) pages of small pictures: `TexTile.page`
  pageLive: seq[int]           ## ... the pictures in each (none: its texture given back)
  verts: seq[Vtx]
  insts: seq[Inst]             ## (0.99.23: rectangles as records, where the backend draws them so)
  batches: seq[Batch]
  lastVerts: seq[Vtx]          ## the last frame shown (`overlayNow`)
  lastInsts: seq[Inst]
  lastBatches: seq[Batch]
  instOn = false               ## (0.99.23: this frame's rectangles records -- `be.drawInst`)
  instRefused = false          ## (... the self test drew them wrong: corners, as before)
  gpuFrame: int
  scratchBytes: seq[uint8]
  scratchPx: seq[uint32]
  tempTextures: seq[Tex]       ## made for one frame (shapes too big for the atlas)
  gpuEpochN: int               ## goes up whenever all made on the GPU is forgotten (`gpuEpoch`)
  # The frame kept between frames, in a texture: when little changed, only
  # the tiles whose drawing changed are drawn again into it (as the CPU
  # does), then all of it is put on the screen -- a caret's blink or the
  # mouse over a button costs what they cover, not a whole frame. A frame
  # that changed much (scrolled, resized) is drawn whole straight onto the
  # screen, as where the GPU cannot keep one.
  keptTex: Tex                 ## the kept frame (0: none)
  keptW, keptH: int
  moveTex: Tex                 ## (0.99.7) a scrolled view's rows on their way (`gpuMoveRows`), kept
  moveW, moveH: int            ## ... its size: the largest asked for
  keptValid: bool              ## it holds the frame on the screen (but `overlayNow`'s)
  keptUsed: int                ## (0.99.24) the GPU frame it was last drawn into
  intoKept: bool               ## this frame is drawn into it (else onto the screen)
  keepOk: bool                 ## a frame can be kept (drawn into, put on the screen)
  keepTried: bool
  screenStale: bool            ## the screen shows more than the frame (`overlayNow`)
  staleRect: Rect              ## ... there
  # (what changed, in parts: see `gpuPresent`)
  partsNow: seq[Rect]          ## this frame's change, gathered
  partsDrawn: seq[Rect]        ## ... and what is drawn (with older frames' changes)
  partsTmp: seq[Rect]
  partHist: array[4, seq[Rect]]   ## the changes of the last frames ([0] the last)
  partHistN: int               ## how many of them are known
  directPart: bool             ## (parts drawn straight onto the screen: not kept for `overlayNow`)

let gpuDebugOn = getEnv("RETRO_GPU_DEBUG") == "1"

proc gpuDebug(msg: string) =
  if gpuDebugOn: stderr.writeLine("[gpu] " & msg)

template maxTex(): int = gpuCaps.maxTexture

include gpugl

# (0.99.5: the backends of the system's newest APIs, compiled in -- each registers itself in
# `gpuBackendMakers`; -d:useOpenGl leaves them out)
when not defined(wasm) and not defined(useOpenGl) and not defined(nimscript) and not tinyNoGpu:
  {.push warning[UnusedImport]: off.}    # (imported for what they register)
  # (0.99.48: a tiny program on Windows: Direct3D alone, not Vulkan's too)
  when defined(useVulkan) or not (defined(macosx) or defined(ios) or (defined(windows) and tinyNoGl)):
    import vulkan as vulkanBackendModule
  when (defined(macosx) or defined(ios)) and not defined(useVulkan):
    import metal as metalBackendModule
  when defined(windows):
    import d3d12 as d3d12BackendModule
    import d3d11 as d3d11BackendModule
  {.pop.}
when defined(wasm) and not defined(useOpenGl) and not tinyNoGpu:
  {.push warning[UnusedImport]: off.}
  import webgpu as webGpuBackendModule
  {.pop.}

var gpuAtlasMost* = (mask: 4096, color: 2048)
  ## (0.99.56) The GPU's atlases' sides at most, in pixels: `mask` holds letters and shapes, a byte a pixel (16 MB
  ## at 4096), `color` icons, emoji and small pictures, four (16 MB at 2048). They start at 1024 and 512, grow as
  ## they fill, and are small again after a long rest. Full at its most, one is emptied and filled again, not made
  ## bigger.
  ##
  ## An app whose pages are full of ink on a big screen gives less -- `gpuAtlasMost = (2048, 1024)` before `app`:
  ## 8 MB for both, not 32 --; what it pays is sending a page's shapes again when it goes back to it. A power of
  ## two (rounded down), never under the start's. Changed while the app runs, it holds from the next frame on. A
  ## letter, a shape or a picture bigger than its atlas may be is drawn from a texture of its own. An atlas emptied in
  ## three frames running, or more than three times in each of two, is too small for what the window shows: it gets a
  ## step bigger, up to the 4096 and 2048 of an app that says nothing, until the next long rest ("GPU atlas let past
  ## its limit" in the frame report). `gpuAtlasSides` says how big they are now.
var gpuTally*: tuple[frames, draws, vertices, pixels: int]
var gpuCoverCut* = true
  ## (0.99.36) A fill or anything else wholly under a later opaque fill is not drawn, and a fill
  ## partly under one is drawn only where it shows: a page's ground under a panel's, a list's
  ## under its rows -- the GPU fills each pixel fewer times. `RETRO_GPU_COVER=0`: all drawn; a big
  ## rounded shape's middle drawn by its shader too.
var gpuJoinBatches* = true
  ## (0.99.36) A batch of the GPU's drawn with an earlier one of its kind when nothing between
  ## them touches its pixels (`gpuBatchesJoined` counts them). `RETRO_GPU_JOIN=0`
  ## (`setGpuJoinBatches(false)`), or false: each where it came.
var gpuPathCover* = true
  ## (0.99.36) A shape not drawn before -- a chart's area moving, a Lottie's path -- covered by the
  ## GPU: its outline in tiles of 16 x 16 pixels, each tile's edges sent, a few bytes, and its
  ## shader adds up their areas as the CPU's raster does; no mask made on the CPU nor sent
  ## (`gpuPathsCovered` counts them). One drawn again -- one that stays -- is drawn from its tiles
  ## kept (0.99.37, `gpuPathsKept`; a mask made and kept, before).
  ## `RETRO_GPU_PATHS=0` (`setGpuPathCover(false)`), or false: masks made on the CPU (by rows of four,
  ## `gpuStrips`).
var gpuPathsCovered*: int
  ## (0.99.36) The shapes the GPU covered (`gpuPathCover`) since the start.
  ## (0.99.37) Read only: the kit adds to it.
var gpuPathsKept*: int
  ## (0.99.37) Of them, those drawn from their tiles kept -- a shape that stays, drawn again with
  ## nothing worked out nor sent: no mask made on the CPU the second time either.
  ## (0.99.37) Read only: the kit adds to it.
var gpuCut*: tuple[hidden, cut, pieces, middles: int]
  ## (0.99.36) What `gpuCoverCut` saved, since the start: commands not drawn, fills drawn in
  ## pieces, those pieces, big rounded shapes whose middle was a plain fill or nothing.
var gpuScreenAges*: array[4, int]
  ## (0.99.25) The frames drawn by the screen's buffers' age -- 0 not known (all of it drawn), 1 the
  ## last frame (only what changed drawn, straight on it), 2, 3 or more -- for the device check: what
  ## a phone's EGL or Vulkan told.
var gpuKeptMade*: int
  ## (0.99.25) The kept frames made since the start -- a screen's worth each: the first, one for each
  ## new size, one after each let go of (600 frames not drawn into). Climbing while nothing changes
  ## size would be one made and dropped in turn (the device check says it).
  ## (0.99.37) Read only: the kit adds to it.
var gpuStripsDrawn*: int
  ## (0.99.25) The shapes drawn by rows of four since the start (`gpuStrips`), for the device check.
  ## (0.99.37) Read only: the kit adds to it.
var gpuDamageShown*: int
  ## (0.99.25) The frames shown telling the system only what changed (EGL's swap with damage,
  ## Vulkan's incremental present -- where the backend can, `be.present`'s rectangles).
  ## (0.99.37) Read only: the kit adds to it.
var
  gpuPathRaster: Raster            ## (0.99.24: a shape's coverage made in these, shape after shape)
  gpuPathMask: Mask
var gpuStrips* = true
  ## (0.99.24) A shape that changes every frame -- one not drawn before: a Lottie's path, a chart's
  ## area -- drawn by rows of four, only its edges' coverage sent to the GPU, the rest plain
  ## rectangles (`RETRO_GPU_STRIPS=0`, or false: its whole mask, as before)
  ## (0.99.21) What the GPU was given since the app started: the frames it showed, its draw
  ## calls, the vertices and the pixels sent (pictures, glyphs, shapes). A smoke run's line says it
  ## a frame (`RETRO_SMOKE`, tools/appbench.sh's table).
var
  trimGone: seq[pointer]                ## (0.99.22) the textures trimmed: lists kept
  trimAll: seq[(int, int, pointer)]

proc newTex(w, h: int; kind: TexKind; data: pointer): Tex {.inline.} =
  if data != nil: inc gpuTally.pixels, w * h
  be.newTexture(w, h, kind, data)

proc updateTex(t: Tex; kind: TexKind; x, y, w, h: int; data: pointer) {.inline.} =
  inc gpuTally.pixels, w * h
  be.updateTexture(t, kind, x, y, w, h, data)

proc ownTile(tex: Tex; x, y, w, h: int; linear = false): TexTile {.inline.} =
  TexTile(tex: tex, x: x, y: y, w: w, h: h, linear: linear)

proc freeTile(t: TexTile) =
  ## (a picture's texture given back; one in a page: the page when it holds no other)
  if t.page < 0:
    if t.tex != Tex(0): be.freeTexture(t.tex)
    return
  if t.page >= pageLive.len: return
  dec pageLive[t.page]
  if pageLive[t.page] <= 0 and picPages[t.page].tex != Tex(0):
    be.freeTexture(picPages[t.page].tex)
    picPages[t.page] = Atlas()
    pageLive[t.page] = 0

proc freePages() =
  ## (every page given back: the pictures' textures all were)
  for a in picPages:
    if a.tex != Tex(0): be.freeTexture(a.tex)
  picPages.setLen(0)
  pageLive.setLen(0)

proc tileUv(t: TexTile; u, v: float32): (float32, float32) {.inline.} =
  ## (a place `u`, `v` of a tile -- 0..1 across it -- in its texture: a page's, its part)
  if t.page < 0: return (u, if t.fromFoot: 1 - v else: v)
  let s = float32(picPages[t.page].size)
  ((float32(t.ox) + u * float32(t.w)) / s, (float32(t.oy) + v * float32(t.h)) / s)

proc initAtlas(a: var Atlas; size, most: int; fmt: TexKind) =
  a.size = min(size, maxTex)
  a.most = max(a.size, min(most, maxTex))
  a.limit = most
  a.noRoom = false
  a.wiped = 0
  a.busy = 0
  a.fmt = fmt
  a.tex = newTex(a.size, a.size, fmt, nil)
  a.sky = @[(0, 0, a.size)]
  a.map.clear()
  inc atlasMark

proc atlasLimit(mask: bool): int =
  ## (`gpuAtlasMost`, a power of two, not under the size an atlas starts with)
  result = if mask: AtlasMaskSize else: AtlasColorSize
  let asked = if mask: gpuAtlasMost.mask else: gpuAtlasMost.color
  while result <= asked div 2: result *= 2

proc dropAhead(a: var Atlas) =
  if a.ahead != Tex(0): be.freeTexture(a.ahead)
  a.ahead = Tex(0)

proc startAtlas(mask: bool; size = 0) =
  ## (an atlas made, or made again: as big as one starts, or `size`)
  template a: untyped = (if mask: maskAtlas else: colorAtlas)
  let least = if mask: AtlasMaskSize else: AtlasColorSize
  if mask: maskAtlas.initAtlas(max(size, least), atlasLimit(true), tkMask)
  else: colorAtlas.initAtlas(max(size, least), atlasLimit(false), tkColor)
  if a.tex == Tex(0) and a.size > least:
    # (no room for that much: the size it starts with, and it stays there)
    if mask: maskAtlas.initAtlas(least, least, tkMask) else: colorAtlas.initAtlas(least, least, tkColor)
    if mask: maskAtlas.limit = atlasLimit(true) else: colorAtlas.limit = atlasLimit(false)
    if mask: maskAtlas.noRoom = true else: colorAtlas.noRoom = true

proc restAtlases() =
  ## (the atlases back to their first size when they grew, and to the app's limit when they were let past it)
  for mask in [true, false]:
    let a = if mask: addr maskAtlas else: addr colorAtlas
    dropAhead(a[])
    if a.tex == Tex(0): continue
    if a.size > min(if mask: AtlasMaskSize else: AtlasColorSize, maxTex):
      be.freeTexture(a.tex)
      startAtlas(mask)
    else:
      a.most = max(a.size, min(atlasLimit(mask), maxTex))
      a.noRoom = false
      (a.busy, a.running) = (0, 0)

proc gpuAtlasSides*(): tuple[mask, color: int] =
  ## (0.99.57, from Daftar) The sides of the GPU's two atlases as they are now, in pixels (`gpuAtlasMost`): `mask` a
  ## byte a pixel, `color` four. 0 for one that is not made: the GPU does not draw, or gave its memory back.
  if maskAtlas.tex != Tex(0): result.mask = maskAtlas.size
  if colorAtlas.tex != Tex(0): result.color = colorAtlas.size

proc atlasLimits() =
  ## (0.99.56, before a frame: `gpuAtlasMost` changed since -- an atlas bigger than it may be is made again at its
  ## new size, empty)
  for mask in [true, false]:
    let a = if mask: addr maskAtlas else: addr colorAtlas
    let limit = atlasLimit(mask)
    if limit == a.limit: continue
    dropAhead(a[])
    if a.size > limit:
      be.freeTexture(a.tex)
      startAtlas(mask, limit)
    else:
      a.limit = limit
      a.noRoom = false
      a.most = max(a.size, min(limit, maxTex))

var
  partScissor: Rect
    ## (the part of the frame `drawFrameParts` draws now, clipped to: none, the whole)
  frameTexs: seq[Tex]
    ## (the blurs' and the masks' textures: kept to the next frame, which `gpuOverlay` may draw
    ## again)
  blurRead, texPx: seq[uint32]
  gpuMasks: seq[tuple[dr: Rect; rad: float32; parts: array[4, Rect]; px: seq[uint32];
                      texs: array[4, Tex]]]   ## (0.99.3: what is under each corner, kept by the GPU)

var
  gpuUploadBudget* = 384 * 1024
    ## (0.99.7) Device pixels of new pictures and new shapes' masks sent to the GPU in one frame at
    ## most (0: no limit). Past it, what is new waits for the next frames -- a picture drawn as a
    ## faint placeholder meanwhile --: the first frame of a row of posters scrolling in sent 700 K
    ## pixels and took 14 ms on a tablet. Text is never held back; a shape is held back one frame
    ## at most (0.99.9); a picture held back has the next frame's room first, before anything new,
    ## however big it is, and one with a shape of its own (see-through corners: a rounded pane)
    ## waits unseen, not as a square (0.99.10).
  budgetLeft = high(int) div 2     # (this frame's: unlimited but while a frame is drawn)
  gpuDeferred: seq[Rect]           # (device rectangles held back this frame: drawn next)
  heldBefore: seq[Rect]            # (0.99.9: the last frame's: what overlaps one is not held again)
  madeShapes: seq[Rect]            # (0.99.10: shapes' masks made this frame -- next frame's too)
  heldPics: seq[tuple[key: pointer; px: int]]   # (0.99.10: pictures held back this frame, in turn)
  owedPics: seq[pointer]           # (... the last frame's, given their room first in this one)
  gpuMoreToSend*: bool
    ## (0.99.7) The last frame held something back for the next (`gpuUploadBudget`): the kit draws
    ## another.

proc spend(px: int): bool =
  ## (room in this frame's budget for `px` pixels sent -- the first always has it)
  if gpuUploadBudget <= 0 or budgetLeft >= px or budgetLeft >= gpuUploadBudget:
    budgetLeft -= px
    return true

proc heldThere(at: Rect): bool =
  ## (0.99.9: a shape held back at this place the frame before -- one resized every frame is new
  ## every frame, and was held back every frame, never drawn while it moved: not held twice;
  ## 0.99.10: nor one made there the frame before -- one moving or resized, on the screen: held
  ## back it would blink out. A picture keeps its texture's key and comes first, `owePictures`.)
  for r in heldBefore:
    if intersects(r, at): return true

proc owePictures() =
  ## (0.99.10, as Now Playing found it: the pictures held back last frame have this frame's room
  ## first, in their turn -- the first of them however big --, before anything new asks: a pane
  ## bigger than what was left after a shape new every frame was held back for ever)
  owedPics.setLen(0)
  if gpuUploadBudget > 0:
    for p in heldPics:
      if owedPics.len > 0 and budgetLeft < p.px: break
      owedPics.add p.key
      budgetLeft -= p.px
  heldPics.setLen(0)

proc shaped(b: Bitmap): bool =
  ## (a picture whose corners are see-through -- a rounded pane, an icon, a mask --: a square
  ## placeholder would not be its shape)
  case b.format
  of bfRgb565, bfEtc2: false
  of bfAlpha8, bfEtc2Alpha: true
  of bfArgb32:
    not b.opaque and b.w > 0 and b.h > 0 and b.px.len >= b.w * b.h and
      ((b.px[0] shr 24) < 255 or (b.px[b.w - 1] shr 24) < 255 or
       (b.px[(b.h - 1) * b.w] shr 24) < 255 or (b.px[b.w * b.h - 1] shr 24) < 255)

type GuardGone = object
  ## (let go of as the program's variables are: after that the guard's path can't be read)

var guardGone: bool

proc `=destroy`(g: GuardGone) = guardGone = true

var guardSentinel {.used.}: GuardGone

proc guardDone()

proc guardCheck*() =
  ## (0.99.7; the kit calls it after each frame) A frame shown and 3 seconds since the GPU's API
  ## started: it holds -- its starts' count (`gpuGuardPath`) back to 0. Checked after each frame,
  ## drawn or not, and as the app goes to the background. What counts as a start that failed is
  ## only an app stopped before that -- by the system, in the GPU's driver -- with no frame drawn,
  ## or within the 3 seconds with no way out: an app closed as it should (its window's close, Back,
  ## `quitApp`) or gone to the background after its first frame -- closed at once, an update
  ## replacing it then -- is not (0.99.9).
  if guardStarting >= 0 and gpuFramesOk >= 1 and (getMonoTime() - gpuStartedAt).inMilliseconds >= 3000:
    guardDone()

proc guardAway*() =
  ## (0.99.9; the kit calls it as the app goes to the background) Its first frames drawn: its
  ## start held -- an app closed at once, or put away before an update replaces it, is not one
  ## that failed.
  if guardStarting >= 0 and gpuFramesOk >= 1: guardDone()

proc dropFilterState()

proc forgetGpuBlurs() =
  ## (the blurs made by shaders, whose texture is gone, forgotten: made again, the frame under
  ## them drawn again)
  var gone: seq[uint64]
  for key, k in blurKept.mpairs:        # (not `pairs`: each blur's pixels copied, 0.99.22)
    if k.tex == 0 and k.px.len == 0: gone.add key
  for key in gone: blurKept.del key

var grainTex: Tex    ## (0.99.11: the glass material's grain, 128 x 128 -- `grainAt` -- for its shader)
var roundClip: tuple[on: bool; dr: Rect; rad: float32; sq: bool]
  ## (0.99.11: a mask the shader rounds -- `MaskShader` --: what is drawn in its corners now)

proc inRoundCorners(d: Rect): bool =
  ## (device rectangle `d` reaches into the rounded clip's corners)
  if not roundClip.on: return false
  let k = int(ceil(roundClip.rad))
  let r = roundClip.dr
  for q in [rect(r.x, r.y, k, k), rect(r.x + r.w - k, r.y, k, k), rect(r.x, r.y + r.h - k, k, k),
            rect(r.x + r.w - k, r.y + r.h - k, k, k)]:
    if intersects(d, q): return true

var fxSpare: seq[tuple[w, h: int; kind: TexKind; t: Tex; at: int]]
  ## (0.99.14: the textures of the blurs' passes let go of, kept for the next of their size -- what
  ## is under a blur changing each frame made three each frame; a texture made and let go of costs
  ## a Maleoon's Vulkan milliseconds: frames of 12-22 ms under a small blur on Dial)
const
  FxSpareMost = 64            ## (0.99.16: 8 before -- five small blurs at once, their reach changing each
                              ## frame, ask for a dozen sizes in turn and hold ten: 8 kept none of them)
  FxSpareBytes = 8 * 1024 * 1024   ## ... and by what they hold: a screen's frosted glass is not kept 64 times

proc fxTexture(w, h: int; kind: TexKind): Tex =
  ## (a texture for a blur's pass: one kept of that size, else a new one)
  for i in countdown(fxSpare.high, 0):
    if fxSpare[i].w == w and fxSpare[i].h == h and fxSpare[i].kind == kind:
      result = fxSpare[i].t
      fxSpare.del i
      return
  result = newTex(w, h, kind, nil)
  if profOn and result != Tex(0): profCount("GPU blur textures made", 1)

proc fxGiveBack(t: Tex; w, h: int; kind: TexKind) =
  ## (kept for the next blur of its size; the oldest let go past a few)
  if t == Tex(0): return
  fxSpare.add (w, h, kind, t, gpuFrame)    # (0.99.17: the frame it was last used in)
  var bytes = 0
  for sp in fxSpare: bytes += sp.w * sp.h * 4
  while fxSpare.len > 1 and (fxSpare.len > FxSpareMost or bytes > FxSpareBytes):
    bytes -= fxSpare[0].w * fxSpare[0].h * 4
    be.freeTexture(fxSpare[0].t)
    fxSpare.delete(0)

proc fxSpareFree() =
  for s in fxSpare: be.freeTexture(s.t)
  fxSpare.setLen(0)

proc dropGpuState() =
  ## Everything made on the GPU forgotten (a lost context: it is gone).
  when tinyNoGpu: return
  inc gpuEpochN
  grainTex = Tex(0)
  dropFilterState()
  maskAtlas = Atlas()
  colorAtlas = Atlas()
  inc atlasMark
  texCache.clear()
  keptPics.clear()             # (0.99.61: gone with the GPU: `gpuHolds` says so)
  picPages.setLen(0)
  pageLive.setLen(0)
  tempTextures.setLen(0)
  frameTexs.setLen(0)
  for k in blurKept.mvalues: k.tex = 0
  forgetGpuBlurs()
  fxSpare.setLen(0)
  gpuMasks.setLen(0)
  lastVerts.setLen(0)
  lastInsts.setLen(0)
  lastBatches.setLen(0)
  keptTex = Tex(0)
  keptW = 0
  keptH = 0
  moveTex = Tex(0)
  moveW = 0
  moveH = 0
  keptValid = false
  intoKept = false
  partHistN = 0
  keepTried = false
  keepOk = false
  screenStale = false

proc freeGpuState() =
  ## Everything made on the GPU given back (the device stays).
  when tinyNoGpu: return
  if gpuGen < 0: return
  for e in texCache.values:
    if not e.outside:
      for t in e.tiles:
        if t.page < 0: be.freeTexture(t.tex)
  freePages()
  for a in [addr maskAtlas, addr colorAtlas]:
    if a.tex != Tex(0): be.freeTexture(a.tex)
    if a.ahead != Tex(0): be.freeTexture(a.ahead)
  if keptTex != Tex(0): be.freeTexture(keptTex)
  if moveTex != Tex(0): be.freeTexture(moveTex)
  for k in blurKept.mvalues:
    if k.tex != 0: be.freeTexture(Tex(k.tex))
  for t in frameTexs: be.freeTexture(t)
  fxSpareFree()
  dropGpuState()

proc gpuTrimAtRest(deep = true) =
  ## (0.99.11: the app resting) The pictures' textures not on the screen in the last frame given
  ## back -- an animation's sizes, a page left --; `deep` (0.99.16: after `restDeepMs`, not at the
  ## first rest) the atlases back to their first size when they grew (their glyphs and masks made
  ## again as drawn), the frame kept, a scroll's rows, the blurs' spare textures and the
  ## backend's own image: what the very next frame has to make again before it can be shown.
  when tinyNoGpu: return
  if not gpuOn or gpuGen < 0 or not be.ready(): return
  var gone: seq[pointer]
  for k, e in texCache.mpairs:          # (not `pairs`: each entry's tiles copied, 0.99.22)
    if e.used < gpuFrame and not e.outside and not (keptPics.len > 0 and k in keptPics): gone.add k
  for k in gone:
    for t in texCache[k].tiles: freeTile(t)
    texCache.del k
  if profOn: profCount("GPU textures let go of at rest", float(gone.len))
  if not deep:
    if be.rest != nil: be.rest()
    return
  restAtlases()
  # (the kept frame and a scroll's rows: a screen's worth each, made again when the next frame
  # comes -- drawn whole then; Vulkan's own image of the frame the same, `be.trim`)
  if keptTex != Tex(0): be.freeTexture(keptTex)
  keptTex = Tex(0)
  keptW = 0
  keptH = 0
  keptValid = false
  if moveTex != Tex(0): be.freeTexture(moveTex)
  moveTex = Tex(0)
  moveW = 0
  moveH = 0
  # (0.99.17: the spares the last frame used kept -- a page that shows a blur at rest makes it
  # with them in its next frame: Dial's Focus made 2 and 3 after a rest)
  var i = 0
  while i < fxSpare.len:
    if fxSpare[i].at + 1 < gpuFrame:
      be.freeTexture(fxSpare[i].t)
      fxSpare.delete(i)
    else: inc i
  be.trim()

proc trimGpuCaches(keptToo = true) =
  ## (short of memory, or in the background: the pictures' textures, the blurs' and the kept
  ## frame given back to the GPU's memory -- made again when they are next drawn; the program,
  ## the buffers and the atlases kept. Only where the device can be used now: Android's goes
  ## with its surface by itself)
  guardAway()
  guardCheck()
  if not gpuOn or gpuGen < 0 or not be.ready(): return
  # (0.99.61: what the app keeps, `gpuKeep`, only where `keptToo`: the device still short of memory after the rest)
  var stay: Table[pointer, TexEntry]
  for k, e in texCache.mpairs:
    if not keptToo and k in keptPics and e.tiles.len > 0 and e.tiles[0].page < 0:
      stay[k] = move e
      continue
    if not e.outside:
      for t in e.tiles:
        if t.page < 0 and t.tex != Tex(0): be.freeTexture(t.tex)
  texCache = move stay
  if texCache.len < keptPics.len:
    var out0: seq[pointer]
    for k in keptPics.keys:
      if k notin texCache: out0.add k
    for k in out0: keptPics.del k
  freePages()
  for k in blurKept.mvalues:
    if k.tex != 0:
      be.freeTexture(Tex(k.tex))
      k.tex = 0
  forgetGpuBlurs()
  fxSpareFree()
  for t in frameTexs: be.freeTexture(t)
  frameTexs.setLen(0)
  if keptTex != Tex(0): be.freeTexture(keptTex)
  keptTex = Tex(0)
  keptW = 0
  keptH = 0
  keptValid = false
  if moveTex != Tex(0): be.freeTexture(moveTex)
  moveTex = Tex(0)
  moveW = 0
  moveH = 0
  lastVerts.setLen(0)
  lastInsts.setLen(0)
  lastBatches.setLen(0)
  gpuMasks.setLen(0)
  # (0.99.38: the atlases too, back to their first size when they grew -- their glyphs and masks
  # made again as they are next drawn: an app in the background, or short of memory, held them
  # at their most)
  restAtlases()
  be.trim()

# ---- drawing ------------------------------------------------------------------------------------

var gpuBatchesJoined*: int
  ## (0.99.36) Batches drawn with another of their kind instead of on their own -- nothing between
  ## them over the same pixels (`flushDraw`), since the start.
  ## (0.99.37) Read only: the kit adds to it.
var
  joinBoxes: seq[array[4, float32]]
  joinGroups: seq[tuple[b: Batch; box: array[4, float32]; members: seq[int32]]]
  joinVerts: seq[Vtx]
  joinInsts: seq[Inst]
  joinedBatches: seq[Batch]

proc joinBatches() =
  ## (0.99.36, GPUI's batching: a batch drawn with an earlier one it could be drawn with -- the same
  ## picture, or one of them none; the same text strips, records or corners -- when nothing drawn
  ## between them touches its pixels: what it covers it would cover in that order too. Fewer
  ## draws: a row's grey text and its icons, rows apart, were a draw each)
  when tinyNoGpu: return
  let n = batches.len
  if n < 3 or n > 512: return
  joinBoxes.setLen(n)
  for i in 0 ..< n:
    let b = batches[i]
    var bx = [1e30'f32, 1e30, -1e30, -1e30]
    if b.inst:
      for k in b.first ..< b.first + b.count:
        bx = [min(bx[0], insts[k].x0), min(bx[1], insts[k].y0), max(bx[2], insts[k].x1), max(bx[3], insts[k].y1)]
    else:
      for k in b.first ..< b.first + b.count:
        bx = [min(bx[0], verts[k].x), min(bx[1], verts[k].y), max(bx[2], verts[k].x), max(bx[3], verts[k].y)]
    joinBoxes[i] = bx
  template meets(a, b: array[4, float32]): bool =
    a[0] < b[2] and b[0] < a[2] and a[1] < b[3] and b[1] < a[3]
  template fits(a, b: Batch): bool =
    a.lcd == b.lcd and a.inst == b.inst and
      (a.tex == Tex(0) or b.tex == Tex(0) or (a.tex == b.tex and a.linear == b.linear))
  var used = 0                          # (the groups: kept from flush to flush, their lists too)
  for i in 0 ..< n:
    let bx = joinBoxes[i]
    var g = -1
    for j in countdown(used - 1, max(0, used - 16)):
      if fits(joinGroups[j].b, batches[i]):
        g = j
        break
      if meets(joinGroups[j].box, bx): break
    if g < 0:
      if used == joinGroups.len: joinGroups.setLen(used + 1)
      joinGroups[used].b = batches[i]
      joinGroups[used].box = bx
      joinGroups[used].members.setLen(0)
      g = used
      inc used
    else:
      if joinGroups[g].b.tex == Tex(0) and batches[i].tex != Tex(0):
        joinGroups[g].b.tex = batches[i].tex
        joinGroups[g].b.linear = batches[i].linear
      let gb = joinGroups[g].box
      joinGroups[g].box = [min(gb[0], bx[0]), min(gb[1], bx[1]), max(gb[2], bx[2]), max(gb[3], bx[3])]
    joinGroups[g].members.add int32(i)
  if used == n: return
  inc gpuBatchesJoined, n - used
  if profOn: profCount("GPU batches joined", n - used)
  joinVerts.setLen(0)
  joinInsts.setLen(0)
  joinedBatches.setLen(0)
  for j in 0 ..< used:
    var nb = joinGroups[j].b
    nb.first = int32(if nb.inst: joinInsts.len else: joinVerts.len)
    nb.count = 0
    for m in joinGroups[j].members:
      let b = batches[m]
      if b.inst:
        for k in b.first ..< b.first + b.count: joinInsts.add insts[k]
      else:
        for k in b.first ..< b.first + b.count: joinVerts.add verts[k]
      nb.count += b.count
    joinedBatches.add nb
  swap(verts, joinVerts)
  swap(insts, joinInsts)
  swap(batches, joinedBatches)

proc flushDraw(blend = blOver) =
  ## The rectangles so far drawn, sent to the GPU in their batches.
  if verts.len == 0 and insts.len == 0:
    batches.setLen(0)
    return
  if blend == blOver and gpuJoinBatches: joinBatches()
  # (0.99.56: the atlases asked for here, not kept from the frame's start: one made again after a long rest was
  # not the one kept, and a picture made on the GPU before the next frame missed its words)
  let mt = if asideMask != Tex(0): asideMask else: maskAtlas.tex
  let ct = if asideColor != Tex(0): asideColor else: colorAtlas.tex
  if insts.len > 0: be.drawInst(verts, insts, batches, mt, ct, blend)
  else: be.draw(verts, batches, mt, ct, blend)
  inc gpuTally.draws, be.drawCalls()
  # (0.99.23: the corners drawn -- a record is four --, and the bytes sent for them)
  inc gpuTally.vertices, verts.len + 4 * insts.len
  if profOn:
    profCount("GPU vertices", verts.len + 4 * insts.len)
    profCount("GPU bytes sent", verts.len * sizeof(Vtx) + insts.len * sizeof(Inst))
    profCount("GPU draw calls", be.drawCalls())
    profCount("GPU flushes", 1)
  if not intoKept and not directPart and blend == blOver:
    # (drawn onto the screen: `overlayNow` draws this again under what it shows)
    let base = int32(lastVerts.len)
    let baseI = int32(lastInsts.len)
    for bt in batches:
      var c = bt
      c.first += (if c.inst: baseI else: base)
      lastBatches.add c
    lastVerts.add verts
    lastInsts.add insts
  verts.setLen(0)
  insts.setLen(0)
  batches.setLen(0)

var shadeNow: tuple[on: bool; y0, y1: float32; c0, c1: uint32; fade: bool; a0, a1: uint32]
  ## (a shaded shape being drawn: its top's and foot's rows and colors, for `quad`)

var fineNow: tuple[on: bool; x, y: int32]
  ## (0.99.59: a command of a view between two units drawn: every quad of it so far on, `gpuCmd`)

var tileOn: tuple[on: bool; x, y: int32]
  ## (0.99.61: a part of the window drawn into a texture of its own, `drawTile`: every quad so far on, a view's too)

proc onScreenNow(r: Rect): Rect {.inline.} =
  ## (`r` of the command drawn now, where it is on the screen)
  if fineNow.on: rect(r.x + fineNow.x, r.y + fineNow.y, r.w, r.h) else: r

proc quadAt(x0, y0, x1, y1, u0, v0, u1, v1: float32; col: uint32; alpha: uint8; mode: uint8;
            clip: Rect; p1, p2, p3: uint8; tex: Tex; linear: bool; lcd: uint32; shape: array[4, float32])

proc quad(x0, y0, x1, y1, u0, v0, u1, v1: float32; col: uint32; alpha: uint8; mode: uint8;
          clip: Rect; p1 = 0'u8; tex = Tex(0); linear = false; lcd = 0'u32; p2 = 0'u8; p3 = 0'u8;
          shape = [0'f32, 0, 0, 0]) {.inline.} =
  ## `quadAt`, where the command's view puts it (0.99.59).
  if not fineNow.on:
    quadAt(x0, y0, x1, y1, u0, v0, u1, v1, col, alpha, mode, clip, p1, p2, p3, tex, linear, lcd, shape)
    return
  let (dx, dy) = (float32(fineNow.x), float32(fineNow.y))
  # (a rounded shape's middle, a disc's, a line's is in its `uv`, a covered shape's corner in its numbers: they go with it)
  let (du, dv) = if mode in {ModeRound, ModeDisc, ModeLine, ModeArc}: (dx, dy) else: (0'f32, 0'f32)
  var sh = shape
  if mode == ModePath:
    sh[0] += dx
    sh[1] += dy
  # (0.99.61: a shaded shape's top and foot go with it too -- its shades were those of the place it was moved from)
  let shades = (shadeNow.y0, shadeNow.y1)
  if shadeNow.on: (shadeNow.y0, shadeNow.y1) = (shades[0] + dy, shades[1] + dy)
  quadAt(x0 + dx, y0 + dy, x1 + dx, y1 + dy, u0 + du, v0 + dv, u1 + du, v1 + dv, col, alpha, mode, onScreenNow(clip),
         p1, p2, p3, tex, linear, lcd, sh)
  (shadeNow.y0, shadeNow.y1) = shades

proc quadAt(x0, y0, x1, y1, u0, v0, u1, v1: float32; col: uint32; alpha: uint8; mode: uint8;
            clip: Rect; p1, p2, p3: uint8; tex: Tex; linear: bool; lcd: uint32; shape: array[4, float32]) =
  ## A rectangle (device pixels), clipped, its texture coordinates cut with it; `shape` a shape's
  ## numbers (0.99.11). A shape's `uv` is its middle at all four corners (0.99.12): the shader
  ## takes each pixel's place from its own middle, exact wherever the shape is drawn.
  let cx0 = max(x0, float32(clip.x))
  let cy0 = max(y0, float32(clip.y))
  let cx1 = min(x1, float32(clip.x + clip.w))
  let cy1 = min(y1, float32(clip.y + clip.h))
  if cx0 >= cx1 or cy0 >= cy1: return
  var nu0 = u0
  var nv0 = v0
  var nu1 = u1
  var nv1 = v1
  if x1 > x0 and (cx0 != x0 or cx1 != x1):
    let du = (u1 - u0) / (x1 - x0)
    nu0 = u0 + (cx0 - x0) * du
    nu1 = u0 + (cx1 - x0) * du
  if y1 > y0 and (cy0 != y0 or cy1 != y1):
    let dv = (v1 - v0) / (y1 - y0)
    nv0 = v0 + (cy0 - y0) * dv
    nv1 = v0 + (cy1 - y0) * dv
  # (0.99.23: a record of its own where the backend draws instances -- a batch of records or of
  # corners, not both)
  let at = if instOn: int32(insts.len) else: int32(verts.len)
  if batches.len > 0 and (batches[^1].lcd != lcd or batches[^1].inst != instOn):
    batches.add Batch(first: at, tex: tex, linear: linear, lcd: lcd, inst: instOn)
  elif tex != Tex(0) and (batches.len == 0 or batches[^1].tex != tex or batches[^1].linear != linear):
    if batches.len > 0 and batches[^1].tex == Tex(0):
      batches[^1].tex = tex
      batches[^1].linear = linear
    else:
      batches.add Batch(first: at, tex: tex, linear: linear, lcd: lcd, inst: instOn)
  elif batches.len == 0:
    batches.add Batch(first: at, lcd: lcd, inst: instOn)
  var c = [uint8((col shr 16) and 255), uint8((col shr 8) and 255), uint8(col and 255), alpha]
  var c2 = c
  if shadeNow.on:
    # (a shaded shape's: its colors where the rectangle's top and foot are, between its own)
    template at(y: float32): array[4, uint8] =
      (let t = uint32(clamp((y - shadeNow.y0) / max(1'f32, shadeNow.y1 - shadeNow.y0), 0, 1) * 256);
       let m = mixPx(shadeNow.c0, shadeNow.c1, t);
       let fa = if shadeNow.fade: (shadeNow.a0 * (256 - t) + shadeNow.a1 * t + 128) shr 8 else: 255'u32;
       [uint8((m shr 16) and 255), uint8((m shr 8) and 255), uint8(m and 255),
        uint8(uint32(alpha) * fa div 255)])
    c = at(cy0)
    c2 = at(cy1)
  let md = [mode, p1, p2, p3]
  if instOn:
    insts.add Inst(x0: cx0, y0: cy0, x1: cx1, y1: cy1, u0: nu0, v0: nv0, u1: nu1, v1: nv1, top: c,
                   foot: c2, mode: md, shape: shape)
    inc batches[^1].count
    return
  template v(px, py, pu, pv: float32; cc: array[4, uint8]) =
    verts.add Vtx(x: px, y: py, u: pu, v: pv, col: cc, mode: md, shape: shape)
  # (its four corners: the triangles are 0 1 2 and 0 2 3 -- `flushDraw`)
  v(cx0, cy0, nu0, nv0, c); v(cx1, cy0, nu1, nv0, c); v(cx1, cy1, nu1, nv1, c2); v(cx0, cy1, nu0, nv1, c2)
  batches[^1].count += 4

proc resetAtlas(a: var Atlas; grow = false) =
  ## (the atlas emptied -- `grow`: made twice as big, up to its most -- what was drawn from it
  ## drawn first)
  flushDraw()
  inc atlasMark
  if grow and a.size < a.most:
    # (0.99.45: a span of its own -- what was in it is sent again after: a page's letters in a new
    # size that filled it made the frame long, and the report said nothing of why)
    let t0 = profBegin("gpu: an atlas grown")
    if a.tex != Tex(0): be.freeTexture(a.tex)
    let before = a.size
    a.size = min(a.size * 2, a.most)
    defer: profEnd("gpu: an atlas grown to " & $a.size & " px, what was in it sent again", t0)
    if a.ahead != Tex(0):
      # (0.99.15: made between frames as it filled -- a texture of 2048 x 2048 made in a frame cost
      # a Maleoon's Vulkan 18 ms of it)
      a.tex = a.ahead
      a.ahead = Tex(0)
      if profOn: profCount("GPU atlas grown (made ahead)", 1)
    else:
      a.tex = newTex(a.size, a.size, a.fmt, nil)
      if a.tex == Tex(0):
        # (0.99.56: the GPU has no memory for it: as big as it was, for good)
        a.size = before
        a.most = before
        a.noRoom = true
        a.tex = newTex(a.size, a.size, a.fmt, nil)
        inc a.wiped
        if profOn: profCount("GPU atlas wiped", 1)
      elif profOn: profCount("GPU atlas grown", 1)
  else:
    inc a.wiped
    if profOn: profCount("GPU atlas wiped", 1)
  a.sky = @[(0, 0, a.size)]
  a.map.clear()

proc atlasGuard() =
  ## (0.99.56, after a window's frame) An atlas emptied more than three times in it and in the one before -- or, from
  ## Daftar, in three frames running at all -- is too small for what the window shows, whatever the app gave: a step
  ## bigger the next time it is full, not past what an app that says nothing has. What `pictureOnGpu` drew between
  ## frames is not counted: a page drawn once.
  for a in [addr maskAtlas, addr colorAtlas]:
    a.busy = if a.wiped > 3: a.busy + 1 else: 0
    a.running = if a.wiped > 0: a.running + 1 else: 0
    a.wiped = 0
    if a.busy < 2 and a.running < 3: continue
    (a.busy, a.running) = (0, 0)
    let top = min(maxTex, if a.fmt == tkMask: AtlasMaskMost else: AtlasColorMost)
    if a.most >= top or a.noRoom: continue
    a.most = min(a.most * 2, top)
    if profOn: profCount("GPU atlas let past its limit", 1)

proc atlasFilled(a: Atlas): float =
  ## (how much of the atlas is taken, 0 .. 1: the area under its skyline)
  if a.size <= 0: return 0
  var under = 0
  for s in a.sky: under += s.w * s.y
  under / (a.size * a.size)

const AtlasAheadAt = 0.6
  ## (0.99.15: filled this much, an atlas that can grow has its next size made between frames)

proc atlasAheadWanted(a: Atlas): bool =
  a.tex != Tex(0) and a.ahead == Tex(0) and a.size < a.most and atlasFilled(a) >= AtlasAheadAt

proc skyFit(a: Atlas; w, h: int): tuple[x, y, i: int] =
  ## (where a `w` x `h` picture goes: the lowest place along the skyline, then the leftmost; `x`
  ## < 0: nowhere)
  result = (-1, -1, -1)
  var bestY = high(int)
  for i in 0 ..< a.sky.len:
    let x = a.sky[i].x
    if x + w > a.size: break
    var y = 0
    var j = i
    var left = w
    while left > 0 and j < a.sky.len:
      y = max(y, a.sky[j].y)
      left -= a.sky[j].w
      inc j
    if y + h <= a.size and y < bestY:
      bestY = y
      result = (x, y, i)

proc skyAdd(a: var Atlas; i, x, y, w, h: int) =
  ## (the skyline with a `w` x `h` picture at `x`, `y`, segment `i`: a segment as high as its
  ## top in place of those it covers; neighbours as high made one)
  a.sky.insert((x, y + h, w), i)
  let right = x + w
  var k = i + 1
  while k < a.sky.len and a.sky[k].x < right:
    let segEnd = a.sky[k].x + a.sky[k].w
    if segEnd <= right: a.sky.delete(k)
    else:
      a.sky[k] = (right, a.sky[k].y, segEnd - right)
      break
  var m = 0
  while m + 1 < a.sky.len:
    if a.sky[m].y == a.sky[m + 1].y:
      a.sky[m].w += a.sky[m + 1].w
      a.sky.delete(m + 1)
    else: inc m

proc atlasPut(a: var Atlas; key: uint64; w, h: int; data: pointer): AtlasEntry =
  ## Room in the atlas for a `w` x `h` picture (sent to the GPU); the room
  ## it already has when `key` is there. `w` < 0 when it is too big.
  a.map.withValue(key, e):
    return e[]
  if w <= 0 or h <= 0 or w > a.most or h > a.most: return (0'i32, 0'i32, -1'i32, -1'i32)   # (`w` < 0: too big)
  while (w > a.size or h > a.size) and a.size < a.most: resetAtlas(a, grow = true)
  # (a pixel between pictures: none bleeds into the next when drawn scaled)
  var at = a.skyFit(min(w + 1, a.size), min(h + 1, a.size))
  if at.x < 0:
    resetAtlas(a, grow = true)          # (full: twice as big -- at its most, emptied)
    at = a.skyFit(min(w + 1, a.size), min(h + 1, a.size))
    if at.x < 0: return (0'i32, 0'i32, -1'i32, -1'i32)
  if profOn:
    profCount("GPU atlas uploads", 1)
    profCount("GPU atlas pixels sent", w * h)
  updateTex(a.tex, a.fmt, at.x, at.y, w, h, data)
  result = (int32(at.x), int32(at.y), int32(w), int32(h))
  a.map[key] = result
  a.skyAdd(at.i, at.x, at.y, min(w + 1, a.size), min(h + 1, a.size))

proc atlasQuad(a: Atlas; e: AtlasEntry; x, y, w, h: float32; col: uint32; alpha: uint8;
               clip: Rect; lcd = 0'u32) =
  ## Atlas picture `e` drawn at `x`, `y`, `w` x `h` device pixels.
  let k = 1'f32 / float32(a.size)
  quad(x, y, x + w, y + h, float32(e.x) * k, float32(e.y) * k, float32(e.x + e.w) * k,
       float32(e.y + e.h) * k, col, alpha, if a.fmt == tkMask: ModeMask else: ModeColor, clip,
       lcd = lcd)

proc lcdPut(key: uint64; m: ptr Mask; lut: ptr array[256, uint8]): AtlasEntry =
  ## (a glyph in the screen's color strips, in the color atlas: its place there)
  colorAtlas.map.withValue(key, found):
    return found[]
  scratchPx.setLen(m.w * m.h)
  for i in 0 ..< m.w * m.h:
    var r = m.a[3 * i]
    var g = m.a[3 * i + 1]
    var b = m.a[3 * i + 2]
    if lut != nil:
      r = lut[r]; g = lut[g]; b = lut[b]
    scratchPx[i] = 0xFF000000'u32 or (uint32(r) shl 16) or (uint32(g) shl 8) or uint32(b)
  colorAtlas.atlasPut(key, m.w, m.h, addr scratchPx[0])

template drawnAside(kind: TexKind; w, h: int; data: pointer; draw: untyped) =
  ## (bigger than its atlas may be: a texture of its own, for this frame. What was drawn from the atlas before it
  ## drawn first, `draw`'s quads -- the whole texture, 0 to 1 -- at once, then the atlas again. 0.99.56: pictures,
  ## emoji, coloured letters and the system's text too: they were not drawn at all)
  flushDraw()
  let own = newTex(w, h, kind, data)
  if own != Tex(0):
    tempTextures.add own
    inc atlasMark
    if kind == tkMask: asideMask = own else: asideColor = own
    draw
    flushDraw()
    asideMask = Tex(0)
    asideColor = Tex(0)
    if profOn: profCount("GPU pictures drawn from textures of their own", 1)

proc lcdQuad(key: uint64; m: ptr Mask; x, y: int; col: uint32; clip: Rect;
             lut: ptr array[256, uint8]; alpha = 255'u8): bool =
  ## A glyph in the screen's color strips (`Mask.lcd`) at `x`, `y`: its
  ## coverage as the colors of a picture in the color atlas, mixed by the
  ## blend (see `flushDraw`). False when the GPU cannot (no blend colour).
  if not gpuCaps.blendColor: return false
  result = true
  if m.w <= 0 or m.h <= 0 or m.a.len < 3 * m.w * m.h: return
  let e = lcdPut(key, m, lut)
  if e.w < 0:
    drawnAside(tkColor, m.w, m.h, addr scratchPx[0]):
      quad(float32(x), float32(y), float32(x + m.w), float32(y + m.h), 0, 0, 1, 1, 0xFFFFFF'u32, alpha, ModeColor,
           clip, lcd = (col and 0xFFFFFF'u32) or (1'u32 shl 24))
    return
  colorAtlas.atlasQuad(e, float32(x), float32(y), float32(m.w), float32(m.h), 0xFFFFFF'u32, alpha,
                       clip, lcd = (col and 0xFFFFFF'u32) or (1'u32 shl 24))

type StripRun = object
  x0, x1, y: int32               ## (the mask's own columns x0 ..< x1, rows y ..< y + 4)
  full: bool                     ## (all of it covered: a plain rectangle; else its coverage sent)
  sx, sy: int32                  ## (a partly covered one's place in the sheet)

var
  stripRuns: seq[StripRun]
  stripSeen: Table[uint64, int]  ## (0.99.24: shapes drawn as strips: the GPU frame they were)
  stripOld: seq[uint64]

const StripH = 4                 ## (a strip's rows)

proc noteSeen(key: uint64) =
  ## (a shape drawn without its mask kept -- by strips, or covered by the GPU: the next time it is
  ## drawn, its mask made and kept)
  stripSeen[key] = gpuFrame
  if stripSeen.len > 8192 and gpuFrame mod 16 == 0:
    # (those not seen for ten seconds of frames let go of -- a shape that changes every frame is new
    # every frame; one that comes back, a Lottie's frame by frame every 60, is remembered: its
    # whole mask made and kept the second time, as before strips)
    stripOld.setLen(0)
    for kk, f in stripSeen:
      if f < gpuFrame - 600: stripOld.add kk
    for kk in stripOld: stripSeen.del kk

proc stripsQuad(key: uint64; m: ptr Mask; x, y: int; col: uint32; clip: Rect; alpha: uint8): bool =
  ## (0.99.24) A shape not drawn before -- one that changes every frame: a Lottie's path, a chart's
  ## area -- by rows of four: where it covers all of a run, a plain rectangle; none, nothing; only
  ## its edges' coverage sent, packed into one picture of the atlas (as Vello's sparse strips). The
  ## pixels of its whole mask's. False where that saves little: its mask then, kept.
  if m.w < 16 or m.h < 2 * StripH or m.a.len < m.w * m.h: return false
  stripRuns.setLen(0)
  var sheetW = 0
  var edges = 0
  var by = 0
  while by < m.h:
    let bh = min(StripH, m.h - by)
    var tx = 0
    var runKind = -1                    # (0 none, 1 all, 2 part)
    var runAt = 0
    template close(at: int) =
      if runKind == 1 or runKind == 2:
        stripRuns.add StripRun(x0: int32(runAt), x1: int32(at), y: int32(by), full: runKind == 1)
        if runKind == 2: edges += (at - runAt) * bh
    while tx < m.w:
      let tw = min(8, m.w - tx)
      var all = true
      var none = true
      for r in 0 ..< bh:
        let row = (by + r) * m.w + tx
        if tw == 8:
          # (eight at a time)
          var v: uint64
          copyMem(addr v, unsafeAddr m.a[row], 8)
          if v != not 0'u64: all = false
          if v != 0: none = false
        else:
          for i in 0 ..< tw:
            let v = m.a[row + i]
            if v != 255: all = false
            if v != 0: none = false
      let kind = if none: 0 elif all and bh == StripH: 1 else: 2
      if kind != runKind:
        close(tx)
        runKind = kind
        runAt = tx
      tx += tw
    close(m.w)
    by += StripH
  if edges * 2 > m.w * m.h: return false              # (mostly edges: its mask)
  # (the edges' runs packed into a sheet as wide as the mask, rows of four)
  var sx = 0
  var sy = 0
  for r in stripRuns.mitems:
    if r.full: continue
    let w = int(r.x1 - r.x0)
    if sx + w > m.w:
      sx = 0
      sy += StripH
    r.sx = int32(sx)
    r.sy = int32(sy)
    sx += w
    sheetW = max(sheetW, sx)
  let sheetH = sy + StripH
  scratchBytes.setLen(sheetW * sheetH)
  zeroMem(addr scratchBytes[0], scratchBytes.len)
  for r in stripRuns:
    if r.full: continue
    let w = int(r.x1 - r.x0)
    for k in 0 ..< min(StripH, m.h - int(r.y)):
      copyMem(addr scratchBytes[(int(r.sy) + k) * sheetW + int(r.sx)], unsafeAddr m.a[(int(r.y) + k) * m.w + int(r.x0)], w)
  let e = maskAtlas.atlasPut(key xor 0x5354524950'u64, sheetW, sheetH, addr scratchBytes[0])
  if e.w < 0: return false
  let k = 1'f32 / float32(maskAtlas.size)
  for r in stripRuns:
    let h = min(StripH, m.h - int(r.y))
    let x0 = float32(x + int(r.x0))
    let x1 = float32(x + int(r.x1))
    let y0 = float32(y + int(r.y))
    if r.full:
      quad(x0, y0, x1, y0 + float32(h), 0, 0, 0, 0, col, alpha, ModeSolid, clip)
    else:
      let u0 = float32(e.x + int(r.sx))
      let v0 = float32(e.y + int(r.sy))
      quad(x0, y0, x1, y0 + float32(h), u0 * k, v0 * k, (u0 + x1 - x0) * k, (v0 + float32(h)) * k, col, alpha,
           ModeMask, clip)
  noteSeen(key)
  inc gpuStripsDrawn
  if profOn: profCount("GPU shapes drawn as strips", 1)
  true

proc maskQuad(key: uint64; m: ptr Mask; x, y: int; col: uint32; clip: Rect;
              lut: ptr array[256, uint8] = nil; alpha = 255'u8) =
  ## A coverage mask at `x`, `y` (device pixels) in `col` (`alpha` of it, 0.99.14).
  if m.w <= 0 or m.h <= 0 or m.a.len < m.w * m.h: return
  var data = unsafeAddr m.a[0]
  if lut != nil:
    scratchBytes.setLen(m.w * m.h)
    for i in 0 ..< m.w * m.h: scratchBytes[i] = lut[m.a[i]]
    data = addr scratchBytes[0]
  let e = maskAtlas.atlasPut(key, m.w, m.h, data)
  if e.w < 0:
    drawnAside(tkMask, m.w, m.h, data):
      quad(float32(x), float32(y), float32(x + m.w), float32(y + m.h), 0, 0, 1, 1, col, alpha, ModeMask, clip)
    return
  maskAtlas.atlasQuad(e, float32(x), float32(y), float32(m.w), float32(m.h), col, alpha, clip)

# ---- (0.99.36) shapes covered by the GPU: GPUI's paths ------------------------------------------------

const
  PathTile = 16                  ## (a tile's side, device pixels)
  PathTileEdges = 32             ## (a tile with more edges: the shape's mask, as before -- the shader's loop)
  PathSheetW = 128               ## (the records' sheet's width, texels)

type
  PathPiece = object
    cell: int32                  ## (band * (columns + 1) + column + 1; 0 a column left of the tiles)
    x0, y0, x1, y1: float32      ## (from the tile's top left; y1 > y0 going down)
  PathTileRec = object
    x, y, w, h: int32            ## (device pixels: the tile, or a run of tiles all covered alike)
    at: int32                    ## (its record's first texel in the sheet; -1: a run, `cov` its coverage)
    n: uint8                     ## (its edges)
    cov: uint8

var
  pathPieces, pathSorted: seq[PathPiece]
  pathCells: seq[int32]
  pathRecs: seq[PathTileRec]
  pathKept: Table[uint64, tuple[recs: seq[PathTileRec]; sheet: bool; frame: int; x, y: int32]]
    ## (0.99.37: a shape drawn twice -- one that stays --, its tiles kept: drawn again from them and
    ## its records in the atlas; one that changes every frame is new every frame, never kept)
  pathKeptOld: seq[uint64]

const PathTag = 0x50415448'u64     ## (a shape's records' key in the colour atlas: its own, xor this)

proc drawTiles(recs: openArray[PathTileRec]; ex, ey: int32; rc: Rect; col: uint32; alpha: uint8;
               dx = 0'i32; dy = 0'i32) =
  ## (a covered shape's tiles: a rectangle a run, the shader's quad a tile with edges -- its record
  ## at `ex`, `ey` in the colour atlas; `dx`, `dy`: how far the shape moved since they were cut)
  let k = 1'f32 / float32(colorAtlas.size)
  for t in recs:
    let x0 = float32(t.x + dx)
    let y0 = float32(t.y + dy)
    let x1 = float32(t.x + dx + t.w)
    let y1 = float32(t.y + dy + t.h)
    if t.at < 0:
      quad(x0, y0, x1, y1, 0, 0, 0, 0, col, uint8((uint32(alpha) * uint32(t.cov) + 127) div 255), ModeSolid, rc)
    else:
      let u = float32(ex + t.at mod PathSheetW) * k
      let v = float32(ey + t.at div PathSheetW) * k
      quad(x0, y0, x1, y1, u, v, u, v, col, alpha, ModePath, rc, t.n, shape = [x0, y0, k, 0])

proc coverQuad(c: Cmd; cl, clip: Rect; key: uint64; col: uint32; alpha: uint8): bool =
  ## (0.99.36) A shape not drawn before, covered by the GPU (as GPUI's paths): its outline cut into
  ## tiles of 16 x 16 pixels; for each tile with an edge, its edges and how much lies left of it in
  ## each row -- a few bytes in the colour atlas, not its mask --, added up by the shader
  ## (`ModePath`) as the CPU's raster does (`raster.nim`: font-rs' areas, the same pixels to a
  ## level); a tile all inside a rectangle, one outside nothing. The pixels of `pathMaskInto`'s
  ## mask at `cl`'s, a pixel either side. False where a tile has too many edges or the shape is too
  ## big: its mask then, as before.
  let rx = cl.x - 1
  let ry = cl.y
  let rw = cl.w + 2
  let rh = cl.h
  if rw > 4096 or rh > 4096 or rw <= 2 or rh <= 0: return false
  let rc = intersect(clip, rect(rx, ry, rw, rh))
  # (0.99.37: one that stays -- drawn before, its tiles kept and its records still in the atlas:
  # drawn from them, nothing worked out, nothing sent)
  var hit = false
  pathKept.withValue(key, kept):
    let dx = int32(rx) - kept.x
    let dy = int32(ry) - kept.y
    if not kept.sheet:
      drawTiles(kept.recs, 0, 0, rc, col, alpha, dx, dy)
      hit = true
    else:
      colorAtlas.map.withValue(key xor PathTag, en):
        drawTiles(kept.recs, en.x, en.y, rc, col, alpha, dx, dy)
        hit = true
    if hit: kept.frame = gpuFrame
  if hit:
    madeShapes.add onScreenNow(cl)
    inc gpuPathsCovered
    inc gpuPathsKept
    if profOn: profCount("GPU shapes drawn from their tiles kept", 1)
    return true
  let cols = (rw + PathTile - 1) div PathTile
  let bands = (rh + PathTile - 1) div PathTile
  let cells = bands * (cols + 1)
  let s = float32(pxScale)
  let fh = float32(rh)
  let fw = float32(cols * PathTile)
  pathPieces.setLen(0)
  template piece(b, cc: int; ax, ay, bx, by: float32; dir: float32) =
    # (a piece in column `cc` of band `b`, its ends from the tile's top left, as it goes)
    let tox = float32(cc * PathTile)
    let toy = float32(b * PathTile)
    if dir > 0: pathPieces.add PathPiece(cell: int32(b * (cols + 1) + cc + 1), x0: ax - tox, y0: ay - toy,
                                         x1: bx - tox, y1: by - toy)
    else: pathPieces.add PathPiece(cell: int32(b * (cols + 1) + cc + 1), x0: bx - tox, y0: by - toy,
                                   x1: ax - tox, y1: ay - toy)
  template seg(px0, py0, px1, py1: float32) =
    # (as `Raster.line`: nothing of a line flat, not a number or past the rows)
    block segment:
      if not (abs(px0) < 1e30'f32 and abs(px1) < 1e30'f32 and abs(py0) < 1e30'f32 and
              abs(py1) < 1e30'f32): break segment
      if abs(py0 - py1) <= 1e-6: break segment
      let dir = if py0 < py1: 1'f32 else: -1'f32
      let (x0, y0, x1, y1) = if py0 < py1: (px0, py0, px1, py1) else: (px1, py1, px0, py0)
      if y0 >= fh or y1 <= 0: break segment
      let k = (x1 - x0) / (y1 - y0)
      let ya = max(y0, 0'f32)
      let yb = min(y1, fh)
      for b in int(ya) div PathTile .. min(bands - 1, (int(ceil(yb)) - 1) div PathTile):
        let by0 = max(ya, float32(b * PathTile))
        let by1 = min(yb, float32(b * PathTile + PathTile))
        if by1 <= by0: continue
        let xa = x0 + (by0 - y0) * k
        let xb = x0 + (by1 - y0) * k
        template colOf(x: float32): int =
          (if x < 0: -1 elif x >= fw: cols else: int(x) div PathTile)
        let ca = colOf(xa)
        let cb = colOf(xb)
        if ca == cb:
          if ca < cols: piece(b, ca, xa, by0, xb, by1, dir)
        else:
          # (cut where it crosses the columns' sides, as it goes)
          let step = if cb > ca: 1 else: -1
          var cx = xa
          var cy = by0
          var cc = ca
          while cc != cb:
            let side = float32((if step > 0: cc + 1 else: cc) * PathTile)
            let ny = if xb != xa: by0 + (side - xa) * (by1 - by0) / (xb - xa) else: by1
            let ny2 = clamp(ny, cy, by1)
            if cc >= 0 and cc < cols and ny2 > cy: piece(b, cc, cx, cy, side, ny2, dir)
            elif cc < 0 and ny2 > cy: piece(b, -1, cx, cy, side, ny2, dir)
            cx = side
            cy = ny2
            cc += step
          if cb < cols and by1 > cy: piece(b, cb, cx, cy, xb, by1, dir)
  # (the outline as `pathMaskInto` reads it: device pixels from the tiles' top left, each part closed)
  let ox = float32(rx)
  let oy = float32(ry)
  var i = c.a.int
  let e = c.a.int + c.b.int
  var fx, fy, qx, qy: float32
  var started = false
  while i + 1 < e:
    let x = pathArena[i]
    if x != x:
      if started: seg(qx, qy, fx, fy)
      started = false
    else:
      let dx = x * s - ox
      let dy = pathArena[i + 1] * s - oy
      if started: seg(qx, qy, dx, dy)
      else:
        fx = dx
        fy = dy
        started = true
      qx = dx
      qy = dy
    i += 2
  if started: seg(qx, qy, fx, fy)
  # (the pieces by their tile: counted, then each put in its place)
  pathCells.setLen(cells + 1)
  zeroMem(addr pathCells[0], pathCells.len * sizeof(int32))
  for p in pathPieces: inc pathCells[p.cell + 1]
  for k in 0 ..< cells:
    if pathCells[k + 1] > PathTileEdges and k mod (cols + 1) != 0: return false
    pathCells[k + 1] += pathCells[k]
  pathSorted.setLen(pathPieces.len)
  for p in pathPieces:
    pathSorted[pathCells[p.cell]] = p
    inc pathCells[p.cell]
  # (`pathCells[k]` now where cell k + 1 starts: cell k is pathCells[k - 1] ..< pathCells[k])
  # (each band from the left: the area left of each tile, row by row, then the tile's own)
  pathRecs.setLen(0)
  scratchPx.setLen(0)
  var sx = 0
  var sy = 0
  var carry: array[PathTile, float32]
  for b in 0 ..< bands:
    for r in 0 ..< PathTile: carry[r] = 0
    let rows = min(PathTile, rh - b * PathTile)
    for cc in -1 ..< cols:
      let cell = b * (cols + 1) + cc + 1
      let first = if cell == 0: 0'i32 else: pathCells[cell - 1]
      let last = pathCells[cell]
      if cc >= 0:
        let tx = int32(rx + cc * PathTile)
        let ty = int32(ry + b * PathTile)
        let tw = int32(min(PathTile, rw - cc * PathTile))
        let n = int(last - first)
        var same = n == 0
        if same:
          for r in 1 ..< rows:
            if abs(carry[r] - carry[0]) > 1'f32 / 1024: same = false
        if same:
          # (none of its edges, each row as much: a rectangle -- one with the tile before it, when
          # covered alike)
          let cov = uint8(min(1'f32, abs(carry[0])) * 255 + 0.5)
          if cov != 0:
            if pathRecs.len > 0 and pathRecs[^1].at < 0 and pathRecs[^1].cov == cov and
               pathRecs[^1].y == ty and pathRecs[^1].x + pathRecs[^1].w == tx:
              pathRecs[^1].w += tw
            else:
              pathRecs.add PathTileRec(x: tx, y: ty, w: tw, h: int32(rows), at: -1, cov: cov)
        else:
          # (its record: eight texels of each row's area left of it, two rows a texel, then two
          # texels an edge -- 2048ths of a pixel, from the tile's top left)
          let need = 8 + 2 * n
          if sx + need > PathSheetW:
            sx = 0
            inc sy
          if scratchPx.len < (sy + 1) * PathSheetW: scratchPx.setLen((sy + 1) * PathSheetW)
          let at = sy * PathSheetW + sx
          for t in 0 ..< 8:
            template enc(v: float32): uint32 = uint32(clamp(int(round(v * 2048)) + 32768, 0, 65535))
            scratchPx[at + t] = enc(carry[2 * t]) or (enc(carry[2 * t + 1]) shl 16)
          for j in 0 ..< n:
            let p = pathSorted[int(first) + j]
            template q(v: float32): uint32 = uint32(clamp(int(round(v * 2048)), 0, 32768))
            scratchPx[at + 8 + 2 * j] = q(p.x0) or (q(p.y0) shl 16)
            scratchPx[at + 9 + 2 * j] = q(p.x1) or (q(p.y1) shl 16)
          pathRecs.add PathTileRec(x: tx, y: ty, w: tw, h: int32(rows), at: int32(at), n: uint8(n))
          sx += need
      # (what this column has: all of it left of the tiles after it)
      for j in first ..< last:
        let p = pathSorted[j]
        let d = if p.y1 > p.y0: 1'f32 else: -1'f32
        let lo = min(p.y0, p.y1)
        let hi = max(p.y0, p.y1)
        for r in max(0, int(lo)) .. min(rows - 1, int(ceil(hi)) - 1):
          let ov = min(hi, float32(r + 1)) - max(lo, float32(r))
          if ov > 0: carry[r] += d * ov
  # (the records in the atlas, then a rectangle a tile or a run)
  var ex, ey = 0'i32
  if scratchPx.len > 0:
    let w = if sy == 0: sx else: PathSheetW
    let en = colorAtlas.atlasPut(key xor PathTag, w, sy + 1, addr scratchPx[0])
    if en.w < 0: return false
    ex = en.x
    ey = en.y
  drawTiles(pathRecs, ex, ey, rc, col, alpha)
  if key in stripSeen:
    # (0.99.37: drawn before: it stays -- its tiles kept, from now on drawn from them; a mask was
    # made of it here before, on the CPU, a spike the frame an animation stopped)
    if pathKept.len >= 2048:
      pathKeptOld.setLen(0)
      for kk, v in pathKept:
        if v.frame < gpuFrame - 60: pathKeptOld.add kk
      for kk in pathKeptOld: pathKept.del kk
      if pathKept.len >= 2048: pathKept.clear()
    pathKept[key] = (@pathRecs, scratchPx.len > 0, gpuFrame, int32(rx), int32(ry))
  noteSeen(key)
  madeShapes.add onScreenNow(cl)   # (drawn here: never held back the next frame -- it would blink out)
  inc gpuPathsCovered
  if profOn:
    profCount("GPU shapes covered by the GPU", 1)
    profCount("GPU shape tiles sent", pathRecs.len)
  true

proc roomIn(a: Atlas; w, h: int): bool {.inline.} =
  ## (0.99.18: a glyph made ahead goes in only where the atlas has room -- an atlas is never made
  ## bigger, nor emptied, for what may not be shown: Dial 2.15's atlases grew 2 to 6 MB)
  w < a.size and h < a.size and a.skyFit(w + 1, h + 1).x >= 0

proc gpuGlyphsAhead(sp: int; color: uint32) =
  ## (0.99.15, `warmText`: the glyphs of a line prepared ahead put in the mask atlas between
  ## frames, under the keys `gpuVText` draws them by -- its first frame sends none. 0.99.18: only
  ## where the atlas has room)
  when tinyNoGpu: return
  if not gpuOn or sp < 0 or sp >= prepSpans.len or maskAtlas.tex == Tex(0) or
     colorAtlas.tex == Tex(0) or getThreadId() != gpuThreadId or not be.ready(): return
  let s = prepSpans[sp]
  let lut = lutFor(color, s.emDev < 20)
  let lutBits = if lut == nil: 0'u64 else: 1'u64
  for i in s.a ..< s.a + s.n:
    let g = prepGlyphs[i]
    if g.slot < 0: continue
    let m = maskAt(g.slot)
    if m.w <= 0 or m.h <= 0: continue
    let key = maskKeys[g.slot] or (lutBits shl 61)
    if m.lcd and gpuCaps.blendColor:
      # (in the screen's color strips: in the color atlas, as `lcdQuad` puts it)
      if (key or (1'u64 shl 60)) in colorAtlas.map or m.a.len < 3 * m.w * m.h: continue
      if not colorAtlas.roomIn(m.w, m.h): break
      discard lcdPut(key or (1'u64 shl 60), m, lut)
    elif m.lcd: continue                  # (gray, made apart each time: `gpuVText`'s)
    else:
      if key in maskAtlas.map or m.a.len < m.w * m.h: continue
      if not maskAtlas.roomIn(m.w, m.h): break
      var data = unsafeAddr m.a[0]
      if lut != nil:
        scratchBytes.setLen(m.w * m.h)
        for j in 0 ..< m.w * m.h: scratchBytes[j] = lut[m.a[j]]
        data = addr scratchBytes[0]
      discard maskAtlas.atlasPut(key, m.w, m.h, data)
    if profOn: profCount("GPU glyphs sent ahead", 1)

proc gpuGlyphsExtra(color: uint32) =
  ## (0.99.17, `warmText`: the other quarters of a pixel of its lines' glyphs, put in the mask atlas
  ## only where it has room -- made to grow for them, it would be emptied of the lines' own)
  when tinyNoGpu: return
  if not gpuOn or maskAtlas.tex == Tex(0) or getThreadId() != gpuThreadId or not be.ready(): return
  for (slot, small) in warmExtra:
    let m = maskAt(slot)
    if m.w <= 0 or m.h <= 0 or m.lcd or m.a.len < m.w * m.h: continue
    let lut = lutFor(color, small)
    let key = maskKeys[slot] or ((if lut == nil: 0'u64 else: 1'u64) shl 61)
    if key in maskAtlas.map: continue
    if not maskAtlas.roomIn(m.w, m.h): break
    var data = unsafeAddr m.a[0]
    if lut != nil:
      scratchBytes.setLen(m.w * m.h)
      for j in 0 ..< m.w * m.h: scratchBytes[j] = lut[m.a[j]]
      data = addr scratchBytes[0]
    discard maskAtlas.atlasPut(key, m.w, m.h, data)

proc bitsMask(key: uint64; w, h: int; build: proc (put: proc (x, y: int) {.closure.}) {.closure.}): AtlasEntry =
  ## A mask made from pixels (a bitmap glyph, an icon's shape), in the atlas.
  maskAtlas.map.withValue(key, e):
    return e[]
  scratchBytes.setLen(w * h)
  for b in scratchBytes.mitems: b = 0
  build(proc (x, y: int) =
    if x >= 0 and y >= 0 and x < w and y < h: scratchBytes[y * w + x] = 255)
  maskAtlas.atlasPut(key, w, h, addr scratchBytes[0])

var sysTextNow: string

proc gpuSysText(c: Cmd; clip: Rect) =
  ## The platform's text (scripts the built-in fonts lack), as the driver
  ## hands it out (`renderText`): its coverage in the mask atlas, in the
  ## text's color. (A driver without it: not drawn on the GPU.)
  # (0.99.22: the text out of the arena into a string kept, not two new ones a draw)
  sysTextNow.setLen(c.b)
  if c.b > 0: copyMem(addr sysTextNow[0], unsafeAddr arena[c.a], c.b)
  let run = sysRunOf(sysTextNow, c.size, c.flags)
  if run == nil or run.w <= 0 or run.h <= 0: return
  var key = 0xcbf29ce484222325'u64
  for ch in sysTextNow: key = (key xor ord(ch).uint64) * 0x100000001B3'u64
  key = (7'u64 shl 56) xor (key shr 8) xor uint64(sysSize(pxScale, c.size) * 4 + int(c.flags and 3))
  let e = maskAtlas.atlasPut(key, run.w, run.h, addr run.cover[0])
  let y = c.r.y * pxScale + max(0, (c.r.h * pxScale - run.h) div 2)
  if e.w < 0:
    let x = float32(c.r.x * pxScale)
    drawnAside(tkMask, run.w, run.h, addr run.cover[0]):
      quad(x, float32(y), x + float32(run.w), float32(y + run.h), 0, 0, 1, 1, c.color and 0xFFFFFF'u32,
           uint8(textShows(c.color)), ModeMask, clip)
    return
  maskAtlas.atlasQuad(e, float32(c.r.x * pxScale), float32(y), float32(run.w), float32(run.h),
                      c.color and 0xFFFFFF'u32, uint8(textShows(c.color)), clip)

proc emojiPut(key: uint64; w, h: int; px: seq[uint32]): AtlasEntry =
  ## (0.99.50: an emoji's picture in the atlas of colors, whose pictures keep their colors whole: the
  ## shader makes them as much as they show)
  colorAtlas.map.withValue(key, found):
    return found[]
  scratchPx.setLen(w * h)
  for i in 0 ..< w * h:
    let v = px[i]
    let a = v shr 24
    if a == 0 or a == 255:
      scratchPx[i] = v
      continue
    var o = a shl 24
    for c in 0 .. 2: o = o or (min(255'u32, (((v shr (8 * c)) and 255) * 255 + a div 2) div a) shl (8 * c))
    scratchPx[i] = o
  colorAtlas.atlasPut(key, w, h, addr scratchPx[0])

proc gpuVText(c: Cmd; clip: Rect) =
  ## Vector text: the glyphs made ready as for the CPU, their masks drawn.
  var cc = c
  prepVText(cc)
  let sp = prepSpans[cc.mag - 1]
  let lut = lutFor(c.color, sp.emDev < 20)
  let lutBits = if lut == nil: 0'u64 else: 1'u64
  let st = styleOf(c.flags, c.size)
  let shows = uint8(textShows(c.color))        # (0.99.50: `withAlpha`'s text, Naqra's 5)
  let col = c.color and 0xFFFFFF'u32
  let whole = shows != 255 and overlaps(c)
  if whole:
    # (its letters laid on each other once: one mask of the line, the same however faint)
    var key = 0xcbf29ce484222325'u64
    for i in c.a ..< c.a + c.b: key = (key xor uint64(ord(arena[i]))) * 0x100000001B3'u64
    key = (key xor uint64(c.flags)) * 0x100000001B3'u64
    key = (key xor uint64(cast[uint32](sp.emDev))) * 0x100000001B3'u64
    key = (0x5F'u64 shl 56) xor (key shr 8)
    let at = lineMask(sp.a, sp.n, lut, faintLine)
    maskQuad(key, addr faintLine, at.x, at.y, col, clip, alpha = shows)
  for i in sp.a ..< sp.a + sp.n:
    let g = prepGlyphs[i]
    if g.slot <= EmojiSlot:
      # (0.99.50: an emoji's picture, in the atlas of colors)
      let p = addr emojiPics[EmojiSlot - g.slot]
      let e = emojiPut(p.key, p.w, p.h, p.px)
      if e.w >= 0: colorAtlas.atlasQuad(e, float32(g.x), float32(g.y), float32(p.w), float32(p.h), 0, shows, clip)
      else:
        drawnAside(tkColor, p.w, p.h, addr scratchPx[0]):
          quad(float32(g.x), float32(g.y), float32(g.x) + float32(p.w), float32(g.y) + float32(p.h), 0, 0, 1, 1, 0,
               shows, ModeColor, clip)
      continue
    if whole: continue
    let m = maskAt(g.slot)
    var key = if g.slot >= 0: maskKeys[g.slot] or (lutBits shl 61)
              else: (0x7F'u64 shl 56) or (uint64(gpuFrame and 0xFFFF) shl 24) or uint64(-g.slot) or
                    (lutBits shl 61)
    if m.lcd:
      # (in the color atlas: kept apart from its pictures by bit 60)
      if lcdQuad(key or (1'u64 shl 60), m, int(g.x), int(g.y), col, clip, lut, shows): continue
      # (a GPU without the blend color: its strips' middle, as gray)
      var gray = Mask(w: m.w, h: m.h, left: m.left, top: m.top)
      gray.a = newSeq[uint8](m.w * m.h)
      for j in 0 ..< m.w * m.h: gray.a[j] = m.a[3 * j + 1]
      maskQuad(key, addr gray, int(g.x), int(g.y), col, clip, lut, shows)
      continue
    maskQuad(key, m, int(g.x), int(g.y), col, clip, lut, shows)
  if st.underline or st.strike:
    let emDev = sp.emDev
    let base = int(sp.base)
    let t = max(1, int(round(emDev / 14)))
    let w = c.r.w * pxScale
    if st.underline:
      let y = base + max(1, int(round(emDev * 0.09)))
      quad(float32(c.r.x * pxScale), float32(y), float32(c.r.x * pxScale + w), float32(y + t),
           0, 0, 0, 0, col, shows, ModeSolid, clip)
    if st.strike:
      let y = base - int(round(emDev * 0.3))
      quad(float32(c.r.x * pxScale), float32(y), float32(c.r.x * pxScale + w), float32(y + t),
           0, 0, 0, 0, col, shows, ModeSolid, clip)

proc gpuRound(c: Cmd; clip: Rect): bool =
  ## A rectangle with rounded corners, its frame or its soft edge (`PathRound`), one rectangle
  ## its shader draws (0.99.11): each pixel's cover as the CPU's `roundAt` works it out, from the
  ## same numbers -- no corner made as a mask, sent or kept; one that grows, or whose corners do,
  ## each frame sends nothing.
  let g = roundGeom(c)
  if g.x1 <= g.x0 or g.y1 <= g.y0: return true
  let ext = if g.soft: float32(ceil(g.blur / 2) + 1) else: 0'f32
  let (hx, hy) = ((g.x1 - g.x0) / 2, (g.y1 - g.y0) / 2)
  let al = c.color shr 24
  let flags = ord(g.smooth) or (ord(g.frame) shl 1) or (ord(g.soft) shl 2) or (ord(g.hollow) shl 3)
  let second = if g.frame: g.ix0 - g.x0 elif g.soft: g.blur else: 0'f32
  let (mx, my) = (g.x0 + hx, g.y0 + hy)
  let col = c.color and 0xFFFFFF'u32
  let a8 = if al == 0: 255'u8 else: uint8(al)
  # (0.99.36: a big one -- GPUI's overdraw -- its middle, where it covers all or nothing, apart:
  # drawn as a plain fill, or not at all (a frame's, a shadow's under its surface); its shader
  # only round it. Its rows past its corners' and columns past its edges', a pixel to spare)
  var hole = Rect()
  var solid = false
  if g.soft:
    let m = max(g.rad, g.blur / 2) + 1
    hole = rect(int(ceil(g.x0 + g.blur / 2 + 1)), int(ceil(g.y0 + m)),
                int(floor(g.x1 - g.blur / 2 - 1)) - int(ceil(g.x0 + g.blur / 2 + 1)),
                int(floor(g.y1 - m)) - int(ceil(g.y0 + m)))
    solid = not g.hollow
  elif g.frame:
    let fw = g.ix0 - g.x0
    let m = max(g.rad, fw + max(0'f32, g.rad - fw)) + 1
    hole = rect(int(ceil(g.x0 + fw + 1)), int(ceil(g.y0 + m)),
                int(floor(g.x1 - fw - 1)) - int(ceil(g.x0 + fw + 1)),
                int(floor(g.y1 - m)) - int(ceil(g.y0 + m)))
  else:
    let m = max(g.rad, 0.5'f32) + 1
    hole = rect(int(ceil(g.x0)), int(ceil(g.y0 + m)), int(floor(g.x1)) - int(ceil(g.x0)),
                int(floor(g.y1 - m)) - int(ceil(g.y0 + m)))
    solid = true
  if hole.w >= 48 and hole.h >= 48 and gpuCoverCut:
    let (qx0, qy0, qx1, qy1) = (int(floor(g.x0 - ext)), int(floor(g.y0 - ext)), int(ceil(g.x1 + ext)),
                                int(ceil(g.y1 + ext)))
    template part(r: Rect) =
      let pc = intersect(clip, r)
      if pc.w > 0 and pc.h > 0:
        quad(g.x0 - ext, g.y0 - ext, g.x1 + ext, g.y1 + ext, mx, my, mx, my, col, a8, ModeRound, pc,
             uint8(flags), shape = [hx, hy, g.rad, second])
    part(rect(qx0, qy0, qx1 - qx0, hole.y - qy0))                                  # (over it)
    part(rect(qx0, hole.y + hole.h, qx1 - qx0, qy1 - hole.y - hole.h))             # (under it)
    part(rect(qx0, hole.y, hole.x - qx0, hole.h))                                  # (left of it)
    part(rect(hole.x + hole.w, hole.y, qx1 - hole.x - hole.w, hole.h))             # (right of it)
    if solid:
      quad(float32(hole.x), float32(hole.y), float32(hole.x + hole.w), float32(hole.y + hole.h), 0, 0, 0, 0,
           col, a8, ModeSolid, clip)
    inc gpuCut.middles
    return true
  quad(g.x0 - ext, g.y0 - ext, g.x1 + ext, g.y1 + ext, mx, my, mx, my, col, a8, ModeRound, clip,
       uint8(flags), shape = [hx, hy, g.rad, second])
  true

proc gpuPath(c: Cmd; screen: Rect) =
  # (kept in its clip, as the CPU draws it: a canvas's shapes stay out of the
  # bars over and under it)
  let clip = intersect(screen, devClip(c.clip))
  let cl = intersect(clip, devClip(c.r))
  if cl.w <= 0 or cl.h <= 0: return
  let al = c.color shr 24
  if (c.flags and 1) != 0:
    # (shaded: the corners' colors from its top's to its foot's -- the GPU between them)
    let ks = float32(max(1, pxScale))
    shadeNow = (true, float32(c.r.y) * ks, float32(c.r.y + c.r.h) * ks, c.color and 0xFFFFFF'u32,
                cast[uint32](c.mag) and 0xFFFFFF'u32, (c.flags and 64) != 0,   # (PathFade: its alphas too)
                uint32(c.flags shr 8), cast[uint32](c.mag) shr 24)
  defer: shadeNow.on = false
  if (c.flags and PathRound) != 0 and gpuRound(c, clip): return
  let kind = c.flags and PathKind
  if kind == PathLine:
    # (0.99.11: a thick line, its shader's: no mask -- a clock's hand turning each frame sends nothing)
    let g = lineOf(c)
    let e = g.hl + g.hw + 1
    quad(g.cx - e, g.cy - e, g.cx + e, g.cy + e, g.cx, g.cy, g.cx, g.cy, c.color and 0xFFFFFF'u32,
         if al == 0: 255'u8 else: uint8(al), ModeLine, cl, shape = [g.hl, g.hw, g.ux, g.uy])
    return
  if kind == PathArc:
    # (0.99.11: an arc, its shader's -- a dial's value growing each frame sends nothing)
    let g = arcOf(c)
    let e = g.r + g.hw + 1
    # (its middle's way as an angle -- cos and sin of it in the shader --; its round ends a byte)
    quad(g.cx - e, g.cy - e, g.cx + e, g.cy + e, g.cx, g.cy, g.cx, g.cy, c.color and 0xFFFFFF'u32,
         if al == 0: 255'u8 else: uint8(al), ModeArc, cl, uint8(ord(g.round)),
         shape = [g.r, g.hw, g.hs, float32(arctan2(g.sm, g.cm))])
    return
  if (c.flags and (PathKindDiscs or PathShaded)) == PathDiscs:
    # (0.99.35: many discs, one command: a quad each of the disc's shader, all in this draw)
    let s = float32(pxScale)
    let r16 = clamp(int(c.size * s * 16 + 0.5), 1, 65535)
    let e = c.size * s + 1
    var k = c.a.int
    while k + 9 < c.a.int + c.b.int:
      let cx = (pathArena[k] + pathArena[k + 4]) / 2 * s
      let cy = (pathArena[k + 3] + pathArena[k + 7]) / 2 * s
      quad(cx - e, cy - e, cx + e, cy + e, cx, cy, cx, cy, c.color and 0xFFFFFF'u32,
           if al == 0: 255'u8 else: uint8(al), ModeDisc, cl, 0'u8, p2 = uint8(r16 shr 8),
           p3 = uint8(r16 and 255))
      k += 10
    return
  if (c.flags and (PathCircle or PathShaded)) == PathCircle:
    # (0.99.9: a disc or a ring, its shader's: no mask made, uploaded nor kept -- one that grows
    # each frame costs no more than one that stays)
    let g = circleOf(c)
    let e = g.r + 1
    quad(g.cx - e, g.cy - e, g.cx + e, g.cy + e, g.cx, g.cy, g.cx, g.cy, c.color and 0xFFFFFF'u32,
         if al == 0: 255'u8 else: uint8(al), ModeDisc, cl, g.holeB, p2 = uint8(g.r16 shr 8),
         p3 = uint8(g.r16 and 255))
    return
  # (a see-through rectangle, as `fill` makes them: a rectangle)
  if c.b == 10:
    template p: untyped = pathArena          # (not a copy of the whole arena per shape)
    let a = c.a.int
    let s = float32(pxScale)
    let xs = [p[a] * s, p[a + 2] * s, p[a + 4] * s, p[a + 6] * s]
    let ys = [p[a + 1] * s, p[a + 3] * s, p[a + 5] * s, p[a + 7] * s]
    if xs[0] == xs[3] and xs[1] == xs[2] and ys[0] == ys[1] and ys[2] == ys[3] and
       xs[0] == round(xs[0]) and xs[1] == round(xs[1]) and ys[0] == round(ys[0]) and ys[2] == round(ys[2]):
      quad(min(xs[0], xs[1]), min(ys[0], ys[2]), max(xs[0], xs[1]), max(ys[0], ys[2]), 0, 0, 0, 0,
           c.color and 0xFFFFFF'u32, if al == 0: 255'u8 else: uint8(al), ModeSolid, clip)
      return
  # (the shape's mask is what it covers of `cl` at this scale: one already in
  # the atlas is drawn as it is, not rasterized again every frame. 0.99.14: a shape of one color
  # keyed by its shape alone, its color and alpha given as it is drawn -- one fading, or changing
  # color, each frame sends nothing: Dial's dots under a blur sent theirs each frame)
  let plain = (c.flags and (PathShaded or PathFade)) == 0
  var key = c.h
  if plain:
    # (0.99.44: keyed without where it is -- its points are hashed from its first, `endPath` -- so
    # one moved whole pixels, a sheet sliding in or a list the GPU scrolls, is drawn from what was
    # kept of it: GPUI Fast's path cache. What it covers of its box is in the key.)
    var g = c
    g.color = 0
    g.r.x = 0
    g.r.y = 0
    g.clip = Rect()
    key = cmdHash(g)
    mix(key, c.ch)
    mixRect(key, rect(cl.x - c.r.x * pxScale, cl.y - c.r.y * pxScale, cl.w, cl.h))
  else: mixRect(key, cl)
  mix(key, uint64(pxScale))
  key = (4'u64 shl 56) xor (key shr 8)
  let alpha = if plain and al != 0: uint8(al) else: 255'u8
  maskAtlas.map.withValue(key, e):
    maskAtlas.atlasQuad(e[], float32(cl.x - 1), float32(cl.y), float32(e.w), float32(e.h),
                        c.color and 0xFFFFFF'u32, alpha, clip)
    return
  # (0.99.36: one not drawn before, covered by the GPU -- its edges sent, not its mask made)
  # (0.99.37: and one that stays, from its tiles kept -- no mask made on the CPU the second time)
  if gpuPathCover and
     coverQuad(c, cl, clip, key, c.color and 0xFFFFFF'u32, if al != 0: uint8(al) else: 255'u8): return
  if not spend(cl.w * cl.h) and not heldThere(onScreenNow(cl)):
    gpuDeferred.add onScreenNow(cl)              # (0.99.7: past this frame's budget: drawn in the next)
    if profOn: profCount("GPU uploads held for the next frame", 1)
    return
  madeShapes.add onScreenNow(cl)
  # (0.99.24: into a mask kept for the next shape -- a raster and a mask were made each, a chart's
  # changing area or a blob 18 allocations a frame)
  var pc = c
  if plain: pc.color = pc.color and 0xFFFFFF'u32
  pathMaskInto(pc, cl, gpuPathRaster, gpuPathMask)
  template m: untyped = gpuPathMask
  # (0.99.24: one not drawn before by strips -- its edges alone sent --; drawn so again, a shape
  # that stays: its whole mask then, kept)
  if gpuStrips and key notin stripSeen and
     stripsQuad(key, unsafeAddr m, cl.x - 1, cl.y, c.color and 0xFFFFFF'u32, clip, alpha): return
  maskQuad(key, unsafeAddr m, cl.x - 1, cl.y, c.color and 0xFFFFFF'u32, clip, alpha = alpha)

proc gpuDots(c: Cmd; clip: Rect) =
  let s = pxScale
  let r = c.r
  let cl = intersect(clip, devClip(c.clip))
  template q(x, y, w, h: int) =
    quad(float32(x * s), float32(y * s), float32((x + w) * s), float32((y + h) * s), 0, 0, 0, 0,
         c.color, 255, ModeChecker, cl, uint8(s))
  if c.bold:
    q(r.x, r.y, r.w, r.h)
  else:
    q(r.x, r.y, r.w, 1)
    if r.h > 1: q(r.x, r.y + r.h - 1, r.w, 1)
    if r.h > 2:
      q(r.x, r.y + 1, 1, r.h - 2)
      q(r.x + r.w - 1, r.y + 1, 1, r.h - 2)

proc gpuLine(c: Cmd; clip: Rect) =
  let cl = intersect(clip, devClip(c.clip))
  let s = pxScale
  var x = c.r.x
  var y = c.r.y
  let x2 = c.r.w
  let y2 = c.r.h
  let dx = abs(x2 - x)
  let dy = -abs(y2 - y)
  let sx = if x < x2: 1 else: -1
  let sy = if y < y2: 1 else: -1
  var err = dx + dy
  while true:
    quad(float32(x * s), float32(y * s), float32((x + 1) * s), float32((y + 1) * s), 0, 0, 0, 0,
         c.color, 255, ModeSolid, cl)
    if x == x2 and y == y2: break
    let e2 = 2 * err
    if e2 >= dy:
      err += dy
      x += sx
    if e2 <= dx:
      err += dx
      y += sy

proc colorPicture(key: uint64; w, h: int; src: proc (i: int): uint32 {.closure.}): AtlasEntry =
  ## A picture in the color atlas (alpha 0 or 255, as the CPU draws icons).
  colorAtlas.map.withValue(key, e):
    return e[]
  scratchPx.setLen(w * h)
  for i in 0 ..< w * h:
    let p = src(i)
    scratchPx[i] = if (p shr 24) != 0: p or 0xFF000000'u32 else: 0'u32
  colorAtlas.atlasPut(key, w, h, addr scratchPx[0])

# (0.99.22: what the atlas lacks made in procs of their own, called only then -- a closure in a
# proc makes its room at each call, the picture in the atlas or not)
template atlasOr(a: Atlas; key: uint64; make: untyped): AtlasEntry =
  var found: AtlasEntry
  var has = false
  a.map.withValue(key, e):
    found = e[]
    has = true
  if not has: found = make
  found

proc makeImage(key: uint64; w, h, a: int): AtlasEntry =
  colorPicture(key, w, h, proc (i: int): uint32 = imgArena[a + i])

proc makePix(key: uint64; ic: ptr Icon): AtlasEntry =
  colorPicture(key, ic.w, ic.h, proc (i: int): uint32 = ic.px[i])

proc makePixEmboss(key: uint64; ic: ptr Icon): AtlasEntry =
  let iw = ic.w
  let ih = ic.h
  bitsMask(key, iw, ih, proc (put: proc (x, y: int) {.closure.}) =
    for j in 0 ..< ih:
      for i in 0 ..< iw:
        let p = ic.px[j * iw + i]
        if (p shr 24) == 0: continue
        let luma = ((p shr 16) and 0xFF) * 3 + ((p shr 8) and 0xFF) * 6 + (p and 0xFF)
        if luma < 1300: put(i, j))

proc gpuImage(c: Cmd; clip: Rect) =
  let cl = intersect(clip, devClip(c.clip))
  let m = max(1, c.mag.int)
  let w = c.b.int
  let h = c.r.h div m
  if w <= 0 or h <= 0: return
  var key = 0xcbf29ce484222325'u64
  for i in 0 ..< w * h: key = (key xor uint64(imgArena[c.a.int + i])) * 0x100000001B3'u64
  key = (5'u64 shl 56) xor (key shr 8) xor uint64(w)
  let e = colorAtlas.atlasOr(key, makeImage(key, w, h, c.a.int))
  let s = pxScale * m
  if e.w < 0:
    let (x, y) = (float32(c.r.x * pxScale), float32(c.r.y * pxScale))
    drawnAside(tkColor, w, h, addr scratchPx[0]):
      quad(x, y, x + float32(w * s), y + float32(h * s), 0, 0, 1, 1, 0, 255, ModeColor, cl)
    return
  colorAtlas.atlasQuad(e, float32(c.r.x * pxScale), float32(c.r.y * pxScale), float32(w * s),
                       float32(h * s), 0, 255, cl)

proc gpuPixIcon(c: Cmd; clip: Rect) =
  let cl = intersect(clip, devClip(c.clip))
  if cl.w <= 0 or cl.h <= 0 or c.a < 0 or c.a.int >= pixIcons.len: return
  let boxW = c.r.w * pxScale
  let boxH = c.r.h * pxScale
  let (big, f0, size) = pixArt(c.a.int, if c.r.w > c.r.h * 2: boxH else: min(boxW + 2 * pxScale, boxH))
  let ic0 = if big: addr pixIcons[c.a].big else: addr pixIcons[c.a].small
  if ic0.w <= 0 or ic0.px.len < ic0.w * ic0.h: return
  let ox = c.r.x * pxScale + (boxW - size) div 2
  let oy = c.r.y * pxScale + (boxH - size) div 2
  let d0 = max(1, f0 div 2)
  let (ic, f) = hdArt(ic0, c.a.int, big, f0)
  let iw = ic.w
  let ih = ic.h
  let hk = (uint64(iw) shl 40) or (uint64(pixMadeOf(c.a.int)) shl 24)   # (the HD art: another picture; 0.99.60: one set after)
  if c.flags != 0:
    # disabled: the dark pixels embossed (white, then gray one pixel up-left)
    let key = (7'u64 shl 56) or (uint64(c.a) shl 1) or uint64(ord(big)) or hk
    let e = maskAtlas.atlasOr(key, makePixEmboss(key, ic))
    let d = float32(d0)
    if e.w < 0:
      drawnAside(tkMask, iw, ih, addr scratchBytes[0]):
        for (by, col) in [(d, 0xFFFFFF'u32), (0'f32, 0x808080'u32)]:
          let (x, y) = (float32(ox) + by, float32(oy) + by)
          quad(x, y, x + float32(iw * f), y + float32(ih * f), 0, 0, 1, 1, col, 255, ModeMask, cl)
      return
    maskAtlas.atlasQuad(e, float32(ox) + d, float32(oy) + d, float32(iw * f), float32(ih * f),
                        0xFFFFFF'u32, 255, cl)
    maskAtlas.atlasQuad(e, float32(ox), float32(oy), float32(iw * f), float32(ih * f),
                        0x808080'u32, 255, cl)
    return
  let key = (6'u64 shl 56) or (uint64(c.a) shl 1) or uint64(ord(big)) or hk
  let e = colorAtlas.atlasOr(key, makePix(key, ic))
  if e.w < 0:
    let (x, y) = (float32(ox), float32(oy))
    drawnAside(tkColor, iw, ih, addr scratchPx[0]):
      quad(x, y, x + float32(iw * f), y + float32(ih * f), 0, 0, 1, 1, 0, 255, ModeColor, cl)
    return
  colorAtlas.atlasQuad(e, float32(ox), float32(oy), float32(iw * f), float32(ih * f), 0, 255, cl)

proc edgeColors(row: ptr UncheckedArray[uint32]; px: ptr UncheckedArray[uint32]; pw, ph, x0, y, n: int) =
  ## (0.99.59, Daftar's) The clear pixels of a row to be sent -- `n` of picture `px` (`pw` x `ph`) from `x0`, `y` --
  ## that touch one that shows take its color, clear as they are: read between two pixels, the GPU mixed the black of
  ## 0x00000000 in, a dark line round a picture drawn bigger.
  # (what shows in the three pixels of a column, one over the other. Most of a picture is far from any edge: sixteen
  # columns with nothing in them, or sixteen pixels that all show, are passed over at once)
  let above = max(0, y - 1) * pw
  let here = y * pw
  let under = min(ph - 1, y + 1) * pw
  template shown(x: int): uint32 =
    (if x < 0 or x >= pw: 0'u32 else: (px[above + x] or px[here + x] or px[under + x]) shr 24)
  var i = 0
  while i < n:
    let x = x0 + i
    if i + 16 < n and x + 16 < pw:
      var some = shown(x - 1) shl 24
      var all = 0xFFFFFFFF'u32
      for k in 0 .. 16:
        some = some or px[above + x + k] or px[here + x + k] or px[under + x + k]
        all = all and px[here + x + k]
      if (some shr 24) == 0 or (all shr 24) != 0:
        i += 16
        continue
    for i in i ..< min(n, i + 16):
      let x = x0 + i
      if (row[i] shr 24) != 0 or (shown(x - 1) or shown(x) or shown(x + 1)) == 0: continue
      var r, g, b, sum = 0'u32
      for ny in max(0, y - 1) .. min(ph - 1, y + 1):
        for nx in max(0, x - 1) .. min(pw - 1, x + 1):
          let v = px[ny * pw + nx]
          let a = v shr 24
          if a == 0: continue
          r += a * ((v shr 16) and 255)
          g += a * ((v shr 8) and 255)
          b += a * (v and 255)
          sum += a
      row[i] = ((r div sum) shl 16) or ((g div sum) shl 8) or (b div sum)
    i += 16

proc uploadRows(t: TexTile; px: ptr UncheckedArray[uint32]; pw: int; y0, y1: int; full: bool; soft = 0) =
  ## Rows `y0 ..< y1` of the pixels (`pw` wide) that are in tile `t`, sent
  ## (all of the tile when `full`). `soft`: the picture's height, its clear pixels' colors seen to (`edgeColors`).
  let ra = if full: t.y else: max(y0, t.y)
  let rb = if full: t.y + t.h else: min(y1, t.y + t.h)
  if rb <= ra: return
  if soft > 0:
    # (a band at a time: no second copy of a big picture)
    if profOn: profCount("GPU picture pixels sent", t.w * (rb - ra))
    var y = ra
    while y < rb:
      let n = min(128, rb - y)
      scratchPx.setLen(t.w * n)
      for k in 0 ..< n:
        let row = cast[ptr UncheckedArray[uint32]](addr scratchPx[k * t.w])
        copyMem(row, addr px[(y + k) * pw + t.x], t.w * 4)
        edgeColors(row, px, pw, soft, t.x, y + k, t.w)
      updateTex(t.tex, tkColor, 0, y - t.y, t.w, n, addr scratchPx[0])
      y += n
    return
  if profOn: profCount("GPU picture pixels sent", t.w * (rb - ra))
  var p: pointer
  if t.x == 0 and t.w == pw:
    p = addr px[ra * pw]
  else:
    scratchPx.setLen(t.w * (rb - ra))
    for y in ra ..< rb:
      copyMem(addr scratchPx[(y - ra) * t.w], addr px[y * pw + t.x], t.w * 4)
    p = addr scratchPx[0]
  updateTex(t.tex, tkColor, 0, ra - t.y, t.w, rb - ra, p)

const
  PageSide = 512         ## (0.99.21) a page of small pictures: its side (1 MB: a thumbnail's six)
  PagedMost = 254        ## ... the largest picture put in one, each side
  PagesMost = 8          ## ... of each kind at most: past them a picture has a texture of its own
  PagedChanges = 3       ## ... a picture changed more often (an animation): one of its own -- a page
                         ## written while the GPU still draws from it may be copied whole first

proc pageTile(w, h: int; kind: TexKind): TexTile =
  ## (room for a `w` x `h` picture in a page of `kind` -- a pixel round it --; `page` -1: none,
  ## too big or the pages full)
  if w > PagedMost or h > PagedMost or w <= 0 or h <= 0 or kind notin {tkColor, tkRgb565}: return TexTile(page: -1)
  let side = min(PageSide, maxTex)
  if w + 2 > side or h + 2 > side: return TexTile(page: -1)
  var made = 0
  for i in 0 ..< picPages.len:
    if picPages[i].tex == Tex(0) or picPages[i].fmt != kind: continue
    inc made
    let at = picPages[i].skyFit(w + 2, h + 2)
    if at.x >= 0:
      picPages[i].skyAdd(at.i, at.x, at.y, w + 2, h + 2)
      inc pageLive[i]
      return TexTile(tex: picPages[i].tex, w: w, h: h, page: i, ox: at.x + 1, oy: at.y + 1)
  if made >= PagesMost: return TexTile(page: -1)
  var slot = -1
  for i in 0 ..< picPages.len:
    if picPages[i].tex == Tex(0):
      slot = i
      break
  if slot < 0:
    picPages.add Atlas()
    pageLive.add 0
    slot = picPages.high
  picPages[slot].initAtlas(side, side, kind)
  if picPages[slot].tex == Tex(0):
    picPages[slot] = Atlas()
    return TexTile(page: -1)
  let at = picPages[slot].skyFit(w + 2, h + 2)
  picPages[slot].skyAdd(at.i, at.x, at.y, w + 2, h + 2)
  pageLive[slot] = 1
  return TexTile(tex: picPages[slot].tex, w: w, h: h, page: slot, ox: at.x + 1, oy: at.y + 1)

proc uploadPaged(t: TexTile; px: ptr UncheckedArray[uint32]; pw: int; y0 = 0; y1 = high(int); soft = 0) =
  ## (a picture in a page sent -- its rows `y0 ..< y1` --, a pixel round it its edges' own: nothing
  ## of its neighbours read when it is drawn between pixels)
  let w = t.w
  let h = t.h
  let gw = w + 2
  let ra = max(y0, 0)
  let rb = min(y1, h)
  if rb <= ra: return
  let a = if ra == 0: -1 else: ra             # (the first row and the last: their edge's too)
  let b = if rb == h: h + 1 else: rb
  if (ra == 0 and rb == h) or pw != w or soft > 0:
    # (all of it, or rows not lying one after another: copied with their edge, one upload)
    scratchPx.setLen(gw * (b - a))
    for y in a ..< b:
      let src = clamp(y, 0, h - 1) * pw
      let dst = (y - a) * gw
      copyMem(addr scratchPx[dst + 1], addr px[src], w * 4)
      if soft > 0:
        edgeColors(cast[ptr UncheckedArray[uint32]](addr scratchPx[dst + 1]), px, pw, soft, 0, clamp(y, 0, h - 1), w)
      scratchPx[dst] = scratchPx[dst + 1]
      scratchPx[dst + w + 1] = scratchPx[dst + w]
    if profOn: profCount("GPU picture pixels sent", gw * (b - a))
    updateTex(t.tex, tkColor, t.ox - 1, t.oy + a, gw, b - a, addr scratchPx[0])
    return
  # (rows of it -- an animation's frame --: sent as they are kept, not copied first; the column
  # each side of them, and the row of the edge above or under when it is the first or the last)
  updateTex(t.tex, tkColor, t.ox, t.oy + ra, w, rb - ra, addr px[ra * pw])
  scratchPx.setLen(b - a)
  for side in 0 .. 1:
    let x = if side == 0: 0 else: w - 1
    for y in a ..< b: scratchPx[y - a] = px[clamp(y, 0, h - 1) * pw + x]
    updateTex(t.tex, tkColor, (if side == 0: t.ox - 1 else: t.ox + w), t.oy + a, 1, b - a, addr scratchPx[0])
  if ra == 0: updateTex(t.tex, tkColor, t.ox, t.oy - 1, w, 1, addr px[0])
  if rb == h: updateTex(t.tex, tkColor, t.ox, t.oy + h, w, 1, addr px[(h - 1) * pw])
  if profOn:
    profCount("GPU picture pixels sent", w * (rb - ra) + 2 * (b - a) + w * (ord(ra == 0) + ord(rb == h)))

proc syncPixels(e: var TexEntry; px: ptr UncheckedArray[uint32]; w, h: int; dirty: Rect; whole: bool;
                pageable = false) =
  ## The textures of a picture brought up to date: made again (in tiles no
  ## bigger than the GPU takes) when `whole` or of another size, else only
  ## the rows of `dirty` sent. `pageable` (0.99.21): a small one goes in a page of them.
  e.used = gpuFrame
  let soft = if e.soft: h else: 0
  # (a pixel that shows now, or no more, is the color of the clear ones round it)
  let dirty = if e.soft and dirty.h > 0: intersect(rect(dirty.x - 1, dirty.y - 1, dirty.w + 2, dirty.h + 2), rect(0, 0, w, h))
              else: dirty
  var whole = whole
  if e.tiles.len == 1 and e.tiles[0].page >= 0:
    # (one in a page, changed: sent in its place, its changed rows only -- past a few changes, a
    # texture of its own)
    inc e.changes
    if e.changes > PagedChanges: whole = true
    elif e.w == w and e.h == h:
      if whole: uploadPaged(e.tiles[0], px, w, soft = soft)
      elif dirty.w > 0 and dirty.h > 0: uploadPaged(e.tiles[0], px, w, dirty.y, dirty.y + dirty.h, soft)
      return
  if whole or e.w != w or e.h != h or e.tiles.len == 0:
    for t in e.tiles: freeTile(t)
    e.tiles.setLen(0)
    e.w = w
    e.h = h
    if pageable and e.changes <= PagedChanges:
      let t = pageTile(w, h, tkColor)
      if t.page >= 0:
        uploadPaged(t, px, w, soft = soft)
        e.tiles.add t
        return
    let ts = max(64, maxTex)
    var y = 0
    while y < h:
      var x = 0
      let th = min(ts, h - y)
      while x < w:
        let tw = min(ts, w - x)
        let t = ownTile(newTex(tw, th, tkColor, nil), x, y, tw, th)
        uploadRows(t, px, w, 0, 0, true, soft)
        e.tiles.add t
        x += tw
      y += th
  elif dirty.w > 0 and dirty.h > 0:
    for t in e.tiles:
      if t.page >= 0: uploadPaged(t, px, w, dirty.y, dirty.y + dirty.h, soft)
      elif dirty.x < t.x + t.w and dirty.x + dirty.w > t.x:
        uploadRows(t, px, w, dirty.y, dirty.y + dirty.h, false, soft)

var scratch16: seq[uint16]

proc uploadPacked(t: TexTile; b: Bitmap; y0, y1: int; full: bool) =
  ## (0.99.1) Rows of a packed picture sent as they are kept, two bytes a pixel on the GPU too:
  ## bfRgb565 its red and blue swapped (the shader reads the kit's pixels blue first), bfAlpha8
  ## as white at its alpha -- its ink the quad's color.
  let ra = if full: t.y else: max(y0, t.y)
  let rb = if full: t.y + t.h else: min(y1, t.y + t.h)
  if rb <= ra: return
  scratch16.setLen(t.w * (rb - ra))
  for y in ra ..< rb:
    for x in 0 ..< t.w:
      let i = y * b.w + t.x + x
      scratch16[(y - ra) * t.w + x] =
        if b.format == bfRgb565:
          let v = uint16(b.packed[2 * i]) or uint16(b.packed[2 * i + 1]) shl 8
          (v and 0x07E0'u16) or (v shr 11) or ((v and 0x1F'u16) shl 11)
        else: 0x00FF'u16 or (uint16(b.packed[i]) shl 8)          # (luminance 255, then alpha)
  updateTex(t.tex, (if b.format == bfRgb565: tkRgb565 else: tkGrayAlpha), 0, ra - t.y, t.w, rb - ra,
                   addr scratch16[0])

proc uploadPagedPacked(t: TexTile; b: Bitmap) =
  ## (as `uploadPaged`, a bfRgb565 picture: two bytes a pixel, its red and blue swapped)
  let w = t.w
  let h = t.h
  let gw = w + 2
  scratch16.setLen(gw * (h + 2))
  for y in -1 .. h:
    let sy = clamp(y, 0, h - 1)
    for x in -1 .. w:
      let i = sy * b.w + clamp(x, 0, w - 1)
      let v = uint16(b.packed[2 * i]) or uint16(b.packed[2 * i + 1]) shl 8
      scratch16[(y + 1) * gw + x + 1] = (v and 0x07E0'u16) or (v shr 11) or ((v and 0x1F'u16) shl 11)
  if profOn: profCount("GPU picture pixels sent", gw * (h + 2))
  updateTex(t.tex, tkRgb565, t.ox - 1, t.oy - 1, gw, h + 2, addr scratch16[0])

proc syncPacked(e: var TexEntry; b: Bitmap; dirty: Rect; whole: bool) =
  ## (as `syncPixels`, for a packed picture; a small bfRgb565 one in a page: 0.99.21)
  e.used = gpuFrame
  e.packed = true
  var whole = whole
  if e.tiles.len == 1 and e.tiles[0].page >= 0:
    inc e.changes
    if e.changes > PagedChanges: whole = true
    elif e.w == b.w and e.h == b.h and b.format == bfRgb565:
      uploadPagedPacked(e.tiles[0], b)              # (in its place: sent whole, small)
      return
  if whole or e.w != b.w or e.h != b.h or e.tiles.len == 0:
    for t in e.tiles: freeTile(t)
    e.tiles.setLen(0)
    e.w = b.w
    e.h = b.h
    if b.format == bfRgb565 and e.changes <= PagedChanges:
      let t = pageTile(b.w, b.h, tkRgb565)
      if t.page >= 0:
        uploadPagedPacked(t, b)
        e.tiles.add t
        return
    let ts = max(64, maxTex)
    var y = 0
    while y < b.h:
      var x = 0
      let th = min(ts, b.h - y)
      while x < b.w:
        let tw = min(ts, b.w - x)
        let t = ownTile(newTex(tw, th, (if b.format == bfRgb565: tkRgb565 else: tkGrayAlpha), nil),
                        x, y, tw, th)
        uploadPacked(t, b, 0, 0, true)
        e.tiles.add t
        x += tw
      y += th
  elif dirty.w > 0 and dirty.h > 0:
    for t in e.tiles:
      if t.page >= 0: uploadPagedPacked(t, b)        # (small: sent whole)
      elif dirty.x < t.x + t.w and dirty.x + dirty.w > t.x:
        uploadPacked(t, b, dirty.y, dirty.y + dirty.h, false)

var etc2Px: seq[uint32]             ## (a GPU without ETC2: a picture of it unpacked to be sent)

proc syncEtc2(e: var TexEntry; b: Bitmap) =
  ## (0.99.22) An ETC2 picture's texture: its blocks as they are, where the GPU reads them and it
  ## fits one texture -- else unpacked and sent as any picture's (in tiles), not kept unpacked.
  for t in e.tiles: freeTile(t)
  e.tiles.setLen(0)
  e.w = b.w
  e.h = b.h
  e.packed = false
  e.etc2 = 0
  let alpha = b.format == bfEtc2Alpha
  if gpuCaps.etc2 and b.w <= maxTex and b.h <= maxTex:
    let tex = newTex(b.w, b.h, (if alpha: tkEtc2Alpha else: tkEtc2), unsafeAddr b.packed[0])
    if tex != Tex(0):
      e.tiles.add ownTile(tex, 0, 0, b.w, b.h)
      e.etc2 = (if alpha: 2 else: 1)
      return
  when not defined(retroTiny) or defined(retroEtc2): etc2Decode(b.w, b.h, b.packed, alpha, etc2Px)
  if etc2Px.len > 0:
    syncPixels(e, cast[ptr UncheckedArray[uint32]](addr etc2Px[0]), b.w, b.h, rect(0, 0, 0, 0), true)
  etc2Px = @[]                          # (a big poster's pixels: not kept)

proc syncBitmap(b: Bitmap; between = false): ptr TexEntry =
  ## The bitmap's textures, brought up to date (only the rows that changed
  ## sent again, when that is all). `between`: read between its pixels now -- one with clear pixels sent with their
  ## colors seen to from here on (`edgeColors`).
  let key = cast[pointer](b)
  result = addr texCache.mgetOrPut(key, TexEntry())
  if not b.pixelsReady:
    result.used = gpuFrame                # (0.99.11: held by the GPU alone -- `releasePixels`)
    return
  if b.format in {bfEtc2, bfEtc2Alpha}:
    if result.whole != b.whole or result.stamp != b.stamp or result.tiles.len == 0 or
       result.w != b.w or result.h != b.h:
      syncEtc2(result[], b)
      result.whole = b.whole
      result.stamp = b.stamp
    result.used = gpuFrame
    return
  if b.format != bfArgb32:
    if result.whole != b.whole or result.tiles.len == 0 or result.w != b.w or result.h != b.h:
      syncPacked(result[], b, rect(0, 0, 0, 0), true)
      result.whole = b.whole
      result.stamp = b.stamp
    elif result.stamp != b.stamp:
      syncPacked(result[], b, (if b.dirty.w > 0: b.dirty else: rect(0, 0, b.w, b.h)), false)
      result.stamp = b.stamp
    result.used = gpuFrame
    return
  let px = cast[ptr UncheckedArray[uint32]](unsafeAddr b.px[0])
  let softNow = between and not b.opaque and not result.soft
  if softNow: result.soft = true
  if softNow or result.whole != b.whole or result.tiles.len == 0 or result.w != b.w or result.h != b.h:
    syncPixels(result[], px, b.w, b.h, rect(0, 0, 0, 0), true, pageable = true)
    result.whole = b.whole
    result.stamp = b.stamp
  elif result.stamp != b.stamp:
    syncPixels(result[], px, b.w, b.h, (if b.dirty.w > 0: b.dirty else: rect(0, 0, b.w, b.h)), false,
               pageable = true)
    result.stamp = b.stamp
  result.used = gpuFrame

proc beginGpuFrame(): bool

proc gpuImage*(key: uint64; w, h: int; px: ptr UncheckedArray[uint32]; changed: Rect;
               whole = false) =
  ## (with the GPU) A picture of the app's own -- a document as it looks --
  ## sent to the GPU now, while its pixels are there: all of it when
  ## `whole` (or new, or of another size), else the rows of `changed`.
  ## `drawGpuImage` draws it; nothing happens when the CPU draws.
  if not gpuOn or px == nil or w <= 0 or h <= 0: return
  if gpuGen < 0 and not beginGpuFrame(): return       # (the GPU's things made first)
  let e = addr texCache.mgetOrPut(cast[pointer](key), TexEntry())
  syncPixels(e[], px, w, h, intersect(changed, rect(0, 0, w, h)), whole)

proc onGpuNow(b: Bitmap): bool =
  ## (its textures on the GPU, as big as it and of the same pixels but rows that changed)
  texCache.withValue(cast[pointer](b), e):
    return e.tiles.len > 0 and e.w == b.w and e.h == b.h and e.whole == b.whole

proc gpuHolds*(b: Bitmap): bool =
  ## `b`'s pixels are on the GPU, whole (`releasePixels` may let go of the CPU's copy).
  gpuOn and b != nil and onGpuNow(b)

proc gpuKeep*(b: Bitmap; on = true) =
  ## (0.99.61) `b` stays on the GPU though it is not drawn -- the page after this one, made ahead with
  ## `pictureOnGpu` -- until `gpuKeep(b, false)` or `gpuLetGo(b)`: without it, a picture not drawn for some 120 frames is
  ## given back. It counts in `gpuTextureBudget`, and goes after all others, the one drawn longest ago first: when
  ## the kept alone are more than the budget, when the device stays short of memory, or with the GPU itself. `gpuHolds(b)`
  ## is false then: make it again. The kit holds `b` as long; for a picture the GPU has (nothing happens to another).
  if b == nil: return
  let key = cast[pointer](b)
  if not on: keptPics.del key
  elif gpuHolds(b): keptPics[key] = b

proc texBytes(e: var TexEntry): int =
  for t in e.tiles:
    result += (case e.etc2
               of 1: t.w * t.h div 2
               of 2: t.w * t.h
               else: t.w * t.h * (if e.packed: 2 else: 4))

proc gpuPictureBytes*(): tuple[all, kept: int] =
  ## (0.99.61) What the pictures' textures take on the GPU, bytes -- `gpuTextureBudget` is their most --, and how much of
  ## it are the ones the app keeps (`gpuKeep`).
  for k, e in texCache.mpairs:
    if e.outside: continue
    let n = texBytes(e)
    result.all += n
    if keptPics.len > 0 and k in keptPics: result.kept += n

proc gpuKept*(b: Bitmap): bool =
  ## (0.99.61) `b` is there, and stays there undrawn (`gpuKeep`).
  b != nil and cast[pointer](b) in keptPics and gpuHolds(b)

proc gpuLetGo*(b: Bitmap) =
  ## (0.99.52) `b`'s textures given back now, not once it was not drawn for a while: a picture of the
  ## window's size (`pictureOnGpu`) done with. Drawn again, it is sent again -- one the GPU held alone is gone.
  if b == nil: return
  let key = cast[pointer](b)
  keptPics.del key
  texCache.withValue(key, e):
    if not e.outside:
      for t in e.tiles: freeTile(t)
  texCache.del key

proc releasePixels*(b: Bitmap) =
  ## (0.99.11) The CPU's copy of `b`'s pixels let go of where the GPU holds it whole (`gpuHolds`):
  ## drawn from the GPU's texture from then on -- a picture decoded once, not edited (the kit's
  ## own picture cache's: one copy of each poster, not two). Nothing where the GPU does not hold
  ## it. Once its texture goes too -- the GPU's budget, a rest, the GPU lost --, `pixelsReady` and
  ## `gpuHolds` are both false: it is to be made again (`picture` decodes it again).
  if not gpuHolds(b): return
  texCache.withValue(cast[pointer](b), e):
    e.stamp = b.stamp
    e.whole = b.whole
  b.px = @[]
  b.packed = @[]

proc madeSmall(key: pointer; asItIs: bool): bool {.noinline.} =
  ## (0.99.61: a `pictureOnGpu` smaller than the window, drawn at another size than its own)
  if asItIs: return
  texCache.withValue(key, e): result = e.small

proc gpuBitmap(c: Cmd; clip: Rect) =
  let b = frameBitmaps[c.a]
  if not b.pixelsReady and not onGpuNow(b): return
  let cl = intersect(clip, devClip(c.clip))
  let s = float32(pxScale)
  let dx = float32(c.r.x) * s
  let dy = float32(c.r.y) * s
  let dw = float32(c.r.w) * s
  let dh = float32(c.r.h) * s
  let key = cast[pointer](b)
  if not onGpuNow(b) and key notin owedPics and not spend(b.w * b.h):
    # (0.99.7: past this frame's budget -- a faint placeholder now, the picture in the next frame,
    # its room kept for it there (0.99.10); one with a shape of its own -- a rounded pane --
    # waits unseen, not as a square)
    if not shaped(b): quad(dx, dy, dx + dw, dy + dh, 0, 0, 0, 0, 0x808080'u32, 40, ModeSolid, cl)
    gpuDeferred.add onScreenNow(intersect(cl, rect(int(dx), int(dy), int(dw) + 1, int(dh) + 1)))
    var known = false
    for p in heldPics: known = known or p.key == key
    if not known: heldPics.add (key, b.w * b.h)
    if profOn: profCount("GPU uploads held for the next frame", 1)
    return
  let linear = not (dw >= float32(b.w) and dh >= float32(b.h)) or madeSmall(key, dw == float32(b.w) and dh == float32(b.h))
  let e = syncBitmap(b, between = linear)
  let kx = dw / float32(b.w)
  let ky = dh / float32(b.h)
  # (0.99.11: in a mask's corners the shader rounds it: nothing copied and put back)
  let rounded = inRoundCorners(onScreenNow(intersect(cl, rect(int(dx), int(dy), int(dw) + 1, int(dh) + 1))))
  let r16 = clamp(int(roundClip.rad * 16 + 0.5), 0, 65535)
  let rc = roundClip.dr
  # (0.99.60: where a screen pixel's middle falls right between two of the picture's, the one after it, as the processor
  # picks it: a hair further on. By the bare numbers it was the one or the other as the frame was cut into parts -- a
  # map's top row another shade after a small change)
  let hair = if linear: 0'f32 else: 1'f32 / 512
  for t in e.tiles:
    let (u0, v0) = t.tileUv(hair / float32(t.w), hair / float32(t.h))
    let (u1, v1) = t.tileUv(1 + hair / float32(t.w), 1 + hair / float32(t.h))
    quad(dx + float32(t.x) * kx, dy + float32(t.y) * ky, dx + float32(t.x + t.w) * kx,
         dy + float32(t.y + t.h) * ky, u0, v0, u1, v1,
         # (its ink; 0.99.40: a tint -- a mask in it, an ARGB picture's colours times it -- and
         # how much of it shows)
         (if (c.flags and 1) != 0: (c.color and 0xFFFFFF'u32) xor 0xFFFFFF'u32
          elif b.format == bfAlpha8: (b.ink and 0xFFFFFF'u32) xor 0xFFFFFF'u32 else: 0'u32),
         (if (c.flags and 1) != 0: uint8(clamp(c.mag, 0, 255)) else: 255'u8),
         (if rounded: ModeBitmapRound else: ModeBitmap), cl, tex = t.tex, linear = linear,
         p1 = uint8(ord(roundClip.sq)), p2 = uint8(r16 shr 8), p3 = uint8(r16 and 255),
         shape = (if rounded: [float32(rc.x) + float32(rc.w) / 2, float32(rc.y) + float32(rc.h) / 2,
                               float32(rc.w) / 2, float32(rc.h) / 2] else: [0'f32, 0, 0, 0]))

proc texBatch(tex: Tex; linear: bool) =
  ## (the batch corners drawn from `tex` go to: the last one, or one begun)
  if batches.len > 0 and (batches[^1].lcd != 0 or batches[^1].inst):
    batches.add Batch(first: int32(verts.len), tex: tex, linear: linear)   # (0.99.23: corners, not records)
  elif batches.len == 0 or batches[^1].tex != tex or batches[^1].linear != linear:
    if batches.len > 0 and batches[^1].tex == Tex(0) and batches[^1].count == 0:
      batches[^1].tex = tex
      batches[^1].linear = linear
    else:
      batches.add Batch(first: int32(verts.len), tex: tex, linear: linear)

proc polyTex(pts: openArray[array[4, float32]]; tex: Tex; linear: bool; alpha: uint8;
             col = 0'u32) =
  ## (a convex shape of a picture's texture -- each corner x, y, u, v -- as a fan of quads)
  if pts.len < 3: return
  texBatch(tex, linear)
  let c = [uint8((col shr 16) and 255), uint8((col shr 8) and 255), uint8(col and 255), alpha]
  let md = [ModeBitmap, 0'u8, 0'u8, 0'u8]
  template v(p: array[4, float32]) =
    verts.add Vtx(x: p[0] + float32(fineNow.x), y: p[1] + float32(fineNow.y), u: p[2], v: p[3], col: c, mode: md)
  if pts.len == 4:
    # (0.99.52: four corners -- a sprite not cut --: a quad as it is)
    v(pts[0]); v(pts[1]); v(pts[2]); v(pts[3])
    batches[^1].count += 4
    return
  # (triangles 0 i i+1: each a quad whose last corner is its third again)
  for i in 1 ..< pts.len - 1:
    v(pts[0]); v(pts[i]); v(pts[i + 1]); v(pts[i + 1])
    batches[^1].count += 4

var clipSpare: seq[array[4, float32]]
  ## (0.99.22: `clipPoly`'s other list, kept -- a turned sprite cut makes none)

proc clipPoly(pts: var seq[array[4, float32]]; cl: Rect) =
  ## (a convex shape cut to the rectangle `cl` in place, its texture coordinates cut with it)
  let edges = [(0, float32(cl.x), 1'f32), (0, float32(cl.x + cl.w), -1'f32),
               (1, float32(cl.y), 1'f32), (1, float32(cl.y + cl.h), -1'f32)]
  for (axis, at, side) in edges:
    if pts.len == 0: return
    clipSpare.setLen(0)
    for i in 0 ..< pts.len:
      let a = pts[i]
      let b = pts[(i + 1) mod pts.len]
      let da = (a[axis] - at) * side
      let db = (b[axis] - at) * side
      if da >= 0: clipSpare.add a
      if (da >= 0) != (db >= 0):
        let t = da / (da - db)
        var m: array[4, float32]
        for k in 0 .. 3: m[k] = a[k] + (b[k] - a[k]) * t
        clipSpare.add m
    swap(pts, clipSpare)

var turnedPts: seq[array[4, float32]]

var meshPts, meshSpare: seq[array[8, float32]]
  ## (0.99.31: a mesh's triangle cut to a tile of its picture and to the clip -- x, y, u, v and the
  ## vertex's colors -- kept from frame to frame: a mesh drawn makes none)

proc meshCut(axis: int; at, side: float32) =
  ## (`meshPts`, a convex shape, cut where `axis` crosses `at`, the side `side` kept)
  if meshPts.len == 0: return
  meshSpare.setLen(0)
  for i in 0 ..< meshPts.len:
    let a = meshPts[i]
    let b = meshPts[(i + 1) mod meshPts.len]
    let da = (a[axis] - at) * side
    let db = (b[axis] - at) * side
    if da >= 0: meshSpare.add a
    if (da >= 0) != (db >= 0):
      let t = da / (da - db)
      var m: array[8, float32]
      for k in 0 .. 7: m[k] = a[k] + (b[k] - a[k]) * t
      meshSpare.add m
  swap(meshPts, meshSpare)

proc meshEmit(tex: Tex; linear: bool) =
  ## (`meshPts`, a convex shape, drawn from `tex` as a fan of triangles)
  if meshPts.len < 3: return
  texBatch(tex, linear)
  let md = [ModeBitmap, 0'u8, 0'u8, 0'u8]
  template v(q: array[8, float32]) =
    verts.add Vtx(x: q[0] + float32(fineNow.x), y: q[1] + float32(fineNow.y), u: q[2], v: q[3], mode: md,
                  col: [uint8(clamp(q[4] + 0.5, 0, 255)), uint8(clamp(q[5] + 0.5, 0, 255)),
                        uint8(clamp(q[6] + 0.5, 0, 255)), uint8(clamp(q[7] + 0.5, 0, 255))])
  for i in 1 ..< meshPts.len - 1:
    v(meshPts[0]); v(meshPts[i]); v(meshPts[i + 1]); v(meshPts[i + 1])
    batches[^1].count += 4

var edgeAsked: tuple[b: pointer; ver: uint64; sx, sy, sw, sh: int; shows: bool]
  ## (0.99.52: what `edgeShows` said last: a thousand sprites of one sheet ask it of the same few)

proc edgeShows(b: Bitmap; sx, sy, sw, sh: int): bool =
  ## (the part `sx`, `sy`, `sw` x `sh` of `b` has pixels that show along its border: what ends there is cut, not
  ## faded by the picture itself. Looked at in 20 places: a sprite in its clear margin costs what it did)
  if b.opaque: return true
  let asked = (cast[pointer](b), b.stamp, sx, sy, sw, sh)
  if (edgeAsked.b, edgeAsked.ver, edgeAsked.sx, edgeAsked.sy, edgeAsked.sw, edgeAsked.sh) == asked: return edgeAsked.shows
  block look:
    for i in 0 .. 4:
      let x = sx + (sw - 1) * i div 4
      let y = sy + (sh - 1) * i div 4
      if (b.px[sy * b.w + x] or b.px[(sy + sh - 1) * b.w + x] or b.px[y * b.w + sx] or
          b.px[y * b.w + sx + sw - 1]) shr 24 > 8:
        result = true
        break look
  edgeAsked = (asked[0], asked[1], sx, sy, sw, sh, result)

type TurnedPic = object
  ## (a turned picture as `gpuTurned` draws it: its middle, turn and size on the screen, the part of it, mirrored)
  cx, cy, co, si, w2, h2, kx, ky, x0, y0, x1, y1: float32
  flipX, flipY: bool

proc at(t: TurnedPic; px, py: float32): array[2, float32] =
  ## (a point of the picture, its pixels, to the screen)
  let lx = (if t.flipX: t.x1 - px else: px - t.x0) * t.kx - t.w2
  let ly = (if t.flipY: t.y1 - py else: py - t.y0) * t.ky - t.h2
  [t.cx + lx * t.co - ly * t.si, t.cy + lx * t.si + ly * t.co]

proc turnedStrip(t: TurnedPic; tl: TexTile; cl: Rect; linear: bool; tint: uint32;
                 pts: array[4, array[3, float32]]) =
  ## (four points of the picture -- x, y, how much of them shows --, past its edge too: its texture's is the edge's
  ## there; cut to the clip and drawn)
  meshPts.setLen(4)
  for i in 0 .. 3:
    let p = t.at(pts[i][0], pts[i][1])
    let (u, v) = tl.tileUv((clamp(clamp(pts[i][0], t.x0, t.x1), float32(tl.x), float32(tl.x + tl.w)) - float32(tl.x)) /
                             float32(tl.w),
                           (clamp(clamp(pts[i][1], t.y0, t.y1), float32(tl.y), float32(tl.y + tl.h)) - float32(tl.y)) /
                             float32(tl.h))
    meshPts[i] = [p[0], p[1], u, v, float32((tint shr 16) and 255), float32((tint shr 8) and 255),
                  float32(tint and 255), pts[i][2]]
  meshCut(0, float32(cl.x), 1)
  meshCut(0, float32(cl.x + cl.w), -1)
  meshCut(1, float32(cl.y), 1)
  meshCut(1, float32(cl.y + cl.h), -1)
  meshEmit(tl.tex, linear)

proc softTurned(t: TurnedPic; tl: TexTile; cl: Rect; linear: bool; tint: uint32; al: uint8; fx, fy: float32): bool =
  ## (0.99.52: a picture of one tile that lies whole inside the clip, its edge soft: twenty corners written as they
  ## are, no shape to cut. False: it is cut, or a tile holds only some of it. Two thousand such sprites took 9 ms a
  ## frame on a Mac, one strip after another cut to a clip none of them touched; whole, unsoft, they had taken 3.5)
  if t.x0 < float32(tl.x) or t.y0 < float32(tl.y) or t.x1 > float32(tl.x + tl.w) or t.y1 > float32(tl.y + tl.h): return
  let (ix0, iy0, ix1, iy1) = (t.x0 + fx, t.y0 + fy, t.x1 - fx, t.y1 - fy)
  if ix1 <= ix0 or iy1 <= iy0: return
  var o, i: array[4, array[2, float32]]                 # (its corners, past its edge and inside it, round from the top left)
  o = [t.at(t.x0 - fx, t.y0 - fy), t.at(t.x1 + fx, t.y0 - fy), t.at(t.x1 + fx, t.y1 + fy), t.at(t.x0 - fx, t.y1 + fy)]
  let (l, r, u, d) = (float32(cl.x), float32(cl.x + cl.w), float32(cl.y), float32(cl.y + cl.h))
  for p in o:
    if p[0] < l or p[0] > r or p[1] < u or p[1] > d: return
  i = [t.at(ix0, iy0), t.at(ix1, iy0), t.at(ix1, iy1), t.at(ix0, iy1)]
  template uvAt(px, py: float32): (float32, float32) =
    tl.tileUv((px - float32(tl.x)) / float32(tl.w), (py - float32(tl.y)) / float32(tl.h))
  let ouv = [uvAt(t.x0, t.y0), uvAt(t.x1, t.y0), uvAt(t.x1, t.y1), uvAt(t.x0, t.y1)]
  let iuv = [uvAt(ix0, iy0), uvAt(ix1, iy0), uvAt(ix1, iy1), uvAt(ix0, iy1)]
  texBatch(tl.tex, linear)
  let c1 = [uint8((tint shr 16) and 255), uint8((tint shr 8) and 255), uint8(tint and 255), al]
  let c0 = [c1[0], c1[1], c1[2], 0'u8]
  let md = [ModeBitmap, 0'u8, 0'u8, 0'u8]
  let (fx0, fy0) = (float32(fineNow.x), float32(fineNow.y))
  template inner(k: int) = verts.add Vtx(x: i[k][0] + fx0, y: i[k][1] + fy0, u: iuv[k][0], v: iuv[k][1], col: c1, mode: md)
  template outer(k: int) = verts.add Vtx(x: o[k][0] + fx0, y: o[k][1] + fy0, u: ouv[k][0], v: ouv[k][1], col: c0, mode: md)
  inner(0); inner(1); inner(2); inner(3)
  for k in 0 .. 3:
    let n = (k + 1) and 3
    outer(k); outer(n); inner(n); inner(k)
  batches[^1].count += 20
  true

proc gpuTurned(c: Cmd; clip: Rect) =
  ## A picture turned and scaled (`drawBitmapTurned`), or a part of it mirrored and tinted
  ## (`drawBitmapPart`, a sprite): each of its tiles under the part a turned quad, cut to the
  ## clip. Parts of one picture one after another: one batch, one draw.
  let b = frameBitmaps[c.b]
  if b.px.len < b.w * b.h or b.w <= 0 or b.h <= 0: return
  let cl = intersect(clip, devClip(c.clip))
  if cl.w <= 0 or cl.h <= 0: return
  let t = turnedOf(c)
  if t.sw <= 0 or t.sh <= 0: return
  let linear = (c.flags and 1) == 0
  let e = syncBitmap(b, between = linear)
  let al = uint8(clamp(c.mag, 0, 255))
  # (the tint as the vertex's colors: white none -- the shader takes them away from one)
  let tint = 0xFFFFFF'u32 and not t.tint
  let pic = TurnedPic(cx: t.cx, cy: t.cy, co: t.co, si: t.si, w2: t.w / 2, h2: t.h / 2, kx: t.w / float32(t.sw),
                      ky: t.h / float32(t.sh), x0: float32(t.sx), y0: float32(t.sy), x1: float32(t.sx + t.sw),
                      y1: float32(t.sy + t.sh), flipX: (c.flags and 2) != 0, flipY: (c.flags and 4) != 0)
  # (0.99.51, Now Playing's: its outer edge faded over a pixel, half of it past the picture's own edge, as the CPU's
  # is -- a cover turned a little, one that grows, showed steps. Where the edges lie on whole pixels, where the
  # picture itself fades before them and for one drawn by its nearest pixels: as it was)
  let straight = t.si == 0 and t.co == 1
  template whole(v: float32): bool = abs(v - round(v)) < 0.01
  let soft = linear and t.w >= 2 and t.h >= 2 and
             not (straight and whole(t.cx - pic.w2) and whole(t.cx + pic.w2) and
                  whole(t.cy - pic.h2) and whole(t.cy + pic.h2)) and edgeShows(b, t.sx, t.sy, t.sw, t.sh)
  let fx = 0.5'f32 / pic.kx                             # (half a pixel of the screen, in the picture's)
  let fy = 0.5'f32 / pic.ky
  if soft and e.tiles.len == 1 and softTurned(pic, e.tiles[0], cl, linear, tint, al, fx, fy): return
  for tl in e.tiles:
    let x0 = max(tl.x, t.sx)
    let y0 = max(tl.y, t.sy)
    let x1 = min(tl.x + tl.w, t.sx + t.sw)
    let y1 = min(tl.y + tl.h, t.sy + t.sh)
    if x0 >= x1 or y0 >= y1: continue
    if soft:
      # (the sides of the tile that are the picture's: what is inside them drawn whole, a strip along each faded)
      let side = [x0 == t.sx, y0 == t.sy, x1 == t.sx + t.sw, y1 == t.sy + t.sh]
      let edge = [float32(x0), float32(y0), float32(x1), float32(y1)]
      var inn, outer: array[4, float32]
      for k in 0 .. 3:
        let by = if not side[k]: 0'f32 elif (k and 1) == 0: fx else: fy
        inn[k] = if k < 2: edge[k] + by else: edge[k] - by
        outer[k] = if k < 2: edge[k] - by else: edge[k] + by
      if inn[2] > inn[0] and inn[3] > inn[1]:
        let a = float32(al)
        # (its corners, round from the top left)
        const (cornerX, cornerY) = ([0, 2, 2, 0], [1, 1, 3, 3])
        var whole4: array[4, array[3, float32]]
        for k in 0 .. 3: whole4[k] = [inn[cornerX[k]], inn[cornerY[k]], a]
        turnedStrip(pic, tl, cl, linear, tint, whole4)
        for k in 0 .. 3:
          # (the top, right, bottom and left strip, from corner k to the next)
          if not side[[1, 2, 3, 0][k]]: continue
          let n = (k + 1) and 3
          turnedStrip(pic, tl, cl, linear, tint, [[outer[cornerX[k]], outer[cornerY[k]], 0'f32],
                                                  [outer[cornerX[n]], outer[cornerY[n]], 0'f32], whole4[n], whole4[k]])
        continue
    let (u0, v0) = tl.tileUv(float32(x0 - tl.x) / float32(tl.w), float32(y0 - tl.y) / float32(tl.h))
    let (u1, v1) = tl.tileUv(float32(x1 - tl.x) / float32(tl.w), float32(y1 - tl.y) / float32(tl.h))
    let p0 = pic.at(float32(x0), float32(y0))
    let p2 = pic.at(float32(x1), float32(y1))
    if straight and not pic.flipX and not pic.flipY:
      # (straight: a quad cut to the clip, no shape to cut)
      quad(p0[0], p0[1], p2[0], p2[1], u0, v0, u1, v1, tint, al, ModeBitmap, cl, tex = tl.tex,
           linear = linear)
      continue
    let p1 = pic.at(float32(x1), float32(y0))
    let p3 = pic.at(float32(x0), float32(y1))
    turnedPts.setLen(4)
    turnedPts[0] = [p0[0], p0[1], u0, v0]
    turnedPts[1] = [p1[0], p1[1], u1, v0]
    turnedPts[2] = [p2[0], p2[1], u1, v1]
    turnedPts[3] = [p3[0], p3[1], u0, v1]
    clipPoly(turnedPts, cl)
    polyTex(turnedPts, tl.tex, linear, al, tint)

proc gpuMesh(c: Cmd; clip: Rect) =
  ## (0.99.31) A picture over a mesh (`drawBitmapMesh`): each cell two triangles, each cut to the
  ## tiles of the picture it reaches and to the clip, their corners' tints as the vertices'
  ## colors -- one batch for the picture, one draw.
  let b = frameBitmaps[c.b]
  if b.w <= 0 or b.h <= 0 or (b.px.len < b.w * b.h and not onGpuNow(b)): return   # (0.99.52: one the GPU holds alone too)
  let cl = intersect(clip, devClip(c.clip))
  if cl.w <= 0 or cl.h <= 0: return
  let linear = (c.flags and 1) == 0
  let e = syncBitmap(b, between = linear)
  let al = float32(clamp(c.mag, 0, 255))
  let cols = int(imgArena[c.a])
  let rows = int(imgArena[c.a + 1])
  let base = c.a.int + 2
  template vert(k: int): array[8, float32] =
    (let t = imgArena[base + k * 5 + 4];
     # (the tint as the vertex's colors: white none -- the shader takes them away from one)
     [cast[float32](imgArena[base + k * 5]), cast[float32](imgArena[base + k * 5 + 1]),
      cast[float32](imgArena[base + k * 5 + 2]), cast[float32](imgArena[base + k * 5 + 3]),
      float32(255 - ((t shr 16) and 255)), float32(255 - ((t shr 8) and 255)), float32(255 - (t and 255)),
      al * float32(t shr 24) / 255])
  template tri(k0, k1, k2: int) =
    let p0 = vert(k0)
    let p1 = vert(k1)
    let p2 = vert(k2)
    let u0 = min(p0[2], min(p1[2], p2[2]))
    let u1 = max(p0[2], max(p1[2], p2[2]))
    let v0 = min(p0[3], min(p1[3], p2[3]))
    let v1 = max(p0[3], max(p1[3], p2[3]))
    for tl in e.tiles:
      # (each tile of the picture it reaches: cut to the tile where it reaches past it)
      let tx0 = float32(tl.x)
      let ty0 = float32(tl.y)
      let tx1 = float32(tl.x + tl.w)
      let ty1 = float32(tl.y + tl.h)
      if u1 < tx0 or u0 > tx1 or v1 < ty0 or v0 > ty1: continue
      meshPts.setLen(3)
      meshPts[0] = p0
      meshPts[1] = p1
      meshPts[2] = p2
      # (past the picture's edge nothing is drawn: a small one's tile is in a page of others)
      if u0 < tx0: meshCut(2, tx0, 1)
      if u1 > tx1: meshCut(2, tx1, -1)
      if v0 < ty0: meshCut(3, ty0, 1)
      if v1 > ty1: meshCut(3, ty1, -1)
      meshCut(0, float32(cl.x), 1)
      meshCut(0, float32(cl.x + cl.w), -1)
      meshCut(1, float32(cl.y), 1)
      meshCut(1, float32(cl.y + cl.h), -1)
      if meshPts.len >= 3:
        for q in meshPts.mitems:
          let (tu, tv) = tl.tileUv((q[2] - tx0) / float32(tl.w), (q[3] - ty0) / float32(tl.h))
          q[2] = tu
          q[3] = tv
        meshEmit(tl.tex, linear)
  for r in 0 ..< rows:
    for q in 0 ..< cols:
      let k00 = r * (cols + 1) + q
      let k01 = k00 + cols + 1
      tri(k00, k00 + 1, k01 + 1)
      tri(k00, k01 + 1, k01)

proc gpuTex(c: Cmd; clip: Rect) =
  ## A picture sent with `gpuImage`, at its device rectangle.
  let cl = intersect(clip, devClip(c.clip))
  let key = uint64(imgArena[c.a]) or (uint64(imgArena[c.a + 1]) shl 32)
  let p = texCache.getOrDefault(cast[pointer](key))
  if p.tiles.len == 0 or p.w <= 0 or p.h <= 0: return
  texCache[cast[pointer](key)].used = gpuFrame
  let dx = float32(cast[int32](imgArena[c.a + 2]))
  let dy = float32(cast[int32](imgArena[c.a + 3]))
  let dw = float32(cast[int32](imgArena[c.a + 4]))
  let dh = float32(cast[int32](imgArena[c.a + 5]))
  let linear = (c.flags and 1) != 0
  let kx = dw / float32(p.w)
  let ky = dh / float32(p.h)
  let al = uint8(clamp(c.mag, 0, 255))
  for t in p.tiles:
    let (u0, v0) = t.tileUv(0, 0)
    let (u1, v1) = t.tileUv(1, 1)
    quad(dx + float32(t.x) * kx, dy + float32(t.y) * ky, dx + float32(t.x + t.w) * kx,
         dy + float32(t.y + t.h) * ky, u0, v0, u1, v1, 0, al, ModeBitmap, cl, tex = t.tex, linear = linear)

proc gpuChecker(c: Cmd; clip: Rect) =
  let cl = intersect(clip, devClip(c.clip))
  let x0 = float32(cast[int32](imgArena[c.a]))
  let y0 = float32(cast[int32](imgArena[c.a + 1]))
  let x1 = float32(cast[int32](imgArena[c.a + 2]))
  let y1 = float32(cast[int32](imgArena[c.a + 3]))
  let ox = float32(cast[int32](imgArena[c.a + 4]))
  let oy = float32(cast[int32](imgArena[c.a + 5]))
  let cell = float32(max(1, c.mag))
  let c0 = imgArena[c.a + 6]
  let c1 = imgArena[c.a + 7]
  quad(x0, y0, x1, y1, 0, 0, 0, 0, c1, 255, ModeSolid, cl)
  quad(x0, y0, x1, y1, (x0 - ox) / cell, (y0 - oy) / cell, (x1 - ox) / cell, (y1 - oy) / cell,
       c0, 255, ModeChecker2, cl)

proc gpuAnts(c: Cmd; clip: Rect) =
  let cl = intersect(clip, devClip(c.clip))
  let ox = int(cast[int32](imgArena[c.a]))
  let oy = int(cast[int32](imgArena[c.a + 1]))
  var i = c.a.int + 2
  let e = c.a.int + 2 + c.b.int
  while i + 3 < e:
    let x0 = float32(cast[int32](imgArena[i]))
    let y0 = float32(cast[int32](imgArena[i + 1]))
    let x1 = float32(cast[int32](imgArena[i + 2]))
    let y1 = float32(cast[int32](imgArena[i + 3]))
    quad(float32(ox) + x0, float32(oy) + y0, float32(ox) + x1, float32(oy) + y1, x0, y0, x1, y1,
         0, 255, ModeAnts, cl, uint8(c.mag))
    i += 4

var gpuReadBacks* = 0
  ## (0.99.3) How many times the GPU's frame was read back to the CPU while drawing it (a blur
  ## or a mask the GPU's shaders could not make): for tests -- 0 where they all can.

proc readBack(r: Rect; into: var seq[uint32]) =
  ## (the device pixels `r` of the framebuffer bound now, added to `into` as 0x00RRGGBB, top
  ## row first)
  if r.w <= 0 or r.h <= 0: return
  inc gpuReadBacks
  let n = into.len
  be.readBack(r, into)
  for i in n ..< into.len: into[i] = into[i] and 0xFFFFFF'u32

proc frameTexture(w, h: int; px: var seq[uint32]): Tex =
  ## (a texture of `px`, 0xAARRGGBB, for this frame and the next)
  result = newTex(w, h, tkColor, addr px[0])
  if result != Tex(0): frameTexs.add result

proc glassReady(): bool
proc glassMake(c: Cmd; src: Rect; k: var BlurKept): bool
proc glassLens(k: var BlurKept; dr: Rect; rad: float32; band: int; disp = 0'f32): bool
proc glassDraw(c: Cmd; k: var BlurKept; d, dr: Rect; rad: float32)
proc maskCutDraw(r: Rect; t: Tex; dr: Rect; rad: float32; keep = 1'f32; squircle = false)

proc gpuBarrier(c: Cmd) =
  ## A blur, or a mask's end: what was drawn before it read back, and put back blurred or
  ## where the mask's corners keep it (as `cpuBarrier`). A blur is made and drawn by shaders
  ## where the GPU can (0.99.2; its lens and a see-through frame too, 0.99.3): nothing read back.
  let s = max(1, pxScale)
  let d = intersect(devBox(c), rect(0, 0, fbW, fbH))
  if d.w <= 0 or d.h <= 0: return
  let dr = fineMove(c, rect(c.r.x * s, c.r.y * s, c.r.w * s, c.r.h * s))
  let rad = c.size * float32(s)
  flushDraw()
  case c.kind
  of ckBlur:
    let src = blurSrc(d, c)
    let key = blurKey(c)
    let shaders = glassReady()
    if key notin blurKept and shaders:
      # (0.99.3: a lens's rim bent by the GPU too: nothing read back)
      var k = BlurKept(src: src, used: frameNo)
      if glassMake(c, src, k):
        if glassLens(k, dr, rad, int(c.flags and 0xFF) * s, dispersionOf(c)): blurKept[key] = move k
        elif k.tex != 0: fxGiveBack(Tex(k.tex), k.sw, k.sh, tkTarget)
    if key notin blurKept:
      # (what is under it changed: the frame is drawn whole, up to it -- read back)
      blurRead.setLen(0)
      readBack(src, blurRead)
      if blurRead.len < src.w * src.h: return
      var k = BlurKept(src: src, used: frameNo)
      shrinkBlur(cast[ptr UncheckedArray[uint32]](addr blurRead[0]), src.w, rect(0, 0, src.w, src.h),
                 blurReach(c), k)
      k.src = src
      if (c.flags and 0xFF) > 0: lensWarp(k, dr, rad, int(c.flags and 0xFF) * s, dispersionOf(c))
      blurKept[key] = move k
    let k = addr blurKept[key]
    if shaders:
      glassDraw(c, k[], d, dr, rad)
      return
    if k.px.len == 0: return            # (made by shaders: not drawn without them)
    if k.tex == 0:
      texPx.setLen(k.px.len)
      for i in 0 ..< k.px.len: texPx[i] = k.px[i] or 0xFF000000'u32
      k.tex = uint32(newTex(k.sw, k.sh, tkColor, addr texPx[0]))
    let ta = c.color shr 24
    let tint = c.color and 0xFFFFFF'u32
    # (the small blur, the GPU's filter between its pixels, the tint over it; the corners each a
    # texture of their own, see-through as they are rounded)
    let x0 = float32(k.src.x)
    let y0 = float32(k.src.y)
    let x1 = float32(k.src.x + k.sw * k.f)
    let y1 = float32(k.src.y + k.sh * k.f)
    let t = Tex(k.tex)
    template body(cl: Rect) =
      quad(x0, y0, x1, y1, 0, 0, 1, 1, 0, 255, ModeBitmap, cl, tex = t, linear = true)
      if ta > 0: quad(x0, y0, x1, y1, 0, 0, 0, 0, tint, uint8(ta), ModeSolid, cl)
    if rad < 0.5: body(d)
    else:
      # (the middle, and the bands between the corners above and below it)
      let cs = cornerRects(dr, rad, dr)
      let top = cs[0].y + cs[0].h
      let bot = cs[2].y
      body(intersect(rect(dr.x, top, dr.w, bot - top), d))
      body(intersect(rect(cs[0].x + cs[0].w, dr.y, cs[1].x - cs[0].x - cs[0].w, top - dr.y), d))
      body(intersect(rect(cs[2].x + cs[2].w, bot, cs[3].x - cs[2].x - cs[2].w, dr.y + dr.h - bot), d))
      for c4 in cs:
        let r = intersect(c4, d)
        if r.w <= 0 or r.h <= 0: continue
        texPx.setLen(r.w * r.h)
        for y in 0 ..< r.h:
          for x in 0 ..< r.w:
            let cov = cornerCover(r.x + x, r.y + y, dr, rad, (c.flags and BlurSquircle) != 0)
            let q = k[].blurredAt(r.x + x, r.y + y, c.color)
            texPx[y * r.w + x] = (q and 0xFFFFFF'u32) or (uint32(min(255'u32, cov * 255 div 256)) shl 24)
        let ct = frameTexture(r.w, r.h, texPx)
        quad(float32(r.x), float32(r.y), float32(r.x + r.w), float32(r.y + r.h), 0, 0, 1, 1, 0, 255,
             ModeBitmap, d, tex = ct)
  of ckMaskSave:
    if (c.flags and MaskShader) != 0:
      # (0.99.11: what reaches its corners rounded as it is drawn -- `inRoundCorners`)
      roundClip = (true, dr, rad, (c.flags and MaskSquircle) != 0)
      return
    if profOn: profCount("GPU masks' corners copied", 1)
    gpuMasks.setLen(gpuMasks.len + 1)
    template m: untyped = gpuMasks[^1]
    m.dr = dr
    m.rad = rad
    m.parts = if (c.flags and MaskFade) != 0: [intersect(dr, d), Rect(), Rect(), Rect()]
              else: cornerRects(dr, rad, d)
    m.px.setLen(0)
    m.texs = [Tex(0), Tex(0), Tex(0), Tex(0)]
    if gpuCaps.copies and be.canPass(fxCut):
      # (0.99.3: what is under its corners copied by the GPU -- nothing read back)
      for i, r in m.parts:
        if r.w <= 0 or r.h <= 0: continue
        let t = newTex(r.w, r.h, tkColor, nil)
        if t == Tex(0): continue
        discard be.copyOut(r, t)
        m.texs[i] = t
        frameTexs.add t
    else:
      for r in m.parts: readBack(r, m.px)
  of ckMaskCut:
    if (c.flags and MaskShader) != 0:
      roundClip.on = false
      return
    if gpuMasks.len == 0: return
    let m = gpuMasks.pop()
    let fade = (c.flags and MaskFade) != 0
    let keep = if fade: float32(c.mag) / 255 else: 1'f32    # (a fade: that much of what was drawn)
    if m.texs != [Tex(0), Tex(0), Tex(0), Tex(0)]:
      for i, r in m.parts:
        if m.texs[i] != Tex(0) and r.w > 0 and r.h > 0:
          maskCutDraw(r, m.texs[i], m.dr, m.rad, keep, (c.flags and MaskSquircle) != 0)
      return
    var k = 0
    for r in m.parts:
      if r.w <= 0 or r.h <= 0: continue
      texPx.setLen(r.w * r.h)
      for y in 0 ..< r.h:
        for x in 0 ..< r.w:
          var cov = if fade and m.rad < 0.5: 256'u32
                    else: cornerCover(r.x + x, r.y + y, m.dr, m.rad, (c.flags and MaskSquircle) != 0)
          if fade: cov = cov * uint32(c.mag) div 255
          texPx[y * r.w + x] = m.px[k] or (uint32(255'u32 - min(255'u32, cov * 255 div 256)) shl 24)
          inc k
      let t = frameTexture(r.w, r.h, texPx)
      quad(float32(r.x), float32(r.y), float32(r.x + r.w), float32(r.y + r.h), 0, 0, 1, 1, 0, 255,
           ModeBitmap, rect(0, 0, fbW, fbH), tex = t)
  else: discard

proc weighedPass(f: FxPass; src: Tex; area: Rect; params: var seq[float32])

var passPs: seq[float32]
  ## (0.99.22: a pass's numbers, a list kept -- a pane, a glass, a mask's corner drawn each frame
  ## make none)

proc gpuMaterial(c: Cmd) =
  ## (0.99.11) A pane of the glass material by its shader (`fxMaterial`): no picture made, sent or
  ## kept -- the grain a tile of 128 x 128 on the GPU. Where the GPU has no such pass: its pixels
  ## made here, as the CPU makes them, and drawn as a picture of the frame's.
  let s = max(1, pxScale)
  let d0 = rect(c.r.x * s, c.r.y * s, c.r.w * s, c.r.h * s)
  let dr = fineMove(c, d0)
  let area = if c.fine == 0: intersect(intersect(dr, devClip(c.clip)), rect(0, 0, fbW, fbH))
             else: intersect(fineBox(c, intersect(d0, rect(c.clip.x * s, c.clip.y * s, c.clip.w * s, c.clip.h * s))),
                             rect(0, 0, fbW, fbH))
  if area.w <= 0 or area.h <= 0 or c.a < 0 or c.a.int + MaterialNumbers > pathArena.len: return
  flushDraw()
  template p(i: int): float32 = pathArena[c.a.int + i]
  if not be.canPass(fxMaterial):
    let pp = cast[ptr UncheckedArray[float32]](addr pathArena[c.a])
    texPx.setLen(area.w * area.h)
    for y in 0 ..< area.h:
      for x in 0 ..< area.w:
        texPx[y * area.w + x] = materialAt(pp, s, float(dr.w), float(dr.h), area.x + x - dr.x, area.y + y - dr.y)
    let t = frameTexture(area.w, area.h, texPx)
    quad(float32(area.x), float32(area.y), float32(area.x + area.w), float32(area.y + area.h), 0, 0, 1, 1,
         0, 255, ModeBitmap, area, tex = t)
    return
  if grainTex == Tex(0):
    var g = newSeq[uint8](128 * 128)
    for y in 0 ..< 128:
      for x in 0 ..< 128: g[y * 128 + x] = uint8(grainAt(x, y))
    grainTex = newTex(128, 128, tkMask, addr g[0])
  let w = float32(dr.w)
  let h = float32(dr.h)
  template ps: untyped = passPs
  ps.setLen(0)
  ps.add [float32(dr.x), float32(dr.y), w, h,
             p(2), p(3), p(4), p(5),
             p(7), p(8), p(9), p(10),
             p(12), p(13), p(14), p(15),
             p(0) * float32(s), p(1), float32(fbH), p(16),
             p(6), max(1'f32, h * (0.3'f32 + p(11))), max(1'f32, p(17) * float32(s)), p(18),
             p(19), p(20), p(21), (if p(18) > 0: max(1'f32, p(22) * float32(s) * 0.8'f32) else: 0'f32),
             0'f32]
  be.clip(partScissor)
  weighedPass(fxMaterial, grainTex, area, ps)

proc gpuCmdHere(c: Cmd; screen: Rect) =
  case c.kind
  of ckFill:
    # (a fill in its view: where it is on the screen worked out at once, `fineBox`)
    let d = fineBox(c, rect(c.r.x * pxScale, c.r.y * pxScale, c.r.w * pxScale, c.r.h * pxScale))
    if d.w <= 0 or d.h <= 0: return
    if inRoundCorners(d):
      # (0.99.11: in a mask's corners, its rounded rectangle's cover: nothing copied and put back)
      let rc = roundClip.dr
      let (hx, hy) = (float32(rc.w) / 2, float32(rc.h) / 2)
      let (mx, my) = (float32(rc.x) + hx, float32(rc.y) + hy)
      quad(float32(d.x), float32(d.y), float32(d.x + d.w), float32(d.y + d.h), mx, my, mx, my, c.color, 255,
           ModeRound, screen, uint8(ord(roundClip.sq)), shape = [hx, hy, roundClip.rad, 0])
    else:
      quad(float32(d.x), float32(d.y), float32(d.x + d.w), float32(d.y + d.h), 0, 0, 0, 0, c.color, 255,
           ModeSolid, screen)
  of ckHole:
    # (clear, its alpha too: drawn with no blending, alone in its batch; 0.99)
    flushDraw()
    quad(float32(c.r.x * pxScale), float32(c.r.y * pxScale), float32((c.r.x + c.r.w) * pxScale),
         float32((c.r.y + c.r.h) * pxScale), 0, 0, 0, 0, 0'u32, 0, ModeSolid, screen)
    flushDraw(blCopy)
  of ckVText: gpuVText(c, devClip(c.clip))
  of ckPath: gpuPath(c, screen)
  of ckDots: gpuDots(c, screen)
  of ckImage: gpuImage(c, screen)
  of ckPixIcon: gpuPixIcon(c, screen)
  of ckBitmap: gpuBitmap(c, screen)
  of ckLine: gpuLine(c, screen)
  of ckAnts: gpuAnts(c, screen)
  of ckTex: gpuTex(c, screen)
  of ckChecker: gpuChecker(c, screen)
  of ckTurned: gpuTurned(c, screen)
  of ckMesh: gpuMesh(c, screen)
  of ckSysText: gpuSysText(c, devClip(c.clip))
  of ckBlur, ckMaskSave, ckMaskCut: gpuBarrier(c)
  of ckMaterial: gpuMaterial(c)

proc gpuCmd(c: Cmd) =
  if c.fine == 0 or c.kind in {ckFill, ckHole, ckBlur, ckMaskSave, ckMaskCut, ckMaterial}:
    gpuCmdHere(c, bandClip)
    return
  # (0.99.59: in a view between two units: drawn where it always is, its band -- the view -- as far back, and
  # every quad of it put on: `quad`)
  let g = addr fineGroups[c.fine]
  let keep = bandClip
  let v = intersect(keep, g.view)
  if v.w <= 0 or v.h <= 0: return
  bandClip = rect(v.x - g.tx, v.y - g.ty, v.w, v.h)
  fineNow = (true, g.tx + tileOn.x, g.ty + tileOn.y)
  gpuCmdHere(c, bandClip)
  fineNow = tileOn
  bandClip = keep

const KeptAge = 1 shl 40         ## (a kept picture's frame in the list of what goes first: after all others')

proc beginGpuFrame(): bool =
  if not be.ready(): return false
  let g = be.generation()
  if g != gpuGen:
    # (a new context: everything made again)
    dropGpuState()
    gpuGen = g
  let began = be.begin(fbW, fbH, transparentFrame)
  if not began: return false
  if maskAtlas.tex != Tex(0) and colorAtlas.tex != Tex(0): atlasLimits()
  else:
    if maskAtlas.tex == Tex(0): startAtlas(mask = true)
    if colorAtlas.tex == Tex(0): startAtlas(mask = false)
  if maskAtlas.tex == Tex(0) or colorAtlas.tex == Tex(0): return false
  inc gpuFrame
  verts.setLen(0)
  insts.setLen(0)
  batches.setLen(0)
  instOn = be.drawInst != nil and gpuCaps.instances and not instRefused
  bandClip = rect(0, 0, fbW, fbH)
  true

proc endGpuFrame(changed: openArray[Rect] = []): bool =
  ## The frame put on the screen (told what `changed` since the last, when
  ## that is known); false when the context was lost.
  flushDraw()
  if screenPick.want and fbW > 0 and fbH > 0:
    # (an eyedropper's pixel: read from the frame as drawn, before it is shown)
    let s = max(1, pxScale)
    let x = clamp(screenPick.x * s + s div 2, 0, fbW - 1)
    let y = clamp(screenPick.y * s + s div 2, 0, fbH - 1)
    var px: seq[uint32]
    be.readBack(rect(x, y, 1, 1), px)
    screenPick = (false, true, screenPick.x, screenPick.y,
                  0xFF000000'u32 or (if px.len > 0: px[0] and 0xFFFFFF'u32 else: 0'u32))
  if framePick.want and fbW > 0 and fbH > 0:
    # (0.99.42: `readFramePicture`'s, from the frame as drawn, before it is shown)
    var px: seq[uint32]
    be.readBack(rect(0, 0, fbW, fbH), px)
    if px.len == fbW * fbH:
      var pic = newBitmap(fbW, fbH)
      for i in 0 ..< px.len: pic.px[i] = px[i] or 0xFF000000'u32
      pic.opaque = true
      framePick = (false, true, pic)
  for t in tempTextures: be.freeTexture(t)
  tempTextures.setLen(0)
  # textures of bitmaps not drawn for a while given back; and past the
  # budget, the least recently drawn at once
  if gpuFrame mod 16 == 0:
    template gone: untyped = trimGone           # (0.99.22: lists kept, not two new ones each 16 frames)
    template all: untyped = trimAll             # (used, bytes, key)
    gone.setLen(0)
    all.setLen(0)
    var total = 0
    for k, e in texCache.mpairs:        # (not `pairs`: each entry's tiles copied, 0.99.22)
      let bytes = texBytes(e)
      # (0.99.61: one the app keeps stays, drawn or not; past the budget it goes after the others)
      let stays = keptPics.len > 0 and k in keptPics
      if gpuFrame - e.used > 120 and gpuFrame mod 64 == 0 and not stays: gone.add k
      else:
        total += bytes
        all.add ((if stays: KeptAge else: 0) + e.used, bytes, k)
    if total > gpuTextureBudget:
      sortInPlace(all, proc (x, y: (int, int, pointer)): bool {.nimcall.} = x[0] < y[0])
      for (used, bytes, k) in all:
        if total <= gpuTextureBudget * 3 div 4: break
        if used >= KeptAge:
          # (the kept ones: only as many as are over it)
          if total <= gpuTextureBudget: break
          if used - KeptAge >= gpuFrame - 1: continue
        elif used >= gpuFrame - 1: continue
        gone.add k
        total -= bytes
    for k in gone:
      if not texCache[k].outside:
        for t in texCache[k].tiles: freeTile(t)
      texCache.del k
      keptPics.del k
  let swapAt = getMonoTime()
  if changed.len > 0: inc gpuDamageShown
  result = be.present(changed)
  screenWaited += float((getMonoTime() - swapAt).inMicroseconds) / 1000   # (the swap: `frameWork`)
  # (0.99.15: and the backend's other waits for the screen in it -- Vulkan's fence, the window's
  # image as a frame drawn straight into it began)
  screenWaited += gpuScreenWait
  gpuScreenWait = 0
  if result and gpuFramesOk < 600:
    inc gpuFramesOk
    if gpuFramesOk == 600: gpuLosses = 0     # (it holds: a later loss is tried again too)
  if result: guardCheck()

proc tryKeep() =
  ## (a frame can be kept -- drawn into a texture, put on the screen -- where the backend draws
  ## into textures and has the pass that puts it there; RETRO_GPU_KEEP=0: never)
  keepTried = true
  keepOk = getEnv("RETRO_GPU_KEEP") != "0" and gpuCaps.targets and be.canPass(fxBlit)
  if keepOk: gpuDebug("the frame is kept on the GPU: only what changes is drawn again")

proc keepFrame(): bool =
  ## The kept frame, at the screen's size (made anew when that changed: then
  ## all of it is drawn into it); false where the GPU cannot keep one.
  if not keepOk: return false
  if keptTex != Tex(0) and keptW == fbW and keptH == fbH: return true
  if keptTex != Tex(0): be.freeTexture(keptTex)
  keptTex = Tex(0)
  if fbW > maxTex or fbH > maxTex: return false
  keptTex = newTex(fbW, fbH, tkTarget, nil)
  inc gpuKeptMade
  if keptTex == Tex(0):
    gpuDebug("no texture to draw the kept frame into: every frame is drawn whole")
    keepOk = false
    return false
  keptW = fbW
  keptH = fbH
  keptValid = false
  true

proc blitKept(parts: openArray[Rect] = []) =
  ## The kept frame onto the frame shown (the target now): all of it, or
  ## only `parts` (device rectangles) where the screen has the rest.
  # (a clear window's frame keeps its alpha on the way to the screen: 0.87 -- it came out black)
  let clearA = [if transparentFrame: 1'f32 else: 0'f32, 0'f32]
  if parts.len == 0:
    be.clip(Rect())
    discard be.fx(fxBlit, keptTex, Tex(0), Rect(), clearA, blCopy)
  else:
    for p in parts:
      be.clip(p)
      discard be.fx(fxBlit, keptTex, Tex(0), p, clearA, blCopy)
    be.clip(Rect())

proc gpuKeepAlive(c: Cmd) =
  ## (a picture outside what is drawn again is still on the screen: its
  ## texture is kept as if it had been drawn)
  case c.kind
  of ckBitmap:
    texCache.withValue(cast[pointer](frameBitmaps[c.a]), e): e.used = gpuFrame
  of ckTurned, ckMesh:
    texCache.withValue(cast[pointer](frameBitmaps[c.b]), e): e.used = gpuFrame
  of ckTex:
    let key = uint64(imgArena[c.a]) or (uint64(imgArena[c.a + 1]) shl 32)
    texCache.withValue(cast[pointer](key), e): e.used = gpuFrame
  else: discard

# What changed is drawn in a few rectangles: the runs of tiles that changed,
# gathered into at most `MaxParts` (a caret and a lit button far apart are
# two small ones, not the room between them). Where the screen's own buffer
# keeps its pixels from frame to frame (`gpuBufferAge` 1: an X11 window, a
# pbuffer...), they are drawn straight onto it and nothing else is touched;
# where it holds an older frame (2, 3: a chain of buffers), the frame is kept
# in a texture and only what changed since that older frame is put back from
# it; where nothing is known, the kept frame is put back whole.


proc gatherParts(src: openArray[Rect]; dst: var seq[Rect]) =
  ## Rectangles `src` gathered into at most `MaxParts`: a run under one of
  ## the same width makes it taller; then the two whose box adds the least
  ## are made one, until few enough are left.
  dst.setLen(0)
  for r in src:
    if r.w <= 0 or r.h <= 0: continue
    var merged = false
    for i in countdown(dst.high, max(0, dst.len - 4)):
      if dst[i].x == r.x and dst[i].w == r.w and dst[i].y + dst[i].h == r.y:
        dst[i].h += r.h
        merged = true
        break
    if not merged: dst.add r
  if dst.len > 4 * MaxParts:
    # (scattered all over: their box)
    var u = dst[0]
    for r in dst: u = union(u, r)
    dst.setLen(1)
    dst[0] = u
    return
  while dst.len > MaxParts:
    var bi = 0
    var bj = 1
    var best = high(int)
    for i in 0 ..< dst.len:
      for j in i + 1 ..< dst.len:
        let u = union(dst[i], dst[j])
        let waste = u.w * u.h - dst[i].w * dst[i].h - dst[j].w * dst[j].h
        if waste < best:
          best = waste
          bi = i
          bj = j
    dst[bi] = union(dst[bi], dst[bj])
    dst.del(bj)

proc regather(v: var seq[Rect]) =
  ## `v` gathered again (`gatherParts`), in its place.
  partsTmp.setLen(v.len)
  for i in 0 ..< v.len: partsTmp[i] = v[i]
  gatherParts(partsTmp, v)

proc partsArea(parts: openArray[Rect]): int =
  for p in parts: result += p.w * p.h

proc rememberParts(parts: openArray[Rect]) =
  ## This frame's change, for the frames after it (`gpuBufferAge`).
  for k in countdown(partHist.high, 1):
    partHist[k].setLen(partHist[k - 1].len)
    for i in 0 ..< partHist[k - 1].len: partHist[k][i] = partHist[k - 1][i]
  partHist[0].setLen(parts.len)
  for i in 0 ..< parts.len: partHist[0][i] = parts[i]
  partHistN = min(partHist.len, partHistN + 1)

proc forgetParts() =
  ## (what the screen's buffers hold is not known from here: drawn whole)
  partHistN = 0

# ---- (0.99.36) what later fills cover, not drawn: GPUI's overdraw, by rectangles ---------------------

  # (`gpuCoverCut`: with the GPU's other switches, above)
var
  cutOf: array[MaxLayers, seq[int32]]   # (a command's: -1 drawn, -2 hidden, else its first piece)
  cutN: array[MaxLayers, seq[int8]]     # (... how many pieces)
  cutPieces: seq[Rect]

proc fillDev(c: Cmd): Rect {.inline.} =
  fineBox(c, rect(c.r.x * pxScale, c.r.y * pxScale, c.r.w * pxScale, c.r.h * pxScale))

proc containsRect(a, b: Rect): bool {.inline.} =
  b.x >= a.x and b.y >= a.y and b.x + b.w <= a.x + a.w and b.y + b.h <= a.y + a.h

proc coverPass() =
  ## (the frame's commands from the last drawn back: what lies wholly under an opaque fill drawn
  ## after it is hidden, a fill partly under some is cut to the pieces that show. Nothing near a
  ## blur, glass, a mask or a hole -- they read or rework what is under them: not cut, not a cover)
  cutPieces.setLen(0)
  var covers: array[8, Rect]
  var nc = 0
  var reach: array[24, Rect]                  # (where blurs, masks and holes drawn later work)
  var nr = 0
  var stop = false
  for l in countdown(MaxLayers - 1, 0):
    cutOf[l].setLen(layers[l].len)
    cutN[l].setLen(layers[l].len)
    for i in countdown(layers[l].high, 0):
      cutOf[l][i] = -1
      cutN[l][i] = 0
      if stop: continue
      let c = layers[l][i]
      let d = devBox(c)
      if c.kind in {ckBlur, ckMaterial, ckMaskSave, ckMaskCut, ckHole}:
        if nr == reach.len: stop = true       # (more than it keeps: all before drawn as they are)
        else:
          reach[nr] = if c.kind in {ckBlur, ckMaterial}: blurSrc(d, c) else: d
          inc nr
        continue
      if d.w <= 0 or d.h <= 0: continue
      var near = false
      for k in 0 ..< nr:
        if intersects(reach[k], d):
          near = true
          break
      if near: continue
      var hidden = false
      for k in 0 ..< nc:
        if covers[k].containsRect(d):
          hidden = true
          break
      if hidden:
        cutOf[l][i] = -2
        inc gpuCut.hidden
        continue
      if c.kind != ckFill: continue
      let f = fillDev(c)
      if nc > 0:
        # (the fill less what covers it: the pieces that show, a few at most)
        # (in arrays of their own: a frame allocates nothing for it)
        var ps, next: array[32, Rect]
        var n = 1
        ps[0] = f
        var ok = true
        for k in 0 ..< nc:
          let o = covers[k]
          var m = 0
          template put(r: Rect) =
            next[m] = r
            inc m
          for j in 0 ..< n:
            let q = ps[j]
            if not intersects(q, o):
              put q
              continue
            let ix = intersect(q, o)
            if ix.y > q.y: put rect(q.x, q.y, q.w, ix.y - q.y)
            if ix.y + ix.h < q.y + q.h: put rect(q.x, ix.y + ix.h, q.w, q.y + q.h - ix.y - ix.h)
            if ix.x > q.x: put rect(q.x, ix.y, ix.x - q.x, ix.h)
            if ix.x + ix.w < q.x + q.w: put rect(ix.x + ix.w, ix.y, q.x + q.w - ix.x - ix.w, ix.h)
          ps = next
          n = m
          if n > 6:
            ok = false
            break
        if ok and (n != 1 or ps[0] != f):
          cutOf[l][i] = int32(cutPieces.len)
          cutN[l][i] = int8(n)
          for j in 0 ..< n: cutPieces.add ps[j]
          inc gpuCut.cut
          gpuCut.pieces += n
      # (a cover for what came before: the eight largest kept)
      let area = f.w * f.h
      if area >= 64 * 64:
        if nc < covers.len:
          covers[nc] = f
          inc nc
        else:
          var small = 0
          for k in 1 ..< nc:
            if covers[k].w * covers[k].h < covers[small].w * covers[small].h: small = k
          if covers[small].w * covers[small].h < area: covers[small] = f

proc gpuCmdAt(l, i: int) {.inline.} =
  ## (command `i` of layer `l`, as `coverPass` found it)
  let k = if gpuCoverCut and i < cutOf[l].len: cutOf[l][i] else: -1
  if k == -1: gpuCmd(layers[l][i])
  elif k >= 0:
    let c = layers[l][i]
    let screen = rect(0, 0, fbW, fbH)
    for j in k ..< k + cutN[l][i]:
      let d = cutPieces[j]
      quad(float32(d.x), float32(d.y), float32(d.x + d.w), float32(d.y + d.h), 0, 0, 0, 0, c.color, 255,
           ModeSolid, screen)

proc drawFrameParts(parts: openArray[Rect]; whole: bool) =
  ## The frame's commands drawn onto the target now: all of
  ## them (`whole`), or each part's (the GPU touches no pixel outside it, and
  ## what lies wholly outside is not even sent).
  # (a clear window: clear where nothing is)
  let (cc, ca) = if clearGround: (0'u32, 0'u8) else: (clearColor and 0xFFFFFF'u32, 255'u8)
  if gpuCoverCut: coverPass()
  if whole:
    be.clip(Rect())
    be.clear(cc, ca)
    for l in 0 ..< MaxLayers:
      for i in 0 ..< layers[l].len: gpuCmdAt(l, i)
    flushDraw()
    return
  # (each command's box: from `tileRuns`, which this frame went through)
  for p in parts:
    be.clip(p)
    partScissor = p
    be.clear(cc, ca)
    for l in 0 ..< MaxLayers:
      for i in 0 ..< layers[l].len:
        if intersects(cmdDev[l][i], p): gpuCmdAt(l, i)
    flushDraw()
  partScissor = Rect()
  be.clip(Rect())
  for l in 0 ..< MaxLayers:
    for i in 0 ..< layers[l].len:
      var inside = false
      for p in parts:
        if intersects(cmdDev[l][i], p):
          inside = true
          break
      if not inside: gpuKeepAlive(layers[l][i])

var picturesTaken = false
  ## (0.99.3: the app takes pictures of its frames -- `framePicture` --: they go through the kept
  ## frame from then on, which keeps them)

proc gpuMoveRows(ad: Rect; d: int): bool {.nimcall.}

proc gpuPresent(force: bool; shown: var bool): bool =
  ## The frame drawn with OpenGL and shown (`shown`: the screen got a new
  ## one); false when the context was lost. Only the tiles whose drawing
  ## changed are drawn again (as on the CPU): straight onto the screen where
  ## it keeps its pixels, else into the kept frame, which is then put on
  ## the screen; a frame that changed much is drawn whole.
  shown = false
  when tinyNoGpu: return false      # (0.99.47: no backend in it: all below is left out)
  guardCheck()
  # (0.99.17: each part of present a span -- the frame begun (Vulkan: the window's image asked
  # for), the pictures owed sent, the tiles compared; Dial's "present" had 5.5 ms named nowhere)
  let tBegin = profBegin("GPU: frame begun")
  let begun = beginGpuFrame()
  profEnd("GPU: frame begun", tBegin)
  if not begun: return false
  if not keepTried: tryKeep()
  # (0.99.7: this frame's room for new pictures and shapes -- `gpuUploadBudget`)
  budgetLeft = if gpuUploadBudget > 0: gpuUploadBudget else: high(int) div 2
  (maskAtlas.wiped, colorAtlas.wiped) = (0, 0)       # (what a picture emptied since the last frame: not this one's)
  swap(heldBefore, gpuDeferred)
  gpuDeferred.setLen(0)
  heldBefore.add madeShapes
  madeShapes.setLen(0)
  let tOwed = profBegin("GPU: pictures owed sent")
  owePictures()
  profEnd("GPU: pictures owed sent", tOwed)
  defer: budgetLeft = high(int) div 2
  let canKeep = keepOk and fbW <= maxTex and fbH <= maxTex
  let age = be.bufferAge()
  inc gpuScreenAges[clamp(age, 0, 3)]
  # (what the screen shows of the frame: all of it, or -- a floating window -- its top left,
  # `frameShown`: nothing outside it drawn, put on the screen or sent)
  let screenR = if frameShown.w > 0: intersect(frameShown, rect(0, 0, fbW, fbH))
                else: rect(0, 0, fbW, fbH)
  let part = screenR != rect(0, 0, fbW, fbH)
  let screenArea = max(1, screenR.w * screenR.h)
  template drawParts(parts: openArray[Rect]; whole: bool) =
    if whole and part: drawFrameParts([screenR], false)
    else: drawFrameParts(parts, whole)
  var full = force or screenPick.want or framePick.want   # (an eyedropper's pixel, a picture: read from a frame drawn whole)
  # (the blurs' and masks' textures of the frame before let go of)
  for t in frameTexs: be.freeTexture(t)
  frameTexs.setLen(0)
  gpuMasks.setLen(0)
  # (0.99.3: a view that only scrolled has its pixels moved where the last frame is -- the
  # screen's buffer when it holds it, else the kept frame --, only the strip it uncovered drawn:
  # as on the CPU)
  var movedInto = 0                     # (1: the screen's buffer, 2: the kept frame)
  let scrolled = scrollNoteCount > 0 and scrollNotes[0].frame == drawCount
  if not full and not screenStale and not part and scrolled and gpuCaps.copies:
    if age == 1: movedInto = 1
    elif canKeep and keptValid and keptTex != Tex(0) and keptW == fbW and keptH == fbH: movedInto = 2
  if scrolled and movedInto == 0:
    if gpuDebugOn:
      gpuDebug("scroll not moved: force " & $force & ", stale " & $screenStale & ", part " & $part &
               ", copies " & $gpuCaps.copies & ", age " & $age & ", keep " & $canKeep & ", kept " & $keptValid)
    # (0.99.20: why the GPU draws it again -- literals, nothing made)
    scrollMoveWhy = if full: "the GPU drew the frame whole"
                    elif screenStale: "the GPU's screen stale"
                    elif part: "a part of the frame shown"
                    elif not gpuCaps.copies: "the GPU cannot copy"
                    elif not canKeep: (if age == 0: "the window's buffer of no known age, no frame kept (keeping off)"
                                       else: "the window's buffer older than a frame, no frame kept (keeping off)")
                    elif not keptValid: "the kept frame not drawn yet"
                    else: "the kept frame another size"
  if movedInto == 2: be.target(keptTex, true)
  if movedInto != 0: scrollMover = gpuMoveRows
  let tTiles = profBegin("GPU: tiles compared")
  tileRuns(full, frameRuns)
  profEnd("GPU: tiles compared", tTiles)
  scrollMover = nil
  if movedInto == 2: be.target(Tex(0), true)
  if scrollSends.len > 0 and profOn: profCount("GPU views moved", scrollSends.len)
  if not full and frameRuns.len == 0 and not screenStale and scrollSends.len == 0:
    # (nothing on the screen changed: nothing drawn, nothing sent)
    for b in frameBitmaps: b.dirty = rect(0, 0, 0, 0)
    for t in 0 ..< tilesX * tilesY: shownTiles[t] = tileHash[t]
    return true
  if full:
    partsNow.setLen(1)
    partsNow[0] = screenR
  else:
    gatherParts(frameRuns, partsNow)
    if part:
      var k = 0
      for p in partsNow:
        let q = intersect(p, screenR)
        if q.w > 0 and q.h > 0:
          partsNow[k] = q
          inc k
      partsNow.setLen(k)
    if screenStale:
      # (what `overlayNow` put over the frame taken away too)
      partsNow.add staleRect
      if partsNow.len > MaxParts: regather(partsNow)
    # (a blur reads round itself, what the parts drawn cut: a frame with one in what changed is
    # drawn whole)
    block blurs:
      for (l, i) in barriers:
        if layers[l][i].kind != ckBlur or blurKey(layers[l][i]) in blurKept: continue
        let e = blurSrc(cmdDev[l][i], layers[l][i])
        for p in partsNow:
          if intersects(p, e):
            full = true
            partsNow.setLen(1)
            partsNow[0] = screenR
            break blurs
  let big = full or partsArea(partsNow) * 2 >= screenArea
  # what the screen's buffer lacks: this frame's change, and the changes of
  # the frames since the one it holds
  var known = not big and age >= 1 and age <= partHistN + 1
  if known:
    partsDrawn.setLen(0)
    for p in partsNow: partsDrawn.add p
    for k in 0 ..< age - 1:
      for p in partHist[k]: partsDrawn.add p
    if partsDrawn.len > MaxParts: regather(partsDrawn)
    known = partsArea(partsDrawn) * 2 < screenArea
  lastVerts.setLen(0)
  lastInsts.setLen(0)
  lastBatches.setLen(0)
  lastMark = atlasMark
  inc frameNo
  glyphsMadeKinds = 0              # (0.99.17: this frame's glyphs made, counted afresh)
  prepGlyphs.setLen(0)
  trimEmoji()
  prepSpans.setLen(0)
  frameMaskN = 0
  intoKept = false
  var blit = false
  var blitParts = false
  if profOn: profCount("GPU parts drawn", partsNow.len)
  let tDraw = profBegin("GPU: draw")
  if age == 1 and known:
    # the screen holds the last frame: only what changed, straight onto it
    # (0.99.24: drawing into an older buffer what changed since -- no kept frame -- was tried and
    # left: `test_gpuparts` found pixels apart at age 2)
    directPart = true
    drawParts(partsDrawn, false)
    directPart = false
    if keptTex != Tex(0) and gpuFrame - keptUsed > 600:
      # (0.99.24: the kept frame not drawn into for 600 frames -- a scrolled view's, gone still --
      # let go of, a screen's worth: made again for the next scroll)
      be.freeTexture(keptTex)
      keptTex = Tex(0)
      keptValid = false
  elif age >= 2 and canKeep and keepFrame():
    # the screen holds an older frame: this one kept (what changed drawn
    # into it, all of it when it holds none), then put on the screen where
    # the screen differs
    intoKept = true
    be.target(keptTex, true)
    drawParts(partsNow, big or not keptValid)
    be.target(Tex(0), true)
    blit = true
    blitParts = known
  elif (not big or (scrolled and age != 1) or picturesTaken) and canKeep and keepFrame():
    # (the screen's buffer not known: into the kept frame -- all of it, when
    # it does not hold the frame on the screen -- then all of that shown; a frame with a
    # scrolled view kept too, big or not: the next one moves its pixels there)
    intoKept = true
    be.target(keptTex, true)
    if frameRuns.len > 0 or not keptValid:
      drawParts(partsNow, not keptValid)
    be.target(Tex(0), true)
    blit = true
  else:
    drawParts(partsNow, true)
  if blit:
    if blitParts:
      for m in scrollSends: partsDrawn.add m        # (the views moved in the kept frame: put back)
      blitKept(partsDrawn)
    elif part: blitKept([screenR])
    else: blitKept()
  profEnd("GPU: draw", tDraw)
  atlasGuard()
  if gpuDebugOn:
    gpuDebug("frame: age " & $age & (if intoKept: ", kept" else: "") & (if big: ", whole" else: "") &
             ", changed " & $partsNow & (if blit and blitParts: ", put back " & $partsDrawn
                                         elif blit: ", put back whole" else: ""))
  for b in frameBitmaps: b.dirty = rect(0, 0, 0, 0)
  if not full:
    for m in scrollSends: partsNow.add m            # (what moved changed on the screen too)
    if partsNow.len > MaxParts: regather(partsNow)
  if full and not part: partsNow.setLen(0)          # (all of it changed: swapped whole)
  let tSwap = profBegin("GPU: swap")
  let swapped = endGpuFrame(partsNow)
  profEnd("GPU: swap", tSwap)
  if not swapped:
    gpuDebug("swap failed: back to the CPU")
    gpuOn = false
    return false
  for t in 0 ..< tilesX * tilesY: shownTiles[t] = tileHash[t]
  if gpuDeferred.len > 0:
    # (0.99.7: what waited for room drawn in the next frame: its tiles not as shown)
    for r in gpuDeferred:
      eachTile(r, t): shownTiles[t] = 0
    gpuMoreToSend = true
  if intoKept:
    keptValid = true
    keptUsed = gpuFrame
  elif keptTex != Tex(0): keptValid = false
  intoKept = false
  if full:
    partsNow.setLen(1)
    partsNow[0] = screenR
  rememberParts(partsNow)
  screenStale = false
  shown = true
  inc gpuTally.frames
  true

proc gpuOverlay(r: Rect) =
  ## (`overlayNow`) The last frame again, what was just recorded over it.
  when tinyNoGpu: return
  if not beginGpuFrame(): return
  let age = be.bufferAge()
  staleRect = if screenStale: union(staleRect, r) else: r
  if age == 1:
    # (the screen's buffer holds the last frame: drawn over it)
    directPart = true
    for c in layers[0]: gpuCmd(c)
    flushDraw()
    directPart = false
    discard endGpuFrame([r])
    rememberParts([r])
    screenStale = true
    return
  forgetParts()
  if keptValid and keptTex != Tex(0) and keptW == fbW and keptH == fbH:
    # (the kept frame on the screen, what was recorded over it; the next
    # frame puts the kept one back)
    blitKept()
    for c in layers[0]: gpuCmd(c)
    discard endGpuFrame()
    screenStale = true
    return
  if lastMark != atlasMark:
    # (0.99.56: an atlas emptied since that frame was begun, or made again after a long rest: its letters are not
    # where its rectangles say -- the window's ground under what is shown, not other letters)
    lastVerts.setLen(0)
    lastInsts.setLen(0)
    lastBatches.setLen(0)
    lastMark = atlasMark
  let keepV = lastVerts
  let keepI = lastInsts
  let keepB = lastBatches
  verts = keepV
  insts = keepI
  batches = keepB
  lastVerts.setLen(0)
  lastInsts.setLen(0)
  lastBatches.setLen(0)
  be.clear(if clearGround: 0'u32 else: clearColor and 0xFFFFFF'u32, if clearGround: 0'u8 else: 255'u8)
  flushDraw()
  for c in layers[0]: gpuCmd(c)
  discard endGpuFrame()
  lastVerts = keepV
  lastInsts = keepI
  lastBatches = keepB
  screenStale = true

var gpuPictureAside* = false
  ## (0.99.53, for tests) `pictureOnGpu` made by way of a texture aside, as where the GPU's API cannot read a
  ## picture's colors in another order, on one that can.

var gpuPicturePart* = 1024
  ## (0.99.61) The side, in the window's pixels, of the parts a smaller `pictureOnGpu` is drawn in: tests make it less.

proc drawTile(into: Tex; at: Rect; whole: bool) =
  ## (0.99.61, `pictureOnGpu`) What was just recorded drawn into `into`, the part `at` of the window (device pixels):
  ## what lies outside it is not sent. `whole`: `into` is as big as the window, nothing moved (a blur, a mask's corners
  ## read what is round them).
  be.target(into, true)
  be.clip(Rect())
  be.clear(clearColor and 0xFFFFFF'u32, 255'u8)
  if whole:
    bandClip = rect(0, 0, fbW, fbH)
    for l in 0 ..< MaxLayers:
      for c in layers[l]: gpuCmd(c)
  else:
    bandClip = at
    tileOn = (true, int32(-at.x), int32(-at.y))
    fineNow = tileOn
    for l in 0 ..< MaxLayers:
      for c in layers[l]:
        if intersects(devBox(c), at): gpuCmd(c)
    tileOn = (false, 0'i32, 0'i32)
    fineNow = tileOn
    bandClip = rect(0, 0, fbW, fbH)
  flushDraw()

proc gpuDrawnInto(b: Bitmap; area: Rect; scale: float): bool =
  ## (`pictureOnGpu`) What was just recorded -- the window's layers -- drawn into `b`'s own texture: the part `area` of
  ## the window (device pixels), `scale` of its size; made here the first time. False where the GPU cannot.
  when tinyNoGpu: return false
  if not gpuOn or gpuGen < 0 or not gpuCaps.targets: return false
  let w = max(1, int(round(float(area.w) * scale)))
  let h = max(1, int(round(float(area.h) * scale)))
  if w > maxTex or h > maxTex: return false
  if not be.ready() or be.generation() != gpuGen or maskAtlas.tex == Tex(0): return false
  # (a blur, a mask's corners read what was drawn round them: the window drawn whole then, and this part of it taken)
  let even = 2 * max(1, pxScale)
  var barrier = false
  for l in 0 ..< MaxLayers:
    for c in layers[l]:
      if c.kind in {ckBlur, ckMaskSave, ckMaskCut, ckMaterial}: barrier = true
      # (3.1's checked pattern is counted from the window's corner: a part that begins on its other square has it turned
      # round -- the window whole then too)
      elif c.kind == ckDots and scale == 1 and (area.x mod even != 0 or area.y mod even != 0): barrier = true
  let full = area == rect(0, 0, fbW, fbH)
  # (0.99.62, from Daftar: the whole window is drawn in parts too. It had a texture of the window's size made beside it, and
  # kept as a spare: 23 MB at 3000 x 2000 until the app's deep rest)
  let whole = barrier
  let straight = scale == 1 and (full or not barrier)         # (a pixel for a pixel: drawn into its texture at once)
  if whole and (fbW > maxTex or fbH > maxTex): return false
  let key = cast[pointer](b)
  var t = Tex(0)
  if onGpuNow(b) and b.w == w and b.h == h and texCache[key].tiles.len == 1 and texCache[key].tiles[0].fromFoot and
     texCache[key].straight == straight:
    t = texCache[key].tiles[0].tex
  else:
    gpuLetGo(b)
    t = newTex(w, h, tkTarget, nil)
    if t == Tex(0): return false
  # (0.99.53: the renderer writes red first, a picture is read blue first. OpenGL and Vulkan are told to read this
  # one so; where there is no such thing -- Metal, Direct3D, WebGPU, WebGL, OpenGL ES 2 -- it is drawn into a texture
  # aside, and that one drawn as a picture into `t`: the two change places on the way, no shader of its own)
  let aside = not straight or be.asPicture == nil or gpuPictureAside or not be.asPicture(t)
  # (0.99.61, from Daftar: 23 MB a page of a tablet's window. A smaller one is drawn in parts of about a thousand
  # pixels into one texture of that size, each made small into its place at once: no texture of the window's size, and
  # every line and letter counted in -- drawn at half its size, a line a pixel wide would be there or not)
  let taps = max(1, int(ceil(0.5 / scale - 0.001)))          # (how often each way it is read for one pixel: bilinear reads two)
  let dw = if not aside or whole: w else: min(w, max(16, int(float(gpuPicturePart) * scale)))
  let dh = if not aside or whole: h else: min(h, max(16, int(float(gpuPicturePart) * scale)))
  let tw = if whole: fbW elif scale == 1: dw else: int(ceil(float(dw) / scale)) + 5 + even
  let th = if whole: fbH elif scale == 1: dh else: int(ceil(float(dh) / scale)) + 5 + even
  let part = if aside: fxTexture(tw, th, tkTarget) else: t
  if part == Tex(0):
    be.freeTexture(t)
    texCache.del key
    return false
  let wasDirect = directPart
  directPart = true                      # (not the screen's frame: `gpuOverlay` draws none of it again)
  verts.setLen(0)
  insts.setLen(0)
  batches.setLen(0)
  partScissor = Rect()
  if not aside: drawTile(t, area, full)
  else:
    be.target(t, true)
    be.clip(Rect())
    be.clear(0'u32, 255'u8)
    let keepScissor = partScissor
    for py in countup(0, h - 1, dh):
      for px in countup(0, w - 1, dw):
        let pw = min(dw, w - px)
        let ph = min(dh, h - py)
        # (this part of the picture, in the window: with a pixel or two round it, which its edges read)
        let x0 = float(area.x) + float(px) / scale
        let y0 = float(area.y) + float(py) / scale
        let at = if whole: rect(0, 0, fbW, fbH)
                 elif scale == 1: rect(area.x + px, area.y + py, tw, th)
                 else: rect(floorDiv(int(floor(x0)) - 2, even) * even, floorDiv(int(floor(y0)) - 2, even) * even, tw, th)
        if not whole or (px == 0 and py == 0): drawTile(part, at, whole)
        be.target(t, true)
        be.clip(Rect())
        bandClip = rect(0, 0, w, h)
        let step = 1.0 / (scale * float(taps))
        var n = 0
        for ty in 0 ..< taps:
          for tx in 0 ..< taps:
            let ox = (float(tx) + 0.5) * step - 0.5 / scale
            let oy = (float(ty) + 0.5) * step - 0.5 / scale
            let u0 = float32((x0 - float(at.x) + ox) / float(tw))
            let u1 = float32((x0 - float(at.x) + ox + float(pw) / scale) / float(tw))
            let v0 = float32(1 - (y0 - float(at.y) + oy) / float(th))
            let v1 = float32(1 - (y0 - float(at.y) + oy + float(ph) / scale) / float(th))
            # (each reading a share of those so far: their mean)
            inc n
            quad(float32(px), float32(py), float32(px + pw), float32(py + ph), u0, v0, u1, v1, 0'u32,
                 uint8((255 + n div 2) div n), ModeBitmap, bandClip, tex = part, linear = scale != 1)
        flushDraw()
        bandClip = rect(0, 0, fbW, fbH)
    partScissor = keepScissor
    # (a window's worth, for a blur in it: not kept for the next, which may never be)
    if tw * th * 4 > FxSpareBytes: be.freeTexture(part) else: fxGiveBack(part, tw, th, tkTarget)
  be.target(Tex(0), true)
  directPart = wasDirect
  b.w = w
  b.h = h
  b.px = @[]
  b.opaque = true
  b.stamp = uint64(atomicInc(bitmapStamps))
  b.whole = b.stamp
  var tile = ownTile(t, 0, 0, w, h)
  tile.fromFoot = true
  texCache[key] = TexEntry(tiles: @[tile], w: w, h: h, whole: b.whole, stamp: b.stamp, used: gpuFrame,
                           straight: straight, small: scale != 1)
  true

proc texturePixels(key: pointer; w, h: int): Bitmap =
  ## (0.99.62) The picture `key`'s textures drawn `w` x `h` into one aside and read back: what the GPU alone holds, as
  ## pixels. nil where it cannot be.
  when tinyNoGpu: return nil
  if not gpuOn or gpuGen < 0 or not gpuCaps.targets or getThreadId() != gpuThreadId: return nil
  if not be.ready() or be.generation() != gpuGen or key notin texCache: return nil
  let p = texCache[key]
  if p.tiles.len == 0 or p.w <= 0 or p.h <= 0: return nil
  let tw = clamp((if w > 0: w elif h > 0: p.w * h div p.h else: p.w), 1, maxTex)
  let th = clamp((if h > 0: h elif w > 0: p.h * w div p.w else: p.h), 1, maxTex)
  let t = fxTexture(tw, th, tkTarget)
  if t == Tex(0): return nil
  texCache[key].used = gpuFrame
  let (wasDirect, keepBand, keepScissor) = (directPart, bandClip, partScissor)
  directPart = true                      # (not the screen's frame)
  verts.setLen(0)
  insts.setLen(0)
  batches.setLen(0)
  partScissor = Rect()
  be.target(t, true)
  be.clip(Rect())
  be.clear(0'u32, 255'u8)
  bandClip = rect(0, 0, tw, th)
  # (made smaller: read often enough that each of its pixels counts, their mean taken -- as `pictureOnGpu`)
  let (kx, ky) = (float32(tw) / float32(p.w), float32(th) / float32(p.h))
  let nx = clamp(int(ceil(0.5 / kx - 0.001)), 1, 16)
  let ny = clamp(int(ceil(0.5 / ky - 0.001)), 1, 16)
  var n = 0
  for ty in 0 ..< ny:
    for tx in 0 ..< nx:
      # (how far off this reading is, in the picture's own pixels)
      let ox = ((float32(tx) + 0.5) / float32(nx) - 0.5) / kx
      let oy = ((float32(ty) + 0.5) / float32(ny) - 0.5) / ky
      inc n
      let share = uint8((255 + n div 2) div n)
      for a in p.tiles:
        let (u0, v0) = a.tileUv(0, 0)
        let (u1, v1) = a.tileUv(1, 1)
        let du = (u1 - u0) / float32(a.w) * ox
        let dv = (v1 - v0) / float32(a.h) * oy
        quad(float32(a.x) * kx, float32(a.y) * ky, float32(a.x + a.w) * kx, float32(a.y + a.h) * ky, u0 + du, v0 + dv,
             u1 + du, v1 + dv, 0'u32, share, ModeBitmap, bandClip, tex = a.tex, linear = kx != 1 or ky != 1)
  flushDraw()
  var px: seq[uint32]
  be.readBack(rect(0, 0, tw, th), px)
  be.target(Tex(0), true)
  (directPart, bandClip, partScissor) = (wasDirect, keepBand, keepScissor)
  fxGiveBack(t, tw, th, tkTarget)
  if px.len < tw * th: return nil
  result = newBitmap(tw, th)
  for i in 0 ..< tw * th: result.px[i] = px[i] or 0xFF000000'u32
  result.opaque = true
  result.changed()

proc pixelsBack*(b: Bitmap; w = 0; h = 0): Bitmap =
  ## (0.99.62) `b`'s pixels as a new picture, where the GPU alone has them -- one of `pictureOnGpu`, one after
  ## `releasePixels` --, at its own size or `w` x `h` (one of them given: the other as its shape is): to save it, to send
  ## it. Opaque. It waits for the GPU, some milliseconds: as a button is pressed, not in each frame. nil where the GPU
  ## has it no more (`gpuHolds`).
  if gpuHolds(b): texturePixels(cast[pointer](b), w, h) else: nil

proc gpuImagePixels*(key: uint64; w = 0; h = 0): Bitmap =
  ## (0.99.62) The same of the picture `key` of `gpuImage`, `gpuShowTexture` (`retroui/videotexture`).
  texturePixels(cast[pointer](key), w, h)

proc gpuSelfTest(): bool =
  ## A few pixels drawn and read back: a GPU (or driver) that draws them
  ## wrong is not used.
  if not beginGpuFrame(): return false
  be.clip(Rect())
  be.clear(0x0000FF'u32, 255)
  let all = rect(0, 0, fbW, fbH)
  quad(0, 0, 8, 8, 0, 0, 0, 0, 0xFF0000'u32, 255, ModeSolid, all)
  quad(8, 0, 16, 8, 0, 0, 0, 0, 0x00FF00'u32, 255, ModeChecker, all, 1)
  var m = Mask(w: 4, h: 4, a: newSeq[uint8](16))
  for v in m.a.mitems: v = 128
  maskQuad(0xFFFF_FFFF'u64, addr m, 16, 0, 0xFFFFFF'u32, all)
  flushDraw()
  # (one read back, not four: each waited for the GPU)
  var px, row: seq[uint32]
  be.readBack(rect(0, 0, 18, 1), row)
  if row.len >= 18:
    for x in [1, 8, 9, 17]: px.add row[x]
  lastVerts.setLen(0)
  lastInsts.setLen(0)
  lastBatches.setLen(0)
  maskAtlas.map.clear()
  maskAtlas.sky = @[(0, 0, maskAtlas.size)]
  template ch(i, sh: int): int = int((px[i] shr sh) and 255)
  template near(a, b: int): bool = abs(a - b) <= 3
  result = px.len == 4 and ch(0, 16) == 255 and ch(0, 0) == 0 and ch(1, 8) == 255 and ch(2, 0) == 255 and
           ch(2, 8) == 0 and near(ch(3, 16), 128) and near(ch(3, 0), 255)
  if not result: gpuDebug("self test: " & $px)

proc drawsRight(): bool =
  ## (0.99.51, Ramsa TV's 4: the start-up test made once for a driver and a version of the kit, its passing kept
  ## with the pipelines -- it was drawn, sent, waited for and read back at each start, most of the 52 ms in the
  ## third frame that had no name. Asked again after a start that stopped the app)
  let t0 = profBegin("GPU: its first drawing looked at")
  defer: profEnd("GPU: its first drawing looked at", t0)
  let file = if gpuCacheFolder.len > 0 and guardFails[be.api] == 0: gpuCacheFolder / "drawn-right.txt" else: ""
  let key = [$gpuCaps.api, gpuCaps.renderer, gpuCaps.version, gpuKitVersion, $instRefused].join("\n")
  if file.len > 0 and fileExists(file) and (try: readFile(file) except IOError, OSError: "") == key: return true
  result = gpuSelfTest()
  if result and file.len > 0:
    try:
      createDir(gpuCacheFolder)
      writeFile(file, key)
    except IOError, OSError: discard

var warmIdleAt = -1_000_000          # (the frame the backend had nothing more to make ahead)

proc gpuWarmWanted*(): bool =
  ## (0.99.7) The GPU's backend has something to make ahead between frames (`gpuWarmStep`): after it
  ## had nothing, asked again some 600 frames later (a pipeline made since, to keep on the disk).
  ## 0.99.15: an atlas filling up, its next size.
  when tinyNoGpu: return false
  gpuOn and ((be.warm != nil and gpuPassesComing) or   # (0.99.37: a pass made apart: looked for at once)
             (gpuFrame > 2 and ((be.warm != nil and gpuFrame - warmIdleAt > 600) or
                                atlasAheadWanted(maskAtlas) or atlasAheadWanted(colorAtlas))))

proc gpuWarmStep*(): bool =
  ## (0.99.7; the kit calls it while the app waits for input and nothing moves) The backend makes
  ## ahead one more of what a frame may ask for -- a pass's pipeline: made at its first use, it
  ## stopped a scrolled view's first move --, or keeps what it made on the disk. False when there
  ## was nothing to do.
  when tinyNoGpu: return false
  if gpuWarmWanted() and getThreadId() == gpuThreadId and be.ready():
    let t = profBegin("GPU: warm")
    for a in [addr maskAtlas, addr colorAtlas]:
      if atlasAheadWanted(a[]):
        # (0.99.15: an atlas past 60 % full: its next size made now, nothing moving -- not in the
        # frame that fills it)
        a.ahead = newTex(min(a.size * 2, a.most), min(a.size * 2, a.most), a.fmt, nil)
        if a.ahead == Tex(0):                    # (no room for it: it grows no more)
          a.most = a.size
          a.noRoom = true
        profEnd("GPU: warm", t)
        return true
    if be.warm != nil and (gpuFrame - warmIdleAt > 600 or gpuPassesComing):
      result = be.warm()
      if not result: warmIdleAt = gpuFrame
    profEnd("GPU: warm", t)

proc gpuPassesArrived*(): bool =
  ## (0.99.37) A pass drawn the other way while its pipeline was made apart has it now: true once, for
  ## a frame drawn with it (the kit's poller while nothing moves).
  result = gpuPassesCame
  gpuPassesCame = false

var
  gpuWhyNot = ""
    ## (0.99.3: why the GPU did not start, for `gpuDescription`)
  gpuLoseAsked = false
    ## (0.99.62: `loseGpuNow`)

proc loseGpuNow*(): bool {.discardable.} =
  ## (0.99.62, for tests, whatever the API) The GPU taken as lost as the next frame is shown -- a driver that started again, a
  ## phone that took it --: the processor draws that frame, and the GPU is started again a few frames on, all that was on it
  ## made anew. False: no GPU draws here. The script's and the driver's `gpulost` do it, `tests/test_vklost` Vulkan's own.
  gpuLoseAsked = gpuOn
  gpuOn

proc stopGpu() =
  if gpuOn: freeGpuState()
  if be.stop != nil: be.stop()
  gpuOn = false
  gpuGen = -1

from std/os import nil

proc hasGpuDevice(): bool =
  ## A desktop Linux or BSD with a graphics device that draws (/dev/dri: a render node). Without
  ## one, OpenGL and Vulkan could only be a software renderer (llvmpipe, lavapipe) -- slower than
  ## drawing on the CPU here, and loading it costs some 80 MB -- so it is not even started.
  ## (0.99.38: a card alone is a display with no GPU -- a virtual machine's (Hyper-V's, QEMU's),
  ## a server's, the firmware's frame buffer (simpledrm) --: every driver that draws gives a
  ## render node. CI's runners have such a card: every test loaded lavapipe, 80 MB more, and
  ## test_memsoak held 123 MB.)
  ## (A web page's browser says itself: the GPU's name, read after.)
  when (defined(linux) or defined(bsd)) and not androidApp and not defined(wasm):
    try:
      for kind, p in os.walkDir("/dev/dri"):
        let n = os.extractFilename(p)
        if n.len >= 7 and n[0 ..< 7] == "renderD": return true
    except OSError: discard
    false
  else: true

var gpuRendererRelays*: proc (): GpuRelays {.nimcall.}
  ## (0.99.2) Relays the OpenGL backend tries before the driver's own when it starts -- ANGLE's
  ## (`retroui/gpuframes`' `drawWithAngle`); nil: the driver's alone.

var gpuApisWanted: seq[GpuApi]
  ## (0.99.5, `setGpuApis`: the APIs tried, in order; empty: $RETRO_GPU_API, the compile flags,
  ## the system's newest first)

proc apisAsked(): seq[GpuApi] =
  ## (RETRO_GPU_API's, in its order)
  for w in getEnv("RETRO_GPU_API").toLowerAscii.split({',', ' '}):
    case w
    of "vulkan", "vk": result.add gaVulkan
    of "metal": result.add gaMetal
    of "gl", "opengl", "gles", "webgl", "angle": result.add gaGl
    of "d3d12", "directx", "direct3d": result.add gaD3D12
    of "d3d11": result.add gaD3D11
    of "webgpu": result.add gaWebGpu
    else: discard

proc builtOrder(): seq[GpuApi] =
  ## (the order a compile flag asks for, else the system's)
  when defined(useOpenGl): @[gaGl]
  elif defined(useVulkan): @[gaVulkan, gaGl]
  elif defined(useMetal): @[gaMetal, gaGl]
  elif defined(useD3D12): @[gaD3D12, gaD3D11, gaGl]
  elif defined(useD3D11): @[gaD3D11, gaGl]
  else: gpuApiOrder()

proc gpuApisTried*(): seq[GpuApi] =
  ## (0.99.5) The GPU's APIs tried as frames start, in order -- `setGpuApis`', else $RETRO_GPU_API's
  ## (vulkan, metal, gl...), else the one a compile flag asks for first (-d:useVulkan,
  ## -d:useMetal, -d:useOpenGl), then the system's: the newest first, OpenGL last. Only those
  ## compiled in.
  let asked = apisAsked()
  let order = if gpuApisWanted.len > 0: gpuApisWanted
              elif asked.len > 0: asked
              else: builtOrder()
  for a in order:
    if gpuBackendMakers[a] != nil and a notin result: result.add a
  if gaGl notin result and gpuBackendMakers[gaGl] != nil and gpuApisWanted.len == 0 and
     getEnv("RETRO_GPU_API").len == 0:
    result.add gaGl

proc setGpuApis*(apis: openArray[GpuApi]) =
  ## (0.99.5) The GPU's APIs to try, in order, the next time frames start on the GPU -- as
  ## $RETRO_GPU_API does (`gpuApisTried`); empty: the system's again. Takes effect at the next
  ## frame.
  gpuApisWanted = @apis
  if gpuOn: stopGpu()
  gpuTried = false
  gpuWhyNot = ""

proc gpuApi*(): GpuApi =
  ## (0.99.5) The GPU's API frames are drawn with now (`drawnWithGpu`).
  be.api

proc endGpu*() =
  ## (0.99.62, the kit calls it as an app ends) Vulkan's pictures for an X11 window let go of before the window: a software
  ## Vulkan puts them there from a thread of its own, and one still on its way when the window was gone ended the program
  ## with an X error and code 1 (an app closed in its first moments: 3 times of 25).
  if gpuOn and gpuApi() == gaVulkan and windowRelays.nativeWindow != nil and windowRelays.nativeWindow().kind == "x11": stopGpu()

const SlowStarts = 24
  ## (0.99.60: how many starts of the app the processor draws, once it was found faster than the card here; then the
  ## card is tried again: a new driver, another card, may be there)

proc writeGuard() =
  ## (the guard as it is now: the API being started, each API's starts that stopped the app)
  if gpuGuardPath.len == 0: return
  var t = ""
  if guardStarting >= 0: t.add "starting " & $GpuApi(guardStarting) & "\n"
  for a in GpuApi:
    if guardFails[a] > 0: t.add "failed " & $a & " " & $guardFails[a] & "\n"
  if slowStarts > 0: t.add "slower " & $slowStarts & "\n"
  try:
    if t.len == 0: removeFile(gpuGuardPath)
    else:
      createDir(parentDir(gpuGuardPath))
      writeFile(gpuGuardPath, t)
  except CatchableError: discard

proc readGuard() =
  ## (the guard the last run left: the API it was starting -- it stopped the app there -- counted)
  for a in GpuApi: guardFails[a] = 0
  guardStarting = -1
  slowStarts = 0
  if gpuGuardPath.len == 0 or not fileExists(gpuGuardPath): return
  let text = try: readFile(gpuGuardPath) except CatchableError: ""
  var dying = -1
  for line in text.splitLines:
    # (0.99.33: an API's name may have a space -- "Direct3D 12" --: what follows "starting", or
    # what lies between "failed" and the count, read whole; #15: a stuck Direct3D was tried again
    # at every start, its count never read)
    let l = line.strip
    var name, count = ""
    if l.startsWith("slower "): slowStarts = (try: clamp(parseInt(l[7 .. ^1].strip), 0, SlowStarts) except ValueError: 0)
    if l.startsWith("starting "): name = l["starting ".len .. ^1].strip
    elif l.startsWith("failed "):
      let sp = l.rfind(' ')
      if sp > "failed".len:
        name = l["failed ".len ..< sp].strip
        count = l[sp + 1 .. ^1]
    for a in GpuApi:
      if name.len > 0 and name == $a:
        if count.len == 0: dying = ord(a)
        else: guardFails[a] = (try: parseInt(count) except ValueError: 0)
  # (a guard of before 0.99.7 -- "starting the GPU" --: the first API counted)
  if dying < 0 and text.startsWith("starting the GPU"):
    let order = gpuApisTried()
    if order.len > 0: dying = ord(order[0])
  if dying >= 0: inc guardFails[GpuApi(dying)]
  writeGuard()

proc guardDone() =
  ## (the API being started drew its first frames: its count back to 0)
  if guardStarting >= 0:
    guardFails[GpuApi(guardStarting)] = 0
    guardStarting = -1
    writeGuard()

import std/exitprocs
addExitProc(proc () =
  # (the app ends as it should with the GPU drawing: it held. By `quit` on the way: the frame loop's
  # end calls `guardAway` itself, and after the program's own end its strings are gone, 0.99.47)
  if not guardGone and gpuOn and gpuFramesOk >= 1: guardDone())

proc guardOff() =
  ## (the API being started did not start -- it said so, it did not stop the app: not counted)
  if guardStarting >= 0:
    guardStarting = -1
    writeGuard()

proc startWith(): bool

var gpuPassedOver = ""
  ## (0.99.5) The APIs tried before the one that draws, each with why it does not.

var
  earlyApi = -1                       # (0.99.26: the API whose device an early thread makes)
  guardReadEarly = false              # (... and the guard read then: not again, it says "starting")

proc startGpuEarly() {.nimcall.} =
  ## (0.99.26) As the app starts: the first API's device made on a thread of its own, where the
  ## frames will be drawn with it -- the guard written first, so a start that stops the app there is
  ## counted as one of that API's. RETRO_GPU_EARLY=0: not.
  if gpuWanted == gmCpu or gpuTried or earlyApi >= 0 or getEnv("RETRO_GPU_EARLY") == "0": return
  if getEnv("RETRO_GPU").toLowerAscii in ["0", "cpu"]: return
  if gpuRelays.startGpu == nil and gpuRendererRelays == nil: return
  let tried = gpuApisTried()
  if tried.len == 0 or gpuEarly[tried[0]].start == nil: return
  let api = tried[0]
  let forced = getEnv("RETRO_GPU").toLowerAscii in ["1", "gpu"]
  if gpuWanted == gmAuto and not forced and not hasGpuDevice(): return
  readGuard()
  guardReadEarly = true
  if slowStarts > 0 and gpuWanted == gmAuto and not forced: return
  if guardFails[api] >= gpuStartTries and not forced: return
  guardStarting = ord(api)
  writeGuard()
  earlyApi = ord(api)
  gpuEarly[api].start()

when not tinyNoGpu: gpuStartEarly = startGpuEarly

var earlyGuardOff = false

proc gpuEarlyTick*() =
  ## (0.99.26) Each frame, on the app's thread: the early thread ended without stopping the app --
  ## the guard's "starting" taken off (a start the system ends meanwhile is not the API's fault);
  ## the frames' start on the GPU writes it again.
  if earlyApi < 0 or earlyGuardOff: return
  let f = gpuEarly[GpuApi(earlyApi)].finished
  if f != nil and f():
    earlyGuardOff = true
    if guardStarting == earlyApi: guardOff()

proc startGpu(): bool =
  ## The GPU tried (once): each API of `gpuApisTried` in turn -- the newest first -- until one
  ## starts and draws its first frame right; OpenGL with the renderer's own relays first when it
  ## has them (Vulkan's OpenGL ES, ANGLE), else the driver's. None: the CPU, nothing shown.
  gpuTried = true
  when tinyNoGpu: return false
  defer:
    # (0.99.26: the early thread waited for, done with)
    if earlyApi >= 0:
      if gpuEarly[GpuApi(earlyApi)].done != nil: gpuEarly[GpuApi(earlyApi)].done()
      earlyApi = -1
  if gpuWanted == gmCpu: return false
  gpuNoDevice = false
  if guardReadEarly: guardReadEarly = false
  else: readGuard()
  var why: seq[string]
  template started() =
    gpuPassedOver = why.join("; ")      # (what was tried first, and why it does not draw)
    return true
  let forcedNow = getEnv("RETRO_GPU").toLowerAscii in ["1", "gpu"]
  if slowStarts > 0 and gpuWanted == gmAuto and not forcedNow:
    dec slowStarts
    writeGuard()
    gpuWhyNot = "faster here than the graphics card when both were tried"
    gpuDebug("the processor " & gpuWhyNot & ": the card tried again in " & $slowStarts & " starts")
    return false
  var passed = 0
  let tried = gpuApisTried()
  for api in tried:
    if guardFails[api] >= gpuStartTries and not forcedNow:
      # (0.99.7: it stopped the app as it started, that many starts running: the next API)
      why.add $api & ": it stopped the app as it started (" & $guardFails[api] & " times)"
      gpuDebug($api & " passed over: it stopped the app " & $guardFails[api] & " times as it started")
      inc passed
      continue
    be = gpuBackendMakers[api]()
    if api == gaGl and gpuRendererRelays != nil:
      let driver = gpuRelays
      gpuRelays = gpuRendererRelays()
      if startWith(): started()
      if gpuWhyNot.len > 0: why.add $api & ": " & gpuWhyNot
      gpuRelays = driver
    if startWith(): started()
    if gpuWhyNot.len > 0: why.add $api & ": " & gpuWhyNot
    if gpuNoDevice: break
  gpuTried = true
  gpuCrashed = passed > 0 and passed == tried.len
  gpuWhyNot = why.join("; ")
  false

proc startWith(): bool =
  ## (the backend `be` started: the device, the programs, a first frame checked)
  gpuWhyNot = ""
  if gpuWanted == gmCpu: return false
  let forced = getEnv("RETRO_GPU").toLowerAscii in ["1", "gpu"]
  if gpuWanted == gmAuto and not forced and not hasGpuDevice():
    gpuNoDevice = true
    gpuDebug("no graphics device: drawing on the CPU (OpenGL not loaded)")
    return false
  guardStarting = ord(be.api)
  writeGuard()
  gpuFramesOk = 0
  gpuStartedAt = getMonoTime()
  var why = ""
  gpuPresentId = nil                                  # (0.99.26: the backend's own, if it times frames)
  gpuGlassNs = nil
  gpuFrontBuffer = nil                                # (0.99.29: ... and if it draws on the front buffer)
  let tStart = profBegin("GPU: started")              # (0.99.25: the backend's start, all of it)
  let started = be.start(why)
  profEnd("GPU: started", tStart)
  if not started:
    gpuDebug($be.api & ": " & why)
    gpuWhyNot = why
    guardOff()
    return false
  gpuCaps = be.info()
  gpuDebug($gpuCaps.api & " " & gpuCaps.version & ": " & gpuCaps.renderer & ", max texture " &
           $gpuCaps.maxTexture & ", shaders " & gpuCaps.shaders)
  if gpuCaps.software and gpuWanted == gmAuto and not forced:
    gpuDebug("a software renderer: drawing on the CPU")
    gpuWhyNot = gpuCaps.renderer & " is not a real GPU"
    be.stop()
    guardOff()
    return false
  gpuGen = -1
  # (0.99.23: rectangles as records where the backend draws instances -- $RETRO_INSTANCING=0 not;
  # a driver that draws them wrong, the self test again with corners)
  instRefused = getEnv("RETRO_INSTANCING") == "0"
  if getEnv("RETRO_GPU_STRIPS") == "0": gpuStrips = false
  if getEnv("RETRO_GPU_COVER") == "0": gpuCoverCut = false    # (0.99.36)
  if getEnv("RETRO_GPU_JOIN") == "0": gpuJoinBatches = false
  if getEnv("RETRO_GPU_PATHS") == "0": gpuPathCover = false
  var tested = fbW > 0 and fbH > 0 and drawsRight()
  if not tested and fbW > 0 and fbH > 0 and be.drawInst != nil and gpuCaps.instances and not instRefused:
    instRefused = true
    gpuDebug("instances drawn wrong: rectangles as corners")
    tested = drawsRight()
  if not tested:
    gpuDebug("the self test failed")
    gpuWhyNot = gpuCaps.renderer & " drew the start-up test wrong"
    freeGpuState()
    be.stop()
    gpuGen = -1
    guardOff()
    return false
  gpuOn = true
  gpuThreadId = getThreadId()
  true

proc setGpuMode*(m: GpuMode) =
  ## How frames are drawn: `gmAuto` (the default: with the GPU when it is
  ## a real one), `gmGpu` or `gmCpu`. Takes effect at the next frame.
  if m == gpuWanted: return
  gpuWanted = m
  if gpuOn and m == gmCpu: stopGpu()
  gpuTried = false
  gpuCrashed = false
  slowStarts = 0
  guardStarting = -1
  for a in GpuApi: guardFails[a] = 0
  writeGuard()
  shownHash = 0
  for t in shownTiles.mitems: t = 0

proc cpuInstead*(why: string; remember = false) =
  ## (0.99.60, `retroui/pacewatch`'s) The processor draws from the next frame on, the mode as it is; `why` in
  ## `gpuDescription`; `remember`: the next starts of the app too, `SlowStarts` of them.
  if gpuOn: stopGpu()
  gpuTried = true
  gpuWhyNot = why
  if remember:
    slowStarts = SlowStarts
    writeGuard()
  shownHash = 0
  for t in shownTiles.mitems: t = 0

proc gpuAgain*() =
  ## (... the card again, after `cpuInstead`)
  gpuTried = false
  gpuWhyNot = ""
  shownHash = 0
  for t in shownTiles.mitems: t = 0

proc gpuMode*(): GpuMode = gpuWanted
  ## How frames are to be drawn (see `setGpuMode`).

proc drawnWithGpu*(): bool = gpuOn
  ## Frames are being drawn with the GPU now.

proc gpuReadsEtc2*(): bool = gpuOn and gpuCaps.etc2
  ## (0.99.22) Whether the GPU drawing now takes ETC2 pictures as they are (bfEtc2, bfEtc2Alpha:
  ## `retroui/etc2`); false: they are unpacked for it.

proc gpuDrawsInstances*(): bool = gpuOn and be.drawInst != nil and gpuCaps.instances and not instRefused
  ## (0.99.23) Whether the GPU drawing now sends a rectangle as one record of 64 bytes, drawn as an
  ## instance (OpenGL ES 3, OpenGL 3.3, Vulkan; $RETRO_INSTANCING=0 not), not four corners of 40.

var
  gpuDescKept: string                # (0.99.37: `gpuDescription`'s text, and what it was made of)
  gpuDescOf: tuple[made, on, crashed, noDevice: bool; wanted: GpuMode; api: GpuApi]
  gpuDescStrs: array[4, string]      # (the renderer, its version, the APIs passed over, why not)

proc gpuDescMake(): string =
  if gpuOn: "GPU: " & gpuCaps.renderer & " (" & $gpuCaps.api &
              (if gpuCaps.api != gaGl and gpuCaps.version.len > 0: " " & gpuCaps.version else: "") & ")" &
              (if gpuPassedOver.len > 0: "; " & gpuPassedOver else: "")
  elif gpuCrashed: "CPU (each GPU API stopped the app as it started: " & gpuWhyNot & ")"
  elif gpuNoDevice: "CPU (no graphics device)"
  elif gpuWhyNot.len > 0 and gpuWanted != gmCpu: "CPU (" & gpuWhyNot & ")"
  elif gpuWanted == gmCpu: "CPU"
  elif gpuRelays.startGpu == nil and gpuApisTried() == @[gaGl]: "CPU (no GPU drawing on this platform)"
  else: "CPU"

proc gpuDescription*(): lent string =
  ## What draws the frames, for a settings page: the GPU's name and its API (0.99.5) -- and the
  ## APIs tried before it, each with why it does not draw ("GPU: Mali-G78 (OpenGL); Vulkan: ...")
  ## --, or why it is the CPU. (0.99.37) Made again only when what it says changed: a page that
  ## shows it each frame makes nothing (Dial's World page made two strings a frame at rest).
  let k: typeof(gpuDescOf) = (true, gpuOn, gpuCrashed, gpuNoDevice, gpuWanted, gpuCaps.api)
  if k != gpuDescOf or gpuCaps.renderer != gpuDescStrs[0] or gpuCaps.version != gpuDescStrs[1] or
     gpuPassedOver != gpuDescStrs[2] or gpuWhyNot != gpuDescStrs[3]:
    gpuDescOf = k
    gpuDescStrs = [gpuCaps.renderer, gpuCaps.version, gpuPassedOver, gpuWhyNot]
    gpuDescKept = gpuDescMake()
  gpuDescKept

proc gpuSnapshot*(alpha = false): seq[uint32] =
  ## The frame last drawn with the GPU, read back (0x00RRGGBB, top row
  ## first): for tests. Empty when the GPU is not drawing. `alpha` (0.99.3):
  ## 0xAARRGGBB, a see-through frame's alpha too.
  if not gpuOn or fbW <= 0 or fbH <= 0: return
  # (0.99.3: from the kept frame when it holds the one shown -- the screen's buffer, swapped, may
  # hold an older one)
  let fromKept = keptValid and keptTex != Tex(0) and keptW == fbW and keptH == fbH
  if fromKept: be.target(keptTex, true)
  be.readBack(rect(0, 0, fbW, fbH), result)
  if fromKept: be.target(Tex(0), true)
  if not alpha:
    for p in result.mitems: p = p and 0xFFFFFF'u32

proc gpuPicture(): seq[uint32] =
  ## (0.99.3, `framePicture` while the GPU draws: the frame last shown, from where it is kept --
  ## the kept frame, the screen's buffer that keeps the last one --, else drawn again whole into
  ## the kept frame, between frames; the screen's buffer, swapped, may hold another by now)
  if not gpuOn or fbW <= 0 or fbH <= 0: return
  picturesTaken = true
  let age = be.bufferAge()
  if keptValid or age == 1 or drawCount != presentedDraw: return gpuSnapshot()
  if not beginGpuFrame(): return gpuSnapshot()
  if not keepTried: tryKeep()
  if not keepFrame(): return gpuSnapshot()
  be.target(keptTex, true)
  drawFrameParts([], true)
  keptValid = true
  result = gpuSnapshot()
  be.target(Tex(0), true)

proc gpuHasImage*(key: uint64): bool =
  ## The GPU has picture `key` (sent with `gpuImage`, not given back since).
  gpuOn and texCache.getOrDefault(cast[pointer](key)).tiles.len > 0

# ---- filters on the GPU -----------------------------------------------------------------------------------
#
# A picture's filter worked out by the GPU when frames are drawn with it:
# the picture sent as a texture, drawn through a shader into another, read
# back. The Gaussian blur (two passes, its colors weighed by alpha), a
# table of colors (every change of each pixel by itself: Levels, Curves,
# Hue/Saturation... read between the table's colors) and a picture moved by
# a mesh of moves (Liquify's preview). Where there is no GPU, or the picture
# is too big for its textures: nil, the CPU does it.

var
  glFilterProgs: array[3, GLuint]   ## (OpenGL's own: the blur, the colour table, the mesh's moves)
  glFilterFailed: array[3, bool]
  fxVbo: GLuint

proc gpuFiltersReady*(): bool =
  ## Filters can be worked out on the GPU now (frames drawn with it by OpenGL, on this thread, the
  ## driver able to draw into a texture). (0.99.5: Vulkan's and Metal's frames: the CPU works them
  ## out.)
  {.cast(gcsafe).}:
    gpuOn and be.api == gaGl and gl.ok and gl.genFramebuffers != nil and gl.bindFramebuffer != nil and
      gl.framebufferTexture2D != nil and gl.checkFramebufferStatus != nil and gl.uniform1fv != nil and
      gl.uniform1f != nil and getThreadId() == gpuThreadId

proc fxProgram(k: int): GLuint =
  ## (a filter's program: 0 the blur, 1 the colour table, 2 the mesh's moves -- whose coordinates
  ## want 32-bit floats: without them, the CPU)
  if glFilterProgs[k] != 0 or glFilterFailed[k]: return glFilterProgs[k]
  let p = glLink(fxVertGl, [blurFragGl, lutFragGl, warpFragGl][k], needHigh = k >= 2)
  if p == 0: glFilterFailed[k] = true
  glFilterProgs[k] = p
  p

proc maxTexture(): int =
  var v: GLint
  gl.getIntegerv(GL_MAX_TEXTURE_SIZE, addr v)
  int(v)

template withFx(w, h: int; body: untyped) =
  ## (OpenGL's state kept, a quad over `w` x `h`, put back after `body`)
  var oldFb: GLint
  gl.getIntegerv(GL_FRAMEBUFFER_BINDING, addr oldFb)
  if fxVbo == 0:
    gl.genBuffers(1, addr fxVbo)
  var quadV = [-1'f32, -1, 1, -1, -1, 1, -1, 1, 1, -1, 1, 1]
  gl.bindBuffer(GL_ARRAY_BUFFER, fxVbo)
  gl.bufferData(GL_ARRAY_BUFFER, sizeof(quadV), addr quadV[0], GL_STREAM_DRAW)
  for i in 1'u32 .. 3'u32: gl.disableVertexAttribArray(i)
  gl.vertexAttribPointer(0, 2, GL_FLOAT, 0, 8, nil)
  gl.enableVertexAttribArray(0)
  gl.disable(GL_BLEND)
  gl.disable(GL_SCISSOR_TEST)
  gl.colorMask(1, 1, 1, 1)               # (the frame keeps its alpha; a filter writes it)
  gl.viewport(0, 0, GLsizei(w), GLsizei(h))
  try:
    body
  finally:
    gl.bindFramebuffer(GL_FRAMEBUFFER, GLuint(oldFb))
    gl.useProgram(glProg)
    gl.enable(GL_BLEND)
    glBlendOver()
    glMaskNow = 0
    glColorNow = 0
    gl.activeTexture(GL_TEXTURE0)
    glSetTarget(glTargetTex, glTargetFrame)

proc fxTarget(tex: GLuint): GLuint =
  gl.genFramebuffers(1, addr result)
  gl.bindFramebuffer(GL_FRAMEBUFFER, result)
  gl.framebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, tex, 0)
  if gl.checkFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE:
    gl.deleteFramebuffers(1, addr result)
    result = 0

proc glassReady(): bool =
  ## (frosted glass made and drawn by shaders: the backend can copy the frame into a texture and
  ## draw into one, its passes made)
  if not gpuOn or getThreadId() != gpuThreadId or not gpuCaps.copies: return false
  # (0.99.37: each asked -- one not made yet is made with the others, not a frame after them)
  let down = be.canPass(fxDown)
  let box = be.canPass(fxBox)
  let glass = be.canPass(fxGlass)
  down and box and glass

proc gpuMoveRows(ad: Rect; d: int): bool {.nimcall.} =
  ## (`scrollMover` on the GPU, 0.99.3: the rows of `ad` -- device pixels -- moved `d` up, down
  ## when < 0, in the target now: copied into a texture, drawn back where they go)
  let h = ad.h - abs(d)
  if h <= 0 or ad.w <= 0 or ad.w > maxTex or h > maxTex or not gpuCaps.copies or not be.canPass(fxCopy):
    return false
  let fromY = if d > 0: ad.y + d else: ad.y
  let toY = if d > 0: ad.y else: ad.y - d
  # (0.99.7: one texture kept for it, as big as the largest asked for -- a texture made and let go
  # of at each move cost one frame 69 ms on a Maleoon tablet's Vulkan; the rows copied to its
  # corner, read from there)
  if moveTex == Tex(0) or ad.w > moveW or h > moveH:
    if moveTex != Tex(0): be.freeTexture(moveTex)
    moveW = min(maxTex, max(moveW, (ad.w + 63) and not 63))
    moveH = min(maxTex, max(moveH, (h + 63) and not 63))
    moveTex = newTex(moveW, moveH, tkColor, nil)
    if profOn: profCount("GPU move texture made", 1)
    if moveTex == Tex(0):
      moveW = 0
      moveH = 0
      return false
  if be.copyOut(rect(ad.x, fromY, ad.w, h), moveTex):
    let to = rect(ad.x, toY, ad.w, h)
    be.clip(to)
    # (its numbers as the fragment's rows count, from the bottom: every API's; the texture's
    # size, the rows in its corner)
    result = be.fx(fxCopy, moveTex, Tex(0), to, [float32(ad.x), float32(fbH - toY - h), float32(moveW),
                   float32(moveH)], blCopy)
    be.clip(Rect())

proc glassMake(c: Cmd; src: Rect; k: var BlurKept): bool =
  ## (the blur under frosted glass made on the GPU as `shrinkBlur` makes it on the CPU: the frame
  ## under it copied into a texture, made `f` times smaller, three box passes each way -- into
  ## `k.tex`, nothing read back; false when it cannot be)
  let rd = blurReach(c)
  let f = clamp(rd div 4, 1, 16)
  # (0.99.16: what it reads in steps of 16 pixels each way -- more round it, never less --: a blur
  # whose reach changes each frame (a digit coming in out of a blur) asked for textures of a new
  # size each frame, so none of the spare ones fitted and each frame made its own: "GPU blur
  # textures made 5" and 8.9 ms of drawing in a frame on a Maleoon)
  var src = src
  let (gw, gh) = (min(fbW, (src.w + 15) and not 15), min(fbH, (src.h + 15) and not 15))
  src = rect(max(0, min(src.x, fbW - gw)), max(0, min(src.y, fbH - gh)), gw, gh)
  let sw = max(1, (src.w + f - 1) div f)
  let sh = max(1, (src.h + f - 1) div f)
  let hs = max(1, (rd - f + (3 * f) div 2) div (3 * f))
  if hs > 64 or src.w > maxTex or src.h > maxTex: return false
  let texA = fxTexture(src.w, src.h, tkColor)
  let texB = fxTexture(sw, sh, tkTarget)
  let texC = fxTexture(sw, sh, tkTarget)
  let al = float32(ord(transparentFrame))
  if texA != Tex(0) and texB != Tex(0) and texC != Tex(0) and be.copyOut(src, texA):
    result = be.fx(fxDown, texA, texB, Rect(), [float32(src.w), float32(src.h), float32(f), float32(sh), al],
                   blCopy)
    for pass in 0 ..< 3:
      if not result: break
      result = be.fx(fxBox, texB, texC, Rect(), [float32(sw), float32(sh), 1, 0, float32(hs), al], blCopy) and
               be.fx(fxBox, texC, texB, Rect(), [float32(sw), float32(sh), 0, 1, float32(hs), al], blCopy)
  fxGiveBack(texA, src.w, src.h, tkColor)
  fxGiveBack(texC, sw, sh, tkTarget)
  if result:
    k.tex = uint32(texB)
    k.f = f
    k.sw = sw
    k.sh = sh
    k.src = src
  else: fxGiveBack(texB, sw, sh, tkTarget)

proc weighedPass(f: FxPass; src: Tex; area: Rect; params: var seq[float32]) =
  ## (frosted glass's or a mask's end's quad drawn over what is there by the weight its shader
  ## gives each pixel -- the last of its numbers says which pass; on a see-through frame, 0.99.3,
  ## in two passes -- what is there kept 1 - the weight, its alpha too, then what the shader draws
  ## added by the weight -- as the CPU's `mixPx` mixes all four: blending by alpha alone would
  ## make the frame's alpha whole there)
  if transparentFrame:
    params[^1] = 1
    discard be.fx(f, src, Tex(0), area, params, blKeepOut)
    params[^1] = 2
    discard be.fx(f, src, Tex(0), area, params, blAdd)
  else:
    params[^1] = 0
    discard be.fx(f, src, Tex(0), area, params, blOver)

proc glassDraw(c: Cmd; k: var BlurKept; d, dr: Rect; rad: float32) =
  ## (a frosted glass's blur drawn at device rectangle `d` -- of `dr`, its corners rounded `rad`
  ## -- by a shader as `cpuBarrier` draws it: each pixel between the four small ones round it,
  ## the tint over it, the corners' edges smooth)
  if k.tex == 0:
    if k.px.len == 0: return
    texPx.setLen(k.px.len)
    # (a see-through frame's alpha kept: blurred with its colors)
    let al = if transparentFrame: 0'u32 else: 0xFF000000'u32
    for i in 0 ..< k.px.len: texPx[i] = k.px[i] or al
    k.tex = uint32(newTex(k.sw, k.sh, tkColor, addr texPx[0]))
    if k.tex == 0: return
  # (its numbers in its shader's order: uSrc, uTint, uRect, uSmall, uRad, uKit, uPass)
  template ps: untyped = passPs
  ps.setLen(0)
  ps.add [float32(k.src.x), float32(k.src.y), float32(k.f), float32(fbH),
             float32((c.color shr 16) and 255), float32((c.color shr 8) and 255), float32(c.color and 255),
             float32(c.color shr 24),
             float32(dr.x), float32(dr.y), float32(dr.w), float32(dr.h),
             float32(k.sw), float32(k.sh),
             (if rad >= 0.5: rad else: 0'f32), float32(ord((c.flags and BlurSquircle) != 0)),
             float32(ord(k.px.len > 0)), 0'f32]
  be.clip(partScissor)
  weighedPass(fxGlass, Tex(k.tex), d, ps)

proc glassLens(k: var BlurKept; dr: Rect; rad: float32; band: int; disp = 0'f32): bool =
  ## (0.99.3, `lensWarp` by the GPU: the small blur `glassMake` made bent at the rim of a lens
  ## `band` device pixels deep, into a texture of its own; true with no lens. 0.99.37: `disp`, its
  ## dispersion -- uSrc.w)
  if band <= 0 or k.sw < 2 or k.sh < 2 or dr.w <= 0 or dr.h <= 0: return true
  if not be.canPass(fxLens) or k.tex == 0: return false
  let rr = min(rad, min(float32(dr.w), float32(dr.h)) / 2)
  let bandF = min(float32(band), min(float32(dr.w), float32(dr.h)) / 2)
  let outTex = fxTexture(k.sw, k.sh, tkTarget)
  if outTex == Tex(0): return false
  # (uSrc, uLens, uSmall, uBand)
  result = be.fx(fxLens, Tex(k.tex), outTex, Rect(),
                 [float32(k.src.x), float32(k.src.y), float32(k.f), disp,
                  float32(dr.x) + float32(dr.w) / 2, float32(dr.y) + float32(dr.h) / 2,
                  float32(dr.w) / 2 - rr, float32(dr.h) / 2 - rr,
                  float32(k.sw), float32(k.sh), rr, bandF], blCopy)
  if result:
    fxGiveBack(Tex(k.tex), k.sw, k.sh, tkTarget)
    k.tex = uint32(outTex)
  else: fxGiveBack(outTex, k.sw, k.sh, tkTarget)

glassOnGpu = proc (): int {.nimcall.} =
  if not gpuOn: 0 elif glassReady(): 1 else: 2

proc maskCutDraw(r: Rect; t: Tex; dr: Rect; rad: float32; keep = 1'f32; squircle = false) =
  ## (0.99.3: a mask's corner `r` -- device pixels -- put back from `t`, what was under it as the
  ## mask began, where `dr` rounded `rad` does not cover it: `cut.frag`; `keep` < 1, a fade,
  ## 0.99.9: that much of what was drawn kept inside, the rest put back; `squircle`, 0.99.10: its
  ## corners a squircle's -- the radius given below 0)
  # (uPart -- its rows from the bottom --, uRect, uRadH, uKeep, uPass)
  template ps: untyped = passPs
  ps.setLen(0)
  ps.add [float32(r.x), float32(fbH - r.y - r.h), float32(r.w), float32(r.h),
             float32(dr.x), float32(dr.y), float32(dr.w), float32(dr.h),
             (if squircle: -rad else: rad), float32(fbH), keep, 0'f32]
  be.clip(partScissor)
  weighedPass(fxCut, t, r, ps)

proc gpuSeparable(px: openArray[uint32]; w, h: int; wts: array[64, GLf32]; r: int): seq[uint32] =
  ## (a blur by a kernel the same both ways and on both sides -- `wts[0]` the middle, `wts[i]`
  ## `i` away, `r` a side -- across then down, its colors weighed by their alpha; empty when
  ## the GPU cannot)
  result = @[]         # (a value at once: see tools/writecheck.py)
  {.cast(gcsafe).}:
    if not gpuFiltersReady() or w <= 0 or h <= 0 or px.len != w * h or r < 0 or r > 63: return
    if w > maxTexture() or h > maxTexture(): return
    let p = fxProgram(0)
    if p == 0: return
    var wts = wts
    var texIn = newTexture(w, h, GL_RGBA, GL_NEAREST, unsafeAddr px[0])
    var texMid = newTexture(w, h, GL_RGBA, GL_NEAREST)
    var texOut = newTexture(w, h, GL_RGBA, GL_NEAREST)
    var fb1, fb2: GLuint
    withFx(w, h):
      fb1 = fxTarget(texMid)
      fb2 = fxTarget(texOut)
      if fb1 != 0 and fb2 != 0:
        gl.useProgram(p)
        gl.uniform1i(gl.getUniformLocation(p, "uTex"), 0)
        gl.uniform2f(gl.getUniformLocation(p, "uSize"), GLf32(w), GLf32(h))
        gl.uniform1fv(gl.getUniformLocation(p, "uW"), 64, addr wts[0])
        gl.uniform1f(gl.getUniformLocation(p, "uR"), GLf32(r))
        gl.activeTexture(GL_TEXTURE0)
        # across, into the middle texture (multiplied by alpha)
        gl.bindFramebuffer(GL_FRAMEBUFFER, fb1)
        gl.bindTexture(GL_TEXTURE_2D, texIn)
        gl.uniform2f(gl.getUniformLocation(p, "uDir"), 1, 0)
        gl.uniform1f(gl.getUniformLocation(p, "uPass"), 0)
        gl.drawArrays(GL_TRIANGLES, 0, 6)
        # down, into the last (divided again)
        gl.bindFramebuffer(GL_FRAMEBUFFER, fb2)
        gl.bindTexture(GL_TEXTURE_2D, texMid)
        gl.uniform2f(gl.getUniformLocation(p, "uDir"), 0, 1)
        gl.uniform1f(gl.getUniformLocation(p, "uPass"), 1)
        gl.drawArrays(GL_TRIANGLES, 0, 6)
        result = newSeq[uint32](w * h)
        gl.pixelStorei(GL_PACK_ALIGNMENT, 4)
        gl.readPixels(0, 0, GLsizei(w), GLsizei(h), GL_RGBA, GL_UNSIGNED_BYTE, addr result[0])
        let err = gl.getError()
        gpuDebug("blur " & $w & "x" & $h & " r" & $r & ": error " & $err & ", first " & $result[0] &
                 ", middle " & $result[(h div 2) * w + w div 2] & " from " & $px[(h div 2) * w + w div 2])
        if err != GL_NO_ERROR: result = @[]
      else: gpuDebug("blur: no framebuffer")
    for f in [fb1, fb2]:
      if f != 0:
        var ff = f
        gl.deleteFramebuffers(1, addr ff)
    for t in [texIn, texMid, texOut]:
      var tt = t
      gl.deleteTextures(1, addr tt)

proc gpuBlur*(px: openArray[uint32]; w, h: int; radius: float): seq[uint32] =
  ## A Gaussian blur of `radius` pixels worked out by the GPU (its colors
  ## weighed by their alpha); empty when it cannot be (no GPU, too big, a
  ## radius past 40 pixels): the CPU does it then.
  result = @[]
  if radius <= 0.05 or radius > 40: return
  # the kernel: as the CPU's (sigma = radius / 2), at most 63 a side
  let sigma = max(0.1, radius / 2)
  let r = min(63, int(ceil(sigma * 3)))
  var wts: array[64, GLf32]
  var tot = 0.0
  for i in 0 .. r:
    let v = exp(-(i * i).float / (2 * sigma * sigma))
    wts[i] = GLf32(v)
    tot += (if i == 0: v else: 2 * v)
  for i in 0 .. r: wts[i] = GLf32(wts[i].float / tot)
  result = gpuSeparable(px, w, h, wts, r)

proc gpuBoxBlur*(px: openArray[uint32]; w, h, r: int): seq[uint32] =
  ## A box blur (each pixel the mean of the 2 `r` + 1 a side round it, its colors weighed by
  ## their alpha) on the GPU; empty when it cannot be (no GPU, too big, `r` past 63).
  result = @[]
  if r < 1 or r > 63: return
  var wts: array[64, GLf32]
  for i in 0 .. r: wts[i] = GLf32(1 / float(2 * r + 1))
  result = gpuSeparable(px, w, h, wts, r)

proc gpuColorTable*(px: openArray[uint32]; w, h: int; lut: openArray[uint32]; n: int): seq[uint32] =
  ## Each pixel through a table of `n` x `n` x `n` colors (0xRRGGBB, red
  ## slowest), read between them, on the GPU (the alpha kept); empty when it
  ## cannot be.
  result = @[]         # (a value at once: see tools/writecheck.py)
  {.cast(gcsafe).}:
    if not gpuFiltersReady() or w <= 0 or h <= 0 or px.len != w * h or lut.len != n * n * n or n < 2: return
    if w > maxTexture() or h > maxTexture() or n * n > maxTexture(): return
    let p = fxProgram(1)
    if p == 0: return
    var lutPx = newSeq[uint32](lut.len)
    for i, c in lut: lutPx[i] = c or 0xFF000000'u32
    var texIn = newTexture(w, h, GL_RGBA, GL_NEAREST, unsafeAddr px[0])
    var texLut = newTexture(n * n, n, GL_RGBA, GL_NEAREST, addr lutPx[0])
    var texOut = newTexture(w, h, GL_RGBA, GL_NEAREST)
    var fb: GLuint
    withFx(w, h):
      fb = fxTarget(texOut)
      if fb != 0:
        gl.useProgram(p)
        gl.uniform1i(gl.getUniformLocation(p, "uTex"), 0)
        gl.uniform1i(gl.getUniformLocation(p, "uLut"), 1)
        gl.uniform2f(gl.getUniformLocation(p, "uSize"), GLf32(w), GLf32(h))
        gl.uniform1f(gl.getUniformLocation(p, "uN"), GLf32(n))
        gl.activeTexture(GL_TEXTURE0 + 1)
        gl.bindTexture(GL_TEXTURE_2D, texLut)
        gl.activeTexture(GL_TEXTURE0)
        gl.bindTexture(GL_TEXTURE_2D, texIn)
        gl.bindFramebuffer(GL_FRAMEBUFFER, fb)
        gl.drawArrays(GL_TRIANGLES, 0, 6)
        result = newSeq[uint32](w * h)
        gl.pixelStorei(GL_PACK_ALIGNMENT, 4)
        gl.readPixels(0, 0, GLsizei(w), GLsizei(h), GL_RGBA, GL_UNSIGNED_BYTE, addr result[0])
        if gl.getError() != GL_NO_ERROR: result = @[]
    if fb != 0: gl.deleteFramebuffers(1, addr fb)
    for t in [texIn, texLut, texOut]:
      var tt = t
      gl.deleteTextures(1, addr tt)

proc gpuWarpMesh*(px: openArray[uint32]; w, h: int; dx, dy: openArray[float32]; meshW, meshH: int;
                  step: float; ox = 0.0; oy = 0.0; scale = 1.0; extend = true): seq[uint32] =
  ## `px` (`w` x `h`: a picture, or a part of it from `ox`, `oy`, or a smaller copy, `scale`
  ## picture pixels a pixel) moved by a mesh of moves -- at each of its `meshW` x `meshH`
  ## points, `step` picture pixels apart, where the picture shown there comes from -- read
  ## between its points and between pixels (its colors weighed by their alpha), on the GPU:
  ## Liquify's preview as it is brushed: within a level of the CPU's `liquifyImg` (its rounding
  ## the GPU's); empty when it cannot be.
  result = @[]         # (a value at once: see tools/writecheck.py)
  {.cast(gcsafe).}:
    if not gpuFiltersReady() or w <= 0 or h <= 0 or px.len != w * h or meshW < 2 or meshH < 2 or
       dx.len != meshW * meshH or dy.len != meshW * meshH: return
    if w > maxTexture() or h > maxTexture() or meshW > maxTexture() or meshH > maxTexture(): return
    let p = fxProgram(2)
    if p == 0: return
    # (the moves 24 bits each, as far either way as the farthest one: a texture across, one down)
    var most = 1.0'f32
    for v in dx: most = max(most, abs(v))
    for v in dy: most = max(most, abs(v))
    var mx = newSeq[uint32](meshW * meshH)
    var my = newSeq[uint32](meshW * meshH)
    proc bytes(v: float32): uint32 =
      let q = uint32(clamp(int(round((v.float / most.float + 1) / 2 * 16777215)), 0, 16777215))
      # (bytes r g b: high, middle, low)
      (q shr 16) or (((q shr 8) and 255) shl 8) or ((q and 255) shl 16) or 0xFF000000'u32
    for i in 0 ..< mx.len:
      mx[i] = bytes(dx[i])
      my[i] = bytes(dy[i])
    var texIn = newTexture(w, h, GL_RGBA, GL_NEAREST, unsafeAddr px[0])
    var texMesh = newTexture(meshW, meshH, GL_RGBA, GL_NEAREST, addr mx[0])
    var texMeshY = newTexture(meshW, meshH, GL_RGBA, GL_NEAREST, addr my[0])
    var texOut = newTexture(w, h, GL_RGBA, GL_NEAREST)
    var fb: GLuint
    withFx(w, h):
      fb = fxTarget(texOut)
      if fb != 0:
        gl.useProgram(p)
        gl.uniform1i(gl.getUniformLocation(p, "uTex"), 0)
        gl.uniform1i(gl.getUniformLocation(p, "uMeshX"), 1)
        gl.uniform1i(gl.getUniformLocation(p, "uMeshY"), 2)
        gl.uniform2f(gl.getUniformLocation(p, "uSize"), GLf32(w), GLf32(h))
        gl.uniform2f(gl.getUniformLocation(p, "uMeshSize"), GLf32(meshW), GLf32(meshH))
        gl.uniform1f(gl.getUniformLocation(p, "uStep"), GLf32(step))
        gl.uniform2f(gl.getUniformLocation(p, "uOrigin"), GLf32(ox), GLf32(oy))
        gl.uniform1f(gl.getUniformLocation(p, "uScale"), GLf32(scale))
        gl.uniform1f(gl.getUniformLocation(p, "uMax"), GLf32(most))
        gl.uniform1f(gl.getUniformLocation(p, "uFull"), GLf32(if extend: 1 else: 0))
        gl.activeTexture(GL_TEXTURE0 + 2)
        gl.bindTexture(GL_TEXTURE_2D, texMeshY)
        gl.activeTexture(GL_TEXTURE0 + 1)
        gl.bindTexture(GL_TEXTURE_2D, texMesh)
        gl.activeTexture(GL_TEXTURE0)
        gl.bindTexture(GL_TEXTURE_2D, texIn)
        gl.bindFramebuffer(GL_FRAMEBUFFER, fb)
        gl.drawArrays(GL_TRIANGLES, 0, 6)
        result = newSeq[uint32](w * h)
        gl.pixelStorei(GL_PACK_ALIGNMENT, 4)
        gl.readPixels(0, 0, GLsizei(w), GLsizei(h), GL_RGBA, GL_UNSIGNED_BYTE, addr result[0])
        if gl.getError() != GL_NO_ERROR: result = @[]
    if fb != 0: gl.deleteFramebuffers(1, addr fb)
    for t in [texIn, texMesh, texMeshY, texOut]:
      var tt = t
      gl.deleteTextures(1, addr tt)

# ---- other work on the GPU, off the screen (retroui/photogpu: layers mixed there) ----------------------------
#
# Code of its own that draws into textures: the functions, a program made
# as the filters' are, the state frames are drawn with put aside and put
# back. Only while `gpuFiltersReady` (on the GPU's thread).

# ---- ink: dabs stamped on the GPU ----------------------------------------------------------------------------

var
  inkProg: GLuint
  inkFailed: bool
  inkVbo: GLuint

proc dropFilterState() =
  ## (0.99.2: the filters' and the ink's programs forgotten with the context they were made in --
  ## a lost one, or another API's: they were kept, and drew nothing on the new)
  for p in glFilterProgs.mitems: p = 0
  for f in glFilterFailed.mitems: f = false
  fxVbo = 0
  inkProg = 0
  inkFailed = false
  inkVbo = 0

proc inkProgram(): GLuint =
  if inkProg != 0 or inkFailed: return inkProg
  inkProg = glLink(inkVertGl, inkFragGl)
  if inkProg == 0: inkFailed = true
  inkProg

proc gpuStampDabs*(pre: openArray[uint32]; w, h: int; tip: openArray[uint8]; tw, th: int;
                   quads: openArray[float32]; color: uint32; erase = false): seq[uint32] =
  ## Dabs stamped on the GPU (`retroui/ink` makes `quads` and reads the result): `pre` -- a picture
  ## `w` x `h`, its colors multiplied by its alpha -- with each dab's quad drawn over it through the
  ## tip `tip` (`tw` x `th`, 0..255, read between its pixels), in `color` (straight ARGB) over what
  ## is there, or (`erase`) taking it away; `quads` 6 corners a dab, each x, y (pixels), u, v (the
  ## tip, 0..1) and its opacity (0..1). The picture after them, still multiplied by alpha; empty
  ## when the GPU cannot.
  result = @[]         # (a value at once: see tools/writecheck.py)
  {.cast(gcsafe).}:
    if not gpuFiltersReady() or w <= 0 or h <= 0 or pre.len != w * h or tip.len != tw * th or tw < 2 or
       th < 2 or quads.len mod 30 != 0: return
    if w > maxTexture() or h > maxTexture() or tw > maxTexture() or th > maxTexture(): return
    let p = inkProgram()
    if p == 0: return
    var tipPx = newSeq[uint32](tip.len)
    for i, v in tip: tipPx[i] = 0xFF000000'u32 or (uint32(v) shl 16) or (uint32(v) shl 8) or uint32(v)
    var texTip = newTexture(tw, th, GL_RGBA, GL_LINEAR, addr tipPx[0])
    var texOut = newTexture(w, h, GL_RGBA, GL_NEAREST, unsafeAddr pre[0])
    var oldFb: GLint
    gl.getIntegerv(GL_FRAMEBUFFER_BINDING, addr oldFb)
    let fb = fxTarget(texOut)
    try:
      if fb != 0 and quads.len > 0:
        if inkVbo == 0: gl.genBuffers(1, addr inkVbo)
        gl.bindBuffer(GL_ARRAY_BUFFER, inkVbo)
        gl.bufferData(GL_ARRAY_BUFFER, quads.len * sizeof(float32), unsafeAddr quads[0], GL_STREAM_DRAW)
        gl.vertexAttribPointer(0, 2, GL_FLOAT, 0, 20, nil)
        gl.vertexAttribPointer(1, 2, GL_FLOAT, 0, 20, cast[pointer](8))
        gl.vertexAttribPointer(2, 1, GL_FLOAT, 0, 20, cast[pointer](16))
        gl.enableVertexAttribArray(0)
        gl.enableVertexAttribArray(1)
        gl.enableVertexAttribArray(2)
        gl.disable(GL_SCISSOR_TEST)
        gl.colorMask(1, 1, 1, 1)
        gl.viewport(0, 0, GLsizei(w), GLsizei(h))
        gl.useProgram(p)
        gl.uniform1i(gl.getUniformLocation(p, "uTip"), 0)
        gl.uniform2f(gl.getUniformLocation(p, "uSize"), GLf32(w), GLf32(h))
        # (the texture's bytes are B G R A as the pixels lie: its "red" is the color's blue)
        gl.uniform4f(gl.getUniformLocation(p, "uCol"), GLf32(int(color and 255)) / 255,
                     GLf32(int((color shr 8) and 255)) / 255, GLf32(int((color shr 16) and 255)) / 255, 1)
        gl.activeTexture(GL_TEXTURE0)
        gl.bindTexture(GL_TEXTURE_2D, texTip)
        gl.enable(GL_BLEND)
        if erase: gl.blendFunc(GL_ZERO, GL_ONE_MINUS_SRC_ALPHA)
        else: gl.blendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA)
        gl.drawArrays(GL_TRIANGLES, 0, GLsizei(quads.len div 5))
        result = newSeq[uint32](w * h)
        gl.pixelStorei(GL_PACK_ALIGNMENT, 4)
        gl.readPixels(0, 0, GLsizei(w), GLsizei(h), GL_RGBA, GL_UNSIGNED_BYTE, addr result[0])
        if gl.getError() != GL_NO_ERROR: result = @[]
    finally:
      # (the frame's own drawing sets its attributes again each time)
      gl.bindFramebuffer(GL_FRAMEBUFFER, GLuint(oldFb))
      gl.useProgram(glProg)
      gl.enable(GL_BLEND)
      glBlendOver()
      glMaskNow = 0
      glColorNow = 0
      gl.activeTexture(GL_TEXTURE0)
      glSetTarget(glTargetTex, glTargetFrame)
      if fb != 0:
        var ff = fb
        gl.deleteFramebuffers(1, addr ff)
      for t in [texTip, texOut]:
        var tt = t
        gl.deleteTextures(1, addr tt)

proc gpuInkImage*(key: uint64; w, h: int; tip: openArray[uint8]; tw, th: int; quads: openArray[float32];
                  color: uint32; clear = true): bool =
  ## (with the GPU) Dabs drawn straight into picture `key` -- as `gpuImage` makes one, `w` x `h`,
  ## for `drawGpuImage` --: cleared to nothing first (`clear`, or new), then each dab's quad
  ## (corners as `gpuStampDabs` takes them) through the tip over what is there, in `color`;
  ## nothing sent, nothing read back. False when the GPU cannot.
  {.cast(gcsafe).}:
    if not gpuFiltersReady() or w <= 0 or h <= 0 or tip.len != tw * th or tw < 2 or th < 2 or
       quads.len mod 30 != 0: return false
    if w > maxTexture() or h > maxTexture() or tw > maxTexture() or th > maxTexture(): return false
    let p = inkProgram()
    if p == 0: return false
    let e = addr texCache.mgetOrPut(cast[pointer](key), TexEntry())
    e.used = gpuFrame
    var clear = clear
    if e.w != w or e.h != h or e.tiles.len != 1:
      clear = true
      for t in e.tiles: freeTile(t)
      e.tiles.setLen(0)
      let t = newTex(w, h, tkColor, nil)
      if t == Tex(0): return false
      e.tiles.add ownTile(t, 0, 0, w, h)
      e.w = w
      e.h = h
    var tipPx = newSeq[uint32](tip.len)
    for i, v in tip: tipPx[i] = 0xFF000000'u32 or (uint32(v) shl 16) or (uint32(v) shl 8) or uint32(v)
    var texTip = newTexture(tw, th, GL_RGBA, GL_LINEAR, addr tipPx[0])
    var oldFb: GLint
    gl.getIntegerv(GL_FRAMEBUFFER_BINDING, addr oldFb)
    let fb = fxTarget(GLuint(e.tiles[0].tex))
    try:
      if fb != 0:
        gl.disable(GL_SCISSOR_TEST)
        gl.viewport(0, 0, GLsizei(w), GLsizei(h))
        # (its color everywhere, nothing of it shown: the texture's bytes B G R A as pixels lie)
        if clear:
          gl.colorMask(1, 1, 1, 1)
          gl.clearColor(GLf32(int(color and 255)) / 255, GLf32(int((color shr 8) and 255)) / 255,
                        GLf32(int((color shr 16) and 255)) / 255, 0)
          gl.clear(GL_COLOR_BUFFER_BIT)
        if quads.len > 0:
          if inkVbo == 0: gl.genBuffers(1, addr inkVbo)
          gl.bindBuffer(GL_ARRAY_BUFFER, inkVbo)
          gl.bufferData(GL_ARRAY_BUFFER, quads.len * sizeof(float32), unsafeAddr quads[0], GL_STREAM_DRAW)
          gl.vertexAttribPointer(0, 2, GL_FLOAT, 0, 20, nil)
          gl.vertexAttribPointer(1, 2, GL_FLOAT, 0, 20, cast[pointer](8))
          gl.vertexAttribPointer(2, 1, GL_FLOAT, 0, 20, cast[pointer](16))
          gl.enableVertexAttribArray(0)
          gl.enableVertexAttribArray(1)
          gl.enableVertexAttribArray(2)
          gl.useProgram(p)
          gl.uniform1i(gl.getUniformLocation(p, "uTip"), 0)
          gl.uniform2f(gl.getUniformLocation(p, "uSize"), GLf32(w), GLf32(h))
          gl.uniform4f(gl.getUniformLocation(p, "uCol"), 1, 1, 1, 1)
          gl.activeTexture(GL_TEXTURE0)
          gl.bindTexture(GL_TEXTURE_2D, texTip)
          gl.enable(GL_BLEND)
          # (only how much shows builds up, each dab over those before it)
          gl.colorMask(0, 0, 0, 1)
          gl.blendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA)
          gl.drawArrays(GL_TRIANGLES, 0, GLsizei(quads.len div 5))
        result = gl.getError() == GL_NO_ERROR
    finally:
      gl.bindFramebuffer(GL_FRAMEBUFFER, GLuint(oldFb))
      gl.useProgram(glProg)
      gl.enable(GL_BLEND)
      glBlendOver()
      glMaskNow = 0
      glColorNow = 0
      gl.activeTexture(GL_TEXTURE0)
      glSetTarget(glTargetTex, glTargetFrame)
      if fb != 0:
        var ff = fb
        gl.deleteFramebuffers(1, addr ff)
      gl.deleteTextures(1, addr texTip)

proc gpuGl*(): ptr GlTable =
  ## The OpenGL functions (for work of one's own on the GPU: only while
  ## `gpuFiltersReady` -- frames drawn by OpenGL).
  {.cast(gcsafe).}: addr gl

proc gpuEpoch*(): int =
  ## Changes whenever all that was made on the GPU is gone (its context
  ## lost or let go): textures, programs... kept by other code are then
  ## forgotten, not given back.
  {.cast(gcsafe).}: gpuEpochN

proc gpuMaxTextureSize*(): int =
  ## The longest side of a texture the GPU takes (0 without the GPU).
  {.cast(gcsafe).}:
    if not gpuOn: 0 else: gpuCaps.maxTexture

proc glCompileSource(kind: GLenum; src: string; needHigh, three: bool): GLuint =
  ## (a shader of one's own, in GLSL ES 1.00: its version and the floats' precision put first --
  ## 3.00's names made of 1.00's on an ES 3 context)
  let low = if needHigh and kind == GL_FRAGMENT_SHADER: "#error no highp floats\n"
            else: "precision mediump float;\n"
  let head =
    if three:
      "#version 300 es\nprecision highp float;\n" &
        (if kind == GL_VERTEX_SHADER: "#define attribute in\n#define varying out\n"
         else: "#define varying in\n#define texture2D texture\nout highp vec4 retroFragColor;\n" &
               "#define gl_FragColor retroFragColor\n")
    elif gl.es: "#version 100\n#ifdef GL_FRAGMENT_PRECISION_HIGH\nprecision highp float;\n" &
                "#else\n" & low & "#endif\n"
    else: "#version 110\n#define highp\n#define mediump\n#define lowp\n"
  let full = head & src
  result = gl.createShader(kind)
  var cs = cstring(full)
  gl.shaderSource(result, 1, addr cs, nil)
  gl.compileShader(result)
  var ok: GLint
  gl.getShaderiv(result, GL_COMPILE_STATUS, addr ok)
  if ok == 0:
    var log = newString(2048)
    var n: GLsizei
    gl.getShaderInfoLog(result, 2048, addr n, cstring(log))
    gpuDebug("shader: " & log[0 ..< max(0, n)])
    gl.deleteShader(result)
    result = 0

proc gpuCompileProgram*(vertex, fragment: string; attribs: openArray[string]; needHigh = false): GLuint =
  ## A program of two shaders in GLSL ES 1.00 (`#version` and the float precision put
  ## first, as for the filters), its attributes at locations 0, 1...; 0 when
  ## it does not compile or link -- or frames are not drawn by OpenGL. `needHigh`: the fragment
  ## shader must have 32-bit floats (an ES GPU without them fails it).
  {.cast(gcsafe).}:
    if not gpuOn or be.api != gaGl or not gl.ok: return 0
    var vs, fs: GLuint
    if glsl3:
      vs = glCompileSource(GL_VERTEX_SHADER, vertex, needHigh, true)
      fs = glCompileSource(GL_FRAGMENT_SHADER, fragment, needHigh, true)
      if vs == 0 or fs == 0:
        if vs != 0: gl.deleteShader(vs)
        if fs != 0: gl.deleteShader(fs)
        vs = 0
        fs = 0
    if vs == 0:
      vs = glCompileSource(GL_VERTEX_SHADER, vertex, needHigh, false)
      fs = glCompileSource(GL_FRAGMENT_SHADER, fragment, needHigh, false)
    if vs == 0 or fs == 0:
      if vs != 0: gl.deleteShader(vs)
      if fs != 0: gl.deleteShader(fs)
      return 0
    let p = gl.createProgram()
    gl.attachShader(p, vs)
    gl.attachShader(p, fs)
    for i, a in attribs: gl.bindAttribLocation(p, GLuint(i), cstring(a))
    gl.linkProgram(p)
    gl.deleteShader(vs)
    gl.deleteShader(fs)
    var ok: GLint
    gl.getProgramiv(p, GL_LINK_STATUS, addr ok)
    if ok == 0:
      var log = newString(2048)
      var n: GLsizei
      gl.getProgramInfoLog(p, 2048, addr n, cstring(log))
      gpuDebug("link: " & log[0 ..< max(0, n)])
      gl.deleteProgram(p)
      return 0
    p

proc gpuShaders*(): string =
  ## (0.99.1) The shading language the GPU's programs are compiled in: "GLSL ES 3.00" on an OpenGL ES
  ## 3 context, else "GLSL ES 1.00" or "GLSL 1.10"; "SPIR-V" with Vulkan, "MSL" with Metal (0.99.5);
  ## "" without the GPU.
  if not gpuOn: "" else: gpuCaps.shaders

proc gpuBeginOffscreen*(): GLint =
  ## The state for drawing into textures (no blending, no scissor, all four
  ## channels written; attributes 1..3 off); returns the framebuffer that was
  ## bound, for `gpuEndOffscreen`. (OpenGL's: while `gpuFiltersReady`.)
  {.cast(gcsafe).}:
    gl.getIntegerv(GL_FRAMEBUFFER_BINDING, addr result)
    gl.disable(GL_BLEND)
    gl.disable(GL_SCISSOR_TEST)
    gl.disable(GL_DITHER)
    gl.disable(GL_DEPTH_TEST)
    gl.disable(GL_CULL_FACE)
    gl.colorMask(1, 1, 1, 1)
    if gl.disableVertexAttribArray != nil:
      for i in 1'u32 .. 3'u32: gl.disableVertexAttribArray(i)

proc gpuShowTexture*(key: uint64; tex: GLuint; w, h: int) =
  ## Texture `tex` (drawn by other code with OpenGL: `retroui/view3d` on the GPU) shown
  ## as the picture `key` (`drawGpuImage`); its rows from the top, its
  ## colors as the bitmaps' (blue, green, red, alpha). The texture stays
  ## the caller's to give back.
  {.cast(gcsafe).}:
    texCache[cast[pointer](key)] = TexEntry(tiles: @[ownTile(Tex(tex), 0, 0, w, h, true)], w: w, h: h,
                                            outside: true, used: gpuFrame)

proc gpuShowBackendTexture*(key: uint64; tex: Tex; w, h: int) =
  ## (0.99.5) A texture the backend made for other code (a system's video frame: `retroui/videotexture`
  ## with Vulkan or Metal) shown as the picture `key`, as `gpuShowTexture`.
  {.cast(gcsafe).}:
    texCache[cast[pointer](key)] = TexEntry(tiles: @[ownTile(tex, 0, 0, w, h, true)], w: w, h: h,
                                            outside: true, used: gpuFrame)

proc gpuEndOffscreen*(oldFb: GLint) =
  ## The state frames are drawn with put back (after `gpuBeginOffscreen`).
  {.cast(gcsafe).}:
    gl.bindFramebuffer(GL_FRAMEBUFFER, GLuint(oldFb))
    if glProg != 0: gl.useProgram(glProg)
    gl.enable(GL_BLEND)
    glBlendOver()
    glMaskNow = 0
    glColorNow = 0
    gl.activeTexture(GL_TEXTURE0)
    glSetTarget(glTargetTex, glTargetFrame)

proc gpuBackend*(): ptr GpuBackend =
  ## (0.99.5) The backend frames are drawn with (while `drawnWithGpu`): for code of the kit's own
  ## that draws with it (`retroui/videotexture`).
  {.cast(gcsafe).}: addr be
