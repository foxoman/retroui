## retroui/picture (0.97): pictures in a long feed loaded only near the screen, decoded at the
## size drawn, kept (none decoded again when scrolled back), the ones scrolled away before their
## turn dropped from the queue, the budget kept (the least recently drawn let go), a dark scheme's
## own picture; JPEGs decoded at a half and a quarter; a photo cut to cover a cell.

import std/[os, monotimes, times, math, strutils]
import retroui
import retroui/[feed, picture, background, jpeg, imaging]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let dir = getTempDir() / "retro-picture-test"
removeDir(dir)
createDir(dir)

proc photo(seed: int; w = 1600; h = 1200): Bitmap =
  result = newBitmap(w, h)
  for y in 0 ..< h:
    for x in 0 ..< w:
      let r = uint32((x * 255 div w + seed * 40) and 255)
      let g = uint32((y * 255 div h + seed * 70) and 255)
      let b = uint32(((x div 50 + y div 50) mod 2) * 200 + 20)
      result.px[y * w + x] = 0xFF000000'u32 or (r shl 16) or (g shl 8) or b
  result.changed()

# ---- JPEG at a half, a quarter, an eighth ---------------------------------------------------------

let big = photo(1)
let data = encodeJpeg(big, 90)
let full = decodeJpeg(data)
for s in [2, 4, 8]:
  let d = decodeJpeg(data, s)
  let want = thumbnail(full, 1600 div s, 1200 div s)
  var err = 0.0
  for i in 0 ..< d.px.len:
    for sh in [0, 8, 16]:
      err += abs(float(int((d.px[i] shr sh) and 255) - int((want.px[i] shr sh) and 255)))
  err /= float(d.px.len * 3)
  check d.w == 1600 div s and d.h == 1200 div s and err < 6.0,
        "JPEG decoded at 1/" & $s & ": " & $d.w & " x " & $d.h & ", as the whole one made smaller " &
        "(" & formatFloat(err, ffDecimal, 2) & " off on average)"
writeFile(dir / "big.jpg", data)
let c = coverPicture(dir / "big.jpg", 300, 300)
check c != nil and c.w == 300 and c.h == 300, "a 4:3 photo cut to cover a square cell: 300 x 300"
# (0.99.9: a tall one cut round its upper third, not its middle -- green grows down the photo)
writeFile(dir / "tall.jpg", encodeJpeg(photo(0, 600, 1800), 90))
let mid = coverPicture(dir / "tall.jpg", 300, 300)
let top = coverPicture(dir / "tall.jpg", 300, 300, upper = true)
check top != nil and top.w == 300 and ((top.px[150 * 300 + 150] shr 8) and 255) + 30 <
      ((mid.px[150 * 300 + 150] shr 8) and 255), "a tall photo cut round its upper third: higher than its middle"

# ---- in a feed --------------------------------------------------------------------------------------

for i in 0 ..< 40:
  writeFile(dir / "p" & $i & ".jpg", encodeJpeg(photo(i, 800, 600), 80))
writeFile(dir / "night.jpg", encodeJpeg(photo(99, 800, 600), 80))

fakeDriver()
startApp("Pictures", W, H)
var news: Feed
var n = 40
var rects: seq[Rect]
var darkWanted = false
view = proc () =
  rects.setLen(n)
  for i in feed(n, news):
    label "Post " & $i
    rects[i] = picture(dir / "p" & $i & ".jpg", h = 150, dark = if darkWanted: dir / "night.jpg" else: "")

const Wait = when defined(retroSanitized): 90_000 else: 20_000
  ## (0.99.34: how long the workers are waited for -- under the sanitizers, on a runner busy with
  ## three other tests, 20 s was not always enough)

proc settle() =
  ## (frames, real time passing, until the workers have nothing left)
  let t0 = getMonoTime()
  run(2)
  while (busy() or tasksAsked() == 0) and (getMonoTime() - t0).inMilliseconds < Wait:
    sleep(20)
    run()
  run(2)

settle()
let first = picturesDecoded()
check first > 0 and first < 20, "40 posts: only the pictures near the screen decoded (" & $first & ")"
let bytes = keptPictureBytes()
let r0 = rects[0]
check bytes > 0 and bytes <= int64(first) * int64(r0.w * r0.h * 4) * 11 div 10,
      "...each at the size it is drawn (" & $(bytes div first) & " bytes, " & $r0.w & " x " & $r0.h & ")"
scrollTo(news, 39)
settle()
scrollTo(news, 0)
settle()
let back = picturesDecoded()
scrollTo(news, 39)
settle()
check picturesDecoded() == back, "scrolled down and back again: none decoded anew (kept)"

# (scrolled through fast: the ones passed by before their turn never decoded)
let asked0 = tasksAsked()
let made0 = picturesDecoded()
dropPictures()
for k in countdown(39, 0, 4):
  scrollTo(news, k)
  run(2)
settle()
check picturesDecoded() - made0 < tasksAsked() - asked0, "scrolled through quickly: some asked for were " &
      "dropped from the queue (" & $(picturesDecoded() - made0) & " decoded of " & $(tasksAsked() - asked0) & " asked)"

# (a small budget: the least recently drawn let go)
pictureBudget = int64(r0.w * r0.h * 4) * 3
dropPictures()
scrollTo(news, 0)
settle()
check keptPictureBytes() <= pictureBudget, "kept under its budget (" & $keptPictureBytes() & " of " & $pictureBudget & ")"
pictureBudget = 64 * 1024 * 1024

# (a dark scheme: its own picture)
let beforeDark = picturesDecoded()
ui.theme = Dark
darkWanted = true
settle()
check picturesDecoded() > beforeDark, "a dark scheme: the dark picture decoded and shown"

# (0.99.7: photos packed on the workers; two taken in a frame at most)
ui.theme = Classic
darkWanted = false
settle()
dropPictures()
let b0 = pictureBitmap(dir / "p1.jpg", r0.w, 150)
check b0 == nil, "let go: asked again"
var most = 0
var frames = 0
let t0 = getMonoTime()
while (getMonoTime() - t0).inMilliseconds < Wait:
  let before = keptPictureBytes()
  discard beginFrame()
  view()
  endFrame()
  inc frames
  let got = keptPictureBytes() - before
  if got > 0: most = max(most, int((got + int64(r0.w * 150)) div int64(r0.w * 150 * 2)))   # (565: 2 bytes)
  if not busy() and keptPictureBytes() > 0 and frames > 3 and got == 0: break
  sleep(when defined(retroSanitized): 1000 else: 200)   # (time for several to be decoded between two frames)
let p0 = pictureBitmap(dir / "p0.jpg", r0.w, 150)
check p0 != nil and p0.format == bfRgb565 and p0.px.len == 0, "a photo kept packed, as the worker packed it"
block:
  # (0.99.9: one asked for in full color kept in four bytes a pixel)
  var full: Bitmap
  let t1 = getMonoTime()
  while full == nil and (getMonoTime() - t1).inMilliseconds < Wait:
    full = pictureBitmap(dir / "p0.jpg", r0.w, 150, fullColor = true)
    discard beginFrame()
    view()
    endFrame()
    sleep(50)
  check full != nil and full.format == bfArgb32, "one asked for in full color: four bytes a pixel"
check most == picturesPerFrame, "several decoded between two frames: " & $picturesPerFrame &
      " taken in a frame, the rest in the next (" & $most & ")"

# ---- videos in a feed: only the most seen plays --------------------------------------------------

ui.theme = Classic
var clips: Feed
var videoAt: seq[Rect]
view = proc () =
  videoAt.setLen(12)
  for i in feed(12, clips, key = "clips"):
    label "Clip " & $i
    let before = layoutY()
    listVideo(dir / "clip" & $i & ".mp4", h = 200)
    videoAt[i] = rect(0, before, W, 200)
run(4)
check listVideoPlaying() == dir / "clip0.mp4", "the video most in view plays (" & listVideoPlaying() & ")"
scrollTo(clips, 3)
run(8)
check listVideoPlaying() == dir / "clip3.mp4", "scrolled on: the one now most in view plays instead (" &
                                               listVideoPlaying() & ")"

removeDir(dir)
echo "picture: ", passed, " checks passed"
