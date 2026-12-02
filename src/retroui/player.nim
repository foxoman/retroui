## The Retro Player's engine: a retro app built for it (`retrokit web --player app.nim`: the page's
## build without SIMD and threads) run on a computer or a phone, in wasm3 -- an interpreter of
## WebAssembly, carried in the kit (src/retroui/vendor/wasm3, MIT) -- with what a page's
## `retro.js` answers it answered here: its files (`rl_*`), its window, the clicks and keys, the
## clipboard (`rw_*`). The same app.wasm a page runs, sandboxed: it reaches its own folder
## (/app, read only), a home of its own and the kit's fonts, nothing else. What the Player has
## no answer for -- a page in a frame, the camera, the GPU -- answers 0, as a browser without
## the feature does. `src/retroplayer.nim` is the app round it (`retrokit play app.wasm`).
##
## .. code-block:: nim
##   import retroui, retroui/player
##   let g = loadGuest(readFile("app.wasm"), appDir = "myapp", home = getAppDataDir() / "myapp")
##   g.start()
##   app "Player", 800, 600:
##     g.run()            # its frame, when it asks for one or an event came; its picture
##
## shortcut: one program at a time (its calls find it in a global); the window's logical
## pixels -- a crisp picture at 100 %, scaled at 200 % -- until the Player passes its scale on.

import std/[os, strutils, times, monotimes, sysrand, hashes]
import core, gfx, typeset
import uirelays/[input, services]
when defined(posix): import std/posix

{.compile("vendor/wasm3/m3_bind.c", "-O2 -w").}
{.compile("vendor/wasm3/m3_code.c", "-O2 -w").}
{.compile("vendor/wasm3/m3_compile.c", "-O2 -w").}
{.compile("vendor/wasm3/m3_core.c", "-O2 -w").}
{.compile("vendor/wasm3/m3_deterministic.c", "-O2 -w").}
{.compile("vendor/wasm3/m3_env.c", "-O2 -w").}
{.compile("vendor/wasm3/m3_exec.c", "-O2 -w").}
{.compile("vendor/wasm3/m3_function.c", "-O2 -w").}
{.compile("vendor/wasm3/m3_info.c", "-O2 -w").}
{.compile("vendor/wasm3/m3_module.c", "-O2 -w").}
{.compile("vendor/wasm3/m3_parse.c", "-O2 -w").}
{.compile("vendor/wasm3/m3_snapshot.c", "-O2 -w").}
{.compile("vendor/wasm3/m3_validate.c", "-O2 -w").}
{.compile("vendor/wasm3/m3_xxh64.c", "-O2 -w").}
{.compile("playerlink.c", "-O2 -w").}   # (its #includes: vendor/wasm3's)

type
  Sp = ptr UncheckedArray[uint64]
  RawCall = proc (rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.}

proc m3_NewEnvironment(): pointer {.importc, cdecl.}
proc m3_FreeEnvironment(e: pointer) {.importc, cdecl.}
proc m3_NewRuntime(e: pointer; stack: uint32; user: pointer): pointer {.importc, cdecl.}
proc m3_FreeRuntime(r: pointer) {.importc, cdecl.}
proc m3_ParseModule(e: pointer; m: var pointer; bytes: pointer; n: uint32): cstring {.importc, cdecl.}
proc m3_LoadModule(r, m: pointer): cstring {.importc, cdecl.}
proc m3_FindFunction(f: var pointer; r: pointer; name: cstring): cstring {.importc, cdecl.}
proc m3_GetMemorySizeAt(mem: pointer): csize_t {.importc, cdecl.}
proc playerLinkAll(m: pointer; find: proc (module, field: cstring): RawCall {.cdecl.}): cint
  {.importc: "player_link_all", cdecl.}
proc playerCallI32(f: pointer; err: var cstring): cint {.importc: "player_call_i32", cdecl.}

type
  GuestFile = object
    used, dir, inMemory, append: bool
    data: string                 # (a file of memory: the kit's fonts)
    pos: int
    f: File
    path: string
  Guest* = ref object
    ## A program the Player runs.
    wasm: string                 # (its bytes: wasm3 reads them while it runs)
    env, rt, module, frameFn: pointer
    appDir*, home*: string       ## its own files (/app, read only) and its home (the rest)
    files: seq[GuestFile]
    events: seq[array[64, byte]]
    frame*: Bitmap               ## its picture, as it presented it
    w, h: int
    title*: string               ## its window's title
    output*: string              ## what it wrote to stdout and stderr (an error's message)
    ended*: bool                 ## it ended (quit, an error, returned)
    wantText: bool               # (a text box of its has the focus: the keyboard, on a phone)
    exitCode*: int
    due: int64                   # (when its next frame is wanted, ms; -1 none asked)

var cur: Guest                   # (the program running: its calls find it here)

const
  # (the C library's numbers: Linux's errors, its open flags)
  ENOENT = 2
  EIO = 5
  EBADF = 9
  EEXIST = 17
  ENOTDIR = 20
  EISDIR = 21
  EINVAL = 22
  EROFS = 30
  ENOTEMPTY = 39
  oWrite = 1
  oRdwr = 2
  oCreat = 0o100
  oExcl = 0o200
  oTrunc = 0o1000
  oAppend = 0o2000
  oDirectory = 0o200000

proc nowMs(): int64 = getMonoTime().ticks div 1_000_000

# ---- the program's memory, checked ----------------------------------------------------------------

proc fits(mem: pointer; p, n: uint64): bool =
  p + n <= uint64(m3_GetMemorySizeAt(mem))

proc at(mem: pointer; p: uint64): ptr UncheckedArray[byte] =
  cast[ptr UncheckedArray[byte]](cast[uint](mem) + uint(p))

proc cstrAt(mem: pointer; p: uint64): string =
  let size = uint64(m3_GetMemorySizeAt(mem))
  var i = p
  while i < size and at(mem, i)[0] != 0:
    result.add char(at(mem, i)[0])
    inc i

proc putI32(mem: pointer; p: uint64; v: int32) =
  if fits(mem, p, 4): copyMem(at(mem, p), unsafeAddr v, 4)

proc putF64(mem: pointer; p: uint64; v: float64) =
  if fits(mem, p, 8): copyMem(at(mem, p), unsafeAddr v, 8)

template a32(i: int): uint64 = sp[i] and 0xffff_ffff'u64
template ai(i: int): int = int(cast[int32](uint32(sp[i] and 0xffff_ffff'u64)))
template af(i: int): float64 = cast[float64](sp[i])
template ret(v: int) = sp[0] = uint64(cast[uint32](int32(v)))
template retF(v: float64) = sp[0] = cast[uint64](v)

# ---- its files: /app (its folder, read only), /kit/fonts (the kit's), the rest in its home ---------

proc guestPath(path: string): string =
  ## (the program's path made whole from its root: "." and ".." worked out there -- never above
  ## it, so a "../.." reaches nothing of the computer's)
  var parts: seq[string]
  for p in path.split('/'):
    if p == "..":
      if parts.len > 0: parts.setLen(parts.len - 1)
    elif p.len > 0 and p != ".": parts.add p
  "/" & parts.join("/")

proc hostPath(path: string; readOnly: var bool): string =
  readOnly = false
  let path = guestPath(path)
  if path == "/app" or path.startsWith("/app/"):
    readOnly = true
    return cur.appDir / path.substr(4)
  cur.home / path

proc fontFile(path: string): string =
  if path.startsWith("/kit/fonts/"): packedFontFile(path.substr(11)) else: ""

proc newFd(f: GuestFile): int =
  for i, x in cur.files:
    if not x.used:
      cur.files[i] = f
      return i + 3
  cur.files.add f
  cur.files.len + 2

proc fdOf(fd: int): ptr GuestFile =
  let i = fd - 3
  if i >= 0 and i < cur.files.len and cur.files[i].used: addr cur.files[i] else: nil

proc rlOpen(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  let path = cstrAt(mem, a32(1))
  let flags = ai(2)
  let writing = (flags and 3) in [oWrite, oRdwr] or (flags and (oCreat or oTrunc or oAppend)) != 0
  let font = fontFile(path)
  if font.len > 0:
    if writing: ret(-EROFS) else: ret(newFd(GuestFile(used: true, inMemory: true, data: font)))
    return nil
  var ro: bool
  let h = hostPath(path, ro)
  if dirExists(h):
    if writing: ret(-EISDIR) else: ret(newFd(GuestFile(used: true, dir: true, path: h)))
    return nil
  if (flags and oDirectory) != 0:
    ret(if fileExists(h): -ENOTDIR else: -ENOENT)
    return nil
  let exists = fileExists(h)
  if writing and ro: (ret(-EROFS); return nil)
  if exists and (flags and oCreat) != 0 and (flags and oExcl) != 0: (ret(-EEXIST); return nil)
  if not exists and (flags and oCreat) == 0: (ret(-ENOENT); return nil)
  if not dirExists(h.parentDir): (ret(-ENOENT); return nil)
  var f: File
  let mode = if not writing: fmRead
             elif not exists or (flags and oTrunc) != 0: fmReadWrite
             else: fmReadWriteExisting
  if not open(f, h, mode): (ret(-EIO); return nil)
  ret(newFd(GuestFile(used: true, f: f, path: h, append: (flags and oAppend) != 0)))

proc rlClose(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  let g = fdOf(ai(1))
  if g == nil: (ret(-EBADF); return nil)
  if not g.inMemory and not g.dir: g.f.close()
  g[] = GuestFile()
  ret(0)

proc rlRead(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  let fd = ai(1)
  let p = a32(2)
  let n = int(a32(3))
  if not fits(mem, p, uint64(n)): (ret(-EINVAL); return nil)
  if fd == 0: (ret(0); return nil)                      # (no input to read)
  let g = fdOf(fd)
  if g == nil: (ret(-EBADF); return nil)
  if g.dir: (ret(-EISDIR); return nil)
  if g.inMemory:
    let k = max(0, min(n, g.data.len - g.pos))
    if k > 0: copyMem(at(mem, p), addr g.data[g.pos], k)
    g.pos += k
    ret(k)
  else:
    ret(g.f.readBuffer(at(mem, p), n))

proc rlWrite(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  let fd = ai(1)
  let p = a32(2)
  let n = int(a32(3))
  if not fits(mem, p, uint64(n)): (ret(-EINVAL); return nil)
  if fd in [1, 2]:
    var s = newString(n)
    if n > 0: copyMem(addr s[0], at(mem, p), n)
    cur.output.add s
    if cur.output.len > 65536: cur.output = cur.output[^32768 .. ^1]
    (if fd == 1: stdout else: stderr).write s
    ret(n)
    return nil
  let g = fdOf(fd)
  if g == nil or g.inMemory or g.dir: (ret(-EBADF); return nil)
  if g.append: g.f.setFilePos(0, fspEnd)
  ret(g.f.writeBuffer(at(mem, p), n))

proc rlSeek(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  let g = fdOf(ai(1))
  let off = int64(af(2))
  let whence = ai(3)
  if g == nil or g.dir: (retF(-float64(EBADF)); return nil)
  if g.inMemory:
    let base = case whence
      of 1: g.pos
      of 2: g.data.len
      else: 0
    g.pos = max(0, base + int(off))
    retF(float64(g.pos))
  else:
    try:
      g.f.setFilePos(off, case whence
                          of 1: fspCur
                          of 2: fspEnd
                          else: fspSet)
      retF(float64(g.f.getFilePos()))
    except IOError: retF(-float64(EINVAL))

proc putStat(mem: pointer; p: uint64; dir: bool; size: int64; mtime: float64; ino: int) =
  ## (RlStat: mode, nlink -- unsigned --, size, mtime in ms, ino -- doubles --, as sys.c reads it)
  if not fits(mem, p, 32): return
  putI32(mem, p, int32(if dir: 0o040755 else: 0o100644))
  putI32(mem, p + 4, 1)
  putF64(mem, p + 8, float64(size))
  putF64(mem, p + 16, mtime)
  putF64(mem, p + 24, float64(ino and 0xffffff))

proc statOf(h: string; mem: pointer; p: uint64): int =
  try:
    let info = getFileInfo(h)
    putStat(mem, p, info.kind in {pcDir, pcLinkToDir}, info.size,
            info.lastWriteTime.toUnixFloat * 1000, hash(h))
    0
  except OSError: -ENOENT

proc rlStat(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  let path = cstrAt(mem, a32(1))
  let font = fontFile(path)
  if font.len > 0:
    putStat(mem, a32(2), false, font.len, 0, hash(path))
    ret(0)
  elif path in ["/kit", "/kit/fonts"]:
    putStat(mem, a32(2), true, 0, 0, hash(path))
    ret(0)
  else:
    var ro: bool
    ret(statOf(hostPath(path, ro), mem, a32(2)))

proc rlFstat(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  let g = fdOf(ai(1))
  if g == nil: (ret(-EBADF); return nil)
  if g.inMemory:
    putStat(mem, a32(2), false, g.data.len, 0, 1)
    ret(0)
  else:
    if not g.dir: g.f.flushFile()
    ret(statOf(g.path, mem, a32(2)))

template pathCall(body: untyped) =
  var ro {.inject.}: bool
  let h {.inject.} = hostPath(cstrAt(mem, a32(1)), ro)
  if ro: (ret(-EROFS); return nil)
  try: body
  except OSError, IOError: ret(-EIO)

proc rlMkdir(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  pathCall:
    if dirExists(h) or fileExists(h): ret(-EEXIST)
    elif not dirExists(h.parentDir): ret(-ENOENT)
    else: (createDir(h); ret(0))

proc rlRmdir(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  pathCall:
    if not dirExists(h): ret(-ENOENT)
    else:
      var empty = true
      for _ in walkDir(h): (empty = false; break)
      if not empty: ret(-ENOTEMPTY) else: (removeDir(h); ret(0))

proc rlUnlink(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  pathCall:
    if not fileExists(h): ret(-ENOENT) else: (removeFile(h); ret(0))

proc rlRename(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  pathCall:
    var ro2: bool
    let to = hostPath(cstrAt(mem, a32(2)), ro2)
    if ro2: ret(-EROFS)
    elif dirExists(h): (moveDir(h, to); ret(0))
    elif fileExists(h): (moveFile(h, to); ret(0))
    else: ret(-ENOENT)

proc rlTruncate(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  let g = fdOf(ai(1))
  if g == nil or g.inMemory or g.dir: (ret(-EBADF); return nil)
  g.f.flushFile()
  when defined(posix):
    ret(if ftruncate(g.f.getOsFileHandle, Off(af(2))) == 0: 0 else: -EIO)
  else:
    # shortcut: Windows' SetEndOfFile not called -- a file only grows -- until a program needs it
    ret(0)

proc rlUtime(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  pathCall:
    setLastModificationTime(h, fromUnixFloat(af(2) / 1000))
    ret(0)

proc rlListdir(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  ## ([type][name]\0 ...: its length, more than `cap` when it is short)
  let path = cstrAt(mem, a32(1))
  let p = a32(2)
  let cap = ai(3)
  var names: seq[(char, string)]
  if path == "/kit/fonts":
    for id in ["FreeSans", "FreeSansBold", "FreeSansOblique", "FreeSansBoldOblique", "FreeSerif",
               "FreeSerifBold", "FreeSerifItalic", "FreeSerifBoldItalic", "FreeMono", "FreeMonoBold",
               "FreeMonoOblique", "FreeMonoBoldOblique"]:
      names.add ('\8', id & ".ttf.z")
  else:
    var ro: bool
    let h = hostPath(path, ro)
    if not dirExists(h): (ret(if fileExists(h): -ENOTDIR else: -ENOENT); return nil)
    for k, f in walkDir(h):
      names.add ((if k in {pcDir, pcLinkToDir}: '\4' else: '\8'), f.extractFilename)
  var blk = ""
  for (t, n) in names: blk.add t & n & '\0'
  if blk.len <= cap and fits(mem, p, uint64(blk.len)) and blk.len > 0:
    copyMem(at(mem, p), addr blk[0], blk.len)
  ret(blk.len)

proc rlNow(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  retF(if ai(1) == 0: epochTime() * 1000 else: float64(getMonoTime().ticks) / 1e6)

proc rlTzoffset(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  ## (minutes behind UTC, as a page's getTimezoneOffset)
  ret(local(fromUnixFloat(af(1) / 1000)).utcOffset div 60)

proc rlRandom(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  let p = sp[0] and 0xffff_ffff'u64
  let n = int(sp[1] and 0xffff_ffff'u64)
  if fits(mem, p, uint64(n)) and n > 0:
    let r = urandom(n)
    copyMem(at(mem, p), unsafeAddr r[0], n)

proc rlExit(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  cur.exitCode = int(cast[int32](uint32(sp[0] and 0xffff_ffff'u64)))
  cur.ended = true
  "retro: the program ended"

proc rlAbort(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  cur.output.add cstrAt(mem, sp[0] and 0xffff_ffff'u64) & "\n"
  cur.exitCode = 134
  cur.ended = true
  "retro: the program stopped"

proc rlEnv(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  var blk = ""
  for (k, v) in [("HOME", "/home/player"), ("USER", "player"), ("LANG", "en_US.UTF-8"),
                 ("XDG_DATA_HOME", "/data"), ("XDG_CONFIG_HOME", "/data/config"),
                 ("XDG_CACHE_HOME", "/tmp/cache"), ("TMPDIR", "/tmp"), ("RETRO_PLAYER", "1")]:
    blk.add k & "=" & v & '\0'
  let p = a32(1)
  if p != 0 and blk.len <= ai(2) and fits(mem, p, uint64(blk.len)):
    copyMem(at(mem, p), addr blk[0], blk.len)
  ret(blk.len)

proc rlOne(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} = (ret(1); nil)
proc rlNo(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} = (ret(-1); nil)

# ---- its window -----------------------------------------------------------------------------------

proc rwWindowSize(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  ## (width, height, scale in percent, a touch screen)
  let p = sp[0] and 0xffff_ffff'u64
  putI32(mem, p, int32(cur.w))
  putI32(mem, p + 4, int32(cur.h))
  putI32(mem, p + 8, 100)
  putI32(mem, p + 12, int32(ord(defined(android) or defined(ios))))

proc rwPresent(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  ## (the rect `x, y, w, h` of its picture at `px` -- `stride` pixels a row, `fullW` x `fullH`)
  let px = sp[0] and 0xffff_ffff'u64
  let stride = int(sp[1] and 0xffff_ffff'u64)
  let (x, y, w, h) = (int(sp[2] and 0xffffffff'u64), int(sp[3] and 0xffffffff'u64),
                      int(sp[4] and 0xffffffff'u64), int(sp[5] and 0xffffffff'u64))
  let (fw, fh) = (int(sp[6] and 0xffffffff'u64), int(sp[7] and 0xffffffff'u64))
  if fw <= 0 or fh <= 0 or fw > 16384 or fh > 16384 or stride < fw: return nil
  if not fits(mem, px, uint64(stride) * uint64(fh) * 4): return nil
  if cur.frame == nil or cur.frame.w != fw or cur.frame.h != fh: cur.frame = newBitmap(fw, fh)
  let src = cast[ptr UncheckedArray[uint32]](at(mem, px))
  for row in max(0, y) ..< min(fh, y + h):
    for col in max(0, x) ..< min(fw, x + w):
      cur.frame.px[row * fw + col] = src[row * stride + col] or 0xff000000'u32
  cur.frame.changed(rect(x, y, w, h))

proc rwTitle(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  cur.title = cstrAt(mem, sp[0] and 0xffff_ffff'u64)

proc rwWantText(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  cur.wantText = (sp[0] and 0xffff_ffff'u64) != 0

proc rwEvent(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  let p = a32(1)
  if cur.events.len == 0 or not fits(mem, p, 64): (ret(0); return nil)
  copyMem(at(mem, p), addr cur.events[0][0], 64)
  cur.events.delete(0)
  ret(1)

proc rwClipPut(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  let p = sp[0] and 0xffff_ffff'u64
  let n = int(sp[1] and 0xffff_ffff'u64)
  if fits(mem, p, uint64(n)):
    var s = newString(n)
    if n > 0: copyMem(addr s[0], at(mem, p), n)
    putClipboardText(s)

proc rwClipGet(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  ## (its length; the text and a 0 after it when `cap` holds them)
  let s = getClipboardText()
  let p = a32(1)
  if p != 0 and s.len + 1 <= ai(2) and fits(mem, p, uint64(s.len + 1)):
    if s.len > 0: copyMem(at(mem, p), unsafeAddr s[0], s.len)
    at(mem, p + uint64(s.len))[0] = 0
  ret(s.len)

proc rwOpenUrl(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  ret(ord(openUrl(cstrAt(mem, a32(1)))))

proc rwCall(rt, ctx: pointer; sp: Sp; mem: pointer): cstring {.cdecl.} =
  ## (a system call of the page's: the Player has none -- "no such call")
  ret(-1)

proc find(module, field: cstring): RawCall {.cdecl.} =
  ## (the Player's answer to an import, nil: none, 0 then)
  if $module != "env": return nil
  case $field
  of "rl_open": rlOpen
  of "rl_close": rlClose
  of "rl_read": rlRead
  of "rl_write": rlWrite
  of "rl_seek": rlSeek
  of "rl_stat": rlStat
  of "rl_fstat": rlFstat
  of "rl_mkdir": rlMkdir
  of "rl_rmdir": rlRmdir
  of "rl_unlink": rlUnlink
  of "rl_rename": rlRename
  of "rl_truncate": rlTruncate
  of "rl_utime": rlUtime
  of "rl_listdir": rlListdir
  of "rl_now": rlNow
  of "rl_tzoffset": rlTzoffset
  of "rl_random": rlRandom
  of "rl_exit": rlExit
  of "rl_abort": rlAbort
  of "rl_env": rlEnv
  of "rl_cpus": rlOne
  of "rl_decode": rlNo
  of "rw_window_size": rwWindowSize
  of "rw_present": rwPresent
  of "rw_title": rwTitle
  of "rw_event": rwEvent
  of "rw_want_text": rwWantText
  of "rw_clip_put": rwClipPut
  of "rw_clip_get": rwClipGet
  of "rw_open_url": rwOpenUrl
  of "rw_call": rwCall
  else: nil

# ---- the clicks and keys, as the page gives them ----------------------------------------------

proc codeOf(k: KeyCode): string =
  ## (a key as KeyboardEvent.code says it, which the program's driver reads)
  if k in KeyA .. KeyZ: return "Key" & char(ord('A') + ord(k) - ord(KeyA))
  if k in Key0 .. Key9: return "Digit" & char(ord('0') + ord(k) - ord(Key0))
  if k in KeyF1 .. KeyF12: return "F" & $(ord(k) - ord(KeyF1) + 1)
  case k
  of KeyEnter: "Enter"
  of KeySpace: "Space"
  of KeyEsc: "Escape"
  of KeyTab: "Tab"
  of KeyBackspace: "Backspace"
  of KeyDelete: "Delete"
  of KeyInsert: "Insert"
  of KeyLeft: "ArrowLeft"
  of KeyRight: "ArrowRight"
  of KeyUp: "ArrowUp"
  of KeyDown: "ArrowDown"
  of KeyPageUp: "PageUp"
  of KeyPageDown: "PageDown"
  of KeyHome: "Home"
  of KeyEnd: "End"
  of KeyCapslock: "CapsLock"
  of KeyComma: "Comma"
  of KeyPeriod: "Period"
  of KeySlash: "Slash"
  of KeyMinus: "Minus"
  of KeyEqual: "Equal"
  of KeyPlus: "NumpadAdd"
  of KeyLeftBracket: "BracketLeft"
  of KeyRightBracket: "BracketRight"
  of KeySemicolon: "Semicolon"
  of KeyQuote: "Quote"
  of KeyBackslash: "Backslash"
  of KeyBackquote: "Backquote"
  of KeyMenu: "ContextMenu"
  else: ""

proc webEvent(kind: int32; e: Event; key = ""): array[64, byte] =
  ## (WebEvent: kind, x, y, button, clicks, mods, flags; key[24]; dx, dy, pressure)
  let z = max(1, zoomLevel())
  var mods = 0'i32
  if ShiftPressed in e.mods: mods = mods or 1
  if CtrlPressed in e.mods: mods = mods or 2
  if AltPressed in e.mods: mods = mods or 4
  if GuiPressed in e.mods: mods = mods or 8
  let button = case e.button
    of MiddleButton: 1'i32
    of RightButton: 2
    of BackButton: 3
    of ForwardButton: 4
    else: 0
  let wheel = e.kind == MouseWheelEvent
  let vals = [kind, int32(if wheel: 0 else: e.x div z), int32(if wheel: 0 else: e.y div z), button,
              int32(e.clicks), mods, int32(ord(e.fromMouse or not (defined(android) or defined(ios))) or
                                           (ord(e.pen) shl 1))]
  copyMem(addr result[0], unsafeAddr vals[0], 28)
  for i in 0 ..< min(23, key.len): result[28 + i] = byte(key[i])
  let floats = [float32(if wheel: e.x else: 0), float32(if wheel: e.y else: 0), float32(e.pressure)]
  copyMem(addr result[52], unsafeAddr floats[0], 12)

proc tap(e: Event): bool =
  ## (the window's clicks and keys go to the program, not to the Player's own controls)
  let g = cur
  if g == nil or g.ended: return false
  case e.kind
  of MouseMoveEvent:
    g.events.add(if e.x == OutsideWindow: webEvent(14, e) else: webEvent(1, e))
  of MouseDownEvent: g.events.add webEvent(2, e)
  of MouseUpEvent: g.events.add webEvent(3, e)
  of MouseWheelEvent: g.events.add webEvent(4, e)
  of KeyDownEvent, KeyUpEvent:
    # (a key it has no name for goes too, as a page's unknown key: before a letter typed, it is
    # what says "a key was pressed")
    g.events.add webEvent(if e.kind == KeyDownEvent: 5 else: 6, e, codeOf(e.key))
  of TextInputEvent:
    var s = ""
    for c in e.text:
      if c == '\0': break
      s.add c
    g.events.add webEvent(7, e, s)
  of WindowFocusGainedEvent: (g.events.add webEvent(9, e); return false)
  of WindowFocusLostEvent: (g.events.add webEvent(10, e); return false)
  else: return false
  g.due = 0
  true

# ---- running it -----------------------------------------------------------------------------------

proc loadGuest*(wasm: string; appDir, home: string): Guest =
  ## The program `wasm` (built with `retrokit web --player`) ready to start: its own files in
  ## `appDir` (its /app), what it writes in `home`. Raises ValueError when wasm3 refuses it.
  result = Guest(wasm: wasm, appDir: appDir, home: home, due: 0)
  for d in ["home/player", "data/config", "tmp/cache"]: createDir(home / d)
  result.env = m3_NewEnvironment()
  result.rt = m3_NewRuntime(result.env, 1 shl 20, nil)
  var err = m3_ParseModule(result.env, result.module, addr result.wasm[0], uint32(result.wasm.len))
  if err != nil: raise newException(ValueError, "not a program the Player can run: " & $err)
  err = m3_LoadModule(result.rt, result.module)
  if err != nil: raise newException(ValueError, "the program did not load: " & $err)
  discard playerLinkAll(result.module, find)
  discard m3_FindFunction(result.frameFn, result.rt, "retro_frame")

proc call(g: Guest; f: pointer): int =
  var err: cstring
  result = int(playerCallI32(f, err))
  if err != nil and not g.ended:
    g.output.add "\n" & $err & "\n"
    g.ended = true
    g.exitCode = 1

proc start*(g: Guest) =
  ## Its start (NimMain: its `app` opens its window, a page's way).
  cur = g
  eventTap = tap
  (g.w, g.h) = (ui.w, ui.h)                    # (its window: what the Player's is)
  var f: pointer
  if m3_FindFunction(f, g.rt, "NimMain") != nil or f == nil:
    g.output = "not a program built for the Player (retrokit web --player app.nim)"
    g.ended = true
    return
  discard g.call(f)

proc run*(g: Guest) =
  ## A frame of the Player's: the program's frame when it asked for one or an event came (its
  ## window the Player's: what is left of it), its picture over the window.
  cur = g
  if g.w != ui.w or g.h != ui.h:
    (g.w, g.h) = (ui.w, ui.h)
    g.events.add webEvent(8, Event())
    g.due = 0
  if not g.ended and g.frameFn != nil and g.due >= 0 and nowMs() >= g.due:
    let wait = g.call(g.frameFn)
    case wait
    of -2, -3: g.ended = true
    of -1: g.due = -1
    else: g.due = nowMs() + wait
    if g.events.len > 0: g.due = 0
  if g.due >= 0 and not g.ended: wakeIn(int(max(1, g.due - nowMs())))
  if g.wantText: ui.takesText = true             # (its typing asked of the system: a phone's keyboard)
  if g.frame != nil: drawBitmap(rect(0, 0, g.frame.w, g.frame.h), g.frame)

proc stop*(g: Guest) =
  ## Its runtime let go (the Player back to its own page).
  if cur == g:
    cur = nil
    eventTap = nil
  for f in g.files.mitems:
    if f.used and not f.inMemory and not f.dir: f.f.close()
  if g.rt != nil: m3_FreeRuntime(g.rt)
  if g.env != nil: m3_FreeEnvironment(g.env)
  g.rt = nil
  g.env = nil
