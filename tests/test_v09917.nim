## 0.99.17, from Dial 2.13 and Ramsa TV 2.9.0 on Maleoon tablets and from Now Playing: a call into
## the system counted once, the calls inside it named only when slow; a late frame's container
## saying where in its own code the time went; the pictures that failed counted by why; a picture's
## bytes of any kind decoded; Android's alarms' tags kept on the Nim side; a page's first frame
## saying which glyphs were not made ahead, and `warmText`'s made; the textures counted by part; a
## name for a screen reader made only while one is on; numbers and dates written in place.

import std/[os, strutils]
import retroui
import retroui/[picture, imaging, jpeg, frameprof, speedlog, business, offframe]
import retroui/notifyat {.all.}
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let dir = getTempDir() / "retro-v09917-test"
removeDir(dir)
createDir(dir)

proc solid(c: uint32; w = 64; h = 64): Bitmap =
  result = newBitmap(w, h)
  for p in result.px.mitems: p = c
  result.changed()

fakeDriver()
startApp("v0.99.17", W, H)

proc settle(until: proc (): bool; most = 5_000) =
  var waited = 0
  run(2)
  while not until() and waited < most:
    sleep(10)
    waited += 10
    run()
  run(2)

proc pageOf(text, page: string): string =
  ## (the report's lines for `page`)
  let a = text.find("page " & page & " (first shown at ")   # (0.99.23: its time beside it)
  if a < 0: return ""
  let b = text.find("\npage ", a + 1)
  if b < 0: text[a .. ^1] else: text[a ..< b]

# ---- the speed log: a call inside another of the system's counted once (Dial 2.13: each twice) ----

block:
  view = proc () =
    profiled("system: notify"):
      profiled("system: Java.quick"): discard
      profiled("system: Java.slow"): sleep(4)
    label "calls"
  startSpeedLog()
  run(4)
  stopSpeedLog()
  let log = speedLogText()
  if "  system: notify: " notin log: echo log
  check "  system: notify: " in log and "  system: Java.quick: " notin log and
        "  system: Java.slow: " notin log,
        "a call inside another of the system's counted under it, not as a call of its own"
  check "inside them: system: Java.slow: " in log and "inside them: system: Java.quick" notin log,
        "...one inside that was slow named under them; a quick one not"

# ---- a late frame: where in a container's own code its time went (Ramsa TV: "panel tv:home 43.4") ---

block:
  startFrameReport()
  var slow = 2
  view = proc () =
    group "Shelf":
      discard button("Play")
      if slow > 0: sleep(40)
      discard button("Next")
    if slow > 0: dec slow
  run(4)
  let text = frameReportText()
  stopFrameReport()
  let said = "in the page: group Shelf (its longest stretch of the app's own code " in text and
             ", after a control at " in text and ", before a control at " in text
  if not said: echo text
  check said, "a late frame's slowest container: its longest stretch of the app's own code, between which parts"

# ---- the pictures that failed, counted by why (Ramsa TV: 34 found one by one) -------------------------

block:
  let bad = dir / "not-a-picture.png"
  writeFile(bad, "this is not a picture, only words")
  let bad2 = dir / "not-one-either.png"
  writeFile(bad2, "nor is this")
  startFrameReport()
  view = proc () =
    discard pictureBitmap(bad, 32, 32)
    discard pictureBitmap(bad2, 32, 32)
    discard pictureBitmap(dir / "missing.png", 32, 32)
  settle(proc (): bool = picturesFailed() >= 3)
  let said = picturesFailedText()
  echo "    ", said
  check picturesFailed() == 3 and said == "3 -- \"" & failKind(pictureError(bad), bad) & "\": 3",
        "picturesFailedText: how many failed, by why (" & said & ")"
  check ("pictures that failed: " & said) in frameReportText(),
        "...a line of the frame report, with nothing written by the app"
  stopFrameReport()

# ---- a picture's bytes of any kind (Now Playing: sessionArt's bytes, no public decoder) ---------------

block:
  let png = encodePng(solid(0xFF2080C0'u32, 64, 48))
  let b = pictureFromBytes(png)
  check b != nil and b.w == 64 and b.h == 48 and (b.px[0] and 0xFFFFFF'u32) == 0x2080C0'u32,
        "pictureFromBytes: a PNG's bytes"
  let t = pictureFromBytes(png, 16, 16)
  check t != nil and t.w == 16 and t.h == 12, "...no larger than asked, its shape kept"
  let jpg = encodeJpeg(solid(0xFF808080'u32, 400, 200), quality = 90)
  let j = pictureFromBytes(jpg, 100, 100)
  check j != nil and j.w == 100 and j.h == 50, "...a JPEG's, decoded small"
  check pictureFromBytes("not a picture at all, only words") == nil and pictureFromBytes("") == nil,
        "...nil for bytes that are none"

# ---- Android's tags kept on the Nim side (Dial: 48 cancels a minute, each a call into Java) ----------

block:
  removeFile(droidPath())
  droidRead = false
  droidKnown = false
  droidTags.setLen(0)
  check not droidCancel("never-set"), "a tag never set taken away: nothing to do, Java not asked"
  droidSet("tea")
  droidSet("walk")
  check notifyAtTagsKept() == (true, @["tea", "walk"]), "the tags set, kept"
  check droidCancel("tea") and notifyAtTagsKept().tags == @["walk"], "...one taken away: Java asked for it"
  droidFlush()
  discard offFrameWait()
  droidRead = false
  droidKnown = false
  droidTags.setLen(0)
  check notifyAtTagsKept() == (true, @["walk"]), "...kept in a file for the next start"
  removeFile(droidPath())

# ---- a page's first frame: the glyphs not made ahead; `warmText`'s made (Dial: 59 on a page) ---------

block:
  startFrameReport()
  profPage = "Fresh"
  view = proc () =
    text(20, 20, "Quizzical jackdaws vow 7", ui.theme.text, TextStyle(size: 1.73))
  run(3)
  let fresh = pageOf(frameReportText(), "Fresh")
  if "its first frame: glyphs not made ahead " notin fresh: echo fresh
  check "its first frame: glyphs not made ahead " in fresh and "size 1.7" in fresh,
        "a page's first frame: the glyphs it made, by size"
  profPage = "Waiting"
  view = proc () = discard
  warmText(["Warmed ahead of its page"], TextStyle(size: 2.37))
  run(40)
  profPage = "Warm"
  view = proc () =
    text(20, 20, "Warmed ahead of its page", ui.theme.text, TextStyle(size: 2.37))
  run(3)
  let warm = pageOf(frameReportText(), "Warm")
  if warm.len == 0 or "glyphs not made ahead" in warm: echo warm
  check warm.len > 0 and "glyphs not made ahead" notin warm,
        "warmText: its glyphs made while nothing moved, none in the page's first frame"
  stopFrameReport()
  profPage = ""

# ---- what the textures are (Dial: "68 textures", whose?) ---------------------------------------------

block:
  var names: seq[string]
  for (what, n) in drawingTextures(): names.add what
  # (0.99.21: the pages of small pictures among them)
  check names == @["atlases", "pictures (their tiles)", "pages of small pictures", "blurs kept",
                   "blurs' spares", "frame kept"],
        "drawingTextures: the drawing's textures by part"

# ---- a name for a screen reader made only while one is on --------------------------------------------

block:
  var made = 0
  proc named(): string =
    inc made
    "Line 1: price"
  view = proc () =
    accessName(named())
    discard button("x")
  run(3)
  check not accessOn and made == 0, "accessName: its name not made without a screen reader"

# ---- numbers and dates written in place ------------------------------------------------------------

block:
  var s = "Total: "
  s.addNumber(-1234567.891, 1)
  s.add ", "
  s.addNumber(-0.001)
  s.add ", "
  s.addNumber(12, 0, thousands = false)
  check s == "Total: -1,234,567.9, 0.00, 12", "addNumber: formatNumber's text, added in place (" & s & ")"
  let d = date(2026, 3, 7)
  var t = "due "
  t.addDate(d)
  check t == "due " & $d and $d != "", "addDate: the date as `$` writes it, added in place"

removeDir(dir)
echo "v0.99.17: ", passed, " checks passed"
