## What Now Playing asked for (0.99.10): a picture drawn in a rounded or a squircle's shape
## (`drawBitmap(r, b, radius, squircle)`, `beginMask(r, c, squircle)`) by the CPU, then by the
## GPU (EGL off the screen, or the backend RETRO_TEST_GPU_API names) the same; the glass material
## over the app's own picture with nothing blurred (`gsTint`) and the shape of its corners
## (`glassCorner`); a see-through Vulkan window's swapchain composited with its alpha.

import std/[os, strutils]
import retroui/uirelays/[coords, eglload, screen]
import retroui
import retroui/[floating, wallpaper]
when not (defined(macosx) or defined(ios)):
  import retroui/vulkan {.all.}    # (its swapchain's alpha: the kit's Vulkan backend's own)
import harness

putEnv("RETRO_GPU", "1")

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

proc hex(p: uint32): string = toHex(p and 0xFFFFFF, 6)
proc near(p, q: uint32; d = 3): bool =
  for sh in [0, 8, 16]:
    if abs(int((p shr sh) and 255) - int((q shr sh) and 255)) > d: return false
  true

# (0.99.10, as Now Playing found them)
when not (defined(macosx) or defined(ios)):
  # (the swapchain's alpha: opaque for a window whole, pre-multiplied for a see-through one)
  check compositeFor(1 or 2 or 8, false) == 1 and compositeFor(1 or 2 or 8, true) == 2,
        "a see-through window's swapchain pre-multiplied where the surface offers OPAQUE too"
  check compositeFor(1 or 8, true) == 8 and compositeFor(1, true) == 1 and compositeFor(8, false) == 8,
        "...else the system's own (INHERIT), else what there is"

# (the wallpaper's file read -- big-endian width and height, then RGBA rows --, made frosted)
let wp = wallpaperFrom("\0\0\0\x02\0\0\0\x01" & "\x10\x20\x30\xFF" & "\x40\x50\x60\x80")
check wp != nil and wp.w == 2 and wp.h == 1 and wp.px[0] == 0xFF102030'u32 and wp.px[1] == 0x80405060'u32,
      "the wallpaper's pixels read as the kit's (0xAARRGGBB)"
check wallpaperFrom("\0\0\0\x09\0\0\0\x09") == nil, "...nil for a file cut short"
let big = newBitmap(400, 300)
for y in 0 ..< 300:
  for x in 0 ..< 400: big.px[y * 400 + x] = if (x div 10 + y div 10) mod 2 == 0: 0xFF000000'u32 else: 0xFFFFFFFF'u32
changed(big)
let frost = blurredPicture(big, 40)
var lo = 255
var hi = 0
for p in frost.px:
  lo = min(lo, int(p and 255))
  hi = max(hi, int(p and 255))
check frost.w < 400 and frost.h < 300 and frost.w >= 400 div 16 and hi - lo < 60,
      "blurredPicture: smaller, a checkerboard made near one gray (" & $frost.w & "x" & $frost.h & ", " &
      $lo & " to " & $hi & ")"
when defined(macosx) or defined(windows):
  # (0.99.11: the desktop's own picture is read there -- a CI runner has one)
  let desk = wallpaperPicture()
  check desk == nil or (desk.w > 0 and desk.h > 0 and max(desk.w, desk.h) <= 1024),
        "a desktop: its wallpaper, if it has one, 1024 pixels at most"
elif not defined(android):
  check wallpaperPicture() == nil and floatingPlace() == (0, 0, 0, 0),
        "a desktop with no wallpaper set: no picture, no floating window's place"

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

let pic = newBitmap(200, 160)
for i in 0 ..< pic.px.len: pic.px[i] = 0xFF2060C0'u32
changed(pic)
let stripes = newBitmap(240, 160)
for y in 0 ..< 160:
  for x in 0 ..< 240: stripes.px[y * 240 + x] = if x mod 2 == 0: 0xFF000000'u32 else: 0xFFFFFFFF'u32
changed(stripes)
var tint = gsTint
fakeDriver()
view = proc () =
  fill(rect(0, 0, W, H), color(255, 255, 255))
  drawBitmap(rect(20, 20, 200, 160), pic, 60)                   # (a circle's corners)
  drawBitmap(rect(240, 20, 200, 160), pic, 60, squircle = true) # (a squircle's)
  drawBitmap(rect(20, 260, 240, 160), stripes)
  glassMaterial(rect(40, 280, 200, 120), show = tint)
startApp("v0.99.10", W, H)
setGpuMode(gmCpu)
cheapGlassAuto = false
glassRecipeLight.clearShows = 0.6               # (the picture under it plain to see)
glassRecipeDark.clearShows = 0.6

proc corners(px: proc (x, y: int): uint32; who: string): seq[uint32] =
  invalidate()
  run(2)
  let white = 0xFFFFFF'u32
  check (px(21, 21) and white) == white and (px(218, 178) and white) == white and
        (px(120, 100) and white) == 0x2060C0'u32,
        who & ": a picture with its corners rounded: none of it there, all of it in the middle (" &
        hex(px(21, 21)) & ", " & hex(px(120, 100)) & ")"
  # (at 45 degrees a squircle reaches further into its corner than a circle as long)
  check (px(240 + 14, 20 + 14) and white) == 0x2060C0'u32 and (px(20 + 14, 20 + 14) and white) == white,
        who & ": a squircle's corner fuller than a circle's (" & hex(px(254, 34)) & ", " & hex(px(34, 34)) & ")"
  for (x, y) in [(37, 37), (38, 38), (39, 39), (30, 47), (47, 30), (250, 30), (252, 31), (245, 40),
                 (241, 60)]:
    result.add px(x, y)

proc tinted(px: proc (x, y: int): uint32; who: string) =
  tint = gsTint
  invalidate()
  run(2)
  let a = px(140, 340)
  let b = px(141, 340)
  check not near(a, b, 60), who & ": gsTint -- the app's own picture under the pane seen as it is, not " &
        "blurred (" & hex(a) & " beside " & hex(b) & ")"
  tint = gsClear
  invalidate()
  run(2)
  check near(px(140, 340), px(141, 340), 20), who & ": gsClear blurs it (" & hex(px(140, 340)) & ")"

let cpu = corners(proc (x, y: int): uint32 = px(x, y), "the CPU")
tinted(proc (x, y: int): uint32 = px(x, y), "the CPU")
let (c, sq) = glassCorner(rect(0, 0, 400, 300))
check sq and c > dpf(glassRecipe().radius), "glassCorner: the material's squircle, reaching further than its radius (" &
      $c & ")"

if not gpuHere:
  echo "test_v09910: ", passed, " checks passed (the GPU's skipped: no OpenGL here)"
  quit 0

setGpuMode(gmGpu)
invalidate()
run(3)
doAssert drawnWithGpu(), "the GPU draws"
let gpx = proc (x, y: int): uint32 = gpuSnapshot()[y * W + x]
let gpu = corners(gpx, "the GPU")
var worst = 0
for i in 0 ..< cpu.len:
  for sh in [0, 8, 16]:
    worst = max(worst, abs(int((cpu[i] shr sh) and 255) - int((gpu[i] shr sh) and 255)))
check worst <= 4, "the corners' edges the GPU's as the CPU's (worst " & $worst & ")"
tinted(gpx, "the GPU")

if not directGpu:
  # (a swap that waits 12 ms, as one in step with the screen's refresh does: `frameTime` holds the
  # wait, `frameWork` -- the frame's own cost -- does not)
  gpuRelays.swapGpu = proc (): bool =
    os.sleep(12)
    true
  for i in 0 ..< 60:
    invalidate()                               # (each frame put on the screen)
    discard beginFrame()
    view()
    endFrame()
  check frameTime() >= 10 and frameWork() < frameTime() - 8 and screenWaitMs() >= 10,
        "frameWork: a frame's cost without the wait on the screen (" & $frameWork() & " ms of " &
        $frameTime() & ")"
echo "test_v09910: ", passed, " checks passed"
