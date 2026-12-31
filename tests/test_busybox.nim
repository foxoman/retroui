## The busy box while what was recorded is being drawn (0.99.59, from Daftar): an emoji's picture is unpacked as its letter is
## drawn, its reader ticks, and past a quarter of a second the box was put on the screen in the middle of it -- a frame begun
## inside another. What was drawn so far and where to were gone: a page made by `pictureOnGpu` came out empty, and as it is
## made once and kept, stayed so. OpenGL ES 3 where EGL is, as test_gpupicture.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/os
import retroui
import retroui/[busy]
import retroui/uirelays/[eglload, screen]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

const (Red, Blue) = (0xC81E1E'u32, 0x1E1EC8'u32)
var slow = false
proc reader(cluster: string; size: int): EmojiPixels {.nimcall.} =
  # (asked at 32 as the text is laid out, to see whether there is one; at its size as it is drawn)
  if slow and size != 32:
    for i in 0 ..< 4:
      ticks += 120
      busyTick()
  result = EmojiPixels(w: size, h: size, px: newSeq[uint32](size * size))
  for v in result.px.mitems: v = 0xFF20A040'u32
emojiDrawn = reader

proc scene(e: string) =
  # (red over all of it, the emoji, then a blue square: lost are the red with what came before, the blue with what is after)
  fill(rect(0, 0, W, H), color(200, 30, 30))
  text(40, 60, e, color(0, 0, 0), style(size = 3))
  fill(rect(300, 200, 60, 60), color(30, 30, 200))

var kept: Bitmap
var face = ""
view = proc () =
  if kept != nil: drawBitmap(rect(0, 0, W, H), kept)
  elif face.len > 0: scene(face)

proc seen(): tuple[red, blue: int] =
  let b = framePicture()
  doAssert b != nil
  for v in b.px:
    if (v and 0xFFFFFF) == Red: inc result.red
    elif (v and 0xFFFFFF) == Blue: inc result.blue

putEnv("RETRO_GPU", "1")
fakeDriver()
startApp("Busy box", W, H)
var egl: Egl
if not directGpu:
  if not egl.openOffscreen(W, H):
    echo "test_busybox ok (no OpenGL here)"
    quit 0
  eglload.current = egl
  gpuRelays = GpuRelays(
    startGpu: proc (): bool = true,
    stopGpu: proc () = discard,
    swapGpu: proc (): bool = true,
    gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
    gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = 0,
    gpuReady: proc (): bool = true)
setGpuMode(gmGpu)
invalidate()
run()
run()
if not drawnWithGpu():
  echo "test_busybox ok (no GPU here)"
  quit 0

face = "\u{1F600}"
run(2)
let quick = seen()
check quick.red > W * H * 8 div 10 and quick.blue > 3000, "the scene as it is"

slow = true
kept = pictureOnGpu(proc () = scene("\u{1F697}"))
check kept != nil, "a picture of it, its emoji slow to come"
run(2)
let made = seen()
check abs(made.red - quick.red) < 2500 and made.blue == quick.blue, "is whole: " & $made & " as " & $quick

kept = nil
face = "\u{1F34E}"
run(2)
let shown = seen()
check abs(shown.red - quick.red) < 2500 and shown.blue == quick.blue, "and so is a frame: " & $shown

face = ""
slow = false
let b = pictureOf(rect(0, 0, 200, 200), proc () =
  slow = true
  scene("\u{1F431}"))
slow = false
var red = 0
for v in b.px:
  if (v and 0xFFFFFF) == Red: inc red
check red > 30000, "and a picture the processor makes: " & $red

echo "test_busybox ok (", passed, " checks)"
