## An app's own shader effects (0.99.34): a fragment shader written once in GLSL and drawn by every
## GPU backend -- OpenGL (ES), Vulkan, Metal, Direct3D 11 and 12, WebGPU -- and, where the frames
## are the processor's, by a Nim proc of the app's for the same pixels.
##
## Write the effect's body (`glow.frag`):
##
## .. code-block:: glsl
##   layout(push_constant) uniform P { vec2 uSize; float uTime; float uSpeed; vec4 uTint; } p;
##   vec4 effect(vec2 uv, vec2 px) {
##     float d = length(uv - 0.5);
##     return vec4(p.uTint.rgb, p.uTint.a * (0.5 + 0.5 * sin(d * 30.0 - p.uTime * p.uSpeed)));
##   }
##
## and make it into every backend's language once, as the kit's own shaders are:
## `python3 tools/shaders.py --effect glow.frag` writes `glowfx.nim`, its `glowEffect`. Then:
##
## .. code-block:: nim
##   import retroui/effects, glowfx
##   drawEffect(rect(20, 20, 200, 120), glowEffect, [2.0'f32, 0.2, 0.6, 1.0, 1.0])
##
## The kit fills `uSize` (the effect's size, device pixels) and `uTime` (seconds, when the block has
## it: the effect then moves, a frame each 16 ms while it can be seen); the app's numbers fill the
## rest of the block in order. `effect` gives a pixel's colour, its alpha straight as the kit's
## pictures have it, at `uv` (0..1 from the top left) and `px` (device pixels from there);
## `picture(uv)` reads the bitmap given as `input`. The effect is drawn into a texture of its own
## -- once while nothing it reads changes -- and that texture drawn as a picture is.
##
## Where the processor draws the frames, `effect.cpu` (a Nim proc of the app's: the pixel at `u`,
## `v`, its block's numbers) gives the same picture; without one, the input is drawn as it is.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[tables, hashes, monotimes, times]
import gfx, core, gpubackend, gpushaders
import uirelays/coords

export GpuEffect, ShaderInfo, ShaderParam

type
  Slot = object
    tex, inTex: Tex
    w, h, iw, ih: int
    inStamp: uint64
    epoch, ver: int
    sum: uint64
    bmp: Bitmap
    used: MonoTime

var
  effectCount = 0
  slots: Table[uint64, Slot]
  started = getMonoTime()
  cpuInput: Bitmap         # (the picture `effectInput` reads, while the processor makes one)

proc newEffect*(info: ShaderInfo; es100, es300: string; spirv: openArray[uint32]; msl, hlsl, wgsl: string): GpuEffect =
  ## An effect made by `tools/shaders.py --effect` (its module calls this).
  result = GpuEffect(id: effectCount, info: info, es100: es100, es300: es300, spirv: @spirv, msl: msl,
                     hlsl: hlsl, wgsl: wgsl)
  inc effectCount

proc moves*(e: GpuEffect): bool =
  ## The effect's block has `uTime`: it changes by itself.
  for p in e.info.params:
    if p.name == "uTime": return true

proc effectBlock*(e: GpuEffect; w, h: int; time: float; params: openArray[float32]): seq[float32] =
  ## The effect's numbers as its block lays them out (a float each 4 bytes): `uSize` and `uTime` the
  ## kit's, `params` the rest in order -- what a backend sends and `effect.cpu` reads.
  result = newSeq[float32](max(1, e.info.paramBytes div 4))
  var i = 0
  for p in e.info.params:
    let at = p.offset div 4
    if p.name == "uSize":
      result[at] = float32(w)
      if p.floats > 1: result[at + 1] = float32(h)
    elif p.name == "uTime":
      result[at] = float32(time)
    else:
      for k in 0 ..< p.floats:
        if i < params.len and at + k < result.len: result[at + k] = params[i]
        inc i

proc effectInput*(u, v: float32): uint32 =
  ## (for `effect.cpu`) The picture given as `input` at `u`, `v` (0..1 from the top left): its nearest
  ## pixel, 0xAARRGGBB; 0 without one.
  let b = cpuInput
  if b == nil or b.w <= 0 or b.h <= 0 or b.px.len < b.w * b.h: return 0
  let x = clamp(int(u * float32(b.w)), 0, b.w - 1)
  let y = clamp(int(v * float32(b.h)), 0, b.h - 1)
  b.px[y * b.w + x]

proc keyOf(e: GpuEffect; key: string): uint64 = uint64(hash("effect:" & $e.id & ":" & key)) or 1'u64 shl 62

proc closeEffect*(e: GpuEffect; key = "") =
  ## The texture and picture kept for the effect drawn under `key` let go of (they are again when it
  ## is drawn). Those not drawn for 10 s go by themselves.
  let k = keyOf(e, key)
  if k notin slots: return
  let s = slots[k]
  if drawnWithGpu() and s.epoch == gpuEpoch():
    let be = gpuBackend()
    if s.tex != Tex(0): be.freeTexture(s.tex)
    if s.inTex != Tex(0): be.freeTexture(s.inTex)
  slots.del k

proc sweep(now: MonoTime) =
  var gone: seq[uint64]
  for k, s in slots:
    if (now - s.used).inSeconds >= 10: gone.add k
  for k in gone:
    let s = slots[k]
    if drawnWithGpu() and s.epoch == gpuEpoch():
      let be = gpuBackend()
      if s.tex != Tex(0): be.freeTexture(s.tex)
      if s.inTex != Tex(0): be.freeTexture(s.inTex)
    slots.del k

proc onGpu(s: var Slot; e: GpuEffect; k: uint64; dev: Rect; blk: seq[float32]; input: Bitmap; sum: uint64): bool =
  ## (drawn by the backend into the slot's texture -- again only when what it reads changed)
  let be = gpuBackend()
  if be.effect == nil: return false
  if s.epoch != gpuEpoch():
    s.tex = Tex(0)          # (all made before is gone with the context)
    s.inTex = Tex(0)
    s.w = 0
    s.iw = 0
    s.sum = 0
    s.epoch = gpuEpoch()
  if s.tex == Tex(0) or s.w != dev.w or s.h != dev.h:
    if s.tex != Tex(0): be.freeTexture(s.tex)
    s.tex = be.newTexture(dev.w, dev.h, tkTarget, nil)
    s.w = dev.w
    s.h = dev.h
    s.sum = 0
    if s.tex == Tex(0): return false
  var src = Tex(0)
  if input != nil and input.w > 0 and input.h > 0:
    let pic = if input.format == bfArgb32: input else: toFormat(input, bfArgb32)
    if pic.px.len >= pic.w * pic.h:
      if s.inTex == Tex(0) or s.iw != pic.w or s.ih != pic.h:
        if s.inTex != Tex(0): be.freeTexture(s.inTex)
        s.inTex = be.newTexture(pic.w, pic.h, tkColor, unsafeAddr pic.px[0])
        s.iw = pic.w
        s.ih = pic.h
        s.inStamp = stampOf(input)
      elif s.inStamp != stampOf(input):
        be.updateTexture(s.inTex, tkColor, 0, 0, pic.w, pic.h, unsafeAddr pic.px[0])
        s.inStamp = stampOf(input)
      src = s.inTex
  if s.sum != sum:
    if not be.effect(e, src, s.tex, blk): return false
    s.sum = sum
    inc s.ver
  # (told each frame it is drawn: a picture of other code's not drawn for 120 frames is forgotten)
  gpuShowBackendTexture(k, s.tex, s.w, s.h)
  true

proc drawEffect*(r: Rect; e: GpuEffect; params: openArray[float32] = []; input: Bitmap = nil; key = "") =
  ## Effect `e` drawn over `r` (logical pixels), its numbers `params` (the block's past `uSize` and
  ## `uTime`, in order), reading `input` (nil: none); `key` tells apart the same effect drawn in
  ## several places. Drawn again only when its numbers, size or input change -- or every frame, while
  ## it can be seen, when it moves (`uTime`).
  if e == nil or r.w <= 0 or r.h <= 0: return
  let now = getMonoTime()
  if slots.len > 0: sweep(now)
  let dev = rect(r.x * pxScale, r.y * pxScale, max(1, r.w * pxScale), max(1, r.h * pxScale))
  let moving = e.moves
  let time = if moving: (now - started).inMicroseconds.float / 1e6 else: 0.0
  let blk = effectBlock(e, dev.w, dev.h, time, params)
  var h: Hash = hashOf(blk) !& hash(dev.w) !& hash(dev.h)
  if input != nil: h = h !& hash(stampOf(input)) !& hash(cast[uint](input))
  let sum = uint64(!$h) or 1
  let k = keyOf(e, key)
  var s = slots.getOrDefault(k)
  s.used = now
  if moving: wakeInShown(r, 16, "an effect")
  if drawnWithGpu() and onGpu(s, e, k, dev, blk, input, sum):
    slots[k] = s
    drawGpuImage(k, dev, s.ver)
    return
  # (the processor's frames: the app's own proc for the effect's pixels, or the input as it is)
  if e.cpu == nil:
    slots[k] = s
    if input != nil: drawBitmap(r, input)
    return
  if s.bmp == nil or s.bmp.w != dev.w or s.bmp.h != dev.h:
    s.bmp = newBitmap(dev.w, dev.h)
    s.sum = 0
  if s.sum != sum:
    cpuInput = if input == nil or input.format == bfArgb32: input else: toFormat(input, bfArgb32)
    let fw = float32(dev.w)
    let fh = float32(dev.h)
    for y in 0 ..< dev.h:
      for x in 0 ..< dev.w:
        s.bmp.px[y * dev.w + x] = e.cpu((float32(x) + 0.5) / fw, (float32(y) + 0.5) / fh, blk)
    cpuInput = nil
    s.bmp.opaque = false
    changed(s.bmp)
    s.sum = sum
  slots[k] = s
  drawBitmap(r, s.bmp)
