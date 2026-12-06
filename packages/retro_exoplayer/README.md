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
let s = streamView(url, rect(0, 0, ui.w, ui.h), key = "tv", under = true,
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
- **Its picture:** a view of its own over the app's drawing, or `under` it -- the app's keys,
  a card, the subtitles drawn on it --, or with `texture`, while frames are drawn with the GPU,
  drawn by the kit as any picture of its own (rounded, under glass, scaled: the kit's
  `videoSurface`). `shape`: whole (black round it), filling its place, or stretched.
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

A newer Media3, or a change to the Java: `sh src/android/build-dex.sh` (`MEDIA3=1.x.y`;
`GUAVA_JAR`, `R8_JAR`, `ANDROID_JAR` for a computer without the network to Maven Central), and
keep the new `classes.dex`.

Media3, ExifInterface and Guava are the Apache License 2.0's (src/android/NOTICE.txt).

How a Retro package is made: [docs/packages.md](../../docs/packages.md).
