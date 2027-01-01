## The system's own browser engine for `webView` (in `htmlview`): what the
## app sees of it is the same everywhere -- a page placed over the widget,
## its address, title and loading, Back and Forward, JavaScript run in it,
## messages from the page (`retro.post(text)` in its scripts) and to it (a
## `retro` event on its `window`), the addresses it may open, its zoom.
##
## - Android, in an APK: the phone's WebView (`tools/android/RetroWeb.java`,
##   reached through `systemCall`).
## - Linux and BSD (the X11 driver, Termux:X11 too): WebKitGTK
##   (`libwebkit2gtk-4.1`), loaded when the first page is shown -- nothing to
##   link; without it there is no system engine. It runs in a thread of its
##   own (GTK's), its window put inside the app's.
## - Windows (the WinAPI driver): WebView2, the Edge engine Windows 10 and 11
##   have, found where Windows keeps it (WebView2Loader.dll is used when it is
##   beside the program, and needed by nothing).
## - macOS and iOS (the Cocoa and UIKit drivers): WKWebView (WebKit, part of
##   the system), reached through the Objective-C runtime.
##
## Other drivers (SDL, GTK 4, Siwin) have none: `webView` shows pages the
## kit's way there.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, uri, os, locks, tables, json]
import uirelays/target
import uirelays/[coords, services]
import uirelays/input except sleep   # (0.99.19: `WebInput`'s keys; os's sleep)
import gfx

type
  WebNav* = enum
    ## What `webNativeNav` asks of a page.
    wnBack, wnForward, wnReload, wnStop, wnPrint
  WebPermission* = enum
    ## What a page may ask to use (`webPermit`).
    wpCamera, wpMicrophone, wpLocation, wpNotifications
  WebInputKind* = enum
    ## (0.99.19) What `WebInput` says happened.
    wiMove, wiDown, wiUp, wiWheel, wiKey, wiText, wiFocus, wiBlur, wiLeave
  WebInput* = object
    ## (0.99.19) What the user did to a page drawn in the app's frame (`webView(..., inFrame =
    ## true)`), handed to its engine (`webNativeInput`): where, in the page's pixels.
    kind*: WebInputKind
    x*, y*: int
    button*: int                ## (wiDown, wiUp) 1 the left, 2 the middle, 3 the right
    dx*, dy*: float             ## (wiWheel) notches: > 0 to the right, down
    key*: KeyCode               ## (wiKey) the key pressed
    mods*: set[Modifier]        ## Ctrl, Alt, Shift held
    text*: string               ## (wiText) what was typed (UTF-8)
  WebDownload* = object
    ## A file a page downloads (into the user's Downloads folder).
    url*: string
    file*: string               ## where it goes ("" until it is known)
    progress*: int              ## 0..100
    done*, failed*: bool
    name*: string               ## (0.99.32) its file's name as the site gives it ("" not told)
    mime*: string               ## ... its type ("application/pdf")
    size*: int64                ## ... its size, bytes (-1 not told)
  WebSecurity* = enum
    ## (0.99.32) How safely a page came (`WebEvent.security`).
    wsUnknown,                  ## not said (a local page, the engine does not tell)
    wsSecure,                   ## over https, its certificate good
    wsInsecure,                 ## over plain http
    wsBroken                    ## its certificate wrong, or parts of it over http
  WebMenu* = object
    ## (0.99.32) A long press or a right click in a page (`WebEvent.menu`): what was under it --
    ## the app shows its own menu.
    shown*: bool                ## one came this frame
    x*, y*: int                 ## where, the page's pixels
    link*: string               ## a link's address ("" none)
    image*: string              ## an image's address ("" none)
    text*: string               ## the text selected, or the link's ("" none)
  WebCapability* = enum
    ## (0.99.32) What an engine can do (`webCapabilities`).
    wcSessions,                 ## many pages, any number of them shown at once
    wcSuspend,                  ## a page let go of and brought back, its history and place kept
    wcSnapshot,                 ## a picture of a page (`webSnapshot`)
    wcFind,                     ## find in the page, its matches counted (`webFind`)
    wcContextMenu,              ## a long press or a right click told (`WebEvent.menu`)
    wcNewWindow,                ## a page's new window told, the app deciding (`WebEvent.windows`)
    wcIntercept,                ## each request allowed or blocked (`webRules`)
    wcRedirect,                 ## ... or sent elsewhere
    wcInject,                   ## scripts and styles put in each site's pages (`webInject`)
    wcUserAgent,                ## the engine's name for itself set (`webUserAgent`)
    wcDesktopMode,              ## a computer's pages asked for (`webDesktopMode`)
    wcForceDark,                ## pages made dark (`webForceDark`)
    wcProfiles,                 ## cookies and storage kept apart per group (`webProfile`)
    wcPrivate,                  ## a page that leaves nothing on the disk
    wcExtensions,               ## web extensions installed (GeckoView)
    wcTrackingProtection,       ## trackers kept out by the engine itself
    wcInFrame,                  ## drawn in the app's own frame, under its controls
    wcZoom,                     ## (0.99.33) each page's own zoom (`webZoom`)
    wcFileChooser               ## (0.99.33) a page's file input answered with the system's picker
  WebRuleAction* = enum
    ## (0.99.32) What a `WebRule` does to a request.
    wrAllow, wrBlock, wrRedirect
  WebRule* = object
    ## (0.99.32) A rule for each request a page makes (`webRules`): `pattern` a site ("ads.com":
    ## it and its subdomains) or an address with `*` ("*://*/track*"); `to` the address a
    ## redirect goes to.
    pattern*: string
    action*: WebRuleAction
    to*: string
  WebInjection* = object
    ## (0.99.32) A script and a style put in a site's pages (`webInject`): `site` as a rule's
    ## pattern ("" every site), `atStart` as the page begins (else when it has loaded).
    site*: string
    js*, css*: string
    atStart*: bool
  WebNativeState* = object
    ## A page as the system's engine has it now.
    url*, title*: string
    progress*: int              ## 0..100
    canBack*, canForward*: bool
    backOut*: bool              ## (Android) Back with no page before
    notes*: seq[string]         ## what the page posted since the last look
                                ## (`retro.post`; "\1id\1json": a script's answer)
    blocked*: seq[string]       ## addresses it was kept from (not allowed)
    focused*: bool              ## it has the keyboard
    asked*: seq[WebPermission]  ## what it asked to use and was not allowed
    downloads*: seq[WebDownload]  ## files it downloads (the state of each, as it changes)
    snapshot*: Bitmap           ## a new picture of the page (`webNativeSnap`), else nil
    kept*: int                  ## requests the block list kept it from since the last
                                ## look (where the engine tells: WebView2, Android)
    fullscreen*: bool           ## an element of the page is full screen now (the
                                ## engine says so: the page cannot pretend it)
    gone*: bool                 ## (0.99.19, Android) its engine went (crashed, or let go
                                ## for memory): the page is made afresh when shown again
    favicon*: string            ## (0.99.32) its icon: a PNG's path, or its address ("" none yet)
    security*: WebSecurity      ## ... how safely it came
    windows*: seq[string]       ## ... the addresses it asked to open in a new window
    windowKeys*: seq[string]    ## (0.99.52) ... the key of each it has already made ("" none made)
    alone*: tuple[w, h: int]    ## (0.99.52) ... the size of its video shown alone (`webVideoAlone`; 0: none)
    aloneTold*: bool            ## ... said this time
    menu*: WebMenu              ## ... a long press or a right click in it
    findCurrent*, findTotal*: int   ## ... find in page: the match shown, how many (-1: none asked)
    fileAsked*: bool            ## (0.99.33) ... a file input pressed: files to give (`fileAccept`,
    fileMultiple*: bool         ## ... several), answered by the engine's own call
    fileAccept*: string         ## ... the kinds it takes ("image/*,.pdf"; "": any)
    appKeys*: seq[int]          ## (0.99.33) ... the app's shortcuts pressed in it (`webAppKeys`'
                                ## indexes): the app's, not the page's


var webPageBase* = ""
  ## The address an "html:" page comes from in WKWebView (iOS, macOS) -- its origin, and the
  ## Referer of what it loads: YouTube's player asks for it, the app's identifier as the host
  ## ("https://net.foxoman.retromusic/"). "": the app's bundle identifier so. (In an Android
  ## app an "html:" page always comes from "https://" & the app's package & "/".)

const
  NoSystemDriver = defined(sdl2) or defined(sdl3) or defined(gtk4) or
    defined(features.uirelays.siwin) or defined(features.uirelays.figDrawSiwin) or
    defined(figDrawSiwin) or defined(features.uirelays.figDrawWindy) or
    defined(figDrawWindy) or defined(features.uirelays.figDrawSiwinGpu) or
    defined(wayland) or           # (WebKitGTK's windows go inside an X11 window)
    defined(wasm)                 # (a browser page: its iframes, `webnative_web`)
  WebGtk = not androidApp and not NoSystemDriver and
    (defined(linux) or defined(freebsd) or defined(openbsd) or defined(netbsd) or
     defined(dragonfly) or defined(android))
  WebWin = defined(windows) and not NoSystemDriver
  WebWk = (defined(macosx) or defined(ios)) and not NoSystemDriver


var webFramesBySnapshot* = false
  ## (0.99.20) A page drawn in the app's frame (`webView(..., inFrame = true)`) where the engine
  ## cannot draw it there itself -- WKWebView (macOS), WebView2 (Windows) -- by its snapshots
  ## instead: the system's view off the window's pixels, about ten of its pictures a second drawn
  ## by the kit, a press, the wheel and typing given to the page as its own events (a script).
  ## Off: the system's view as before. CI checks it on macOS and Windows (the live check's frame
  ## page); a phone keeps its view.

proc webInputScript*(e: WebInput): string =
  ## (0.99.20) What the user did, as a script for the page: its events where they would be --
  ## the point in the page's pixels made CSS pixels by its `devicePixelRatio` -- for an engine
  ## that takes no input of its own off the screen (`webFramesBySnapshot`). "" for what it leaves.
  let at = "var r=window.devicePixelRatio||1,x=" & $e.x & "/r,y=" & $e.y & "/r," &
           "t=document.elementFromPoint(x,y)||document.body;"
  proc fire(names: openArray[string]; button: int): string =
    result = "["
    for i, n in names: result.add (if i > 0: "," else: "") & escapeJson(n)
    result.add "].forEach(function(n){t.dispatchEvent(new MouseEvent(n,{bubbles:true," &
               "cancelable:true,view:window,clientX:x,clientY:y,button:" & $max(0, button - 1) & "}))});"
  case e.kind
  of wiDown:
    "(function(){" & at & fire(["pointerdown", "mousedown"], e.button) &
      "if(t.focus)t.focus()})()"
  of wiUp:
    "(function(){" & at & fire(if e.button == 3: @["pointerup", "mouseup", "contextmenu"]
                               else: @["pointerup", "mouseup", "click"], e.button) & "})()"
  of wiWheel:
    "window.scrollBy(" & $int(e.dx * 48) & "," & $int(e.dy * 48) & ")"
  of wiText:
    "document.execCommand('insertText',false," & escapeJson(e.text) & ")"
  of wiKey:
    case e.key
    of KeyBackspace: "document.execCommand('delete')"
    of KeyDelete: "document.execCommand('forwardDelete')"
    of KeyEnter:
      "(function(){var a=document.activeElement;if(!a)return;if(a.form&&a.tagName!='TEXTAREA')" &
        "{if(a.form.requestSubmit)a.form.requestSubmit();else a.form.submit()}" &
        "else if(a.tagName=='TEXTAREA'||a.isContentEditable)document.execCommand('insertText',false,'\\n');" &
        "else a.click()})()"
    of KeyEsc: "document.activeElement&&document.activeElement.blur()"
    else: ""
  of wiBlur: "document.activeElement&&document.activeElement.blur()"
  of wiMove, wiFocus, wiLeave: ""

proc allowedBy*(hosts: openArray[string]; url: string): bool =
  ## Whether `url` may be opened in a page that is allowed `hosts` (none:
  ## anything): its host is one of them or under one ("nim-lang.org" lets
  ## "forum.nim-lang.org" in). Local pages, the app's own (`webNativeAppUrl`),
  ## `about:`, `data:` and `blob:` always may.
  if hosts.len == 0: return true
  let l = url.toLowerAscii
  if l.startsWith("file:") or l.startsWith("about:") or l.startsWith("data:") or
     l.startsWith("blob:") or l.startsWith("javascript:") or l.startsWith("app:") or
     l.startsWith("https://app.local/") or
     l.startsWith("https://appassets.androidplatform.net/app/"): return true
  let host = try: parseUri(url).hostname.toLowerAscii except CatchableError: ""
  if host.len == 0: return true
  for h in hosts:
    let x = h.toLowerAscii.strip
    if x.len > 0 and (host == x or host.endsWith("." & x)): return true
  false

proc fileUrl*(path: string): string =
  ## A local path as a `file://` address.
  var p = path.replace('\\', '/')
  if p.len >= 2 and p[1] == ':': p = "/" & p          # C:/... -> /C:/...
  result = "file://"
  for c in p:
    if c in {'a'..'z', 'A'..'Z', '0'..'9', '/', '-', '_', '.', '~', ':'}: result.add c
    else: result.add '%' & toHex(ord(c), 2)

var
  appFolderLock: Lock
  appFolder {.guard: appFolderLock.}: string
initLock appFolderLock

var
  startLock: Lock
  startScripts {.guard: startLock.}: Table[string, string]
initLock startLock

proc webNativeStartScript*(key, js: string) =
  ## A script for every page of the view `key`, before the page's own: given
  ## to the view when it is made.
  withLock startLock: startScripts[key] = js

proc startScriptOf(key: string): string {.used, gcsafe.} =
  ## (the view `key`'s start script, "" for none)
  {.cast(gcsafe).}:
    withLock startLock: result = startScripts.getOrDefault(key)

var
  blockLock: Lock
  blockHosts {.guard: blockLock.}: seq[string]
  blockPatterns {.guard: blockLock.}: seq[string]
  blockSpared {.guard: blockLock.}: seq[string]
  blockGen {.guard: blockLock.}: int      # (changed with each list)
initLock blockLock

proc hostsOf(list: openArray[string]): seq[string] =
  for x in list:
    let t = x.strip.toLowerAscii
    if t.len > 0 and t.allCharsInSet({'a'..'z', '0'..'9', '-', '.', '_'}): result.add t

proc webNativeBlock*(hosts, patterns: openArray[string]; spared: openArray[string] = []) =
  ## What every view's engine refuses to fetch: the sites of `hosts` (and
  ## those under them) and the addresses `patterns` match (`*` any run of
  ## letters) -- but nothing on the pages of `spared` sites (and those
  ## under them). Given to the views made after it.
  var p: seq[string]
  for x in patterns:
    if x.strip.len > 0: p.add x.strip
  let h = hostsOf(hosts)
  let s = hostsOf(spared)
  withLock blockLock:
    blockHosts = h
    blockPatterns = p
    blockSpared = s
    inc blockGen

proc blockListNow(): tuple[hosts, patterns, spared: seq[string]; gen: int] {.used, gcsafe.} =
  {.cast(gcsafe).}:
    withLock blockLock: result = (blockHosts, blockPatterns, blockSpared, blockGen)

proc isUnder*(host: string; sites: openArray[string]): bool =
  ## `host` is one of `sites` or under one ("www.example.com", "example.com").
  let h = host.toLowerAscii
  for d in sites:
    if h == d or h.endsWith("." & d): return true

proc wildRegex*(pattern: string): string =
  ## `pattern` (`*` any run of letters) as a regular expression from its
  ## start, as WebKit's content rules and Java take it.
  result = "^"
  for c in pattern:
    case c
    of '*': result.add ".*"
    of '.', '?', '+', '(', ')', '[', ']', '{', '}', '\\', '^', '$', '|': result.add '\\' & c
    else: result.add c

proc hostRegex*(host: string): string =
  ## A regular expression for the addresses of `host` and the sites under it.
  "^[a-z]+://([a-z0-9_-]+\\.)*" & host.replace(".", "\\.") & "[:/]"

proc contentRules*(hosts, patterns: openArray[string]; spared: openArray[string] = []): string =
  ## WebKit's content rules (JSON) that block `hosts` and `patterns`, not
  ## on the pages of `spared`.
  var rules: seq[string]
  for h in hosts: rules.add hostRegex(h)
  for p in patterns: rules.add wildRegex(p)
  var unless = ""
  if spared.len > 0:
    unless = ",\"unless-top-url\":["
    for i, s in spared:
      if i > 0: unless.add ','
      unless.add escapeJson(hostRegex(s))
    unless.add ']'
  result = "["
  for i, r in rules:
    if i > 0: result.add ','
    result.add "{\"trigger\":{\"url-filter\":" & escapeJson(r) & unless &
      "},\"action\":{\"type\":\"block\"}}"
  result.add "]"

proc webNativeAppFolder*(folder: string) =
  ## The folder whose files pages get at the app's own address
  ## (`webNativeAppUrl`): an app's web part, shipped with it.
  withLock appFolderLock: appFolder = folder

proc appFolderNow(): string {.used, gcsafe.} =
  {.cast(gcsafe).}:
    withLock appFolderLock: result = appFolder

proc webNativeAppFolderNow*(): string =
  ## (0.99.20) The folder `webNativeAppFolder` set ("" none): an engine of a package's (CEF) serves
  ## the app's own pages from it.
  appFolderNow()

proc appFile(path: string): string {.used, gcsafe.} =
  ## The file of the app's folder an address's path names ("": none, or
  ## one outside it).
  let base = appFolderNow()
  if base.len == 0: return ""
  var p = decodeUrl(path)
  let q = p.find({'?', '#'})
  if q >= 0: p = p[0 ..< q]
  p = p.strip(leading = true, trailing = false, chars = {'/'})
  if p.len == 0: p = "index.html"
  for part in p.split('/'):
    if part == "..": return ""
  result = base / p
  if dirExists(result): result = result / "index.html"
  if not fileExists(result): result = ""

proc mimeOf*(path: string): string =
  ## The MIME type of a file the app's address serves, by its extension.
  case path.splitFile.ext.toLowerAscii
  of ".html", ".htm": "text/html"
  of ".js", ".mjs": "text/javascript"
  of ".css": "text/css"
  of ".json", ".map": "application/json"
  of ".svg": "image/svg+xml"
  of ".png": "image/png"
  of ".jpg", ".jpeg": "image/jpeg"
  of ".gif": "image/gif"
  of ".webp": "image/webp"
  of ".ico": "image/x-icon"
  of ".woff": "font/woff"
  of ".woff2": "font/woff2"
  of ".ttf": "font/ttf"
  of ".otf": "font/otf"
  of ".wasm": "application/wasm"
  of ".mp4": "video/mp4"
  of ".webm": "video/webm"
  of ".mp3": "audio/mpeg"
  of ".ogg": "audio/ogg"
  of ".wav": "audio/wav"
  of ".pdf": "application/pdf"
  of ".txt", ".md": "text/plain; charset=utf-8"
  of ".xml": "application/xml"
  else: "application/octet-stream"

proc downloadsFolder(): string {.used.} =
  result = standardFolder("downloads")
  if result.len == 0: result = getHomeDir() / "Downloads"

proc webToolsWanted(): bool {.used.} =
  ## The engine's developer tools (Inspect Element...) are offered: only with
  ## $RETRO_WEB_TOOLS=1, while making an app.
  getEnv("RETRO_WEB_TOOLS") == "1"

# (0.99.1, in every frame where the engine puts the start script in each: `webMute` reaching
# the page's frames of other sites -- the top's mute posted down to each, a frame made later
# asking its parent; a frame of the same site is reached straight)
const frameMuteListener* =
  "(function(){if(window.__retroMuteL)return;window.__retroMuteL=1;" &
  "function a(m){window.__retroMute=m;try{document.querySelectorAll('video,audio').forEach(" &
  "function(e){try{e.muted=m}catch(x){}})}catch(x){}" &
  "for(var i=0;i<frames.length;i++)try{frames[i].postMessage({__retroMute:m},'*')}catch(x){}}" &
  "window.__retroMuteAll=a;" &
  "addEventListener('message',function(e){var d=e.data;if(!d)return;" &
  "if(typeof d.__retroMute==='boolean')a(d.__retroMute);" &
  "else if(d.__retroMuteAsk&&typeof window.__retroMute==='boolean'&&e.source)" &
  "try{e.source.postMessage({__retroMute:window.__retroMute},'*')}catch(x){}});" &
  "document.addEventListener('play',function(e){if(window.__retroMute&&e.target)" &
  "try{e.target.muted=true}catch(x){}},true);" &
  "if(window.parent!==window)try{parent.postMessage({__retroMuteAsk:1},'*')}catch(x){}})();"

proc shimFor(post: string): string {.used.} =
  ## The script put in every page before its own: `retro.post(text)`.
  "(function(){if(window.retro&&window.retro.post)return;" &
    "window.retro={post:function(m){" & post & "(String(m));}};})();"

# ---- an engine telling the app (0.99.33) ---------------------------------------------------------

var webTold: int                       # (how many times an engine said a page changed)
var webShareProcess* = getEnv("RETRO_WEB_SHARE") != "0"
  ## (0.99.34) Pages of the system's engine made beside one open share its web process where the
  ## engine lets them (WebKitGTK: `related-view`) -- each page after the first some 70 MB less. A
  ## page that brings its process down brings down the others with it: false (or
  ## RETRO_WEB_SHARE=0) gives each page a process of its own, as before.

proc setWebShareProcess*(on: bool) =
  ## (0.99.37) Pages made from now on share their web process, or not (`webShareProcess`: read it).
  webShareProcess = on
var webNativeTells* = false
  ## (0.99.33) Whether this system's engine says when a page changed (`webNativeChanged`): its
  ## pages are taken then -- and every 5 seconds --, not looked at every second at rest.
  ## WebKitGTK's does; Android's WebView says it through `systemRelays.webChanged`.

proc webNativeChanged*() {.gcsafe.} =
  ## (0.99.33) An engine, from any thread: something of a page changed -- the app woken to take it.
  discard atomicInc(webTold)
  interruptWaitEvent()

var
  appKeyLock: Lock
  appKeyList: seq[tuple[key: KeyCode; mods: set[Modifier]]]
  appKeyVersion: int
initLock(appKeyLock)

proc webAppKeysVersion*(): int = appKeyVersion
  ## (0.99.33: how many times the app's shortcuts were set -- an engine tells its side again)

proc setWebAppKeys*(keys: openArray[tuple[key: KeyCode; mods: set[Modifier]]]) =
  ## (0.99.33) The shortcuts that stay the app's while a page has the keyboard (`webAppKeys`): an
  ## engine that sees one keeps it from the page and tells its index (`appKeys`).
  inc appKeyVersion
  withLock appKeyLock:
    appKeyList.setLen(0)
    for k in keys: appKeyList.add (k.key, k.mods * {CtrlPressed, AltPressed, ShiftPressed, GuiPressed})

proc webAppKeyOf*(key: KeyCode; mods: set[Modifier]): int {.gcsafe.} =
  ## (0.99.33: the index of the app's shortcut `key` with `mods` -- Ctrl, Alt, Shift and the logo
  ## key alone counted --, -1 none; from any thread)
  let m = mods * {CtrlPressed, AltPressed, ShiftPressed, GuiPressed}
  result = -1
  {.cast(gcsafe).}:
    withLock appKeyLock:
      for i, k in appKeyList:
        if k.key == key and k.mods == m: return i

proc webAppKeysNow*(): seq[tuple[key: KeyCode; mods: set[Modifier]]] =
  ## (0.99.33: the app's shortcuts, a copy -- for an engine of a package to tell its own side)
  withLock appKeyLock: result = appKeyList

proc webAppKeyAt*(i: int): tuple[key: KeyCode; mods: set[Modifier]] =
  ## (0.99.33: the app's shortcut of that index)
  withLock appKeyLock:
    if i in 0 ..< appKeyList.len: result = appKeyList[i]

proc webNativeTold*(): int =
  ## (0.99.33) How many times an engine said a page changed, from the start.
  when defined(wasm):
    proc rwWebTold(): cint {.importc: "rw_web_told", cdecl.}
    int(rwWebTold())
  else: atomicLoadN(addr webTold, ATOMIC_ACQUIRE)

# ---- per system -------------------------------------------------------------------------------
#
# (an Android app's WebView is reached through `systemCall` by `htmlview`
#  itself: "web.show", "web.info"... -- the protocol tests fake)

when androidApp:
  proc webNativeAvailable*(): bool = false
    ## Whether the system has a browser engine the kit can show pages in.
  proc webNativeShow*(key: string; r: Rect; url: string; zoom: float) = discard
  proc webNativeHide*(key: string) = discard
  proc webNativeCut*(key: string; w, h: int; holes: openArray[Rect]): bool = false
  proc webNativeClose*(key: string) = discard
  proc webNativeNav*(key: string; what: WebNav) = discard
  proc webNativeRun*(key: string; js: string) = discard
  proc webNativeAllow*(key: string; hosts: seq[string]) = discard
  proc webNativeTake*(key: string): WebNativeState = discard
  proc webNativeShutdown*() = discard
  proc webNativeSnap*(key: string) = discard
  proc webNativePermit*(key: string; allowed: set[WebPermission]) = discard
  proc webNativeClearData*() = discard
    ## (the WebView's data: "web.clear", through `systemCall`)
  proc webNativeMute*(key: string; on: bool): bool = false
  proc webNativeAutoplay*(key: string; on: bool) = discard
  proc webNativeFocus*(key: string) = discard
  proc webNativeSuspend*(key: string) = discard
  proc webNativeFrames*(): bool = false
    ## (0.99.19) Whether pages can be drawn in the app's frame here (`webNativeFrame`).
  proc webNativeFrame*(key: string; w, h: int; url: string; zoom: float) = discard
  proc webNativePicture*(key: string; into: var Bitmap): bool = false
  proc webNativeInput*(key: string; e: WebInput) = discard
  proc webNativeAppUrl*(path: string): string =
    ## (the WebView's own address for an app's files)
    "https://appassets.androidplatform.net/app/" & path.strip(chars = {'/'})

# ---- a browser page: iframes over the canvas -------------------------------------------------------

elif defined(wasm):
  import std/tables
  include webnative_web
  # (0.99.19: no page drawn in the app's frame here yet -- the system's view, over it)
  proc webNativeFrames*(): bool = false
  proc webNativeFrame*(key: string; w, h: int; url: string; zoom: float) = discard
  proc webNativePicture*(key: string; into: var Bitmap): bool = false
  proc webNativeInput*(key: string; e: WebInput) = discard

# ---- Linux and BSD: WebKitGTK in a thread of its own --------------------------------------------

elif WebGtk:
  include webnative_gtk

# ---- Windows: WebView2 ----------------------------------------------------------------------------

elif WebWin:
  import std/times
  include webnative_win
  # (0.99.20: a page drawn in the app's frame by its snapshots, `webFramesBySnapshot`)
  var snapFramedAt: Table[string, int64]   # (when its last snapshot was asked, ms)
  proc webNativeFrames*(): bool = webFramesBySnapshot and webNativeAvailable()
    ## (0.99.19) Whether pages can be drawn in the app's frame here (`webNativeFrame`).
  proc webNativeFrame*(key: string; w, h: int; url: string; zoom: float) =
    ## (the system's view off the window's pixels, its size the page's -- a snapshot of it is
    ## of its own pixels)
    webNativeShow(key, rect(-w - 64, -h - 64, w, h), url, zoom)
  proc webNativePicture*(key: string; into: var Bitmap): bool =
    ## (its newest snapshot, another asked ten times a second)
    let now = int64(epochTime() * 1000)
    if now - snapFramedAt.getOrDefault(key, 0) >= 100:
      snapFramedAt[key] = now
      webNativeSnap(key)
    let pic = snapTaken(key)
    if pic != nil:
      into = pic
      result = true
  proc webNativeInput*(key: string; e: WebInput) =
    let js = webInputScript(e)
    if js.len > 0: webNativeRun(key, js)

# ---- macOS and iOS: WKWebView ---------------------------------------------------------------------

elif WebWk:
  import std/times
  include webnative_wk
  # (0.99.20: a page drawn in the app's frame by its snapshots, `webFramesBySnapshot`)
  var snapFramedAt: Table[string, int64]   # (when its last snapshot was asked, ms)
  proc webNativeFrames*(): bool = webFramesBySnapshot and webNativeAvailable()
    ## (0.99.19) Whether pages can be drawn in the app's frame here (`webNativeFrame`).
  proc webNativeFrame*(key: string; w, h: int; url: string; zoom: float) =
    ## (the system's view off the window's pixels, its size the page's -- a snapshot of it is
    ## of its own pixels)
    webNativeShow(key, rect(-w - 64, -h - 64, w, h), url, zoom)
  proc webNativePicture*(key: string; into: var Bitmap): bool =
    ## (its newest snapshot, another asked ten times a second)
    let now = int64(epochTime() * 1000)
    if now - snapFramedAt.getOrDefault(key, 0) >= 100:
      snapFramedAt[key] = now
      webNativeSnap(key)
    let pic = snapTaken(key)
    if pic != nil:
      into = pic
      result = true
  proc webNativeInput*(key: string; e: WebInput) =
    let js = webInputScript(e)
    if js.len > 0: webNativeRun(key, js)

else:
  proc webNativeAvailable*(): bool = false
  proc webNativeShow*(key: string; r: Rect; url: string; zoom: float) = discard
  proc webNativeHide*(key: string) = discard
  proc webNativeCut*(key: string; w, h: int; holes: openArray[Rect]): bool = false
  proc webNativeClose*(key: string) = discard
  proc webNativeNav*(key: string; what: WebNav) = discard
  proc webNativeRun*(key: string; js: string) = discard
  proc webNativeAllow*(key: string; hosts: seq[string]) = discard
  proc webNativeTake*(key: string): WebNativeState = discard
  proc webNativeShutdown*() = discard
  proc webNativeSnap*(key: string) = discard
  proc webNativePermit*(key: string; allowed: set[WebPermission]) = discard
  proc webNativeClearData*() = discard
  proc webNativeMute*(key: string; on: bool): bool = false
  proc webNativeAutoplay*(key: string; on: bool) = discard
  proc webNativeFocus*(key: string) = discard
  proc webNativeSuspend*(key: string) = discard
  proc webNativeFrames*(): bool = false
    ## (0.99.19) Whether pages can be drawn in the app's frame here (`webNativeFrame`).
  proc webNativeFrame*(key: string; w, h: int; url: string; zoom: float) = discard
  proc webNativePicture*(key: string; into: var Bitmap): bool = false
  proc webNativeInput*(key: string; e: WebInput) = discard
  proc webNativeAppUrl*(path: string): string = "app://local/" & path.strip(chars = {'/'})

proc webNativeRead*(url, script, ready: string; timeoutMs: int; agent = ""): tuple[answer, error: string] {.gcsafe.} =
  ## (0.99.44) A page read with no window, for `retroui/webread`'s `webRead` on a desktop: Linux's
  ## and BSD's WebKitGTK, in an off-screen window; the script's answer as JSON ({"ok": value} or
  ## {"error": "..."}), or why not. The thread that asks waits.
  when WebGtk and not androidApp and not defined(wasm):
    {.cast(gcsafe).}: gtkRead(url, script, ready, timeoutMs, agent)
  else:
    discard (url, script, ready, timeoutMs, agent)
    ("", "a page read with no window is Android's and Linux's (WebKitGTK) for now: a webView in " &
         "the window (webRun), or httpRequest where the page needs no scripts")

proc webNativeAgent*(): string =
  ## (0.99.61) What the system's engine calls itself, for `webDefaultAgent`: WebKitGTK (started for it); "" of the
  ## others, which only a page of theirs tells.
  when WebGtk and not androidApp and not defined(wasm): gtkAgentName()
  else: ""

proc webNativeWarm*() =
  ## (0.99.35) The system's engine started now, nothing waited for: WebKitGTK's thread and a web
  ## process (`webkit_web_context_prewarm`), WebView2's environment and its browser process -- what
  ## the first page waits for, done while the app's window opens. Nothing where the first page
  ## starts its own (WKWebView, Android's WebView) or where there is no engine.
  when WebGtk and not androidApp and not defined(wasm): gtkWarm()
  elif WebWin and not androidApp and not defined(wasm): winWarm()
  else: discard
