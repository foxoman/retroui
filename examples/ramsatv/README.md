# Ramsa TV

**رمسة** — a chat, a get-together. Ramsa TV is a player for your own TV playlists on Android
phones, tablets and TV boxes: live channels, films and series from an M3U link or file, an Xtream
Codes account or a Stalker portal. It comes with no channels of its own.

Made with [Retro Nim UI](https://github.com/foxoman/retroui) in Nim. One native binary, about 5 MB.

Developed by Sultan Al Isaiee [@foxoman](https://www.foxoman.net).

![Home](../../docs/examples/ramsatv.png)

> **In Retro Nim UI's examples.** This folder is Ramsa TV 2.9.3 as it is released, without its Play
> Store folder, and the one example of the kit under the GPL (the kit and its other examples are
> MIT): see the licence below. From the kit's folder:
> `nim c -r -d:release -d:useMalloc --threads:on examples/ramsatv/ramsatv.nim`.

## What it does

- **Playlists:** M3U / M3U8 links and files, Xtream Codes accounts (live, films, series, guide,
  catch-up), Stalker / Ministra portals. Several playlists and profiles, with a PIN for groups.
- **Home:** a featured title, then rows of tall posters: Continue Watching (with the time left),
  Top 10 (numbered), Because You Watched, Just Added, Watch Again, Top Rated, and a few categories
  of films and series that change each day. Tap a poster for its card (picture, plot, Play, My
  List); hold it for its menu. Home is on the screen at once on opening, from what was kept
  last time, while the list itself is read.
- **The player, 2.0:** the picture fills the screen and the keys are drawn on it (kit 0.99 lays
  the video under the app's drawing): Skip Intro and, in an episode's last twenty seconds, Next
  Episode sit on the picture; a menu over it leaves it playing.
- **Trailers:** Home's banner and a title's card play the trailer, silent (your TMDB key).
- **Downloads, 2.0:** a queue -- two at a time, paused and gone on with, each from where it
  stopped, on Wi-Fi only if you say so, its progress in a notification.
- **On the launcher:** an adaptive icon, shortcuts (Continue Watching, Search, Downloads), and a
  banner on Android TV's home row; a remote's arrows move between the rows.
- **Profiles:** "Who's watching?" at opening, a face for each; a kids' profile sees the
  children's and family categories only and is left with the PIN.
- **Categories:** the largest as a row of tiles, each with a page of its own (its best in front,
  Top Rated, Just Added, then all of it).
- **Yours:** a thumb up or down on any title (down: it leaves Home; up: "Because You Liked"),
  "More Like This" on every film's page, "New episodes" on a series the provider added to.
- **Skip Intro:** say once where a series' opening ends (three dots while it plays); the key is
  then under the picture on every episode.
- **Downloads:** a film or an episode kept on the device (its card, page or menu, then
  Download), four megabytes at a time so nothing large is held in memory; Library, Downloads.
- **Trailer on the card:** a title's card plays its trailer, silent (Settings; needs your TMDB key).
- **Next episode ready:** while it is counted down to, the next episode is opened and held, so
  it starts at once. A download's progress is in the system's notifications.
- **Small window by itself:** leaving the app while it plays puts it in picture-in-picture
  (Android 12 and later).
- **Series:** episodes with their picture, length, what happens and how far each was watched;
  at an episode's end the next one is counted down to (Play now, or Cancel).
- **Player:** ExoPlayer (Media3) with FFmpeg's sound decoders (AC-3, E-AC-3, DTS, TrueHD, MP2),
  so films with those soundtracks are not silent. Back / forward 10 s, speed, lock, episodes list, Audio &
  Subtitles page with the choice remembered and the subtitles' size, plate and colour, picture shape, a second channel beside the first,
  small window (picture in picture), send to a TV (DLNA), sleep timer, recording (HLS).
- **Touch:** double-tap a side to skip 10 s, slide up or down for brightness (left) and volume
  (right), pinch to fill the screen.
- **Search:** every page and the player; names one letter off are found too ("avengrs").
- **Ratings:** the provider's own; IMDb and Rotten Tomatoes with your OMDb key.
- **Cast and crew:** round photos with the character played, the director and writers; tap a
  person for their other titles in your playlist (photos and the person page need a TMDB key).
- **Guide:** XMLTV and Xtream guides, now and next, a grid, catch-up where the provider has it.
- **Yours:** starred channels, blocks you name, deleted channels stay deleted after a refresh.
- **Arabic:** the interface in Arabic, right to left.
- **Light:** when the device runs out of memory while a film plays, the whole list is let go and
  read again after. A 120,000-title list takes about 60 MB (80 before 1.4: a title's words are kept in
  one piece of memory, not seven); pictures are held to 20 MB -- photos in two bytes a pixel since 2.0, so twice as many stay ready. A frame of the
  poster grid makes about 500 small allocations (14,000 before 1.3); `RAMSA_BENCH=300 ./ramsatv`
  on a desktop says a frame's cost.

## Build

Needs Nim 2.4.4+, a C compiler and retroui 0.99.17 (`nimble install retroui`).

```sh
# desktop (to try it)
nim c -r -d:release -d:useMalloc --threads:on ramsatv.nim

# tests
nim c -r --threads:on tests/test_parsers.nim

# the player is the kit's (packages/retro_exoplayer); glue/ brings FFmpeg's sound decoders alone

# Android APK (debug key, for your own devices)
retroapk ramsatv.nim --name:"Ramsa TV" --id:net.foxoman.ramsatv --version:2.9.3 --code:44 \
  --icon:icon.png --icon-fg:icon-fg.png --icon-bg:#E01E3C --banner:banner.png \
  --shortcut:"Continue Watching=continue" --shortcut:"Search=search" --shortcut:"Downloads=downloads" \
  --cleartext --pip --tv --widget --java:glue -o:RamsaTV-2.9.3.apk
```

retroui 0.99's own `retroapk` does all of this (the patch earlier releases carried is in the kit now).

FFmpeg's libraries are built ahead and kept in `glue/lib/`. To rebuild them (Android NDK r27,
FFmpeg 6.0 and Media3 1.11.1's `decoder_ffmpeg` sources): `glue/ffmpeg/build-ffmpeg.sh`.

The Google Play bundle is built with `-d:store`, which leaves out the free starter playlists.

## Layout

| Path | What |
|---|---|
| `ramsatv.nim` | the app: state, the window, the tab bar |
| `app/*.nim` | its parts (included): settings, playlist, pictures, watching, drawing, rows, pages, player, sheets |
| `tvdata.nim` | the readers: M3U, Xtream, portals, guides, recording, DLNA |
| `glue/` | the player's Java (ExoPlayer, FFmpeg's decoders), its dex, native libraries and their build script |
| `tests/` | parser tests |

## Privacy

No account, no analytics, no ads. See [PRIVACY.md](PRIVACY.md).

## Licence

Ramsa TV is free software: © Sultan Al Isaiee, under the **GNU General Public License, version 3**
(see [LICENSE](LICENSE)). It is GPL because it includes FFmpeg built with GPL parts.

Third parties: ExoPlayer (AndroidX Media3) and Guava, Apache License 2.0; FFmpeg, GPL v3 as built
here (`glue/ffmpeg/`).

The two `glue/lib/*/libffmpegJNI.so` are built by `glue/ffmpeg/build-ffmpeg.sh` from these sources,
which are where to get them: FFmpeg 6.0 (<https://ffmpeg.org/releases/ffmpeg-6.0.tar.xz>) and
AndroidX Media3's `libraries/decoder_ffmpeg/src/main/jni` (<https://github.com/androidx/media>;
`glue/ffmpeg/ffmpeg_jni.cc` is its file, under its Apache 2.0 notice). Film details and ratings come from The Movie Database and OMDb when you
give your own keys. This product uses the TMDB API but is not endorsed or certified by TMDB.
