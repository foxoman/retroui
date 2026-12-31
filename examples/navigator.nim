## Retro Navigator: a web browser in the manner of 1995's -- the tool bar
## with its labels, the Location box, the directory buttons, a logo that
## moves while a page loads, the key in the status bar, bookmarks, the Go
## menu -- around the system's own engine (WebView2, WKWebView, WebKitGTK,
## Android's WebView), so today's web works in it: sign-ins, maps, video.
## And what a browser has now: tabs (shown when there are two), ads and
## trackers blocked before they are fetched, secure connections, links
## loaded ahead, tabs that sleep, videos full screen or in a window of
## their own, the Location box suggesting the pages visited, the zoom in the
## status bar, screenshots marked up with Retro Board's tools, browsing data
## cleared. Pages in their own look (Modern), in 1995's type and colors
## (Classic), or as the HTML alone (Plain), with 3.1's scroll bars. Where
## the system has no engine it shows its own pages and opens the others in
## the browser. View > Summary sums up the page with an AI service of your
## own -- this device's own model sends nothing anywhere (Options > AI
## Connector).
##
## 0.7 (Retro Nim UI 0.99.32), what a tablet's browser has now, in the same
## 1995 dress: the tabs down a sidebar (View > Tabs Sidebar, F9) -- dragged
## into order, their pictures on its second page --, two tabs side by side
## (View > Split View, Ctrl+\), the command palette (Ctrl+K: tabs, history,
## bookmarks and commands found together), a link looked at in a window over
## the page before it is opened (a long press or a right click on it: Peek),
## tabs asleep woken where they were, find in page counted, a page's new
## window as a tab, and the engine chosen (Options > Web Engine): the
## system's, or GeckoView where the app is built with retro_geckoview
## (`-d:navigatorGecko`; Android, arm64).
##
##   nimble navigator     (or: nim c -r -d:release examples/navigator.nim;
##                         Linux and BSD: libwebkit2gtk-4.1 installed)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, json, math, hashes]
import retroui, retroui/[aiconnect, aichat, modelstore, jobs, devicemodel]
from retroui/system import revealFile   # (Downloads: Show in Folder)
import navigator/[places, pages, markup]
when defined(navigatorGecko): import retro_geckoview   # (GeckoView: Options > Web Engine)

const
  NavigatorVersion = "0.8.2"
  SleepAfter = 5 * 60_000                          # a tab not seen this long sleeps (ms)
  IconPng = staticRead("assets/navigator-icon.png")
  Directory = [("&Welcome", "about:welcome"),
               ("Wh&at's New", "https://github.com/foxoman/retroui/blob/main/CHANGELOG.md"),
               ("Net &Search", ""),                # (the search engine's home)
               ("Net Di&rectory", "https://www.wikipedia.org"),
               ("Handboo&k", "about:handbook"),
               ("Sof&tware", "https://github.com/foxoman/retroui")]

type
  Tab = object
    ## A tab: a page and its own `webView`.
    key: string                       # its `webView`'s
    asked: string                     # the address the page was given
    nextGo: string                    # (given again next frame: see `go`)
    location: string                  # the Location box, while it is shown
    typed: bool                       # something was typed in it, not gone to yet
    trail: seq[string]                # Retro Navigator's own pages before this one: the
                                      # engine keeps none of them to go back to
    shown, title: string              # the page shown, as the Location box says it
    loading: bool
    progress: int
    canBack, canForward: bool
    zoom: float
    blocked: int                      # ads and trackers kept off this page (by the script)
    kept: int                         # ... and by the engine, before they were fetched
    seen: int                         # (`ui.now` it was last shown)
    asleep: bool                      # its view was let go (`sleepTabs`)
    private: bool                     # its pages kept out of the history and the session

var
  prefs = loadSettings(SettingsName)
  marks = bookmarks(prefs)
  session: seq[Place]                 # this session's pages, the last first (the Go menu)
  tabList: seq[Tab]
  cur = 0                             # the tab shown
  lastCur = -1
  made = 0                            # (tabs made: their keys)
  closedTabs: seq[string]             # the pages of the tabs closed, the last last
  menuTab = 0                         # (the tab whose menu is open)
  locId: Id                           # (the Location box's id, from the frame before)
  locHad = false                      # (it had the focus the frame before)
  locFresh = true                     # (the next press in it chooses the whole address)
  native = true                       # the system's engine shows the pages
  status = ""
  shields = shieldsOf(prefs)
  shieldJs = ""                       # (the script the tabs were made with)
  shieldSig = ""                      # (and with what: that script, the block list)
  sleepTabs = prefs.getOrDefault("sleepTabs", "on") == "on"
  look = lookOf(prefs)
  classicBars = prefs.getOrDefault("scrollBars", "on") == "on"   # 3.1's scroll bars on pages
  lookEdit = ord(look)
  barsEdit = classicBars
  history: seq[Place]                 # the pages visited, the last first (kept)
  userHosts: seq[string]              # the sites of the block list imported
  importOpen = false
  importPath = ""
  colorsNow: array[11, Color]         # (the window's colors the look was made in)
  pageFull, userFull = false          # a page's element full screen; the window's (F11)
  mk: Markup                          # the screenshot being marked up
  shotWait = 0                        # (`ui.now` a picture of the page was asked for)
  shotBefore: Bitmap
  showToolbar = prefs.getOrDefault("toolbar", "on") != "off"
  showLocation = prefs.getOrDefault("location", "on") != "off"
  showDirectory = prefs.getOrDefault("directory", "on") != "off"
  showAbout, showPrefs, showMarks, showSource, showClear, openDlg = false
  showExtensions = false                           # (0.8: GeckoView's extensions)
  extAddress = ""                                  # ... an .xpi's address to put in
  extSel = 0
  prefTab = 0                         # Preferences: General, Appearance, Security, Network
  homeEdit = ""
  searchSel = searchOf(prefs)
  shieldEdit = shields
  sleepEdit = sleepTabs
  allowedEdit: seq[string]
  allowedSel = 0
  clearPages, clearSites = true
  markSel = 0
  source = ""
  sourceAsk, findAsk = 0
  finder = FindState()
  picked = ""
  showHistory, showDownloads, showReader = false
  historyFind = ""
  historySel = 0
  downloads: seq[WebDownload]         # this session's downloads, the last last (Ctrl+J)
  downloadSel = 0
  readerAsk = 0                       # (the Reader's script)
  summaryAsk = 0                      # (View > Summary: the page's text asked for)
  summaryJob: Job[HttpResponse]       # (... and the service asked about it)
  summary = ""                        # the page's summary, or why there is none
  showSummary, showAi, showModels = false
  navAi: AiSettings                   # (Options > AI Connector: the service)
  navAiLoaded = false
  reader = ""                         # the page as the Reader shows it (HTML)
  # (0.7) the sidebar of tabs and its pictures, two tabs side by side, the command palette, a link
  # peeked at, the engine
  showSide = prefs.getOrDefault("sidebar", "off") == "on"
  sideW = 240
  sidePage = 0
  sideRows: seq[SortRow]
  sideSel = 0
  sideOf = Hash(-1)
  splitOn = false
  splitPos = 440
  paletteOpen = false
  paletteQuery = ""
  paletteItems: seq[PaletteItem]
  peekOpen, peekWhole = false
  peekUrl = ""
  menuLink = ""                       # (the link a page's long press or right click was on)
  engineName = prefs.getOrDefault("engine", "system")
  # (0.8: GeckoView's tracking protection: 0 off, 1 standard, 2 strict)
  trackLevel = clamp((try: parseInt(prefs.getOrDefault("tracking", "1")) except ValueError: 1), 0, 2)

proc historyFile(): string = dataDir(SettingsName) / "history.txt"
proc blockFile(): string = dataDir(SettingsName) / "blocklist.txt"

try: history = readHistory(readFile(historyFile()))
except CatchableError: discard
try: userHosts = parseBlockList(readFile(blockFile()))
except CatchableError: discard

proc keepHistory() =
  try: writeWhole(historyFile(), historyText(history))
  except CatchableError: discard

proc css(c: Color): string = "#" & toHex(c.r.int, 2) & toHex(c.g.int, 2) & toHex(c.b.int, 2)

proc themeColors(): array[11, Color] =
  let th = ui.theme
  [th.face, th.light, th.shadow, th.frame, th.text, th.field, th.fieldText, th.scroll, th.link,
   th.select, th.selectText]

proc lookColors(): LookColors =
  let c = themeColors()
  LookColors(face: css(c[0]), light: css(c[1]), shadow: css(c[2]), frame: css(c[3]),
             text: css(c[4]), field: css(c[5]), fieldText: css(c[6]), scroll: css(c[7]),
             link: css(c[8]), select: css(c[9]), selectText: css(c[10]),
             dark: c[0].r.int + c[0].g.int + c[0].b.int < 3 * 110)

let
  welcomePage = "html:" & welcomeHtml
  handbookPage = "html:" & handbookHtml

proc pageFor(url: string): string =
  ## What the engine is given for `url`: Retro Navigator's own pages as their HTML (made once).
  if url == "about:welcome": welcomePage
  elif url == "about:handbook": handbookPage
  else: url

template t: untyped = tabList[cur]

proc pageOf(i: int): lent string =
  ## (the page tab `i` shows, as it is kept: our own pages' HTML, else the address asked)
  if tabList[i].asked == "about:welcome": return welcomePage
  if tabList[i].asked == "about:handbook": return handbookPage
  tabList[i].asked

proc go(t: var Tab; url: string; secure = true) =
  ## Shows `url` in `t` (an address, or "about:welcome" and "about:handbook");
  ## over https when the shield asks for it (`secure`: an address typed with
  ## "http://" is not).
  var u = url.strip
  if u.len == 0: return
  if secure and shHttps in shields: u = secureUrl(u)
  t.location = u
  t.typed = false
  status = ""
  if ui.focus == locId: ui.focus = 0
  if t.shown.startsWith("about:") and t.shown != "about:blank" and t.shown != u:
    t.trail.add t.shown
    if t.trail.len > 50: t.trail.delete(0)
  if pageFor(u) != pageFor(t.asked): t.asked = u
  elif t.shown == u: webReload(t.key)           # (that page now: again)
  else:
    # (the engine went on from it: given again, through a blank page)
    t.asked = "about:blank"
    t.nextGo = u

proc goBack(t: var Tab) =
  ## The page before: the engine's, else the last of Retro Navigator's own.
  if t.canBack: webGoBack(t.key)
  elif t.trail.len > 0:
    let p = t.trail.pop()
    let n = t.trail.len
    t.go(p)
    t.trail.setLen(n)                         # (not this page on it again)

proc closeTab(i: int)

proc newTab(url: string; behind = false; private = false; key = "") =
  ## A tab at the end with `url`, shown (or not: `behind`; it loads when it
  ## is first shown). A `private` one keeps its pages out of the history,
  ## the Go menu and the Location box's suggestions. `key`: the page the engine made for a window
  ## another page opened (`WebEvent.windowKeys`): a sign-in's window tells that page when it is done.
  inc made
  # (the kit's random input -- tools/soak.sh -- keeps opening tabs: eight at
  # most then, the first closed, so its memory says what a leak would)
  if smokeOn() and tabList.len >= 8: closeTab(0)
  var n = Tab(key: (if key.len > 0: key else: "page" & $made), zoom: 1.0, progress: 100, seen: ui.now, private: private)
  if private: webProfile(n.key, "private", private = true)   # (where the engine keeps them apart)
  webStartScript(n.key, shieldJs)
  webScrollBars(n.key, classicBars)       # (the page's own scroll bar: the kit's)
  n.go(url)
  tabList.add n
  if not behind: cur = tabList.high

proc remake(t: var Tab) =
  ## Lets `t`'s view go: it is made again with the page it showed when it is
  ## next shown (with the shield's script then; its Back is lost).
  if t.shown.len > 0 and t.shown != "about:blank":
    t.asked = t.shown
    t.nextGo = ""
  webClose(t.key)
  t.loading = false
  t.canBack = false
  t.canForward = false
  if t.zoom != 1.0: webZoom(t.key, t.zoom)

proc applyShields() =
  ## The shield's and the look's script for every tab, and the engine's
  ## block list: the tabs made with others are made again.
  colorsNow = themeColors()
  let js = startScript(shields, adsAllowedOf(prefs)) & lookScript(look, lookColors(), classicBars)
  let sig = js & "\n" & $userHosts.len
  if sig == shieldSig: return
  let first = shieldSig.len == 0
  shieldSig = sig
  shieldJs = js
  if shBlockAds in shields: webBlockList(@AdHosts & userHosts, AdPatterns, adsAllowedOf(prefs))
  else: webBlockList([])
  for x in tabList.mitems:
    if not first: x.remake()
    webStartScript(x.key, js)
    webScrollBars(x.key, classicBars)

proc closeTab(i: int) =
  ## Closes tab `i` (not the last one).
  if tabList.len < 2 or i notin 0 .. tabList.high: return
  let gone = tabList[i]
  if gone.shown.len > 0 and gone.shown != "about:blank" and not gone.private:
    closedTabs.add gone.shown
    if closedTabs.len > 20: closedTabs.delete(0)
  webClose(gone.key)
  webStartScript(gone.key, "")
  webScrollBars(gone.key, false)
  tabList.delete(i)
  if i < cur or cur > tabList.high: dec cur

proc tabName(x: Tab): string =
  ## A tab's label: its page's title, else its host (a private one marked).
  let u = if x.shown.len > 0 and x.shown != "about:blank": x.shown else: x.asked
  if x.private: "(Private) " & (if x.title.len > 0: x.title elif hostOf(u).len > 0: hostOf(u)
                                else: "New Tab")
  elif x.title.len > 0: x.title
  elif x.loading and x.shown.len == 0: "Loading..."
  elif hostOf(u).len > 0: hostOf(u)
  elif u.len > 0 and u != "about:blank": u
  else: "New Tab"

proc keepPrefs() =
  ## Keeps the preferences and the bookmarks (with the look the file holds).
  var s = loadSettings(SettingsName)
  s["toolbar"] = (if showToolbar: "on" else: "off")
  s["location"] = (if showLocation: "on" else: "off")
  s["directory"] = (if showDirectory: "on" else: "off")
  s["home"] = homeOf(prefs)
  s["search"] = $searchOf(prefs)
  s.setShields(shields)
  s["sleepTabs"] = (if sleepTabs: "on" else: "off")
  s["look"] = $look
  s["scrollBars"] = (if classicBars: "on" else: "off")
  s["sidebar"] = (if showSide: "on" else: "off")
  s["engine"] = engineName
  s["tracking"] = $trackLevel
  s["adsAllowed"] = adsAllowedOf(prefs).join(" ")
  s.setBookmarks(marks)
  saveSettings(SettingsName, s)
  prefs = s

proc addMark() =
  if t.shown.len == 0 or t.shown == "about:blank": return
  let name = if t.title.len > 0: t.title else: t.shown
  if marks.addBookmark(Place(title: name, url: t.shown)):
    keepPrefs()
    status = "Bookmark added: " & name
  else: status = "This page is in the bookmarks already"

proc findInPage(backwards = false) =
  ## The next match of the find bar's text on the page: the engine's own, its matches counted
  ## (0.7), where it has it; else the page's `window.find`.
  if finder.what.len == 0:
    finder.open = true
    return
  if wcFind in webCapabilities():
    webFind(t.key, finder.what, not backwards)
    return
  findAsk = webRun(t.key, "window.find(" & $(%finder.what) & "," & $finder.matchCase & "," &
                          $backwards & ",true)")

proc setZoom(z: float) =
  t.zoom = clamp(round(z * 100) / 100, 0.5, 3.0)
  webZoom(t.key, t.zoom)

proc openPrefs(tab: int) =
  ## Preferences, at its tab `tab`.
  homeEdit = homeOf(prefs)
  searchSel = searchOf(prefs)
  shieldEdit = shields
  sleepEdit = sleepTabs
  lookEdit = ord(look)
  barsEdit = classicBars
  allowedEdit = adsAllowedOf(prefs)
  allowedSel = 0
  prefTab = tab
  showPrefs = true

proc shieldBox(label: string; x: Shield) =
  ## A check box for what the shield does, in Preferences.
  var on = x in shieldEdit
  if checkbox(label, on):
    if on: shieldEdit.incl x else: shieldEdit.excl x

proc clearData() =
  ## Clear Browsing Data: the pages visited (and every tab's Back), and what
  ## sites keep.
  if clearPages:
    session.setLen(0)
    history.setLen(0)
    keepHistory()
    closedTabs.setLen(0)
    for x in tabList.mitems:
      x.trail.setLen(0)
      x.remake()
  if clearSites: webClearData()
  status = "Browsing data cleared"

proc lookBarW(): int =
  ## (the width of the look switch in the tool bar)
  for n in LookShort: result += labelWidth(n) + dp(20)

proc setLook(l: PageLook) =
  ## Pages in look `l` from now on (the tabs made again).
  if l == look: return
  look = l
  keepPrefs()
  applyShields()

# (the Reader: the page's article -- its headings, paragraphs, lists,
# quotes, code -- as plain HTML, its own styles and scripts left behind)
const ReaderJs =
  "(function(){var r=document.querySelector('article')||document.querySelector('main')||" &
  "document.querySelector('[role=main]');if(!r){var b=null,m=0;document.querySelectorAll('p')" &
  ".forEach(function(p){var e=p.parentElement,n=e.innerText.length;if(n>m){m=n;b=e;}});" &
  "r=b||document.body;}var x=function(s){return s.replace(/&/g,'&amp;').replace(/</g,'&lt;');};" &
  "var o='<h1>'+x(document.title)+'</h1>';r.querySelectorAll('h1,h2,h3,h4,p,li,blockquote,pre')" &
  ".forEach(function(e){var t=e.tagName.toLowerCase(),s=e.innerText.trim();if(!s)return;" &
  "if(t=='li')o+='<p>&bull; '+x(s)+'</p>';else o+='<'+t+'>'+x(s)+'</'+t+'>';});return o;})()"

proc loadNavAi() =
  if not navAiLoaded:
    navAi = loadAiSettings(SettingsName)
    navAiLoaded = true

proc askSummary() =
  ## View > Summary: the page's article asked of the page (the Reader's script), then summed up
  ## by the AI service (none set: Options > AI Connector first).
  loadNavAi()
  if not navAi.connected:
    showAi = true
    status = "Set an AI service first (this device's own model sends nothing anywhere)"
    return
  summary = ""
  showSummary = true
  summaryAsk = webRun(t.key, ReaderJs)

const PopOut = "(function(){var v=null,best=-1;document.querySelectorAll('video').forEach(function(x){" &
  "var s=(x.paused?0:1e9)+x.clientWidth*x.clientHeight;if(s>best){best=s;v=x}});if(!v)return 'none';" &
  "if(document.pictureInPictureElement){document.exitPictureInPicture();return 'back'}" &
  "if(v.webkitSupportsPresentationMode&&v.webkitSupportsPresentationMode('picture-in-picture')){" &
  "v.webkitSetPresentationMode(v.webkitPresentationMode==='picture-in-picture'?'inline':'picture-in-picture');" &
  "return 'window'}" &
  "if(document.pictureInPictureEnabled&&v.requestPictureInPicture){v.requestPictureInPicture();return 'window'}" &
  "var f=v.requestFullscreen||v.webkitRequestFullscreen||v.webkitEnterFullscreen;if(f){f.call(v);return 'full'}" &
  "return 'none'})()"
  ## (the page's video -- the one playing, else the largest -- in a window
  ## of its own, where the engine has one; else full screen)

var popAsk = 0

proc takeShot() =
  ## A picture of the page, to mark up (it comes in a moment).
  shotBefore = webSnapshot(t.key)
  webSnapshotNow(t.key)
  shotWait = ui.now

proc logo(r: Rect; moving: bool) =
  ## Retro Navigator's logo, at the right of the tool bar: a planet with its
  ## ring in the night; while a page loads a comet goes round it and the
  ## stars twinkle. (The art is its own, drawn here.)
  let s = max(1, dp(1))
  fill(r, color(0, 0, 48))
  box(r, ui.theme.frame)
  const stars = [(0.14, 0.18), (0.82, 0.14), (0.30, 0.84), (0.88, 0.72), (0.56, 0.10),
                 (0.10, 0.62), (0.70, 0.88)]
  for i, (sx, sy) in stars:
    let lit = moving and (ui.now div 160 + i) mod 3 == 0
    fill(rect(r.x + int(sx * float(r.w)), r.y + int(sy * float(r.h)), s, s),
         if lit: color(255, 240, 128) else: color(200, 210, 255))
  let d = min(r.w, r.h) * 44 div 100
  let p = rect(r.x + (r.w - d) div 2, r.y + (r.h - d) div 2, d, d)
  roundRect(p, d / 2, color(0, 128, 192))
  let hd = max(2, d * 2 div 5)
  roundRect(rect(p.x + d div 5, p.y + d div 6, hd, hd), hd / 2, color(127, 212, 255))
  for k in 0 ..< s:
    line(p.x - d div 3, p.y + d * 2 div 3 + k, p.x + d + d div 3, p.y + d div 3 + k,
         color(255, 208, 64))
  # the comet: still at the top right, or going round
  let a = if moving: float(ui.now mod 1400) / 1400 * TAU else: -PI / 4
  let rx = float(r.w) * 0.38
  let ry = float(r.h) * 0.36
  let cx = float(r.x + r.w div 2)
  let cy = float(r.y + r.h div 2)
  for k in countdown(3, 1):
    let b = a - 0.22 * float(k)
    let fade = uint8(255 - k * 55)
    fill(rect(int(cx + cos(b) * rx), int(cy + sin(b) * ry), s, s), color(fade, fade, 160))
  fill(rect(int(cx + cos(a) * rx) - s, int(cy + sin(a) * ry) - s, 3 * s, 3 * s),
       color(255, 236, 140))
  if moving: wakeIn(60)

var zoomPct = 100                       # (the status bar's zoom box)

# (0.99.20: what is made from the state, kept until it changes -- a frame at rest makes nothing)
var
  titleOf = "\0"                        # (the page title the window's title was made from)
  hostFrom = "\0"                       # (the address the host was read from)
  hostNow: string
  suggOf: Hash                          # (what the Location box's suggestions were made from)
  suggKept: seq[string]
  tabsOf: Hash                          # (the tabs' labels')
  tabLabels, tabGlyphs: seq[string]
  barOf: Hash                           # (the status bar's)
  barFirst: string
  barParts: seq[string]
  barWs: seq[int]

setToolbarLook(blTextBelow)

useWebEngine(engineName)              # (0.7: the engine chosen, for the tabs made from here)
# (0.8.1: each tab a web process of its own -- a tab asleep lets its process go, and its memory with
# it; pages sharing one keep it while one of them is awake)
webShareProcess = false
when defined(navigatorGecko): geckoTracking(GeckoTracking(trackLevel))
# (0.8: Navigator's own keys even while a page has the keyboard -- the page has Esc and the rest)
webAppKeys(["Ctrl+L", "Ctrl+K", "F9", "Ctrl+T", "Ctrl+W", "Ctrl+Shift+T", "Ctrl+Shift+N", "Ctrl+\\",
            "Ctrl+F", "F3", "F5", "F11", "Ctrl+D", "Ctrl+H", "Ctrl+J", "Ctrl+O", "Ctrl+P", "Ctrl+Shift+S",
            "Alt+Left", "Alt+Right", "Alt+Home", "Ctrl+Alt+R", "Ctrl+Shift+Delete"])

var
  links0: seq[tuple[url, key: string]]   # (0.7: the new windows the page asked for: tabs, made after; the key of
                                      # the page the engine made for each, its opener known, "" none)
  findCurrent, findTotal = 0          # (find in page's matches, as the engine counts them)

proc sideContent() =
  ## (0.7) The sidebar: the tabs -- dragged into order, a click shows one, its x closes it --, and,
  ## swiped to its second page, their pictures.
  sidebarSwipe(sidePage, 2)
  if sidePage == 0:
    # (its rows made again when the tabs changed)
    var k = hash(tabList.len)
    for x in tabList: k = k !& hash(tabName(x)) !& hash(x.asleep) !& hash(x.private)
    if k != sideOf:
      sideOf = k
      sideRows.setLen(0)
      sideRows.add SortRow(title: "Tabs", section: true)
      for x in tabList:
        sideRows.add SortRow(title: tabName(x), glyph: (if x.private: nfEyeSlash elif x.asleep: nfMoon else: nfGlobe),
                             key: x.key)
    sideSel = cur + 1
    let e = sortableList(sideRows, sideSel, closable = true, key = "navigator:tabs")
    if e.clicked > 0: cur = e.clicked - 1
    if e.closed > 0: closeTab(e.closed - 1)
    if e.moved >= 0:
      # (the tabs in the rows' new order, the one shown followed)
      var order: seq[Tab]
      let shownKey = t.key
      for r in sideRows:
        for x in tabList:
          if x.key == r.key and r.key.len > 0: order.add x
      if order.len == tabList.len:
        tabList = order
        for i, x in tabList:
          if x.key == shownKey: cur = i
      sideOf = Hash(-1)
    if button("&New Tab"): newTab(homeOf(prefs))
  else:
    # (each tab's picture: asked as this page shows, drawn as it comes)
    label "Tabs at a glance", bold = true
    for i, x in tabList:
      if i != cur and ui.frameNo mod 120 == 0: webSnapshotNow(x.key)
      let pic = webSnapshot(x.key)
      let r = place(0, dp(96), fill = true)
      if pic != nil: drawBitmap(r, pic)
      else:
        fill(r, ui.theme.field)
        box(r, ui.theme.shadow)
      text(r.x + dp(4), r.y + r.h - FontH - dp(2), tabName(x), ui.theme.text)
      if control(idOfLabel("navigator:thumb", x.key), r, arButton, tabName(x)).clicked: cur = i

# (0.8.2: the system's engine started as the window opens -- its thread, its web process --: the
# first page waited 3.9 s once for it, cold)
if webEngine != weKit: warmWebEngine()

app "Retro Navigator", 900, 680, id = SettingsName, look = SettingsName, icon = IconPng,
    version = NavigatorVersion:
  if themeColors() != colorsNow: applyShields()   # (the first frame, and a theme changed)
  if tabList.len == 0: newTab(homeOf(prefs))
  cur = clamp(cur, 0, tabList.high)
  if cur != lastCur:                         # (another tab: its own status)
    lastCur = cur
    status = ""
  if t.title != titleOf:
    titleOf = t.title
    setTitle((if t.title.len > 0: t.title & " - " else: "") & "Retro Navigator")
  if t.shown != hostFrom:
    hostFrom = t.shown
    hostNow = hostOf(t.shown)
  template host: untyped = hostNow
  let adsHere = adsAllowedOn(prefs, host)
  let chrome = not pageFull                  # (a video full screen: the page alone)
  let bars = chrome and not userFull and not mk.open

  if chrome: menubar:
    menu "&File":
      if menuItem("New &Tab", "Ctrl+T"): newTab(homeOf(prefs))
      if menuItem("New &Private Tab", "Ctrl+Shift+N"): newTab(homeOf(prefs), private = true)
      if menuItem("Open &Location...", "Ctrl+L"): ui.focus = locId
      if menuItem("&Open File...", "Ctrl+O"): openDlg = true
      if menuItem("Take a &Screenshot...", "Ctrl+Shift+S", enabled = native and not mk.open):
        takeShot()
      menuSeparator()
      if menuItem("&Close Tab", "Ctrl+W", enabled = tabList.len > 1): closeTab(cur)
      if menuItem("&Reopen Closed Tab", "Ctrl+Shift+T", enabled = closedTabs.len > 0):
        newTab(closedTabs.pop())
      menuSeparator()
      if menuItem("&Print...", "Ctrl+P", enabled = native): webPrint(t.key)
      menuSeparator()
      if menuItem("E&xit"): quitApp()
    menu "&Edit":
      if menuItem("&Find...", "Ctrl+F"): finder.open = true
      if menuItem("Find A&gain", "F3", enabled = finder.what.len > 0): findInPage()
    menu "&View":
      if menuItem("&Reload", "F5"): webReload(t.key)
      if menuItem("&Stop Loading", "Esc", enabled = t.loading): webStop(t.key)
      menuSeparator()
      if menuItem("&Larger", "Ctrl++", enabled = native and t.zoom < 3.0): setZoom(t.zoom + 0.1)
      if menuItem("S&maller", "Ctrl+-", enabled = native and t.zoom > 0.5): setZoom(t.zoom - 0.1)
      if menuItem("&Actual Size", "Ctrl+0", enabled = t.zoom != 1.0): setZoom(1.0)
      menuSeparator()
      submenu "Page Loo&k":
        for l in PageLook:
          if menuItem(LookNames[l], checked = look == l): setLook(l)
      if menuItem("3.1 Scroll &Bars on Pages", checked = classicBars):
        classicBars = not classicBars
        keepPrefs()
        applyShields()
      menuSeparator()
      if menuItem("&Full Screen", "F11", checked = userFull):
        userFull = not userFull
        fullScreenWindow(userFull or pageFull)
      if menuItem("&Pop Out Video", enabled = native): popAsk = webRun(t.key, PopOut)
      if menuItem("&Reader", "Ctrl+Alt+R", enabled = native and t.shown.len > 0):
        readerAsk = webRun(t.key, ReaderJs)
      if menuItem("S&ummary", enabled = native and t.shown.len > 0): askSummary()
      menuSeparator()
      if menuItem("Tabs Side&bar", "F9", checked = showSide):
        showSide = not showSide
        keepPrefs()
      if menuItem("Split &View", "Ctrl+\\", checked = splitOn, enabled = tabList.len > 1): splitOn = not splitOn
      if menuItem("Command &Palette...", "Ctrl+K"): (paletteOpen = true; paletteQuery = "")
      menuSeparator()
      if menuItem("Document So&urce", enabled = native):
        sourceAsk = webRun(t.key, "document.documentElement.outerHTML")
    menu "&Go":
      if menuItem("&Back", "Alt+Left", enabled = t.canBack or t.trail.len > 0): t.goBack()
      if menuItem("&Forward", "Alt+Right", enabled = t.canForward): webGoForward(t.key)
      if menuItem("&Home", "Alt+Home"): t.go(homeOf(prefs))
      if menuItem("&Stop Loading", "Esc", enabled = t.loading): webStop(t.key)
      menuSeparator()
      if menuItem("&History...", "Ctrl+H"): (showHistory = true; historyFind = ""; historySel = 0)
      if menuItem("&Downloads...", "Ctrl+J"): showDownloads = true
      if session.len > 0: menuSeparator()
      for i, p in session:
        let name = (if p.title.len > 0: p.title else: p.url).replace("&", "&&")
        if menuItem((if i < 10: "&" & $((i + 1) mod 10) & " " else: "") & name): t.go(p.url)
    menu "&Bookmarks":
      if menuItem("&Add Bookmark", "Ctrl+D", enabled = t.shown.len > 0): addMark()
      if menuItem("&View Bookmarks..."):
        markSel = 0
        showMarks = true
      if marks.len > 0: menuSeparator()
      for m in marks:
        if menuItem(m.title.replace("&", "&&")): t.go(m.url)
    menu "&Options":
      if menuItem("&General Preferences..."): openPrefs(0)
      if menuItem("&Appearance..."): openPrefs(1)
      if menuItem("&Security Preferences..."): openPrefs(2)
      if menuItem("&Network Preferences..."): openPrefs(3)
      if menuItem("AI Co&nnector..."): showAi = true
      submenu "Web &Engine":
        # (the system's, or GeckoView where the app has it: tabs opened from now on)
        for name in webEngineNames():
          let label = if name == "gecko": "&GeckoView" else: "&System"
          if menuItem(label, checked = (if engineName == "system": name == "system" else: name == engineName)):
            engineName = name
            useWebEngine(name)
            keepPrefs()
            for x in tabList.mitems: x.remake()
        when defined(navigatorGecko):
          # (0.8: GeckoView's own -- how much of the trackers it keeps out, its extensions)
          if engineName == "gecko":
            menuSeparator()
            for (lvl, label) in [(0, "Tracking Protection &Off"), (1, "Tracking Protection &Standard"),
                                 (2, "Tracking Protection S&trict")]:
              if menuItem(label, checked = trackLevel == lvl):
                trackLevel = lvl
                geckoTracking(GeckoTracking(lvl))
                keepPrefs()
            if menuItem("E&xtensions..."): showExtensions = true
      menuSeparator()
      if menuItem("Allow Ads on This S&ite", checked = adsHere,
                  enabled = shBlockAds in shields and host.len > 0):
        prefs.allowAds(host, not adsHere)
        keepPrefs()
        applyShields()
      if menuItem("Clear Browsing &Data...", "Ctrl+Shift+Delete"): showClear = true
      menuSeparator()
      if menuItem("Show &Toolbar", checked = showToolbar):
        showToolbar = not showToolbar
        keepPrefs()
      if menuItem("Show &Location", checked = showLocation):
        showLocation = not showLocation
        keepPrefs()
      if menuItem("Show &Directory Buttons", checked = showDirectory):
        showDirectory = not showDirectory
        keepPrefs()
    menu "&Directory":
      for (name, url) in Directory:
        if menuItem(name): t.go(if url.len > 0: url else: Searches[searchOf(prefs)][2])
    menu "&Help":
      if menuItem("&Handbook"): t.go("about:handbook")
      menuSeparator()
      if menuItem("&About Retro Navigator..."): showAbout = true

  if showToolbar and bars:
    toolbar:
      if barButton(pxBack, "Back", "Back (Alt+Left)", enabled = t.canBack or t.trail.len > 0):
        t.goBack()
      if barButton(pxForward, "Forward", "Forward (Alt+Right)", enabled = t.canForward):
        webGoForward(t.key)
      if barButton(pxHome, "Home", "Home (Alt+Home)"): t.go(homeOf(prefs))
      toolSeparator()
      if barButton(pxRefresh, "Reload", "Reload (F5)"): webReload(t.key)
      if barButton(pxOpen, "Open", "Open a file (Ctrl+O)"): openDlg = true
      if barButton(pxPrint, "Print", "Print (Ctrl+P)", enabled = native): webPrint(t.key)
      if barButton(pxCamera, "Picture", "A screenshot to mark up (Ctrl+Shift+S)",
                   enabled = native and not mk.open): takeShot()
      if barButton(pxSearch, "Find", "Find on this page (Ctrl+F)"): finder.open = true
      toolSeparator()
      if barButton(pxStop, "Stop", "Stop loading (Esc)", enabled = t.loading): webStop(t.key)
      # the page's look, a switch (where there is room: else View > Page Look)
      let lw = CtrlH + FontH + dp(5) - 6
      if native and available() > lookBarW() + lw + dp(24):
        toolSeparator()
        var sel = ord(look)
        if segmented(LookShort, sel): setLook(PageLook(sel))
        tooltip(keptText(look, LookNames[look].replace("&", "")))
      # the logo, at the right: it moves while a page loads; a click goes home
      if available() > lw + dp(8):
        space(available() - lw)
        let r = place(lw, lw)
        let hit = interact(idOf("logo"), r, focusable = false)
        if accessOn: accessNode(arButton, "Home", id = idOf("logo"), r = r)
        logo(r, t.loading)
        if hit.hover and canHover(): ui.tip = "Home"
        if hit.clicked: t.go(homeOf(prefs))

  # (the window's own keys, before the Location box takes them)
  if hotkeyPressed("Ctrl+T"): newTab(homeOf(prefs))
  if hotkeyPressed("Ctrl+Shift+N"): newTab(homeOf(prefs), private = true)
  if hotkeyPressed("Ctrl+H"): (showHistory = true; historyFind = ""; historySel = 0)
  if hotkeyPressed("Ctrl+J"): showDownloads = true
  if hotkeyPressed("Ctrl+Alt+R") and native and t.shown.len > 0: readerAsk = webRun(t.key, ReaderJs)
  if hotkeyPressed("Ctrl+W"): closeTab(cur)
  if hotkeyPressed("Ctrl+Shift+T") and closedTabs.len > 0: newTab(closedTabs.pop())
  if hotkeyPressed("Ctrl+Shift+Delete"): showClear = true
  if hotkeyPressed("Ctrl+Shift+S") and native and not mk.open: takeShot()
  if hotkeyPressed("F9"):
    showSide = not showSide
    keepPrefs()
  if hotkeyPressed("Ctrl+\\") and tabList.len > 1: splitOn = not splitOn
  if hotkeyPressed("Ctrl+K"): (paletteOpen = true; paletteQuery = "")
  if hotkeyPressed("F11"):
    userFull = not userFull
    fullScreenWindow(userFull or pageFull)

  if showLocation and bars:
    # (it suggests the pages visited and the bookmarks as it is typed in)
    if ui.focus == locId:
      let k = hash(history.len) !& hash(marks.len) !& (if history.len > 0: hash(history[0].url) else: 0) !&
              (if marks.len > 0: hash(marks[^1].url) else: 0)
      if k != suggOf or suggKept.len == 0:
        suggOf = k
        suggKept = suggestions(history, marks)
    elif suggKept.len > 0: suggKept.setLen(0)
    template sugg: untyped = suggKept
    var picked = false
    row([76, -1]):
      label "Locat&ion:"
      # (Enter with no list open goes there: not the whole list opened)
      if ui.focus == locId and state(locId - 31).aux == 0 and keyHit(KeyEnter): picked = true
      if comboEdit(t.location, sugg):
        t.typed = true
        if (ui.key == KeyEnter or ui.pressed or ui.released) and t.location in sugg: picked = true
      locId = ui.lastId                    # (its field's: the box's own id is 31 less)
      # (0.99.42: the address all chosen as the box takes the focus, and at the first press in it
      # after -- a click, a tap -- as every browser's: what is typed takes its place; a second
      # press puts the caret. On a phone the address typed went after "about:welcome", the engine
      # was given "about:welcomeexample.com", a page it has not, and the welcome page stayed)
      let pressedIn = (ui.pressed or ui.released) and mouseIn(ui.lastRect)
      if ui.focus != locId or not locHad: locFresh = true
      if ui.focus == locId and not t.typed and (not locHad or (locFresh and pressedIn)):
        var st = state(locId)
        st.anchor = 0
        st.caret = t.location.len
        state(locId) = st
        ui.redraw = true
        if pressedIn and ui.released: locFresh = false
      locHad = ui.focus == locId
    if picked or (ui.focus == locId and keyHit(KeyEnter)):
      # (typed with "http://": gone to as it is)
      t.go(locationUrl(t.location, Searches[searchOf(prefs)][1]),
           secure = not t.location.strip.toLowerAscii.startsWith("http://"))
    elif ui.focus == locId and t.typed and keyHit(KeyEsc):
      t.location = t.shown                   # (Esc: what was typed let go)
      t.typed = false
  if showDirectory and bars and not isCompact():
    row:
      for (name, url) in Directory:
        if button(name): t.go(if url.len > 0: url else: Searches[searchOf(prefs)][2])

  # the tabs, when there are two or more (in the sidebar instead, when it shows)
  if tabList.len > 1 and bars and not showSide:
    var k = hash(tabList.len)
    for i in 0 ..< tabList.len:
      template x: untyped = tabList[i]
      k = k !& hash(x.title) !& hash(x.shown) !& hash(x.asked) !& hash(x.loading) !& hash(x.private)
    if k != tabsOf:
      tabsOf = k
      tabLabels.setLen(0)
      tabGlyphs.setLen(0)
      for x in tabList:
        tabLabels.add tabName(x)
        tabGlyphs.add(if x.loading: pxHourglass else: "")
    let te = tabStrip(tabLabels, cur, tabGlyphs, look = tlDocument)
    if te.added: newTab(homeOf(prefs))
    if te.closed >= 0: closeTab(te.closed)
    if te.moved.a >= 0 and te.moved.b in 0 .. tabList.high:
      let m = tabList[te.moved.a]
      tabList.delete(te.moved.a)
      tabList.insert(m, te.moved.b)
      if cur == te.moved.a: cur = te.moved.b
      elif cur == te.moved.b: cur = te.moved.a
    if te.menu >= 0: menuTab = te.menu
    contextMenu:                             # a tab's menu (right click, long press)
      let i = clamp(menuTab, 0, tabList.high)
      if menuItem("&New Tab", "Ctrl+T"): newTab(homeOf(prefs))
      if menuItem("&Duplicate Tab"):
        newTab(if tabList[i].shown.len > 0: tabList[i].shown else: tabList[i].asked)
      if menuItem("Put to &Sleep", enabled = i != cur and not tabList[i].asleep and
                  wcSuspend in webCapabilities()):
        # (0.7: its memory given back now; shown again, it wakes where it was)
        webSuspend(tabList[i].key)
        tabList[i].asleep = true
      menuSeparator()
      if menuItem("&Close Tab", "Ctrl+W"): closeTab(i)
      if menuItem("Close &Other Tabs"):
        let keep = tabList[i].key
        for j in countdown(tabList.high, 0):
          if tabList[j].key != keep: closeTab(j)
        cur = 0
    cur = clamp(cur, 0, tabList.high)

  if chrome and not mk.open:
    let fe = findBar(finder)
    if fe.next: findInPage()
    if fe.prev: findInPage(backwards = true)

  # the status bar: what happens, what the shield kept off, the key (whole:
  # https), how much is loaded, the zoom
  if chrome:
    # (made again when what it says changed)
    let bk = hash(mk.open) !& hash(mk.status) !& hash(status) !& hash(t.loading) !& hash(t.shown) !&
             hash(t.asked) !& hash(native) !& hash(shBlockAds in shields) !& hash(adsHere) !&
             hash(t.blocked + t.kept) !& hash(t.progress) !& hash(FontH) !& hash(findCurrent) !&
             hash(findTotal) !& hash(finder.open) !& hash(isCompact())
    if bk != barOf or barWs.len == 0:
      barOf = bk
      barFirst = if mk.open and mk.status.len > 0: mk.status
                 elif mk.open: "Draw on the picture with the tools above; Save Picture keeps it"
                 elif status.len > 0: status
                 elif finder.open and findTotal > 0: "Match " & $findCurrent & " of " & $findTotal
                 elif t.loading: "Loading " & (if t.shown.len > 0: t.shown else: t.asked) & "..."
                 elif not native: "No web engine here: pages on the web open in your browser"
                 else: "Document: Done"
      barParts.setLen(0)
      if native and not isCompact() and shBlockAds in shields:
        barParts.add(if adsHere: "Ads allowed" else: pxFilter & " " & $(t.blocked + t.kept) & " blocked")
      barParts.add(if isSecure(t.shown): pxKey & " Secure" else: pxWarning & " Not secure")
      barParts.add(if t.loading: $t.progress & "%" else: "Ready")
      barWs = @[-1]
      for _ in barParts: barWs.add [0, 0]
      if not isCompact(): barWs.add [0, 0, 0, textWidth("300%")]
    statusRow:
      rowPx(barWs):
        label barFirst
        for i in 0 ..< barParts.len:
          statusSep()
          label barParts[i]
        if not isCompact():                 # (a phone: no room for it; two fingers zoom the page)
          statusSep()
          label "&Zoom:"
          zoomPct = int(round(t.zoom * 100))
          if slider(zoomPct, 50, 300, w = dp(100), ticks = 0, enabled = native):
            setZoom(zoomPct / 100)
          tooltip("Ctrl and +, - or 0")
          label keptText(zoomPct, $zoomPct & "%")

  # the page (its picture instead, while it is marked up)
  if mk.open: markupView(mk)
  else:
    t.seen = ui.now
    t.asleep = false
    # (the system's engine; the kit's when $RETRO_WEB says "kit": the soak's,
    # whose random input WebKitGTK's own memory grows under)
    # (the page given as it is kept: `pageFor`'s copy of it, every frame, was the welcome page's
    # whole HTML; 0.99.21: the event the view keeps, not a copy of it -- `webView` gives it lent)
    # (0.7: the sidebar of tabs beside the page, and two tabs side by side)
    let area = rect(layoutX(), layoutY(), layoutWidth(), max(dp(60), remainingH()))
    var sw = 0
    if showSide and bars:
      pushFrame(rect(area.x, area.y, area.w, area.h))
      sidebar(showSide, sideW):
        sideContent()
      sw = sidebarRect().w
      discard popFrame()
    pushFrame(rect(area.x + sw, area.y, area.w - sw, area.h))
    var evp: ptr WebEvent
    let other = if splitOn and tabList.len > 1: (if cur + 1 < tabList.len: cur + 1 else: cur - 1) else: -1
    if other >= 0:
      beginSplit(splitPos, -1)
      evp = addr webView(pageOf(cur), key = t.key, engine = if webEngine == weKit: weKit else: weSystem)
      splitNext()
      tabList[other].seen = ui.now
      tabList[other].asleep = false
      let ev2 {.cursor.} = webView(pageOf(other), key = tabList[other].key,
                                   engine = if webEngine == weKit: weKit else: weSystem)
      if tabList[other].title != ev2.title: tabList[other].title = ev2.title
      tabList[other].loading = ev2.loading
      endSplit()
    else:
      evp = addr webView(pageOf(cur), key = t.key, engine = if webEngine == weKit: weKit else: weSystem)
    discard popFrame()
    discard place(0, area.h, fill = true)
    template ev: untyped = evp[]
    if t.nextGo.len > 0 and t.asked == "about:blank":
      t.asked = t.nextGo
      t.nextGo = ""
    native = ev.native
    t.loading = ev.loading
    t.progress = ev.progress
    t.canBack = ev.canGoBack
    t.canForward = ev.canGoForward
    if t.title != ev.title: t.title = ev.title    # (copied when it changed, not each frame)
    # (our own pages and the blank one in between: the address they were asked by)
    let ours = ev.url.len == 0 or ev.url.startsWith("html:") or ev.url == "about:blank" or
               ev.url.startsWith("data:text/html")
    if (if ours: t.asked != t.shown else: ev.url != t.shown):
      if ours: t.shown = t.asked else: t.shown = ev.url
      t.blocked = 0
      t.kept = 0
      if not t.typed: t.location = t.shown
    t.kept += ev.kept
    # a video (or anything) of the page full screen: the window too, the page alone
    if ev.fullscreen != pageFull:
      pageFull = ev.fullscreen
      when not defined(macosx):                  # (WebKit's own window there)
        fullScreenWindow(pageFull or userFull)
    if not t.loading and t.shown.len > 0 and t.shown != "about:blank" and not t.private and
       (session.len == 0 or session[0].url != t.shown or session[0].title != t.title):
      session.visit(Place(title: t.title, url: t.shown))
      history.visit(Place(title: t.title, url: t.shown), HistoryKept)
      keepHistory()
    if ev.link.len > 0: t.go(ev.link)            # (a link in a page the kit shows itself)
    if ev.opened: status = "Opened in your browser: " & t.asked
    if ev.back: quitApp()                        # (Android's Back with no page before)
    for d in ev.downloads:
      # (kept for the Downloads window: the same download's news replaces its line)
      var known = false
      for k in downloads.mitems:
        if k.url == d.url and not k.done and not k.failed:
          k = d
          known = true
      if not known: downloads.add d
      let name = if d.file.len > 0: d.file.extractFilename else: d.url
      status = if d.failed: "Download failed: " & name
               elif d.done: "Saved in Downloads: " & name
               else: "Downloading " & name & " " & $d.progress & "%"
    for r in ev.results:
      if r.id == summaryAsk and summaryAsk != 0:
        summaryAsk = 0
        let html = try: parseJson(r.value).getStr except CatchableError: ""
        var text = htmlToText(html).strip
        let most = if navAi.kind == akDevice: 5000 else: 24000
        if text.len > most: text.setLen(most)
        if text.len < 40:
          summary = "This page has too little text to sum up."
        else:
          summaryJob = askOnce(navAi, "You sum up web pages for the person reading them, in the language " &
            "the page is written in: first one sentence of what the page is, then 3 to 6 short bullet " &
            "points, each starting with \"- \". Plain text, no headings.",
            "<page title=\"" & t.title & "\">\n" & text & "\n</page>", onDone = proc () =
              let (s, err) = onceAnswer(navAi, summaryJob)
              summary = if err.len > 0: "It did not work: " & err else: s)
      elif r.id == readerAsk and readerAsk != 0:
        readerAsk = 0
        reader = try: parseJson(r.value).getStr except CatchableError: ""
        if reader.len > 0: showReader = true
        else: status = "This page has nothing for the Reader"
      elif r.id == sourceAsk:
        try: source = parseJson(r.value).getStr
        except CatchableError: source = r.error
        showSource = true
      elif r.id == findAsk:
        status = if r.value == "true": "" else: "Cannot find \"" & finder.what & "\""
      elif r.id == popAsk:
        let how = try: parseJson(r.value).getStr except CatchableError: ""
        status = case how
                 of "window": "The video is in a window of its own"
                 of "back": "The video is back in the page"
                 of "full": "The video is full screen (Esc ends it)"
                 else: "No video on this page"
    # (0.7: a new window the page asked for, a tab; its long press or right click, a menu; find in
    # page's count)
    for i, u in ev.windows: links0.add (u, ev.windowKeys[i])
    if ev.menu.shown and (ev.menu.link.len > 0 or ev.menu.image.len > 0):
      menuLink = if ev.menu.link.len > 0: ev.menu.link else: ev.menu.image
      openPopupMenu("navigator:link", ui.mx, ui.my)
    findCurrent = ev.findCurrent
    findTotal = ev.findTotal
    var links: seq[(string, bool)]              # (links into a new tab: made after)
    for m in ev.messages:
      if m.startsWith("blocked:"):
        try: t.blocked = parseInt(m[8 .. ^1])
        except ValueError: discard
      elif m.startsWith("tab:"): links.add (m[4 .. ^1], true)
      elif m.startsWith("newtab:"): links.add (m[7 .. ^1], false)
    for (u, behind) in links:
      newTab(u, behind)
      if behind: status = "Opened in a new tab: " & u
    for (u, k) in links0: newTab(u, key = k)
    links0.setLen(0)
  popupMenu "navigator:link":                    # (a link's menu: its own tab, a peek, its address)
    if menuItem("Open Link in New &Tab"): newTab(menuLink, behind = true)
    if menuItem("&Peek at Link"): (peekUrl = menuLink; peekOpen = true; peekWhole = false)
    if menuItem("&Copy Link Address"): putClipboardText(menuLink)

  # the picture of the page asked for: marked up when it comes
  if shotWait > 0:
    let pic = webSnapshot(t.key)
    if pic != nil and pic != shotBefore:
      shotWait = 0
      mk.startMarkup(pic)
    elif ui.now - shotWait > 4000:
      shotWait = 0
      if pic != nil: mk.startMarkup(pic)
      else: status = "No picture of this page could be taken"
    else: wakeIn(50)

  # tabs not seen for a while sleep: their views let go
  if sleepTabs:
    for i, x in tabList.mpairs:
      if i != cur and not x.asleep and x.shown.len > 0 and ui.now - x.seen > SleepAfter:
        # (0.7: asleep where the engine can -- woken where it was, its Back kept; else made again)
        if wcSuspend in webCapabilities(): webSuspend(x.key) else: x.remake()
        x.asleep = true

  # the keys (while the page has the keyboard, its own come first)
  if hotkeyPressed("Ctrl+L"):
    ui.focus = locId
    var st = state(locId)
    st.anchor = 0
    st.caret = t.location.len
    state(locId) = st
  if hotkeyPressed("Alt+Left"): t.goBack()
  if hotkeyPressed("Alt+Right"): webGoForward(t.key)
  if hotkeyPressed("Alt+Home"): t.go(homeOf(prefs))
  if hotkeyPressed("F5"): webReload(t.key)
  if t.loading and hotkeyPressed("Esc"): webStop(t.key)
  elif userFull and not mk.open and hotkeyPressed("Esc"):
    userFull = false
    fullScreenWindow(pageFull)
  if CtrlPressed in ui.mods and native and not ui.keyUsed and canInput():
    case ui.key                                # (the page's size: not the window's)
    of KeyEqual, KeyPlus: setZoom(t.zoom + 0.1); ui.keyUsed = true
    of KeyMinus: setZoom(t.zoom - 0.1); ui.keyUsed = true
    of Key0: setZoom(1.0); ui.keyUsed = true
    else: discard
  if hotkeyPressed("Ctrl+D"): addMark()
  if hotkeyPressed("Ctrl+F"): finder.open = true
  if hotkeyPressed("F3"): findInPage(ShiftPressed in ui.mods)
  if hotkeyPressed("Ctrl+O"): openDlg = true
  if hotkeyPressed("Ctrl+P") and native: webPrint(t.key)

  if filePicker(importOpen, importPath, fmOpen, ["*.txt", "*.hosts", "*"], "Import Block List"):
    try:
      let found = parseBlockList(readFile(importPath))
      if found.len == 0: status = "No sites to block in " & importPath.extractFilename
      else:
        userHosts = found
        writeWhole(blockFile(), found.join("\n") & "\n")
        applyShields()
        status = $found.len & " sites blocked from " & importPath.extractFilename
    except CatchableError as e: status = "Not imported: " & e.msg

  if filePicker(openDlg, picked, fmOpen, ["*.html", "*.htm", "*.svg", "*.txt", "*.pdf", "*"],
                "Open File"):
    t.go(locationUrl(picked))

  dialog(showMarks, "Bookmarks", 460):
    var names: seq[string]
    for m in marks: names.add m.title & "  --  " & m.url
    listbox(names, markSel, rows = 10)
    row:
      spring()
      if button("&Go To", isDefault = true, enabled = marks.len > 0):
        showMarks = false
        t.go(marks[clamp(markSel, 0, marks.high)].url)
      if button("&Remove", enabled = marks.len > 0):
        marks.delete(clamp(markSel, 0, marks.high))
        markSel = clamp(markSel, 0, max(0, marks.high))
        keepPrefs()
      if button("Close"): showMarks = false

  dialog(showPrefs, "Preferences", 520):
    tabs(prefTab, ["General", "Appearance", "Security", "Network"], sameHeight = true):
      case prefTab
      of 0:
        form 110:
          field "&Home page:":
            row([-1, 0]):
              edit homeEdit
              if button("Use &Current", enabled = t.shown.len > 0): homeEdit = t.shown
          field "&Search with:":
            var names: seq[string]
            for (name, _, _) in Searches: names.add name
            discard combo(names, searchSel)
      of 1:
        group "Pages":
          for l in PageLook: radio(LookNames[l], lookEdit, ord(l))
          checkbox("Windows 3.1 scroll &bars on pages", barsEdit)
        discard appearanceSettings()         # (shown at once)
      of 2:
        shieldBox("&Block ads and trackers (pages load faster)", shBlockAds)
        shieldBox("Ask sites &not to track me (Global Privacy Control)", shNoTrack)
        shieldBox("Always use &secure connections (https)", shHttps)
        label "Ads are allowed on these sites:"
        listbox(allowedEdit, allowedSel, rows = 4)
        row:
          if button("&Remove", enabled = allowedEdit.len > 0):
            allowedEdit.delete(clamp(allowedSel, 0, allowedEdit.high))
            allowedSel = clamp(allowedSel, 0, max(0, allowedEdit.high))
          spring()
          if button("Clear Browsing &Data..."): showClear = true
        label(if userHosts.len > 0: $userHosts.len & " more sites blocked, from the list imported"
              else: "More sites to block: a list (a hosts file, or an ad blocker's ||site^ lines)")
        row:
          if button("&Import List..."): importOpen = true
          if button("Forget the Lis&t", enabled = userHosts.len > 0):
            userHosts.setLen(0)
            try: removeFile(blockFile())
            except CatchableError: discard
            applyShields()
      else:
        shieldBox("&Load a link ahead when the pointer rests on it", shPreload)
        shieldBox("Keep videos and sounds from &playing by themselves", shNoAutoplay)
        discard checkbox("Let tabs not looked at for 5 minutes sleep (&frees memory)", sleepEdit)
    row:
      spring()
      if button("OK", isDefault = true):
        prefs["home"] = (if homeEdit.strip.len > 0: homeEdit.strip else: "about:welcome")
        prefs["search"] = $searchSel
        prefs["adsAllowed"] = allowedEdit.join(" ")
        shields = shieldEdit
        sleepTabs = sleepEdit
        look = PageLook(lookEdit)
        classicBars = barsEdit
        keepPrefs()
        applyShields()
        showPrefs = false
      if button("Cancel"): showPrefs = false

  when defined(navigatorGecko):
    # (0.8: GeckoView's extensions -- put in from an address, turned off, taken out)
    dialog(showExtensions, "Extensions", 520):
      let exts = geckoExtensions()
      var names: seq[string]
      for e in exts:
        names.add (if e.failed: "Could not be put in: " & e.id
                   else: e.name & " " & e.version & (if e.enabled: "" else: " (off)"))
      extSel = clamp(extSel, 0, max(0, exts.high))
      discard listbox(names, extSel, rows = 8)
      row:
        let one = exts.len > 0 and not exts[extSel].failed
        if button(if one and not exts[extSel].enabled: "Turn &On" else: "Turn O&ff", enabled = one):
          geckoEnableExtension(exts[extSel].id, not exts[extSel].enabled)
        if button("&Remove", enabled = one): geckoRemoveExtension(exts[extSel].id)
      label "Put in an extension from its address (an .xpi, as addons.mozilla.org gives it):"
      edit(extAddress)
      label("It gets what it asks for: put in only what you trust.", color = ui.theme.gray)
      row:
        spring()
        if button("&Put In", isDefault = true, enabled = extAddress.strip.len > 0):
          geckoInstallExtension(extAddress.strip)
          extAddress = ""
        if button("Close"): showExtensions = false

  dialog(showClear, "Clear Browsing Data", 460):
    label "Clear from Retro Navigator:"
    checkbox("&Pages visited (the Go menu, and Back in every tab)", clearPages)
    checkbox("&Cookies, cache and site data (signs you out of sites)", clearSites)
    row:
      spring()
      if button("Clear", isDefault = true, enabled = clearPages or clearSites):
        clearData()
        showClear = false
      if button("Cancel"): showClear = false

  # Go, History: the pages visited, newest first, found by a word of their title or address
  dialog(showHistory, "History", 560):
    searchBox(historyFind, "Find in the history")
    var found: seq[int]
    let words = withWord(historyFind).strip.toLowerAscii
    for i, p in history:
      if words.len == 0 or words in p.title.toLowerAscii or words in p.url.toLowerAscii: found.add i
    var names: seq[string]
    for i in found: names.add (if history[i].title.len > 0: history[i].title else: history[i].url) &
                              "\t" & hostOf(history[i].url)
    historySel = clamp(historySel, 0, max(0, found.high))
    discard listbox(names, historySel, rows = 12, tabs = [dp(360)])
    label($found.len & " of " & $history.len & " pages", color = ui.theme.gray)
    row:
      if button("&Remove", enabled = found.len > 0):
        history.delete(found[historySel])
        keepHistory()
      if button("Clear &All", enabled = history.len > 0):
        history.setLen(0)
        keepHistory()
      spring()
      if button("&Go To", isDefault = true, enabled = found.len > 0):
        showHistory = false
        t.go(history[found[historySel]].url)
      if button("Close"): showHistory = false

  # Go, Downloads: what the pages downloaded this session, with their progress
  dialog(showDownloads, "Downloads", 520):
    if downloads.len == 0:
      emptyState(pxDownloads, "No downloads yet", h = dp(160),
                 detail = "Files a page downloads go to your Downloads folder.")
    else:
      var names: seq[string]
      for d in downloads:
        let name = if d.name.len > 0: d.name elif d.file.len > 0: d.file.extractFilename else: d.url
        names.add name & (if d.size > 0: " (" & $(d.size div 1024) & " KB)" else: "") & "\t" &
                  (if d.failed: "failed" elif d.done: "done" else: $d.progress & " %")
      downloadSel = clamp(downloadSel, 0, downloads.high)
      discard listbox(names, downloadSel, rows = 8, tabs = [dp(380)])
      let d = downloads[downloadSel]
      if not d.done and not d.failed: progress(d.progress / 100)
    row:
      let ok = downloads.len > 0 and downloads[downloadSel].done and downloads[downloadSel].file.len > 0
      if button("&Open", enabled = ok): openFile(downloads[downloadSel].file)
      if button("Show in &Folder", enabled = ok): revealFile(downloads[downloadSel].file)
      if button("C&lear Finished", enabled = downloads.len > 0):
        var kept: seq[WebDownload]
        for d in downloads:
          if not d.done and not d.failed: kept.add d
        downloads = kept
      spring()
      if button("Close", isDefault = true): showDownloads = false

  # View, Summary: the page summed up by the AI service (as it comes, from this device's own)
  dialog(showSummary, "Summary", 560):
    label(t.title, bold = true)
    let going = summaryAsk != 0 or (summaryJob != nil and summaryJob.running)
    if going:
      let so = if navAi.kind == akDevice: thoughtLess(devicePartial()) else: ""
      if so.len > 0: paragraph(so)
      row:
        spinner()
        label("Reading the page...", color = ui.theme.gray)
      if navAi.kind == akDevice: wakeIn(100)
    else: paragraph(summary)
    row:
      spring()
      if going and button("Stop", w = dp(80)):
        if summaryJob != nil: summaryJob.cancel()
        summaryAsk = 0
      if button("Close", isDefault = true, w = dp(80)): showSummary = false

  # Options, AI Connector: the service View > Summary asks
  if showAi:
    var ok = false
    dialog(showAi, "AI Connector", 500):
      paragraph("An AI service of your own sums up pages (View > Summary): this device's own model -- " &
                "nothing leaves it -- one on your computer (Ollama, LM Studio) or one online. Off until you " &
                "set one; the page is sent only when you ask.", color = ui.theme.gray)
      aiServiceForm(navAi, showModels)
      row:
        spring()
        if button("OK", isDefault = true, w = dp(80)): ok = true
        if button("Cancel", w = dp(80)):
          showAi = false
          navAiLoaded = false
    if ok:
      showAi = false
      status = if not saveAiSettings(SettingsName, navAi): "AI Connector: not kept"
               elif navAi.connected: "AI Connector: " & navAi.model
               else: "AI Connector: off"
  modelStoreDialog(showModels, {muChat})

  # View, Reader: the page's article alone, in the window's own look
  dialog(showReader, "Reader", 680):
    discard htmlView(reader, height = dp(440), key = "reader")
    row:
      spring()
      if button("Close", isDefault = true): showReader = false

  dialog(showSource, "Document Source", 640):
    label t.shown
    editArea(source, lines = 18, wrap = false, readOnly = true)
    row:
      spring()
      if button("Close", isDefault = true): showSource = false

  # (0.7) the command palette: the tabs, the bookmarks, the history and the commands, found together
  if paletteOpen:
    if paletteItems.len == 0 or paletteQuery.len == 0:
      paletteItems.setLen(0)
      for i, x in tabList: paletteItems.add PaletteItem(title: tabName(x), detail: x.shown, kind: "Tab", weight: 3)
      for m in marks: paletteItems.add PaletteItem(title: m.title, detail: m.url, kind: "Bookmark", weight: 2)
      for i, h in history:
        if i >= 200: break
        paletteItems.add PaletteItem(title: (if h.title.len > 0: h.title else: h.url), detail: h.url,
                                     kind: "History", weight: 1)
      for c in ["New Tab", "New Private Tab", "Split View", "Tabs Sidebar", "Find on Page", "Downloads",
                "Take a Screenshot", "Reader"]:
        paletteItems.add PaletteItem(title: c, kind: "Command", weight: 0.5)
    let pick = commandPalette(paletteOpen, paletteQuery, paletteItems)
    if pick == -2: t.go(locationUrl(paletteQuery, Searches[searchOf(prefs)][1]))
    elif pick >= 0:
      let it = paletteItems[pick]
      case it.kind
      of "Tab":
        for i, x in tabList:
          if x.shown == it.detail and tabName(x) == it.title: cur = i
      of "Bookmark", "History": t.go(it.detail)
      else:
        case it.title
        of "New Tab": newTab(homeOf(prefs))
        of "New Private Tab": newTab(homeOf(prefs), private = true)
        of "Split View": splitOn = not splitOn
        of "Tabs Sidebar": showSide = not showSide
        of "Find on Page": finder.open = true
        of "Downloads": showDownloads = true
        of "Take a Screenshot": takeShot()
        of "Reader": readerAsk = webRun(t.key, ReaderJs)
        else: discard

  # (0.7) a link peeked at: its page in a window over this one -- made whole, or a tab of its own
  peekWindow(peekOpen, peekWhole, peekUrl):
    discard webView(peekUrl, key = "peek", engine = if webEngine == weKit: weKit else: weSystem)
    row:
      spring()
      if button("Open in &Tab"):
        newTab(peekUrl)
        peekOpen = false
  if not peekOpen and peekUrl.len > 0:      # (dismissed: its page let go of)
    webClose("peek")
    peekUrl = ""

  aboutBox(showAbout, "Retro Navigator", NavigatorVersion,
           ["A web browser in the manner of 1995's, made with Retro Nim UI.",
            "The pages are drawn by the system's own engine."],
           tagline = "A web browser", iconPng = IconPng,
           url = "https://github.com/foxoman/retroui")
