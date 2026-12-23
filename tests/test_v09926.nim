## 0.99.26: speed, memory and lag made better and steady. Vulkan's device made on a thread of its
## own as the app starts; where a finger will be (`retroui/predict`), the lead of what it drags from
## the system's times of it, its own place left as it was; an
## input's time to the glass from when the system says each frame was there; memory's parts
## sampled and which one grows; Vulkan's images in shared blocks of memory; the switches.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, monotimes, strutils, times]
import retroui
import retroui/[gpubackend, vulkan, switches, predict, memwatch, frameprof, feed]
import retroui/uirelays/[screen, input]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

# ---- Vulkan's device made early, on a thread of its own (before anything else asks for it) ------------

putEnv("RETRO_VULKAN_BLOCK_MB", "4")      # (the blocks on for this test's device: off by default)

block:
  let t0 = getMonoTime()
  vulkanStartEarly()
  let started = (getMonoTime() - t0).inMilliseconds
  check started < 50, "vulkanStartEarly returns at once (" & $started & " ms): the device is made meanwhile"
  let ready = vulkanReady()                 # (waits for the early thread)
  vulkanEarlyEnd()
  if ready:
    check vulkanEarlyMs() > 0, "the early thread made the device (" & $vulkanEarlyMs() & " ms)"
  else:
    echo "  (no Vulkan here: ", vulkanError(), ")"
  check getEnv("VK_LOADER_DRIVERS_SELECT") == "", "the loader's drivers not left in the environment"

# ---- the guard while the early thread works: written, then taken off once it ended -------------------

block:
  let gp = getTempDir() / "v09926-gpu-starting"
  removeFile(gp)
  gpuGuardPath = gp
  let kept = gpuEarly[gaVulkan]
  var fakeDone {.global.} = false
  gpuEarly[gaVulkan] = (proc () {.nimcall.} = discard, proc () {.nimcall.} = discard,
                        proc (): bool {.nimcall.} = fakeDone)
  let modeWas = gpuMode()
  # (0.99.38: a job that draws on the CPU -- RETRO_GPU=cpu, the web job's 32-bit run -- starts no
  # GPU early: this check asks for it whatever the job says)
  let gpuEnvWas = getEnv("RETRO_GPU")
  delEnv("RETRO_GPU")
  setGpuApis([gaVulkan])
  setGpuMode(gmGpu)
  gpuRelays.startGpu = proc (): bool = false
  gpuStartEarly()
  check fileExists(gp) and "starting Vulkan" in readFile(gp), "the guard says Vulkan is starting while its thread works"
  gpuEarlyTick()
  check "starting" in readFile(gp), "... still, before the thread ended"
  fakeDone = true
  gpuEarlyTick()
  check not fileExists(gp) or "starting" notin readFile(gp),
        "... and not once it ended: a start the system ends meanwhile is not Vulkan's"
  gpuEarly[gaVulkan] = kept
  gpuRelays = GpuRelays()
  setGpuApis([])
  setGpuMode(modeWas)
  if gpuEnvWas.len > 0: putEnv("RETRO_GPU", gpuEnvWas)
  gpuGuardPath = ""
  removeFile(gp)

# ---- the switches -------------------------------------------------------------------------------------

block:
  setVulkanTiming(false)
  setGlTiming(false)
  setGpuEarly(false)
  setFramePacing(false)
  setVulkanBlocks(8)
  check getEnv("RETRO_VULKAN_TIMING") == "0" and getEnv("RETRO_GL_TIMING") == "0" and
        getEnv("RETRO_GPU_EARLY") == "0" and getEnv("RETRO_FRAME_PACING") == "0" and
        getEnv("RETRO_VULKAN_BLOCK_MB") == "8", "the switches set"
  setVulkanTiming(true)
  setGlTiming(true)
  setGpuEarly(true)
  setFramePacing(true)
  setVulkanBlocks(0)
  check getEnv("RETRO_VULKAN_TIMING") == "" and getEnv("RETRO_GPU_EARLY") == "" and
        getEnv("RETRO_VULKAN_BLOCK_MB") == "", "... and the defaults again"

# ---- where a finger will be ---------------------------------------------------------------------------

block:
  var f: FingerTrail
  for i in 0 .. 4: f.add(int64(i) * 8000, float(i * 8), 100)       # (1 px a ms to the right)
  let p = f.predict(32_000, 8_000)
  check p.ok and abs(p.x - 40) < 0.5 and abs(p.y - 100) < 0.01,
        "a finger at 1 px a ms is put 8 ms on: 8 px past its last place (" & $p & ")"
  check not f.predict(32_000 + 40_000, 8_000).ok, "one that has not moved for 40 ms: where it was"
  f.add(40_000, 24, 100)                                          # (back)
  check not f.predict(40_000, 8_000).ok, "one that turns back: where it was"
  var sixty: FingerTrail
  for i in 0 .. 4: sixty.add(int64(i) * 16_667, float(i) * 16.667, 100)      # (1 px a ms, read 60 times a second)
  let s60 = sixty.predict(66_668, 8_000)
  check s60.ok and abs(s60.x - 74.7) < 0.5, "a touch screen read 60 times a second: ahead too (" & $s60 & ")"
  var fast: FingerTrail
  for i in 0 .. 4: fast.add(int64(i) * 8000, float(i * 100), 0)   # (12 px a ms)
  let q = fast.predict(32_000, 8_000)
  check q.ok and q.x - 400 <= 64.01, "never more than 64 px ahead (" & $q & ")"
  var few: FingerTrail
  few.add(0, 0, 0)
  few.add(8000, 8, 0)
  check not few.predict(8000, 8000).ok, "two places: too few to say"

# ---- the app: a finger dragged, put ahead; the glass; memory's parts ----------------------------------

var presented = 0'i64
var givenAt: array[512, int64]
gpuPresentId = proc (): int64 {.nimcall.} =
  # (a system that numbers each frame and tells it was on the glass 20 ms after it was given)
  inc presented
  givenAt[presented mod givenAt.len] = getMonoTime().ticks
  presented
gpuGlassNs = proc (id: int64): int64 {.nimcall.} =
  if id <= 0 or id > presented: return -1
  let t = givenAt[id mod givenAt.len] + 20_000_000
  if getMonoTime().ticks < t: -2 else: t

fakeDriver()
putEnv("RETRO_TOUCH", "1")
var clicks, drawn = 0
view = proc () =
  inc drawn
  label "Finger and glass, frame " & $drawn      # (each frame another: each one shown)
  if button("Press"): inc clicks
startApp("v09926", W, H)
run(2)

block:
  var ahead = (0, 0)
  for attempt in 0 ..< 5:                   # (a busy machine: the last place stale by the frame -- again)
    down(100, 100)
    run(1)
    let now = getMonoTime().ticks div 1000
    for i in 0 .. 4:
      var e = Event(kind: MouseMoveEvent, x: 100 + i * 8, y: 100)
      e.moveUs = now - int64(4 - i) * 8000 - 1000   # (8 px every 8 ms, the last 1 ms ago)
      queue.add e
    run(1)
    ahead = fingerAheadPx
    check ui.mx == 132 and ui.my == 100, "... the finger's own place as the system said (" & $ui.mx & ")"
    up(132, 100)
    run(1)
    if ahead[0] > 0: break
  check ahead[0] > 0 and ahead[0] <= 16 and ahead[1] == 0,
        "a finger scrolling at 1 px a ms is taken ahead of where the system said (" & $ahead & ")"
  check fingerAheadPx == (0, 0), "... and where it is once it lifts"
  setTouchPrediction(false)
  down(100, 100)
  run(1)
  let now = getMonoTime().ticks div 1000
  for i in 0 .. 4:
    var e = Event(kind: MouseMoveEvent, x: 100 + i * 8, y: 100)
    e.moveUs = now - int64(4 - i) * 8000 - 1000
    queue.add e
  run(1)
  check fingerAheadPx == (0, 0), "setTouchPrediction(false): where the system said"
  up(132, 100)
  run(1)
  setTouchPrediction(true)

block:
  # (a feed dragged by a finger whose moves carry the system's times: shown ahead of it by where the
  # finger will be, 24 points at most; held still, where the finger has it)
  var news: Feed
  var scrolled = 0
  let keep = view
  view = proc () =
    var once = true
    for i in feed(300, news):
      if once:
        scrolled = panelScrollY()
        once = false
      label "Post " & $i
  run(3)
  var y = 300
  var start = 0
  var leadSeen = 0
  var inTime = false        # (0.99.38: a drag whose moves all came within 40 ms of each other)
  # (0.99.33: a machine busy with other tests can hold a frame past the 18 ms after which a finger
  # counts as still -- no lead then, not a wrong one: the drag tried again, three times at most)
  for attempt in 0 ..< 3:
    if attempt > 0:
      up(200, y)
      run(3)
    y = 300
    down(200, y)
    run(1)
    start = scrolled
    var slowest = 0'i64
    var last = getMonoTime()
    for k in 0 ..< 10:
      y -= 12
      var e = Event(kind: MouseMoveEvent, x: 200, y: y)
      e.moveUs = getMonoTime().ticks div 1000 - 2000      # (the system saw it 2 ms ago)
      queue.add e
      run(1)
      leadSeen = max(leadSeen, (scrolled - start) - (300 - y))
      os.sleep(8)
      let now = getMonoTime()
      slowest = max(slowest, (now - last).inMilliseconds)
      last = now
    if slowest < 18: inTime = true          # (three places in the 56 ms its way is fitted over)
    if leadSeen > 0: break
  if leadSeen == 0 and not inTime:
    # (0.99.38: every try held past 18 ms a move -- the nightly's four tests at once: not checked)
    echo "  (a feed dragged by a finger the system times: not checked -- this machine too busy, a move took 18 ms or more)"
  else:
    check leadSeen > 0 and leadSeen <= 24, "a feed dragged by a finger the system times: shown ahead of it, " &
          "at most 24 points (" & $leadSeen & ")"
  for k in 0 ..< 4:
    os.sleep(10)
    invalidate()
    run(1)
  check scrolled - start == 300 - y, "held still: where the finger has it (" & $(scrolled - start) & " for " &
        $(300 - y) & ")"
  up(200, y)
  run(3)
  view = keep
  run(2)

block:
  # (inputs, each a frame given: their light told 20 ms later -- at least 20 ms to the glass)
  for i in 0 ..< 40:
    key(KeyRight)
    run(1)
    os.sleep(2)
  os.sleep(30)
  for i in 0 ..< 6:
    invalidate()
    run(1)
    os.sleep(5)
  let g = inputToGlassStats()
  check g.n >= 16, "the inputs' times to the glass counted (" & $g.n & ")"
  check g.median >= 19.5 and g.median < 200, "... from the system's time of the frame on the glass (" &
        $g.median & " ms the median)"
  let q = toGlassStats()
  check q.n >= 16 and q.median >= 19.5, "a frame given to the system, to the glass: its wait (" & $q.median & " ms)"
  check "input to the glass" in frameReportText(), "the frame report says it"
  gpuPresentId = nil
  gpuGlassNs = nil

block:
  # (memory's parts: one sampled, 64 MB of the heap touched, another: the heap is what grew)
  memoryPartsSample()
  var big = newSeq[byte](64 shl 20)
  for i in countup(0, big.high, 4096): big[i] = 1
  os.sleep(1100)
  memoryPartsSample()
  let gr = partsGrowth(0.0)
  var heap = 0.0
  for g in gr:
    if g.part == "the native heap" or g.part == "the rest, no name": heap = max(heap, g.mbPerMinute)
  check heap > 64.0, "what grew is named: the heap, " & $int(heap) & " MB a minute (" & $gr & ")"
  check partsGrowth().len == 0, "... said only over two minutes or more by default"
  var mapped = 0'i64
  for (n, b) in memoryPartsLast():
    if not n.startsWith("the kit's") and not n.startsWith("Android: "): mapped += b
  var resident = 0'i64
  for (n, v) in memoryFacts():
    if n == "resident":
      let mb = parseFloat(v.split(' ')[0])
      resident = int64(mb * 1048576)
  check resident > 0 and abs(mapped - resident) < resident div 10,
        "the map read a piece at a time adds up to what is resident (" & $(mapped shr 20) & " MB, " &
        $(resident shr 20) & " MB)"
  big.setLen(0)

# ---- Vulkan's images in shared blocks ----------------------------------------------------------------

check vkBlockRangesCheck(), "a block's ranges taken and given back, aligned, never overlapping, whole again"

if not vulkanReady():
  echo "  (no Vulkan here: its blocks not checked -- ", vulkanError(), ")"
else:
  var buffer = newSeq[uint32](W * H)
  vulkanBackendOffscreen(0, 0)
  windowRelays.nativeWindow = proc (): tuple[kind: string; a, b: pointer] = ("", nil, nil)
  gpuRelays = GpuRelays(
    startGpu: proc (): bool = false,
    gpuPixelsSize: proc (): tuple[w, h: int] = (W, H),
    gpuPixels: proc (rects: openArray[Rect]; read: GpuPixelReader): bool =
      discard read(cast[ptr UncheckedArray[uint32]](addr buffer[0]), W, W, H, rects)
      true)
  var pics: seq[Bitmap]
  for k in 0 ..< 40:
    let b = newBitmap(24, 24)
    for i in 0 ..< b.px.len: b.px[i] = 0xFF000000'u32 or uint32(k * 6) shl 16 or 0x2040'u32
    changed(b)
    pics.add b
  view = proc () =
    fill(rect(0, 0, W, H), color(250, 250, 248))
    for k, b in pics: drawBitmap(rect(10 + (k mod 10) * 30, 10 + (k div 10) * 30, 24, 24), b)
  setGpuApis([gaVulkan])
  setGpuMode(gmGpu)
  invalidate()
  run(3)
  check drawnWithGpu() and gpuApi() == gaVulkan, "Vulkan draws (" & gpuDescription() & ")"
  var line = ""
  for (k, v) in gpuBackendFacts():
    if k.startsWith("Vulkan memory the kit allocated"): line = v
  echo "    ", line
  check "blocks of 4 MB" in line, "Vulkan's memory in blocks of 4 MB"
  let allocs = parseInt(line.split(" in ")[1].split(' ')[0])
  let made = parseInt(line.split("blocks of 4 MB, ")[1].split(' ')[0])
  check made >= 2 and allocs < made, "the frame's images and buffers in " & $allocs & " allocations, not one each (" &
        $made & " of them in blocks)"
  let shot = gpuSnapshot()
  let c = shot[(10 + 12) * W + (10 + 9 * 30 + 12)]
  check (c shr 16 and 0xFF) == 9 * 6 and (c and 0xFFFF) == 0x2040, "a picture in a block drawn right (" &
        toHex(c) & ")"
  setGpuMode(gmCpu)

echo "test_v09926: ", passed, " checks"
