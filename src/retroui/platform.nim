## Platform services for apps: a folder for the app's files, small saved
## settings, opening links, and what kind of device this is.

import std/[os, tables, strutils, math, algorithm]
import uirelays/target   # (androidApp: an APK, not a program in Termux)
when not (androidApp or defined(ios)):
  import std/osproc
import uirelays/[services, input]
import core, gfx
from ttf import sfntOf, faceInfoData, faceInfo, FontBytes, fontFileBytes, fontFamily, parseFace, size
import fontdirs

export services.dataDir, services.openUrl, services.platformName,
       services.openFile, services.shareFile, services.places,
       services.storageAccess, services.requestStorageAccess,
       services.minimizeApp, services.maximizeWindow, services.windowMaximized,
       services.fullScreenWindow, services.windowFullScreen
export input.getClipboardText, input.putClipboardText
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
    writeFile(f & ".tmp", text)
    moveFile(f & ".tmp", f)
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
  appFontKey* = "builtin:" & (when appFontPath.len > 0: appFontPath.splitFile.name else: "")
    ## what `uiFontPath` says while the app's own font is the UI's

proc hasAppFont*(): bool = appFontRegular.len > 0
  ## The app was built with a font of its own (`-d:retroAppFont`).

proc loadUiFontFile*(path: string) =
  ## The font in `path` (a .ttf, or the first face of a .ttc; its bold,
  ## italic and bold italic beside it, when there are) as the UI's font
  ## (`ufFile`); `appFontKey`: the app's own font, built in. Raises
  ## `IOError` or `FontError`.
  if path == appFontKey and hasAppFont():
    setUiFontFile(appFontRegular, appFontBold, appFontItalic, appFontBoldItalic)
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

proc systemFontFiles*(): SystemFontFiles =
  ## Where this system's own font is, as its apps' text takes it: Windows' Segoe UI (Tahoma
  ## before it), macOS's San Francisco (Helvetica Neue before it), iOS's San Francisco, the
  ## Linux desktop's (GNOME's, KDE's, else fontconfig's "sans-serif"), Android's "sans-serif" --
  ## Roboto, or the maker's own (HarmonyOS Sans on a Huawei). All "" where none can be read: a
  ## web page (a browser gives a page no font file), or the files not where they should be.
  ## A font a phone maker's own settings put on (Samsung's, Xiaomi's) is not among them: an
  ## app can't read it.
  when defined(emscripten) or defined(js):
    discard
  elif defined(windows):
    let d = getEnv("WINDIR", "C:\\Windows") / "Fonts"
    if fileExists(d / "segoeui.ttf"):
      result = (d / "segoeui.ttf", firstFile([d / "segoeuib.ttf"]), firstFile([d / "segoeuii.ttf"]),
                firstFile([d / "segoeuiz.ttf"]), false)
    elif fileExists(d / "tahoma.ttf"):
      result = (d / "tahoma.ttf", firstFile([d / "tahomabd.ttf"]), "", "", false)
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
    # (Linux and the BSDs: the desktop's font -- GNOME's and its kin's, KDE's --, found by
    # fontconfig; Termux with no fontconfig: Android's)
    proc run(cmd: string): string =
      try:
        let (o, code) = execCmdEx(cmd, options = {poUsePath, poStdErrToStdOut})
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
    result = if found.regular.len == 0 and fileExists("/system/etc/fonts.xml"):
               androidFontFiles(["/system/etc/font_fallback.xml", "/system/etc/fonts.xml"],
                                @["/system/fonts", "/product/fonts", "/system/product/fonts"])
             else: found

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
  let f = systemFontFiles()
  if f.regular.len == 0: return false
  try:
    # (0.99.21: the files mapped from the disk -- the system's pages, shared with every program
    # that draws in them --, not read into this one's memory: `fontFileBytes`)
    let data = fontFileBytes(f.regular)
    let family = fontFamily(data)          # (its names alone: no outline read, 0.99.22)
    if f.variable and data.size > 0:
      setUiFontVariable(data, 400.0, 700.0)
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
  of "glass", "matte": uiLook = lookGlass   # (Matte: gone in 0.87, Glass instead)
  of "gloss": uiLook = lookGloss
  of "harmony", "flat": uiLook = lookHarmony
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
