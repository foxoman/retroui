## (0.99.60) What other programs read right and the kit did not, and text that the system draws -- a script the kit's
## fonts lack -- in the size and weight it is asked for.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, sets]
import retroui, retroui/[gfx, imaging, imageformats, wholefile, xlsx, zip]
import retroui/uirelays/screen
import harness

fakeDriver()

# ---- the system's text ------------------------------------------------------------------------------

var opened: seq[(int, FontStyles)]
fontRelays.openFont = proc (path: string; size: int; style: FontStyles; metrics: var FontMetrics): Font =
  opened.add (size, style)
  Font(opened.len)
proc wideOf(f: Font; s: string): int = s.len * opened[int(f) - 1][0] div 6 + (if FontStyle.bold in opened[int(f) - 1][1]: 10 else: 0)
fontRelays.measureText = proc (f: Font; text: string): TextExtent = TextExtent(w: wideOf(f, text), h: opened[int(f) - 1][0])
fontRelays.renderText = proc (f: Font; text: string; fg: Color; px: var seq[uint32]): TextExtent =
  result = TextExtent(w: wideOf(f, text), h: opened[int(f) - 1][0])
  px = newSeq[uint32](result.w * result.h)
  for p in px.mitems: p = 0xFFFFFFFF'u32
systemLays = true

const words = "\u4F60\u597D"            # (no font of the kit's has these)
let small = textWidth(words, TextStyle())
let large = textWidth(words, TextStyle(size: 2))
let bold = textWidth(words, TextStyle(size: 2, bold: true))
doAssert large in 2 * small - 1 .. 2 * small + 1, $(small, large)
doAssert bold == large + 10, $(large, bold)

proc inked(): tuple[w, h: int] =
  var x0, y0 = high(int)
  var x1, y1 = -1
  for y in 100 ..< 200:
    for x in 100 ..< 400:
      if px(x, y) == 0x0000FF'u32: (x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y))
  (x1 - x0 + 1, y1 - y0 + 1)

openApp("Text", W, H)
var st = TextStyle()
view = proc () =
  fill(rect(0, 0, W, H), color(255, 255, 255))
  text(100, 100, words, color(0, 0, 255), st)
run(2)
let one = inked()
st = TextStyle(size: 2, bold: true)
run(2)
let two = inked()
doAssert one.w == small and two.w == bold, $(one, two, small, bold)
doAssert two.h > one.h * 3 div 2, $(one, two)

# ---- pictures ---------------------------------------------------------------------------------------

proc le(n, bytes: int): string = (for i in 0 ..< bytes: result.add char((n shr (8 * i)) and 255))

proc tiff(photo, spp: int; samples: string; w, h: int; cmap: seq[int] = @[]): string =
  ## A plain one, uncompressed, 8 bits a sample.
  var tags: seq[(int, int, int, int)]     # (tag, type, count, value)
  let data = 8
  let after = data + samples.len
  var more = ""
  tags.add (256, 3, 1, w)
  tags.add (257, 3, 1, h)
  if spp == 1: tags.add (258, 3, 1, 8)
  else:
    tags.add (258, 3, spp, after + more.len)
    for _ in 1 .. spp: more.add le(8, 2)
  tags.add (259, 3, 1, 1)
  tags.add (262, 3, 1, photo)
  tags.add (273, 4, 1, data)
  tags.add (277, 3, 1, spp)
  tags.add (278, 3, 1, h)
  tags.add (279, 4, 1, samples.len)
  if cmap.len > 0:
    tags.add (320, 3, cmap.len, after + more.len)
    for v in cmap: more.add le(v, 2)
  if photo == 6: tags.add (530, 3, 2, 0x00010001)
  result = "II*\0" & le(after + more.len, 4) & samples & more & le(tags.len, 2)
  for (tag, kind, n, v) in tags: result.add le(tag, 2) & le(kind, 2) & le(n, 4) & le(v, 4)
  result.add le(0, 4)

proc rgb(b: Bitmap; i: int): uint32 = uint32(b.px[i]) and 0xFFFFFF'u32

block paletteOf8Bits:
  var cmap = newSeq[int](768)
  for (i, c) in {1: 0xFF8000, 200: 0x102030}:
    (cmap[i], cmap[256 + i], cmap[512 + i]) = ((c shr 16) * 257, ((c shr 8) and 255) * 257, (c and 255) * 257)
  let b = decodeTiff(tiff(3, 1, "\1\xC8\0\1", 2, 2, cmap))
  doAssert b.rgb(0) == 0xFF8000'u32 and b.rgb(1) == 0x102030'u32 and b.rgb(2) == 0, toHex(b.rgb(0))

block lightAndColor:
  let b = decodeTiff(tiff(6, 3, "\x4C\x55\xFF\x96\x2C\x15\x1D\xFF\x6B\xFF\x80\x80", 2, 2))      # (red, green, blue, white as YCbCr)
  for (i, want) in {0: 0xFF0000, 1: 0x00FF00, 2: 0x0000FF, 3: 0xFFFFFF}:
    for k in [0, 8, 16]: doAssert abs(((int(b.rgb(i)) shr k) and 255) - ((want shr k) and 255)) <= 2, $i & " " & toHex(b.rgb(i))

proc bmp(bits: int; masks: seq[int]; rows: string; w, h: int): string =
  let at = 54 + 4 * masks.len
  "BM" & le(at + rows.len, 4) & le(0, 4) & le(at, 4) & le(40, 4) & le(w, 4) & le(h, 4) & le(1, 2) & le(bits, 2) & le((if masks.len > 0: 3 else: 0), 4) & le(rows.len, 4) &
    le(0, 16) & (block: (var s = ""; for m in masks: s.add le(m, 4); s)) & rows

block masks:
  let b = decodeBmp(bmp(16, @[0xF800, 0x07E0, 0x001F], le(0xF800, 2) & le(0x07E0, 2) & le(0x001F, 2) & le(0xFFFF, 2), 2, 2))
  doAssert [b.rgb(2), b.rgb(3), b.rgb(0), b.rgb(1)] == [0xFF0000'u32, 0x00FF00, 0x0000FF, 0xFFFFFF]
  let c = decodeBmp(bmp(32, @[0x000000FF, 0x0000FF00, 0x00FF0000], le(0x00332211, 4) & le(0x000000FF, 4), 2, 1))
  doAssert [c.rgb(0), c.rgb(1)] == [0x112233'u32, 0xFF0000]
  let d = decodeBmp(bmp(16, @[], le(0x7C00, 2) & le(0x001F, 2), 2, 1))        # (5-5-5, as before)
  doAssert [d.rgb(0), d.rgb(1)] == [0xFF0000'u32, 0x0000FF]

# ---- files ------------------------------------------------------------------------------------------

block ontoItself:
  let dir = getTempDir() / "retroui-mended"
  createDir dir
  let a = dir / "a.txt"
  writeFile(a, "the only copy")
  copyFully(a, a)
  doAssert readFile(a) == "the only copy"
  when defined(posix):
    removeFile(dir / "b.txt")
    createSymlink(a, dir / "b.txt")
    copyFully(a, dir / "b.txt")
    doAssert readFile(a) == "the only copy"
  removeDir dir

block timesInASheet:
  let file = getTempDir() / "retroui-times.xlsx"
  var z = newZipWriter()
  z.addFile("[Content_Types].xml", "<?xml version=\"1.0\"?><Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"/>")
  z.addFile("xl/workbook.xml", "<?xml version=\"1.0\"?><workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"><sheets><sheet name=\"S\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>")
  z.addFile("xl/_rels/workbook.xml.rels", "<?xml version=\"1.0\"?><Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet1.xml\"/></Relationships>")
  z.addFile("xl/styles.xml", "<?xml version=\"1.0\"?><styleSheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><cellXfs count=\"3\"><xf numFmtId=\"0\"/><xf numFmtId=\"21\"/><xf numFmtId=\"22\"/></cellXfs></styleSheet>")
  z.addFile("xl/worksheets/sheet1.xml", "<?xml version=\"1.0\"?><worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><sheetData><row r=\"1\"><c r=\"A1\" s=\"1\"><v>0.254259259259259</v></c><c r=\"B1\" s=\"1\"><v>0.5</v></c><c r=\"C1\" s=\"2\"><v>46387.5451388889</v></c><c r=\"D1\" s=\"2\"><v>46387.9999999</v></c><c r=\"E1\" s=\"2\"><v>46387</v></c></row></sheetData></worksheet>")
  writeFile(file, z.finish)
  let all = readXlsx(file)
  doAssert all[0].rows[0] == @["06:06:08", "12:00", "2026-12-31 13:05", "2027-01-01", "2026-12-31"], $all[0].rows[0]
  removeFile file

echo "test_mended: all right"
