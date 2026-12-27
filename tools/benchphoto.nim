## Times the photo engine's everyday work on a 12-megapixel image (4000 x
## 3000): compositing many layers, a brush stroke, filters, an adjustment
## layer, a layer style, type, the views made smaller, saving and opening;
## then a page of many small shapes and captions (the memory they take, and
## the composite), Image Trace, Pencil Sketch, type made shapes, a blend;
## then (0.99.52) a 4K document of twenty layers -- pictures, groups,
## adjustments, masks, a clip, styles --: what a day's work does to it.
##
##   nim c -r -d:release tools/benchphoto.nim
##
## (`-d:benchW=1000`: a smaller image; `BENCH_ONLY=composite|save`: only
## the steps whose names hold one of those, e.g. to profile them.)

import std/[monotimes, times, strutils, os, math, sequtils]
import retroui/[gfx, photo, photopaint, photofx, photoshapes, photostyles, photodevelop, textengine, photofiles, parallel,
                imagetrace, photoartistic, photovector]

proc rssMb(): int =
  ## (the memory in use, MB; 0 where it cannot be read)
  try:
    for l in lines("/proc/self/status"):
      if l.startsWith("VmRSS:"): return parseInt(l.splitWhitespace()[1]) div 1024
  except CatchableError: discard

proc ms(t: MonoTime): float = (getMonoTime() - t).inMicroseconds.float / 1000

let only = getEnv("BENCH_ONLY")          # (parts of the names, '|' between: only those timed)

proc wanted(name: string): bool =
  if only.len == 0: return true
  for part in only.split('|'):
    if part in name: return true

template bench(name: string; reps: int; body: untyped) =
  if wanted(name):
    body                                  # (once to warm up)
    let t0 = getMonoTime()
    for _ in 0 ..< reps: body
    echo alignLeft(name, 46), formatFloat(ms(t0) / reps.float, ffDecimal, 1).align(9), " ms"

const W {.intdefine: "benchW".} = 4000
const H = W * 3 div 4
const K = W / 4000

proc photoLike(d: Doc; L: Layer) =
  for y in 0 ..< H:
    for x in 0 ..< W:
      L.px[y * W + x] = argb(255, (x * 7 + y) and 255, (x + y * 3) and 255, (x xor y) and 255)
  inc L.ver

let d = newDoc(W, H, 0xFFFFFFFF'u32, dpi = 300)
d.photoLike(d.layers[0])
# ten layers: pictures, a mask, blend modes, a shape with a style, type
for i in 0 ..< 4:
  let L = d.addLayer("Photo " & $i)
  for y in 0 ..< H:
    for x in 0 ..< W:
      if (x div 400 + y div 300 + i) mod 3 != 0: L.px[y * W + x] = argb(200, (x + i * 40) and 255, y and 255, 128)
  inc L.ver
  L.mode = [bmNormal, bmMultiply, bmScreen, bmOverlay][i]
d.addLayerMask(mfRevealAll)
let sh = d.addShapeLayer(ShapeData(path: rectPath(500 * K, 500 * K, 3500 * K, 2500 * K, 60 * K), fill: solidPaint(0xFF2050C0'u32)), "Box")
sh.fx.fx[fxDropShadow] = LayerEffect(on: true, mode: bmMultiply, opacity: 60, color: 0xFF000000'u32, angle: 120,
                                distance: 20, size: 40)
sh.fx.fx[fxStroke] = LayerEffect(on: true, mode: bmNormal, opacity: 100, color: 0xFFFFFFFF'u32, size: 12)
sh.opacity = 80
var t = newText("The Pixel Revival", CharStyle(family: "", size: 220 * K, color: 0xFFFFFFFF'u32, hScale: 1, vScale: 1),
                600 * K, 1500 * K)
discard d.addTextLayer(t)
discard d.newAdjustmentLayer(Adjustment(kind: "Curves", args: @[3.0, 0, 0, 128, 150, 255, 255, 2, 0, 0, 255, 255,
                                                                2, 0, 0, 255, 255, 2, 0, 0, 255, 255]))
echo "layers: ", d.layers.len, ", threads: ", threadCount()

bench("composite, the whole image", 3):
  d.markAll()
  d.updateComposite()
bench("composite, a 400 x 400 part", 20):
  d.markDirty(rect(1800, 1300, 400, 400))
  d.updateComposite()
bench("views made smaller (1:4)", 5):
  d.markAll()
  d.updateComposite()
  discard d.mipLevel(2)

d.cur = 1
bench("brush stroke, 300 px soft, 40 dabs", 3):
  d.beginStep("Brush")
  var s = d.beginStroke(PaintOpts(tool: tkBrush, color: 0xFFFF0000'u32, opacity: 100), softTip(300), 400, 400)
  for k in 1 .. 40: s.strokeTo(400 + k.float * 60, 400 + k.float * 40)
  s.endStroke()
  d.endStep()
bench("brush stroke + composite of what it touched", 3):
  d.beginStep("Brush")
  var s = d.beginStroke(PaintOpts(tool: tkBrush, color: 0xFF00FF00'u32, opacity: 100), softTip(300), 400, 2400)
  for k in 1 .. 40: s.strokeTo(400 + k.float * 60, 2400 - k.float * 40)
  s.endStroke()
  d.endStep()
  d.updateComposite()
bench("Gaussian Blur 10 px, a layer", 2):
  d.beginStep("Blur")
  d.applyFilter(30, gaussianBlur(10))
  d.endStep()
bench("Add Noise, a layer", 2):
  d.beginStep("Noise")
  d.applyFilter(0, addNoise(10, true))
  d.endStep()
bench("layer style made again (shadow, stroke)", 3):
  sh.fx.fx[fxDropShadow].distance += 1     # (a changed style: made again)
  d.updateComposite()
bench("type layer drawn again", 5):
  var tt = d.layers[^2].text
  tt.x += 1
  d.setText(d.layers[^2], tt)
bench("undo + redo of a stroke", 3):
  d.undo()
  d.redo()
let tmp = getTempDir() / "retro-bench.rpd"
bench("save .rpd", 1):
  d.saveRpd(tmp)
bench("open .rpd", 1):
  discard loadRpd(tmp)
bench("flattened copy", 3):
  discard d.flattened()
removeFile(tmp)

# ---- a page of many small vector layers; Image Trace, Pencil Sketch, outlines, blends ----

block vectors:
  let before = rssMb()
  let p = newDoc(W, H, 0xFFFFFFFF'u32, dpi = 300)
  for k in 0 ..< 40:
    let x = float((k mod 8) * W div 8 + 20)
    let y = float((k div 8) * H div 5 + 20)
    discard p.addShapeLayer(ShapeData(path: ellipsePath(x, y, x + W.float / 10, y + H.float / 8),
                                      fill: solidPaint(0xFF2040C0'u32 + uint32(k * 3))))
  for k in 0 ..< 20:
    discard p.addTextLayer(newText("Caption " & $k, CharStyle(family: "", size: 40 * K, color: 0xFF202020'u32,
                                   hScale: 1, vScale: 1), 40 * K, float32(H div 21 * (k + 1))))
  echo alignLeft("60 shape and type layers: memory", 46), align($(rssMb() - before), 9), " MB"
  bench("composite, 60 small vector layers", 3):
    p.markAll()
    p.updateComposite()
  let small = d.flattened(0xFFFFFFFF'u32)
  let tw = min(W, 1200)
  let th = tw * 3 div 4
  var px = newSeq[uint32](tw * th)
  for y in 0 ..< th:
    for x in 0 ..< tw: px[y * tw + x] = small[(y * H div th) * W + x * W div tw]
  bench("Image Trace, 6 colors (1200 x 900)", 2):
    discard traceImage(px, tw, th, tracePreset(tp6Colors))
  bench("Image Trace, 16 colors (1200 x 900)", 1):
    discard traceImage(px, tw, th, tracePreset(tp16Colors))
  bench("Pencil Sketch, a layer", 2):
    d.beginStep("Sketch")
    d.applyFilter(0, pencilSketch(8, 50, 0, 0xFF000000'u32, 0xFFFFFFFF'u32))
    d.endStep()
  let tx = newText("Type made shapes, a line of it", CharStyle(family: "", size: 120 * K, color: 0xFF000000'u32,
                   hScale: 1, vScale: 1), 100, 300)
  bench("Convert to Shape, a line of type", 3):
    discard textShapes(tx)
  let a = ShapeData(path: ellipsePath(0, 0, 400, 400), fill: solidPaint(0xFFFF0000'u32))
  let b = ShapeData(path: starPath(2000, 0, 2400, 400), fill: solidPaint(0xFF0000FF'u32))
  bench("Make Blend, 64 steps (curves to corners)", 3):
    discard blendShapes(a, b, 64)

# ---- a 4K document of twenty layers (0.99.52) --------------------------------------------------------------------

if only.len == 0 or "4K" in only:
  let q = newDoc(3840, 2160, 0xFFFFFFFF'u32)
  for y in 0 ..< q.h:
    for x in 0 ..< q.w: q.layers[0].px[y * q.w + x] = argb(255, (x div 9 + y div 5) and 255, (x + y) div 24 and 255, 160 - (y div 14))
  inc q.layers[0].ver
  for i in 0 ..< 12:
    # (a picture of its own on part of the image, soft at its edge)
    let L = q.addLayer("Picture " & $(i + 1))
    let (cx, cy) = (320 + (i mod 4) * 1060, 380 + (i div 4) * 700)
    for y in max(0, cy - 420) ..< min(q.h, cy + 420):
      for x in max(0, cx - 640) ..< min(q.w, cx + 640):
        let e = max(abs(x - cx).float / 640, abs(y - cy).float / 420)
        let a = int(255 * clamp((1 - e) * 12, 0, 1))
        L.px[y * q.w + x] = argb(a, (x * (i + 2) div 7) and 255, (y * 3 div 5 + i * 20) and 255, (x + y * i) div 8 and 255)
    inc L.ver
    L.mode = [bmNormal, bmNormal, bmMultiply, bmNormal, bmScreen, bmNormal, bmOverlay, bmNormal, bmSoftLight, bmNormal,
              bmNormal, bmLuminosity][i]
    L.opacity = [100, 100, 80, 100, 70, 100, 60, 100, 100, 90, 100, 50][i]
    if i in [3, 7]:
      q.cur = q.layers.high
      q.addLayerMask(mfRevealAll)
      for y in 0 ..< q.h:
        for x in 0 ..< q.w: L.mask.px[y * q.w + x] = grayPx(clamp((x + y) div 12, 0, 255))
      inc L.mask.ver
    if i == 5: L.clipped = true
    if i in [1, 9]:
      L.fx.fx[fxDropShadow] = LayerEffect(on: true, mode: bmMultiply, opacity: 60, color: 0xFF000000'u32, angle: 120,
                                          distance: 14, size: 24)
  for (kind, args) in [("Curves", @[3.0, 0, 0, 128, 140, 255, 255, 2, 0, 0, 255, 255, 2, 0, 0, 255, 255, 2, 0, 0, 255, 255]),
                       ("Hue/Saturation", @[0.0, 10, 12, 0] & newSeq[float](18)), ("Invert", newSeq[float]()),
                       ("Curves", @[3.0, 0, 0, 128, 120, 255, 255, 2, 0, 0, 255, 255, 2, 0, 0, 255, 255, 2, 0, 0, 255, 255])]:
    let L = q.newAdjustmentLayer(Adjustment(kind: kind, args: args))
    if kind == "Invert": L.opacity = 15
  for at in [@[1, 2, 3], @[6, 7], @[11, 12]]:
    discard q.groupLayers(at.mapIt(min(it, q.layers.high)), "Group")
  echo "4K: ", q.layers.len, " layers, ", rssMb(), " MB in use"
  bench("4K: composite, the whole image", 3):
    q.markAll()
    q.updateComposite()
  for side in [20, 256]:
    bench("4K: composite after a change of " & $side & " x " & $side, 20):
      q.markDirty(rect(1900, 1000, side, side))
      q.updateComposite()
  q.cur = 0
  bench("4K: a brush stroke of 200 points, 100 px", 2):
    q.beginStep("Brush")
    var s = q.beginStroke(PaintOpts(tool: tkBrush, color: 0xFFFF0000'u32, opacity: 100), softTip(100), 300, 300)
    for k in 1 .. 200:
      s.strokeTo(300 + k.float * 16, 1000 + 600 * sin(k.float / 14))
      q.updateComposite()
    s.endStroke()
    q.endStep()
  bench("4K: Gaussian Blur 20 px, a layer", 2):
    q.beginStep("Blur")
    q.applyFilter(60, gaussianBlur(20))
    q.endStep()
  bench("4K: undo and redo of it", 3):
    q.undo()
    q.redo()
  bench("4K: Unsharp Mask, a layer", 2):
    q.beginStep("Sharpen")
    q.applyFilter(30, unsharpMask(80, 4, 2))
    q.endStep()
  bench("4K: flattened copy", 2):
    discard q.flattened()
  bench("4K: Image Size, a half (and undone)", 1):
    q.snapStep("Image Size")
    q.imageSize(q.w div 2, q.h div 2)
    q.endStep()
    q.undo()
  let f = getTempDir() / "retro-bench-4k"
  bench("4K: save .rpd", 1): q.saveRpd(f & ".rpd")
  bench("4K: open .rpd", 1): discard loadRpd(f & ".rpd")
  bench("4K: save .psd", 1): q.savePsd(f & ".psd")
  bench("4K: open .psd", 1): discard loadPsd(f & ".psd")
  bench("4K: a .png of it", 1): q.exportPicture(f & ".png", defaultExport(efPng))
  if fileExists(f & ".psd"): echo "4K: its .psd ", getFileSize(f & ".psd") div 1_000_000, " MB"
  bench("4K: 16 bits: composite, the whole image", 2):
    if q.depth != 16: q.setDepth(16)
    q.markAll()
    q.updateComposite()
  for e in [".rpd", ".psd", ".png"]: removeFile(f & e)
