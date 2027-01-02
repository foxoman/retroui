## Live video in an APK (retroui/livevideo, 0.99.63): the tests' two small streams fed from a thread to MediaCodec -- as
## pixels, then into the GPU's texture, where the window is drawn with the GPU --, the app put away and back (the
## script does it). Its lines -- PASS, FAIL, INFO -- go to the log and to results.txt in its data folder.
##
##   retroapk tests/android/livecheck.nim --debuggable -o:build/livecheck.apk
##   sh tests/android/livecheck.sh build/livecheck.apk live/live
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/[os, strutils, atomics, typedthreads, monotimes, times]
import retroui, retroui/[livevideo, videotexture]

let outDir = dataDir("livecheck")
createDir(outDir)
var lines: seq[string]
proc say(ok: bool; what: string) =
  lines.add (if ok: "PASS " else: "FAIL ") & what
  echo "livecheck: ", lines[^1]
proc info(what: string) =
  lines.add "INFO " & what
  echo "livecheck: ", lines[^1]
proc finish() =
  writeFile(outDir / "results.txt", lines.join("\n") & "\n")
  echo "livecheck: done"

var streams {.global.}: array[LiveCodec, seq[string]]
for codec in LiveCodec:
  const both = [staticRead("../data/media/live.h264"), staticRead("../data/media/live.h265")]
  let d = both[ord(codec)]
  for s in livePackets(codec, d): streams[codec].add d[s]

var
  v {.global.}: LiveVideo
  feeding: Thread[int]
  ended {.global.}: Atomic[bool]
  step = 0
  since = getMonoTime()
  codec = lcH264
  kept, next = 0

proc feeder(which: int) {.thread.} =
  {.cast(gcsafe).}:
    for i, p in streams[LiveCodec(which)]:
      discard v.feed(p, tag = i + 1)
      sleep(33)
    ended.store(true)

proc begin() =
  ended.store(false)
  v = openLiveVideo(codec)
  v.behind = 60                       # (an emulator's decoder is slow: what is tried here is that each picture comes)
  createThread(feeding, feeder, ord(codec))
  since = getMonoTime()

proc near(p: uint32; r, g, b: int): bool =
  abs(int(p shr 16 and 255) - r) < 26 and abs(int(p shr 8 and 255) - g) < 26 and abs(int(p and 255) - b) < 26

proc colors(b: Bitmap; how: string) =
  if b == nil:
    say false, how & ": no picture to read"
    return
  template at(x, y: int): uint32 = b.px[y * b.h div 192 * b.w + x * b.w div 320]
  say near(at(20, 20), 200, 40, 40) and near(at(300, 20), 40, 160, 60) and near(at(20, 170), 40, 60, 200) and
      near(at(300, 170), 220, 190, 40), how & ": its four colors (" & $b.w & " x " & $b.h & ": " &
      toHex(at(20, 20)) & " " & toHex(at(300, 20)) & " " & toHex(at(20, 170)) & " " & toHex(at(300, 170)) & ")"
  say near(at(176, 20), 240, 240, 240), how & ": its bar where the last picture has it"

proc late(): float = (getMonoTime() - since).inMilliseconds.float / 1000

app "livecheck", 640, 480:
  label "Live video, step " & $step & ", " & (if drawnWithGpu(): "the GPU" else: "the processor")
  case step
  of 0:
    info "drawn by " & (if drawnWithGpu(): gpuDescription() else: "the processor")
    if not liveVideoReady(codec):
      info $codec & ": not on this device"
      step = 90
    else:
      begin()
      step = 1
  of 1:
    # (as pixels: taken by the app, never drawn)
    discard v.poll()
    if (ended.load and v.shownTag == 60) or late() > 20:
      joinThread(feeding)
      say v.shownTag == 60, $codec & " as pixels: " & v.decoder & " " & $v.stats & " shown " & $v.shownTag & " " & v.error
      colors v.picture, $codec & " as pixels"
      v.close()
      step = 2
  of 2:
    begin()
    step = 3
  of 3:
    let r = liveView(v)
    if (ended.load and v.shownTag == 60 and late() > 3) or late() > 20:
      joinThread(feeding)
      say v.shownTag == 60, $codec & " in the window: " & v.decoder & " " & $v.stats & " shown " & $v.shownTag & " " & v.error
      info "drawn by " & (if drawnWithGpu(): gpuDescription() else: "the processor") & ", " & $r
      say v.width == 320 and v.height == 192 and abs(r.w / r.h - 320 / 192) < 0.03, "its size and its place: " & $r
      kept = 0
      step = 4
      since = getMonoTime()
  of 4:
    # (a moment for the frame that holds the last picture)
    discard liveView(v)
    inc kept
    if kept > 20:
      colors v.picture, $codec & " in the window"
      writeFile(outDir / "phase.txt", "away")
      step = 5
      since = getMonoTime()
  of 5:
    # (put away and back by the script: the stream goes on from a key picture)
    discard liveView(v)
    if fileExists(outDir / "ack-away") or late() > 60:
      if late() > 60: info "nobody put the app away"
      else: removeFile(outDir / "ack-away")
      removeFile(outDir / "phase.txt")
      next = 20
      step = 6
      since = getMonoTime()
  of 6:
    discard liveView(v)
    if next < 60:
      discard v.feed(streams[codec][next], tag = 1000 + next)
      inc next
      if next == 60 and v.needsKey: next = 40
    if v.shownTag == 1059 and late() > 1 or late() > 20:
      say v.shownTag == 1059, "after it was away: " & $v.stats & " shown " & $v.shownTag & " " & v.error
      colors v.picture, "after it was away"
      v.close()
      step = 90
  of 90:
    if codec == high(LiveCodec):
      finish()
      step = 100
    else:
      inc codec
      step = (if liveVideoReady(codec): 1 else: 91)
      if step == 1: begin()
  of 91:
    info $codec & ": not on this device"
    finish()
    step = 100
  else: discard
  if step < 100: wakeIn(16)
