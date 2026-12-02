# retro_exoplayer

A Retro package with Java of its own: Media3's ExoPlayer in [Retro Nim UI](../../README.md)
apps on Android -- video and sound from files and the web (HLS, DASH, MP4, WebM, MP3, AAC,
FLAC...), its picture where the app lays it out, the kit's controls under it -- and the kit's
own player (`videoView`) on every other system.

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
- A newer Media3, or a change to `ExoGlue.java`: `sh src/android/build-dex.sh`
  (`MEDIA3=1.x.y`), and keep the new `classes.dex`.

Media3, ExifInterface and Guava are the Apache License 2.0's (src/android/NOTICE.txt).

How a Retro package is made: [docs/packages.md](../../docs/packages.md).
