## The readers of what comes from outside the program, each by a name -- libFuzzer's targets
## (tests/fuzz/libfuzz.nim) and what the tests replay of what it found (tests/test_v091.nim).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/json
import retroui/[imaging, jpeg, codec, markdown, webp, htmldom, pdfread, gltf, mvt, lzma, feeds,
    board, audiotags, abr, adobefiles, apng, cff, exr, iccprofile, imageformats, jxl, photohdr,
    psd, svgimport, ttf, mime, dnsquery, photodevelop, uistrings, quran, rawformats, rawphoto,
    peres, pshost, filterfactory, otherpresets, citations, photofx, photofiles, nif, assetstore,
    htmlcss, otshape, photo, arrowtool, platform, mediagif, lottie, canvas2d, etc2, etc2dec, gfx,
    mediagst, faxcodec, animated]
import retroui/uirelays/drivers/cliphtml

const fuzzTargets* = ["png", "bmp", "jpg", "webp", "inflate", "md", "html", "pdf", "gltf", "mvt",
    "lzma", "feed", "chapters", "transcript", "board", "audiotags", "tga", "tiff", "apng", "jxl",
    "exr", "hdr", "pfm", "psd", "raw", "dng", "icc", "svg", "font", "cff", "mime", "dns", "abr",
    "gbr", "aco", "ase", "acb", "acv", "alv", "grd", "pat", "patterns", "descriptor", "enginedata",
    "develop", "xmp", "atn", "asl", "csh", "lut", "afs", "parm", "factory", "pe", "pipl", "bib",
    "uistrings", "quran", "webpanim", "jxlanim", "tifflayers", "nif", "opml", "assets", "css", "arrow", "fontsxml",
    "gif", "lottie", "ktx", "etc2", "drmformat", "fax", "ico", "animated", "cliphtml"]
  ## (every target; tests/fuzz/libfuzz.sh runs them, the nightly run too)

template tried(body: untyped) =
  ## (one reader of several on the same bytes: its refusal leaves the next to run)
  try: body
  except CatchableError: discard

proc fuzzOne*(target, s: string) =
  ## `s` through the reader `target` (one of `fuzzTargets`): what it refuses raises a
  ## CatchableError, as it should; a Defect, or a sanitizer's report under libFuzzer, is a bug.
  case target
  of "png": discard decodePng(s)
  of "bmp": discard decodeBmp(s)
  # (0.99.33: a picture of more than 16 million pixels -- a few bytes saying 16383 x 16383 -- is read
  # whole by a decoder in seconds, ten and more under the sanitizers, a "slow unit" each time: its
  # head read, its pixels not; what the fuzzer looks for is in the reading, not in its size)
  of "jpg":
    let (w, h) = jpegSize(s)
    if w.int64 * h.int64 <= 16_000_000: discard decodeJpeg(s)
  of "webp":
    let i = try: webpInfo(s) except CatchableError: (w: 0, h: 0, frames: 0, alpha: false, lossless: false, animated: false)
    if i.w.int64 * i.h.int64 <= 16_000_000: discard decodeWebp(s)
  of "inflate": discard zlibDecompress(s.toOpenArrayByte(0, s.high))
  of "md": discard parseMarkdown(s)
  of "html": discard parseHtml(s)
  of "pdf":
    let p = openPdf(s)
    discard p
  of "gltf": discard readGltf(s)
  of "mvt": discard decodeMvt(s)
  of "lzma": discard unlzma("RLZ1" & s)   # (the header given: the stream fuzzed)
  of "feed": discard parseFeed(s, "https://example.com/feed")
  of "chapters": discard parseChapters(s)
  of "transcript": discard transcriptText(s)
  of "board":
    let b = boardFrom(parseJson(s))
    if b != nil:
      # (and drawn: every shape's drawing, its brief one, its bounds)
      for sh in b.page.shapes:
        discard b.drawingOf(sh)
        discard b.drawingOf(sh, brief = true)
        discard b.boundsOf(sh)
  of "audiotags": discard readAudioTagsFrom(s)
  of "tga": discard decodeTga(s)
  of "tiff": discard decodeTiff(s)
  of "fax":
    # (the first bytes: its kind, its size; the rest the lines)
    if s.len > 4:
      let w = 1 + (ord(s[1]) or (ord(s[2]) and 15) shl 8)
      discard faxDecode(s.toOpenArrayByte(4, s.high), w, 1 + ord(s[3]), FaxKind(ord(s[0]) and 3), (ord(s[0]) and 4) != 0, (ord(s[0]) and 8) != 0)
  of "ico":
    for p in icoPictures(s):
      if p.w * p.h <= 4_000_000: tried: discard decodeIconPicture(s, p)
  of "animated":
    let a = openAnimated(s, stills = true)
    if a != nil and a.w.int64 * a.h.int64 <= 1_000_000:
      for _ in 0 .. 40:
        if not a.next(): break
      a.rewind()
      discard a.next()
  of "cliphtml":
    discard htmlOfCf(s)
    discard htmlText(s)
  of "apng": discard decodeApng(s, maxFrames = 64)
  of "jxl": discard decodeJxl(s)
  of "exr": discard readExr(s)
  of "hdr": discard readHdr(s)
  of "pfm": discard readPfm(s)
  of "psd": discard readPsd(s)
  of "raw": discard readCameraRaw(s)
  of "dng": discard readDng(s)
  of "icc": discard parseIcc(s)
  of "svg": discard parseSvg(s)
  of "font":
    # (0.99.23: its family from its names alone, whether it can be read -- the system's fonts listed so)
    tried: discard fontFamily(fontBytes(s))
    tried: discard fontReadable(fontBytes(s))
    # (its tables read, then what drawing text asks of it: glyphs, advances, kerning, outlines)
    let f = parseFace(s, loose = true)
    discard f.fontName(1)
    for (cp, gid) in f.charMap(most = 64):
      discard f.advance(gid)
      discard f.bounds(gid)
      discard f.contours(gid)
      discard f.kerning(gid, f.glyphOf(cp + 1))
    for cp in [0x41, 0x61, 0x31, 0x627, 0x1F600]:
      let g = f.glyphOf(cp)
      discard f.contours(g)
      discard f.colorLayers(g)
    # (and shaped: its GSUB, GPOS and GDEF -- Arabic joined, Latin kerned)
    discard f.shape([0x628, 0x633, 0x645, 0x20, 0x627, 0x644, 0x644, 0x647], rtl = true)
    discard f.shape([0x41, 0x56, 0x66, 0x66, 0x69, 0x20, 0x54, 0x6F], rtl = false)
  of "cff":
    discard parseCff(s)
    # (0.99.51: ... and as a face reads it, a glyph at a time where it lies)
    if s.len > 0:
      let v = cffView(unsafeAddr s[0], s.len)
      for g in 0 ..< 48: discard v.cffGlyph(g)
  of "mime":
    tried: discard parseMime(s)
    tried: discard parseAddresses(s)
    tried: discard parseMailDate(s)
    discard decodeWords(s)
  of "dns":
    var truncated = false
    discard parseAnswer(s, 0x1234, 1, truncated)
  of "abr": discard readAbr(s)
  of "gbr": discard readGbr(s)
  of "aco": discard readAco(s)
  of "ase": discard readAse(s)
  of "acb": discard readAcb(s)
  of "acv": discard readAcv(s)
  of "alv": discard readAlv(s)
  of "grd": discard readGrd(s)
  of "pat": discard readPat(s)
  of "patterns": discard readPatternsData(s)
  of "descriptor":
    var at = 0
    discard readDescriptorAt(s, at)
  of "enginedata": discard parseEngineData(s)
  of "develop": discard parseDevelop(s)
  of "xmp": discard readDevelopXmp(s)
  of "atn": discard readAtn(s)
  of "asl": discard readAsl(s)
  of "csh": discard readCsh(s)
  of "lut":
    tried: discard parseCube(s)
    discard parse3dl(s)
  of "afs": discard readAfs(s)
  of "parm": discard readParm(s)
  of "factory": discard readFactoryFile(s)
  of "pe":
    for r in peResources(s): discard r
  of "pipl": discard readPipl(s, 0x8664)
  of "bib":
    tried: discard parseBibtex(s)
    discard parseRis(s)
  of "uistrings": discard parseUiStrings(s)
  of "quran": discard parseQuran(s)
  of "webpanim": discard decodeWebpFrames(s)
  of "gif": discard loadGif(s)
  of "ktx":
    # (0.99.23: a KTX file of ETC2 read, its blocks decoded -- a picture as `loadPicture` takes it)
    if isKtx(s):
      let b = readKtx(s)
      if b != nil and b.w * b.h <= 4096 * 4096: discard toFormat(b, bfArgb32)
  of "etc2":
    # (blocks of any bytes decoded: its size and kind from the first three)
    if s.len >= 3:
      let w = 1 + ord(s[0]) mod 64
      let h = 1 + ord(s[1]) mod 64
      let alpha = (ord(s[2]) and 1) == 1
      var blocks = newSeq[byte](etc2Bytes(w, h, alpha))
      for i in 0 ..< min(blocks.len, s.len - 3): blocks[i] = byte(s[3 + i])
      var px: seq[uint32]
      etc2Decode(w, h, blocks, alpha, px)
  of "drmformat":
    # (a dma-buf's format as GStreamer names it)
    discard fourccOf(s)
    discard modifierOf(s)
  of "lottie":
    # (an animation read, then three of its frames drawn small: its paths, fills and strokes)
    let a = loadLottie(s)                 # (nil: not an animation -- its refusal)
    if a != nil:
      let c = newCanvas2D(48, 48)
      for f in [a.ip, (a.ip + a.op) / 2, a.op - 1]: drawLottie(c, a, f)
  of "jxlanim": discard decodeJxlFrames(s)
  of "tifflayers": discard docOfLayeredTiff(s)
  of "nif": discard parseNif(s)
  of "opml": discard parseOpml(s)
  of "assets": discard parseLibrary(s, "https://example.com/library/catalog.json")
  of "css":
    tried: discard parseDecls(s)
    var ok = false
    discard parseColor(s, ok)
  of "arrow":
    # (an arrow kept in a layer, as a document brings it: made again where its path is now)
    var sp = SubPath()
    for p in [(10.0, 20.0), (60.0, 5.0), (140.0, 90.0)]: sp.pts.add PathPoint(p: p, inH: p, outH: p)
    let m = arrowFromMeta(s, Path(subs: @[sp]))
    if m.ok: discard arrowShape(m.spec, m.a, m.b, 0xFF000000'u32, m.free)
    tried: discard arrowSpecFrom(parseJson(s))
  of "fontsxml": discard androidFontsIn(s, @["/nonexistent-fonts"])
  else: raise newException(ValueError, "no such target: " & target)
