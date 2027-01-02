## Live video (retroui/livevideo, 0.99.63): what is in a packet, a stream cut into its pictures, and -- where this system
## decodes them -- two small streams of the test's own (four colors, a white bar that moves 8 pixels a picture, a key picture
## in every twenty): fed from a thread, joined in the middle, a packet lost, a sender too quick, another size in the middle.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/[os, strutils, sequtils, monotimes, times, typedthreads, atomics]
import retroui, retroui/livevideo
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let data = currentSourcePath().parentDir / "data" / "media"
let streams = [readFile(data / "live.h264"), readFile(data / "live.h265")]

proc packetsOf(codec: LiveCodec): seq[string] =
  for s in livePackets(codec, streams[ord(codec)]): result.add streams[ord(codec)][s]

proc near(a: Color; r, g, b: int): bool =
  abs(int(a.r) - r) < 14 and abs(int(a.g) - g) < 14 and abs(int(a.b) - b) < 14

proc pixel(b: Bitmap; x, y: int): Color =
  let p = b.px[y * b.w + x]
  color(uint8(p shr 16 and 255), uint8(p shr 8 and 255), uint8(p and 255))

proc pixelAt(x, y: int): Color =
  let p = px(x, y)
  color(uint8(p shr 16 and 255), uint8(p shr 8 and 255), uint8(p and 255))

proc barAt(b: Bitmap): int =
  ## (where the white bar begins in the picture, -1: none)
  result = -1
  for x in 0 ..< b.w:
    if near(b.pixel(x, b.h div 4), 240, 240, 240): return x

fakeDriver()
startApp("Far", W, H)

for codec in LiveCodec:
  let all = packetsOf(codec)
  check all.len == 60, $codec & ": a stream cut into its sixty pictures (" & $all.len & ")"
  check all.join("") == streams[ord(codec)], "... and nothing of it lost"
  check liveVideoSize(codec, all[0].toOpenArrayByte(0, all[0].high)) == (320, 192), "... its size read from its parameter sets"
  check liveVideoSize(codec, all[1].toOpenArrayByte(0, all[1].high)) == (0, 0), "... which the pictures between have not"

block nothing:
  let v = openLiveVideo()
  check not v.feed(""), "an empty packet is nothing"
  check v.feed("\0\0\1\x09\xF0"), "a packet with no picture is taken, and waits for none"
  check not v.feed("\0\0\1\x41\x9A\x00"), "a stream's middle waits for a key picture"
  if liveVideoReady(): check v.needsKey and v.stats.dropped == 1, "... and says so"
  else: check v.error.len > 0, "... and here nothing decodes, said too: " & v.error
  v.close()
  v.close()
  check not v.feed(packetsOf(lcH264)[0]) and v.picture == nil and not v.poll(), "closed: nothing more is taken"

proc waitFor(v: LiveVideo; seconds: float; done: proc (): bool): bool =
  let until = getMonoTime() + initDuration(milliseconds = int(seconds * 1000))
  while getMonoTime() < until:
    discard v.poll()
    if done(): return true
    sleep(2)

var ready = false
for codec in LiveCodec:
  if not liveVideoReady(codec):
    let v = openLiveVideo(codec)
    if not liveVideoReady(codec):
      check v.error.len > 0 and not v.feed(packetsOf(codec)[0]), $codec & ": not on this system, and it says why: " & v.error
      view = proc () = liveView(v)
      run()
      check true, "... in the view too"
      v.close()
      continue
  ready = true
  let all = packetsOf(codec)
  block whole:
    let v = openLiveVideo(codec)
    for i, p in all:
      if not v.feed(p, tag = 1000 + i): doAssert false, "packet " & $i & " was refused: " & v.error & " " & $v.stats
      discard waitFor(v, 5, proc (): bool = v.stats.decoded > i or v.error.len > 0)
    check waitFor(v, 10, proc (): bool = v.shownTag == 1059), $codec & ": every picture decoded as it is fed (" & v.decoder & ", " &
          v.stats.delayMs.formatFloat(ffDecimal, 1) & " ms each, " & $v.stats & ")"
    let b = v.picture
    check b.w == 320 and b.h == 192 and v.width == 320 and v.height == 192, "... at its size"
    check near(b.pixel(20, 20), 200, 40, 40) and near(b.pixel(300, 20), 40, 160, 60) and near(b.pixel(20, 170), 40, 60, 200) and
          near(b.pixel(300, 170), 220, 190, 40), "... its four colors (" & $[b.pixel(20, 20), b.pixel(300, 20), b.pixel(20, 170),
          b.pixel(300, 170)] & ")"
    check abs(b.barAt - 168) <= 1, "... the newest one: its bar at " & $b.barAt
    var at: Rect
    view = proc () = at = liveView(v)
    run()
    check at.w * 192 == at.h * 320 or abs(at.w / at.h - 320 / 192) < 0.02, "the view keeps its shape: " & $at
    check near(pixelAt(at.x + at.w div 16, at.y + at.h div 8), 200, 40, 40), "... and shows it"
    v.close()
  block joined:
    # (the parameter sets apart, a stream joined in its middle, a packet lost)
    let v = openLiveVideo(codec)
    var asked = 0
    let count = addr asked
    v.onNeedKey = proc () {.gcsafe.} = inc count[]
    for i in 5 .. 19: doAssert not v.feed(all[i])
    check asked == 1 and v.stats.dropped == 15, "joined in the middle: a key picture asked for, once in 300 ms"
    # (the sets in a packet of their own, the key picture without them)
    let head = all[0]
    var cut = -1
    for i in 0 ..< head.len - 4:
      if cut < 0 and head[i] == '\0' and head[i + 1] == '\0' and head[i + 2] == '\1':
        let k = if codec == lcH264: ord(head[i + 3]) and 31 else: ord(head[i + 3]) shr 1 and 63
        if (codec == lcH264 and k == 5) or (codec == lcH265 and k in 16 .. 21): cut = (if i > 0 and head[i - 1] == '\0': i - 1 else: i)
    check v.feed(head[0 ..< cut]) and v.needsKey, "the parameter sets in a packet of their own"
    check v.feed(head[cut .. ^1], tag = 7) and not v.needsKey, "... then the key picture without them"
    check waitFor(v, 10, proc (): bool = v.shownTag == 7), "... decoded"
    for i in 1 .. 3: doAssert v.feed(all[i], tag = 7 + i)
    check waitFor(v, 10, proc (): bool = v.shownTag == 10), "... and those after it"
    asked = 0
    v.waitForKey()
    check asked == 1 and not v.feed(all[5]) and v.needsKey, "a packet lost: nothing until a key picture"
    check v.feed(all[20], tag = 20) and waitFor(v, 10, proc (): bool = v.shownTag == 20), "... which starts it again"
    v.close()
  block quick:
    # (a sender far quicker than any decoder: what waits stays few, and the newest is what is shown)
    let v = openLiveVideo(codec)
    v.behind = 3
    var most, taken = 0
    for round in 0 ..< 4:
      for i, p in all:
        if v.feed(p, tag = round * 100 + i): inc taken
        most = max(most, v.stats.waiting)
    check most <= 24, "fed all at once: " & $most & " waited at most, " & $v.stats.dropped & " of 240 let go of"
    check waitFor(v, 20, proc (): bool = v.stats.decoded > 0 and v.stats.waiting == 0), "... and what was taken comes out"
    discard waitFor(v, 20, proc (): bool = (v.needsKey or v.shownTag == 359))
    v.waitForKey()
    # (two of them: H.265's own key picture sent twice running is one picture to a decoder)
    check v.feed(all[20], tag = 899) and v.feed(all[40], tag = 900) and waitFor(v, 10, proc (): bool = v.shownTag == 900) and abs(v.picture.barAt - 320 mod 304) <= 1,
          "... then quiet again: the newest picture (bar at " & $v.picture.barAt & ")"
    v.close()
  block threaded:
    var v {.global.}: LiveVideo
    v = openLiveVideo(codec)
    var done {.global.}: Atomic[bool]
    done.store(false)
    var t {.global.}: Thread[int]
    createThread(t, proc (which: int) {.thread.} =
      {.cast(gcsafe).}:
        let codec = LiveCodec(which)
        for i, p in packetsOf(codec):
          discard v.feed(p, tag = i + 1)
          sleep(8)
        done.store(true), ord(codec))
    check waitFor(v, 20, proc (): bool = done.load), "fed from a thread while the window draws"
    joinThread(t)
    check v.stats.dropped > 0 or waitFor(v, 10, proc (): bool = v.shownTag == 60), "... to its last picture (" & $v.stats & ")"
    v.close()
  block rubbish:
    # (packets damaged on the way: pictures or none, and a key picture sets it right)
    let v = openLiveVideo(codec)
    for i, p in all[0 .. 30]:
      var q = p
      if i mod 3 == 1:
        for k in countup(8, q.high, 7): q[k] = char(ord(q[k]) xor 0x55)
      if i mod 7 == 4: q.setLen(max(1, q.len div 2))
      discard v.feed(q, tag = i + 1)
      sleep(5)
    discard waitFor(v, 0.3, proc (): bool = false)
    v.waitForKey()
    check v.feed(all[40], tag = 77) and waitFor(v, 10, proc (): bool = (if v.needsKey: discard v.feed(all[40], tag = 77); v.shownTag == 77)),
          "damaged packets: a key picture sets it right (" & v.decoder & ", " & $v.stats & ")"
    check near(v.picture.pixel(120, 20), 200, 40, 40), "... whole"
    v.close()

echo passed, " checks passed", (if ready: "" else: " (no decoder on this system: the packets alone)")
