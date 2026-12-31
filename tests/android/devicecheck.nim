## The device check (0.99.3): what only a phone or a tablet shows, checked in Android's emulator
## by CI (`tests/android/devicecheck.sh` starts it, answers it and looks at the screen):
##
## - a soft keyboard that sends a digit as a key types it;
## - a web page laid under the app's drawing shows there, what the app draws on it too; one over
##   the drawing shows, a menu's corner drawn over it too; (0.99.39) in a dark Harmony scheme, the
##   window's own colour where nothing is drawn, not white;
## - a video under the drawing, the window resized while it plays: no crash (0.99.31: in the
##   emulator -- RETRO_DEVICECHECK_VIDEO=0, the script says it -- a web page under it instead: the
##   emulator's own decoder, on the host, froze the whole emulator when its window was resized,
##   0.99.27 to 0.99.30, two runs in three; 0.99.35: the emulator's window not resized at all --
##   with a page under, it stopped the emulator 0.99.32 to 0.99.34);
## - views coming and going while a screen reader's service reads the window: no crash;
## - a page of posters scrolled on the GPU: its frames the same pixels as drawn whole, its views
##   moved, the frames a second it scrolls at;
## - started again with RETRO_GPU_API=vulkan and RETRO_DEVICECHECK_ONLY=posters (the script does): the
##   posters drawn by Vulkan (C6), the same checks;
## - after the posters (0.99.23): an ETC2 picture drawn by the GPU -- as its blocks where it reads
##   them, Vulkan's on a phone too -- the pixels the kit's decoder gives; whether the rectangles
##   went to the GPU as records (instancing) or as corners.
## - at the end (0.99.25), said as INFO, what only the device shows of 0.99.24's and 0.99.25's:
##   the frames by the screen's buffers' age (EGL's buffer age, Vulkan's -- 1: only what changed
##   drawn), those shown telling the system what changed (EGL's swap with damage, Vulkan's
##   incremental present), the shapes drawn as strips, how Vulkan's window images are turned
##   (pre-rotation; the check turned the device itself where it can), each input's time to the
##   screen, and the frame report's facts (OpenGL's programs kept, Vulkan's present mode, ...).
##   (0.99.26) Each input's time to the glass and a frame's wait at the screen, as the system says
##   when each frame was there (Vulkan's display timing, EGL's frame timestamps); whether Vulkan's
##   device was made as the app started; the memory as the map and Android itself count it (its
##   graphics the GPU's), and which part of it grows.
## - (0.99.43, W1) a page read with no window (`webRead`) on a thread of its own: its script's value.
## - (0.99.27) RETRO_DEVICECHECK_ONLY=ab: the posters' list dragged by the script (adb's input swipe)
##   with 0.99.26's switches each way in turn -- frames paced to the display's beat or not, the
##   scroll's lead from the system's times of the finger's places or 0.97's --, each way's input to
##   the screen and to the glass said as INFO ("ab ..."); RETRO_DEVICECHECK_ONLY=first: the first frame's
##   time said and the app ended, for the script's starts with RETRO_GPU_EARLY 0 and 1 in turn.
##   (0.99.28) The A/B's ways: paced or not, the timed lead or 0.97's, unbuffered touch, the late
##   start, both; at the end the low-latency facts (touch, the thread's priority, the performance
##   hints, the screen's highest rate, frames begun late and missed).
##   `sh tests/android/devicecheck.sh APK DIR ab` runs both, on a device of one's own.
##
## Its lines -- PASS, FAIL, INFO -- go to results.txt in its data folder; phase.txt says what it
## shows now, and it waits for ack-PHASE there (the script's answer) before going on.
##
## On real devices (0.99.4) it runs as a Game Loop test in Firebase Test Lab
## (`.github/workflows/devices.yml`): built with `retroapk --game-loop`, started with
## RETRO_TEST_LOOP (1: OpenGL ES, 2: Vulkan), no script to answer it -- what only the script can
## see (the screenshots' colors, the window resized, a screen reader's reading) is shown and said
## as INFO, the rest checked as here, a copy into a texture never recorded inside a render pass
## with Vulkan (A1); its lines written to the file Test Lab gave it (RETRO_TEST_LOOP_FD).
##
##   retroapk tests/android/devicecheck.nim --debuggable --abi:x86_64 -o:build/devicecheck.apk
##   sh tests/android/devicecheck.sh

import std/[os, strutils, exitprocs, atomics, typedthreads]
import retroui
import retroui/[htmlview, media, feed, gpuframes, vulkan, etc2, frameprof, memwatch, webread]
import retroui/uirelays/services
from retroui/gfx import scrollMoves, scrollMoveWhy, flatMiss, gpuPathsCovered, gpuPathsKept, gpuBatchesJoined,
                        gpuCut, timedRedraws

var
  readDone: Atomic[bool]             # (0.99.43: `webRead` on a thread of its own, W1)
  readGot: WebRead
  readThread: Thread[void]

proc readPage() {.thread.} =
  {.cast(gcsafe).}:
    readGot = webRead("data:text/html,<p id=x>4<b>2</b></p>", "document.getElementById('x').textContent",
                      ready = "document.getElementById('x') != null", timeoutSec = 20)
  readDone.store(true)

type Phase = enum phKeys = "keys", phUnder = "under", phVideo = "video", phAccess = "access", phReader = "reader",
                  phPosters = "posters", phEtc2 = "etc2", phAb = "ab", phFirst = "first",
                  phDone = "done"

var
  outDir = getEnv("RETRO_LIVE_OUT")
  lines: seq[string]
  failed = 0
  phase = phKeys
  phaseAt = 0                        # (ui.now as it began)
  typed = ""
  editId: Id
  keySent = -1                       # (ui.now the key went: -1 not yet)
  keyAskedAgain = false              # (0.99.43: the keyboard asked for once more)
  clip = ""
  clipTried = false
  toggles = 0
  news: Feed
  scrolled = 0
  scrollAt = 0                       # (ui.now the scrolling began)
  scrollFrom = 0
  movesFrom = 0
  shotWhole: seq[uint32]
  compareStep = 0
  movedAt = 0
  posters: seq[Bitmap]
  etcPic: Bitmap                     # (0.99.23: the ETC2 picture, its side 32 points)
  etcStep = 0
  abStep = 0                         # (0.99.27: which of the four ways the list is dragged now)
  abSet = false
  lookWas = lookClassic              # (0.99.39: the look and scheme before the pages under)
  themeWas: Theme
if outDir.len == 0: outDir = dataDir("devicecheck")
let loop = getEnv("RETRO_TEST_LOOP").len > 0   # (a Game Loop test: no script answers)
createDir(outDir)

proc say(line: string) =
  echo line
  lines.add line
  if line.startsWith("FAIL"): inc failed

proc enter(p: Phase) =
  phase = p
  phaseAt = ui.now
  try: writeFile(outDir / "phase.txt", $p)
  except IOError: discard
  ui.redraw = true

proc acked(p: Phase): bool = fileExists(outDir / ("ack-" & $p))

proc loopDone(since: int; what: string): bool =
  ## (a Game Loop test: the page shown four seconds -- Test Lab's video has it -- then on)
  result = loop and since > 4000
  if result: say "INFO " & what & ": shown (no script here to look at it: Test Lab's video has it)"

proc expect(what: string; r: Rect) =
  ## (where the script finds a color in its screenshot: how many device pixels at least)
  try:
    let f = open(outDir / "expect.txt", fmAppend)
    f.writeLine what & " " & $(r.w * pxScale * r.h * pxScale div 2)
    f.close()
  except IOError: discard

proc f1(x: float): string = formatFloat(x, ffDecimal, 1)

proc deviceFacts() =
  ## (0.99.25: what the device showed of what only it can, said as INFO)
  say "INFO the frames by the screen's buffers' age (not known, 1, 2, 3 or more): " & $gpuScreenAges &
      "; shown telling the system only what changed: " & $gpuDamageShown
  say "INFO shapes drawn as strips (rows of four): " & $gpuStripsDrawn & "; kept frames made: " & $gpuKeptMade
  # (0.99.37: what 0.99.36's and 0.99.37's ways saved on this device)
  say "INFO shapes covered by the GPU: " & $gpuPathsCovered & " (" & $gpuPathsKept & " from their tiles kept); " &
      "batches joined: " & $gpuBatchesJoined & "; not drawn under later fills: " & $gpuCut.hidden & ", fills cut: " &
      $gpuCut.cut & " (" & $gpuCut.pieces & " pieces), rounded middles plain: " & $gpuCut.middles &
      "; drawn again by the time alone: " & $timedRedraws
  if drawnWithVulkan():
    say "INFO Vulkan: suboptimal with the window as it was, the swapchain kept: " & $vulkanSuboptimalKept()
  if drawnWithVulkan():
    say "INFO Vulkan: incremental present " & (if vulkanIncremental(): "on" else: "not here") &
        "; the window's images " & ["upright", "turned a quarter", "turned a half",
                                    "turned three quarters"][clamp(vulkanTurn(), 0, 3)] &
        (if vulkanTurn() > 0: " -- drawn turned (pre-rotation)" else: "")
  let st = inputToScreenStats()
  if st.n > 0:
    say "INFO input to the screen: " & formatFloat(st.median, ffDecimal, 1) & " ms the median, " &
        formatFloat(st.p95, ffDecimal, 1) & " for 95 in 100, " & formatFloat(st.most, ffDecimal, 1) &
        " the most (" & $st.n & " inputs, " & $st.fromSystem & " from the system's time)"
  # (0.99.26: to the glass, the finger ahead, Vulkan's early device, the memory's parts)
  let g = inputToGlassStats()
  if g.n > 0:
    say "INFO input to the glass: " & formatFloat(g.median, ffDecimal, 1) & " ms the median, " &
        formatFloat(g.p95, ffDecimal, 1) & " for 95 in 100, " & formatFloat(g.most, ffDecimal, 1) &
        " the most (" & $g.n & " inputs)"
  else:
    say "INFO input to the glass: the system did not say when the frames were on the screen"
  let q = toGlassStats()
  if q.n > 0:
    say "INFO a frame given to the system, to the glass: " & formatFloat(q.median, ffDecimal, 1) &
        " ms the median, " & formatFloat(q.p95, ffDecimal, 1) & " for 95 in 100"
  let ll = lowLatencyFacts()
  say "INFO low latency: touch " & (if ll.unbuffered: "unbuffered" else: "batched") & ", the app's thread " &
      (if ll.nice == 99: "as Android gave it" else: "at priority " & $ll.nice) & ", performance hints " &
      (if ll.perfHints: "told" else: "not here") & ", the screen's highest rate " & $ll.topHz &
      " Hz, frames begun late " & $ll.held & " (" & $ll.missed & " missed; lead " & f1(ll.leadMs) & " ms)" &
      ", frame timelines " & (if frameTimelinesTold() > 0: $frameTimelinesTold() & " vsyncs" else: "not told")
  if vulkanEarlyMs() > 0:
    say "INFO Vulkan's device made as the app started, on a thread of its own: " &
        formatFloat(vulkanEarlyMs(), ffDecimal, 1) & " ms" &
        # (0.99.35: then the first frame's pipelines, both a window's formats', on that thread)
        (if vulkanEarlyPipesMs() > 0: "; its first pipelines after it, there: " &
                                      formatFloat(vulkanEarlyPipesMs(), ffDecimal, 1) & " ms" else: "")
  memoryPartsSample()
  for (name, fact) in memoryFacts(): say "INFO memory: " & name & ": " & fact
  for gr in partsGrowth(1.0):
    say "INFO memory grows: " & gr.part & " +" & formatFloat(gr.mbPerMinute, ffDecimal, 2) &
        " MB a minute (over " & formatFloat(gr.minutes, ffDecimal, 1) & " minutes)"
  for (name, fact) in frameReportFacts: say "INFO " & name & ": " & fact

const AbWays = ["as 0.99.27: paced, the lead from the system's times", "not paced", "0.97's lead",
                "unbuffered touch", "late start", "unbuffered touch and late start"]
  ## (0.99.28: 0.99.26's switches and 0.99.28's, each against the default)

proc abSay(way: string) =
  ## (0.99.27: one way's inputs, as the script dragged the list)
  let st = inputToScreenStats()
  let g = inputToGlassStats()
  let q = toGlassStats()
  say "INFO ab " & way & ": input to the screen " & f1(st.median) & " ms the median, " & f1(st.p95) &
      " for 95 in 100 (" & $st.n & " inputs); to the glass " &
      (if g.n > 0: f1(g.median) & " ms the median, " & f1(g.p95) & " for 95 in 100 (" & $g.n & ")"
       else: "not told") &
      (if q.n > 0: "; a frame's wait at the screen " & f1(q.median) & " ms the median" else: "")

proc drawPosters() =
  for i in feed(400, news):
    let r = place(available(), dp(200))
    roundRect(r, float(dp(14)), color(36, 36, 44))
    let pr = rect(r.x + dp(10), r.y + dp(10), dp(120), dp(180))
    masked(pr, float(dp(10))):
      drawBitmap(pr, posters[i mod 3])
    drawLabel(r.x + dp(140), r.y + dp(16), "Poster " & $i, color(230, 230, 240), bold = true)

proc finish() =
  deviceFacts()
  say "DONE " & $failed
  try: writeFile(outDir / "results.txt", lines.join("\n") & "\n")
  except IOError: echo "devicecheck: results.txt not written"
  let fd = getEnv("RETRO_TEST_LOOP_FD")
  if fd.len > 0:
    # (a Game Loop test: the lines into the file Test Lab gave, which it keeps with the run)
    try:
      var f: File
      if open(f, FileHandle(parseInt(fd)), fmWrite):
        f.write(lines.join("\n") & "\n")
        f.close()
    except CatchableError: echo "devicecheck: the Game Loop's results not written"
  setProgramResult(min(failed, 100))
  quitApp()

for k in 0 ..< 3:
  let b = newBitmap(120, 180)
  for y in 0 ..< 180:
    for x in 0 ..< 120:
      b.px[y * 120 + x] = 0xFF000000'u32 or uint32((x * 2 + k * 70) and 255) shl 16 or
                          uint32(y and 255) shl 8 or uint32((k * 90) and 255)
  changed(b)
  posters.add b
removeFile(outDir / "expect.txt")
for p in Phase: removeFile(outDir / ("ack-" & $p))

app "devicecheck", 720, 1280:
  if ui.frameNo == 3: createThread(readThread, readPage)
  if ui.frameNo <= 2:
    let only = getEnv("RETRO_DEVICECHECK_ONLY")
    enter(if only == "posters" or getEnv("RETRO_TEST_LOOP") == "2": phPosters
          elif only == "ab": phAb
          elif only == "first": phFirst
          elif only == "reader": phReader
          else: phKeys)
  let since = ui.now - phaseAt
  case phase
  of phKeys:
    # (B1) a digit from a soft keyboard that sends keys: through the keyboard's own connection
    label "Type here:"
    edit typed
    editId = ui.lastId
    # (0.99.43: Android 16's emulator, its keyboard's service still starting after the boot, had not
    # connected in 15 s -- the field let go of and focused again at 10 s, the keyboard asked for
    # anew; 30 s in all)
    if keySent < 0 and since > 10000 and not keyAskedAgain:
      keyAskedAgain = true
      ui.focus = 0
    elif ui.focus != editId: ui.focus = editId
    if keySent < 0 and since > 1000:
      if systemCall("input.sendKey", "15") == "1": keySent = ui.now     # (KEYCODE_8)
      elif since > 30000:
        say "FAIL B1: no keyboard connected to the app in 30 s"
        ui.focus = 0
        enter(phUnder)
    # (0.99.38: as soon as it came, five seconds at most -- Android 11's slow emulator took more than
    # the 800 ms this waited: "typed it ("")")
    if keySent >= 0 and (typed == "8" or ui.now - keySent > 5000):
      say (if typed == "8": "PASS" else: "FAIL") & " B1: a soft keyboard's digit sent as a key typed it (" &
          escape(typed) & ")"
      ui.focus = 0
      enter(phUnder)
  of phUnder:
    # (B5, E2) a page under the drawing, the app's drawing on it; a page over it, a menu's corner
    # drawn over that. (0.99.39, B6) In a dark Harmony scheme: where nothing is drawn, the window's
    # own colour -- Jamra's went white behind a page the system showed, 0.99.37 and before
    if uiLook != lookHarmony:
      lookWas = uiLook
      themeWas = ui.theme
      uiLook = lookHarmony
      ui.theme = HarmonyDark
    # (0.99.40: a band where nothing is drawn, at the top -- 0.99.39 looked for room under the pages
    # and the emulator's screen had none: B6 never looked)
    let ground = place(0, dp(40), fill = true)
    webView("html:<body style='margin:0;background:#ff00ff'></body>", height = 340, key = "under",
            under = true)
    let under = ui.lastRect
    let sub = rect(under.x + under.w div 4, under.y + under.h div 3, under.w div 2, under.h div 3)
    fill(sub, color(255, 255, 0))
    webView("html:<body style='margin:0;background:#00ffff'></body>", height = 300, key = "over")
    let over = ui.lastRect
    let corner = rect(over.x, over.y, over.w div 3, over.h div 3)
    pushLayer(LayerPopup)
    fill(corner, color(0, 0, 255))
    popLayer()
    if since > 6000 and not fileExists(outDir / "expect.txt"):
      expect("ff00ff", rect(under.x, under.y, under.w, under.h div 3))
      expect("ffff00", sub)
      expect("00ffff", rect(over.x + over.w div 3, over.y + over.h div 3, over.w * 2 div 3, over.h * 2 div 3))
      expect("0000ff", corner)
      let g = ui.theme.window
      expect(toHex(int(g.r), 2).toLowerAscii & toHex(int(g.g), 2).toLowerAscii & toHex(int(g.b), 2).toLowerAscii,
             ground)
      try: writeFile(outDir / "phase.txt", "under-ready")
      except IOError: discard
    if loopDone(since, "B5/E2/B6: pages under and over the drawing, a dark Harmony ground"): enter(phVideo)
    elif acked(phUnder) or since > 60000:
      if not acked(phUnder): say "FAIL B5: the script never looked at the pages"
      enter(phVideo)
    if phase != phUnder:
      uiLook = lookWas
      ui.theme = themeWas
    wakeIn(200)
  of phVideo:
    # (B3) a video under the drawing, the window resized as it plays
    if not clipTried and getEnv("RETRO_DEVICECHECK_VIDEO") == "0":
      clipTried = true
      say "INFO an emulator: a web page under, not resized (its host's side froze resizing)"
    if not clipTried:
      clipTried = true
      let path = outDir / "clip.mp4"
      let v = beginVideo(path, 320, 180, 30)
      for k in 0 ..< 90:
        let b = newBitmap(320, 180)
        for i in 0 ..< b.px.len: b.px[i] = 0xFF000000'u32 or uint32((k * 3) and 255) shl 16 or 0x40A0'u32
        v.addFrame(b)
      if v.finish(): clip = path
      else: say "INFO no video could be written here (" & v.error & "): the resize with a web page under"
    if clip.len > 0:
      videoView(clip, height = 360, autoplay = true, controls = false, key = "clip")
    else:
      discard webView("html:<body style='background:#204080'></body>", height = 360, key = "under",
                      under = true)
    let r = ui.lastRect
    fill(rect(r.x + 20, r.y + r.h - 60, r.w - 40, 40), color(255, 255, 0))    # (a subtitle of the app's)
    if loopDone(since, "B3: a video under the drawing, the app's subtitle on it (not resized)"):
      enter(phAccess)
    elif acked(phVideo):
      # (0.99.35: the emulator's window not resized -- the script leaves it, see devicecheck.sh)
      say (if getEnv("RETRO_DEVICECHECK_VIDEO") == "0": "PASS B3: a web page under the drawing, " &
             "still running (an emulator: not resized)"
           else: "PASS B3: resized with a video under the drawing, still running")
      enter(phAccess)
    elif since > 90000:
      say "FAIL B3: the script never resized the window"
      enter(phAccess)
    wakeIn(200)
  of phAccess:
    # (B4) views under the drawing coming and going while the screen reader's side reads it
    if (since div 300) mod 2 == 0:
      discard webView("html:<body style='background:#808080'><p>Page</p></body>", height = 300,
                      key = "under", under = true)
      inc toggles
    else:
      label "No page now"
    discard button("A button")
    if loop and since > 5000:
      say "PASS B4: views came and went " & $toggles & " frames, still running (no screen reader here)"
      enter(phPosters)
    elif acked(phAccess):
      say "PASS B4: views came and went " & $toggles & " frames while the window was read, still running"
      enter(phReader)
    elif since > 90000:
      say "FAIL B4: the script never read the window"
      enter(phPosters)
    wakeIn(100)
  of phReader:
    # (0.99.57, from Qaws) what a screen reader is told of: the app's own controls and, beside them, what is in a
    # view laid into the window -- a page's button here (the script reads the window and says it)
    discard button("Outside the page")
    discard webView("html:<body style='background:#fff'><button>Inside the page</button></body>", height = 300,
                    key = "reader", under = true)
    if acked(phReader): enter(phPosters)
    elif since > 90000:
      say "FAIL a view of its own read: the script never read the window"
      enter(phPosters)
    wakeIn(200)
  of phPosters:
    # (A2, D3, C1) a page of posters scrolled: on the GPU, moved, the same pixels
    drawPosters()
    # (0.99.21: scrolled for 40 frames however long they take -- a slow GPU's first frames, its
    # pipelines made, took the whole 3 seconds the scrolling had: none scrolled, A2 failed)
    if since < 500:
      scrollFrom = ui.frameNo
      movesFrom = scrollMoves
      scrollAt = ui.now
    elif scrolled < 40 and since < 60_000:
      scrollBy(news, dp(9))
      inc scrolled
      wakeIn(0)
    elif compareStep == 0:
      let secs = max(0.001, float(ui.now - scrollAt) / 1000)
      say "INFO posters: " & $int(float(scrolled) / secs) & " frames a second scrolling, " & gpuDescription()
      if drawnWithGpu(): say "PASS C1: drawn by the GPU"
      else: say "FAIL C1: drawn by the CPU (" & gpuDescription() & ")"
      if getEnv("RETRO_GPU_API") == "vulkan":
        if drawnWithVulkan():
          say "PASS C6: drawn by Vulkan (" & vulkanDevice() & ")"
          say (if vulkanCopiesInPass == 0: "PASS" else: "FAIL") &
              " A1: no copy into a texture recorded inside a render pass (" & $vulkanCopiesInPass & ")"
        elif not vulkanReady(): say "SKIP C6: no Vulkan device here (" & vulkanError() & ")"
        else: say "FAIL C6: Vulkan here, the frames drawn by OpenGL ES (" & vulkanError() & ")"
      say (if scrollMoves > movesFrom: "PASS" else: "FAIL") & " A2: the scrolled page's pixels moved (" &
          $(scrollMoves - movesFrom) & " times" &
          (if scrollMoveWhy.len > 0: "; the last not: " & scrollMoveWhy else: "") &
          # (0.99.35: what was under it, when not one flat color -- the emulator's A2 said no more)
          (if scrollMoves == movesFrom and flatMiss.what.len > 0:
             "; under it: a " & flatMiss.what & " at " & $flatMiss.box & ", #" & toHex(flatMiss.color, 8)
           else: "") & ")"
      scrollBy(news, dp(9))
      movedAt = ui.now
      compareStep = 1
      wakeIn(0)
    elif compareStep == 1:
      # (0.99.21: the scroll asked for in the frame before is drawn in this one -- its picture taken
      # in the next: the snapshot is of the frame drawn last. Before, the frame before the move was
      # taken and set against the one after it, 9 pixels apart)
      # (0.99.59: a third of a second on, nothing asked since: what stands on the screen then is the frame that
      # moved -- Android 15's emulator had not shown it yet in the next frame, and one never shown is a fault)
      if ui.now - movedAt < 330: wakeIn(40)
      else:
        compareStep = 2
        wakeIn(0)
    elif compareStep == 2:
      shotWhole = gpuSnapshot()                # (the frame moved: what the screen got)
      invalidate()
      compareStep = 3
      wakeIn(0)
    elif compareStep == 3:
      if drawnWithGpu():
        let whole = gpuSnapshot()
        var off, most = 0
        var box = (x0: high(int), y0: high(int), x1: 0, y1: 0)
        for i in 0 ..< min(whole.len, shotWhole.len):
          if whole[i] == shotWhole[i]: continue
          inc off
          for s in [0, 8, 16]: most = max(most, abs(int((whole[i] shr s) and 255) - int((shotWhole[i] shr s) and 255)))
          let (x, y) = (i mod ui.w, i div ui.w)
          box = (min(box.x0, x), min(box.y0, y), max(box.x1, x), max(box.y1, y))
        # (how far apart they stand, when one is the other a few rows on)
        var shift = 0
        if most > 1 and whole.len == shotWhole.len:
          for k in -40 .. 40:
            var same, looked = 0
            for y in box.y0 + 41 ..< box.y1 - 41:
              for x in countup(box.x0, box.x1, 7):
                inc looked
                if whole[y * ui.w + x] == shotWhole[(y + k) * ui.w + x]: inc same
            if k != 0 and looked > 0 and same * 100 > looked * 97: shift = k
        # (0.99.57: 1 of 255 is the GPU's own rounding -- a picture made smaller, the same row of it a few pixels on)
        say (if most <= 1 and whole.len == shotWhole.len: "PASS" else: "FAIL") &
            " A2: a scrolled frame the same pixels as drawn whole on the GPU (" & $off & " differ" &
            (if off > 0: ", " & $most & " of 255 at most, in " & $box else: "") &
            (if shift != 0: "; the same " & $shift & " rows on" else: "") & ")"
      enter(phEtc2)
  of phEtc2:
    # (0.99.23) an ETC2 picture at one pixel a pixel: on the GPU as its blocks where it reads them
    # (Vulkan's textureCompressionETC2 not seen before on a phone), the decoder's pixels
    let s = 32 * pxScale
    if etcPic == nil:
      let b = newBitmap(s, s)
      for y in 0 ..< s:
        for x in 0 ..< s:
          b.px[y * s + x] = 0xFF000000'u32 or uint32(x * 255 div s) shl 16 or uint32(y * 255 div s) shl 8 or
                            uint32(((x div 4 + y div 4) and 1) * 200)
      changed(b)
      etcPic = etc2Of(b)
    fill(rect(0, 0, ui.w, ui.h), color(255, 255, 255))
    drawBitmap(rect(16, 16, 32, 32), etcPic)
    inc etcStep
    if etcStep < 4: wakeIn(0)
    else:
      if not drawnWithGpu(): say "SKIP ETC2: drawn by the CPU (" & gpuDescription() & ")"
      else:
        let pic = framePicture()
        let want = etc2Pixels(etcPic)
        var worst = 256
        if pic != nil and want.len == s * s and pic.w >= 16 * pxScale + s and pic.h >= 16 * pxScale + s:
          worst = 0
          for y in 0 ..< s:
            for x in 0 ..< s:
              let a = pic.px[(16 * pxScale + y) * pic.w + 16 * pxScale + x]
              for sh in [0, 8, 16]:
                worst = max(worst, abs(int((a shr sh) and 255) - int((want[y * s + x] shr sh) and 255)))
        say (if worst <= 2: "PASS" else: "FAIL") & " ETC2: a picture of ETC2 blocks drawn by " &
            (if gpuReadsEtc2(): "the GPU as its blocks" else: "the GPU, decoded (no ETC2 here)") &
            ": the decoder's pixels (" & $worst & " most apart)"
      say "INFO the rectangles sent to the GPU as " &
          (if gpuDrawsInstances(): "records, an instance each" else: "corners (no instancing here)")
      enter(phDone)
  of phAb:
    # (0.99.27) each way set, the stats counted again, phase.txt "ab-N": the script drags the list,
    # then touches ack-ab-N
    drawPosters()
    if since < 1000: wakeIn(100)
    elif abStep >= AbWays.len: enter(phDone)
    elif not abSet:
      framePacingNow(abStep != 1)
      setTouchPrediction(abStep != 2)
      unbufferedTouchNow(abStep in [3, 5])
      lateStartNow(abStep in [4, 5])
      lagStatsReset()
      try: writeFile(outDir / "phase.txt", "ab-" & $abStep)
      except IOError: discard
      abSet = true
      wakeIn(250)
    elif fileExists(outDir / ("ack-ab-" & $abStep)):
      abSay(AbWays[abStep])
      inc abStep
      abSet = false
      wakeIn(0)
    elif since > 300_000:
      say "FAIL ab: the script never dragged the list (" & AbWays[abStep] & ")"
      enter(phDone)
    else: wakeIn(250)
  of phFirst:
    # (0.99.27) the first frame's time, the GPU's own frames come by a second and a half later
    label "The first frame"
    if since < 1500 or (not readDone.load and since < 25000): wakeIn(100)
    else:
      # (0.99.43, W1) the page read with no window
      if readDone.load and readGot.ok and readGot.text == "42":
        say "PASS W1: a page read with no window gave its script's value (42)"
      else:
        say "FAIL W1: a page read with no window: " &
            (if not readDone.load: "no answer in 25 s" else: readGot.value & readGot.error)
      say "INFO first frame: " & $firstFrameMs() & " ms (RETRO_GPU_EARLY=" &
          getEnv("RETRO_GPU_EARLY", "1") & ", " & gpuDescription() & ")" &
          (if vulkanEarlyMs() > 0: "; Vulkan's device made early in " & f1(vulkanEarlyMs()) & " ms"
           else: "")
      enter(phDone)
  of phDone:
    finish()
