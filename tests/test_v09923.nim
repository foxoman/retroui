## 0.99.23: what Dial's, Now Playing's and Ramsa TV's reports asked, and a rectangle a record.
## The driver's `nodialog` (Ramsa TV's New Block dialog open at every start); the frame report's
## glyphs not made ahead named by their letters, its pages with their first frame's time, a refresh
## rate guessed from the frames' pace called a guess and kept -- a change only as the system says
## it; Vulkan's memory the kit asked for, said beside the memory no one is named for; and the
## rectangles sent as records of 64 bytes, drawn as instances, the same pixels as four corners.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, json]
import retroui
import retroui/[frameprof, gpubackend, memwatch, drive, vulkan]
import retroui/uirelays/screen
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

proc pageOf(text, page: string): string =
  ## (the report's lines for `page`)
  let a = text.find("page " & page & " (first shown at ")
  if a < 0: return ""
  let b = text.find("\npage ", a + 1)
  if b < 0: text[a .. ^1] else: text[a ..< b]

# ---- a record: what four corners held, in 64 bytes ---------------------------------------------------

block:
  check sizeof(Inst) == 64 and sizeof(Vtx) == 40, "a rectangle a record of 64 bytes, not four corners of 40"
  let r = Inst(x0: 1, y0: 2, x1: 30, y1: 40, u0: 0.25, v0: 0.5, u1: 0.75, v1: 1, top: [1'u8, 2, 3, 4],
               foot: [5'u8, 6, 7, 8], mode: [9'u8, 0, 0, 0], shape: [1'f32, 2, 3, 4])
  var v: seq[Vtx]
  v.addCorners(r)
  check v.len == 4 and v[0].x == 1 and v[0].y == 2 and v[1].x == 30 and v[2].y == 40 and v[3].x == 1 and
        v[0].col == r.top and v[1].col == r.top and v[2].col == r.foot and v[3].col == r.foot and
        v[2].u == 0.75 and v[2].v == 1 and v[0].shape == r.shape,
        "...its corners again, as `draw` takes them: top left, top right, foot right, foot left"

fakeDriver()
startApp("v0.99.23", W, H)

# ---- the report: the letters a first frame made, the page's first time, a guessed rate ---------------

block:
  startFrameReport()
  profPage = "Letters"
  view = proc () =
    text(20, 20, "ON%", ui.theme.text, style(size = 2.3))
  run(3)
  let page = pageOf(frameReportText(), "Letters")
  if "'O'" notin page: echo page
  check "glyphs not made ahead " in page and "'O'" in page and "'N'" in page and "'%'" in page,
        "a first frame's glyphs not made ahead named by their letters ('O','N','%')"
  check page.startsWith("page Letters (first shown at "), "...its page with its first frame's time"
  stopFrameReport()
  profPage = ""

block:
  # (Xvfb: the frames' pace guessed anew -- 60, 50, 48 -- is no screen's change)
  view = proc () = discard
  startFrameReport()
  for hz in [60, 60, 50, 50, 48, 48]:
    profFrameBegin()
    profScreen(0, hz)
    profFrameEnd()
  check refreshChangesText() == "" and not refreshTold(),
        "a rate guessed anew from the frames' pace: no change said, none told by the system"
  let pages = frameReport()
  var counted = 0
  for p in pages:
    for st in FrameDoing:
      if p.counts[st].frames > 0: counted = p.counts[st].refreshHz
  check counted == 60, "...the frames counted late or not by the first guess, kept (" & $counted & " Hz)"
  check "guessed from the frames' pace" in frameReportText(), "...and the report says it is a guess"
  stopFrameReport()

# ---- the driver: no dialog open -----------------------------------------------------------------------

block:
  var open = true
  var said = ""
  view = proc () =
    if beginDialog(open, "New Block", 300):
      label "Its name"
      endDialog()
  run(2)
  driveAsk("""{"cmd":"nodialog"}""", proc (answer: string) = said = answer)
  var guard = 0
  while said.len == 0 and guard < 20:
    run(1)
    inc guard
  let j = parseJson(said)
  check not j["ok"].getBool and "New Block" in j["error"].getStr,
        "nodialog: a dialog open at rest fails, named (" & j["error"].getStr & ")"
  open = false
  said = ""
  run(2)
  driveAsk("""{"cmd":"nodialog"}""", proc (answer: string) = said = answer)
  guard = 0
  while said.len == 0 and guard < 20:
    run(1)
    inc guard
  check said.len > 0 and parseJson(said)["ok"].getBool, "...none open: it passes"

# ---- Vulkan: the rectangles as records, the same pixels; the memory the kit asked for ----------------

if not vulkanReady():
  echo "  (no Vulkan here: its records and memory not checked -- ", vulkanError(), ")"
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
  view = proc () =
    fill(rect(0, 0, W, H), color(250, 250, 248))
    for i in 0 ..< 40:
      fill(rect(10 + (i mod 8) * 36, 10 + (i div 8) * 30, 30, 22), color(uint8(i * 6), 90, uint8(250 - i * 5)))
    roundRect(rect(20, 170, 200, 60), 14, color(40, 120, 220))
    label "Rows as records"
  setGpuApis([gaVulkan])
  setGpuMode(gmGpu)
  invalidate()
  run(3)
  check drawnWithGpu() and gpuApi() == gaVulkan and gpuDrawsInstances(),
        "Vulkan draws a rectangle a record (" & gpuDescription() & ")"
  let records = gpuSnapshot()
  let facts = memoryFacts()
  var kitVk = ""
  for (k, v) in facts:
    if k == "Vulkan memory the kit allocated (vkAllocateMemory)": kitVk = v
  check kitVk.len > 0 and not kitVk.startsWith("0.0 MB") and gpuMemoryAsked != nil and gpuMemoryAsked() > 0,
        "the device memory the kit asked Vulkan for, said in the memory's facts (" & kitVk & ")"
  setGpuMode(gmCpu)
  putEnv("RETRO_INSTANCING", "0")
  setGpuMode(gmGpu)
  invalidate()
  run(3)
  check drawnWithGpu() and not gpuDrawsInstances(), "$RETRO_INSTANCING=0: four corners a rectangle, as before"
  let corners = gpuSnapshot()
  var differ = 0
  for i in 0 ..< min(records.len, corners.len):
    if records[i] != corners[i]: inc differ
  check records.len == W * H and corners.len == W * H and differ == 0,
        "...the same pixels as the records drew (" & $differ & " differ)"
  delEnv("RETRO_INSTANCING")
  setGpuMode(gmCpu)

echo "test_v09923: ", passed, " checks passed"
