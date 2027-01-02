# Sound and video

[The guide](../controls.md) · Before: [Feeds, games and animation](feeds-games-and-animation.md) · Next: [The system's features](the-systems-features.md)

`playSound` plays a WAV file or its bytes, `tone` and `beep` make a sound
of their own, and `uiSound` plays the system's sounds for a message or an
error. They have no picture.

## qrRead, barcodeRead, barcodeBitmap, scannerView

Codes read from a picture: `qrRead` the QR codes in it (turned, in perspective, a little damaged: mended by their error correction), `barcodeRead` barcodes -- EAN-13, UPC-A, EAN-8, Code 128, Code 39 -- across it, down it or upside down (`retroui/barcode`, which makes them too: `barcodeBitmap`). `scannerView` (`retroui/scanner`) is the camera with a guide, reading both a few times a second on a worker and handing back each code once.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![qrRead, barcodeRead, barcodeBitmap, scannerView, normal](../controls/codesread-normal.png) | ![qrRead, barcodeRead, barcodeBitmap, scannerView, touch screen](../controls/codesread-touch-screen.png) | ![qrRead, barcodeRead, barcodeBitmap, scannerView, dark scheme](../controls/codesread-dark-scheme.png) |

```nim
let ean = barcodeBitmap(bcEan13, "4006381333931", module = 2, height = 60)
let eanRead = "Read: " & barcodeRead(ean)[0].text

drawBitmap(canvas(ean.w, ean.h), ean)
label eanRead
```

**API**

```nim
proc qrRead*(b: Bitmap; most = 4): seq[QrRead]
```

The QR codes in the picture `b` -- a camera's, a screenshot, a scan -- read: what each says,
where it is. Upright or turned any way, in perspective, a little damaged (as much as its
level of error correction mends). At most `most` of them.

```nim
proc qrDecodeModules*(dark: openArray[bool]; size: int; mended: var int): tuple[ok: bool; text: string;
                      version: int; ecc: QrEcc]
```

The text of a QR code's modules, `size` x `size`, row by row (true: dark) -- as `qrRead`
reads them from a picture; `ok` false when they don't make a code (too damaged).

```nim
proc barcodeRead*(b: Bitmap; kinds: set[BarcodeKind] = {BarcodeKind.low .. BarcodeKind.high}): seq[BarcodeRead]
```

The barcodes in the picture `b` read: across it or down it (it is turned a quarter for
those), either way round -- rows through its middle tried until one reads. Each found once.

```nim
proc barcodeBitmap*(kind: BarcodeKind; text: string; module = 3; height = 80; quiet = 10;
                    dark = color(0, 0, 0); light = color(255, 255, 255)): Bitmap
```

A picture of the barcode of `text`, `module` pixels a module, `height` high, `quiet` modules
of light either side (nil when `text` can't be written so).

```nim
proc barcodeModules*(kind: BarcodeKind; text: string): seq[bool]
```

The modules of the barcode of `text` (true: a bar), quiet zones not included; empty when
`text` can't be written so. EAN and UPC take their digits without the check (it is added) or
with it (it is checked).

```nim
proc scannerView*(key = ""; height = -1; qr = true;
                  barcodes: set[BarcodeKind] = {BarcodeKind.low .. BarcodeKind.high};
                  facing = cfBack; every = 250): ScanResult
```

The camera's picture (`cameraView`), `height` pixels high (-1: the room left), a guide in its
middle; its frames read every `every` ms on a worker for QR codes (`qr`) and the `barcodes`
asked. Returns a code the frame it is read -- once: the same code again only after three
seconds away --, with a tap felt (`haptic`) and the guide lit green a moment.

## animation (animated GIFs)

The frames of `loadGif` played round and round, each for its delay. The app wakes only when the next frame is due.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![animation (animated GIFs), normal](../controls/animation-normal.png) | ![animation (animated GIFs), touch screen](../controls/animation-touch-screen.png) | ![animation (animated GIFs), dark scheme](../controls/animation-dark-scheme.png) |

```nim
let gifFrames = loadGif(readFile("examples/assets/pattern.gif"))

row:
  animation(gifFrames, height = 48)
  label "An animated GIF"
```

**API**

```nim
proc animation*(frames: openArray[GifFrame]; height = 0; w = 0; paused = false;
                key = ""): Rect {.discardable.}
```

Plays the frames of `loadGif` round and round, each for its delay; the
first frame's size (or `height` with its proportions kept, or `w`).
It wakes the app only when the next frame is due. `paused` holds the
frame shown. Returns where it is.

```nim
proc animation*(a: Animated; height = 0; w = 0; paused = false; key = ""): Rect {.discardable.}
```

(0.99.62) Plays an animated picture (`openAnimated`: GIF, WebP, APNG), one picture of it in memory at a time, each read as
it is due, as many times as the file says; its own size (or `height` with its proportions kept, or `w`).
It wakes the app only when the next is due, and not at all out of view. `paused` holds the one shown. Returns
where it is.

```nim
var sticker = openAnimated(readFile("sticker.webp"))       # once
animation sticker, height = dp(120)
```

```nim
proc loadGif*(data: string): seq[GifFrame]
```

Every frame of the GIF in `data`, each a whole picture (0xAARRGGBB,
transparent where nothing was drawn yet), with its delay in
milliseconds (very short delays become 100 ms, as browsers do). A
still GIF gives one frame. Raises `ValueError` when `data` is not a
GIF or no frame could be read; a frame damaged later on ends the list.
All of them are in memory then: a long one is played by `retroui/animated`, one at a time.

```nim
proc playSound*(s: Sound; volume = 1.0; loop = false): SoundId
```

Plays `s` (made by `decodeWav`, `makeTone`...) over whatever else
plays, at `volume` (1 as recorded), again and again with `loop`
(until `stopSound`). `NoSound` when it cannot be played.

```nim
proc playSound*(path: string; volume = 1.0; loop = false): SoundId
```

Plays the sound file `path`: WAV everywhere; MP3, OGG, AAC, FLAC and
others where the system plays them (see the table above). `NoSound`
when the file is missing or cannot be played here.

```nim
proc tone*(hz: float; ms: int; volume = 0.5; wave = wSine): SoundId {.discardable.}
```

Plays a tone of `hz` hertz for `ms` milliseconds.

```nim
proc beep*()
```

The short beep of an app that says "no" (or "look here").

```nim
proc uiSound*(kind: UiSound; volume = 1.0)
```

A short sound for the moments apps have them: a click, a new
message, something done, a warning, an error. Made here, no files.

## videoView

A video with play, pause, a position bar and the time: a file or a web address (HLS where the system plays it), played by the system's own player and drawn by the kit in the window -- Media Foundation on Windows, AVFoundation on macOS and iOS, GStreamer on Linux, Android's VideoView. Space plays and pauses. `videoFullScreen(key, true)` gives it the whole screen: on Android the phone turned on its side, the system's bars out of the way. On Android the player lies under the app's picture (0.99.3): shown over the app's drawing its place is left clear and the app's menus and dialogs are drawn over it, it stays playing; `under = true` puts it under the drawing -- a caption, a play button, a fade of the app's drawn on it -- the same player, going from one to the other. A stream's own `headers` (User-Agent, Referer) go with each request; `preloadVideo` opens one ahead, paused and unseen; `videoTracks`, `chooseVideoTrack`, `setVideoText` and `videoCue` -- its sounds and subtitles, and the subtitles' words now -- where the system's player says (AVFoundation on macOS and iOS; on Android `retro_exoplayer`'s `streamView`) (0.99.4).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![videoView, normal](../controls/videoview-normal.png) | ![videoView, touch screen](../controls/videoview-touch-screen.png) | ![videoView, dark scheme](../controls/videoview-dark-scheme.png) |

```nim
let movie = getHomeDir() / "Videos" / "Harbour.avi"

videoView(movie, height = dp(260))
```

**API**

```nim
proc videoView*(path: string; height = -1; w = 0; autoplay = false; controls = true;
                key = ""; audio = false; speed = 1.0; title = "";
                headers: openArray[(string, string)] = []): VideoEvent {.discardable.}
```

A video in the window, with play / pause, a position bar and the time
under it (`controls`); Space plays and pauses, Left / Right go back
and on 5 seconds, Home to the start, when it has the focus; a click on
the picture plays and pauses. `path` is a file or a web address
(http, https; HLS where the system plays it). The system's own player
plays it and the kit draws its pictures in the window (under its
menus and dialogs): Media Foundation on Windows, AVFoundation on macOS
and iOS, GStreamer on Linux; in an Android app the system's VideoView
shows it, laid under the app's picture. Where there is none it shows a
button that opens the file in the system's player.
`key` tells several apart. `audio`: a sound file (`audioView`).
`speed`: how fast it plays (0.5 .. 3; a voice keeps its pitch) where
the system's player plays it (Android's sounds, GStreamer, Media
Foundation, AVFoundation, the browser). `title`: the name shown (and
read by screen readers) instead of the file's.

On a foldable held as a laptop (0.99.56) a video its fold crosses shows its picture above the
fold and its controls under it; an app's own controls, drawn at the foot of the view, are there too.

**What the app draws after `videoView` is on the picture, on every system** (0.99.55: Android
too, with nothing asked for): its own buttons, Skip Intro, a card, the subtitles. A menu or a
dialog over it leaves it playing; a press no control takes there goes to the view.

`headers` (0.99.4): a web address asked with them -- User-Agent, Referer, a token -- where
the system's player takes them (Android's, AVFoundation's). Its sounds and subtitles:
`videoTracks`, `chooseVideoTrack`, `videoCue`; opened ahead: `preloadVideo`. A stream's
player of its own on Android (Media3: HLS, MPEG-TS, FFmpeg's sound): `retro_exoplayer`'s
`streamView`.

(0.99.33) Short of memory, a video not drawn and not playing -- on a tab behind -- lets its
player go (its pipeline, its decoders) and opens again where it was when it is drawn;
`videoPlayersOpen` counts the players open.

```nim
proc closeVideo*(key: string)
```

Lets the player of the `videoView` (or `audioView`) with this `key`
(or path) go.

```nim
proc videoPlayersOpen*(): int
```

(0.99.33) How many `videoView` and `audioView` players hold the system's player open now:
a video drawn, or paused and not let go of yet -- short of memory one not drawn is (for a
memory log, a test).

```nim
proc videoFullScreen*(key: string; on: bool)
```

The `videoView` of `key` given the whole screen by the app (its `videoView` drawn as big as
the window): on Android the phone turned on its side and the system's bars out of the way
(they come back with a swipe from the edge); `on` false: the phone as it was. Elsewhere
nothing more is needed than the video drawn as big as the window.

```nim
proc preloadVideo*(path: string; key: string; headers: openArray[(string, string)] = [])
```

(0.99.4) `path` opened ahead and held, paused and unseen, so `videoView(path, key = key)`
shows it at once -- the next episode while this one ends, the channel after this one. Where
the kit draws the pictures (macOS, iOS, Windows, Linux); on Android `retro_exoplayer`'s
`streamPreload` does it. `closeVideo(key)` lets it go.

```nim
proc videoTracks*(key: string): seq[VideoTrack]
```

(0.99.4) The sounds and the subtitles of what the `videoView` of `key` plays -- empty until
it is ready, and where the system's player does not say (AVFoundation on macOS and iOS says;
on Android `retro_exoplayer`'s `streamView` does).

```nim
proc chooseVideoTrack*(key: string; t: VideoTrack)
```

(0.99.4) The sound or the subtitles `t` (`videoTracks`) played by the `videoView` of `key`.

```nim
proc setVideoText*(key: string; on: bool)
```

(0.99.4) False: no subtitles for the `videoView` of `key` (true: nothing -- a subtitle track is
chosen with `chooseVideoTrack`). 0.99.37: `videoTextOff(key)` before.

```nim
proc videoCue*(key: string): string
```

(0.99.4) The words of the subtitles chosen for the `videoView` of `key`, shown now ("" none;
lines apart by a new line) -- for the app to draw on the picture where it likes.

## liveView

(0.99.63) Video as it comes from a socket, a moment later on the screen: a computer far away, a phone's screen, a camera over the
network. `retroui/livevideo`; the packets are H.264 or H.265, decoded by the system. What a player with a film is, is `videoView`.

```nim
let screen = openLiveVideo(lcH264)
screen.onNeedKey = proc () {.gcsafe.} = askForKeyFrame()
# the thread that reads the socket:   screen.feed(packet)
let r = liveView(screen)
if ui.pressed and hover(r): click((ui.mx - r.x) * screen.width div max(1, r.w), (ui.my - r.y) * screen.height div max(1, r.h))
```

```nim
proc liveView*(v: LiveVideo; height = -1; w = 0; stretch = false): Rect
proc draw*(v: LiveVideo; r: Rect): bool
proc openLiveVideo*(codec = lcH264): LiveVideo
proc feed*(v: LiveVideo; packet: openArray[byte]; tag = 0'i64): bool
```

`liveView` fits the picture into the room left (`height`, `w`; `stretch` fills it) and returns where it is; "Waiting for the
picture..." or why there is none shows in its place. `draw` puts it in a rectangle of the app's own. The manual has
[the whole of it](../manual/sound-video-camera.md#live-video-from-a-socket-09963).

## cameraView

The camera's live picture in the window, drawn by the kit under its menus and dialogs, through the system's own API (Video4Linux, Media Foundation, AVFoundation, Camera2; getUserMedia in a web page): photos, videos of it, and sound recorded from the microphone. On an Android phone the picture stands up as the phone is held, a photo is the sensor's whole size, two fingers zoom and a tap focuses; `cameraCaps` says what the camera lets the app set.

*The picture is the camera's.*

```nim
let cam = cameraView(height = dp(240))
row:
  if button("&Photo"):
    cameraPhoto("", "photo.jpg")
  if button(if cam.recording:
    "&Stop"
  else:
    "&Record"):
    if cam.recording:
      cameraStop()
    else:
      cameraRecord("", "clip.mp4")
```

**API**

```nim
proc cameraView*(key = ""; camera = ""; facing = cfAny; height = -1; w = 0;
                 mirror = false; touch = true): CameraEvent {.discardable.}
```

The camera's live picture, as large as fits, `height` pixels high (-1:
the room left). `camera`: one of `cameras()` (""): the first, or one
that looks `facing`). `mirror`: shown as in a mirror (a front camera).
The camera is on while the view is drawn, and off once it is not.
`touch`: two fingers zoom, a tap focuses there (where the camera can:
`cameraCaps`).

```nim
proc cameras*(): seq[CameraInfo]
```

The cameras the system has.

```nim
proc cameraPhoto*(key = ""; path: string)
```

Saves a photo to `path`: on a phone (Android) a JPEG at the sensor's
whole size, with the flash and the zoom set; elsewhere the camera's
next picture (JPEG; PNG by its extension). `CameraEvent.photo` says
when it is there.

```nim
proc cameraRecord*(key = ""; path: string): bool {.discardable.}
```

Records the camera into the video `path` (MP4, H.264, 30 pictures a
second, by `retroui/media`'s writer) until `cameraStop`; false when
the camera shows nothing yet or no writer is there.

```nim
proc cameraStop*(key = "")
```

Ends the recording `cameraRecord` started; `CameraEvent.saved` says
when the video is written.

```nim
proc cameraFrame*(key = ""): Bitmap
```

The camera's latest picture (nil: none yet), to read it: a barcode,
a face. Not to be changed.

```nim
proc cameraClose*(key = "")
```

Lets the camera go now (it goes by itself once its view is not drawn).

```nim
proc cameraCaps*(key = ""): CameraCaps
```

What the camera of the view `key` lets the app set (all 0 until it is
open, and where nothing can be).

```nim
proc cameraZoom*(key = ""; zoom: float)
```

Zooms the camera: 1 none, 2 twice as near; under 1 a wider lens where
the phone has one (kept in `cameraCaps`' range).

```nim
proc cameraFlash*(key = ""; flash: CameraFlash)
```

The flash, for the photos (`cflTorch`: on now, as a torch).

```nim
proc cameraFocus*(key = ""; x, y: float)
```

Focuses (and measures the light) at `x`, `y` in the picture (0..1 of
`cameraFrame`'s width and height); a negative `x`: by itself again.
(A tap on the view does it.)

```nim
proc cameraExposure*(key = ""; ev: float)
```

Brighter (more than 0) or darker, in EV (`cameraCaps`' range).

```nim
proc cameraStream*(key = ""; camera = ""; facing = cfAny; onPicture: proc (picture: Bitmap) = nil): string {.discardable.}
```

(0.99.62) The camera on by itself, drawn or not, its pictures handed to `onPicture` as they come -- to be sent in a call,
looked at for a code, shown in a place of the app's own --, until `cameraClose(key)`. "" or why there is none
(on a phone: that the user is being asked; `cameraStreamError` says how it stands). Called again with the same
`key`: only the `onPicture` is changed. The picture is the kit's own, good until the next: copy what you keep.
They come in the app's thread, between its frames; `cameraFrame(key)` has the latest, and `cameraView(key)` shows
it. With the app in the background no phone gives its camera.

```nim
proc cameraStreamError*(key = ""): string
```

(0.99.62) Why no pictures come from `cameraStream(key)` now ("" when they do, or are about to).

```nim
proc cameraPictures*(key = ""): int
```

(0.99.62) How many pictures have come from `cameraStream(key)`: another one since you looked when it has grown.

```nim
proc recordSound*(path: string): bool
```

Records the microphone into `path` until `stopRecordingSound`: a WAV
file (16-bit, 44.1 kHz, mono) on Linux and Windows; on Android, iOS
and macOS the system's recorder writes it (AAC in an .m4a by its
extension, else WAV). False when there is no microphone (or the user
said no).

```nim
proc stopRecordingSound*(): int {.discardable.}
```

Ends the recording `recordSound` started and writes it; how long it
is in milliseconds (0: not known, -1: it could not be written).

```nim
proc recordingSound*(): bool
```

The microphone records.

```nim
proc soundLevel*(): float
```

How loud the microphone is now, 0..1 (a meter; 0 when not recording).

## setNowPlaying, mediaKeys

What the app plays, shown where the system shows it -- the lock screen, the notification shade, the taskbar's media flyout, the menu bar's Now Playing, the desktop's media applet, the browser's media hub -- and what the user presses there and on media keys, handed to the app (MPRIS, the System Media Transport Controls, MPNowPlayingInfoCenter, a MediaSession, the browser's Media Session). Call it every frame: the system is told only what changed.

*The system draws it, outside the app.*

```nim
setNowPlaying(NowPlaying(title: "Morning bell", artist: "Retro", playing: true,
                         positionMs: 12000, durationMs: 95000, canNext: true))
for k in mediaKeys():
  if k.key == mkPlayPause:
    discard
```

**API**

```nim
proc setNowPlaying*(np: NowPlaying)
```

What the app plays, for the system's media controls; the controls'
presses come in `mediaKeys`. Call it when it changes, or every frame:
the system is told only what changed (a position that keeps time with
the playing is not news).

```nim
proc endNowPlaying*()
```

The app plays nothing now: the system's controls let it go.

```nim
proc mediaKeys*(): seq[MediaKeyEvent]
```

What the system's media controls asked since the last frame (the lock
screen, the media keys of a keyboard or a headset, the desktop's media
applet). Empty (and nothing made) when nothing was pressed.

## mediaSessions: what the other apps play

The media sessions of the other apps -- a music app, a podcast, a video in a browser -- each with what plays (`title`, `artist`, `album`), where it is, whether it plays and the buttons it takes: `pressSession(s, mkPlayPause)` presses one, `pressSessionAction` one of its own (a like, a shuffle), `sessionArt` gives its picture's bytes (from an address, or the notification's, when the session gives none). Its own volume: `volume`, `volumeMax`, `setSessionVolume`; the playing app's icon: `sessionAppIcon`; its own buttons' icons: `sessionActionIcon`; the app brought up: `openSessionApp`; where it is between reads: `sessionPositionNow` (from its `speed` and `readAt`). The packages with a notification -- a launcher's dots -- `notifiedPackages` (the same access). Android: the user gives the app "Notification access" (`canSeeSessions`, `askToSeeSessions`; `retroapk --media-sessions`, added by itself); Linux and BSD: the MPRIS players on the session bus. Ask once a second: a position goes on by itself while it plays.

*The other apps draw them; the app reads them.*

```nim
for s in mediaSessions():
  if s.playing and s.canPause:
    pressSession(s, mkPause)
  discard sessionPositionNow(s)
```

**API**

```nim
proc mediaSessions*(): seq[MediaSession]
```

The media sessions of the other apps now -- a music app, a podcast, a video in a browser --
each with what plays, where it is and the buttons it takes: Android (its listener, the user
allowed: `canSeeSessions`), Linux and BSD (MPRIS players on the session bus) and Windows 10
and later (0.99.11: the system's media sessions -- no app's own buttons, no volume); empty
elsewhere. It asks the system each time: once a second is often enough (a position goes on
by itself while it plays). The app's own session is not among them (Windows: it is).

```nim
proc canSeeSessions*(): bool
```

The other apps' media sessions can be read: on Android the user allowed the app
"Notification access" (`askToSeeSessions`; an APK made with `retroapk --media-sessions`);
on Linux and BSD a session bus (MPRIS); Windows 10 (1809) and later (0.99.11); elsewhere not
(macOS, iOS, the web).

```nim
proc askToSeeSessions*()
```

Android: opens the system's page where the user gives the app "Notification access" (it
reads no notification: the system gives the media sessions only to such an app).

```nim
proc sessionArt*(s: MediaSession; most = 1024): string
```

The session's picture, its file's bytes (a PNG or a JPEG: `pictureFromBytes` of
retroui/imaging, 0.99.17); "" when it has none or it is on the web (Linux: `artUrl`, for
the app to fetch). Windows: read from the system each time (keep it while the title is the
same). `most` (0.99.51): on Android made no larger than so many pixels a side (512 before) --
as large as it is shown is enough. Android itself keeps a picture an app hands it at 320 dp
a side; one it names by its address comes as large as it is.

```nim
proc pressSession*(s: MediaSession; key: MediaKey; ms = 0)
```

Presses one of the session's buttons: play, pause, play or pause, stop, next, previous;
`mkSeekTo` goes to `ms`, `mkSeekBy` on (or back) by `ms`.

```nim
proc pressSessionAction*(s: MediaSession; action: string)
```

Presses one of the session's own buttons (`MediaSession.actions`: its `id`). Android.
(0.99.15) An id "n:<i>" is a button of the playing app's notification: its own intent sent.

Another app's player, all from here (0.99.15: what Now Playing kept Java of its own for): its
volume (`setSessionVolume`, `volume`, `volumeMax`), its app's icon (`sessionAppIcon`), its own
buttons and its notification's (`actions`, `pressSessionAction`, `sessionActionIcon`), its
picture -- a bitmap, or a content:// or web address of one (`sessionArt`) --, the app opened
(`openSessionApp`).

```nim
proc sessionPositionNow*(s: MediaSession): int
```

Where the session is now: as it was read, on since then at its speed while it plays -- for
a bar that moves between reads (0.87).

```nim
proc sessionAppIcon*(s: MediaSession): string
```

The playing app's icon, PNG bytes (`pictureFromBytes`, retroui/imaging); "" none (Android; 0.87).

```nim
proc sessionActionIcon*(s: MediaSession; action: string): string
```

The icon of one of the session's own buttons (`MediaSession.actions`: its `id`), PNG bytes,
from the app's own pictures; "" none (Android; 0.87).

```nim
proc openSessionApp*(s: MediaSession): bool {.discardable.}
```

Brings up the playing app -- its own page for what plays (Android), its window (Linux:
MPRIS's Raise). 0.87.

```nim
proc setSessionVolume*(s: MediaSession; v: int): bool {.discardable.}
```

The session's own volume, 0 .. `volumeMax` (when `canSetVolume`). Android; 0.87.

```nim
proc notifiedPackages*(): lent seq[string]
```

(0.99.40, Android) The packages with a notification now -- not a group's summary, not one
whose channel keeps it off the icons --: a launcher's dots on its apps. It needs the same
"Notification access" as the sessions (`canSeeSessions`, `askToSeeSessions`); none without
it, and elsewhere. Cheap: ask it each frame (Android tells the app when they change; nothing
is copied).

## audioView

A sound file or a web address to play: its name (or `title`), play and pause, a position bar and the time (MP3, AAC, OGG, FLAC, WAV where the system plays them), at any `speed` (0.5 to 3, a voice keeping its pitch). `seekVideo` and `playVideo` move and start it from the app -- where a podcast was left, the media keys. It plays on when the app stops drawing it, and on Android and iOS with the app in the background.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![audioView, normal](../controls/audioview-normal.png) | ![audioView, touch screen](../controls/audioview-touch-screen.png) | ![audioView, dark scheme](../controls/audioview-dark-scheme.png) |

```nim
let song = getHomeDir() / "Music" / "Morning bell.ogg"

audioView(song, height = 120, speed = 1.5, title = "Morning bell")
```

**API**

```nim
proc audioView*(path: string; height = -1; autoplay = false; key = ""; speed = 1.0;
                title = ""): VideoEvent {.discardable.}
```

A sound file or a web address to play: a panel with a note and its
name, play / pause, a position bar and the time under it (MP3, AAC,
OGG, FLAC, WAV... where the system plays them: Android, GStreamer on
Linux, Media Foundation on Windows, AVFoundation on macOS and iOS, the
browser; elsewhere it plays from the start with `playSound`, without
the position). `speed`: as `videoView`'s. It plays on when the app
stops drawing it (another page) -- in an Android app in the
background too, with the system's notification that it plays; on iOS
with the app's `UIBackgroundModes` audio (`retroios` adds it).
`closeVideo` stops it. `title`: the name shown instead of the file's.

```nim
proc seekVideo*(key: string; ms: int)
```

Sends the `videoView` or `audioView` with this `key` (or path) to `ms`
milliseconds, in its next frame: where a podcast was left, the media
keys' seek.

```nim
proc playVideo*(key: string; play = true)
```

Plays (or with `play` false pauses) the `videoView` or `audioView` with
this `key`, in its next frame: the media keys, a Play button of the
app's own.

```nim
proc closeVideo*(key: string)
```

Lets the player of the `videoView` (or `audioView`) with this `key`
(or path) go.

## audioPlayer

A sound played with nothing drawn, for an app that draws its own player (a music app's Now Playing): called every frame for what plays, it returns where it is -- playing, `ended` in the frame it ended, the position, the length, why it cannot play. `playVideo`, `seekVideo` and `closeVideo` take its `key`; a new path for the same key plays the next song. `setPlayerVolume` sets its volume (a fade, a song's ReplayGain); `setPlayerEqualizer` its 10 bands (`EqualizerBands`, dB), where `playerEqualizer()` says there is one (Android, GStreamer). It plays on in the background as `audioView` does; with `setNowPlaying` and `mediaKeys` the lock screen shows it and works it. `musicAccess` and `askMusicAccess`: an Android app asks the user for the music on the phone; `musicFolders`: where music is kept. Each file's title, artist, album, cover and length: `retroui/audiotags`.

*It draws nothing: the app draws its player -- Retro Music's Now Playing (`examples/music/local.nim`).*

```nim
let ev = audioPlayer(getHomeDir() / "Music" / "Morning bell.ogg", "music")
setPlayerVolume("music", 0.8)
setPlayerEqualizer("music", [4.0, 3, 0, 0, 0, 0, 0, 2, 3, 4])
label(if ev.playing:
  "playing"
else:
  "paused")
```

**API**

```nim
proc audioPlayer*(path: string; key: string; autoplay = false; speed = 1.0): VideoEvent {.discardable.}
```

A sound file or a web address played with nothing drawn: an app that draws its own player
(a music app's Now Playing, its bar) calls it every frame for what plays, and gets where it
is (`VideoEvent`: playing, ended -- in the frame it ended --, the position, the length, why
it cannot play). `key` names it: `playVideo`, `seekVideo`, `closeVideo`, `setPlayerVolume`,
`setPlayerEqualizer` take it. A new `path` for the same `key` plays the next sound (what
was asked of the player -- its volume, its equalizer -- kept). It plays where `audioView`
does, as it does: on in the background (in an Android app with the system's notification
that it plays; on iOS with UIBackgroundModes audio), its speed with the pitch kept.
Calling it is not needed to keep it playing: it plays on while the app draws other things
-- but its state is read back, and its end seen, when it is called.

```nim
proc setPlayerVolume*(key: string; volume: float)
```

The volume of the `audioPlayer` (or `audioView`) with this `key`: 1 as recorded, 0 silent
(up to 4 louder where the system's player can: GStreamer; elsewhere at most 1) -- a fade, a
song's ReplayGain. Kept for the next sound of the same `key`.

```nim
proc setPlayerEqualizer*(key: string; gains: openArray[float])
```

The equalizer of the `audioPlayer` with this `key`: a gain for each of `EqualizerBands` (dB,
-12 .. 12; 0 as recorded; none, or all 0: off). Kept for the next sound of the same `key`.
Where there is none (`playerEqualizer` false) it changes nothing.

```nim
proc playerEqualizer*(): bool
```

`setPlayerEqualizer` changes the sound here: Android (its own equalizer, the device's
bands taken from the 10 asked for), Linux and the like with GStreamer's equalizer-10bands.

```nim
proc musicAccess*(): bool
```

The app may read the music on the device: always but in an Android app not let yet
(Android 13 on: "Music and audio"; before: the storage) -- `askMusicAccess`.

```nim
proc askMusicAccess*()
```

Asks Android to let the app read the music on the device (its question, once; in an
Android app only -- elsewhere it may). `musicAccess` says when it was let.

```nim
proc musicFolders*(): seq[string]
```

Where music is kept that exists here: the phone's Music, Download and Recordings (an Android
app with `musicAccess`), the user's Music on a desktop (else the home folder).

---

[The guide](../controls.md) · Before: [Feeds, games and animation](feeds-games-and-animation.md) · Next: [The system's features](the-systems-features.md)
