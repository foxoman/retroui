## Vulkan's texture writes (0.99.4; 0.99.6 through the Vulkan backend itself): a texture written, the
## frame drawn on (a render pass begun), the same texture written again -- still in its copy layout,
## so no layout change ended the pass -- then read: both writes in it, and no copy ever recorded
## inside a render pass (`vulkanCopiesInPass`; Mali drew letters and cards' corners in pieces when it
## was). On lavapipe where there is no GPU; skipped without Vulkan that draws. CI runs it under
## Vulkan's validation layer too.

import std/strutils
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
      at(0, 0).int.toHex
check at(15, 15) == 0xFF0000FF'u32, "the third: blue " & at(15, 15).int.toHex
check at(8, 8) == 0xFFFF0000'u32 and at(N - 1, 0) == 0xFFFF0000'u32, "the first where the others did not go: red " &
      at(8, 8).int.toHex
be.target(Tex(0), true)
be.stop()
echo "test_vkupload: ", passed, " checks passed"
