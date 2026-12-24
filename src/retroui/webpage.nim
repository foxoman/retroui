# (included by core.nim in a web build, 0.99.48)
#
# The page a program built for the web is in acts as pages do: its words are chosen with the mouse
# and copied, found by the browser's own Find, a right click the program has no menu for opens the
# browser's, a link is a link (its menu: open in a new tab, copy its address), and the browser's
# keys -- F5, F12, Ctrl+P, Ctrl+F -- are the browser's where the program takes none of them.
#
# The program draws its words into a canvas; what the page needs to know of them is asked of the
# frame last drawn, once things are still, and laid over the canvas as real text nobody sees
# (`retro.js`: `words`). Nothing is kept or counted while a frame is drawn.
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

var
  pageLike = false                 # (the page asked for it: `Retro.boot({ page: false })` does not)
  pageOut: string                  # (what the page takes from us next)
  pageLinks: seq[tuple[r: Rect; url: string]]   # (the links drawn this frame, `noteLink`)
  pageLinksAt = -1
  pageRight = 0                    # (the last right press: 0 nobody took it, 1 a menu of the program's,
                                   #  2 a text box, whose menu the browser's is)
  pageRightWaits = false
  pageKeyUsed = false
  pageField: string                # (... the words chosen in that box)
  pageFieldEdit = false

proc noteLink*(r: Rect; url: string) =
  ## (0.99.48) Words drawn at `r` are a link to `url`: a real one in a web page. `link(url = ...)`,
  ## `markdownView`, `htmlView` and `richEdit` say it of theirs; nothing on other systems.
  if url.len == 0: return
  if pageLinksAt != ui.frameNo:
    pageLinksAt = ui.frameNo
    pageLinks.setLen(0)
  pageLinks.add (r, url)

proc pageFieldMenu*(chosen: string; canEdit: bool): bool =
  ## (0.99.48) A right click on a text box: true where the page shows the browser's own menu for it
  ## (Cut, Copy, Paste as everywhere in the browser) -- the box opens none of its own.
  if not pageLike or finger() or ui.menuKey: return false
  pageRight = 2
  pageField = chosen
  pageFieldEdit = canEdit
  true

proc pagePaste*(): bool =
  ## (0.99.48) Paste chosen in a menu of the program's: the browser gives the clipboard's text
  ## only when asked, a moment later -- it comes as Ctrl+V then. False: there is no asking it.
  systemCall("clip.paste", "") == "1"

proc takePageRight*() =
  ## (0.99.48) A right click your own code took (`ui.rpressed` read, no menu of the kit's opened):
  ## the browser shows no menu of its own.
  if pageRight == 0: pageRight = 1

proc pageFrameBegins() =
  # (asked again only when the page does -- `retro_page(7)` --: an input may take more than one frame)
  if ui.rpressed: pageRightWaits = true

proc pageFrameEnds() =
  if ui.keyUsed: pageKeyUsed = true
  if pageRightWaits:
    pageRightWaits = false
    # (taken: a menu opened, or the press handed over -- `takeHold`)
    if pageRight == 0 and (ui.popup != 0 or not ui.rpressed): pageRight = 1

proc pageWords() =
  ## (every line of words in the frame last shown: x, y, width, height, what it is -- 1 free, 2
  ## bold, 4 italic, 8 monospaced, 16 right to left --, its font, its size in pixels, a link's
  ## address, the words)
  pageOut.setLen(0)
  let z = zoom
  pageOut.addInt int(ui.theme.select.r)
  pageOut.add ' '
  pageOut.addInt int(ui.theme.select.g)
  pageOut.add ' '
  pageOut.addInt int(ui.theme.select.b)
  pageOut.add '\n'
  for w in shownWords():
    var on = false
    for c in w.s:
      if c > ' ': (on = true; break)
    if not on: continue
    let seen = intersect(w.r, w.clip)
    if seen.w <= 0 or seen.h * 2 < w.r.h: continue
    # (where the controls and links are is told as they are drawn: mirrored back, right to left)
    let m = point(mirroredX(seen.x + seen.w div 2), seen.y + seen.h div 2)
    var free = ui.popup == 0
    if free:
      for t in ui.targets:
        if t.r.contains(m): (free = false; break)
    var url = ""
    if pageLinksAt == ui.frameNo:
      for l in pageLinks:
        if l.r.contains(m): (url = l.url; free = true; break)
    let f = faceOf(w.st)
    for v in [w.r.x * z, w.r.y * z, w.r.w * z, w.r.h * z,
              ord(free) or (ord(w.st.bold) shl 1) or (ord(w.st.italic) shl 2) or (ord(w.st.mono) shl 3) or
              (ord(w.st.rtl) shl 4), ord(f), int(round(emNow(w.st) * float32(z) * 100)),
              seen.x * z, seen.w * z]:
      pageOut.addInt v
      pageOut.add '\t'
    for c in url: pageOut.add(if c in {'\t', '\n', '\r'}: ' ' else: c)
    pageOut.add '\t'
    for c in w.s: pageOut.add(if c in {'\t', '\n', '\r'}: ' ' else: c)
    pageOut.add '\n'

proc pageAsked(what: cint): cint {.exportc: "retro_page", cdecl.} =
  ## (the page's: what it wants to know now -- a number, or how long what `retro_page_out` points
  ## at is)
  case what
  of 0, 1:
    pageLike = what == 1
    targetsWanted = pageLike
    result = what
  of 2:
    pageWords()
    result = cint(pageOut.len)
  of 3: result = cint(pageRight)
  of 4: result = cint(ord(pageKeyUsed))
  of 5:
    pageOut = pageField
    result = cint(pageOut.len)
  of 6: result = cint(ord(pageFieldEdit))
  of 7:
    # (a key or a right click follows: who takes it is asked after)
    pageRight = 0
    pageRightWaits = false
    pageKeyUsed = false
  else:
    # (100 and on: a font's file, for the words to be as wide as they are drawn)
    let f = int(what) - 100
    for id in typeset.fSans .. typeset.fIcons:       # (Nim 2.4's C has no `FaceId(f)` of a plain number)
      if ord(id) == f: pageOut = typeset.fontData(id)
    if f < 0 or f > ord(typeset.fIcons): return 0
    result = cint(pageOut.len)

proc pageOutAt(): pointer {.exportc: "retro_page_out", cdecl.} =
  if pageOut.len > 0: addr pageOut[0] else: nil
