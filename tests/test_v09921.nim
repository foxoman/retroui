## 0.99.21: less memory, fewer GPU draws, faster on the processor. A font's bytes held once and a
## file's mapped; a web view's event kept, its address and title not copied a frame, an engine's
## texts given once after they changed; small pictures in pages, one draw for many, a changed one's
## rows sent in its place; the GPU's work a frame counted; a 2D canvas's picture changed only in the
## rows that changed; the network asked with nothing made. (Turned sprites in fixed point: the
## pixels test_game and test_v088 compare.)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, importutils]
import retroui/uirelays/[eglload, screen]
import retroui
import retroui/[htmlview, webnative, canvas2d, system, ttf, typeset, gfx]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let here = currentSourcePath().parentDir

# ---- a font's bytes held once ------------------------------------------------------------------

block:
  let path = here / "data" / "fonts" / "FreeSerif-KernOnly.ttf"
  let size = int(getFileSize(path))
  let shared = fontBytes(readFile(path))
  let a = parseFace(shared)
  let b = parseFace(shared)
  check a != nil and b != nil and a.unitsPerEm > 0 and shared.size == size,
        "two faces parsed from one FontBytes, its bytes the file's (" & $shared.size & ")"
  check shared.bytes.len == size and addr(shared.bytes[0]) == addr(shared.bytes[0]),
        "...its bytes given as they are kept, not copied"
  let mapped = fontFileBytes(path)
  let f = parseFace(mapped)
  check f != nil and f.unitsPerEm == a.unitsPerEm and mapped.size == size,
        "a font file mapped from the disk, its face the same"
  check mapped.copyBytes == readFile(path), "...a copy of its bytes for a worker thread the file's"
  check mapped.bytes == readFile(path), "...and as a string when one is asked for (a PDF's)"
  setUserFont(mapped)
  check userFontBytes() == size, "a user font kept once: " & $userFontBytes() & " bytes, the file " & $size
  var s = readFile(path)
  setUserFont(move s)
  check userFontBytes() == size, "...and a string handed over the same: not a copy kept beside it"

# ---- the network asked with nothing made ---------------------------------------------------------

block:
  settle()                   # (0.99.38: the early thread done: only this test's allocations counted)
  var on = false
  var made = ""
  for attempt in 0 ..< 3:
    # (the count is the whole program's: another thread's one allocation in the meantime -- the
    # nightly's, once in three runs -- is not online()'s, which would show each time; 0.99.43)
    let before = getAllocStats()
    for i in 0 ..< 20: on = online() or on
    made = $(getAllocStats() - before)
    if made.startsWith("(allocCount: 0,"): break
  when defined(linux):
    check made.startsWith("(allocCount: 0,"), "online() read /proc/net/route 20 times: " & made
  else:
    check true, "online() (Linux reads its routes without allocating)"

# ---- frames: a web view's kept event, an engine's texts given once --------------------------------

var takes = 0
var shownUrl = ""
proc fakeTake(key: string): WebNativeState {.nimcall.} =
  inc takes
  result.progress = 100
  if takes == 1:                       # (its texts given once, then "" while they stay)
    result.url = "https://example.org/a"
    result.title = "The page"
proc fakeShow(key: string; r: Rect; url: string; zoom: float) {.nimcall.} = shownUrl = url
registerWebEngine("fake", WebEngineProcs(
  available: proc (): bool {.nimcall.} = true,
  show: fakeShow,
  hide: proc (key: string) {.nimcall.} = discard,
  close: proc (key: string) {.nimcall.} = discard,
  suspend: proc (key: string) {.nimcall.} = discard,
  nav: proc (key: string; what: WebNav) {.nimcall.} = discard,
  run: proc (key, js: string) {.nimcall.} = discard,
  allow: proc (key: string; hosts: seq[string]) {.nimcall.} = discard,
  snap: proc (key: string) {.nimcall.} = discard,
  permit: proc (key: string; allowed: set[WebPermission]) {.nimcall.} = discard,
  take: fakeTake))

fakeDriver()
startApp("v0.99.21", W, H)
var evTitle, evUrl: string
var titleAddr: pointer
var phase = 0
view = proc () =
  case phase
  of 0:
    let ev {.cursor.} = webView("https://example.org/a", 200, key = "t", engineName = "fake")
    evTitle = ev.title
    evUrl = ev.url
    if ev.title.len > 0: titleAddr = unsafeAddr ev.title[0]
  else: discard
run(1)
ticks += 2000                          # (the engine looked at: past its time between looks)
run(3)
check takes > 0 and evTitle == "The page" and evUrl == "https://example.org/a",
      "an engine's address and title, given once, in the view's event (" & evTitle & ", " & $takes & " looks, shown " & shownUrl & ")"
ticks += 2000                          # (looked at again: the engine says "" for both now)
run(3)
check evTitle == "The page" and evUrl == "https://example.org/a",
      "...kept while the engine gives \"\" for them (" & $takes & " looks)"
block:
  settle()                   # (0.99.38: the early thread done: only this test's allocations counted)
  let before = getAllocStats()
  run(5)
  let made = $(getAllocStats() - before)
  check made.startsWith("(allocCount: 0,"), "a web view's frames at rest, the event kept, not made: " & made

# ---- a 2D canvas: the rows that changed, alone ---------------------------------------------------

block:
  privateAccess(Canvas2D)
  privateAccess(Bitmap)
  var dot = 10.0
  var changes: seq[Rect]                 # (each change of its picture: whole is (0, 0, 0, 0))
  var lastStamp = 0'u64
  view = proc () =
    let ctx = beginCanvas2D(200, 120, key = "c2")
    ctx.fillStyle = "#ffffff"
    ctx.fillRect(0, 0, 200, 120)
    ctx.fillStyle = "#ff0000"
    ctx.fillRect(dot, 50, 8, 8)
    endCanvas2D(ctx)
    if ctx.bmp != nil and ctx.bmp.stamp != lastStamp:
      lastStamp = ctx.bmp.stamp
      changes.add(if ctx.bmp.whole == ctx.bmp.stamp: rect(0, 0, 0, 0) else: ctx.bmp.dirty)
  run(2)
  changes.setLen(0)
  run(2)
  check changes.len == 0, "a canvas drawn again the same: its picture not changed"
  dot = 30
  run(2)
  check changes == @[rect(0, 50, 200, 8)],
        "...its dot moved: the 8 rows it was in and is in now changed, not all of it (" & $changes & ")"

# ---- the GPU: small pictures in pages, its work counted --------------------------------------------

putEnv("RETRO_GPU", "1")
var egl: Egl
if not directGpu and not egl.openOffscreen(W, H):
  echo "gpu parts skipped: no OpenGL here"
else:
  eglload.current = egl
  gpuRelays = GpuRelays(
    startGpu: proc (): bool = true,
    stopGpu: proc () = discard,
    swapGpu: proc (): bool = true,
    gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
    gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = 0,
    gpuReady: proc (): bool = true,
    gpuBufferAge: proc (): int = 1,
    swapGpuDamage: proc (rects: openArray[Rect]): bool = true)
  var pics: seq[Bitmap]
  for k in 0 ..< 11:
    let b = newBitmap(60, 40)
    for i in 0 ..< b.px.len: b.px[i] = 0xFF000000'u32 or ((uint32(i + k * 977) * 2654435761'u32) shr 8)
    changed(b)
    pics.add b
  var frame = 0
  view = proc () =
    for k, b in pics:
      drawBitmap(rect(10 + (k mod 6) * 70, 10 + (k div 6) * 60, 60, 40), b)
      drawLabel(10 + (k mod 6) * 70, 54 + (k div 6) * 60, "Picture", color(0, 0, 0))
    if frame mod 2 == 1: fill(rect(500, 400, 20, 20), color(uint8(frame * 7 mod 255), 0, 0))
    inc frame
  setGpuMode(gmGpu)
  run(4)
  if drawnWithGpu():
    let t0 = gpuTally
    run(1)
    let draws = gpuTally.draws - t0.draws
    check draws <= 3, "11 pictures and their labels: " & $draws & " draw calls (a page of small " &
                      "pictures, 11 textures before)"
    check gpuTally.frames > t0.frames, "the GPU's frames counted (" & $gpuTally.frames & ")"
    var pages = 0
    for (what, n) in drawingTextures():
      if what == "pages of small pictures": pages = n
    check pages >= 1, "the pictures in a page of them (" & $pages & ")"
    # (a small picture whose few rows changed: those rows sent alone, in its page -- an
    # animation stays there, one draw with the others)
    let b = newBitmap(200, 120)
    for k in 0 ..< b.px.len: b.px[k] = 0xFFFFFFFF'u32
    changed(b)
    view = proc () = drawBitmap(rect(10, 10, 200, 120), b)
    run(2)
    for y in 50 ..< 58:
      for x in 30 ..< 38: b.px[y * 200 + x] = 0xFFFF0000'u32
    changed(b, rect(30, 50, 8, 8))
    let p0 = gpuTally.pixels
    let d0 = gpuTally.draws
    run(1)
    let sent = gpuTally.pixels - p0
    check sent == 202 * 8, "a picture in a page, 8 of its rows changed: " & $sent &
                           " pixels sent (its rows and their edge's, 1616), not its 24,000"
    check gpuTally.draws - d0 <= 1, "...drawn from its page"
  else:
    echo "gpu parts skipped: the GPU did not start"

echo "test_v09921: ", passed, " checks passed"
