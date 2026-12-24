## PDF pages drawn on several threads at once (0.99.48; found in Waraq, a reader that draws the pages on
## both sides of the open ones ahead): strokes, dashes, joins, fills, words of two scripts and pictures, eight
## pages on four threads, over and over -- each page the very pixels it is when drawn alone. Before, a
## stroke's lists were shared by the threads (`{.threadvar.}` on a list of names is the last name's):
## lines went missing, and now and then the heap broke.
##
## `nim c -r --cc:clang -d:useMalloc --debugger:native --passC:-fsanitize=thread --passL:-fsanitize=thread`
## says where threads share what they should not.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, math]
import retroui/[gfx, pdf, pdfview]

const
  Pages = 8
  Threads = 4
  Rounds = 6
  Side = 420

let dir = getTempDir() / "retro-pages-at-once"
removeDir(dir)
createDir(dir)
let path = dir / "strokes.pdf"

var doc = newPdf("Strokes")
for n in 0 ..< Pages:
  let p = doc.addPage(A5)
  for i in 0 ..< 70:
    p.lineWidth(0.3 + float((i + n) mod 7) * 0.6)
    p.strokeColor(color(uint8(i * 3), uint8(n * 30), uint8(255 - i * 3)))
    p.dash(if i mod 5 == 0: @[4.0, 2.0] else: @[])
    p.moveTo(mm(10), mm(8) + float(i) * 7)
    p.lineTo(mm(60) + float((i * 13 + n * 7) mod 90), mm(12) + float(i) * 6.5)
    p.curveTo(mm(80), mm(10) + float(i) * 5, mm(100), mm(150) - float(i) * 5, mm(135), mm(20) + float(i) * 6)
    p.lineTo(mm(120), mm(30) + float((i * 17) mod 300))
    p.stroke()
  p.dash(@[])
  p.box(mm(15), mm(45.0 + float(n)), mm(20), mm(10), fill = color(200, 30, 30))
  p.text(mm(15), mm(20), "Page " & $(n + 1) & " of strokes", size = 16, bold = true)
  p.text(mm(15), mm(190), "صفحة " & $(n + 1), size = 14)
  var pic = newBitmap(8, 8)
  for i in 0 ..< 64: pic.px[i] = 0xFF000000'u32 or uint32(i * 4000 + n * 999)
  p.image(pic, mm(100), mm(170), mm(20), mm(20))
doc.save(path)

proc sum(b: Bitmap): uint64 =
  # (FNV over its pixels: the same picture or not)
  result = 0xcbf29ce484222325'u64
  if b == nil: return 0
  for v in b.px: result = (result xor uint64(v)) * 0x100000001b3'u64

var alone: array[Pages, uint64]
for n in 0 ..< Pages:
  alone[n] = sum(pdfPage(path, n, Side, Side))
  doAssert alone[n] != 0, "page " & $n & " is drawn"
for n in 1 ..< Pages: doAssert alone[n] != alone[0], "the pages differ"

var wrong: array[Threads, int]
proc draw(t: int) {.thread.} =
  {.cast(gcsafe).}:
    for r in 0 ..< Rounds:
      for k in 0 ..< Pages:
        let n = (k * (2 * t + 1) + r) mod Pages        # (each its own order: two on different pages)
        if sum(pdfPage(path, n, Side, Side)) != alone[n]: inc wrong[t]
var th: array[Threads, Thread[int]]
for t in 0 ..< Threads: createThread(th[t], draw, t)
joinThreads(th)
doAssert wrong == default(array[Threads, int]), "every page as when drawn alone (wrong: " & $wrong & " of " &
         $(Rounds * Pages) & " each)"
echo "test_pagesatonce: ", Threads * Rounds * Pages, " pages on ", Threads, " threads, each as when drawn alone"
