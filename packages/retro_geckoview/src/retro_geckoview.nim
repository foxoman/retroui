## retro_geckoview: GeckoView, Firefox's engine, as an engine of Retro Nim UI's `webView` in an
## Android app (arm64) -- for a browser: each page a GeckoSession of one GeckoRuntime, drawn by
## GeckoDisplay into a surface the kit lays out where the app draws the page (over its drawing or
## under it), its touches, wheel, keys and on-screen keyboard given to the page. What the kit's
## webView has for the system's WebView it has here too -- back and forward, scripts, the
## downloads, the permissions, a picture of the page, a page let go of and brought back
## (`webSuspend`), find in page, a long press's menu, a new window told the app, each page's
## settings (`webDesktopMode`, `webUserAgent`), each request's rules (`webRules`), scripts and
## styles of each site (`webInject`) -- and what only GeckoView gives: cookies kept apart per
## profile (`webProfile`), private pages, tracking protection, web extensions. On every other
## system the engine is not there (`webEngineNames` leaves it out): the system's pages.
##
## .. code-block:: nim
##   import retroui, retro_geckoview
##   useWebEngine("gecko")                    # (every webView: GeckoView, where it is here)
##   app "Browser", 900, 600:
##     discard webView("https://nim-lang.org", key = "tab1")
##
## Its Java is built against GeckoView, which the APK takes from Mozilla's Maven (README).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/[json, os, strutils, tables]
import retroui, retroui/[glue, webnative, systemfiles]

retroGlue(android = "android")

const geckoClass = "org.retro.gecko.RetroGecko"

when defined(android):
  var
    placed: Table[string, bool]          # (the pages laid out: under the drawing or over it)
    noteHook = false
    told = 0                             # (0.99.33: how many times a page said it changed)
    fileAsks: Table[string, bool]        # (0.99.33: pages whose file input waits for the picker)
    keysSent = 0                         # (0.99.33: the app's shortcuts as last told, `webAppKeys`)

  proc call(what: string; args: varargs[string]): string = glueCall(geckoClass, what, args)

  proc gAvailable(): bool = call("available") == "1"

  proc gShow(key: string; r: Rect; url: string; zoom: float) =
    if not noteHook:
      noteHook = true
      onGlue("gecko", proc (event, data: string) =   # (a page said something: taken now)
        inc told
        ui.redraw = true)
    discard call("show", key, url, $zoom)

  proc gPlace(key: string; r: Rect; under: bool) =
    glueView("gecko:" & key, r, under = under)
    placed[key] = under
    if keysSent != webAppKeysVersion():
      keysSent = webAppKeysVersion()
      discard call("keys", webAppKeysText().split('\t'))
    # (0.99.33: a page's file input -- the system's picker, its file given to the page; left, none)
    if fileAsks.hasKey(key):
      var open = fileAsks[key]
      var path = ""
      if systemFileDialog(open, path, false, "gecko-file:" & key):
        discard call("file", key, "file://" & path)
        fileAsks.del key
      elif not open:
        discard call("file", key)
        fileAsks.del key
      else: fileAsks[key] = open

  proc gHide(key: string) = discard call("hide", key)
  proc gSuspend(key: string) = discard call("hide", key)
  proc gClose(key: string) =
    placed.del key
    closeGlueView("gecko:" & key)
    discard call("close", key)
  proc gNav(key: string; what: WebNav) =
    case what
    of wnBack: discard call("back", key)
    of wnForward: discard call("forward", key)
    of wnReload: discard call("reload", key)
    of wnStop: discard call("stop", key)
    of wnPrint: discard
  proc gRun(key, js: string) = discard call("run", key, js)
  proc gAllow(key: string; hosts: seq[string]) = discard call("allow", @[key] & hosts)
  proc gTake(key: string): WebNativeState =
    result = webInfoState(call("info", key))
    if result.fileAsked:
      if hasSystemFiles(): fileAsks[key] = true
      else: discard call("file", key)      # (no picker here: the page told none)
  proc gTold(): int = told
  proc gSnap(key: string) =
    discard call("snap", key, getTempDir() / ("gecko-" & $getCurrentProcessId() & "-" & key & ".png"))
  proc gPermit(key: string; allowed: set[WebPermission]) =
    var l = ""
    for p in allowed:
      if l.len > 0: l.add ','
      l.add ($p)[2 .. ^1].toLowerAscii
    discard call("permit", key, l)
  proc gRestore(key: string) = discard   # (shown again, it comes back by itself)
  proc gFind(key, text: string; forward: bool) = discard call("find", key, if forward: "1" else: "0", text)
  proc gSetting(key, name, value: string) = discard call("set", key, name, value)
  proc gRules(rules: seq[WebRule]) =
    var a = newJArray()
    for r in rules: a.add %*[r.pattern, ($r.action)[2 .. ^1].toLowerAscii, r.to]
    discard call("rules", $a)
  proc gInject(items: seq[WebInjection]) =
    var a = newJArray()
    for it in items: a.add %*{"site": it.site, "js": it.js, "css": it.css, "atStart": it.atStart}
    discard call("inject", $a)
  proc gCaps(): set[WebCapability] =
    for c in call("caps").split(','):
      for k in WebCapability:
        if ($k)[2 .. ^1].toLowerAscii == c: result.incl k

  registerWebEngine("gecko", WebEngineProcs(
    available: gAvailable, show: gShow, hide: gHide, close: gClose, suspend: gSuspend, nav: gNav,
    run: gRun, allow: gAllow, take: gTake, snap: gSnap, permit: gPermit, restore: gRestore,
    find: gFind, setting: gSetting, rules: gRules, inject: gInject, caps: gCaps, place: gPlace,
    told: gTold))
else:
  # (no GeckoView here: the engine registered as not there, the system's pages instead)
  proc gNone(): bool = false
  registerWebEngine("gecko", WebEngineProcs(available: gNone))

type
  GeckoExtension* = object
    ## (0.99.33) A web extension put in GeckoView (`geckoExtensions`).
    id*, name*, version*: string
    enabled*: bool
    failed*: bool       ## it could not be put in: `id` is the address it was asked from
  GeckoTracking* = enum
    ## (0.99.33) How much of the trackers GeckoView keeps out, every page (`geckoTracking`).
    gtOff, gtStandard, gtStrict

proc geckoExtensions*(): seq[GeckoExtension] =
  ## (0.99.33) The extensions put in (the package's own not among them), as GeckoView last said --
  ## asked again each call, the answer here a frame or so later. Android with GeckoView only.
  when defined(android):
    for item in call("ext").split('\x02'):
      if item.len == 0: continue
      if item[0] == '!':
        result.add GeckoExtension(id: item[1 .. ^1], failed: true)
        continue
      let f = item.split('\x03')
      if f.len >= 4: result.add GeckoExtension(id: f[0], name: f[1], version: f[2], enabled: f[3] == "1")

proc geckoInstallExtension*(url: string) =
  ## (0.99.33) A web extension put in from `url` (an .xpi: addons.mozilla.org's, or a file's
  ## address), given what it asks for -- ask the person first. `geckoExtensions` shows it once in.
  when defined(android): discard call("ext.install", url)
  else: discard url

proc geckoRemoveExtension*(id: string) =
  ## (0.99.33) The extension `id` taken out.
  when defined(android): discard call("ext.remove", id)
  else: discard id

proc geckoEnableExtension*(id: string; on: bool) =
  ## (0.99.33) The extension `id` turned on or off.
  when defined(android): discard call("ext.enable", id, if on: "1" else: "0")
  else: discard (id, on)

proc geckoTracking*(level: GeckoTracking) =
  ## (0.99.33) How much GeckoView keeps trackers out, every page: none, its standard lists, or
  ## strict (more pages may break).
  when defined(android): discard call("tracking", $ord(level))
  else: discard level

proc geckoBlockList*(hosts: openArray[string]; patterns: openArray[string] = [];
                     spared: openArray[string] = []) =
  ## `webBlockList` for GeckoView's pages: what its built-in extension refuses for every page --
  ## the sites of `hosts` and those under them, the addresses `patterns` match (`*` any run of
  ## letters), nothing on the pages of the `spared` sites. Each refused is counted
  ## (`WebEvent.kept`).
  when defined(android):
    discard call("block", $(%*{"hosts": @hosts, "patterns": @patterns, "spared": @spared}))
  else:
    discard (hosts.len, patterns.len, spared.len)
