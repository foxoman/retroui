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

## A long list, a self test, a recording (0.99.9)

- 86 000 channels put in order -- by group, then by name -- and their words made for a search on a
  worker, the window drawing meanwhile: `indexListAsync(names, groups, texts)`, then `ix =
  job.take` (moved, not copied) and `findIn(ix, "bbc ar")` as the search box changes
  (retroui/lists).
- A poster's face or title kept when it is cut to a wide place: `picture(src, fit = pfTop)`; a
  backdrop's smooth sky in four bytes a pixel: `fullColor = true`; the cache's size and emptying:
  `assetCacheBytes`, `trimAssetCache(0)`.
- What a channel plays at: `StreamEvent.bitrate`, `droppedFrames`, `soundFormat`; the subtitles'
  look: `streamView(cueStyle = CueStyle(size: 1.3, ink: color(255, 255, 0), plate: color(0, 0, 0, 170)))`;
  what it plays written to a file: `streamRecord(key, path)`, `streamRecordStop(key)` -- an MPEG-TS
  stream, or HLS of TS pieces (HLS whose sound and picture come apart is not kept whole).
- Beside a film narrower than its place, under the app's drawing, is the player's own black (its
  view's box, the kit's fill under a texture): what the app draws there after `streamView` is on
  it.
- A self test on the device, from the command line: `RETRO_SCRIPT="click:Channels;scroll:10;
  click:BBC Arabic;wait:10;report:/sdcard/Download/self.txt;quit"` -- the frame report written
  with the app's own notes (`frameReportNotes`: its player's events) at its top; the app's lines in
  This Device and Copy Info: `moreDeviceFacts`.

## Video on Vulkan: the plan (not in 0.99.9)

While a video is drawn into the kit's texture (`videoSurface`, `streamView(texture = true)`) on
Android, the renderer draws with OpenGL: the player's pictures come as a `SurfaceTexture`, which
only OpenGL ES samples. A player's own view, over or under the app's drawing, keeps Vulkan. To keep
Vulkan with the texture too -- opt-in, behind a switch of its own, until it has run on the devices
it is for (a Maleoon 920 first):

1. The player's pictures into an `ImageReader` of `HardwareBuffer`s (`USAGE_GPU_SAMPLED_IMAGE`),
   not a `SurfaceTexture`; each new one's `AHardwareBuffer` handed to the renderer.
2. `VK_ANDROID_external_memory_android_hardware_buffer`: the buffer's properties and its format --
   an external one for the YUV a decoder gives --, a `VkImage` bound to its memory, imported once a
   buffer (an `ImageReader` cycles through a few).
3. A `VkSamplerYcbcrConversion` for that external format, its sampler immutable in a descriptor set
   layout of its own: one more pipeline, the picture's quad drawn by it.
4. The buffer's fence waited on before it is sampled, the image given back to the reader once the
   frame that drew it is done.
5. Where any step is missing -- the extension, the format's features --, OpenGL as now, and the
   frame report says which.

A device that has run it says so in its report; then it is on by itself where it holds.
