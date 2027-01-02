## Vulkan's texture writes (0.99.4; 0.99.6 through the Vulkan backend itself): a texture written, the
## frame drawn on (a render pass begun), the same texture written again -- still in its copy layout,
## so no layout change ended the pass -- then read: both writes in it, and no copy ever recorded
## inside a render pass (`vulkanCopiesInPass`; Mali drew letters and cards' corners in pieces when it
## was). On lavapipe where there is no GPU; skipped without Vulkan that draws. CI runs it under
## Vulkan's validation layer too.

import std/[strutils, os]
import retroui/[vulkan, gpubackend]
import retroui/uirelays/coords

if not vulkanReady():
  echo "test_vkupload: skipped (no Vulkan: ", vulkanError(), ")"
  quit 0

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

const N = 16
vulkanBackendOffscreen(32, 32)
let be = vulkanBackend()
var why = ""
doAssert be.start(why), "Vulkan starts off the screen: " & why

var red = newSeq[uint32](N * N)
for p in red.mitems: p = 0xFF0000FF'u32           # (bytes R G B A: red)
var green = newSeq[uint32](8 * 8)
for p in green.mitems: p = 0xFF00FF00'u32         # (green)
var blue = newSeq[uint32](4 * 4)
for p in blue.mitems: p = 0xFFFF0000'u32          # (blue)

doAssert be.ready() and be.begin(32, 32, false)
let a = be.newTexture(N, N, tkTarget, addr red[0])                     # (written: its copy layout)
be.target(Tex(0), true)
be.clip(Rect())
be.clear(0x333333'u32, 255)                                            # (the frame drawn on: a pass)
be.updateTexture(a, tkTarget, 0, 0, 8, 8, addr green[0])              # (written again, nothing between)
be.clear(0x333333'u32, 255)
be.updateTexture(a, tkTarget, 12, 12, 4, 4, addr blue[0])             # (and again)
check vulkanCopiesInPass == 0, "no copy recorded inside a render pass (" & $vulkanCopiesInPass & ")"

# (read back as the renderer's rows lie: its last row first -- the rows as written, bottom up)
be.target(a, false)
var back: seq[uint32]
be.readBack(rect(0, 0, N, N), back)
proc at(x, y: int): uint32 = back[(N - 1 - y) * N + x]   # (row y of the texture as written)
check at(0, 0) == 0xFF00FF00'u32 and at(7, 7) == 0xFF00FF00'u32, "the second write in it: green " &
      at(0, 0).toHex
check at(15, 15) == 0xFF0000FF'u32, "the third: blue " & at(15, 15).toHex
check at(8, 8) == 0xFFFF0000'u32 and at(N - 1, 0) == 0xFFFF0000'u32, "the first where the others did not go: red " &
      at(8, 8).toHex

# (0.99.51) letters sent one after another: one copy of as many parts, whatever comes after it; a part over
# another of the same copy goes after it
proc filled(n: int; c: uint32): seq[uint32] =
  result = newSeq[uint32](n)
  for p in result.mitems: p = c
be.target(Tex(0), true)
let sheet = be.newTexture(64, 64, tkTarget, nil)
let made0 = vulkanCopiesMade
for i in 0 ..< 64:
  var one = filled(64, 0xFF000000'u32 or uint32(i * 3 + 1))
  be.updateTexture(sheet, tkTarget, (i mod 8) * 8, (i div 8) * 8, 8, 8, addr one[0])
be.clear(0x333333'u32, 255)
check vulkanCopiesMade - made0 == 1, "sixty-four letters sent: one copy (" & $(vulkanCopiesMade - made0) & ")"
var over = filled(16, 0xFF0000FF'u32)
var last = filled(16, 0xFF00FF00'u32)
be.updateTexture(sheet, tkTarget, 2, 2, 4, 4, addr over[0])
be.updateTexture(sheet, tkTarget, 4, 4, 4, 4, addr last[0])
be.target(sheet, false)
var seen: seq[uint32]
be.readBack(rect(0, 0, 64, 64), seen)
proc sheetAt(x, y: int): uint32 = seen[(63 - y) * 64 + x]
var right = true
for i in 1 ..< 64:
  # (read back as 0xAARRGGBB: the first byte written is the red one)
  if sheetAt((i mod 8) * 8 + 4, (i div 8) * 8 + 4) != (0xFF000000'u32 or (uint32(i * 3 + 1) shl 16)): right = false
check right, "... each in its place"
check sheetAt(2, 2) == 0xFFFF0000'u32 and sheetAt(5, 5) == 0xFF00FF00'u32 and sheetAt(7, 7) == 0xFF00FF00'u32,
      "one over another: the later one on it"
check vulkanCopiesInPass == 0, "none inside a render pass"

# (0.99.63, from Daftar) a heavy frame's rings let go of at the rest, and the pictures with them, at once
be.target(Tex(0), true)
proc fact(name: string): string =
  for (k, v) in gpuBackendFacts():
    if k == name: return v
proc megabytes(s: string): float = parseFloat(s.split(", ")[1].split(' ')[0])
proc heavy() =
  for i in 0 .. 1:                       # (a frame in each of the two slots)
    doAssert be.ready() and be.begin(32, 32, false)
    be.target(Tex(0), true)
    be.clear(0x333333'u32, 255)
    var photo = filled(1500 * 1000, 0xFF336699'u32)
    let t = be.newTexture(1500, 1000, tkColor, addr photo[0])
    doAssert be.present([])
    be.freeTexture(t)
heavy()
let after = megabytes(fact("Vulkan buffers"))
check after >= 8, "a picture of 6 MB sent in a frame: the rings grew (" & fact("Vulkan buffers") & ")"
sleep(300)                               # (the app rests some seconds after its last frame: the GPU has long finished)
be.rest()
check megabytes(fact("Vulkan buffers")) <= 1.1, "at rest: their first size again (" & fact("Vulkan buffers") & ")"
check fact("Vulkan let go of, not yet destroyed") == "0", "... and the pictures let go of are gone, not kept for the next frame"
let sentBefore = back.len
heavy()
back.setLen(0)
be.target(sheet, false)
seen.setLen(0)
be.readBack(rect(0, 0, 64, 64), seen)
check sheetAt(2, 2) == 0xFFFF0000'u32 and sentBefore > 0, "drawn on after it: the textures kept are as they were"
be.target(Tex(0), true)
be.stop()
echo "test_vkupload: ", passed, " checks passed"
