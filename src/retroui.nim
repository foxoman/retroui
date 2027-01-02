## Retro Nim UI (`retroui`) -- a small, fast, dependency-free Windows 3.1
## style UI toolkit for business and desktop apps, one code base for
## Windows (GDI), macOS (Cocoa), Linux and BSD (X11, Wayland, or a screen
## with no desktop), Android, iOS and the web (WebAssembly).
##
## Immediate mode: write the UI as plain code that runs once per frame;
## widgets are procs bound to your own variables. `import retroui` brings
## everything:
##
## ================  ==========================================================
## Module            What it has
## ================  ==========================================================
## `core`            the frame loop, input, layout (rows, columns, adaptive)
## `widgets`         buttons, check boxes, fields, lists, menus, tabs, dialogs
## `business`        grids (with cell kinds), trees, dates, numbers, forms
## `extras`          switches, chips, cards, banners, settings rows, phone parts
## `morecontrols`    range slider, menu and split buttons, tags, autocomplete, knob, accordion
## `parts`           (0.99.44) button group, input group, one-time code, phone, multi-select, hover card,
##                   site menu, pressable, light-or-dark, masked picture, marker, status, carousel, step track
## `designmd`        (0.99.44) a design from a DESIGN.md -- awesome-design-md's -- as the Web look
## `records`         masked fields, record navigator, property and tree grids, wizards
## `desktop`         MDI windows, find and replace, hot keys, the About box
## `toolcustom`      Customize Toolbar: the user picks a tool bar's buttons
## `dock`            docked panels as Photoshop's: tabbed groups, icons, floating palettes
## `charts`          21 kinds of business chart, CSV tables, PNG export
## `planning`        kanban, Gantt, agenda, org chart, KPI tiles
## `dashboard`       cards as tall as their content, progress rings, number tiles, meters,
##                   trends, busy bars, notices; parts rising in, numbers counting up (0.99.32)
## `shellparts`      a sidebar, rows dragged into order in sections and folders, a command
##                   palette, a peek window: a browser's parts (0.99.32)
## `threadrow`       a thread's replies, set in and tied by lines, folded (0.99.47)
## `tableview`       a table the user sorts, groups, filters and arranges (0.99.49)
## `report`, `pdf`   reports from Nim or HTML templates; PDF; printing; preview
## `templates`       Mustache-style text templates
## `mapview`         a world map with values, markers and routes
## `view3d`          a 3D view of meshes and models
## `canvas2d`        the HTML5 Canvas 2D API: paths, gradients, text, pictures
## `htmlview`        HTML (a safe subset) and the system's web view
## `markdown`        Markdown views
## `mermaid`         Mermaid diagrams: flowcharts, sequence diagrams, pies, Gantt charts
## `media`           sound, video, animated GIFs; a player of the app's own (`audioPlayer`:
##                   volume, an equalizer), the device's music folders
## `native`          any API of the system: C libraries, Java, Objective-C, Win32
## `files`, `docfs`  folders, file jobs, the trash, other apps' documents
## `filewidgets`     file lists, previews, path and drive bars, the folder tree
## `imaging`, `zip`  PNG / JPEG / BMP pictures, zip archives
## `background`      work on worker threads (pictures, folders)
## `undo`            undo and redo of the app's own changes, "Save changes?"
## `pages`           pages one over another (Back), a list beside its details
## `typeforms`       forms and grids made from your own types (`formOf`, `gridOf`)
## `codeedit`        a code editor: line numbers, colors, find
## `uistrings`       an app's texts for translators (`retrokit strings`)
## `memwatch`        the device's memory; caches that let go when it runs short
## `thumbcache`      thumbnails of slow files kept on disk
## `platform`        settings, places, open / share, the clipboard, storage
## ================  ==========================================================
##
## Imported on their own (`import retroui/http`), as they bring a C library
## or a thread of their own:
##
## ================  ==========================================================
## `http`            web requests from any thread: WinHTTP, libcurl, Java
## `jobs`            any slow work on worker threads, its result in a later frame;
##                   `fetch` (with `http`)
## `netconn`         connections to a server with the system's TLS (STARTTLS too)
## `imap`, `smtp`    a mail account's folders and messages; sending through its server
## `mailsetup`       where an address's mail is: its IMAP and SMTP servers
## `oauth`           signing in in the system browser (OAuth 2.0, PKCE)
## `secrets`         tokens kept safe: DPAPI, the keychain, libsecret
## `db`              SQLite (compiled in) with full-text search
## `mime`            mail messages: reading, writing, charsets, addresses
## `richedit`        a rich text editor that reads and writes HTML
## `spell`           spelling (the system's checker, Hunspell) and AutoCorrect
## `mailimport`      mail brought in: Outlook Express (.dbx, .mbx), mbox, .eml
## `notify`          the system's notifications (and the unread count on the icon)
## `bgcheck`         a check the system runs while the app is closed (Android)
## `vault`, `rsa`    encryption with a password, RSA keys
## `tilemap`, `geo`  street maps from any service, places and routes
## `mvt`, `pmtiles`  vector tiles; PMTiles and MBTiles archives
## `gltf`            models from Blender and other tools (glTF, .blend)
## `capture`         the camera and the microphone
## `mediasession`    the system's media controls (lock screen, taskbar)
## `audiotags`       what a music file says: title, artist, album, cover, length, ReplayGain
##                   (MP3, FLAC, M4A, Ogg, Opus, WAV), read in Nim
## `sign`, `msix`    signatures (JAR, Authenticode, time stamps), MSIX packages
## `macapp`          macOS bundles signed ad hoc, .icns, iOS archives
## `buildjobs`       how hard a build pushes the computer: C compilers as the memory
##                   allows (at most four in Termux), a build stopped half way told
## `system`          the system's features in one API: share, the place, speech,
##                   the device, starting with the computer (docs/system.md)
## `update`          updates inside the app: a signed update file (Ed25519), the
##                   download checked, installed (retrokit update-key, update-sign)
## `xmpp`            chat (XMPP: contacts, rooms, files, history; a WebSocket in a page)
## ================  ==========================================================
##
## .. code-block:: nim
##   import retroui
##   var name = "World"
##   app "Hello", 320, 120:
##     row([60, -1]):
##       label "&Name:"
##       edit name
##     if button("&Greet", isDefault = true): echo "Hello, ", name

import retroui/[core, widgets, business, extras, icons, nerdicons, pixelicons, platform, files,
                imaging, background, textfile, memwatch, thumbcache, systemfiles]
export core, widgets, business, extras, icons, nerdicons, pixelicons, platform, files, imaging,
       background, textfile, memwatch, thumbcache, systemfiles
import retroui/[desktop, native, uistrings, commandhud, mobile, modern, nif, persist, appstate,
                powerwatch, morecontrols, envread, parts, toolcustom]
export desktop, native, uistrings, commandhud, mobile, modern, nif, persist, appstate, powerwatch,
       morecontrols, envread, parts, toolcustom

import retroui/uirelays/target   # (androidApp)
import std/macros as umbrellaMacros

macro umbrella(names: varargs[untyped]): untyped =
  ## (the modules `names` of the kit imported and given on, but those `-d:retroWithout` names)
  result = newStmtList()
  for n in names:
    if leftOut($n): continue
    result.add nnkImportStmt.newTree(infix(ident"retroui", "/", n))
    result.add nnkExportStmt.newTree(n)

umbrella(markdown, mermaid, docfs, zip, filewidgets, charts, records, planning, view3d, mapview, htmlview,
         media, report, pdf, templates, canvas2d, dock, undo, pages, typeforms, codeedit, lorem,
         dashboard, shellparts, designmd, threadrow, tableview)
when not defined(retroLean):
  # (0.99.45: the inspector and the script driver are the maker's and the tests' -- a build for the
  # store, `retrokit small --lean`, leaves them out; an app that drives itself imports
  # retroui/drive)
  import retroui/[inspect, drive]
  export inspect, drive
  when defined(retroCheck): import retroui/checkrun as kitCheckRun   # (`retrokit check`'s run, 0.99.48)

when not (defined(emscripten) or defined(retroTiny)):
  import retroui/emojifont     # (0.99.50: emoji in the system's colors)
  export emojifont
when defined(macosx) and not defined(ios):
  import retroui/macmenu       # (the menus in the system's menu bar)
  export macmenu

# (0.99.4: `retrokit run --live` keeps the kit's own state across its runs -- the scrolls, the
# fields, the focus --: retroui/keep, nothing done in a program run any other way; not exported:
# an app imports retroui/keep for `keep`)
import retroui/keep as kitkeep
when defined(retroOwnMain):
  import retroui/ownmain       # (`retrokit tiny`: the program's own `main`, 0.99.48)
when defined(retroHot):
  import retroui/hotreload     # (`retrokit run --hot`: the frame loaded again in the running window)

import std/[macros, os, locks]
when androidApp: from retroui/uirelays/input import interruptWaitEvent
from retroui/uirelays/services import systemCall, dataDir
from retroui/uirelays/exits import letGoOfCaught
from retroui/ttf import fontCacheDir

var appLook = ""   # (the settings `app`'s `look` keeps the look in)
var caughtBefore: ref Exception    # (the one the app was opened for, in an `except` branch: an error's window)

proc keepLook*(name: string) =
  ## Stores the look the user chose (`storeAppearance`) in the settings
  ## `name`, its other keys kept.
  var s = loadSettings(name)
  storeAppearance(s)
  saveSettings(name, s)

var contrastAsked = false        # (the system's high contrast is asked as the app goes)
var contrastSeen = false         # (Apple's Increase Contrast, as last seen: followed as it changes)

proc systemTextOf(p: SystemPrefs): int =
  ## (the system's text size, percent -- not read where the system's font is not either: a
  ## program drawn without a window, the tests: the same pictures on every computer)
  if systemFontOff: 100 else: clamp(int(p.textScale * 100 + 0.5), 50, 300)

proc followSystemText() =
  ## (the system's text size changed while the app runs -- the person in Settings, the app in
  ## the background --: the text follows, larger or smaller by as much as the user made the
  ## app's own; asked every 10 seconds at most, as the other settings -- 0.95)
  let now = systemTextOf(systemPrefs())
  if now == systemText: return
  let step = textScale() - systemText      # (the user's own: larger or smaller than the system's)
  systemText = now
  setTextScale(now + step)

proc followContrast(start: bool) =
  ## (`followSystemContrast`: the High Contrast colors while the system's setting is on, the
  ## user's back when it goes off)
  if not followSystemContrast or envSet("RETRO_THEME"): return
  when defined(macosx) or defined(ios):
    # (Apple's Increase Contrast -- iOS's Darker Colors --: the look's own colors, firmer, not
    # another scheme: `moreContrast` as the setting goes on and off, 0.95)
    let sys = systemPrefs().highContrast
    if start or sys != contrastSeen:
      if sys or not start: moreContrast = sys
      contrastSeen = sys
      invalidate()
  else:
    let on = contrastFollowed()
    if not (start or on or contrastAsked): return
    if not on and themeIndex() < 0: return           # (a theme of the app's own stays)
    if systemPrefs().highContrast:
      # (black, or white in a light system -- and, where the colors follow the system, as it goes)
      let t = if on and not systemColors: ui.theme
              elif systemDarkMode() or (not on and themeIsDark(ui.theme)): HighContrast
              else: HighContrastWhite
      if not on or ui.theme != t: bringContrast(t)
    elif on:
      # (the setting off: the colors kept, else the look's own, as light or dark as the system)
      let back = if appLook.len > 0:
                   (let k = loadSettings(appLook); keptScheme(k.getInt("look.colors", -1),
                                                              k.getOrDefault("look.scheme", "")))
                 else: -1
      let (l, d) = lookSchemes(uiLook)
      ui.theme = if back in 0 .. builtinThemes.high: builtinThemes[back].theme
                 elif systemDarkMode(): d else: l
      invalidate()

var pairOf: tuple[on, follow, dark: bool; light, darkT: Theme]
  ## (0.99.34: the app's two schemes -- `schemePair`)

proc followPair() =
  ## (the pair's scheme now: the system's light or dark, or the app's choice -- one cross-fade)
  if not pairOf.on or envSet("RETRO_THEME"): return
  let want = if pairOf.follow: systemDarkMode() else: pairOf.dark
  if pairOf.follow and systemLookPending(): wakeIn(100)   # (0.99.43: an answer on its way)
  let t = if want: pairOf.darkT else: pairOf.light
  if ui.theme != t:
    fadeToTheme(t)
    invalidate()

proc schemePair*(light, dark: Theme; followSystem = true; useDark = false) =
  ## (0.99.34) The app's own two schemes (`harmonyScheme`'s, say): the kit shows the light or the
  ## dark one as the system is now -- and changes over with a cross-fade (`fadeToTheme`) as the
  ## system does, the app comparing nothing --, or, `followSystem` false, the dark one when
  ## `useDark`. Call it before `app` (its first frame in the right one), and again when the user's
  ## choice changes: called each frame it makes nothing. Over `systemColors`; $RETRO_THEME wins.
  ##
  ## .. code-block:: nim
  ##   schemePair(scheme(false), scheme(true), followSystem = mode == 0, useDark = mode == 2)
  pairOf = (true, followSystem, useDark, light, dark)
  followPair()

var
  widgetAsks: seq[tuple[key: string; w, h: int; draw: proc () {.closure.}]]
    ## (0.99.34: `homeWidgetPicture`s asked from another thread: drawn by the frames' thread)
  widgetLock: Lock
  framesThread = -1
initLock(widgetLock)

proc widgetPictureNow(key: string; w, h: int; draw: proc () {.closure.}): bool =
  ## (drawn here, in the scheme the system's light or dark asks -- the app's pair's, else the
  ## look's --, written beside the app's files and given to the widget)
  let was = ui.theme
  let dark = systemDarkMode()
  ui.theme = if pairOf.on: (if dark: pairOf.darkT else: pairOf.light)
             elif dark: lookSchemes(uiLook).dark
             else: lookSchemes(uiLook).light
  var pic: Bitmap
  try: pic = pictureOf(rect(0, 0, max(1, w), max(1, h)), draw)
  finally: ui.theme = was
  if pic == nil: return false
  let path = dataDir("widget") / ("retro-widget-" & key & ".png")
  try: writeFile(path, encodePng(pic))
  except IOError, OSError: return false
  when androidApp: systemCall("homeWidgetPicture", path) == "1"
  else: false

proc homeWidgetPicture*(key: string; w, h: int; draw: proc () {.closure.}): bool {.discardable.} =
  ## (0.99.34) The app's widget on the home screen (Android, `retroapk --widget`) as a picture the
  ## kit draws: `draw` lays out its controls -- a `ringProgress`, a `trendChart`, text -- in a
  ## picture of `w` x `h` (logical pixels) off the screen, in the app's light or dark scheme as the
  ## system is (`schemePair`'s), and the widget shows it over all of it (a tap opens the app). Any
  ## thread: from `onServiceTick`, a background check, the boot; asked off the frames' thread while
  ## the app's window runs, it is drawn by its next frame. `homeWidget` shows words and buttons
  ## again. False where there is no widget (iOS: not here).
  ##
  ## .. code-block:: nim
  ##   homeWidgetPicture("memory", 160, 160, proc () =
  ##     discard ringProgress(used, 0, 100, size = 140, caption = "in use"))
  when androidApp:
    when compileOption("threads"):
      if ui.running and framesThread >= 0 and getThreadId() != framesThread:
        withLock widgetLock: widgetAsks.add (key, w, h, draw)
        interruptWaitEvent()
        return true
    widgetPictureNow(key, w, h, draw)
  else:
    discard (key, w, h, draw)
    false

# (0.99.43: back in front -- from the background, the window focused again --: the system's light or
# dark asked anew in the frame that brings, not the answer kept from before; Jamra's look stayed
# the old one until touched after 5 seconds)
backHooks.add askSystemLookAgain

when androidApp: beginFrameHooks.add proc () {.nimcall.} =
  ## (the frames' thread known; the pictures asked from others drawn here)
  when compileOption("threads"):
    framesThread = getThreadId()
    var asks: seq[tuple[key: string; w, h: int; draw: proc () {.closure.}]]
    {.cast(gcsafe).}:
      withLock widgetLock: swap(asks, widgetAsks)
    for a in asks: discard widgetPictureNow(a.key, a.w, a.h, a.draw)

proc followSystemColors*() =
  ## With `systemColors` (Android's and iOS's default): the look's own colors, light or dark as
  ## the system is now -- `openApp` and `appFrameDone` call it (the system asked every 5 seconds
  ## at most). A theme of the app's own, or $RETRO_THEME, stays. The system's high contrast is
  ## followed too (`followSystemContrast`). (0.99.34) An app's `schemePair`: its two, as above.
  followContrast(false)
  if contrastFollowed(): return
  if pairOf.on:
    followPair()
    return
  if not systemColors or themeIndex() < 0 or envSet("RETRO_THEME"): return
  # (a scheme as dark as the system stays -- Gloss Onyx in a dark system; else the look's own)
  let dark = systemDarkMode()
  if systemLookPending(): wakeIn(100)           # (0.99.43: its answer on its way: taken in a frame)
  if themeIsDark(ui.theme) == dark: return
  let (l, d) = lookSchemes(uiLook)
  fadeToTheme(if dark: d else: l)               # (the system went light or dark: a cross-fade)
  invalidate()

proc openApp*(title: string; w, h: int; theme = ui.theme; frame = wfAsBuilt;
              userFrame = true; gpu = gpuMode(); zoom = 0; scale = 0;
              font = uiFont(); id = ""; icon = ""; look = ""; resizable = true;
              version = ""; captionIcon = false; captionAlign = caCenter;
              captionStyle = TextStyle(); caption = true;
              unifiedOn = core.unifiedOn;
              readIcon: proc (png: string; sizes: openArray[int]): seq[uint32] {.nimcall.} = windowIconFromPng) =
  ## `app`'s start: opens the window with `app`'s options, which are the
  ## same by name (see `app` for each and its default). For an app that runs
  ## its own frame loop instead of `app`'s block:
  ##
  ## ```nim
  ## openApp("Hello", 320, 120, look = "hello")
  ## while beginFrame():
  ##   captionBar()
  ##   label "Hello"
  ##   endFrame()
  ##   appFrameDone()
  ## closeApp()
  ## ```
  caughtBefore = getCurrentException()
  if id.len > 0: appIdent = id
  if version.len > 0: reportedVersion = version
  userFrameChoice = userFrame
  core.unifiedOn = unifiedOn
  if frame != wfAsBuilt: setWindowFrame(frame)
  if gpu != gpuMode(): setGpuMode(gpu)
  if font != uiFont(): setUiFont(font)
  if scale > 0: setUiScale(scale)
  if not resizable: setResizable(false)
  if icon.len > 0 and readIcon != nil:
    # (0.99.59: X11's windows alone take it from the program; elsewhere it is made if a title bar shows it)
    when androidApp or defined(ios) or defined(macosx) or defined(windows) or defined(wasm):
      windowIconLater = (icon, readIcon)
    else: windowIcon = readIcon(icon, [16, 24, 32, 48, 64, 128])
  core.captionIcon = captionIcon
  core.captionAlign = captionAlign
  core.captionStyle = captionStyle
  if not caption: setTitleBar(false)
  if fontCacheDir.len == 0: fontCacheDir = cacheFolder("retro-fonts")   # (CFF fonts made once: 0.97)
  if systemKept.len == 0: systemKept = fontCacheDir / "system-prefs.txt"  # (0.99.44)
  startApp(title, w, h, theme, zoom)
  # (0.99.47: `RETRO_LOOK=lumen` tries a look in its own colors, not in 3.1's -- where the app has no
  # scheme of its own)
  if envSet("RETRO_LOOK") and not envSet("RETRO_THEME") and uiLook != lookClassic and ui.theme == Classic:
    ui.theme = lookSchemes(uiLook).light
  # (0.99.44: `RETRO_DESIGN=DESIGN.md` -- a design from a DESIGN.md tried on the app, `useDesignMd`)
  when declared(useDesignMd) and not defined(retroLean):       # (left out: `-d:retroWithout=designmd`; the maker's)
    let designFile = getEnv("RETRO_DESIGN")
    if designFile.len > 0 and fileExists(designFile):
      try: useDesignMd(readFile(designFile)) except IOError: discard
  # (the system's settings for every app: less movement, larger text --
  # what the user chose in the app's own look, below, comes over them)
  let sp = systemPrefs()
  if sp.reduceMotion: setSmoothScrolling(false)
  if sp.reduceTransparency: glassSolid = true
  if titleButtons == standardTitleButtons and sp.titleButtons != default(TitleButtons):
    titleButtons = sp.titleButtons     # (0.99.47: where the desktop has them)
  # (the system's text size, smaller too -- iOS's and Android's go both ways --, 0.95)
  systemText = systemTextOf(sp)
  if systemText != 100: setTextScale(systemText)
  appLook = look
  if look.len > 0:
    restoreAppearance(loadSettings(look))
  # (high contrast asked of the system: its colors from the first frame, and followed as it
  # changes on phones and in a browser -- elsewhere asked again only while they are on)
  contrastAsked = systemColors or defined(wasm)
  followContrast(true)
  followSystemColors()           # (a phone in its dark theme: dark from the first frame)
  discard lookChanged()          # (what was brought back is no change)

proc setLook*(look: UiLook) =
  ## Switch to `look` now, in its own colors (`lookSchemes`), as light or dark as the colors
  ## were -- or, with `systemColors`, as the system is. `uiLook` and the colors change together,
  ## and the next frame is drawn in them; the user's choice of look is not touched (`app`'s
  ## `look` keeps only what the user changes).
  uiLook = look
  let (l, d) = lookSchemes(look)
  let dark = if systemColors and not envSet("RETRO_THEME"): systemDarkMode()
             else: themeIsDark(ui.theme)
  ui.theme = if dark: d else: l
  invalidate()

proc setLook*(look: UiLook; dark: bool) =
  ## Switch to `look` now in its dark colors or its light ones, whatever the system's are: the
  ## colors no longer follow the system (`systemColors` false) -- an app that chose them.
  systemColors = false
  uiLook = look
  let (l, d) = lookSchemes(look)
  ui.theme = if dark: d else: l
  invalidate()

proc appFrameDone*() =
  ## Called after each of `app`'s frames: keeps the look (the `look`
  ## settings of `openApp`) when the user changed it in the frame; the colors light or dark as
  ## the system is (`followSystemColors`).
  if appLook.len > 0 and lookChanged(): keepLook(appLook)
  followSystemColors()
  followSystemText()
  letGoOfCaught(caughtBefore)

proc closeApp*() =
  ## `app`'s end: the look kept (`look`), the window closed.
  ## Not from inside a frame, whose window would be gone under it: `quitApp()` ends the app from a button.
  if appLook.len > 0: keepLook(appLook)
  stopApp()

proc neverStopped*(): bool {.inline.} = false
  ## (`app`'s, in a tiny build)

macro app*(args: varargs[untyped]): untyped =
  ## Opens a window and runs the block once per frame until it is closed
  ## (a phone's app takes the whole screen):
  ##
  ## .. code-block:: nim
  ##   app "Hello", 320, 120:                 # title, width, height
  ##     label "Hello"
  ##   app "Hello", 320, 120, Dark:           # in a theme
  ##     label "Hello"
  ##   const ledgerIcon = staticRead("ledger.png")
  ##   app "Ledger", 900, 600, frame = wfClassic, look = "ledger",
  ##       icon = ledgerIcon:
  ##     label "Hello"
  ##
  ## The options, by name, all optional:
  ##
  ## - `theme`: the colors (`builtinThemes`, or your own `Theme`)
  ## - `frame`: the window's frame on desktops -- `wfAsBuilt` (what
  ##   `-d:retroFrame` built in: the system's unless it says classic),
  ##   `wfSystem`, `wfClassic` (Windows 3.1's, drawn by the app), `wfUnified` (0.99.47: the app's
  ##   own top bar in the title bar's place, the window's buttons on it)
  ## - `unifiedOn`: on which desktops `wfUnified` is done -- `{dsMacos, dsWindows, dsLinux}`, all
  ##   three, the default --; the others keep the system's title bar
  ## - `userFrame`: the user may switch the frame -- the 3.1 frame's
  ##   control menu, Windows' system menu, `appearanceSettings` -- and the
  ##   choice is kept (true, the default); false keeps the app's
  ## - `gpu`: `gmAuto` (the GPU when it is a real one), `gmGpu`, `gmCpu`
  ## - `zoom`: whole-pixel magnification (0: the display's own scale)
  ## - `scale`: the size of everything in percent (0: as kept or 100)
  ## - `font`: the UI's font (`UiFont`)
  ## - `id`: the app's name for what the toolkit keeps for it (the frame the
  ##   user chose, the fault log): the title without its version when ""
  ## - `icon`: the window's picture, a PNG's bytes (a `const` of `staticRead`)
  ## - `look`: the settings to keep the look in (`appearanceSettings`'s
  ##   colors, sizes, font...): brought back at the start, kept as it changes
  ## - `resizable`: the user may size and maximize the window (true, the
  ##   default); false keeps the size the app gave it -- no sizing border,
  ##   no maximize button, no size grip on the 3.1 frame (`setResizable`)
  ## - `version`: the app's version, for the report of a fault (shown at the
  ##   next start, before any About box gave it)
  ## - `captionIcon`, `captionAlign`, `captionStyle`: the title bar the app
  ##   draws (the 3.1 frame's, a phone's) with the app's `icon` before its
  ##   title, the title at the left (`caLeft`), in a style of its own
  ##   (`style(bold = true, serif = true, size = 1.4)`: the bar grows)
  ## - `caption`: a phone's and a tablet's title bar of the kit's (true, the
  ##   default); false: none, the app's own top (`setTitleBar`, 0.99.38)
  ##
  ## The block's `let`s and `var`s are each frame's own (0.99.14): a closure made in it -- given to
  ## `runWhenStill`, kept as a callback -- keeps those it uses, as in any proc. (At a module's top
  ## level the block runs as a proc of its own each frame; before 0.99.14 its names were the
  ## module's, gone as each frame ended.)
  ##
  ## $RETRO_FRAME, $RETRO_GPU, $RETRO_SCALE, $RETRO_THEME, $RETRO_SIZE and
  ## $RETRO_ZOOM win over them, for tests and screenshots. $RETRO_WINDOW=1
  ## (`retrokit run --window`) opens the app as a window in its 3.1 frame,
  ## in the middle of a desktop the toolkit draws, where the screen has no
  ## window manager (Termux:X11).
  if args.len < 4 or args[^1].kind notin {nnkStmtList, nnkStmtListExpr}:
    error("app: a title, a width, a height, options by name, then the block " &
          "(app \"Hello\", 320, 120: ...)", args)
  let body = args[^1]
  var start = newCall(bindSym"openApp")
  var pictured = args.len > 12                   # (an icon by its place: the twelfth)
  for i in 0 ..< args.len - 1:
    start.add args[i]
    if args[i].kind == nnkExprEqExpr and args[i][0].eqIdent("icon"): pictured = true
  # (0.99.48: a tiny program with no picture for its window carries no reader of pictures)
  when defined(retroTiny):
    if not pictured: start.add newTree(nnkExprEqExpr, ident"readIcon", newNilLit())
  let beginF = bindSym"beginFrame"
  let caption = bindSym"captionBar"
  # (0.99.47: the screen that tells of a crash the time before is not in the tiny build)
  let stoppedNow = when defined(retroTiny): bindSym"neverStopped" else: bindSym"stoppedScreen"
  let endF = bindSym"endFrame"
  let done = bindSym"appFrameDone"
  let close = bindSym"closeApp"
  when defined(wasm):
    # (a browser page runs the frames: the block is one of them)
    let frames = bindSym"webFrames"
    let running = bindSym"appRunning"
    result = quote do:
      `start`
      `frames`(proc () =
        if `beginF`():
          `caption`()
          if not `stoppedNow`():
            `body`
          `endF`()
          `done`()
        if not `running`(): `close`())
  elif defined(retroHot):
    # (0.99.8, `retrokit run --hot`: the block a frame of its own, the newest library's run in its
    # place; a library's own start opens no second window -- retroui/hotreload)
    let hotF = bindSym"hotFrame"
    let hotNow = bindSym"hotLoading"
    let hotEnd = bindSym"hotStop"
    result = quote do:
      proc retroHotView() {.exportc: "retroHotView", cdecl.} =
        `caption`()
        if not `stoppedNow`():
          `body`
      if `hotNow`(): `hotEnd`()
      `start`
      while `beginF`():
        `hotF`(retroHotView)
        `endF`()
        `done`()
      `close`()
  else:
    # (0.99.14: at a module's top level the block's `let`s and `var`s were the module's globals,
    # destroyed as each frame ended -- a closure that used one (`runWhenStill`, a callback) read
    # nil after it. There the block is a proc of its own, run each frame: its names a frame's
    # own, kept by the closures that use them. Inside a proc they already are.)
    let frameBody = genSym(nskProc, "appBlock")
    let inner = body.copyNimTree
    result = quote do:
      `start`
      when compiles((block: return)):
        while `beginF`():
          `caption`()
          if not `stoppedNow`():
            `body`
          `endF`()
          `done`()
      else:
        proc `frameBody`() =
          `inner`
        while `beginF`():
          `caption`()
          if not `stoppedNow`():
            `frameBody`()
          `endF`()
          `done`()
      `close`()
