## What 0.99.54 brought: every place a pen was at between two frames and its side's buttons (Daftar), a keyboard's
## field for a person's name (Naqra), a swipe back from the first page left to Android, a picker opened with its list
## holding the keys, zip and deflate from a thread.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, tables]
import retroui, retroui/[zip, pages, filewidgets, business, gfx, imaging, jpeg, mime, appcheck, markdown, memwatch], retroui/uirelays/[input]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("0.99.54", W, H)

# ---- a stroke with every place the pen was at -----------------------------------------------------------------------
block:
  var way: seq[PointerPlace]
  var button = -1
  var rest = false
  view = proc () =
    if ui.mouseMoved or ui.pressed or rest: way = pointerPath()
    button = ui.penButton
  proc pen(kind: EventKind; x, y: int; pressure: float; held = 0; us = 0'i64) =
    queue.add Event(kind: kind, x: x, y: y, button: LeftButton, clicks: 1, pen: true, fromMouse: true,
                    pressure: pressure.float32, penButton: held.int8, moveUs: us)
  run(2)
  pen(MouseMoveEvent, 90, 90, 0)
  pen(MouseDownEvent, 100, 100, 0.25)
  run()
  check way.len == 1 and way[0].x == 100 and way[0].pressure == 0.25, "a stroke begins where the pen came down"
  for i in 1 .. 4: pen(MouseMoveEvent, 100 + i * 10, 100 + i * i, 0.25 + i.float / 10, us = 1000 + i)
  run()
  check way.len == 4 and way[0].x == 110 and way[2].y == 109 and way[3].x == 140,
        "four places between two frames: all four, in their order (" & $way.len & ")"
  check abs(way[0].pressure - 0.35) < 0.001 and abs(way[3].pressure - 0.65) < 0.001 and way[1].us == 1002,
        "... how hard at each, and when"
  check ui.mx == 140, "... `ui.mx` the last"
  rest = true
  run()
  rest = false
  check way.len == 1 and way[0].x == 140, "at rest: where it is"
  pen(MouseMoveEvent, 150, 120, 0.5, held = 1)
  run()
  check button == 1, "the button on its side held"
  pen(MouseMoveEvent, 151, 120, 0.5, held = 2)
  run()
  check button == 2, "... the other"
  pen(MouseUpEvent, 151, 120, 0)
  run()
  check button == 0, "... none"
  # a mouse's stroke has its places too, pressed all the way
  queue.add Event(kind: MouseDownEvent, x: 10, y: 10, button: LeftButton, clicks: 1)
  run()
  for x in [20, 30]: queue.add Event(kind: MouseMoveEvent, x: x, y: 10)
  run()
  check way.len == 2 and way[0].x == 20 and way[1].pressure == 1, "a mouse's too"
  queue.add Event(kind: MouseUpEvent, x: 30, y: 10, button: LeftButton)
  run()

# ---- a swipe back from the first page: Android's -----------------------------------------------------------------------
block:
  var pages = initPages("home")
  var dirty, asks, box, esc = false
  view = proc () =
    pageView(pages): label pages.page
    closeGuard(dirty, "Letter")
    if asks and backPressed(): cancelClose()
    if esc and keyHit(KeyEsc): discard
    dialog(box, "Box", 200): label "in it"
  run(2)
  check not backPreview(), "Back is the app's until it says otherwise"
  setBackPreview()
  run(2)
  check backPreview(), "at the first page, nothing asked for: Android's (`setBackPreview`)"
  pages.push "letter"
  run(2)
  check not backPreview(), "a page to go back to: the app's"
  pages.pop()
  run(2)
  for (what, on) in [("a letter not saved", addr dirty), ("the app asks `backPressed`", addr asks),
                     ("a dialog open", addr box), ("Esc asked for", addr esc)]:
    on[] = true
    run(3)
    check not backPreview(), what & ": the app's"
    on[] = false
    run(3)
    check backPreview(), "... and Android's again"
  setBackPreview(false)
  run(2)
  check not backPreview(), "off: the app's"

# ---- a picker opens with the keys in its list, however soon its folder is read ------------------------------------------
block:
  let dir = getTempDir() / "retro-v09954"
  createDir(dir)
  for n in ["a.txt", "b.txt", "c.txt"]: writeFile(dir / n, n)
  for quick in [true, false]:
    var open = true
    var path = dir
    view = proc () =
      discard filePicker(open, path, fmOpen)
    run(if quick: 1 else: 3)
    for i in 0 ..< 20:
      os.sleep 10
      run()
    let first = ui.focus
    queue.add Event(kind: KeyDownEvent, key: KeyDown)
    run(2)
    queue.add Event(kind: KeyDownEvent, key: KeyEnter)
    run(2)
    check first != 0 and not open and path.parentDir == dir, "the picker's list has the keys: Down and Enter pick " & path.extractFilename
  removeDir(dir)

# ---- what may be called from a thread still may ------------------------------------------------------------------------
block:
  proc packed(data: string): string {.gcsafe.} =
    var z = newZipWriter()
    z.addFile("a.txt", data)
    z.finish()
  check packed("words").len > 60, "`addFile` in a thread's proc (0.99.52 and 53 did not compile it there)"
  # (pictures read and written in four threads at once while this one does the same: the pool is one's at a time)
  var good: array[4, int]
  let goodAt = addr good
  proc work(args: (int, ptr array[4, int])) {.thread.} =
    for i in 0 ..< 6:
      let b = newBitmap(320, 200, 0xFF336699'u32)
      let j = decodeJpeg(encodeJpeg(b))
      let p = decodePng(encodePng(b))
      if j.w == 320 and p.w == 320 and p.px[777] == 0xFF336699'u32 and
         parseMime("Subject: A\r\n\r\nwords").header("Subject") == "A": inc args[1][args[0]]
  var threads: array[4, Thread[(int, ptr array[4, int])]]
  for i in 0 .. 3: createThread(threads[i], work, (i, goodAt))
  for i in 0 ..< 6: doAssert decodePng(encodePng(newBitmap(640, 400, 0xFF102030'u32))).px[9] == 0xFF102030'u32
  joinThreads(threads)
  check good == [6, 6, 6, 6], "... in four threads of an app's own too"

# ---- a long text read and closed is let go of ---------------------------------------------------------------------------
block:
  var long = "# Changes\n\n"
  for i in 0 ..< 4000: long.add "- **" & $i & "** a line of a change log, with `code` and a [link](https://example.com/" & $i & ")\n"
  var shown = false
  view = proc () =
    if shown: markdownView(long, height = 300, key = "log") else: label "none"
  proc held(): int =
    when defined(useMalloc): int(heapHeld()) else: getOccupiedMem()
  run(3)
  let before = held()
  shown = true
  run(3)
  let open = held() - before
  shown = false
  run(500)                                  # (eight seconds of the app's clock)
  let after = held() - before
  if open > 0:                              # (0: this allocator tells nothing)
    check open > 2_000_000 and after < open div 3, "a change log of " & $(long.len div 1024) & " KB laid out and closed: " &
          $(open div 1024) & " KB, then " & $(after div 1024)

# ---- the page on moving to 1.0 has every name that went ---------------------------------------------------------------
block:
  let page = readFile(currentSourcePath().parentDir.parentDir / "docs" / "moving-to-1.0.md")
  for was, write in oldNames:
    doAssert ("`" & was) in page, was & " went, and docs/moving-to-1.0.md does not say so"
    doAssert write.len == 0 or write.split('(')[0] in page, was & ": " & write & " is not in docs/moving-to-1.0.md"
  check oldNames.len > 30, "docs/moving-to-1.0.md has the " & $oldNames.len & " names that went"

echo "0.99.54: ", passed, " checks passed"
