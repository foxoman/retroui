# Questions and limits

What people ask, and what the kit does not do.

[The manual](README.md) · before: [Safety and tests](safety-and-tests.md)

On this page: [FAQ](#faq) · [Limits](#limits)

## FAQ

**Why Windows 3.1?**
Because its controls are the clearest ever made for business work: every
control looks like what it does, data is dense, the keyboard reaches
everything, and nothing moves for no reason. It is also cheap to draw,
which is why Retro is small and fast. Everything else is modern: touch,
high-DPI screens, Arabic text, phones, threads.

**Can it look less retro?**
Yes. Six looks draw every control -- Classic, Glass, Gloss, Harmony, Web and
Lumen (Windows 11's) -- in any of 43 colour schemes or your own `Theme`:
`uiLook = lookLumen`, or `RETRO_LOOK=lumen ./app` to try one. `setUiFont`
and `loadUiFontFile("...")` change the font, `retroIcons = false` uses the
Nerd Fonts icons, and `appearanceSettings()` gives users the choices. See
[Looks](looks.md).

**Does the 3.1 look hold up on a 4K screen or a phone?**
Yes. Lines and bevels stay whole pixels (2x, 3x), the text is drawn at
the screen's own resolution with its heights fitted to the pixels at
every scale (100 %, 125 %, 150 %, 2x), and the pixel icons are
scaled by whole pixels. On touch screens the controls get
finger-sized, lists and pages scroll with momentum, and the layout folds
into one column (`adaptive`, `isCompact`).

**Can I use the fonts in my other programs?**
Yes: `src/retroui/fonts/Free*.ttf` are ordinary TrueType files, subsets of
GNU FreeFont under the GNU GPL v3 or later with the font exception (keep
the licence with them; `tools/genfreefont.py` makes them from GNU's
files).

**What do my users need to install?**
Nothing. The app is one file (an `.exe`, a binary, an `.app`, an `.apk`).
On Linux it needs a desktop -- X11 or Wayland, or Termux:X11 -- which every
desktop has, or none at all (a console: the screen driver); sound and
video use the system's audio and, for compressed formats, GStreamer when
it is there.

**How big is an app?**
"Hello" is 4.4 MB (`retrokit small`; 1.4 MB of it the fonts), a full file
manager 9.2 MB. Only what the app calls is linked: an app without the map does
not carry the map. Smaller: `retrokit small --lean` (no fonts carried, OpenGL
alone, no inspector: 2.3 MB), and `retrokit tiny` (one look or a few, drawn by
the processor: under 1 MB, 0.43 compressed; 1.4 MB with the graphics card's
drawing; an APK of 0.7 MB). See
[Speed and size](speed-and-size.md).

**Is drawing every frame slow, or bad for the battery?**
No. A frame runs only when something happened (input, a timer you asked
for with `wakeIn`, finished background work); an unchanged frame is not
drawn or sent; a changed one redraws only the bands that changed; a
minimized or covered window draws nothing; a caret rests after 10
seconds. An idle app uses no CPU (`RETRO_SMOKE` measures it).

**Where do widget ids come from? What about lists of rows?**
From the variable a widget is bound to, or its label. When the same
widgets repeat (a row per record), wrap each in `withId(record.id): ...`
or `pushId(i)` / `popId()`.

**How do I show data from a database or a server?**
Retro is the UI only, so any Nim library works: `db_connector` for SQLite,
PostgreSQL or MySQL, `std/httpclient` for web services, `std/json`. The
grid asks for each cell through a proc, so it can show a query's rows
without copying them; slow work goes to a thread with `retroui/background`
and comes back to the UI at the next frame.

**How do I make a report, a PDF or print?**
Write the report as HTML with `{{name}}` fields and `{{#items}}` loops
(Mustache style), or as Nim code; `retroui/report` lays it out in pages (headers, footers, totals,
page numbers), shows a preview, saves a PDF and prints. See
[Reports](business.md#reports-pdf-and-printing).

**Can I call something the toolkit does not wrap?**
Yes, always. `retroui/native` loads any library and calls any Java (Android)
or Objective-C (macOS, iOS) API by reflection; Nim's `{.importc.}` works
as in any Nim program. See [The system's own APIs](system-and-packages.md#the-systems-own-apis).

**Does it work with right-to-left languages?**
Arabic, Persian and Urdu are shaped (joined letters, lam-alef) and laid out
right to left, mixed with Latin words and numbers in the right order, in
labels, fields, lists, Markdown, HTML, charts and PDFs.

**How do I try a phone layout on my desktop?**
`RETRO_SIZE=420x840 RETRO_TOUCH=1 RETRO_CAPTION=1 ./myapp`: a phone-sized
window with touch metrics and the phone title bar. `isCompact()` and
`responsive(1, 2, 3)` adapt the layout.

**Can I have more than one window?**
Yes: `window "Tools", 300, 400: ...` opens one of the system's beside the
app's on Windows, macOS, X11 and Wayland ([More windows](desktop.md#more-windows));
on a phone, in a web page and on a screen without a desktop it is a dialog over
the app. `mdiArea` keeps windows inside the window, as 3.1's Program Manager did.

**Does it support screen readers?**
Yes, on every platform: Orca (Linux and BSD), NVDA, JAWS and Narrator
(Windows), VoiceOver (macOS and iOS) and TalkBack (Android) read every
control and can press, check, type and move the focus through it, with
nothing for an app to do but put a label before a box (see
[Screen readers and input methods](text-and-languages.md#screen-readers-and-input-methods)).
Everything also works from the keyboard, with a visible focus, and users
can enlarge the UI or the text and pick the high-contrast Paper scheme.

**Can I type Chinese, Japanese or Korean?**
Yes: the system's input method composes in the text box itself (X11,
Wayland, Windows, macOS, GTK 4, Android, iOS), and the platform's fonts draw what the
kit's own do not.

**Can I use it commercially?**
Yes: the kit is MIT, and the included data allow it; the text fonts are
GNU FreeFont, GPL v3 or later with the font exception -- hand out their
licence with the app (see [License](../../README.md#license)).

**Is the API stable?**
The calls for every day are: [stability.md](../stability.md) lists them, and a
check in CI fails when one of them changes. A name that goes is deprecated for a
release first, and the [CHANGELOG](../../CHANGELOG.md) says what to write instead.

## Limits

- What was tried on real devices: Android on a tablet and a phone of mine, with
  the apps in `examples/`. iOS runs in the Simulator on GitHub; no iPhone or
  iPad has run the kit yet. macOS and Windows run on GitHub's machines.
- What an input method is composing is drawn in the text box, its list of
  candidates under the caret. iOS's (UITextInput) has not been typed in on an
  iPhone yet.
- Screen readers were tried end to end with AT-SPI's own client (what Orca
  uses) and with UI Automation under Wine; VoiceOver and TalkBack build and
  pass the tests of their parts, but have not been listened to on a device.
- Retro Atelier's own picture controls (curves, levels, gradients, the
  brushes and swatches, the color field) and a canvas an app draws itself
  are read only as what they are (a picture) until the app says more with
  `accessNode`; the panels' tabs, buttons, boxes and the layer list around
  them are read.
- At fractional scales lines stay one whole pixel (or two at 200 %...):
  sizes and text follow the scale exactly, lines do not.
- Text shaping covers Latin (Vietnamese too), Greek, Cyrillic, Hebrew,
  Arabic (with Persian and Urdu letters) and Thai (its vowels and tone
  marks stacked by the kit); in the UI a font's own tables place Arabic's
  marks only where they shape its Arabic (FreeSans, a font file with GSUB's
  joining) -- FreeSerif and FreeMono are joined by the kit, their marks
  placed by it (documents use their tables). India's scripts -- Devanagari,
  Bengali, Gurmukhi, Gujarati, Odia, Tamil, Telugu, Kannada, Malayalam --,
  Khmer, Myanmar, Sinhala, Tibetan, Javanese, Balinese and their like are
  shaped, in a font of yours or the system's that has them (the kit carries
  none). Mongolian is not: its letters are drawn one by one.
  A font file is drawn with its own Arabic when it has GSUB's joining or
  the joined forms (presentation forms) in its character map; else
  FreeSans's Arabic stands in.
- `webView`'s system engine is a window of the system's over the app's:
  a menu or a list over it is seen through an opening cut in the page, which
  goes on round it; under a dialog it steps aside and a picture of the
  page stands in, so a page that changes then (a video) is still until
  the dialog closes. In an Android app the page lies under the app's
  picture: shown over the app's drawing, its place is left clear and the
  app's menus and dialogs are drawn over the live page;
  `webView(under = true)` puts it under the app's drawing instead (as
  `videoView(under = true)` does a video): the app's own controls are
  drawn on it too; `webView(inFrame = true)` draws a copy of the page as
  the kit's own (WebKitGTK off the screen, Android's page
  copied from under the app's picture -- macOS, iOS and Windows keep the
  system's view). It is used with the X11 driver (and Termux:X11),
  WinAPI, Cocoa and UIKit; on Wayland's own driver, SDL, GTK 4 and Siwin
  the kit's engine shows pages. WebKitGTK was run end to end on X11;
  WebView2 and WKWebView run in the live check on GitHub: on Windows,
  `WebView2Loader.dll` beside the program is the surest start (without it
  the kit finds the runtime where Windows keeps it). In a web page
  (`retrokit web`) a web view is the page's own frame: pages of the same
  site talk with the app, others are shown but not driven. `htmlView` lays
  out blocks, floats, tables, flexible boxes, grids (with named areas and
  lines) and positioned boxes; not scripts, `z-index` (a box out of the
  flow is drawn over the content of the box it is in), nor a grid's `fr`
  rows (as tall as their content).
- Video in the window on Windows (Media Foundation) and on macOS and iOS
  (AVFoundation) runs in the live check on GitHub, not yet by hand on those
  systems.
- More windows (`window`) open on X11, Wayland, WinAPI and Cocoa; on
  phones, in a web page and on a screen without a desktop they are dialogs
  over the app.
- An app as a web page has threads only in its `--threads` build and only
  where the browser keeps the page apart from other sites (else background
  work runs in the frame); no raw sockets and no other programs (chat goes
  over a WebSocket the server must offer); `httpRequest` waits for its
  answer (another site must allow the page: CORS). A thread started while
  every worker is busy starts once the page's thread is free again: a
  program that starts many threads and waits for them at once asks for
  more workers (`--threads:N`).
- The screen driver (DRM/KMS, framebuffer) is tested with a file as the
  screen, not yet on a real DRM screen.
- Store packages: a Developer ID signature, notarization and stapling are
  Apple's tools' (`retrokit mac --sign --notarize` runs them on a Mac); an
  iOS app is signed with your profile by `codesign`. The App Bundle passes
  `bundletool`'s checks and the MSIX `osslsigncode`'s and Windows' own
  (installed on GitHub), but neither has gone through Google Play's or
  Partner Center's upload yet. Windows signatures are stamped
  with the time only when `--timestamp` names an authority (the network is
  needed then).
- Maps: Apple's maps and Google's JavaScript map are web pages of theirs
  (`mapKitPage`, `googleMapsPage`), not tiles the kit draws; vector tiles
  are drawn flat (no 3D buildings or terrain).
- 3D: a model casts its shadow on the ground under it (`addShadow`), not
  on itself or on other models; no Draco or meshopt compression in glTF
  (export without them); cameras and lights of a model are not read (the
  view has its own).
- Retro Atelier: no Generative Fill; a Multichannel image made from CMYK
  keeps its four inks (one deleted would come back, separated again from
  the picture: delete inks from RGB's three). PostScript and EPS files open by the picture they hold (or their
  preview): there is no PostScript interpreter. Get Google Fonts is
  tested against saved copies of its answers, not the live catalog; its list of families is the one made with the
  kit (`tools/gengooglefonts.py`) -- a family Google added since is
  fetched by its name in the box below the list.
- Retro Files: sounds play from the start, without seeking, where
  neither GStreamer nor Android plays them (Windows and macOS use the
  system's sound playing). Paste Shortcut makes a symbolic link, and on
  Windows an Internet shortcut (.url) rather than a .lnk; a phone's shared
  storage has no links.
