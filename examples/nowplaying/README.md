# Now Playing

A floating player for Android: whatever any app is playing -- music or a
video -- in a small glass window over your other apps, with its cover, its
controls, its lyrics. Made with [Retro Nim UI](https://github.com/foxoman/retroui),
in Nim, with no Java of its own.

![The card, tall: the cover, the lyrics, the artist, and on glass](preview.png)

## What it does

- **Shows what plays, from any app.** YouTube, YouTube Music, Spotify, VLC,
  a browser: the title, the artist, the cover, the place in the track and
  the volume, read from Android's media sessions -- the same the
  notification's player shows.
- **Controls it.** Play, pause, next, previous, seek, volume, and the
  playing app's own buttons (a like, a shuffle, a repeat). The app's icon
  opens that app.
- **Floats.** Opened from its icon it is a small window over everything
  else. Drag it anywhere by its body; the gear opens its settings under it;
  the x closes it.
- **Two styles.**
  - **Card** -- its body the cover, blurred. Press the cover and it grows
    tall, the cover across its top. Every control a small pane of glass.
  - **Record** -- a pill with a record that turns and a tone arm that comes
    down when the music starts.
- **Lyrics and the artist** (the tall card's two buttons). The lyrics line
  by line as they are sung -- press a line to go there -- and some of the
  artist's songs. Off until you turn it on: see [Privacy](#privacy).
- **Sharp covers.** Kept as large as a tablet shows them; with lookups on,
  fetched 1000 pixels a side when the track is surely found.
- **Glass.** Solid, Clear or Clearer: blurred by the system where it blurs
  behind windows, else your wallpaper, blurred, behind the player.
- **Light and dark**, as the system or your choice; four sizes.
- **A sleep timer** (pause after 15, 30 or 60 minutes), **the time left**
  (press the time at the slider's right end), **the source** when several
  apps have media, and **Motion** on or off.

A video shows its cover (its thumbnail): Android gives no app another app's
moving picture.

## Pictures

| | |
|---|---|
| ![The card, small](screenshots/card-small.png) | ![The record](screenshots/record.png) |
| The card, small | The record |
| ![The card, tall](screenshots/card-tall.png) | ![The lyrics](screenshots/card-lyrics.png) |
| The card, tall | The lyrics, as they are sung |
| ![The artist](screenshots/card-artist.png) | ![The card on glass](screenshots/card-glass.png) |
| The artist's songs (light) | On glass, over the wallpaper |
| ![The record and its settings](screenshots/record-drawer.png) | |
| The settings, under the player | |

The pictures are of the desktop build with its made-up player and covers
drawn for them.

## Install

Download `NowPlaying.apk` from this repository's **Releases** and open it on
the device (Android 7 or later, 64-bit ARM). The first time, the app asks
for two things and then floats:

| Asked | Why |
|---|---|
| Notification access | Android gives the other apps' media sessions only to an app with it. Of your notifications, only the playing app's own media one is looked at (its picture, its buttons). |
| Display over other apps | The floating window. |

Later, only if you choose them:

| Asked | When | Why |
|---|---|---|
| Storage (Android 12 and before) | Clear or Clearer glass | The wallpaper, to blur it behind the player. |
| The network | Lyrics, the artist, a large cover -- once turned on; a cover an app gives as a web address | See below. |

## Using it

| To | Do |
|---|---|
| Move it | Drag it by its body or its cover |
| Make the card tall, or small again | Press the cover (tall: the cover or the arrow) |
| See the lyrics, the artist | The two buttons at the tall card's top |
| Go to a line of the lyrics | Press the line |
| Change the volume | The speaker: the slider is the volume for three seconds |
| See the time left | Press the time at the slider's right end |
| Open the app that plays | Its icon (the record's style: the artwork) |
| Settings | The gear: Style, Look, Size, Glass, Lyrics and artist, Motion, Sleep, Source |
| Close | The x |

## Privacy

Nothing leaves the device unless you turn **Lyrics, artist** on. Then, for
the track that plays, its **title and artist** -- nothing else -- are sent
to:

- [lrclib.net](https://lrclib.net) for the lyrics,
- Apple's iTunes Search for the artist's songs and a large cover.

There is no account, no analytics and no advertising. The app keeps its
settings on the device and nothing about what you play.

## Build

Needs Nim 2.4.4 or newer and [retroui](https://github.com/foxoman/retroui)
0.99.50 or newer.

```sh
nimble install retroui
sh build.sh apk        # build/NowPlaying.apk (retroapk: no Android SDK needed)
sh build.sh desktop    # a window, to see it: NOWPLAYING_DEMO=1 for a made-up player
sh build.sh test
```

On a Linux desktop the same program shows a running player's media (MPRIS).

## How it is made

| File | What |
|---|---|
| `nowplaying.nim` | The player, its two styles, its drawer, the window |
| `player.nim` | The record, the cover and their motion; a cover's pictures |
| `media.nim` | What plays: `retroui/mediasession`, the session to show, its buttons |
| `online.nim` | Lyrics (LRCLIB) and the artist (iTunes Search), asked off the frame |
| `tests/test_player.nim` | The parts with no screen |
| `config.nims` | The build: the system's fonts only, no inspector |

It is drawn by the GPU (Vulkan, else OpenGL), in the system's own fonts,
with the kit's controls: `glassMaterial` for the bodies,
`styled(buttonStyle, ...)` buttons, its `slider` and `segmented`, and
`retroui/floating` for the window over the other apps. It draws 30 times a
second while something moves, twice a second at rest, and not at all under a
dark screen. The APK is 2.3 MB.

## Credits

Developed by Sultan Al Isaiee [@foxoman](https://github.com/foxoman) --
[www.foxoman.net](https://www.foxoman.net).

Icons: Font Awesome, in the kit's icon font. Lyrics by LRCLIB's
contributors. The Droppy player for the Mac was the idea behind the card.

## License

MIT: see [LICENSE](LICENSE).
