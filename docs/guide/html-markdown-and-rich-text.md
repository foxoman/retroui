# HTML, Markdown and rich text

[The guide](../controls.md) · Before: [Maps and 3D](maps-and-3d.md) · Next: [Canvas and reports](canvas-and-reports.md)

`htmlView` draws a safe subset of HTML and CSS itself: no browser engine, no
scripts. `webView` shows a web page with the system's own browser engine
when you choose it (`engine = weSystem`, or `RETRO_WEB=system`): WebView2 on
Windows, WKWebView on macOS and iOS, WebKitGTK on Linux and BSD, and always
in an Android app its WebView. Its scripts run and talk to your app. With
the kit's own engine local pages are drawn by the kit and a page on the web
gets a button that opens it in the browser.

## htmlView, htmlBlock

HTML: headings, paragraphs, bold, colors, tables, lists, pictures and links (reported when clicked). `htmlBlock` is the same without its own scroll bar, as a part of a page. Text is chosen with the mouse -- dragged over, a word by a double click, Ctrl+C and Ctrl+A -- and with a finger: held on a word, then the handles at its ends dragged; a right click or a long press has Copy, Select all and Share (0.99.43). `htmlBlock(..., selectable = true)` does the same, one block's selection at a time in a page. What is chosen is the app's to use (0.99.46): `selected` when it changed, `selection` its text, and `menu = ["Reply with quote", "Search"]` puts the app's own items first in that menu, `picked` the one chosen; the menu opens over the words, never on them.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![htmlView, htmlBlock, normal](../controls/htmlview-normal.png) | ![htmlView, htmlBlock, touch screen](../controls/htmlview-touch-screen.png) | ![htmlView, htmlBlock, dark scheme](../controls/htmlview-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![htmlView, htmlBlock, keyboard focus](../controls/htmlview-keyboard-focus.png) |

```nim
htmlView("<h3>Sales <u>report</u></h3><p>Up <b>12%</b>, costs " &
    "<span style=\"color:#c00\">down</span>, <mark>new store</mark> open.</p>" &
    "<table><tr><th>Month</th><th align=right>Sales</th></tr>" &
    "<tr><td>August</td><td align=right>1,020</td></tr>" &
    "<tr><td>September</td><td align=right>980</td></tr></table>" &
    "<ul><li>North<li>South</ul>", height = 210)
```

**API**

```nim
proc htmlView*(html: string; baseDir = ""; height = -1; key = ""; images: HtmlImageSource = nil;
               padding = -1; zoom: ptr float = nil; menu: openArray[string] = []): HtmlEvent {.discardable.}
```

HTML in a framed view that scrolls (wheel, finger, scroll bar, arrows,
Page keys, Space, Home, End). Returns the link clicked (links to
"#a-name" scroll there themselves) and the one under the pointer.
Text is selected with the mouse (a double click: a word), Ctrl+C
copies it (or all of it), Ctrl+A selects all; (0.99.46) the event says so (`selected`, its
words in `selection` as the choice changes), and `menu` puts the app's own items in the menu of
the words chosen -- "Reply with quote" --, `picked` the one chosen. Pictures: `data:` ones
from the page, others from `images` or files in `baseDir`; those it
has none for are in `wantedImages`. `padding` (pixels, -1: a
comfortable default) is room around the page. `key` tells several
views apart (each keeps where it is scrolled to).

`zoom`: the page's size, text and all (1.0 normal, 0.5 .. 3.0; 0: 1).
When given, Ctrl+wheel and two fingers pinching over the view, and
Ctrl+plus, minus and 0 (the view focused or under the pointer) change
it; the app keeps it (in its settings), and may change it itself
(View > Zoom). The page is laid out again at the new size, with the
lines under the pointer (or at the top) kept where they were. A page
wider than the view (zoomed in far) scrolls sideways too: Shift+wheel,
a finger, the bar at the bottom, Left and Right.

```nim
proc htmlView*(html: string; zoom: var float; baseDir = ""; height = -1; key = "";
               images: HtmlImageSource = nil; padding = -1; menu: openArray[string] = []): HtmlEvent {.discardable.}
```

`htmlView` that zooms, its zoom in `zoom` (the app's to keep):
`htmlView(body, settings.mailZoom, key = "mail")`.

```nim
proc htmlBlock*(html: string; baseDir = ""; w = 0; images: HtmlImageSource = nil;
                zoom = 1.0; selectable = false; key = ""; menu: openArray[string] = []): HtmlEvent {.discardable.}
```

HTML flowing in the layout at its natural height (in a page that
scrolls, a card, a dialog). Pictures as in `htmlView`; `zoom` as
there (1.0 normal, 0.5 .. 3.0), set by the app.

(0.99.43) `selectable`: its text is chosen as `htmlView`'s -- dragged over with the mouse,
a word by a double click, Ctrl+C and Ctrl+A --, and by a finger: held on a word, then the
handles at its ends dragged; a right click or a long press has Copy, Select all and Share
(on a touch screen, with `retroui/system` imported). (0.99.47) A right click with nothing of it
chosen is left to what the text lies on: a row's own menu (`feedRow`'s, `takeHold`).
(0.99.46) `selected`, `selection` and `picked` of the event say what is chosen and which of the
app's own items (`menu`) was picked for it:

```nim
let e = htmlBlock(reply.html, selectable = true, menu = ["Reply with quote", "Search"])
if e.picked == 0: quote(e.selection)

```
One selection at a time in a page: choosing in another block lets this one's go. `key`
tells apart blocks whose HTML is as long and as tall (the same reply twice).

```nim
proc htmlSelection*(): string
```

(0.99.46) The words chosen now in the `htmlView` or the selectable `htmlBlock` that has a
selection, "" none: what a key of the app's own (Reply with quote) takes.

```nim
proc htmlToMarkdown*(html: string): string
```

`html` as Markdown the kit draws (inline styles kept as the few HTML
tags `markdown` understands). Scripts, styles, frames and forms are
left out.

## webView, webRun, webPost

A web page in the window. With the system's engine (`engine = weSystem`; the default in an Android app) the page is the system's browser placed over the widget: scripts, forms, video, its own Back and Forward. Its scripts talk to the app: `retro.post(text)` in the page comes in `messages`, `webPost` sends a `retro` event to the page, `webRun` runs a script and its answer comes in `results`. `webAllow` keeps it to the hosts you trust, `webZoom` sizes it, `webMute` and `webAutoplay` take its sound away (its frames' too) and let its media play without a tap (`ready` says a page has loaded), `webFocus` gives its page the keyboard (a TV remote's arrows then move in it), `webStartScript` puts a script of yours in every page before its own (an ad blocker), `webBlockList` keeps the engine from fetching an ad blocker's list (`kept` counts it), `webScrollBars` draws the page's scroll bars as the kit's own beside it, `webClearData` clears the cookies and caches. `registerWebEngine` (0.99.18) adds an engine of your own -- a package's CEF, WPE WebKit --, `webView(engineName = "name")` picks it. On Android the page lies under the app's picture (0.99.3): its place left clear, the app's menus and dialogs are drawn over the live page; `under = true` puts it under the app's drawing, the app's own controls on it. `inFrame = true` (0.99.19) draws the page in the app's frame: the engine renders it off the screen (WebKitGTK on Linux) or under the app's picture (Android 8 and later), and the kit draws its pictures as its own -- under glass, clipped by a panel that scrolls, moved by an animation --, the presses, the wheel, the typing over it given to it; on macOS and Windows with `webFramesBySnapshot = true` (0.99.20) by the system's snapshots of it, about ten a second; where the engine cannot, the page is shown as without it. `fullscreen` says the engine shows a video of the page full screen; `webSnapshot` is the page's last picture (`webSnapshotNow` asks for one). `webEvents` (0.99.52) says what happened in a page not drawn now, a tab behind the one shown; `webVideoAlone` leaves the page's video alone in it, for a small window of the app's. The app's own pages call its procs: `webHandle` (or `webBind`, typed, in `retroui/webbind`) answers `retro.call(name, ...args)`, `webEmit` and `webBroadcast` send events (`retro.on`), `webTrust` lets another site's pages call too. A browser (0.99.32): `webSuspend` lets a page go and keeps its history and place (drawn again, or `webRestore`, it wakes), `webLetGo` (0.99.51) lets every page go that is not in sight and the engine its memory (`webPagesHeld` counts those awake), `webFind` finds in it (`findCurrent` of `findTotal`), `windows` the new windows it asked for, `menu` a long press or a right click in it, `favicon` and `security`; `webRules` allows, blocks or sends elsewhere each request, `webInject` puts scripts and styles in each site's pages, `webUserAgent`, `webDesktopMode`, `webForceDark` and `webProfile` are a page's own settings (`webSetting`), kept and sent before its first `webView` too, `webDefaultAgent` what the system's engine calls itself (0.99.61); `webCapabilities` says what the engine here has, `webAvailable()` (0.99.38) whether a page can be shown at all (an engine, or Android's system view); `useWebEngine` picks the engine of every page (a package's: `retro_geckoview`'s GeckoView), whose news `webInfoState` reads. The picture is the kit's own engine (the system's view is drawn by the system, not here).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![webView, webRun, webPost, normal](../controls/webview-normal.png) | ![webView, webRun, webPost, touch screen](../controls/webview-touch-screen.png) | ![webView, webRun, webPost, dark scheme](../controls/webview-dark-scheme.png) |

```nim
let ev = webView("html:<title>Order 1042</title><h3>Order 1042</h3>" &
    "<p>Ready to <b>ship</b> on Sunday.</p><ul><li>12 chairs<li>2 tables</ul>",
                 height = dp(150), key = "order", engine = weSystem)
row([70, 70, -1]):
  if button("&Back", enabled = ev.canGoBack):
    webGoBack("order")
  if button("&Ask"):
    webRun("order", "document.title")
  label ev.title
```

**API**

```nim
proc webView*(url: string; height = -1; key = ""; engine = webEngine;
              under = false; engineName = webEngineChosen; inFrame = false;
              radius = 0.0): lent WebEvent {.discardable.}
```

A web page in the window, `height` pixels high (-1: the room left).
`url` is "https://...", a "file://" address or a path, or "html:" and
the HTML itself; giving another address shows that page. `engine`
chooses who shows it (`webEngine`, $RETRO_WEB: the kit's own on
desktops, the system's in an Android app).

The system's engine (`weSystem`; the default in an Android app) is the
browser the system has -- Android's WebView, WebView2 on Windows,
WKWebView on macOS and iOS, WebKitGTK on Linux and BSD when it is
installed -- placed over the widget: scripts, forms, video; links are
followed in it, Back and Forward (`webGoBack`, `webGoForward`) go through
its history. Its scripts talk to the app: `retro.post(text)` comes in
`messages`; `webPost` sends one to them (a `retro` event on `window`),
`webRun` runs a script and its answer comes in `results`. `webAllow`
keeps it to some hosts, `webZoom` sizes it. An "html:" page comes from the app's
address -- "https://" and its package in an Android app, its bundle identifier or
`webPageBase` in WKWebView: the Referer YouTube's embedded player asks for -- and in an
Android app plays its media without a tap on it (a website waits for one). It is hidden
while a menu or a dialog of the app is over it, and when the widget is not drawn; while it
has the keyboard, keys go to it (a click on the app takes them back).
Android apps need the INTERNET permission (`retroapk
--permission:INTERNET`). Where there is no engine it is the kit's own.
While you make the app, $RETRO_WEB_TOOLS=1 offers the engine's
developer tools (Inspect Element; Safari's Web Inspector for WKWebView).

The kit's own engine shows local pages itself (`htmlView`: no scripts,
no network; links to other local pages are followed, others open in
the browser), and pages on the web get a button that opens them in the
browser.

`under` (0.99, Android's engine): the page goes under the app's drawing instead of over it --
a part of the app's own layout: what the app draws after `webView` (its own bar, buttons, a
card) is drawn on the page, a menu or a dialog over it leaves it shown, and a press no
control of the app takes there goes to the page, its scrolls and taps with it; the
on-screen keyboard types into its boxes (`underView`).

`engineName` (0.99.18): an engine registered by that name (`registerWebEngine`) shows it --
a package's CEF or WPE WebKit --, where it can (`WebEngineProcs.available`); "" or "system":
as `engine` says.

`inFrame` (0.99.19): the page drawn in the app's frame, where the engine can
(`WebEngineProcs.frames`: WebKitGTK on Linux, in a window off the screen; Android 8 and later,
the page laid under the app's picture and copied as it draws): its pictures drawn as the kit's
own -- under glass, in a panel that scrolls, moved by an animation, under the app's menus with
nothing hidden --, the presses, the wheel and the keys over it given to it. Where it cannot,
the system's view as without it. On macOS and Windows (0.99.20) by the system's snapshots of
the page, with `webFramesBySnapshot = true`: about ten pictures a second, the user's presses
and typing given to it as its own events.

`radius` (0.99.44): its corners rounded that many logical pixels -- a trailer in a rounded
card: Android's view clipped to them; WebKitGTK's page drawn in the frame through them (as
`inFrame`); a page in the frame anywhere. WebView2's and WKWebView's views over the window
keep square corners (`inFrame` with `webFramesBySnapshot` rounds them).

(0.99.21) Its event is kept with the view and given, not made each frame: its address and
title not copied while they stay the same. `let ev {.cursor.} = webView(...)` reads it where
it is kept (where the app changes things before it is done with it, a plain `let` is a copy:
two texts a frame); it holds until the next `webView` of that key.

```nim
proc webAvailable*(): bool
```

(0.99.38) A web page can be shown here by `webView` -- the system's WebView on Android, a
registered engine elsewhere -- (Jamra's: `webEngineNames` has no "system" on Android, whose
page is the system's by another way, and the app said there was none).

```nim
proc webGoBack*(key = ""): bool {.discardable.}
```

The page before in the `webView` with `key`; false when there is none.

```nim
proc webCanGoBack*(key = ""): bool
```

(0.99.49) Whether the `webView` with `key` has a page before the one it shows (`webGoBack`): what a
Back button beside it is enabled by, and `backFirst` in a card it is in.

```nim
proc webGoForward*(key = ""): bool {.discardable.}
```

The page after (one Back left) in the `webView` with `key`, when the
system's engine shows it; false when there is none.

```nim
proc webReload*(key = "")
```

Loads the page of the `webView` with `key` again.

```nim
proc webStop*(key = "")
```

Stops loading the page of the `webView` with `key` (the system's engine).

```nim
proc webRun*(key: string; js: string): int {.discardable.}
```

Runs `js` in the page of the `webView` with `key` when the system's
engine shows it, and returns a number: its answer comes in a later
frame's `WebEvent.results` with that `id` -- its value as JSON, or the
error it raised. With the kit's own engine nothing runs (no answer).

```nim
let ask = webRun("docs", "document.querySelectorAll('h2').length")
for r in ev.results:
  if r.id == ask: echo "headings: ", r.value
```

```nim
proc webPost*(key: string; message: string)
```

Sends `message` to the page of the `webView` with `key` (the system's
engine): its scripts get it as a `retro` event on `window`
(`window.addEventListener("retro", e => use(e.detail))`).

```nim
proc webAllow*(key: string; hosts: openArray[string])
```

The hosts the page of the `webView` with `key` may open, and those under
them ("nim-lang.org" lets "forum.nim-lang.org" in); none: any. Others are
kept from it and come in `WebEvent.blocked` (the app may `openUrl` them).
Local pages always may. The system's engine; the kit's own opens only
local pages anyway. Called every frame, it is sent again only when the
hosts change.

```nim
proc webZoom*(key: string; zoom: float)
```

The size of the page of the `webView` with `key`, text and pictures:
1.0 as it is (0.5 .. 3.0); the system's engine.

```nim
proc webMute*(key: string; on: bool)
```

The sound of the page of the `webView` with `key` off (0.99) -- its videos and audio, those
it adds later, each page it goes to -- or back on; the system's engine.

0.99.1: its frames too -- all of them where the engine mutes a page itself (WebView2,
WebKitGTK), else those of its own site and those of other sites that take the message the
kit's start script sends (WebKit on macOS and iOS); on Android those of its own site.

```nim
proc webAutoplay*(key: string; on: bool)
```

The pages of the `webView` with `key` play their video and sound without a tap first (0.99):
from the next page loaded. Android's engine (the app's own "html:" pages always do); 0.99.1
WebKitGTK the same; WebKit on macOS and iOS for a view made after it (asked before the view
is first shown, or after a `webClose`); WebView2 for every page, asked before the first view
is made; a browser page's iframe by its `allow` (the browser's own rule may still ask).

```nim
proc webFocus*(key: string)
```

The keyboard to the page of the `webView` with `key` (0.99.1) -- its box takes the typing, a
TV remote's arrows and middle button move in it -- as a press in it gives it. Back (Esc)
gives the keyboard back to the app (Android); elsewhere a press on the app does.

```nim
proc webClose*(key = "")
```

Lets the `webView` with `key` go (the system's view is freed; drawing
it again starts afresh).

```nim
proc webPermit*(key: string; allowed: set[WebPermission])
```

What the page of the `webView` with `key` may use when it asks: the
camera, the microphone, the location, notifications (none by
default). What it asks for and is not allowed comes in
`WebEvent.asked`; the app may allow it then and reload the page. The
system's engine (the app needs the system's permission too: an
Android app `--permission:CAMERA`...).

```nim
proc webPrint*(key: string)
```

Prints the page of the `webView` with `key`: the system's print
dialog (the system's engine; the kit's own prints nothing here --
`retroui/report` prints documents).

```nim
proc webStartScript*(key: string; js: string)
```

A script run in every page of the `webView` with `key` before the
page's own, when the system's engine shows it: an ad blocker, a style
of the app's. Set it before the view is first shown: a view keeps the
script it was made with (`webClose` makes it again at its next
drawing, the page loaded afresh). WebView2 runs it in every frame of
the page, WebKit in the top one; Android's WebView as the page starts
loading, which may be after its first scripts.

```nim
proc webBlockList*(hosts: openArray[string]; patterns: openArray[string] = [];
                   spared: openArray[string] = [])
```

What the system's engine refuses to fetch for every page, before it
asks the network: the sites of `hosts` (and those under them:
"doubleclick.net" blocks "ad.doubleclick.net") and the addresses
`patterns` match, `*` any run of letters ("*://*.example.com/ads/*") --
an ad blocker's list -- but nothing on the pages of the `spared` sites
(and those under them). WebView2 and Android's WebView count what they
refuse (`WebEvent.kept`); WebKit compiles the list into its content
rules once. Views made after it get it: `webClose` the others.

```nim
proc webScrollBars*(key: string; kit = true)
```

The scroll bars of the pages of the `webView` with `key` drawn by the
kit beside the system's view, as the window's other scroll bars are
(3.1's), not the engine's. They appear where the page is bigger than
the view, follow it as it scrolls, and scroll it: the arrows, the
track, the thumb, the wheel over them. The page's inner boxes keep
their own. Set it before the view is first shown (`webClose` makes it
again).

```nim
proc webClearData*()
```

Clears what the system's engine keeps of the pages it showed: cookies
(the sign-ins), its cache of pages and pictures, and the sites' own
storage (WebView2: cookies and the cache, through a page shown now).
The kit's own engine keeps nothing.

```nim
proc registerWebEngine*(name: string; e: WebEngineProcs)
```

(0.99.18) `e` shows the `webView`s that ask for it by `name` (`engineName`): an engine of a
package's -- CEF, WPE WebKit -- beside the system's ("system", the kit's). The same name again
replaces it.

```nim
proc webEngineNames*(): seq[string]
```

(0.99.18) The engines registered, in order ("system" first), those that can show a page here.

```nim
proc webAppFolder*(folder: string)
```

The folder of the app's own web pages (its scripts, styles, pictures),
served to pages at `webAppUrl`: an address of their own, so they may
fetch each other as a site's files do (a `file://` page may not).

```nim
proc webAppUrl*(path = "index.html"): string
```

The address of the file `path` of the app's folder (`webAppFolder`):
"app://local/PATH" (on Windows "https://app.local/PATH").

```nim
webAppFolder(getAppDir() / "web")
webView(webAppUrl("index.html"), key = "ui", engine = weSystem)
```

```nim
proc webSnapshot*(key: string): Bitmap
```

The latest picture of the page of the `webView` with `key`, as the
system's engine drew it (nil before the first): taken now and then while
it is shown, and by `webSnapshotNow`.

```nim
proc webSnapshotNow*(key: string)
```

A new picture of the page asked for: `webSnapshot` gives it once the
engine has made it (a frame or a few later).

```nim
proc webHandle*(name: string; handler: WebHandler)
```

What the app does when its pages call `name` (`retro.call(name,
...args)` or `retro.stream(name, args, onValue)` in their scripts):
`handler` gets the call, answers it then or later. A handler that raises
fails the call with its message. `webBind` makes one of a Nim proc.

```nim
proc webEmit*(key, event: string; value: JsonNode = newJNull())
```

An event to the page of the `webView` with `key`, when it is one of the
app's own (or trusted, `webTrust`): its `retro.on(event, f)` calls `f`
with `value`.

```nim
proc webBroadcast*(event: string; value: JsonNode = newJNull())
```

`webEmit` to every `webView`'s page.

```nim
proc webTrust*(key: string; origins: openArray[string])
```

The sites whose pages in the `webView` with `key` may call the app's
functions (`webBind`) and get its events (`webEmit`), besides its own
pages: "https://example.com", "http://localhost:5173" (a frame never
may, nor any other site's page).

```nim
proc useWebEngine*(name: string)
```

(0.99.32) The registered engine (`registerWebEngine`, `webEngineNames`) that shows every
`webView` not given one by `engineName` -- "gecko" once `retro_geckoview` registered it,
"system" (or "") the system's. Pick it as the app starts: pages shown already stay with theirs
until `webClose`.

```nim
proc webSuspend*(key: string)
```

(0.99.32) The page let go of -- its engine's memory given back -- its history and its place in
the page kept: a tab asleep. Shown again (`webView`, or `webRestore`), it comes back as it was.

```nim
proc webRestore*(key: string)
```

(0.99.32) A page let go of (`webSuspend`) brought back now, before it is drawn -- its history
and place as they were. Drawing it does it too.

```nim
proc webSuspended*(key: string): bool
```

(0.99.32) The page is let go of (`webSuspend`), not shown since.

```nim
proc webLetGo*()
```

(0.99.51) Every page not on the screen put to sleep now (`webSuspend`: its history and place kept, shown
again as it was) and, when none is left, the engine's memory given back at once -- before something
large of the app's own. By itself: a page hidden for `webSleepAfter`, the engine a few seconds after the
last page was closed or put to sleep.

```nim
proc webPagesHeld*(): int
```

(0.99.51) How many pages hold a view of the system's engine now -- shown or behind --, those put to sleep
(`webSuspend`) not counted. None: the engine gives its memory back a few seconds later.

```nim
proc webFind*(key, text: string; forward = true)
```

(0.99.32) Finds `text` in the page, each match marked, the next one (`forward`; else the one
before) shown: called again with the same text, it goes on. How many and which:
`WebEvent.findCurrent`, `findTotal`. "" clears them.

```nim
proc webFindClear*(key: string)
```

(0.99.32) Find in page's marks taken away.

```nim
proc webSetting*(key, name, value: string)
```

(0.99.32) A setting of the page of the `webView` with `key`, as its engine takes it (`webUserAgent`,
`webDesktopMode`, `webForceDark`, `webProfile` are these): kept, sent each time it is made -- before its first
`webView` too (0.99.61).

```nim
proc webUserAgent*(key, agent: string)
```

(0.99.32) What the page's engine calls itself to sites ("" its own); the page is loaded again. Every
engine of the system's (0.99.61: WebKitGTK, WebView2 and WKWebView too), and GeckoView. On Android its
requests then carry no name of the app's package, and what Chromium says of itself beside the name goes with it.

```nim
proc webDesktopMode*(key: string; on: bool)
```

(0.99.32) The page asks for sites as a computer does -- their whole page, not the phone's --
and lays it out at a computer's width (the page loaded again): a browser's "Desktop site", for who looks at the
page. Android's WebView says the name a Chromium browser has on Linux (0.99.61: no trace left of the app's web
view or its package) and GeckoView Firefox's; a computer's engine asks so already.

```nim
proc webForceDark*(key: string; on: bool)
```

(0.99.32) The page made dark where it has no dark look of its own (Android 10 and later,
GeckoView).

```nim
proc webProfile*(key, profile: string; private = false)
```

(0.99.32) The cookies and storage of the page kept with those of its `profile` -- a browser's
space -- apart from the others'; `private`: none kept on the disk, gone as it closes. Before
it is first shown. Where the engine can (`wcProfiles`, `wcPrivate`): GeckoView always,
Android's WebView not (its cookies are the app's).

```nim
proc webDefaultAgent*(): string
```

(0.99.61) What the system's web engine calls itself -- "Mozilla/5.0 ... Chrome/143.0.7499.12 ..." --, no page
opened for it: Android's WebView, and WebKitGTK (its engine is started). "" where only a page can
tell (`webRun(key, "navigator.userAgent")`), or no engine is there.

```nim
proc webRules*(rules: openArray[WebRule])
```

(0.99.32) A rule for each request every page makes, the first that matches deciding -- allowed
(past the block list), blocked, or sent to another address (`wrRedirect`: a page's own
address on Android's WebView, any request on GeckoView with its extension). With
`webBlockList` beside it: the rules are asked first.

```nim
proc webInject*(items: openArray[WebInjection])
```

(0.99.32) Scripts and styles put in the pages of their sites -- as each page begins
(`atStart`: before its own scripts, where the engine can) or once it has loaded --, every page.

```nim
proc webCapabilities*(engineName = ""): set[WebCapability]
```

(0.99.32) What the engine called `engineName` (`webEngineNames`; "": the one `useWebEngine`
picked, else the system's) can do here, now -- a browser shows only what it has.

```nim
proc webInfoState*(info: string): WebNativeState
```

(0.99.32) A page's state as Android's WebView glue tells it ("web.info": its address, title,
progress, can go back, Back with no page before, can go forward, then its notes, each a letter
and what it says) -- an engine of a package that answers the same way (`retro_geckoview`)
gives its `take` with this.

```nim
proc webAppKeys*(keys: openArray[string])
```

(0.99.33) Shortcuts that stay the app's while a page has the keyboard -- "Ctrl+L", "F9",
"Ctrl+K": the engine keeps them from the page and the app has them as if it had the keys
(`hotkeyPressed` sees them). WebKitGTK's, Android's WebView and GeckoView keep them; the
others give the page every key.

```nim
proc webAppKeysText*(): string
```

(0.99.33) The app's shortcuts (`webAppKeys`) as an Android web view is told them: each the
system's key code and its Ctrl (1), Alt (2), Shift (4) and Meta (8) -- "46,1" -- a tab apart.

```nim
proc webEvents*(key: string): lent WebEvent {.discardable.}
```

(0.99.52) What happened in the page of the `webView` with `key`, one not drawn this frame -- a tab behind
the one shown: its title, the sound it plays, a window it asked for, a download that goes on. Asked
each frame, as `webView` is drawn; drawn too, this is what `webView` gave. An engine that says when a
page changed (Android's, GeckoView, WebKitGTK) wakes the app for it; the others are looked at once a
second.

```nim
for tab in tabs:
  if tab.key != shown:
    let ev {.cursor.} = webEvents(tab.key)
    for i, url in ev.windows: openTab(url, key = ev.windowKeys[i])
```

```nim
proc webVideoAlone*(key: string; on = true)
```

(0.99.52) The page's video alone, over all of its `webView` -- the one that plays, the largest -- and the
page as it was again (`on` false): for the app's small window (`pictureInPicture`), or a video that
goes on in a corner of the app when its tab is left. Draw that `webView` small, and it is the video that
is small. Its size comes in `WebEvent.alone` (0, 0: the page has none, or it is back). The page's full
screen is not used: no press is needed, and what holds the video cannot cut it. GeckoView shows one in a
frame of any site; the others in the page's own and in its frames of the same site.

## markdownView, markdown

Markdown: headings, emphasis, code, lists, task lists (a click ticks them: `toggleTask`), tables, quotes and links -- right to left where they are in Arabic. Screen readers read its words (`mdPlainText`). A link to a heading of the page ("#the-heading", as GitHub names headings) glides there; another link is returned, for the app to follow -- `markdownJump(key, anchor)` shows a heading of the page next drawn (a link from another page): the kit's own site (`examples/site.nim`) is pages read so.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![markdownView, markdown, normal](../controls/markdownview-normal.png) | ![markdownView, markdown, touch screen](../controls/markdownview-touch-screen.png) | ![markdownView, markdown, dark scheme](../controls/markdownview-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![markdownView, markdown, keyboard focus](../controls/markdownview-keyboard-focus.png) |

```nim
markdownView("# Notes\n\nSome **bold**, *italic* and `code`.\n\n" &
    "- [x] Invoices sent\n- [ ] Stock count\n\n" &
    "| Item | Qty |\n|---|--:|\n| Paper | 10 |\n| Ink | 2 |\n", height = 210)
```

**API**

```nim
proc markdownView*(md: string; height = -1; w = 0; baseDir = "";
                   key = ""): MdEvent {.discardable.}
```

Markdown in a framed view that scrolls (wheel, finger, scroll bar,
arrows and Page keys). Returns the link or task box clicked; links to
"#a-heading" scroll there themselves. Pictures load from `baseDir`.
`key` tells views apart (each keeps where it is scrolled to). Arabic
(Hebrew...) reads right to left: a paragraph, a list item or a quote
whose first words are Arabic has its bullet, number or bar at the
right, and such a table its first column at the right.

```nim
proc markdown*(md: string; baseDir = ""; w = 0): MdEvent {.discardable.}
```

Markdown flowing in the layout at its natural height (in a page that
scrolls, a card, a dialog). See `markdownView` for a framed, scrolling
view.

```nim
proc mdPlainText*(md: string): string
```

Markdown as it is read out: the words, without its marks (`#`, `**`,
backticks, a link's address).

```nim
proc markdownJump*(key, anchor: string)
```

The `markdownView` of `key` shows the heading `anchor` ("the-glass-look", as in a link's
"#the-glass-look") at its top when it is next drawn -- a link from another page to a
heading of this one; "" its top.

## mermaid: diagrams in Markdown

A fenced block of a Markdown text in `mermaid` is drawn as its diagram (0.99.38), and `mermaid(src)` draws one in the layout: flowcharts (`graph`, `flowchart`: boxes, round, stadiums, circles, diamonds, hexagons, databases; links plain, dotted, thick, with words; subgraphs), sequence diagrams (participants, actors, messages, notes, `loop`, `alt`, `opt`, `par`, `autonumber`), pies and Gantt charts (sections, tasks done, active, critical, milestones, `after`); (0.99.39) state, class and entity diagrams (below). Laid out once and kept; the colours are the theme's when drawn. A diagram too wide is drawn smaller; a text it cannot read shows as code. `layoutMermaid` and `drawMermaid` draw one where the app wants it.

| Normal | Dark scheme |
|---|---|
| ![mermaid: diagrams in Markdown, normal](../controls/mermaid-normal.png) | ![mermaid: diagrams in Markdown, dark scheme](../controls/mermaid-dark-scheme.png) |

```nim
mermaid("""graph LR
  A[Order] --> B{Paid?}
  B -->|yes| C([Ship])
  B -.->|no| D[Remind]
  D --> B""",
        back = ui.theme.window, ink = ui.theme.text)
```

**API**

```nim
proc mermaid*(src: string; w = 0; back = ui.theme.field; ink = ui.theme.fieldText)
```

A Mermaid diagram (a flowchart, a sequence diagram, a pie, a Gantt chart; 0.99.39 a state, a
class or an entity diagram: see the module) in
the layout at its own height, `w` wide at most (0: the room there is); laid out once while the
text, the width and the text size are the same. A text it cannot draw shows as itself, in
the code font.

```nim
proc mermaidKind*(src: string): MermaidKind
```

What the first statement of a Mermaid text says it is (`mkNone`: none of those drawn here).

```nim
proc layoutMermaid*(src: string; w = 0): MermaidDiagram
```

A Mermaid text laid out at the UI's text size, no wider than `w` when it can be (0: as wide as
it is): a flowchart, a sequence, state, class or entity diagram too wide is drawn smaller, to
half size at most; a pie and a Gantt chart take the width. `kind` `mkNone`: nothing it can draw (its text as code then).

```nim
proc drawMermaid*(d: MermaidDiagram; x, y: int; back = ui.theme.field; ink = ui.theme.fieldText)
```

Draws a laid out diagram (`layoutMermaid`) with its top left at (`x`, `y`), on `back` (what it
is drawn over: a word's box under a link, a pie's gaps) in the theme's colors, `ink` its words.

## mermaid: state, class and entity diagrams

(0.99.39) `stateDiagram` (`[*]` a start or an end, links with words, a state with states in it, `<<choice>>`, `<<fork>>`, `<<join>>`), `classDiagram` (classes with their fields and methods, `<<interface>>`, generics; relations `<|--`, `*--`, `o--`, `-->`, `..>`, `..|>` with numbers at their ends and words) and `erDiagram` (entities and their attributes; relations `||--o{` with each end's crow's feet as numbers, `..` dashed), laid out in layers as flowcharts are. Mind maps, timelines and the rest show as code.

| Normal | Dark scheme |
|---|---|
| ![mermaid: state, class and entity diagrams, normal](../controls/mermaidclass-normal.png) | ![mermaid: state, class and entity diagrams, dark scheme](../controls/mermaidclass-dark-scheme.png) |

```nim
mermaid("""classDiagram
  direction LR
  Shape <|-- Circle
  Shape "1" o-- "*" Point : corners
  class Shape {
    <<interface>>
    +area() float
  }
  class Circle {
    +float radius
    +area() float
  }
  Point : +int x
  Point : +int y""",
        back = ui.theme.window, ink = ui.theme.text)
```

**API**

```nim
proc mermaid*(src: string; w = 0; back = ui.theme.field; ink = ui.theme.fieldText)
```

A Mermaid diagram (a flowchart, a sequence diagram, a pie, a Gantt chart; 0.99.39 a state, a
class or an entity diagram: see the module) in
the layout at its own height, `w` wide at most (0: the room there is); laid out once while the
text, the width and the text size are the same. A text it cannot draw shows as itself, in
the code font.

## richEdit, richToolbar

A rich text editor (bold, italic, colors, sizes, lists, quotes, links, alignment) with its tool bar; it reads and writes HTML (`richFromHtml`, `toHtml`) and checks spelling where the system can. From `retroui/richedit`.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![richEdit, richToolbar, normal](../controls/richedit-normal.png) | ![richEdit, richToolbar, touch screen](../controls/richedit-touch-screen.png) | ![richEdit, richToolbar, dark scheme](../controls/richedit-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![richEdit, richToolbar, keyboard focus](../controls/richedit-keyboard-focus.png) |

```nim
var letterDoc = richFromHtml("<p>Dear <b>Maryam</b>,</p><p>The new <i>price list</i> is " &
    "<span style=\"color:#c00000\">ready</span>:</p>" &
    "<ul><li>Rooms</li><li>Food</li></ul><p>Sultan</p>")

richToolbar(letterDoc)
richEdit(letterDoc, height = 180)
```

**API**

```nim
proc richEdit*(d: var RichDoc; height = -1; key = ""; placeholder = "";
               enabled = true): bool {.discardable.}
```

The rich text editor, `height` pixels high (-1: the height left in the
window), bound to `d`: true when its text (or its formatting) changed
this frame. `placeholder` shows while it is empty; `key` tells editors
of the same document apart. Its menu (a right click, a long press):
Undo, Cut, Copy, Paste, Link, Select all. In a right-to-left
interface each paragraph keeps its own direction (Arabic at the right,
English at the left), not mirrored with the frame.

```nim
proc richToolbar*(d: var RichDoc; compact = false)
```

A row of formatting buttons for `d`'s editor: bold, italic, underline,
strikethrough, monospace, the text color and size, bullets, numbers,
a quote, indents, alignment, a link (asked for in a small dialog) and
plain text again; pressed for what the caret has. `compact` (phones):
the most used ones, the rest in a "more" menu.

```nim
proc richFromHtml*(html: string): RichDoc
```

A document from a mail's HTML: paragraphs (p, div, br), bold, italic,
underline, strike, font and span styles (color, size, weight, family),
links, lists (nested), quotes, headings, preformatted text; anything
else gives its text, scripts and styles nothing. Never raises.

```nim
proc richDoc*(text = ""): RichDoc
```

A document of plain `text`: a paragraph for each of its lines.

```nim
proc toHtml*(d: RichDoc): string
```

The document as clean HTML that mail clients show well: inline styles
only, `<p style="margin:0">` paragraphs (an empty one `<br>`), `<ul>` /
`<ol>` lists, `<blockquote>` quotes, `<a href>` links.

```nim
proc toPlainText*(d: RichDoc): string
```

The document as plain text (a mail's text/plain part): bullets as
"- ", numbers as "1. ", quotes as "> ", links as "text <address>".

---

[The guide](../controls.md) · Before: [Maps and 3D](maps-and-3d.md) · Next: [Canvas and reports](canvas-and-reports.md)
