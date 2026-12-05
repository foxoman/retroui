## ANGLE (0.99.2): the GPU renderer's OpenGL ES drawn by Direct3D 11 on Windows and by Metal
## on macOS -- Google's libEGL and libGLESv2, loaded at run time where an app has them (in
## $RETRO_ANGLE_DIR, next to its program, or in a macOS app's Frameworks folder). The kit never
## ships them: an app that wants them puts them beside itself (Chrome, Edge and VS Code have
## them, `libEGL.dll` and `libGLESv2.dll`); without them nothing changes.
##
## .. code-block:: nim
##   import retroui, retroui/gpuframes
##   drawWithAngle()              # or RETRO_GPU_API=angle in the environment
##   app "Hello", 400, 300:
##     label("Drawn by Direct3D 11 through ANGLE")
##
## Where Windows' own OpenGL is old or missing (a driver from the box, a virtual machine) and on
## macOS -- whose OpenGL is gone in all but name -- the frames are drawn by the GPU this way. On
## Linux an ANGLE build draws through Vulkan or OpenGL (RETRO_ANGLE_DIR, for trying it).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/os
import uirelays/[coords, eglload, screen]

when defined(macosx):
  {.passL: "-lobjc".}
  proc sel_registerName(name: cstring): pointer {.importc, cdecl.}
  proc objc_msgSend() {.importc, cdecl.}

var
  aEgl: Egl
  aGen = 0
  aOn = false
  aError = ""

proc angleFiles(base: string): seq[string] =
  ## (where ANGLE's library `base` may be, first the likeliest)
  let file = when defined(windows): base & ".dll"
             elif defined(macosx): base & ".dylib"
             else: base & ".so"
  let dir = getEnv("RETRO_ANGLE_DIR")
  if dir.len > 0: result.add dir / file
  result.add getAppDir() / file
  when defined(macosx): result.add getAppDir() / ".." / "Frameworks" / file

proc angleFound*(): bool =
  ## ANGLE's libEGL is where this app looks for it.
  for f in angleFiles("libEGL"):
    if fileExists(f): return true

proc angleError*(): string = aError
  ## Why the frames are not drawn through ANGLE ("" when they are, or it was not tried).

proc angleOn*(): bool = aOn
  ## The GPU renderer draws through ANGLE now.

proc fail(why: string): bool =
  aError = why
  false

proc layerOf(view: pointer): pointer =
  ## (macOS: the view's Core Animation layer, made -- ANGLE's Metal draws into a layer of it)
  when defined(macosx):
    let sendBool = cast[proc (o, s: pointer; b: uint8) {.cdecl.}](objc_msgSend)
    let send = cast[proc (o, s: pointer): pointer {.cdecl.}](objc_msgSend)
    let getScale = cast[proc (o, s: pointer): float64 {.cdecl.}](objc_msgSend)
    let setScale = cast[proc (o, s: pointer; v: float64) {.cdecl.}](objc_msgSend)
    sendBool(view, sel_registerName("setWantsLayer:"), 1)
    result = send(view, sel_registerName("layer"))
    # (its pixels the screen's: the frame is drawn in device pixels, a Retina screen's two a point)
    let window = send(view, sel_registerName("window"))
    if result != nil and window != nil:
      setScale(result, sel_registerName("setContentsScale:"), getScale(window, sel_registerName("backingScaleFactor")))
  else: result = view

proc angleStart(): bool =
  if aOn: return true
  if not angleFound(): return fail("no libEGL of ANGLE next to the app (or in $RETRO_ANGLE_DIR)")
  if windowRelays.nativeWindow == nil: return fail("the driver does not say what its window is")
  let (kind, a, b) = windowRelays.nativeWindow()
  var display, win: pointer
  var backend = EGL_PLATFORM_ANGLE_TYPE_DEFAULT_ANGLE
  case kind
  of "win32":
    win = b
    backend = EGL_PLATFORM_ANGLE_TYPE_D3D11_ANGLE
  of "cocoa":
    win = layerOf(a)
    backend = EGL_PLATFORM_ANGLE_TYPE_METAL_ANGLE
  of "x11":
    display = a
    win = b
  else: return fail(if kind.len == 0: "no window yet" else: "ANGLE does not draw on a " & kind & " window")
  if win == nil: return fail("no window yet")
  if not aEgl.openAngle(angleFiles("libEGL"), angleFiles("libGLESv2"), backend, display, win):
    return fail("ANGLE's EGL did not start (error " & $aEgl.lastError() & ")")
  inc aGen
  aOn = true
  aError = ""
  true

proc angleStop() =
  if aOn: aEgl.close()
  aOn = false

proc angleRendererRelays*(): GpuRelays =
  ## The relays the GPU renderer draws through ANGLE with (`gpuRendererRelays`): its EGL on the
  ## driver's window (`windowRelays.nativeWindow`).
  GpuRelays(
    startGpu: angleStart,
    stopGpu: angleStop,
    swapGpu: proc (): bool = aOn and aEgl.swap(),
    gpuProc: proc (name: cstring): pointer = (if aOn: aEgl.glProc(name) else: nil),
    gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = aGen,
    gpuReady: proc (): bool = aOn,
    gpuBufferAge: proc (): int = (if aOn: aEgl.bufferAge() else: 0),
    swapGpuDamage: proc (rects: openArray[Rect]): bool =
      if not aOn: return false
      var r = newSeq[tuple[x, y, w, h: int]](rects.len)
      for i, q in rects: r[i] = (q.x, q.y, q.w, q.h)
      aEgl.swapDamaged(r, aEgl.surfaceHeight()))
