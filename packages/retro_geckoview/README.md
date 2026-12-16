# retro_geckoview

GeckoView -- Firefox's engine -- as an engine of Retro Nim UI's `webView` in an Android app
(arm64), for a browser. Each page is a GeckoSession of one GeckoRuntime, drawn by GeckoDisplay
into a surface the kit lays out where the app draws the page (over its drawing or under it), its
touches, wheel, keys and on-screen keyboard given to the page. It is not GeckoView's own View.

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

## Building

Its Java is built against GeckoView, from Mozilla's Maven; GeckoView itself goes in the APK by
`retroapk --maven`:

```sh
sh packages/retro_geckoview/src/android/build-dex.sh       # once: classes.dex beside it
retroapk app.nim --abi:arm64-v8a --permission:INTERNET \
  --maven-repo:https://maven.mozilla.org/maven2 \
  --maven:org.mozilla.geckoview:geckoview:VERSION \
  --path:packages/retro_geckoview/src
```

`build-dex.sh` takes GeckoView's newest release, or `GECKOVIEW=VERSION`; give the APK the same
version. Retro Navigator builds with it as `-d:navigatorGecko` (BUILDING.md has the line).

## What is inside

- `src/retro_geckoview.nim` registers the engine "gecko" (`registerWebEngine`): its procs call
  the Java through the kit's glue, and read what a page says the way Android's WebView glue says
  it (`webInfoState`).
- `src/android/RetroGecko.java`: the runtime, a session a page, their delegates (navigation,
  progress, content, permissions), the surface, the downloads, a page asleep and woken.
- `src/android/assets/retro-gecko/`: a built-in web extension -- a content script that runs the
  app's scripts in the page, puts each site's scripts and styles in, finds the page's icon and
  gives `retro.post` to the page; a background page that keeps each request to the app's rules
  and block list (`geckoBlockList`) and counts what it refused.

Not checked on a device when it was made: CI builds the APK; run it on an arm64 phone or tablet.

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
