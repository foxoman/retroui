## Platform services for apps: a folder for the app's files, small saved
## settings, opening links, and what kind of device this is.

from rawsort import sort
import std/[os, tables, strutils, math]
import wholefile
import threadstart
when (defined(macosx) or defined(ios)) and not defined(retroFake):
  from std/unicode import Rune, toUTF8   # (Core Text's cascade: the letter as UTF-8)
import uirelays/target   # (androidApp: an APK, not a program in Termux)
when not (androidApp or defined(ios)):
  import std/osproc
  when not defined(windows): import shellask
import uirelays/[services, input]
import core, gfx
from ttf import sfntOf, faceInfoData, faceInfo, FontBytes, fontFileBytes, fontFamily, parseFace, size,
                glyphOf, Face, FaceInfo, fontCacheDir
from typeset import SystemFontHit, systemFontFor
when defined(windows): import uirelays/drivers/winimport
import fontdirs

export services.dataDir, services.ownDataDir, services.openUrl, services.platformName,
       services.openFile, services.shareFile, services.places,
       services.storageAccess, services.requestStorageAccess,
       services.minimizeApp, services.maximizeWindow, services.windowMaximized,
       services.fullScreenWindow, services.windowFullScreen
export input.getClipboardText, input.putClipboardText, input.getClipboardHtml, input.putClipboardHtml
export tables   # (Settings is a table: len, hasKey, [], []=, pairs...)

proc isMobile*(): bool =
  ## A phone or tablet (touch screen, back button, on-screen keyboard).
  ui.touch or platformName() in ["android", "ios"]

type Settings* = OrderedTable[string, string]

var systemText* = 100
  ## The system's text size, percent, as the app last read it (`systemPrefs`: the size of the
  ## system's own apps' text over the kit's -- 113 on an iPhone at its standard size, 107 on
  ## Android, 108 on a Mac, 122 on GNOME --; 100 where the system has none): the text starts that
  ## big, and the user makes it larger or smaller from there (`appearanceSettings`) -- that step
  ## kept, `storeAppearance`, and the system's changes followed with it (0.95).

proc settingsFiles(app: string): tuple[file, before: string] =
  ## Where `app`'s settings are kept, and where they were before ("": the
  ## same place). A phone gives every name the app's one folder: there each
  ## name has a file of its own -- the app's settings and its look's are two
  ## -- and the one they all shared before is read until that is written.
  let dir = dataDir(app)
  if app.len > 0 and dir == dataDir(""):
    let name = folderName(app).multiReplace(("/", "_"), ("\\", "_"))
    (dir / "settings" / (name & ".ini"), dir / "settings.ini")
  else:
    (dir / "settings.ini", "")

proc unescape(s: string): string =
  var i = 0
  while i < s.len:
    if s[i] == '\\' and i + 1 < s.len:
      result.add(if s[i+1] == 'n': '\n' else: s[i+1])
      i += 2
    else:
      result.add s[i]
      inc i

proc loadSettings*(app: string): Settings =
  ## The settings `saveSettings` stored for `app` (empty the first time).
  let (file, before) = settingsFiles(app)
  let path = if before.len > 0 and not fileExists(file) and fileExists(before): before
             else: file
  try:
    for line in lines(path):
      var k = 0
      while k < line.len and line[k] != '=':
        if line[k] == '\\': inc k
        inc k
      if k > 0 and k < line.len:
        result[unescape(line[0 ..< k])] = unescape(line[k+1 .. ^1])
  except IOError, OSError:
    discard

proc saveSettings*(app: string; s: Settings): bool {.discardable.} =
  ## Store `s` in the app's data folder; written to a temporary file and
  ## moved into place, so a crash never leaves half a file. False when it
  ## could not be written (a full disk): the app goes on.
  var text = ""
  for k, v in s:
    text.add k.multiReplace(("\\", "\\\\"), ("=", "\\="), ("\n", "\\n"))
    text.add '='
    text.add v.multiReplace(("\\", "\\\\"), ("\n", "\\n"))
    text.add '\n'
  let f = settingsFiles(app).file
  try:
    createDir(f.parentDir)
    writeWhole(f, text, sync = false)        # (0.99.59: a small file on a full disk came out empty, and no error)
    result = true
  except IOError, OSError:
    result = false

proc get*(s: Settings; key: string; default = ""): string =
  ## A setting (`default` when it is not set).
  s.getOrDefault(key, default)

proc getInt*(s: Settings; key: string; default = 0): int =
  ## A setting as a number (`default` when it is not set or not a number).
  # (0.99.19: read where it is kept -- asked every frame, the default made into text and the
  # value copied were Retro Mail's allocations at rest)
  if not s.hasKey(key): return default
  try: parseInt(s[key]) except ValueError: default

proc getBool*(s: Settings; key: string; default = false): bool =
  ## A setting as true or false (`default` when it is not set).
  if not s.hasKey(key): default else: s[key] == "true"

proc put*(s: var Settings; key: string; value: string) = s[key] = value
  ## Set a setting (`saveSettings` stores them).
proc put*(s: var Settings; key: string; value: int | bool) = s[key] = $value
  ## Set a setting (`saveSettings` stores them).

var uiFontPath* = ""
  ## The file of the UI's font when it is one of the user's (`loadUiFontFile`).

proc styleBeside*(path: string; bold, italic: bool): string =
  ## Another style of a font file, when it lies beside it ("X-Regular.ttf":
  ## "X-Bold.ttf", "X-Italic.ttf", "X-BoldItalic.ttf"; "X.ttf": "XBold.ttf",
  ## "X Bold.ttf"...; Windows' "arial.ttf": "arialbd.ttf", "ariali.ttf",
  ## "arialbi.ttf"); "" when there is none.
  let (dir, name, ext) = path.splitFile
  # (the path's own separator: building for Windows elsewhere, `/` would be `\`)
  let sep = if '/' in path: "/" else: $DirSep
  var stems: seq[string]
  for sfx in ["-Regular", " Regular", "_Regular", "Regular", "-Roman", "-Book"]:
    if name.endsWith(sfx): stems.add name[0 ..< name.len - sfx.len]
  stems.add name
  let sfxs = if bold and italic: @["-BoldItalic", "-BoldOblique", " Bold Italic", "_BoldItalic", "BoldItalic",
                                   "BoldOblique", "bi", "z"]
             elif bold: @["-Bold", " Bold", "_Bold", "Bold", "bd", "b", "-bold"]
             elif italic: @["-Italic", "-Oblique", " Italic", "_Italic", "Italic", "Oblique", "i", "-italic"]
             else: @[]
  for st in stems:
    for b in sfxs:
      let p = dir & sep & st & b & ext
      if p != path and fileExists(p): return p
  ""

proc boldBeside*(path: string): string = styleBeside(path, true, false)
  ## The bold of a font file, when it lies beside it ("X-Regular.ttf":
  ## "X-Bold.ttf", "X.ttf": "XBold.ttf", "X-Bold.ttf", "X Bold.ttf").

const
  appFontPath {.strdefine: "retroAppFont".} = ""
    ## a font built into the app (`-d:retroAppFont=path/X-Regular.ttf`,
    ## its bold beside it): the app's own, read at build time
  appFontBoldPath {.strdefine: "retroAppFontBold".} = ""
    ## its bold, when it is not beside it
  appFontBoldFile = (when appFontBoldPath.len > 0: appFontBoldPath
                     elif appFontPath.len > 0: boldBeside(appFontPath)
                     else: "")
  appFontItalicFile = (when appFontPath.len > 0: styleBeside(appFontPath, false, true) else: "")
  appFontBoldItalicFile = (when appFontPath.len > 0: styleBeside(appFontPath, true, true) else: "")
  appFontRegular = (when appFontPath.len > 0: staticRead(appFontPath) else: "")
  appFontBold = (when appFontBoldFile.len > 0: staticRead(appFontBoldFile) else: "")
  appFontItalic = (when appFontItalicFile.len > 0: staticRead(appFontItalicFile) else: "")
  appFontBoldItalic = (when appFontBoldItalicFile.len > 0: staticRead(appFontBoldItalicFile) else: "")
  appFontVariablePath {.strdefine: "retroAppFontVariable".} = ""
    ## (0.99.40) a variable font built into the app as its own (`-d:retroAppFontVariable=path`):
    ## its regular and bold its weights 400 and 700 (`setUiFontVariable`) -- one file. 0.99.49:
    ## other weights with `-d:retroAppFontWeight=380 -d:retroAppFontBoldWeight=640`
  appFontWeight {.intdefine: "retroAppFontWeight".} = 400
  appFontBoldWeight {.intdefine: "retroAppFontBoldWeight".} = 700
  appFontVariable = (when appFontVariablePath.len > 0: staticRead(appFontVariablePath) else: "")
  appFontKey* = "builtin:" & (when appFontPath.len > 0: appFontPath.splitFile.name
                              elif appFontVariablePath.len > 0: appFontVariablePath.splitFile.name
                              elif defined(retroAppFontDastkhat): "Dastkhat"
                              else: "")
    ## what `uiFontPath` says while the app's own font is the UI's

when defined(retroAppFontDastkhat):
  # (0.99.40: Dastkhat as the app's own font, `-d:retroAppFontDastkhat` -- the program's one copy
  # of it, `retroui/dastkhat`'s too)
  import dastkhatdata, unpacking

proc hasAppFont*(): bool =
  ## The app was built with a font of its own (`-d:retroAppFont`; 0.99.40: a variable one,
  ## `-d:retroAppFontVariable=path`, or Dastkhat, `-d:retroAppFontDastkhat`).
  appFontRegular.len > 0 or appFontVariable.len > 0 or defined(retroAppFontDastkhat)

when defined(wasm) and (appFontRegular.len > 0 or appFontVariable.len > 0 or defined(retroAppFontDastkhat)):
  proc ownFont(): cint {.exportc: "retro_own_font", cdecl.} = 1
    ## (0.99.48: seen in the program by `retrokit web`: its page does not bring FreeSans at the start)

proc loadUiFontFile*(path: string) =
  ## The font in `path` (a .ttf, or the first face of a .ttc; its bold,
  ## italic and bold italic beside it, when there are) as the UI's font
  ## (`ufFile`); `appFontKey`: the app's own font, built in. Raises
  ## `IOError` or `FontError`.
  if path == appFontKey and hasAppFont():
    when appFontVariable.len > 0:
      setUiFontVariable(appFontVariable, float(appFontWeight), float(appFontBoldWeight))
    elif defined(retroAppFontDastkhat):
      setUiFontVariable(unpackBytes(dastkhatPacked), float(appFontWeight), float(appFontBoldWeight))
    else: setUiFontFile(appFontRegular, appFontBold, appFontItalic, appFontBoldItalic)
  else:
    proc styleFile(bold, italic: bool): FontBytes =
      let p = styleBeside(path, bold, italic)
      if p.len > 0: fontFileBytes(p) else: nil
    setUiFontFile(fontFileBytes(path), styleFile(true, false), styleFile(false, true),
                  styleFile(true, true))
  uiFontPath = path

# ---- the system's own font -------------------------------------------------------------------

type SystemFontFiles* = tuple[regular, bold, italic, boldItalic: string; variable: bool]
  ## The files of the system's font (`systemFontFiles`): its styles' (a style "" when it has
  ## none: made from the regular), or one file for all when `variable` (its `wght` axis).

var
  systemFontNameNow = ""
  systemFontFileNow = ""

proc systemFontName*(): lent string = systemFontNameNow
  ## The name of the system's font as read (`ufSystem`): "Segoe UI", "Roboto", "HarmonyOS
  ## Sans"...; "" while it isn't -- not read yet, or this system gives no font to read (a web
  ## page): `ufSystem` is FreeSans then.

proc systemFontFile*(): string = systemFontFileNow
  ## The file the system's font was read from ("" when it wasn't).

proc firstFile(paths: openArray[string]): string =
  for p in paths:
    if p.len > 0 and fileExists(p): return p
  ""

proc androidFontsIn*(xml: string; dirs: seq[string]): SystemFontFiles =
  ## Android's own font in its font list `xml` (/system/etc/fonts.xml, font_fallback.xml from
  ## Android 15): the family "sans-serif", the one its apps' text takes -- its upright weights 400
  ## and 700 and its italics, the first of `dirs` that has each file; one file for them all with
  ## axes: a variable font. Nothing found: `regular` empty.
  var at = xml.find("<family name=\"sans-serif\"")
  if at < 0: return
  let stop = xml.find("</family>", at)
  if stop < 0: return
  var styles: Table[string, string]      # ("400n", "Roboto-Regular.ttf")...
  var axes = false
  while true:
    let f = xml.find("<font", at)
    if f < 0 or f > stop: break
    let close = xml.find('>', f)
    if close < 0: break
    let tag = xml[f .. close]
    proc attr(name: string): string =
      let k = tag.find(name & "=\"")
      if k < 0: return ""
      let e = tag.find('"', k + name.len + 2)
      if e < 0: "" else: tag[k + name.len + 2 ..< e]
    var name = ""
    var i = close + 1
    while i < xml.len and xml[i] notin {'<', '\n'} and name.len < 256:
      name.add xml[i]
      inc i
    name = name.strip
    let fe = xml.find("</font>", close)
    if fe > 0 and xml.find("<axis", close) in close .. fe: axes = true
    let key = attr("weight") & (if attr("style") == "italic": "i" else: "n")
    # (a file's name only: never a way out of the fonts' folder)
    if name.len > 0 and key notin styles and '/' notin name and '\\' notin name and ".." notin name:
      styles[key] = name
    at = close + 1
  proc path(key: string): string =
    let n = styles.getOrDefault(key)
    if n.len == 0: return ""
    for d in dirs:
      if fileExists(d / n): return d / n
    ""
  result.regular = path("400n")
  if result.regular.len == 0: return
  result.bold = path("700n")
  result.italic = path("400i")
  result.boldItalic = path("700i")
  result.variable = axes and (result.bold.len == 0 or result.bold == result.regular)
  if result.variable: (result.bold, result.italic, result.boldItalic) = ("", "", "")

proc androidFontFiles(xmls: openArray[string]; dirs: seq[string]): SystemFontFiles =
  ## (the first of Android's font lists `xmls` that names its font)
  for x in xmls:
    if not fileExists(x): continue
    let xml = try: readFile(x) except IOError: ""
    result = androidFontsIn(xml, dirs)
    if result.regular.len > 0: return

when not (defined(emscripten) or defined(js) or defined(wasm) or defined(windows) or
         defined(macosx) or defined(ios) or androidApp):
  proc desktopFontFiles(): SystemFontFiles =
    # (Linux and the BSDs: the desktop's font -- GNOME's and its kin's, KDE's --, found by
    # fontconfig; Termux with no fontconfig: Android's)
    proc run(cmd: string): string =
      try:
        let (o, code) = askShell(cmd & " 2>&1")
        if code == 0: o.strip else: ""
      except CatchableError: ""
    var family = ""
    let desk = getEnv("XDG_CURRENT_DESKTOP").toLowerAscii
    if "kde" in desk:
      let g = getEnv("XDG_CONFIG_HOME", getHomeDir() / ".config") / "kdeglobals"
      if fileExists(g):
        for line in (try: readFile(g) except IOError: "").splitLines:
          if line.startsWith("font="):
            family = line[5 .. ^1].split(',')[0].strip
            break
    elif desk.len > 0 and findExe("gsettings").len > 0:
      let schema = if "mate" in desk: "org.mate.interface" else: "org.gnome.desktop.interface"
      let v = run("gsettings get " & schema & " font-name").strip(chars = {'\'', ' '})
      # ("Cantarell 11": the name without its size)
      let sp = v.rfind(' ')
      family = if sp > 0 and v[sp + 1 .. ^1].allCharsInSet({'0'..'9', '.'}): v[0 ..< sp] else: v
    var found: SystemFontFiles
    if findExe("fc-match").len > 0:
      proc fc(style: string): string =
        for fam in [family, "sans-serif"]:
          if fam.len == 0: continue
          let f = run("fc-match -f '%{file}' " & quoteShell(fam & ":style=" & style))
          if f.len > 0 and fileExists(f): return f
        ""
      found.regular = fc("Regular")
      if found.regular.len > 0:
        let b = fc("Bold")
        if b != found.regular: found.bold = b
        let i = fc("Italic")
        if i != found.regular: found.italic = i
        let bi = fc("Bold Italic")
        if bi != found.regular and bi != found.bold: found.boldItalic = bi
    result = if (defined(android) or not defined(retroTiny)) and found.regular.len == 0 and
                fileExists("/system/etc/fonts.xml"):
               androidFontFiles(["/system/etc/font_fallback.xml", "/system/etc/fonts.xml"],
                                @["/system/fonts", "/product/fonts", "/system/product/fonts"])
             else: found

  when compileOption("threads"):
    var fontsLooked: Thread[string]
    proc lookAgain(kept: string) {.thread.} =
      ## (beside the app's frames: the desktop's font looked up again, for the next start. A moment after
      ## this one, 0.99.59: its programs took the processor from the first frame)
      os.sleep(1500)
      let f = desktopFontFiles()
      try:
        writeWhole(kept, [f.regular, f.bold, f.italic, f.boldItalic,
                                   (if f.variable: "1" else: "0")].join("\n"), sync = false)
        # (fonts made TrueType whole by the kit before 0.99.51, up to tens of MB each: read by nobody now)
        var old: seq[string]
        for k, p in walkDir(kept.parentDir):
          let name = p.extractFilename
          if k == pcFile and name.startsWith("1-") and name.endsWith(".ttf"): old.add p
        for p in old: removeFile(p)
      except CatchableError, OSError: discard

  proc keptFontFiles(): SystemFontFiles =
    ## (0.99.44: the desktop's font as the last start found it, kept in the fonts' cache -- four
    ## `fc-match` runs were most of a start's time, 50 ms of 60 -- and looked up again on a thread
    ## of its own: a font the user changed shows from the next start)
    when compileOption("threads"):
      let kept = if fontCacheDir.len > 0: fontCacheDir / "system-font.txt" else: ""
      if kept.len > 0 and getEnv("RETRO_FONT_LOOKUP") != "1":
        let l = (try: readFile(kept) except IOError: "").split('\n')
        if l.len == 5 and l[0].len > 0 and fileExists(l[0]):
          result = (l[0], l[1], l[2], l[3], l[4] == "1")
          if not fontsLooked.running: discard startThread(fontsLooked, lookAgain, kept, wait = false)
          return
      result = desktopFontFiles()
      if kept.len > 0 and result.regular.len > 0:
        try:
          createDir(fontCacheDir)
          writeFile(kept, [result.regular, result.bold, result.italic, result.boldItalic,
                           (if result.variable: "1" else: "0")].join("\n"))
        except CatchableError, OSError: discard
    else:
      desktopFontFiles()

proc hasLetter(path: string; index, cp: int): bool

proc systemFontFiles*(): SystemFontFiles =
  ## Where this system's own font is, as its apps' text takes it: Windows' Segoe UI (Tahoma
  ## before it), macOS's San Francisco (Helvetica Neue before it), iOS's San Francisco, the
  ## Linux desktop's (GNOME's, KDE's, else fontconfig's "sans-serif"), Android's "sans-serif" --
  ## Roboto, or the maker's own (HarmonyOS Sans on a Huawei). All "" where none can be read: a
  ## web page (a browser gives a page no font file), or the files not where they should be.
  ## A font a phone maker's own settings put on (Samsung's, Xiaomi's) is not among them: an
  ## app can't read it.
  when defined(emscripten) or defined(js) or defined(wasm):
    discard
  elif defined(windows):
    let d = getEnv("WINDIR", "C:\\Windows") / "Fonts"
    if fileExists(d / "segoeui.ttf"):
      result = (d / "segoeui.ttf", firstFile([d / "segoeuib.ttf"]), firstFile([d / "segoeuii.ttf"]),
                firstFile([d / "segoeuiz.ttf"]), false)
    elif fileExists(d / "tahoma.ttf"):
      result = (d / "tahoma.ttf", firstFile([d / "tahomabd.ttf"]), "", "", false)
    else:
      # (0.99.48: neither -- a Windows Server with few fonts, Wine: another that is there. A
      # program with no font of its own drew no letters)
      var there = firstFile([d / "arial.ttf", d / "verdana.ttf", d / "micross.ttf", d / "times.ttf"])
      if there.len == 0:
        for kind, f in walkDir(d):
          if there.len == 0 and kind == pcFile and f.toLowerAscii.endsWith(".ttf") and
             hasLetter(f, 0, ord('a')): there = f
      let arial = there == d / "arial.ttf"
      result = (there, (if arial: firstFile([d / "arialbd.ttf"]) else: ""),
                (if arial: firstFile([d / "ariali.ttf"]) else: ""),
                (if arial: firstFile([d / "arialbi.ttf"]) else: ""), false)
  elif defined(ios):
    let f = firstFile(["/System/Library/Fonts/Core/SFUI.ttf", "/System/Library/Fonts/CoreUI/SFUI.ttf",
                       "/System/Library/Fonts/Core/SFUIText.ttf", "/System/Library/Fonts/CoreUI/SFUIText.ttf"])
    if f.len > 0: result = (f, "", "", "", true)
  elif defined(macosx):
    if fileExists("/System/Library/Fonts/SFNS.ttf"):
      result = ("/System/Library/Fonts/SFNS.ttf", "", "", "", true)
    elif fileExists("/System/Library/Fonts/HelveticaNeue.ttc"):
      result = ("/System/Library/Fonts/HelveticaNeue.ttc", "", "", "", false)
  elif androidApp:
    result = androidFontFiles(["/system/etc/font_fallback.xml", "/system/etc/fonts.xml"],
                              @["/system/fonts", "/product/fonts", "/system/product/fonts"])
  else:
    keptFontFiles()

# ---- the system's fonts for the letters the others have not (0.99.40) -------------------------------

proc hasLetter(path: string; index, cp: int): bool =
  ## (face `index` of the font file `path` has letter `cp`: the file mapped, its cmap read)
  try:
    let f = parseFace(fontFileBytes(path), index)
    f != nil and f.glyphOf(cp) != 0
  except CatchableError: false

proc familyFaces(path, family: string; cp: int): tuple[index, bold: int] =
  ## (in a collection: the face of `family` -- any, when "" -- upright and nearest 400 that has
  ## `cp`, and its bold's, -1 none; a single font: 0 and -1)
  result = (-1, -1)
  let infos = try: faceInfo(path) except CatchableError: @[]
  if infos.len <= 1:
    return ((if hasLetter(path, 0, cp): 0 else: -1), -1)
  var best = high(int)
  var bestBold = high(int)
  for f in infos:
    if f.italic or (family.len > 0 and cmpIgnoreCase(f.family, family) != 0): continue
    if f.weight >= 600:
      if abs(f.weight - 700) < bestBold and hasLetter(path, f.index, cp):
        bestBold = abs(f.weight - 700)
        result.bold = f.index
    elif abs(f.weight - 400) < best and hasLetter(path, f.index, cp):
      best = abs(f.weight - 400)
      result.index = f.index
  if result.index < 0 and family.len > 0: return familyFaces(path, "", cp)

proc hitIn(path, family: string; cp: int; boldPath = ""): SystemFontHit =
  ## (the font file `path` as the system's font for `cp`: its face that has it, its bold beside it
  ## or in it; `regular` "" when it has it not)
  if path.len == 0 or not fileExists(path): return
  let (i, b) = familyFaces(path, family, cp)
  if i < 0: return
  result = (path, i, "", 0, false)
  if b >= 0: (result.bold, result.boldIndex) = (path, b)
  elif boldPath.len > 0 and boldPath != path and fileExists(boldPath):
    let (bi, _) = familyFaces(boldPath, family, cp)
    if bi >= 0: (result.bold, result.boldIndex) = (boldPath, bi)

proc scriptOf(cp: int): string =
  ## (the script letter `cp` is of, as ISO 15924 names it -- what a font list's `lang` says;
  ## "" for one this table does not know)
  const blocks = [(0x0530, 0x058F, "Armn"), (0x0590, 0x05FF, "Hebr"), (0x0600, 0x06FF, "Arab"),
    (0x0700, 0x074F, "Syrc"), (0x0750, 0x077F, "Arab"), (0x0780, 0x07BF, "Thaa"), (0x0900, 0x097F, "Deva"),
    (0x0980, 0x09FF, "Beng"), (0x0A00, 0x0A7F, "Guru"), (0x0A80, 0x0AFF, "Gujr"), (0x0B00, 0x0B7F, "Orya"),
    (0x0B80, 0x0BFF, "Taml"), (0x0C00, 0x0C7F, "Telu"), (0x0C80, 0x0CFF, "Knda"), (0x0D00, 0x0D7F, "Mlym"),
    (0x0D80, 0x0DFF, "Sinh"), (0x0E00, 0x0E7F, "Thai"), (0x0E80, 0x0EFF, "Laoo"), (0x0F00, 0x0FFF, "Tibt"),
    (0x1000, 0x109F, "Mymr"), (0x10A0, 0x10FF, "Geor"), (0x1100, 0x11FF, "Hang"), (0x1200, 0x139F, "Ethi"),
    (0x13A0, 0x13FF, "Cher"), (0x1780, 0x17FF, "Khmr"), (0x1800, 0x18AF, "Mong"), (0x2E80, 0x2FDF, "Hani"),
    (0x3000, 0x303F, "Hani"), (0x3040, 0x309F, "Hira"), (0x30A0, 0x30FF, "Kana"), (0x3100, 0x312F, "Bopo"),
    (0x3130, 0x318F, "Hang"), (0x31F0, 0x31FF, "Kana"), (0x3400, 0x4DBF, "Hani"), (0x4E00, 0x9FFF, "Hani"),
    (0xA000, 0xA4CF, "Yiii"), (0xAC00, 0xD7AF, "Hang"), (0xF900, 0xFAFF, "Hani"), (0xFB1D, 0xFB4F, "Hebr"),
    (0xFB50, 0xFDFF, "Arab"), (0xFE70, 0xFEFF, "Arab"), (0xFF00, 0xFFEF, "Hani"), (0x1F300, 0x1FAFF, "Zsye"),
    (0x20000, 0x3134F, "Hani")]
  for (lo, hi, sc) in blocks:
    if cp in lo .. hi: return sc
  ""

type AndroidFamily* = tuple[lang, variant: string;
                           fonts: seq[tuple[file: string; index, weight: int; italic: bool]]]

proc androidFamiliesIn*(xml: string): seq[AndroidFamily] =
  ## (0.99.40) The fallback families of Android's font list `xml` (fonts.xml, font_fallback.xml),
  ## in its order: those without a name, each with its `lang` ("zh-Hans", "und-Arab"), its
  ## `variant` and its fonts -- file, face in a collection, weight, italic.
  var at = 0
  while true:
    let fam = xml.find("<family", at)
    if fam < 0: break
    if fam + 7 < xml.len and xml[fam + 7] notin {' ', '>', '\t', '\n', '\r'}:
      at = fam + 7                         # (<familyset>, the list's own tag)
      continue
    let close = xml.find('>', fam)
    let stop = xml.find("</family>", fam)
    if close < 0 or stop < 0: break
    at = stop + 9
    let head = xml[fam .. close]
    proc attrOf(tag, name: string): string =
      let k = tag.find(" " & name & "=\"")
      if k < 0: return ""
      let e = tag.find('"', k + name.len + 3)
      if e < 0: "" else: tag[k + name.len + 3 ..< e]
    if attrOf(head, "name").len > 0 or head.endsWith("/>"): continue
    var f: AndroidFamily = (attrOf(head, "lang"), attrOf(head, "variant"), @[])
    var p = close + 1
    while true:
      let t = xml.find("<font", p)
      if t < 0 or t > stop: break
      let te = xml.find('>', t)
      if te < 0 or te > stop: break
      let tag = xml[t .. te]
      var name = ""
      var i = te + 1
      while i < stop and xml[i] notin {'<', '\n'} and name.len < 256:
        name.add xml[i]
        inc i
      name = name.strip
      p = te + 1
      # (a file's name only: never a way out of the fonts' folder)
      if name.len == 0 or '/' in name or '\\' in name or ".." in name: continue
      let w = try: parseInt(attrOf(tag, "weight")) except ValueError: 400
      let ix = try: parseInt(attrOf(tag, "index")) except ValueError: 0
      f.fonts.add (name, ix, w, attrOf(tag, "style") == "italic")
    if f.fonts.len > 0: result.add f

const androidFontDirs = ["/system/fonts", "/product/fonts", "/system/product/fonts"]

var androidFams: seq[AndroidFamily]
var androidFamsRead = false

proc androidFallbackFor*(fams: seq[AndroidFamily]; cp: int; dirs: openArray[string]): SystemFontHit =
  ## (0.99.40) The first family of Android's list `fams` (`androidFamiliesIn`) whose font in
  ## `dirs` has letter `cp` -- those of its script first, by their `lang`, the UI's "compact"
  ## before the "elegant" --: its regular and its bold (`findSystemFontFor`).
  let sc = scriptOf(cp)
  proc fits(f: AndroidFamily): bool =
    if sc.len == 0: return false
    for l in f.lang.split({',', ' '}):
      if l.endsWith("-" & sc): return true
      if sc == "Hani" and (l.startsWith("zh") or l == "ja" or l == "ko"): return true
      if sc in ["Hira", "Kana"] and l == "ja": return true
      if sc == "Hang" and l == "ko": return true
    false
  var order: seq[int]
  for pass in 0 .. 2:
    for i, f in fams:
      let mine = fits(f)
      if (pass == 0 and mine and f.variant != "elegant") or (pass == 1 and mine and f.variant == "elegant") or
         (pass == 2 and not mine): order.add i
  let dirs = @dirs
  proc path(n: string): string =
    for d in dirs:
      if fileExists(d / n): return d / n
    ""
  for i in order:
    var reg, bold = -1
    for k, x in fams[i].fonts:
      if x.italic: continue
      if reg < 0 or abs(x.weight - 400) < abs(fams[i].fonts[reg].weight - 400): reg = k
      if x.weight >= 600 and (bold < 0 or abs(x.weight - 700) < abs(fams[i].fonts[bold].weight - 700)): bold = k
    if reg < 0: continue
    let r = fams[i].fonts[reg]
    let rp = path(r.file)
    if rp.len == 0 or not hasLetter(rp, r.index, cp): continue
    result = (rp, r.index, "", 0, false)
    if bold >= 0 and bold != reg:
      let b = fams[i].fonts[bold]
      let bp = path(b.file)
      if bp.len > 0 and (bp != rp or b.index != r.index): (result.bold, result.boldIndex) = (bp, b.index)
    return

when not (androidApp or defined(ios)):
  proc runQuiet(cmd: string): string =
    try:
      let (o, code) = when declared(askShell): askShell(cmd & " 2>&1")
                      else: execCmdEx(cmd, options = {poUsePath, poStdErrToStdOut})
      if code == 0: o.strip else: ""
    except CatchableError: ""

when (defined(macosx) or defined(ios)) and not defined(retroFake):
  {.passL: "-framework CoreText -framework CoreFoundation".}
  type CFRange {.importc: "CFRange", header: "<CoreFoundation/CoreFoundation.h>".} = object
    location, length: int
  # (here, not in a proc: an importc'd variable in a proc is a local of that name -- 0.99.37)
  var ctUrlKey {.importc: "kCTFontURLAttribute", header: "<CoreText/CoreText.h>".}: pointer
  proc CFStringCreateWithBytes(a: pointer; bytes: cstring; n: int; enc: uint32; ext: uint8): pointer {.
    importc, header: "<CoreFoundation/CoreFoundation.h>".}
  proc CFStringGetCString(s: pointer; buf: cstring; n: int; enc: uint32): uint8 {.
    importc, header: "<CoreFoundation/CoreFoundation.h>".}
  proc CFURLGetFileSystemRepresentation(u: pointer; resolve: uint8; buf: cstring; n: int): uint8 {.
    importc, header: "<CoreFoundation/CoreFoundation.h>".}
  proc CFRelease(x: pointer) {.importc, header: "<CoreFoundation/CoreFoundation.h>".}
  proc CTFontCreateUIFontForLanguage(kind: uint32; size: float; lang: pointer): pointer {.
    importc, header: "<CoreText/CoreText.h>".}
  proc CTFontCreateForString(cur: pointer; s: pointer; r: CFRange): pointer {.
    importc, header: "<CoreText/CoreText.h>".}
  proc CTFontCopyAttribute(f: pointer; key: pointer): pointer {.importc, header: "<CoreText/CoreText.h>".}
  proc CTFontCopyFamilyName(f: pointer): pointer {.importc, header: "<CoreText/CoreText.h>".}

  proc cascadeHit(cp: int): SystemFontHit =
    ## (Core Text's cascade from the system's UI font: the font it draws `cp` in, its file)
    var u = ""
    u.add toUTF8(Rune(cp))
    let str = CFStringCreateWithBytes(nil, cstring(u), u.len, 0x08000100'u32, 0)
    if str == nil: return
    let ui = CTFontCreateUIFontForLanguage(2, 12.0, nil)       # (kCTFontUIFontSystem)
    if ui == nil:
      CFRelease(str)
      return
    let f = CTFontCreateForString(ui, str, CFRange(location: 0, length: (if cp > 0xFFFF: 2 else: 1)))
    if f != nil:
      var buf = newString(1024)
      var family = newString(256)
      let url = CTFontCopyAttribute(f, ctUrlKey)
      let fam = CTFontCopyFamilyName(f)
      let famOk = fam != nil and CFStringGetCString(fam, cstring(family), family.len, 0x08000100'u32) != 0
      if url != nil and CFURLGetFileSystemRepresentation(url, 1, cstring(buf), buf.len) != 0:
        buf.setLen(buf.cstring.len)
        family.setLen(if famOk: family.cstring.len else: 0)
        result = hitIn(buf, family, cp)
      if url != nil: CFRelease(url)
      if fam != nil: CFRelease(fam)
      CFRelease(f)
    CFRelease(ui)
    CFRelease(str)

when defined(windows):
  proc RegGetValueW(key: uint; subKey, value: WideCString; flags: uint32; kind: pointer;
                    data: pointer; size: ptr uint32): int32 {.stdcall, winapi: "advapi32", importc.}

  proc linkedFonts(base: string): seq[tuple[file, face: string]] =
    ## (Windows' font linking for `base` -- HKLM's FontLink\SystemLink: "MSYH.TTC,Microsoft YaHei
    ## UI"... --, then the fonts of the scripts it leaves to Uniscribe)
    let sub = newWideCString("SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion\\FontLink\\SystemLink")
    let val = newWideCString(base)
    var size = 0'u32
    if RegGetValueW(0x80000002'u, sub, val, 0x20, nil, nil, addr size) == 0 and size > 2:
      var buf = newSeq[uint16](int(size) div 2 + 1)
      if RegGetValueW(0x80000002'u, sub, val, 0x20, nil, addr buf[0], addr size) == 0:
        var i = 0
        while i < buf.len and buf[i] != 0:
          var j = i
          while j < buf.len and buf[j] != 0: inc j
          var w = newWideCString(j - i)
          copyMem(addr w[0], addr buf[i], (j - i) * 2)
          let parts = ($w).split(',')
          if parts.len >= 2: result.add (parts[0].strip, parts[1].strip)
          elif parts.len == 1: result.add (parts[0].strip, "")
          i = j + 1
    for f in ["Nirmala.ttc", "Nirmala.ttf", "LeelawUI.ttf", "ebrima.ttf", "gadugi.ttf", "himalaya.ttf",
              "mmrtext.ttf", "seguisym.ttf", "seguihis.ttf", "seguiemj.ttf", "msyh.ttc", "malgun.ttf",
              "YuGothR.ttc", "msjh.ttc", "simsun.ttc"]:
      result.add (f, "")

  proc linkHit(cp: int): SystemFontHit =
    let dir = getEnv("WINDIR", "C:\\Windows") / "Fonts"
    let base = if fileExists(dir / "segoeui.ttf"): "Segoe UI" else: "Tahoma"
    for (file, face) in linkedFonts(base):
      let p = dir / file
      if not fileExists(p): continue
      # (its bold beside it, as Windows names them: msyh.ttc, msyhbd.ttc; meiryo.ttc, meiryob.ttc)
      let (stem, ext) = (p.splitFile.dir / p.splitFile.name, p.splitFile.ext)
      var boldP = ""
      for b in [stem & "bd" & ext, stem & "b" & ext, stem & "B" & ext]:
        if fileExists(b) and b != p:
          boldP = b
          break
      let h = hitIn(p, face, cp, boldP)
      if h.regular.len > 0: return h

var mainSys: SystemFontFiles
var mainSysRead = false

proc findSystemFontFor*(cp: int): SystemFontHit =
  ## (0.99.40) The system's font that has letter `cp`: its own (`systemFontFiles`) when it has it,
  ## else -- Android: its fallback list (font_fallback.xml, fonts.xml), the families of the
  ## letter's script first; Linux and the BSDs: fontconfig's match for the letter (Android's
  ## list in Termux); macOS and iOS: Core Text's cascade; Windows: its font linking. `regular`
  ## "" when none has it, or the program reads no system font (`setSystemFont(false)`).
  if systemFontOff: return
  when defined(emscripten) or defined(js) or defined(wasm): return
  else:
    if not mainSysRead:
      mainSysRead = true
      mainSys = systemFontFiles()
    if mainSys.regular.len > 0:
      let m = hitIn(mainSys.regular, "", cp, mainSys.bold)
      if m.regular.len > 0:
        return (m.regular, m.index, m.bold, m.boldIndex, mainSys.variable)
    when defined(windows):
      result = linkHit(cp)
    elif (defined(macosx) or defined(ios)) and not defined(retroFake):
      result = cascadeHit(cp)
    else:
      const androidLists = androidApp or defined(android) or not defined(retroTiny)
        # (0.99.48: a tiny program for Linux alone does not read Android's lists, Termux's does)
      let androidList = when androidApp: true
                        else: androidLists and findExe("fc-match").len == 0 and fileExists("/system/etc/fonts.xml")
      if androidList:
       when androidLists:
        if not androidFamsRead:
          androidFamsRead = true
          for x in ["/system/etc/font_fallback.xml", "/system/etc/fonts.xml"]:
            if fileExists(x):
              androidFams = androidFamiliesIn(try: readFile(x) except IOError: "")
              if androidFams.len > 0: break
        result = androidFallbackFor(androidFams, cp, androidFontDirs)
      else:
        when not androidApp:
          if findExe("fc-match").len == 0: return
          let hex = toHex(cp).strip(trailing = false, chars = {'0'}).toLowerAscii
          proc fc(extra: string): tuple[path: string; index: int] =
            let o = runQuiet("fc-match -f '%{file}|%{index}' " & quoteShell("sans-serif:charset=" & hex & extra))
            let bar = o.rfind('|')
            if bar <= 0: return ("", 0)
            (o[0 ..< bar], (try: parseInt(o[bar + 1 .. ^1]) except ValueError: 0))
          let r = fc("")
          if r.path.len > 0 and hasLetter(r.path, r.index, cp):
            result = (r.path, r.index, "", 0, false)
            let b = fc(":weight=bold")
            if b.path.len > 0 and (b.path != r.path or b.index != r.index) and hasLetter(b.path, b.index, cp):
              (result.bold, result.boldIndex) = (b.path, b.index)

systemFontFor = findSystemFontFor

type InstalledFont* = tuple[family, path: string]
  ## A font family installed on the system (`installedFonts`): its name, its regular's file.

var installedList: seq[InstalledFont]
var installedRead = false

proc installedFonts*(again = false): seq[InstalledFont] =
  ## The font families installed on this system, by name, each with its regular's file -- what
  ## the appearance settings offer as the UI's font (`loadUiFontFile` reads one, its bold and
  ## italic beside it). Looked through once (`again`: once more): the folders of `fontFolders`,
  ## the first face of each file, the upright one of a family before an italic, its 400 before
  ## another weight. None on a web page.
  if installedRead and not again: return installedList
  installedRead = true
  installedList.setLen(0)
  when not (defined(emscripten) or defined(js)):
    var best: Table[string, tuple[path: string; score: int]]
    for dir in fontFolders():
      if not dirExists(dir): continue
      for path in walkDirRec(dir):
        if path.splitFile.ext.toLowerAscii notin [".ttf", ".otf", ".ttc", ".otc"]: continue
        let faces = try: faceInfo(path) except CatchableError: @[]
        if faces.len == 0 or faces[0].symbol or faces[0].family.len == 0: continue
        let f = faces[0]
        # (how near the family's regular it is: upright, then its weight's distance from 400)
        let score = (if f.italic: 10_000 else: 0) + abs(f.weight - 400)
        let was = best.getOrDefault(f.family, ("", high(int)))
        if score < was.score: best[f.family] = (path, score)
    for fam, b in best: installedList.add (fam, b.path)
    installedList.sort(proc (a, b: InstalledFont): int = cmpIgnoreCase(a.family, b.family))
  installedList

proc readSystemFont(): bool =
  ## (the system's font into the font from a file's faces: `gfx`'s `loadSystemFont`)
  var f = systemFontFiles()
  if f.regular.len == 0: return false
  # (0.99.46: Glass's and Lumen's titles in the semibold, as iOS's and Windows 11's)
  systemSemibold = uiLook in {lookGlass, lookLumen}
  when defined(windows):
    if systemSemibold and not f.variable:
      let dir = f.regular.parentDir
      if f.regular.extractFilename == "segoeui.ttf" and fileExists(dir / "seguisb.ttf"):
        f.bold = dir / "seguisb.ttf"
        f.boldItalic = firstFile([dir / "seguisbi.ttf", f.boldItalic])
  try:
    # (0.99.21: the files mapped from the disk -- the system's pages, shared with every program
    # that draws in them --, not read into this one's memory: `fontFileBytes`)
    let data = fontFileBytes(f.regular)
    let family = fontFamily(data)          # (its names alone: no outline read, 0.99.22)
    if f.variable and data.size > 0:
      setUiFontVariable(data, 400.0, if systemSemibold: 600.0 else: 700.0)
    else:
      proc style(p: string): FontBytes = (if p.len > 0: fontFileBytes(p) else: nil)
      setUiFontFile(data, style(f.bold), style(f.italic), style(f.boldItalic))
    systemFontNameNow = if family.len > 0: family else: f.regular.splitFile.name
    systemFontFileNow = f.regular
    true
  except CatchableError:
    systemFontNameNow = ""
    systemFontFileNow = ""
    false

loadSystemFont = readSystemFont

proc useAppFont*() =
  ## The app's own font (built in with `-d:retroAppFont`) as the UI's;
  ## nothing when there is none. Apps built so start with it (until the
  ## user chooses another in `appearanceSettings`).
  if hasAppFont():
    try: loadUiFontFile(appFontKey)
    except CatchableError: discard

# (0.99.42: the app's own font from the start -- a test's run, a script's, a snapshot's and an
# app with no look of its own kept never had it brought back (`restoreAppearance`): with
# -d:retroFonts=none their text was drawn with nothing, and Arabic measured before it came was
# known as not joined. The user's choice kept still comes over it.)
if hasAppFont(): useAppFont()

proc uiFontKey*(f: UiFont): string =
  ## The word settings keep font `f` as: "system", "sans", "serif", "mono", "file"
  ## (what `storeAppearance` writes; `uiFontOfKey` reads it back).
  case f
  of ufSans: "sans"
  of ufSerif: "serif"
  of ufMono: "mono"
  of ufFile: "file"
  of ufSystem: "system"

proc uiFontOfKey*(key: string; f: var UiFont): bool =
  ## The font `key` names (a word of `uiFontKey`, or one of before: "suhar", "w98",
  ## "retro", "smooth" and "opensans" are FreeSans now, "kawkab" and
  ## "fixedsys" FreeMono), into `f`; false for an unknown word or "file" (a
  ## font from a file: `loadUiFontFile`).
  case key
  of "sans", "suhar", "w98", "retro", "smooth", "opensans": f = ufSans
  of "serif": f = ufSerif
  of "mono", "kawkab", "fixedsys": f = ufMono
  of "system": f = ufSystem          # (0.92: the system's own; once before, FreeSans)
  else: return false
  true

proc recentFiles*(s: Settings; key = "recent"): seq[string] =
  ## The files last opened (or saved), the newest first (`addRecentFile`).
  for i in 1 .. 100:
    let p = s.getOrDefault(key & "." & $i, "")
    if p.len == 0: break
    result.add p

proc addRecentFile*(s: var Settings; path: string; keep = 10; key = "recent") =
  ## `path` first in the list of recent files (once), keeping `keep` (0:
  ## the list is cleared). Store `s` with `saveSettings`.
  var l = recentFiles(s, key)
  let i = l.find(path)
  if i >= 0: l.delete(i)
  if path.len > 0: l.insert(path, 0)
  if l.len > keep: l.setLen(max(0, keep))
  for i in 1 .. 100: s.del(key & "." & $i)
  for i, p in l: s[key & "." & $(i + 1)] = p

var followSystemContrast* = true
  ## The system's high contrast (Windows' High Contrast, macOS's and iOS's Increase Contrast,
  ## GNOME's High Contrast, Android's high contrast text, a browser's `prefers-contrast: more`)
  ## brings the High Contrast colors -- white on black, or black on white in a light system --
  ## over the colors the app kept, from the start and as the system's setting changes. They are
  ## not kept: the user's own colors come back once the system's setting is off, and colors the
  ## user chooses in the app meanwhile win. False (before `app`): the app's colors stay.

var
  contrastBrought = false   # (the system's high contrast brought colors: these)
  contrastTheme: Theme

proc bringContrast*(t: Theme) =
  ## (the system's high contrast colors put on, `followSystemContrast`: not kept as the user's)
  ui.theme = t
  contrastTheme = t
  contrastBrought = true
  invalidate()

proc contrastFollowed*(): bool =
  ## The colors now are the system's high contrast (`followSystemContrast`), not the user's.
  contrastBrought and ui.theme == contrastTheme

proc storeAppearance*(s: var Settings) =
  ## Puts the look the user chose (colors, sizes, font, the title bars'
  ## buttons) into `s`.
  let t = themeIndex()
  if t >= 0 and not contrastFollowed():
    s["look.colors"] = $t
    s["look.scheme"] = builtinThemes[t].name      # (by its name too: 0.87)
  s["look.size"] = $uiScale()
  # (the text's size: how much larger or smaller than the system's the user made it -- the
  # system's own followed as it changes, the user's step kept with it; 0.95)
  s.del("look.text")
  if textScale() != systemText: s["look.textstep"] = $(textScale() - systemText)
  else: s.del("look.textstep")
  s["look.smooth"] = $smoothScrolling
  s["look.more"] = $moreContrast
  s["look.buttons"] = $captionButtons
  s["look.look"] = $uiLook
  s["look.frosted"] = $frostedGlass
  s["look.glassfx"] = $glassEffect
  s["look.glasstint"] = $int(round(glassTint * 100))
  s["look.glasssolid"] = $glassSolid
  s["look.system"] = $systemColors
  s["look.controls"] = (case controlSizes()
                        of csAuto: "auto"
                        of csDesktop: "desktop"
                        of csTouch: "touch")
  s["look.hdtext"] = $hdText()
  s["look.icons"] = (case iconStyle()
                     of isAuto: "auto"
                     of isPixel: "pixel"
                     of isLine: "line")
  s["look.gpu"] = (case gpuMode()
                   of gmAuto: "auto"
                   of gmGpu: "gpu"
                   of gmCpu: "cpu")
  s["look.fade"] = $fadeScrolling
  s["look.font"] = uiFontKey(uiFont())
  s["look.fontv"] = "5"
  if uiFontPath.len > 0: s["look.fontfile"] = uiFontPath
  # (the text's edges kept only when not the system's choice)
  if subpixelText() != systemSubpixelText():
    s["look.textedges"] = (if subpixelText(): "sharp" else: "smooth")
  else: s.del("look.textedges")
  # (the window's frame is kept by the toolkit itself, for every app:
  # `chooseClassicFrame`; the key stores of before held it)
  s.del("look.frame")

proc restoreAppearance*(s: Settings) =
  ## Brings back the look `storeAppearance` stored -- none of it in a test's run (`setTestMode`).
  if testMode():
    # (0.99.4: a test's run -- nothing kept brought back; what the environment says only)
    themeFromEnv()
    return
  let t = keptScheme(s.getInt("look.colors", -1), s.getOrDefault("look.scheme", ""))
  if t in 0 .. builtinThemes.high:
    ui.theme = builtinThemes[t].theme
    invalidate()
  themeFromEnv()
  # ($RETRO_SCALE, when set, wins over what was kept -- as $RETRO_THEME does; a kiosk's layout
  # never changed by it, 0.99.4)
  if s.hasKey("look.size") and not existsEnv("RETRO_SCALE") and not kioskScreen():
    setUiScale(s.getInt("look.size", 100))
  if s.hasKey("look.textstep"): setTextScale(systemText + s.getInt("look.textstep", 0))
  elif s.getInt("look.text", 100) != 100: setTextScale(s.getInt("look.text", 100))  # (0.94's)
  if s.hasKey("look.smooth"): setSmoothScrolling(s.getBool("look.smooth", true))
  if s.hasKey("look.more"): moreContrast = s.getBool("look.more", false)
  case s.getOrDefault("look.buttons", "")
  of "win95": captionButtons = cbWin95
  of "win31": captionButtons = cbWin31
  else: discard
  case s.getOrDefault("look.look", "")
  of "classic": uiLook = lookClassic
  of "glass": uiLook = lookGlass
  of "gloss": uiLook = lookGloss
  of "harmony", "flat": uiLook = lookHarmony
  of "web": uiLook = lookWeb
  of "lumen": uiLook = lookLumen
  else: discard
  if s.hasKey("look.frosted"): frostedGlass = s.getBool("look.frosted", true)
  if s.hasKey("look.glassfx"): glassEffect = s.getBool("look.glassfx", true)
  if s.hasKey("look.glasstint"):
    glassTint = clamp((try: parseInt(s["look.glasstint"]) except ValueError: 50), 0, 100).float / 100
  if s.hasKey("look.glasssolid"): glassSolid = s.getBool("look.glasssolid", glassSolid)
  if s.hasKey("look.system"): systemColors = s.getBool("look.system", systemColors)
  if s.hasKey("look.fade"): fadeScrolling = s.getBool("look.fade", true)
  if not existsEnv("RETRO_TEXT"):
    case s.getOrDefault("look.textedges", "")
    of "sharp": setSubpixelText(true)
    of "smooth": setSubpixelText(false)
    else: discard
  # ($RETRO_CONTROLS and $RETRO_TOUCH, when set, win over what was kept)
  case (if sizesFromEnv().len > 0: "" else: s.getOrDefault("look.controls", ""))
  of "auto": setControlSizes(csAuto)
  of "desktop": setControlSizes(csDesktop)
  of "touch": setControlSizes(csTouch)
  else: discard
  if s.hasKey("look.hdtext"): setHdText(s.getBool("look.hdtext", true))
  case s.getOrDefault("look.icons", "")
  of "pixel": setIconStyle(isPixel)
  of "line": setIconStyle(isLine)
  of "auto": setIconStyle(isAuto)
  else: discard
  # ($RETRO_GPU, when set, wins over what was kept)
  case (if existsEnv("RETRO_GPU"): "" else: s.getOrDefault("look.gpu", ""))
  of "auto": setGpuMode(gmAuto)
  of "gpu": setGpuMode(gmGpu)
  of "cpu": setGpuMode(gmCpu)
  else: discard
  # (the frame a store of before kept: the user's choice, kept from now on
  # by the toolkit -- unless one was made since; $RETRO_FRAME wins)
  if not existsEnv("RETRO_FRAME") and keptFrame().len == 0:
    case s.getOrDefault("look.frame", "")
    of "classic": chooseClassicFrame(true)
    of "system": chooseClassicFrame(false)
    else: discard
  # (stored before FreeFont -- "look.fontv" under 3 -- a built-in font was
  # one of the old ones, gone now: the default again; stored before
  # Suhar -- under 4 -- FreeSans was the default; before the system's font -- under 5 --
  # Suhar was: the default now, the system's; Suhar chosen since is FreeSans, its Arabic
  # RetroSans's (0.95); a font from a file stays one)
  let font = s.getOrDefault("look.font", "")
  let fv = s.getInt("look.fontv", 0)
  let current = fv >= 3 and (font != "sans" or fv >= 4) and (font != "suhar" or fv >= 5)
  var uf: UiFont
  if font == "file":
    # (the font from a file: when it is still there)
    let p = s.getOrDefault("look.fontfile", "")
    if (p.len > 0 and fileExists(p)) or (p == appFontKey and hasAppFont()):
      try: loadUiFontFile(p)
      except CatchableError: discard
  elif font.len == 0 or not current:
    # (nothing chosen yet: the app's own font, when it has one, else the app's default --
    # the system's, unless the app chose another before it started)
    if hasAppFont() and font.len == 0: useAppFont()
    else: setUiFont(defaultUiFont)
  elif uiFontOfKey(font, uf):
    setUiFont(uf)

proc canOpenTerminal*(): bool =
  ## `openTerminal` can work here (a desktop).
  when androidApp or defined(ios): false else: true

proc openTerminal*(dir: string): bool {.discardable.} =
  ## Opens a terminal window in the folder `dir` (the system's own: on
  ## Linux $TERMINAL or the first of the usual ones there; Windows
  ## Terminal or the command prompt; macOS's Terminal). False when none
  ## could be started.
  when androidApp or defined(ios):
    false
  else:
    proc start(exe: string; args: openArray[string]): bool =
      try:
        let p = startProcess(exe, workingDir = dir, args = args, options = {poUsePath, poDaemon})
        p.close()
        true
      except OSError: false
    when defined(windows):
      if findExe("wt").len > 0 and start("wt", ["-d", dir]): return true
      start("cmd.exe", ["/c", "start", "cmd.exe", "/K", "cd /d \"" & dir & "\""])
    elif defined(macosx):
      start("open", ["-a", "Terminal", dir])
    else:
      var tried: seq[string]
      let own = getEnv("TERMINAL")
      if own.len > 0: tried.add own
      tried.add ["x-terminal-emulator", "gnome-terminal", "konsole", "xfce4-terminal",
                 "kitty", "alacritty", "wezterm", "foot", "tilix", "mate-terminal",
                 "lxterminal", "terminator", "xterm"]
      for t in tried:
        if findExe(t).len > 0:
          # (each starts in the working folder; gnome-terminal and konsole are told too)
          let args = case t
                     of "gnome-terminal", "mate-terminal", "xfce4-terminal", "tilix":
                       @["--working-directory=" & dir]
                     of "konsole": @["--workdir", dir]
                     else: @[]
          if start(t, args): return true
      false
