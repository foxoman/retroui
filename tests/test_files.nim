## Tests of retroui/files (listings, formats, file jobs) and retroui/zip,
## on a scratch folder.

import std/[os, strutils, algorithm]
import std/times
import std/random
import retroui/[files, zip, imaging, gfx, textfile, background, appicon, codec]

let root = getTempDir() / "retro-files-test"
removeDir(root)
createDir(root)

proc mk(rel: string; content = "x") =
  createDir((root / rel).parentDir)
  writeFile(root / rel, content)

proc durationTextOk(): bool = true

proc finish(j: FileJob) =
  while j.state == jsRunning: j.run(5)

proc names(dir: string): seq[string] =
  for kind, p in walkDir(dir): result.add p.extractFilename
  result.sort()

block formats:
  doAssert sizeText(0) == "0 bytes"
  doAssert sizeText(1) == "1 byte"
  doAssert sizeText(1536) == "1.5 KB"
  doAssert sizeText(700 * 1024 * 1024) == "700 MB"
  doAssert sizeText(3'i64 * 1024 * 1024 * 1024 + 300 * 1024 * 1024) == "3.3 GB"
  doAssert validName("ok.txt") == ""
  doAssert validName("a/b").len > 0 and validName("  ").len > 0
  doAssert extOf("Photo.JPG") == "jpg"
  doAssert kindName(FileItem(name: "a.txt")) == "Text Document"
  doAssert kindName(FileItem(name: "x", isDir: true)) == "File folder"
  doAssert kindOf(FileItem(name: "song.mp3")) == fkAudio
  doAssert mimeType("a.pdf") == "application/pdf"
  doAssert diskSpace(root).total > 0

block listing:
  mk("list/b.txt", "bb")
  mk("list/A.txt", "a")
  mk("list/.hidden", "h")
  createDir(root / "list/zfolder")
  var l = listFolder(root / "list")
  doAssert l.len == 3, "hidden files are left out"
  sortFiles(l)
  doAssert l[0].name == "zfolder" and l[0].isDir, "folders first"
  doAssert l[1].name == "A.txt" and l[2].name == "b.txt"
  sortFiles(l, bySize, descending = true)
  doAssert l[1].name == "b.txt"
  doAssert listFolder(root / "list", showHidden = true).len == 4
  # quick: names and kinds only (sizes and dates come with the full listing)
  var q = listFolder(root / "list", quick = true)
  sortFiles(q)
  doAssert q.len == 3 and q[0].isDir and q[0].name == "zfolder"
  for it in q: doAssert it.stub and it.size == 0
  for it in listFolder(root / "list"): doAssert not it.stub
  doAssert uniqueName(root / "list", "b.txt") == "b (2).txt"
  doAssert uniqueName(root / "list", "new.txt") == "new.txt"

block copyTree:
  mk("src/one.txt", "1")
  mk("src/sub/two.txt", "22")
  mk("src/sub/deeper/three.txt", "333")
  createDir(root / "dst")
  let j = newJob(jkCopy, [root / "src"], root / "dst")
  j.finish()
  doAssert j.state == jsDone and j.errors.len == 0, $j.errors
  doAssert readFile(root / "dst/src/sub/deeper/three.txt") == "333"
  doAssert j.created == @[root / "dst/src"]
  doAssert j.doneBytes == 6 and j.progressOf == 1.0

block copyConflicts:
  writeFile(root / "src/one.txt", "new one")
  let j = newJob(jkCopy, [root / "src"], root / "dst")
  j.finish()
  doAssert j.state == jsAsking and j.conflict == "one.txt", "asks about a taken name"
  j.resolve(cfKeepBoth)
  j.finish()
  doAssert j.state == jsAsking, "asks again for the next one"
  j.resolve(cfReplace, forAll = true)
  j.finish()
  doAssert j.state == jsDone
  doAssert readFile(root / "dst/src/one (2).txt") == "new one"
  doAssert readFile(root / "dst/src/one.txt") == "1", "kept the old one"
  let skip = newJob(jkCopy, [root / "src/one.txt"], root / "dst/src", cfSkip)
  skip.finish()
  doAssert readFile(root / "dst/src/one.txt") == "1", "skip leaves it alone"

block copyIntoItself:
  let j = newJob(jkCopy, [root / "src"], root / "src/sub")
  j.finish()
  doAssert j.errors.len == 1 and not dirExists(root / "src/sub/src")
  let beside = newJob(jkCopy, [root / "src/one.txt"], root / "src")
  beside.finish()
  doAssert fileExists(root / "src/one (2).txt"), "a copy beside it"

block moveItems:
  mk("mv/a.txt", "a")
  mk("mv/dir/b.txt", "b")
  createDir(root / "mvto")
  let j = newJob(jkMove, [root / "mv/a.txt", root / "mv/dir"], root / "mvto")
  j.finish()
  doAssert j.state == jsDone and j.errors.len == 0, $j.errors
  doAssert names(root / "mv").len == 0
  doAssert readFile(root / "mvto/dir/b.txt") == "b"
  # into a folder that exists: merge
  mk("mv2/dir/c.txt", "c")
  let m = newJob(jkMove, [root / "mv2/dir"], root / "mvto", cfReplace)
  m.finish()
  doAssert names(root / "mvto/dir") == @["b.txt", "c.txt"]
  doAssert not dirExists(root / "mv2/dir")

block deleteSafely:
  mk("keep/precious.txt", "do not lose me")
  mk("del/x.txt")
  mk("del/sub/y.txt")
  when not defined(windows):
    createSymlink(root / "keep", root / "del/sub/link-to-keep")
  let j = newJob(jkDelete, [root / "del"])
  j.finish()
  doAssert j.errors.len == 0, $j.errors
  doAssert not dirExists(root / "del")
  doAssert readFile(root / "keep/precious.txt") == "do not lose me",
    "a link inside a deleted folder does not take its target along"

block measure:
  let j = newJob(jkMeasure, [root / "dst"])
  j.finish()
  doAssert j.files == 4 and j.folders == 4 and j.totalBytes == 6 + 7, $(j.files, j.folders, j.totalBytes)

when defined(posix):
  block devicesAndPipesNotRead:
    # a FIFO (opened for reading, it waits for a writer for ever -- the nightly soak of Retro
    # Files stopped answering so) and /dev/zero (read, it never ends): not copied, zipped or
    # moved -- said, and the rest done
    proc mkfifo(path: cstring; mode: cint): cint {.importc, header: "<sys/stat.h>".}
    createDir(root / "pipes/inner")
    mk("pipes/plain.txt", "plain")
    mk("pipes/inner/also.txt", "also")
    doAssert mkfifo(cstring(root / "pipes/fifo"), 0o600) == 0
    doAssert mkfifo(cstring(root / "pipes/inner/fifo2"), 0o600) == 0
    doAssert specialFile(root / "pipes/fifo") and not specialFile(root / "pipes/plain.txt")
    createDir(root / "pipesto")
    let c = newJob(jkCopy, [root / "pipes/fifo", root / "pipes/plain.txt", "/dev/zero"], root / "pipesto")
    c.finish()
    # (`fileExists` is for files: a pipe is asked of with `specialFile`, what is there at all
    # with `getFileInfo`)
    proc there(p: string): bool =
      try: (discard getFileInfo(p, followSymlink = false); true) except OSError: false
    doAssert readFile(root / "pipesto/plain.txt") == "plain", $c.errors
    doAssert not there(root / "pipesto/fifo") and not there(root / "pipesto/zero")
    doAssert c.errors.len == 2 and "a pipe" in c.errors[0], $c.errors
    let tree = newJob(jkCopy, [root / "pipes"], root / "pipesto")
    tree.finish()
    doAssert readFile(root / "pipesto/pipes/inner/also.txt") == "also", $tree.errors
    doAssert there(root / "pipesto/pipes/inner") and not there(root / "pipesto/pipes/inner/fifo2")
    doAssert not there(root / "pipesto/pipes/fifo") and tree.errors.len == 2, $tree.errors
    let z = newJob(jkZip, [root / "pipes"], root / "pipes.zip")
    z.finish()
    var zipped: seq[string]
    for e in zipEntries(root / "pipes.zip"): zipped.add e.name
    doAssert "pipes/inner/also.txt" in zipped and "pipes/fifo" notin zipped, $zipped
    let m = newJob(jkMove, [root / "pipes/fifo"], root / "pipesto")
    m.finish()
    doAssert specialFile(root / "pipes/fifo") and not there(root / "pipesto/fifo") and m.errors.len == 1,
             $m.errors

block zipAndUnzip:
  let z = newJob(jkZip, [root / "src"], root / "src.zip")
  z.finish()
  doAssert z.state == jsDone and fileExists(root / "src.zip"), $z.errors
  var entryNames: seq[string]
  for e in zipEntries(root / "src.zip"): entryNames.add e.name
  doAssert "src/sub/deeper/three.txt" in entryNames
  createDir(root / "unz")
  let u = newJob(jkUnzip, [root / "src.zip"], root / "unz")
  u.finish()
  doAssert u.state == jsDone and u.errors.len == 0, $u.errors
  doAssert readFile(root / "unz/src/sub/deeper/three.txt") == "333"
  doAssert u.created == @[root / "unz/src"]
  let again = newJob(jkUnzip, [root / "src.zip"], root / "unz")
  again.finish()
  doAssert again.state == jsAsking
  again.resolve(cfKeepBoth, forAll = true)
  again.finish()
  doAssert readFile(root / "unz/src/one.txt") == "new one", "the old file is kept"
  doAssert readFile(root / "unz/src/one (3).txt") == "new one"
  doAssert readFile(root / "unz/src/sub/two (2).txt") == "22"

block cancelHalfway:
  mk("big/large.bin", "z".repeat(5_000_000))
  createDir(root / "bigto")
  let j = newJob(jkCopy, [root / "big/large.bin"], root / "bigto")
  j.run(0)                                 # plans
  j.run(0)                                 # one piece
  doAssert j.state == jsRunning and j.doneBytes > 0 and j.doneBytes < 5_000_000, $(j.state, j.doneBytes, j.errors)
  j.cancel()
  doAssert j.state == jsCancelled and not fileExists(root / "bigto/large.bin"),
    "a cancelled copy leaves no half file"

block bigCopyInPieces:
  let j = newJob(jkCopy, [root / "big/large.bin"], root / "bigto")
  var frames = 0
  while j.state == jsRunning:
    j.run(0)
    inc frames
  doAssert j.state == jsDone and frames > 3, "a big file takes several frames"
  doAssert readFile(root / "bigto/large.bin") == readFile(root / "big/large.bin")

block jpegs:
  let here = currentSourcePath().parentDir / "data"
  proc near(p: uint32; r, g, b: int): bool =
    abs(int((p shr 16) and 255) - r) < 24 and abs(int((p shr 8) and 255) - g) < 24 and
      abs(int(p and 255) - b) < 24
  for name in ["quad.jpg", "quad-progressive.jpg"]:
    let b = decodeJpeg(readFile(here / name))
    doAssert b.w == 64 and b.h == 48, name
    doAssert near(b.px[10 * 64 + 10], 200, 30, 30), name & " red corner"
    doAssert near(b.px[40 * 64 + 50], 240, 220, 40), name & " yellow corner"
    let s = decodeJpeg(readFile(here / name), 8)
    doAssert s.w == 8 and s.h == 6 and near(s.px[0], 200, 30, 30), name & " at 1/8"
  doAssert jpegSize(readFile(here / "quad.jpg")) == (64, 48)
  # EXIF orientation 6: turned a quarter clockwise, the red corner goes right
  let r = decodeJpeg(readFile(here / "quad-rotated.jpg"))
  doAssert r.w == 48 and r.h == 64
  doAssert near(r.px[5 * 48 + 42], 200, 30, 30), "rotated"
  let p = loadPicture(here / "quad.jpg", 32, 32)
  doAssert p != nil and p.w == 32 and p.h == 24, "loadPicture fits it"
  doAssertRaises(JpegError): discard decodeJpeg("\xFF\xD8garbage")

block naturalOrder:
  doAssert cmpNatural("file2", "file10") < 0
  doAssert cmpNatural("File10", "file2") > 0
  doAssert cmpNatural("a", "A") == -cmpNatural("A", "a") and cmpNatural("a", "A") != 0
  doAssert cmpNatural("Apple", "banana") < 0
  doAssert cmpNatural("img007", "img7") != 0
  var items = @[FileItem(name: "p10.txt"), FileItem(name: "p2.txt"),
                FileItem(name: "docs", isDir: true), FileItem(name: "p1.txt")]
  sortFiles(items)
  doAssert items[0].name == "docs", "folders first"
  doAssert items[1].name == "p1.txt" and items[2].name == "p2.txt" and
           items[3].name == "p10.txt", "numbers in order"

block bigText:
  var s = newStringOfCap(2_000_000)
  for i in 0 ..< 100_000: s.add "line " & $i & "\tend\n"
  s.add "last"
  writeFile(root / "big.log", s)
  let t = openTextFile(root / "big.log")
  doAssert t.lineCount <= 100_001
  while not t.done: t.index(5)
  doAssert t.lineCount == 100_001, $t.lineCount
  doAssert t.line(0) == "line 0    end"
  doAssert t.line(99_999) == "line 99999    end"
  doAssert t.line(100_000) == "last"
  doAssert t.line(50_000).startsWith("line 50000")
  doAssert t.line(3).startsWith("line 3")   # going back reads again
  # the file becomes shorter while it is shown (a log rotated): no crash
  writeFile(root / "rotated.log", s)
  let rt = openTextFile(root / "rotated.log")
  while not rt.done: rt.index(5)
  writeFile(root / "rotated.log", "short\n")
  for i in [0, 1, 50_000, 99_999, 100_000]: discard rt.line(i)
  rt.close()
  doAssert abs(t.progress - 1.0) < 1e-9
  t.close()
  writeFile(root / "empty.txt", "")
  let e = openTextFile(root / "empty.txt")
  doAssert e.done and e.lineCount <= 1
  e.close()
  let h = openHexFile(root / "big.log")
  doAssert h.lineCount == (s.len + 15) div 16
  doAssert h.line(0).startsWith("00000000  6C 69 6E 65 20 30"), h.line(0)
  doAssert h.line(0).endsWith("line 0.end.line "), h.line(0)
  doAssert h.error == "" and t.error == ""
  h.close()
  # a file whose reading fails (a disk failing, a share gone; here one of Linux's own files that
  # says 4 KB and gives an I/O error read): what was read shown, why kept -- no raise from a frame
  # (an hour of random input in the file manager went into /sys and stopped there)
  const failing = "/sys/devices/virtual/mem/zero/power/autosuspend_delay_ms"
  when defined(linux):
    if fileExists(failing):
      let ft = openTextFile(failing)
      for i in 0 .. 3: ft.index(5)
      doAssert ft.done
      discard ft.line(0)
      let fh = openHexFile(failing)
      for i in 0 ..< fh.lineCount: discard fh.line(i)
      doAssert fh.lineCount == 0 or fh.error == ""
      echo "a failing file: ", (if ft.error.len > 0: ft.error else: "read whole here")
      ft.close()
      fh.close()

block workInTheBackground:
  for i in 0 ..< 30: mk("bg/f" & $i & ".txt", "z")
  var blue = newSeq[uint32](40 * 30)
  for c in blue.mitems: c = 0xFF2040C0'u32
  let bytes = png(40, 30, blue)
  var data = newString(bytes.len)
  for i, b in bytes: data[i] = char(b)
  writeFile(root / "bg" / "blue.png", data)
  doAssert pictureSize(root / "bg" / "blue.png") == (40, 30)
  let f = folderAsync(root / "bg")
  let p = pictureAsync(root / "bg" / "blue.png", 20, 20)
  let bad = pictureAsync(root / "bg" / "f1.txt", 20, 20)
  var got: seq[TaskResult]
  let until = epochTime() + 10
  while got.len < 3 and epochTime() < until:
    for r in finished(): got.add r
    sleep(2)
  doAssert got.len == 3
  for r in got:
    if r.ticket == f:
      doAssert r.kind == tkFolder and r.items.len == 31 and r.error == ""
    elif r.ticket == p:
      doAssert r.w == 20 and r.h == 15, $r.w & "x" & $r.h
      let b = toBitmap(r)
      doAssert b != nil and b.px.len == 300
    else:
      doAssert r.ticket == bad and r.error.len > 0 and toBitmap(r) == nil
  doAssert not busy()

block askedLaterNeverWaitedFor:
  # what the window wants to know of a disk is asked on a thread: `later` answers at once
  # with what is known, and the answer is there a moment after
  mk("ask/sub/one/x.txt")
  mk("ask/sub/two/x.txt")
  mk("ask/flat/x.txt")
  mk("ask/note.txt", "hello there")
  proc answered(what: AskKind; path: string; flag = false): seq[string] =
    let until = epochTime() + 10
    while epochTime() < until:
      let a = later(what, path, flag)
      if a.known: return a.value
      discard finished()
      sleep(2)
    doAssert false, "no answer: " & $what & " " & path
  doAssert not later(akFolders, root / "ask" / "sub").known                 # (asked now: not known yet)
  doAssert answered(akFolders, root / "ask" / "sub") == @[root / "ask" / "sub" / "one", root / "ask" / "sub" / "two"]
  doAssert answered(akHasFolders, root / "ask" / "sub") == @["1"]
  doAssert answered(akHasFolders, root / "ask" / "flat").len == 0
  doAssert answered(akExists, root / "ask") == @["d"] and answered(akExists, root / "ask" / "note.txt") == @["f"] and
           answered(akExists, root / "ask" / "none").len == 0
  doAssert answered(akHead, root / "ask" / "note.txt") == @["hello there"]
  doAssert answered(akPictureSize, root / "bg" / "blue.png") == @["40", "30"]
  let sp = answered(akDiskSpace, root)
  doAssert sp.len == 2 and parseBiggestInt(sp[1]) >= parseBiggestInt(sp[0]) and parseBiggestInt(sp[1]) > 0
  doAssert answered(akModTime, root / "ask").len == 2 and answered(akModTime, root / "ask" / "none").len == 0
  # a moment's wait the first time: a disk that is there has answered by then
  doAssert later(akFolders, root / "ask", waitMs = 60).known
  doAssert askNow(akExists, root / "ask" / "flat").value == @["d"]
  # known is kept; forgotten, it is asked again; told, it is known at once
  mk("ask/sub/three/x.txt")
  doAssert later(akFolders, root / "ask" / "sub").value.len == 2
  forgetLater(akFolders, root / "ask")
  doAssert not later(akFolders, root / "ask" / "sub").known
  doAssert answered(akFolders, root / "ask" / "sub").len == 3
  tellLater(akModTime, root / "ask" / "told", @["5", "6"])
  doAssert later(akModTime, root / "ask" / "told") == (true, @["5", "6"])
  # a folder listed says its date as it was then
  block:
    let t = folderAsync(root / "ask")
    var seen = false
    let until = epochTime() + 10
    while not seen and epochTime() < until:
      for r in finished():
        if r.ticket == t:
          doAssert r.modified == getLastModificationTime(root / "ask")
          seen = true
      sleep(2)
    doAssert seen
  when defined(posix):
    # a disk that does not answer: here, pipes nobody writes to -- opening one waits for a
    # writer. Six questions wait on them; the window is answered at once all the same,
    # folders are still listed and other questions answered (threads are added), and the
    # six answer when the pipes are written to
    proc mkfifo(path: cstring; mode: cuint): cint {.importc, header: "<sys/stat.h>".}
    var pipes: seq[string]
    for i in 0 ..< 6:
      pipes.add root / "ask" / ("pipe" & $i)
      doAssert mkfifo(pipes[^1].cstring, 0o600) == 0
    let t0 = epochTime()
    for p in pipes: doAssert not later(akHead, p).known
    doAssert not later(akHead, pipes[0], waitMs = 50).known
    doAssert epochTime() - t0 < 1.0                       # (asked, not waited for)
    doAssert askNow(akExists, root / "ask", waitMs = 5000).value == @["d"]
    doAssert askNow(akFolders, root / "ask" / "sub", waitMs = 5000).value.len == 3
    let t = folderAsync(root / "bg")
    var listed = false
    let until = epochTime() + 10
    while not listed and epochTime() < until:
      for r in finished():
        if r.ticket == t: listed = r.items.len == 31
      sleep(2)
    doAssert listed, "a folder was not listed while questions waited on a disk"
    for p in pipes: doAssert not later(akHead, p).known
    for p in pipes: writeFile(p, "now")                 # (a writer: the questions go on)
    for p in pipes: doAssert answered(akHead, p) == @["now"]
    for p in pipes: removeFile(p)
  when defined(windows):
    # what Windows says of a file without opening it is what opening it says
    let viaList = listFolder(root / "ask")
    for f in viaList:
      let one = infoOf(f.path)
      let nimsOwn = getFileInfo(f.path)
      doAssert f.isDir == one.isDir and f.size == one.size and f.modified == one.modified, f.path
      doAssert f.isDir == (nimsOwn.kind == pcDir) and (f.isDir or f.size == nimsOwn.size) and
               f.modified == nimsOwn.lastWriteTime, f.path & " " & $f.modified & " " & $nimsOwn.lastWriteTime
      doAssert not f.offline and not offlineFile(f.path) and not f.hidden
  doAssert not offlineFile(root / "ask" / "none")
  while busy():
    discard finished()
    sleep(2)

block damagedFilesAreRefusedNotCrashing:
  # every decoder fed thousands of damaged copies of good files: an error
  # (CatchableError) is fine, a crash (Defect) is a bug
  var r = initRand(2024)
  proc mutate(s: string): string =
    result = s
    for _ in 0 ..< r.rand(1 .. 6):
      if result.len == 0: result = "\0"
      case r.rand(5)
      of 0: result[r.rand(result.high)] = char(r.rand(255))
      of 1:
        let i = r.rand(result.high)
        result[i] = char(ord(result[i]) xor (1 shl r.rand(7)))
      of 2: result.setLen(r.rand(result.len))
      of 3:
        if result.len >= 4:
          let i = r.rand(result.len - 4)
          for k in 0 .. 3: result[i + k] = (if r.rand(1) == 0: '\xFF' else: '\0')
      of 4:
        if result.len > 2:
          let a = r.rand(result.high)
          result.insert(result[a ..< min(result.len, a + 32)], r.rand(result.len))
      else:
        result[r.rand(result.high)] = '\x7F'
  var pixels = newSeq[uint32](12 * 9)
  for i, p in pixels.mpairs: p = 0xFF000000'u32 or uint32(i * 2345)
  let pngBytes = png(12, 9, pixels)
  var pngData = newString(pngBytes.len)
  for i, b in pngBytes: pngData[i] = char(b)
  var bmp = "BM" & "\0".repeat(52)
  proc put32(s: var string; at, v: int) =
    for k in 0 .. 3: s[at + k] = char((v shr (8 * k)) and 255)
  bmp.put32(10, 54); bmp.put32(14, 40); bmp.put32(18, 4); bmp.put32(22, 3)
  bmp[26] = '\1'; bmp[28] = char(24)
  bmp.add "\x10\x20\x30".repeat(12)
  doAssert decodeBmp(bmp).w == 4
  let jpgData = readFile(currentSourcePath().parentDir / "data" / "quad-progressive.jpg")
  mk("dz/a.txt", "hello hello hello")
  zipFolder(root / "dz", root / "dz.zip")
  let zipData = readFile(root / "dz.zip")
  var defects = 0
  for i in 0 ..< 1500:
    for kind in 0 .. 4:
      let input = mutate([pngData, bmp, jpgData, jpgData, zipData][kind])
      try:
        case kind
        of 0: discard decodePng(input)
        of 1: discard decodeBmp(input)
        of 2: discard decodeJpeg(input)
        of 3: discard decodeJpeg(input, 8)
        else:
          writeFile(root / "damaged.zip", input)
          for e in zipEntries(root / "damaged.zip"):
            try: discard readEntry(root / "damaged.zip", e) except CatchableError: discard
      except CatchableError: discard
      except Defect as e:
        inc defects
        echo "decoder ", kind, " crashed: ", e.msg
  doAssert defects == 0
  # what a damaged file may not do: claim a huge size, or unpack forever
  var huge = pngData
  huge[16] = '\x7F'                           # width 2 billion
  doAssertRaises(ImageError): discard decodePng(huge)
  let bomb = zlibCompress(newSeq[byte](1_000_000))
  doAssert zlibDecompress(bomb).len == 1_000_000
  doAssertRaises(InflateError): discard zlibDecompress(bomb, maxOut = 1000)

block zipNumbersNearTheLargest:
  # a zip64 number a damaged file sets near the largest there is: refused, not added to another
  # and overflowed (the nightly fuzzer of the store's packages found one; a Defect, not ZipError)
  var zw = newZipWriter()
  zw.addFile("a.txt", "hello hello hello")
  let good = zw.finish()
  proc le(v: int64; n: int): string =
    for k in 0 ..< n: result.add char((v shr (8 * k)) and 255)
  proc rd(s: string; at, n: int): int =
    for k in countdown(n - 1, 0): result = (result shl 8) or ord(s[at + k])
  proc put(s: var string; at: int; v: int64; n: int) =
    for k in 0 ..< n: s[at + k] = char((v shr (8 * k)) and 255)
  let eocd = good.len - 22
  doAssert rd(good, eocd, 4) == 0x06054b50
  let ending = block:
    var e = good[eocd .. ^1]
    e.put(16, 0xFFFFFFFF'i64, 4)               # (its directory's place: in the zip64 record)
    e
  proc refused(data: string): bool =
    writeFile(root / "over.zip", data)
    try:
      for e in zipEntries(root / "over.zip"): discard readEntry(root / "over.zip", e)
      false
    except ZipError: true
  let locatorFar = le(0x07064b50, 4) & le(0, 4) & le(0x7FFFFFFFFFFFFFF0, 8) & le(1, 4)
  doAssert refused(good[0 ..< eocd] & locatorFar & ending)
  let record = le(0x06064b50, 4) & le(44, 8) & le(45, 2) & le(45, 2) & le(0, 4) & le(0, 4) &
               le(1, 8) & le(1, 8) & le(0x7000000000000000, 8) & le(0x7000000000000000, 8)
  doAssert record.len == 56
  let locator = le(0x07064b50, 4) & le(0, 4) & le(eocd, 8) & le(1, 4)
  doAssert refused(good[0 ..< eocd] & record & locator & ending)
  # an entry whose stored size is in a zip64 field, near the largest
  let cd = rd(good, eocd + 16, 4)
  let nameLen = rd(good, cd + 28, 2)
  doAssert rd(good, cd + 30, 2) == 0
  var big = good[0 ..< cd + 46 + nameLen] & le(1, 2) & le(8, 2) & le(0x7FFFFFFFFFFFFFF0, 8) &
            good[cd + 46 + nameLen .. ^1]
  big.put(cd + 20, 0xFFFFFFFF'i64, 4)
  big.put(cd + 30, 12, 2)
  big.put(eocd + 12 + 12, rd(good, eocd + 12, 4) + 12, 4)
  when sizeof(int) == 8:
    # (listed: refused when it is read -- a 32-bit program refuses it as it lists, its size past an int)
    doAssert zipEntries((writeFile(root / "over.zip", big); root / "over.zip")).len == 1
  doAssert refused(big)
  doAssert not refused(good)

block deflateMatchesAtAnyOffset:
  # (matches compared eight bytes at a time from any byte offset -- once
  # read through a uint64 pointer, unaligned: undefined behaviour that
  # UBSan reported; now copied)
  var r = initRand(5)
  for level in [1, 4, 6, 9]:
    for n in [0, 1, 7, 9, 300, 70_000]:
      var data = newSeq[byte](n)
      for i in 0 ..< n:
        data[i] = if i mod 37 < 20: byte(i mod 7) else: byte(r.rand(255))
      doAssert zlibDecompress(zlibCompressLevel(data, level)) == data

block deflateLongerMatchesOneByteOn:
  # (text whose match a byte on is longer, again and again -- copies of a run's tails, each
  # longer than the last, then the run: each such step went round again before the block was
  # checked for room, and once at a block's end wrote past it (a PNG of the guide, 0.86); the
  # address sanitizer saw it with this text)
  var r = initRand(1)
  var data: seq[byte]
  for rep in 0 ..< 3000:
    var run = newSeq[byte](300)
    for b in run.mitems: b = byte(r.rand(255))
    for k in 1 .. 25:
      for j in k ..< min(300, 11 * k): data.add run[j]
      data.add byte(r.rand(255))
    for b in run: data.add b
  for level in [6, 9]:
    doAssert zlibDecompress(zlibCompressLevel(data, level)) == data

block zipCannotWriteOutsideItsFolder:
  for evil in ["../evil.txt", "/tmp/evil.txt", "a/../../evil.txt", "C:\\evil.txt"]:
    var z = newZipWriter()
    z.addFile(evil, "x")
    writeFile(root / "evil.zip", z.finish())
    createDir(root / "evil-out")
    if ".." in evil or ':' in evil:
      doAssertRaises(ZipError): extractZip(root / "evil.zip", root / "evil-out")
    else:
      extractZip(root / "evil.zip", root / "evil-out")   # an absolute name stays inside
      doAssert fileExists(root / "evil-out" / "tmp" / "evil.txt")
    doAssert not fileExists(root / "evil.txt") and not fileExists(root.parentDir / "evil.txt")

block trashAndUndo:
  # a trash of our own (XDG_DATA_HOME), so the user's is not touched
  putEnv("XDG_DATA_HOME", root / "xdg")
  mk("tr/keep.txt", "k")
  mk("tr/gone.txt", "bye")
  mk("tr/dir/inner.txt", "in")
  doAssert moveToTrash(root / "tr" / "gone.txt") == ""
  doAssert moveToTrash(root / "tr" / "dir") == ""
  doAssert not fileExists(root / "tr" / "gone.txt") and not dirExists(root / "tr" / "dir")
  var items = trashItems()
  doAssert items.len == 2, $items.len
  var originals: seq[string]
  for it in items: originals.add it.original
  doAssert (root / "tr" / "gone.txt") in originals and (root / "tr" / "dir") in originals
  # the same name again: both are kept
  mk("tr/gone.txt", "again")
  doAssert moveToTrash(root / "tr" / "gone.txt") == ""
  doAssert trashItems().len == 3
  # (0.99.54: as a thread hands it over, whole -- a name with a line break and a tab too)
  mk("tr/odd\n\tname.txt", "odd")
  doAssert moveToTrash(root / "tr" / "odd\n\tname.txt") == ""
  block:
    let a = trashItems()
    let b = trashFromText(trashAsText())
    doAssert a.len == 4 and b.len == 4
    for i in 0 ..< 4:
      doAssert a[i].name == b[i].name and a[i].path == b[i].path and a[i].original == b[i].original and
               a[i].isDir == b[i].isDir and a[i].size == b[i].size and
               a[i].deleted.toUnix == b[i].deleted.toUnix
    for it in b:
      if it.name.startsWith("odd"): doAssert deleteForever(it) == ""
    doAssert trashItems().len == 3 and trashFromText(["nonsense", ""]).len == 0
  # back where it was
  for it in trashItems():
    if it.original == root / "tr" / "dir": doAssert restore(it) == ""
  doAssert fileExists(root / "tr" / "dir" / "inner.txt")
  # a trash job, then undo puts the files back
  let j = newJob(jkTrash, [root / "tr" / "keep.txt", root / "tr" / "dir"])
  j.finish()
  doAssert j.state == jsDone and j.trashed.len == 2
  doAssert not fileExists(root / "tr" / "keep.txt")
  remember(j)
  doAssert canUndo() and undoLabel().startsWith("Undo Delete")
  let u = undo()
  doAssert u.error == "", u.error
  doAssert fileExists(root / "tr" / "keep.txt") and fileExists(root / "tr" / "dir" / "inner.txt")
  # undo a move and a rename
  createDir(root / "tr2")
  let mv = newJob(jkMove, [root / "tr" / "keep.txt"], root / "tr2")
  mv.finish()
  doAssert mv.moved == @[(root / "tr" / "keep.txt", root / "tr2" / "keep.txt")]
  remember(mv)
  doAssert undo().error == ""
  doAssert fileExists(root / "tr" / "keep.txt") and not fileExists(root / "tr2" / "keep.txt")
  moveFile(root / "tr" / "keep.txt", root / "tr" / "kept.txt")
  remember UndoStep(kind: ukRename, pairs: @[(root / "tr" / "keep.txt", root / "tr" / "kept.txt")],
                    what: "Rename keep.txt")
  doAssert undo().error == ""
  doAssert fileExists(root / "tr" / "keep.txt")
  # undo a copy: the copy goes to the trash
  let cp = newJob(jkCopy, [root / "tr" / "keep.txt"], root / "tr2")
  cp.finish()
  remember(cp)
  doAssert fileExists(root / "tr2" / "keep.txt")
  doAssert undo().error == ""
  doAssert not fileExists(root / "tr2" / "keep.txt")
  doAssert not canUndo()
  doAssert emptyTrash() == 0 and trashItems().len == 0
  doAssert cp.bytesPerSecond >= 0 and durationTextOk()

block pasteShortcut:
  # Explorer's Paste Shortcut: a link here (on Windows a .url), followed;
  # a second one numbered; Undo takes them away
  createDir(root / "sc")
  writeFile(root / "sc" / "notes.txt", "hello")
  createDir(root / "sc" / "Pictures")
  writeFile(root / "sc" / "Pictures" / "beach.png", "png")
  createDir(root / "sc" / "here")
  let r = makeShortcuts([root / "sc" / "notes.txt", root / "sc" / "Pictures"], root / "sc" / "here")
  doAssert r.error == "", r.error
  doAssert r.made.len == 2
  doAssert r.made[0].extractFilename.startsWith("Shortcut to notes.txt"), r.made[0]
  doAssert shortcutTarget(r.made[0]) == absolutePath(root / "sc" / "notes.txt"), shortcutTarget(r.made[0])
  doAssert shortcutTarget(r.made[1]) == absolutePath(root / "sc" / "Pictures")
  doAssert shortcutTarget(root / "sc" / "notes.txt") == "", "a file is not a shortcut"
  when not defined(windows):
    doAssert readFile(r.made[0]) == "hello", "the link opens the file"
    doAssert dirExists(r.made[1]), "and the folder"
  let again = makeShortcuts([root / "sc" / "notes.txt"], root / "sc" / "here")
  doAssert again.made.len == 1 and "(2)" in again.made[0].extractFilename, again.made[0]
  doAssert canUndo() and undoLabel() == "Undo Paste Shortcut"
  doAssert undo().error == ""
  doAssert not fileExists(again.made[0]) and not symlinkExists(again.made[0])
  doAssert undo().error == ""
  doAssert not symlinkExists(r.made[0]) and not fileExists(r.made[0])
  doAssert fileExists(root / "sc" / "notes.txt"), "the file itself stays"
  # (the links in the trash, emptied: the links go, not what they lead to)
  doAssert emptyTrash() == 0
  doAssert fileExists(root / "sc" / "Pictures" / "beach.png"), "emptying the trash kept the folder's files"

removeDir(root)
echo "files tests passed"
