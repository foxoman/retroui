## Text layout: the fonts, Arabic letter joining, right-to-left text and
## the icon font.
##
## Every string is turned into a `Run`: glyphs from the faces, in visual
## order, with their positions in em units (so one run serves every size).
## Arabic letters take their joined forms (and lam + alef its ligature),
## mixed Arabic/Latin lines follow the Unicode bidirectional algorithm
## (paragraph direction from the first strong letter), and characters a
## face lacks come from the others: Arabic from FreeSans in the text's style
## (FreeSerif's in serif text), Thai from FreeSerif, symbols from the regular
## of the family, then FreeSans and FreeSerif, icons from the Nerd Fonts
## symbols. Thai's vowels and tone marks are stacked over and under their
## letter here (`thaiMark`). (0.99.40) What none of them has comes from the system's fonts --
## found for the letter, their files mapped (`ffSystem`) --, in the order the app sets
## (`setFontFallback`); a program that carries no FreeFont (`-d:retroFonts=none`) draws in the
## font it gives and the system's.
##
## The faces are GNU FreeFont -- FreeSans, its Arabic Sultan Al Isaiee's RetroSans
## drawn for it (0.95), FreeSerif and FreeMono; `tools/genfreefont.py` cuts them down and
## gives FreeSans its Arabic --, each in its regular, bold, italic (oblique) and bold italic,
## built into every app, and a font from a file (`fUser`). A style a font does not have is
## made from its regular (`fauxStyle`). Arabic in a face with its own OpenType tables
## (FreeSans, a font from a file) is shaped by them (`otshape`): its joining forms from
## GSUB, its marks where GPOS puts them.

from rawsort import sort
import std/[tables, unicode, locks, monotimes, times, math]
import threadstart
when compileOption("threads"): import std/[atomics, typedthreads]
import ttf, arabicdata, unpacking, otshape, lru
from busy import busyQuiet, handOver
from fontconv import emptyTtf

type
  FaceId* = enum
    fSans, fSansBold, fSansItalic, fSansBoldItalic,       ## FreeSans (Oblique, Bold Oblique)
    fSerif, fSerifBold, fSerifItalic, fSerifBoldItalic,   ## FreeSerif
    fMono, fMonoBold, fMonoItalic, fMonoBoldItalic,       ## FreeMono (Oblique, Bold Oblique)
    fUser, fUserBold, fUserItalic, fUserBoldItalic,       ## a font from a file (`setUserFont`)
    fSys1, fSys1Bold, fSys1Italic, fSys1BoldItalic,       ## (0.99.40) the system's fonts letters
    fSys2, fSys2Bold, fSys2Italic, fSys2BoldItalic,       ## were found in, none of the others having
    fSys3, fSys3Bold, fSys3Italic, fSys3BoldItalic,       ## them (`setFontFallback`'s `ffSystem`):
    fSys4, fSys4Bold, fSys4Italic, fSys4BoldItalic,       ## a family each, its files mapped, not
    fSys5, fSys5Bold, fSys5Italic, fSys5BoldItalic,       ## copied -- eight at most open; the one
    fSys6, fSys6Bold, fSys6Italic, fSys6BoldItalic,       ## drawn from least lately gives its place
    fSys7, fSys7Bold, fSys7Italic, fSys7BoldItalic,
    fSys8, fSys8Bold, fSys8Italic, fSys8BoldItalic,
    fApp1, fApp1Bold, fApp1Italic, fApp1BoldItalic,       ## (0.99.62) fonts of the app's own for a part
    fApp2, fApp2Bold, fApp2Italic, fApp2BoldItalic,       ## of its text (`gfx.appFont`): a page's, a
    fApp3, fApp3Bold, fApp3Italic, fApp3BoldItalic,       ## document's -- eight families kept at a time
    fApp4, fApp4Bold, fApp4Italic, fApp4BoldItalic,
    fApp5, fApp5Bold, fApp5Italic, fApp5BoldItalic,
    fApp6, fApp6Bold, fApp6Italic, fApp6BoldItalic,
    fApp7, fApp7Bold, fApp7Italic, fApp7BoldItalic,
    fApp8, fApp8Bold, fApp8Italic, fApp8BoldItalic,
    fIcons                                                ## the icons (Nerd Fonts symbols)
    fEmoji                                                ## (0.99.50) no font: the system's pictures of
                                                          ## emoji, by their number (`emojiOf`)

  FontFallback* = enum
    ## (0.99.40) Where a letter the text's font has not drawn is looked for, in the order
    ## `setFontFallback` gives.
    ffBuiltin   ## GNU FreeFont the program carries (FreeSans, its Arabic RetroSans's, FreeSerif,
                ## FreeMono: `-d:retroFonts`) -- none of it with `-d:retroFonts=none`
    ffSystem    ## the system's fonts: its own (Roboto, Segoe UI), then the one of its fonts that
                ## has the letter -- Android's fallback list, fontconfig's match on Linux, Core
                ## Text's cascade on macOS and iOS, font linking on Windows; never in a program that
                ## reads no system font (`setSystemFont(false)`, `-d:retroNoSystemFont`, the web)

  PGlyph* = object
    ## A shaped glyph: from which face, which glyph, where.
    face*: FaceId            ## the face it comes from (a fallback's for a missing letter)
    gid*: uint16             ## its glyph number in that face
    x*, y*: float32          ## em units from the run's start; y is up

  Run* = object
    glyphs*: seq[PGlyph]
    width*: float32          ## em units
    missing*: bool           ## a character no face has
    rtl*: bool               ## the text reads right to left

const
  faceFiles: array[fSans .. fMonoBoldItalic, string] = [
    "FreeSans", "FreeSansBold", "FreeSansOblique", "FreeSansBoldOblique",
    "FreeSerif", "FreeSerifBold", "FreeSerifItalic", "FreeSerifBoldItalic",
    "FreeMono", "FreeMonoBold", "FreeMonoOblique", "FreeMonoBoldOblique"]
  # (0.99.47: a tiny build carries the icons -- `nf...`, 58 KB -- when it is asked to, as `retrokit
  # tiny` does for an app that names one)
  iconsPacked = when defined(retroTiny) and not defined(retroIcons): "" else: staticRead("fonts/Icons.ttf.z")
  IconCell* = 1.25'f32       ## icons sit centered in cells this many ems wide
  FauxBoldEm* = 1'f32 / 24   ## a style made bold: its strokes this much thicker, its letters wider
  TabStops = 4               ## a tab moves to the next stop, every this many spaces (0.99.37: a stop,
                             ## not a tab this wide wherever it falls)

const retroFonts {.strdefine.} = "all"
  ## Which faces are built into the program (`-d:retroFonts=...`):
  ## "all" (the twelve: 1.4 MB), "sans" (FreeSans's four: 0.7 MB), "ui"
  ## (FreeSans and its bold: 0.4 MB), "none". The others are read from `fonts/`
  ## beside the program (or $RETRO_FONTS) when they are there -- the .ttf.z
  ## files of src/retroui/fonts -- else drawn with FreeSans in the same
  ## style. FreeSans has its own Arabic (RetroSans's, 0.95), FreeSerif and
  ## FreeMono theirs. (0.99.40) "none" with no files beside: the program starts on no face --
  ## FreeSans's lines known without it --, draws in the font the app gives (`setUiFontFile`,
  ## `setUiFontVariable`, `-d:retroAppFont`, `-d:retroAppFontVariable`,
  ## `-d:retroAppFontDastkhat`) or the system's, monospaced and serif text in it too, and the
  ## letters it has not from the system's fonts (`setFontFallback([ffSystem])`). A web page (0.99.48):
  ## which of them lie beside it.
const builtin: set[FaceId] =
  when retroFonts == "all": {fSans .. fMonoBoldItalic}
  elif retroFonts == "sans": {fSans .. fSansBoldItalic}
  elif retroFonts == "ui": {fSans, fSansBold}
  elif retroFonts == "none": {}
  else: {.error: "retroFonts: all, sans, ui or none (not " & retroFonts & ")".}

when defined(wasm):
  # (a web page: the fonts are files beside the page, read when a face
  # is first used, so an app's WebAssembly does not carry their 1.4 MB. `retrokit web` puts there those
  # the program names: these)
  proc pageFile(id: FaceId): string {.compileTime.} =
    if id in builtin: "/kit/fonts/" & faceFiles[id] & ".ttf.z" else: ""
  const pageFiles: array[fSans .. fMonoBoldItalic, string] =
    [pageFile(fSans), pageFile(fSansBold), pageFile(fSansItalic), pageFile(fSansBoldItalic),
     pageFile(fSerif), pageFile(fSerifBold), pageFile(fSerifItalic), pageFile(fSerifBoldItalic),
     pageFile(fMono), pageFile(fMonoBold), pageFile(fMonoItalic), pageFile(fMonoBoldItalic)]
  proc packedFont(id: FaceId): string =
    # (a face left out: FreeSans's of the same style, else FreeSans)
    for f in [id, FaceId(ord(id) mod 4), fSans]:
      if f in builtin:
        try: return readFile(pageFiles[f])
        except IOError, OSError: discard
    ""
else:
  proc packedAt(id: FaceId): string {.compileTime.} =
    if id in builtin: staticRead("fonts/" & faceFiles[id] & ".ttf.z") else: ""

  const
    fontPacked: array[fSans .. fMonoBoldItalic, string] =
      # the fonts, packed (tools/genfreefont.py): 4 MB of TrueType take 1.4 MB in every
      # app, and a face is unpacked when it is first used
      [packedAt(fSans), packedAt(fSansBold), packedAt(fSansItalic), packedAt(fSansBoldItalic),
       packedAt(fSerif), packedAt(fSerifBold), packedAt(fSerifItalic), packedAt(fSerifBoldItalic),
       packedAt(fMono), packedAt(fMonoBold), packedAt(fMonoItalic), packedAt(fMonoBoldItalic)]

  when builtin == {fSans .. fMonoBoldItalic}:
    proc packedFont(id: FaceId): string = fontPacked[id]
  elif builtin.card == 0 and defined(retroTiny):
    # (0.99.48: no font in a tiny program and none looked for beside it: its unpackers stay out)
    proc packedFont(id: FaceId): string = ""
  else:
    import std/os

    proc packedFont(id: FaceId): string =
      ## (a face left out: its file beside the program, else FreeSans's
      ## face of the same style, else FreeSans)
      if id in builtin: return fontPacked[id]
      for dir in [getEnv("RETRO_FONTS"), getAppDir() / "fonts", getAppDir() / ".." / "share" / "retroui" / "fonts"]:
        if dir.len == 0: continue
        let f = dir / faceFiles[id] & ".ttf.z"
        if fileExists(f):
          try: return readFile(f)
          except IOError, OSError: discard
      let same = FaceId(ord(id) mod 4)                    # (FreeSans in this style)
      if id != same: return packedFont(same)
      if id != fSans: return packedFont(fSans)
      ""

proc packedFontFile*(file: string): string =
  ## The kit's packed font file named `file` ("FreeSans.ttf.z", as src/retroui/fonts has it),
  ## "" for another name: the Retro Player hands its program the fonts a page reads from
  ## /kit/fonts (`retroui/player`).
  for id in fSans .. fMonoBoldItalic:
    if faceFiles[id] & ".ttf.z" == file: return packedFont(id)
  ""

var
  fontFiles: array[FaceId, FontBytes]       # unpacked or read, kept for the app's life (nil: not
                                            # yet); its face shares them (0.99.21: not a copy)
  faces: array[FaceId, Face]
  given: array[FaceId, FontBytes]           # fonts handed over (`setUserFont`); shared the same
  checked: array[FaceId, Face]              # (their faces parsed when they were checked: not
                                            # parsed again -- an OpenType one made TrueType once)
  resolved: array[FaceId, bool]             # where a face's font comes from: worked out
  standIn: array[FaceId, FaceId]            # ... or another face (itself: none)
  faux: array[FaceId, tuple[bold, italic: bool]]  # ... made bold or slanted from it
  asciiAdv: array[FaceId, array[128, float32]]
  asciiKern: array[FaceId, seq[float32]]   ## 96 x 96 pairs of 32..127, in ems
  runCache, rtlCache: array[FaceId, LruCache[string, Run]]
  picCache: array[2, array[FaceId, LruCache[string, Run]]]   # (0.99.50: texts with the system's emoji)
    ## (the lines shaped, the 4,096 used most recently of each face: 0.97)
  joinsArabic: array[FaceId, int8]          # the face has Arabic's joined forms: 1 yes, 0 no, -1 not known
  chains: array[FaceId, seq[FaceId]]        # the faces characters are looked for in (`chainOf`)
  boldExtra: array[FaceId, float32]         # a faux bold's extra advance, in ems
  ownArabic: array[FaceId, int8]            # Arabic shaped by the face's own tables: 1 yes, 0 no, -1 not known
  userVar: array[FaceId, seq[(string, float)]]
    # a variable font from a file: each style's axis values (`setUserFontVariable`; none: the
    # style made from the regular)
  givenIndex: array[FaceId, int]            # (0.99.40) the face of a collection (.ttc) given
  carriedKnown: array[FaceId, int8]         # (0.99.40) FreeFont's face in the program: 1 yes,
                                            # -1 no, 0 not known yet (`carried`)

const SysFaces = {fSys1 .. fSys8BoldItalic}
  ## (0.99.40) the system's fonts letters were found in: eight families of four

const
  AppFonts* = 8
    ## (0.99.62) How many families of the app's own are kept at a time (`gfx.appFont`).
  AppFaces = {fApp1 .. fApp8BoldItalic}

proc appFace*(n: int): FaceId {.inline.} = FaceId(ord(fApp1) + 4 * (clamp(n, 1, AppFonts) - 1))
  ## (0.99.62) The regular face of the app's font in place `n`, 1 .. `AppFonts`.

type SystemFontHit* = tuple[regular: string; index: int; bold: string; boldIndex: int; variable: bool]
  ## (0.99.40) A font of the system's that has a letter (`systemFontFor`): its file, the face in
  ## it (a collection's), and its bold's when the system has one ("": made bold, or from its
  ## weight axis when `variable` -- Android's Roboto, macOS's San Francisco).

var
  fallbackOrder = @[ffBuiltin, ffSystem]
  systemFontFor*: proc (cp: int): SystemFontHit {.nimcall.}
    ## (0.99.40, `retroui/platform`'s) The system's font that has letter `cp` -- Android's
    ## fallback list, fontconfig, Core Text, Windows' font linking --; nil, or "" back: none.
  facesChanged*: proc () {.nimcall.}
    ## (0.99.40, `gfx`'s) A family of the system's fonts gave its place to another: the glyphs
    ## kept for its faces let go of.
  sysFile: array[8, string]                 # (each family's file and face: "" a free place)
  sysUsed: array[8, int]                    # (when it last gave a letter: the least lately gives
  sysTick = 0                               # its place)
  sysAsked: Table[int32, int8]              # (a letter asked of the system: its family 1..8, 0 none)
  sysBlocks: Table[int32, int8]             # (a block of 128 letters: those of it the system had
                                            # none for, -1 once it had one -- asked no more after
                                            # two with none: a page of a script no font here has
                                            # asked twice, not once a letter)
  sysLetters: int                           # (the letters drawn from them so far, each once)

var unpackLock: Lock
initLock(unpackLock)

template fontsHeld(body: untyped) =
  ## (what the faces' files are is changed under one lock; nothing drawn meanwhile: the busy box's words
  ## would wait for it, held by this very thread -- 0.99.50)
  busyQuiet:
    withLock unpackLock: body

proc regularOf*(id: FaceId): FaceId {.inline.} =
  ## The regular of face `id`'s family.
  if id == fIcons: fIcons else: FaceId(ord(id) and not 3)

proc isBold*(id: FaceId): bool {.inline.} =
  ## A bold face.
  id != fIcons and (ord(id) and 1) != 0

proc isItalic*(id: FaceId): bool {.inline.} =
  ## An italic (or oblique) face.
  id != fIcons and (ord(id) and 2) != 0

proc styled*(id: FaceId; bold, italic: bool): FaceId {.inline.} =
  ## The face of `id`'s family in that style.
  if id == fIcons: fIcons
  else: FaceId(ord(regularOf(id)) + ord(bold) + 2 * ord(italic))

proc builtinFace*(id: FaceId): bool {.inline.} =
  ## Face `id` is one of the program's own (GNU FreeFont, the icons).
  id == fIcons or id <= fMonoBoldItalic

proc carried*(id: FaceId): bool =
  ## (0.99.40) GNU FreeFont's face `id` is in the program -- built in (`-d:retroFonts`), its file
  ## beside it, or FreeSans standing in for it --: drawn from it when a font lacks a letter
  ## (`ffBuiltin`). Every other face: true.
  if id == fIcons or not builtinFace(id): return true
  when defined(wasm): builtin.card > 0
  else:
    if id in builtin: return true
    if carriedKnown[id] == 0: carriedKnown[id] = (if packedFont(id).len > 0: 1 else: -1)
    carriedKnown[id] == 1

proc sysSlot(id: FaceId): int {.inline.} = (ord(id) - ord(fSys1)) div 4
  ## (the family of the system's a face of `SysFaces` is: 0 .. 7)

proc lastResort(id: FaceId): FaceId =
  ## (a face with no font of its own, none of its family either: drawn as)
  styled(fSans, isBold(id), isItalic(id))

when defined(wasm):
  # (0.99.49, the website's 2) A font file beside the page is fetched when a letter is first drawn in it,
  # the page not held for it: the letter in a face that is here until it comes -- the family's regular
  # made bold or slanted, the app's own font, FreeSans --, or, a letter no face here has, not at all;
  # then the window is drawn again (`pageFontsTake`). Before, all twelve came after the start: 1.2 MB.
  proc rwFontWant(path: cstring; n: cint): cint {.importc: "rw_font_want", cdecl.}
    ## (1: on its way; 0: here, or never to come: read as a file is)

  var
    pageLater = true                   # (false: a face's file read as it is first used, the page held)
    pageStood: set[FaceId]             # the faces drawn in another until their file is here

  proc pageFileOf(id: FaceId): string =
    ## (the file `packedFont` reads for `id`)
    for f in [id, FaceId(ord(id) mod 4), fSans]:
      if f in builtin: return pageFiles[f]

  proc pageComing(id: FaceId): bool =
    let file = pageFileOf(id)
    file.len > 0 and rwFontWant(cstring(file), cint(file.len)) == 1

  proc pageStandIn(id: FaceId) =
    ## (face `id`'s file not here: asked for, and which face it is drawn in meanwhile)
    if not pageLater or id == fIcons or not builtinFace(id) or fontFiles[id].size > 0: return
    let bold = isBold(id)
    let italic = isItalic(id)
    let reg = regularOf(id)
    var s = id
    var made = (bold: false, italic: false)
    if reg != id and fontFiles[reg].size > 0:
      s = reg
      made = (bold, italic)
    elif given[fUser].size > 0: s = styled(fUser, bold, italic)
    elif fontFiles[styled(fSans, bold, italic)].size > 0: s = styled(fSans, bold, italic)
    elif fontFiles[fSans].size > 0:
      s = fSans
      made = (bold, italic)
    if s == id or not pageComing(id): return       # (no face here yet: the page waits for this one)
    standIn[id] = s
    faux[id] = made
    pageStood.incl id

proc resolve(id: FaceId) =
  ## Where face `id`'s font comes from: its own bytes (built in, handed
  ## over) or another face's (`standIn`, made bold or slanted from it when
  ## it is the family's regular).
  if resolved[id]: return
  resolved[id] = true
  standIn[id] = id
  faux[id] = (false, false)
  if builtinFace(id) or given[id].size > 0:
    # (0.99.40: FreeFont's face not carried -- `-d:retroFonts=none` -- drawn as the font given, in
    # its style; none given yet: a font of no letters, nothing drawn and nothing raised)
    if id != fIcons and builtinFace(id) and not carried(id) and given[fUser].size > 0:
      standIn[id] = styled(fUser, isBold(id), isItalic(id))
    when defined(wasm): pageStandIn(id)
    return
  let bold = isBold(id)
  let italic = isItalic(id)
  let reg = regularOf(id)
  if userVar[id].len > 0 and given[reg].size > 0:
    standIn[id] = reg                     # (an instance of the regular's variable font)
    return
  if given[reg].size == 0:
    standIn[id] = lastResort(id)          # (no font from a file: FreeSans)
  elif bold and italic and given[styled(reg, true, false)].size > 0:
    # (a bold italic the font lacks: from its bold)
    standIn[id] = styled(reg, true, false)
    faux[id] = (false, true)
  else:
    standIn[id] = reg
    faux[id] = (bold, italic)

var soon: array[FaceId, int]               # a face being unpacked on a thread: its ticket
for t in soon.mitems: t = -1

const nonePacked = defined(retroTiny) and not defined(js) and iconsPacked.len == 0 and
                   (when declared(builtin): builtin.card == 0 else: false)
  ## (0.99.48: nothing packed in this program: what unpacks is left out)

proc unpackFacesSoon*(ids: openArray[FaceId]) =
  ## Starts unpacking built-in faces on a thread of their own (`unpacking`),
  ## for the first frame to find them there: the bold of the UI, the icons.
  when nonePacked: return
  fontsHeld:
    for id in ids:
      # (0.99.48: a web page's faces are files beside it, asked for when one is used: not at the start)
      when defined(wasm):
        if id != fIcons: continue
      if ((id == fIcons and iconsPacked.len > 0) or builtinFace(id)) and carried(id) and fontFiles[id].size == 0 and soon[id] < 0:
        soon[id] = unpackSoon(if id == fIcons: iconsPacked else: packedFont(id))

proc faceSource(id: FaceId): FaceId =
  ## (the face whose file `id` is drawn from, nothing unpacked for it)
  result = id
  for _ in 0 .. 8:
    resolve(result)
    if standIn[result] == result: return
    result = standIn[result]

when defined(wasm):
  proc pageFaces*(id: FaceId): int =
    ## (0.99.48) The files beside the page that drawing in face `id` reads, one bit each (`fSans`'s the
    ## first): none when the app gave a font of its own, or it was read.
    fontsHeld:
      let d = faceSource(id)
      if builtinFace(d) and d != fIcons and fontFiles[d].size == 0 and builtin.card > 0:
        result = 1 shl ord(if d in builtin: d else: fSans)

proc faceUnpacked*(id: FaceId): bool =
  ## (0.99.46) Face `id`'s font is here, or can be had without unpacking it: its first use is only its
  ## reading. False while a thread unpacks it (`unpackFacesSoon`).
  fontsHeld:
    let d = faceSource(id)
    result = fontFiles[d].size > 0 or soon[d] < 0 or (when nonePacked: true else: unpackDone(soon[d]))

proc faceMade*(id: FaceId): bool {.inline.} = faces[id] != nil
  ## (0.99.46) Face `id` was used already: nothing of it is made in a frame that draws in it.

proc unpackSourceSoon*(id: FaceId) =
  ## (0.99.46) `unpackFacesSoon` of the face `id` is drawn from.
  var d: FaceId
  fontsHeld: d = faceSource(id)
  unpackFacesSoon([d])

proc forgetSoonBut*(keep: openArray[FaceId]) =
  ## (0.99.24) The built-in faces being unpacked ahead (`unpackFacesSoon`) not wanted now but
  ## `keep` (and the icons): let go of -- the UI's font became the system's or a file's, and
  ## FreeSans's bold, unpacked for it, stayed unasked for (432 KB).
  when nonePacked: return
  fontsHeld:
    for id in FaceId:
      if soon[id] >= 0 and id != fIcons and id notin keep:
        forgetUnpacked(soon[id])
        soon[id] = -1

proc load(id: FaceId) =
  ## Face `id`'s font bytes into `fontFiles` (a stand-in's: none).
  if fontFiles[id].size > 0: return
  resolve(id)
  if standIn[id] != id: return
  if id == fIcons or builtinFace(id):
    if not nonePacked and soon[id] >= 0:
      fontFiles[id] = fontBytes(when nonePacked: "" else: unpacked(soon[id]))   # (unpacked meanwhile, or waited for)
      soon[id] = -1
      if fontFiles[id].size > 0: return
    let packed = if id == fIcons: iconsPacked elif carried(id): packedFont(id) else: ""
    let raw = when nonePacked: "" else: (if packed.len > 0: unpackBytes(packed) else: "")   # (zlib, or LZMA: `retroui/lzma`)
    when defined(retroTiny):
      # (0.99.48: the font with nothing in it made as the program is compiled, not carried as code)
      const nothing = emptyTtf()
      fontFiles[id] = fontBytes(if raw.len > 0: raw else: nothing)
    else: fontFiles[id] = fontBytes(if raw.len > 0: raw else: emptyTtf())
  elif given[id].size > 0:
    fontFiles[id] = given[id]                # (shared, not copied)

proc dataOfLocked(id: FaceId): FaceId =
  ## (`dataOf` with `unpackLock` held)
  result = id
  for _ in 0 .. 8:
    load(result)
    if standIn[result] == result: return
    result = standIn[result]

proc dataOf(id: FaceId): FaceId =
  ## The face whose font file face `id` is drawn from, its bytes loaded.
  ## (Under the lock: a worker thread's `faceBytes` may load the same face
  ## at the same moment -- both unpacking it, both writing `fontFiles`, one
  ## string freed twice; an LZMA face takes long enough to unpack for it to
  ## happen.)
  {.cast(gcsafe).}:
    fontsHeld:
      result = dataOfLocked(id)

proc fauxStyle*(id: FaceId): tuple[bold, italic: bool] =
  ## Face `id` is made from another (its family has no such style): to be
  ## drawn emboldened, slanted, or both.
  var x = id
  for _ in 0 .. 8:
    resolve(x)
    result.bold = result.bold or faux[x].bold
    result.italic = result.italic or faux[x].italic
    if standIn[x] == x: return
    # (a stand-in from another family: its own style is the one asked for -- that face's own
    # making of it, 0.99.40: FreeSans not carried, the font given's bold made from its regular)
    if regularOf(standIn[x]) != regularOf(x):
      let o = fauxStyle(standIn[x])
      return (result.bold or o.bold, result.italic or o.italic)
    x = standIn[x]

proc faceBytes*(id: FaceId): string =
  ## The font file of face `id`, a copy: for a worker thread to parse a face
  ## of its own (faces are not shared between threads; see `threadFace`).
  {.cast(gcsafe).}:
    fontsHeld:
      let d = dataOfLocked(id)
      result = fontFiles[d].copyBytes   # (a mapped file's not kept copied)
      # (0.99.40: a collection's face alone -- the system's fonts are often .ttc)
      if result.len >= 4 and result[0 .. 3] == "ttcf": result = sfntOf(result, givenIndex[d])

proc threadFace*(id: FaceId): Face =
  ## Face `id` parsed anew, for a worker thread.
  {.cast(gcsafe).}:
    var v = id
    fontsHeld:
      discard dataOfLocked(id)
      let s = standIn[id]
      # (0.99.40: drawn as an instance of another family's variable font: that instance)
      if s != id and regularOf(s) != regularOf(id) and userVar[s].len > 0: v = s
    result = parseFace(faceBytes(v))
    if userVar[v].len > 0: result = result.variation(userVar[v])

var
  faceDepth = 0
  facesMadeUs*: int64
    ## (0.99.36) The time spent unpacking and reading the built-in faces and the fonts given, as
    ## they were first used, since the start (microseconds; the screen's thread's): the frame
    ## report takes it out of the app's own code and names it.
  facesMadeNow*: seq[tuple[id: FaceId; us: int]]
    ## (0.99.36) The faces first used since the frame report last took them (it empties it).

proc faceMake(id: FaceId): Face

proc face*(id: FaceId): Face =
  ## The parsed face `id` (parsed on first use).
  if faces[id] == nil:
    # (0.99.36: its first use timed -- FreeSerif unpacked and read for a check mark is 8 ms here,
    # 17 on a phone, and the report counted it as the app's code)
    let t0 = getMonoTime()
    inc faceDepth
    try:
      discard faceMake(id)
    finally:
      dec faceDepth
    if faceDepth == 0:
      let us = int((getMonoTime() - t0).inMicroseconds)
      facesMadeUs += us
      if facesMadeNow.len < 16: facesMadeNow.add (id, us)
  faces[id]

proc faceMake(id: FaceId): Face =
  ## (`face`'s first use: the face unpacked and read)
  if faces[id] == nil:
    let d = dataOf(id)
    let s = standIn[id]
    if s != id and regularOf(s) != regularOf(id) and (userVar[s].len > 0 or standIn[s] != s):
      # (0.99.40: drawn as another family's face that is itself made -- FreeSans not carried, the
      # variable font given's bold --: that face as it is made)
      faces[id] = face(s)
      asciiAdv[id] = asciiAdv[s]
      asciiKern[id] = asciiKern[s]
      boldExtra[id] = boldExtra[s]
      return faces[id]
    if userVar[id].len > 0:
      # (a style of a variable font: the font at that style's axis values, its data shared)
      let v = (if d != id: face(d) else: parseFace(fontFiles[id], givenIndex[id])).variation(userVar[id])
      faces[id] = v
    elif d != id:
      # (drawn from another face's file: that face, shared; made bold, its
      # letters a little wider, as FreeType makes them)
      faces[id] = face(d)
      asciiAdv[id] = asciiAdv[d]
      asciiKern[id] = asciiKern[d]
      boldExtra[id] = if fauxStyle(id).bold and not fauxStyle(d).bold: FauxBoldEm else: 0
      if boldExtra[id] > 0:
        for c in 32 .. 126: asciiAdv[id][c] += boldExtra[id]
      return faces[id]
    if faces[id] == nil:
      faces[id] =
        if checked[id] != nil: move(checked[id])
        elif id in [fUserBold, fUserItalic, fUserBoldItalic]:
          # (a style read when first drawn: one that cannot be, the regular -- 0.99.22)
          try: parseFace(fontFiles[id])
          except CatchableError: face(fUser)
        elif id in SysFaces + AppFaces and regularOf(id) != id:
          # (a system font's bold: one that cannot be read, its regular -- made bold)
          try: parseFace(fontFiles[id], givenIndex[id])
          except CatchableError: face(regularOf(id))
        else: parseFace(fontFiles[id], givenIndex[id])
    let f = faces[id]
    let em = float32(f.unitsPerEm)
    for c in 32 .. 126:
      asciiAdv[id][c] = float32(f.advance(f.glyphOf(c))) / em
    asciiAdv[id][9] = asciiAdv[id][32] * TabStops
    asciiKern[id] = newSeq[float32](96 * 96)
    if f.hasKerning:
      var gs: seq[int]
      for c in 32 .. 126: gs.add f.glyphOf(c)
      let t = f.kerningTable(gs)          # (every pair at once: 16 times quicker)
      for a in 32 .. 126:
        if gs[a - 32] == 0: continue
        for b in 32 .. 126:
          let k = t[(a - 32) * 95 + b - 32]
          if k != 0: asciiKern[id][(a - 32) * 96 + b - 32] = float32(k) / em
  faces[id]

proc fontName*(id: FaceId): string =
  ## The family of the font face `id` is drawn in ("FreeSans", "Segoe UI").
  face(id).family

proc forgetFaces(ids: openArray[FaceId]) =
  for id in ids:
    faces[id] = nil
    checked[id] = nil
    fontsHeld: fontFiles[id] = nil
    resolved[id] = false
    joinsArabic[id] = -1
    ownArabic[id] = -1      # (0.99.42: with the joining -- known for the empty face, it stayed no)
  for id in FaceId:
    # (a face drawn from one of them is worked out again too)
    if faces[id] != nil and resolved[id] and standIn[id] != id and standIn[id] in ids:
      faces[id] = nil
      resolved[id] = false
    runCache[id].clear()
    rtlCache[id].clear()
    for c in picCache.mitems: c[id].clear()
    chains[id] = @[]
  if fUser in ids:
    # (0.99.40: FreeFont's faces not carried are drawn as the font given: worked out again)
    for id in fSans .. fMonoBoldItalic:
      if not carried(id):
        faces[id] = nil
        checked[id] = nil
        fontsHeld: fontFiles[id] = nil
        resolved[id] = false
        joinsArabic[id] = -1
        ownArabic[id] = -1
  # (0.99.42: a face drawn from one of them -- FreeSans's place drawn as the app's font -- is
  # known again too: its Arabic was "no" while the place held the empty face)
  for id in FaceId:
    if standIn[id] in ids or id in ids: ownArabic[id] = -1

for id in FaceId:
  joinsArabic[id] = -1
  ownArabic[id] = -1

proc pageFontsTake*(): bool =
  ## (0.99.49, a web page's, between frames) The fonts asked for that came put in their places: true when
  ## the window should be drawn again. False elsewhere.
  when defined(wasm):
    if pageStood == {}: return false
    var here: seq[FaceId]
    for id in pageStood:
      if not pageComing(id): here.add id
    if here.len == 0: return false
    for id in here: pageStood.excl id
    forgetFaces(here)
    if facesChanged != nil: facesChanged()
    true
  else: false

proc pageFontsNow*() =
  ## (0.99.49) On a web page: from here on a font of the kit's is read as it is first used, the page
  ## held while it comes, and those on their way are waited for -- for what is made once and not drawn
  ## again: a PDF (`newPdf` calls it), text drawn into a picture that is kept. Elsewhere the fonts are
  ## in the program: nothing to do.
  when defined(wasm):
    pageLater = false
    if pageStood == {}: return
    var ids: seq[FaceId]
    for id in pageStood: ids.add id
    pageStood = {}
    forgetFaces(ids)
    if facesChanged != nil: facesChanged()

proc setFamily(reg: FaceId; regular, bold, italic, boldItalic: FontBytes): Face
  ## (a family's four faces given: what `setUserFont` and `setAppFace` are)

proc setUserFont*(regular: FontBytes; bold: FontBytes = nil; italic: FontBytes = nil;
                  boldItalic: FontBytes = nil) =
  ## The font of files as the faces `fUser` .. `fUserBoldItalic` (`bold`, `italic`, `boldItalic`:
  ## its other styles, when it has them -- a style not given, nil, is made from the regular), its
  ## bytes shared with its faces, not copied (0.99.21: `fontFileBytes` maps a file). Raises
  ## `FontError` when one is not a TrueType font we read. (0.99.22) The regular is read now; the
  ## other styles are looked at (`fontReadable`) and read when they are first drawn -- a PostScript
  ## font's made TrueType then, not at the start: one that cannot be read is drawn as the regular.
  discard setFamily(fUser, regular, bold, italic, boldItalic)

proc setFamily(reg: FaceId; regular, bold, italic, boldItalic: FontBytes): Face =
  let f = parseFace(regular)
  # (0.99.48: a font of another script's letters alone, with no A: what it lacks comes from the others)
  if f == nil or f.unitsPerEm <= 0 or (f.glyphOf(ord('A')) == 0 and f.glyphOf(ord(' ')) == 0):
    raise newException(FontError, "not a font we read")
  var styles = [bold, italic, boldItalic]
  for i, what in ["the bold", "the italic", "the bold italic"]:
    if styles[i].size > 0:
      if not fontReadable(styles[i]): raise newException(FontError, what & " is not a font we read")
    else: styles[i] = nil
  let ids = [reg, styled(reg, true, false), styled(reg, false, true), styled(reg, true, true)]
  given[ids[0]] = regular
  for i in 0 .. 2: given[ids[i + 1]] = styles[i]
  for id in ids: userVar[id] = @[]
  forgetFaces(ids)
  checked[reg] = f
  f

proc setAppFace*(n: int; regular: FontBytes; bold: FontBytes = nil; italic: FontBytes = nil;
                 boldItalic: FontBytes = nil) =
  ## (0.99.62) The font in place `n` of the app's own (1 .. `AppFonts`; `gfx.appFont` chooses the place and keeps them by
  ## name). A style not given is made from the regular -- a bold from its weights when it is a variable font. Raises
  ## `FontError` when one is not a font we read.
  let reg = appFace(n)
  let f = setFamily(reg, regular, bold, italic, boldItalic)
  if bold == nil:
    for a in f.axes:
      if a.tag == "wght" and a.maxV > 400 and a.minV <= 400:
        userVar[reg] = @[("wght", 400.0)]
        userVar[styled(reg, true, false)] = @[("wght", min(700.0, float(a.maxV)))]
        checked[reg] = nil

proc dropAppFace*(n: int) =
  ## (0.99.62) Place `n`'s font let go of.
  let reg = appFace(n)
  let ids = [reg, styled(reg, true, false), styled(reg, false, true), styled(reg, true, true)]
  for id in ids:
    given[id] = nil
    userVar[id] = @[]
  forgetFaces(ids)

proc setUserFont*(regular: sink string; bold: sink string = ""; italic: sink string = "";
                  boldItalic: sink string = "") =
  ## The font from a file (TrueType bytes; `bold`, `italic`, `boldItalic`:
  ## its other styles, when it has them -- a style not given is made from
  ## the regular): the faces `fUser` .. `fUserBoldItalic`, the bytes taken over. Raises
  ## `FontError` when one is not a TrueType font we read.
  proc held(s: sink string): FontBytes = (if s.len > 0: fontBytes(s) else: nil)
  setUserFont(fontBytes(regular), held(bold), held(italic), held(boldItalic))

proc userFontBytes*(): int64 =
  ## The bytes of the fonts handed over from files (`setUserFont`, `setUserFontVariable`; the
  ## system's own, read as one): what the UI's font holds while it is in use -- a font of tens
  ## of megabytes chosen in Appearance is the user's choice, not memory the app grew by (a
  ## soak's count takes it off, `memwatch`; 0.95).
  for id in fUser .. fUserBoldItalic: result += int64(given[id].size)
  for id in fApp1 .. fApp8BoldItalic: result += int64(given[id].size)

proc systemFontBytes*(): int64 =
  ## (0.99.50) The memory the system's fonts take that were opened for letters no other font has (Chinese, an
  ## old script's): held while they are drawn from, eight families at most.
  var seen: array[FaceId, Face]
  var n = 0
  for id in SysFaces:
    if faces[id] == nil or faces[id] in seen.toOpenArray(FaceId(0), FaceId(max(0, n - 1))): continue
    seen[FaceId(n)] = faces[id]
    inc n
    result += faces[id].bytesKept

proc fontMemory*(): int64 =
  ## (0.99.14, `memwatch.memoryFacts`) The bytes of the fonts the kit holds: the built-in faces
  ## unpacked as they were first drawn, the fonts from files (`userFontBytes`) and the copies of
  ## them in use.
  {.cast(gcsafe).}:
    fontsHeld:
      for id in FaceId:
        if id notin SysFaces: result += int64(fontFiles[id].size)
  result += userFontBytes()

proc fontsHeld*(): seq[tuple[face: FaceId; bytes: int]] =
  ## (0.99.18, `memwatch.memoryFacts`) The faces whose fonts are unpacked or read now, the
  ## largest first: which of the kit's faces a program has drawn with.
  {.cast(gcsafe).}:
    fontsHeld:
      for id in FaceId:
        # (the system's fonts mapped for their letters: the system's pages, said apart -- `systemFontsUsed`)
        if fontFiles[id].size > 0 and id notin SysFaces: result.add (id, fontFiles[id].size)
  for i in 1 ..< result.len:
    var j = i
    while j > 0 and result[j].bytes > result[j - 1].bytes:
      swap(result[j], result[j - 1])
      dec j

proc setUserFontVariable*(d: FontBytes; regular, bold, italic, boldItalic: seq[(string, float)]) =
  ## A variable font as the faces `fUser` .. `fUserBoldItalic`: one file, each style the font at
  ## its axis values (`regular` @[("wght", 400.0)], `bold` @[("wght", 700.0)]...; an empty one:
  ## made from the regular, as a static font's missing style is). Its bytes shared, not copied
  ## (0.99.21). Raises `FontError` when it is not a font we read.
  let f = parseFace(d)
  # (0.99.48: a font of another script's letters alone, with no A: what it lacks comes from the others)
  if f == nil or f.unitsPerEm <= 0 or (f.glyphOf(ord('A')) == 0 and f.glyphOf(ord(' ')) == 0):
    raise newException(FontError, "not a font we read")
  given[fUser] = d
  given[fUserBold] = nil
  given[fUserItalic] = nil
  given[fUserBoldItalic] = nil
  userVar[fUser] = regular
  userVar[fUserBold] = bold
  userVar[fUserItalic] = italic
  userVar[fUserBoldItalic] = boldItalic
  forgetFaces([fUser, fUserBold, fUserItalic, fUserBoldItalic])

proc setUserFontVariable*(data: sink string; regular, bold, italic, boldItalic: seq[(string, float)]) =
  ## A variable font from a file as the faces `fUser` .. `fUserBoldItalic` (see the one above;
  ## `data` taken over). Raises `FontError` when it is not a font we read.
  setUserFontVariable(fontBytes(data), regular, bold, italic, boldItalic)

proc userFontAxes*(): seq[string] =
  ## The axes of the font from a file ("wght", "opsz"...): none for a static font.
  if given[fUser].size == 0: return
  for a in parseFace(given[fUser]).axes: result.add a.tag

proc hasUserFont*(): bool = given[fUser].size > 0
  ## A font from a file was given (`setUserFont`).

const builtinLines*: array[fSans .. fMonoBoldItalic, tuple[upem, ascent, descent, gap: int16]] = [
  (1000'i16, 900'i16, -200'i16, 100'i16), (1000'i16, 900'i16, -200'i16, 100'i16),
  (1000'i16, 900'i16, -200'i16, 100'i16), (1000'i16, 900'i16, -200'i16, 100'i16),
  (1000'i16, 900'i16, -200'i16, 100'i16), (1000'i16, 900'i16, -200'i16, 100'i16),
  (1000'i16, 900'i16, -200'i16, 100'i16), (1000'i16, 900'i16, -200'i16, 100'i16),
  (1000'i16, 800'i16, -200'i16, 0'i16), (1000'i16, 800'i16, -200'i16, 0'i16),
  (1000'i16, 800'i16, -200'i16, 0'i16), (1000'i16, 800'i16, -200'i16, 0'i16)]
  ## (0.99.24) The built-in faces' lines -- head's units an em, hhea's ascent, descent and line
  ## gap, as `face` reads them --: a line's height known without unpacking its face (FreeSans,
  ## 517 KB, was unpacked at every start for it, an app drawn in the system's font then).
  ## `test_v09924` holds them to the fonts.

proc lineNumbers(id: FaceId): tuple[upem, ascent, descent, gap: int; builtin: bool] =
  # (0.99.40: and FreeFont's face not carried, nothing given -- `-d:retroFonts=none` at the
  # start: the line known without reading a face, as FreeSans's. 0.99.48: on a web page too, which
  # read FreeSans for it before its first frame)
  if id <= fMonoBoldItalic and (id in builtin or (not carried(id) and given[fUser].size == 0)):
    let m = builtinLines[id]
    return (int(m.upem), int(m.ascent), int(m.descent), int(m.gap), true)
  let f = face(id)
  (f.unitsPerEm, f.ascent, f.descent, f.lineGap, builtinFace(dataOf(id)))

proc lineFactor*(id: FaceId; withGap = false): float32 =
  ## Height of a line of face `id`, in ems: ascent + descent, and with its
  ## line gap for a font not built in or when `withGap` (the UI's lines).
  let f = lineNumbers(id)
  let gap = if withGap or not f.builtin: max(0, f.gap) else: 0
  float32(f.ascent - f.descent + gap) / float32(f.upem)

proc ascentFactor*(id: FaceId; withGap = false): float32 =
  ## Height of face `id` above the baseline, in ems: with half its line gap
  ## for a font not built in or when `withGap` (the UI's lines).
  let f = lineNumbers(id)
  let gap = if withGap or not f.builtin: max(0, f.gap) else: 0
  float32(f.ascent + gap div 2) / float32(f.upem)

proc lineFactor*(): float32 = lineFactor(fSans)
  ## Height of a line of FreeSans, in ems (ascent + descent).

proc ascentFactor*(): float32 = ascentFactor(fSans)
  ## Height of FreeSans above the baseline, in ems.

proc advanceFactor*(id: FaceId): float32 =
  ## A monospaced face's advance, in ems (0: not monospaced).
  let f = face(id)
  let g = f.glyphOf(ord('0'))
  if g == 0: return 0
  let a = f.advance(g)
  if a == f.advance(f.glyphOf(ord('i'))) and a == f.advance(f.glyphOf(ord('M'))):
    float32(a) / float32(f.unitsPerEm)
  else: 0

# ---- character classes ----------------------------------------------------------------

proc isMark*(cp: int): bool =
  ## A combining mark (drawn over or under the letter before it).
  case cp
  of 0x0300..0x036F, 0x0483..0x0489, 0x0591..0x05BD, 0x05BF, 0x05C1, 0x05C2,
     0x05C4, 0x05C5, 0x05C7, 0x0610..0x061A, 0x064B..0x065F, 0x0670,
     0x06D6..0x06DC, 0x06DF..0x06E4, 0x06E7, 0x06E8, 0x06EA..0x06ED, 0x0711,
     0x0730..0x074A, 0x07A6..0x07B0, 0x07EB..0x07F3, 0x07FD, 0x0816..0x0819,
     0x081B..0x0823, 0x0825..0x0827, 0x0829..0x082D, 0x0859..0x085B,
     0x0897..0x089F, 0x08CA..0x08E1, 0x08E3..0x08FF,
     0x0E31, 0x0E34..0x0E3A, 0x0E47..0x0E4E,
     0x1AB0..0x1AFF, 0x1DC0..0x1DFF, 0x20D0..0x20FF, 0xFE00..0xFE0F,
     0xFE20..0xFE2F: true
  else: false

proc isInvisible(cp: int): bool =
  ## A character with no glyph: a control, a joiner, a direction mark or
  ## embedding, a variation selector.
  if cp < 0x80: return cp < 32 and cp != 9 or cp == 0x7F
  case cp
  of 0x80..0x9F, 0xAD, 0x061C, 0x180E, 0x200B..0x200F, 0x2028..0x202E,
     0x2060..0x206F, 0xFE00..0xFE0F, 0xFEFF, 0xFFF0..0xFFF8, 0xE0000..0xE0FFF: true
  else: false

type BidiClass = enum
  bL, bR, bAL, bEN, bAN, bES, bET, bCS, bNSM, bWS, bON,
  bB, bS, bBN,                                  # paragraph, segment separators; boundary neutral
  bLRE, bRLE, bLRO, bRLO, bPDF, bLRI, bRLI, bFSI, bPDI   # the explicit controls

const
  latinBidi = block:
    # (the classes of U+0000 .. U+00FF)
    var t: array[256, BidiClass]
    for c in 0 .. 255:
      t[c] =
        case c
        of 0x30..0x39, 0xB2, 0xB3, 0xB9: bEN
        of 0x2B, 0x2D: bES
        of 0x23..0x25, 0xA2..0xA5, 0xB0, 0xB1: bET
        of 0x2C, 0x2E, 0x2F, 0x3A, 0xA0: bCS
        of 0x0A, 0x0D, 0x1C..0x1E, 0x85: bB
        of 0x09, 0x0B, 0x1F: bS
        of 0x0C, 0x20: bWS
        of 0x00..0x08, 0x0E..0x1B, 0x7F..0x84, 0x86..0x9F, 0xAD: bBN
        of 0x41..0x5A, 0x61..0x7A, 0xAA, 0xB5, 0xBA, 0xC0..0xD6, 0xD8..0xF6, 0xF8..0xFF: bL
        else: bON
    t
  removedBidi = {bBN, bLRE, bRLE, bLRO, bRLO, bPDF}   # (left out of the levels: X9)
  isolateBidi = {bLRI, bRLI, bFSI}
  MaxDepth = 125'i8                                 # (the deepest embedding: BD2)

proc bidiClass(cp: int): BidiClass =
  ## The bidirectional class of `cp` (UAX #9; the scripts and symbols text
  ## is written in -- what is not listed reads left to right).
  if cp < 0x100: return latinBidi[cp]
  if cp < 0x0590:
    return case cp
      of 0x0300..0x036F, 0x0483..0x0489: bNSM
      of 0x02B9, 0x02BA, 0x02C2..0x02CF, 0x02D2..0x02DF, 0x02E5..0x02ED, 0x02EF..0x02FF,
         0x0374, 0x0375, 0x037E, 0x0384, 0x0385, 0x0387, 0x03F6, 0x058A, 0x058D, 0x058E: bON
      of 0x058F: bET
      else: bL
  if cp < 0x0900:
    # Hebrew, Arabic, Syriac, Thaana, NKo, Samaritan, Mandaic
    if isMark(cp): return bNSM
    return case cp
      of 0x0600..0x0605, 0x0660..0x0669, 0x066B, 0x066C, 0x06DD, 0x0890, 0x0891, 0x08E2: bAN
      of 0x06F0..0x06F9: bEN
      of 0x0609, 0x060A, 0x066A: bET
      of 0x060C: bCS
      of 0x0606, 0x0607, 0x060E, 0x060F, 0x06DE, 0x06E9, 0x07F6..0x07F9: bON
      of 0x0590..0x05FF, 0x07C0..0x07F5, 0x07FA..0x085F: bR
      else: bAL
  if cp < 0x2000:
    return case cp
      of 0x1AB0..0x1AFF, 0x1DC0..0x1DFF: bNSM
      of 0x09F2, 0x09F3, 0x09FB, 0x0AF1, 0x0BF9, 0x0E3F, 0x17DB: bET
      of 0x0BF3..0x0BF8, 0x0BFA, 0x0C78..0x0C7E, 0x0F3A..0x0F3D, 0x1390..0x1399, 0x1400,
         0x169B, 0x169C, 0x17F0..0x17F9, 0x1800..0x180A, 0x1940, 0x1944, 0x1945,
         0x19DE..0x19FF, 0x1FBD, 0x1FBF..0x1FC1, 0x1FCD..0x1FCF, 0x1FDD..0x1FDF,
         0x1FED..0x1FEF, 0x1FFD, 0x1FFE: bON
      of 0x1680: bWS
      of 0x180E: bBN
      else: bL
  if cp < 0x3000:
    return case cp
      of 0x2000..0x200A, 0x2028, 0x205F: bWS
      of 0x200B..0x200D, 0x2060..0x2065, 0x206A..0x206F: bBN
      of 0x200E: bL
      of 0x200F: bR
      of 0x2029: bB
      of 0x202A: bLRE
      of 0x202B: bRLE
      of 0x202C: bPDF
      of 0x202D: bLRO
      of 0x202E: bRLO
      of 0x2066: bLRI
      of 0x2067: bRLI
      of 0x2068: bFSI
      of 0x2069: bPDI
      of 0x202F, 0x2044: bCS
      of 0x2030..0x2034, 0x20A0..0x20CF, 0x212E, 0x2213: bET
      of 0x2070, 0x2074..0x2079, 0x2080..0x2089, 0x2488..0x249B: bEN
      of 0x207A, 0x207B, 0x208A, 0x208B, 0x2212: bES
      of 0x20D0..0x20FF: bNSM
      of 0x2010..0x2027, 0x2035..0x2043, 0x2045..0x205E, 0x207C..0x207E, 0x208C..0x208E,
         0x2100, 0x2101, 0x2103..0x2106, 0x2108, 0x2109, 0x2114, 0x2116..0x2118,
         0x211E..0x2123, 0x2125, 0x2127, 0x2129, 0x213A, 0x213B, 0x2140..0x2144,
         0x214A..0x214D, 0x2150..0x215F, 0x2189..0x2211, 0x2214..0x2335,
         0x237B..0x2394, 0x2396..0x2487, 0x24EA..0x26AB, 0x26AD..0x27FF,
         0x2900..0x2B73, 0x2B76..0x2BFF, 0x2CE5..0x2CEA, 0x2CF9..0x2CFF,
         0x2E00..0x2FFF: bON
      else: bL
  if cp < 0xFB1D:
    return case cp
      of 0x3000: bWS
      of 0x302A..0x302D, 0x3099, 0x309A, 0xA66F..0xA672, 0xA674..0xA67D, 0xA69E, 0xA69F: bNSM
      of 0x3001..0x3004, 0x3008..0x3020, 0x3030, 0x3036, 0x3037, 0x303D..0x303F,
         0x309B, 0x309C, 0x30A0, 0x30FB, 0x31C0..0x31EF, 0x321D, 0x321E,
         0x3250..0x325F, 0x327C..0x327E, 0x32B1..0x32BF, 0x32CC..0x32CF,
         0x3377..0x337A, 0x33DE, 0x33DF, 0x33FF, 0x4DC0..0x4DFF, 0xA490..0xA4C6,
         0xA60D..0xA60F, 0xA673, 0xA67E, 0xA67F, 0xA700..0xA721, 0xA788, 0xA828..0xA82B,
         0xA874..0xA877, 0xAB6A, 0xAB6B: bON
      of 0xA838, 0xA839: bET
      else: bL
  if cp < 0x10000:
    return case cp
      of 0xFB1E, 0xFE00..0xFE0F, 0xFE20..0xFE2F: bNSM
      of 0xFB29, 0xFE62, 0xFE63, 0xFF0B, 0xFF0D: bES
      of 0xFB1D, 0xFB1F..0xFB28, 0xFB2A..0xFB4F: bR
      of 0xFD3E..0xFD4F, 0xFDCF, 0xFDFD..0xFDFF, 0xFE10..0xFE19, 0xFE30..0xFE4F, 0xFE51,
         0xFE54, 0xFE56..0xFE5E, 0xFE60, 0xFE61, 0xFE64..0xFE68, 0xFE6B, 0xFF01, 0xFF02,
         0xFF06..0xFF0A, 0xFF1B..0xFF20, 0xFF3B..0xFF40, 0xFF5B..0xFF65, 0xFFE2..0xFFE4,
         0xFFE8..0xFFEE, 0xFFF9..0xFFFD: bON
      of 0xFDD0..0xFDEF, 0xFEFF, 0xFFF0..0xFFF8, 0xFFFE, 0xFFFF: bBN
      of 0xFB50..0xFD3D, 0xFD50..0xFDCE, 0xFDF0..0xFDFC, 0xFE70..0xFEFE: bAL
      of 0xFE50, 0xFE52, 0xFE55, 0xFF0C, 0xFF0E, 0xFF0F, 0xFF1A: bCS
      of 0xFE5F, 0xFE69, 0xFE6A, 0xFF03..0xFF05, 0xFFE0, 0xFFE1, 0xFFE5, 0xFFE6: bET
      of 0xFF10..0xFF19: bEN
      else: bL
  case cp
  of 0x10D00..0x10D23, 0x10D28..0x10D2F, 0x10D3A..0x10D3F, 0x10EC0..0x10EFF,
     0x10F30..0x10F6F, 0x1EC70..0x1ECBF, 0x1ED00..0x1ED4F, 0x1EE00..0x1EEEF,
     0x1EEF2..0x1EEFF: bAL
  of 0x10D30..0x10D39, 0x10E60..0x10E7E: bAN
  of 0x10800..0x10CFF, 0x10D40..0x10E5F, 0x10E7F..0x10EBF, 0x10F00..0x10F2F,
     0x10F70..0x10FFF, 0x1E800..0x1EC6F, 0x1ECC0..0x1ECFF, 0x1ED50..0x1EDFF,
     0x1EF00..0x1EFFF: bR
  of 0x10D24..0x10D27, 0xE0100..0xE01EF: bNSM
  of 0x1F000..0x1F0FF, 0x1F10B..0x1F10F, 0x1F12F, 0x1F16A..0x1F16F, 0x1F1AD,
     0x1F260..0x1F265, 0x1F300..0x1FBCA, 0x1EEF0, 0x1EEF1: bON
  of 0x1F100..0x1F10A, 0x1FBF0..0x1FBF9, 0x1D7CE..0x1D7FF: bEN
  of 0xE0000..0xE00FF, 0xE01F0..0xE0FFF, 0x1BCA0..0x1BCA3, 0x1D173..0x1D17A: bBN
  else: bL

proc scanText(cps: openArray[int]): tuple[arabic, rtl, bidi, syllabic: bool] =
  ## What a line needs: Arabic joining, (it has) right-to-left letters, the
  ## bidi algorithm (levels other than 0: right-to-left letters, Arabic
  ## numbers, explicit controls), (0.99.48) a script drawn a syllable at a time (India's, Khmer, Myanmar).
  for c in cps:
    if c < 0x0590: continue
    if c in 0x0900 .. 0x0D7F or c in 0x1000 .. 0x109F or c in 0x1780 .. 0x17FF or c in 0xA8E0 .. 0xA8FF or
       c in 0xA9E0 .. 0xA9FF or c in 0xAA60 .. 0xAA7F: result.syllabic = true
    elif (c in 0x0D80 .. 0x1CCF or c in 0xA800 .. 0xABFF or c in 0x11100 .. 0x1114F) and scriptOf(c).syllabic:
      result.syllabic = true                                  # (0.99.54: Sinhala, Tibetan, Javanese...)
    if c in 0x0600..0x06FF or c in 0x0750..0x077F: result.arabic = true
    case bidiClass(c)
    of bR, bAL:
      result.rtl = true
      result.bidi = true
    of bAN, bLRE .. bPDI: result.bidi = true
    else: discard

var rtlInterface = false   # (`setRtlInterface`)
var visualCache = initLru[string, seq[tuple[cp: int; rtl: bool]]](2048)

proc textIsRtl*(s: string): bool =
  ## Whether `s` reads right to left: its first letter is Arabic or Hebrew
  ## (or a right-to-left mark), what is inside isolates (U+2066..2069) left
  ## out -- the paragraph direction of UAX #9 (P2, P3).
  var depth = 0
  for r in s.runes:
    case bidiClass(int(r))
    of bL: (if depth == 0: return false)
    of bR, bAL: (if depth == 0: return true)
    of bLRI, bRLI, bFSI: inc depth
    of bPDI: (if depth > 0: dec depth)
    else: discard
  false

proc strongDir*(s: string): int =
  ## The direction of `s` from its first strong character (isolates left
  ## out): 0 left to right, 1 right to left, 2 a number, -1 none
  ## (punctuation, spaces).
  var depth = 0
  for r in s.runes:
    case bidiClass(int(r))
    of bL: (if depth == 0: return 0)
    of bR, bAL: (if depth == 0: return 1)
    of bEN, bAN: (if depth == 0: return 2)
    of bLRI, bRLI, bFSI: inc depth
    of bPDI: (if depth > 0: dec depth)
    else: discard
  -1

const
  mirrorNext = [  # (characters whose mirror image is the next one: "(" ")", "≤" "≥")
    0x0028, 0x0F3A, 0x0F3C, 0x169B, 0x2039, 0x2045, 0x207D, 0x208D, 0x223C, 0x2252, 0x2254,
    0x2264, 0x2266, 0x2268, 0x226A, 0x226E, 0x2270, 0x2272, 0x2274, 0x2276, 0x2278, 0x227A,
    0x227C, 0x227E, 0x2280, 0x2282, 0x2284, 0x2286, 0x2288, 0x228A, 0x228F, 0x2291, 0x22A2,
    0x22B0, 0x22B2, 0x22B4, 0x22B6, 0x22C9, 0x22CB, 0x22D0, 0x22D6, 0x22D8, 0x22DA, 0x22DC,
    0x22DE, 0x22E0, 0x22E2, 0x22E4, 0x22E6, 0x22E8, 0x22EA, 0x22EC, 0x22F0, 0x2308, 0x230A,
    0x2329, 0x2768, 0x276A, 0x276C, 0x276E, 0x2770, 0x2772, 0x2774, 0x27C3, 0x27C5, 0x27C8,
    0x27D5, 0x27DD, 0x27E2, 0x27E4, 0x27E6, 0x27E8, 0x27EA, 0x27EC, 0x27EE, 0x2983, 0x2985,
    0x2987, 0x2989, 0x298B, 0x298E, 0x2991, 0x2993, 0x2995, 0x2997, 0x29A4, 0x29A8, 0x29AA,
    0x29AC, 0x29AE, 0x29C0, 0x29C4, 0x29CF, 0x29D1, 0x29D4, 0x29D8, 0x29DA, 0x29E8, 0x29F8,
    0x29FC, 0x2A2B, 0x2A2D, 0x2A34, 0x2A3C, 0x2A64, 0x2A79, 0x2A7B, 0x2A7D, 0x2A7F, 0x2A81,
    0x2A83, 0x2A85, 0x2A87, 0x2A89, 0x2A8B, 0x2A8D, 0x2A8F, 0x2A91, 0x2A93, 0x2A95, 0x2A97,
    0x2A99, 0x2A9B, 0x2A9D, 0x2A9F, 0x2AA1, 0x2AA6, 0x2AA8, 0x2AAA, 0x2AAC, 0x2AAF, 0x2AB1,
    0x2AB3, 0x2AB5, 0x2AB7, 0x2AB9, 0x2ABB, 0x2ABD, 0x2ABF, 0x2AC1, 0x2AC3, 0x2AC5, 0x2AC7,
    0x2AC9, 0x2ACB, 0x2ACD, 0x2ACF, 0x2AD1, 0x2AD3, 0x2AD5, 0x2AEC, 0x2AF7, 0x2AF9, 0x2E02,
    0x2E04, 0x2E09, 0x2E0C, 0x2E1C, 0x2E20, 0x2E22, 0x2E24, 0x2E26, 0x2E28, 0x2E55, 0x2E57,
    0x2E59, 0x2E5B, 0x2E62, 0x3008, 0x300A, 0x300C, 0x300E, 0x3010, 0x3014, 0x3016, 0x3018,
    0x301A, 0xFE59, 0xFE5B, 0xFE5D, 0xFE64, 0xFF08, 0xFF5F, 0xFF62, 0x1DB03, 0x1DB05, 0x1DB08]
  mirrorPairs = [  # (the other pairs)
    (0x003C, 0x003E), (0x005B, 0x005D), (0x007B, 0x007D), (0x00AB, 0x00BB), (0x2208, 0x220B),
    (0x2209, 0x220C), (0x220A, 0x220D), (0x2215, 0x29F5), (0x221D, 0x1DB10), (0x221F, 0x2BFE),
    (0x2220, 0x29A3), (0x2221, 0x299B), (0x2222, 0x29A0), (0x2224, 0x2AEE), (0x2243, 0x22CD),
    (0x2245, 0x224C), (0x2298, 0x29B8), (0x22A6, 0x2ADE), (0x22A8, 0x2AE4), (0x22A9, 0x2AE3),
    (0x22AB, 0x2AE5), (0x22B8, 0x27DC), (0x22F2, 0x22FA), (0x22F3, 0x22FB), (0x22F4, 0x22FC),
    (0x22F6, 0x22FD), (0x22F7, 0x22FE), (0x27CB, 0x27CD), (0x298D, 0x2990), (0xFF1C, 0xFF1E),
    (0xFF3B, 0xFF3D), (0xFF5B, 0xFF5D)]
  mirrorTable = block:
    # (character, its mirror image) by character: Unicode's BidiMirroring.txt
    var t: seq[(int32, int32)]
    for c in mirrorNext:
      t.add (int32(c), int32(c + 1))
      t.add (int32(c + 1), int32(c))
    for (a, b) in mirrorPairs:
      t.add (int32(a), int32(b))
      t.add (int32(b), int32(a))
    t.sort(proc (x, y: (int32, int32)): int = cmp(x[0], y[0]))
    t

proc mirror(cp: int): int =
  case cp
  of ord('('): ord(')')
  of ord(')'): ord('(')
  of ord('['): ord(']')
  of ord(']'): ord('[')
  of ord('{'): ord('}')
  of ord('}'): ord('{')
  of ord('<'): ord('>')
  of ord('>'): ord('<')
  elif cp < 0xAB: cp
  else:
    var lo = 0
    var hi = mirrorTable.high
    while lo <= hi:
      let m = (lo + hi) shr 1
      let c = int(mirrorTable[m][0])
      if c == cp: return int(mirrorTable[m][1])
      if c < cp: lo = m + 1 else: hi = m - 1
    cp

proc isOpenBracket(cp: int): bool =
  ## (an opening paired bracket: BidiBrackets.txt; its closing one is its
  ## mirror image)
  case cp
  of 0x28, 0x5B, 0x7B, 0x0F3A, 0x0F3C, 0x169B, 0x2045, 0x207D, 0x208D, 0x2308, 0x230A,
     0x2329, 0x2768, 0x276A, 0x276C, 0x276E, 0x2770, 0x2772, 0x2774, 0x27C5, 0x27E6,
     0x27E8, 0x27EA, 0x27EC, 0x27EE, 0x2983, 0x2985, 0x2987, 0x2989, 0x298B, 0x298D,
     0x298F, 0x2991, 0x2993, 0x2995, 0x2997, 0x29D8, 0x29DA, 0x29FC, 0x2E22, 0x2E24,
     0x2E26, 0x2E28, 0x2E55, 0x2E57, 0x2E59, 0x2E5B, 0x2E62, 0x3008, 0x300A, 0x300C,
     0x300E, 0x3010, 0x3014, 0x3016, 0x3018, 0x301A, 0xFE59, 0xFE5B, 0xFE5D, 0xFF08,
     0xFF3B, 0xFF5B, 0xFF5F, 0xFF62: true
  else: false

# ---- Arabic joining ---------------------------------------------------------------------

var formsOf: Table[int, array[4, uint16]]
var lamAlefOf: Table[int, (uint16, uint16)]
var isolatedOf: Table[int, int]     ## an isolated presentation form -> its letter

proc initArabic() =
  if formsOf.len > 0: return
  for (k, v) in arabicForms:
    formsOf[int(k)] = v
    if v[0] != 0: isolatedOf[int(v[0])] = int(k)
  for (k, iso, fin) in lamAlef: lamAlefOf[int(k)] = (iso, fin)

type Joining = enum jNone, jRight, jDual, jTransparent

proc joining(cp: int): Joining =
  ## How `cp` joins (Unicode's ArabicShaping.txt): the zero width joiner and
  ## tatweel join both sides, the zero width non-joiner and the isolates
  ## break the join, marks and the other invisible controls (direction
  ## marks, embeddings, the word joiner) let it through.
  if isMark(cp): return jTransparent
  case cp
  of 0x0640, 0x200D: return jDual
  of 0x200C, 0x2066..0x2069, 0x202F, 0x180E: return jNone
  of 0xAD, 0x061C, 0x200B, 0x200E, 0x200F, 0x202A..0x202E, 0x2060..0x2064,
     0x206A..0x206F, 0xFEFF: return jTransparent
  else: discard
  let v = formsOf.getOrDefault(cp, [0'u16, 0, 0, 0])
  if v[2] != 0 or v[3] != 0: jDual
  elif v[1] != 0: jRight
  else: jNone

proc joinsAt*(s: string; i: int): bool =
  ## Whether the letters on either side of byte `i` of `s` are joined (one
  ## Arabic word): a piece of the text cut there and drawn on its own keeps
  ## its letters' joined forms with a zero width joiner (U+200D) at the cut.
  if i <= 0 or i >= s.len: return false
  initArabic()
  var k = i
  var before = jNone
  while k > 0:
    var p = k - 1
    while p > 0 and (ord(s[p]) and 0xC0) == 0x80: dec p
    k = p
    let jt = joining(int(s.runeAt(p)))
    if jt != jTransparent:
      before = jt
      break
  if before != jDual: return false
  var q = i
  while q < s.len:
    let r = s.runeAt(q)
    let jt = joining(int(r))
    if jt != jTransparent: return jt in {jRight, jDual}
    q += r.size
  false

proc arabicSource*(bold: bool; italic = false): FaceId =
  ## The face Arabic letters come from when the text's face has none:
  ## FreeSans, its Arabic RetroSans's, in the text's style (FreeSerif before 0.95).
  styled(fSans, bold, italic)

proc shapeArabic(cps: var seq[int]) =
  ## Replaces the Arabic letters of `cps` (logical order) by their joined
  ## presentation forms; a letter swallowed by a ligature becomes -1.
  initArabic()
  let n = cps.len
  var jt = newSeq[Joining](n)
  for i in 0 ..< n: jt[i] = joining(cps[i])
  var outp = cps
  for i in 0 ..< n:
    if jt[i] notin {jRight, jDual} or cps[i] < 0: continue
    var p = i - 1
    while p >= 0 and (jt[p] == jTransparent or cps[p] < 0): dec p
    var q = i + 1
    while q < n and jt[q] == jTransparent: inc q
    if q >= n: q = -1
    let joinsPrev = p >= 0 and jt[p] == jDual
    var joinsNext = q >= 0 and jt[i] == jDual and jt[q] in {jRight, jDual}
    if cps[i] == 0x0644 and q >= 0 and lamAlefOf.hasKey(cps[q]):
      let (iso, fin) = lamAlefOf[cps[q]]
      outp[i] = int(if joinsPrev: fin else: iso)
      outp[q] = -1
      cps[q] = -1
      jt[q] = jNone
      continue
    # (tatweel and the zero width joiner join, but have no forms of their own)
    let v = formsOf.getOrDefault(cps[i], [0'u16, 0, 0, 0])
    let slot = if joinsPrev and joinsNext: 3
               elif joinsPrev: 1
               elif joinsNext: 2
               else: 0
    var f = int(v[slot])
    if f == 0 and slot == 3: f = int(v[1])      # no medial: use final
    if f == 0 and slot == 2: f = int(v[0])
    if f == 0: f = int(v[0])
    if f != 0 and face(arabicSource(false)).hasGlyph(f):
      outp[i] = f
  cps = outp

# ---- bidi -----------------------------------------------------------------------------------

proc firstStrong(t: openArray[BidiClass]; a: int): int =
  ## P2, P3 for the isolate starting at `a`: the direction of its first
  ## strong character up to its matching PDI (0 left to right, 1 right to
  ## left, -1 none), isolates inside it left out.
  var depth = 0
  for i in a ..< t.len:
    case t[i]
    of bL: (if depth == 0: return 0)
    of bR, bAL: (if depth == 0: return 1)
    of bLRI, bRLI, bFSI: inc depth
    of bPDI:
      if depth == 0: return -1
      dec depth
    of bB: return -1
    else: discard
  -1

proc strongOf(c: BidiClass): BidiClass {.inline.} =
  ## (the direction a resolved class counts as for N0 .. N2: numbers as R)
  case c
  of bL: bL
  of bR, bAL, bEN, bAN: bR
  else: bON

proc resolveSequence(t: var seq[BidiClass]; lv: var seq[int8]; sq: openArray[int];
                     cps: openArray[int]; xt: openArray[BidiClass]; sos, eos: BidiClass) =
  ## W1 .. I2 for one isolating run sequence (the characters `sq`, at one
  ## level): numbers, separators, brackets and neutrals resolved, then the
  ## levels raised. `xt`: the classes before W1 (N0's marks).
  let m = sq.len
  let level = lv[sq[0]]
  let e = if (level and 1) == 1: bR else: bL
  # W1: marks take the class before them (after an isolate's control: neutral)
  var prev = sos
  for k in 0 ..< m:
    let i = sq[k]
    if t[i] == bNSM: t[i] = prev
    else: prev = if t[i] in {bLRI, bRLI, bFSI, bPDI}: bON else: t[i]
  # W2, W3: numbers after Arabic letters are Arabic numbers; AL is R
  var strong = sos
  for i in sq:
    case t[i]
    of bL, bR: strong = t[i]
    of bAL:
      strong = bAL
      t[i] = bR
    of bEN:
      if strong == bAL: t[i] = bAN
    else: discard
  # W4: one separator between two numbers of the same kind joins them
  for k in 1 ..< m - 1:
    let (a, i, b) = (t[sq[k-1]], t[sq[k]], t[sq[k+1]])
    if i == bES and a == bEN and b == bEN: t[sq[k]] = bEN
    elif i == bCS and a == b and a in {bEN, bAN}: t[sq[k]] = a
  # W5: terminators next to European numbers ("50%", "$3")
  var k = 0
  while k < m:
    if t[sq[k]] == bET:
      var j = k
      while j < m and t[sq[j]] == bET: inc j
      if (k > 0 and t[sq[k-1]] == bEN) or (j < m and t[sq[j]] == bEN):
        for x in k ..< j: t[sq[x]] = bEN
      k = j
    else: inc k
  # W6, W7: the other separators are neutral; European numbers after
  # Latin text are Latin
  strong = sos
  for i in sq:
    case t[i]
    of bES, bET, bCS: t[i] = bON
    of bL, bR: strong = t[i]
    of bEN:
      if strong == bL: t[i] = bL
    else: discard
  # N0: a pair of brackets takes the direction of what it encloses (or,
  # enclosing only the other direction, of what comes before it)
  var pairs: seq[(int, int)]
  var stack: seq[(int, int)]                # (where, the closing bracket wanted)
  for k in 0 ..< m:
    let i = sq[k]
    if t[i] != bON or cps[i] < 0: continue
    var c = cps[i]
    if isOpenBracket(c):
      if stack.len == 63: break
      stack.add (k, mirror(c))
    else:
      if c == 0x232A: c = 0x3009            # (canonically the same bracket)
      var s = stack.high
      while s >= 0 and stack[s][1] != c and
            not (stack[s][1] == 0x232A and c == 0x3009): dec s
      if s >= 0:
        pairs.add (stack[s][0], k)
        stack.setLen(s)
  if pairs.len > 1: pairs.sort(proc (x, y: (int, int)): int = cmp(x[0], y[0]))
  for (a, b) in pairs:
    var inside = bON
    for x in a + 1 ..< b:
      let d = strongOf(t[sq[x]])
      if d == e:
        inside = e
        break
      if d != bON: inside = d
    if inside == bON: continue
    var d = e
    if inside != e:
      d = sos
      for x in countdown(a - 1, 0):
        let c = strongOf(t[sq[x]])
        if c != bON:
          d = c
          break
    for p in [a, b]:
      t[sq[p]] = d
      var x = p + 1
      while x < m and xt[sq[x]] == bNSM:
        t[sq[x]] = d
        inc x
  # N1, N2: neutrals between two of the same direction take it, the
  # others the embedding's
  k = 0
  while k < m:
    if t[sq[k]] in {bB, bS, bWS, bON, bLRI, bRLI, bFSI, bPDI}:
      var j = k
      while j < m and t[sq[j]] in {bB, bS, bWS, bON, bLRI, bRLI, bFSI, bPDI}: inc j
      let before = if k == 0: sos else: strongOf(t[sq[k-1]])
      let after = if j >= m: eos else: strongOf(t[sq[j]])
      let d = if before == after: before else: e
      for x in k ..< j: t[sq[x]] = d
      k = j
    else: inc k
  # I1, I2
  for i in sq:
    if e == bL:
      if t[i] == bR: lv[i] = level + 1
      elif t[i] in {bEN, bAN}: lv[i] = level + 2
    elif t[i] in {bL, bEN, bAN}: lv[i] = level + 1

proc bidiLevels(cps: seq[int]; rtlPara: bool): seq[int8] =
  ## Embedding levels of one paragraph (or line), by the Unicode
  ## bidirectional algorithm (UAX #9): explicit embeddings, overrides and
  ## isolates, numbers, brackets, neutrals, the white space at the end. A
  ## character the algorithm leaves out (a joiner, an embedding's control)
  ## takes the level before it. `-1` in `cps` (a letter joined into the
  ## one before) is a mark.
  let n = cps.len
  var t = newSeq[BidiClass](n)
  var explicit = false
  for i in 0 ..< n:
    t[i] = if cps[i] < 0: bNSM else: bidiClass(cps[i])
    if t[i] >= bLRE: explicit = true
  let orig = t
  let para = int8(ord(rtlPara))
  var leftOut = explicit                    # (joiners, controls to place)
  result = newSeq[int8](n)
  template dirOf(l: int8): BidiClass = (if (l and 1) == 1: bR else: bL)
  if not explicit:
    # (no embeddings nor isolates, as nearly all text: one sequence at the
    # paragraph's level)
    var sq = newSeqOfCap[int](n)
    for i in 0 ..< n:
      result[i] = para
      if t[i] != bBN: sq.add i
    if sq.len > 0: resolveSequence(t, result, sq, cps, orig, dirOf(para), dirOf(para))
    leftOut = sq.len < n
  else:
    # BD9: the matching PDI of each isolate initiator (and back)
    var match = newSeq[int](n)
    var open: seq[int]
    for i in 0 ..< n:
      match[i] = -1
      case t[i]
      of bLRI, bRLI, bFSI: open.add i
      of bPDI:
        if open.len > 0:
          let j = open.pop
          match[j] = i
          match[i] = j
      of bB: open.setLen(0)
      else: discard
    # X1 .. X8: the levels of the embeddings, overrides and isolates
    var stack = @[(level: para, over: bON, isolate: false)]
    var overIso, overEmb, validIso = 0
    for i in 0 ..< n:
      let c = t[i]
      let top = stack[^1]
      result[i] = top.level
      case c
      of bRLE, bLRE, bRLO, bLRO, bRLI, bLRI, bFSI:
        let iso = c in isolateBidi
        if iso and top.over != bON: t[i] = top.over
        let rtl = c in {bRLE, bRLO, bRLI} or (c == bFSI and firstStrong(t, i + 1) == 1)
        let nl = if rtl: (top.level + 1) or 1 else: (top.level + 2) and not 1'i8
        if nl <= MaxDepth and overIso == 0 and overEmb == 0:
          if iso: inc validIso
          stack.add (level: nl, over: (if c == bRLO: bR elif c == bLRO: bL else: bON), isolate: iso)
        elif iso: inc overIso
        elif overIso == 0: inc overEmb
      of bPDI:
        if overIso > 0: dec overIso
        elif validIso > 0:
          overEmb = 0
          while not stack[^1].isolate: stack.setLen(stack.len - 1)
          stack.setLen(stack.len - 1)
          dec validIso
        result[i] = stack[^1].level
        if stack[^1].over != bON: t[i] = stack[^1].over
      of bPDF:
        if overIso > 0: discard
        elif overEmb > 0: dec overEmb
        elif not top.isolate and stack.len >= 2: stack.setLen(stack.len - 1)
      of bB:
        result[i] = para
        stack.setLen(1)
        overIso = 0
        overEmb = 0
        validIso = 0
      of bBN: discard
      else:
        if top.over != bON: t[i] = top.over
    let xt = t
    # X9, X10: level runs (the left-out characters skipped), chained across
    # isolates into isolating run sequences
    var kept = newSeqOfCap[int](n)
    for i in 0 ..< n:
      if orig[i] notin removedBidi: kept.add i
    var sqs: seq[seq[int]]
    var waiting: Table[int, int]            # a matching PDI -> its sequence
    var r = 0
    while r < kept.len:
      var q = r + 1
      while q < kept.len and result[kept[q]] == result[kept[r]]: inc q
      let first = kept[r]
      var s = -1
      if orig[first] == bPDI and match[first] >= 0: s = waiting.getOrDefault(first, -1)
      if s < 0:
        s = sqs.len
        sqs.add @[]
      for x in r ..< q: sqs[s].add kept[x]
      let last = kept[q - 1]
      if orig[last] in isolateBidi and match[last] >= 0: waiting[match[last]] = s
      r = q
    # the level before and after each sequence (sos, eos)
    var at = newSeq[int](n)                 # character -> where in `kept`
    for x, i in kept: at[i] = x
    let xl = result
    for sq in sqs:
      let level = xl[sq[0]]
      let ia = at[sq[0]]
      let before = if ia > 0: xl[kept[ia - 1]] else: para
      let ib = at[sq[^1]]
      let after = if ib + 1 < kept.len and orig[sq[^1]] notin isolateBidi: xl[kept[ib + 1]]
                  else: para
      resolveSequence(t, result, sq, cps, xt, dirOf(max(level, before)), dirOf(max(level, after)))
  if leftOut:
    # (a left-out character -- a joiner, an embedding's control: the level
    # before it, so it stays with its word)
    for i in 0 ..< n:
      if orig[i] in removedBidi: result[i] = if i > 0: result[i - 1] else: para
  # L1: separators, and the white space before them and at the end of the
  # line, at the paragraph's level
  var trailing = true
  for i in countdown(n - 1, 0):
    case orig[i]
    of bS, bB:
      result[i] = para
      trailing = true
    of bWS, bBN, bLRE .. bPDI:
      if trailing: result[i] = para
    else: trailing = false

proc visualOrder(levels: seq[int8]): seq[int] =
  ## L2: reverse every run at each level from the highest down to 1.
  let n = levels.len
  result = newSeq[int](n)
  for i in 0 ..< n: result[i] = i
  var hi = 0'i8
  for l in levels: hi = max(hi, l)
  var lvl = hi
  while lvl >= 1:
    var i = 0
    while i < n:
      if levels[result[i]] >= lvl:
        var j = i
        while j < n and levels[result[j]] >= lvl: inc j
        var a = i
        var b = j - 1
        while a < b:
          swap(result[a], result[b])
          inc a
          dec b
        i = j
      else: inc i
    dec lvl

# ---- for laying out styled text -----------------------------------------------------------------

proc bidiInfo*(s: string; rtl = -1): tuple[cps: seq[int]; levels: seq[int8]; rtlPara: bool] =
  ## The characters of `s` (one paragraph, by rune) ready to lay out with
  ## styles: Arabic letters in their joined forms (-1 for a character
  ## joined into another, or invisible), and each one's bidirectional level
  ## (odd: right to left; empty when all is left to right). Show a line's
  ## characters in `visualOrderOf(levels[line])`, mirrored (`mirrored`)
  ## where the level is odd.
  for r in s.runes: result.cps.add int(r)
  let sc = scanText(result.cps)
  if sc.arabic: shapeArabic(result.cps)
  result.rtlPara = if rtl >= 0: rtl == 1 else: textIsRtl(s)
  if sc.bidi or result.rtlPara:
    result.levels = bidiLevels(result.cps, result.rtlPara)
  for c in result.cps.mitems:
    if c >= 0 and isInvisible(c): c = -1

proc visualOrderOf*(levels: openArray[int8]): seq[int] =
  ## The order to show characters with these bidi levels in (their indexes).
  if levels.len == 0: return
  visualOrder(@levels)

proc mirrored*(cp: int): int = mirror(cp)
  ## The mirror image of a bracket (shown in a right-to-left run).

# ---- the characters in the order they are shown ------------------------------------------------

proc visualCodepoints*(s: string): seq[tuple[cp: int; rtl: bool]] =
  ## The characters of `s` (one line) in the order they are shown, Arabic
  ## letters in their joined forms, brackets mirrored in right-to-left runs,
  ## invisible controls left out -- for drawing with a font of one's own (a
  ## bitmap font, a system's text call that does no shaping). `rtl`:
  ## the character is in a right-to-left run (its marks come before it).
  let kept = visualCache.lookup(s)
  if kept != nil: return kept[]
  var cps: seq[int]
  for r in s.runes: cps.add int(r)
  let sc = scanText(cps)
  if sc.arabic: shapeArabic(cps)
  let rtlPara = textIsRtl(s) or (rtlInterface and sc.rtl)
  var levels: seq[int8]
  var order: seq[int]
  if sc.bidi or rtlPara:
    levels = bidiLevels(cps, rtlPara)
    order = visualOrder(levels)
  else:
    order = newSeq[int](cps.len)
    for i in 0 ..< cps.len: order[i] = i
  for li in order:
    var cp = cps[li]
    if cp < 0 or isInvisible(cp): continue
    let odd = levels.len > 0 and (levels[li] and 1) == 1
    if odd: cp = mirror(cp)
    result.add (cp, odd)
  discard visualCache.put(s, result)

# ---- runs ---------------------------------------------------------------------------------

var sysAskAt: array[FaceId, int]   # (where in a face's chain the system is asked: -1 never)

proc chainOf(base: FaceId): lent seq[FaceId] =
  ## The faces a character is looked for in, text in face `base`: the face,
  ## its upright, the family's regular (symbols are only there), then as
  ## `setFontFallback` says -- FreeSans and FreeSerif in the same style, their
  ## regulars, FreeMono, those carried (`ffBuiltin`); the system's fonts opened
  ## for letters before, then the system asked (`ffSystem`) --, the icons.
  if chains[base].len == 0:
    var c: seq[FaceId]
    template add(f: FaceId) =
      if f notin c: c.add f
    let b = isBold(base)
    let i = isItalic(base)
    add base
    add styled(base, b, false)
    add regularOf(base)
    sysAskAt[base] = -1
    for ff in fallbackOrder:
      case ff
      of ffBuiltin:
        # (a font from a file or the system's: the letters it has not drawn -- Arabic in Roboto --
        # from FreeSans, its Arabic RetroSans's, then FreeSerif; 0.99.40: those the program carries)
        for fam in [fSans, fSerif]:
          if carried(fam):
            add styled(fam, b, i)
            add styled(fam, b, false)
        for f in [fSans, fSerif, fMono]:
          if carried(f): add f
      of ffSystem:
        for k in 0 .. 7:
          if sysFile[k].len > 0:
            let r = FaceId(ord(fSys1) + 4 * k)
            add styled(r, b, i)
            add styled(r, b, false)
        sysAskAt[base] = c.len
    add fIcons
    chains[base] = c
  chains[base]

proc isArabic(cp: int): bool {.inline.} =
  cp in 0x0600 .. 0x06FF or cp in 0x0750 .. 0x077F or cp in 0x08A0 .. 0x08FF or
    cp in 0xFB50 .. 0xFDFF or cp in 0xFE70 .. 0xFEFF

proc hasArabicForms(id: FaceId): bool =
  ## Face `id` has the Arabic letters and their joined forms (the ones the
  ## kit draws joined text with).
  if joinsArabic[id] < 0:
    let f = face(id)
    joinsArabic[id] = int8(ord(f.hasGlyph(0x0628) and f.hasGlyph(0xFE91) and f.hasGlyph(0xFEDF)))
  joinsArabic[id] == 1

proc glyphIn(id: FaceId; cp: int): int {.inline.} =
  ## Character `cp` in face `id` (0: none): a font that has the joined
  ## forms of Arabic letters but not the isolated ones -- the letter itself
  ## is its isolated form -- gives its letter.
  result = face(id).glyphOf(cp)
  if result == 0 and cp in 0xFE70 .. 0xFEFF:
    initArabic()
    let letter = isolatedOf.getOrDefault(cp, 0)
    if letter != 0: result = face(id).glyphOf(letter)

proc readSystemFont(hit: SystemFontHit; cp: int): (FontBytes, Face) =
  ## (the file of the system's font `hit` mapped and its face read, when it has letter `cp`: nil
  ## else -- nothing of the typesetter's own touched, so a thread of its own may do it)
  let data = try: fontFileBytes(hit.regular) except CatchableError: nil
  if data == nil or data.size == 0: return (nil, nil)
  let f = try: parseFace(data, hit.index) except CatchableError: nil
  if f == nil or f.unitsPerEm <= 0 or f.glyphOf(cp) == 0: return (nil, nil)
  (data, f)

proc installSystemFont(hit: SystemFontHit; data: FontBytes; f: Face): int

proc openSystemFont(hit: SystemFontHit; cp: int): int =
  ## (the family of the system's font `hit`, opened for letter `cp` -- its file mapped, not
  ## copied --: 0 .. 7, in a free place or the least lately drawn from's; -1 when it cannot be
  ## read or has not the letter, or is open already and has not it)
  let key = hit.regular & "#" & $hit.index
  for k in 0 .. 7:
    if sysFile[k] == key: return -1
  let (data, f) = readSystemFont(hit, cp)
  if f == nil: return -1
  installSystemFont(hit, data, f)

proc installSystemFont(hit: SystemFontHit; data: FontBytes; f: Face): int =
  ## (a face read -- here or on the lookup's thread -- put in a place of the eight)
  let key = hit.regular & "#" & $hit.index
  for k in 0 .. 7:
    if sysFile[k] == key: return -1
  var k = -1
  for j in 0 .. 7:
    if sysFile[j].len == 0:
      k = j
      break
  let evicted = k < 0
  if evicted:
    # (eight open: the one drawn from least lately gives its place, what was known of it let go of
    # -- shortcut: a text laid out before keeps its widths until laid out again; eight families
    # are seldom all wanted at once)
    k = 0
    for j in 1 .. 7:
      if sysUsed[j] < sysUsed[k]: k = j
    var gone: seq[int32]
    for c, v in sysAsked:
      if v == int8(k + 1): gone.add c
    for c in gone: sysAsked.del c
  let r = FaceId(ord(fSys1) + 4 * k)
  var bold: FontBytes = nil
  if hit.bold.len > 0 and (hit.bold != hit.regular or hit.boldIndex != hit.index):
    bold = if hit.bold == hit.regular: data
           else: (try: fontFileBytes(hit.bold) except CatchableError: nil)
  let ids = [r, FaceId(ord(r) + 1), FaceId(ord(r) + 2), FaceId(ord(r) + 3)]
  given[ids[0]] = data
  givenIndex[ids[0]] = hit.index
  given[ids[1]] = bold
  givenIndex[ids[1]] = hit.boldIndex
  given[ids[2]] = nil
  given[ids[3]] = nil
  for id in ids: userVar[id] = @[]
  if hit.variable and bold == nil:
    # (one file of every weight: its regular and bold at 400 and 700 on its weight axis)
    for a in f.axes:
      if a.tag == "wght":
        userVar[ids[0]] = @[("wght", 400.0)]
        userVar[ids[1]] = @[("wght", 700.0)]
  forgetFaces(ids)
  checked[r] = f
  sysFile[k] = key
  if evicted and facesChanged != nil: facesChanged()
  k

var sysMisses = 0                  # (0.99.53: how many letters were said to be in none of the system's fonts)

proc noSystemFont(cp: int) =
  ## (the system has no font with letter `cp`: not asked again, nor for its block after two)
  inc sysMisses
  sysAsked[int32(cp)] = 0
  let blk = int32(cp shr 7)
  if sysBlocks.getOrDefault(blk) >= 0: sysBlocks[blk] = sysBlocks.getOrDefault(blk) + 1

proc openWith(hit: SystemFontHit; cp: int): int =
  ## (0.99.53: the family of `hit` open already -- since the letter was asked for --, when it has letter `cp`; else
  ## -1: the letter was "in no font" for as long as the app ran)
  let key = hit.regular & "#" & $hit.index
  for k in 0 .. 7:
    if sysFile[k] == key and glyphIn(FaceId(ord(fSys1) + 4 * k), cp) != 0: return k
  -1

proc systemLetterMisses*(): int = sysMisses
  ## (0.99.53) How many letters the system was asked for and had no font with, so far.

proc askSystemAgain*(): bool =
  ## (0.99.53, Qaws') The letters no font was found for are asked for once more, the texts with them laid out again:
  ## the window's size or the screen's fineness changed as they were asked for. False: there are none.
  var gone: seq[int32]
  for c, v in sysAsked:
    if v == 0: gone.add c
  if gone.len == 0: return false
  for c in gone:
    sysAsked.del c
    if sysBlocks.getOrDefault(c shr 7) > 0: sysBlocks.del(c shr 7)
  for id in FaceId:
    runCache[id].clear()
    rtlCache[id].clear()
    for c in picCache.mitems: c[id].clear()
  if facesChanged != nil: facesChanged()
  true

when compileOption("threads"):
  # (0.99.44, Ramsa TV's 3: the system's font for a letter found, mapped and read on a thread of
  # its own -- 21.5 ms of a first frame, Noto Sans Symbols' --; the letter drawn the frame after,
  # `systemLookTake` putting the face in its place between frames)
  type SysLook = object
    hit: SystemFontHit
    data: FontBytes
    face: Face
  # (never freed: what is found as the program ends is not put where Nim has destroyed the program's globals, 0.99.61)
  let sysLook = cast[ptr SysLook](allocShared0(sizeof(SysLook)))
  template sysLookHit: untyped = sysLook.hit
  template sysLookData: untyped = sysLook.data
  template sysLookFace: untyped = sysLook.face
  var
    sysLookThread: Thread[void]
    sysLookCp = 0                       # (the letter looked for now: 0 none)
    sysLookUs = 0
    sysLookDone: Atomic[bool]
    sysSkipped = false                  # (letters asked for while one was looked for: asked again)
  proc sysLookWork() {.thread.} =
    {.cast(gcsafe).}:
      let t0 = getMonoTime()
      let hit = systemFontFor(sysLookCp)
      var data: FontBytes = nil
      var f: Face = nil
      if hit.regular.len > 0: (data, f) = readSystemFont(hit, sysLookCp)
      sysLookHit = hit
      sysLookData = move data
      sysLookFace = move f
      sysLookUs = int((getMonoTime() - t0).inMicroseconds)
      handOver()                         # (0.99.52, Qaws': the face was on this thread's list of possible cycles)
      sysLookDone.store(true)

var systemFontsAsync* = compileOption("threads")
  ## (0.99.44) The system's font for a letter no other font has found and read on a thread of its
  ## own, the letter drawn the frame after (Ramsa TV's 3: 21.5 ms of a first frame); false: in the
  ## frame, the letter drawn at once (a picture that must have it the first time -- a test's).

proc systemLookBusy*(): bool =
  ## (0.99.44) A system's font is being looked for, for a letter: frames go on until it comes.
  when compileOption("threads"): sysLookCp != 0
  else: false

proc systemLookTake*(): bool =
  ## (0.99.44, between frames) The face looked for put in its place, the texts laid out with the
  ## letter missing laid out again: true when the window should be drawn again.
  when compileOption("threads"):
    if sysLookCp == 0 or not sysLookDone.load: return false
    joinThread(sysLookThread)
    let cp = sysLookCp
    sysLookCp = 0
    let hit = sysLookHit
    let f = move sysLookFace
    let data = move sysLookData
    let blk = int32(cp shr 7)
    var k = if f != nil: installSystemFont(hit, data, f) else: -1
    if k < 0: k = openWith(hit, cp)
    if k < 0: noSystemFont(cp)
    else:
      sysBlocks[blk] = -1
      let r = FaceId(ord(fSys1) + 4 * k)
      facesMadeUs += sysLookUs
      if facesMadeNow.len < 16: facesMadeNow.add (r, sysLookUs)
      sysAsked[int32(cp)] = int8(k + 1)
      inc sysLetters
      inc sysTick
      sysUsed[k] = sysTick
    # (the texts laid out while it was looked for -- its letter, others asked meanwhile, missing --
    # laid out again)
    if k >= 0 or sysSkipped:
      sysSkipped = false
      for id in FaceId:
        runCache[id].clear()
        rtlCache[id].clear()
        for c in picCache.mitems: c[id].clear()
      if facesChanged != nil: facesChanged()
    true
  else: false

proc askSystem(base: FaceId; cp: int): (FaceId, int) =
  ## (letter `cp`, which no face of `base`'s chain has, from the system's font that has it --
  ## asked once a letter; the time it took counted as a face's first use)
  if systemFontFor == nil or cp < 32: return (base, 0)
  if sysAsked.getOrDefault(int32(cp), -1) >= 0: return (base, 0)   # (asked: none, or open)
  let blk = int32(cp shr 7)
  if sysBlocks.getOrDefault(blk) >= 2: return (base, 0)
  when compileOption("threads"):
    if systemFontsAsync:
      # (0.99.44: looked for on a thread; this frame the letter as missing, the frame after drawn)
      if sysLookCp != 0:
        if cp != sysLookCp: sysSkipped = true
        return (base, 0)
      sysLookCp = cp
      sysLookDone.store(false)
      if startThread(sysLookThread, sysLookWork, wait = false): return (base, 0)
      sysLookCp = 0                          # (0.99.59: no thread: looked for here)
  let t0 = getMonoTime()
  let hit = systemFontFor(cp)
  var k = if hit.regular.len > 0: openSystemFont(hit, cp) else: -1
  if k < 0: k = openWith(hit, cp)
  if k < 0:
    noSystemFont(cp)
    return (base, 0)
  sysBlocks[blk] = -1
  let us = int((getMonoTime() - t0).inMicroseconds)
  let r = FaceId(ord(fSys1) + 4 * k)
  facesMadeUs += us
  if facesMadeNow.len < 16: facesMadeNow.add (r, us)
  sysAsked[int32(cp)] = int8(k + 1)
  inc sysLetters
  inc sysTick
  sysUsed[k] = sysTick
  let id = styled(r, isBold(base), isItalic(base))
  (id, glyphIn(id, cp))

proc setFontFallback*(order: openArray[FontFallback]) =
  ## (0.99.40) Where a letter the text's font has not drawn is looked for, in this order -- after
  ## the font's own styles, before the icons: `ffBuiltin` (FreeFont, what the program carries of
  ## it) and `ffSystem` (the system's fonts, its own and then the one that has the letter). The
  ## default, `[ffBuiltin, ffSystem]`: FreeSans first, as before, and what FreeFont has not --
  ## Chinese, Japanese, Korean, the scripts of India -- from the system. An app that carries
  ## only its own font (`-d:retroFonts=none`): `[ffSystem]`; `[ffSystem, ffBuiltin]` takes the
  ## system's Cyrillic before FreeSans's. Empty: the font's own letters only.
  fallbackOrder = @order
  for id in FaceId:
    chains[id] = @[]
    runCache[id].clear()
    rtlCache[id].clear()
    for c in picCache.mitems: c[id].clear()
  if facesChanged != nil: facesChanged()

proc fontFallback*(): seq[FontFallback] = fallbackOrder
  ## (0.99.40) See `setFontFallback`.

proc systemFontsUsed*(): seq[string] =
  ## (0.99.40) The files of the system's fonts letters are drawn from now (a collection's face
  ## after "#": "/system/fonts/NotoSansCJK-Regular.ttc#2"), the oldest open first.
  for k in 0 .. 7:
    if sysFile[k].len > 0: result.add sysFile[k]

proc systemGlyph*(cp: int; bold = false; italic = false): (FaceId, int) =
  ## (0.99.40) Letter `cp` from the system's fonts, when the fallback has them (`ffSystem`): those
  ## opened for letters before, then the system asked. Its glyph 0: none has it. On the screen's
  ## thread.
  if ffSystem notin fallbackOrder: return (fSans, 0)
  for k in 0 .. 7:
    if sysFile[k].len > 0:
      let id = styled(FaceId(ord(fSys1) + 4 * k), bold, italic)
      let g = glyphIn(id, cp)
      if g != 0: return (id, g)
  askSystem(styled(fSans, bold, italic), cp)

proc systemLettersDrawn*(): int = sysLetters
  ## (0.99.40) The letters drawn from the system's fonts so far, each counted once (`ffSystem`).

proc isSystemFallback*(id: FaceId): bool {.inline.} = id in SysFaces
  ## (0.99.40) Face `id` is one of the system's fonts a letter was found in (`ffSystem`).

proc pick(base: FaceId; cp: int): (FaceId, int) =
  if (cp in 0xE000 .. 0xF8FF or cp in 0xF0000 .. 0xFFFFD) and base != fIcons:
    # (the private use area is the icons': a font's own glyphs there do
    # not stand in for them)
    let g = face(fIcons).glyphOf(cp)
    if g != 0: return (fIcons, g)
  if isArabic(cp) and not isMark(cp) and cp != 0x0640 and cp notin 0x0660 .. 0x066D and
     cp notin [0x060C, 0x061B, 0x061F]:
    # Arabic letters: from the text's own face when it joins them, else
    # from the Arabic face -- FreeSans, bold or not; FreeSerif's upright in
    # serif text -- never from another style of the family (FreeMono's
    # Arabic is its regular's only), and all of a word from one font
    let serif = base in fSerif .. fSerifBoldItalic
    for id in [base, (if serif: base else: arabicSource(isBold(base), isItalic(base))),
               (if serif: styled(fSerif, isBold(base), false) else: arabicSource(isBold(base))),
               (if serif: fSerif else: arabicSource(false))]:
      if hasArabicForms(id):
        let g = glyphIn(id, cp)
        if g != 0: return (id, g)
  var k = 0
  for id in chainOf(base):
    if k == sysAskAt[base]:
      # (0.99.40: no face of the chain had it, those of the system's opened before neither)
      let r = askSystem(base, cp)
      if r[1] != 0: return r
    let g = glyphIn(id, cp)
    if g != 0:
      if id in SysFaces:
        let slot = sysSlot(id)
        inc sysTick
        sysUsed[slot] = sysTick
        if not sysAsked.hasKey(int32(cp)):
          sysAsked[int32(cp)] = int8(slot + 1)
          inc sysLetters
      return (id, g)
    when defined(wasm):
      # (0.99.49: this face's file is on its way: whether it has the letter is known then, and the next
      # one is asked for only if not -- a letter one font lacks brought all twelve)
      if id in pageStood: return (base, 0)
    inc k
  (base, 0)

proc plainBytes(p: ptr UncheckedArray[char]; n: int): bool {.inline.} =
  ## (`n` characters all printable ASCII, 32 .. 126: looked at eight at a time, 0.99.53)
  const High = 0x8080808080808080'u64
  var i = 0
  while i + 8 <= n:
    var v: uint64
    copyMem(addr v, addr p[i], 8)
    # (a high bit where a byte is past 127, under 32 -- it borrows --, or 127)
    if ((v or (v - 0x2020202020202020'u64) or (v + 0x0101010101010101'u64)) and High) != 0: return false
    i += 8
  while i < n:
    if ord(p[i]) < 32 or ord(p[i]) > 126: return false
    inc i
  true

proc isAscii(s: string): bool {.inline.} =
  s.len == 0 or plainBytes(cast[ptr UncheckedArray[char]](unsafeAddr s[0]), s.len)

proc em(id: FaceId): float32 {.inline.} = float32(face(id).unitsPerEm)

template parsed(id: FaceId) =
  ## (face `id` parsed, its tables filled: without taking a reference to
  ## it -- `face` hands out one, counted, on every call)
  if faces[id] == nil: discard face(id)

proc asciiWidth(s: string; base: FaceId): float32 =
  parsed(base)
  let kern = addr asciiKern[base]
  var prev = -1
  for c in s:
    let k = ord(c) - 32
    result += asciiAdv[base][ord(c)]
    if prev >= 0: result += kern[][prev * 96 + k]
    prev = k

proc asciiCarry*(em: var float32; prev: var int; s: openArray[char]; base = fSans) =
  ## The width in ems of plain ASCII text carried on by `s`: `em` and `prev` (its last
  ## letter's code - 32; -1, and `em` 0, before any) as `widthEm` left them for the text so
  ## far, then for it with `s` after it -- the very sum `widthEm` makes of the two together, so
  ## a line grown a word at a time is never measured again from its start (`LineMeter`).
  parsed(base)
  let kern = addr asciiKern[base]
  for c in s:
    let k = ord(c) - 32
    em += asciiAdv[base][ord(c)]
    if prev >= 0: em += kern[][prev * 96 + k]
    prev = k

proc thaiAbove(cp: int): bool {.inline.} =
  cp == 0x0E31 or cp in 0x0E34 .. 0x0E37 or cp in 0x0E47 .. 0x0E4E

proc thaiTone(cp: int): bool {.inline.} = cp in 0x0E48 .. 0x0E4C

proc thaiPlace*(letter: int; lf: Face; lg: int; mark: int; mf: Face; mg: int;
                above = 0'f32; beforeAm = false): tuple[left, y: float32] =
  ## Where Thai mark `mark` (a vowel or tone mark, above or below) goes on
  ## its letter `letter` (glyph `lg` of face `lf`, the mark glyph `mg` of
  ## `mf`), as the font's own positioning would put it: the kit's FreeSerif
  ## keeps the Thai letters, not their tables. `left`: the mark's origin
  ## from the letter's, in ems (NaN: where the font draws it, after the
  ## letter); `y`: up, in ems. `above`: the top of the marks already over
  ## the letter (ems, 0: none); `beforeAm`: sara am (ำ) comes next.
  ##
  ## FreeSerif draws a mark after its letter, with no width of its own, and
  ## its tone marks high, for a vowel under them. So: over a tall letter
  ## (ป ฝ ฟ ฬ) the marks go left of its stem; a tone mark sits just over
  ## its letter, or over the vowel above it (กี่), or over the circle of
  ## sara am after it (น้ำ); a vowel under a letter with a tail (ฎ ฏ) goes
  ## under the tail.
  result.left = NaN
  let m = mf.bounds(mg)
  if m.x1 <= m.x0: return
  let me = float32(mf.unitsPerEm)
  let le = float32(lf.unitsPerEm)
  let bb = lf.bounds(lg)
  let gap = 0.04'f32
  let tall = letter in [0x0E1B, 0x0E1D, 0x0E1F, 0x0E2C]
  if thaiAbove(mark):
    if tall:
      # (the mark's right edge a stem's width inside the letter's)
      result.left = (float32(bb.x1) / le - 0.12'f32) - float32(m.x1) / me
    var top = float32(bb.y1) / le
    if tall: top = float32(lf.bounds(lf.glyphOf(0x0E01)).y1) / le     # (the letter's body)
    top = max(top, above)
    if thaiTone(mark) and beforeAm:
      top = max(top, float32(mf.bounds(mf.glyphOf(0x0E4D)).y1) / me)
    let y0 = float32(m.y0) / me
    if thaiTone(mark) or mark == 0x0E4D or top + gap > y0: result.y = top + gap - y0
  elif letter in [0x0E0E, 0x0E0F]:
    let drop = float32(m.y1) / me - (float32(bb.y0) / le - gap)
    if drop > 0: result.y = -drop

proc thaiMark(r: var Run; cps, at: seq[int]; li, b: int) =
  ## (Thai mark `li` of the run on its letter `b`: `thaiPlace`)
  let mg = addr r.glyphs[at[li]]
  let bg = r.glyphs[at[b]]
  var above = 0'f32
  for k in b + 1 ..< li:
    if at[k] >= 0 and thaiAbove(cps[k]):
      let pg = r.glyphs[at[k]]
      above = max(above, float32(face(pg.face).bounds(int(pg.gid)).y1) / em(pg.face) + pg.y)
  let p = thaiPlace(cps[b], face(bg.face), int(bg.gid), cps[li], face(mg.face), int(mg.gid),
                    above, li + 1 < cps.len and cps[li + 1] == 0x0E33)
  if p.left == p.left and bg.x + p.left < mg.x: mg.x = bg.x + p.left
  mg.y = p.y

proc shapesOwnArabic*(id: FaceId): bool =
  ## Face `id` shapes Arabic with its own OpenType tables (`otshape`): it has
  ## the letters (U+0621 .. U+064A in its map) and GSUB's joining forms --
  ## FreeSans (its Arabic RetroSans's, 0.95), a font from a file. Its joined forms come
  ## from GSUB, not from the presentation forms (a font may have none), its marks where GPOS
  ## puts them. FreeSerif and FreeMono keep the kit's own joining.
  if ownArabic[id] < 0:
    var yes = false
    if id != fIcons and id notin fSerif .. fMonoBoldItalic:
      let f = face(id)
      if f.glyphOf(0x0628) != 0 and f.glyphOf(0x0644) != 0 and f.glyphOf(0x0645) != 0:
        let tags = f.featureTags
        yes = "init" in tags or "medi" in tags or "fina" in tags
    ownArabic[id] = int8(ord(yes))
  ownArabic[id] == 1

proc ownShaped(cp: int): bool {.inline.} =
  ## (a character an Arabic run shaped by the face's tables takes in: the letters, the marks,
  ## tatweel, the joiners -- not the digits, not the punctuation, which bidi orders apart)
  (cp in 0x0610 .. 0x065F) or cp in 0x066E .. 0x06D3 or cp in 0x06D5 .. 0x06EF or
    cp in 0x06FA .. 0x06FF or cp in 0x0750 .. 0x077F or cp in 0x08A0 .. 0x08FF or
    cp == 0x0670 or cp in [0x200C, 0x200D]

# ---- emoji in their colors (0.99.50, Naqra's 6) ----
#
# The system paints an emoji in colors; the kit's fonts have an outline of it at best, and its text is
# drawn in one color. In the interface's text an emoji -- a face, a family joined, a flag -- is one
# picture the system painted, laid in the line as a letter is: gfx paints them (`emojiOf`).

var emojiOf*: proc (cluster: string): int {.nimcall.}
  ## The number of the system's picture of the emoji `cluster`, 0 when it has none in color (gfx's; nil:
  ## no picture at all, an emoji is a letter of a font).

const emojiRanges: array[56, (int32, int32)] = [
  # (Unicode's Emoji_Presentation from U+1F000 on: those shown in color with nothing asked. The older
  # signs -- a star, an umbrella, a heart -- are letters unless U+FE0F after them asks)
  (0x1F004'i32, 0x1F004'i32), (0x1F0CF, 0x1F0CF), (0x1F18E, 0x1F18E), (0x1F191, 0x1F19A), (0x1F1E6, 0x1F1FF),
  (0x1F201, 0x1F201), (0x1F21A, 0x1F21A), (0x1F22F, 0x1F22F), (0x1F232, 0x1F236), (0x1F238, 0x1F23A),
  (0x1F250, 0x1F251), (0x1F300, 0x1F320), (0x1F32D, 0x1F335), (0x1F337, 0x1F37C), (0x1F37E, 0x1F393),
  (0x1F3A0, 0x1F3CA), (0x1F3CF, 0x1F3D3), (0x1F3E0, 0x1F3F0), (0x1F3F4, 0x1F3F4), (0x1F3F8, 0x1F43E),
  (0x1F440, 0x1F440), (0x1F442, 0x1F4FC), (0x1F4FF, 0x1F53D), (0x1F54B, 0x1F54E), (0x1F550, 0x1F567),
  (0x1F57A, 0x1F57A), (0x1F595, 0x1F596), (0x1F5A4, 0x1F5A4), (0x1F5FB, 0x1F64F), (0x1F680, 0x1F6C5),
  (0x1F6CC, 0x1F6CC), (0x1F6D0, 0x1F6D2), (0x1F6D5, 0x1F6D8), (0x1F6DC, 0x1F6DF), (0x1F6EB, 0x1F6EC),
  (0x1F6F4, 0x1F6FC), (0x1F7E0, 0x1F7EB), (0x1F7F0, 0x1F7F0), (0x1F90C, 0x1F93A), (0x1F93C, 0x1F945),
  (0x1F947, 0x1F9FF), (0x1FA70, 0x1FA7C), (0x1FA80, 0x1FA8A), (0x1FA8E, 0x1FAC6), (0x1FAC8, 0x1FAC8),
  (0x1FACD, 0x1FADC), (0x1FADF, 0x1FAEA), (0x1FAEF, 0x1FAF8),
  # (joined after another, or with a tone of skin)
  (0x1F321, 0x1F321), (0x1F324, 0x1F32C), (0x1F336, 0x1F336), (0x1F3CB, 0x1F3CE), (0x1F3D4, 0x1F3DF),
  (0x1F3F3, 0x1F3F3), (0x1F574, 0x1F575), (0x1F5E8, 0x1F5E8)]
const emojiShown = 48            # (the first of them: in color by themselves)

proc emojiIn(cp: int; most: int): bool =
  for i in 0 ..< most:
    if cp >= int(emojiRanges[i][0]) and cp <= int(emojiRanges[i][1]): return true

proc emojiEnd*(cps: openArray[int]; i: int): int =
  ## Where the emoji that starts at `cps[i]` ends -- a flag's two halves, a key's cap, a face with its
  ## tone of skin, people joined, all of it one -- `i` when none starts there.
  template at(k: int): int = (if k < cps.len: cps[k] else: 0)
  let cp = cps[i]
  if cp < 0x23 or (cp > 0x39 and cp < 0xA9): return i
  if cp <= 0x39:
    # (a key's cap: a digit, # or *, the sign round it)
    if cp in {0x24 .. 0x29, 0x2B .. 0x2F}: return i
    return if at(i + 1) == 0xFE0F and at(i + 2) == 0x20E3: i + 3 else: i
  if cp in 0x1F1E6 .. 0x1F1FF:
    return if at(i + 1) in 0x1F1E6 .. 0x1F1FF: i + 2 else: i
  let next = at(i + 1)
  if next == 0xFE0E: return i                       # (a letter's look asked for)
  let tone = next in 0x1F3FB .. 0x1F3FF
  if cp >= 0x1F000:
    if not (next == 0xFE0F or emojiIn(cp, (if tone or next == 0x200D: emojiRanges.len else: emojiShown))): return i
  elif not (next == 0xFE0F and (cp >= 0x203C or cp in [0xA9, 0xAE])) and
       not (tone and cp in [0x261D, 0x26F9, 0x270A, 0x270B, 0x270C, 0x270D]): return i
  result = i + 1
  while result < cps.len:
    let c = cps[result]
    if c == 0xFE0F or c == 0x20E3 or c in 0x1F3FB .. 0x1F3FF or c in 0xE0020 .. 0xE007F: inc result
    elif c == 0x200D and at(result + 1) >= 0x2190: inc result, 2
    else: break

const shownSigns = [0x231A'i32, 0x231B, 0x23E9, 0x23EA, 0x23EB, 0x23EC, 0x23F0, 0x23F3, 0x25FD, 0x25FE, 0x2614,
  0x2615, 0x2648, 0x2649, 0x264A, 0x264B, 0x264C, 0x264D, 0x264E, 0x264F, 0x2650, 0x2651, 0x2652, 0x2653, 0x267F,
  0x2693, 0x26A1, 0x26AA, 0x26AB, 0x26BD, 0x26BE, 0x26C4, 0x26C5, 0x26CE, 0x26D4, 0x26EA, 0x26F2, 0x26F3, 0x26F5,
  0x26FA, 0x26FD, 0x2705, 0x270A, 0x270B, 0x2728, 0x274C, 0x274E, 0x2753, 0x2754, 0x2755, 0x2757, 0x2795, 0x2796,
  0x2797, 0x27B0, 0x27BF, 0x2B1B, 0x2B1C, 0x2B50, 0x2B55]
  ## (the older signs Unicode shows in color too: here only where no font has them)

proc shownSign(cp: int): bool =
  cp >= 0x231A and cp <= 0x2B55 and int32(cp) in shownSigns

proc mayHaveEmoji(s: string): bool =
  ## (a character of four bytes, U+FE0F, or a sign between U+2300 and U+2BFF: a look at the bytes)
  for i, c in s:
    if c >= '\xF0': return true
    if i + 2 < s.len and ((c == '\xEF' and s[i + 1] == '\xB8' and s[i + 2] == '\x8F') or
                          (c == '\xE2' and s[i + 1] >= '\x8C' and s[i + 1] <= '\xAD')): return true

var shapeTmp {.threadvar.}: tuple[cps, order, at: seq[int]]
  ## (0.99.22) `build`'s lists, their room kept from line to line: a line scrolled in makes its
  ## run and nothing on the way

proc build(s: string; base: FaceId; rtl: int; pictures = false): Run =
  ## `rtl`: -1 from the text, 0 left to right, 1 right to left. `pictures`: its emoji the system's
  ## pictures (`emojiOf`), where it has them.
  template cps: untyped = shapeTmp.cps
  template order: untyped = shapeTmp.order
  template at: untyped = shapeTmp.at
  cps.setLen(0)
  for r in s.runes: cps.add int(r)
  # (each emoji one sign where its first character is, its number kept beside; the others gone)
  const EmojiSign = 0x1F600
  var emos: seq[tuple[at, ix: int]]
  if pictures:
    var i = 0
    while i < cps.len:
      var e = emojiEnd(cps, i)
      if e == i and shownSign(cps[i]) and (i + 1 >= cps.len or cps[i + 1] != 0xFE0E) and pick(base, cps[i])[1] == 0:
        e = i + 1                # (a star, a cross no font has: the system's picture of it)
      if e == i:
        inc i
        continue
      var c = ""
      for k in i ..< e: c.add Rune(cps[k])
      var ix = emojiOf(c)
      var last = e
      while ix == 0:
        # (people the system has not joined: each as it has them)
        dec last
        while last > i and cps[last] != 0x200D: dec last
        if last <= i: break
        c.setLen(0)
        for k in i ..< last: c.add Rune(cps[k])
        ix = emojiOf(c)
      if ix > 0:
        emos.add (i, ix)
        cps[i] = EmojiSign
        for k in i + 1 ..< last: cps[k] = -1
        i = last
      else: i = e
  let sc = scanText(cps)
  # (a face with its own Arabic shaping: the letters kept for it, else joined here into their
  # presentation forms)
  var own = sc.arabic and shapesOwnArabic(base)
  var arFace = base
  if sc.arabic and not own and not hasArabicForms(arabicSource(false)):
    # (0.99.42: neither the text's face nor FreeSans -- not carried -- joins it: the face its
    # letters come from, the system's, shapes it with its own tables, a word at a time. Its
    # letters came one by one, unjoined)
    let (af, ag) = pick(base, 0x0628)
    if ag != 0 and af != base and shapesOwnArabic(af):
      own = true
      arFace = af
  if sc.arabic and not own: shapeArabic(cps)
  result.rtl = if rtl >= 0: rtl == 1 else: textIsRtl(s) or (rtlInterface and sc.rtl)
  var levels: seq[int8]
  if sc.bidi or result.rtl:
    levels = bidiLevels(cps, result.rtl)
    order = visualOrder(levels)
  else:
    order.setLen(cps.len)
    for i in 0 ..< cps.len: order[i] = i
  # glyphs in visual order
  at.setLen(cps.len)                      # logical index -> glyph index
  for i in 0 ..< at.len: at[i] = -1
  result.glyphs = newSeqOfCap[PGlyph](cps.len)   # (one room, not one each time it fills)
  # (the Arabic runs the face shapes itself: each the letters, marks and joiners in a row of one
  # direction that the face has, shaped whole by its GSUB and GPOS)
  # (0.99.48: and a run of India's letters, Khmer's, Myanmar's, whole from the face that has its
  # first letter: a syllable's signs stand where its font puts them)
  var segOf = newSeq[int](if own or sc.syllabic: cps.len else: 0)
  var segs: seq[tuple[first, last: int; done: bool; face: FaceId; script: string]]
  if own or sc.syllabic:
    let f = face(arFace)
    var li = 0
    while li < cps.len:
      segOf[li] = -1
      if sc.syllabic:
        let script = scriptOf(cps[li])
        if script.syllabic:
          let (af, ag) = pick(base, cps[li])
          if ag != 0:
            let sf = face(af)
            var e = li
            while e + 1 < cps.len and (levels.len == 0 or levels[e + 1] == levels[li]) and
                  (cps[e + 1] in [0x200C, 0x200D] or
                   (sf.glyphOf(cps[e + 1]) != 0 and
                    (cps[e + 1] in 0x0951 .. 0x0954 or cps[e + 1] == 0x25CC or scriptOf(cps[e + 1]) == script))):
              inc e
            for k in li .. e: segOf[k] = segs.len
            segs.add (li, e, false, af, script)
            li = e + 1
            continue
        if not own:
          inc li
          continue
      let cp = cps[li]
      # (a joiner starts one when a letter follows it: a word's piece in another style keeps
      # its joining to what is before it, ZWJ before it)
      let starts = if cp in [0x200C, 0x200D]: li + 1 < cps.len and ownShaped(cps[li + 1]) and
                                               cps[li + 1] notin [0x200C, 0x200D] and
                                               f.glyphOf(cps[li + 1]) != 0
                   else: ownShaped(cp) and f.glyphOf(cp) != 0
      if starts:
        # (one direction: the level of its first letter -- a joiner's own level is not the
        # words' -- the joiners going with it)
        let first = if cp in [0x200C, 0x200D]: li + 1 else: li
        var e = li
        while e + 1 < cps.len and ownShaped(cps[e + 1]) and
              (cps[e + 1] in [0x200C, 0x200D] or
               (f.glyphOf(cps[e + 1]) != 0 and (levels.len == 0 or levels[e + 1] == levels[first]))):
          inc e
        for k in li .. e: segOf[k] = segs.len
        segs.add (li, e, false, arFace, "arab")
        li = e + 1
      else: inc li
  var x = 0'f32
  var prevFace = fIcons
  var prevGid = 0
  for li in order:
    var cp = cps[li]
    if segOf.len > 0 and segOf[li] >= 0:
      let sg = segOf[li]
      if segs[sg].done: continue
      segs[sg].done = true
      let sf = segs[sg].face
      let f = face(sf)
      let units = em(sf)
      var lv = segs[sg].first
      while lv < segs[sg].last and cps[lv] in [0x200C, 0x200D]: inc lv
      let odd = if levels.len > 0: (levels[lv] and 1) == 1 else: result.rtl
      for g in f.shape(cps.toOpenArray(segs[sg].first, segs[sg].last), odd, segs[sg].script):
        let k = segs[sg].first + g.cluster
        if k < at.len and at[k] < 0: at[k] = result.glyphs.len
        if g.gid == 0: result.missing = true
        result.glyphs.add PGlyph(face: sf, gid: uint16(g.gid), x: x + float32(g.xOff) / units,
                                 y: float32(g.yOff) / units)
        x += float32(g.xAdv) / units + (if g.xAdv > 0: boldExtra[sf] else: 0)
      prevGid = 0
      continue
    if cp < 0 or isInvisible(cp): continue
    if cp == EmojiSign and emos.len > 0:
      var ix = 0
      for e in emos:
        if e.at == li: ix = e.ix
      if ix > 0:
        at[li] = result.glyphs.len
        result.glyphs.add PGlyph(face: fEmoji, gid: uint16(ix), x: x)
        x += IconCell
        prevFace = fEmoji
        prevGid = 0
        continue
    if levels.len > 0 and (levels[li] and 1) == 1: cp = mirror(cp)
    if cp == 9:
      # (0.99.37: to the next stop -- every `TabStops` spaces from the line's start --, not a tab's
      # width wherever it falls: columns of a receipt, a list, a log line up)
      let (fid, g) = pick(base, 32)
      result.glyphs.add PGlyph(face: fid, gid: uint16(g), x: x)
      let stop = asciiAdv[fid][32] * TabStops
      if stop > 0: x = (floor(x / stop + 1e-4) + 1) * stop
      prevGid = 0
      continue
    var (fid, g) = pick(base, cp)
    if g == 0:
      result.missing = true
      (fid, g) = (base, 0)
    let f = face(fid)
    var adv = float32(f.advance(g)) / em(fid) + boldExtra[fid]
    var gx = x
    if fid == fIcons:
      gx += (IconCell - adv) / 2
      adv = IconCell
    elif fid == prevFace and prevGid != 0:
      let k = float32(f.kerning(prevGid, g)) / em(fid)
      gx += k
      x += k
    at[li] = result.glyphs.len
    result.glyphs.add PGlyph(face: fid, gid: uint16(g), x: gx)
    x += adv
    if not isMark(cp):
      prevFace = fid
      prevGid = g
  result.width = x
  # marks without a positioning table: centered on their letter, and
  # lifted (or lowered) clear of it
  for li in 0 ..< cps.len:
    if cps[li] < 0 or not isMark(cps[li]) or at[li] < 0: continue
    if segOf.len > 0 and segOf[li] >= 0: continue     # (placed by the face's GPOS)
    var b = li - 1
    while b >= 0 and (cps[b] < 0 or isMark(cps[b])): dec b
    if b < 0 or at[b] < 0 or result.glyphs[at[b]].face == fEmoji: continue
    if cps[li] in 0x0E31 .. 0x0E4E:
      thaiMark(result, cps, at, li, b)
      continue
    let mg = addr result.glyphs[at[li]]
    let bg = result.glyphs[at[b]]
    let mf = face(mg.face)
    let bf = face(bg.face)
    let m = mf.bounds(int(mg.gid))
    let bb = bf.bounds(int(bg.gid))
    if m.x1 <= m.x0: continue
    let units = em(mg.face)
    mg.x = bg.x + (float32(bb.x0 + bb.x1) - float32(m.x0 + m.x1)) / 2 / units
    let gap = 0.06'f32 * units
    # (above or below by where most of it is: a mark drawn near its origin -- for a positioning
    # table to move -- may cross the baseline a little, a damma's foot under it)
    if m.y0 + m.y1 > 0:                   # above
      let lift = float32(bb.y1) + gap - float32(m.y0)
      if lift > 0: mg.y = lift / units
    else:                                 # below
      let drop = float32(m.y1) - (float32(bb.y0) - gap)
      if drop > 0: mg.y = -drop / units

proc setRtlInterface*(on: bool) =
  ## The lines of a right-to-left interface (Arabic, `setUiLanguage`): a line that mixes
  ## right-to-left letters with others reads right to left ("1.0 GB متاحة
  ## من 252 GB" in its order), as the interface does; a line without them
  ## (a file's name) keeps the direction of its first letter. Off: every
  ## line follows its first letter. The text's direction only: the layout mirrored --
  ## captions on the right, rows from the right -- is `setRightToLeft` (`ui.rtl`), which calls
  ## this too.
  if on == rtlInterface: return
  rtlInterface = on
  visualCache.clear()
  for id in FaceId:
    runCache[id].clear()
    rtlCache[id].clear()
    for c in picCache.mitems: c[id].clear()

proc shownRtl*(s: string): bool =
  ## Whether line `s`, drawn on its own (`shape` with `rtl` -1), reads right
  ## to left: its first strong letter, or in a right-to-left interface any
  ## right-to-left letter in it. A text box places its caret by it.
  if textIsRtl(s): return true
  if not rtlInterface: return false
  for r in s.runes:
    if bidiClass(int(r)) in {bR, bAL}: return true

proc plainLetters*(s: string): string =
  ## `s` with Arabic presentation forms (the joined shapes some programs
  ## store, text copied from an old PDF) turned back into the letters they
  ## show: "ﻣﺮﺣﺒﺎ" -> "مرحبا", "ﻻ" -> "لا". Text is kept in its letters;
  ## the kit joins them when it draws them.
  var any = false
  for r in s.runes:
    if int(r) in 0xFB50 .. 0xFDFF or int(r) in 0xFE70 .. 0xFEFC:
      any = true
      break
  if not any: return s
  initArabic()
  var back {.global.}: Table[int, string]
  if back.len == 0:
    for (k, v) in arabicForms:
      for f in v:
        if f != 0: back[int(f)] = $Rune(int(k))
    for (k, iso, fin) in lamAlef:
      back[int(iso)] = "\u0644" & $Rune(int(k))
      back[int(fin)] = "\u0644" & $Rune(int(k))
  for r in s.runes:
    let t = back.getOrDefault(int(r), "")
    if t.len > 0: result.add t else: result.add r

var shapesDone = 0

proc shapesMade*(): int = shapesDone
  ## How many lines were shaped (not found among those kept) since the program started (0.97):
  ## a frame that shapes none found every line it drew kept.

proc shapeCached*(s: string; base = fSans; rtl = -1; pictures = false): ptr Run =
  ## `shape`, the run kept in the cache itself rather than a copy of it --
  ## for reading at once (its width, its glyphs): it stays valid only until
  ## the next string is shaped. `rtl` 1 or -1 (0 is never kept: see `shape`).
  ## `pictures` (0.99.50): its emoji the system's pictures (`fEmoji`), as the interface's text has
  ## them; else every glyph is a font's.
  let pic = pictures and emojiOf != nil and mayHaveEmoji(s)
  let cache = if pic: addr picCache[ord(rtl == 1)][base]
              elif rtl == 1: addr rtlCache[base] else: addr runCache[base]
  if cache[].capacity == 0: cache[] = initLru[string, Run](if pic: 512 else: 4096)
  let kept = cache[].lookup(s)
  if kept != nil: return kept
  inc shapesDone
  cache[].put(s, build(s, base, rtl, pic))

proc forgetPictures*() =
  ## (0.99.50: what has emoji shaped again: `setColorEmoji`)
  for c in picCache.mitems:
    for id in FaceId: c[id].clear()

proc shape*(s: string; base = fSans; rtl = -1): Run =
  ## The glyphs of `s` (one line) in `base`'s style; `rtl` 1 makes it a
  ## right-to-left paragraph, 0 left-to-right, -1 (the default) follows
  ## its first letter. Cached: the same string costs a table lookup the
  ## next time.
  if rtl == 0:
    return build(s, base, rtl)
  shapeCached(s, base, rtl)[]

proc widthEm*(s: string; base = fSans; rtl = -1; pictures = false): float32 =
  ## Width of `s` in ems. `pictures`: see `shapeCached`.
  if s.len == 0: return 0
  parsed(base)
  if isAscii(s) and rtl != 1: asciiWidth(s, base)
  elif rtl == 0: build(s, base, rtl).width
  else: shapeCached(s, base, rtl, pictures).width

iterator asciiGlyphs*(s: openArray[char]; base: FaceId): PGlyph =
  ## The glyphs of a plain ASCII string, without building a run.
  let f = face(base)
  let kern = addr asciiKern[base]
  var x = 0'f32
  var prev = -1
  for c in s:
    let k = ord(c) - 32
    if prev >= 0: x += kern[][prev * 96 + k]
    yield PGlyph(face: base, gid: uint16(f.glyphOf(ord(c))), x: x)
    x += asciiAdv[base][ord(c)]
    prev = k

proc plainAscii*(s: openArray[char]): bool =
  ## Every character of `s` is printable ASCII (no control characters).
  s.len == 0 or plainBytes(cast[ptr UncheckedArray[char]](unsafeAddr s[0]), s.len)

proc asciiWidthEm*(s: string; base: FaceId): float32 {.inline.} =
  ## (0.99.53) `widthEm` of a text known to be plain ASCII (`plainAscii`), left to right: not looked through again.
  asciiWidth(s, base)

proc hasGlyphs*(s: string; base = fSans; pictures = false): bool =
  ## Whether the built-in faces draw every character of `s` (`pictures`: the system its emoji).
  if isAscii(s): true else: not shapeCached(s, base, -1, pictures).missing

proc fontData*(id: FaceId): lent string =
  ## The bytes of the TrueType file of face `id` (FreeSans, FreeSerif,
  ## FreeMono, the icons, a font file: a face of a .ttc as a file of its
  ## own) -- for code that embeds the glyphs elsewhere (`retroui/pdf`
  ## puts their outlines into PDF files). The same bytes the screen uses:
  ## nothing is copied.
  when defined(wasm):
    # (0.99.49: the font itself, not the one its letters are drawn in until it comes)
    let was = pageLater
    if id in pageStood: pageFontsNow()
    pageLater = false
    discard dataOf(id)
    pageLater = was
  fontFiles[dataOf(id)].bytes
