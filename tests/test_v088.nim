## What 0.88 adds and fixes: a copy that keeps files' colour tags, many small files copied at
## once, a copy cut short gone on with (its journal), a rename by a pattern (`changeAll`, a
## proc of the app's in `batchNames`), the Details view in groups that fold and a column of the
## app's own, Quick Look with the app's own viewer, the glass material of a tall pane in strips,
## the Sage scheme, the dial, the bar of classes and the tag in the Glass look, turned pictures
## drawn on many threads without losing their pictures, and Retro Atelier's filters as
## Photoshop's: Maximum and Minimum to 500 in three comparisons a pixel, Mezzotint's ten
## patterns, Diffuse's Anisotropic, Wind's Stagger.

import std/[os, math, strutils, sets, monotimes, times]
import retroui
import retroui/[files, filewidgets, textsearch, charts, photo, photofx, inspect]
import retroui/uirelays/[screen, input, coords]
import harness

fakeDriver()
openApp("v088", W, H)

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

proc countFiles(dir: string): int =
  for f in walkDirRec(dir): inc result

let root = getTempDir() / ("retro-v088-" & $getCurrentProcessId())
removeDir(root)
createDir(root / "src" / "sub")
for i in 0 ..< 600:
  writeFile((if i mod 3 == 0: root / "src" / "sub" else: root / "src") / ("f" & $i & ".txt"),
            repeat("x", i mod 3000))
writeFile(root / "src" / "big.bin", repeat("y", 2 shl 20))

# ---- many small files copied at once, the same as one at a time; tags kept -------------------------

block:
  setFileTags(root / "src" / "f1.txt", {ftRed, ftBlue})
  for par in [false, true]:
    removeDir(root / "dst")
    createDir(root / "dst")
    let j = newJob(jkCopy, [root / "src"], root / "dst")
    j.parallel = par
    while j.state == jsRunning: j.run(50)
    check j.errors.len == 0 and j.doneItems == j.totalItems,
          "a copy " & (if par: "in parallel" else: "one at a time") & ": done, no errors"
    check countFiles(root / "dst") == 601, "... every file there (" & $countFiles(root / "dst") & ")"
    var same = true
    for i in [0, 1, 2, 299, 599]:
      let p = (if i mod 3 == 0: "sub/" else: "") & "f" & $i & ".txt"
      if readFile(root / "dst" / "src" / p) != readFile(root / "src" / p): same = false
    check same and getFileSize(root / "dst" / "src" / "big.bin") == 2 shl 20, "... the same bytes"
    check fileTags(root / "dst" / "src" / "f1.txt") == {ftRed, ftBlue}, "... a file's colour tags kept"

# ---- a copy cut short, gone on with ------------------------------------------------------------

block:
  for ij in interruptedJobs(): forgetJob(ij)
  removeDir(root / "dst")
  createDir(root / "dst")
  block:
    let j = newJob(jkCopy, [root / "src"], root / "dst")
    j.journal = true
    j.parallel = false
    for i in 0 ..< 3: j.run(2)
    check j.state == jsRunning and j.doneItems < j.totalItems, "a copy cut short (" & $j.doneItems & " of " &
          $j.totalItems & ")"
  let ij = interruptedJobs()
  check ij.len == 1 and ij[0].kind == jkCopy and ij[0].dest == root / "dst", "... in its journal"
  writeFile(root / "dst" / "src" / "f2.txt", "half")          # (a file half copied)
  let r = resumeJob(ij[0])
  check r.resume and r.journal and interruptedJobs().len == 0, "... gone on with: the old journal let go"
  r.run(2)
  check interruptedJobs().len == 1, "... its own journal while it runs"
  while r.state == jsRunning: r.run(50)
  check r.errors.len == 0 and countFiles(root / "dst") == 601, "... every file there, no errors"
  check readFile(root / "dst" / "src" / "f2.txt") == readFile(root / "src" / "f2.txt"),
        "... the half-copied file copied again"
  check interruptedJobs().len == 0, "... and its journal gone"

# ---- a rename by a pattern ------------------------------------------------------------------------

block:
  let p = compilePattern("(\\d+)-(\\d+)")
  check p.changeAll("IMG 2026-11 and 2025-01", "$2.$1") == "IMG 11.2026 and 01.2025", "changeAll: groups swapped"
  check p.changeAll("no numbers", "x") == "no numbers", "... nothing found, nothing changed"
  let names = batchNames(["IMG_001.jpg", "IMG_002.jpg"],
                         change = proc (n: string): string = compilePattern("IMG_").changeAll(n, "Beach "))
  check names == @["Beach 001.jpg", "Beach 002.jpg"], "batchNames with a proc of the app's: " & $names

# ---- the Details view in groups that fold, a column of the app's own ---------------------------------

block:
  let dir = root / "groups"
  createDir(dir)
  for n in ["Budget.xlsx", "notes.txt", "todo.txt", "Beach.png"]: writeFile(dir / n, "hello " & n)
  createDir(dir / "Photos")
  let m = newFolderModel(dir)
  m.extraTitle = "Git"
  m.extra = proc (f: FileItem): string = (if f.name == "notes.txt": "M" else: "")
  accessKeep = true
  view = proc () = discard fileList(m)
  let until = epochTime() + 10
  while (m.dir != dir or m.loading) and epochTime() < until:
    run()
    os.sleep(2)
  m.setGroups(grKind)
  run(3)
  check m.items.len == 5 and m.groupBy == grKind, "groups by kind: the items listed"
  let txt = findNode(accessLast, "Text", {})
  check txt >= 0, "... a group's header in the list"
  check findNode(accessLast, "Git", {}) >= 0, "... the app's own column"
  m.foldAllGroups()
  run(2)
  check m.folded.len >= 3, "every group folded (" & $m.folded.len & ")"
  m.foldAllGroups()
  run(2)
  check m.folded.len == 0, "... and open again"
  m.setGroups(grNone)
  run(2)
  accessKeep = false

# ---- Quick Look with the app's own viewer --------------------------------------------------------

block:
  let dir = root / "look"
  createDir(dir)
  writeFile(dir / "clip.mp4", "not a real video")
  let m = newFolderModel(dir)
  var open = true
  var asked = ""
  view = proc () =
    discard fileList(m)
    quickLook(m, open, viewer = proc (f: FileItem; h: int): bool =
      asked = f.name
      label "a player, " & $h & " high"
      true)
  let until = epochTime() + 10
  while (m.dir != dir or m.loading) and epochTime() < until:
    run()
    os.sleep(2)
  open = true                       # (it closes itself while the folder has nothing in it yet)
  run(3)
  check asked == "clip.mp4", "Quick Look: the app's viewer asked for its kind"
  key(KeyEsc)
  run(2)
  check not open, "... Esc closes it"

# ---- the glass material of a tall pane: in strips, the same as whole ---------------------------------

block:
  let wasLook = uiLook
  uiLook = lookGlass
  var tall: Rect
  view = proc () =
    withTheme(GlassDark):
      fill(rect(0, 0, W, H), color(30, 30, 30))
      tall = rect(10, 10, W - 20, H * 3)
      glassMaterial(tall, 24, color(46, 209, 106), gsSolid)
  let t0 = getMonoTime()
  run(1)
  let ms = (getMonoTime() - t0).inMicroseconds.float / 1000
  run(3)
  # (the sanitizers: some 4 times slower; a runner busy with the tests three times over, 0.99.18:
  # 486 ms -- the pane made whole takes three times what is seen)
  check ms < (when defined(retroSanitized): 4000 else: 800),   # (0.99.33: the sanitizers 1.8 s here, the nightly's more)
        "a pane three windows tall: its first frame made in strips, only what is seen (" &
                  formatFloat(ms, ffDecimal, 1) & " ms)"
  check (px(W div 2, H div 2) and 0xFFFFFF'u32) != 0x1E1E1E'u32, "... the material shown where it is seen"
  uiLook = wasLook

# ---- the Sage scheme -----------------------------------------------------------------------------

block:
  var found = false
  for t in builtinThemes:
    if t.name == "Sage" and t.theme == Sage: found = true
  check found and builtinThemes.len >= 37, "Sage among the schemes (37 then, more since)"

# ---- the dial, the bar of classes and the tag in the Glass look -----------------------------------

block:
  let bands = [Band(upTo: 18.5, label: "Under"), Band(upTo: 25.0, label: "Healthy"),
               Band(upTo: 30.0, label: "Over"), Band(upTo: 40.0, label: "Obese")]
  let wasLook = uiLook
  uiLook = lookGlass
  accessKeep = true
  view = proc () =
    withTheme(GlassLight):
      gauge("BMI", 22.0, 16, 40, bands, height = 180)
      rangeBar(bands, 22.0, 16)
      pill("Healthy", goodColor())
  run(4)
  check findNode(accessLast, "BMI", {arProgressBar}) >= 0, "the dial in the Glass look, read as a progress"
  let h = findNode(accessLast, "Healthy", {arListItem})
  check h >= 0 and asSelected in accessLast[h].states, "... the bar of classes: the value's chosen"
  var green = 0
  let wasTheme = ui.theme
  ui.theme = GlassLight
  let g = goodColor()
  ui.theme = wasTheme
  for y in 0 ..< H:
    for x in 0 ..< W:
      let p = px(x, y)
      if abs(int((p shr 16) and 255) - int(g.r)) + abs(int((p shr 8) and 255) - int(g.g)) +
         abs(int(p and 255) - int(g.b)) < 30: inc green
  check green > 800, "... the lit arc, the cell and the tag in the band's colour (" & $green & " pixels)"
  accessKeep = false
  uiLook = wasLook

# ---- turned pictures drawn on many threads: their pictures kept ------------------------------------

block:
  # (the bands of a big frame drawn on several threads at once: a turned picture's count of
  # references was changed by them together and could be lost -- the picture let go of while
  # shown, the next frame's start freeing it again: 0.87's crash on Gallery's Pictures page)
  let pic = newBitmap(64, 64, 0xFF3080C0'u32)
  var a = 0.0
  view = proc () =
    for i in 0 ..< 6:
      drawBitmapTurned(pic, float(W div 2), float(H div 2), float(W) * 1.5, float(H) * 1.5,
                       a + float(i) * 0.3)
  for f in 0 ..< 40:
    a += 0.05
    run(1)
  check pic.w == 64 and pic.px.len == 64 * 64 and (pic.px[0] and 0xFFFFFF'u32) == 0x3080C0'u32,
        "a picture turned over every band for 40 frames: still whole"

# ---- Retro Atelier's filters as Photoshop's --------------------------------------------------------

proc randomImg(w, h: int; seed: int): Img =
  result = newImg(w, h)
  var s = uint32(seed)
  for p in result.px.mitems:
    s = s * 1664525'u32 + 1013904223'u32
    p = 0xFF000000'u32 or (s shr 8)

proc bruteMaxMin(src: Img; r: int; grow: bool): Img =
  result = newImg(src.w, src.h)
  for y in 0 ..< src.h:
    for x in 0 ..< src.w:
      var ch = if grow: [0, 0, 0] else: [255, 255, 255]
      for j in max(0, y - r) .. min(src.h - 1, y + r):
        for i in max(0, x - r) .. min(src.w - 1, x + r):
          let p = src.px[j * src.w + i]
          for c, v in [int((p shr 16) and 255), int((p shr 8) and 255), int(p and 255)]:
            ch[c] = if grow: max(ch[c], v) else: min(ch[c], v)
      result.px[y * src.w + x] = (src.px[y * src.w + x] and 0xFF000000'u32) or
                                 (uint32(ch[0]) shl 16) or (uint32(ch[1]) shl 8) or uint32(ch[2])

block:
  let im = randomImg(37, 23, 7)
  var same = true
  for r in [1, 2, 5, 11, 40]:
    for grow in [true, false]:
      let got = (if grow: maximum(r) else: minimum(r))(im, rect(0, 0, im.w, im.h))
      if got.px != bruteMaxMin(im, r, grow).px: same = false
  check same, "Maximum and Minimum: each channel's lightest and darkest in the square, any radius"
  let big = randomImg(900, 700, 3)
  let t0 = getMonoTime()
  discard maximum(500)(big, rect(0, 0, big.w, big.h))
  let ms = (getMonoTime() - t0).inMilliseconds
  check ms < (when defined(retroSanitized): 12000 else: 3000),
        "... a radius of 500 as quick as a small one (" & $ms & " ms)"

block:
  let im = randomImg(40, 30, 11)
  let inner = rect(0, 0, im.w, im.h)
  check MezzotintTypes.len == 10 and MezzotintTypes[0] == "Fine Dots" and MezzotintTypes[^1] == "Long Strokes",
        "Mezzotint: Photoshop's ten patterns"
  check mezzotint(1)(im, inner).px == mezzotintType(4)(im, inner).px and
        mezzotint(2)(im, inner).px == mezzotintType(8)(im, inner).px, "... the three before 0.88 as they were"
  var pure = true
  for k in 0 ..< 10:
    for p in mezzotintType(k)(im, inner).px:
      for sh in [16, 8, 0]:
        if ((p shr sh) and 255) notin [0'u32, 255'u32]: pure = false
  check pure, "... each only the pure colours"
  var flat = newImg(20, 20)
  for p in flat.px.mitems: p = 0xFF808080'u32
  check diffuse(3)(flat, rect(0, 0, 20, 20)).px == flat.px, "Diffuse, Anisotropic: a flat picture stays flat"
  let st = wind(false, true, stagger = true)(im, inner)
  var moved = 0
  for i in 0 ..< im.px.len:
    if st.px[i] != im.px[i]: inc moved
  check moved > im.px.len div 3, "Wind, Stagger: the rows torn into runs moved along"

removeDir(root)
echo passed, " checks"
echo "v088 ok"
