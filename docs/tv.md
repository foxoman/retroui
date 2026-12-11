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
  (retroui/lists). (0.99.16) `byName = false`: each group's channels in the provider's order;
  `pass = proc (ix: var ListIndex; names, groups, texts: seq[string]): T`: the app's own pass on the
  same worker, `let (ix, own) = j.take`.
- (0.99.16) Posters: a web picture whose file the cache kept comes on the next run (Android's cache
  folder is the app's own now -- /data/local/tmp before, which an app cannot write); a page's
  posters in a `memo` are drawn into their places as they come, the page's code not run again;
  `pictureError(src)` says why one failed. (0.99.17) The report counts them by why itself
  ("pictures that failed: 34 -- "HTTP 404": 30, "timed out": 4", `picturesFailedText`); a late
  frame's slowest container says its longest stretch of the app's own code and between which of
  its parts; Vulkan's pipelines are kept between starts on Android (the report says where, and
  what was read). Outside a `memo` a poster that comes runs the page's code to be drawn.
  (0.99.18) The report counts them by kind and server -- "timed out, ktv.im": 5, not a line a
  port (`failKind`); a late frame drawn from memos names the memos its stretch lies between;
  Vulkan's first pipelines are made on the cores at once; `inPictureInPicture` and `pipChanged`
  keep Android's answer until it says the small window came or went (a frame's ask was 0.7 to
  2.7 ms of the player's frames). Ramsa TV itself is an example now: `examples/ramsatv/`.
- A poster's face or title kept when it is cut to a wide place: `picture(src, fit = pfTop)`; a
  backdrop's smooth sky in four bytes a pixel: `fullColor = true`; the cache's size and emptying:
  `assetCacheBytes`, `trimAssetCache(0)`.
- What a channel plays at: `StreamEvent.bitrate`, `droppedFrames`, `soundFormat`; the subtitles'
  look: `streamView(cueStyle = CueStyle(size: 1.3, ink: color(255, 255, 0), plate: color(0, 0, 0, 170)))`;
  what it plays written to a file: `streamRecord(key, path)`, `streamRecordStop(key)` -- an MPEG-TS
  stream, or HLS of TS pieces (HLS whose sound and picture come apart is not kept whole).
  (0.99.16) With no player -- a timer's recording, one going on after the channel was left:
  `recordStream(url, path, seconds, headers)` (retroui/jobs) records from the stream's address,
  `stopDownload(path)` ends it.
- Beside a film narrower than its place, under the app's drawing, is the player's own black (its
  view's box, the kit's fill under a texture): what the app draws there after `streamView` is on
  it.
- A self test on the device, from the command line: `RETRO_SCRIPT="click:Channels;scroll:10;
  click:BBC Arabic;wait:10;report:/sdcard/Download/self.txt;quit"` -- the frame report written
  with the app's own notes (`frameReportNotes`: its player's events) at its top; the app's lines in
  This Device and Copy Info: `moreDeviceFacts`.

## Video on Vulkan (0.99.12, opt in)

While a video is drawn into the kit's texture (`drawVideoTexture`, `videoSurface`,
`streamView(texture = true)`) on Android, the renderer drew with OpenGL: the player's pictures
came as a `SurfaceTexture`, which only OpenGL ES samples. A player's own view, over or under the
app's drawing, keeps Vulkan. With `useVulkanVideo()` -- called before the app's window opens, or
`RETRO_VULKAN_VIDEO=1` -- the texture keeps Vulkan too:

1. The player's pictures go into an `ImageReader` of `HardwareBuffer`s (`USAGE_GPU_SAMPLED_IMAGE`,
   Android 10 and later), not a `SurfaceTexture`; the newest one's `AHardwareBuffer` is handed to
   the renderer, the last three kept open while a frame may read them.
2. `VK_ANDROID_external_memory_android_hardware_buffer` and `VK_EXT_queue_family_foreign`: the
   buffer's properties and its format -- an external one for the YUV a decoder gives --, a
   `VkImage` bound to its memory, imported once a buffer (an `ImageReader` cycles through a few).
3. A `VkSamplerYcbcrConversion` for that external format (the decoder's suggested model, range
   and siting), its sampler immutable in a descriptor set layout of its own: one more pipeline
   (`src/retroui/shaders/vulkan/video.*`), the picture drawn over all of the kit's texture --
   its crop, and a video file's turn (a phone's held upright), as the picture is shown.
4. The decoder's fence waited for before the buffer is handed over (Android 13 and later), the
   buffer taken from the decoder's side and given back around the draw (a foreign queue's
   ownership, `GENERAL` its layout there).
5. Where any step is missing -- Android before 10, the extensions, the YCbCr feature --, OpenGL as
   before, and the frame report's `video:` line says which (`report:` in a self test).

It has not run on a phone yet: a device that has says so in its report; then it is on by itself
where it holds.
