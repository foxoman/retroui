# Now Playing

What any app on your Android device is playing -- music or a video -- as a
player with a record that turns, and as a small window that floats over the
other apps. Made with [Retro Nim UI](https://github.com/foxoman/retroui).

- The title, the artist, the artwork, the place in the track, the volume:
  read from the system's media sessions, the same the notification's player
  shows. YouTube, YouTube Music, Spotify, VLC, a browser: any app that plays
  there shows here.
- Play, pause, next, previous, a seek on the slider, the volume: sent back
  to the app that plays. A tap on the artwork opens that app.
- **It floats:** with Android's two permissions given, the app is a small
  window over the other apps and nothing else -- opened from its icon it
  floats at once. Drag it anywhere; its controls work there, the rest of it
  is the handle. The gear opens a drawer under it: its look, its size, its
  glass. The x closes the app.
- **Glass:** the kit's glass material (a dark or light frosted body, a band
  of light, the artwork's colour as a glow, a hairline rim): Solid, Clear
  or Clearer -- blurred by the system where it blurs behind windows,
  else the wallpaper, blurred, behind the player (Android 12 and before,
  with the storage permission; the wallpaper only, not the apps over it).
- Every control is the kit's own (buttons, slider, segmented rows), styled
  with its `ControlStyle`; light and dark as the system, or your choice.

A video shows its artwork (its thumbnail): Android gives no app another
app's moving picture.

## The two permissions

| Asked | Why |
|---|---|
| Notification access | Android gives the other apps' media sessions only to an app with it. Of the notifications, only the playing app's own media one is looked at (its picture, its buttons). |
| Display over other apps | The floating window. |
| Seeing the other apps, the network | The playing app's icon and its buttons' icons are read from it; artwork given as a web address is fetched. |

## Build

```sh
nimble install retroui
sh build.sh apk        # build/NowPlaying.apk
sh build.sh desktop    # a window with a made-up player, to see it
sh build.sh test
```

## How it is made

`nowplaying.nim` draws the player and its drawer with retroui 0.99.17:
`glassMaterial` for the bodies, `styled(buttonStyle, ...)` buttons, the
kit's `slider` and `segmented`, and `retroui/floating` for the window over
the other apps (`setFloatingWindow`, `setFloatOnly`, `setFloatingSize`).
`player.nim` is the record and the artwork; `media.nim` reads the media
sessions with the kit's `retroui/mediasession` (no Java of the app's own). It draws 30 times a second while a record turns,
twice a second at rest, and not at all under a dark screen.

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
