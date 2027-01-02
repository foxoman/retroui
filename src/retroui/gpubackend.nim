## What the GPU renderer asks of a GPU's API (0.99.5): the one place where `retroui/gfx`'s frames
## meet OpenGL, Vulkan, Metal... -- each backend written straight against its API, none through
## another. The renderer keeps all it decides (the atlases, what changed, the glass, the parts
## drawn again); a backend only makes textures, draws the frame's rectangles in batches, copies,
## runs the few passes the glass and the masks need, reads back and shows.
##
## Places are device pixels from the top left. A target's rows lie as OpenGL keeps them -- row 0
## at the bottom, as the clip space's -1 and the fragment's row 0 are in OpenGL and Vulkan; Metal,
## Direct3D and WebGPU turn their clip space round (`retroui/gpushaders`) -- so every API sees
## the same numbers, and turns the frame the right way up only as it shows it.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import uirelays/coords
import gpushaders

const
  tinyNoGpu* = defined(retroTiny) and not defined(retroTinyGpu)
    ## (0.99.48) A tiny program the processor alone draws for (`retrokit tiny`): no backend in it.
  tinyNoGl* = defined(retroTiny) and not defined(retroTinyGl)
    ## (0.99.48) A tiny program without OpenGL: `retrokit tiny --gpu` has the system's own API
    ## (Vulkan, Direct3D, Metal), `--gpu:all` OpenGL too.

type
  GpuApi* = enum
    ## The GPU's API the frames are drawn with.
    gaGl = "OpenGL"            ## OpenGL ES 2/3, OpenGL 2.1+, WebGL: the fallback everywhere
    gaVulkan = "Vulkan"        ## Linux, Android, Windows (1.1 and up)
    gaMetal = "Metal"          ## macOS, iOS
    gaD3D12 = "Direct3D 12"    ## (0.99.6)
    gaD3D11 = "Direct3D 11"    ## (0.99.6)
    gaWebGpu = "WebGPU"        ## (0.99.6)

  Tex* = distinct uint32
    ## A texture the backend made (0: none -- or, as a target, the frame shown).

  TexKind* = enum
    tkColor      ## 4 bytes a pixel: a picture's 0xAARRGGBB as it lies (B, G, R, A); its shader reads .bgra
    tkMask       ## 1 byte a pixel: coverage (read as alpha)
    tkRgb565     ## 2 bytes a pixel: a photo kept small (0.99.1)
    tkGrayAlpha  ## 2 bytes a pixel: gray and alpha (a packed alpha picture)
    tkTarget     ## 4 bytes a pixel, drawn into: R, G, B, A (a pass's, the kept frame)
    tkEtc2       ## (0.99.22) ETC2 blocks, opaque: `data` the blocks (`retroui/etc2`), made whole only;
                 ## read as the kit's pictures are (red and blue as `tkColor`'s) -- where `etc2`
    tkEtc2Alpha  ## (0.99.22) ETC2 with EAC alpha, the same

  Vtx* = object
    ## A rectangle's corner: four a rectangle, its two triangles 0 1 2 and 0 2 3.
    x*, y*, u*, v*: float32
    col*: array[4, uint8]      ## R, G, B, A
    mode*: array[4, uint8]     ## what is drawn (`main.frag`), its number
    shape*: array[4, float32]  ## (0.99.11) a shape's own numbers -- a rounded rectangle's half
                               ## sizes and corners, a line's, an arc's -- for its shader

  Inst* = object
    ## (0.99.23) A rectangle in one record, for a backend that draws them as instances
    ## (`drawInst`: OpenGL ES 3 and Vulkan): what its four `Vtx` held -- its two corners, its
    ## texture's, its colour at its top and foot, what is drawn and the shape's numbers. 64 bytes,
    ## not 160.
    x0*, y0*, x1*, y1*: float32
    u0*, v0*, u1*, v1*: float32
    top*, foot*: array[4, uint8]   ## R, G, B, A
    mode*: array[4, uint8]
    pad: uint32
    shape*: array[4, float32]

static: doAssert sizeof(Inst) == 64

proc addCorners*(v: var seq[Vtx]; r: Inst) =
  ## (0.99.23) A record's four corners, as `draw` takes them: top left, top right, foot right, foot
  ## left -- for a backend whose instances could not be made after all.
  v.add Vtx(x: r.x0, y: r.y0, u: r.u0, v: r.v0, col: r.top, mode: r.mode, shape: r.shape)
  v.add Vtx(x: r.x1, y: r.y0, u: r.u1, v: r.v0, col: r.top, mode: r.mode, shape: r.shape)
  v.add Vtx(x: r.x1, y: r.y1, u: r.u1, v: r.v1, col: r.foot, mode: r.mode, shape: r.shape)
  v.add Vtx(x: r.x0, y: r.y1, u: r.u0, v: r.v1, col: r.foot, mode: r.mode, shape: r.shape)

type
  Batch* = object
    ## Rectangles drawn with one picture, one way of blending.
    first*, count*: int32      ## corners, from the first of the vertices sent with it -- (0.99.23)
                               ## records of `Inst`, from the first sent, when `inst`
    tex*: Tex                  ## the picture (0: none)
    linear*: bool              ## read between its pixels (else the nearest)
    inst*: bool                ## (0.99.23) its rectangles are records (`drawInst`) -- in what was
                               ## `linear`'s padding: the C backends' struct is as it was
    lcd*: uint32               ## 0, or text in the screen's colour strips: its colour or'd with 1 shl 24

  Blend* = enum
    ## How what is drawn mixes with what is there.
    blOver      ## by its alpha (a clear frame's alpha too, premultiplied)
    blCopy      ## put in its place, its alpha too (a hole; a pass into a texture)
    blKeepOut   ## what is there kept 1 - its alpha (the first of a see-through frame's two passes)
    blAdd       ## added (the second)

  FxPass* = enum
    ## The passes the frame needs besides its rectangles (`retroui/shaders`).
    fxBlit = "blit"    ## the kept frame onto the screen (uClear)
    fxDown = "down"    ## frosted glass: made smaller (uSrc uF uSh uAl)
    fxBox = "box"      ## ... a box pass (uSize uDir uHs uAl)
    fxGlass = "glass"  ## ... drawn (uSrc uTint uRect uSmall uRad uKit uPass)
    fxCopy = "copy"    ## a scrolled view's pixels moved (uOff uSize)
    fxCut = "cut"      ## a mask's corners put back (uPart uRect uRadH uPass)
    fxLens = "lens"    ## a lens's rim (uSrc uLens uSmall uBand)
    fxMaterial = "material"  ## (0.99.11) the glass material's still parts, its grain the
                             ## texture (uRect uBody uAccent uRim uShape uLight uGrain uPass)

  GpuInfo* = object
    api*: GpuApi
    renderer*: string          ## the device and its driver, as it says
    version*: string           ## the API's version on it: "1.3", "OpenGL ES 3.2 ..."
    software*: bool            ## a renderer of the CPU's (llvmpipe, lavapipe, SwiftShader...)
    maxTexture*: int
    shaders*: string           ## what its shaders are: "SPIR-V", "GLSL ES 3.00"...
    targets*: bool             ## it can draw into textures (the kept frame, the passes)
    copies*: bool              ## ... and copy what it drew into one (moves, glass, masks)
    blendColor*: bool          ## it blends by a colour of the draw's (text in colour strips)
    etc2*: bool                ## (0.99.22) it reads ETC2 pictures as they are (`tkEtc2`)
    instances*: bool           ## (0.99.23) it draws a rectangle a record (`drawInst`)

  GpuEffect* = ref object
    ## (0.99.34) An app's own effect: a fragment shader written once in GLSL 4.50 and made into
    ## every backend's language by `tools/shaders.py --effect` (`retroui/effects` draws it).
    id*: int                     ## (its number, made by `newEffect`: each backend's program for it)
    info*: ShaderInfo            ## its numbers (`uSize`, `uTime` the kit's) and its texture
    es100*, es300*: string       ## OpenGL ES 2 and 3, WebGL, OpenGL 2.1
    spirv*: seq[uint32]          ## Vulkan
    msl*, hlsl*, wgsl*: string   ## Metal, Direct3D 11 and 12, WebGPU
    cpu*: proc (u, v: float32; p: openArray[float32]): uint32 {.nimcall.}
      ## The same effect for the processor (nil: none): a pixel's 0xAARRGGBB at `u`, `v` (0..1 from
      ## the top left), `p` its numbers as the shader's block has them (`effects.effectInput` reads
      ## the picture given).

  GpuBackend* = object
    ## A GPU's API, as the renderer uses it. Every proc is set; the renderer calls them on the
    ## thread frames are drawn on.
    api*: GpuApi
    start*: proc (why: var string): bool {.nimcall.}
      ## The window's surface, the device, the programs: false (and `why`) when it cannot.
    stop*: proc () {.nimcall.}
      ## All of it let go of.
    info*: proc (): GpuInfo {.nimcall.}
    ready*: proc (): bool {.nimcall.}
      ## There is a surface to draw on now (false while a phone app is in the background).
    generation*: proc (): int {.nimcall.}
      ## Changes when all made before is gone (a context lost): the renderer makes it again.
    bufferAge*: proc (): int {.nimcall.}
      ## How many frames old what the frame shown (target 0) holds is: 1 the last, 0 unknown.
    begin*: proc (w, h: int; seeThrough: bool): bool {.nimcall.}
      ## A frame begins, `w` x `h` device pixels (`seeThrough`: a clear window's, its alpha kept);
      ## the target the frame shown, all of it. False when it cannot draw now.
    newTexture*: proc (w, h: int; kind: TexKind; data: pointer): Tex {.nimcall.}
      ## A texture, its pixels `data` (nil: none yet); 0 when it cannot.
    updateTexture*: proc (t: Tex; kind: TexKind; x, y, w, h: int; data: pointer) {.nimcall.}
      ## A rectangle of it sent again (rows `w` pixels long, tightly packed).
    freeTexture*: proc (t: Tex) {.nimcall.}
    target*: proc (t: Tex; frame: bool) {.nimcall.}
      ## What is drawn into from now: 0 the frame shown, else a `tkTarget` texture. `frame`: it
      ## is the frame (the screen's or the kept one): its alpha kept unless the frame is clear.
    clip*: proc (r: Rect) {.nimcall.}
      ## The part drawn now (w = 0: all of the target).
    clear*: proc (color: uint32; alpha: uint8) {.nimcall.}
      ## The part cleared to 0x..RRGGBB and `alpha`.
    draw*: proc (v: openArray[Vtx]; b: openArray[Batch]; mask, color: Tex; blend: Blend) {.nimcall.}
    drawInst*: proc (v: openArray[Vtx]; r: openArray[Inst]; b: openArray[Batch]; mask, color: Tex;
                     blend: Blend) {.nimcall.}
      ## (0.99.23) As `draw`, its batches' rectangles records (`Batch.inst`) or corners: set by a
      ## backend that draws a record as an instance (OpenGL ES 3, Vulkan) -- nil, `draw` alone
      ## Rectangles: their corners `v`, in batches `b`, the atlases `mask` and `color` with them.
    copyOut*: proc (src: Rect; dst: Tex): bool {.nimcall.}
      ## The target's pixels at `src` copied to `dst`'s top left (`dst` as big or bigger).
    fx*: proc (f: FxPass; src, dst: Tex; area: Rect; params: openArray[float32]; blend: Blend): bool {.nimcall.}
      ## Pass `f` reading `src`, drawn into `dst` (0: the target now, within its part) over
      ## `area` (w = 0: all of it); `params` its numbers in order (`gpushaders`).
    canPass*: proc (f: FxPass): bool {.nimcall.}
      ## Pass `f` can be drawn (its program made).
    readBack*: proc (r: Rect; into: var seq[uint32]) {.nimcall.}
      ## The target's pixels at `r` added to `into`: 0xAARRGGBB, its top row first.
    present*: proc (damage: openArray[Rect]): bool {.nimcall.}
      ## The frame shown (target 0), what changed since the last `damage` (empty: all of it);
      ## false when the surface was lost.
    trim*: proc () {.nimcall.}
      ## Short of memory: what it keeps for itself let go of (made again when needed).
    rest*: proc () {.nimcall.}
      ## (0.99.63; may be nil) The app rests, `restTrimMs` after the last frame: what only a heavy frame needed let go of --
      ## Vulkan's upload rings, the pictures it is done with --, nothing the next frame has to make again.
    drawCalls*: proc (): int {.nimcall.}
      ## (the draw calls the last `draw` made: for `frameprof`)
    warm*: proc (): bool {.nimcall.}
      ## (0.99.7; may be nil) Called between frames while nothing moves: one more of what a frame
      ## may need made ahead (a pipeline), or what was made kept on the disk; false when there is
      ## nothing left to do now.
    video*: proc (buf: pointer; into: Tex; uv: array[6, float32]): bool {.nimcall.}
      ## (0.99.12; may be nil) A picture in a buffer of the system's own -- Android's
      ## AHardwareBuffer of a video decoder's, read in place -- drawn over all of `into` (a
      ## `tkTarget` texture), its rows from the top, as the bitmaps' colors: `uv` where the
      ## picture's top left lies in the buffer (0..1), then its top side, then its left side.
      ## `buf` nil: whether it can. What it kept of the buffers drawn into `into` goes with it
      ## (`freeTexture`).
    effect*: proc (e: GpuEffect; src, dst: Tex; params: openArray[float32]): bool {.nimcall.}
      ## (0.99.34; may be nil) An app's effect drawn over all of `dst` (a `tkTarget` texture), put in
      ## place (`blCopy`), reading `src` (a `tkColor` texture; 0: none): `params` its block of numbers
      ## as the shader lays them out, a float at each 4 bytes. Its rows and colours as the bitmaps'
      ## (the shader writes .bgra): shown with `gpuShowBackendTexture`.
    asPicture*: proc (t: Tex): bool {.nimcall.}
      ## (0.99.52; may be nil) `t` -- a `tkTarget` texture -- read from now on as the bitmaps' are (blue
      ## first), still drawn into as before: what the renderer drew into it drawn as a picture
      ## (`pictureOnGpu`). False: it cannot be read so here.

  GpuBackendMaker* = proc (): GpuBackend {.nimcall.}

proc `==`*(a, b: Tex): bool {.borrow.}

var
  gpuCacheFolder* = ""
    ## (0.99.5) Where the backends keep their shaders and pipelines made on this device (the app's
    ## cache folder: set as the app starts); "" none kept.
  gpuKitVersion* = ""
    ## (the kit's version: what was kept by another is made again)
  gpuVulkanVideo* = false
    ## (0.99.12, Android) A video's pictures read in place by Vulkan -- `retroui/videotexture`'s
    ## `setVulkanVideo`, or $RETRO_VULKAN_VIDEO=1 --: asked for before the device is made.
  gpuMemoryAsked*: proc (): int64 {.nimcall.}
    ## (0.99.23) The device memory the backend asked the GPU's API for itself (Vulkan's
    ## `vkAllocateMemory`), not freed yet: `memwatch` says it beside the memory no one is named for.
  gpuBackendFacts*: proc (): seq[(string, string)] {.nimcall.}
    ## (0.99.15) What the backend that draws holds itself -- its textures, buffers, the sets a frame
    ## takes --, for `memwatch.memoryFacts`: a count that rises frame after frame is a leak.
  gpuScreenWait* = 0.0
    ## (0.99.15) What a backend waited for the screen in this frame besides its present, ms: the
    ## frame before's commands done (Vulkan's fence), an image of the window's (as a frame drawn
    ## straight into it begins) -- the frame's wait for the screen, not its work (`frameWork`).

  gpuSeeThroughFirst* = false
    ## (0.99.51) The window's first images made see-through at once: a web page or a video was under the picture
    ## in one of the last runs (core's `viewsBefore`), and turning it on later makes them all again.
  gpuPassesWait* = false
    ## (0.99.37) A pass (the frosted glass, a blur, the rows moved) whose pipeline is still being made
    ## -- on Vulkan's thread for them, by OpenGL's driver threads -- waited for, as before 0.99.37,
    ## not drawn the other way that frame (the CPU's glass, the rows drawn again). For a test that
    ## counts what the GPU drew from its first frame.
  gpuPassesComing* = false
    ## (0.99.37) A pass asked for is being made apart -- its pipeline on Vulkan's thread, its program by
    ## OpenGL's driver threads --: the kit looks again while nothing moves (the backend's `warm`) ...
  gpuPassesCame* = false
    ## (0.99.37) ... and, once it came, draws a frame: what was drawn the other way drawn with it.

proc setGpuPassesWait*(on: bool) =
  ## (0.99.37) A pass whose pipeline is being made waited for (as before 0.99.37), or drawn the other
  ## way that frame (`gpuPassesWait`: read it).
  gpuPassesWait = on

var gpuBackendMakers*: array[GpuApi, GpuBackendMaker]

var
  gpuEarly*: array[GpuApi, tuple[start, done: proc () {.nimcall.}; finished: proc (): bool {.nimcall.}]]
    ## (0.99.26) An API's device made on a thread of its own as the app starts (`start`), that
    ## thread waited for once the frames started on the GPU (`done`), and whether it has ended
    ## (`finished`): Vulkan's.
  gpuStartEarly*: proc () {.nimcall.}
    ## (0.99.26) `gfxgpu`'s: the first API's `gpuEarly` started, where the frames will be drawn with
    ## it -- called by `startApp` before the window is made.
  gpuPresentId*: proc (): int64 {.nimcall.}
    ## (0.99.26) The last frame shown's number, as the backend asked the system to tell when its
    ## light left the screen (Vulkan's VK_GOOGLE_display_timing, Android's EGL frame timestamps);
    ## nil or 0: not told here.
  gpuGlassNs*: proc (id: int64): int64 {.nimcall.}
    ## (0.99.26) When frame `id` was on the glass, CLOCK_MONOTONIC ns; -2 not yet known, -1 never.
  gpuFrontBuffer*: proc (on: bool): bool {.nimcall.}
    ## (0.99.29) The frames drawn on the image the screen shows, or as before (`frontBufferInk`):
    ## Vulkan's shared presentable image; nil where the backend has none.
  ## The backends compiled in (each module registers its own: `retroui/gfx` OpenGL's,
  ## `retroui/vulkan` Vulkan's, `retroui/metal` Metal's).

proc gpuApiOrder*(): seq[GpuApi] =
  ## The APIs tried, newest first, on this system (`setGpuApis`, $RETRO_GPU_API change it).
  when defined(macosx) or defined(ios): @[gaMetal, gaGl]
  elif defined(windows): @[gaD3D12, gaD3D11, gaGl]
  elif defined(wasm): @[gaWebGpu, gaGl]
  else: @[gaVulkan, gaGl]
