## The app's last picture shown at its next start (0.99.37, an idea of Rune's: a phone's app
## switcher shows the picture an app left): as the app goes to the background or ends, its window
## is kept as a picture in its cache folder; at the next start, the moment the window can show
## anything, that picture is shown -- the app's first frame, which builds its page, reads its
## lists and starts its GPU, then takes its place. The app seems there at once, as it was left.
##
## Asked for (`showLastFrameAtStart`, before `app`), never by itself: an app whose screen is
## another at each start (a clock, a feed) would show what is not there for a moment, and a picture
## of the window is kept on the device -- an app showing what must not be (a password, a message)
## asks for it only where that is all right. Kept only for a window of the same size (a phone held
## the same way): another size, nothing shown. At most a million pixels: a bigger window's picture
## is kept smaller and drawn scaled up, a moment's picture.
##
## .. code-block:: nim
##   import retroui, retroui/lastframe
##   showLastFrameAtStart()
##   app "Inbox", 800, 600: ...
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, math, monotimes, times]
import core, gfx
from thumbcache import cacheFolder

const Magic = "RLF1"            ## (the file: this, the window's device size, the picture's, its pixels)

var
  wanted = false
  tried = false
  shownAtStartMs = -1.0

proc lastFramePath*(): string =
  ## Where the window's last picture is kept: last-frame.bin in the app's cache folder.
  cacheFolder(if appIdent.len > 0: appIdent else: getAppFilename().extractFilename.changeFileExt("")) /
    "last-frame.bin"

proc lastFrameShownMs*(): float = shownAtStartMs
  ## How long after the frame's start the kept picture was on the screen at this start, ms; -1:
  ## none was shown (not asked, none kept, the window another size).

proc keepLastFrame*() =
  ## The window as it is now kept for the next start (the kit does it as the app goes to the
  ## background, as its window lets its frame go a second after it was hidden, and as it ends,
  ## once `showLastFrameAtStart` asked for it).
  let b = framePicture()
  if b == nil or b.w <= 0 or b.h <= 0: return
  let f = max(1, int(ceil(sqrt(float(b.w * b.h) / 1_000_000))))
  let (w, h) = (b.w div f, b.h div f)
  if w <= 0 or h <= 0: return
  var data = newString(Magic.len + 16 + w * h * 4)
  for i, ch in Magic: data[i] = ch
  var head = [int32(b.w), int32(b.h), int32(w), int32(h)]
  copyMem(addr data[Magic.len], addr head[0], 16)
  let px = cast[ptr UncheckedArray[uint32]](addr data[Magic.len + 16])
  for y in 0 ..< h:
    for x in 0 ..< w: px[y * w + x] = b.px[(y * f) * b.w + x * f]
  try:
    createDir(lastFramePath().parentDir)
    writeFile(lastFramePath() & ".new", data)
    moveFile(lastFramePath() & ".new", lastFramePath())
  except CatchableError: discard

proc forgetLastFrame*() =
  ## The kept picture let go of: the next start shows none (the app signed out, its screen private
  ## now).
  try: removeFile(lastFramePath())
  except CatchableError: discard

proc showAtStart() {.nimcall.} =
  ## (the first frame, before the app's code: the kept picture on the screen at once)
  if tried or not wanted or framesShown() > 0: return
  tried = true
  var data: string
  try: data = readFile(lastFramePath())
  except CatchableError: return
  if data.len < Magic.len + 16 or data[0 ..< Magic.len] != Magic: return
  var head: array[4, int32]
  copyMem(addr head[0], addr data[Magic.len], 16)
  let (dw, dh, w, h) = (int(head[0]), int(head[1]), int(head[2]), int(head[3]))
  let (devW, devH) = windowDeviceSize()
  if dw != devW or dh != devH or w <= 0 or h <= 0 or data.len != Magic.len + 16 + w * h * 4: return
  let t0 = getMonoTime()
  let b = newBitmap(w, h)
  copyMem(addr b.px[0], addr data[Magic.len + 16], w * h * 4)
  b.opaque = true
  changed(b)
  beginDraw(ui.w, ui.h, ui.theme.window)
  drawBitmap(rect(0, 0, ui.w, ui.h), b)
  discard present(devW, devH, true)
  shownAtStartMs = float((getMonoTime() - t0).inMicroseconds) / 1000

proc showLastFrameAtStart*(on = true) =
  ## (0.99.37) The window's last picture kept as the app goes to the background or ends, and shown
  ## at its next start the moment the window can show anything -- the app's first frame then takes
  ## its place. Call it before `app`. Not for an app whose screen is private or another at each
  ## start (see the module's notes); `forgetLastFrame` lets the kept one go.
  wanted = on

beginFrameHooks.insert(showAtStart, 0)
nameFrameHook(showAtStart, "the last frame shown at the start")
pauseHooks.add proc () {.nimcall.} =
  if wanted: keepLastFrame()
endHooks.add proc () {.nimcall.} =
  if wanted: keepLastFrame()
dropFrameHooks.add proc () {.nimcall.} =
  # (0.99.37: a window hidden a second lets its frame go -- kept first, for an app closed hidden)
  if wanted: keepLastFrame()
