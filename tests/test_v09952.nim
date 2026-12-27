## What 0.99.52 brought, beside retro_geckoview (tests/test_gecko.nim) and the touches that go straight to a
## system's view (tests/test_under.nim): a Photoshop document saved as it was opened; ...
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, sequtils]
import retroui, retroui/uirelays/input
import retroui/[photo, photofiles, photosave, photowidgets, vulkan, mobile, extras, morecontrols, business]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let tmp = getTempDir() / ("retro-v09952-" & $getCurrentProcessId())
createDir(tmp)

# ---- a Photoshop document not changed is saved as the same file ---------------------------------------------------
block:
  # (one with a part no program here knows: another's own data, lost if the file were written anew)
  let d = newDoc(64, 48, 0xFFFFFFFF'u32)
  let L = d.addLayer("Dot")
  for y in 10 ..< 30:
    for x in 10 ..< 30: L.px[y * 64 + x] = 0xFF2040C0'u32
  d.markAll()
  let first = tmp / "a.psd"
  d.savePsd(first)
  var bytes = readFile(first)
  # (an image resource of its own, id 4000, put first in their section)
  let at = 26 + 4 + (ord(bytes[26]) shl 24 or ord(bytes[27]) shl 16 or ord(bytes[28]) shl 8 or ord(bytes[29]))
  let had = ord(bytes[at]) shl 24 or ord(bytes[at + 1]) shl 16 or ord(bytes[at + 2]) shl 8 or ord(bytes[at + 3])
  let own = "8BIM\x0F\xA0\0\0\0\0\0\x06secret"
  let now = had + own.len
  bytes = bytes[0 ..< at] & chr((now shr 24) and 255) & chr((now shr 16) and 255) & chr((now shr 8) and 255) &
          chr(now and 255) & own & bytes[at + 4 .. ^1]
  writeFile(first, bytes)
  let o = loadPsd(first)
  o.savePsd(tmp / "b.psd")
  check readFile(tmp / "b.psd") == bytes, "opened and saved: the same bytes, what is not known here with them"
  var job = prepareSave(o, tmp / "c.psd", ExportOptions(format: efPsd))
  runSave(job)
  check job.error.len == 0 and readFile(tmp / "c.psd") == bytes, "... in the background too"
  o.savePsd(first)
  check readFile(first) == bytes, "... and over itself"
  o.beginStep("Fill")
  o.touch(o.layers[1], o.bounds)
  o.layers[1].px[0] = 0xFF00FF00'u32
  o.markDirty(rect(0, 0, 1, 1))
  o.endStep()
  check o.modified and o.sameFile() == "", "changed: not that file any more"
  o.savePsd(tmp / "d.psd")
  o.modified = false                       # (as the app says once it is saved)
  check readFile(tmp / "d.psd") != bytes, "... and saved as it is now"
  o.savePsd(tmp / "e.psd")
  check readFile(tmp / "e.psd") != bytes and loadPsd(tmp / "e.psd").layers[1].px[0] == 0xFF00FF00'u32,
        "saved again under another name: still as it is now, not the file it was opened from"
  let p = loadPsd(first)
  writeFile(first, "another program's")
  p.savePsd(tmp / "f.psd")
  check loadPsd(tmp / "f.psd").layers.len == 2, "the file changed by another program meanwhile: written from the document"

# ---- two presses bring back the usual value; a slider row's value typed ------------------------------------------------
for look in [lookClassic, lookGlass, lookHarmony, lookLumen]:
  uiLook = look
  fakeDriver()
  startApp("v09952", W, H)
  var level, pan, band, eq = 60
  var sr, kr, vr, rr: Rect
  view = proc () =
    slider(level, 0, 100, w = 200, usual = 25)
    sr = ui.lastRect
    discard knob(pan, 0, 100, usual = 50)
    kr = ui.lastRect
    discard vslider(eq, -12, 90, h = 100, usual = 0)
    vr = ui.lastRect
    settingSlider("Brightness", band, 0, 100, suffix = "%", usual = 80)
    rr = ui.lastRect
  run(3)
  click(sr, dx = sr.w - 20)
  check level > 80, $look & ": a press on the slider: there"
  click(sr, dx = sr.w - 20, clicks = 2)
  check level == 25, "... two quick ones: its usual value"
  click(kr, dx = kr.w div 2, dy = 10, clicks = 2)
  check pan == 50, "... a knob's"
  click(vr, dx = vr.w div 2, dy = 20, clicks = 2)
  check eq == 0, "... a standing slider's"
  # the row's value: pressed, typed; Enter takes it, Esc leaves it, and so does a press elsewhere
  let at = rect(rr.x + rr.w - dp(34), rr.y + rr.h div 2 - 4, 10, 8)
  click(at, dx = 4)
  typeText("35")
  run(2)
  check band == 35, "the value of a slider's row pressed and typed"
  key(KeyEnter)
  run(2)
  typeText("9")
  run(2)
  check band == 35, "... Enter ends it"
  click(at, dx = 4)
  typeText("70")
  run(1)
  check band == 70, "... typed again, the number there selected"
  key(KeyEsc)
  run(2)
  check band == 35, "... Esc: the value it had"
  click(at, dx = 4)
  typeText("400")
  run(1)
  click(sr, dx = 30)
  run(2)
  check band == 40, "... kept in its range, a press elsewhere takes it"

# ---- buttons: an icon's words as large as the others', a disabled accent gray ------------------------------------------
proc darkest(r: Rect): tuple[w, n: int; blue: int] =
  ## (how wide what is dark on `r` is, how many such pixels; the most blue over red of any)
  var (x0, x1) = (high(int), -1)
  for y in max(0, r.y) ..< min(H, r.y + r.h):
    for x in max(0, r.x) ..< min(W, r.x + r.w):
      let c = px(x, y)
      let (rr, gg, bb) = (int(c shr 16) and 255, int(c shr 8) and 255, int(c) and 255)
      result.blue = max(result.blue, bb - rr)
      if rr + gg + bb < 300:
        x0 = min(x0, x)
        x1 = max(x1, x)
        inc result.n
  result.w = x1 - x0 + 1

for look in [lookGlass, lookHarmony, lookClassic]:
  uiLook = look
  fakeDriver()
  startApp("v09952", W, H)
  var on, off: Rect
  view = proc () =
    discard button("Save", w = 120, accent = true)
    on = ui.lastRect
    discard button("Save", w = 120, accent = true, enabled = false)
    off = ui.lastRect
  run(3)
  if look != lookClassic: check darkest(on).blue > 90, $look & ": an accent button is in the accent"
  check darkest(off).blue < 40, $look & ": ... and gray when it is disabled (" & $darkest(off).blue & ")"

# ---- a check box dragged down a table whose rows went away meanwhile -----------------------------------------------------
block:
  uiLook = lookClassic
  fakeDriver()
  startApp("v09952", W, H)
  var rows = newSeqWith(17, @["0", "x"])
  var sel = 0
  var at: Rect
  let cols = [Column(title: "On", width: 40, kind: ckCheck, editable: true), Column(title: "Name", width: 100)]
  view = proc () =
    var cs = @cols
    let ev = grid(cs, rows.len, proc (r, c: int): string = rows[r][c], sel, height = 20)
    at = ui.lastRect
    if ev.edited: rows[ev.row][ev.col] = ev.text
  run(3)
  let rowH = (at.h - 24) div 20
  down(at.x + 20, at.y + 24 + 15 * rowH)
  run(2)
  let ticked = rows.countIt(it[0] == "1")
  rows.setLen(5)
  move(at.x + 20, at.y + 24 + 2 * rowH)
  run(6)
  up(at.x + 20, at.y + 24 + 2 * rowH)
  run(2)
  check ticked == 1 and rows.len == 5, "rows gone while a check box is dragged down them: no row past the last is asked for"

# ---- a finger's swipe that starts on a control in a page (Naqra's): up or down it scrolls, across it is the control's ------
block:
  proc fdown(x, y: int) =
    queue.add Event(kind: MouseMoveEvent, x: x, y: y, fromFinger: true)
    queue.add Event(kind: MouseDownEvent, x: x, y: y, button: LeftButton, clicks: 1, fromFinger: true)
  proc fmove(x, y: int) = queue.add Event(kind: MouseMoveEvent, x: x, y: y, fromFinger: true)
  proc fup(x, y: int) = queue.add Event(kind: MouseUpEvent, x: x, y: y, button: LeftButton, fromFinger: true)
  proc swipe(x0, y0, x1, y1: int; steps = 10; rest = 0) =
    fdown(x0, y0)
    run()
    if rest > 0:
      ticks += rest
      run(2)
    for k in 1 .. steps:
      fmove(x0 + (x1 - x0) * k div steps, y0 + (y1 - y0) * k div steps)
      run()
    fup(x1, y1)
    run(3)
    ticks += 1000                          # (the next press is no double one)
    run()
  type Part = object
    name: string
    x, y: float                            # (where on it the finger goes down: parts of its place)
    draw: proc ()
    value: proc (): string
    tapSets: bool
  var level, band, lo, hi, on, num, scrub, stars, cover, grad: int
  var levels: seq[int]
  var blend: array[4, int]
  var flag, flag2: bool
  var real: float
  var slid: int
  let covers = [newBitmap(8, 8), newBitmap(8, 8), newBitmap(8, 8)]
  proc start() =
    (level, band, lo, hi, scrub, stars, cover, grad, slid) = (20, 20, 20, 60, 20, 1, 1, 20, 0)
    levels = @[20, 200]
    blend = [10, 10, 240, 240]
    flag = false
    flag2 = false
    real = 20
  let parts = [
    Part(name: "slider", x: 0.5, y: 0.5, draw: (proc () = slider(level, 0, 100)), value: (proc (): string = $level), tapSets: true),
    Part(name: "settingSlider", x: 0.62, y: 0.5, draw: (proc () = settingSlider("Loud", band, 0, 100, suffix = "%")),
         value: (proc (): string = $band), tapSets: true),
    Part(name: "rangeSlider", x: 0.75, y: 0.5, draw: (proc () = discard rangeSlider(lo, hi, 0, 100)),
         value: (proc (): string = $lo & "-" & $hi), tapSets: true),
    Part(name: "toggle", x: 0.1, y: 0.5, draw: (proc () = toggle("Lit", flag)), value: (proc (): string = $flag), tapSets: true),
    Part(name: "dragNumber", x: 0.5, y: 0.5, draw: (proc () = dragNumber(real, 1.0, 0, 1000, w = 160)), value: (proc (): string = $real)),
    Part(name: "scrubLabel", x: 0.5, y: 0.5, draw: (proc () = scrubLabel("Opacity of it", scrub, 0, 100)), value: (proc (): string = $scrub)),
    Part(name: "ratingStars", x: 0.7, y: 0.5, draw: (proc () = ratingStars(stars)), value: (proc (): string = $stars), tapSets: true),
    Part(name: "slideToConfirm", x: 0.08, y: 0.5, draw: (proc () = (if slideToConfirm("Slide to pay"): inc slid)), value: (proc (): string = $slid)),
    Part(name: "coverFlow", x: 0.5, y: 0.3, draw: (proc () = discard coverFlow(covers, cover, h = 160)), value: (proc (): string = $cover)),
    Part(name: "gradientSlider", x: 0.5, y: 0.4, draw: (proc () = gradientSlider(grad, 100, 200, proc (t: float): uint32 = 0xFF000000'u32)),
         value: (proc (): string = $grad), tapSets: true),
    Part(name: "levelSlider", x: 0.5, y: 0.5, draw: (proc () = discard levelSlider(levels, 200)), value: (proc (): string = $levels), tapSets: true),
    Part(name: "blendRange", x: 0.5, y: 0.7, draw: (proc () = discard blendRange("b", blend, 200)), value: (proc (): string = $blend), tapSets: true)]
  let wasSmooth = smoothScrolling
  smoothScrolling = false
  for look in UiLook:
    uiLook = look
    fakeDriver()
    startApp("v09952", W, H)
    ui.touch = true
    for p in parts:
      var at: Rect
      start()
      let key = p.name & $look
      view = proc () =
        scrollPage(key):
          for i in 0 ..< 6: label "Row " & $i
          p.draw()
          at = ui.lastRect
          for i in 0 ..< 60: label "After " & $i
      run(4)
      let (x, y) = (at.x + int(float(at.w) * p.x), at.y + int(float(at.h) * p.y))
      let (y0, v0) = (at.y, p.value())
      let dx = if p.name == "slideToConfirm": at.w elif p.name == "toggle": 60 else: -60
      template same(what: string) = check(p.value() == v0, $look & ", " & p.name & ": " & what & " (" & v0 & ", " & p.value() & ")")
      swipe(x, y, x + 6, y - 90)
      same("a swipe up from it leaves its value")
      check at.y < y0 - 60, "... and scrolls the page (" & $y0 & " to " & $at.y & ")"
      swipe(x, 200, x, 330)                # (back to the top, from beside or on it)
      swipe(x, 200, x, 330)
      check at.y == y0, "... back at the top"
      start()
      run()
      swipe(x, y, x, y - 90, steps = 1)
      same("a quick one, all in one step, as well")
      swipe(x, 200, x, 400)
      start()
      run()
      check at.y == y0, "... and back"
      swipe(x, y, x + dx, y - 14)
      check p.value() != v0, "... across, it is the control's (" & v0 & ", " & p.value() & ")"
      check at.y == y0, "... and the page is still"
      start()
      run(2)
      swipe(x, y, x + dx, y + 10, rest = 700)
      check p.value() != v0 and at.y == y0, "... held still a while first, too"
      start()
      run(2)
      if p.tapSets:
        fdown(x, y)
        run(2)
        fup(x, y)
        run(2)
        ticks += 1000
        check p.value() != v0, "... a tap sets it (" & v0 & ", " & p.value() & ")"
    # a standing slider: up and down are its own, across the page's
    var eq = 0
    var at: Rect
    view = proc () =
      scrollPage("eq" & $look):
        for i in 0 ..< 3: label "Row " & $i
        discard vslider(eq, -50, 50, h = 160)
        at = ui.lastRect
        for i in 0 ..< 60: label "After " & $i
    run(4)
    let (x, y, y0) = (at.x + at.w div 2, at.y + at.h div 2, at.y)
    swipe(x, y, x + 90, y + 5)
    check eq == 0, $look & ", vslider: a swipe across it leaves its value"
    swipe(x, y, x + 3, y - 50)
    check eq > 20 and at.y == y0, "... up, it is the control's (" & $eq & ")"
    # the mouse as ever: at once, whichever way it goes
    start()
    view = proc () =
      scrollPage("mouse" & $look):
        for i in 0 ..< 3: label "Row " & $i
        slider(level, 0, 100)
        at = ui.lastRect
        for i in 0 ..< 60: label "After " & $i
    run(4)
    ui.touch = false
    down(at.x + at.w div 2, at.y + 8)
    run()
    check level in 45 .. 55, "... a mouse's press sets a slider at once (" & $level & ")"
    move(at.x + at.w * 3 div 4, at.y - 60)
    run()
    check level in 70 .. 80, "... and leads it wherever it goes (" & $level & ")"
    up(at.x + at.w * 3 div 4, at.y - 60)
    run(2)
  # a finger that stops a page on its way sets nothing: it only stops it
  uiLook = lookHarmony
  smoothScrolling = true
  ui.touch = true
  var many: array[40, int]
  view = proc () =
    scrollPage("flying"):
      for i in 0 ..< many.len: slider(many[i], 0, 100)
  run(4)
  fdown(200, 400)
  run()
  for k in 1 .. 6:
    ticks += 16
    fmove(200, 400 - k * 40)
    run()
  fup(200, 160)
  run(3)
  check many.allIt(it == 0), "a page of sliders flicked: none of them moved"
  fdown(200, 200)
  run()
  fup(200, 200)
  run(2)
  check many.allIt(it == 0), "... the finger that stops it sets none"
  ticks += 1000
  run(20)
  fdown(200, 200)
  run()
  fup(200, 200)
  run(2)
  check many.countIt(it > 0) == 1, "... the next tap does (" & $many & ")"
  ui.touch = false
  smoothScrolling = wasSmooth
  uiLook = lookClassic

# ---- a software Vulkan known by its name -------------------------------------------------------------------------------
check softDevice("SwiftShader Device (Subzero)") and softDevice("llvmpipe (LLVM 17.0.6, 256 bits)") and
      not softDevice("Mali-G78") and not softDevice("Maleoon 910"), "a Vulkan of the processor's, whatever it calls itself"

removeDir(tmp)
echo "0.99.52: ", passed, " checks passed"
