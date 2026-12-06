## Frames shown by the GPU (0.99.1): the frame the CPU drew put on the window through a GPU's API
## -- its changed rows written where the GPU reads them, copied into the window's swapchain (or
## drawable) by the GPU and shown in step with the display -- instead of the driver's copy:
## Vulkan (X11, Windows), Direct3D 11 (Windows), Metal (macOS). Where the API is not there, or
## cannot show on the window, the driver shows frames as before.
##
## .. code-block:: nim
##   import retroui, retroui/gpuframes
##   showFramesWithGpu()          # or RETRO_GPU_FRAMES=1 (vulkan, d3d11, metal) in the environment
##   app "Hello", 400, 300:
##     label("Shown by the GPU")
##
## `faAuto` takes Metal on macOS, Direct3D 11 on Windows, Vulkan elsewhere. A frame with the
## system's own text in it (a script the kit's fonts lack) is shown the driver's way.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/os
import gfx, vulkan, d3d11frames, angle
export angleError, angleFound
import uirelays/screen

when defined(macosx):
  {.compile("metalframes.m", "-fobjc-arc").}
  {.passL: "-framework Metal -framework QuartzCore".}
  proc retro_metal_frames(view: pointer): cint {.importc, cdecl.}
  proc retro_metal_present(px: ptr UncheckedArray[uint32]; w, h: cint; rows: ptr cint; n, whole: cint): cint
    {.importc, cdecl.}
  proc retro_metal_frames_off() {.importc, cdecl.}
  proc retro_metal_error(): cstring {.importc, cdecl.}
  proc retro_metal_shown(): cint {.importc, cdecl.}

type
  FrameApi* = enum
    ## The GPU's API the frames are shown through.
    faAuto        ## the best here: Metal on macOS, Direct3D 11 on Windows, Vulkan elsewhere
    faVulkan
    faDirect3D11
    faMetal

var
  asked = faAuto
  inUse = faAuto                # (faAuto: none yet)
  tried = false
  lastError = ""
  metalRows: seq[cint]

proc start(w, h: int): bool =
  ## (the window's surface made with its first frame: the window there by then)
  if windowRelays.nativeWindow == nil:
    lastError = "the driver does not say what its window is"
    return false
  let (kind, a, b) = windowRelays.nativeWindow()
  if kind.len == 0: return false
  let api = if asked != faAuto: asked
            elif kind == "cocoa": faMetal
            elif kind == "win32": faDirect3D11
            else: faVulkan
  tried = true
  case api
  of faVulkan:
    if vulkanFrames(kind, a, b): inUse = faVulkan
    else: lastError = vulkanFramesError()
  of faDirect3D11:
    if kind == "win32" and d3d11Frames(b, w, h): inUse = faDirect3D11
    else: lastError = (if kind == "win32": d3d11FramesError() else: "Direct3D 11 shows on Windows' windows")
  of faMetal:
    when defined(macosx):
      if kind == "cocoa" and retro_metal_frames(a) != 0: inUse = faMetal
      else: lastError = (if kind == "cocoa": $retro_metal_error() else: "Metal shows on macOS' windows")
    else:
      lastError = "Metal is macOS'"
  of faAuto: discard
  inUse != faAuto

proc gpuPresent(px: ptr UncheckedArray[uint32]; w, h: int; rows: openArray[tuple[y0, y1: int]];
                whole: bool): bool {.nimcall, gcsafe.} =
  {.cast(gcsafe).}:
    if inUse == faAuto:
      if px == nil or tried: return false
      if not start(w, h):
        if tried: framePresenter = nil
        return false
    case inUse
    of faVulkan:
      if px == nil: return false
      result = vulkanFramePresent(px, w, h, rows, whole)
      if not result: lastError = vulkanFramesError()
    of faDirect3D11:
      if px == nil: return false
      result = d3d11FramePresent(px, w, h, rows, whole)
      if not result: lastError = d3d11FramesError()
    of faMetal:
      when defined(macosx):
        metalRows.setLen 0
        for (a, b) in rows:
          metalRows.add cint(a)
          metalRows.add cint(b)
        result = retro_metal_present(px, cint(w), cint(h), (if metalRows.len > 0: addr metalRows[0] else: nil),
                                     cint(rows.len), cint(ord(whole))) != 0
        if not result and px != nil: lastError = $retro_metal_error()
    of faAuto: discard

proc showFramesWithGpu*(api = faAuto) =
  ## The frames shown through the GPU's `api` from the next on, where they can be
  ## (`gpuFramesError` says why not).
  asked = api
  tried = false
  lastError = ""
  framePresenter = gpuPresent

proc showFramesTheDriversWay*() =
  ## The driver shows the frames again.
  framePresenter = nil
  case inUse
  of faVulkan: vulkanFramesOff()
  of faDirect3D11: d3d11FramesOff()
  of faMetal:
    when defined(macosx): retro_metal_frames_off()
  of faAuto: discard
  inUse = faAuto

proc framesShownWith*(): FrameApi =
  ## The API the frames are shown through now; `faAuto`: none, the driver shows them.
  if framePresenter == nil: faAuto else: inUse

proc gpuFramesShown*(): int =
  ## How many frames the GPU has shown.
  case inUse
  of faVulkan: vulkanFramesShown()
  of faDirect3D11: d3d11FramesShown()
  of faMetal:
    when defined(macosx): int(retro_metal_shown()) else: 0
  of faAuto: 0

proc gpuFramesError*(): string = lastError
  ## Why the frames are not shown by the GPU ("" when they are).

proc drawWithVulkan*() =
  ## (0.99.2) The frames drawn by the GPU renderer with Vulkan -- not only shown by it. (0.99.5: by
  ## its Vulkan backend, written straight against Vulkan; the first tried on Linux and Android
  ## anyway, then OpenGL.) Where there is no device that draws and shows on the window, OpenGL
  ## draws (`gpuDescription` says why). `RETRO_GPU_API=vulkan` does it too.
  setGpuApis([gaVulkan, gaGl])

proc drawWithVulkanGl*() =
  ## (0.99.5) The frames drawn through OpenGL ES on Vulkan -- `retroui/vkgl`, the kit's Vulkan way of
  ## 0.99.2 to 0.99.4 -- until the Vulkan backend has run on every device. `RETRO_GPU_API=vkgl` does it too.
  gpuRendererRelays = proc (): GpuRelays = vulkanRendererRelays()
  setGpuApis([gaGl])

proc drawnWithVulkan*(): bool = drawnWithGpu() and (gpuApi() == gaVulkan or vulkanRendererOn())
  ## (0.99.2) The frames are drawn by Vulkan now (its backend, or OpenGL ES on it).

proc drawWithAngle*() =
  ## (0.99.2) The frames drawn by the GPU renderer through ANGLE -- OpenGL ES drawn by Direct3D 11
  ## on Windows, by Metal on macOS -- where the app has ANGLE's libEGL and libGLESv2 beside it (or
  ## in $RETRO_ANGLE_DIR); else as before (`angleError` says why). `RETRO_GPU_API=angle` does it
  ## too, and an app with them beside it on Windows or macOS is drawn this way unless
  ## `RETRO_ANGLE=0`.
  gpuRendererRelays = proc (): GpuRelays = angleRendererRelays()

proc drawnWithAngle*(): bool = drawnWithGpu() and angleOn()
  ## (0.99.2) The frames are drawn through ANGLE now.

case getEnv("RETRO_GPU_API")
of "vkgl": drawWithVulkanGl()
of "angle": drawWithAngle()
else:
  when defined(windows) or defined(macosx):
    if getEnv("RETRO_ANGLE") != "0" and angleFound(): drawWithAngle()

case getEnv("RETRO_GPU_FRAMES")
of "1": showFramesWithGpu()
of "vulkan": showFramesWithGpu(faVulkan)
of "d3d11": showFramesWithGpu(faDirect3D11)
of "metal": showFramesWithGpu(faMetal)
else: discard
