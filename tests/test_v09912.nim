## 0.99.12: exact places, Vulkan straight to the window, the same features on more systems -- what
## can run without a window: a toast's buttons as Windows starts the app for them, the frame
## report's lines of how the kit draws, the shaders Vulkan alone has, and the GPU's shapes the very
## same pixels wherever they are drawn (by the CPU, then by the GPU: EGL off the screen, or the
## backend RETRO_TEST_GPU_API names).

import std/[os, strutils, math]
import retroui/uirelays/[coords, eglload, screen]
import retroui
import retroui/[wintoast, frameprof, gpushaders, gpubackend, videotexture]
import harness

putEnv("RETRO_GPU", "1")

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

# ---- a toast's buttons: all a press needs in its arguments, the activator's class -----------------------

let a = toastArgs(12, 1, "mail: inbox", "Mark as read ✓")
check parseToastArgs(a) == (true, "mail: inbox", "Mark as read ✓") and not parseToastArgs("12:-1").ok and
      not parseToastArgs("12:x:00:00").ok and not parseToastArgs("nonsense").ok,
      "Windows: a toast button's arguments carry its tag and its text, read back by an app started for it"
check "arguments=\"" & toastArgs(3, 0, "t", "Go") & "\"" in toastXml("T", "B", ["Go"], 3, tag = "t"),
      "...and its XML gives each button them"
let c = toastClsid("Retro.Toasts.mail")
check c.len == 38 and c[0] == '{' and c[^1] == '}' and c[15] == '4' and c[20] in {'8', '9', 'A', 'B'} and
      c == toastClsid("Retro.Toasts.mail") and c != toastClsid("Retro.Toasts.other"),
      "Windows: the toast activator's class id the app's own, the same each time (" & c & ")"

# ---- the frame report: how the kit draws ----------------------------------------------------------------

setReportFact("video", "OpenGL ES")
setReportFact("video", "Vulkan, the decoder's pictures read in place")
check frameReportFacts.len == 1 and frameReportText().startsWith("video: Vulkan, the decoder's pictures read in place\n"),
      "the frame report's lines of the kit's: one a name, the last said at its top"

# ---- the shaders: Vulkan's own, and Vulkan's SPIR-V told of an upright target ------------------------------

proc words(w: openArray[uint32]): string =
  for x in w:
    for k in 0 .. 3: result.add char((x shr (8 * k)) and 255)

check gpuVulkanShaderList.len == 2 and videoVertInfo.name == "vulkan/video.vert" and
      videoVertInfo.paramBytes == 32 and videoFragInfo.textures == @[("uVideo", 0)] and
      videoFragSpirv.len > 0 and videoVertSpirv.len > 0,
      "a video's shaders, Vulkan's alone (a decoder's YUV read through a sampler's conversion)"
var flipped = 0
for (info, spv) in [(glassFragGl.info, words(glassFragSpirv)), (materialFragGl.info, words(materialFragSpirv)),
                    (cutFragGl.info, words(cutFragSpirv)), (copyFragGl.info, words(copyFragSpirv)),
                    (lensFragGl.info, words(lensFragSpirv)), (downFragGl.info, words(downFragSpirv)),
                    (boxFragGl.info, words(boxFragSpirv))]:
  if "uFlipH" in spv and info.params.len > 0 and info.params[^1].name != "uFlipH": inc flipped
check flipped == 7 and "uFlipH" notin glassFragGl.es300 and "uFlipH" notin glassFragMsl and
      "uFlipH" notin glassFragWgsl and "uFlipH" notin glassFragHlsl,
      "the passes that read where their pixel is: told an upright target's height in Vulkan's SPIR-V " &
      "only (the window's image drawn straight), the other languages as they were"

# ---- video on Vulkan: asked for, off Android nothing changes ------------------------------------------

check not gpuVulkanVideo, "Vulkan's video way off by itself"
useVulkanVideo()
check gpuVulkanVideo, "...asked for with useVulkanVideo"
useVulkanVideo(false)

# ---- the GPU's shapes: the same pixels wherever they are drawn ----------------------------------------

var shift = 0
fakeDriver()
view = proc () =
  fill(rect(0, 0, W, H), color(255, 255, 255))
  let y = 20 + shift
  roundRect(rect(20, y, 150, 90), 23, color(40, 120, 220))
  roundFrame(rect(190, y, 120, 90), 17, 3.5, color(30, 30, 30), smooth = true)
  thickLine(340, float(y + 10), 450, float(y + 80), 5, color(230, 80, 80))
  arc(530, float(y + 45), 40, -PI / 3, PI * 0.9, 9, color(80, 160, 120))
  arc(530, float(y + 45), 22, 0.3, 2.5, 6, color(120, 60, 200), round = false)
  disc(80, float(y + 150), 31, color(250, 180, 40))
var egl: Egl
let gpuHere = directGpu or egl.openOffscreen(W, H)
if gpuHere and not directGpu:
  eglload.current = egl
  gpuRelays = GpuRelays(
    startGpu: proc (): bool = true,
    stopGpu: proc () = discard,
    swapGpu: proc (): bool = true,
    gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
    gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = 0,
    gpuReady: proc (): bool = true)
startApp("v0.99.12", W, H)
setGpuMode(gmCpu)

proc band(p: seq[uint32]; y0: int): seq[uint32] =
  for y in y0 ..< y0 + 190:
    for x in 0 ..< W: result.add p[y * W + x] and 0xFFFFFF'u32

proc shiftsExact(snap: proc (): seq[uint32]): bool =
  ## (drawn at 0, then 37 and 113 rows lower: each the same rows of pixels)
  var bands: seq[seq[uint32]]
  for s in [0, 37, 113]:
    shift = s
    invalidate()
    run(2)
    bands.add band(snap(), 20 + s - 10)
  bands[0] == bands[1] and bands[0] == bands[2]

check shiftsExact(proc (): seq[uint32] = pixels), "the CPU's shapes the same wherever they are drawn"

if not gpuHere:
  echo "test_v09912: ", passed, " checks passed (the GPU's skipped: no OpenGL here)"
  quit 0
setGpuMode(gmGpu)
invalidate()
run(3)
doAssert drawnWithGpu(), "the GPU draws"
check shiftsExact(proc (): seq[uint32] = gpuSnapshot()),
      "the GPU's shapes -- rounded, a frame, a line, arcs, a disc -- the very same pixels wherever they " &
      "are drawn (their edges worked out from the pixel's own place, 0.99.12)"

echo "test_v09912: ", passed, " checks passed"
