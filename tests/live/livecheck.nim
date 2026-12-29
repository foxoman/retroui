## The kit on a real system, with its own driver -- what the headless tests
## cannot see: a window opens, frames reach it, the pages of the guide are
## drawn as on every other system, menus and dialogs open, and the system's
## browser engine shows a page and talks to the app.
##
## It goes through its pages by itself, saves each frame it drew
## (`framePicture`) as `NAME.png` and writes `results.txt` -- a line per
## check, PASS, FAIL or SKIP -- into $RETRO_LIVE_OUT (else the app's data
## folder: on Android and iOS, where CI fetches it), then ends: 0 when
## nothing failed. `tools/live/compare.nim` compares the pictures with
## `tests/live/ref` (made on Linux: the kit draws the same pixels
## everywhere).
##
##   nim c -r -d:release tests/live/livecheck.nim       (a desktop)
##   retroapk tests/live/livecheck.nim --debuggable --install --run
##
## $RETRO_LIVE_WEB=need makes a missing browser engine a failure (CI
## installs one everywhere), $RETRO_LIVE_VIDEO_NEED=1 a missing video
## player, $RETRO_LIVE_GPU_NEED=1 frames not drawn by the GPU (0.99.3), $RETRO_LIVE_FOLD_NEED=1 a phone
## the system does not say folds (0.99.56); $RETRO_LIVE_ONLY=web,grid only those pages; $RETRO_LIVE_VIDEO the
## video it plays (tests/data/media/live.mp4).
##
## (0.99.23) What only a real GPU shows, said as it goes: an ETC2 picture drawn as its blocks
## where the GPU reads them (`RETRO_GPU_API=vulkan` for Vulkan's), the decoder's pixels; the
## rectangles sent as records or as corners; with `RETRO_DMABUF_VIDEO=1` on Linux, how many of the
## video's pictures were read from VA-API's dma-bufs in place.

import std/[os, strutils, times, exitprocs]
import retroui
import retroui/[htmlview, imaging, charts, media, webnative, frameprof, etc2, videotexture]
import retroui/uirelays/input except sleep
import retroui/uirelays/services

const WebPage = """<!doctype html><html><head><meta charset="utf-8">
<title>Live check</title></head><body style="font-family:sans-serif">
<h2 id="h">Live check</h2><p id="said">nothing yet</p>
<script>
window.addEventListener("retro", function (e) {
  document.getElementById("said").textContent = e.detail;
  retro.post("pong:" + e.detail);
});
retro.post("ready");
</script></body></html>"""

const FramePage = """<!doctype html><html><body style="margin:0;font-family:sans-serif;background:#fffbe6">
<button id="b" style="width:100%;height:200px;font-size:24px">Press me</button>
<script>document.getElementById("b").onclick=function(){retro.post("clicked")};retro.post("ready");</script>
</body></html>"""

type Page = enum pgControls, pgGrid, pgChart, pgHtml, pgMenu, pgDialog, pgWeb, pgFrame, pgVideo, pgEtc2,
                 pgDone

var
  outDir = getEnv("RETRO_LIVE_OUT")
  results: seq[string]
  failed = 0
  page = pgControls
  pageFrames = 0
  pageStart = 0.0
  only: seq[string]
  # the controls page's state
  name = "Retro Nim UI"
  agree = true
  size = 1
  level = 60
  pick = 2
  # the grid's
  cols = @[Column(title: "Name", width: 140), Column(title: "City", width: 110),
           Column(title: "Salary", width: 90)]
  sel = 1
  menuShown: MenuShown
  menuOn = false
  dlgOpen = false
  # the web page's
  webAsk = -1
  webReady, webRunOk, webRound, webIsNative = false
  webSent = false
  webNote = ""
  # the page in the app's frame (0.99.19)
  frameReady, frameClicked, frameFed = false
  # the video's
  videoFile = getEnv("RETRO_LIVE_VIDEO", "tests/data/media/live.mp4")
  videoMaxPos = 0
  etcPic: Bitmap               # (0.99.23: an ETC2 picture, 32 points a side)

proc cellOf(row, col: int): string =
  const people = [["Salim", "Nizwa", "1,200.000"], ["Maryam", "Sohar", "1,350.500"],
                  ["Aisha", "Sur", "980.250"], ["Ahmed", "Muscat", "2,100.000"]]
  people[row][col]

proc note(kind, what: string; why = "") =
  let line = kind & " " & what & (if why.len > 0: ": " & why else: "")
  results.add line
  echo "livecheck: ", line
  if kind == "FAIL": inc failed

proc save(what: string) =
  let pic = framePicture()
  if pic == nil:
    note("SKIP", what & ".png", "no picture of the frame yet")
    return
  if pic.savePng(outDir / what & ".png"):
    note("PASS", what & ".png", $pic.w & "x" & $pic.h)
  else:
    note("FAIL", what & ".png", "not written")

proc wanted(p: Page): bool =
  only.len == 0 or ($p)[2 .. ^1].toLowerAscii in only

proc next() =
  inc page
  while page < pgDone and not wanted(page): inc page
  pageFrames = 0
  pageStart = epochTime()

var waitingBack = false
  ## (on Android: the results written, the app waits for Back -- tests/live/android.sh presses
  ## it, as the system sends it: a key, or to Android 16's Back listener -- and writes back.txt
  ## when it comes, 0.95)

proc finish() =
  try: writeFile(outDir / "results.txt", results.join("\n") & "\n")
  except IOError: echo "livecheck: results.txt not written"
  echo "livecheck: ", (if failed == 0: "all passed" else: $failed & " failed")
  setProgramResult(if failed == 0: 0 else: 1)     # (the program's exit code: 0, or 1)
  when defined(android): waitingBack = true
  else: quitApp()

if outDir.len == 0: outDir = dataDir("livecheck")
createDir(outDir)
for o in getEnv("RETRO_LIVE_ONLY").split(','):
  if o.strip.len > 0: only.add o.strip.toLowerAscii
writeFile(outDir / "page.html", WebPage)
writeFile(outDir / "frame.html", FramePage)
webAppFolder(outDir)
if not wanted(page): next()
pageStart = epochTime()
when defined(macosx) and not defined(ios):
  # (the menus in the window, as on every other system: the same pixels as the reference;
  # from 0.84 they went to the Mac's own menu bar, and every frame was off)
  macMenuBar = false
when (defined(macosx) and not defined(ios)) or defined(windows):
  # (0.99.20: the page in the frame by its snapshots -- WKWebView, WebView2 -- looked at here;
  # what it found a WARN, not a FAIL, until it has passed on the runners)
  webFramesBySnapshot = true

app "Live check", 800, 600:
  inc pageFrames
  # (nobody points at the window: where the system's own mouse pointer is --
  #  over a bar of the chart, on a Windows runner -- lights nothing up)
  # (the page in the frame is pressed by the check itself: there the pointer is its)
  if page != pgFrame:
    ui.mx = -10000
    ui.my = -10000
  # (gray text on every system, as the reference pictures: not the
  #  system's sharp text where it is the default)
  if ui.frameNo <= 1:
    setSubpixelText(false)
    # (0.99.3: the GPU draws where there is one, as for any app -- its frames saved all the same,
    # `framePicture`; RETRO_GPU=cpu the CPU)
  let shown = epochTime() - pageStart
  # (a page is pictured after it settled: 12 frames and a third of a second)
  let settled = pageFrames >= 12 and shown >= 0.35
  # (a menu opened as if clicked: before the menu bar that draws it)
  if page == pgMenu and not menuOn:
    menuShown = showMenu(["&File"])
    menuOn = true
  menubar:
    menu "&File":
      discard menuItem("&New", "Ctrl+N")
      discard menuItem("&Open...", "Ctrl+O")
      menuSeparator()
      discard menuItem("E&xit")
    menu "&Help":
      discard menuItem("&About")
  case page
  of pgControls, pgMenu, pgDialog:
    group "Buttons":
      row:
        discard button("OK", isDefault = true)
        discard button("Cancel")
        discard button("Disabled", enabled = false)
    group "Text and choices":
      row([90, -1]):
        label "&Name:"
        discard edit(name)
      checkbox("&Agree to the terms", agree)
      row:
        radio("&Small", size, 0)
        radio("&Medium", size, 1)
        radio("&Large", size, 2)
      row([90, -1]):
        label "Level:"
        discard slider(level, 0, 100)
      progress(level / 100)
      discard listbox(["Muscat", "Sohar", "Nizwa", "Sur", "Salalah"], pick, rows = 4)
    if page == pgDialog: dlgOpen = true
    dialog(dlgOpen, "A dialog", 320):
      label "Dialogs are drawn by the kit, over the window."
      row:
        spring()
        discard button("Close", isDefault = true)
    if settled:
      if page == pgControls:
        # (0.99.3: what draws the frames; RETRO_LIVE_GPU_NEED=1: the GPU must)
        note("INFO", "drawn by", gpuDescription())
        # (0.99.56: a foldable's fold as the system says it -- the iPhone Duo of the Simulator, an emulator's)
        let f = foldState()
        note("INFO", "the window", $ui.w & "x" & $ui.h & ", safe " & $ui.safe & ", fold " & $f.posture & " " & $f.hinge &
             (if f.separating: " parting it" else: "") & ", " & $hingeAngle() & " degrees, cameras " & $cameraHoles())
        if getEnv("RETRO_LIVE_FOLD_NEED") == "1":
          note(if isFoldable(): "PASS" else: "FAIL", "a phone that folds")
        if getEnv("RETRO_LIVE_GPU_NEED") == "1":
          note(if drawnWithGpu(): "PASS" else: "FAIL", "drawn by the GPU renderer", gpuDescription())
      save(($page)[2 .. ^1].toLowerAscii)
      if page == pgMenu:
        hideMenu(menuShown)
        menuOn = false
      if page == pgDialog: dlgOpen = false
      next()
  of pgGrid:
    discard grid(cols, 4, cellOf, sel, height = 8)
    if settled:
      save("grid")
      next()
  of pgChart:
    barChart([12.0, 19.0, 7.0, 15.0, 22.0], ["Jan", "Feb", "Mar", "Apr", "May"],
             h = 300)
    if settled:
      save("chart")
      next()
  of pgHtml:
    discard htmlView("<h2>Sales <u>report</u></h2><p>Up <b>12%</b>, costs " &
                     "<span style=\"color:#c00\">down</span>.</p>" &
                     "<table><tr><th>Month</th><th align=right>Sales</th></tr>" &
                     "<tr><td>August</td><td align=right>1,020</td></tr></table>" &
                     "<ul><li>North<li>South</ul>", height = 300)
    if settled:
      save("html")
      next()
  of pgWeb:
    # (the page at the app's own address: its folder served by the engine)
    let ev = webView(webAppUrl("page.html"), key = "live", engine = weSystem, height = 300)
    webIsNative = ev.native
    for m in ev.messages:
      if m == "ready": webReady = true
      elif m == "pong:hello": webRound = true
    if webReady and webAsk < 0: webAsk = webRun("live", "1+2")
    if webReady and not webSent:
      webPost("live", "hello")
      webSent = true
    for r in ev.results:
      if r.id == webAsk:
        webRunOk = r.value == "3"
        if not webRunOk: webNote = "webRun gave " & r.value & r.error
    label "Engine: " & (if ev.native: "the system's" else: "the kit's") &
          "  Title: " & ev.title
    let done = webReady and webRunOk and webRound
    if not webIsNative and pageFrames >= 5:
      let kind = if getEnv("RETRO_LIVE_WEB") == "need": "FAIL" else: "SKIP"
      note(kind, "web", "no browser engine of the system's")
      next()
    # (0.99.35: 45 seconds -- WebView2's first start on a fresh Windows runner took past 25 once)
    elif done or shown > 45.0:
      note(if webReady: "PASS" else: "FAIL", "web page loaded", ev.url)
      note(if webRunOk: "PASS" else: "FAIL", "webRun", webNote)
      note(if webRound: "PASS" else: "FAIL", "webPost and retro.post")
      save("web")
      webClose("live")
      next()
  of pgFrame:
    # (0.99.19: the page drawn in the app's frame -- the engine's pictures, a press given to it;
    # on Android its copies from under the app's picture -- a press there is a real touch, Java's)
    if not (webNativeFrames() or (defined(android) and systemCall("web.frames", "") == "1")):
      note(if getEnv("RETRO_LIVE_WEB") == "need" and defined(linux): "FAIL" else: "SKIP", "web in the frame",
           "no engine that draws in the frame here")
      next()
    else:
      let ev = webView(webAppUrl("frame.html"), key = "frame", engine = weSystem, height = 300,
                       inFrame = true)
      let r = ui.lastRect
      for m in ev.messages:
        if m == "ready": frameReady = true
        elif m == "clicked": frameClicked = true
      var copied = false
      for (name, fact) in frameReportFacts:
        if name == "web in the frame": copied = true
      if frameReady and not frameFed and shown > 1.5 and not defined(android):
        # (a press in the middle of its button, through the kit: the kit gives it to the page)
        let x = r.x + r.w div 2
        let y = r.y + 60
        feedEvent(Event(kind: MouseMoveEvent, x: x, y: y))
        feedEvent(Event(kind: MouseDownEvent, x: x, y: y, button: LeftButton, clicks: 1))
        feedEvent(Event(kind: MouseUpEvent, x: x, y: y, button: LeftButton))
        frameFed = true
      if frameClicked or (defined(android) and frameReady and copied and shown > 3.0) or shown > 20.0:
        const bad = when (defined(macosx) and not defined(ios)) or defined(windows): "WARN" else: "FAIL"
        note(if frameReady: "PASS" else: bad, "web in the frame: the page loaded")
        when defined(android):
          note(if copied: "PASS" else: bad, "web in the frame: its copies drawn by the kit")
        else:
          note(if frameClicked: "PASS" else: bad, "web in the frame: a press given to it")
        save("frame")
        webClose("frame")
        next()
  of pgVideo:
    if not fileExists(videoFile):
      note("SKIP", "video", "no " & videoFile & " here")
      next()
    elif not videoPlaysInWindow():
      note(if getEnv("RETRO_LIVE_VIDEO_NEED") == "1": "FAIL" else: "SKIP", "video",
           "no player of the system's here")
      next()
    else:
      let v = videoView(videoFile, height = 300, autoplay = true, key = "live")
      videoMaxPos = max(videoMaxPos, v.positionMs)
      label "Video: " & $v.positionMs & " of " & $v.durationMs & " ms " & v.error
      if v.error.len > 0 or videoMaxPos >= 800 or shown > 12.0:
        note(if videoMaxPos >= 800 and v.error.len == 0: "PASS" else: "FAIL", "video plays",
             $videoMaxPos & " ms of " & $v.durationMs & (if v.error.len > 0: ": " & v.error else: ""))
        note(if v.durationMs in 1500 .. 2500: "PASS" else: "FAIL", "video length",
             $v.durationMs & " ms (2000)")
        if getEnv("RETRO_DMABUF_VIDEO") == "1":
          note(if dmabufPictures > 0: "PASS" else: "SKIP", "video from dma-bufs",
               if dmabufPictures > 0: $dmabufPictures & " pictures read in place"
               else: "none: the decoder gave its own pictures (no VA-API one, or frames not by OpenGL ES)")
        save("video")
        closeVideo("live")
        next()
  of pgEtc2:
    let s = 32 * pxScale
    if etcPic == nil:
      let b = newBitmap(s, s)
      for y in 0 ..< s:
        for x in 0 ..< s:
          b.px[y * s + x] = 0xFF000000'u32 or uint32(x * 255 div s) shl 16 or uint32(y * 255 div s) shl 8 or
                            uint32(((x div 4 + y div 4) and 1) * 200)
      changed(b)
      etcPic = etc2Of(b)
    fill(rect(0, 100, 200, 100), color(255, 255, 255))
    drawBitmap(rect(16, 116, 32, 32), etcPic)
    if settled:
      let pic = framePicture()
      let want = etc2Pixels(etcPic)
      var worst = 256
      if pic != nil and want.len == s * s and pic.w >= 16 * pxScale + s and pic.h >= 116 * pxScale + s:
        worst = 0
        for y in 0 ..< s:
          for x in 0 ..< s:
            let a = pic.px[(116 * pxScale + y) * pic.w + 16 * pxScale + x]
            for sh in [0, 8, 16]:
              worst = max(worst, abs(int((a shr sh) and 255) - int((want[y * s + x] shr sh) and 255)))
      note(if worst <= 2: "PASS" else: "FAIL", "ETC2 picture",
           (if not drawnWithGpu(): "drawn by the CPU" elif gpuReadsEtc2(): "the GPU's as its blocks (" & gpuDescription() & ")"
            else: "decoded for the GPU (no ETC2 here)") & ", the decoder's pixels (" & $worst & " most apart)")
      if drawnWithGpu():
        note("PASS", "rectangles", if gpuDrawsInstances(): "sent as records, an instance each" else: "sent as corners")
      next()
  of pgDone:
    if not waitingBack: finish()
    else:
      label "Waiting for Back"
      if backPressed():
        try: writeFile(outDir / "back.txt", "Back came, " & $pageFrames & " frames in\n")
        except IOError: discard
        quitApp()
  wakeIn(30)
