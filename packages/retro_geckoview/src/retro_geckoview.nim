## retro_geckoview: GeckoView, Firefox's engine, as an engine of Retro Nim UI's `webView` in an
## Android app (arm64; x86_64 on an emulator) -- for a browser: each page a GeckoSession of one
## GeckoRuntime, drawn by GeckoDisplay into a surface the kit lays out where the app draws the page
## (over its drawing or under it), its touches, wheel, keys and on-screen keyboard its own. What the
## kit's webView has for the system's WebView it has here too -- back and forward, scripts, the
## downloads, the permissions, a picture of the page, a page let go of and brought back
## (`webSuspend`), find in page, a long press's menu, a new window told the app, each page's
## settings (`webDesktopMode`, `webUserAgent`), each request's rules (`webRules`), scripts and
## styles of each site (`webInject`), a video alone in its page (`webVideoAlone`) -- and what only
## GeckoView gives: cookies kept apart per profile (`webProfile`), private pages, tracking protection,
## web extensions. On every other system the engine is not there (`webEngineNames` leaves it out): the
## system's pages.
##
## .. code-block:: nim
##   import retroui, retro_geckoview
##   useWebEngine("gecko")                    # (every webView: GeckoView, where it is here)
##   app "Browser", 900, 600:
##     discard webView("https://nim-lang.org", key = "tab1")
##
## (0.99.52, 0.3) What a page asks the person -- an alert, one of a list, a date, a color, a name and a
## password, may an add-on do this -- is asked with the kit's own dialogs, in the app's look, with
## nothing for the app to do (`geckoOwnPrompts` for one that shows them itself). `geckoPage(key)` is what
## else is known of a page: why it did not open, its language, what it plays. Add-ons have their buttons
## (`geckoButtons`) and popups; passwords can be kept, encrypted (`geckoKeepPasswords`).
##
## Its Java is built against GeckoView, which the APK takes from Mozilla's Maven (README).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/[json, math, os, strutils, tables, uri]
import retroui, retroui/[glue, webnative, systemfiles, mediasession]
import retroui/system as sys

retroGlue(android = "android")

const geckoClass = "org.retro.gecko.RetroGecko"

var geckoSay*: proc (what: string; args: seq[string]): string {.closure.}
  ## (A test's: what the engine is asked goes here instead, on any system, and the engine is there.)

proc call(what: string; args: varargs[string]): string {.discardable.} =
  if geckoSay != nil: return geckoSay(what, @args)
  when defined(android): glueCall(geckoClass, what, args)
  else: ""

# ---- what the pages say --------------------------------------------------------------------------------

type
  GeckoPromptKind* = enum
    ## (0.3) What is asked of the person (`GeckoPrompt`).
    gpAlert, gpConfirm, gpText,          ## a page's alert(), confirm() and prompt()
    gpSignIn,                            ## a site's own box for a name and a password
    gpChoice,                            ## a page's list: one of it, or several
    gpDate, gpMonth, gpWeek, gpTime, gpDateTime, gpColor, gpFile,
    gpPopup, gpRedirect,                 ## a window or an address the page asked for with no press
    gpLeave, gpRepost,                   ## a page left with something typed; a form sent again
    gpShare,                             ## the page's own Share button
    gpSavePassword, gpPickPassword,      ## (`geckoKeepPasswords`)
    gpAccount, gpPolicy,                 ## signing in with another site's account
    gpAddon, gpAddonMore, gpAddonUpdate  ## what an add-on wants to be let do
  GeckoChoice* = object
    ## A line of a page's list.
    id*, label*: string
    chosen*, disabled*, line*: bool      ## picked; not to be picked; a line between
    heading*: bool                       ## the name of a group: those after it are its
  GeckoPrompt* = object
    ## (0.3) Something asked that waits for `geckoAnswer`.
    id*: int
    key*: string                         ## the page that asked ("": none -- an add-on)
    kind*: GeckoPromptKind
    title*, text*: string
    site*: string                        ## who asks, or where it would go: an address
    value*: string                       ## what is there already (a name, "2026-12-25", "#ff0000")
    low*, high*: string                  ## (a date) the first and the last allowed
    several*: bool                       ## (a list, files) more than one may be picked
    choices*: seq[GeckoChoice]
    users*: seq[string]                  ## (gpPickPassword, gpAccount) who: `geckoAnswer(at = ...)`
    passwordOnly*, wrong*: bool          ## (gpSignIn) no name asked; the last ones were not right
    accept*: string                      ## (gpFile) the kinds taken: "image/*,.pdf"
    permissions*, sites*: seq[string]    ## (an add-on) what it wants, where
  GeckoMedia* = object
    ## (0.3) What a page plays (`geckoPage(key).media`).
    here*, playing*: bool                ## there is something; it plays now
    canNext*, canPrevious*, canSeek*: bool
    title*, artist*, album*: string
    art*: string                         ## its picture, a PNG's path ("" none yet)
    duration*: float                     ## seconds (0 not known)
    at, since: float
  GeckoPage* = object
    ## (0.3) What else is known of a page (`geckoPage`).
    error*: string                       ## why it did not open: "offline", "host", "refused", "timeout",
                                         ## "reset", "loop", "cert", "hsts", "https", "unsafe", "other" ("" it did)
    language*, wanted*: string           ## the page's language ("de"), the person's ("en")
    shownIn*: string                     ## the language it is translated into now ("" its own)
    canTranslate*: bool                  ## the engine offers it
    media*: GeckoMedia
    closing*: bool                       ## it asked to be closed (`window.close()`): close its tab
    saved*: string                       ## the PDF made last (`geckoSavePdf`), once it is there
  GeckoButton* = object
    ## (0.3) An add-on's button (`geckoButtons`).
    id*, title*: string                  ## the add-on; its button's words
    badge*: string                       ## what is written on it: how many were kept out ("" nothing)
    badgeColor*: Color
    icon*: string                        ## its picture, a PNG's path ("" none yet)
    enabled*: bool

var
  geckoOwnPrompts* = false
    ## (0.3) The app shows what is asked itself (`geckoPrompts`, `geckoAnswer`), not the package.
  geckoOwnPopups* = false
    ## (0.3) The app shows an add-on's popup itself (`geckoPopup`), not the package, in a dialog.
  geckoNotify*: proc (title, text, site: string) {.closure.}
    ## (0.3) A page's notification (allowed by `webPermit`'s wpNotifications); nil: the system's own.
  heard = false                          # (the engine's events are listened to)
  told = 0                               # (0.99.33: how many times a page said it changed)
  asks: seq[GeckoPrompt]
  pages: Table[string, GeckoPage]
  buttons: seq[tuple[page: string; b: GeckoButton]]
  icons: Table[string, string]
  popup: tuple[key, addon, title: string]
  languages: seq[tuple[code, name: string]]
  languagesAsked = false
  feet: Table[string, tuple[away: bool; told: (int, int)]]   # (`geckoFootBar`: gone down as one read on; as the engine was told)

proc secs(): float = float(ui.now) / 1000

proc strs(j: JsonNode): seq[string] =
  for x in j.getElems: result.add x.getStr

proc choicesOf(l: JsonNode; into: var seq[GeckoChoice]) =
  for x in l.getElems:
    let group = x{"items"}.getElems.len > 0
    into.add GeckoChoice(id: x{"id"}.getStr, label: x{"label"}.getStr, chosen: x{"on"}.getBool,
                         disabled: x{"off"}.getBool, line: x{"line"}.getBool, heading: group)
    if group: choicesOf(x{"items"}, into)

proc promptOf(j: JsonNode): GeckoPrompt =
  result = GeckoPrompt(id: j{"id"}.getInt, key: j{"k"}.getStr, title: j{"title"}.getStr, text: j{"text"}.getStr,
    site: j{"from"}.getStr, value: j{"value"}.getStr, low: j{"min"}.getStr, high: j{"max"}.getStr,
    several: j{"many"}.getBool, users: strs(j{"users"}), passwordOnly: j{"only"}.getBool,
    wrong: j{"wrong"}.getBool, accept: strs(j{"types"}).join(","), permissions: strs(j{"perms"}), sites: strs(j{"sites"}))
  choicesOf(j{"items"}, result.choices)
  result.kind = case j{"kind"}.getStr
    of "alert": gpAlert
    of "confirm": gpConfirm
    of "text": gpText
    of "signin": gpSignIn
    of "choice": gpChoice
    of "date": gpDate
    of "month": gpMonth
    of "week": gpWeek
    of "time": gpTime
    of "datetime": gpDateTime
    of "color": gpColor
    of "file": gpFile
    of "popup": gpPopup
    of "redirect": gpRedirect
    of "leave": gpLeave
    of "repost": gpRepost
    of "share": gpShare
    of "savelogin": gpSavePassword
    of "picklogin": gpPickPassword
    of "account": gpAccount
    of "policy": gpPolicy
    of "addon": gpAddon
    of "addonmore": gpAddonMore
    of "addonupdate": gpAddonUpdate
    else: gpAlert

proc hear(event, data: string) =
  ## (an event of the engine's, between two frames)
  inc told
  ui.redraw = true
  if event == "note": return
  let j = try: parseJson(data) except CatchableError: return
  let k = j{"k"}.getStr
  template page(): untyped = pages.mgetOrPut(k, GeckoPage())
  case event
  of "ask": asks.add promptOf(j)
  of "unask":
    for i in countdown(asks.high, 0):
      if asks[i].id == j{"id"}.getInt: asks.delete(i)
  of "error": page().error = j{"why"}.getStr
  of "close":
    if k == popup.key: popup = default(typeof(popup))
    page().closing = true
  of "saved": page().saved = j{"path"}.getStr
  of "offer": page().canTranslate = true
  of "lang":
    if j{"from"}.getStr.len > 0: page().language = j{"from"}.getStr
    if j{"to"}.getStr.len > 0: page().wanted = j{"to"}.getStr
    page().shownIn = j{"now"}.getStr
  of "langs":
    languages.setLen(0)
    for x in j{"to"}.getElems: languages.add (x{"code"}.getStr, x{"name"}.getStr)
  of "media":
    template m(): untyped = page().media
    if j{"off"}.getBool: m = GeckoMedia()
    else:
      m.here = true
      if j.hasKey("on"):
        if m.playing and not j{"on"}.getBool: m.at += secs() - m.since
        m.playing = j{"on"}.getBool
        m.since = secs()
      if j.hasKey("title"):
        (m.title, m.artist, m.album) = (j{"title"}.getStr, j{"artist"}.getStr, j{"album"}.getStr)
      if j.hasKey("art"): m.art = j{"art"}.getStr
      if j.hasKey("next"): (m.canNext, m.canPrevious, m.canSeek) = (j{"next"}.getBool, j{"prev"}.getBool, j{"seek"}.getBool)
      if j.hasKey("of"): (m.at, m.duration, m.since) = (j{"at"}.getFloat, j{"of"}.getFloat, secs())
  of "button":
    let id = j{"id"}.getStr
    let c = j{"back"}.getInt
    let b = GeckoButton(id: id, title: j{"title"}.getStr, badge: j{"badge"}.getStr, enabled: j{"on"}.getBool,
                        badgeColor: Color(r: uint8((c shr 16) and 255), g: uint8((c shr 8) and 255), b: uint8(c and 255),
                                          a: (if c == 0: 0'u8 else: 255'u8)))
    var found = false
    for x in buttons.mitems:
      if x.page == k and x.b.id == id:
        x.b = b
        found = true
    if not found: buttons.add (k, b)
  of "buttonicon": icons[j{"id"}.getStr] = j{"path"}.getStr
  of "unbutton":
    for i in countdown(buttons.high, 0):
      if buttons[i].b.id == j{"id"}.getStr: buttons.delete(i)
  of "popup": popup = (k, j{"id"}.getStr, j{"title"}.getStr)
  of "foot":
    if feet.hasKey(k): feet[k].away = not j{"on"}.getBool
  of "notify":
    if geckoNotify != nil: geckoNotify(j{"title"}.getStr, j{"text"}.getStr, j{"from"}.getStr)
    else: discard sys.notify(j{"title"}.getStr, j{"text"}.getStr, tag = "gecko:" & j{"from"}.getStr)
  else: discard

proc drawGecko() {.nimcall.}

proc listen() =
  if heard: return
  heard = true
  onGlue("gecko", hear)
  # (first of the frame's last work: a page drawn by it -- an add-on's popup -- is one drawn this frame)
  endFrameHooks.insert(drawGecko, 0)

# ---- the engine -----------------------------------------------------------------------------------------

var
  keysSent = 0                           # (0.99.33: the app's shortcuts as last told, `webAppKeys`)

proc here(): bool = geckoSay != nil or defined(android)
proc viewOf(key: string): string = "gecko:" & key

proc gAvailable(): bool = here() and call("available") == "1"

proc gShow(key: string; r: Rect; url: string; zoom: float) =
  listen()
  if feet.hasKey(key): feet[key].told = (-1, -1)        # (its view may be another: told again)
  call("show", key, url, $zoom)

proc gPlace(key: string; r: Rect; under: bool) =
  discard under                        # (always: what the app draws after its page is on it)
  glueView(viewOf(key), r, keys = true)
  if keysSent != webAppKeysVersion():
    keysSent = webAppKeysVersion()
    call("keys", webAppKeysText().split('\t'))

proc unlaid(key: string) = closeGlueView(viewOf(key))

proc gHide(key: string) = call("hide", key)
proc gSuspend(key: string) = call("hide", key)
proc gSleep(key: string) =
  unlaid(key)
  call("sleep", key)
proc gClose(key: string) =
  unlaid(key)
  pages.del key
  feet.del key
  for i in countdown(buttons.high, 0):
    if buttons[i].page == key and key.len > 0: buttons.delete(i)
  for i in countdown(asks.high, 0):
    if asks[i].key == key and key.len > 0: asks.delete(i)
  call("close", key)
proc gNav(key: string; what: WebNav) =
  case what
  of wnBack: call("back", key)
  of wnForward: call("forward", key)
  of wnReload: call("reload", key)
  of wnStop: call("stop", key)
  of wnPrint: call("print", key)
proc gRun(key, js: string) = call("run", key, js)
proc gAllow(key: string; hosts: seq[string]) = call("allow", @[key] & hosts)
proc gTake(key: string): WebNativeState =
  result = webInfoState(call("info", key))
  if result.gone: unlaid(key)            # (its engine went: its view is another, made as it is shown again)
proc gTold(): int = told
proc gSnap(key: string) =
  call("snap", key, getTempDir() / ("gecko-" & $getCurrentProcessId() & "-" & key & ".png"))
proc gPermit(key: string; allowed: set[WebPermission]) =
  var l = ""
  for p in allowed:
    if l.len > 0: l.add ','
    l.add ($p)[2 .. ^1].toLowerAscii
  call("permit", key, l)
proc gRestore(key: string) = discard   # (shown again, it comes back by itself)
proc gFocus(key: string) = underFocus("glue:" & viewOf(key))
proc gFind(key, text: string; forward: bool) = call("find", key, if forward: "1" else: "0", text)
proc gSetting(key, name, value: string) = call("set", key, name, value)
proc gAlone(key: string; on: bool) = call("alone", key, if on: "1" else: "0")
proc gRules(rules: seq[WebRule]) =
  var a = newJArray()
  for r in rules: a.add %*[r.pattern, ($r.action)[2 .. ^1].toLowerAscii, r.to]
  call("rules", $a)
proc gInject(items: seq[WebInjection]) =
  var a = newJArray()
  for it in items: a.add %*{"site": it.site, "js": it.js, "css": it.css, "atStart": it.atStart}
  call("inject", $a)
proc gCaps(): set[WebCapability] =
  for c in call("caps").split(','):
    for k in WebCapability:
      if ($k)[2 .. ^1].toLowerAscii == c: result.incl k

registerWebEngine("gecko", WebEngineProcs(
  available: gAvailable, show: gShow, hide: gHide, close: gClose, suspend: gSuspend, nav: gNav,
  run: gRun, allow: gAllow, take: gTake, snap: gSnap, permit: gPermit, restore: gRestore, focus: gFocus,
  find: gFind, setting: gSetting, rules: gRules, inject: gInject, caps: gCaps, place: gPlace,
  sleep: gSleep, alone: gAlone, told: gTold))

# ---- its settings ----------------------------------------------------------------------------------------

type
  GeckoTracking* = enum
    ## (0.99.33) How much of the trackers GeckoView keeps out, every page (`geckoTracking`).
    gtOff, gtStandard, gtStrict
  GeckoHttps* = enum
    ## (0.3) Pages with no secure connection: opened, opened but in private pages, or asked about first.
    ghAny, ghPrivateOnly, ghAlways
  GeckoMemory* = enum
    ## (0.3) How much memory the engine takes to be quick: by what the device has; as little as it can; plenty
    ## -- the graphics card's work in a process of its own, which a driver that falls over takes with it, not
    ## the app, and one kept ready for the next site. All of it counts from the app's next start.
    gmByDevice, gmLittle, gmPlenty
  GeckoSettings* = object
    ## (0.3) What the engine is run with, every page (`geckoSettings`): `defaultGeckoSettings` is
    ## the engine's own way.
    tracking*: GeckoTracking
    https*: GeckoHttps
    javaScript*, webFonts*: bool
    safeBrowsing*: bool                  ## pages known to do harm are not opened
    privacySignal*: bool                 ## sites are told not to sell or share (Global Privacy Control)
    cleanLinks*: bool                    ## what follows one from site to site is taken off addresses
    autoplay*: bool                      ## a video with its sound on starts by itself
    protectedMedia*: bool                ## films that need Widevine
    textScale*: float                    ## 1.0: pages' words as they are
    memory*: GeckoMemory                 ## how much the engine may take
    dns*: string                         ## DNS over HTTPS: its server's address ("" the system's DNS)
    preferences*: seq[tuple[name: string; value: JsonNode]]
      ## the engine's own (`about:config`'s): a bool, an int or a string each

proc defaultGeckoSettings*(): GeckoSettings =
  ## (0.3) The engine's own way: its standard tracking protection, everything a page expects.
  GeckoSettings(tracking: gtStandard, javaScript: true, webFonts: true, safeBrowsing: true, protectedMedia: true, textScale: 1)

const errorWords = {
  "offline": ("You are offline", "Connect to a network, then try again."),
  "host": ("This site was not found", "Check its address for a letter that is missing or wrong."),
  "refused": ("The site did not answer", "It may be down, or too busy."),
  "timeout": ("The site took too long", "It may be busy, or your connection slow."),
  "reset": ("The connection was cut", "The network or the site ended it before the page came."),
  "loop": ("This page goes round in circles", "The site sends it back to itself. Clearing its cookies may help."),
  "cert": ("This connection is not private", "The site's certificate cannot be trusted: someone may be pretending to be it."),
  "hsts": ("This connection is not private", "The site's certificate is wrong, and the site allows no exception."),
  "https": ("This site has no secure connection", "What you read and type there can be seen on the way."),
  "unsafe": ("This page was stopped", "It is known to steal information or to install what harms your device."),
  "other": ("This page did not open", "Something went wrong as it was loading.")}

var
  settingsNow = defaultGeckoSettings()
  lookSent: tuple[accent: Color; lang: string; sent: bool]   # (the words and the color it was told)

proc hexOf(c: Color): string = "#" & (toHex(int(c.r), 2) & toHex(int(c.g), 2) & toHex(int(c.b), 2)).toLowerAscii

proc sendSettings() =
  var words = %*{"again": tr("Try again"), "anyway": tr("Continue anyway"), "dir": (if ui.rtl: "rtl" else: "ltr"),
                 "accent": hexOf(accentColor()), "ink": hexOf(contrastInk(accentColor(), color(255, 255, 255), color(0, 0, 0)))}
  for (k, w) in errorWords: words[k] = %*[tr(w[0]), tr(w[1])]
  var prefs = newJObject()
  let s = settingsNow
  lookSent = (accentColor(), uiLanguage(), true)
  for (n, v) in s.preferences: prefs[n] = v
  call("config", $(%*{"tracking": ord(s.tracking), "https": ord(s.https), "js": s.javaScript, "webfonts": s.webFonts,
    "safebrowsing": s.safeBrowsing, "gpc": s.privacySignal, "stripparams": s.cleanLinks, "autoplay": s.autoplay,
    "drm": s.protectedMedia, "fontsize": s.textScale, "dns": s.dns, "memory": ord(s.memory), "words": words, "prefs": prefs}))

proc geckoSettings*(s: GeckoSettings) =
  ## (0.3) What the engine is run with, from now on -- before the first page is shown for all of it to
  ## count from the start.
  ##
  ## .. code-block:: nim
  ##   var s = defaultGeckoSettings()
  ##   s.https = ghAlways
  ##   s.tracking = gtStrict
  ##   geckoSettings(s)
  settingsNow = s
  if here():
    listen()
    sendSettings()

proc geckoTracking*(level: GeckoTracking) =
  ## (0.99.33) How much GeckoView keeps trackers out, every page: none, its standard lists, or
  ## strict (more pages may break).
  settingsNow.tracking = level
  geckoSettings(settingsNow)

proc geckoBlockList*(hosts: openArray[string]; patterns: openArray[string] = [];
                     spared: openArray[string] = []) =
  ## `webBlockList` for GeckoView's pages: what is refused for every page -- the sites of `hosts` and
  ## those under them, the addresses `patterns` match (`*` any run of letters), nothing on the pages of
  ## the `spared` sites. Each refused is counted (`WebEvent.kept`). (0.3) The engine refuses them
  ## itself: no request waits for a script, tens of thousands of sites cost nothing.
  if here(): call("block", $(%*{"hosts": @hosts, "patterns": @patterns, "spared": @spared}))

proc geckoWarm*(url: string) =
  ## (0.3) The way to a site opened -- its name looked up, its handshake done -- before it is gone to: as
  ## its address is typed, or a finger lands on it.
  if here(): call("warm", url)

proc geckoFootBar*(key: string; high: int): int {.discardable.} =
  ## (0.3) A bar of the app's over the foot of the page of the `webView` with `key`, `high` pixels high: how much
  ## of it is down now, 0 to `high`. It goes down as one reads on and comes back as the page is drawn back a
  ## little, at its top and on another page. The page keeps its size, laid out once; what it fixes to its own foot
  ## stands on the bar and goes with it. Asked each frame, after the page and before the bar; `high` 0: none.
  ##
  ## .. code-block:: nim
  ##   discard webView(url, key = "tab1", under = true)
  ##   let r = ui.lastRect
  ##   let down = geckoFootBar("tab1", dp(56))
  ##   drawBar(rect(r.x, r.y + r.h - dp(56) + down, r.w, dp(56)))
  if high <= 0 and not feet.hasKey(key): return 0
  var f = feet.getOrDefault(key)
  if high <= 0: f.away = false
  result = min(high, int(round(animated(if f.away: float(high) else: 0.0, 170, "gecko:foot:" & key))))
  let k = max(1, pxScale)
  if here() and f.told != (high * k, result * k):
    f.told = (high * k, result * k)
    listen()
    call("foot", key, $f.told[0], $f.told[1])
  if high <= 0: feet.del key else: feet[key] = f

proc geckoClear*(site = ""; profile = "") =
  ## (0.3) What sites kept here -- cookies, storage, caches, sign-ins -- let go of: all of it, one
  ## `site`'s, or a `profile`'s (`webProfile`).
  if not here(): return
  if site.len > 0: call("clear.site", site)
  elif profile.len > 0: call("clear.profile", profile)
  else: call("clear")

# ---- a page --------------------------------------------------------------------------------------------------

proc geckoPage*(key: string): lent GeckoPage =
  ## (0.3) What else is known of the page of the `webView` with `key`: why it did not open, its language,
  ## what it plays, whether it asked to be closed.
  pages.mgetOrPut(key, GeckoPage())

proc position*(m: GeckoMedia): float =
  ## (0.3) Where it is now, seconds.
  result = if m.playing: m.at + secs() - m.since else: m.at
  if m.duration > 0: result = min(result, m.duration)

type GeckoPlay* = enum
  ## (0.3) What `geckoPlay` does to what a page plays.
  gmPlay, gmPause, gmStop, gmNext, gmPrevious, gmSeek

proc geckoPlay*(key: string; what: GeckoPlay; at = 0.0) =
  ## (0.3) What the page plays, played, paused, stopped, the next or the one before, or gone `at`, seconds
  ## (`gmSeek`).
  if here(): call("media", key, ($what)[2 .. ^1].toLowerAscii, $at)

proc geckoNowPlaying*(key: string) =
  ## (0.3) What the page plays shown in the system's own controls -- the notification, the lock screen, a
  ## headset's button -- and their presses given to it. Each frame, for the page whose sound it is.
  let m = geckoPage(key).media
  if not m.here: return
  setNowPlaying(NowPlaying(title: m.title, artist: m.artist, album: m.album, artPath: m.art, playing: m.playing,
    positionMs: int(m.position * 1000), durationMs: int(m.duration * 1000), canNext: m.canNext,
    canPrevious: m.canPrevious, canSeek: m.canSeek))
  for e in mediaKeys():
    case e.key
    of mkPlay: geckoPlay(key, gmPlay)
    of mkPause: geckoPlay(key, gmPause)
    of mkPlayPause: geckoPlay(key, if m.playing: gmPause else: gmPlay)
    of mkStop: geckoPlay(key, gmStop)
    of mkNext: geckoPlay(key, gmNext)
    of mkPrevious: geckoPlay(key, gmPrevious)
    of mkSeekTo: geckoPlay(key, gmSeek, float(e.ms) / 1000)
    of mkSeekBy: geckoPlay(key, gmSeek, max(0.0, m.position + float(e.ms) / 1000))
    of mkRaise: discard

proc geckoState*(key: string): string =
  ## (0.3) The page's history and its place in each page, as a text: kept with the app's tabs for its next
  ## start ("" none yet). `geckoRestore` gives it back.
  if here(): call("state", key) else: ""

proc geckoRestore*(key, state: string) =
  ## (0.3) The page of `key`, before it is first shown, begins where `geckoState` left it: its history to
  ## go back in, its place on the page.
  if here() and state.len > 2: call("state.set", key, state)

proc geckoSavePdf*(key, path: string) =
  ## (0.3) The page as a PDF into `path`: `geckoPage(key).saved` is `path` once it is there.
  if key in pages: pages[key].saved = ""
  if here(): call("pdf", key, path)

proc geckoLeaveFullScreen*(key: string) =
  ## (0.3) The page's full screen ended (`WebEvent.fullscreen`): what Back does.
  if here(): call("exitfull", key)

proc geckoTranslate*(key: string; to = ""; source = "") =
  ## (0.3) The page put in another language, on the device itself (the languages' files are fetched the first
  ## time): from its own (`source`, "" as the engine found it) into `to` ("": the person's).
  ## `geckoPage(key).shownIn` says it is.
  let p = geckoPage(key)
  let a = if source.len > 0: source else: p.language
  let b = if to.len > 0: to else: p.wanted
  if here() and a.len > 0 and b.len > 0: call("translate", key, a, b)

proc geckoOriginal*(key: string) =
  ## (0.3) The page back in its own language.
  if here(): call("untranslate", key)

proc geckoLanguages*(): seq[tuple[code, name: string]] =
  ## (0.3) The languages pages can be put in ("ar", "Arabic"), as the engine says them (none the first
  ## frames: asked for then).
  if not languagesAsked and here():
    languagesAsked = true
    listen()
    call("langs")
  languages

# ---- passwords ------------------------------------------------------------------------------------------------

type GeckoPassword* = object
  ## (0.3) A password kept (`geckoPasswords`) -- never the password itself.
  id*, site*, user*: string

proc geckoKeepPasswords*(on: bool) =
  ## (0.3) Passwords typed in pages are kept, once the person says so for each, and filled in where they
  ## were typed: in a file of the app's own, encrypted with a key that never leaves the device's key store.
  ## Off as it comes; off again, none is filled in, those kept stay.
  if here(): call("logins", if on: "1" else: "0")

proc geckoPasswords*(): seq[GeckoPassword] =
  ## (0.3) Whose passwords are kept: the sites and the names.
  if not here(): return
  let l = try: parseJson(call("logins.list")) except CatchableError: return
  for x in l.getElems: result.add GeckoPassword(id: x{"guid"}.getStr, site: x{"origin"}.getStr, user: x{"user"}.getStr)

proc geckoForgetPassword*(id: string) =
  ## (0.3) One of `geckoPasswords` let go of.
  if here(): call("logins.remove", id)

# ---- add-ons ----------------------------------------------------------------------------------------------------

type GeckoExtension* = object
  ## (0.99.33) A web extension put in GeckoView (`geckoExtensions`).
  id*, name*, version*: string
  enabled*: bool
  failed*: bool       ## it could not be put in: `id` is the address it was asked from
  about*: string      ## (0.3) what it says it does
  options*: string    ## (0.3) its settings' page: open it in a tab ("" none)

proc geckoExtensions*(): seq[GeckoExtension] =
  ## (0.99.33) The extensions put in (the package's own not among them), as GeckoView last said.
  ## Android with GeckoView only.
  if not here(): return
  listen()
  for item in call("ext").split('\x02'):
    if item.len == 0: continue
    if item[0] == '!':
      result.add GeckoExtension(id: item[1 .. ^1], failed: true)
      continue
    let f = item.split('\x03')
    if f.len >= 4:
      result.add GeckoExtension(id: f[0], name: f[1], version: f[2], enabled: f[3] == "1",
                                about: (if f.len > 4: f[4] else: ""), options: (if f.len > 5: f[5] else: ""))

proc geckoInstallExtension*(url: string; asked = true) =
  ## (0.99.33) A web extension put in from `url` (an .xpi: addons.mozilla.org's, or a file's
  ## address). `asked`: the app has asked the person, it is given what it wants; (0.3) `false`: the
  ## person is asked here, with what it wants in words -- as from addons.mozilla.org's own button.
  ## `geckoExtensions` shows it once in.
  if here():
    listen()
    call("ext.install", url, if asked: "1" else: "0")

proc geckoRemoveExtension*(id: string) =
  ## (0.99.33) The extension `id` taken out.
  if here(): call("ext.remove", id)

proc geckoEnableExtension*(id: string; on: bool) =
  ## (0.99.33) The extension `id` turned on or off.
  if here(): call("ext.enable", id, if on: "1" else: "0")

proc geckoUpdateExtension*(id: string) =
  ## (0.3) A newer version of the extension `id` put in, where there is one.
  if here(): call("ext.update", id)

proc geckoButtons*(key = ""): seq[GeckoButton] =
  ## (0.3) The add-ons' buttons as they are for the page `key` ("" for none): the app draws them in its own
  ## bar, `geckoPressButton` presses one.
  for (page, b) in buttons:
    if page.len > 0 and page != key: continue
    var at = -1
    for i, x in result:
      if x.id == b.id: at = i
    var c = b
    c.icon = icons.getOrDefault(b.id)
    if at < 0: result.add c
    elif page.len > 0: result[at] = c        # (what it says for this page before what it says for all)

proc geckoPressButton*(id: string; key = "") =
  ## (0.3) An add-on's button pressed, on the page `key`: what it does it does, its popup opens.
  if here(): call("ext.click", id, key)

proc geckoPopup*(): tuple[key, addon, title: string] =
  ## (0.3) An add-on's popup that is open: its page's key (`webView("", key = ...)`), whose, its name ("" none).
  popup

proc geckoClosePopup*() =
  ## (0.3) The add-on's popup closed.
  if popup.key.len > 0: webClose(popup.key)
  popup = default(typeof(popup))

# ---- what is asked --------------------------------------------------------------------------------------------------

proc geckoPrompts*(): lent seq[GeckoPrompt] =
  ## (0.3) What waits for the person's answer, the first asked first (`geckoOwnPrompts`: the app shows it).
  asks

proc answer(id: int; j: JsonNode) =
  for i in countdown(asks.high, 0):
    if asks[i].id == id: asks.delete(i)
  call("answer", $id, $j)
  ui.redraw = true

proc geckoAnswer*(id: int; ok = true; yes = true; value = ""; password = ""; ids: openArray[string] = [];
                  files: openArray[string] = []; at = 0) =
  ## (0.3) What is asked answered: `ok` false, the person left it. `yes`: a confirm's OK, "leave", "send again",
  ## "open"; `value`: a text, a name, a date ("2026-12-25", "14:30", "2026-W52", "2026-12-25T14:30"), a color
  ## ("#rrggbb"); `ids`: the lines of a list picked; `files`: files' addresses ("file:///..."); `at`: which of
  ## the `users`.
  answer(id, %*{"ok": ok, "yes": yes, "value": value, "pass": password, "ids": @ids, "files": @files, "at": at})

proc geckoPermissionWords*(p: GeckoPrompt): seq[string] =
  ## (0.3) What an add-on wants to be let do, in words, the most telling first.
  var hosts: seq[string]
  for s in p.sites:
    if s == "<all_urls>" or s.startsWith("*://*/") or s.startsWith("http://*/") or s.startsWith("https://*/"):
      let w = tr("Read and change every page you open")
      if w notin result: result.add w
    else:
      let h = parseUri(s.replace("*://", "https://").replace("*.", "")).hostname
      if h.len > 0 and h notin hosts: hosts.add h
  if result.len == 0 and hosts.len > 0:
    result.add tr("Read and change pages of") & " " & hosts[0 ..< min(3, hosts.len)].join(", ") &
               (if hosts.len > 3: " +" & $(hosts.len - 3) else: "")
  const words = {"tabs": "See your tabs and their addresses", "history": "See your browsing history",
    "bookmarks": "See and change your bookmarks", "downloads": "Download files and see your downloads",
    "notifications": "Show notifications", "webRequest": "See and stop what pages load",
    "declarativeNetRequest": "Stop what pages load", "clipboardRead": "Read what you copied",
    "clipboardWrite": "Put text on the clipboard", "geolocation": "Know where you are",
    "privacy": "Change the browser's privacy settings", "proxy": "Choose the way your traffic goes",
    "nativeMessaging": "Talk to other apps", "management": "See and change your other add-ons",
    "browsingData": "Clear your browsing data", "cookies": "Read and change sites' cookies",
    "unlimitedStorage": "Keep as much as it likes on this device", "scripting": "Run scripts in pages",
    "find": "Read the text of every tab"}
  for x in p.permissions:
    for (k, w) in words:
      if x == k and tr(w) notin result: result.add tr(w)

var
  askText, askPass: string               # (what is typed for the one shown)
  askShown = 0                           # (which)
  askOpen, fileOpen = false
  askDate: Date
  askHour, askMinute: int
  askColor: Color
  askMarks: seq[bool]
  askPick = -1
  askPrivate: bool
  popupOpen = false

proc siteOf(u: string): string =
  result = parseUri(u).hostname
  if result.len == 0: result = u

proc two(n: int): string = align($n, 2, '0')
proc dayText(d: Date): string = align($d.year, 4, '0') & "-" & two(d.month) & "-" & two(d.day)
proc dateOf(s: string; d: var Date): bool =
  try:
    if s.len >= 7:
      d = Date(year: parseInt(s[0 .. 3]), month: clamp(parseInt(s[5 .. 6]), 1, 12), day: (if s.len >= 10: parseInt(s[8 .. 9]) else: 1))
      result = true
  except ValueError: discard

proc begin(p: GeckoPrompt) =
  ## (one that comes up: its boxes as they begin)
  askShown = p.id
  askOpen = true
  fileOpen = true
  askText = p.value
  askPass = ""
  askPrivate = false
  askDate = today()
  (askHour, askMinute) = (12, 0)
  discard dateOf(p.value, askDate)
  let t = p.value.find('T')
  let clock = if t >= 0: p.value[t + 1 .. ^1] elif p.kind == gpTime: p.value else: ""
  if clock.len >= 5:
    try: (askHour, askMinute) = (clamp(parseInt(clock[0 .. 1]), 0, 23), clamp(parseInt(clock[3 .. 4]), 0, 59))
    except ValueError: discard
  askColor = color(0, 0, 0)
  if p.value.len == 7 and p.value[0] == '#':
    try: askColor = color(parseHexInt(p.value[1 .. 2]), parseHexInt(p.value[3 .. 4]), parseHexInt(p.value[5 .. 6]))
    except ValueError: discard
  askMarks.setLen(0)
  askPick = -1
  for i, c in p.choices:
    askMarks.add c.chosen
    if c.chosen: askPick = i
  if p.kind in {gpText, gpSignIn, gpWeek}: focusFirstText(inDialog = true)   # (typed at once: the keyboard with it)

proc askTitle(p: GeckoPrompt): string =
  case p.kind
  of gpAlert: "This page says"
  of gpConfirm, gpText: "This page asks"
  of gpSignIn: "Sign In"
  of gpChoice: "Pick One"
  of gpDate, gpMonth, gpWeek, gpDateTime: "Pick a Date"
  of gpTime: "Pick a Time"
  of gpColor: "Pick a Color"
  of gpFile: "Pick a File"
  of gpPopup: "Open a New Window?"
  of gpRedirect: "Go to Another Site?"
  of gpLeave: "Leave This Page?"
  of gpRepost: "Send the Form Again?"
  of gpShare: "Share"
  of gpSavePassword: "Keep This Password?"
  of gpPickPassword: "Fill In a Password"
  of gpAccount: "Pick an Account"
  of gpPolicy: "Sign In With Another Site"
  of gpAddon: "Put In This Add-on?"
  of gpAddonMore: "Allow the Add-on More?"
  of gpAddonUpdate: "Update the Add-on?"

proc drawAsk(p: GeckoPrompt) =
  ## (the first of what waits, in a dialog of the kit's)
  let id = p.id
  if p.kind == gpFile and hasSystemFiles():
    # (the system's own picker, over the app)
    var path = ""
    if systemFileDialog(fileOpen, path, false, "gecko-file:" & $id, p.accept.split(',')): geckoAnswer(id, files = ["file://" & path])
    elif not fileOpen: geckoAnswer(id, ok = false)
    return
  if p.kind == gpShare:
    geckoAnswer(id, yes = sys.share(text = p.text, url = p.site))
    return
  var done, no = false                   # (answered; left)
  template pair(yes, other: string; body: untyped) =
    space 4
    case buttonRow([yes, other])
    of 1:
      body
      done = true
    of 2: no = true
    else: discard
  dialogAsAlert()                        # (a small box over the page that asks, on a phone too)
  if beginDialog(askOpen, askTitle(p), (if p.kind in {gpDate, gpMonth, gpTime, gpDateTime}: 286 else: 400)):
    case p.kind
    of gpAlert:
      paragraph p.text
      space 4
      if buttonRow(["OK"]) == 1: no = true
    of gpConfirm:
      paragraph p.text
      space 4
      case buttonRow(["OK", "Cancel"])
      of 1: (geckoAnswer(id); done = true)
      of 2: (geckoAnswer(id, yes = false); done = true)
      else: discard
    of gpText:
      paragraph p.text
      accessName(p.text)
      edit(askText)
      pair("OK", "Cancel"): geckoAnswer(id, value = askText)
    of gpSignIn:
      label siteOf(p.site), bold = true
      if p.wrong: label("That name or password was not right", color = badColor())
      if p.text.len > 0: paragraph p.text
      if not p.passwordOnly:
        label "Name"
        edit(askText)
      label "Password"
      edit(askPass, password = true)
      pair("Sign In", "Cancel"): geckoAnswer(id, value = askText, password = askPass)
    of gpChoice:
      if p.text.len > 0: paragraph p.text
      beginScroll(min(dp(360), max(1, p.choices.len) * max(CtrlH + Gap, dp(30)) + 2 * Pad), "gecko-choice" & $id, framed = false)
      for i, c in p.choices:
        if c.line: separator()
        elif c.heading: label(c.label, bold = true)
        elif p.several: checkbox(c.label, askMarks[i], enabled = not c.disabled)
        elif radio(c.label, askPick, i, enabled = not c.disabled):
          geckoAnswer(id, ids = [c.id])
          done = true
      endScroll()
      if done: discard
      elif not p.several:
        space 4
        if buttonRow(["Cancel"]) == 1: no = true
      else:
        pair("OK", "Cancel"):
          var ids: seq[string]
          for i, c in p.choices:
            if askMarks[i]: ids.add c.id
          geckoAnswer(id, ids = ids)
    of gpDate, gpMonth, gpDateTime, gpTime, gpWeek:
      if p.kind == gpWeek:
        paragraph "The week, as 2026-W52"
        edit(askText)
      elif p.kind != gpTime:
        var low, high: Date
        discard dateOf(p.low, low)
        discard dateOf(p.high, high)
        calendar(askDate, minDate = low, maxDate = high)
      if p.kind in {gpDateTime, gpTime}: timePicker(askHour, askMinute)
      let clock = two(askHour) & ":" & two(askMinute)
      space 4
      case buttonRow(["Set", "Clear", "Cancel"])
      of 1:
        geckoAnswer(id, value = case p.kind
          of gpDate: dayText(askDate)
          of gpMonth: dayText(askDate)[0 .. 6]
          of gpDateTime: dayText(askDate) & "T" & clock
          of gpTime: clock
          else: askText)
        done = true
      of 2: (geckoAnswer(id, value = ""); done = true)
      of 3: no = true
      else: discard
    of gpColor:
      colorPicker(askColor)
      pair("OK", "Cancel"): geckoAnswer(id, value = hexOf(askColor))
    of gpFile:
      paragraph "No file can be picked on this system."
      if buttonRow(["OK"]) == 1: no = true
    of gpPopup, gpRedirect:
      paragraph p.site
      space 4
      case buttonRow(["Open", "Block"])
      of 1: (geckoAnswer(id); done = true)
      of 2: (geckoAnswer(id, yes = false); done = true)
      else: discard
    of gpLeave, gpRepost:
      paragraph(if p.kind == gpLeave: "What you typed there may be lost."
                else: "Loading this page again sends what you filled in once more: an order could be placed twice.")
      space 4
      case buttonRow([(if p.kind == gpLeave: "Leave" else: "Send Again"), (if p.kind == gpLeave: "Stay" else: "Cancel")])
      of 1: (geckoAnswer(id); done = true)
      of 2: (geckoAnswer(id, yes = false); done = true)
      else: discard
    of gpSavePassword:
      label siteOf(p.site), bold = true
      if p.value.len > 0: label p.value
      paragraph "It is encrypted, and stays on this device."
      pair("Keep", "Not Now"): geckoAnswer(id)
    of gpPickPassword, gpAccount:
      if p.site.len > 0: label siteOf(p.site), bold = true
      for i, u in p.users:
        if button(if u.len > 0: u else: "No name", w = available()):
          geckoAnswer(id, at = i)
          done = true
          break
      space 4
      if not done and buttonRow(["Cancel"]) == 1: no = true
    of gpPolicy:
      label siteOf(p.site), bold = true
      paragraph tr("It will share your name, e-mail and picture with") & " " & p.text & "."
      pair("Continue", "Cancel"): geckoAnswer(id)
    of gpAddon, gpAddonMore, gpAddonUpdate:
      label p.title, bold = true
      let l = geckoPermissionWords(p)
      if l.len == 0: paragraph "It asks for nothing special."
      else:
        label "It will be able to:"
        for w in l: paragraph "\u2022 " & w
      if p.kind == gpAddon: checkbox("Let it work in private pages", askPrivate)
      pair((if p.kind == gpAddon: "Put In" else: "Allow"), "Cancel"):
        answer(id, %*{"ok": true, "private": askPrivate})
    of gpShare: discard
    endDialog()
  if done: askOpen = false
  elif no or not askOpen: geckoAnswer(id, ok = false, yes = false)

proc drawGecko() {.nimcall.} =
  # (the words of a page that did not open, and its button's color, as the app's are)
  if not lookSent.sent or lookSent.accent != accentColor() or lookSent.lang != uiLanguage(): sendSettings()
  if popup.key.len > 0 and not geckoOwnPopups:
    popupOpen = true
    if beginDialog(popupOpen, popup.title, 420):
      webView("", height = min(dp(520), ui.h - dp(140)), key = popup.key, engineName = "gecko")
      endDialog()
    if not popupOpen: geckoClosePopup()
  if asks.len > 0 and not geckoOwnPrompts:
    let p = asks[0]
    if askShown != p.id: begin(p)
    drawAsk(p)
