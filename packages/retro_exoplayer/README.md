# retro_exoplayer

A Retro package with Java of its own: Media3's ExoPlayer in [Retro Nim UI](../../README.md)
apps on Android -- video and sound from files and the web (HLS, DASH, MPEG-TS, MP4, WebM, MP3,
AAC, FLAC...), its picture where the app lays it out -- and the kit's own player (`videoView`)
on every other system.

```nim
import retroui, retro_exoplayer

app "Watch", 640, 420:
  let e = exoView("https://example.com/film.m3u8", autoplay = true)
  if e.ended: label "The end."
  if e.error.len > 0: label e.error
```

- `exoView(url, height, w, autoplay, controls, key)`: play / pause, the position bar, the
  time; a click on the picture plays and pauses. It answers as `videoView` does (playing, ended,
  the position, the length, the error).
- `exoPlay`, `exoSeek`, `exoSpeed`, `exoClose` by its key.
- Nothing to set up: `retroapk` finds the package in the app's imports and puts its Java --
  `src/android/classes.dex`, ExoPlayer in it -- in the APK.

## A stream's player (0.2, retroui 0.99.4)

`streamView` is the picture alone in a place, for a TV's or a film's player that draws its own
keys on it -- what Ramsa TV plays its channels with.

```nim
let s = streamView(url, rect(0, 0, ui.w, ui.h), key = "tv",
                   headers = [("User-Agent", "MyTV/1.0"), ("Referer", "https://example.com/")],
                   audioLanguage = "ar", textLanguage = "en")
if s.buffering: spinner()                 # (laid out where the app puts it)
for t in s.tracks:                       # the sounds and the subtitles, named by language
  if not t.audio and t.language == "ar" and not t.chosen: streamChoose("tv", t)
if s.ended: streamPreload(nextUrl, "tv")  # the next one opened and held: it starts at once
```

- **Streams:** HLS, DASH, MPEG-TS and files; each request with the stream's own `headers`
  (User-Agent, Referer, a token). A short start (the picture after 0.7 s of it is in), at most
  15 s and 32 MB kept ahead; a broken stream tried again three times, back at the live edge
  when it fell behind. `light`: a second, small picture (half that, 480 lines at most).
- **Its picture:** a view of its own under what the app draws after it (0.5: always) -- the app's
  keys, a card, the subtitles are on it --, or with `texture`, while frames are drawn with the GPU,
  drawn by the kit as any picture of its own (rounded, under glass, scaled: the kit's
  `videoSurface`). `shape`: whole (black round it), filling its place, or stretched.
- **On a phone that folds** (0.6), held as a laptop: a stream that fills the window has its picture above the fold, black
  under it, where the app's keys at the foot of the window are.
- **Sound and subtitles:** `StreamEvent.tracks` (each named by its language, what kind of sound
  beside it: "Dolby Digital 5.1"), `streamChoose`, `streamTextOff`; `audioLanguage`,
  `textLanguage` asked for first ("off": none). The subtitles' words in `StreamEvent.cue`, drawn
  on the picture (`cues = false`: only told).
- **Opened ahead:** `streamPreload(url, key)`, paused and unseen until its `streamView`.
- **FFmpeg's sound decoders,** after the device's own -- a film in AC-3, E-AC-3, DTS or TrueHD
  that the device cannot decode is not silent: the Java of Media3's FFmpeg extension is in the
  package; the app brings `libffmpegJNI.so` (`ffmpeg/build-ffmpeg.sh` makes it, FFmpeg's
  decoders alone, LGPL) with `retroapk ... --java:FOLDER` (FOLDER/lib/<abi>/libffmpegJNI.so).
- **Picture in picture:** the kit's own -- `setAutoPip(true)` while it plays, `pictureInPicture()`.
- `streamPlay`, `streamSeek`, `streamSpeed`, `streamVolume`, `streamClose` by its key.
- Elsewhere `streamView` is the kit's `videoView`: on macOS and iOS AVFoundation with the
  headers, the tracks, the subtitles' words and `streamPreload` too.

- **While nothing shows** (0.3, retroui 0.99.7): `StreamEvent.waiting` says what it waits for --
  `swConnecting` (no answer yet), `swHeader` (its first bytes in, its tracks not read),
  `swKeyFrame` (its tracks read, no picture yet) -- and `waitedMs` for how long; `timeoutMs`
  stops it after that long with nothing shown, `error` saying what it waited for
  (`streamPlay` tries again). A film that never played and said nothing says so now.
- **A silent film explained** (0.3): `StreamEvent.unplayable` lists the sounds no decoder in the
  APK plays ("audio/ac3"), `ffmpeg` whether FFmpeg's decoders loaded. (Before 0.3 the dex renamed
  a class `libffmpegJNI.so` names, and AC-3, E-AC-3 and DTS were silent: kept by name now.)
- **Its state posted** (0.3): the player tells the app when it changes; nothing is asked of the
  Java each frame (a call a frame cost a page with a finger down a third of its frames).

- **The subtitles' look** (0.4, retroui 0.99.9): `streamView(cueStyle = CueStyle(size: 1.3, ink:
  color(255, 255, 0), plate: color(0, 0, 0, 170)))` -- where the kit draws them and on the player's
  own view alike; `drawCue(r, cue, look)` draws them on a picture of the app's own.
- **What it plays at** (0.4): `StreamEvent.bitrate` (bits a second: the picture's, else the
  network's measure), `droppedFrames`, `soundFormat` ("AAC Stereo 48 kHz").
- **A recording** (0.4): `streamRecord(key, path)` writes what it plays to a file as it comes,
  while it plays on; `streamRecordStop(key)` ends it, `recordedBytes` says how much. An MPEG-TS
  stream, or HLS of TS pieces, plays back as it was; HLS whose sound and picture come apart is not
  kept whole. A recording with no player -- a timer's, one that goes on after its channel is left
  or its view closed --: the kit's `recordStream(url, path, seconds, headers)` (retroui 0.99.16,
  every system), a job, from the stream's own address.
- **Its shape while it plays** (0.4): `streamShape(key, ssFill)`, or `shape` changed in
  `streamView` -- sent at once (0.3 took it only as it opened).
- **Beside other apps** (0.7, retroui 0.99.62): a stream with sound takes the system's audio focus as a film --
  a call or another app's sound pauses it or makes it quieter, and it goes on after --, pauses when headphones are
  pulled out, and keeps the network awake while it plays. One with no sound (`streamVolume(key, 0)`) asks for none.
- **Who paused it** (0.8): `StreamEvent.pausedBy` -- `spNone` while it plays, waits or has ended; `spUser`, the user or the app;
  `spFocus`, a call or another app's sound (it goes on by itself when that was for a moment); `spNoisy`, headphones pulled
  out. Show "Paused" and a play button for `spUser` and `spNoisy`, no more than a word for `spFocus`.
- **With the app away** (0.7): a stream that is heard goes on, in a foreground service of the media playback kind (the kit's
  own, in the package's manifest, as the network's permission is): nothing to add. Pause it in `pauseHooks` where it should not.
- Beside a picture narrower than its place is black (the player's view's box, or the kit's fill
  under a texture); what the app draws there after `streamView` is on it.

### One copy of Media3

The package's dex carries Media3 and Guava, moved under `org.retro.exoplayer.lib`: an app with a
copy of its own (`retroapk --maven:androidx.media3:...`, its own Java's) has two -- they do not
clash, but the APK carries both and two players' worth of code. To share one, build with
`-d:exoplayerShared` (`retroapk app.nim --nim:-d:exoplayerShared ...`): the package then puts
`src/android-shared/classes.dex` in the APK -- ExoGlue and the FFmpeg extension alone, 32 KB,
Media3 named as Media3 names itself -- and the app brings Media3 1.11 (exoplayer, its HLS and
DASH parts, the same version the package was built against):

```sh
retroapk app.nim --nim:-d:exoplayerShared \
  --maven:androidx.media3:media3-exoplayer:1.11.1 \
  --maven:androidx.media3:media3-exoplayer-hls:1.11.1 \
  --maven:androidx.media3:media3-exoplayer-dash:1.11.1
```

retroapk stops when two dex files in an APK hold the same class (0.99.7), naming both: two copies
of one library are found as the APK is built, not when one of them breaks on a device.

A newer Media3, or a change to the Java: `sh src/android/build-dex.sh` (`MEDIA3=1.x.y`;
`GUAVA_JAR`, `R8_JAR`, `ANDROID_JAR` for a computer without the network to Maven Central), and
keep the new `classes.dex`; `THIN=1` makes `src/android-shared/classes.dex`.

Media3, ExifInterface and Guava are the Apache License 2.0's (src/android/NOTICE.txt).

How a Retro package is made: [docs/packages.md](../../docs/packages.md).
