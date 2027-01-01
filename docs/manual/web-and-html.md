# Web and HTML

Pages, HTML and Markdown in the window, the network, signing in.

[The manual](README.md) · before: [Image editing](image-editing.md) · next: [Sound, video and the camera](sound-video-camera.md)

```nim
let ev = htmlView(readFile("help/index.html"), baseDir = "help")   # framed, scrolls
if ev.link.len > 0: openLink(ev.link)          # a web, mail, phone or map link: never a script
htmlBlock "<b>Bold</b> and <span style='color:red'>red</span> in a card"
let w = webView("https://nim-lang.org", key = "docs", engine = weSystem)  # the system's browser
if button("Back"): webGoBack("docs")
for m in w.messages: echo "the page says ", m     # retro.post(text) in its scripts
```

`htmlView` shows a safe subset of HTML — headings, paragraphs, bold,
italic, underline, strike, code, marked and coloured text, links, lists,
quotes, preformatted text, tables, pictures next to the page, definition
lists — read by a forgiving parser and styled by its CSS: style sheets,
`style` attributes and the old attributes, with floats, nested tables,
flexible boxes (`display: flex`: rows and columns, wrapped, `flex-grow`,
`justify-content`, `align-items`, `gap`), grids
(`grid-template-columns`: pixels, `fr`, `repeat`, `minmax`, `auto-fill`;
`grid-template-rows`; `grid-template-areas` and `grid-area`;
`grid-column` and `grid-row` by lines or `span`) and positioned boxes
(`position: relative`, `absolute`, `fixed`, with `top`, `right`,
`bottom`, `left`, `inset`). Scripts, frames and forms are left out, so no
page can run code or reach the network. `htmlToMarkdown` converts a page.

`webView` is a web page, shown by one of two engines:

- **The system's** (`engine = weSystem`, or `RETRO_WEB=system` for every
  view; the default in an Android app): the browser the system already has,
  placed over the widget — WebView2 on Windows 10 and 11, WKWebView on
  macOS and iOS, WebKitGTK on Linux and BSD (`libwebkit2gtk-4.1`, or 4.0,
  when it is installed), Android's WebView. Nothing is linked: it is loaded
  when the first page is shown, and without it the kit's engine stands in.
  Scripts, forms and video work; links are followed in it, with
  `webGoBack`, `webGoForward`, `webReload`, `webStop` and `webClose`.
  `webView(inFrame = true)` draws its page in the app's frame:
  WebKitGTK renders it off the screen (any X server, not only the X11
  driver's window), Android 8 and later copy it from under the app's
  picture, and the kit draws the pictures as its own -- glass over it, a
  panel that scrolls it, an animation that moves it -- and gives it the
  presses, the wheel and the typing over it.
  A menu or a drop-down list over the page is seen through an opening cut in it, the page
  alive round it; under a dialog a picture of the page stands in its place
  meanwhile (in an Android app both are drawn over the live page).
- **The kit's own** (`weKit`, and the default on desktops): local pages
  (`file://`, paths, `html:` text) drawn with `htmlView`, and pages on the
  web get a button that opens them in the browser.

**Retro DNS** (`examples/retrodns.nim`, `nimble dns`) changes the DNS
server of a phone or a computer: Android's with a VPN of its own Java
(`--java`), a computer's as its administrator (`retroui/admin`), a Mac's,
an iPhone's and an iPad's with a profile of encrypted DNS
([the examples](../../examples/README.md#retro-dns)); on Android a tile in the
quick settings and a widget on the home screen turn it on and off, and a
graph shows each server's speed over its last tests. Where a network
blocks encrypted DNS by the server's name, the VPN sends its TLS hello in
pieces (or connects by address with no name); it goes on to another server
when one stops answering, says why each lookup failed, and keeps a block
list of names answered on the phone (`!name` an exception). Since 1.6 a
phone in the Glass or Gloss look gets a phone app's design: a tab
bar (DNS, Servers, Favourites, More), a navigation bar, pages that slide
in, the servers in rows in groups with a switch for the VPN -- in Gloss,
the look its APK starts in, as phone apps were drawn in 2012. On a tablet
the sections are a list down the left, the page of the one picked beside
it. Since 1.9 its DNS page opens with the state -- Protected or not, where
the lookups go, the VPN's numbers -- and a big Connect; Encryption
(Automatic, HTTPS, TLS), the fastest servers from here numbered, a server
held for Connect, Test, Favourite and Copy, the phone's lookups in Activity
(one held to block it), Favourites in your order.

**Retro Music** (`examples/music.nim`, `nimble music`) plays your own
music -- the songs on the phone or the computer by songs, albums (Cover Flow
on its side), artists and genres, your playlists and lists made by
themselves, Up Next, shuffle and repeat, an equalizer of 10 bands, songs at
one loudness, a sleep timer, on in the background with the lock screen's
controls (`retroui/audiotags`, `audioPlayer`) -- and Spotify and YouTube
through their own services: Spotify's Web API (search, your
playlists and liked songs) with your own developer app, playback on your
Spotify apps and speakers through Spotify Connect (Premium) with Retro
Music as their remote and screen; your YouTube Music -- your playlists and
the songs you like, signed in with Google, and its search -- through the
YouTube Data API, played in the app in YouTube's own player; lyrics from
LrcLib, timed to the song. A tab bar, a mini player and pages on a phone;
on a tablet or a computer the sections down the left, the page beside
them; in Gloss, with a step-by-step guide in its Settings to connect
Spotify and YouTube ([the examples](../../examples/README.md#retro-music)). Since
2.1 it has TV: the free channels of the world by country with their logos
(the Free-TV list, fetched when it is opened), played in the app, their
sound going on in the background when you leave them; and Sign In with
Google in one tap when it is built with its own Google client. A music video
on the device plays with its picture on Now Playing (its sound on when you
leave it), and a song with no cover gets artwork made from it -- its album's
colors, waves of sound, a record's grooves or a meter's bars, its title
written on it -- on Now Playing, on Home's shelf of albums and on an album's
page (`cardShelf(art = ...)` draws a card's own picture).

**Retro Tasks** (`examples/tasks.nim`, `nimble tasks`) is a whole phone
app: tasks in lists, ticked off with a round check and put in order, each
with its day and time on wheels, a reminder (the phone's notification, also
with the app closed), a flag and a priority; Today, Upcoming, Flagged and
Completed; notes; a search -- its lists beside the page chosen on a
tablet -- [lesson 17](../../tutorials/17-whole-app/) builds it step by step.

**Retro Navigator** (`examples/navigator.nim`, `nimble navigator`) is a
whole browser made this way: a 1995 window around the system's engine,
with tabs, ads and trackers kept off the pages before they are fetched,
pages in 1995's look, the window's own scroll bars, secure connections,
videos full screen, screenshots marked up, and links loaded ahead
([the examples](../../examples/README.md#retro-navigator)).

![Retro Navigator: its welcome page, the look switch on the tool bar, the Location box](../examples/navigator.png)

The app's pages can call the app's procs, typed both ways
(`retroui/webbind`, as Tauri's and MyGo's bound functions):

```nim
import retroui, retroui/webbind
type Note = object
  title, text: string
var notes: seq[Note]
proc addNote(n: Note): int =
  ## Keeps a note; how many there are.
  notes.add n
  notes.len
webBind addNote                               # the page: await retro.call("addNote", {title, text})
writeFile("web/app.ts", webClientTs())       # its TypeScript: app.addNote(n): Promise<number>
webEmit("ui", "saved", %*{"count": notes.len})   # the page: retro.on("saved", f)
```

Arguments and answers go as JSON (`std/jsonutils`); a proc that raises
rejects the page's promise with an Error named "CallError"; a proc that
takes a `WebCall` answers later, or streams values (`send`, `finish`:
`retro.stream` in the page). Only the app's own pages may call -- its
HTML, a file, `webAppUrl` -- and the sites `webTrust` names; never a frame
of another site.

The system's engine talks to your app both ways, as Qt's web view does with
its web channel, without a bridge object to set up:

```nim
var ask = 0                                  # (beside your other state)

# in the frame:
webAllow("help", ["nim-lang.org"])           # other hosts: kept out, in page.blocked
let page = webView("help/index.html", key = "help", engine = weSystem)
for m in page.messages: handle(m)            # the page called retro.post(text)
if button("&Dark"): webPost("help", "dark")  # the page gets a "retro" event
if button("&Count"): ask = webRun("help", "document.querySelectorAll('h2').length")
for r in page.results:                       # a later frame: its answer, as JSON
  if r.id == ask: echo "headings: ", r.value, r.error
if button("&Larger"): webZoom("help", 1.25)  # text and pictures 125 %
```

In the page: `retro.post("text")` to the app, and
`window.addEventListener("retro", e => use(e.detail))` from it. The
`WebEvent` also says the address, the title, how much is loaded, and
whether Back and Forward can go. While a menu or a dialog of the app is
over it, the view steps aside and the widget shows a picture of the page
as it last was, so the menu is drawn over the page as over any control;
a click in the app takes the keyboard back from it. On Android nothing
steps aside: the page lies under the app's picture, and a finger on it goes
to the page itself, without the app in between.

The page is part of the app, as a page in a browser is part of the
browser:

```nim
webAppFolder(getAppDir() / "web")            # the app's own pages, scripts, styles
let ui = webView(webAppUrl("index.html"), key = "ui", engine = weSystem)  # app://local/...
webPermit("ui", {wpCamera, wpMicrophone})    # what the page may use when it asks (none by default)
for p in ui.asked: echo "the page wanted ", p # asked and not allowed
for d in ui.downloads: echo d.file, " ", d.done   # into the Downloads folder
if button("&Print"): webPrint("ui")          # the system's print dialog
```

A browser (0.99.32; Retro Navigator is one) asks more of its pages:

```nim
webSuspend("tab3")                           # asleep: its memory given back, its history and place kept
let ev {.cursor.} = webView(url, key = "tab1")
for u in ev.windows: tabs.add u              # a new window the page asked for: the app's to open
if ev.menu.shown: link = ev.menu.link        # a long press or a right click on a link: its menu
webFind("tab1", "nim")                       # ev.findCurrent of ev.findTotal
webRules([WebRule(pattern: "ads.example", action: wrBlock)])   # each request, every page
webDesktopMode("tab1", true)                 # a computer's pages; webProfile("tab2", "work")
webUserAgent("tab1", "MyBrowser/2 " & webDefaultAgent())   # a name of your own beside the engine's (0.99.61)
if wcProfiles in webCapabilities(): discard  # what the engine here can do
```

A setting is made before a page's first `webView` or later, in every frame or once: it is sent when it changes, on
every system's engine (0.99.61). `ev.hidden` says that nothing of a page is on the screen -- scrolled away, under a
dialog --; a script run in one then (`webRun`) is answered all the same. `webRead` (`retroui/webread`) reads a page
with no window: its `agent` is the place for your app's name and an address where you are found. It reads as
itself: a site that turns automatic readers away is one to ask, not to get round.

A window a page opens can be the page the engine has made for it, which knows the page that opened it:
sign-in windows need that. `webEvents` is for the pages that are not drawn this frame, and a page's video can
fill its view alone, for a small window of the app's:

```nim
for i, u in ev.windows: tabs.add (key: ev.windowKeys[i], url: u)   # draw it with that key: that very page
for t in tabs.mitems:                        # the tabs behind: their titles, downloads, sound
  if t.key != shown: t.title = webEvents(t.key).title
webVideoAlone("tab1")                        # the best video of the page, alone in it (false: the page again)
if ev.alone.w > 0: floating = ev.alone       # its size, once it is there
```

`useWebEngine("gecko")` with `import retro_geckoview` (packages/; Android, arm64) shows every page
with GeckoView, Firefox's engine: profiles kept apart, private pages, tracking protection. What a page
asks -- one of a list, a date, a file, a name and a password -- comes in the kit's own dialogs; add-ons with
their buttons, passwords kept, pages translated, and why one did not open (`geckoPage(key).error`) are in
the package's README.

A browser's own keys stay its own while a page has the keyboard (0.99.33; WebKitGTK, Android's
WebView, GeckoView), and an engine that says when its page changed is asked only then:

```nim
webAppKeys(["Ctrl+L", "Ctrl+K", "F9", "Ctrl+T"])   # once: hotkeyPressed("Ctrl+L") sees them
webSuspend("tab3")                                  # WebKitGTK: its process let go, about 100 MB
geckoTracking(gtStrict); geckoInstallExtension(url) # retro_geckoview
```

A script of the app's can go into every page a view shows, before the
page's own (an ad blocker's, a polyfill), and what the engine keeps can be
cleared:

```nim
webStartScript("page", "navigator.globalPrivacyControl = true;")  # before its first draw
let page = webView(url, key = "page", engine = weSystem)
if button("&Clear Data"): webClearData()     # cookies, storage and cache of every view
```

The engine holds memory of its own, on Android 100 MB and more. A page behind is put to sleep after
`webSleepAfter` (ten minutes; set it in milliseconds), and a few seconds after the last one was closed or
sleeps the engine gives its memory back. `webLetGo()` does both at once, when the user leaves the part of the
app with pages say; `webPagesHeld()` counts the pages awake. On Android an app's first page has the window
made anew, once: `viewsSoon()` before it, and every start after knows.

A view takes its start script when it is made: to change it, call
`webStartScript` again and `webClose` the view, and the next draw makes it
anew.

The page's scroll bars can be the window's own, drawn by the kit beside
the view as every other scroll bar of the app is, instead of the engine's;
they follow the page as it scrolls and scroll it (the arrows, the track,
the thumb, the wheel over them):

```nim
webScrollBars("page")                        # before its first draw
let page = webView(url, key = "page", engine = weSystem)
```

The engine itself can be kept from fetching what an ad blocker's list
names -- a site and those under it, or addresses with `*` in them -- but
nothing on the pages of the sites spared:

```nim
webBlockList(["doubleclick.net", "ads.example.com"], ["*://*/pagead/*"], spared = ["news.org"])
let page = webView(url, key = "page", engine = weSystem)
status = $page.kept & " requests kept off"   # WebView2 and Android count them
showBars = not page.fullscreen               # a video's full-screen button (the engine says so)
let pic = webSnapshot("page")                 # the page's last picture (webSnapshotNow asks one)
```

WebKit compiles the list into its content rules, WebView2 refuses the
requests before they go, Android's WebView answers them itself. A tab not
shown is paused (WebView2's TrySuspend) until it is shown again.

`webAppUrl` gives the app's pages an address of their own
(`app://local/`, `https://app.local/` on Windows,
`https://appassets.androidplatform.net/app/` on Android), so they fetch
each other as a site's files do, which a `file://` page may not. A page's
file box opens the system's file chooser. An Android app needs
the INTERNET permission for pages on the web (`retroapk
--permission:INTERNET`). While you make the app, `RETRO_WEB_TOOLS=1` offers
the engine's developer tools (Inspect Element in the page's menu, F12 in
WebView2, Safari's Web Inspector for WKWebView); without it they are off.

## Markdown

```nim
var notes = readFile("README.md")
let ev = markdownView(notes, baseDir = ".")   # framed, scrolls
if ev.link.len > 0: openLink(ev.link)         # "#heading" links scroll by themselves
if ev.task >= 0: toggleTask(notes, ev.task)   # a "- [ ]" box was clicked
markdown "**Inline** in a card or a page"
```

Headings (ATX and setext), paragraphs, **bold**, *italic*, ~~strike~~,
`code`, links (inline, reference, `<auto>` and bare `www.`), images,
fenced and indented code, block quotes (nested), bullet, numbered and
task lists (nested), tables with alignment, rules, hard breaks, escapes
and entities. Right-to-left paragraphs are aligned right, with Latin
words and numbers kept in their order; a list item or a quote in Arabic
has its bullet, number or bar at the right, and a table in Arabic its
first column at the right (a help page in Arabic reads right to left all
through).
