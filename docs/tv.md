# Building a TV app

A TV is watched from across the room and worked with a remote: four arrows, a middle button,
Back and Home. Retro Nim UI's Android apps run on Android TV and the boxes that use its launcher;
this page is what such an app needs, most of which the kit does by itself (0.99.1).

## On the TV's home row

```sh
retroapk app.nim --tv --banner:banner.png --icon-fg:front.png --icon-bg:"#101820"
```

`--tv` puts the app on the TV's home row (the leanback launcher) as well as a phone's, and says
a touch screen is not needed -- else the Play Store hides it from TVs. `--banner` is its picture
there: 320 x 180 pixels, its name in it, legible from the couch; without it the icon stands in.

## The remote

`isTv()` (retroui/device) says the app runs on a TV. There the kit turns two things on by itself:

- `arrowFocus`: the arrows move the focus to the control nearest that way when the one with the
  focus does not use them -- down from a poster to the shelf under it, right along a shelf,
  up to the bar. The middle button is Enter: it presses what has the focus. A shelf scrolls to
  keep its focused poster in sight. An app for the keyboard alone can turn `arrowFocus` on too.
  (0.99.3) The arrows walk the frame tree: the nearest that way in the focused control's
  container first -- a shelf's row, a group, a panel --, then the container round it, so right
  goes along the shelf even where a poster on the shelf below is nearer; a poster a panel holds
  out of sight is reached, and the panel scrolls to it. A container of your own:
  `nodeBegin(nkRow, 0, r)` ... `nodeEnd()` round it.
- `tvSafe`: the window's controls are kept 48 points off its sides and 27 off its top and
  foot, where a TV set may cut the picture. A full-screen video still fills the screen.

Back is Esc: `pageView` goes back a page with it, a dialog closes. Give every control a focus
that shows -- the kit's own draw their ring; a control you draw yourself calls `focusFrame(r)`
when it has the focus.

## From across the room

Android gives a TV a density that makes the kit's sizes (`dp`) right for its distance: a 1080p
set lays out about 960 x 540 points. Keep text at 1.0 or larger (`label(s, 1.2)` for what must be
read at once), lines short, a few controls to a row, and nothing that needs a pointer: no hover,
no small buttons, no menus on a long press alone.

## The pieces a TV app is made of

- Shelves of posters: `posterShelf`, `posterRow`, `logoShelf` (retroui/shelves) -- only what shows
  is asked for, the pictures of the next ones fetched before they are slid to; the remote's
  focus glides along a shelf and the focused poster is a little larger (0.99.4). A poster by its
  web address: `ShelfItem.src` (fetched, decoded at its size, kept: `retroui/picture`).
- A banner of titles at the top of Home: `heroBanner` (0.99.4) -- one at a time, on to the next
  by itself, the remote's left and right along it; a title's card: `titleCard` in a
  `bottomSheet`; what is coming, and that it is taking long: `waitFor`.
- A film's page: `backdropHeader`, and `sharedRect` for the poster that moves to it.
- The player: `videoView(url, under = true)` with your own controls drawn on the picture;
  `setAutoPip(true, 16, 9)` while it plays (Android TV boxes with picture in picture). A
  channel's stream: `retro_exoplayer`'s `streamView` (0.99.4) -- HLS, DASH and MPEG-TS, the
  channel's own headers, a broken stream tried again, the sound's and the subtitles' tracks, the
  next channel opened ahead (`streamPreload`), FFmpeg's sound decoders for AC-3 and DTS.
- Pictures in half the memory: `decodeJpeg(data, scale = 2, format = bfRgb565)`; a TV box has
  less memory than a phone.
- Long lists from the network: `httpRequest(onChunk = ...)` with `lineChunks`, `m3uEntries` and
  `xmltvProgrammes` (retroui/lists) -- a playlist or a guide read as it comes.
- Films kept for later: `openDownloads` (retroui/downloads) -- a queue that goes on where it
  stopped, on Wi-Fi only when asked, its progress in a notification.
- A web page on the TV: `webView(url, under = true)` and `webFocus(key)` -- the remote's arrows
  and middle button then move in the page; Back gives them back to the app.

Ramsa TV, my IPTV player, is built this way.
