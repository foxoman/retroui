## Tests of the PDF reader (retroui/pdfread): the kit's own PDFs read back --
## their pages drawn, their text, their outlines -- the same file with
## compressed object streams (when qpdf is there), damaged files.

import std/[os, osproc, strutils, math]
import retroui/[gfx, pdf, pdfread, imaging]
import faxfiles

let dir = getTempDir() / "retro-pdfread-test"
removeDir(dir)
createDir(dir)

# a page with text, shapes, a picture and CMYK
var doc = newPdf("Reader test", author = "Retro")
let p = doc.addPage(A5)
p.text(mm(15), mm(20), "Hello PDF reader", size = 20, bold = true)
p.text(mm(15), mm(32), "مرحبا بالعالم", size = 14)
p.box(mm(15), mm(45), mm(60), mm(30), fill = color(200, 30, 30))
p.fillCmyk(1, 0, 0, 0)
p.ellipse(mm(110), mm(60), mm(15), mm(15))
p.fill()
let pic = newBitmap(4, 4)
for i in 0 ..< 16: pic.px[i] = if i mod 2 == 0: 0xFF00FF00'u32 else: 0xFF0000FF'u32
p.image(pic, mm(15), mm(90), mm(40), mm(40))
discard doc.addPage(A5)
let path = dir / "t.pdf"
doc.save(path)

let f = openPdf(readFile(path))
doAssert f.pageCount == 2
let (w, h) = f.pageSize(0)
doAssert abs(w - A5.w) < 0.5 and abs(h - A5.h) < 0.5
let b = f.renderPage(0, dpi = 72)
doAssert b.w == int(ceil(A5.w)) and b.h == int(ceil(A5.h))
proc at(x, y: float): uint32 = b.px[int(y) * b.w + int(x)]
# (the red box, the cyan disc, the picture's green and blue)
let red = at(mm(45), mm(60))
doAssert ((red shr 16) and 255) > 180 and ((red shr 8) and 255) < 60, "red: " & toHex(red)
let cyan = at(mm(110), mm(60))
doAssert ((cyan shr 16) and 255) < 80 and (cyan and 255) > 150, "cyan: " & toHex(cyan)
let px = at(mm(35), mm(110))
doAssert (px and 0xFFFFFF'u32) in [0x00FF00'u32, 0x0000FF'u32] or ((px shr 8) and 255) > 100 or (px and 255) > 100
let white = at(mm(140), mm(190))
doAssert (white and 0xFFFFFF'u32) == 0xFFFFFF'u32
# (the text: its glyphs drawn dark somewhere on its line)
var dark = 0
for x in int(mm(15)) ..< int(mm(80)):
  for y in int(mm(18)) ..< int(mm(30)):
    if (b.px[y * b.w + x] and 255) < 100: inc dark
doAssert dark > 50, "the text is drawn: " & $dark
let t = f.pageText(0)
doAssert "Hello PDF reader" in t, t
doAssert "مرحبا" in t or "بالعالم" in t, t
let vs = f.pageVectors(0)
doAssert vs.len >= 2, "the box and the disc as outlines: " & $vs.len

# the same with object streams and a cross-reference stream
if findExe("qpdf").len > 0:
  let p2 = dir / "objstm.pdf"
  discard execCmdEx("qpdf --object-streams=generate " & quoteShell(path) & " " & quoteShell(p2))
  if fileExists(p2):
    let f2 = openPdf(readFile(p2))
    doAssert f2.pageCount == 2
    doAssert "Hello PDF reader" in f2.pageText(0)

# damaged: the cross-reference table cut off (the objects are found anyway)
var bad = readFile(path)
bad = bad[0 ..< bad.rfind("xref")]
let f3 = openPdf(bad)
doAssert f3.pageCount == 2
# not a PDF; encrypted
var raised = false
try: discard openPdf("hello world, not a pdf at all")
except PdfError: raised = true
doAssert raised
# junk never crashes it
for n in 0 ..< 60:
  var s = readFile(path)
  for k in 0 ..< 40:
    let i = (n * 7919 + k * 104729) mod s.len
    s[i] = char((n * 31 + k * 17) and 255)
  try:
    let g = openPdf(s)
    for i in 0 ..< g.pageCount: discard g.renderPage(i, 20)
  except PdfError: discard
# (0.99.62) a scanned page: its picture packed as a fax's lines, each way, against the same lines read from a TIFF
block:
  let want = pictureFromBytes(faxG4)
  doAssert want != nil and want.w == 61 and want.h == 37
  for (file, parms) in [(faxG4, "/K -1"), (faxG3, "/K 0"), (faxG3Two, "/K 4"), (faxG4, "/K -1 /Rows 37 /BlackIs1 true")]:
    let ends = ord(file[4]) or (ord(file[5]) shl 8)
    let lines = file[8 ..< ends]
    let black1 = "BlackIs1" in parms
    let draw = "q 61 0 0 37 0 0 cm /A Do Q"
    let objs = [
      "<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
      "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 61 37] /Contents 4 0 R /Resources << /XObject << /A 5 0 R >> >> >>",
      "<< /Length " & $draw.len & " >>\nstream\n" & draw & "\nendstream",
      "<< /Type /XObject /Subtype /Image /Width 61 /Height 37 /BitsPerComponent 1 /ColorSpace /DeviceGray " &
        "/Filter /CCITTFaxDecode /DecodeParms << /Columns 61 " & parms & " >> /Length " & $lines.len & " >>\nstream\n" &
        lines & "\nendstream"]
    var s = "%PDF-1.4\n"
    var at: seq[int]
    for i, o in objs:
      at.add s.len
      s.add $(i + 1) & " 0 obj\n" & o & "\nendobj\n"
    let x = s.len
    s.add "xref\n0 " & $(objs.len + 1) & "\n0000000000 65535 f \n"
    for a in at: s.add align($a, 10, '0') & " 00000 n \n"
    s.add "trailer\n<< /Size " & $(objs.len + 1) & " /Root 1 0 R >>\nstartxref\n" & $x & "\n%%EOF"
    let b = openPdf(s).renderPage(0, dpi = 72)
    doAssert b.w == 61 and b.h == 37
    var off = 0
    for i in 0 ..< 61 * 37:
      # (these TIFFs say a fax's black is white, as some scanners' do)
      if ((b.px[i] and 0xFF) < 128) != (((want.px[i] and 0xFF) >= 128) xor black1): inc off
    doAssert off == 0, parms & ": " & $off & " pixels not as they were scanned"
echo "pdf reader tests passed"
