# retro_geckoview

GeckoView -- Firefox's engine -- as an engine of Retro Nim UI's `webView` in an Android app
(arm64; x86_64 on an emulator), for a browser. Each page is a GeckoSession of one GeckoRuntime, drawn by GeckoDisplay
into a surface the kit lays out where the app draws the page (over its drawing or under it), its
touches, wheel, keys and on-screen keyboard its own: Android hands them to the page itself, past
the app's frames, but where the app's controls lie over it.

What the kit's `webView` has for Android's WebView it has here too -- back and forward, scripts
(`webRun`, `retro.post`), downloads (into the app's Downloads folder, with their name, type and
size), the permissions (`webPermit`), a picture of the page (`webSnapshot`), a page let go of and
brought back (`webSuspend`: its history and place kept), find in page (`webFind`), a long press's
menu (`WebEvent.menu`), a new window told the app (`WebEvent.windows`), each page's settings
(`webDesktopMode`, `webUserAgent`), each request's rules (`webRules`), each site's scripts and
styles (`webInject`) -- and what GeckoView alone has: cookies kept apart per profile (`webProfile`,
GeckoView's `contextId`), private pages, tracking protection, web extensions. On every other
system the engine is not there (`webEngineNames` leaves it out) and the system's pages are shown.

```nim
import retroui, retro_geckoview
useWebEngine("gecko")                    # every webView: GeckoView where it is here
app "Browser", 900, 600:
  let ev {.cursor.} = webView("https://nim-lang.org", key = "tab1")
  for u in ev.windows: discard u          # (a new window: open it as a tab of your own)
```

## What a page asks

A page's `alert`, `confirm` and `prompt`, its lists, dates, times, colors and files, a site's own box
for a name and a password, an account to sign in with, a window it opens by itself, an add-on that
wants to be put in: each is asked with the kit's own dialogs, in the app's look, with nothing to do
for it. An app that shows them its own way sets `geckoOwnPrompts = true` and reads `geckoPrompts()`,
each answered with `geckoAnswer(id, ...)`.

## The page

| | |
|---|---|
| `geckoPage(key)` | why it did not open (`error`), its language and the one it is shown in, what it plays (`media`), that it asked to be closed (`closing`) |
| `geckoPlay(key, gmPause)`, `geckoNowPlaying(key)` | its music and video: paused, moved in; shown among the system's, with their buttons |
| `webVideoAlone(key, true)` | its video alone, filling it: a small window of the app's |
| `geckoTranslate(key, to = "ar")`, `geckoOriginal(key)` | translated on the device, by the engine's own models |
| `geckoSavePdf(key, path)` | the whole page as a PDF |
| `geckoState(key)`, `geckoRestore(key, state)` | its history and place, kept by the app from one run to the next |
| `geckoLeaveFullScreen(key)` | a page's full screen left |
| `geckoFootBar(key, dp(56))` | a bar of the app's over its foot, a phone's: how far down it is now -- down as one reads on, back as the page is drawn back. The page is laid out once; what it fixes to its own foot goes with the bar |

A window a page opens (`WebEvent.windows`) keeps what opened it: a site's sign-in window tells the
page behind it when it is done.

## The engine

```nim
var s = defaultGeckoSettings()
s.tracking = gtStrict                        # what follows a person from site to site
s.https = ghAlways                           # a page with no secure connection: asked about first
geckoSettings(s)                             # (as often as wished: only what changed is told)
geckoKeepPasswords(true)                     # a site's name and password: asked to keep, filled in
geckoInstallExtension("https://addons.mozilla.org/firefox/downloads/latest/ublock-origin/latest.xpi")
for b in geckoButtons("tab1"):               # the add-ons' own buttons, for this page
  if button(b.title): geckoPressButton(b.id, "tab1")
```

Passwords are kept encrypted with a key of the phone's keystore, which never leaves it.
`geckoClear()` forgets everything, `geckoClear(site = "example.com")` a site,
`geckoClear(profile = "work")` a profile. `geckoWarm(url)` opens the connection to a site a person
is about to go to.

### Its memory

The engine is several processes. What an app does not need is not started:

| | |
|---|---|
| the crash helper, 20 MB | never: Mozilla's crash reporter is off, nothing is sent (`src/android/manifest.txt`; an app that wants it says `android:enabled=true` in an entry of its own) |
| the add-ons' process, some 45 MB | from the first start after one was put in |
| the graphics card's process, some 20 MB | where there is 7 GB of memory or more: a driver that falls over then takes that process, not the app |
| the one kept ready for the next site, 35 MB | where there is 3.5 GB or more |

`GeckoSettings.memory` says otherwise: `gmLittle`, `gmPlenty`; an entry of `preferences` (`layers.gpu-process.enabled`,
`dom.ipc.processPrelaunch.enabled`) goes before both.

An app whose first page comes in the first ten seconds has the engine begun with its process the next time, while its
window is made: the page asks the network sooner. One that opens a page now and then holds nothing for it.

A page closed (`webClose`) is let go of (0.5). Firefox 162 keeps it for good, some 0.3 MB each: it forgets the window before the window's
Java side, and the window's script never takes its listeners back. `retroapk` puts five lines that do into that script,
`chrome/geckoview/content/geckoview.js` in the APK's `omni.ja` (Mozilla's, MPL 2.0; the lines and what puts them in are
[`src/retroui/omnijar.nim`](../../src/retroui/omnijar.nim)), and the package lets go of its own part. Of 48 pages opened and closed,
2 are there, not 48. An engine that does it itself goes in as it is.

### Screen readers

With TalkBack, a braille line, Switch or Voice Access on, the page is read: its tree stands beside the app's own controls, a finger that explores
the screen hears what of the page is under it, a double tap presses it. The tree is made only then, for each page open; a launcher's or a cleaner's
helper service is no reason for it.

## Building

Its Java is built against GeckoView, from Mozilla's Maven; GeckoView itself goes in the APK by
`retroapk --maven`:

```sh
sh packages/retro_geckoview/src/android/build-dex.sh       # once: classes.dex beside it
retroapk app.nim --abi:arm64-v8a --permission:INTERNET \
  --maven-repo:https://maven.mozilla.org/maven2 \
  --maven:org.mozilla.geckoview:geckoview-arm64-v8a:VERSION \
  --path:packages/retro_geckoview/src
```

`build-dex.sh` takes GeckoView's newest release, or `GECKOVIEW=VERSION`; give the APK the same
version. For an emulator: `--abi:x86_64` and `geckoview-x86_64`. Retro Navigator builds with it as `-d:navigatorGecko` (BUILDING.md has the line).

## What is inside

- `src/retro_geckoview.nim` registers the engine "gecko" (`registerWebEngine`): its procs call
  the Java through the kit's glue, and read what a page says the way Android's WebView glue says
  it (`webInfoState`).
- `src/android/RetroGecko.java`: the runtime, a session a page, their delegates (navigation,
  progress, content), a page asleep and woken. `GeckoPage.java`: what a page is drawn on, its touches
  and keys. `GeckoAsks.java`: what it asks. `GeckoMore.java`: what it plays, downloads, PDFs,
  translation. `GeckoAddons.java`, `GeckoLogins.java`: add-ons, passwords. `GeckoStart.java`: the engine begun with
  the app's process.
- `src/android/assets/retro-gecko/`: a built-in web extension -- a content script that runs the
  app's scripts in the page and gives it `retro.post`; a background page that hands the app's rules
  and block list (`geckoBlockList`) to the engine, which refuses a request without asking a script.

`sh tests/android/gecko.sh` (in the kit) tries it on an Android with adb; its Nim half is tested on
any computer, tests/test_gecko.nim.

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
