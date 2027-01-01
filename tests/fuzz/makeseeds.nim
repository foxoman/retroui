## The seeds of libFuzzer's targets (tests/fuzz/libfuzz.nim) that have none in tests/fuzz/seeds:
## a small, whole file of each kind, made by the kit's own writers or written out here -- a folder
## a target, under the folder given (tests/fuzz/libfuzz.sh makes them before a run; nothing of
## them is kept in the repository).
##
##   nim c -r tests/fuzz/makeseeds.nim build/fuzzseeds
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, json, sequtils]
import retroui/[gfx, imageformats, apng, jxl, exr, photohdr, psd, photo, photofiles, abr,
                adobefiles, iccprofile, pdf, peres, photopaint, webp, nif, arrowtool, etc2]
import retroui/uirelays/drivers/cliphtml
import ../faxfiles

let root = if paramCount() >= 1: paramStr(1) else: "build/fuzzseeds"

proc seed(target, name, data: string) =
  createDir(root / target)
  writeFile(root / target / name, data)

proc be16(v: int): string = $char((v shr 8) and 255) & $char(v and 255)
proc be32(v: int): string = be16((v shr 16) and 0xFFFF) & be16(v and 0xFFFF)
proc le32(v: uint32): string =
  $char(v and 255) & $char((v shr 8) and 255) & $char((v shr 16) and 255) & $char(v shr 24)
proc uni(s: string): string =
  ## (a Photoshop Unicode string: its length with the closing 0, then UTF-16)
  result = be32(s.len + 1)
  for c in s: result.add "\0" & $c
  result.add "\0\0"

# ---- pictures ------------------------------------------------------------------------------------

var bmp = newBitmap(6, 4)
for y in 0 ..< 4:
  for x in 0 ..< 6: bmp.px[y * 6 + x] = 0xFF000000'u32 or uint32(x * 40) shl 16 or uint32(y * 60) shl 8 or 90
seed("ktx", "opaque.ktx", ktxBytes(etc2Of(bmp)))           # (0.99.23)
seed("ktx", "alpha.ktx", ktxBytes(etc2Of(bmp, alpha = 1)))
seed("etc2", "blocks.bin", "\5\3\0" & etc2Of(bmp).packed.mapIt(char(it)).join(""))
seed("drmformat", "nv12.txt", "NV12:0x0100000000000002")
seed("tga", "rle.tga", encodeTga(bmp))
seed("tga", "plain.tga", encodeTga(bmp, rle = false))
seed("tiff", "lzw.tif", encodeTiff(bmp))
for (name, data) in {"fax-runs": faxRuns, "fax-g3": faxG3, "fax-g3-two": faxG3Two, "fax-g4": faxG4, "fax-g4-mirrored": faxG4Mirrored,
                     "big-fax": bigFax, "big-lzw": bigLzw, "jpeg-rgb": jpegRgb, "jpeg-ycc": jpegYcc}:       # (0.99.62)
  seed("tiff", name & ".tif", data)
seed("fax", "g4.bin", "\x03\x3C\0\x24" & faxG4[8 .. ^1])
seed("fax", "g3.bin", "\x01\x3C\0\x24" & faxG3[8 .. ^1])
seed("ico", "bmp.ico", icoBmp)
seed("ico", "png.ico", icoPng)
seed("animated", "turned.webp", webpTurned)
seed("cliphtml", "windows.txt", cfHtmlOf("<b>bold</b>"))
seed("tiff", "zip.tif", encodeTiff(bmp, compression = tcDeflate, alpha = false))
seed("tiff", "packbits-gray.tif", encodeTiff(bmp, compression = tcPackBits, gray = true))
seed("apng", "two.png", encodeApng(6, 4, [(bmp.px, 100), (bmp.px, 50)]))
seed("jxl", "lossless.jxl", encodeJxlLossless(bmp))
var light = newSeq[float32](6 * 4 * 3)
for i in 0 ..< light.len: light[i] = float32(i mod 7) * 0.4
var rgba = newSeq[float32](6 * 4 * 4)
for i in 0 ..< rgba.len: rgba[i] = if i mod 4 == 3: 1'f32 else: float32(i mod 9) * 0.3
seed("exr", "half-zip.exr", writeExr(6, 4, rgba))
seed("exr", "float-none.exr", writeExr(6, 4, rgba, half = false, compression = "none"))
seed("exr", "piz.exr", writeExr(6, 4, rgba, compression = "piz"))
seed("hdr", "light.hdr", writeHdr(6, 4, light))
seed("pfm", "light.pfm", writePfm(6, 4, light))
seed("icc", "srgb.icc", srgbProfile().data)
seed("icc", "gray.icc", grayProfile().data)
block:
  var d = newDoc(8, 6, 0xFFFFFFFF'u32)
  discard d.addLayer("Over")
  seed("psd", "two-layers.psd", writePsd(psdOf(d)))
  seed("tifflayers", "two-layers.tif", encodeTiff(bmp, photoshop = tiffLayersOf(d)))
# (a camera's raw file is a TIFF: the fuzzer finds its way from one)
seed("raw", "tiff.tif", encodeTiff(bmp))
seed("dng", "tiff.tif", encodeTiff(bmp))

# ---- fonts ---------------------------------------------------------------------------------------

block:
  let dir = currentSourcePath().parentDir.parentDir / "data" / "fonts"
  let ttfData = readFile(dir / "NotoSansArabic-Subset.ttf")
  var keep: seq[int]
  for g in 0 .. 24: keep.add g
  seed("font", "small.ttf", subsetTtf(ttfData, keep))
  # (the OpenType font's CFF table, found in its table directory)
  let otf = readFile(dir / "NotoSansArabic-Subset-CFF.otf")
  proc u16(i: int): int = (ord(otf[i]) shl 8) or ord(otf[i + 1])
  proc u32(i: int): int = (u16(i) shl 16) or u16(i + 2)
  for k in 0 ..< u16(4):
    let rec = 12 + 16 * k
    if otf[rec ..< rec + 4] == "CFF ":
      let at = u32(rec + 8)
      seed("cff", "table.cff", otf[at ..< min(otf.len, at + u32(rec + 12))])

seed("svg", "shapes.svg", """<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink"
  viewBox="0 0 100 80" width="100" height="80">
  <defs><linearGradient id="g" x1="0" x2="1"><stop offset="0" stop-color="#f60"/><stop offset="1"
    stop-color="rgba(0,80,200,.5)"/></linearGradient>
  <clipPath id="c"><circle cx="50" cy="40" r="30"/></clipPath>
  <symbol id="s"><rect width="10" height="10" rx="2"/></symbol></defs>
  <style>.a { fill: url(#g); stroke: #333; stroke-width: 2 }</style>
  <g transform="translate(5 5) rotate(10)" clip-path="url(#c)">
    <path class="a" d="M10 10 L90 10 Q95 40 90 70 C60 80 40 60 10 70 Z"/>
    <polyline points="0,0 20,30 40,10" fill="none" stroke="red" stroke-dasharray="4 2"/>
    <ellipse cx="50" cy="40" rx="20" ry="10" opacity="0.5"/>
    <use xlink:href="#s" x="70" y="50"/>
    <text x="10" y="75" font-family="Sans" font-size="8">Hi <tspan font-weight="bold">there</tspan></text>
  </g>
</svg>
""")

# ---- mail and a name server's answer --------------------------------------------------------------

seed("mime", "multipart.eml", """From: =?UTF-8?B?U3VsdGFu?= <sultan@example.com>
To: "A, B" <a@example.com>, c@example.org
Subject: =?iso-8859-1?Q?caf=E9?=
Date: Mon, 30 Nov 2026 18:21:00 +0400
MIME-Version: 1.0
Content-Type: multipart/mixed; boundary="xx"

--xx
Content-Type: text/plain; charset=utf-8
Content-Transfer-Encoding: quoted-printable

Hello =E2=9C=93 there
--xx
Content-Type: application/octet-stream; name="a.bin"
Content-Transfer-Encoding: base64

AAECAwQF
--xx--
""")
block:
  # (an answer to a question for example.com, A: one address)
  var p = be16(0x1234) & be16(0x8180) & be16(1) & be16(1) & be16(0) & be16(0)
  p.add "\x07example\x03com\x00" & be16(1) & be16(1)
  p.add "\xC0\x0C" & be16(1) & be16(1) & be32(300) & be16(4) & "\x5D\xB8\xD8\x22"
  seed("dns", "a.bin", p)

# ---- the presets and files of other programs -------------------------------------------------------

seed("abr", "two.abr", writeAbr([BrushTip(name: "Round", diameter: 9, hardness: 80, spacing: 25, angle: 0,
                                          roundness: 100),
                                 BrushTip(name: "Mask", diameter: 4, custom: @[0'u8, 128, 255, 64], cw: 2, ch: 2)]))
block:
  # (a GIMP brush: its header, its name, a 2 x 2 gray mask)
  let name = "Dot\0"
  seed("gbr", "dot.gbr", be32(28 + name.len) & be32(2) & be32(2) & be32(2) & be32(1) & "GIMP" & be32(25) & name &
                         "\x00\x80\xFF\x40")
let swatches = @[(name: "Red", color: 0xFFFF0000'u32), (name: "Sea", color: 0xFF2080C0'u32)]
seed("aco", "two.aco", writeAco(swatches))
seed("ase", "two.ase", writeAse(swatches))
seed("acb", "book.acb", writeAcb(ColorBook(title: "Mine", prefix: "M ", postfix: "", description: "two",
                                            id: 3000, model: bkRgb, pageSize: 7,
                                            colors: @[BookColor(name: "One", code: "ONE", color: 0xFF102030'u32),
                                                      BookColor(name: "Two", code: "TWO", color: 0xFFA0B0C0'u32)])))
seed("acv", "s.acv", writeAcv([@[(input: 0, output: 0), (input: 128, output: 150), (input: 255, output: 255)]]))
seed("alv", "levels.alv", writeAlv([LevelsRecord(inLo: 10, inHi: 240, outLo: 0, outHi: 255, gamma: 1.2)]))
# (a gradients file, a patterns file: their headers -- the fuzzer finds the rest)
seed("grd", "head.grd", "8BGR" & be16(5) & be32(16) & uni("") & be32(0) & "null" & be32(0))
seed("pat", "head.pat", "8BPT" & be16(1) & be32(0))
seed("patterns", "empty.bin", be32(0))
block:
  # (a descriptor: its class, one item of each kind)
  var d = uni("") & be32(0) & "GsnB" & be32(3)
  d.add be32(0) & "Rds " & "UntF" & "#Pxl"
  var f = 3.0
  let bits = cast[uint64](f)
  for k in countdown(7, 0): d.add char((bits shr (k * 8)) and 255)
  d.add be32(0) & "Nm  " & "TEXT" & uni("Blur")
  d.add be32(0) & "On  " & "bool" & "\x01"
  seed("descriptor", "blur.bin", d)
seed("enginedata", "type.txt", """<< /EngineDict << /Editor << /Text (\xFE\xFF\x00H\x00i) >> /StyleRun << /RunArray [ << /StyleSheet << /StyleSheetData << /FontSize 12.0 /FauxBold true >> >> >> ] /RunLengthArray [ 3 ] >> >> /ResourceDict << /FontSet [ << /Name (\xFE\xFF\x00A) /Type 1 >> ] >> >>""")
seed("develop", "landscape.txt", "dehaze=20 clarity=25 vibrance=30 highlights=-25 shadows=15")
seed("xmp", "blue.xmp", """<x:xmpmeta><rdf:RDF><rdf:Description crs:Exposure2012="+0.50" crs:Contrast2012="+20"
  crs:HueAdjustmentBlue="-20" crs:SplitToningShadowHue="220" crs:SplitToningShadowSaturation="25">
  <crs:Name><rdf:Alt><rdf:li xml:lang="x-default">Blue</rdf:li></rdf:Alt></crs:Name>
  <crs:ToneCurvePV2012><rdf:Seq><rdf:li>0, 10</rdf:li><rdf:li>255, 245</rdf:li></rdf:Seq></crs:ToneCurvePV2012>
  </rdf:Description></rdf:RDF></x:xmpmeta>""")
block:
  # (an actions file: a set, an action, Gaussian Blur 3 px and Invert)
  var desc = uni("") & be32(0) & "GsnB" & be32(1) & be32(0) & "Rds " & "UntF" & "#Pxl"
  var f = 3.0
  let bits = cast[uint64](f)
  for k in countdown(7, 0): desc.add char((bits shr (k * 8)) and 255)
  proc text(s: string): string = be32(s.len) & s
  var atn = be32(16) & uni("Retro Set") & "\x01" & be32(1)
  atn.add "\0\0" & "\0" & "\0" & "\0\0" & uni("Soften") & "\x01" & be32(2)
  atn.add "\x00\x01\x00\x00" & "long" & "GsnB" & text("Gaussian Blur") & be32(-1) & desc
  atn.add "\x00\x01\x00\x00" & "long" & "Invr" & text("Invert") & be32(0)
  seed("atn", "soften.atn", atn)
block:
  # (a styles file: no patterns, one style of a name and an empty effects list)
  let named = uni("") & be32(0) & "null" & be32(2) & be32(0) & "Nm  " & "TEXT" & uni("Mine") &
              be32(0) & "Idnt" & "TEXT" & uni("a-b-c")
  let styl = uni("") & be32(0) & "null" & be32(1) & be32(0) & "Lefx" & "Objc" & uni("") & be32(0) & "Lefx" & be32(0)
  let style = be32(16) & named & be32(16) & styl
  seed("asl", "one.asl", be16(2) & "8BSL" & be16(3) & be32(0) & be32(1) & be32(style.len) & style)
block:
  # (custom shapes: one triangle)
  var csh = "cush" & be32(2) & be32(1) & uni("Tri")
  while csh.len mod 4 != 0: csh.add '\0'
  proc knot(sel: int; x, y: float): string =
    result = $char(0) & $char(sel)
    for _ in 0 .. 2: result.add be32(int(y * 16777216)) & be32(int(x * 16777216))
  var rec = $char(0) & $char(0) & $char(0) & $char(3) & $char(0) & $char(1) & repeat('\0', 20)
  rec.add knot(2, 0.5, 0.0) & knot(2, 1.0, 1.0) & knot(2, 0.0, 1.0)
  let body = "\x00" & be32(0) & be32(0) & be32(100) & be32(100) & rec
  csh.add be32(1) & be32(body.len) & body
  seed("csh", "tri.csh", csh)
block:
  var cube = "TITLE \"Warm\"\nLUT_3D_SIZE 2\n"
  for b in 0 .. 1:
    for g in 0 .. 1:
      for r in 0 .. 1: cube.add $r & " " & $g & " " & $b & "\n"
  seed("lut", "warm.cube", cube)
  var l3 = "0 341 682 1023\n"
  for r in 0 .. 3:
    for g in 0 .. 3:
      for b in 0 .. 3: l3.add $(r * 1365) & " " & $(g * 1365) & " " & $(b * 1365) & "\n"
  seed("lut", "even.3dl", l3)
let afs = "%RGB-1.0\n10\n20\n0\n0\n0\n0\n0\n0\nr + ctl(0)\n\ng\n\nb - ctl(1)\n\na\n\n"
seed("afs", "mine.afs", afs)
block:
  # (the kit's own Filter Factory plug-in, tests/data/plugins: a PE file, its PARM in it)
  let plug = readFile(currentSourcePath().parentDir.parentDir / "data" / "plugins" / "WarmFade.8bf")
  seed("pe", "warmfade.8bf", plug)
  seed("factory", "warmfade.8bf", plug)
  seed("factory", "mine.afs", afs)
  for r in peResources(plug):
    if r.kind == "PARM": seed("parm", "warmfade.parm", r.data)
block:
  var pipl = "\x01\x00" & "\x00\x00\x00\x00" & "\x03\x00\x00\x00"
  proc prop(key: uint32; data: string): string =
    result = le32(0x3842494D'u32) & le32(key) & le32(0) & le32(uint32(data.len)) & data
    while result.len mod 4 != 0: result.add '\0'
  pipl.add prop(0x6B696E64'u32, "\x4D\x46\x42\x38")
  pipl.add prop(0x6E616D65'u32, "\x05Twirl")
  pipl.add prop(0x38363634'u32, "Main\0")
  seed("pipl", "twirl.pipl", pipl)
seed("bib", "book.bib", "@book{k84, author = {Donald E. Knuth and Al Isaiee, Sultan}, title = {The {T}e{X}book},\n" &
                        "  publisher = {Addison-Wesley}, year = 1984, pages = {1--10}}\n@misc{w, title = \"Web\", url = {https://example.com}}\n")
seed("bib", "article.ris", "TY  - JOUR\nAU  - Al Isaiee, Sultan\nTI  - Retro\nJO  - Today\nPY  - 2026\nVL  - 3\nSP  - 1\nEP  - 9\nER  - \n")
seed("uistrings", "app.ar.txt", "# an app's words\nOpen = فتح\nSave \\= keep = حفظ\nLine\\nbreak = سطر\n")
seed("quran", "made-up.txt", "# not the text: three lines of its form\n1|1|first line\n1|2|second line\n2|1|third\n")
# ---- animations, an app's saved state, a list of feeds, a catalog, a style --------------------

var bmp2 = newBitmap(6, 4)
for i in 0 ..< bmp2.px.len: bmp2.px[i] = 0xFF2060A0'u32
seed("webpanim", "two.webp", encodeWebpFrames([(bmp: bmp, delayMs: 100), (bmp: bmp2, delayMs: 50)]))
seed("webpanim", "two-lossless.webp",
     encodeWebpFrames([(bmp: bmp, delayMs: 100), (bmp: bmp2, delayMs: 50)], loop = 2, lossless = true))
seed("jxlanim", "still.jxl", encodeJxlLossless(bmp))
seed("jxlanim", "still-lossy.jxl", encodeJxl(bmp2))
type Kept = object
  name: string
  count: int
  scale: float
  on: bool
  tags: seq[string]
  points: seq[tuple[x, y: int]]
seed("nif", "state.nif", toNif(Kept(name: "Mine \"quoted\"", count: -3, scale: 1.5, on: true,
                                    tags: @["a", "b c"], points: @[(1, 2), (3, 4)])))
seed("opml", "feeds.opml", """<?xml version="1.0"?>
<opml version="2.0"><head><title>Mine</title></head><body>
  <outline text="News" title="News">
    <outline type="rss" text="One" xmlUrl="https://example.com/one.xml" htmlUrl="https://example.com/"/>
    <outline type="rss" text="Two &amp; more" xmlUrl="https://example.com/two.xml"/>
  </outline>
</body></opml>
""")
seed("assets", "catalog.json", """{"version":1,"items":[
  {"id":"b1","title":"Soft","kind":"brush","thumb":"t/b1.png","file":"f/b1.abr","ext":"abr",
   "author":"Sultan","license":"CC0","tags":["soft","round"],"category":"Brushes","width":64,
   "height":64},
  {"id":"p1","title":"Tiles","kind":"pattern","thumb":"../t/p1.png","file":"https://example.com/p1.pat",
   "ext":"pat","author":"Sultan","license":"CC0","tags":[],"category":"Patterns"}]}
""")
seed("css", "decls.css", "color: #3366cc; background: rgba(10, 20, 30, 0.5); margin: 1px 2em 0 " &
     "auto; font: bold 12pt/1.5 sans-serif; border-left: 2px solid hsl(120, 50%, 40%)")
seed("css", "color.txt", "rgb(10%, 20%, 30%)")

# (arrows kept in a layer: a loop, a step drawn and moved, one by hand)
block:
  var k = 0
  for r in [arLoop, arSmoothStep, arFree, arZigzag]:
    var spec = defaultArrow()
    spec.route = r
    spec.gap = 6
    spec.profile = apGrow
    var free: seq[PathPoint]
    if r == arFree: free = freeLine([(0.0, 0.0), (30.0, 40.0), (80.0, 10.0), (140.0, 90.0)])
    let s = arrowShape(spec, (10.0, 20.0), (140.0, 90.0), 0xFF000000'u32, free)
    seed("arrow", "arrow" & $k & ".txt", arrowMeta(spec, (10.0, 20.0), (140.0, 90.0), free, s.path))
    inc k
  seed("arrow", "spec.json", $defaultArrow().toJson)
# (Android's font list, as the system has it)
seed("fontsxml", "fonts.xml", """<?xml version="1.0" encoding="utf-8"?>
<familyset version="23">
    <family name="sans-serif">
        <font weight="400" style="normal">Roboto-Regular.ttf
          <axis tag="wdth" stylevalue="100" />
        </font>
        <font weight="700" style="normal">Roboto-Regular.ttf</font>
        <font weight="400" style="italic">Roboto-Italic.ttf</font>
    </family>
    <alias name="arial" to="sans-serif" />
</familyset>
""")

# (GIFs: the media tests' own; a Lottie animation of shapes, a gradient, a stroke, a path, a
# precomposition, a parent)
for f in ["rgb.gif", "pattern.gif"]:
  seed("gif", f, readFile(currentSourcePath().parentDir.parentDir / "data" / "media" / f))
  seed("animated", f, readFile(currentSourcePath().parentDir.parentDir / "data" / "media" / f))
seed("lottie", "shapes.json", """{"v":"5.7.0","fr":30,"ip":0,"op":60,"w":100,"h":100,
 "assets":[{"id":"c1","layers":[{"ty":4,"ind":1,"ip":0,"op":60,"st":0,"sr":1,
   "ks":{"p":{"a":0,"k":[50,50]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}},
   "shapes":[{"ty":"rc","p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[20,20]},"r":{"a":0,"k":4}},
             {"ty":"fl","c":{"a":0,"k":[1,1,0,1]},"o":{"a":0,"k":100}}]}]}],
 "layers":[
  {"ty":3,"ind":9,"ip":0,"op":60,"st":0,"sr":1,
   "ks":{"p":{"a":0,"k":[0,10]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}}},
  {"ty":4,"ind":1,"parent":9,"ip":0,"op":60,"st":0,"sr":1,
   "ks":{"p":{"a":1,"k":[{"t":0,"s":[10,80],"o":{"x":0.4,"y":0},"i":{"x":0.6,"y":1}},{"t":30,"s":[90,80]}]},
         "a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"o":{"a":0,"k":100},
         "r":{"a":1,"k":[{"t":0,"s":[0]},{"t":60,"s":[360]}]}},
   "shapes":[{"ty":"gr","it":[
     {"ty":"sh","ks":{"a":0,"k":{"c":true,"v":[[0,-10],[10,10],[-10,10]],"i":[[0,0],[0,0],[0,0]],"o":[[0,0],[0,0],[0,0]]}}},
     {"ty":"el","p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[18,18]}},
     {"ty":"st","c":{"a":0,"k":[0,0,1,1]},"o":{"a":0,"k":100},"w":{"a":0,"k":2},"lc":2,"lj":2},
     {"ty":"gf","o":{"a":0,"k":100},"r":1,"t":2,"s":{"a":0,"k":[0,0]},"e":{"a":0,"k":[10,0]},
      "g":{"p":2,"k":{"a":0,"k":[0,1,0,0,1,0,0,1]}}},
     {"ty":"tr","p":{"a":0,"k":[0,0]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}}]}]},
  {"ty":0,"ind":2,"refId":"c1","ip":0,"op":60,"st":0,"sr":1,"w":100,"h":100,
   "ks":{"p":{"a":0,"k":[0,0]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}}},
  {"ty":1,"ind":3,"ip":0,"op":60,"st":0,"sr":1,"sc":"#202020","sw":100,"sh":100,
   "ks":{"p":{"a":0,"k":[0,0]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}}}]}
""")

echo "seeds in ", root
