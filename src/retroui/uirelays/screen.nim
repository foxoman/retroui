## Platform-independent screen relays: the window (its size, density and
## safe margins), colors, the cursor, and drawing by the driver (rectangles,
## text, images, whole frames as pixels). A driver fills `windowRelays`
## and `drawRelays`.
##
## ```nim
## let l = getWindowLayout()
## echo l.width, "x", l.height, " at ", l.uiScale, " %"
## ```

import coords

when defined(nimony):
  {.feature: "assumeSync".}
  {.feature: "lenientnils".}

type
  Color* = object
    ## A color, 0..255 each; `a` 255 is opaque.
    r*, g*, b*, a*: uint8

  Font* = distinct int    ## opaque handle; 0 = invalid
  Image* = distinct int   ## opaque handle; 0 = invalid

  RGBAFormat* {.pure.} = enum
    rgbOpaque        ## 0x00RRGGBB; the top byte is ignored (legacy default).
    argbPremultiplied ## 0xAARRGGBB; RGB channels are multiplied by alpha.

  FontStyle* {.pure.} = enum
    bold, italics
  FontStyles* = set[FontStyle]
    ## What a font is asked to look like beyond its size. `{}` is the upright
    ## regular face every driver can produce; the rest are a wish. A family
    ## without a bold or an italic face -- and a driver that cannot ask for one
    ## -- draws the regular face instead, so styled text is at worst plain,
    ## never missing.

  TextExtent* = object
    ## The size of a piece of text, in the driver's units.
    w*, h*: int

  FontMetrics* = object
    ## A font's height above and below the baseline, and its line height.
    ascent*, descent*, lineHeight*: int

  ScreenLayout* = object
    ## Everything here is integers on purpose: a display's scale is either a
    ## whole number of device pixels per coordinate unit, or -- for the 125%
    ## and 150% displays where that is not true -- a percentage, which is
    ## still an integer.
    width*, height*: int  ## window size, in the unit the driver draws in
    pitch*: int           ## pixels per row of a framebuffer the driver gives
    scaleX*, scaleY*: int ## device pixels the driver *already* puts per
                          ## coordinate unit, so `width * scaleX` is the
                          ## physical width. Purely informational: an app
                          ## must not scale its own drawing by this.
    uiScale*: int         ## percent an app should enlarge its fonts and
                          ## hardcoded pixel sizes by to keep them physically
                          ## the same on any display. 100 means the driver or
                          ## the platform already accounts for the display's
                          ## density; 200 means the app draws twice as large.
    fullScreen*: bool     ## the window fills the screen
    safeTop*, safeBottom*, safeLeft*, safeRight*: int
      ## Phones: the margins, in the driver's units, that a status bar, a
      ## notch or a gesture bar cover. Zero on the desktop.
    touch*: bool          ## the main pointer is a finger, not a mouse

  CursorKind* = enum
    curDefault, curArrow, curIbeam, curWait,
    curCrosshair, curHand, curSizeNS, curSizeWE,
    curSizeNWSE,          ## a diagonal resize: top left to bottom right
    curSizeNESW,          ## a diagonal resize: top right to bottom left
    curMove               ## four arrows: what is under it moves

  WindowRelays* = object
    createWindow*: proc (layout: var ScreenLayout;
                         icon: pointer; iconLen: int) {.nimcall.}
      ## `icon` is a packed `_NET_WM_ICON` payload -- `iconLen` `uint32`s of
      ## (width, height, then ARGB pixels), or nil. Everything a window is
      ## given once and for its whole life is given here: its size, and the
      ## picture and the name a desktop knows it by. The name is not a
      ## parameter, because a driver can read it off the executable itself.
      ## Ignored by the backends that take their icon from a PE resource, from
      ## a bundle, or from an icon theme.
    getWindowLayout*: proc (): ScreenLayout {.nimcall.}
    refresh*: proc () {.nimcall.}
    saveState*: proc () {.nimcall.}
    restoreState*: proc () {.nimcall.}
    setClipRect*: proc (r: Rect) {.nimcall.}
    setCursor*: proc (c: CursorKind) {.nimcall.}
    pointerHeight*: proc (): int {.nimcall.}
      ## How tall the mouse pointer is drawn, in window pixels (the user's
      ## pointer size and the display's scale in it); 0 or nil: not known.
      ## Tool tips go under it, where it does not cover them.
    waitVblank*: proc (): bool {.nimcall.}
      ## Waits for the display's next refresh -- what moves is then drawn in step with the
      ## screen, not a timer that drifts against it (Windows: DwmFlush). False, or nil: it cannot
      ## here.
    refreshRate*: proc (): int {.nimcall.}
      ## (0.99.63) The refresh rate of the screen the window is on, in Hz (60, 144...), as the system says it: what moves
      ## is drawn that often. 0 or nil: not known. Asked while something moves: the driver keeps its answer.
    freshWindow*: proc (): bool {.nimcall.}
      ## (0.99.63) The processor has drawn on the window, and the system gives it to nobody else any more (Android): a new one
      ## asked for, which comes with a resize. True while it is awaited; false, or nil: this one is free, or there is no other.
    shownId*: proc (): int64 {.nimcall.}
      ## (0.99.29) The last frame put on the screen, numbered as the system will tell when its
      ## light left the screen (Wayland's wp_presentation); 0 or nil: it does not tell here.
    glassNs*: proc (id: int64): int64 {.nimcall.}
      ## (0.99.29) When frame `id` (`shownId`'s) was on the glass, CLOCK_MONOTONIC ns; -2 not yet
      ## told, -1 never (not shown, or too long ago).
    setWindowTitle*: proc (title: string) {.nimcall.}
      ## What the window says it is *showing* -- a document name, typically,
      ## and it changes as often as that does. What it says it *is* is
      ## `WM_CLASS`, which `createWindow` sets and nothing changes.
    setTransparent*: proc (on: bool): bool {.nimcall.}
      ## The window clear where its pixels are: what is behind it -- the
      ## desktop, other apps -- shows through, as much as each pixel's alpha
      ## leaves. `blitRGBA` then takes `argbPremultiplied` and puts it as it is
      ## (no compositing with what was there), and the GPU's frame keeps its
      ## alpha. Some systems decide it as the window is made: called before
      ## `createWindow`, it is for the window about to be. `false`: the driver
      ## or the system cannot (no compositor). Optional.
    presentAnyThread*: bool
      ## `blitRGBA` and `refresh` may be called from another thread than the one that reads the
      ## events (the program's frame is then put on the screen by a thread of its own while the
      ## next one is made: a framebuffer console's slow memory). False: only from that one.
    fingers*: proc (xy: var array[4, float32]): int {.nimcall.}
      ## The two fingers of the gesture now (a GestureEvent's), in the picture's pixels: x, y of
      ## each; how many (2), or 0 when it cannot say. Optional (Android).
    keysAway*: proc (on: bool) {.nimcall.}
      ## The keys go past the app to the system's view that has the focus -- a web page laid
      ## under the app's picture -- (`on`), or to the app again; Back and Esc stay the app's.
      ## Optional (Android).
    passZones*: proc (zones, holes: openArray[Rect]): bool {.nimcall.}
      ## (0.99.52) The parts of the picture that are a system view's under it -- a web page, a map --, less
      ## `holes`, what the app has on them that takes presses: a touch, the wheel, a hover there goes straight on
      ## to the view, the app's loop and its frames not waited for. In the picture's pixels; told again when they
      ## change. `false`: they are not taken so (too many of them). Optional (Android).
    passPressed*: proc (): int {.nimcall.}
      ## (0.99.52) Which of `passZones` was pressed since it was last asked; -1 none. The loop is woken for one.
    setAbove*: proc (on: bool): bool {.nimcall.}
      ## The window kept above the other apps' windows (`on`), or among them
      ## again. `false` where the system does not let a window ask. Optional.
    setWindowSize*: proc (w, h: int): bool {.nimcall.}
      ## (0.99.62) The window made `w` x `h`, in the layout's units; its `WindowMetricsEvent` says when it is. `false` where
      ## the size is the system's to give (a phone, Wayland, a page). Optional.
    setBlurBehind*: proc (on: bool): bool {.nimcall.}
      ## (0.99.12) What is behind the window's clear pixels blurred by the
      ## system (`on`), or not -- Wayland's ext-background-effect-v1, KWin's
      ## blur. `false` where the system has none. Optional.
    nativeWindow*: proc (): tuple[kind: string; a, b: pointer] {.nimcall.}
      ## What the window is to its system, for a GPU's API that shows frames on it (Vulkan):
      ## "x11" (its Display, its Window), "win32" (its HINSTANCE, its HWND), "cocoa" (its NSView),
      ## "android" (its ANativeWindow); "" when there is none (yet, or while the app is in the
      ## background). Optional.

  FontRelays* = object
    openFont*: proc (path: string; size: int; style: FontStyles;
                     metrics: var FontMetrics): Font {.nimcall.}
    openFontFace*: proc (path: string; faceIndex, size: int; style: FontStyles;
                         metrics: var FontMetrics): Font {.nimcall.}
      ## Optional exact collection-face selector. Zero is the first face;
      ## callers must not silently substitute another face when unavailable.
    closeFont*: proc (f: Font) {.nimcall.}
    getFontMetrics*: proc (f: Font): FontMetrics {.nimcall.}
    measureText*: proc (f: Font; text: string): TextExtent {.nimcall.}
    drawText*: proc (f: Font; x, y: int; text: string;
                     fg, bg: Color): TextExtent {.nimcall.}
    drawMeasuredText*: proc (f: Font; x, y: int; text: string;
                             fg, bg: Color; size: TextExtent) {.nimcall.}
      ## `drawText` for a caller that has measured the text already: the
      ## driver is handed the extent instead of walking the glyphs a second
      ## time to find how wide a background to fill. Optional, and a shortcut
      ## rather than a second way to draw -- a driver that leaves it nil is
      ## called through `drawText` and draws exactly what it drew before.
    renderText*: proc (f: Font; text: string; fg: Color;
                       pixels: var seq[uint32]): TextExtent {.nimcall.}
      ## `drawText` into a picture of its own instead of the window: the run,
      ## as the platform shapes and smooths it, in `fg` on transparency.
      ## `pixels` becomes `w` * `h` argbPremultiplied pixels, top to bottom,
      ## for a renderer that keeps text in textures -- a GPU one draws no
      ## other way, and the window it draws in is not one this driver made.
      ## Every driver here provides it, and works without a window of its own
      ## (X11 still needs a display). A driver that cannot leaves it nil, and
      ## `screen.renderText` then answers with a zero extent.

  DrawRelays* = object
    fillRect*: proc (r: Rect; color: Color) {.nimcall.}
    drawLine*: proc (x1, y1, x2, y2: int; color: Color) {.nimcall.}
    drawPoint*: proc (x, y: int; color: Color) {.nimcall.}
    loadImage*: proc (path: string): Image {.nimcall.}
    freeImage*: proc (img: Image) {.nimcall.}
    drawImage*: proc (img: Image; src, dst: Rect) {.nimcall.}
    imageSize*: proc (img: Image): tuple[w, h: int] {.nimcall.}
      ## The picture's own size, in its own pixels. `drawImage`'s `src` is a
      ## rectangle in exactly those, so without this a caller can crop but
      ## cannot say "all of it": it has no idea how big all of it is, and a
      ## whole image drawn as `rect(0, 0, dst.w, dst.h)` is the top-left
      ## corner of it, cropped to the shape of the hole it was going into.
      ## Optional, and `(0, 0)` when a driver leaves it nil -- a caller that
      ## wants the aspect ratio has to have another plan for that case.
    blitRGBA*: proc (pixels: ptr UncheckedArray[uint32]; w, h: int;
                     dst: Rect; format: RGBAFormat): bool {.nimcall.}
      ## Put `w` * `h` pixels at `dst`, top to bottom, in host byte order.
      ## rgbOpaque takes 0x00RRGGBB and ignores the top byte (legacy default).
      ## argbPremultiplied takes 0xAARRGGBB and composites source-over;
      ## each RGB channel is already multiplied by alpha.
      ## The caller retains the buffer and may reuse it after this returns.
      ##
      ## No scaling -- `w` and `h` are what lands, and `dst.w` and `dst.h`
      ## only clip. A caller with a picture of another size resizes it first,
      ## which is where it belongs: the caller knows whether this is a
      ## thumbnail or a print, and the surface would only ever nearest-
      ## neighbour it.
      ##
      ## This is the escape hatch for anything a driver has no relay for.
      ## An application that can produce pixels -- a picture decoder, a chart,
      ## a PDF page -- needs nothing of the driver but somewhere to put them,
      ## and gets the clip rectangle and the frame's dirty tracking for free
      ## by going through the driver rather than around it.
      ##
      ## `false` when the surface cannot take them at all: too odd a pixel
      ## format, or no window yet. It is not an error the caller can fix, so
      ## the answer is meant for choosing a fallback to draw instead, and it
      ## is the same answer every time for a given surface.

    drawRGBA*: proc (pixels: ptr UncheckedArray[uint32]; w, h: int;
                     dst: Rect; format: RGBAFormat): bool {.nimcall.}
      ## Draw the entire image into `dst` in driver
      ## coordinates. Unlike blitRGBA, source and destination sizes may differ.
      ## A Retina caller supplies two source pixels per point to match
      ## ScreenLayout.scaleX/scaleY without upscaling. Pixels are borrowed
      ## only until this callback returns. Optional.

  GpuRelays* = object
    ## OpenGL on the window, for an app that draws with the GPU. Every relay
    ## is optional: a driver without them (or where they fail) is drawn with
    ## `blitRGBA` as before.
    startGpu*: proc (): bool {.nimcall.}
      ## An OpenGL ES 2 (or desktop OpenGL 2.1) context current on the
      ## window, drawing on its whole size; false when there is none. From
      ## then on the app draws every frame with OpenGL and calls `swapGpu`;
      ## `blitRGBA` and the text relays are not used.
    stopGpu*: proc () {.nimcall.}
      ## Back to `blitRGBA`: the context let go of.
    swapGpu*: proc (): bool {.nimcall.}
      ## The frame drawn shown (waiting for the screen when it has to);
      ## false when the context was lost: draw with `blitRGBA` again.
    gpuProc*: proc (name: cstring): pointer {.nimcall.}
      ## An OpenGL function, by name.
    gpuIsEs*: proc (): bool {.nimcall.}
      ## OpenGL ES (else desktop OpenGL).
    gpuGeneration*: proc (): int {.nimcall.}
      ## Changes when the context had to be made again (textures and
      ## buffers made before are gone).
    gpuReady*: proc (): bool {.nimcall.}
      ## There is a surface to draw on now (false while a phone app is in
      ## the background).
    gpuBufferAge*: proc (): int {.nimcall.}
      ## How many frames old the pixels of the buffer about to be drawn
      ## are: 1 it holds the last frame shown, 2 the one before... 0 when
      ## that is not known (draw all of it). With it, a frame where little
      ## changed is drawn only there. Optional.
    swapGpuDamage*: proc (rects: openArray[Rect]): bool {.nimcall.}
      ## `swapGpu`, told the parts of the window that changed since the last
      ## frame (pixels, from the top left): the system copies only those.
      ## Optional.
    gpuPixels*: proc (rects: openArray[Rect]; read: GpuPixelReader): bool {.nimcall.}
      ## (0.99.7; optional) A driver whose screen takes its pixels from memory -- the Wayland
      ## driver (its protocol its own: no window a GPU API's own window code knows), the screen
      ## driver --: the GPU's frame read by `read` into its buffer, the parts `rects` that changed
      ## (all of it, none given), then shown; false when it cannot now. Vulkan draws such a
      ## window so.
    gpuPixelsSize*: proc (): tuple[w, h: int] {.nimcall.}
      ## (0.99.7; with `gpuPixels`) Its buffer's size now, device pixels ((0, 0): none yet).

  GpuPixelReader* = proc (px: ptr UncheckedArray[uint32]; stride, w, h: int;
                          rects: openArray[Rect]): seq[Rect] {.closure.}
    ## (0.99.7) Reads the GPU's frame into `px` -- 0xAARRGGBB, `stride` pixels a row, `w` x `h` --,
    ## the parts `rects` (all of it, none given); the parts it wrote.

  SurfaceRelays* = object
    ## The window's own pixels, for an app that draws every pixel itself:
    ## the driver lends it a buffer the screen takes its pixels from (shared
    ## memory, a DIB section), so a frame goes up without being copied on
    ## the way. Each relay is optional: without them (or when
    ## `lockSurface` gives nil) the pixels go through `blitRGBA` as before.
    lockSurface*: proc (w, h: int): ptr UncheckedArray[uint32] {.nimcall.}
      ## The window's buffer, `w` x `h` device pixels, one row after the
      ## other with nothing between them, 0x00RRGGBB in host byte order
      ## (the top byte is not read). Ready to be written: the screen has
      ## taken what was presented before. It keeps the pixels of the frames
      ## before, so only what changed needs drawing -- unless the pointer
      ## differs from the last one (a new buffer: draw all of it). nil when
      ## there is none.
    presentSurface*: proc (r: Rect) {.nimcall.}
      ## The buffer's rectangle `r` (device pixels) put on the window;
      ## `refresh` shows what was presented since the last one.
    dropSurface*: proc () {.nimcall.}
      ## The buffer given back to the system while the window is not seen
      ## (optional): the next `lockSurface` lends a new one.

  WindowsRelays* = object
    ## More windows than the program's own: a tool window, a second view on
    ## another monitor. Each has a number (the program's own window is 0);
    ## its events carry it (`Event.window`), and drawing goes to the window
    ## `target` names. Optional: a driver without them has one window.
    openWindow*: proc (title: string; w, h: int): int {.nimcall.}
      ## A new window `w` x `h` (coordinate units), above the program's own;
      ## its number, or 0 when there can be none.
    closeWindow*: proc (id: int) {.nimcall.}
      ## The window `id` closed.
    setTitle*: proc (id: int; title: string) {.nimcall.}
      ## Its title.
    layout*: proc (id: int): ScreenLayout {.nimcall.}
      ## Its size and scale now.
    target*: proc (id: int) {.nimcall.}
      ## From now on `drawRGBA`, `blitRGBA`, the drawing relays and
      ## `refresh` go to window `id` (0: the program's own, as before). A
      ## window other than 0 has no surface (`lockSurface`) and no GPU.
    toFront*: proc (id: int) {.nimcall.}
      ## Its window brought to the front (optional).
    framed*: proc (id: int): bool {.nimcall.}
      ## The system draws the window's frame -- its title bar, its close
      ## button -- (true, or nil); false: the app draws a title bar in it
      ## (Wayland where the compositor draws none).

proc `==`*(a, b: Font): bool {.borrow.}
proc `==`*(a, b: Image): bool {.borrow.}

var windowsRelays*: WindowsRelays
  ## Filled by the drivers that open more than one window (none by default).

var gpuRelays*: GpuRelays
  ## Filled by the drivers that can draw with OpenGL (none by default).

var surfaceRelays*: SurfaceRelays
  ## Filled by the drivers that lend the window's pixels (none by default).

var windowRelays* = WindowRelays(
  createWindow: proc (layout: var ScreenLayout;
                      icon: pointer; iconLen: int) = discard,
  getWindowLayout: proc (): ScreenLayout =
    ScreenLayout(scaleX: 1, scaleY: 1, uiScale: 100),
  refresh: proc () = discard,
  saveState: proc () = discard,
  restoreState: proc () = discard,
  setClipRect: proc (r: Rect) = discard,
  setCursor: proc (c: CursorKind) = discard,
  setWindowTitle: proc (title: string) = discard)

var fontRelays* = FontRelays(
  openFont: proc (path: string; size: int; style: FontStyles;
                  metrics: var FontMetrics): Font = Font(0),
  closeFont: proc (f: Font) = discard,
  getFontMetrics: proc (f: Font): FontMetrics = FontMetrics(),
  measureText: proc (f: Font; text: string): TextExtent = TextExtent(),
  drawText: proc (f: Font; x, y: int; text: string;
                  fg, bg: Color): TextExtent = TextExtent())

var drawRelays* = DrawRelays(
  fillRect: proc (r: Rect; color: Color) = discard,
  drawLine: proc (x1, y1, x2, y2: int; color: Color) = discard,
  drawPoint: proc (x, y: int; color: Color) = discard,
  loadImage: proc (path: string): Image = Image(0),
  freeImage: proc (img: Image) = discard,
  drawImage: proc (img: Image; src, dst: Rect) = discard)

const
  MaxWindowWidth* = -1
    ## Pass as `createWindow`'s width for "every bit of width the desktop
    ## gives a window". See `MaxWindowHeight`.
  MaxWindowHeight* = -1
    ## Pass as `createWindow`'s height for "every bit of height the desktop
    ## gives a window" -- the screen minus the menu bar, the Dock, the
    ## taskbar, whatever the platform reserves.
    ##
    ## This is not `fullScreen`: the window keeps its title bar and its place
    ## among the other windows, and on macOS it does not move to a Space of
    ## its own. Either dimension can be given on its own, so a window can
    ## span the full width at a fixed height.

# Convenience wrappers
proc createWindow*(requestedW, requestedH: int; fullScreen = false;
                   icon: openArray[uint32] = []): ScreenLayout =
  ## The defaults are what a driver that knows nothing about display density
  ## reports, so a driver only has to write back what it actually knows.
  ##
  ## `MaxWindowWidth` / `MaxWindowHeight` ask for as much space as a window
  ## may have. The layout that comes back always holds the real size in
  ## pixels -- the sentinel never survives the call, so the rest of an app
  ## never has to know about it.
  ##
  ## `icon` is the taskbar and title-bar bitmap, in the layout X11 asks for:
  ## one or more images, each `width`, `height`, then `width*height` pixels as
  ## `0xAARRGGBB`. It belongs here rather than in a call of its own because it
  ## is wanted before the window is on screen -- a window that is mapped first
  ## and given its icon afterwards shows the desktop's placeholder in between.
  ##
  ## Who the window *belongs to* is not passed in and cannot be: it is the name
  ## of the executable, which the driver reads for itself and puts in
  ## `WM_CLASS`. That is what a `.desktop` file's `StartupWMClass` matches, and
  ## matching it is the other way an icon reaches the taskbar -- through the
  ## entry's `Icon=` and the icon theme. `icon` is for the window itself, and
  ## for the desktops and the moments where no entry is installed to look up.
  result = ScreenLayout(width: requestedW, height: requestedH,
                        scaleX: 1, scaleY: 1, uiScale: 100,
                        fullScreen: fullScreen)
  windowRelays.createWindow(result,
    if icon.len > 0: cast[pointer](unsafeAddr icon[0]) else: nil, icon.len)

proc getWindowLayout*(): ScreenLayout =
  ## The current size and scale. Worth re-reading after the window moved to
  ## another monitor; `WindowMetricsEvent` reports the same numbers.
  windowRelays.getWindowLayout()

proc scaled*(layout: ScreenLayout; value: int): int =
  ## Enlarge a hardcoded font size or pixel dimension for this display.
  ## Integer arithmetic throughout, so 125% and 150% displays stay exact.
  value * layout.uiScale div 100

proc refresh*() = windowRelays.refresh()
proc saveState*() = windowRelays.saveState()
proc restoreState*() = windowRelays.restoreState()
proc setClipRect*(r: Rect) = windowRelays.setClipRect(r)
proc setCursor*(c: CursorKind) = windowRelays.setCursor(c)
proc setWindowTitle*(title: string) = windowRelays.setWindowTitle(title)

type
  StyledSlot = object
    ## What `styledFont` needs to open a bold or italic version of a font that
    ## is already open: the very arguments it was opened with.
    base: Font
    path: string
    size: int
    variants: array[3, Font]  ## {bold}, {italics}, {bold, italics}

var openedFonts: seq[StyledSlot]
  ## Only the upright fonts an app opened itself; the variants hang off them
  ## and are closed with them, so an app never has to know they exist.

proc variantIndex(style: FontStyles): int {.inline.} =
  ## `{bold}` -> 0, `{italics}` -> 1, `{bold, italics}` -> 2.
  result = (if FontStyle.bold in style: 1 else: 0) +
           (if FontStyle.italics in style: 2 else: 0) - 1

proc openFont*(path: string; size: int; metrics: var FontMetrics;
               style: FontStyles = {}): Font =
  ## `path` is a font file, or "" for the platform's monospaced default.
  ## A styled font asked for here is opened outright; `styledFont` is the way
  ## to get one from a font that is already open.
  result = fontRelays.openFont(path, size, style, metrics)
  if result.int != 0 and style == {}:
    openedFonts.add StyledSlot(base: result, path: path, size: size)

proc styledFont*(f: Font; style: FontStyles): Font =
  ## The same font in bold, in italics, or in both -- opened the first time it
  ## is asked for and closed together with `f`, so this can sit in a drawing
  ## loop.
  ##
  ## Hands back `f` itself when there is nothing to do: the plain style, a font
  ## this module never saw opened, or a face the driver could not produce. The
  ## worst case is text drawn upright, never text not drawn at all.
  if style == {} or f.int == 0: return f
  let k = variantIndex(style)
  for i in 0 ..< openedFonts.len:
    if openedFonts[i].base == f:
      if openedFonts[i].variants[k].int == 0:
        var metrics = FontMetrics()
        let v = fontRelays.openFont(openedFonts[i].path, openedFonts[i].size,
                                    style, metrics)
        # A failure is remembered as `f`, or every frame would try again.
        openedFonts[i].variants[k] = (if v.int == 0: f else: v)
      return openedFonts[i].variants[k]
  result = f

proc closeFont*(f: Font) =
  for i in 0 ..< openedFonts.len:
    if openedFonts[i].base == f:
      for v in openedFonts[i].variants:
        # `v == f` is the remembered failure above, closed once, below.
        if v.int != 0 and v != f: fontRelays.closeFont(v)
      openedFonts.del i
      break
  fontRelays.closeFont(f)

proc getFontMetrics*(f: Font): FontMetrics = fontRelays.getFontMetrics(f)
proc fontLineSkip*(f: Font): int = fontRelays.getFontMetrics(f).lineHeight
proc measureText*(f: Font; text: string): TextExtent =
  fontRelays.measureText(f, text)
proc drawText*(f: Font; x, y: int; text: string; fg, bg: Color;
               known = TextExtent()): TextExtent =
  ## `known` is what `measureText` answered for this very text in this very
  ## font. A caller that has asked already -- an editor has, to know where the
  ## run it is drawing ends -- passes it on, and the driver draws without
  ## measuring. It is a shortcut and not an instruction: a driver that does
  ## not offer one measures as it always did, so a wrong `known` is a wrong
  ## background on some platforms and nothing at all on others. Pass what
  ## `measureText` said or pass nothing.
  if known.w > 0 and fontRelays.drawMeasuredText != nil:
    fontRelays.drawMeasuredText(f, x, y, text, fg, bg, known)
    result = known
  else:
    result = fontRelays.drawText(f, x, y, text, fg, bg)

proc renderText*(f: Font; text: string; fg: Color;
                 pixels: var seq[uint32]): TextExtent =
  ## See `FontRelays.renderText`. A zero extent and no pixels when the driver
  ## has no such relay.
  if fontRelays.renderText != nil:
    result = fontRelays.renderText(f, text, fg, pixels)
  else:
    result = TextExtent()
    pixels.setLen 0

proc fillRect*(r: Rect; color: Color) = drawRelays.fillRect(r, color)
proc drawFrame*(r: Rect; color: Color; width = 1) =
  ## An outline `width` pixels thick, drawn just inside `r`. Four `fillRect`s,
  ## so it needs nothing of a driver that `fillRect` does not already need.
  if r.w <= 0 or r.h <= 0 or width <= 0: return
  let w = min(width, min(r.w, r.h))
  fillRect(rect(r.x, r.y, r.w, w), color)
  fillRect(rect(r.x, r.y + r.h - w, r.w, w), color)
  fillRect(rect(r.x, r.y, w, r.h), color)
  fillRect(rect(r.x + r.w - w, r.y, w, r.h), color)
proc drawLine*(x1, y1, x2, y2: int; color: Color) =
  drawRelays.drawLine(x1, y1, x2, y2, color)
proc drawPoint*(x, y: int; color: Color) = drawRelays.drawPoint(x, y, color)
proc loadImage*(path: string): Image = drawRelays.loadImage(path)
proc freeImage*(img: Image) = drawRelays.freeImage(img)
proc drawImage*(img: Image; src, dst: Rect) = drawRelays.drawImage(img, src, dst)
proc imageSize*(img: Image): tuple[w, h: int] =
  ## `(0, 0)` from a driver that does not offer it. See the relay.
  if drawRelays.imageSize != nil: drawRelays.imageSize(img)
  else: (0, 0)
proc blitRGBA*(pixels: ptr UncheckedArray[uint32]; w, h: int; dst: Rect;
               format = RGBAFormat.rgbOpaque): bool =
  ## `false` from a driver that does not offer it, which is the same answer
  ## it gives for a surface that cannot take the pixels: either way the
  ## caller draws something else. See the relay.
  if pixels == nil or w <= 0 or h <= 0 or dst.w <= 0 or dst.h <= 0 or
      w > int32.high div 4 or h > int32.high or w > int.high div 4 div h or
      dst.w > int32.high div 4 or dst.h > int32.high or
      dst.w > int.high div 4 div dst.h:
    return false
  if drawRelays.blitRGBA != nil: drawRelays.blitRGBA(pixels, w, h, dst, format)
  else: false

proc drawRGBA*(pixels: ptr UncheckedArray[uint32]; w, h: int; dst: Rect;
               format = RGBAFormat.rgbOpaque): bool =
  ## Draw a full-resolution image into a logical destination rectangle.
  ## Falls back to blitRGBA only when source and destination sizes match.
  ## False means the driver cannot draw the requested image.
  if pixels == nil or w <= 0 or h <= 0 or dst.w <= 0 or dst.h <= 0 or
      w > int32.high div 4 or h > int32.high or w > int.high div 4 div h or
      dst.w > int32.high div 4 or dst.h > int32.high or
      dst.w > int.high div 4 div dst.h:
    return false
  if drawRelays.drawRGBA != nil:
    drawRelays.drawRGBA(pixels, w, h, dst, format)
  elif w == dst.w and h == dst.h:
    blitRGBA(pixels, w, h, dst, format)
  else:
    false

# Color constructors
proc color*(r, g, b: uint8; a: uint8 = 255): Color =
  Color(r: r, g: g, b: b, a: a)
