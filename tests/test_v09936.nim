## 0.99.36: from GPUI's November -- an emoji, a flag, a letter's marks kept whole when a text is cut
## short and by the caret; a spinner and a shimmer drawn again by the time alone, the app's code not
## run; a long animation shown through one picture (one texture on the GPU, not
## one a frame); on the GPU, less overdraw, batches joined, and a shape not drawn before covered by
## its shader from its edges -- each the CPU's pixels.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, unicode, algorithm, math, os]
import retroui
import retroui/[media, gifanim, frameprof, typeset]
import retroui/uirelays/[screen, eglload]
from retroui/gfx import timedRedraws, redrawTimed, present, drawingTextures, gpuCut, gpuCoverCut, gpuBatchesJoined,
                        gpuJoinBatches, gpuPathCover, gpuPathsCovered, gpuPathsKept
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
# (the system's text measured as ten pixels a character: emoji are the system's to draw)
fontRelays.measureText = proc (f: Font; text: string): TextExtent =
  TextExtent(w: 10 * text.runeLen, h: 16)
startApp("v0.99.36", W, H)

# ---- a text cut short: never inside an emoji, a flag, a letter's marks -------------------------------

let family = "\u{1F468}\u200D\u{1F469}\u200D\u{1F467}"      # (a man, a woman, a girl: one picture)
let flag = "\u{1F1F4}\u{1F1F2}"                             # (Oman's: two halves)
let thumb = "\u{1F44D}\u{1F3FD}"                            # (a thumb, its skin's tone)
let marked = "e\u0301\u0302"                                # (a letter, two marks)
check clusterAfter(family & "x", 0) == family.len, "the caret steps over a family of joined emoji at once"
check clusterBefore("x" & family, 1 + family.len) == 1, "...and back over it"
check clusterAfter(flag & flag, 0) == flag.len and clusterBefore(flag & flag, 2 * flag.len) == flag.len,
      "a flag's two halves one step, two flags two"
check clusterAfter(thumb & "x", 0) == thumb.len, "an emoji and its skin tone one step"
check clusterAfter(marked & "x", 0) == marked.len, "a letter and its marks one step, as before"
check clusterAfter("a\u200Db", 0) == len("a\u200D"), "a joiner between letters: the letter after it a step of its own"
for s in [family & " family " & flag & thumb & marked, flag & flag & flag, thumb & thumb & "ok"]:
  var whole = @[""]
  var i = 0
  while i < s.len:
    i = clusterAfter(s, i)
    whole.add s[0 ..< i]
  var bad = ""
  for w in countup(5, 300, 5):
    let e = ellipsize(s, w)
    if e == s: continue
    let cut = e[0 ..< e.len - len("\u2026")]
    if cut notin whole: bad = cut
    let m = ellipsizeMiddle(s, w)
    if m != s:
      let k = m.find("\u2026")
      if m[0 ..< k] notin whole: bad = m
  check bad == "", "cut short at every width, at the end and in the middle: only between whole clusters (" &
        bad.escape & ")"

# ---- parts that move with the time drawn again alone (a spinner, a placeholder's shimmer) -------------

var appFrames = 0
view = proc () =
  inc appFrames
  fill(rect(0, 0, W, H), color(250, 250, 250))
  label "Loading"
  spinner(40)
  shimmer(rect(200, 100, 200, 40))
run(2)
let still = pixels
let r0 = timedRedraws
let f0 = appFrames
ticks += 450
let tAt = ticks
check redrawTimed(tAt) and timedRedraws == r0 + 1, "the spinner and the shimmer drawn again by the time alone"
discard present(W, H, false)
let redrawn = pixels
var changed, outside = 0
let spin = rect(0, 0, 80, 80)
for y in 0 ..< H:
  for x in 0 ..< W:
    if still[y * W + x] != redrawn[y * W + x]:
      inc changed
      if not spin.contains(point(x, y)) and not rect(200, 100, 200, 40).contains(point(x, y)): inc outside
check changed > 20 and outside == 0 and appFrames == f0, "...only they changed on the screen, the app's code " &
      "not run (" & $changed & " pixels, " & $outside & " elsewhere)"
ticks = tAt
run(1)
var same = 0
for i in 0 ..< W * H:
  if pixels[i] != redrawn[i]: inc same
check same == 0, "...as a whole frame at that moment draws them (" & $same & " pixels apart)"

# ---- a long animation: one picture shown, its frames copied into it ----------------------------------

proc framesOf(n, w, h: int): seq[GifFrame] =
  for i in 0 ..< n:
    let c = 0xFF000000'u32 or uint32(i * 5) shl 16 or 0x40'u32
    result.add (newBitmap(w, h, c), 50)
let longFrames = framesOf(48, 400, 300)                 # (5.8 million pixels in all)
let shortFrames = framesOf(4, 40, 30)
var which = 0
view = proc () =
  fill(rect(0, 0, W, H), color(255, 255, 255))
  if which == 0: animation(longFrames, key = "long") else: animation(shortFrames, key = "short")
proc shownFrame(): int =
  let p = px(30, 30)
  int((p shr 16) and 255) div 5
run(2)
var seen: seq[int]
for i in 0 ..< 12:
  ticks += 50
  run(1)
  seen.add shownFrame()
check seen.len == 12 and seen[^1] > seen[0] and seen == sorted(seen), "a long animation plays its frames in turn " &
      "through its one picture (" & $seen & ")"
which = 1
run(2)
var seenShort: seq[int]
for i in 0 ..< 8:
  ticks += 50
  run(1)
  if shownFrame() notin seenShort: seenShort.add shownFrame()
check seenShort.len == 4, "a short one as before, each frame its own picture (" & $seenShort & ")"

# ---- a font's first use is the kit's: out of the app's own code, named (Ramsa TV's 17 ms) -----------

block:
  startFrameReport()
  var first = true
  var faceMs = 0.0
  view = proc () =
    group "Shelf":
      discard button("Play")
      if first:
        let u0 = facesMadeUs
        text(10, 300, "first used here", color(0, 0, 0), TextStyle(bold: true, italic: true))
        faceMs = float(facesMadeUs - u0) / 1000
        sleep(30)                      # (the app's own, after it: the frame late, its parts named)
      discard button("Next")
    first = false
  run(3)
  let t = frameReportText()
  stopFrameReport()
  let at = t.find("its longest stretch of the app's own code ")
  let stretch = if at < 0: -1.0
                else: parseFloat(t[at + len("its longest stretch of the app's own code ") ..< t.find(',', at)])
  check faceMs > 0 and stretch >= 29 and stretch < 30 + faceMs / 2 + 3 and
        (faceMs < 1.5 or "text: the font FreeSans Bold Italic unpacked and read, first used" in t),
        "a font first used in a frame: its " & formatFloat(faceMs, ffDecimal, 1) & " ms the kit's, named " &
        "apart -- the app's own stretch " & formatFloat(stretch, ffDecimal, 1) & " ms"

# ---- what a frame's set-up does, named (Ramsa TV's "frame: set up 6.0") ------------------------------

block:
  var slowHook = 2
  proc slowPart() {.nimcall.} =
    if slowHook > 0:
      dec slowHook
      sleep(25)
  beginFrameHooks.add slowPart
  nameFrameHook(slowPart, "a test's slow part")
  startFrameReport()
  view = proc () = label "set up"
  run(3)
  let t = frameReportText()
  stopFrameReport()
  beginFrameHooks.delete(beginFrameHooks.find(slowPart))
  check "frame: set up: a test's slow part" in t, "a frame's set-up: a part of it that took long named in the report"

var egl: Egl
let gpuHere = directGpu or egl.openOffscreen(W, H)
if gpuHere and not directGpu:
  eglload.current = egl
  gpuRelays = GpuRelays(
    startGpu: proc (): bool = true,
    stopGpu: proc () = discard,
    swapGpu: proc (): bool = true,
    gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
    gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = 0,
    gpuReady: proc (): bool = true)
if not gpuHere: echo "  (the GPU's part skipped: no OpenGL here)"
else:
  setGpuMode(gmGpu)
  which = 0
  run(3)
  if drawnWithGpu():
    proc pictures(): int =
      for (what, n) in drawingTextures():
        if what.startsWith("pictures"): result = n
    let before = pictures()
    for i in 0 ..< 60:
      ticks += 50
      run(1)
    check pictures() - before <= 2, "the GPU: a long animation's 48 frames played, " & $(pictures() - before) &
          " textures more (one a frame before)"
    # (less overdraw: what later fills cover not drawn, a big rounded shape's middle a plain fill --
    # the CPU's pixels all the same)
    let photo = newBitmap(60, 40, 0xFF3080C0'u32)
    photo.opaque = true
    view = proc () =
      fill(rect(0, 0, W, H), color(250, 250, 250))
      fill(rect(10, 10, 300, 220), color(200, 200, 200))        # (partly under the next)
      text(30, 30, "hidden under the panel", color(0, 0, 0))
      fill(rect(20, 20, 200, 150), color(60, 90, 160))           # (over the text, over most of it)
      roundRect(rect(330, 20, 260, 200), 18, color(220, 120, 40))
      roundFrame(rect(330, 240, 260, 160), 22, 3, color(40, 40, 40))
      softRoundRect(rect(40, 260, 240, 160), 14, 12, color(0, 0, 0, 90), hollow = true)
      fill(rect(60, 280, 200, 120), color(255, 255, 255))
      masked(rect(400, 300, 160, 140), 20):
        fill(rect(400, 300, 160, 140), color(30, 160, 90))
        drawBitmap(rect(400, 300, 160, 60), photo)
      backdropBlur(rect(580, 420, 50, 50), 6)
    proc compare(what: string) =
      setGpuMode(gmGpu)
      invalidate()
      run(2)
      let g = gpuSnapshot()
      setGpuMode(gmCpu)
      invalidate()
      run(2)
      let c = pixels
      var off, worst = 0
      for i in 0 ..< min(g.len, c.len):
        var d = 0
        for sh in [0'u32, 8, 16]: d = max(d, abs(int((g[i] shr sh) and 255) - int((c[i] shr sh) and 255)))
        worst = max(worst, d)
        if d > 3: inc off
      check g.len == c.len and off <= 20, what & ": the CPU's pixels (" & $off & " off, worst " & $worst & ")"
    let cut0 = gpuCut
    compare("the GPU, what later fills cover cut")
    check gpuCut.hidden > cut0.hidden and gpuCut.cut > cut0.cut, "...a text under a panel not drawn, a fill " &
          "under another cut to what shows (" & $(gpuCut.hidden - cut0.hidden) & " hidden, " &
          $(gpuCut.cut - cut0.cut) & " cut)"
    check gpuCut.middles >= cut0.middles + 3, "...a big rounded shape, a frame and a shadow: their middles a " &
          "plain fill or nothing (" & $(gpuCut.middles - cut0.middles) & ")"
    gpuCoverCut = false
    compare("...and with all of it drawn, as before")
    gpuCoverCut = true
    # (batches: rows of two pictures in turn, text between -- each picture's rows one draw)
    let pa = newBitmap(300, 34, 0xFF2050A0'u32)
    let pb = newBitmap(300, 34, 0xFFA05020'u32)
    view = proc () =
      fill(rect(0, 0, W, H), color(250, 250, 250))
      for i in 0 ..< 8:
        drawBitmap(rect(10, 10 + i * 44, 300, 34), if i mod 2 == 0: pa else: pb)
        text(330, 18 + i * 44, "row " & $i, color(0, 0, 0))
    let j0 = gpuBatchesJoined
    compare("the GPU, batches joined")
    check gpuBatchesJoined - j0 >= 6, "...eight rows of two pictures in turn: the batches of each joined (" &
          $(gpuBatchesJoined - j0) & " joined)"
    gpuJoinBatches = false
    compare("...and each where it came, as before")
    gpuJoinBatches = true
    # (shapes not drawn before covered by the GPU: a turning star, a chart's area going by, shaded, a
    # ring of two outlines, one going past the window's side, fractions of pixels -- and a shape of
    # too many edges in a tile, its mask as before)
    var turn = 0.0
    view = proc () =
      fill(rect(0, 0, W, H), color(250, 250, 250))
      var star: seq[(float, float)]
      for i in 0 ..< 10:
        let a = turn + float(i) * PI / 5
        let r = if i mod 2 == 0: 150.3 else: 61.7
        star.add (180.25 + r * cos(a), 200.5 + r * sin(a))
      polygon(star, color(200, 40, 60))
      var area = @[(320.0, 410.0)]
      for i in 0 .. 60: area.add (320.0 + float(i) * 5.13, 250.0 + 60.0 * sin(turn + float(i) * 0.3))
      area.add (627.8, 410.0)
      polygonShaded(area, color(40, 120, 220), color(40, 160, 220, 60))
      var outer, inner: seq[(float, float)]
      for i in 0 ..< 48:
        let a = turn + float(i) * PI / 24
        outer.add (500.0 + 110.0 * cos(a), 120.0 + 90.0 * sin(a))
        inner.add (500.0 + 60.0 * cos(-a), 120.0 + 40.0 * sin(-a))
      fillContours([outer, inner], color(20, 140, 80, 200))
      polygon([(560.0 + turn, 300.0), (700.0, 330.0), (580.0, 380.0)], color(90, 60, 160))
      var zig: seq[(float, float)]
      for i in 0 .. 40: zig.add (30.0 + float(i) * 0.35, 430.0 + (if i mod 2 == 0: 0.0 else: 12.0) + turn)
      zig.add (44.0, 446.0)
      polygon(zig, color(0, 0, 0))
    proc comparePaths(what: string; covered: int) =
      setGpuMode(gmGpu)
      invalidate()
      run(2)
      turn += 0.37                     # (each shape new: covered by the GPU this frame)
      let n0 = gpuPathsCovered
      invalidate()
      run(1)
      let n = gpuPathsCovered - n0
      let g = gpuSnapshot()
      setGpuMode(gmCpu)
      invalidate()
      run(2)
      let c = pixels
      var off, worst = 0
      for i in 0 ..< min(g.len, c.len):
        var d = 0
        for sh in [0'u32, 8, 16]: d = max(d, abs(int((g[i] shr sh) and 255) - int((c[i] shr sh) and 255)))
        worst = max(worst, d)
        if d > 2: inc off
      check g.len == c.len and off <= 4 and n >= covered and (covered > 0 or n == 0),
            what & ": the CPU's pixels (" & $off & " off, worst " & $worst & "), " & $n & " shapes covered by the GPU"
    gpuPathCover = true
    comparePaths("the GPU, shapes not drawn before covered by its shader", 4)
    comparePaths("...again, each turned", 4)
    block:
      # (0.99.37: a shape that stays: drawn again from its tiles kept, no mask made)
      let k0 = gpuPathsKept
      setGpuMode(gmGpu)
      for i in 0 ..< 3:
        invalidate()
        run(1)
      let g = gpuSnapshot()
      setGpuMode(gmCpu)
      invalidate()
      run(2)
      let c = pixels
      var off = 0
      for i in 0 ..< min(g.len, c.len):
        var d = 0
        for sh in [0'u32, 8, 16]: d = max(d, abs(int((g[i] shr sh) and 255) - int((c[i] shr sh) and 255)))
        if d > 2: inc off
      check gpuPathsKept - k0 >= 4 and off <= 4, "shapes that stay drawn again from their tiles kept (" &
            $(gpuPathsKept - k0) & "), the CPU's pixels (" & $off & " off)"
    block:
      # (0.99.44: shapes moved whole pixels -- a sheet sliding in, a list the GPU scrolls -- drawn
      # from the tiles kept where they were: keyed from each one's first point, as GPUI Fast's path
      # cache; the CPU's pixels where they are now)
      var slide = 0
      view = proc () =
        fill(rect(0, 0, W, H), color(250, 250, 250))
        var star: seq[(float, float)]
        for i in 0 ..< 10:
          let a = float(i) * PI / 5
          let r = if i mod 2 == 0: 70.0 else: 28.0
          star.add (float(170 + slide) + round(r * cos(a) * 64) / 64,
                    float(150 + slide) + round(r * sin(a) * 64) / 64)
        polygon(star, color(200, 40, 60))
        polygon([(float(400 + slide) + 0.25, 100.5), (float(520 + slide), 140.75),
                 (float(420 + slide), 230.0)], color(90, 60, 160))
      setGpuMode(gmGpu)
      let k0 = gpuPathsKept
      for i in 0 ..< 6:
        slide = i
        run(1)
      let g = gpuSnapshot()
      setGpuMode(gmCpu)
      invalidate()
      run(2)
      let c = pixels
      var off = 0
      for i in 0 ..< min(g.len, c.len):
        var d = 0
        for sh in [0'u32, 8, 16]: d = max(d, abs(int((g[i] shr sh) and 255) - int((c[i] shr sh) and 255)))
        if d > 2: inc off
      check gpuPathsKept - k0 >= 6 and off <= 4, "shapes moved whole pixels drawn from their tiles kept (" &
            $(gpuPathsKept - k0) & "), the CPU's pixels where they are now (" & $off & " off)"
    gpuPathCover = false
    comparePaths("...and as masks made on the CPU, as before", 0)
    gpuPathCover = true
  setGpuMode(gmCpu)

echo "v09936: ", passed, " checks passed"
