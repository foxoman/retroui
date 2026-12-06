## Vulkan's texture writes (0.99.4): a texture written, the frame drawn on (a render pass begun),
## the same texture written again -- still in its copy layout, so no layout change ended the pass --
## then read: both writes in it, and no copy ever recorded inside a render pass
## (`vkglCopiesInPass`; Mali drew letters and cards' corners in pieces when it was). The renderer's
## OpenGL ES done by Vulkan (lavapipe where there is no GPU); skipped without Vulkan that draws.
## CI runs it under Vulkan's validation layer too.

import std/strutils
import retroui/vulkan
import retroui/uirelays/screen

if not vulkanReady():
  echo "test_vkupload: skipped (no Vulkan: ", vulkanError(), ")"
  quit 0

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

type
  GLuint = uint32
  GLenum = uint32
  GenFn = proc (n: int32; ids: ptr GLuint) {.cdecl.}
  BindFn = proc (target: GLenum; id: GLuint) {.cdecl.}
  TexImageFn = proc (target: GLenum; level, internal, w, h, border: int32; format, typ: GLenum;
                     data: pointer) {.cdecl.}
  TexSubFn = proc (target: GLenum; level, x, y, w, h: int32; format, typ: GLenum; data: pointer) {.cdecl.}
  FbTexFn = proc (target, attach, textarget: GLenum; tex: GLuint; level: int32) {.cdecl.}
  ClearColorFn = proc (r, g, b, a: float32) {.cdecl.}
  ClearFn = proc (mask: uint32) {.cdecl.}
  ReadFn = proc (x, y, w, h: int32; format, typ: GLenum; data: pointer) {.cdecl.}
  FinishFn = proc () {.cdecl.}

const
  Tex2D = 0x0DE1'u32
  Rgba = 0x1908'u32
  UByte = 0x1401'u32
  Framebuffer = 0x8D40'u32
  Color0 = 0x8CE0'u32
  ColorBit = 0x4000'u32

let relays = vulkanRendererRelays(32, 32)
doAssert relays.startGpu(), "Vulkan starts off the screen"
template fn(T: typedesc; name: string): untyped =
  let p = relays.gpuProc(name)
  doAssert p != nil, name
  cast[T](p)
let genTextures = fn(GenFn, "glGenTextures")
let bindTexture = fn(BindFn, "glBindTexture")
let texImage2D = fn(TexImageFn, "glTexImage2D")
let texSubImage2D = fn(TexSubFn, "glTexSubImage2D")
let genFramebuffers = fn(GenFn, "glGenFramebuffers")
let bindFramebuffer = fn(BindFn, "glBindFramebuffer")
let framebufferTexture2D = fn(FbTexFn, "glFramebufferTexture2D")
let clearColor = fn(ClearColorFn, "glClearColor")
let clear = fn(ClearFn, "glClear")
let readPixels = fn(ReadFn, "glReadPixels")
let finish = fn(FinishFn, "glFinish")

const N = 16
var red = newSeq[uint32](N * N)
for p in red.mitems: p = 0xFF0000FF'u32           # (bytes R G B A: red)
var green = newSeq[uint32](8 * 8)
for p in green.mitems: p = 0xFF00FF00'u32         # (green)
var blue = newSeq[uint32](4 * 4)
for p in blue.mitems: p = 0xFFFF0000'u32          # (blue)

discard relays.gpuReady()
var a: GLuint
genTextures(1, addr a)
bindTexture(Tex2D, a)
texImage2D(Tex2D, 0, int32(Rgba), N, N, 0, Rgba, UByte, addr red[0])     # (written: its copy layout)
bindFramebuffer(Framebuffer, 0)
clearColor(0.2, 0.2, 0.2, 1)
clear(ColorBit)                                                          # (the frame drawn on: a pass)
bindTexture(Tex2D, a)
texSubImage2D(Tex2D, 0, 0, 0, 8, 8, Rgba, UByte, addr green[0])         # (written again, nothing between)
clear(ColorBit)
texSubImage2D(Tex2D, 0, 12, 12, 4, 4, Rgba, UByte, addr blue[0])        # (and again)
check vkglCopiesInPass == 0, "no copy recorded inside a render pass (" & $vkglCopiesInPass & ")"

var fb: GLuint
genFramebuffers(1, addr fb)
bindFramebuffer(Framebuffer, fb)
framebufferTexture2D(Framebuffer, Color0, Tex2D, a, 0)
var back = newSeq[uint32](N * N)
readPixels(0, 0, N, N, Rgba, UByte, addr back[0])
finish()
check back[0] == 0xFF00FF00'u32 and back[7 * N + 7] == 0xFF00FF00'u32, "the second write in it: green " &
      $back[0].int.toHex
check back[15 * N + 15] == 0xFFFF0000'u32, "the third: blue"
check back[8 * N + 8] == 0xFF0000FF'u32 and back[N - 1] == 0xFF0000FF'u32, "the first where the others did not go: red"
bindFramebuffer(Framebuffer, 0)
relays.stopGpu()
echo "test_vkupload: ", passed, " checks passed"
