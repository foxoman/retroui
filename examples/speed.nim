## Retro Speed: how fast the kit is on this device, in an app like the ones people use -- a feed of
## 5,000 posts with photos (and a video, given one: `speed clip.mp4`) and a gallery of 10,000
## photos, each photo decoded at the size it is drawn, in the background, kept. Over them: how
## long the app took to show its first frame, the frames a second, a frame's milliseconds, the
## memory it holds. "Scroll by itself" scrolls without a hand, for numbers to compare.
##
## The photos are made by the app the first time it runs (24 of a phone camera's size, as JPEG
## files in the system's folder for caches): nothing to download.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, monotimes, times, math]
import retroui
import retroui/[feed, picture, thumbcache, jpeg, memwatch, docfs]

let started = getMonoTime()      # (as the program begins: its first frame is timed from here)

const
  Names = ["Amal", "Badr", "Huda", "Khalid", "Maryam", "Nasser", "Salma", "Yusuf"]
  Texts = ["A short note on the day.",
    "The sea was calm this morning and the boats went out early; by noon the market was full " &
      "of fish and the smell of coffee from the shops along the corniche.",
    "Three photos from the trip.",
    "Work went late again, but the new build is out and the numbers look good: faster on every " &
      "phone we tried, and lighter on the battery too."]
  Photos = 24

let folder = cacheFolder("retro-speed")
var made = false
proc photoPath(i: int): string = folder / "photo-" & $(i mod Photos) & ".jpg"

proc makePhotos() =
  ## (the photos, once: gradients and a pattern, each its own colors, 2000 x 1500. No room for them: the pages keep
  ## their empty places)
  for k in 0 ..< Photos:
    if fileExists(photoPath(k)): continue
    made = true
    let w = 2000
    let h = 1500
    let b = newBitmap(w, h)
    for y in 0 ..< h:
      for x in 0 ..< w:
        let r = uint32((x * 255 div w + k * 37) and 255)
        let g = uint32((y * 255 div h + k * 71) and 255)
        let c = uint32(128 + 100 * sin(float(x + k * 50) / 90) * cos(float(y) / 70))
        b.px[y * w + x] = 0xFF000000'u32 or (r shl 16) or (g shl 8) or c
    b.opaque = true
    try:
      createDir(folder)
      writeWhole(photoPath(k), encodeJpeg(b, 85))
    except IOError, OSError: return

when isMainModule: makePhotos()

let video = block:                 # (`speed clip.mp4`: none on a phone, where there is no command line)
  let a = appArguments()
  if a.len > 0: a[0] else: ""
var
  tab* = 0
  news: Feed
  grid: Feed
  selfScroll* = false
  firstFrameMs = -1
  frameTimes: seq[MonoTime]
  lastFrame = getMonoTime()
  frameMs = 0.0

proc post(i, w: int) =
  ## (one post: who, when, what they wrote; a photo every third, the video every tenth)
  withId(i):
    row:
      avatar(Names[i mod Names.len], size = dp(36))
      label keptText(i mod (Names.len * 59), Names[i mod Names.len] & " · " & $(i mod 59 + 1) & "m"), bold = true
    paragraph(Texts[(i * 7) mod Texts.len], w = w)
    if i mod 3 == 0:
      discard picture(keptText(i mod Photos, photoPath(i)), h = w * 9 div 16)
    elif video.len > 0 and i mod 10 == 5:
      listVideo(video, key = keptText(i, $i))
    space()

proc numbers() =
  ## (the bar of numbers: start, frames a second, a frame's time, memory)
  let now = getMonoTime()
  frameMs = (now - lastFrame).inMicroseconds.float / 1000
  lastFrame = now
  frameTimes.add now
  while frameTimes.len > 0 and (now - frameTimes[0]).inMilliseconds > 1000: frameTimes.delete(0)
  if firstFrameMs < 0: firstFrameMs = int((now - started).inMilliseconds)
  # (each number written into its own kept text: one that changes every frame makes nothing)
  var startText {.global.}, fpsText {.global.}, msText {.global.}, mbText {.global.}: string
  startText.setLen(0)
  startText.add "Start "
  startText.addInt firstFrameMs
  startText.add(if made: " ms (photos made)" else: " ms")
  fpsText.setLen(0)
  fpsText.addInt frameTimes.len
  fpsText.add " fps"
  let tenths = int(round(frameMs * 10))
  msText.setLen(0)
  msText.addInt tenths div 10
  msText.add '.'
  msText.addInt tenths mod 10
  msText.add " ms a frame"
  mbText.setLen(0)
  mbText.addInt programMemory() div (1024 * 1024)
  mbText.add " MB"
  row:
    label startText
    label fpsText
    label msText
    label mbText
    checkbox "Scroll by itself", selfScroll

proc speedView*() =
  ## (the app's window, each frame: tests/test_speedapp.nim checks it at a phone's size and
  ## others)
  numbers()
  discard segmented(["Feed", "Gallery"], tab)
  if tab == 0:
    if selfScroll: scrollBy(news, 6)
    for i in feed(5000, news):
      post(i, available())
  else:
    # (10,000 photos, four in a row: each a cell of the feed's rows, decoded at the cell's size)
    let cols = 4
    let side = max(40, (available() - (cols - 1) * ui.m.gap) div cols)
    if selfScroll: scrollBy(grid, 10)
    for r in feed(10_000 div cols, grid, key = "grid", rowH = side + ui.m.gap):
      let inner = max(40, (available() - (cols - 1) * ui.m.gap) div cols)   # (the feed's width)
      row:
        for c in 0 ..< cols:
          discard picture(keptText((r * cols + c) mod Photos, photoPath(r * cols + c)), w = inner, h = inner)
  if selfScroll: wakeIn(1)

when isMainModule:
  app "Retro Speed", 480, 820:
    speedView()
